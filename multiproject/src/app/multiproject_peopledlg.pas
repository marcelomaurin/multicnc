unit multiproject_peopledlg;

{ O cadastro de quem aprova (MA12). So o administrador abre esta janela: e o unico
  acesso do banco que pode convidar. Quem conduz um projeto pede o cadastro na
  conversa, e o pedido aparece aqui. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Forms, Controls, StdCtrls, ExtCtrls, Graphics, Dialogs, Clipbrd, LCLType,
  aichatview, aipasswordkey, multisuite_controls, multisuite_icons, multiproject_log, multiproject_lang, multiproject_dpi,
  multiproject_approvalserver, multiproject_pg_link, multiproject_approverdlg;

type
  TPJPeopleForm = class(TForm)
  private
    FPeople: TPJPeople;
    FCode, FCodeName, FCodeText: string;   // convite recem-feito: o codigo so existe aqui
    FAsk: string;                          // o e-mail que espera a confirmacao
    FRemoving, FLaying: Boolean;
    FTimer: TTimer;
    FCall: TPJServerCall;
    Top_, Bottom: TPanel;
    LTitle, LSub, LName, LEmail, LStatus: TLabel;
    procedure Say(const S: string; ABad: Boolean = False);
    procedure Place(Sender: TObject);
    procedure ShowList;
    procedure AddClick(Sender: TObject);
    procedure CardClick(Sender: TObject; AItem, AButton: Integer);
    procedure Tick(Sender: TObject);
    procedure Told(Sender: TObject);
    procedure KeyPress_(Sender: TObject; var Key: Word; Shift: TShiftState);
    function Find(const AEmail: string): Integer;
    { True = convidou }
    function Invite(const AName, AEmail: string; AAgain: Boolean): Boolean;
    procedure Remove(const AEmail: string);
  public
    { trocadas no teste }
    OnAddress: function(out A: TPJServerAddress): Boolean;
    OnInviteAddress: function(out A: TPJServerAddress; out Problem: string): Boolean;
    OnSaveAs: function(var AFile: string): Boolean of object;
    List: TAIChatView;
    EName, EEmail: TEdit;
    BAdd: TSuiteButton;
    constructor CreateFor(AOwner: TComponent);
    destructor Destroy; override;
    { pergunta ao servidor e mostra }
    procedure Load;
    function StatusText: string;
    property Code: string read FCode;
    property Timer: TTimer read FTimer;
  end;

procedure PJShowPeople(AOwner: TComponent);

implementation

procedure PJShowPeople(AOwner: TComponent);
var F: TPJPeopleForm;
begin
  F := TPJPeopleForm.CreateFor(AOwner);
  try F.Load; F.ShowModal; finally F.Free; end;
end;

constructor TPJPeopleForm.CreateFor(AOwner: TComponent);

  function Text(AParent: TWinControl; const ACaption: string; ASize: Integer; ABold: Boolean): TLabel;
  begin
    Result := TLabel.Create(Self); Result.Parent := AParent; Result.AutoSize := False; Result.WordWrap := True; Result.ShowAccelChar := False;
    Result.Font.Size := ASize; Result.Font.Color := clSuiteText; Result.Caption := ACaption;
    if ABold then Result.Font.Style := [fsBold];
  end;

  function Edit: TEdit;
  begin
    Result := TEdit.Create(Self); Result.Parent := Top_; Result.OnKeyDown := @KeyPress_;
  end;

begin
  inherited CreateNew(AOwner);
  Caption := PJT('MultiProject · Pessoas que aprovam'); Position := poOwnerFormCenter; Color := clSuiteSurface; Font.Size := 10;
  SetBounds(0, 0, PJPx(860), PJPx(680)); Constraints.MinWidth := PJPx(560); Constraints.MinHeight := PJPx(460);
  OnAddress := @PJAdminAddress; OnInviteAddress := @PJInviteAddress;
  if PJMakeLink = nil then PJMakeLink := @PJPGMake;
  Top_ := TPanel.Create(Self); Top_.Parent := Self; Top_.Align := alTop; Top_.BevelOuter := bvNone; Top_.Color := clWhite; Top_.Height := PJPx(160);
  LTitle := Text(Top_, PJT('Pessoas que aprovam'), 14, True);
  LSub := Text(Top_, PJT('Cadastre aqui quem pode aprovar projetos. Quem cuida de cada projeto escolhe entre estas pessoas.'), 10, False); LSub.Font.Color := clSuiteMuted;
  LName := Text(Top_, PJT('Nome'), 10, False); EName := Edit;
  LEmail := Text(Top_, PJT('E-mail'), 10, False); EEmail := Edit;
  BAdd := TSuiteButton.Create(Self); BAdd.Parent := Top_; BAdd.Caption := PJT('Cadastrar e convidar…'); BAdd.OnClick := @AddClick; BAdd.SetLook(sbsSolid, clSuitePrimary);
  Bottom := TPanel.Create(Self); Bottom.Parent := Self; Bottom.Align := alBottom; Bottom.BevelOuter := bvNone; Bottom.Color := clWhite; Bottom.Visible := False;
  LStatus := Text(Bottom, '', 10, False);
  List := TAIChatView.Create(Self); List.Parent := Self; List.Align := alClient; List.ScalePct := PJPx(100); List.OnButton := @CardClick;
  FTimer := TTimer.Create(Self); FTimer.Interval := 15000; FTimer.OnTimer := @Tick;
  OnResize := @Place; Place(nil);
end;

destructor TPJPeopleForm.Destroy;
begin
  if FCall <> nil then FCall.OnDone := nil;
  inherited Destroy;
end;

function TPJPeopleForm.StatusText: string;
begin
  Result := LStatus.Caption;
end;

procedure TPJPeopleForm.Say(const S: string; ABad: Boolean);
begin
  if ABad then PJLog('AVISO', 'pessoas que aprovam: ' + S);
  LStatus.Caption := S; if ABad then LStatus.Font.Color := clSuiteDanger else LStatus.Font.Color := clSuiteText;
  Place(nil);
end;

procedure TPJPeopleForm.Place(Sender: TObject);
var Pad, W, H, Y, Half, Was, Turn: Integer;

  function Put(L: TLabel; AX, AY, AW: Integer): Integer;
  begin
    Canvas.Font.Assign(L.Font); Result := PJTextRect(Canvas, L.Caption, AW).Bottom + PJPx(2);
    L.SetBounds(AX, AY, AW, Result);
  end;

begin
  if FLaying or (FTimer = nil) then Exit;
  FLaying := True;
  { a LCL pode mudar so o tamanho do rotulo na primeira volta, e a posicao na segunda }
  try for Turn := 1 to 3 do begin
    Pad := PJPx(24); W := ClientWidth - 2 * Pad; Was := Top_.Height + Bottom.Height; Y := PJPx(14);
    Inc(Y, Put(LTitle, Pad, Y, W) + PJPx(2)); Inc(Y, Put(LSub, Pad, Y, W) + PJPx(12));
    BAdd.Width := PJButtonNeeds(BAdd, False) + PJPx(28); Half := (W - BAdd.Width - 2 * PJPx(12)) div 2;
    if Half < PJPx(170) then Half := (W - PJPx(12)) div 2;
    H := Max(Put(LName, Pad, Y, Half), Put(LEmail, Pad + Half + PJPx(12), Y, Half)); Inc(Y, H + PJPx(4));
    EName.SetBounds(Pad, Y, Half, PJPx(34)); EEmail.SetBounds(Pad + Half + PJPx(12), Y, Half, PJPx(34));
    if 2 * Half + 2 * PJPx(12) + BAdd.Width > W then Inc(Y, PJPx(44));
    BAdd.SetBounds(Pad + W - BAdd.Width, Y, BAdd.Width, PJPx(36)); Top_.Height := Y + PJPx(50);
    Bottom.Visible := LStatus.Caption <> '';
    if Bottom.Visible then Bottom.Height := Put(LStatus, Pad, PJPx(12), W) + PJPx(24);
    if (Turn > 1) and (Top_.Height + Bottom.Height = Was) then Break;
  end;
  finally FLaying := False; end;
end;

function TPJPeopleForm.Find(const AEmail: string): Integer;
begin
  Result := High(FPeople);
  while (Result >= 0) and (FPeople[Result].Email <> AEmail) do Dec(Result);
end;

procedure TPJPeopleForm.ShowList;
var C: TAIChatItems; M: TAIChatItem; P: TPJPerson;

  procedure Add;
  begin
    SetLength(C, Length(C) + 1); C[High(C)] := M;
  end;

begin
  C := nil;
  if FCode <> '' then
  begin
    M := AIChatItem(cikCard, 'codigo', PJT('Mande o arquivo de convite. O código vai por outro caminho, como o telefone:') + LineEnding + '**' + FCode + '**');
    M.Title := Format(PJT('Convite de %s pronto'), [FCodeName]); M.Accent := clSuitePrimary;
    M.Detail := Format(PJT('O código vale uma vez, por %d dias, e não fica guardado aqui.'), [PJ_INVITE_DAYS]);
    M.Buttons := [PJT('Copiar o texto com o código'), PJT('Já anotei')]; M.MainButton := True; Add;
  end;
  for P in FPeople do
  begin
    M := AIChatItem(cikCard, P.Email, ''); M.Title := P.Name; M.Accent := clSuiteNeutral;
    if FAsk = P.Email then
    begin
      M.Accent := clSuiteWarning;
      if FRemoving then
      begin
        M.Text := Format(PJT('%s deixa de entrar e sai de todos os projetos. As respostas já dadas continuam.'), [P.Name]);
        M.Buttons := [PJT('Retirar do cadastro'), PJT('Voltar')];
      end
      else
      begin
        M.Text := Format(PJT('A senha de agora de %s deixa de valer. Vai ser preciso um convite novo.'), [P.Name]);
        M.Buttons := [PJT('Refazer a senha'), PJT('Voltar')];
      end;
      Add; Continue;
    end;
    case P.State of
      psAsked:
        begin
          M.Accent := clSuiteWarning; M.Badge := PJT('Pedido');
          M.Text := P.Email + LineEnding + Format(PJT('Pedido por %s, para o projeto "%s".'), [P.By, P.Project]);
          M.Buttons := [PJT('Cadastrar e convidar…'), PJT('Dispensar o pedido')]; M.MainButton := True;
        end;
      psInvited: begin M.Text := P.Email + LineEnding + PJT('Convite feito, ainda não entrou.'); M.Buttons := [PJT('Refazer o convite…'), PJT('Retirar…')]; end;
      psExpired: begin M.Accent := clSuiteWarning; M.Text := P.Email + LineEnding + PJT('O convite venceu.'); M.Buttons := [PJT('Refazer o convite…'), PJT('Retirar…')]; end;
      else begin M.Accent := clSuiteSuccess; M.Text := P.Email + LineEnding + Format(PJT('Já tem senha. Projetos em que aprova: %d.'), [P.Projects]); M.Buttons := [PJT('Refazer a senha…'), PJT('Retirar…')]; end;
    end;
    Add;
  end;
  if C = nil then begin M := AIChatItem(cikNote, 'nada', PJT('Ninguém cadastrado ainda. Escreva o nome e o e-mail acima.')); Add; end;
  List.SetItems(C);
end;

procedure TPJPeopleForm.Load;
var A: TPJServerAddress; O: TPJApprovalAdmin; S: TPJServerState; L: TPJPeople;
begin
  if not OnAddress(A) then begin ShowList; Exit; end;
  O := TPJApprovalAdmin.Create(PJMakeLink(A)); Screen.Cursor := crHourGlass;
  try
    try
      S := O.People(L);
      if S = ssOk then FPeople := L else Say(PJServerText(S), True);
    except on E: EPJServer do Say(E.Message, True); end;
  finally Screen.Cursor := crDefault; O.Free; end;
  ShowList;
end;

function TPJPeopleForm.Invite(const AName, AEmail: string; AAgain: Boolean): Boolean;
var F: TPJInviteFile; O: TPJApprovalAdmin; A: TPJServerAddress; Err, N, K: string; S: TPJServerState; D: TSaveDialog; Ok: Boolean;
begin
  Result := False;
  if not OnInviteAddress(F.Address, Err) then begin Say(Err, True); Exit; end;
  if not OnAddress(A) then Exit;
  F.Name := AName; F.Email := AEmail;
  { o arquivo antes: cancelar aqui nao deixa um convite perdido no banco }
  N := 'Convite.mpconvite';
  if Assigned(OnSaveAs) then Ok := OnSaveAs(N)
  else
  begin
    D := TSaveDialog.Create(Self);
    try
      D.Filter := PJT('Convite do MultiProject (*.mpconvite)|*.mpconvite'); D.DefaultExt := 'mpconvite'; D.FileName := N; D.Options := D.Options + [ofOverwritePrompt];
      Ok := D.Execute; N := D.FileName;
    finally D.Free; end;
  end;
  if not Ok then Exit;
  Err := PJSaveInvite(N, F);
  if Err <> '' then begin Say(Err, True); Exit; end;
  K := AIInviteCode; O := TPJApprovalAdmin.Create(PJMakeLink(A));
  try
    try S := O.Invite(AName, AEmail, K, AAgain);
    except on E: EPJServer do begin DeleteFile(N); Say(E.Message, True); Exit; end; end;
  finally O.Free; end;
  if S <> ssInvited then
  begin
    DeleteFile(N);
    if S = ssRegistered then begin Load; Say(Format(PJT('%s já está no cadastro.'), [AEmail])); end else Say(PJServerText(S), True);
    Exit;
  end;
  FCode := K; FCodeName := AName;
  FCodeText := Format(PJT('%s, você foi cadastrado(a) para aprovar projetos.'), [AName]) + LineEnding +
    PJT('1. Abra o MultiProject e escolha Projetos, Entrar para aprovar.') + LineEnding +
    PJT('2. Abra o arquivo de convite que eu mandei.') + LineEnding +
    Format(PJT('3. Digite este código e escolha uma senha sua: %s'), [K]);
  Say(''); Load; List.ScrollToItem(0); Result := True;
end;

procedure TPJPeopleForm.Remove(const AEmail: string);
var O: TPJApprovalAdmin; A: TPJServerAddress; S: TPJServerState;
begin
  if not OnAddress(A) then Exit;
  O := TPJApprovalAdmin.Create(PJMakeLink(A));
  try
    try S := O.Remove(AEmail); if S <> ssOk then Say(PJServerText(S), True) else Say('');
    except on E: EPJServer do Say(E.Message, True); end;
  finally O.Free; end;
  Load;
end;

procedure TPJPeopleForm.AddClick(Sender: TObject);
var N, E: string;
begin
  N := Trim(EName.Text); E := LowerCase(Trim(EEmail.Text));
  if N = '' then begin Say(PJT('Falta o nome.'), True); Exit; end;
  if (E = '') or (PJContactEmail(E) <> E) then begin Say(PJT('Falta o e-mail.'), True); Exit; end;
  if Invite(N, E, False) then begin EName.Text := ''; EEmail.Text := ''; end;
end;

procedure TPJPeopleForm.CardClick(Sender: TObject; AItem, AButton: Integer);
var Id: string; I: Integer; P: TPJPerson;
begin
  Id := List.Item(AItem).Id;
  if Id = 'codigo' then
  begin
    if AButton = 0 then begin Clipboard.AsText := FCodeText; Say(PJT('Texto copiado.')); end
    else begin FCode := ''; FCodeText := ''; Say(''); ShowList; end;
    Exit;
  end;
  I := Find(Id); if I < 0 then Exit;
  P := FPeople[I];
  if FAsk = Id then
  begin
    FAsk := '';
    if AButton = 0 then if FRemoving then Remove(Id) else Invite(P.Name, Id, True);
    ShowList; Exit;
  end;
  if (P.State = psAsked) and (AButton = 0) then Invite(P.Name, Id, False)
  else if P.State = psAsked then Remove(Id)
  { ninguem entrou ainda: refazer o convite nao tira nada de ninguem }
  else if (AButton = 0) and (P.State <> psRegistered) then Invite(P.Name, Id, True)
  else begin FAsk := Id; FRemoving := AButton = 1; ShowList; end;
end;

procedure TPJPeopleForm.Tick(Sender: TObject);
var A: TPJServerAddress;
begin
  if (FCall = nil) and OnAddress(A) then FCall := TPJServerCall.Start_(PJMakeLink(A), 'admin_people', [], @Told);
end;

procedure TPJPeopleForm.Told(Sender: TObject);
var L: TPJPeople; V: Integer; S: string;
begin
  FCall := nil;
  if (TPJServerCall(Sender).Answer = nil) or not PJReadPeople(TPJServerCall(Sender).Answer, L, V, S) or PJSamePeople(L, FPeople) then Exit;
  FPeople := L; if Find(FAsk) < 0 then FAsk := '';
  ShowList;
end;

procedure TPJPeopleForm.KeyPress_(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_RETURN then begin Key := 0; AddClick(nil); end;
end;

end.
