unit multiproject_approverdlg;

{ A tela de quem aprova (MA12): entrar, ver o que espera por ela, ler e responder.
  Nao mostra nada do projeto aberto no programa. As regras estao no banco
  (sql/migrations/008) e em multiproject_approvalserver; aqui, so a tela. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Forms, Controls, StdCtrls, ExtCtrls, Graphics, Dialogs, LCLType, Base64, fpjson, jsonparser, IniFiles,
  aidocversions, aidocview, aichatview, aiapprovallog, aisha256,
  multisuite_controls, multisuite_icons, multisuite_paths, multiproject_lang, multiproject_dpi,
  multiproject_approvalserver, multiproject_pg_link;

type
  { uma chamada ao servidor fora da linha da tela }
  TPJServerCall = class(TThread)
  private
    FLink: TPJServerLink;
    FName: string;
    FArgs: array of string;
    procedure Tell;
  protected
    procedure Execute; override;
  public
    Answer: TJSONObject;              // nil = sem ligacao
    { nil quando quem pediu ja foi embora }
    OnDone: TNotifyEvent;
    { fica dona da ligacao, e se libera sozinha }
    constructor Start_(ALink: TPJServerLink; const AName: string; const AArgs: array of string; ADone: TNotifyEvent);
    destructor Destroy; override;
  end;

  TPJLinkMaker = function(const A: TPJServerAddress): TPJServerLink;

  TPJApproverPage = (apEnter, apList, apRead);
  TPJApproverMode = (amChoose, amComment, amChanges, amReject, amConfirm, amClosed);

  TPJApproverForm = class(TForm)
  private
    FInvite: TPJInviteFile;
    FHas: Boolean;                    // ha convite aberto ou guardado
    FFirst: Boolean;                  // criando a senha
    FItem: TPJApprovalItem;
    FItems: TPJApprovalItems;
    FNew, FOld: TAIDocVersion;
    FImages: TStringList;             // hash = conteudo; Objects = miniatura
    FNotes: TPJApprovalNotes;
    FQuote: TPJApprovalNote;
    FReasons: array[TPJApproverMode] of string;
    FMode, FAgainMode: TPJApproverMode;
    FPage: TPJApproverPage;
    FComparing, FLaying, FAgain: Boolean;
    FTimer: TTimer;
    FCall: TPJServerCall;
    Top_, Bottom, EnterBox: TPanel;
    LTitle, LSub, LStatus, LAsk: TLabel;
    LEnter, LServer, LEmail, LCode, LPass, LPass2, LError: TLabel;
    procedure Say(const S: string; ABad: Boolean = False);
    procedure Go(APage: TPJApproverPage);
    procedure SetMode(AMode: TPJApproverMode);
    procedure Place(Sender: TObject);
    function Button(AParent: TWinControl; const ACaption: string; AClick: TNotifyEvent; ASolid: Boolean = False): TSuiteButton;
    function Text(AParent: TWinControl; ASize: Integer; ABold: Boolean): TLabel;
    procedure InviteClick(Sender: TObject);
    procedure FirstClick(Sender: TObject);
    procedure EnterClick(Sender: TObject);
    procedure BackClick(Sender: TObject);
    procedure CompareClick(Sender: TObject);
    procedure ApproveClick(Sender: TObject);
    procedure ChangesClick(Sender: TObject);
    procedure RejectClick(Sender: TObject);
    procedure SendClick(Sender: TObject);
    procedure CancelClick(Sender: TObject);
    procedure LeaveClick(Sender: TObject);
    procedure CardClick(Sender: TObject; AItem, AButton: Integer);
    procedure TalkClick(Sender: TObject; APiece: Integer);
    procedure NoteClick(Sender: TObject; const AChapter: string);
    procedure Picture(Sender: TObject; const ABlock: TAIDocBlock; out APicture: TGraphic);
    procedure Tick(Sender: TObject);
    procedure Told(Sender: TObject);
    procedure KeyPress_(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure ShowDoc;
    procedure ShowNotes;
    procedure ShowState;
    procedure ClearImages;
    procedure ForgetText;
    procedure LoadList;
    { a entrada venceu: volta para entrar, sem perder o que foi escrito }
    procedure Session;
    procedure Fail(S: TPJServerState);
  public
    Approver: TPJApprover;
    List: TAIChatView;
    View: TAIDocView;
    EEmail, ECode, EPass, EPass2: TEdit;
    Memo: TMemo;
    BInvite, BFirst, BEnter, BBack, BCompare, BLeave, BApprove, BChanges, BReject, BSend, BCancel: TSuiteButton;
    constructor CreateFor(AOwner: TComponent);
    destructor Destroy; override;
    { '' = abriu }
    function OpenInvite(const AFile: string): string;
    procedure OpenRequest(const AId: string);
    { o servidor perguntado agora, como o relogio faz }
    procedure Look;
    function StatusText: string;
    function AskText: string;
    function LTitleText: string;
    { quantas imagens do documento foram abertas }
    function ImagesShown: Integer;
    property Page: TPJApproverPage read FPage;
    property Mode: TPJApproverMode read FMode;
    property Timer: TTimer read FTimer;
  end;

var
  { trocada no teste }
  PJMakeLink: TPJLinkMaker;

function PJPGMake(const A: TPJServerAddress): TPJServerLink;
{ convite: arquivo aberto com o programa; '' = o ultimo usado neste computador }
procedure PJShowApprover(AOwner: TComponent; const AInvite: string = '');
{ este computador ja entrou alguma vez para aprovar }
function PJApproverKnown: Boolean;

implementation

uses multiproject_pics;

function PJPGMake(const A: TPJServerAddress): TPJServerLink;
begin
  Result := TPJPGLink.Create(A);
end;

{ so o endereco e o e-mail; a senha da pessoa nao fica aqui }
function SavedInvite: string;
begin
  Result := SuiteConfigDir + 'aprovacao.mpconvite';
end;

function PJApproverKnown: Boolean;
begin
  Result := FileExists(SavedInvite);
end;

procedure PJShowApprover(AOwner: TComponent; const AInvite: string);
var F: TPJApproverForm; S: string;
begin
  F := TPJApproverForm.CreateFor(AOwner);
  try
    if AInvite <> '' then begin S := F.OpenInvite(AInvite); if S <> '' then F.Say(S, True); end;
    F.ShowModal;
  finally F.Free; end;
end;

{ ---------------- a chamada ---------------- }

constructor TPJServerCall.Start_(ALink: TPJServerLink; const AName: string; const AArgs: array of string; ADone: TNotifyEvent);
var I: Integer;
begin
  FLink := ALink; FName := AName; SetLength(FArgs, Length(AArgs));
  for I := 0 to High(AArgs) do begin FArgs[I] := AArgs[I]; UniqueString(FArgs[I]); end;
  OnDone := ADone; FreeOnTerminate := True;
  inherited Create(False);
end;

destructor TPJServerCall.Destroy;
begin
  Answer.Free; FLink.Free;
  inherited Destroy;
end;

procedure TPJServerCall.Execute;
begin
  try Answer := FLink.Call(FName, FArgs); except Answer := nil; end;
  Synchronize(@Tell);
end;

procedure TPJServerCall.Tell;
begin
  if Assigned(OnDone) then OnDone(Self);
end;

{ ---------------- a janela ---------------- }

function Ago(AAt: TDateTime): string;
var M: Int64;
begin
  M := Round((Now - AAt) * 24 * 60);
  if M < 60 then Result := Format(PJT('há %d min'), [Max(0, M)])
  else if M < 48 * 60 then Result := Format(PJT('há %d h'), [M div 60])
  else Result := FormatDateTime('dd"/"mm"/"yyyy', AAt);
end;

function TPJApproverForm.Button(AParent: TWinControl; const ACaption: string; AClick: TNotifyEvent; ASolid: Boolean): TSuiteButton;
begin
  Result := TSuiteButton.Create(Self); Result.Parent := AParent; Result.Height := PJPx(36); Result.Caption := ACaption; Result.OnClick := AClick;
  if ASolid then Result.SetLook(sbsSolid, clSuitePrimary) else Result.SetLook(sbsOutline, clSuitePrimary);
end;

function TPJApproverForm.Text(AParent: TWinControl; ASize: Integer; ABold: Boolean): TLabel;
begin
  Result := TLabel.Create(Self); Result.Parent := AParent; Result.AutoSize := False; Result.WordWrap := True; Result.ShowAccelChar := False;
  Result.Font.Size := ASize; Result.Font.Color := clSuiteText;
  if ABold then Result.Font.Style := [fsBold];
end;

constructor TPJApproverForm.CreateFor(AOwner: TComponent);
var Err: string;

  function Edit(APass: Boolean): TEdit;
  begin
    Result := TEdit.Create(Self); Result.Parent := EnterBox; Result.OnKeyDown := @KeyPress_;
    if APass then begin Result.EchoMode := emPassword; Result.PasswordChar := '*'; end;
  end;

begin
  inherited CreateNew(AOwner);
  Caption := PJT('MultiProject · Aprovar projetos'); Position := poOwnerFormCenter; Color := clSuiteSurface; Font.Size := 10; KeyPreview := True;
  SetBounds(0, 0, PJPx(1100), PJPx(760)); Constraints.MinWidth := PJPx(640); Constraints.MinHeight := PJPx(520);
  FImages := TStringList.Create;
  if PJMakeLink = nil then PJMakeLink := @PJPGMake;

  Top_ := TPanel.Create(Self); Top_.Parent := Self; Top_.Align := alTop; Top_.BevelOuter := bvNone; Top_.Color := clWhite; Top_.Height := PJPx(72);
  LTitle := Text(Top_, 14, True); LSub := Text(Top_, 10, False); LSub.Font.Color := clSuiteMuted;
  BBack := Button(Top_, PJT('Voltar para a lista'), @BackClick); BCompare := Button(Top_, PJT('O que mudou'), @CompareClick); BLeave := Button(Top_, PJT('Sair da minha conta'), @LeaveClick);

  Bottom := TPanel.Create(Self); Bottom.Parent := Self; Bottom.Align := alBottom; Bottom.BevelOuter := bvNone; Bottom.Color := clWhite;
  LStatus := Text(Bottom, 10, False); LAsk := Text(Bottom, 10, True);
  Memo := TMemo.Create(Self); Memo.Parent := Bottom; Memo.ScrollBars := ssAutoVertical;
  BApprove := Button(Bottom, PJT('Aprovar esta versão'), @ApproveClick, True); BApprove.SetLook(sbsSolid, clSuiteSuccess);
  BChanges := Button(Bottom, PJT('Pedir mudança…'), @ChangesClick); BReject := Button(Bottom, PJT('Recusar…'), @RejectClick); BReject.SetLook(sbsOutline, clSuiteDanger);
  BSend := Button(Bottom, '', @SendClick, True); BCancel := Button(Bottom, PJT('Voltar'), @CancelClick);

  EnterBox := TPanel.Create(Self); EnterBox.Parent := Self; EnterBox.BevelOuter := bvNone; EnterBox.Color := clWhite;
  LEnter := Text(EnterBox, 10, False); LServer := Text(EnterBox, 9, False); LServer.Font.Color := clSuiteMuted;
  LEmail := Text(EnterBox, 10, False); EEmail := Edit(False);
  LCode := Text(EnterBox, 10, False); ECode := Edit(False);
  LPass := Text(EnterBox, 10, False); EPass := Edit(True);
  LPass2 := Text(EnterBox, 10, False); EPass2 := Edit(True);
  LError := Text(EnterBox, 10, False); LError.Font.Color := clSuiteDanger;
  BEnter := Button(EnterBox, '', @EnterClick, True); BFirst := Button(EnterBox, '', @FirstClick); BInvite := Button(EnterBox, '', @InviteClick);

  List := TAIChatView.Create(Self); List.Parent := Self; List.Align := alClient; List.OnButton := @CardClick;
  List.ScalePct := PJPx(100);
  View := TAIDocView.Create(Self); View.Parent := Self; View.Align := alClient; View.ScalePct := PJPx(100);
  View.OnPicture := @Picture; View.OnTalk := @TalkClick; View.OnNote := @NoteClick;

  FTimer := TTimer.Create(Self); FTimer.Enabled := False; FTimer.Interval := 15000; FTimer.OnTimer := @Tick;
  OnResize := @Place; OnKeyDown := @KeyPress_;
  FHas := PJApproverKnown and PJLoadInvite(SavedInvite, FInvite, Err);
  if FHas then EEmail.Text := FInvite.Email;
  Go(apEnter);
end;

destructor TPJApproverForm.Destroy;
begin
  if FCall <> nil then FCall.OnDone := nil;
  if FTimer <> nil then FTimer.Enabled := False;
  { as vistas apontam para as miniaturas }
  if View <> nil then View.SetDoc(nil, '', '');
  ClearImages; FImages.Free; Approver.Free;
  inherited Destroy;
end;

function TPJApproverForm.OpenInvite(const AFile: string): string;
var A: TPJInviteFile;
begin
  if not PJLoadInvite(AFile, A, Result) then Exit;
  Result := ''; FInvite := A; FHas := True; FFirst := True;
  FreeAndNil(Approver); EEmail.Text := A.Email; ECode.Text := ''; EPass.Text := ''; EPass2.Text := '';
  Go(apEnter);
end;

procedure TPJApproverForm.Say(const S: string; ABad: Boolean);
begin
  if FPage = apEnter then LError.Caption := S
  else begin LStatus.Caption := S; if ABad then LStatus.Font.Color := clSuiteDanger else LStatus.Font.Color := clSuiteText; end;
  Place(nil);
end;

function TPJApproverForm.StatusText: string;
begin
  if FPage = apEnter then Result := LError.Caption else Result := LStatus.Caption;
end;

function TPJApproverForm.ImagesShown: Integer;
var I: Integer;
begin
  Result := 0;
  for I := 0 to FImages.Count - 1 do if FImages.Objects[I] <> nil then Inc(Result);
end;

function TPJApproverForm.LTitleText: string;
begin
  Result := LTitle.Caption;
end;

function TPJApproverForm.AskText: string;
begin
  Result := LAsk.Caption;
end;

procedure TPJApproverForm.Go(APage: TPJApproverPage);
begin
  FPage := APage;
  EnterBox.Visible := APage = apEnter; List.Visible := APage = apList; View.Visible := APage = apRead; Bottom.Visible := APage <> apEnter;
  BBack.Visible := APage = apRead; BCompare.Visible := (APage = apRead) and (FOld.Number > 0); BLeave.Visible := APage <> apEnter;
  LError.Caption := ''; LStatus.Caption := '';
  case APage of
    apEnter:
      begin
        LTitle.Caption := PJT('Entrar para aprovar'); LSub.Caption := PJT('Para ler e responder um projeto que pediram para você aprovar.');
        if not FHas then LEnter.Caption := PJT('Abra o arquivo de convite que você recebeu. Ele diz ao programa onde está o servidor.')
        else if FFirst then
        begin
          LEnter.Caption := PJT('Primeira vez aqui: digite o código que veio com o convite e escolha uma senha sua.');
          if FInvite.By <> '' then LEnter.Caption := Format(PJT('%s convidou você para aprovar "%s".'), [FInvite.By, FInvite.Project]) + ' ' + LEnter.Caption;
        end
        else LEnter.Caption := PJT('Entre com o seu e-mail e a sua senha.');
        LServer.Caption := ''; if FHas then LServer.Caption := Format(PJT('Servidor: %s'), [FInvite.Address.Host]);
        LEmail.Caption := PJT('E-mail'); LCode.Caption := PJT('Código do convite'); LPass2.Caption := PJT('A mesma senha, outra vez');
        if FFirst then LPass.Caption := PJT('Senha nova, com 10 letras ou mais. Uma frase curta serve.') else LPass.Caption := PJT('Senha');
        if FFirst then BEnter.Caption := PJT('Criar a senha e entrar') else BEnter.Caption := PJT('Entrar');
        if FFirst then BFirst.Caption := PJT('Já tenho senha') else BFirst.Caption := PJT('É a primeira vez');
        if FHas then BInvite.Caption := PJT('Abrir outro convite…') else BInvite.Caption := PJT('Abrir o convite…');
        if FHas then BInvite.SetLook(sbsOutline, clSuitePrimary) else BInvite.SetLook(sbsSolid, clSuitePrimary);
      end;
    apList: begin LTitle.Caption := PJT('Para você aprovar'); LSub.Caption := Approver.Name; end;
    apRead: begin LTitle.Caption := Format(PJT('%s, versão %d'), [FItem.Project, FItem.Version]); LSub.Caption := Format(PJT('Pedido por %s, %s.'), [FItem.By, Ago(FItem.SentAt)]); end;
  end;
  FTimer.Enabled := APage <> apEnter;
  if APage <> apRead then SetMode(amChoose) else SetMode(FMode);
  Place(nil);
  if (APage = apEnter) and Showing then
    if not FHas then BInvite.SetFocus else if EEmail.Text = '' then EEmail.SetFocus else if FFirst then ECode.SetFocus else EPass.SetFocus;
end;

procedure TPJApproverForm.SetMode(AMode: TPJApproverMode);
var Writing: Boolean;
begin
  if FMode in [amComment, amChanges, amReject] then FReasons[FMode] := Memo.Text;
  FMode := AMode; Writing := (FPage = apRead) and (AMode in [amComment, amChanges, amReject]);
  Memo.Visible := Writing; if Writing then Memo.Text := FReasons[AMode];
  BApprove.Visible := (FPage = apRead) and (AMode = amChoose); BChanges.Visible := BApprove.Visible; BReject.Visible := BApprove.Visible;
  BSend.Visible := Writing or ((FPage = apRead) and (AMode = amConfirm)) or ((AMode = amClosed) and (FItem.NewerId <> '')); BCancel.Visible := BSend.Visible and (AMode <> amClosed);
  BSend.SetLook(sbsSolid, clSuitePrimary);
  case AMode of
    amChoose: if FNotes = nil then LAsk.Caption := '' else LAsk.Caption := Format(PJT('Comentários que vão com a resposta: %d.'), [Length(FNotes)]);
    amComment: begin LAsk.Caption := Format(PJT('Comentário sobre "%s"'), [FQuote.Quote]); BSend.Caption := PJT('Guardar o comentário'); end;
    amChanges: begin LAsk.Caption := PJT('O que precisa mudar?'); BSend.Caption := PJT('Pedir a mudança'); end;
    amReject: begin LAsk.Caption := PJT('Por que recusa?'); BSend.Caption := PJT('Recusar a versão'); BSend.SetLook(sbsSolid, clSuiteDanger); end;
    amConfirm:
      begin
        LAsk.Caption := Format(PJT('Você aprova a versão %d de "%s". A produção poderá começar.'), [FItem.Version, FItem.Project]);
        BSend.Caption := PJT('Aprovar'); BSend.SetLook(sbsSolid, clSuiteSuccess);
      end;
    amClosed: begin LAsk.Caption := ''; BSend.Caption := Format(PJT('Ler a versão %d'), [FItem.NewerVersion]); end;
  end;
  if FPage <> apRead then LAsk.Caption := '';
  { so se comenta o que ainda da para responder }
  if AMode = amClosed then View.TalkText := '' else View.TalkText := PJT('Comentar');
  LStatus.Font.Color := clSuiteText;
  Place(nil);
  if Showing then if Writing then Memo.SetFocus else if AMode = amConfirm then BSend.SetFocus;
end;

procedure TPJApproverForm.Place(Sender: TObject);
var W, X, Y, Pad, Was, Turn: Integer; Below: Boolean;

  procedure Put(L: TLabel; AX: Integer; var AY: Integer; AW, AGap: Integer);
  var R: TRect;
  begin
    L.Visible := L.Caption <> '';
    if not L.Visible then Exit;
    Canvas.Font.Assign(L.Font); R := PJTextRect(Canvas, L.Caption, AW);
    L.SetBounds(AX, AY, AW, R.Bottom + PJPx(2)); Inc(AY, R.Bottom + PJPx(2) + AGap);
  end;

  procedure Fit(B: TSuiteButton);
  begin
    B.Width := PJButtonNeeds(B, False) + PJPx(28);
  end;

  { da direita para a esquerda }
  procedure Right_(B: TSuiteButton; AY: Integer);
  begin
    if not B.Visible then Exit;
    Fit(B); Dec(X, B.Width); B.SetBounds(X, AY, B.Width, PJPx(36)); Dec(X, PJPx(8));
  end;

  procedure Field(L: TLabel; E: TEdit; AShow: Boolean);
  begin
    E.Visible := AShow; if not AShow then begin L.Visible := False; Exit; end;
    Put(L, Pad, Y, W - 2 * Pad, PJPx(4)); E.SetBounds(Pad, Y, W - 2 * Pad, PJPx(32)); Inc(Y, PJPx(44));
  end;

begin
  if FLaying or (View = nil) or (FTimer = nil) then Exit;
  FLaying := True;
  { quando a faixa cresce, a LCL segura o rotulo dentro da altura antiga: a segunda volta acerta }
  try for Turn := 1 to 3 do begin
    Pad := PJPx(24); Was := Top_.Height + Bottom.Height;
    X := ClientWidth - Pad; Right_(BLeave, PJPx(18)); Right_(BBack, PJPx(18)); Right_(BCompare, PJPx(18));
    { janela estreita: o titulo em cima, os botoes embaixo }
    W := X - Pad - PJPx(8); Below := W < PJPx(240); if Below then W := ClientWidth - 2 * Pad;
    Y := PJPx(12); Put(LTitle, Pad, Y, W, PJPx(2)); Put(LSub, Pad, Y, W, PJPx(8));
    if Below then begin X := ClientWidth - Pad; Right_(BLeave, Y); Right_(BBack, Y); Right_(BCompare, Y); Inc(Y, PJPx(36)); end;
    Top_.Height := Max(PJPx(72), Y + PJPx(8));

    W := Min(PJPx(520), ClientWidth - 2 * PJPx(16)); Y := PJPx(24);
    Put(LEnter, Pad, Y, W - 2 * Pad, PJPx(16));
    Field(LEmail, EEmail, FHas); Field(LCode, ECode, FHas and FFirst); Field(LPass, EPass, FHas); Field(LPass2, EPass2, FHas and FFirst);
    Put(LError, Pad, Y, W - 2 * Pad, PJPx(12));
    BEnter.Visible := FHas; BFirst.Visible := FHas;
    X := Pad;
    if FHas then
    begin
      Fit(BEnter); BEnter.SetBounds(X, Y, BEnter.Width, PJPx(36)); Inc(X, BEnter.Width + PJPx(8));
      Fit(BFirst); if X + BFirst.Width > W - Pad then begin X := Pad; Inc(Y, PJPx(44)); end; BFirst.SetBounds(X, Y, BFirst.Width, PJPx(36)); Inc(X, BFirst.Width + PJPx(8));
    end;
    Fit(BInvite); if X + BInvite.Width > W - Pad then begin X := Pad; Inc(Y, PJPx(44)); end; BInvite.SetBounds(X, Y, BInvite.Width, PJPx(36)); Inc(Y, PJPx(52));
    Put(LServer, Pad, Y, W - 2 * Pad, 0); Inc(Y, PJPx(16));
    EnterBox.SetBounds((ClientWidth - W) div 2, Top_.Height + Max(PJPx(16), (ClientHeight - Top_.Height - Y) div 4), W, Y);

    W := ClientWidth - 2 * Pad; Y := PJPx(12);
    Put(LAsk, Pad, Y, W, PJPx(8));
    if Memo.Visible then begin Memo.SetBounds(Pad, Y, W, PJPx(76)); Inc(Y, PJPx(84)); end;
    Put(LStatus, Pad, Y, W, PJPx(8));
    X := ClientWidth - Pad;
    if BSend.Visible or BApprove.Visible then
    begin
      Right_(BApprove, Y); Right_(BChanges, Y); Right_(BReject, Y); Right_(BSend, Y); Right_(BCancel, Y); Inc(Y, PJPx(44));
    end;
    Bottom.Visible := (FPage <> apEnter) and (Y > PJPx(12));
    Bottom.Height := Y + PJPx(4);
    if Top_.Height + Bottom.Height = Was then Break;
  end;
  finally FLaying := False; end;
end;

{ ---------------- entrar ---------------- }

procedure TPJApproverForm.InviteClick(Sender: TObject);
var D: TOpenDialog; S: string;
begin
  D := TOpenDialog.Create(Self);
  try
    D.Filter := PJT('Convite do MultiProject (*.mpconvite)|*.mpconvite|Todos os arquivos|*.*'); D.Options := D.Options + [ofFileMustExist];
    if not D.Execute then Exit;
    S := OpenInvite(D.FileName); if S <> '' then Say(S, True);
  finally D.Free; end;
end;

procedure TPJApproverForm.FirstClick(Sender: TObject);
begin
  FFirst := not FFirst; Go(apEnter);
end;

procedure TPJApproverForm.EnterClick(Sender: TObject);
var S: TPJServerState; T: string; Keep: TPJInviteFile;
begin
  if Trim(EEmail.Text) = '' then begin Say(PJT('Falta o e-mail.'), True); Exit; end;
  if FFirst then
  begin
    if Trim(ECode.Text) = '' then begin Say(PJT('Falta o código do convite.'), True); Exit; end;
    T := PJPasswordProblem(EPass.Text, EEmail.Text);
    if (T = '') and (EPass.Text <> EPass2.Text) then T := PJT('As duas senhas estão diferentes.');
    if T <> '' then begin Say(T, True); Exit; end;
  end
  else if EPass.Text = '' then begin Say(PJT('Falta a senha.'), True); Exit; end;
  if Approver = nil then Approver := TPJApprover.Create(PJMakeLink(FInvite.Address));
  Screen.Cursor := crHourGlass;
  try
    if FFirst then S := Approver.Join(EEmail.Text, ECode.Text, EPass.Text) else S := Approver.Login(EEmail.Text, EPass.Text);
  finally Screen.Cursor := crDefault; end;
  if S <> ssOk then begin Fail(S); Exit; end;
  EPass.Text := ''; EPass2.Text := ''; ECode.Text := ''; FFirst := False;
  Keep := FInvite; Keep.Email := Approver.Email; Keep.Name := Approver.Name; Keep.Project := ''; Keep.By := '';
  ForceDirectories(SuiteConfigDir); PJSaveInvite(SavedInvite, Keep);
  { voltou depois de a entrada vencer: continua lendo o mesmo pedido }
  if FAgain then begin FAgain := False; Go(apRead); SetMode(FAgainMode); ShowState; Exit; end;
  LoadList;
end;

procedure TPJApproverForm.Fail(S: TPJServerState);
begin
  if S = ssSession then begin Session; Exit; end;
  if (S = ssOffline) and (Approver <> nil) and (Approver.Problem <> '') then Say(Approver.Problem, True)
  else if Approver <> nil then Say(PJServerText(S, Approver.Seconds), True) else Say(PJServerText(S), True);
end;

procedure TPJApproverForm.Session;
begin
  if FMode in [amComment, amChanges, amReject] then FReasons[FMode] := Memo.Text;
  FAgain := (FPage = apRead) and (FMode <> amClosed); FAgainMode := FMode; FFirst := False;
  Go(apEnter); Say(PJServerText(ssSession), True);
end;

procedure TPJApproverForm.LeaveClick(Sender: TObject);
begin
  if Approver <> nil then Approver.Leave;
  FAgain := False; FNotes := nil; ForgetText;
  Go(apEnter);
end;

{ ---------------- a lista ---------------- }

procedure TPJApproverForm.LoadList;
const LINES: array[TAIApprovalDecision] of string = ('Você aprovou.', 'Você recusou.', 'Você pediu mudança.');
var S: TPJServerState; C: TAIChatItems; I, N: Integer; M: TAIChatItem;
begin
  S := Approver.List(FItems);
  if S = ssSession then begin FAgain := False; Session; FAgain := False; Exit; end;
  Go(apList);
  C := nil; N := 0;
  for I := 0 to High(FItems) do
  begin
    M := AIChatItem(cikCard, 'p' + IntToStr(I), Format(PJT('Pedido por %s, %s.'), [FItems[I].By, Ago(FItems[I].SentAt)]));
    M.Title := Format(PJT('%s, versão %d'), [FItems[I].Project, FItems[I].Version]);
    case FItems[I].State of
      ssOk: begin M.Accent := clSuiteWarning; M.Badge := PJT('Espera por você'); M.Buttons := [PJT('Ler e responder')]; M.MainButton := True; Inc(N); end;
      ssAnswered: begin M.Accent := clSuiteNeutral; M.Text := PJT(LINES[FItems[I].Decision]) + ' ' + Ago(FItems[I].AnsweredAt); M.Buttons := [PJT('Ler de novo')]; end;
      ssReplaced: begin M.Accent := clSuiteNeutral; M.Text := PJT('Trocada por uma versão nova.'); end;
      else begin M.Accent := clSuiteNeutral; M.Text := PJT('Pedido cancelado por quem enviou.'); end;
    end;
    SetLength(C, Length(C) + 1); C[High(C)] := M;
  end;
  if N = 0 then
  begin
    M := AIChatItem(cikNote, 'nada', PJT('Nada espera por você agora. Um pedido novo aparece aqui sozinho.'));
    Insert(M, C, 0);
  end;
  List.SetItems(C);
  if S <> ssOk then Fail(S) else if Showing and List.CanFocus then List.SetFocus;
end;

procedure TPJApproverForm.CardClick(Sender: TObject; AItem, AButton: Integer);
var I: Integer;
begin
  I := StrToIntDef(Copy(List.Item(AItem).Id, 2, MaxInt), -1);
  if (I >= 0) and (I <= High(FItems)) then OpenRequest(FItems[I].Id);
end;

procedure TPJApproverForm.BackClick(Sender: TObject);
begin
  LoadList;
end;

{ ---------------- ler ---------------- }

procedure TPJApproverForm.ClearImages;
var I: Integer;
begin
  for I := 0 to FImages.Count - 1 do FImages.Objects[I].Free;
  FImages.Clear;
end;

procedure TPJApproverForm.ForgetText;
var M: TPJApproverMode;
begin
  for M := Low(M) to High(M) do FReasons[M] := '';
  Memo.Text := '';
end;

procedure TPJApproverForm.OpenRequest(const AId: string);
var S: TPJServerState; It: TPJApprovalItem; N, O: TAIDocVersion; L: TStringList; Same: Boolean;
begin
  L := TStringList.Create;
  try
    Screen.Cursor := crHourGlass;
    try S := Approver.Read(AId, It, N, O, L); finally Screen.Cursor := crDefault; end;
    if S <> ssOk then begin Fail(S); Exit; end;
    Same := It.Id = FItem.Id;
    View.SetDoc(nil, '', ''); ClearImages; FImages.Assign(L);
    FItem := It; FNew := N; FOld := O;
    { o que foi escrito para uma versao nao vai para outra }
    if not Same then begin FNotes := nil; ForgetText; end;
    { em versao nova, primeiro o que mudou }
    FComparing := FOld.Number > 0; FMode := amChoose;
    Go(apRead); ShowState; ShowDoc;
    if Showing and View.CanFocus then View.SetFocus;
  finally L.Free; end;
end;

procedure TPJApproverForm.ShowDoc;
var C: TAIDocChapters; N: Integer; Sub: string;
begin
  C := FNew.Chapters; Sub := Format(PJT('Versão %d, pedida por %s'), [FItem.Version, FItem.By]);
  if FComparing then
  begin
    C := AIDocCompare(FOld.Chapters, FNew.Chapters, N);
    if N = 0 then Sub := Format(PJT('Nada mudou no texto desde a versão %d.'), [FOld.Number])
    else Sub := Format(PJT('Mudanças desde a versão %d: verde com + entrou; riscado com − saiu.'), [FOld.Number]);
    BCompare.Caption := PJT('Ver sem as marcas');
  end
  else BCompare.Caption := PJT('O que mudou');
  View.SetDoc(C, FItem.Project, Sub);
  ShowNotes; Place(nil); View.ScrollToTop;
  { abre no que mudou, com um pouco do que vem antes }
  if FComparing then
    for N := 0 to View.PieceCount - 1 do
      if View.PieceMark(N) <> admSame then begin View.ScrollY := Max(0, View.PieceRect(N).Top - PJPx(120)); Break; end;
end;

procedure TPJApproverForm.CompareClick(Sender: TObject);
begin
  FComparing := not FComparing; ShowDoc;
end;

procedure TPJApproverForm.ShowNotes;
var I, K: Integer; S: string;
begin
  View.ClearNotes;
  for K := 0 to High(FNew.Chapters) do
  begin
    S := '';
    for I := 0 to High(FNotes) do
      if FNotes[I].Chapter = FNew.Chapters[K].Title then begin if S <> '' then S := S + LineEnding; S := S + Format(PJT('Seu comentário sobre "%s": %s'), [FNotes[I].Quote, FNotes[I].Text]); end;
    if S <> '' then if FMode = amClosed then View.SetNote(FNew.Chapters[K].Id, S) else View.SetNote(FNew.Chapters[K].Id, S, PJT('Tirar'));
  end;
end;

procedure TPJApproverForm.Picture(Sender: TObject; const ABlock: TAIDocBlock; out APicture: TGraphic);
var I: Integer; F, Err, Raw: string; S: TFileStream;
begin
  APicture := nil; I := FImages.IndexOfName(ABlock.Hash);
  if I < 0 then Exit;
  if (FImages.Objects[I] = nil) and (FImages.ValueFromIndex[I] <> '-') then
  begin
    Raw := ''; try Raw := DecodeStringBase64(FImages.ValueFromIndex[I]); except end;
    { so a imagem que o documento descreve }
    if AISha256Text(Raw) = ABlock.Hash then
    begin
      F := GetTempFileName(GetTempDir, 'mpa');
      try
        S := TFileStream.Create(F, fmCreate); try S.WriteBuffer(Raw[1], Length(Raw)); finally S.Free; end;
        FImages.Objects[I] := PJLoadPicture(F, 900, Err);
      finally DeleteFile(F); end;
    end;
    if FImages.Objects[I] = nil then FImages.ValueFromIndex[I] := '-';
  end;
  APicture := TBitmap(FImages.Objects[I]);
end;

procedure TPJApproverForm.TalkClick(Sender: TObject; APiece: Integer);
begin
  if FMode = amClosed then Exit;
  FQuote := Default(TPJApprovalNote); FQuote.Quote := Trim(View.PieceText(APiece));
  if Length(FQuote.Quote) > 160 then FQuote.Quote := UTF8Encode(Copy(UTF8Decode(FQuote.Quote), 1, 120)) + '…';
  FQuote.Chapter := View.PieceChapter(APiece);
  APiece := AIDocChapterIndex(FNew.Chapters, FQuote.Chapter); if APiece >= 0 then FQuote.Chapter := FNew.Chapters[APiece].Title;
  FReasons[amComment] := ''; if FMode = amComment then Memo.Text := '';
  SetMode(amComment);
end;

{ tira os comentarios do capitulo; o ultimo volta para o campo, para nao se perder }
procedure TPJApproverForm.NoteClick(Sender: TObject; const AChapter: string);
var I, K: Integer;
begin
  K := AIDocChapterIndex(FNew.Chapters, AChapter); if (K < 0) or (FMode = amClosed) then Exit;
  for I := High(FNotes) downto 0 do
    if FNotes[I].Chapter = FNew.Chapters[K].Title then begin FQuote := FNotes[I]; FReasons[amComment] := FQuote.Text; Delete(FNotes, I, 1); Break; end;
  FMode := amChoose; SetMode(amComment); ShowNotes;
end;

{ ---------------- responder ---------------- }

{ a situacao do pedido manda nos botoes }
procedure TPJApproverForm.ShowState;
const LINES: array[TAIApprovalDecision] of string = ('Aprovado. %s já pode começar.', 'Recusa registrada. %s vai ver o motivo.', 'Pedido de mudança registrado. %s vai ver o que você escreveu.');
begin
  if FItem.State = ssOk then begin if FMode = amClosed then SetMode(amChoose); Exit; end;
  SetMode(amClosed); ShowNotes;
  case FItem.State of
    ssAnswered: begin Say(Format(PJT(LINES[FItem.Decision]), [FItem.By])); LStatus.Font.Color := clSuiteSuccess; if FItem.Decision <> aadApproved then LStatus.Font.Color := clSuiteText; end;
    ssReplaced: Say(Format(PJT('Saiu a versão %d. Esta não pode mais ser aprovada.'), [FItem.NewerVersion]), True);
    else Say(PJServerText(FItem.State), True);
  end;
end;

procedure TPJApproverForm.ApproveClick(Sender: TObject); begin SetMode(amConfirm); end;
procedure TPJApproverForm.ChangesClick(Sender: TObject); begin SetMode(amChanges); end;
procedure TPJApproverForm.RejectClick(Sender: TObject); begin SetMode(amReject); end;

procedure TPJApproverForm.CancelClick(Sender: TObject);
begin
  LStatus.Caption := ''; SetMode(amChoose);
end;

procedure TPJApproverForm.SendClick(Sender: TObject);
const DECISIONS: array[amChanges..amConfirm] of TAIApprovalDecision = (aadChanges, aadRejected, aadApproved);
var S: TPJServerState; Why: string;
begin
  case FMode of
    amClosed: begin OpenRequest(FItem.NewerId); Exit; end;
    amComment:
      begin
        if Trim(Memo.Text) = '' then begin Say(PJT('Escreva o comentário, ou volte.'), True); Exit; end;
        FQuote.Text := Trim(Memo.Text); SetLength(FNotes, Length(FNotes) + 1); FNotes[High(FNotes)] := FQuote;
        Memo.Text := ''; LStatus.Caption := ''; SetMode(amChoose); FReasons[amComment] := ''; ShowNotes; Exit;
      end;
  end;
  if not (FMode in [amChanges, amReject, amConfirm]) then Exit;
  Why := ''; if FMode <> amConfirm then Why := Memo.Text;
  Screen.Cursor := crHourGlass;
  try S := Approver.Answer(FItem, DECISIONS[FMode], Why, FNotes); finally Screen.Cursor := crDefault; end;
  if S in [ssOk, ssAnswered, ssReplaced, ssCancelled] then ShowState else Fail(S);
end;

{ ---------------- o que muda la ---------------- }

procedure TPJApproverForm.Tick(Sender: TObject);
begin
  if (FCall = nil) and (Approver <> nil) and Approver.Inside then FCall := TPJServerCall.Start_(PJMakeLink(FInvite.Address), 'approver_list', [Approver.Token], @Told);
end;

procedure TPJApproverForm.Told(Sender: TObject);
var N: TPJApprovalItems; I: Integer; Same: Boolean;
begin
  FCall := nil;
  if (FPage = apEnter) or (TPJServerCall(Sender).Answer = nil) then Exit;
  if not PJReadList(TPJServerCall(Sender).Answer, N) then Exit;
  if FPage = apRead then
  begin
    for I := 0 to High(N) do
      if (N[I].Id = FItem.Id) and (FItem.State = ssOk) and (N[I].State <> ssOk) then begin FItem := N[I]; ShowState; end;
    Exit;
  end;
  Same := Length(N) = Length(FItems);
  for I := 0 to High(N) do Same := Same and (N[I].Id = FItems[I].Id) and (N[I].State = FItems[I].State);
  if not Same then LoadList;
end;

procedure TPJApproverForm.Look;
begin
  Tick(nil);
end;

procedure TPJApproverForm.KeyPress_(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Key = VK_RETURN) and (Sender is TEdit) then begin Key := 0; EnterClick(nil); end
  else if (Key = VK_ESCAPE) and (FPage = apRead) and BCancel.Visible then begin Key := 0; CancelClick(nil); end;
end;

end.
