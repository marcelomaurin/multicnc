unit multiproject_chat;

{ A conversa com o analista dentro da janela (MA02): a ponte entre o projeto e
  o componente TAIChatView. O mesmo painel fica no centro ou ao lado; a rolagem,
  o rascunho e a espera vao junto.

  A lista de falas e sempre montada do estado atual (BuildItems): desfazer,
  abrir arquivo e trocar de idioma mostram o certo sem codigo proprio. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, DateUtils, IniFiles, Forms, Controls, StdCtrls, ExtCtrls, Graphics, Types, LCLType, LCLIntf, Clipbrd, Dialogs, LazUTF8,
  aichatview, aichattranscript, aisurvey, aireferencelog, aidecisionlog, aifeasibilitylog, aillmproviders, multisuite_controls, multisuite_icons, multisuite_paths,
  multiproject_types, multiproject_document, multiproject_survey, multiproject_analyst, multiproject_feasibility, multiproject_ask, multiproject_refs, multiproject_conflicts, multiproject_projectdoc, multiproject_resources, multiproject_phase, multiproject_execute, multiproject_kinds, multiproject_approvaltalk, multiproject_sheetpanel, multiproject_revpanel, multiproject_agentcards, multiproject_approvalsync, aiapprovallog, aisha256, aidocversions, aiconflictlog, multiproject_pics, multiproject_draw, aibackgroundask, aiimageproviders, multiproject_dpi, multiproject_lang, multiproject_log;

const
  PJ_MAX_ATTACH = 3;

type
  { o arquivo do projeto aberto; '' = ainda nao salvo }
  TPJFileOf = function: string of object;
  { resposta pronta, para teste }
  TPJChatReply = function(const AText: string; out AReply: TPJAnalystReply; out AReason: string): Boolean of object;

  { ponto de cor num botao: espera a pessoa }
  TPJDot = class(TCustomControl)
  protected
    procedure Paint; override;
  end;

  TPJChatPanel = class(TPanel)
  private
    FDoc: TPJProject;
    FAsker: TPJAsker;
    FState: TPJAskPanel;            // nunca aparece: guarda espera e falha
    FBottom, FQuick: TPanel;
    FReadOnlyLabel, FKeysLabel: TLabel;
    FQuickButtons: array[0..3] of TSuiteButton;
    FExamples: Boolean;
    FReply: TPJAnalystReply;
    FObjectiveUsed, FDoubtsUsed: Boolean;
    FWaiting: TPJSurveyUpdates;     // anotacoes que esperam o sim
    FContext: string;               // falas e assuntos que foram com o pedido
    FAnswering, FProposal: string;  // duvida sendo respondida e o texto que espera o Registrar
    FChosen: string;                // duvida escolhida na lista da etapa 6
    FNewDoubt: Boolean;             // escrevendo uma duvida nova
    FNewRef: string;
    FConflictNote: Boolean;         // escrevendo por que nao e problema
    FReading: string;               // conjunto que a IA esta lendo, ou que ja falhou nesta sessao
    FOpinionEdit: Boolean;          // escrevendo por que da para fazer
    FDraft4: TPJFeasibilityDraft;   // parecer da IA que espera a pessoa
    FDraftScope: string;            // o escopo que ele avaliou; '' = nenhum
    FStrip: TPanel;                 // duvida aberta, sempre a vista
    FStripLabel: TLabel;
    FTopic: string;                 // assunto aberto pelo painel
    FShowAll: Boolean;              // resumo pedido, mesmo ja confirmado
    FEditing, FDraft: string;       // assunto sendo corrigido e o rascunho guardado
    FEditLabel: TLabel;
    FPending: string;               // enviada, sem resposta ainda
    FConsentWait: Boolean;          // esperando o sim para enviar
    FNeedConfig: Boolean;
    FResume: string;
    FShown: Integer;                // falas mostradas, contando do fim
    FNarrow, FBuilding, FLaying: Boolean;
    FReadOnlyReason, FNoteConsent, FConsentGiven: string;
    { imagens e referencias (MA05) }
    FPics: TPJPicStore;
    FAttached: array of record FileName, Title: string; Thumb: TBitmap; end;
    FAttachPics: array[0..PJ_MAX_ATTACH - 1] of TImage;
    FAttachDrops: array[0..PJ_MAX_ATTACH - 1] of TSuiteButton;
    FRefId, FRefText: string;       // referencia que espera, e o que vai ser guardado dela
    FRefMode: (rmNone, rmNote, rmLike);  // o campo esta com o que vale dela, ou com a diferenca
    FGallery: Boolean;
    FDraw: TAIBackgroundAsk;        // desenho das opcoes
    FDrawFailed: Boolean;           // a falha na tela e do desenho
    FTalk: TPJApprovalTalk;         // aprovacao (MA08)
    FSheetLabel: string;            // o que as fichas perguntam (MA09)
    FSheetEnd: TPJSheetEvent;
    FToAnalyst: Boolean;            // esta fala vai para a IA, mesmo falando de aprovacao
    procedure StateChanged(Sender: TObject);
    procedure AskEnd(AOk: Boolean; const AAnswer, AModel: string; ATries: Integer);
    procedure AskCancelled(Sender: TObject);
    procedure ViewButton(Sender: TObject; AItem, AButton: Integer);
    procedure ViewLink(Sender: TObject; AItem: Integer);
    procedure QuickClick(Sender: TObject);
    procedure InputKey(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure InputChange(Sender: TObject);
    procedure GiveBack;
    procedure Go;
    procedure Finish(AOk: Boolean; const AReply: TPJAnalystReply; const AReason: string);
    procedure DecideUpdate(AIndex: Integer; AUse: Boolean);
    procedure ConfirmClick;
    procedure ShowSource(const AItem: string);
    function UnderstandingText: string;
    procedure UseObjective;
    procedure UseDoubts;
    function FirstDoubt: Integer;
    procedure StripClick(Sender: TObject);
    procedure LayoutStrip;
    procedure AskFeasibility;
    procedure FeasibilityEnd(AOk: Boolean; const AAnswer, AModel: string; ATries: Integer);
    procedure RecordOpinion(AVerdict: TAIFeasibility; const AReasons: string);
    procedure RegisterAnswer;
    procedure SendText(const AText: string);
    function Who: string;
    function Alternatives: TPJStrings;
    { faz o que o cartao da aprovacao pediu }
    procedure ApprovalWish(AWish: TPJApprovalWish);
    procedure LayoutBottom;
    function ProjectFile: string;
    function RefPicture(I: Integer; const ACaption: string): TAIChatImage;
    { as opcoes que esperam a escolha; vazia = a primeira que espera e avulsa }
    function OpenChoice: TPJIntArray;
    function BrokenRef: Integer;
    procedure DropAttachments;
    procedure DetachClick(Sender: TObject);
    procedure AttachClick(Sender: TObject);
    procedure GalleryClick(Sender: TObject);
    function PasteImage: Boolean;
    function SendAttached: Boolean;
    function PickOption(const AText: string): Boolean;
    procedure RefDecide(AState: TAIReferenceState; const ANote: string);
    procedure Choose(AOption: Integer; const AChange: string);
    procedure RejectAll;
    procedure RefButton(const S: string);
    procedure ChoiceButton(AButton: Integer);
    procedure BrokenButton(AButton: Integer);
    { desenhar as opcoes: so no clique, porque cobra por imagem }
    function CanDraw(out ASpec: TPJAskSpec): Boolean;
    procedure DrawOptions;
    procedure DrawDone(Sender: TObject; AOk: Boolean; const AAnswer, AReason: string; ATries: Integer);
    procedure DrawCancel(Sender: TObject);
    { decidiu antes de o desenho chegar }
    procedure StopDraw;
    { contradicao da vez; -1 se nao ha ou se ainda nao e hora de mostrar }
    function ShownConflict: Integer;
    procedure ConflictButton(const S: string);
    { a IA procura o que as contas nao veem: uma vez por conjunto, com tudo respondido }
    procedure MaybeRead;
    procedure ReadEnd(AOk: Boolean; const AAnswer, AModel: string; ATries: Integer);
    procedure EditRef(const AText: string; ALike: Boolean);
    { conta ao analista, se houver IA; sem IA a decisao ja esta guardada }
    procedure Tell(const AText: string);
    procedure ViewImage(Sender: TObject; AItem, AImage: Integer);
    procedure ViewerClosed(Sender: TObject);
    procedure SetReadOnlyReason(const AValue: string);
    function BuildItems: TAIChatItems;
    function HasConsent(const ASpec: TPJAskSpec): Boolean;
    function CanChain(out ASpec: TPJAskSpec): Boolean;
    procedure MaybeAssess;
    procedure TalkDoubt(const AText: string);
    function StepCard: Integer;
    function IsChoice(AItem: Integer): Boolean;
    function HearGo: Boolean;
    procedure ShowSummary(AForce: Boolean);
    procedure ExecPress(const ACaption: string);
    procedure GiveConsent(const ASpec: TPJAskSpec);
  protected
    procedure Resize; override;
  public
    View: TAIChatView;
    Input: TMemo;
    SendButton, StripButton, AttachButton, GalleryButton: TSuiteButton;
    Viewer: TPJImageViewer;
    OnProjectFile: TPJFileOf;
    OnReply: TPJChatReply;
    OnChanged: TNotifyEvent;        // o projeto mudou pela conversa
    OnConfigure: TNotifyEvent;
    OnWriteDoc: procedure(AAI: Boolean) of object;
    OnReadDoc: TNotifyEvent;
    OnSaveWord: TNotifyEvent;       // o Word da versao, para enviar a quem aprova
    OnOpenTask: TPJSheetEvent;      // a pagina da tarefa
    OnPrepare: TNotifyEvent;        // aprovado: preparar as tarefas
    Sheets: TPJSheetPanel;          // cartao das tarefas e fichas
    Review: TPJReviewPanel;         // cartao da revisao
    Sync: TPJApprovalSync;          // aprovar pelo sistema (MA12)
    Agents: TPJAgentCards;          // cartoes dos programas trabalhando (MA11)
    OnProof: function(out AFile: string): Boolean of object;   // comprovante, para teste
    constructor CreateFor(AOwner: TComponent; ADoc: TPJProject; AAsker: TPJAsker);
    destructor Destroy; override;
    { poe a imagem no campo, para ir com a proxima mensagem }
    function Attach(const AFile, ATitle: string): Boolean;
    function AttachCount: Integer;
    { arquivos soltos na janela }
    procedure DropFiles(const AFiles: array of string);
    { o arquivo mudou de lugar: outra janela, imagem localizada }
    procedure ForgetPictures;
    { outro projeto na tela }
    procedure ProjectOpened;
    { remonta a conversa sem mexer na rolagem nem no rascunho }
    procedure Rebuild;
    procedure Relabel;
    procedure Send;
    procedure SendClick(Sender: TObject);
    procedure FocusInput;
    { o assistente: faz o proximo passo, ou mostra o cartao que espera uma escolha }
    procedure Advance;
    procedure GoToStep;
    { o que o Avancar faz agora, ou o que falta para avancar }
    function NextText: string;
    function Working: Boolean;
    { da para seguir para o proximo passo com a IA, sem outra pergunta }
    function CanGoOn: Boolean;
    { escrever ou corrigir a resposta de um assunto, no proprio campo }
    procedure EditItem(const AItem: string);
    procedure CancelEdit;
    { pergunta das fichas, respondida no proprio campo }
    procedure AskSheet(const ALabel, AText: string; AEnd: TPJSheetEvent);
    { leva a conversa para um assunto: cartao com o que da para fazer }
    procedure ShowTopic(const AItem: string);
    { mostra o resumo do que foi entendido }
    procedure ShowUnderstanding;
    { leva ao cartao que resolve o que esta parando o projeto }
    procedure GoToLock;
    { trecho da documentacao no campo, para falar sobre ele }
    procedure Quote(const AText: string);
    { informar a resposta de quem aprova, ou gerar o lembrete }
    procedure InformApproval;
    procedure RemindApproval;
    { de onde veio: assunto, RQ-01, RF-01 ou D-0001 }
    procedure ShowOrigin(const ARef: string);
    { responder uma duvida no proprio campo }
    procedure AnswerDoubt(const AId: string);
    { escrever uma duvida nova, ligada ou nao a uma tarefa }
    procedure NewDoubt(const ARef: string);
    { mostra na conversa uma duvida, aberta ou respondida }
    procedure ShowDoubt(const AId: string);
    { parecer pronto da IA, para teste }
    procedure ShowDraft(const ADraft: TPJFeasibilityDraft);
    { resposta do analista com propostas, sem acrescentar fala }
    procedure ShowReply(const AReply: TPJAnalystReply);
    { a vez e da pessoa }
    function WaitsPerson: Boolean;
    function CancelWait: Boolean;
    { atalhos de resposta visiveis }
    function QuickCaption(I: Integer): string;
    procedure QuickPress(I: Integer);
    { atalho e botao so de texto }
    function IsQuick(AButton: TControl): Boolean;
    { o que o campo esta perguntando; '' = fala comum }
    function EditingLabel: string;
    property ReadOnlyReason: string read FReadOnlyReason write SetReadOnlyReason;
    property Pending: string read FPending;
    property Editing: string read FEditing;
    property State: TPJAskPanel read FState;
  end;

{ lembrancas deste computador, fora do projeto }
function PJLocalInt(const AKey: string; ADefault: Integer): Integer;
procedure PJSetLocalInt(const AKey: string; AValue: Integer);

implementation

const
  WELCOME = 'Conte o que você quer construir, do jeito que vier. Eu vou perguntando o que faltar, e nada será produzido antes de você confirmar.';
  KEPT = 'Sua mensagem está guardada.';
  STAGE_CARDS: array[0..10] of string = ('entendimento', 'fechar', 'avaliar', 'parecer', 'documentar', 'documento', 'aprovar', 'preparar', 'fichas', 'executar', 'finalizar');
  EXAMPLES: array[0..2] of string = ('Um suporte para…', 'Uma máquina que…', 'Quero consertar…');
  PAGE = 60;
  INPUT_LINES = 6;

function LocalFile: string;
begin
  Result := SuiteConfigDir + 'multiproject_tela.ini';
end;

function ReadLocal(const ASection, AKey, ADefault: string): string;
begin
  Result := ADefault;
  try
    if FileExists(LocalFile) then
      with TIniFile.Create(LocalFile) do try Result := ReadString(ASection, AKey, ADefault); finally Free; end;
  except
    Result := ADefault;       { lembranca de conforto: nunca atrapalha }
  end;
end;

procedure WriteLocal(const ASection, AKey, AValue: string);
begin
  try
    ForceDirectories(ExtractFileDir(LocalFile));
    with TIniFile.Create(LocalFile) do try WriteString(ASection, AKey, AValue); finally Free; end;
  except
    { sem lugar para gravar: vale so nesta sessao }
  end;
end;

function PJLocalInt(const AKey: string; ADefault: Integer): Integer;
begin
  Result := StrToIntDef(ReadLocal('Tela', AKey, ''), ADefault);
end;

procedure PJSetLocalInt(const AKey: string; AValue: Integer);
begin
  WriteLocal('Tela', AKey, IntToStr(AValue));
end;

{ ---------------- TPJDot ---------------- }

procedure TPJDot.Paint;
begin
  Canvas.Brush.Color := Color; Canvas.FillRect(ClientRect);
  Canvas.Brush.Color := clSuiteWarning; Canvas.Pen.Color := clSuiteWarning;
  Canvas.Ellipse(0, 0, Width, Height);
end;

{ ---------------- montagem ---------------- }

constructor TPJChatPanel.CreateFor(AOwner: TComponent; ADoc: TPJProject; AAsker: TPJAsker);
var I: Integer;
begin
  inherited Create(AOwner);
  FDoc := ADoc; FAsker := AAsker; FShown := PAGE;
  BevelOuter := bvNone; Caption := ''; Color := clSuiteSurface;
  FState := TPJAskPanel.Create(Self);
  FState.HideWhenIdle := False;
  View := TAIChatView.Create(Self);
  View.Parent := Self; View.Align := alClient;
  View.ColorBackground := clSuiteSurface; View.ColorCard := clSuiteCard; View.ColorBorder := clSuiteBorder;
  View.ColorText := clSuiteText; View.ColorMuted := clSuiteMuted; View.ColorUser := clSuitePrimary;
  View.ColorLink := clSuitePrimary; View.ColorDanger := clSuiteDanger;
  View.ScalePct := PJPx(100);
  View.OnButton := @ViewButton; View.OnLink := @ViewLink; View.OnImage := @ViewImage;
  FPics := TPJPicStore.Create;
  FTalk := TPJApprovalTalk.Create(ADoc);
  FDraw := TAIBackgroundAsk.Create(Self); FDraw.OnDone := @DrawDone;
  FStrip := TPanel.Create(Self);
  FStrip.Parent := Self; FStrip.Align := alTop; FStrip.BevelOuter := bvNone; FStrip.Color := $00E1F0FE; FStrip.Visible := False;
  FStripLabel := TLabel.Create(Self); FStripLabel.Parent := FStrip; FStripLabel.AutoSize := False; FStripLabel.WordWrap := True;
  FStripLabel.Font.Color := clSuiteText;
  StripButton := TSuiteButton.Create(Self); StripButton.Parent := FStrip; StripButton.SetLook(sbsSoft, clSuiteWarning);
  StripButton.Caption := ''; StripButton.OnClick := @StripClick; StripButton.TabStop := True;
  FBottom := TPanel.Create(Self);
  FBottom.Parent := Self; FBottom.Align := alBottom; FBottom.BevelOuter := bvNone; FBottom.Color := clSuiteSurface;
  FQuick := TPanel.Create(Self);
  FQuick.Parent := FBottom; FQuick.BevelOuter := bvNone; FQuick.Color := clSuiteSurface;
  for I := 0 to High(FQuickButtons) do
  begin
    FQuickButtons[I] := TSuiteButton.Create(Self);
    FQuickButtons[I].Parent := FQuick; FQuickButtons[I].Tag := I; FQuickButtons[I].OnClick := @QuickClick;
    FQuickButtons[I].SetLook(sbsSoft, clSuitePrimary); FQuickButtons[I].TabStop := True;
    FQuickButtons[I].Visible := False;
  end;
  Input := TMemo.Create(Self);
  Input.Parent := FBottom; Input.ScrollBars := ssAutoVertical; Input.WordWrap := True;
  Input.OnKeyDown := @InputKey; Input.OnChange := @InputChange;
  SendButton := TSuiteButton.Create(Self);
  SendButton.Parent := FBottom; SendButton.SetLook(sbsSolid, clSuitePrimary, sikSend); SendButton.OnClick := @SendClick;
  SendButton.TabStop := True;
  for I := 0 to PJ_MAX_ATTACH - 1 do
  begin
    FAttachPics[I] := TImage.Create(Self); FAttachPics[I].Parent := FBottom; FAttachPics[I].Proportional := True;
    FAttachPics[I].Stretch := True; FAttachPics[I].Center := True; FAttachPics[I].Visible := False;
    FAttachDrops[I] := TSuiteButton.Create(Self); FAttachDrops[I].Parent := FBottom; FAttachDrops[I].Tag := I;
    FAttachDrops[I].SetLook(sbsSoft, clSuitePrimary); FAttachDrops[I].OnClick := @DetachClick; FAttachDrops[I].TabStop := True;
    FAttachDrops[I].Visible := False;
  end;
  AttachButton := TSuiteButton.Create(Self); AttachButton.Parent := FBottom; AttachButton.SetLook(sbsSoft, clSuitePrimary, sikImage);
  AttachButton.OnClick := @AttachClick; AttachButton.TabStop := True; AttachButton.ShowHint := True;
  GalleryButton := TSuiteButton.Create(Self); GalleryButton.Parent := FBottom; GalleryButton.SetLook(sbsSoft, clSuitePrimary, sikEye);
  GalleryButton.OnClick := @GalleryClick; GalleryButton.TabStop := True; GalleryButton.Visible := False;
  Viewer := TPJImageViewer.Create(Self); Viewer.Parent := Self; Viewer.OnClosed := @ViewerClosed;
  FKeysLabel := TLabel.Create(Self);
  FKeysLabel.AutoSize := False;
  FKeysLabel.Parent := FBottom; FKeysLabel.Font.Color := clSuiteMuted; FKeysLabel.Font.Size := 9;
  FEditLabel := TLabel.Create(Self);
  FEditLabel.Parent := FBottom; FEditLabel.AutoSize := False; FEditLabel.WordWrap := True;
  FEditLabel.Font.Color := clSuitePrimary; FEditLabel.Font.Style := [fsBold];
  FReadOnlyLabel := TLabel.Create(Self);
  FReadOnlyLabel.Parent := FBottom; FReadOnlyLabel.AutoSize := False; FReadOnlyLabel.WordWrap := True;
  FReadOnlyLabel.Font.Color := clSuiteMuted; FReadOnlyLabel.Visible := False;
  Relabel;
  FState.OnChange := @StateChanged;
end;

destructor TPJChatPanel.Destroy;
begin
  DropAttachments;
  FTalk.Free;
  FPics.Free;
  inherited Destroy;
end;

procedure TPJChatPanel.Relabel;
begin
  AttachButton.Caption := PJT('Imagem');
  AttachButton.Hint := PJT('Escolher uma imagem. Também dá para colar (Ctrl+V) ou arrastar para a janela');
  FKeysLabel.Caption := PJT('Enter envia, Shift+Enter pula linha');
  FReadOnlyLabel.Caption := PJT(FReadOnlyReason);
  View.NewText := PJT('Nova mensagem');
  FState.Relabel;
  Rebuild;
end;

procedure TPJChatPanel.SetReadOnlyReason(const AValue: string);
begin
  if FReadOnlyReason = AValue then Exit;
  FReadOnlyReason := AValue;
  FReadOnlyLabel.Caption := PJT(AValue);
  Rebuild;
end;

procedure TPJChatPanel.Resize;
begin
  inherited Resize;
  if FReadOnlyLabel <> nil then begin LayoutBottom; LayoutStrip; end;
  if Viewer <> nil then Viewer.SetBounds(0, 0, ClientWidth, ClientHeight);
end;

{ campo de 2 a 6 linhas; no painel estreito o Enviar vai para baixo }
procedure TPJChatPanel.LayoutBottom;
var W, M, X, Y, I, H, BW, SW, Lines: Integer; Bmp: TBitmap; S: string; R: TRect;
begin
  if FLaying or (ClientWidth < 40) then Exit;
  FLaying := True;
  try
    FNarrow := ClientWidth < PJPx(480);
    if FNarrow then M := PJPx(10) else M := PJPx(16);
    W := ClientWidth - 2 * M; Y := PJPx(6);
    FReadOnlyLabel.Visible := FReadOnlyReason <> '';
    Input.Visible := FReadOnlyReason = ''; SendButton.Visible := Input.Visible; FKeysLabel.Visible := Input.Visible;
    AttachButton.Visible := Input.Visible;
    GalleryButton.Visible := Input.Visible and (FDoc.Refs.Count > 0);
    if FReadOnlyReason <> '' then for I := 0 to PJ_MAX_ATTACH - 1 do begin FAttachPics[I].Visible := False; FAttachDrops[I].Visible := False; end;
    if FReadOnlyReason <> '' then
    begin
      FQuick.Visible := False;
      FReadOnlyLabel.SetBounds(M, Y, W, PJPx(56));
      FBottom.Height := PJPx(68);
      Exit;
    end;
    { atalhos, quebrando linha }
    X := 0; H := 0;
    for I := 0 to High(FQuickButtons) do
      if FQuickButtons[I].Caption <> '' then
      begin
        BW := Min(W, PJButtonNeeds(FQuickButtons[I], False) + PJPx(8));
        if (X > 0) and (X + BW > W) then begin X := 0; Inc(H, PJPx(40)); end;
        FQuickButtons[I].SetBounds(X, H, BW, PJPx(34));
        FQuickButtons[I].Visible := True;
        Inc(X, BW + PJPx(8));
      end
      else FQuickButtons[I].Visible := False;
    if X > 0 then Inc(H, PJPx(40));
    FQuick.Visible := H > 0;
    FQuick.SetBounds(M, Y, W, H);
    Inc(Y, H);
    FEditLabel.Visible := FEditing <> '';
    if FEditLabel.Visible then
    begin
      if FEditing = 'aprovacao' then FEditLabel.Caption := FTalk.Asking
      else if FEditing = 'ficha' then FEditLabel.Caption := FSheetLabel
      else if FNewDoubt then FEditLabel.Caption := PJT('Qual é a dúvida?')
      else if FConflictNote then FEditLabel.Caption := PJT('Por que não é problema?')
      else if FOpinionEdit then FEditLabel.Caption := PJT('Por que dá para fazer?')
      else if FRefMode = rmNote then FEditLabel.Caption := PJT('O que vale nela?')
      else if FRefMode = rmLike then FEditLabel.Caption := PJT('Parecido com qual, e o que muda?')
      else if FAnswering <> '' then FEditLabel.Caption := Format(PJT('Sua resposta para: %s'), [FAnswering])
      else FEditLabel.Caption := Format(PJT('Sua resposta para: %s'), [PJTopicText(FDoc.Survey[FDoc.Survey.IndexOf(FEditing)])]);
      FEditLabel.SetBounds(M, Y, W, PJPx(36));
      Inc(Y, PJPx(38));
    end
    else FEditLabel.Caption := '';
    { imagens que vao com a mensagem }
    X := M; H := Length(FAttached);
    for I := 0 to PJ_MAX_ATTACH - 1 do
    begin
      FAttachPics[I].Visible := I < H; FAttachDrops[I].Visible := I < H;
      if I >= H then begin FAttachDrops[I].Caption := ''; FAttachDrops[I].Hint := ''; Continue; end;
      FAttachDrops[I].Caption := '✕ ' + FAttached[I].Title;
      BW := (W - PJPx(8) * (H - 1)) div H;
      FAttachPics[I].SetBounds(X, Y, PJPx(44), PJPx(44));
      { nome comprido e cortado; inteiro na dica }
      while (PJButtonNeeds(FAttachDrops[I], False) + PJPx(8) > BW - PJPx(50)) and (UTF8Length(FAttachDrops[I].Caption) > 4) do
        FAttachDrops[I].Caption := UTF8Copy(FAttachDrops[I].Caption, 1, UTF8Length(FAttachDrops[I].Caption) - 2) + '…';
      FAttachDrops[I].Hint := Format(PJT('Tirar %s'), [FAttached[I].Title]); FAttachDrops[I].ShowHint := True;
      FAttachDrops[I].SetBounds(X + PJPx(50), Y + PJPx(7), Min(BW - PJPx(50), PJButtonNeeds(FAttachDrops[I], False) + PJPx(8)), PJPx(30));
      Inc(X, BW + PJPx(8));
    end;
    if H > 0 then Inc(Y, PJPx(50));
    { altura do campo pelo texto }
    { cada controle recebe a medida uma vez so: medida provisoria faz a LCL acusar laco }
    SW := PJButtonNeeds(SendButton, True) + PJPx(12);
    Bmp := TBitmap.Create;
    try
      Bmp.SetSize(4, 4); Bmp.Canvas.Font.Assign(Input.Font);
      if Bmp.Canvas.Font.Size = 0 then Bmp.Canvas.Font.Size := 10;
      I := W - PJPx(24);
      if not FNarrow then Dec(I, SW + PJPx(8));
      R := PJTextRect(Bmp.Canvas, Input.Text + ' ', Max(PJPx(80), I));
      Lines := EnsureRange(R.Bottom div Max(1, Bmp.Canvas.TextHeight('Ág')), 2, INPUT_LINES);
      H := Lines * Bmp.Canvas.TextHeight('Ág') + PJPx(14);
    finally
      Bmp.Free;
    end;
    if FNarrow then
    begin
      Input.SetBounds(M, Y, W, H);
      Inc(Y, H + PJPx(6));
      SendButton.SetBounds(M, Y, W, PJPx(34));
      Inc(Y, PJPx(34 + 6));
    end
    else
    begin
      SendButton.SetBounds(M + W - SW, Y, SW, H);
      Input.SetBounds(M, Y, W - SW - PJPx(8), H);
      Inc(Y, H + PJPx(4));
    end;
    { a direita: imagem e as ja mostradas; o lembrete das teclas fica com o que sobrar }
    X := M + W;
    GalleryButton.Caption := Format(PJT('Ver imagens (%d)'), [FDoc.Refs.Count]);
    if GalleryButton.Visible then
    begin
      BW := PJButtonNeeds(GalleryButton, True) + PJPx(8);
      GalleryButton.SetBounds(X - BW, Y, BW, PJPx(28)); Dec(X, BW + PJPx(8));
    end;
    BW := PJButtonNeeds(AttachButton, True) + PJPx(8);
    AttachButton.SetBounds(X - BW, Y, BW, PJPx(28)); Dec(X, BW + PJPx(8));
    { esconder o rotulo a cada medida faria a tela se rearrumar sem parar: some so o texto }
    S := PJT('Enter envia, Shift+Enter pula linha');
    if FBottom.HandleAllocated and (X - M < FKeysLabel.Canvas.TextWidth(S)) then S := '';
    if FKeysLabel.Caption <> S then FKeysLabel.Caption := S;
    FKeysLabel.SetBounds(M, Y + PJPx(5), Max(1, X - M), PJPx(18));
    Inc(Y, PJPx(34));
    FBottom.Height := Y;
  finally
    FLaying := False;
  end;
end;

{ ---------------- a lista ---------------- }

function DayCaption(D: TDateTime): string;
begin
  if Trunc(D) = Date then Result := PJT('Hoje')
  else if Trunc(D) = Date - 1 then Result := PJT('Ontem')
  else Result := FormatDateTime('dd"/"mm"/"yyyy', D);
end;

function Asks(const S: string): Boolean;
begin
  Result := (Pos('?', S) > 0) or (Pos('？', S) > 0) or (Pos('؟', S) > 0);
end;

function Bullets(const A: TPJStrings): string;
var I: Integer;
begin
  Result := '';
  for I := 0 to High(A) do Result := Result + LineEnding + '• ' + A[I];
  Result := Trim(Result);
end;

function AnswerText(const X: TAISurveyItem): string;
begin
  case X.State of
    assEstimated: Result := Format(PJT('%s (estimativa: %s)'), [X.Value, X.Basis]);
    assNotApplicable: Result := Format(PJT('não se aplica (%s)'), [X.Basis]);
    else Result := X.Value;
  end;
end;

function UpdateText(const U: TPJSurveyUpdate): string;
begin
  if U.State = assNotApplicable then Result := Format(PJT('não se aplica (%s)'), [U.Basis]) else Result := U.Value;
end;

function TPJChatPanel.UnderstandingText: string;
var G: TPJTopic; I, N: Integer; T, Mine, Off: string;
begin
  { primeiro o pedido inteiro; depois o que a pessoa disse, o que o analista
    escolheu por ela e, numa linha so, o que nao entra }
  Result := ''; Mine := ''; Off := ''; N := 0;
  I := FDoc.Survey.IndexOf(PJ_RESULT);
  if (I >= 0) and FDoc.Survey.Resolved(I) then Result := '**' + FDoc.Survey[I].Value + '**';
  for G in PJ_GROUPS do
  begin
    T := '';
    for I := 0 to FDoc.Survey.Count - 1 do
    begin
      if (FDoc.Survey[I].Group <> G.Id) or (FDoc.Survey[I].Id = PJ_RESULT) then Continue;
      case FDoc.Survey[I].State of
        assEstimated: Mine := Mine + LineEnding + '• ' + PJTopicText(FDoc.Survey[I]) + ': ' + AnswerText(FDoc.Survey[I]);
        assNotApplicable: if PJNotAsked(FDoc.Survey[I]) then Inc(N) else begin if Off <> '' then Off := Off + ', '; Off := Off + PJTopicText(FDoc.Survey[I]); end;
        else T := T + LineEnding + '• ' + PJTopicText(FDoc.Survey[I]) + ': ' + AnswerText(FDoc.Survey[I]);
      end;
    end;
    if T <> '' then Result := Result + LineEnding + LineEnding + PJGroupText(G.Id) + T;
  end;
  if Mine <> '' then Result := Result + LineEnding + LineEnding + PJT('Escolhi por você, mude o que quiser') + Mine;
  if Off <> '' then Result := Result + LineEnding + LineEnding + Format(PJT('Não se aplica: %s'), [Off]);
  if N > 0 then Result := Result + LineEnding + LineEnding + Format(PJT('Assuntos que não perguntei, porque não impedem de começar: %d. Estão no painel ao lado.'), [N]);
  T := PJRefsText(FDoc);
  if T <> '' then Result := Result + LineEnding + LineEnding + PJT('Imagens e referências') + LineEnding + T;
  Result := Trim(Result);
end;

function TPJChatPanel.FirstDoubt: Integer;
begin
  Result := FDoc.Decisions.IndexOf(FChosen);
  if (Result >= 0) and (FDoc.Mode = pmAssisted) and (FDoc.Decisions[Result].State = adsOpen) then Exit;
  if FDoc.Mode = pmAssisted then
    for Result := 0 to FDoc.Decisions.Count - 1 do if FDoc.Decisions[Result].State = adsOpen then Exit;
  Result := -1;
end;

function TPJChatPanel.Alternatives: TPJStrings;
var L: TStringList; T: string;
begin
  Result := nil;
  L := TStringList.Create;
  try
    L.Text := FDraft4.Opinion.Alternatives;
    for T in L do
      if Trim(T) <> '' then begin SetLength(Result, Length(Result) + 1); Result[High(Result)] := Trim(T); end;
  finally
    L.Free;
  end;
end;

{ quem responde e o dono do projeto }
function TPJChatPanel.Who: string;
begin
  Result := Trim(FDoc.Author);
  if Result = '' then Result := PJT('Responsável pelo projeto');
end;

procedure TPJChatPanel.LayoutStrip;
var K, W, N, H: Integer; Bmp: TBitmap;
begin
  K := FirstDoubt;
  FStrip.Visible := K >= 0;
  if K < 0 then begin FStripLabel.Caption := ''; StripButton.Caption := ''; Exit; end;
  StripButton.Caption := PJT('Responder');
  StripButton.Visible := FReadOnlyReason = '';
  N := PJButtonNeeds(StripButton, False) + PJPx(8);
  W := Max(PJPx(60), ClientWidth - N - PJPx(36));
  Bmp := TBitmap.Create;
  try
    Bmp.SetSize(4, 4); Bmp.Canvas.Font.Assign(FStripLabel.Font);
    if Bmp.Canvas.Font.Size = 0 then Bmp.Canvas.Font.Size := 10;
    FStripLabel.Caption := FDoc.Decisions[K].Id + ': ' + FDoc.Decisions[K].Question;
    { faixa fina: ate duas linhas; a pergunta inteira esta no cartao }
    H := Min(PJTextRect(Bmp.Canvas, FStripLabel.Caption, W).Bottom, 2 * Bmp.Canvas.TextHeight('Ág')) + PJPx(2);
  finally
    Bmp.Free;
  end;
  FStrip.Height := Max(PJPx(40), H + PJPx(12));
  FStripLabel.SetBounds(PJPx(14), (FStrip.Height - H) div 2, W, H);
  FStripLabel.Hint := FStripLabel.Caption; FStripLabel.ShowHint := True;
  StripButton.SetBounds(ClientWidth - N - PJPx(10), (FStrip.Height - PJPx(30)) div 2, N, PJPx(30));
end;

function TPJChatPanel.BuildItems: TAIChatItems;
var R: TAIChatItems; M: TAIChatItem; I, First, Day: Integer; S: string; From: TDateTime; Spec: TPJAskSpec;

  procedure Add(const X: TAIChatItem);
  begin
    SetLength(R, Length(R) + 1); R[High(R)] := X;
  end;

  procedure AddDay(D: TDateTime);
  begin
    if (D > 0) and (Trunc(D) <> Day) then
    begin
      Day := Trunc(D);
      Add(AIChatItem(cikDay, 'dia' + IntToStr(Day), DayCaption(D)));
    end;
  end;

  { a frase do pedido inteiro muda a cada fala: fica no painel e no resumo. O que
    nao se aplica tambem so aparece no resumo }
  function Noted(K, ATurn: Integer): Boolean;
  begin
    Result := (FDoc.Survey[K].Turn = ATurn) and FDoc.Survey.Resolved(K) and (FDoc.Survey[K].Id <> PJ_RESULT) and (FDoc.Survey[K].State <> assNotApplicable);
  end;

  function Lead(K: Integer): string;
  begin
    if FDoc.Survey[K].State = assEstimated then Result := PJT('Escolhi:') else Result := PJT('Anotado:');
  end;

  { o que foi anotado nesta fala, lido do levantamento: corrigir muda a linha }
  procedure AddNotes(ATurn: Integer);
  var K, N: Integer; T: string;
  begin
    N := 0; T := '';
    for K := 0 to FDoc.Survey.Count - 1 do
      if Noted(K, ATurn) then
      begin
        Inc(N);
        T := T + LineEnding + '• ' + PJTopicText(FDoc.Survey[K]) + ': ' + AnswerText(FDoc.Survey[K]);
      end;
    if N = 0 then Exit;
    if N > 4 then begin Add(AIChatItem(cikNote, 'anotado' + IntToStr(ATurn), PJT('Anotado:') + T)); Exit; end;
    for K := 0 to FDoc.Survey.Count - 1 do
      if Noted(K, ATurn) then
      begin
        M := AIChatItem(cikNote, 'an-' + FDoc.Survey[K].Id, Lead(K) + ' ' + PJTopicText(FDoc.Survey[K]) + ': ' + AnswerText(FDoc.Survey[K]));
        if FReadOnlyReason = '' then M.Link := PJT('Corrigir');
        Add(M);
      end;
  end;

  { duvidas ja respondidas, na altura da conversa em que foram }
  procedure AddAnswered(A, B: TDateTime);
  var K: Integer;
  begin
    if FDoc.Mode <> pmAssisted then Exit;
    for K := 0 to FDoc.Decisions.Count - 1 do
      with FDoc.Decisions[K] do
        if (State = adsResolved) and (ResolvedAt >= A) and (ResolvedAt < B) then
        begin
          M := AIChatItem(cikNote, 'resp-' + Id, '✓ ' + Id + ': ' + Question + LineEnding + Answer);
          if FReadOnlyReason = '' then M.Link := PJT('Mudar');
          Add(M);
        end;
    for K := 0 to FDoc.Conflicts.Count - 1 do
      with FDoc.Conflicts[K] do
        if (ClosedAt >= A) and (ClosedAt < B) and (State in [acsResolved, acsDismissed]) then
          if State = acsResolved then Add(AIChatItem(cikNote, 'fim-' + Id, '✓ ' + Id + ': ' + Resolution))
          else Add(AIChatItem(cikNote, 'fim-' + Id, '✓ ' + Format(PJT('%s não é problema: %s'), [Id, Resolution])));
  end;

  { as imagens desta fala, na propria fala }
  procedure WithImages(ATurn: Integer);
  var K: Integer;
  begin
    for K := 0 to FDoc.Refs.Count - 1 do
      if (FDoc.Refs[K].Turn = ATurn) and (FDoc.Refs[K].Kind = arkImage) and not ((FDoc.Refs[K].Choice <> '') and (FDoc.Refs[K].State = arsShown)) and (Length(M.Images) < 6) then
      begin SetLength(M.Images, Length(M.Images) + 1); M.Images[High(M.Images)] := RefPicture(K, ''); end;
  end;

  { o que ja foi decidido do que apareceu nesta fala }
  procedure AddDecided(ATurn: Integer);
  var K, J: Integer; T: string; Used: Boolean;
  begin
    if FDoc.Mode <> pmAssisted then Exit;
    for K := 0 to FDoc.Refs.Count - 1 do
      with FDoc.Refs[K] do
      begin
        if (Turn <> ATurn) or (State = arsShown) then Continue;
        T := '';
        if FDoc.Refs.InUse(K) then
        begin
          T := '✓ ' + Id + ' ' + Title;
          if Note <> '' then T := T + ': ' + Note else if Detail <> '' then T := T + ': ' + Detail;
        end
        else if Choice = '' then T := Format(PJT('%s descartada: %s'), [Id + ' ' + Title, Note])
        else
        begin
          { grupo recusado inteiro: uma linha so, na primeira opcao }
          Used := False;
          for J := 0 to FDoc.Refs.Count - 1 do
            if SameText(FDoc.Refs[J].Choice, Choice) then
            begin
              Used := Used or FDoc.Refs.InUse(J) or (J < K);
              if T <> '' then T := T + ', ';
              T := T + FDoc.Refs[J].Title;
            end;
          if Used then Continue;
          T := Format(PJT('Nenhuma serviu: %s'), [T]);
        end;
        M := AIChatItem(cikNote, 'refd-' + Id, T);
        if FReadOnlyReason = '' then M.Link := PJT('Mudar');
        Add(M);
      end;
  end;

  { a imagem, o endereco ou as opcoes que esperam a pessoa: um cartao por vez }
  procedure AddReference;
  var K, N: Integer; L: TPJIntArray; Spec: TPJAskSpec;
  begin
    K := FDoc.Refs.FirstWaiting;
    if K < 0 then Exit;
    L := OpenChoice;
    if Length(L) > 0 then
    begin
      M := AIChatItem(cikCard, 'escolha', '');
      M.Title := PJT('Qual se parece com o que você imagina?'); M.Accent := clSuiteWarning;
      for N := 0 to High(L) do
      begin
        M.Text := M.Text + LineEnding + Format('**%d. %s**', [N + 1, FDoc.Refs[L[N]].Title]);
        if FDoc.Refs[L[N]].Detail <> '' then M.Text := M.Text + ': ' + FDoc.Refs[L[N]].Detail;
        if FDoc.Refs[L[N]].Kind = arkImage then
        begin SetLength(M.Images, Length(M.Images) + 1); M.Images[High(M.Images)] := RefPicture(L[N], IntToStr(N + 1) + ' · ' + PJT('Desenho feito por IA')); end;
        if FReadOnlyReason = '' then begin SetLength(M.Buttons, N + 1); M.Buttons[N] := Format(PJT('É a opção %d'), [N + 1]); end;
      end;
      M.Text := Trim(M.Text);
      M.Detail := PJT('Só uma ideia de forma: não vale pelas medidas.');
      if FReadOnlyReason = '' then
      begin
        N := Length(M.Buttons); SetLength(M.Buttons, N + 2);
        M.Buttons[N] := PJT('Parecido, mas…'); M.Buttons[N + 1] := PJT('Nenhum destes');
        if (Length(M.Images) = 0) and not FDraw.Busy and CanDraw(Spec) then
        begin
          SetLength(M.Buttons, N + 3); M.Buttons[N + 2] := PJT('Desenhar as opções');
          M.Detail := M.Detail + LineEnding + Format(PJT('Desenhar envia as opções e o objetivo ao provedor %s, que cobra por imagem na sua chave.'), [PJProviderText(Spec.Provider)]);
        end;
      end;
      Add(M);
      Exit;
    end;
    M := AIChatItem(cikCard, 'referencia', '');
    M.Badge := FDoc.Refs[K].Id; M.Accent := clSuiteWarning; M.MainButton := FRefText <> '';
    M.Title := FDoc.Refs[K].Title;
    if FDoc.Refs[K].Kind = arkLink then M.Text := FDoc.Refs[K].Location else M.Text := PJT('Guardei a imagem.') + ' ' + PJT('A IA não enxerga a imagem: conte o que vale nela.');
    if FRefText <> '' then
    begin
      M.Text := Trim(M.Text + LineEnding + Format(PJT('Vou guardar: %s. Certo?'), [FRefText]));
      if FReadOnlyReason = '' then M.Buttons := [PJT('Guardar'), PJT('Mudar o texto'), PJT('Não usar')];
    end
    else if FReadOnlyReason = '' then
      if FDoc.Refs[K].Kind = arkLink then M.Buttons := [PJT('Escrever o que vale'), PJT('Abrir a página'), PJT('Não usar')]
      else M.Buttons := [PJT('A forma'), PJT('A cor'), PJT('O encaixe'), PJT('Outra coisa'), PJT('Não usar')];
    if FDoc.Refs[K].Kind = arkImage then M.Detail := PJT('Medida tirada de foto não vale: diga o número, se souber.');
    Add(M);
  end;

  { arquivo que sumiu ou foi trocado fora do programa }
  procedure AddBroken;
  var K: Integer;
  begin
    K := BrokenRef;
    if K < 0 then Exit;
    if FPics.State(FDoc, ProjectFile, K) = rfMissing then
    begin
      M := AIChatItem(cikCard, 'quebrada', PJT('Não achei o arquivo onde ele estava.'));
      M.Title := Format(PJT('A imagem %s foi movida.'), [FDoc.Refs[K].Id + ' ' + FDoc.Refs[K].Title]);
      if FReadOnlyReason = '' then M.Buttons := [PJT('Localizar'), PJT('Não usar mais')];
    end
    else
    begin
      M := AIChatItem(cikCard, 'quebrada', PJT('O arquivo não é mais o que você viu.'));
      M.Title := Format(PJT('A imagem %s mudou.'), [FDoc.Refs[K].Id + ' ' + FDoc.Refs[K].Title]);
      SetLength(M.Images, 1); M.Images[0] := RefPicture(K, '');
      if FReadOnlyReason = '' then M.Buttons := [PJT('Usar o arquivo novo'), PJT('Não usar mais')];
    end;
    M.Accent := clSuiteWarning; M.MainButton := True;
    Add(M);
  end;

  procedure AddGallery;
  var K, N: Integer;
  begin
    M := AIChatItem(cikCard, 'galeria', PJRefsText(FDoc));
    M.Title := PJT('Imagens e referências'); M.Accent := clSuitePrimary;
    if M.Text = '' then M.Text := PJT('Nenhuma confirmada ainda.');
    N := 0;
    for K := 0 to FDoc.Refs.Count - 1 do
      if FDoc.Refs[K].State = arsRejected then begin Inc(N); S := FDoc.Refs[K].Id + ' ' + FDoc.Refs[K].Title + ': ' + FDoc.Refs[K].Note; M.Detail := M.Detail + LineEnding + '• ' + S; end
      else if (FDoc.Refs[K].Kind = arkImage) and (Length(M.Images) < 6) then
      begin SetLength(M.Images, Length(M.Images) + 1); M.Images[High(M.Images)] := RefPicture(K, FDoc.Refs[K].Id); end;
    if N > 0 then M.Detail := Format(PJT('Descartadas (%d)'), [N]) + M.Detail;
    if Length(M.Images) > 0 then M.Buttons := [PJT('Ver maior'), PJT('Fechar')] else M.Buttons := [PJT('Fechar')];
    Add(M);
  end;

  { uma por vez, a mais antiga primeiro }
  procedure AddDoubt;
  var K, N, V: Integer; Why: string;
  begin
    K := FirstDoubt;
    if K < 0 then Exit;
    N := FDoc.Decisions.OpenCount - 1;
    M := AIChatItem(cikCard, 'duvida', '');
    M.Title := FDoc.Decisions[K].Question; M.Accent := clSuiteWarning; M.MainButton := True;
    M.Badge := Format(PJT('Pergunta em aberto (%s)'), [FDoc.Decisions[K].Id]);
    S := FDoc.Decisions[K].Ref;
    if S <> '' then
      if FDoc.FindTask(S) <> nil then M.Text := Format(PJT('Tarefa: %s'), [S + ' ' + FDoc.FindTask(S).Name])
      else M.Text := Format(PJT('A tarefa %s foi excluída.'), [S]);
    if Agents <> nil then
    begin
      { quem perguntou foi um programa, que esta parado esperando }
      S := Agents.DoubtBadge(FDoc.Decisions[K].Id, Why);
      if S <> '' then M.Badge := S;
      if Why <> '' then M.Text := Trim(M.Text + LineEnding + Why);
    end;
    if FProposal <> '' then
    begin
      M.Text := Trim(M.Text + LineEnding + Format(PJT('Vou registrar: %s. Certo?'), [FProposal]));
      if FReadOnlyReason = '' then M.Buttons := [PJT('Registrar'), PJT('Mudar o texto'), PJT('Quero falar sobre isso')];
    end
    else
    begin
      for V := 0 to High(FDoc.Decisions[K].Options) do
        with FDoc.Decisions[K].Options[V] do
        begin
          M.Text := Trim(M.Text + LineEnding + '• ' + Answer);
          if Effect <> '' then M.Text := M.Text + ': ' + Effect;
          if FReadOnlyReason = '' then begin SetLength(M.Buttons, V + 1); M.Buttons[V] := Answer; end;
        end;
      if FReadOnlyReason = '' then
      begin
        V := Length(M.Buttons); SetLength(M.Buttons, V + 2);
        if V = 0 then M.Buttons[0] := PJT('Responder') else begin M.Buttons[V] := PJT('Outra resposta'); M.MainButton := False; end;
        M.Buttons[V + 1] := PJT('Quero falar sobre isso');
      end;
    end;
    if N = 1 then M.Detail := PJT('E mais 1 depois desta.') else if N > 1 then M.Detail := Format(PJT('E mais %d depois desta.'), [N]);
    Add(M);
  end;

  procedure AddConflict;
  var K, N: Integer; W: TPJWays; X: TAIConflict; T: string;
  begin
    K := ShownConflict;
    if K < 0 then Exit;
    X := FDoc.Conflicts[K];
    M := AIChatItem(cikCard, 'conflito', '');
    M.Badge := X.Id; M.Accent := clSuiteWarning;
    if FDoc.Conflicts.Blocks(K) then M.Title := PJT('Isto não combina.') else M.Title := PJT('Isto é um problema?');
    for N := 0 to High(X.Sides) do
    begin
      T := PJConflictOrigin(FDoc, X.Sides[N].Ref);
      if T <> '' then T := ' (' + T + ')';
      M.Text := M.Text + LineEnding + '**' + PJConflictLabel(FDoc, X.Sides[N].Ref) + ':** ' + X.Sides[N].Text + T;
    end;
    M.Text := Trim(M.Text) + LineEnding + LineEnding + X.Reason;
    if FDoc.Conflicts.Blocks(K) then
    begin
      W := PJConflictWays(FDoc, K);
      if W <> nil then M.Text := M.Text + LineEnding;
      for N := 0 to High(W) do
      begin
        M.Text := M.Text + LineEnding + '• ' + W[N].Caption + ': ' + W[N].Effect;
        SetLength(M.Buttons, N + 1); M.Buttons[N] := W[N].Caption;
      end;
      N := Length(M.Buttons); SetLength(M.Buttons, N + 2);
      if N = 0 then begin M.Buttons[0] := PJT('Corrigir a resposta'); SetLength(M.Buttons, 3); Inc(N); end;
      M.Buttons[N] := PJT('Quero pensar em outra saída'); M.Buttons[N + 1] := PJT('Não é problema, porque…');
    end
    else
    begin
      if X.Source = acfAI then M.Detail := PJT('Suspeita da IA. Só trava o projeto se você disser que é problema.');
      M.Buttons := [PJT('É um problema'), PJT('Não é problema, porque…')];
    end;
    if FReadOnlyReason <> '' then M.Buttons := nil;
    N := FDoc.Conflicts.OpenCount - 1;
    if N = 1 then T := PJT('E mais 1 depois desta.') else if N > 1 then T := Format(PJT('E mais %d depois desta.'), [N]) else T := '';
    M.Detail := Trim(M.Detail + LineEnding + T);
    Add(M);
  end;

  procedure AddFeasibility;
  var K: Integer;
  begin
    if (FDoc.ConflictLock <> '') or (FDoc.SurveyLock <> '') or (FDoc.FeasibilityLock = '') or (FDoc.Decisions.OpenCount > 0) or (FState.Mode = pmWaiting) then Exit;
    if FDraftScope <> FDoc.ScopeText then
    begin
      M := AIChatItem(cikCard, 'avaliar', FDoc.FeasibilityLock);
      M.Title := PJT('Falta ver se dá para fazer.'); M.Accent := clSuiteWarning; M.MainButton := True;
      if FReadOnlyReason = '' then
        if FNeedConfig then M.Buttons := [PJT('Eu avalio')] else
        begin
          M.Buttons := [PJT('Avaliar com a IA'), PJT('Eu avalio')];
          if PJLoadAskSpec(Spec, S) then
            M.Detail := Format(PJT('Com a IA, o objetivo, o escopo, os critérios e as dúvidas respondidas vão para %s. Nenhum arquivo será enviado.'), [PJProviderText(Spec.Provider) + ' / ' + PJModelText(Spec)]);
        end;
      Add(M);
      Exit;
    end;
    M := AIChatItem(cikCard, 'parecer', FDraft4.Opinion.Reasons);
    if FDraft4.Opinion.Limits <> '' then M.Text := M.Text + LineEnding + LineEnding + Format(PJT('Limites: %s'), [FDraft4.Opinion.Limits]);
    M.Detail := PJT('Avaliação da IA. Confira antes de aceitar.');
    if FDraft4.Opinion.Verdict = afvViable then
    begin
      M.Title := PJT('Dá para fazer.'); M.Accent := clSuiteSuccess; M.MainButton := True;
      if FReadOnlyReason = '' then
      begin
        M.Buttons := [PJT('Aceitar este escopo'), PJT('Quero falar sobre isso')];
        { um clique so: aceitar ja segue para a documentacao }
        if CanChain(Spec) then
        begin
          M.Buttons[0] := PJT('Aceitar e escrever a documentação');
          M.Detail := M.Detail + LineEnding + Format(PJT('Com a IA, tudo o que está registrado no projeto vai para %s, para ela escrever os textos. Nenhum arquivo é enviado.'), [PJProviderText(Spec.Provider) + ' / ' + PJModelText(Spec)]);
        end;
      end;
    end
    else
    begin
      M.Title := PJT('Do jeito que está, ainda não dá.'); M.Accent := clSuiteWarning;
      for K := 0 to Min(3, Length(Alternatives)) - 1 do
      begin
        M.Text := M.Text + LineEnding + LineEnding + IntToStr(K + 1) + '. ' + Alternatives[K];
        if FReadOnlyReason = '' then
        begin SetLength(M.Buttons, K + 1); M.Buttons[K] := Format(PJT('Usar a alternativa %d'), [K + 1]); end;
      end;
      if FReadOnlyReason = '' then begin SetLength(M.Buttons, Length(M.Buttons) + 1); M.Buttons[High(M.Buttons)] := PJT('Nenhuma serve'); end;
    end;
    Add(M);
  end;

  { a vez da documentacao: escrever, ler ou escrever de novo }
  procedure AddDocument;
  begin
    if (FDoc.DocumentLock = '') or (PJDocBlocked(FDoc) <> '') or (FDoc.DecisionLock <> FDoc.DocumentLock) or (FState.Mode = pmWaiting) then Exit;
    if FDoc.DocCurrent then
    begin
      M := AIChatItem(cikCard, 'documento', PJT('Leia do começo ao fim. O que não estiver como você quer, clique no trecho e fale comigo.'));
      M.Title := Format(PJT('A versão %d da documentação está pronta para ler.'), [FDoc.Docs[FDoc.Docs.Last].Number]);
      M.Buttons := [PJT('Ler e confirmar')];
    end
    else
    begin
      M := AIChatItem(cikCard, 'documentar', PJT('São 12 capítulos: o que é, como funciona, requisitos, medidas, referências, construção, prazo e custo, o que fica de fora, riscos, viabilidade, decisões e como saber que ficou pronto. Pode ir lendo os que ficarem prontos.'));
      if FDoc.Docs.Count = 0 then M.Title := PJT('Está tudo decidido. Posso escrever a documentação?')
      else begin M.Title := FDoc.DocumentLock; M.Text := PJT('Os capítulos que não mudaram continuam como estão.'); end;
      if FReadOnlyReason = '' then
        if PJLoadAskSpec(Spec, S) then
        begin
          M.Buttons := [PJT('Escrever com a IA'), PJT('Escrever sem a IA')];
          M.Detail := Format(PJT('Com a IA, tudo o que está registrado no projeto vai para %s, para ela escrever os textos. Nenhum arquivo é enviado.'), [PJProviderText(Spec.Provider) + ' / ' + PJModelText(Spec)]);
        end
        else M.Buttons := [PJT('Escrever sem a IA')];
    end;
    M.Accent := clSuiteWarning; M.MainButton := True;
    Add(M);
  end;

  { as duas ultimas etapas: a tarefa da vez e o fim do projeto }
  procedure AddWork;
  var T: TPJTask; N, K, Total: Integer; Tool: string;
  begin
    if (FDoc.Count = 0) or (FDoc.DecisionLock <> '') then Exit;
    if PJPhase(FDoc) = phReady then
    begin
      M := AIChatItem(cikCard, 'finalizar', PJPhaseInfo(FDoc, phReady).Hint); M.Accent := clSuiteSuccess;
      if FDoc.FinishedAt > 0 then
      begin
        M.Title := PJT('Projeto finalizado.');
        if FReadOnlyReason = '' then M.Buttons := [PJT('Reabrir o projeto')];
      end
      else
      begin
        M.Title := PJT('Tudo feito. Quer finalizar o projeto?');
        if FDoc.ObjectiveSuccess <> nil then M.Text := M.Text + LineEnding + LineEnding + PJT('Confira:') + LineEnding + PJCriteriaText(FDoc.ObjectiveSuccess);
        if PJUncheckedText(FDoc) <> '' then M.Text := M.Text + LineEnding + LineEnding + PJT('Veja na peça pronta, porque a tarefa fechou sozinha:') + LineEnding + PJUncheckedText(FDoc);
        M.Detail := PJT('Ao finalizar, estes pontos ficam registrados como conferidos por você. Dá para reabrir depois.');
        if FReadOnlyReason = '' then begin M.Buttons := [PJT('Finalizar o projeto')]; M.MainButton := True; end;
      end;
      Add(M); Exit;
    end;
    T := PJNextTask(FDoc);
    if T = nil then Exit;
    for K := 0 to High(R) do if (R[K].Buttons <> nil) and ((R[K].Id = 'ago-' + T.Id) or (R[K].Id = 'ag-' + T.Id)) then Exit;
    PJTaskPlace(FDoc, T, N, Total); Tool := PJKindInfo(T.Kind).ToolName;
    M := AIChatItem(cikCard, 'executar', T.ShortDesc); M.Accent := clSuitePrimary; M.MainButton := True;
    M.Title := Format(PJT('Tarefa %d de %d: %s'), [N, Total, T.Id + ' ' + T.Name]);
    if PJNeedsFile(T) then
    begin
      if Tool <> '' then M.Detail := Format(PJT('Abra no %s, faça, salve e volte aqui: eu percebo o arquivo e a conclusão aparece.'), [Tool])
      else M.Detail := PJT('Esta tarefa termina com um arquivo. Vincule o arquivo na página da tarefa.');
      if FReadOnlyReason <> '' then begin end
      else if Tool <> '' then M.Buttons := [Format(PJT('Abrir no %s'), [Tool]), PJT('Ver a ficha')]
      else M.Buttons := [PJT('Ver a tarefa'), PJT('Ver a ficha')];
    end
    else
    begin
      if T.FuncSpec <> nil then M.Text := Trim(M.Text + LineEnding + LineEnding + PJT('Confira:') + LineEnding + PJCriteriaText(T.FuncSpec));
      M.Detail := PJT('Concluir registra que você conferiu estes pontos.');
      if FReadOnlyReason = '' then
      begin
        M.Buttons := [PJT('Conferi, concluir a tarefa'), PJT('Ver a ficha')];
        if Tool <> '' then begin SetLength(M.Buttons, 3); M.Buttons[2] := Format(PJT('Abrir no %s'), [Tool]); end;
      end;
    end;
    Add(M);
  end;

  procedure AddWaiting(N: Integer);
  var K: Integer;
  begin
    K := FDoc.Survey.IndexOf(FWaiting[N].Item);
    if K < 0 then Exit;
    if FWaiting[N].State = assEstimated then
    begin
      M := AIChatItem(cikCard, 'espera-' + FWaiting[N].Item, PJTopicText(FDoc.Survey[K]) + ': ' + FWaiting[N].Value);
      M.Title := PJT('Valor sugerido'); M.Detail := Format(PJT('Base: %s'), [FWaiting[N].Basis]);
      M.Buttons := [PJT('Usar este valor'), PJT('Quero outro')];
    end
    else
    begin
      M := AIChatItem(cikCard, 'espera-' + FWaiting[N].Item, PJTopicText(FDoc.Survey[K]) + LineEnding +
        Format(PJT('Antes: %s'), [AnswerText(FDoc.Survey[K])]) + LineEnding + Format(PJT('Agora: %s'), [UpdateText(FWaiting[N])]));
      M.Title := PJT('Isso muda o que você disse antes. Uso o novo?');
      M.Buttons := [PJT('Usar o novo'), PJT('Manter o anterior')];
      if FDoc.Count > 0 then M.Detail := PJT('Usar o novo pede uma segunda revisão do projeto. Manter o anterior segue como está.');
    end;
    M.Accent := clSuiteWarning; M.MainButton := True;
    Add(M);
  end;

begin
  R := nil; Day := 0;
  First := Max(0, FDoc.Conversation.Count - FShown);
  if First > 0 then
  begin
    M := AIChatItem(cikNote, 'antes', Format(PJT('%d mensagens antes destas.'), [First]));
    M.Link := PJT('Mostrar mensagens anteriores');
    Add(M);
  end
  else Add(AIChatItem(cikAssistant, 'ola', PJT(WELCOME)));
  if First > 0 then From := FDoc.Conversation[First].At else From := 0;
  for I := First to FDoc.Conversation.Count - 1 do
  begin
    AddAnswered(From, FDoc.Conversation[I].At); From := FDoc.Conversation[I].At;
    AddDay(FDoc.Conversation[I].At);
    if FDoc.Conversation[I].Role = acrUser then M := AIChatItem(cikUser, 'f' + IntToStr(I), FDoc.Conversation[I].Text)
    else M := AIChatItem(cikAssistant, 'f' + IntToStr(I), FDoc.Conversation[I].Text);
    { pergunta sem resposta: destacada }
    if (I = FDoc.Conversation.Count - 1) and (M.Kind = cikAssistant) and (FPending = '') and Asks(M.Text) then
      M.Accent := clSuiteWarning;
    WithImages(I);
    Add(M);
    AddNotes(I);
    AddDecided(I);
  end;
  AddAnswered(From, MaxDateTime);
  if FDoc.Mode = pmAssisted then for I := 0 to High(FWaiting) do AddWaiting(I);
  { propostas da ultima resposta: so entram no projeto com o clique }
  if FReply.HasObjective or FObjectiveUsed then
  begin
    M := AIChatItem(cikCard, 'objetivo', FReply.LongText);
    M.Accent := clSuitePrimary; M.Closed := FObjectiveUsed;
    if FObjectiveUsed then M.Title := PJT('Objetivo atualizado na etapa 1. Falta checar a viabilidade.')
    else
    begin
      M.Badge := PJT('Objetivo proposto'); M.Title := FReply.ShortText;
      if Trim(FReply.Scope) <> '' then M.Detail := Format(PJT('Escopo: %s'), [FReply.Scope]) + LineEnding;
      M.Detail := Trim(M.Detail + Bullets(FReply.Success));
      M.Buttons := [PJT('Usar no objetivo')]; M.MainButton := True;
    end;
    Add(M);
  end;
  if (Length(FReply.Doubts) > 0) or FDoubtsUsed then
  begin
    M := AIChatItem(cikCard, 'duvidas', Bullets(FReply.Doubts));
    M.Accent := clSuiteWarning; M.Closed := FDoubtsUsed;
    if FDoubtsUsed then M.Title := PJT('Dúvidas registradas. O projeto fica parado até a resposta.')
    else
    begin
      M.Badge := PJT('Dúvidas propostas');
      M.Detail := PJT('Quer deixar em aberto? O projeto fica parado até resolver.');
      M.Buttons := [PJT('Registrar as dúvidas')]; M.MainButton := True;
    end;
    Add(M);
  end;
  if FPending <> '' then
  begin
    AddDay(Now);
    Add(AIChatItem(cikUser, 'f' + IntToStr(FDoc.Conversation.Count), FPending));
  end
  else if FResume <> '' then Add(AIChatItem(cikNote, 'volta', FResume));
  if (FDoc.Mode = pmAssisted) and (FPending = '') then AddConflict;
  { tudo respondido: a pessoa confere e fecha }
  if (FDoc.Mode = pmAssisted) and (FPending = '') and (Length(FWaiting) = 0) then
    if FDoc.Survey.Complete and (not FDoc.Survey.Confirmed or FShowAll) and (FDoc.ConflictLock = '') then
    begin
      M := AIChatItem(cikCard, 'entendimento', UnderstandingText);
      M.Title := PJT('Não tenho mais dúvidas. Confira se entendi:'); M.Accent := clSuitePrimary;
      if FDoc.Conflicts.OpenCount = 0 then M.Detail := Format(PJT('Conferi %d itens entre si: nada em conflito.'), [Length(PJStatements(FDoc))]);
      if (FDoc.Survey.Version > 0) and not FDoc.Survey.Confirmed then M.Badge := PJT('Mudou depois da última confirmação');
      if FDoc.Survey.Confirmed then M.Title := PJT('Entendimento confirmado.')
      else if FReadOnlyReason = '' then begin M.Buttons := [PJT('Está certo'), PJT('Quero corrigir')]; M.MainButton := True; end;
      Add(M);
    end
    else if FDoc.Survey.Confirmed and (FDoc.FeasibilityLock <> '') then
      Add(AIChatItem(cikNote, 'fechado', PJT('Entendimento confirmado.')))
    { parou no "Pronto" com assunto em aberto: sempre ha por onde seguir }
    else if (FDoc.Conversation.Count > 0) and not FDoc.Survey.Complete and PJCanClose(FDoc) and (FState.Mode <> pmWaiting) and
      (FReadOnlyReason = '') and not Asks(FDoc.Conversation[FDoc.Conversation.Count - 1].Text) and (FDoc.Decisions.OpenCount = 0) and (FDoc.ConflictLock = '') then
    begin
      M := AIChatItem(cikCard, 'fechar', PJT('O que não perguntei fica de fora do projeto, e você ainda pode mudar.'));
      M.Title := PJT('Já dá para montar o resumo.'); M.Accent := clSuitePrimary; M.Buttons := [PJT('Ver o resumo')]; M.MainButton := True;
      Add(M);
    end;
  if (FDoc.Mode = pmAssisted) and (FPending = '') then begin AddReference; AddBroken; AddDoubt; if (Review <> nil) and Review.Card(M) then Add(M); AddFeasibility; AddDocument; if FState.Mode <> pmWaiting then for M in FTalk.Cards(FReadOnlyReason <> '') do if (M.Id <> 'preparar') or (Sheets = nil) or not Sheets.Running then Add(M); if (Sync <> nil) and not FTalk.Busy and Sync.Card(FReadOnlyReason <> '', M) then Add(M); if (Sheets <> nil) and Sheets.Card(M) then Add(M); if Agents <> nil then for M in Agents.Cards(FReadOnlyReason <> '') do Add(M); AddWork; end;
  if FGallery and (FDoc.Refs.Count > 0) then AddGallery;
  if FDoc.Survey.IndexOf(FTopic) >= 0 then
  begin
    I := FDoc.Survey.IndexOf(FTopic);
    if FDoc.Survey.Resolved(I) then S := AnswerText(FDoc.Survey[I]) else S := PJT('Sem resposta ainda.');
    M := AIChatItem(cikCard, 'assunto', S);
    M.Title := PJTopicText(FDoc.Survey[I]); M.Accent := clSuitePrimary;
    if FReadOnlyReason = '' then
      if FDoc.Survey.Resolved(I) then M.Buttons := [PJT('Mudar'), PJT('De onde veio')]
      else begin M.Buttons := [PJT('Perguntar ao analista'), PJT('Escrever a resposta')]; M.MainButton := True; end
    else if FDoc.Survey.Resolved(I) then M.Buttons := [PJT('De onde veio')];
    Add(M);
  end;
  if FNeedConfig then
  begin
    M := AIChatItem(cikCard, 'config', PJT('As mensagens, o objetivo e as dúvidas do projeto são enviados ao provedor que você escolher. Nenhum arquivo é enviado. Sem IA, o projeto continua pelas etapas.'));
    M.Title := PJT('Para conversar, escolha uma IA'); M.Accent := clSuiteWarning;
    M.Buttons := [PJT('Configurar')]; M.MainButton := True;
    Add(M);
  end;
  if FConsentWait then
  begin
    M := AIChatItem(cikCard, 'permissao', FNoteConsent);
    M.Title := PJT('Posso enviar esta conversa?'); M.Accent := clSuiteWarning;
    M.Buttons := [PJT('Enviar'), PJT('Agora não')]; M.MainButton := True;
    Add(M);
  end;
  case FState.Mode of
    pmWaiting:
      begin
        S := FState.Text;
        if Pos('•', S) = 1 then S := '';
        M := AIChatItem(cikWait, 'espera', S);
        if FState.Button(0).Visible then M.Buttons := [FState.Button(0).Caption];
        Add(M);
      end;
    pmFailed:
      begin
        M := AIChatItem(cikFail, 'falha', FState.Text);
        for I := 0 to 2 do
          if FState.Button(I).Visible then
          begin
            SetLength(M.Buttons, Length(M.Buttons) + 1);
            M.Buttons[High(M.Buttons)] := FState.Button(I).Caption;
          end;
        Add(M);
      end;
    pmNote: Add(AIChatItem(cikNote, 'nota', FState.Text));
  end;
  { onde a pessoa esta: o mesmo numero e nome da barra de etapas }
  if FDoc.Mode = pmAssisted then
    for I := 0 to High(R) do
      for S in STAGE_CARDS do
        if (R[I].Id = S) and (R[I].Kind = cikCard) and (R[I].Badge = '') then
          R[I].Badge := Format(PJT('Etapa %d de %d: %s'), [Ord(PJPhase(FDoc)) + 1, Ord(High(TPJPhase)) + 1, PhaseCaption(PJPhase(FDoc))]);
  Result := R;
end;

procedure TPJChatPanel.Rebuild;
var I: Integer; Q: array[0..3] of string; Last, Said: string; S: TPJAskSpec; Why: string; AtEnd: Boolean;
begin
  if FBuilding or (FDoc = nil) or (FReadOnlyLabel = nil) then Exit;
  FBuilding := True;
  try
    { desfazer, ou outra decisao, tira a referencia que estava na vez }
    if FRefId <> '' then
      if (FDoc.Refs.FirstWaiting < 0) or not SameText(FDoc.Refs[FDoc.Refs.FirstWaiting].Id, FRefId) then
      begin
        FRefId := ''; FRefText := '';
        if FRefMode <> rmNone then begin FRefMode := rmNone; FEditing := ''; Input.Text := FDraft; FDraft := ''; end;
      end;
    FNeedConfig := (FReadOnlyReason = '') and not Assigned(OnReply) and not PJLoadAskSpec(S, Why);
    View.SetItems(BuildItems);
    AtEnd := View.AtEnd;
    { atalhos: exemplos no comeco; depois, a saida de quem nao sabe }
    for I := 0 to 3 do Q[I] := '';
    Last := '';
    if FDoc.Conversation.Count > 0 then
      with FDoc.Conversation[FDoc.Conversation.Count - 1] do if Role = acrAssistant then Last := Text;
    FExamples := (FDoc.Conversation.Count = 0) and (FPending = '');
    if FExamples then for I := 0 to High(EXAMPLES) do Q[I] := PJT(EXAMPLES[I])
    else if (FPending = '') and Asks(Last) then
    begin
      Said := '';
      if FDoc.Conversation.Count > 1 then Said := FDoc.Conversation[FDoc.Conversation.Count - 2].Text;
      if Said = PJT('Não sei') then
      begin Q[0] := PJT('Me ajude a medir'); Q[1] := PJT('Sugira um valor'); Q[2] := PJT('Volto nisso depois'); end
      else
      begin
        for I := 0 to Min(2, High(FReply.Quick)) do Q[I] := FReply.Quick[I];
        for I := 0 to 3 do if Q[I] = '' then begin Q[I] := PJT('Não sei'); Break; end;
      end;
      { quem ja respondeu bastante pode encerrar as perguntas }
      if (FDoc.Mode = pmAssisted) and (FDoc.Conversation.Count >= 6) and not FDoc.Survey.Complete then
        for I := 0 to 3 do if (Q[I] = '') or (I = 3) then begin Q[I] := PJT(PJ_FINISH); Break; end;
    end;
    if FEditing <> '' then
    begin
      for I := 1 to 3 do Q[I] := '';
      Q[0] := PJT('Cancelar'); SendButton.Caption := PJT('Anotar');
    end
    else SendButton.Caption := PJT('Enviar');
    for I := 0 to 3 do FQuickButtons[I].Caption := Q[I];
    SendButton.Enabled := not FAsker.Busy and not FDraw.Busy and (FPending = '');
    if SendButton.Enabled then SendButton.Hint := '' else SendButton.Hint := PJT('Aguardando a resposta');
    SendButton.ShowHint := SendButton.Hint <> '';
    if FStrip.Parent <> nil then LayoutStrip;
    LayoutBottom;
    { os botoes que apareceram embaixo nao podem tapar a pergunta }
    if AtEnd and not View.AtEnd then View.ScrollToEnd;
  finally
    FBuilding := False;
  end;
end;

procedure TPJChatPanel.ProjectOpened;
begin
  FReply := Default(TPJAnalystReply); FObjectiveUsed := False; FDoubtsUsed := False;
  FPending := ''; FConsentWait := False; FShown := PAGE; FResume := ''; FConsentGiven := '';
  FWaiting := nil; FChosen := ''; FNewDoubt := False; FConflictNote := False; FReading := ''; FAnswering := ''; FProposal := ''; FOpinionEdit := False; FDraftScope := ''; FTopic := ''; FShowAll := False; FEditing := ''; FDraft := '';
  FRefId := ''; FRefText := ''; FRefMode := rmNone; FGallery := False;
  FDraw.Cancel; FDrawFailed := False; FTalk.Reset; FToAnalyst := False;
  DropAttachments; Viewer.Close;
  Input.Clear;
  FState.Clear;
  if (FDoc.Mode = pmAssisted) and (FDoc.Conversation.Count > 0) then
    if FDoc.DecisionLock <> '' then FResume := PJT('Paramos aqui.') + ' ' + FDoc.DecisionLock
    else FResume := PJT('Paramos aqui. Nada está esperando você.');
  View.Clear;
  FPics.Clear;     { depois da vista: as miniaturas sao dele }
  Rebuild;
end;

function TPJChatPanel.WaitsPerson: Boolean;
begin
  if FConsentWait or (Length(FWaiting) > 0) then Exit(True);
  if FPending <> '' then Exit(False);
  { esperando a resposta de quem aprova, a vez nao e de quem esta aqui }
  Result := (FDoc.DecisionLock <> '') and not ((FDoc.DecisionLock = FDoc.ApprovalLock) and (FDoc.ApprovalStatus.State = aasWaiting)) or (FState.Mode = pmFailed) or (FDoc.Refs.FirstWaiting >= 0);
  if not Result and (FDoc.Conversation.Count > 0) then
    Result := FDoc.Conversation[FDoc.Conversation.Count - 1].Role = acrAssistant;
end;

{ ---------------- enviar ---------------- }

procedure TPJChatPanel.InputKey(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (ssCtrl in Shift) and (Key = VK_V) and PasteImage then begin Key := 0; Exit; end;
  if (Key = VK_RETURN) and not (ssShift in Shift) then
  begin
    Key := 0;
    Send;
  end;
end;

procedure TPJChatPanel.InputChange(Sender: TObject);
begin
  LayoutBottom;
end;

procedure TPJChatPanel.SendClick(Sender: TObject);
begin
  Send;
end;

procedure TPJChatPanel.Send;
var Err, Question, Why: string;
begin
  if FEditing <> '' then
  begin
    if FReadOnlyReason <> '' then Exit;
    if FEditing = 'aprovacao' then
    begin
      Why := Input.Text; Input.Text := FDraft; FDraft := ''; FEditing := '';
      FState.Clear;
      ApprovalWish(FTalk.Enter(StringReplace(Trim(Why), LineEnding, '; ', [rfReplaceAll])));
      Exit;
    end;
    Err := Trim(StringReplace(Input.Text, LineEnding, ' ', [rfReplaceAll]));
    if FEditing = 'ficha' then
    begin
      if Err = '' then Exit;
      CancelEdit;
      if Assigned(FSheetEnd) then FSheetEnd(Self, Err);
      Exit;
    end;
    if FNewDoubt then
    begin
      if Err = '' then Exit;
      CancelEdit;
      Question := Err;       { a funcao zera Err na entrada }
      FChosen := FDoc.AddDecision(Question, Who, FNewRef, Err);
      Rebuild; GoToLock;
      if Assigned(OnChanged) then OnChanged(Self);
      Exit;
    end;
    if FConflictNote then
    begin
      if Err = '' then Exit;
      Question := FEditing; Why := Err;
      CancelEdit;
      if not PJDismissConflict(FDoc, Question, Why, Err) then FState.Note(Err);
      Rebuild; View.ScrollToEnd;
      if Assigned(OnChanged) then OnChanged(Self);
      MaybeRead;
      Exit;
    end;
    if FOpinionEdit then
    begin
      if Err = '' then Exit;
      CancelEdit;
      RecordOpinion(afvViable, Err);
      Exit;
    end;
    if FRefMode <> rmNone then
    begin
      if Err = '' then Exit;
      if FRefMode = rmLike then begin if PickOption(Err) then Exit; FState.Note(PJT('Diga o número da opção. Exemplo: parecido com o 2, mas mais baixo.')); Exit; end;
      FDraft := '';
      CancelEdit;
      RefDecide(arsConfirmed, Err);
      Exit;
    end;
    if FAnswering <> '' then
    begin
      { a resposta fica para sempre: primeiro mostra como vai ser gravada }
      if Err = '' then Exit;
      CancelEdit;
      FProposal := Err;
      Rebuild;
      if View.IndexOfId('duvida') >= 0 then View.ScrollToItem(View.IndexOfId('duvida'));
      Exit;
    end;
    if not PJCorrectItem(FDoc, FEditing, Trim(StringReplace(Input.Text, LineEnding, ' ', [rfReplaceAll])), Err) then
    begin FState.Note(Err); Exit; end;
    CancelEdit;
    FState.Clear;
    if Assigned(OnChanged) then OnChanged(Self);
    MaybeRead;
    Exit;
  end;
  if FAsker.Busy or (FPending <> '') or (FReadOnlyReason <> '') then Exit;
  if (Length(OpenChoice) > 0) and (Length(FAttached) = 0) and PickOption(Trim(Input.Text)) then Exit;
  if FDraw.Busy then Exit;
  if SendAttached then Exit;
  if Trim(Input.Text) = '' then Exit;
  if HearGo then Exit;
  { "a Carla aprovou": fica entre a pessoa e o programa, com ou sem IA }
  if not FToAnalyst and FTalk.Hear(Input.Text) then
  begin
    Why := FTalk.Note; if Why = '' then Why := PJT('Confira antes de eu registrar.');
    PJAddAnalystTurn(FDoc, Trim(Input.Text), Why);
    FReply := Default(TPJAnalystReply); FResume := ''; FTalk.Note := '';
    Input.Clear; FState.Clear;
    ApprovalWish(awNone);
    Exit;
  end;
  { com uma pergunta das tarefas esperando, o que a pessoa escreve e a resposta
    dela: mostra como vai ficar, em vez de abrir outro assunto }
  if not FToAnalyst and (FDoc.Mode = pmAssisted) and (FDoc.Count > 0) and (FirstDoubt >= 0) and (FProposal = '') and (Pos('?', Input.Text) = 0) then
  begin
    FProposal := Trim(StringReplace(StringReplace(Input.Text, #13, '', [rfReplaceAll]), #10, ' ', [rfReplaceAll]));
    Input.Clear; FState.Clear; Rebuild;
    View.ScrollToItem(View.IndexOfId('duvida'));
    Exit;
  end;
  FToAnalyst := False;
  if FNeedConfig then
  begin
    { o texto fica no campo; o cartao diz o que falta }
    View.ScrollToEnd;
    Exit;
  end;
  FPending := Trim(Input.Text); FTopic := ''; FShowAll := False;
  FResume := '';
  Input.Clear;
  PJLogEvent('Chat', 'SendClick', 'msg="' + FPending + '"');
  Go;
end;

{ a mensagem ja esta na conversa: pede permissao, se faltar, e envia }
procedure TPJChatPanel.Go;
var Spec: TPJAskSpec; R: TPJAnalystReply; Why: string; Ok: Boolean;
begin
  FConsentWait := False; FDrawFailed := False;
  if Assigned(OnReply) then
  begin
    FState.Clear;
    Ok := OnReply(FPending, R, Why);
    Finish(Ok, R, Why);
    Exit;
  end;
  if not PJLoadAskSpec(Spec, Why) then begin GiveBack; Rebuild; Exit; end;
  if not HasConsent(Spec) then
  begin
    FConsentWait := True;
    FNoteConsent := Format(PJT('As mensagens, o objetivo e as dúvidas deste projeto vão para o provedor %s / %s. Nenhum arquivo será enviado.'), [PJProviderText(Spec.Provider), PJModelText(Spec)]);
    FState.Clear;
    View.ScrollToEnd;
    Exit;
  end;
  PJNoteMachines(FDoc);
  Spec.Temperature := 0.3;
  Spec.System := 'Você é o analista de projetos do MultiProject. Gere somente o contrato JSON solicitado.';
  Spec.Prompt := PJAnalystPrompt(FDoc, FPending);
  FContext := PJAnalystContext(FDoc, FPending);
  Spec.Context := FContext;
  Spec.Check := @PJCheckAnalyst;
  FAsker.OnCancelled := @AskCancelled;
  if FAsker.Start(Spec, FState, 'Lendo a sua resposta', KEPT, @AskEnd) then Rebuild
  else begin GiveBack; FState.Note('Aguardando a resposta'); end;
  View.ScrollToEnd;
end;

procedure TPJChatPanel.AskEnd(AOk: Boolean; const AAnswer, AModel: string; ATries: Integer);
var R: TPJAnalystReply; Why: string;
begin
  R := Default(TPJAnalystReply); Why := '';
  if AOk then AOk := PJParseAnalyst(AAnswer, R, Why, FContext);
  PJLogEvent('Chat', 'AskEnd', Format('ok=%s tries=%d why="%s" updates=%d doubts=%d asking=%d has_obj=%s',
    [BoolToStr(AOk, True), ATries, Why, Length(R.Updates), Length(R.Doubts), Length(R.Asking), BoolToStr(R.HasObjective, True)]));
  Finish(AOk, R, Why);
end;

procedure TPJChatPanel.Finish(AOk: Boolean; const AReply: TPJAnalystReply; const AReason: string);
var S: string;
begin
  if not AOk then
  begin
    PJLogEvent('Chat', 'Finish.FAIL', AReason);
    GiveBack;
    if AReason <> '' then FState.Failed(afOther, '', AReason, KEPT, 0);
    Rebuild;
    Exit;
  end;
  S := FPending; FPending := '';
  PJApplyAnalystTurn(FDoc, S, AReply, FWaiting);
  PJLogEvent('Chat', 'Finish.OK', Format('reply="%s" waiting=%d decisions=%d',
    [AReply.Message, Length(FWaiting), FDoc.Decisions.Count]));
  ShowReply(AReply);
  if Assigned(OnChanged) then OnChanged(Self);
  { o resumo e o que a pessoa tem de ver agora }
  if not FDoc.Survey.Confirmed and (View.IndexOfId('entendimento') >= 0) then View.ScrollToItem(View.IndexOfId('entendimento'));
  MaybeRead;
end;

procedure TPJChatPanel.ShowReply(const AReply: TPJAnalystReply);
begin
  FReply := AReply; FObjectiveUsed := False; FDoubtsUsed := False;
  Rebuild;
end;

{ falhou ou cancelou: o texto volta ao campo, sem apagar a proxima mensagem }
procedure TPJChatPanel.GiveBack;
begin
  if FPending = '' then Exit;
  if Trim(Input.Text) = '' then Input.Text := FPending else Input.Text := FPending + LineEnding + Input.Text;
  Input.SelStart := Length(Input.Text);
  FPending := ''; FConsentWait := False;
end;

procedure TPJChatPanel.AskCancelled(Sender: TObject);
begin
  GiveBack;
  Rebuild;
end;

procedure TPJChatPanel.StateChanged(Sender: TObject);
begin
  Rebuild;
end;

function TPJChatPanel.CancelWait: Boolean;
begin
  if Viewer.Visible then begin Viewer.Close; Exit(True); end;
  if FEditing <> '' then begin CancelEdit; Exit(True); end;
  Result := (FState.Mode = pmWaiting) and Assigned(FState.OnCancel);
  if Result then FState.OnCancel(FState);
end;

{ ---------------- botoes ---------------- }

procedure TPJChatPanel.ViewButton(Sender: TObject; AItem, AButton: Integer);
var Id, S: string; I: Integer; Spec: TPJAskSpec; Why: string; Wish: TPJApprovalWish;
begin
  Id := View.Item(AItem).Id; S := View.Item(AItem).Buttons[AButton];
  PJLogEvent('Chat', 'ViewButton', Format('id="%s" btn="%s"', [Id, S]));
  if Pos('espera-', Id) = 1 then
  begin
    for I := 0 to High(FWaiting) do
      if 'espera-' + FWaiting[I].Item = Id then begin DecideUpdate(I, AButton = 0); Break; end;
    Exit;
  end;
  if (Agents <> nil) and Agents.Press(Id, S) then Exit;
  if (Sync <> nil) and Sync.Press(Id, S) then Exit;
  if FTalk.Press(Id, S, AButton, Wish) then
  begin
    { dispensada a aprovacao, a lista de tarefas vem em seguida }
    if (Wish = awNone) and ((Id = 'aprovar') or (Id = 'quemaprova')) and (FDoc.ApprovalStatus.State = aasWaived) and (FDoc.Count = 0) and CanChain(Spec) then Wish := awPrepare;
    if FReadOnlyReason = '' then ApprovalWish(Wish);
    Exit;
  end;
  case Id of
    'objetivo': UseObjective;
    'duvidas': UseDoubts;
    'duvida':
      if FirstDoubt < 0 then Exit
      else if S = PJT('Registrar') then RegisterAnswer
      else if (FProposal = '') and (AButton <= High(FDoc.Decisions[FirstDoubt].Options)) then
      begin FProposal := FDoc.Decisions[FirstDoubt].Options[AButton].Answer; RegisterAnswer; end    { a saida ja diz o que muda: um clique basta }
      else if S = PJT('Quero falar sobre isso') then
        TalkDoubt(Format(PJT('Quero falar sobre a dúvida %s: %s'), [FDoc.Decisions[FirstDoubt].Id, FDoc.Decisions[FirstDoubt].Question]))
      else AnswerDoubt(FDoc.Decisions[FirstDoubt].Id);
    'conflito': ConflictButton(S);
    'referencia': RefButton(S);
    'escolha': ChoiceButton(AButton);
    'quebrada': BrokenButton(AButton);
    'galeria':
      if S = PJT('Fechar') then begin FGallery := False; Rebuild; FocusInput; end else ViewImage(Self, AItem, 0);
    'avaliar':
      if S = PJT('Avaliar com a IA') then AskFeasibility
      else
      begin
        if FEditing = '' then FDraft := Input.Text;
        FEditing := 'parecer'; FAnswering := ''; FOpinionEdit := True;
        Input.Text := ''; Rebuild; FocusInput;
      end;
    'parecer':
      if S = PJT('Aceitar este escopo') then RecordOpinion(afvViable, FDraft4.Opinion.Reasons)
      else if S = PJT('Aceitar e escrever a documentação') then
      begin
        RecordOpinion(afvViable, FDraft4.Opinion.Reasons);
        if (PJDocBlocked(FDoc) = '') and (FDoc.DocumentLock <> '') and Assigned(OnWriteDoc) then OnWriteDoc(True);
      end
      else if S = PJT('Quero falar sobre isso') then SendText(PJT('Quero falar sobre a avaliação'))
      else if S = PJT('Nenhuma serve') then
      begin
        RecordOpinion(afvUnviable, FDraft4.Opinion.Reasons);
        SendText(PJT('Nenhuma alternativa serve'));
      end
      else
      begin
        S := Alternatives[AButton];
        RecordOpinion(afvUnviable, FDraft4.Opinion.Reasons);
        SendText(Format(PJT('Vamos com esta alternativa: %s'), [S]));
      end;
    'fichas': if Sheets <> nil then Sheets.CardPress(S);
    'revisao': if Review <> nil then Review.CardPress(S);
    'documentar': if Assigned(OnWriteDoc) then OnWriteDoc(S = PJT('Escrever com a IA'));
    'documento': if Assigned(OnReadDoc) then OnReadDoc(Self);
    'assunto':
      begin
        I := FDoc.Survey.IndexOf(FTopic);
        if I < 0 then Exit;
        if S = PJT('De onde veio') then ShowSource(FTopic)
        else if S = PJT('Perguntar ao analista') then
        begin
          S := Format(PJT('Vamos falar de: %s'), [PJTopicText(FDoc.Survey[I])]);
          if Trim(Input.Text) <> '' then S := S + '. ' + Input.Text;
          FTopic := ''; Input.Text := S; Send;
        end
        else EditItem(FTopic);
      end;
    'entendimento':
      if AButton = 0 then ConfirmClick
      else begin FState.Note('Clique em Corrigir ao lado da resposta, ou escreva aqui o que mudar.'); FocusInput; end;
    'executar', 'finalizar': ExecPress(S);
    'fechar': ShowSummary(True);
    'config': if Assigned(OnConfigure) then begin OnConfigure(Self); Rebuild; end;
    'permissao':
      if AButton = 0 then
      begin
        if PJLoadAskSpec(Spec, Why) then GiveConsent(Spec);
        Go;
      end
      else begin GiveBack; Rebuild; FocusInput; end;
    'espera': CancelWait;
    'falha':
      for I := 0 to 2 do
        if FState.Button(I).Visible and (FState.Button(I).Caption = S) then
        begin
          case I of
            0: begin FState.Clear; if FDrawFailed then DrawOptions else Send; end;
            1: if Assigned(OnConfigure) then begin OnConfigure(Self); FState.Clear; end;
            2: FState.Button(2).OnClick(FState.Button(2));
          end;
          Exit;
        end;
  end;
end;

procedure TPJChatPanel.ViewLink(Sender: TObject; AItem: Integer);
var K: Integer; Err: string;
begin
  if (Agents <> nil) and Agents.PressLink(View.Item(AItem).Id) then Exit;
  if View.Item(AItem).Id = 'fichas' then begin if Sheets <> nil then Sheets.Open(''); Exit; end;
  if Pos('resp-', View.Item(AItem).Id) = 1 then
  begin
    { a resposta antiga nunca some: mudar abre outra duvida, ligada a ela }
    K := FDoc.Decisions.IndexOf(Copy(View.Item(AItem).Id, 6, MaxInt));
    if K < 0 then Exit;
    FDoc.AddDecision(FDoc.Decisions[K].Question, Format(PJT('Mudança da %s'), [FDoc.Decisions[K].Id]), FDoc.Decisions[K].Ref, Err);
    Rebuild; GoToLock;
    if Assigned(OnChanged) then OnChanged(Self);
    Exit;
  end;
  if Pos('refd-', View.Item(AItem).Id) = 1 then
  begin
    PJReopenRef(FDoc, Copy(View.Item(AItem).Id, 6, MaxInt));
    Rebuild; View.ScrollToEnd;
    if Assigned(OnChanged) then OnChanged(Self);
    Exit;
  end;
  if Pos('an-', View.Item(AItem).Id) = 1 then begin EditItem(Copy(View.Item(AItem).Id, 4, MaxInt)); Exit; end;
  if View.Item(AItem).Id = 'antes' then begin Inc(FShown, 5 * PAGE); Rebuild; end;
end;

procedure TPJChatPanel.NewDoubt(const ARef: string);
begin
  if FReadOnlyReason <> '' then Exit;
  if FEditing = '' then FDraft := Input.Text;
  FTopic := ''; FAnswering := ''; FOpinionEdit := False; FNewDoubt := True; FNewRef := ARef;
  FEditing := 'nova'; Input.Text := '';
  Rebuild; FocusInput;
end;

procedure TPJChatPanel.ShowDoubt(const AId: string);
var K, N: Integer;
begin
  K := FDoc.Decisions.IndexOf(AId);
  if K < 0 then Exit;
  if FDoc.Decisions[K].State = adsOpen then
  begin
    if FChosen <> AId then FProposal := '';
    FChosen := AId;
    GoToLock;
    Exit;
  end;
  { respondida ha muito tempo: traz as falas daquela epoca }
  N := 0;
  while (N < FDoc.Conversation.Count) and (FDoc.Conversation[N].At < FDoc.Decisions[K].ResolvedAt) do Inc(N);
  if FDoc.Conversation.Count - N + 2 > FShown then FShown := FDoc.Conversation.Count - N + 5;
  Rebuild;
  if View.IndexOfId('resp-' + FDoc.Decisions[K].Id) >= 0 then View.ScrollToItem(View.IndexOfId('resp-' + FDoc.Decisions[K].Id));
end;

procedure TPJChatPanel.AnswerDoubt(const AId: string);
var K: Integer;
begin
  K := FDoc.Decisions.IndexOf(AId);
  if (K < 0) or (FReadOnlyReason <> '') then Exit;
  if FEditing = '' then FDraft := Input.Text;
  FTopic := ''; FOpinionEdit := False; FNewDoubt := False; FChosen := AId;
  FEditing := AId; FAnswering := AId;
  Input.Text := FProposal; FProposal := '';
  Rebuild; FocusInput;
end;

procedure TPJChatPanel.RegisterAnswer;
var K: Integer; Err: string;
begin
  K := FirstDoubt;
  if (K < 0) or (FProposal = '') then Exit;
  if FDoc.ResolveDecision(FDoc.Decisions[K].Id, FProposal, '', Who, Err) then FProposal := '' else FState.Note(Err);
  Rebuild; View.ScrollToEnd;
  if Assigned(OnChanged) then OnChanged(Self);
end;

procedure TPJChatPanel.TalkDoubt(const AText: string);
begin
  if FProposal <> '' then Input.Text := FProposal;
  FProposal := ''; FToAnalyst := True;
  SendText(AText);
end;

procedure TPJChatPanel.SendText(const AText: string);
begin
  if Trim(Input.Text) = '' then Input.Text := AText else Input.Text := AText + '. ' + Input.Text;
  if FNeedConfig then FocusInput else Send;
end;

procedure TPJChatPanel.RecordOpinion(AVerdict: TAIFeasibility; const AReasons: string);
var Op: TAIFeasibilityOpinion; Err: string;
begin
  if FDraftScope = FDoc.ScopeText then begin Op := FDraft4.Opinion; Op.AssessedBy := PJT('IA'); end
  else begin Op := Default(TAIFeasibilityOpinion); Op.AssessedBy := Who; end;
  Op.Verdict := AVerdict; Op.Reasons := AReasons;
  if AVerdict = afvViable then Op.AcceptedBy := Who;
  if FDoc.AddFeasibility(Op, Err) = '' then FState.Note(Err);
  FDraftScope := '';
  Rebuild; View.ScrollToEnd;
  if Assigned(OnChanged) then OnChanged(Self);
end;

procedure TPJChatPanel.ShowDraft(const ADraft: TPJFeasibilityDraft);
var Q: string;
begin
  if ADraft.Opinion.Verdict = afvUndetermined then
  begin
    { nao e parecer: sao perguntas. Entram com o clique, como as outras }
    FReply.Doubts := nil; FReply.DoubtOptions := nil; FDoubtsUsed := False;
    for Q in ADraft.Questions do
    begin SetLength(FReply.Doubts, Length(FReply.Doubts) + 1); FReply.Doubts[High(FReply.Doubts)] := Q; end;
    if Length(FReply.Doubts) = 0 then FState.Note(ADraft.Opinion.Reasons);
  end
  else begin FDraft4 := ADraft; FDraftScope := FDoc.ScopeText; end;
  Rebuild; View.ScrollToEnd;
end;

procedure TPJChatPanel.AskFeasibility;
var Spec: TPJAskSpec; Why: string;
begin
  if FAsker.Busy or FDraw.Busy or not PJLoadAskSpec(Spec, Why) then Exit;
  Spec.Temperature := 0.1;
  Spec.System := 'Você avalia a viabilidade prática de projetos de engenharia. Gere somente o contrato JSON solicitado.';
  Spec.Prompt := PJFeasibilityPrompt(FDoc);
  Spec.Check := @PJCheckFeasibility;
  FAsker.OnCancelled := @AskCancelled;
  FDraftScope := '';
  if not FAsker.Start(Spec, FState, 'Lendo o objetivo e os limites', 'Nada mudou no projeto.', @FeasibilityEnd) then FState.Note('Aguardando a resposta');
  Rebuild; View.ScrollToEnd;
end;

procedure TPJChatPanel.FeasibilityEnd(AOk: Boolean; const AAnswer, AModel: string; ATries: Integer);
var D: TPJFeasibilityDraft; Why: string;
begin
  if AOk and PJParseFeasibility(AAnswer, D, Why) then ShowDraft(D) else Rebuild;
end;

procedure TPJChatPanel.StripClick(Sender: TObject);
begin
  GoToLock;
end;

procedure TPJChatPanel.GoToLock;
{ constante com tipo: num "for in" direto sobre a lista, o FPC 3.2.2 corta os
  textos no tamanho do primeiro }
const CARDS: array[0..8] of string = ('duvida', 'conflito', 'entendimento', 'parecer', 'avaliar', 'documento', 'documentar', 'fichas', 'revisao');
var Id: string;
begin
  Rebuild;
  for Id in CARDS do
    if View.IndexOfId(Id) >= 0 then begin View.ScrollToItem(View.IndexOfId(Id)); if View.CanFocus then View.SetFocus; Exit; end;
  for Id in PJ_APPROVAL_CARDS do
    if View.IndexOfId(Id) >= 0 then begin View.ScrollToItem(View.IndexOfId(Id)); if View.CanFocus then View.SetFocus; Exit; end;
  if FDoc.Survey.FirstOpen >= 0 then ShowTopic(FDoc.Survey[FDoc.Survey.FirstOpen].Id);
end;

{ ---------------- aprovacao (MA08) ---------------- }

procedure TPJChatPanel.ApprovalWish(AWish: TPJApprovalWish);
var D: TOpenDialog; F, S, N: string; Ok: Boolean;
begin
  S := FTalk.WishText; N := FTalk.Note; FTalk.Note := '';
  if AWish <> awAsk then FState.Clear;
  if N <> '' then FState.Note(N);
  case AWish of
    awAsk:
      begin
        if FEditing = '' then FDraft := Input.Text;
        FTopic := ''; FAnswering := ''; FOpinionEdit := False; FNewDoubt := False; FConflictNote := False; FRefMode := rmNone;
        FEditing := 'aprovacao'; Input.Text := S;
        Rebuild; View.ScrollToEnd; FocusInput;
        if Assigned(OnChanged) then OnChanged(Self);
        Exit;
      end;
    awCopy: Clipboard.AsText := S;
    awWord: if Assigned(OnSaveWord) then OnSaveWord(Self);
    awPrepare: if Assigned(OnPrepare) then begin OnPrepare(Self); Exit; end;
    awProof:
      begin
        F := '';
        if Assigned(OnProof) then Ok := OnProof(F)
        else
        begin
          D := TOpenDialog.Create(Self);
          try
            D.Filter := PJT('Todos os arquivos|*.*'); D.Options := D.Options + [ofFileMustExist];
            Ok := D.Execute; F := D.FileName;
          finally D.Free; end;
        end;
        if Ok and FileExists(F) then FTalk.Proof(F, AISha256File(F));
      end;
    awSay:
      begin
        FToAnalyst := True;
        SendText(S);
        FToAnalyst := False;
      end;
  end;
  Rebuild; View.ScrollToEnd;
  if Assigned(OnChanged) then OnChanged(Self);
end;

function TPJChatPanel.EditingLabel: string;
begin
  if FEditing = '' then Result := '' else Result := FEditLabel.Caption;
end;

procedure TPJChatPanel.InformApproval;
begin
  if FReadOnlyReason <> '' then Exit;
  if FEditing <> '' then CancelEdit;
  FTalk.Inform;
  Rebuild; GoToLock;
end;

procedure TPJChatPanel.RemindApproval;
var W: TPJApprovalWish;
begin
  if (FReadOnlyReason = '') and FTalk.Press('aguarda', PJT('Lembrar'), 1, W) then ApprovalWish(W);
end;

procedure TPJChatPanel.Quote(const AText: string);
var S: string;
begin
  if FReadOnlyReason <> '' then Exit;
  if FEditing <> '' then CancelEdit;
  S := StringReplace(Trim(AText), LineEnding, ' ', [rfReplaceAll]);
  if UTF8Length(S) > 300 then S := UTF8Copy(S, 1, 300) + '…';
  Input.Text := Format(PJT('Sobre este trecho da documentação: "%s"'), [S]) + LineEnding + Input.Text;
  Input.SelStart := UTF8Length(Input.Text);
  Rebuild; FocusInput;
end;

procedure TPJChatPanel.ShowOrigin(const ARef: string);
var K: Integer;
begin
  K := FDoc.Survey.IndexOfReq(ARef);
  if K >= 0 then begin ShowOrigin(FDoc.Survey.Requirements[K].Item); Exit; end;
  if FDoc.Decisions.IndexOf(ARef) >= 0 then begin ShowDoubt(ARef); Exit; end;
  if FDoc.Refs.IndexOf(ARef) >= 0 then
  begin
    FShown := Max(FShown, FDoc.Conversation.Count - FDoc.Refs[FDoc.Refs.IndexOf(ARef)].Turn + 5);
    Rebuild;
    if View.IndexOfId('refd-' + FDoc.Refs[FDoc.Refs.IndexOf(ARef)].Id) >= 0 then View.ScrollToItem(View.IndexOfId('refd-' + FDoc.Refs[FDoc.Refs.IndexOf(ARef)].Id));
    Exit;
  end;
  if FDoc.Survey.IndexOf(ARef) < 0 then Exit;
  { escrito a mao, sem fala: o cartao do assunto mostra a resposta }
  if (PJFindQuote(FDoc, FDoc.Survey[FDoc.Survey.IndexOf(ARef)].Quote) < 0) and (FDoc.Survey[FDoc.Survey.IndexOf(ARef)].Turn < 0) then ShowTopic(ARef)
  else ShowSource(ARef);
end;

procedure TPJChatPanel.ShowTopic(const AItem: string);
begin
  if FEditing <> '' then CancelEdit;
  FTopic := AItem;
  Rebuild;
  if View.IndexOfId('assunto') >= 0 then View.ScrollToItem(View.IndexOfId('assunto'));
end;

procedure TPJChatPanel.ShowUnderstanding;
begin
  FShowAll := True; FTopic := '';
  Rebuild;
  if View.IndexOfId('entendimento') >= 0 then View.ScrollToItem(View.IndexOfId('entendimento'))
  else if View.IndexOfId('conflito') >= 0 then View.ScrollToItem(View.IndexOfId('conflito'));
end;

{ rola ate a fala que sustenta a resposta }
procedure TPJChatPanel.ShowSource(const AItem: string);
var K, N: Integer;
begin
  K := FDoc.Survey.IndexOf(AItem);
  if K < 0 then Exit;
  N := PJFindQuote(FDoc, FDoc.Survey[K].Quote);
  if N < 0 then N := FDoc.Survey[K].Turn;
  if N < 0 then Exit;
  if FDoc.Conversation.Count - N > FShown then begin FShown := FDoc.Conversation.Count - N + 5; Rebuild; end;
  if View.IndexOfId('f' + IntToStr(N)) >= 0 then View.ScrollToItem(View.IndexOfId('f' + IntToStr(N)));
end;

procedure TPJChatPanel.EditItem(const AItem: string);
var K: Integer;
begin
  K := FDoc.Survey.IndexOf(AItem);
  if (K < 0) or (FReadOnlyReason <> '') then Exit;
  if FEditing = '' then FDraft := Input.Text;
  FTopic := '';
  FEditing := FDoc.Survey[K].Id;
  Input.Text := FDoc.Survey[K].Value;
  Rebuild;
  FocusInput;
  Input.SelectAll;
end;

procedure TPJChatPanel.AskSheet(const ALabel, AText: string; AEnd: TPJSheetEvent);
begin
  if FReadOnlyReason <> '' then Exit;
  if FEditing <> '' then CancelEdit;
  FDraft := Input.Text; FTopic := '';
  FEditing := 'ficha'; FSheetLabel := ALabel; FSheetEnd := AEnd; Input.Text := AText;
  Rebuild; FocusInput;
end;

procedure TPJChatPanel.CancelEdit;
begin
  if FEditing = '' then Exit;
  if FEditing = 'aprovacao' then FTalk.CancelAsk;
  FEditing := ''; FAnswering := ''; FOpinionEdit := False; FNewDoubt := False; FConflictNote := False; FRefMode := rmNone;
  Input.Text := FDraft; FDraft := '';
  Rebuild;
end;

procedure TPJChatPanel.DecideUpdate(AIndex: Integer; AUse: Boolean);
var U: TPJSurveyUpdate; I: Integer; Err: string;
begin
  U := FWaiting[AIndex];
  for I := AIndex to High(FWaiting) - 1 do FWaiting[I] := FWaiting[I + 1];
  SetLength(FWaiting, Length(FWaiting) - 1);
  if AUse and not PJAcceptUpdate(FDoc, U, FReply, Err) then FState.Note(Err);
  Rebuild;
  if AUse then begin if Assigned(OnChanged) then OnChanged(Self); MaybeRead; end
  else if U.State = assEstimated then EditItem(U.Item);
end;

procedure TPJChatPanel.ConfirmClick;
var Err: string;
begin
  FShowAll := False;
  if not PJConfirmUnderstanding(FDoc, Err) then FState.Note(Err);
  Rebuild;
  View.ScrollToEnd;
  if Assigned(OnChanged) then OnChanged(Self);
  MaybeAssess;
end;

{ confirmado o resumo, a avaliacao vem sozinha }
procedure TPJChatPanel.MaybeAssess;
var Spec: TPJAskSpec;
begin
  if FDoc.Survey.Confirmed and (FDoc.FeasibilityLock <> '') and (FDoc.ConflictLock = '') and (FDoc.Decisions.OpenCount = 0) and
    (FDraftScope <> FDoc.ScopeText) and (FReadOnlyReason = '') and not FAsker.Busy and CanChain(Spec) then AskFeasibility;
end;

{ da para seguir para o proximo passo sem outro clique? So com a IA pronta e o
  envio ja permitido }
function TPJChatPanel.CanChain(out ASpec: TPJAskSpec): Boolean;
var Why: string;
begin
  Result := not Assigned(OnReply) and PJLoadAskSpec(ASpec, Why) and HasConsent(ASpec);
end;

function TPJChatPanel.CanGoOn: Boolean;
var Spec: TPJAskSpec;
begin
  Result := (FReadOnlyReason = '') and CanChain(Spec);
end;

{ ---------------- o assistente: avancar ---------------- }

{ o cartao da vez. A ordem e a do que segura o resto }
function TPJChatPanel.StepCard: Integer;
const
  FIRST: array[0..12] of string = ('permissao', 'falha', 'conflito', 'duvida', 'duvidas', 'objetivo', 'referencia', 'escolha', 'quebrada', 'revisao', 'entendimento', 'fechar', 'avaliar');
  LAST_: array[0..7] of string = ('parecer', 'documentar', 'documento', 'preparar', 'fichas', 'executar', 'finalizar', 'config');
var Id: string; I: Integer;

  function Has(const AId: string): Boolean;
  begin
    I := View.IndexOfId(AId); Result := (I >= 0) and (View.Item(I).Buttons <> nil);
  end;

  function Starts(const AId: string): Boolean;
  var K: Integer;
  begin
    Result := False;
    for K := 0 to View.Count - 1 do
    begin
      if (Pos(AId, View.Item(K).Id) <> 1) or (View.Item(K).Buttons = nil) then Continue;
      { a tarefa que ja fechou fica na tela so para ver ou ajustar: nao e o proximo passo }
      if (AId = 'ag-') and (View.Item(K).Accent = clSuiteSuccess) and not View.Item(K).MainButton then Continue;
      I := K; Exit(True);
    end;
  end;

begin
  if Starts('espera-') then Exit(I);
  for Id in FIRST do if Has(Id) then Exit(I);
  for Id in PJ_APPROVAL_CARDS do if (Id <> 'preparar') and Has(Id) then Exit(I);
  for Id in LAST_ do
  begin
    { o programa trabalhando na peca vem antes da proxima tarefa }
    if (Id = 'executar') and (Starts('ag-') or Starts('ago-')) then Exit(I);
    if Has(Id) then Exit(I);
  end;
  Result := -1;
end;

{ escolha de verdade, permissao de envio ou programa trabalhando: o Avancar mostra
  o cartao e nao decide pela pessoa }
function TPJChatPanel.IsChoice(AItem: Integer): Boolean;
const CHOICES = ' permissao conflito duvida duvidas objetivo referencia escolha quebrada ';
var M: TAIChatItem; S: string; Id: string;
begin
  M := View.Item(AItem);
  if (Pos(' ' + M.Id + ' ', CHOICES) > 0) or (Pos('espera-', M.Id) = 1) then Exit(True);
  for Id in PJ_APPROVAL_CARDS do if (Id = M.Id) and (Id <> 'preparar') then Exit(True);
  if M.Kind = cikFail then Exit(False);
  Result := not M.MainButton or ((Pos('ag-', M.Id) = 1) and (M.Accent <> clSuiteSuccess));
  for S in M.Buttons do Result := Result or (S = PJT('Continuar como está'));
end;

function TPJChatPanel.NextText: string;
var K: Integer;
begin
  if FReadOnlyReason <> '' then Exit(FReadOnlyReason);
  if Working then Exit(PJT('Aguardando a resposta'));
  if FDoc.FinishedAt > 0 then Exit(PJT('Projeto finalizado.'));
  K := StepCard;
  if K >= 0 then
  begin
    if not IsChoice(K) then Exit(Format(PJT('Próximo passo: %s'), [View.Item(K).Buttons[0]]));
    if (View.Item(K).Id = 'fichas') and (Sheets <> nil) and Sheets.Running then Exit(Sheets.Progress);
    if Pos('ag-', View.Item(K).Id) = 1 then
    begin
      if Agents <> nil then Result := Agents.Live(View.Item(K).Id) else Result := '';
      if Result = '' then Result := View.Item(K).Title;
      Exit;
    end;
    Exit(PJT('Falta a sua escolha, no cartão da conversa.'));
  end;
  if FDoc.Survey.Confirmed then begin if FDoc.DecisionLock <> '' then Result := FDoc.DecisionLock else Result := PJPhaseInfo(FDoc, PJPhase(FDoc)).Hint; end
  else if FDoc.Conversation.Count = 0 then Result := PJT('Conte o que você quer construir.')
  else if PJCanClose(FDoc) then Result := Format(PJT('Próximo passo: %s'), [PJT('Ver o resumo')])
  else Result := PJT('Responda à pergunta, ou avance e eu decido o resto.');
end;

function TPJChatPanel.Working: Boolean;
begin
  Result := FAsker.Busy or FDraw.Busy or ((FPending <> '') and not FConsentWait);
end;

procedure TPJChatPanel.ShowSummary(AForce: Boolean);
var Ask: string;
begin
  FWaiting := nil;
  if not PJCloseSurvey(FDoc, AForce, Ask) then FState.Note(PJT('Conte o que você quer construir.'));
  Rebuild;
  if View.IndexOfId('entendimento') >= 0 then View.ScrollToItem(View.IndexOfId('entendimento')) else View.ScrollToEnd;
  if Assigned(OnChanged) then OnChanged(Self);
  MaybeRead;
end;

{ leva a tela ao cartao da vez }
procedure TPJChatPanel.GoToStep;
begin
  FShowAll := False;
  Rebuild;
  if StepCard >= 0 then View.ScrollToItem(StepCard) else View.ScrollToEnd;
end;

procedure TPJChatPanel.Advance;
var K: Integer; Spec: TPJAskSpec; Why: string;
begin
  if FReadOnlyReason <> '' then Exit;
  PJLogEvent('Assistente', 'avancar', NextText);
  { texto digitado vai primeiro: avancar nao joga fora o que a pessoa escreveu }
  if (Trim(Input.Text) <> '') and not Working then begin Send; Exit; end;
  if FEditing <> '' then CancelEdit;
  if FShowAll then begin FShowAll := False; Rebuild; end;
  if Working then begin View.ScrollToEnd; Exit; end;
  K := StepCard;
  if K >= 0 then
  begin
    if IsChoice(K) then View.ScrollToItem(K) else View.PressButton(K, 0);
    Exit;
  end;
  if FDoc.Survey.Confirmed then Exit;
  if FDoc.Conversation.Count = 0 then begin FState.Note(PJT('Conte o que você quer construir.')); Rebuild; FocusInput; Exit; end;
  if not PJCanClose(FDoc) and not Assigned(OnReply) and PJLoadAskSpec(Spec, Why) then SendText(PJT(PJ_FINISH)) else ShowSummary(True);
end;

{ "pode implementar": a pessoa mandou seguir. Vale como o Avancar, sem mais perguntas }
function TPJChatPanel.HearGo: Boolean;
var S: string; K, I: Integer; Spec: TPJAskSpec; Why: string;
begin
  Result := False; S := Trim(Input.Text);
  if (FDoc.Mode <> pmAssisted) or FToAnalyst or (FDoc.Conversation.Count = 0) then Exit;
  K := StepCard;
  if not PJWantsGo(S) and not (PJSaysYes(S) and (K >= 0) and (View.Item(K).Id = 'entendimento')) then Exit;
  if FDoc.Survey.IndexOf(PJ_RESULT) >= 0 then
    if not FDoc.Survey.Confirmed and not FDoc.Survey.Resolved(FDoc.Survey.IndexOf(PJ_RESULT)) then Exit;
  { o que ele acabou de perguntar precisa de um valor: a IA escolhe }
  if not FDoc.Survey.Confirmed then
    for I := 0 to FDoc.Survey.Count - 1 do
      if (FDoc.Survey[I].State = assAsking) and (Assigned(OnReply) or PJLoadAskSpec(Spec, Why)) then Exit;
  Result := True; Input.Clear; FResume := ''; FState.Clear;
  if not FDoc.Survey.Complete then
  begin
    PJAddAnalystTurn(FDoc, S, PJT('Pronto, confira o resumo.'));
    ShowSummary(True); Exit;
  end;
  { troca que esperava o sim: vale o que a pessoa disse antes }
  if not FDoc.Survey.Confirmed and (FWaiting <> nil) then
  begin
    PJAddAnalystTurn(FDoc, S, PJT('Pronto, confira o resumo.'));
    ShowSummary(True); Exit;
  end;
  if (K >= 0) and IsChoice(K) then PJAddAnalystTurn(FDoc, S, PJT('Falta a sua escolha, no cartão da conversa.')) else PJAddAnalystTurn(FDoc, S, PJT('Certo, seguindo.'));
  Rebuild;
  Advance;
  if Assigned(OnChanged) then OnChanged(Self);
end;

procedure TPJChatPanel.ExecPress(const ACaption: string);
var T: TPJTask; Err: string;
begin
  Err := '';
  if ACaption = PJT('Finalizar o projeto') then begin if PJFinishProject(FDoc, Who, Err) then Err := PJT('Projeto finalizado. Salve o arquivo.'); end
  else if ACaption = PJT('Reabrir o projeto') then PJReopenProject(FDoc)
  else
  begin
    T := PJNextTask(FDoc);
    if T = nil then begin Rebuild; Exit; end;
    if ACaption = PJT('Ver a ficha') then begin if Sheets <> nil then Sheets.Open(T.Id); Exit; end;
    if ACaption = PJT('Ver a tarefa') then begin if Assigned(OnOpenTask) then OnOpenTask(Self, T.Id); Exit; end;
    if ACaption <> PJT('Conferi, concluir a tarefa') then begin if (Agents <> nil) and Assigned(Agents.OnOpenTool) then Agents.OnOpenTool(Self, T.Id); Exit; end;
    PJConcludeTask(FDoc, T.Id, Who, Err);
  end;
  if Err <> '' then FState.Note(Err);
  if Assigned(OnChanged) then OnChanged(Self);
  Rebuild; View.ScrollToEnd;
end;

procedure TPJChatPanel.UseObjective;
var Err: string;
begin
  if not PJApplyAnalystObjective(FDoc, FReply, Err) then begin FState.Note(Err); Exit; end;
  FReply.HasObjective := False; FObjectiveUsed := True;
  Rebuild;
  if Assigned(OnChanged) then OnChanged(Self);
end;

procedure TPJChatPanel.UseDoubts;
begin
  PJAddAnalystDoubts(FDoc, FReply);
  FReply.Doubts := nil; FDoubtsUsed := True;
  Rebuild;
  if Assigned(OnChanged) then OnChanged(Self);
end;

procedure TPJChatPanel.QuickClick(Sender: TObject);
begin
  QuickPress(TSuiteButton(Sender).Tag);
end;

function TPJChatPanel.QuickCaption(I: Integer): string;
begin
  if (I < 0) or (I > High(FQuickButtons)) then Exit('');
  Result := FQuickButtons[I].Caption;
end;

function TPJChatPanel.IsQuick(AButton: TControl): Boolean;
begin
  Result := (AButton.Parent = FQuick) or (AButton = StripButton) or (AButton = FAttachDrops[0]) or (AButton = FAttachDrops[1]) or (AButton = FAttachDrops[2]);
end;

procedure TPJChatPanel.QuickPress(I: Integer);
begin
  if QuickCaption(I) = '' then Exit;
  if FEditing <> '' then begin CancelEdit; FocusInput; Exit; end;
  if FExamples then
  begin
    { exemplo so preenche: quem envia e a pessoa }
    Input.Text := StringReplace(QuickCaption(I), '…', ' ', []);
    FocusInput;
    Exit;
  end;
  { atalho e resposta; o rascunho, se houver, vai junto }
  if Trim(Input.Text) = '' then Input.Text := QuickCaption(I) else Input.Text := QuickCaption(I) + '. ' + Input.Text;
  Send;
end;

procedure TPJChatPanel.FocusInput;
begin
  if Input.CanFocus then Input.SetFocus;
  Input.SelStart := Length(Input.Text);
end;

{ ---------------- o que nao combina (MA06) ---------------- }

{ nao interrompe a cada resposta: espera a pausa, a nao ser que mexa com o que
  esta sendo perguntado agora }
function TPJChatPanel.ShownConflict: Integer;
var I, K: Integer; Asked: Boolean; S: string;
begin
  Result := FDoc.Conflicts.FirstOpen;
  if (FDoc.Mode <> pmAssisted) or (Result < 0) or FDoc.Survey.Complete then Exit;
  Asked := False;
  for I := 0 to FDoc.Survey.Count - 1 do
  begin
    if FDoc.Survey[I].State <> assAsking then Continue;
    Asked := True;
    for K := 0 to High(FDoc.Conflicts[Result].Sides) do
    begin
      S := FDoc.Conflicts[Result].Sides[K].Ref;
      if FDoc.Survey.IndexOfReq(S) >= 0 then S := FDoc.Survey.Requirements[FDoc.Survey.IndexOfReq(S)].Item;
      if SameText(S, FDoc.Survey[I].Id) then Exit;
    end;
  end;
  if Asked then Result := -1;
end;

procedure TPJChatPanel.ConflictButton(const S: string);
var K, I: Integer; W: TPJWay; Err: string; X: TAIConflict;
begin
  K := ShownConflict;
  if (K < 0) or (FReadOnlyReason <> '') then Exit;
  X := FDoc.Conflicts[K];
  if S = PJT('Não é problema, porque…') then
  begin
    if FEditing = '' then FDraft := Input.Text;
    FTopic := ''; FAnswering := ''; FOpinionEdit := False; FNewDoubt := False; FRefMode := rmNone;
    FEditing := X.Id; FConflictNote := True;
    Input.Text := ''; Rebuild; FocusInput;
    Exit;
  end;
  if S = PJT('Quero pensar em outra saída') then
  begin
    SendText(Format(PJT('%s e %s não combinam: %s Quero pensar em outra saída.'),
      [PJConflictLabel(FDoc, X.Sides[0].Ref), PJConflictLabel(FDoc, X.Sides[High(X.Sides)].Ref), X.Reason]));
    Exit;
  end;
  if S = PJT('Corrigir a resposta') then
  begin
    for I := 0 to High(X.Sides) do
    begin
      K := FDoc.Survey.IndexOf(X.Sides[I].Ref);
      if FDoc.Survey.IndexOfReq(X.Sides[I].Ref) >= 0 then K := FDoc.Survey.IndexOf(FDoc.Survey.Requirements[FDoc.Survey.IndexOfReq(X.Sides[I].Ref)].Item);
      if K >= 0 then begin EditItem(FDoc.Survey[K].Id); Exit; end;
    end;
    Exit;
  end;
  Err := '';
  if S = PJT('É um problema') then PJConfirmConflict(FDoc, X.Id)
  else
    for W in PJConflictWays(FDoc, K) do
      if W.Caption = S then begin PJSolveConflict(FDoc, X.Id, W, Err); Break; end;
  if Err <> '' then FState.Note(Err);
  Rebuild;
  if View.IndexOfId('conflito') >= 0 then View.ScrollToItem(View.IndexOfId('conflito')) else View.ScrollToEnd;
  if Assigned(OnChanged) then OnChanged(Self);
  MaybeRead;
end;

procedure TPJChatPanel.MaybeRead;
var Spec: TPJAskSpec; Mark, Why: string;
begin
  if (FDoc.Mode <> pmAssisted) or (FReadOnlyReason <> '') or not FDoc.Survey.Complete or FDoc.Survey.Confirmed or (FDoc.ConflictLock <> '') or
    (Length(FWaiting) > 0) or (FPending <> '') or (FEditing <> '') or Assigned(OnReply) or FAsker.Busy or FDraw.Busy then Exit;
  Mark := PJConflictMark(FDoc);
  if (Mark = FDoc.Conflicts.Checked) or (Mark = FReading) or not PJLoadAskSpec(Spec, Why) or not HasConsent(Spec) then Exit;
  Spec.Temperature := 0.1;
  Spec.System := 'Você confere se os requisitos de um projeto combinam entre si. Gere somente o contrato JSON solicitado.';
  Spec.Prompt := PJCongruencePrompt(FDoc);
  Spec.Context := PJCongruenceContext(FDoc);
  Spec.Check := @PJCheckCongruence;
  FAsker.OnCancelled := @AskCancelled;
  FReading := Mark;
  FAsker.Start(Spec, FState, 'Conferindo se tudo combina', '', @ReadEnd);
  Rebuild;
end;

procedure TPJChatPanel.ReadEnd(AOk: Boolean; const AAnswer, AModel: string; ATries: Integer);
var L: TPJSuspicions; Why: string;
begin
  { mudou enquanto lia: o que a IA achou e do texto antigo }
  if AOk and (FReading = PJConflictMark(FDoc)) and PJParseCongruence(AAnswer, L, Why, PJCongruenceContext(FDoc)) then
  begin
    PJApplyCongruence(FDoc, L, FReading);
    if Assigned(OnChanged) then OnChanged(Self);
  end
  else if not AOk then
  begin
    { nao trava nem pede de novo: as contas ja foram feitas }
    FState.Clear;
    FState.Note('A IA não conseguiu conferir se tudo combina. As contas do programa foram feitas.');
  end;
  Rebuild;
  MaybeRead;
  { a pessoa confirmou enquanto a IA ainda conferia }
  MaybeAssess;
end;

{ ---------------- imagens e referencias (MA05) ---------------- }

function TPJChatPanel.ProjectFile: string;
begin
  if Assigned(OnProjectFile) then Result := OnProjectFile() else Result := '';
end;

procedure TPJChatPanel.ForgetPictures;
begin
  View.Clear; FPics.Clear;
  Rebuild;
end;

function TPJChatPanel.RefPicture(I: Integer; const ACaption: string): TAIChatImage;
begin
  Result.Picture := FPics.Thumb(FDoc, ProjectFile, I);
  Result.Caption := ACaption; Result.Detail := '';
end;

function TPJChatPanel.OpenChoice: TPJIntArray;
var I, K: Integer;
begin
  Result := nil;
  if FDoc.Mode <> pmAssisted then Exit;
  K := FDoc.Refs.FirstWaiting;
  if (K < 0) or (FDoc.Refs[K].Choice = '') then Exit;
  for I := 0 to FDoc.Refs.Count - 1 do
    if (FDoc.Refs[I].State = arsShown) and SameText(FDoc.Refs[I].Choice, FDoc.Refs[K].Choice) and (Length(Result) < 3) then
    begin SetLength(Result, Length(Result) + 1); Result[High(Result)] := I; end;
end;

{ so as que valem ou esperam a pessoa }
function TPJChatPanel.BrokenRef: Integer;
begin
  for Result := 0 to FDoc.Refs.Count - 1 do
    if (FDoc.Refs[Result].Kind = arkImage) and (FDoc.Refs[Result].State <> arsRejected) and
      (FPics.State(FDoc, ProjectFile, Result) in [rfMissing, rfChanged]) then Exit;
  Result := -1;
end;

function TPJChatPanel.AttachCount: Integer;
begin
  Result := Length(FAttached);
end;

procedure TPJChatPanel.DropAttachments;
var I: Integer;
begin
  for I := 0 to High(FAttached) do begin FAttachPics[I].Picture.Clear; FAttached[I].Thumb.Free; end;
  FAttached := nil;
end;

function TPJChatPanel.Attach(const AFile, ATitle: string): Boolean;
var Bmp: TBitmap; Err: string; R: TSearchRec;
begin
  Result := False;
  if (FDoc.Mode <> pmAssisted) or (FReadOnlyReason <> '') then Exit;
  if FEditing <> '' then CancelEdit;
  if Length(FAttached) >= PJ_MAX_ATTACH then begin FState.Note(PJT('Até 3 imagens por mensagem.')); Exit; end;
  if FindFirst(AFile, faAnyFile, R) = 0 then
  begin
    FindClose(R);
    if R.Size > PJ_REF_MAX_BYTES then
    begin FState.Note(Format(PJT('%s passa de 20 MB. Envie uma cópia menor.'), [ExtractFileName(AFile)])); Exit; end;
  end;
  Bmp := PJLoadPicture(AFile, 200, Err);
  if Bmp = nil then begin FState.Note(Err); Exit; end;
  SetLength(FAttached, Length(FAttached) + 1);
  FAttached[High(FAttached)].FileName := AFile; FAttached[High(FAttached)].Title := ATitle; FAttached[High(FAttached)].Thumb := Bmp;
  FAttachPics[High(FAttached)].Picture.Assign(Bmp);
  FState.Clear;
  Rebuild; FocusInput;
  Result := True;
end;

procedure TPJChatPanel.DropFiles(const AFiles: array of string);
var F: string;
begin
  for F in AFiles do if not Attach(F, ChangeFileExt(ExtractFileName(F), '')) then Break;
end;

procedure TPJChatPanel.DetachClick(Sender: TObject);
var I, K: Integer;
begin
  K := TSuiteButton(Sender).Tag;
  if K > High(FAttached) then Exit;
  FAttached[K].Thumb.Free;
  for I := K to High(FAttached) - 1 do FAttached[I] := FAttached[I + 1];
  SetLength(FAttached, Length(FAttached) - 1);
  for I := 0 to PJ_MAX_ATTACH - 1 do
    if I <= High(FAttached) then FAttachPics[I].Picture.Assign(FAttached[I].Thumb) else FAttachPics[I].Picture.Clear;
  Rebuild; FocusInput;
end;

procedure TPJChatPanel.AttachClick(Sender: TObject);
var D: TOpenDialog; L: array of string; I: Integer;
begin
  D := TOpenDialog.Create(Self);
  try
    D.Filter := PJT('Imagens (PNG, JPEG, BMP)|*.png;*.jpg;*.jpeg;*.bmp');
    D.Options := D.Options + [ofFileMustExist, ofAllowMultiSelect];
    if not D.Execute then Exit;
    L := nil; SetLength(L, D.Files.Count);
    for I := 0 to D.Files.Count - 1 do L[I] := D.Files[I];
    DropFiles(L);
  finally
    D.Free;
  end;
end;

{ imagem copiada de outro programa. Texto na area de transferencia tem a vez:
  planilha e editor copiam os dois }
function TPJChatPanel.PasteImage: Boolean;
var Pic: TPicture; Png: TPortableNetworkGraphic; F: string;
begin
  Result := False;
  if (FDoc.Mode <> pmAssisted) or Clipboard.HasFormat(CF_Text) or not Clipboard.HasPictureFormat then Exit;
  Pic := TPicture.Create; Png := TPortableNetworkGraphic.Create;
  try
    try
      Pic.Assign(Clipboard);
      if (Pic.Graphic = nil) or Pic.Graphic.Empty then Exit;
      Png.Assign(Pic.Graphic);
      ForceDirectories(PJDraftFolder);
      F := PJDraftFolder + 'colada-' + FormatDateTime('yyyymmdd"-"hhnnsszzz', Now) + '.png';
      Png.SaveToFile(F);
      Attach(F, PJT('Imagem colada'));
      Result := True;
    except
      on E: Exception do begin FState.Note(Format(PJT('Não foi possível colar a imagem: %s'), [E.Message])); Result := True; end;
    end;
  finally
    Pic.Free; Png.Free;
  end;
end;

{ imagem, ou mensagem que comeca por um endereco: guarda e pergunta o que vale.
  Nao depende de IA }
function TPJChatPanel.SendAttached: Boolean;
var Files, Titles: TPJStrings; I, N, First: Integer; Err, A, Rest: string;
begin
  Result := False;
  if FDoc.Mode <> pmAssisted then Exit;
  Rest := Trim(Input.Text); First := FDoc.Refs.Count;
  if Length(FAttached) > 0 then
  begin
    Files := nil; Titles := nil; N := Length(FAttached);
    SetLength(Files, N); SetLength(Titles, N);
    for I := 0 to N - 1 do begin Files[I] := FAttached[I].FileName; Titles[I] := FAttached[I].Title; end;
    N := PJAddImages(FDoc, ProjectFile, Rest, Files, Titles, Err);
    Result := True;
    { nada entrou: a imagem e o texto ficam no campo }
    if N = 0 then begin FState.Note(Err); Exit; end;
    DropAttachments;
    if N <> Length(Files) then FState.Note(Err) else FState.Clear;
    if N > 1 then Rest := '';       { o comentario vale para todas: pergunta de cada uma }
  end
  else if PJSplitAddress(Input.Text, A, Rest) then
  begin
    Result := True;
    if PJAddAddress(FDoc, Input.Text, Err) = '' then begin FState.Note(Err); Exit; end;
    FState.Clear;
  end
  else Exit;
  Input.Clear; FResume := ''; FTopic := ''; FGallery := False;
  if FDoc.Refs.FirstWaiting = First then
  begin
    FRefId := FDoc.Refs[First].Id;
    FRefText := Trim(StringReplace(StringReplace(Rest, #13, '', [rfReplaceAll]), #10, ' ', [rfReplaceAll]));
  end;
  Rebuild;
  I := View.IndexOfId('referencia');
  if I >= 0 then begin View.ScrollToEnd; View.FocusCard(I); end;
  if Assigned(OnChanged) then OnChanged(Self);
end;

procedure TPJChatPanel.Tell(const AText: string);
begin
  if FNeedConfig or FAsker.Busy or FDraw.Busy or (FPending <> '') then Exit;
  SendText(AText);
end;

procedure TPJChatPanel.EditRef(const AText: string; ALike: Boolean);
begin
  if (FReadOnlyReason <> '') or (FDoc.Refs.FirstWaiting < 0) then Exit;
  if FEditing = '' then FDraft := Input.Text;
  FTopic := ''; FAnswering := ''; FOpinionEdit := False; FNewDoubt := False;
  FRefId := FDoc.Refs[FDoc.Refs.FirstWaiting].Id; FEditing := FRefId;
  if ALike then FRefMode := rmLike else FRefMode := rmNote;
  Input.Text := AText;
  Rebuild; FocusInput;
end;

procedure TPJChatPanel.RefDecide(AState: TAIReferenceState; const ANote: string);
var K: Integer; Err, S, Note: string;
begin
  Note := ANote;       { pode ser o FRefText, que e limpo aqui dentro }
  K := FDoc.Refs.FirstWaiting;
  if K < 0 then Exit;
  S := FDoc.Refs[K].Id + ' ' + FDoc.Refs[K].Title;
  if not PJDecideRef(FDoc, FDoc.Refs[K].Id, AState, Note, Err) then begin FState.Note(Err); Exit; end;
  FRefId := ''; FRefText := '';
  Rebuild; View.ScrollToEnd;
  if Assigned(OnChanged) then OnChanged(Self);
  if AState = arsRejected then begin FocusInput; Exit; end;
  { com outra esperando, o analista so entra depois da ultima }
  if FDoc.Refs.FirstWaiting < 0 then Tell(Format(PJT('Na imagem ou página %s, vale: %s'), [S, Note]));
  FocusInput;
end;

procedure TPJChatPanel.RefButton(const S: string);
var K: Integer;
begin
  K := FDoc.Refs.FirstWaiting;
  if K < 0 then Exit;
  if S = PJT('Não usar') then RefDecide(arsRejected, PJT('Não usar'))
  else if S = PJT('Guardar') then RefDecide(arsConfirmed, FRefText)
  else if S = PJT('Mudar o texto') then EditRef(FRefText, False)
  else if S = PJT('Abrir a página') then
  begin
    if AIIsWebAddress(FDoc.Refs[K].Location) and not OpenURL(FDoc.Refs[K].Location) then FState.Note(PJT('Este endereço não abre no navegador.'));
  end
  else if (S = PJT('Outra coisa')) or (S = PJT('Escrever o que vale')) then EditRef('', False)
  else RefDecide(arsConfirmed, S);
end;

procedure TPJChatPanel.Choose(AOption: Integer; const AChange: string);
var L: TPJIntArray; Err, S: string;
begin
  L := OpenChoice;
  if (AOption < 0) or (AOption > High(L)) then Exit;
  S := FDoc.Refs[L[AOption]].Title;
  if FDoc.Refs[L[AOption]].Detail <> '' then S := S + ' (' + FDoc.Refs[L[AOption]].Detail + ')';
  StopDraw;
  if not PJChooseRef(FDoc, FDoc.Refs[L[AOption]].Id, AChange, Err) then begin FState.Note(Err); Exit; end;
  FRefId := '';
  Rebuild; View.ScrollToEnd;
  if Assigned(OnChanged) then OnChanged(Self);
  if AChange = '' then Tell(Format(PJT('Escolhi: %s'), [S])) else Tell(Format(PJT('Escolhi: %s'), [S]) + '. ' + AChange);
  FocusInput;
end;

procedure TPJChatPanel.RejectAll;
var Err: string;
begin
  if Length(OpenChoice) = 0 then Exit;
  StopDraw;
  if not PJRejectChoice(FDoc, FDoc.Refs[OpenChoice[0]].Choice, Err) then begin FState.Note(Err); Exit; end;
  Rebuild; View.ScrollToEnd;
  if Assigned(OnChanged) then OnChanged(Self);
  Tell(PJT('Nenhum destes serve.'));
  FocusInput;
end;

procedure TPJChatPanel.ChoiceButton(AButton: Integer);
var N: Integer;
begin
  N := Length(OpenChoice);
  if AButton < N then Choose(AButton, '')
  else if AButton = N then EditRef(PJT('Parecido com o 1, mas') + ' ', True)
  else if AButton = N + 1 then RejectAll
  else DrawOptions;
end;

function TPJChatPanel.CanDraw(out ASpec: TPJAskSpec): Boolean;
var Why: string;
begin
  Result := PJLoadAskSpec(ASpec, Why) and PJCanDraw(ASpec);
end;

procedure TPJChatPanel.DrawOptions;
var L: TPJIntArray; W: TPJDrawWork; Spec: TPJAskSpec; I: Integer; S, Why: string;
begin
  L := OpenChoice;
  if (Length(L) = 0) or (FReadOnlyReason <> '') or FAsker.Busy or FDraw.Busy or not CanDraw(Spec) then Exit;
  ForceDirectories(PJDraftFolder);
  S := FormatDateTime('yyyymmdd"-"hhnnsszzz', Now);
  W := TPJDrawWork.Create(Spec);
  SetLength(W.Prompts, Length(L)); SetLength(W.Ids, Length(L)); SetLength(W.Files, Length(L));
  for I := 0 to High(L) do
  begin
    W.Prompts[I] := PJDrawPrompt(FDoc.Refs[L[I]].Title, FDoc.Refs[L[I]].Detail, FDoc.ObjectiveShort);
    W.Ids[I] := FDoc.Refs[L[I]].Id;
    W.Files[I] := PJDraftFolder + Format('desenho-%s-%d.png', [S, I + 1]);
  end;
  FDrawFailed := False;
  if not FDraw.Start(W, Why) then begin FState.Note(Why); Exit; end;
  FState.OnCancel := @DrawCancel;
  FState.Waiting('Desenhando as opções');
  Rebuild; View.ScrollToEnd;
end;

procedure TPJChatPanel.DrawDone(Sender: TObject; AOk: Boolean; const AAnswer, AReason: string; ATries: Integer);
var W: TPJDrawWork; I: Integer; Err, Place: string;
begin
  W := FDraw.Work as TPJDrawWork; Err := '';
  { o que ficou pronto serve, mesmo que o seguinte tenha falhado }
  if W.Done > 0 then PJIllustrate(FDoc, ProjectFile, W.Ids, W.Files, W.Done, Err);
  for I := 0 to High(W.Files) do DeleteFile(W.Files[I]);
  FState.Clear;
  if not AOk then
  begin
    if W.Kind = imgGemini then Place := PJProviderText(llmGemini) else Place := PJProviderText(llmOpenAI);
    { com parte pronta, tentar de novo pagaria outra vez pelo que ja veio }
    FDrawFailed := W.Done = 0;
    if FDrawFailed then FState.Failed(PJClassifyAsk(AReason), Place, AReason, 'As opções continuam aqui, por escrito.', 0)
    else FState.Note(PJT('Nem todos os desenhos ficaram prontos. As opções sem desenho valem pelo texto.'));
  end
  else if Err <> '' then FState.Note(Err);
  Rebuild;
  if View.IndexOfId('escolha') >= 0 then View.ScrollToItem(View.IndexOfId('escolha'));
  if Assigned(OnChanged) then OnChanged(Self);
end;

procedure TPJChatPanel.StopDraw;
begin
  if not FDraw.Busy then Exit;
  FDraw.Cancel; FState.Clear;
end;

procedure TPJChatPanel.DrawCancel(Sender: TObject);
begin
  StopDraw;
  FState.Note('Desenho cancelado. O que já foi pedido pode ser cobrado.');
  Rebuild;
end;

{ "2", "o segundo", "nenhum destes" ou "parecido com o 2, mas mais baixo".
  Qualquer outra frase vai para o analista }
function TPJChatPanel.PickOption(const AText: string): Boolean;
const
  FIRST: array[0..2, 0..3] of string = (('1', 'o 1', 'o primeiro', 'a primeira'), ('2', 'o 2', 'o segundo', 'a segunda'), ('3', 'o 3', 'o terceiro', 'a terceira'));
var S: string; I, K, N: Integer;
begin
  Result := False; N := Length(OpenChoice);
  if N = 0 then Exit;
  S := UTF8LowerCase(Trim(AText));
  while (S <> '') and (S[Length(S)] in ['.', '!', ' ']) do SetLength(S, Length(S) - 1);
  if FRefMode = rmLike then
  begin
    { o primeiro numero diz qual }
    for I := 1 to Length(S) do
      if S[I] in ['0'..'9'] then
      begin
        K := Ord(S[I]) - Ord('1');
        if (K < 0) or (K >= N) or ((I < Length(S)) and (S[I + 1] in ['0'..'9'])) then Exit;
        FDraft := ''; CancelEdit;
        Choose(K, AText);
        Exit(True);
      end;
    Exit;
  end;
  if (S = 'nenhum') or (S = 'nenhum destes') or (S = UTF8LowerCase(PJT('Nenhum destes'))) then begin Input.Clear; RejectAll; Exit(True); end;
  for K := 0 to N - 1 do
    for I := 0 to 3 do
      if (S = FIRST[K, I]) or (S = UTF8LowerCase(Format(PJT('É a opção %d'), [K + 1]))) then begin Input.Clear; Choose(K, ''); Exit(True); end;
end;

procedure TPJChatPanel.BrokenButton(AButton: Integer);
var K: Integer; D: TOpenDialog; Err, F: string;
begin
  K := BrokenRef;
  if K < 0 then Exit;
  Err := '';
  if AButton = 1 then PJDecideRef(FDoc, FDoc.Refs[K].Id, arsRejected, PJT('Não usar mais'), Err)
  else
  begin
    F := PJRefFile(FDoc, ProjectFile, K);
    if FPics.State(FDoc, ProjectFile, K) = rfMissing then
    begin
      D := TOpenDialog.Create(Self);
      try
        D.Filter := PJT('Imagens (PNG, JPEG, BMP)|*.png;*.jpg;*.jpeg;*.bmp');
        D.Options := D.Options + [ofFileMustExist];
        if not D.Execute then Exit;
        F := D.FileName;
      finally
        D.Free;
      end;
      if not PJIsPicture(F) then begin FState.Note(Format(PJT('%s não é PNG, JPEG nem BMP.'), [ExtractFileName(F)])); Exit; end;
    end;
    PJLocateRef(FDoc, ProjectFile, FDoc.Refs[K].Id, F, Err);
  end;
  if Err <> '' then FState.Note(Err) else FState.Clear;
  Rebuild; View.ScrollToEnd;
  if Assigned(OnChanged) then OnChanged(Self);
end;

procedure TPJChatPanel.GalleryClick(Sender: TObject);
begin
  FGallery := not FGallery;
  Rebuild;
  if View.IndexOfId('galeria') >= 0 then begin View.ScrollToItem(View.IndexOfId('galeria')); View.FocusCard(View.IndexOfId('galeria')); end;
end;

{ amplia, com as outras do mesmo lugar para comparar }
procedure TPJChatPanel.ViewImage(Sender: TObject; AItem, AImage: Integer);
var Id: string; I, K: Integer; L: TPJShownList; Mine: Boolean;
begin
  Id := View.Item(AItem).Id; L := nil;
  for I := 0 to FDoc.Refs.Count - 1 do
  begin
    if (FDoc.Refs[I].Kind <> arkImage) or (PJRefFile(FDoc, ProjectFile, I) = '') then Continue;
    if Id = 'galeria' then Mine := FDoc.Refs[I].State <> arsRejected
    else if Id = 'escolha' then begin Mine := False; for K in OpenChoice do Mine := Mine or (K = I); end
    else if Id = 'quebrada' then Mine := I = BrokenRef
    else Mine := (Id = 'f' + IntToStr(FDoc.Refs[I].Turn)) and not ((FDoc.Refs[I].Choice <> '') and (FDoc.Refs[I].State = arsShown));
    if not Mine then Continue;
    SetLength(L, Length(L) + 1);
    L[High(L)].FileName := PJRefFile(FDoc, ProjectFile, I);
    L[High(L)].Title := FDoc.Refs[I].Id + ' ' + FDoc.Refs[I].Title;
    L[High(L)].Detail := FDoc.Refs[I].Note;
    if FDoc.Refs[I].Source = arfAI then L[High(L)].Detail := Trim(PJT('Desenho feito por IA') + '. ' + FDoc.Refs[I].Detail);
  end;
  if (Agents <> nil) and (L = nil) then L := Agents.Shown(Id);
  Viewer.SetBounds(0, 0, ClientWidth, ClientHeight);
  Viewer.Open(L, AImage);
end;

procedure TPJChatPanel.ViewerClosed(Sender: TObject);
begin
  if Visible then FocusInput;
end;

{ ---------------- permissao, uma vez por projeto e provedor ---------------- }

function TPJChatPanel.HasConsent(const ASpec: TPJAskSpec): Boolean;
begin
  Result := (FConsentGiven = FDoc.Id + '|' + PJAskModel(ASpec)) or
    ((FDoc.Id <> '') and (ReadLocal('Permissao', FDoc.Id, '') = PJAskModel(ASpec)));
end;

procedure TPJChatPanel.GiveConsent(const ASpec: TPJAskSpec);
begin
  FConsentGiven := FDoc.Id + '|' + PJAskModel(ASpec);
  if FDoc.Id <> '' then WriteLocal('Permissao', FDoc.Id, PJAskModel(ASpec));
end;

end.
