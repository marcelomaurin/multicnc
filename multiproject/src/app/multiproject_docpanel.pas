unit multiproject_docpanel;

{ A documentacao do projeto na tela (MA07).

  - TPJDocPanel: a folha, no centro (TAIDocView, da CHATGPT).
  - TPJDocSide: a coluna da direita: situacao, o que fazer, conferencias e
    versoes. Uma acao principal por vez.
  - Quem escreve: o programa monta os 12 capitulos na hora; a IA escreve o texto
    de cinco deles, um pedido por capitulo. Capitulo recusado nao para os outros.
    Mudou o projeto enquanto ela escrevia: a resposta se perde. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Controls, StdCtrls, ExtCtrls, Forms, Graphics, aidocversions, aidocview,
  multisuite_controls, multisuite_icons, multiproject_types, multiproject_document, multiproject_dpi, multiproject_lang,
  multiproject_ask, multiproject_pics;

type
  TPJRefEvent = procedure(Sender: TObject; const ARef: string) of object;
  TPJSaveAs = function(var AFile: string): Boolean of object;
  TPJWhere = function: string of object;

  TPJDocSide = class;

  TPJDocPanel = class(TPanel)
  private
    FDoc: TPJProject;
    FAsker: TPJAsker;
    FPics: TPJPicStore;
    FShown: string;                 // o que esta na folha, para nao montar de novo a toa
    FFailed, FQueue: TPJStrings;    // capitulos recusados; capitulos que faltam
    FNow, FContext, FSource: string;
    FComparing: Boolean;
    FReadOnly: Boolean;
    FSaved: string;
    procedure Next;
    procedure ChapterEnd(AOk: Boolean; const AAnswer, AModel: string; ATries: Integer);
    procedure Cancelled(Sender: TObject);
    procedure Picture(Sender: TObject; const ABlock: TAIDocBlock; out APicture: TGraphic);
    procedure NoteClick(Sender: TObject; const AChapter: string);
    procedure TalkClick(Sender: TObject; APiece: Integer);
    procedure OriginClick(Sender: TObject; APiece: Integer);
    procedure Changed;
    function ProjectFile: string;
    function Title(const AChapter: string): string;
    procedure SetReadOnly(AValue: Boolean);
  protected
    procedure VisibleChanged; override;
  public
    View: TAIDocView;
    Side: TPJDocSide;
    OnProjectFile: TPJWhere;
    OnChanged: TNotifyEvent;
    OnTalk, OnOrigin: TPJRefEvent;
    { 'informar', 'lembrar' ou '' para o cartao da vez }
    OnApproval: TPJRefEvent;
    OnSaveAs: TPJSaveAs;
    OnStatus: TPJRefEvent;
    constructor CreateFor(AOwner: TComponent; ADoc: TPJProject; AAsker: TPJAsker);
    destructor Destroy; override;
    procedure ProjectOpened;
    procedure ForgetPictures;
    procedure Rebuild;
    procedure Relabel;
    { monta os capitulos agora; com AAI, a IA escreve os textos que faltam }
    function Write(AAI: Boolean): Boolean;
    procedure WriteTexts;
    procedure Pause;
    function Writing: Boolean;
    { "Escrevendo 6. Como sera construido, 6 de 12" }
    function Progress: string;
    procedure Confirm;
    procedure Compare;
    procedure SaveWord;
    function Who: string;
    { imagens confirmadas que sumiram ou mudaram; '' = nenhuma }
    function LostPictures: string;
    property Comparing: Boolean read FComparing;
    property ReadOnly: Boolean read FReadOnly write SetReadOnly;
  end;

  TPJDocAction = (daConfirm, daWriteAI, daWrite, daTexts, daPause, daInform, daRemind, daApproval, daCompare, daWord);

  TPJDocSide = class(TPanel)
  private
    FPanel: TPJDocPanel;
    FBox: TScrollBox;
    FState, FText, FNote, FApprTitle, FAppr, FApprHist, FCheckTitle, FChecks, FHistTitle, FHist: TLabel;
    FButtons: array[TPJDocAction] of TSuiteButton;
    FLaying: Boolean;
    procedure Click(Sender: TObject);
    procedure AskChanged(Sender: TObject);
    procedure Place;
  protected
    procedure Resize; override;
  public
    Ask: TPJAskPanel;
    constructor CreateFor(AOwner: TComponent; APanel: TPJDocPanel);
    procedure Rebuild;
    function Button(A: TPJDocAction): TSuiteButton;
    function StateText: string;
    function BodyText: string;
    function NoteText: string;
    function ChecksText: string;
    function HistoryText: string;
    { quem aprova, a situacao de cada um e o que ja aconteceu }
    function ApprovalText: string;
  end;

implementation

uses aiconflictlog, aireferencelog, aiapprovallog, multiproject_approval, multiproject_refs, multiproject_projectdoc, multiproject_worddoc;

const
  KEPT = 'O que já foi escrito está guardado.';

function Without(const L: TPJStrings; const S: string): TPJStrings;
var X: string;
begin
  Result := nil;
  for X in L do if X <> S then begin SetLength(Result, Length(Result) + 1); Result[High(Result)] := X; end;
end;

function Has(const L: TPJStrings; const S: string): Boolean;
var X: string;
begin
  Result := False;
  for X in L do if X = S then Exit(True);
end;

{ ---------------- a folha ---------------- }

constructor TPJDocPanel.CreateFor(AOwner: TComponent; ADoc: TPJProject; AAsker: TPJAsker);
begin
  inherited Create(AOwner);
  FDoc := ADoc; FAsker := AAsker;
  BevelOuter := bvNone; Caption := ''; Color := clSuiteSurface;
  FPics := TPJPicStore.Create;
  View := TAIDocView.Create(Self);
  View.Parent := Self; View.Align := alClient; View.Font.Size := 11; View.ScalePct := PJPx(100);
  View.ColorBackground := clSuiteSurface; View.ColorPage := clSuiteCard; View.ColorBorder := clSuiteBorder;
  View.ColorText := clSuiteText; View.ColorMuted := clSuiteMuted; View.ColorLink := clSuitePrimary;
  View.OnPicture := @Picture; View.OnNote := @NoteClick; View.OnTalk := @TalkClick; View.OnOrigin := @OriginClick;
  Side := TPJDocSide.CreateFor(AOwner, Self);
end;

destructor TPJDocPanel.Destroy;
begin
  FPics.Free;
  inherited Destroy;
end;

procedure TPJDocPanel.VisibleChanged;
begin
  inherited VisibleChanged;
  if Visible and (Side <> nil) then Rebuild;
end;

function TPJDocPanel.ProjectFile: string;
begin
  if Assigned(OnProjectFile) then Result := OnProjectFile() else Result := '';
end;

function TPJDocPanel.Who: string;
begin
  Result := Trim(FDoc.Author);
  if Result = '' then Result := PJT('Você');
end;

procedure TPJDocPanel.Changed;
begin
  Rebuild;
  if Assigned(OnChanged) then OnChanged(Self);
end;

procedure TPJDocPanel.SetReadOnly(AValue: Boolean);
begin
  if FReadOnly = AValue then Exit;
  FReadOnly := AValue; Rebuild;
end;

procedure TPJDocPanel.ProjectOpened;
begin
  FQueue := nil; FFailed := nil; FNow := ''; FComparing := False; FSaved := ''; FShown := '';
  View.SetDoc(nil, '', ''); FPics.Clear;
  Side.Ask.Clear;
  Rebuild;
end;

procedure TPJDocPanel.ForgetPictures;
begin
  FShown := ''; View.SetDoc(nil, '', ''); FPics.Clear;
  Rebuild;
end;

procedure TPJDocPanel.Relabel;
begin
  FShown := '';
  Rebuild;
end;

function TPJDocPanel.Title(const AChapter: string): string;
var K: Integer;
begin
  Result := '';
  if FDoc.Docs.Last < 0 then Exit;
  K := AIDocChapterIndex(FDoc.Docs[FDoc.Docs.Last].Chapters, AChapter);
  if K >= 0 then Result := FDoc.Docs[FDoc.Docs.Last].Chapters[K].Title;
end;

function TPJDocPanel.Writing: Boolean;
begin
  Result := FNow <> '';
end;

function TPJDocPanel.Progress: string;
begin
  Result := '';
  if Writing and (FDoc.Docs.Last >= 0) then
    Result := Format(PJT('Escrevendo %s, %d de %d'), [Title(FNow), AIDocChapterIndex(FDoc.Docs[FDoc.Docs.Last].Chapters, FNow) + 1, Length(FDoc.Docs[FDoc.Docs.Last].Chapters)]);
end;

procedure TPJDocPanel.Rebuild;
var V: TAIDocVersion; C: TAIDocChapters; N: Integer; S, Sub, Name_: string;
begin
  if (FDoc = nil) or (Side = nil) then Exit;
  Side.Rebuild;
  if not Visible then Exit;
  View.TalkText := PJT('Falar sobre isto'); View.OriginText := PJT('Ver na conversa');
  Name_ := Trim(FDoc.Name);
  if FDoc.Docs.Last < 0 then
  begin
    FComparing := False;
    if FShown = '-' then Exit;
    FShown := '-';
    View.ClearNotes; View.SetDoc(nil, Name_, PJT('A documentação ainda não foi escrita.'));
    Exit;
  end;
  V := FDoc.Docs[FDoc.Docs.Last];
  if FDoc.Docs.Last < 1 then FComparing := False;
  Sub := PJDocLine(V);
  C := V.Chapters;
  if FComparing then
  begin
    C := AIDocCompare(FDoc.Docs[FDoc.Docs.Last - 1].Chapters, V.Chapters, N);
    if N = 0 then Sub := Format(PJT('Nada mudou no texto desde a versão %d.'), [FDoc.Docs[FDoc.Docs.Last - 1].Number])
    else Sub := Format(PJT('Mudanças desde a versão %d: verde com + entrou; riscado com − saiu.'), [FDoc.Docs[FDoc.Docs.Last - 1].Number]);
  end;
  S := V.Print + '|' + Sub + '|' + Name_ + '|' + BoolToStr(FComparing, '1', '0');
  if S <> FShown then begin FShown := S; View.SetDoc(C, Name_, Sub); end;
  View.ClearNotes;
  if FComparing or (V.State <> adsDraft) then Exit;
  for S in FFailed do
    if FReadOnly or Writing then View.SetNote(S, PJT('Não consegui escrever o texto deste capítulo. O que está nos registros continua aqui.'))
    else View.SetNote(S, PJT('Não consegui escrever o texto deste capítulo. O que está nos registros continua aqui.'), PJT('Tentar este de novo'));
  for S in FQueue do if S <> FNow then View.SetNote(S, PJT('A IA ainda vai escrever este capítulo.'));
  if Writing then View.SetNote(FNow, PJT('Escrevendo este capítulo agora.'));
end;

function TPJDocPanel.Write(AAI: Boolean): Boolean;
var Why: string;
begin
  Result := False;
  if FReadOnly or Writing then Exit;
  Why := PJWriteDoc(FDoc);
  if Why <> '' then begin if Assigned(OnStatus) then OnStatus(Self, Why); Exit; end;
  FFailed := nil; FComparing := False; FSaved := '';
  Result := True;
  Changed;
  if Assigned(OnStatus) then OnStatus(Self, Format(PJT('Documentação escrita: versão %d.'), [FDoc.Docs[FDoc.Docs.Last].Number]));
  if AAI then WriteTexts;
end;

procedure TPJDocPanel.WriteTexts;
begin
  if FReadOnly or Writing or FAsker.Busy or not FDoc.DocCurrent then Exit;
  FFailed := nil; FComparing := False;
  FQueue := PJMissingProse(FDoc);
  Next;
end;

procedure TPJDocPanel.Next;
var Spec: TPJAskSpec;
begin
  FNow := '';
  if Length(FQueue) = 0 then begin Changed; Exit; end;
  { a conversa mudou o projeto no meio: os textos seriam do que nao vale mais }
  if not FDoc.DocCurrent or (FDoc.Docs[FDoc.Docs.Last].State <> adsDraft) or not FAsker.Configured(Spec, Side.Ask, KEPT) then
  begin FQueue := nil; Changed; Exit; end;
  FNow := FQueue[0]; FSource := FDoc.Docs[FDoc.Docs.Last].Source;
  FContext := PJChapterContext(FDoc, FNow);
  Spec.Temperature := 0.2;
  Spec.System := 'Você escreve documentação técnica clara e curta. Gere somente o contrato JSON solicitado.';
  Spec.Prompt := PJChapterPrompt(FDoc, FNow);
  Spec.Context := FContext;
  Spec.Check := @PJCheckChapter;
  FAsker.OnCancelled := @Cancelled;
  if not FAsker.Start(Spec, Side.Ask, 'Escrevendo a documentação', KEPT, @ChapterEnd) then
  begin FNow := ''; FQueue := nil; Side.Ask.Note('Aguardando a resposta'); end;
  Changed;
end;

procedure TPJDocPanel.ChapterEnd(AOk: Boolean; const AAnswer, AModel: string; ATries: Integer);
var L: TPJStrings; Why, C: string; Same: Boolean;
begin
  C := FNow; FNow := '';
  Same := FDoc.DocCurrent and (FDoc.Docs[FDoc.Docs.Last].State = adsDraft) and (FDoc.Docs[FDoc.Docs.Last].Source = FSource);
  if not Same then begin FQueue := nil; Side.Ask.Clear; Changed; Exit; end;
  if AOk and PJParseChapter(AAnswer, L, Why, FContext) and PJApplyChapter(FDoc, C, L) then
  begin
    FQueue := Without(FQueue, C);
    Next;
    Exit;
  end;
  SetLength(FFailed, Length(FFailed) + 1); FFailed[High(FFailed)] := C;
  { texto recusado: os outros seguem. Rede, chave ou limite: para e diz por que }
  if AOk or (Side.Ask.Fault = afContract) then
  begin
    Side.Ask.Clear;
    FQueue := Without(FQueue, C);
    Next;
    Exit;
  end;
  FFailed := Without(FFailed, C); FQueue := nil;
  Changed;
end;

procedure TPJDocPanel.Cancelled(Sender: TObject);
begin
  FNow := ''; FQueue := nil;
  Side.Ask.Clear;
  Changed;
end;

procedure TPJDocPanel.Pause;
begin
  if not Writing then Exit;
  FAsker.Cancel;
  Cancelled(Self);
end;

procedure TPJDocPanel.NoteClick(Sender: TObject; const AChapter: string);
begin
  if FReadOnly or Writing or FAsker.Busy then Exit;
  FFailed := Without(FFailed, AChapter);
  SetLength(FQueue, 1); FQueue[0] := AChapter;
  Next;
end;

procedure TPJDocPanel.TalkClick(Sender: TObject; APiece: Integer);
begin
  { a IA atende um pedido por vez, e a pessoa vem primeiro }
  Pause;
  if Assigned(OnTalk) then OnTalk(Self, Trim(View.PieceText(APiece)));
end;

procedure TPJDocPanel.OriginClick(Sender: TObject; APiece: Integer);
begin
  if Assigned(OnOrigin) then OnOrigin(Self, View.PieceRef(APiece));
end;

procedure TPJDocPanel.Picture(Sender: TObject; const ABlock: TAIDocBlock; out APicture: TGraphic);
var I: Integer;
begin
  APicture := nil;
  for I := 0 to FDoc.Refs.Count - 1 do
    if (FDoc.Refs[I].Location = ABlock.FileName) and (FDoc.Refs[I].Hash = ABlock.Hash) then
    begin
      if FPics.State(FDoc, ProjectFile, I) = rfOk then APicture := FPics.Thumb(FDoc, ProjectFile, I);
      Exit;
    end;
end;

function TPJDocPanel.LostPictures: string;
var I: Integer;
begin
  Result := '';
  for I := 0 to FDoc.Refs.Count - 1 do
    if FDoc.Refs.InUse(I) and (FDoc.Refs[I].Kind = arkImage) and (FPics.State(FDoc, ProjectFile, I) <> rfOk) then
    begin
      if Result <> '' then Result := Result + ', ';
      Result := Result + FDoc.Refs[I].Id;
    end;
end;

procedure TPJDocPanel.Confirm;
var Err: string;
begin
  if FReadOnly or Writing then Exit;
  FFailed := nil; FComparing := False;
  if PJConfirmDoc(FDoc, Who, Err) then begin Side.Ask.Clear; Err := Format(PJT('Documentação confirmada: versão %d.'), [FDoc.Docs[FDoc.Docs.Last].Number]); end;
  Changed;
  if Assigned(OnStatus) then OnStatus(Self, Err);
end;

procedure TPJDocPanel.Compare;
begin
  if FDoc.Docs.Count < 2 then Exit;
  FComparing := not FComparing;
  Rebuild;
end;

procedure TPJDocPanel.SaveWord;
var F, Err: string; N, Missing: Integer;
begin
  if (FDoc.Docs.Last < 0) or not Assigned(OnSaveAs) then Exit;
  N := FDoc.Docs[FDoc.Docs.Last].Number;
  F := PJWordName(FDoc, N);
  if not OnSaveAs(F) then Exit;
  if not PJSaveWord(FDoc, ProjectFile, N, F, Missing, Err) then FSaved := Format(PJT('Não consegui salvar o documento: %s'), [Err])
  else
  begin
    FSaved := Format(PJT('Documento salvo: %s'), [F]);
    if Missing > 0 then FSaved := FSaved + LineEnding + Format(PJT('Imagens que ficaram de fora: %d.'), [Missing]);
  end;
  Rebuild;
  if Assigned(OnStatus) then OnStatus(Self, StringReplace(FSaved, LineEnding, '. ', []));
end;

{ ---------------- a coluna ---------------- }

const
  CAPTIONS: array[TPJDocAction] of string = ('Está certo, confirmar', 'Escrever com a IA', 'Escrever sem a IA',
    'Escrever os textos com a IA', 'Pausar', 'Informar a resposta…', 'Lembrar', 'Cuidar da aprovação', '', 'Salvar em Word');

constructor TPJDocSide.CreateFor(AOwner: TComponent; APanel: TPJDocPanel);
var A: TPJDocAction;

  function Text(ABold, AMuted: Boolean): TLabel;
  begin
    Result := TLabel.Create(Self);
    Result.Parent := FBox; Result.AutoSize := False; Result.WordWrap := True; Result.ShowAccelChar := False;
    if AMuted then Result.Font.Color := clSuiteMuted else Result.Font.Color := clSuiteText;
    if ABold then Result.Font.Style := [fsBold];
  end;

begin
  inherited Create(AOwner);
  FPanel := APanel;
  BevelOuter := bvNone; Caption := ''; Color := clSuiteCard;
  FBox := TScrollBox.Create(Self);
  FBox.Parent := Self; FBox.Align := alClient; FBox.BorderStyle := bsNone; FBox.Color := clSuiteCard;
  FBox.HorzScrollBar.Visible := False; FBox.VertScrollBar.Tracking := True;
  FState := Text(True, False); FText := Text(False, False); FNote := Text(False, True);
  FApprTitle := Text(True, False); FAppr := Text(False, False); FApprHist := Text(False, True);
  FCheckTitle := Text(True, False); FChecks := Text(False, False);
  FHistTitle := Text(True, False); FHist := Text(False, True);
  Ask := TPJAskPanel.Create(Self); Ask.Parent := FBox; Ask.OnChange := @AskChanged;
  for A := Low(A) to High(A) do
  begin
    FButtons[A] := TSuiteButton.Create(Self);
    FButtons[A].Parent := FBox; FButtons[A].Tag := Ord(A); FButtons[A].TabStop := True; FButtons[A].OnClick := @Click;
    if A in [daConfirm, daWriteAI, daInform, daApproval] then FButtons[A].SetLook(sbsSolid, clSuitePrimary) else FButtons[A].SetLook(sbsOutline, clSuitePrimary);
  end;
end;

procedure TPJDocSide.AskChanged(Sender: TObject);
begin
  if FHist <> nil then Place;
end;

procedure TPJDocSide.Click(Sender: TObject);
begin
  case TPJDocAction(TSuiteButton(Sender).Tag) of
    daConfirm: FPanel.Confirm;
    daWriteAI: FPanel.Write(True);
    daWrite: FPanel.Write(False);
    daTexts: FPanel.WriteTexts;
    daPause: FPanel.Pause;
    daInform: if Assigned(FPanel.OnApproval) then FPanel.OnApproval(FPanel, 'informar');
    daRemind: if Assigned(FPanel.OnApproval) then FPanel.OnApproval(FPanel, 'lembrar');
    daApproval: if Assigned(FPanel.OnApproval) then FPanel.OnApproval(FPanel, '');
    daCompare: FPanel.Compare;
    daWord: FPanel.SaveWord;
  end;
end;

procedure TPJDocSide.Rebuild;
var P: TPJProject; V: TAIDocVersion; I: Integer; S, Why: string; Fresh, AI, Free_: Boolean; Spec: TPJAskSpec; A: TPJDocAction; On_: set of TPJDocAction;

  procedure Line(AOk: Boolean; const T: string);
  begin
    if S <> '' then S := S + LineEnding;
    if AOk then S := S + '✓  ' + T else S := S + '•  ' + T;
  end;

begin
  P := FPanel.FDoc; On_ := [];
  AI := PJLoadAskSpec(Spec, Why); Free_ := not FPanel.FReadOnly and not FPanel.Writing;
  Fresh := P.DocCurrent;
  if P.Docs.Last < 0 then FState.Caption := PJT('Ainda não escrita')
  else
  begin
    V := P.Docs[P.Docs.Last];
    FState.Caption := Format(PJT('Versão %d: %s'), [V.Number, PJDocStateText(V.State)]);
    if not Fresh then FState.Caption := Format(PJT('Versão %d: desatualizada'), [V.Number]);
  end;
  FNote.Caption := '';
  if not Fresh then
  begin
    FText.Caption := P.DecisionLock;
    if FText.Caption = '' then FText.Caption := PJT('Este projeto começou sem documentação.');
    if Free_ and (PJDocBlocked(P) = '') then
    begin
      if AI then Include(On_, daWriteAI);
      Include(On_, daWrite);
      if AI then FNote.Caption := Format(PJT('Com a IA, tudo o que está registrado no projeto vai para %s, para ela escrever os textos. Nenhum arquivo é enviado.'), [PJProviderText(Spec.Provider) + ' / ' + PJModelText(Spec)]);
    end;
  end
  else if FPanel.Writing then
  begin
    FText.Caption := FPanel.Progress;
    FNote.Caption := PJT('Pode ir lendo os que já estão prontos.');
    Include(On_, daPause);
  end
  else if V.State = adsDraft then
  begin
    FText.Caption := PJT('Leia com calma. Se algo não estiver como você quer, clique no trecho e fale sobre ele.');
    if Free_ then
    begin
      Include(On_, daConfirm);
      FNote.Caption := Format(PJT('Você confirma que a versão %d descreve o que quer. Isso não é a aprovação.'), [V.Number]);
      if AI and (Length(PJMissingProse(P)) > 0) then Include(On_, daTexts);
    end;
  end
  else
  begin
    FText.Caption := Format(PJT('Versão %d confirmada por %s.'), [V.Number, V.ConfirmedBy]);
    if P.ApprovalLock <> '' then FText.Caption := FText.Caption + LineEnding + P.ApprovalLock;
    if (P.ApprovalLock <> '') and Free_ and (P.DecisionLock = P.ApprovalLock) then
      if P.ApprovalStatus.State = aasWaiting then begin Include(On_, daInform); Include(On_, daRemind); end else Include(On_, daApproval);
    { a etiqueta sai da aprovacao, e diz de que forma ela veio }
    case P.ApprovalStatus.State of
      aasWaiting: FState.Caption := Format(PJT('Versão %d: %s'), [V.Number, PJDocStateText(adsSent)]);
      aasRejected: FState.Caption := Format(PJT('Versão %d: %s'), [V.Number, PJDocStateText(adsRejected)]);
      aasApproved, aasWaived: if P.Mode = pmAssisted then FState.Caption := P.ApprovalText;
    end;
  end;
  { enquanto ninguem escolheu, a secao nem aparece }
  FApprTitle.Caption := ''; FAppr.Caption := ''; FApprHist.Caption := '';
  if (P.Mode = pmAssisted) and not P.Approval.Empty then
  begin
    FApprTitle.Caption := PJT('Aprovação');
    if P.Approval.Rules.Need = aanNeeded then FAppr.Caption := PJApproversText(P, Now) + LineEnding + PJRulesText(P.Approval.Rules);
    FApprHist.Caption := PJApprovalHistory(P);
  end;
  if FPanel.FReadOnly then FNote.Caption := PJT('Este arquivo é só para leitura.');
  if (P.Docs.Last >= 0) and not FPanel.Writing then
  begin
    Include(On_, daWord);
    if P.Docs.Last > 0 then Include(On_, daCompare);
  end;
  S := FPanel.LostPictures;
  if (S <> '') and (P.Docs.Last >= 0) then FNote.Caption := Trim(FNote.Caption + LineEnding + Format(PJT('Imagem fora do lugar: %s. Resolva na conversa.'), [S]));
  if FPanel.FSaved <> '' then FNote.Caption := Trim(FNote.Caption + LineEnding + FPanel.FSaved);
  for A := Low(A) to High(A) do
  begin
    FButtons[A].Caption := PJT(CAPTIONS[A]);
    FButtons[A].Visible := A in On_;
  end;
  if daWriteAI in On_ then FButtons[daWrite].SetLook(sbsOutline, clSuitePrimary) else FButtons[daWrite].SetLook(sbsSolid, clSuitePrimary);
  if P.Docs.Last > 0 then
    if FPanel.FComparing then FButtons[daCompare].Caption := PJT('Voltar à leitura')
    else FButtons[daCompare].Caption := Format(PJT('Comparar com a versão %d'), [P.Docs[P.Docs.Last - 1].Number]);
  FCheckTitle.Caption := PJT('Conferência');
  S := '';
  Line(P.Survey.Confirmed, PJT('Entendimento confirmado'));
  Line(P.Decisions.OpenCount = 0, PJT('Sem dúvidas abertas'));
  Line(P.ConflictLock = '', PJT('Sem contradições'));
  I := P.Feasibility.Current(P.ScopeText);
  if (I >= 0) and (P.FeasibilityLock = '') then Line(True, Format(PJT('Dá para fazer (%s)'), [P.Feasibility[I].Id])) else Line(False, PJT('Viabilidade'));
  Line(Fresh and (V.State <> adsDraft), PJT('Documentação confirmada'));
  FChecks.Caption := S;
  FHistTitle.Caption := PJT('Histórico de versões');
  S := '';
  for I := P.Docs.Last downto Max(0, P.Docs.Last - 9) do
  begin
    if S <> '' then S := S + LineEnding;
    S := S + Format(PJT('Versão %d: %s'), [P.Docs[I].Number, PJDocStateText(P.Docs[I].State)]) + ', ' + FormatDateTime('dd"/"mm"/"yyyy', P.Docs[I].CreatedAt);
  end;
  FHist.Caption := S; FHistTitle.Visible := S <> ''; FHist.Visible := S <> '';
  Place;
end;

procedure TPJDocSide.Resize;
begin
  inherited Resize;
  if FHist <> nil then Place;
end;

procedure TPJDocSide.Place;
var Y, W, X, H: Integer; Bmp: TBitmap; A: TPJDocAction;

  procedure Put(L: TLabel; AGap: Integer);
  begin
    if (L.Caption = '') or not L.Visible then begin L.SetBounds(X, Y, W, 0); Exit; end;
    Bmp.Canvas.Font.Assign(L.Font);
    H := PJTextRect(Bmp.Canvas, L.Caption, W).Bottom + PJPx(2);
    L.SetBounds(X, Y, W, H); Inc(Y, H + PJPx(AGap));
  end;

begin
  if FLaying then Exit;
  FLaying := True;
  Bmp := TBitmap.Create;
  try
    Bmp.SetSize(4, 4);
    X := PJPx(16); W := Max(PJPx(120), Width - PJPx(36)); Y := PJPx(14) - FBox.VertScrollBar.Position;
    Put(FState, 6); Put(FText, 10);
    if Ask.Visible then begin Ask.Width := W; H := Ask.WantedHeight; Ask.SetBounds(X, Y, W, H); Inc(Y, H + PJPx(10)); end;
    for A := Low(A) to High(A) do
      if FButtons[A].Visible then begin FButtons[A].SetBounds(X, Y, W, PJPx(34)); Inc(Y, PJPx(42)); end;
    Inc(Y, PJPx(4)); Put(FNote, 14);
    Put(FApprTitle, 6); Put(FAppr, 8); Put(FApprHist, 14);
    Put(FCheckTitle, 6); Put(FChecks, 14); Put(FHistTitle, 6); Put(FHist, 14);
  finally
    Bmp.Free; FLaying := False;
  end;
end;

function TPJDocSide.Button(A: TPJDocAction): TSuiteButton;
begin
  Result := FButtons[A];
end;

function TPJDocSide.StateText: string;
begin
  Result := FState.Caption;
end;

function TPJDocSide.BodyText: string;
begin
  Result := FText.Caption;
end;

function TPJDocSide.NoteText: string;
begin
  Result := FNote.Caption;
end;

function TPJDocSide.ChecksText: string;
begin
  Result := FChecks.Caption;
end;

function TPJDocSide.ApprovalText: string;
begin
  Result := FAppr.Caption + LineEnding + FApprHist.Caption;
end;

function TPJDocSide.HistoryText: string;
begin
  Result := FHist.Caption;
end;

end.
