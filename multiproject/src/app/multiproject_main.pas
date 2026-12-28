unit multiproject_main;

{ Tela do MultiProject no padrao da MultiSuite (multiproject/docs/LAYOUT.md):
  cabecalho, lateral com 7 etapas, barra da vista, vista central (Gantt, Rede,
  Quadro), painel de propriedades de 336 px e rodape com Validar / Gerar
  tarefas / Abrir na ferramenta.

  As vistas sao componentes genericos do CHATGPT (aiganttview, ainetworkview,
  aiboardview, airesourceview); o calculo e do nucleo (multiproject_*). Esta
  unit so liga eventos, campos e comandos. Fases futuras aparecem
  desabilitadas com a fase em que entram (Gerar tarefas: 6;
  acompanhamento e relatorios: 8).

  Recursos (fase 7): etapa 4 com a planilha de pessoas, maquinas e materiais
  e a importacao das maquinas do MultiCNC; secao 8 da pagina da tarefa com as
  atribuicoes; coluna Recursos no Gantt; vista Equipe com a superalocacao e
  arraste para reatribuir; nivelar e limpar o nivelamento na etapa 5. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, StrUtils, Math, DateUtils, Forms, Controls, Graphics, StdCtrls,
  ExtCtrls, ComCtrls, Grids, Dialogs, Menus, LCLType, LCLIntf,
  multisuite_controls, multisuite_icons, multisuite_i18n,
  aiprojectduration, aitaskgraph, aiworkcalendar, aicpmscheduler, aitasktype, aicostmodel,
  airesourceload, aiganttview, ainetworkview, aiboardview, airesourceview,
  multiproject_types, multiproject_document, multiproject_json, multiproject_graph,
  multiproject_schedule, multiproject_states, multiproject_examples, multiproject_views, multiproject_dpi,
  multiproject_resources, multiproject_kinds, multiproject_artifacts,
  multiproject_taskctx, multiproject_docstore, multiproject_rules, multiproject_templates, multiproject_lathe,
  multiproject_estimates, multiproject_bom, multiproject_pg_store, multiproject_pg_picker,
  multisuite_types, multisuite_registry, multisuite_launcher, multisuite_paths,
  multiproject_ai_contract, multiproject_ai_assist, multiproject_ask, multiproject_aidlg, multiproject_aiconfig, multiproject_newdlg, multiproject_finddlg, multiproject_decisiondlg, multiproject_review, multiproject_feasibility, multiproject_analyst, multiproject_refs, multiproject_chat, multiproject_known, multiproject_docpanel, multiproject_sheetpanel, multiproject_revpanel, multisuite_agentmsg, multiproject_agents, multiproject_agentcards, multiproject_agentwindow, multiproject_approverdlg, multiproject_peopledlg, multiproject_databasedlg, multiproject_log, multiproject_pg_bootstrap, multiproject_pg_link, multiproject_approvalsync, multiproject_phase, aiapprovallog, aichatview, aistepbar,
  aidecisionlog, aireviewcycle, aifeasibilitylog, aiunifiedllm, aillmproviders, multiproject_lang;

const
  PJ_APP_VERSION = '0.2.0.0';
  PJ_STEPS: array[0..6] of string = ('1  Objetivo', '2  Tarefas', '3  Relações',
    '4  Recursos', '5  Cronograma', '6  Acompanhar', '7  Relatórios');
  PAGE_TASK = 7;
  VIEW_GANTT = 0; VIEW_NETWORK = 1; VIEW_BOARD = 2; VIEW_TEAM = 3;

type
  TPJConsent = function(const ATitle, AText: string): Boolean of object;

  TMultiProjectForm = class(TForm)
  private
    FUpdating: Boolean;
    FDBProjectId: string;
    FDBRevision: Int64;
    FDBArtifactProjectFile: string; // local workspace anchor, independent of JSONB persistence
    ArtifactTimer: TTimer;
    ArtifactPathEdit, ScriptEdit: TEdit;
    OpenCNCButton, ScriptButton: TSuiteButton;
    LatheButton: TSuiteButton;
    FLoadedWork: string;           // trabalho mostrado ao abrir a tarefa
    ChainTitleLabel, SuggestTitleLabel: TLabel;
    FCheckingArtifacts: Boolean;
    FSelectedId: string;
    FIcons: array[TPJTaskKind] of TBitmap;
    BarTools: array of TSuiteButton;   { vistas e zoom, em linha }
    FButtons: array of record Button: TSuiteButton; Icon: TSuiteIconKind; Bare: Boolean; end;
    FRefreshQueued: Boolean;
    FSideWidth: Integer;
    FAIButtons: array of record Button: TSuiteButton; HintText: string; end;
    FAIItems: array of TMenuItem;
    FLoggedStatus: string;           // o ultimo aviso que foi para o registro
    FCreateAIButton: TSuiteButton;
    FGoOn, FGoConfirm, FGoRedo: Boolean;               // depois do texto, termina as fichas que a revisao mudou
    FPhaseDoc: string; FPhase: Integer;   // a ultima etapa mostrada
    FLook: Integer;                       // etapa anterior aberta pelo Voltar; -1 = a do projeto
    PhaseTip: THintWindow;
    FAskAnswer, FAskModel: string;
    FAskTries: Integer;
    { lugar de projeto de cada controle das paginas: rotulo que cresce empurra os de baixo }
    FFlow: array of record C: TControl; Page, Top, Height: Integer; end;
    Header: TSuiteHeader;
    WorkPanel, BarPanel: TPanel;
    procedure CheckArtifacts(Sender: TObject);
    procedure OpenToolClick(Sender: TObject);
    procedure LinkArtifactClick(Sender: TObject);
    procedure LinkDocumentClick(Sender: TObject);
    procedure OrganizeDocumentsClick(Sender: TObject);
    procedure OpenCNCClick(Sender: TObject);
    procedure GenerateClick(Sender: TObject);
    procedure GenerateAIClick(Sender: TObject);
    procedure AssistantAIClick(Sender: TObject);
    procedure ConfigureAIClick(Sender: TObject);
    procedure RefreshSuggestions;
    procedure SuggestionOpen(Sender: TObject);
    procedure AcceptSuggestions(Sender: TObject);
    procedure RejectSuggestions(Sender: TObject);
    procedure DecideSuggestions(Accept: Boolean);
    procedure TemplateClick(Sender: TObject);
    procedure LatheSheetClick(Sender: TObject);
    procedure BuildSidebar(S: TScrollBox);
    procedure BuildMenu;
    function SaveDatabase: Boolean;
    procedure OpenDBClick(Sender: TObject);
    procedure SaveDBClick(Sender: TObject);
    procedure DeleteDBClick(Sender: TObject);
    procedure SaveLocalClick(Sender: TObject);
    procedure SaveCopyClick(Sender: TObject);
    procedure SaveAsClick(Sender: TObject);
    function ConfirmDiscard: Boolean;
    procedure ShowTasks;
    procedure ChooseDBFolderClick(Sender: TObject);
    function ArtifactProjectFile: string;
    function EnsureArtifactWorkspace: Boolean;
    function StateWorkspaceAllowed(ANew: TPJTaskState; out Reason: string): Boolean;
    procedure BuildBar;
    procedure BuildFooter;
    procedure BuildPages;
    procedure BuildObjectivePage(S: TScrollBox);
    procedure BuildTasksPage(S: TScrollBox);
    procedure BuildRelationsPage(S: TScrollBox);
    procedure BuildResourcesPage(S: TScrollBox);
    procedure BuildSchedulePage(S: TScrollBox);
    procedure BuildTrackPage(S: TScrollBox);
    procedure LoadTrackPage;
    procedure RefreshFeasibility;
    procedure PlanAsk(Sender: TObject);
    procedure PlanEnd(AOk: Boolean; const AAnswer, AModel: string; ATries: Integer);
    procedure PlanUse(Sender: TObject);
    procedure AdviceAsk(Sender: TObject);
    procedure AdviceEnd(AOk: Boolean; const AAnswer, AModel: string; ATries: Integer);
    procedure AdviceUse(Sender: TObject);
    procedure AskBusy(Sender: TObject);
    procedure AddAIButton(B: TSuiteButton);
    { projeto trocado: o pedido em andamento e a resposta pronta eram do outro }
    procedure DropAsk;
    procedure BuildRight;
    procedure PlaceChat;
    procedure DocWrite(AAI: Boolean);
    procedure GoOn(Data: PtrInt);
    procedure DocRead(Sender: TObject);
    procedure DocWord(Sender: TObject);
    procedure DocApproval(Sender: TObject; const ARef: string);
    procedure PrepareTasks(Sender: TObject);
    procedure SheetShow(Sender: TObject);
    procedure SheetAsk(const ALabel, AText: string; AEnd: TPJSheetEvent);
    procedure SheetClick(Sender: TObject);
    procedure PauseClick(Sender: TObject);
    procedure DocRetry(Sender: TObject);
    procedure DocTalk(Sender: TObject; const ARef: string);
    procedure DocOrigin(Sender: TObject; const ARef: string);
    procedure DocStatus(Sender: TObject; const ARef: string);
    function DocSaveAs(var AFile: string): Boolean;
    procedure RefreshPhase;
    procedure RefreshLock;
    procedure TabClick(Sender: TObject);
    procedure PhaseClick(Sender: TObject; AStep: Integer);
    procedure NameNav;
    function LookedPhase: Integer;
    procedure ShowPhase(N: Integer);
    procedure RefreshWizard;
    procedure LayoutWizard;
    procedure ChatOpenTask(Sender: TObject; const AId: string);
    procedure ChatChanged(Sender: TObject);
    procedure SplitterMoved(Sender: TObject);
    procedure KnownItem(Sender: TObject; const AItem: string);
    procedure KnownSee(Sender: TObject);
    procedure LockClick(Sender: TObject);
    function Consent(const ATitle, AText: string): Boolean;
    function Typing: Boolean;
    procedure DecisionSelect(Sender: TObject);
    function SelectedDecision: Integer;
    procedure BuildReportsPage(S: TScrollBox);
    procedure BuildTaskPage(S: TScrollBox);
    function Btn(AParent: TWinControl; const AText: string; X, Y, W: Integer;
      AIcon: TSuiteIconKind; AHandler: TNotifyEvent): TSuiteButton;
    function Lbl(AParent: TWinControl; const AText: string; X, Y, W, H: Integer): TLabel;
    function Section(AParent: TWinControl; const AText: string; Y: Integer): TLabel;
    function Edit(AParent: TWinControl; const ACaption: string; Y: Integer): TEdit;
    function Combo(AParent: TWinControl; const ACaption: string; Y: Integer): TComboBox;
    function Memo(AParent: TWinControl; const ACaption: string; Y, H: Integer): TMemo;
    procedure NextArea;
    procedure FormKey(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure LangChange(Sender: TObject);
    procedure LocalizeLists;
    procedure ApplyLanguage;
    procedure FitButtons;
    procedure RememberFlow;
    procedure ReflowPage(APage: Integer);
    procedure LayoutActions;
    procedure LayoutSidebar;
    procedure FormResizeUI(Sender: TObject);
    procedure BackClick(Sender: TObject);
    procedure NextClick(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure NavClick(Sender: TObject);
    procedure ViewClick(Sender: TObject);
    procedure ViewMenuClick(Sender: TObject);
    procedure FitClick(Sender: TObject);
    procedure ZoomInClick(Sender: TObject);
    procedure ZoomOutClick(Sender: TObject);
    procedure FilterChange(Sender: TObject);
    procedure NewClick(Sender: TObject);
    procedure NewAIClick(Sender: TObject);
    procedure NewPlainClick(Sender: TObject);
    procedure NewMenuClick(Sender: TObject);
    procedure NewTaskClick(Sender: TObject);
    procedure FindTaskClick(Sender: TObject);
    procedure AboutClick(Sender: TObject);
    procedure ExitClick(Sender: TObject);
    procedure FilesDropped(Sender: TObject; const AFiles: array of string);
    procedure StartProject(AMode: TPJProjectMode);
    procedure OpenClick(Sender: TObject);
    procedure SaveClick(Sender: TObject);
    procedure DemoClick(Sender: TObject);
    procedure ValidateClick(Sender: TObject);
    procedure ChainClick(Sender: TObject);
    procedure GanttSelect(Sender: TObject; ARow: Integer);
    procedure GanttDblClick(Sender: TObject; ARow: Integer);
    procedure GanttEdited(Sender: TObject; ARow, ACol: Integer; var AText: string; var Accept: Boolean);
    function GanttWorkingDay(Sender: TObject; ADay: TDateTime): Boolean;
    procedure GanttIcon(Sender: TObject; ACanvas: TCanvas; ARow: Integer; const ARect: TRect);
    procedure NetSelect(Sender: TObject; ANode: Integer);
    procedure NetDblClick(Sender: TObject; ANode: Integer);
    procedure NetLink(Sender: TObject; AFromNode, AToNode: Integer; AAlt: Boolean);
    procedure BoardSelect(Sender: TObject; ACard: Integer);
    procedure BoardDblClick(Sender: TObject; ACard: Integer);
    procedure BoardMove(Sender: TObject; ACard, ANewColumn: Integer; var Accept: Boolean; var Reason: string);
    procedure TeamSelect(Sender: TObject; ABar: Integer);
    procedure TeamDblClick(Sender: TObject; ABar: Integer);
    procedure TeamReassign(Sender: TObject; ABar, ANewRow: Integer; var Accept: Boolean; var Reason: string);
    { objetivo }
    procedure ObjectiveApply(Sender: TObject);
    procedure LoadObjectivePage;
    { tarefas }
    procedure InsertClick(Sender: TObject);
    procedure InsertSummaryClick(Sender: TObject);
    procedure InsertMilestoneClick(Sender: TObject);
    procedure IndentClick(Sender: TObject);
    procedure OutdentClick(Sender: TObject);
    procedure UpClick(Sender: TObject);
    procedure DownClick(Sender: TObject);
    procedure DeleteClick(Sender: TObject);
    procedure UndoClick(Sender: TObject);
    procedure RedoClick(Sender: TObject);
    procedure TaskPageClick(Sender: TObject);
    { relacoes }
    procedure LoadRelationsPage;
    procedure RelPredApply(Sender: TObject);
    procedure RelAddClick(Sender: TObject);
    procedure RelRemoveClick(Sender: TObject);
    procedure LinkNextClick(Sender: TObject);
    { recursos / calendarios }
    procedure LoadResourcesPage;
    procedure CalSelect(Sender: TObject);
    procedure CalAddExceptionClick(Sender: TObject);
    procedure CalRemoveExceptionClick(Sender: TObject);
    procedure CalNewClick(Sender: TObject);
    procedure ResSelect(Sender: TObject);
    procedure ResApply(Sender: TObject);
    procedure ResNewPerson(Sender: TObject);
    procedure ResNewMachine(Sender: TObject);
    procedure ResNewMaterial(Sender: TObject);
    procedure ResNew(AType: TPJResourceType; const ABase: string);
    procedure ResDelete(Sender: TObject);
    procedure ResImport(Sender: TObject);
    function SelectedResource: TPJResource;
    { cronograma }
    procedure LoadSchedulePage;
    procedure RecalcClick(Sender: TObject);
    procedure CritSlackApply(Sender: TObject);
    procedure IssueClick(Sender: TObject);
    procedure LevelClick(Sender: TObject);
    procedure ClearLevelClick(Sender: TObject);
    { acompanhar }
    procedure StatusDateApply(Sender: TObject);
    { tarefa }
    procedure LoadTaskPage;
    procedure TaskApply(Sender: TObject);
    procedure TaskBack(Sender: TObject);
    procedure TaskResApply(Sender: TObject);
    procedure TaskResAdd(Sender: TObject);
    procedure EstimateClick(Sender: TObject);
    procedure AcceptEstimateClick(Sender: TObject);
    procedure BOMClick(Sender: TObject);
    procedure AsyncRefresh(Data: PtrInt);
    procedure QueueRefresh;
    procedure SetStatus(const AText: string; AKind: Integer = 0);
    procedure UpdateHeader;
    procedure UpdateFooter;
    procedure RefreshChains;
    function CurrentTaskIndex: Integer;
    function InsertAt: Integer;
    procedure AfterCommand(const AId: string = '');
  public
    { nil = pergunta na tela; o teste responde por aqui }
    OnConsent: TPJConsent;
    OnDocSaveAs: TPJSaveAs;        // para teste
    DocPanel: TPJDocPanel;
    SheetPanel: TPJSheetPanel;     // fichas das tarefas (MA09)
    ReviewPanel: TPJReviewPanel;   // a revisao, uma atividade por vez (MA10)
    Sync: TPJApprovalSync;         // aprovar pelo sistema (MA12)
    Agents: TPJAgentCards;         // os programas que fazem a tarefa sozinhos (MA11)
    FTaskTips: TLabel;
    TaskSheetButton, PauseButton: TSuiteButton;     // a IA escrevendo fichas
    Asker: TPJAsker;
    AskPanel: TPJAskPanel;
    { conversa: um painel so, no centro ou ao lado (so no assistido) }
    Chat: TPJChatPanel;
    ChatPlace: (cpSide, cpCenter, cpDoc, cpSheet, cpReview);
    ChatTab: Boolean;                         // ao lado: conversa ou propriedades
    ChatButton, TabChat, TabProps, TabWide: TSuiteButton;
    AIProjectButton: TSuiteButton;   // no manual, no lugar da Conversa: comeca um projeto assistido
    ChatDot: TPJDot;
    StepBar: TAIStepBar;
    RightPanel, TabStrip: TPanel;
    Known: TPJKnownPanel;          // o que ja sabemos, com a conversa no centro
    RightSplitter: TSplitter;
    Doc: TPJProject;
    Sched: TPJSchedule;
    Options: TPJViewOptions;
    FileName: string;
    CurrentView, CurrentStep: Integer;
    Pages: TPageControl;
    Nav: array[0..6] of TSuiteButton;
    ViewButtons: array[0..5] of TSuiteButton;
    Gantt: TAIGanttView;
    Network: TAINetworkView;
    Board: TAIBoardView;
    Team: TAIResourceView;
    FooterPanel: TPanel;
    StatusLabel, InfoLabel: TLabel;
    ValidateButton, GenerateButton, OpenToolButton: TSuiteButton;
    BackButton, NextButton: TSuiteButton;  // o assistente, etapa por etapa
    LockButton: TSuiteButton;       // assistido parado: leva ao cartao que resolve
    AcceptSuggestionButton, RejectSuggestionButton: TSuiteButton;
    GateBox: TCheckBox;
    FeasibilityButton, AnalystButton: TSuiteButton;
    FeasibilityLabel: TLabel;
    DecisionList: TListBox;
    DecisionMemo: TMemo;
    DecisionResolveButton, ReviewCheckButton, ReviewApproveButton, ReviewSnapshotButton: TSuiteButton;
    ReviewCombo: TComboBox;
    ReviewLabel: TLabel;
    ReviewMemo: TMemo;
    ChainList, SuggestList: TListBox;
    SidebarBody, ActionsPanel: TPanel;
    SideAIButton, SideNowButton: TSuiteButton;
    FileButtons: array[0..3] of TSuiteButton;
    NewMenu: TPopupMenu;           { do botao Novo: assistido ou tradicional }
    TaskMenu: TPopupMenu;          { botao direito numa tarefa }
    AgentWindow: TPJAgentWindow;   { andamento, no modo Tradicional }
    FilterCombo, GroupCombo: TComboBox;
    CriticalBox: TCheckBox;
    { objetivo }
    OName, OShort, OStart, ORevision, OAuthor: TEdit;
    OLong, OScope, OSuccess: TMemo;
    OCalendar: TComboBox;
    { tarefas }
    KindCombo: TComboBox;
    { relacoes }
    RelTaskLabel: TLabel;
    RelPredEdit, RelLagEdit: TEdit;
    RelTarget, RelType: TComboBox;
    RelArtifact: TCheckBox;
    RelList: TListBox;
    { recursos }
    ResList: TListBox;
    RName, RRole, REmail, RUnits, RGroup: TEdit;
    RRate, RPerUse, RUnitCost: TEdit;
    RType, RMachine, RCalendar: TComboBox;
    ResInfo: TLabel;
    CalList, CalExcList: TListBox;
    CalDateEdit, CalNameEdit: TEdit;
    { cronograma }
    SchedInfo: TLabel;
    IssueList: TListBox;
    CritSlackEdit: TEdit;
    LevelSlackBox: TCheckBox;
    { acompanhar }
    StatusDateEdit: TEdit;
    { tarefa }
    TName, TShort, TDuration, TConstraintDate, TDeadline, TTechText: TEdit;
    TResEdit, TResUnits, TPriority: TEdit;
    TWork, TFixedCost: TEdit;
    TTaskType, TAccrual: TComboBox;
    TEffort: TCheckBox;
    TCostLabel, TEstimateLabel: TLabel;
    EstimateButton, AcceptEstimateButton, BOMButton: TSuiteButton;
    TResCombo: TComboBox;
    TResInfo: TLabel;
    TLong, TNotes: TMemo;
    TIdLabel, TDatesLabel, TToolLabel, TPredLabel, TOriginLabel: TLabel;
    TKind, TProcess, TState, TMode, TConstraint, TCalendar: TComboBox;
    TTechGrid, TFuncGrid: TStringGrid;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure NewProject(AMode: TPJProjectMode = pmManual);
    procedure LoadExample;
    procedure OpenFile(const AFileName: string);
    procedure CreateFromTemplateFile(const AFileName: string; AMode: TPJProjectMode = pmManual);
    procedure SaveFile(const AFileName: string);
    procedure RefreshAll;
    procedure ShowStep(N: Integer);
    { a conversa no centro, com o campo em foco }
    procedure ShowChat;
    { a documentacao no centro }
    procedure ShowDoc;
    procedure ShowView(V: Integer);
    procedure SelectTask(const AId: string);
    function SelectedTask: TPJTask;
    function StatusText: string;
    { False = o texto so coube sem o icone }
    function ButtonShowsIcon(B: TSuiteButton): Boolean;
    { comandos da tela para o teste de interface (mesmo caminho dos botoes) }
    procedure NewClickForTest;
    function AboutText: string;
    { Tarefas > Buscar: mostra a tarefa, mesmo que o filtro da vista a esconda }
    procedure GoToTask(const AId: string);
    procedure DecisionGo(Sender: TObject);
    procedure DecisionAddClick(Sender: TObject);
    procedure DecisionResolveClick(Sender: TObject);
    procedure ReviewCheckClick(Sender: TObject);
    procedure ReviewShow(Sender: TObject);
    procedure ReviewApproved(Sender: TObject);
    procedure ApproverClick(Sender: TObject);
    procedure PeopleClick(Sender: TObject);
    procedure DatabaseClick(Sender: TObject);
    procedure LogClick(Sender: TObject);
    { o que ninguem tratou: vai para o registro, e a mensagem aparece como antes }
    procedure AppException(Sender: TObject; E: Exception);
    function DatabaseId: string;
    function AgentTool(T: TPJTask; out ATool: TSuiteToolInfo): Boolean;
    function AgentProgram(T: TPJTask): string;
    function AgentArtifact(T: TPJTask): string;
    function AgentLaunch(T: TPJTask; const AArtifact: string; out AErr: string): Boolean;
    procedure AgentOpenTool(Sender: TObject; const AId: string);
    procedure AgentProgress(Sender: TObject);
    procedure AgentTick(Sender: TObject);
    procedure TaskContext(Sender: TObject; MousePos: TPoint; var Handled: Boolean);
    procedure RedoPartClick(Sender: TObject);
    procedure ProgressClick(Sender: TObject);
    procedure ScriptClick(Sender: TObject);
    procedure MenuTaskPageClick(Sender: TObject);
    procedure ShowAgentProgress(const AId: string);
    function InReview: Boolean;
    procedure ReviewApproveClick(Sender: TObject);
    procedure ReviewSnapshotClick(Sender: TObject);
    procedure FeasibilityClick(Sender: TObject);
    procedure AnalystClick(Sender: TObject);
    procedure ObjectiveApplyForTest;
    procedure PagesScrollForTest(APage: Integer);
    procedure TaskApplyForTest;
    procedure InsertClickForTest;
    procedure IndentClickForTest;
    procedure UndoClickForTest;
    procedure LevelForTest(AWithinSlack: Boolean);
    procedure ClearLevelForTest;
    procedure ResApplyForTest;
    procedure TaskResApplyForTest;
  end;

var
  MultiProjectForm: TMultiProjectForm;

function TryParseBRDateTime(const S: string; out D: TDateTime): Boolean;
function FormatBRDateTime(D: TDateTime): string;

implementation

uses multiproject_i18n;

type
  { o evento existe em todo controle, mas as vistas nao o publicam }
  TMenuAccess = class(TControl);

const
  NO_ICON = -77;      { botao que nunca leva icone }
  STEP_ICONS: array[0..6] of TSuiteIconKind = (sikTarget, sikLayers, sikArrowRight,
    sikGear, sikPulse, sikGauge, sikExport);
  VIEW_CAPTIONS: array[0..5] of string = ('Gantt', 'Rede', 'Quadro', 'Equipe', 'Calendário', 'Linha do tempo');
  PROCESS_CAPTIONS: array[TPJProcess] of string = ('nenhum', 'impressão 3D', 'usinagem CNC Router',
    'corte laser', 'usinagem de torno');
  LINK_CAPTIONS: array[TAITaskLinkType] of string = ('TI - término-início', 'II - início-início',
    'TT - término-término', 'IT - início-término');
  VIEW_WIDTHS: array[0..3] of Integer = (78, 70, 92, 84);
  VIEW_ICONS: array[0..5] of TSuiteIconKind = (sikLayers, sikArrowRight, sikRect, sikGear, sikFrame, sikPulse);

{ O calendario padrao e gravado como 'padrao'; a tela mostra com acento. }
function CalendarCaption(const AName: string): string;
begin
  if AName = PJ_CAL_STANDARD then Result := PJT('Padrão') else Result := AName;
end;

{ Estado do criterio escrito na tabela, no idioma da tela, em portugues ou no
  codigo do arquivo. }
function CriterionFromAny(const S: string): TPJCriterionState;
var C: TPJCriterionState; L, Old: TSuiteLang; T: string;
begin
  Result := csPending;
  T := Trim(S);
  if T = '' then Exit;
  Old := SuiteCurrentLang;
  try
    for C := Low(C) to High(C) do
    begin
      if SameText(T, CriterionStateName(C)) then Exit(C);
      for L := Low(L) to High(L) do
      begin
        SuiteSetLang(L, False);
        if SameText(T, CriterionCaption(C)) then Exit(C);
      end;
    end;
  finally
    SuiteSetLang(Old, False);
  end;
end;

{ ---------------- datas no formato brasileiro ---------------- }

function TryParseBRDateTime(const S: string; out D: TDateTime): Boolean;
var T: string; Dd, Mm, Yy, Hh, Nn: Integer; DP, TP: TDateTime;
begin
  D := 0;
  T := Trim(S);
  if T = '' then Exit(True);
  Result := False;
  Hh := 0; Nn := 0;
  if (Length(T) < 10) or (T[3] <> '/') or (T[6] <> '/') then Exit;
  Dd := StrToIntDef(Copy(T, 1, 2), -1);
  Mm := StrToIntDef(Copy(T, 4, 2), -1);
  Yy := StrToIntDef(Copy(T, 7, 4), -1);
  if Length(T) > 10 then
  begin
    T := Trim(Copy(T, 11, MaxInt));
    if (Length(T) <> 5) or (T[3] <> ':') then Exit;
    Hh := StrToIntDef(Copy(T, 1, 2), -1);
    Nn := StrToIntDef(Copy(T, 4, 2), -1);
  end;
  if not TryEncodeDate(Yy, Mm, Dd, DP) or not TryEncodeTime(Hh, Nn, 0, 0, TP) then Exit;
  D := DP + TP;
  Result := True;
end;

function FormatBRDateTime(D: TDateTime): string;
begin
  if D = 0 then Exit('');
  Result := FormatDateTime('dd"/"mm"/"yyyy hh":"nn', D);
end;

{ ---------------- construcao ---------------- }

function TMultiProjectForm.Btn(AParent: TWinControl; const AText: string; X, Y, W: Integer;
  AIcon: TSuiteIconKind; AHandler: TNotifyEvent): TSuiteButton;
begin
  Result := TSuiteButton.Create(Self);
  Result.Parent := AParent;
  Result.SetBounds(X, Y, W, 34);
  Result.Caption := AText;
  Result.SetLook(sbsSoft, clSuitePrimary, AIcon);
  Result.OnClick := AHandler;
  SetLength(FButtons, Length(FButtons) + 1);
  FButtons[High(FButtons)].Button := Result;
  FButtons[High(FButtons)].Icon := AIcon;
  FButtons[High(FButtons)].Bare := False;
end;

function TMultiProjectForm.Lbl(AParent: TWinControl; const AText: string; X, Y, W, H: Integer): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := AParent;
  Result.AutoSize := False;
  Result.SetBounds(X, Y, W, H);
  Result.WordWrap := True;
  Result.Caption := AText;
  Result.Font.Color := clSuiteMuted;
end;

function TMultiProjectForm.Section(AParent: TWinControl; const AText: string; Y: Integer): TLabel;
begin
  Result := Lbl(AParent, AText, 16, Y, 290, 22);
  Result.Font.Style := [fsBold];
  Result.Font.Color := clSuiteText;
end;

function TMultiProjectForm.Edit(AParent: TWinControl; const ACaption: string; Y: Integer): TEdit;
begin
  Lbl(AParent, ACaption, 16, Y, 290, 18);
  Result := TEdit.Create(Self);
  Result.Parent := AParent;
  Result.SetBounds(16, Y + 20, 290, 28);
end;

function TMultiProjectForm.Combo(AParent: TWinControl; const ACaption: string; Y: Integer): TComboBox;
begin
  Lbl(AParent, ACaption, 16, Y, 290, 18);
  Result := TComboBox.Create(Self);
  Result.Parent := AParent;
  Result.SetBounds(16, Y + 20, 290, 30);
  Result.Style := csDropDownList;
end;

function TMultiProjectForm.Memo(AParent: TWinControl; const ACaption: string; Y, H: Integer): TMemo;
begin
  Lbl(AParent, ACaption, 16, Y, 290, 18);
  Result := TMemo.Create(Self);
  Result.Parent := AParent;
  Result.SetBounds(16, Y + 20, 290, H);
  Result.ScrollBars := ssAutoVertical;
  Result.WordWrap := True;
end;

constructor TMultiProjectForm.Create(AOwner: TComponent);
var Sidebar: TScrollBox; K: TPJTaskKind;
begin
  inherited CreateNew(AOwner, 1);
  if not Assigned(Application.OnException) then Application.OnException := @AppException;
  Caption := 'MultiProject • MultiSuite';
  Width := 1360; Height := 880;
  Constraints.MinWidth := 1024; Constraints.MinHeight := 680;
  Position := poScreenCenter;
  Font.Name := SUITE_FONT; Font.Size := 10;
  Color := clSuiteSurface;
  KeyPreview := True;
  OnKeyDown := @FormKey;
  OnCloseQuery := @FormCloseQuery;
  OnActivate := @CheckArtifacts;
  ArtifactTimer := TTimer.Create(Self);
  ArtifactTimer.Interval := 2000;
  ArtifactTimer.OnTimer := @CheckArtifacts;
  Doc := TPJProject.Create;
  Sched := TPJSchedule.Create(Doc);
  Options := DefaultViewOptions;
  for K := Low(K) to High(K) do
    FIcons[K] := RenderSuiteIcon(KindIcon(K), 16, KindColor(K));
  FUpdating := True;

  Header := TSuiteHeader.Create(Self);
  Header.Parent := Self; Header.Align := alTop; Header.Height := 72;
  Header.OnLangChange := @LangChange;
  Header.Setup('MultiProject', PJT('Gestão de projetos mecânicos e eletrônicos  /  MultiSuite'), sikProject);

  Asker := TPJAsker.Create(Self);
  Asker.OnBusy := @AskBusy;
  BuildFooter;
  BuildMenu;

  Sidebar := TScrollBox.Create(Self);
  Sidebar.Parent := Self; Sidebar.Align := alLeft; Sidebar.Width := 214;
  Sidebar.BorderStyle := bsNone; Sidebar.HorzScrollBar.Visible := False; Sidebar.Color := clSuiteCard;
  BuildSidebar(Sidebar);

  BuildRight;
  BuildPages;

  WorkPanel := TPanel.Create(Self);
  WorkPanel.Parent := Self; WorkPanel.Align := alClient;
  WorkPanel.BevelOuter := bvNone; WorkPanel.Color := clSuiteSurface;
  BuildBar;

  { em cima das vistas nao: embaixo delas, sem mexer na lateral nem no painel }
  AskPanel := TPJAskPanel.Create(Self);
  AskPanel.Parent := WorkPanel; AskPanel.Align := alBottom; AskPanel.Height := 42;
  AskPanel.OnConfigure := @ConfigureAIClick;

  Gantt := TAIGanttView.Create(Self);
  Gantt.Parent := WorkPanel; Gantt.Align := alClient;
  StyleGantt(Gantt);
  Gantt.OnSelectRow := @GanttSelect;
  Gantt.OnRowDblClick := @GanttDblClick;
  Gantt.OnCellEdited := @GanttEdited;
  Gantt.OnIsWorkingDay := @GanttWorkingDay;
  Gantt.OnCellIcon := @GanttIcon;

  Network := TAINetworkView.Create(Self);
  Network.Parent := WorkPanel; Network.Align := alClient;
  StyleNetwork(Network);
  Network.OnSelect := @NetSelect;
  Network.OnNodeDblClick := @NetDblClick;
  Network.OnCreateLink := @NetLink;
  Network.Visible := False;

  Board := TAIBoardView.Create(Self);
  Board.Parent := WorkPanel; Board.Align := alClient;
  StyleBoard(Board);
  Board.OnSelect := @BoardSelect;
  Board.OnCardDblClick := @BoardDblClick;
  Board.OnCardMove := @BoardMove;
  Board.Visible := False;

  Team := TAIResourceView.Create(Self);
  Team.Parent := WorkPanel; Team.Align := alClient;
  StyleTeam(Team);
  Team.OnSelectBar := @TeamSelect;
  Team.OnBarDblClick := @TeamDblClick;
  Team.OnReassign := @TeamReassign;
  Team.OnIsWorkingDay := @GanttWorkingDay;
  Team.Visible := False;
  TaskMenu := TPopupMenu.Create(Self);
  TMenuAccess(Gantt).OnContextPopup := @TaskContext; TMenuAccess(Network).OnContextPopup := @TaskContext; TMenuAccess(Board).OnContextPopup := @TaskContext; TMenuAccess(Team).OnContextPopup := @TaskContext;

  { medidas de 100% para a escala do Windows; as vistas tem as suas }
  PJFitDpi(Self);
  StepBar.ScalePct := PJPx(100);
  { a conversa calcula as proprias medidas: entra depois do ajuste }
  Chat := TPJChatPanel.CreateFor(Self, Doc, Asker);
  Chat.Visible := False; Chat.Parent := RightPanel; Chat.Align := alClient;
  Known := TPJKnownPanel.CreateFor(Self, Doc);
  Known.Visible := False; Known.Parent := RightPanel; Known.Align := alClient;
  Known.List.OnItem := @KnownItem; Known.OnUnderstanding := @KnownSee;
  Chat.OnProjectFile := @ArtifactProjectFile;
  DocPanel := TPJDocPanel.CreateFor(Self, Doc, Asker);
  DocPanel.Visible := False; DocPanel.Parent := WorkPanel; DocPanel.Align := alClient;
  DocPanel.Side.Visible := False; DocPanel.Side.Parent := RightPanel; DocPanel.Side.Align := alClient;
  DocPanel.OnProjectFile := @ArtifactProjectFile; DocPanel.OnChanged := @ChatChanged; DocPanel.OnSaveAs := @DocSaveAs;
  DocPanel.OnTalk := @DocTalk; DocPanel.OnOrigin := @DocOrigin; DocPanel.OnStatus := @DocStatus;
  DocPanel.Side.Ask.OnConfigure := @ConfigureAIClick; DocPanel.Side.Ask.OnRetry := @DocRetry;
  Chat.OnWriteDoc := @DocWrite; Chat.OnReadDoc := @DocRead;
  Chat.OnOpenTask := @ChatOpenTask; Chat.OnSaveWord := @DocWord; Chat.OnPrepare := @PrepareTasks; DocPanel.OnApproval := @DocApproval;
  SheetPanel := TPJSheetPanel.CreateFor(Self, Doc, Asker);
  SheetPanel.Visible := False; SheetPanel.Parent := WorkPanel; SheetPanel.Align := alClient;
  SheetPanel.Side.Visible := False; SheetPanel.Side.Parent := RightPanel; SheetPanel.Side.Align := alClient;
  SheetPanel.OnChanged := @ChatChanged; SheetPanel.OnShow := @SheetShow; SheetPanel.OnSaveAs := @DocSaveAs; SheetPanel.OnConsent := @Consent;
  SheetPanel.OnTalk := @DocTalk; SheetPanel.OnOrigin := @DocOrigin; SheetPanel.OnStatus := @DocStatus; SheetPanel.OnAsk := @SheetAsk;
  SheetPanel.Side.Ask.OnConfigure := @ConfigureAIClick; SheetPanel.Side.Ask.OnRetry := @SheetPanel.Retry;
  Chat.Sheets := SheetPanel;
  ReviewPanel := TPJReviewPanel.CreateFor(Self, Doc, Asker);
  ReviewPanel.Visible := False; ReviewPanel.Parent := WorkPanel; ReviewPanel.Align := alClient;
  ReviewPanel.Side.Visible := False; ReviewPanel.Side.Parent := RightPanel; ReviewPanel.Side.Align := alClient;
  ReviewPanel.OnChanged := @ChatChanged; ReviewPanel.OnShow := @ReviewShow; ReviewPanel.OnConsent := @Consent; ReviewPanel.OnApproved := @ReviewApproved;
  ReviewPanel.OnTalk := @DocTalk; ReviewPanel.OnStatus := @DocStatus; ReviewPanel.OnAsk := @SheetAsk;
  ReviewPanel.Side.Ask.OnConfigure := @ConfigureAIClick; ReviewPanel.Side.Ask.OnRetry := @ReviewPanel.Retry;
  Chat.Review := ReviewPanel;
  Agents := TPJAgentCards.CreateFor(Self, Doc);
  Agents.OnProjectFile := @ArtifactProjectFile; Agents.OnProgram := @AgentProgram; Agents.OnArtifact := @AgentArtifact;
  Agents.OnChanged := @ChatChanged; Agents.OnProgress := @AgentProgress; Agents.OnTick := @AgentTick; Agents.OnOpenTool := @AgentOpenTool;
  Agents.OnStatus := @DocStatus; Agents.OnAsk := @SheetAsk; Agents.Desk.OnLaunch := @AgentLaunch;
  Chat.Agents := Agents;
  Sync := TPJApprovalSync.CreateFor(Self, Doc);
  Sync.OnProjectId := @DatabaseId; Sync.OnProjectFile := @ArtifactProjectFile; Sync.OnSaveDatabase := @SaveDatabase;
  Sync.OnChanged := @ChatChanged; Sync.OnProgress := @AgentProgress; Sync.OnStatus := @DocStatus;
  Chat.Sync := Sync;
  AllowDropFiles := True; OnDropFiles := @FilesDropped;
  Chat.OnChanged := @ChatChanged; Chat.OnConfigure := @ConfigureAIClick;
  Gantt.RowHeight := PJPx(Gantt.RowHeight); Gantt.HeaderHeight := PJPx(Gantt.HeaderHeight);
  Network.BoxWidth := PJPx(Network.BoxWidth); Network.BoxHeight := PJPx(Network.BoxHeight);
  Board.CardHeight := PJPx(Board.CardHeight);
  Team.LabelWidth := PJPx(Team.LabelWidth); Team.LaneHeight := PJPx(Team.LaneHeight);
  OnResize := @FormResizeUI;
  AddAIButton(SideAIButton); AddAIButton(SideNowButton); AddAIButton(FCreateAIButton);
  LocalizeLists;
  RememberFlow;
  ApplyLanguage;
  FUpdating := False;
  NewProject;
  ShowStep(1);
  ShowView(VIEW_GANTT);
end;

destructor TMultiProjectForm.Destroy;
var K: TPJTaskKind;
begin
  ArtifactTimer.Enabled := False;
  OnActivate := nil;
  FreeAndNil(Asker);       { cancela e espera pouco }
  Application.RemoveAsyncCalls(Self);
  if TMethod(Application.OnException).Data = Pointer(Self) then Application.OnException := nil;
  for K := Low(K) to High(K) do FIcons[K].Free;
  Sched.Free;
  Doc.Free;
  inherited Destroy;
end;

procedure TMultiProjectForm.BuildFooter;
begin
  FooterPanel := TPanel.Create(Self);
  FooterPanel.Parent := Self; FooterPanel.Align := alBottom; FooterPanel.Height := 66;
  FooterPanel.BevelOuter := bvNone; FooterPanel.Color := clSuiteCard;
  StatusLabel := Lbl(FooterPanel, '', 18, 8, 600, 24);
  StatusLabel.Font.Color := clSuiteText;
  StatusLabel.WordWrap := False; StatusLabel.ShowHint := True;   { o que nao couber aparece na dica }
  InfoLabel := Lbl(FooterPanel, '', 18, 36, 600, 22);
  InfoLabel.WordWrap := False;
  ValidateButton := Btn(FooterPanel, 'Validar', 0, 15, 120, sikTests, @ValidateClick);
  LockButton := Btn(FooterPanel, 'Responder', 0, 15, 120, sikSend, @LockClick);
  LockButton.SetLook(sbsSolid, clSuiteWarning, sikSend); LockButton.Visible := False;
  PauseButton := Btn(FooterPanel, 'Pausar', 0, 15, 110, sikClose, @PauseClick);
  PauseButton.SetLook(sbsOutline, clSuitePrimary); PauseButton.Visible := False;
  { o assistente: os dois botoes que levam o projeto do pedido ao fim }
  BackButton := Btn(FooterPanel, 'Voltar', 0, 15, 110, sikArrowLeft, @BackClick);
  BackButton.SetLook(sbsOutline, clSuitePrimary, sikArrowLeft); BackButton.Visible := False;
  NextButton := Btn(FooterPanel, 'Avançar', 0, 15, 190, sikArrowRight, @NextClick);
  NextButton.SetLook(sbsSolid, clSuitePrimary, sikArrowRight); NextButton.Visible := False;
  GenerateButton := Btn(FooterPanel, 'Gerar tarefas', 0, 15, 150, sikWand, @GenerateClick);
  GenerateButton.Hint := 'Propor tarefas pelas especificações, estados e regras do projeto';
  GenerateButton.ShowHint := True;
  OpenToolButton := Btn(FooterPanel, 'Abrir na ferramenta', 0, 15, 230, sikSend, @OpenToolClick);
  OpenToolButton.SetLook(sbsSolid, clSuitePrimary, sikSend);
  OpenToolButton.Enabled := False;
  OpenToolButton.Hint := 'Abrir o artefato selecionado na ferramenta da suíte';
  OpenToolButton.ShowHint := True;
end;

{ Projetos, Tarefas, Sobre e Sair. O que era IA, Arquivo local, Nuvem e Exibir
  mora dentro de Projetos ou de Tarefas. }
procedure TMultiProjectForm.BuildMenu;
var
  Main: TMainMenu;
  Projects, Tasks, Sub: TMenuItem;
  I: Integer;
  Address: TPJServerAddress;
const
  ViewNames: array[0..3] of string = (
    'Gráfico de Gantt', 'Diagrama de rede', 'Quadro', 'Equipe');

  function Add(AParent: TMenuItem; const ACaption: string; AClick: TNotifyEvent = nil; AKey: Word = 0): TMenuItem;
  begin
    Result := TMenuItem.Create(Self);
    Result.Caption := ACaption; Result.OnClick := AClick;
    if AKey <> 0 then Result.ShortCut := ShortCut(AKey, [ssCtrl]);
    AParent.Add(Result);
  end;

  procedure AddModes(AParent: TMenuItem);
  begin
    Add(AParent, 'Assistido por IA', @NewAIClick);
    Add(AParent, 'Tradicional', @NewPlainClick);
  end;

begin
  Main := TMainMenu.Create(Self);
  Menu := Main;
  Projects := Add(Main.Items, '&Projetos');
  AddModes(Add(Projects, 'Novo'));
  Add(Projects, 'Abrir...', @OpenClick, VK_O);
  Add(Projects, 'Salvar', @SaveClick, VK_S);
  Add(Projects, 'Salvar como...', @SaveAsClick);
  Add(Projects, '-');
  Add(Projects, 'Novo a partir de modelo...', @TemplateClick);
  Add(Projects, 'Salvar &cópia em arquivo...', @SaveCopyClick);
  Sub := Add(Projects, '&Nuvem (opcional)');
  Add(Sub, '&Abrir na nuvem...', @OpenDBClick);
  Add(Sub, '&Salvar na nuvem...', @SaveDBClick);
  Add(Sub, 'Definir pasta de artefatos...', @ChooseDBFolderClick);
  Add(Sub, '&Excluir da nuvem...', @DeleteDBClick);
  Add(Projects, '-');
  Add(Projects, 'Configurar IA...', @ConfigureAIClick);
  Add(Projects, 'Banco de dados do MultiCNC...', @DatabaseClick);
  Add(Projects, 'Abrir o registro de erros', @LogClick);
  Add(Projects, 'Entrar para aprovar...', @ApproverClick);
  { so no computador do administrador }
  if PJAdminAddress(Address) then Add(Projects, 'Pessoas que aprovam...', @PeopleClick);

  Tasks := Add(Main.Items, '&Tarefas');
  Add(Tasks, 'Buscar...', @FindTaskClick, VK_F);
  Add(Tasks, 'Nova', @NewTaskClick);
  Add(Tasks, '-');
  SetLength(FAIItems, 2);
  FAIItems[0] := Add(Tasks, 'Gerar tarefas com IA...', @GenerateAIClick);
  FAIItems[1] := Add(Tasks, 'O que faço agora?', @AssistantAIClick, VK_F1);
  Add(Tasks, '-');
  Sub := Add(Tasks, '&Exibir');
  for I := 0 to 3 do Add(Sub, ViewNames[I], @ViewMenuClick, VK_1 + I).Tag := I;

  Add(Main.Items, '&Sobre', @AboutClick);
  Add(Main.Items, 'Sai&r', @ExitClick);

  NewMenu := TPopupMenu.Create(Self);
  AddModes(NewMenu.Items);
end;

procedure TMultiProjectForm.BuildSidebar(S: TScrollBox);
var I: Integer; Body, Actions: TPanel; Title: TLabel;
begin
  for I := 0 to 6 do
  begin
    Nav[I] := Btn(S, PJ_STEPS[I], 12, 16 + I * 44, 190, STEP_ICONS[I], @NavClick);
    if I = 0 then
    begin
      ChatButton := Btn(S, 'Conversa', 12, 16, 190, sikSend, @AnalystClick); ChatButton.Visible := False;
      AIProjectButton := Btn(S, 'Criar com a IA', 12, 16, 190, sikWand, @NewAIClick);
      AIProjectButton.Hint := 'Novo projeto assistido: você conversa com a IA e ela vai montando o projeto'; AIProjectButton.ShowHint := True;
      ChatDot := TPJDot.Create(Self); ChatDot.Parent := S; ChatDot.Color := clSuiteCard; ChatDot.Visible := False;
    end;
    Nav[I].Tag := I;
  end;
  FileButtons[0] := Btn(S, 'Novo', 12, 332, 92, sikNew, @NewMenuClick); FileButtons[0].Hint := 'Novo projeto (Ctrl+N)';
  FileButtons[1] := Btn(S, 'Abrir', 110, 332, 92, sikFolder, @OpenClick); FileButtons[1].Hint := 'Abrir arquivo local .mproj (Ctrl+O)';
  FileButtons[2] := Btn(S, 'Salvar', 12, 372, 92, sikSave, @SaveClick); FileButtons[2].Hint := 'Salvar (Ctrl+S)';
  FileButtons[3] := Btn(S, 'Demo', 110, 372, 92, sikWand, @DemoClick); FileButtons[3].Hint := 'Abrir o exemplo do motor DC';
  Body := TPanel.Create(Self); SidebarBody:=Body; Body.Parent := S; Body.BevelOuter := bvNone; Body.Color := S.Color;
  Body.SetBounds(12, 416, 190, Max(120,S.ClientHeight-428));
  Title := Lbl(Body,'CADEIAS',0,0,190,20); ChainTitleLabel:=Title; Title.Align := alTop; Title.Font.Style := [fsBold];
  ChainList := TListBox.Create(Self); ChainList.Parent := Body; ChainList.Top:=20;
  ChainList.Align := alTop; ChainList.Height := 40; ChainList.OnClick := @ChainClick;
  Title := Lbl(Body,'SUGESTÕES',0,60,190,20); SuggestTitleLabel:=Title; Title.Align := alTop; Title.Font.Style := [fsBold];
  Actions := TPanel.Create(Self); Actions.Parent := Body; Actions.Align := alBottom;
  Actions.BevelOuter:=bvNone; Actions.Color:=S.Color; ActionsPanel:=Actions;
  AcceptSuggestionButton := Btn(Actions,'Aceitar',0,2,92,sikSave,@AcceptSuggestions);
  RejectSuggestionButton := Btn(Actions,'Recusar',98,2,92,sikTrash,@RejectSuggestions);
  { sem icone: em 92 px o texto inteiro vale mais }
  AcceptSuggestionButton.ClearIcon; RejectSuggestionButton.ClearIcon;
  AcceptSuggestionButton.Tag := NO_ICON; RejectSuggestionButton.Tag := NO_ICON;
  SideAIButton := Btn(Actions,'Gerar com IA',0,40,190,sikWand,@GenerateAIClick);
  SideAIButton.Hint:='Gerar tarefas com IA (menu Projetos > Configurar IA para escolher o provedor)'; SideAIButton.ShowHint:=True;
  SideNowButton := Btn(Actions,'O que faço agora?',0,78,190,sikFlag,@AssistantAIClick);
  SideNowButton.Hint:='O que faço agora: tarefas prontas, travas e, com IA, próximos passos e replanejamento'; SideNowButton.ShowHint:=True;
  LayoutActions;
  SuggestList := TListBox.Create(Self); SuggestList.Parent := Body; SuggestList.Align := alClient;
  SuggestList.MultiSelect:=True; SuggestList.ExtendedSelect:=True; SuggestList.OnDblClick:=@SuggestionOpen;
  SuggestList.Hint:='Selecione uma ou várias sugestões. Sem seleção, Aceitar/Recusar vale para todas.';
  SuggestList.ShowHint:=True;
end;

procedure TMultiProjectForm.BuildBar;
var I, X: Integer;

  function Tool(B: TSuiteButton): TSuiteButton;
  begin
    SetLength(BarTools, Length(BarTools) + 1); BarTools[High(BarTools)] := B; Result := B;
  end;

begin
  { duas linhas: vistas e zoom em cima (52 px), filtro/agrupamento embaixo (36 px),
    para caber na largura de 1024 x 768 }
  BarPanel := TPanel.Create(Self);
  BarPanel.Parent := WorkPanel; BarPanel.Align := alTop; BarPanel.Height := 88;
  BarPanel.BevelOuter := bvNone; BarPanel.Color := clSuiteSurface;
  X := 12;
  for I := 0 to 5 do
  begin
    if I < 4 then
      ViewButtons[I] := Tool(Btn(BarPanel, VIEW_CAPTIONS[I], X, 9, VIEW_WIDTHS[I], VIEW_ICONS[I], @ViewClick))
    else
    begin
      { vistas da fase 8 (Calendario e Linha do tempo): criadas ocultas,
        aparecem quando a fase entrar }
      ViewButtons[I] := Btn(BarPanel, VIEW_CAPTIONS[I], X, 9, 40, VIEW_ICONS[I], @ViewClick);
      ViewButtons[I].Enabled := False;
      ViewButtons[I].Visible := False;
    end;
    ViewButtons[I].Tag := I;
    if ViewButtons[I].Visible then Inc(X, ViewButtons[I].Width + 6);
  end;
  ViewButtons[0].Hint := 'Gráfico de Gantt (Ctrl+1)';
  ViewButtons[1].Hint := 'Diagrama de rede (Ctrl+2)';
  ViewButtons[2].Hint := 'Quadro/Kanban (Ctrl+3)';
  ViewButtons[3].Hint := 'Equipe: alocação e conflitos (Ctrl+4)';
  for I := 0 to 3 do ViewButtons[I].ShowHint := True;
  ViewButtons[4].Hint := 'Calendário: fase 8';
  ViewButtons[5].Hint := 'Linha do tempo: fase 8';
  Inc(X, 4);
  with Tool(Btn(BarPanel, '', X, 9, 34, sikFit, @FitClick)) do begin Hint := 'Ajustar a vista'; ShowHint := True; end;
  Inc(X, 38);
  with Tool(Btn(BarPanel, '', X, 9, 34, sikZoomIn, @ZoomInClick)) do begin Hint := 'Ampliar (Ctrl+roda)'; ShowHint := True; end;
  Inc(X, 38);
  with Tool(Btn(BarPanel, '', X, 9, 34, sikZoomOut, @ZoomOutClick)) do begin Hint := 'Reduzir'; ShowHint := True; end;
  X := 12;
  FilterCombo := TComboBox.Create(Self);
  FilterCombo.Parent := BarPanel;
  FilterCombo.SetBounds(X, 54, 150, 28);
  FilterCombo.Style := csDropDownList;
  FilterCombo.OnChange := @FilterChange;
  Inc(X, 158);
  GroupCombo := TComboBox.Create(Self);
  GroupCombo.Parent := BarPanel;
  GroupCombo.SetBounds(X, 54, 130, 28);
  GroupCombo.Style := csDropDownList;
  GroupCombo.OnChange := @FilterChange;
  Inc(X, 138);
  CriticalBox := TCheckBox.Create(Self);
  CriticalBox.Parent := BarPanel;
  CriticalBox.SetBounds(X, 56, 140, 24);
  CriticalBox.Caption := 'Realçar críticas';
  CriticalBox.Checked := True;
  CriticalBox.OnChange := @FilterChange;
end;

{ painel direito: propriedades e, no assistido, a conversa em abas }
procedure TMultiProjectForm.BuildRight;
begin
  RightPanel := TPanel.Create(Self);
  RightPanel.Parent := Self; RightPanel.Align := alRight; RightPanel.Width := 336;
  RightPanel.BevelOuter := bvNone; RightPanel.Color := clSuiteCard; RightPanel.Constraints.MinWidth := 336;
  TabStrip := TPanel.Create(Self);
  TabStrip.Parent := RightPanel; TabStrip.Align := alTop; TabStrip.Height := 48;
  TabStrip.BevelOuter := bvNone; TabStrip.Color := clSuiteCard;
  TabChat := Btn(TabStrip, 'Conversa', 12, 7, 116, sikSend, @TabClick); TabChat.ClearIcon; TabChat.Tag := NO_ICON;
  TabProps := Btn(TabStrip, 'Propriedades', 134, 7, 126, sikSend, @TabClick); TabProps.ClearIcon; TabProps.Tag := NO_ICON;
  TabWide := Btn(TabStrip, '', 290, 7, 34, sikFit, @TabClick);
  TabWide.Anchors := [akTop, akRight];
  TabWide.Hint := 'Conversa no centro (Ctrl+J)'; TabWide.ShowHint := True;
  TabStrip.Visible := False;
  RightSplitter := TSplitter.Create(Self);
  RightSplitter.Parent := Self; RightSplitter.Align := alRight; RightSplitter.Width := 5;
  RightSplitter.MinSize := 336; RightSplitter.Color := clSuiteBorder; RightSplitter.OnMoved := @SplitterMoved;
  RightSplitter.Visible := False;
  StepBar := TAIStepBar.Create(Self);
  StepBar.Parent := Self; StepBar.Align := alTop; StepBar.Height := 46; StepBar.Top := Header.Height;
  StepBar.ColorBackground := clSuiteCard; StepBar.ColorText := clSuiteText; StepBar.ColorMuted := clSuiteMuted;
  StepBar.ColorCurrent := clSuitePrimary; StepBar.ColorDone := clSuiteSuccess; StepBar.ColorWaiting := clSuiteWarning;
  StepBar.OnStep := @PhaseClick; StepBar.Visible := False;
end;

procedure TMultiProjectForm.BuildPages;
var I: Integer; Page: TTabSheet; Scroll: TScrollBox;
begin
  Pages := TPageControl.Create(Self);
  Pages.Parent := RightPanel; Pages.Align := alClient;
  Pages.ShowTabs := False;
  for I := 0 to PAGE_TASK do
  begin
    Page := TTabSheet.Create(Self);
    Page.PageControl := Pages;
    Scroll := TScrollBox.Create(Self);
    Scroll.Parent := Page; Scroll.Align := alClient;
    Scroll.BorderStyle := bsNone; Scroll.Color := clSuiteCard;
    Scroll.HorzScrollBar.Visible := False;
    Scroll.VertScrollBar.Tracking := True;
    if I < PAGE_TASK then
    begin
      Page.Caption := PJ_STEPS[I];
      Lbl(Scroll, PJ_STEPS[I], 16, 16, 280, 30).Font.Style := [fsBold];
    end
    else
      Page.Caption := 'Tarefa';
    case I of
      0: BuildObjectivePage(Scroll);
      1: BuildTasksPage(Scroll);
      2: BuildRelationsPage(Scroll);
      3: BuildResourcesPage(Scroll);
      4: BuildSchedulePage(Scroll);
      5: BuildTrackPage(Scroll);
      6: BuildReportsPage(Scroll);
      7: BuildTaskPage(Scroll);
    end;
  end;
end;

procedure TMultiProjectForm.BuildObjectivePage(S: TScrollBox);
begin
  OName := Edit(S, 'Nome do projeto', 52);
  OShort := Edit(S, 'Objetivo (descrição curta)', 104);
  OLong := Memo(S, 'Descrição longa', 156, 80);
  OScope := Memo(S, 'Escopo', 260, 56);
  OSuccess := Memo(S, 'Critérios de sucesso (um por linha)', 340, 64);
  OStart := Edit(S, 'Início (dd/mm/aaaa hh:mm)', 428);
  OCalendar := Combo(S, 'Calendário do projeto', 480);
  ORevision := Edit(S, 'Revisão', 534);
  OAuthor := Edit(S, 'Autor', 586);
  GateBox:=TCheckBox.Create(Self); GateBox.Parent:=S; GateBox.SetBounds(16,728,290,24);
  GateBox.Caption:='Exigir liberação antes de fabricar'; GateBox.Checked:=True;
  Btn(S,'Novo a partir de modelo...',16,764,290,sikFolder,@TemplateClick);
  Section(S, 'ANALISTA E VIABILIDADE', 812);
  FeasibilityLabel := Lbl(S, '', 16, 836, 290, 72);
  FeasibilityButton := Btn(S, 'Checar viabilidade', 16, 952, 290, sikEye, @FeasibilityClick);
  AnalystButton := Btn(S, 'Conversar com o analista', 16, 912, 290, sikWand, @AnalystClick);
  Btn(S, 'Aplicar', 16, 644, 140, sikSave, @ObjectiveApply).SetLook(sbsSolid, clSuitePrimary, sikSave);
  FCreateAIButton := Btn(S, 'Criar tarefas com IA', 16, 684, 290, sikWand, @GenerateAIClick);
  with FCreateAIButton do
  begin
    Hint := 'Propor tarefas, dependências, recursos e prazos com IA';
    ShowHint := True;
  end;
end;

procedure TMultiProjectForm.BuildTasksPage(S: TScrollBox);
begin
  KindCombo := Combo(S, 'Tipo da nova tarefa', 52);
  Btn(S, 'Inserir tarefa (Insert)', 16, 108, 290, sikNew, @InsertClick).SetLook(sbsSolid, clSuitePrimary, sikNew);
  Btn(S, 'Resumo', 16, 148, 142, sikLayers, @InsertSummaryClick);
  Btn(S, 'Marco', 164, 148, 142, sikFlag, @InsertMilestoneClick);
  Section(S, 'ESTRUTURA', 196);
  Btn(S, 'Recuar', 16, 222, 142, sikArrowRight, @IndentClick).Hint := 'Alt+Shift+Seta direita';
  Btn(S, 'Avançar', 164, 222, 142, sikArrowLeft, @OutdentClick).Hint := 'Alt+Shift+Seta esquerda';
  Btn(S, 'Subir', 16, 262, 142, sikArrowUp, @UpClick);
  Btn(S, 'Descer', 164, 262, 142, sikArrowDown, @DownClick);
  Btn(S, 'Excluir', 16, 302, 142, sikTrash, @DeleteClick).SetLook(sbsSoft, clSuiteDanger, sikTrash);
  Btn(S, 'Detalhes', 164, 302, 142, sikEye, @TaskPageClick).Hint := 'Página da tarefa (Shift+F2)';
  Section(S, 'EDIÇÃO', 350);
  Btn(S, 'Desfazer', 16, 376, 142, sikUndo, @UndoClick).Hint := 'Ctrl+Z';
  Btn(S, 'Refazer', 164, 376, 142, sikRedo, @RedoClick).Hint := 'Ctrl+Y';
  FTaskTips := Lbl(S, 'Na tabela: duplo clique (ou F2) edita nome, duração e predecessoras. ' +
    'Duração: 30min, 4h, 2d, 1sem; decorrida 14eh; estimada 4h?. ' +
    'Predecessoras: T-0003;T-0004II+2h;T-0005TT-10%.', 16, 424, 290, 110);
  TaskSheetButton := Btn(S, 'Ficha da tarefa', 16, 420, 290, sikEye, @SheetClick);
  TaskSheetButton.Visible := False;
  TaskSheetButton.Hint := 'Tudo o que quem vai fazer precisa saber'; TaskSheetButton.ShowHint := True;
end;

procedure TMultiProjectForm.BuildRelationsPage(S: TScrollBox);
begin
  RelTaskLabel := Section(S, 'Selecione uma tarefa', 52);
  RelPredEdit := Edit(S, 'Predecessoras (coluna do Project)', 80);
  Btn(S, 'Aplicar predecessoras', 16, 136, 290, sikSave, @RelPredApply);
  Section(S, 'NOVO VÍNCULO', 184);
  RelTarget := Combo(S, 'Sucessora', 208);
  RelType := Combo(S, 'Tipo', 262);
  RelLagEdit := Edit(S, 'Latência (+2h, -1d, +24eh, -10%)', 316);
  RelArtifact := TCheckBox.Create(Self);
  RelArtifact.Parent := S;
  RelArtifact.SetBounds(16, 372, 290, 24);
  RelArtifact.Caption := 'A sucessora usa o arquivo desta tarefa';
  Btn(S, 'Vincular', 16, 402, 112, sikPlug, @RelAddClick).SetLook(sbsSolid, clSuitePrimary, sikPlug);
  Btn(S, 'Vincular à próxima', 134, 402, 172, sikArrowDown, @LinkNextClick).Hint := 'Ctrl+F2';
  Section(S, 'VÍNCULOS DA TAREFA', 450);
  RelList := TListBox.Create(Self);
  RelList.Parent := S;
  RelList.SetBounds(16, 474, 290, 150);
  Btn(S, 'Remover vínculo', 16, 632, 290, sikTrash, @RelRemoveClick).SetLook(sbsSoft, clSuiteDanger, sikTrash);
end;

procedure TMultiProjectForm.BuildResourcesPage(S: TScrollBox);
begin
  Lbl(S, 'Pessoas (usuários), máquinas e materiais. Atribua na página da tarefa, ' +
    'na coluna Recursos ou arrastando na vista Equipe.', 16, 50, 290, 52);
  Section(S, 'RECURSOS', 104);
  ResList := TListBox.Create(Self);
  ResList.Parent := S;
  ResList.SetBounds(16, 128, 290, 150);
  ResList.OnClick := @ResSelect;
  Btn(S, 'Nova pessoa', 16, 286, 142, sikNew, @ResNewPerson).Hint := 'Pessoa (usuário) da equipe';
  Btn(S, 'Nova máquina', 164, 286, 142, sikGear, @ResNewMachine).Hint := 'Máquina da oficina';
  Btn(S, 'Novo material', 16, 326, 142, sikLayers, @ResNewMaterial).Hint := 'Consumível (kg, m2, un)';
  with Btn(S, 'Do MultiCNC', 164, 326, 142, sikImport, @ResImport) do
  begin
    Hint := 'Importar as máquinas do cadastro do MultiCNC (somente leitura)';
    ShowHint := True;
  end;
  Section(S, 'RECURSO SELECIONADO', 374);
  RName := Edit(S, 'Nome', 398);
  RType := Combo(S, 'Tipo', 450);
  RRole := Edit(S, 'Função (pessoa)', 504);
  REmail := Edit(S, 'E-mail', 556);
  RMachine := Combo(S, 'Tipo de máquina', 608);
  RUnits := Edit(S, 'Unidades máximas (%): 100 = uma pessoa ou máquina', 662);
  RCalendar := Combo(S, 'Calendário', 714);
  RGroup := Edit(S, 'Grupo (equipe, oficina)', 768);
  RRate := Edit(S, 'Taxa por hora (R$): pessoa, IA ou máquina', 822);
  RPerUse := Edit(S, 'Custo por uso (R$): preparação em cada tarefa', 874);
  RUnitCost := Edit(S, 'Custo unitário (R$ por unidade do material)', 926);
  ResInfo := Lbl(S, '', 16, 978, 290, 40);
  ResInfo.Font.Color := clSuiteText;
  Btn(S, 'Aplicar', 16, 1022, 142, sikSave, @ResApply).SetLook(sbsSolid, clSuitePrimary, sikSave);
  Btn(S, 'Excluir', 164, 1022, 142, sikTrash, @ResDelete).SetLook(sbsSoft, clSuiteDanger, sikTrash);
  Section(S, 'CALENDÁRIOS', 1074);
  CalList := TListBox.Create(Self);
  CalList.Parent := S;
  CalList.SetBounds(16, 1098, 290, 70);
  CalList.OnClick := @CalSelect;
  Btn(S, 'Novo calendário (cópia do padrão)', 16, 1176, 290, sikNew, @CalNewClick);
  Section(S, 'EXCEÇÕES (FERIADOS E FOLGAS)', 1222);
  CalExcList := TListBox.Create(Self);
  CalExcList.Parent := S;
  CalExcList.SetBounds(16, 1246, 290, 180);
  CalDateEdit := Edit(S, 'Data (dd/mm/aaaa)', 1434);
  CalNameEdit := Edit(S, 'Nome (folga sem expediente)', 1486);
  Btn(S, 'Adicionar folga', 16, 1544, 160, sikNew, @CalAddExceptionClick);
  Btn(S, 'Remover', 182, 1544, 124, sikTrash, @CalRemoveExceptionClick).SetLook(sbsSoft, clSuiteDanger, sikTrash);
end;

procedure TMultiProjectForm.BuildSchedulePage(S: TScrollBox);
begin
  SchedInfo := Lbl(S, '', 16, 50, 290, 70);
  SchedInfo.Font.Color := clSuiteText;
  Btn(S, 'Recalcular (F9)', 16, 124, 290, sikPulse, @RecalcClick).SetLook(sbsSolid, clSuitePrimary, sikPulse);
  CritSlackEdit := Edit(S, 'Crítica com margem até (ex.: 0h, 4h, 1d)', 170);
  Btn(S, 'Aplicar limiar', 16, 226, 290, sikSave, @CritSlackApply);
  Section(S, 'AVISOS E VALIDAÇÃO', 274);
  IssueList := TListBox.Create(Self);
  IssueList.Parent := S;
  IssueList.SetBounds(16, 298, 290, 260);
  IssueList.OnClick := @IssueClick;
  Section(S, 'RECURSOS', 568);
  LevelSlackBox := TCheckBox.Create(Self);
  LevelSlackBox.Parent := S;
  LevelSlackBox.SetBounds(16, 592, 290, 24);
  LevelSlackBox.Caption := 'Só na margem, sem atrasar o término';
  Btn(S, 'Nivelar recursos', 16, 622, 290, sikPulse, @LevelClick).SetLook(sbsSolid, clSuitePrimary, sikPulse);
  Btn(S, 'Limpar nivelamento', 16, 662, 290, sikUndo, @ClearLevelClick);
  Lbl(S, 'Nivelar atrasa tarefas pela prioridade e pela margem até cada pessoa ou máquina ' +
    'fazer uma coisa por vez. Linhas de base: fase 8.', 16, 706, 290, 56);
end;

procedure TMultiProjectForm.BuildTrackPage(S: TScrollBox);
begin
  StatusDateEdit := Edit(S, 'Data de status (dd/mm/aaaa)', 52);
  Btn(S, 'Aplicar data de status', 16, 110, 290, sikSave, @StatusDateApply);
  Lbl(S, 'O estado das tarefas muda no Quadro (arraste o cartão). ' +
    'Linha de base, % concluído, valor agregado e verificação de artefatos entram nas fases 5 e 8.',
    16, 160, 290, 90);
  Section(S, 'DÚVIDAS E DECISÕES', 262);
  DecisionList := TListBox.Create(Self);
  DecisionList.Parent := S;
  DecisionList.SetBounds(16, 286, 290, 130);
  DecisionList.OnClick := @DecisionSelect; DecisionList.OnDblClick := @DecisionGo;
  Btn(S, 'Nova dúvida', 16, 424, 142, sikNew, @DecisionAddClick).Hint :=
    'Registrar uma dúvida sobre a tarefa selecionada ou o projeto';
  DecisionResolveButton := Btn(S, 'Resolver', 164, 424, 142, sikSave, @DecisionResolveClick);
  DecisionMemo := TMemo.Create(Self);
  DecisionMemo.Parent := S;
  DecisionMemo.SetBounds(16, 466, 290, 130);
  DecisionMemo.ReadOnly := True;
  DecisionMemo.ScrollBars := ssAutoVertical;
  Section(S, 'REVISÃO EM CASCATA', 612);
  ReviewLabel := Lbl(S, '', 16, 636, 290, 54);
  ReviewCheckButton := Btn(S, 'Conferir', 16, 694, 142, sikEye, @ReviewCheckClick);
  ReviewApproveButton := Btn(S, 'Aprovar', 164, 694, 142, sikFlag, @ReviewApproveClick);
  ReviewMemo := TMemo.Create(Self);
  ReviewMemo.Parent := S;
  ReviewMemo.SetBounds(16, 736, 290, 170);
  ReviewMemo.ReadOnly := True;
  ReviewMemo.ScrollBars := ssAutoVertical;
  ReviewCombo := Combo(S, 'Versão anterior guardada', 914);
  ReviewSnapshotButton := Btn(S, 'Salvar essa versão num arquivo', 16, 970, 290, sikSave, @ReviewSnapshotClick);
end;

procedure TMultiProjectForm.ReviewSnapshotClick(Sender: TObject);
var D: TSaveDialog; I: Integer; Err: string;
begin
  if ReviewCombo.ItemIndex < 0 then Exit;
  I := PtrInt(ReviewCombo.Items.Objects[ReviewCombo.ItemIndex]);
  D := TSaveDialog.Create(Self);
  try
    D.Filter := PJT('Projeto MultiProject|*.mproj');
    D.DefaultExt := 'mproj';
    { mesma pasta do projeto: os caminhos dos arquivos das tarefas continuam valendo }
    if FileName <> '' then D.InitialDir := ExtractFilePath(ExpandFileName(FileName));
    if FileName <> '' then D.FileName := ChangeFileExt(ExtractFileName(FileName), '')
    else D.FileName := 'projeto';
    D.FileName := D.FileName + '_rev_' + Doc.Reviews[I].FromRevision + '_' + Doc.Reviews[I].Id + '.mproj';
    if not D.Execute then Exit;
    if PJSaveReviewSnapshot(Doc, I, D.FileName, Err) then
      SetStatus(Format(PJT('Revisão %s salva em %s. O projeto aberto não mudou.'), [Doc.Reviews[I].FromRevision, D.FileName]), 1)
    else
      SetStatus(Format(PJT('Não foi possível salvar: %s'), [PJTMsg(Err)]), 3);
  finally D.Free; end;
end;

procedure TMultiProjectForm.ReviewCheckClick(Sender: TObject);
begin
  ReviewPanel.Open;
end;

procedure TMultiProjectForm.ReviewShow(Sender: TObject);
begin
  if Doc.Mode <> pmAssisted then Exit;
  ChatPlace := cpReview; ChatTab := False;
  PlaceChat;
end;

{ aprovada: o que o trabalho refeito tinha gerado fica guardado com a revisao no
  nome, e a conversa mostra de onde a producao continua }
procedure TMultiProjectForm.ReviewApproved(Sender: TObject);
var Kept, Err: string;
begin
  if (ArtifactProjectFile <> '') and not PJKeepRevoked(Doc, ArtifactProjectFile, Kept, Err) then SetStatus(PJTMsg(Err), 3);
  ShowChat;
  if (Doc.DocumentLock <> '') and (Doc.DecisionLock = Doc.DocumentLock) and not Doc.DocCurrent then
  begin
    { quem aprovou a revisao ja leu o que muda: o texto acompanha sem outro clique }
    FGoConfirm := Doc.ApprovalStatus.State = aasWaived; FGoRedo := not ReviewPanel.AsIs;
    if DocPanel.Write(FGoRedo and Chat.CanGoOn) then begin FGoOn := True; ChatChanged(nil); end;
  end;
  Chat.GoToLock;
end;

{ com a revisao aberta, tarefa so muda por ela }
function TMultiProjectForm.InReview: Boolean;
begin
  Result := (Doc.Mode = pmAssisted) and (Doc.Reviews.ActiveIndex >= 0);
  if Result then SetStatus(PJT('Há uma revisão aberta: mudança de tarefa entra por ela.'), 2);
end;

procedure TMultiProjectForm.ReviewApproveClick(Sender: TObject);
begin
  if ReviewPanel.Current = '' then ReviewPanel.Approve else ReviewPanel.Open;
end;

function TMultiProjectForm.SelectedDecision: Integer;
begin
  Result := -1;
  if DecisionList.ItemIndex >= 0 then
    Result := PtrInt(DecisionList.Items.Objects[DecisionList.ItemIndex]);
  if Result >= Doc.Decisions.Count then Result := -1;
end;

procedure TMultiProjectForm.LoadTrackPage;
var I, Keep: Integer; D: TAIDecision; Mark: string; L: TPJStrings;
begin
  Keep := SelectedDecision;
  DecisionList.Items.BeginUpdate;
  try
    DecisionList.Items.Clear;
    for I := 0 to Doc.Decisions.Count - 1 do
    begin
      D := Doc.Decisions[I];
      if D.State = adsOpen then Mark := PJT('aberta') else Mark := PJT('resolvida');
      DecisionList.Items.AddObject(D.Id + ' [' + Mark + '] ' +
        StringReplace(D.Question, LineEnding, ' ', [rfReplaceAll]), TObject(PtrInt(I)));
    end;
  finally DecisionList.Items.EndUpdate; end;
  if Keep < DecisionList.Items.Count then DecisionList.ItemIndex := Keep;
  DecisionSelect(nil);
  L := PJReviewPending(Doc);
  ReviewCheckButton.Enabled := (Length(L) > 0) and (Doc.Decisions.OpenCount = 0);
  ReviewApproveButton.Enabled := (Doc.Reviews.ActiveIndex >= 0) and (Length(L) = 0) and (Doc.Decisions.OpenCount = 0);
  if Doc.Reviews.ActiveIndex < 0 then
    ReviewLabel.Caption := PJT('Nenhuma em andamento. No assistido, começa ao resolver a última dúvida.')
  else if Doc.Decisions.OpenCount > 0 then
    ReviewLabel.Caption := PJT('Interrompida por dúvida nova. Ao resolver, recomeça da primeira tarefa.')
  else if Length(L) = 0 then
    ReviewLabel.Caption := PJT('Tudo conferido. Falta aprovar.')
  else
    ReviewLabel.Caption := Format(PJT('Faltam %d. Próxima: %s %s'), [Length(L), L[0], Doc.FindTask(L[0]).Name]);
  ReviewMemo.Text := PJReviewText(Doc);
  ReviewCombo.Items.Clear;
  for I := Doc.Reviews.Count - 1 downto 0 do
    if Doc.Reviews[I].Snapshot <> '' then
      ReviewCombo.Items.AddObject(Format(PJT('Revisão %s, antes da %s (%s)'), [Doc.Reviews[I].FromRevision, Doc.Reviews[I].Id, FormatBRDateTime(Doc.Reviews[I].StartedAt)]), TObject(PtrInt(I)));
  if ReviewCombo.Items.Count > 0 then ReviewCombo.ItemIndex := 0;
  ReviewSnapshotButton.Enabled := ReviewCombo.Items.Count > 0;
end;

procedure TMultiProjectForm.DecisionSelect(Sender: TObject);
var I: Integer; D: TAIDecision; S: string;
begin
  I := SelectedDecision;
  DecisionResolveButton.Enabled := (I >= 0) and (Doc.Decisions[I].State = adsOpen);
  if I < 0 then
  begin
    if Doc.Mode = pmAssisted then
      DecisionMemo.Text := PJT('Projeto assistido: com dúvida aberta, nenhuma tarefa avança.')
    else
      DecisionMemo.Text := PJT('Projeto tradicional: dúvida aberta é só um aviso.');
    Exit;
  end;
  D := Doc.Decisions[I];
  S := D.Id + '  ' + FormatBRDateTime(D.CreatedAt) + LineEnding + D.Question;
  if D.Ref <> '' then S := S + LineEnding + Format(PJT('Tarefa: %s'), [D.Ref]);
  if D.Origin <> '' then S := S + LineEnding + Format(PJT('Origem: %s'), [D.Origin]);
  if D.State = adsResolved then
  begin
    S := S + LineEnding + LineEnding + Format(PJT('Resposta: %s'), [D.Answer]);
    if D.Evidence <> '' then S := S + LineEnding + Format(PJT('Evidência: %s'), [D.Evidence]);
    S := S + LineEnding + Format(PJT('Aprovada por %s em %s'), [D.ApprovedBy, FormatBRDateTime(D.ResolvedAt)]);
  end;
  DecisionMemo.Text := S;
end;

{ duplo clique na lista: o ponto da conversa }
procedure TMultiProjectForm.DecisionGo(Sender: TObject);
begin
  if (Doc.Mode <> pmAssisted) or (SelectedDecision < 0) then Exit;
  ShowChat;
  Chat.ShowDoubt(Doc.Decisions[SelectedDecision].Id);
end;

procedure TMultiProjectForm.DecisionAddClick(Sender: TObject);
var F: TPJDecisionDialog; T: TPJTask; Ref, Cap, Err, Id: string;
begin
  T := SelectedTask; Ref := ''; Cap := '';
  if T <> nil then begin Ref := T.Id; Cap := T.Id + ' ' + T.Name; end;
  if Doc.Mode = pmAssisted then begin ShowChat; Chat.NewDoubt(Ref); Exit; end;
  F := TPJDecisionDialog.CreateQuestion(Self, Cap);
  try
    if F.ShowModal <> mrOK then Exit;
    Id := Doc.AddDecision(F.MainText.Text, F.Origin.Text, Ref, Err);
  finally F.Free; end;
  RefreshAll;
  if Id = '' then SetStatus(Err, 3)
  else if Doc.DecisionLock <> '' then SetStatus(Format(PJT('%s registrada. %s'), [Id, Doc.DecisionLock]), 2)
  else SetStatus(Format(PJT('%s registrada como aviso; o projeto tradicional continua.'), [Id]), 1);
end;

procedure TMultiProjectForm.DecisionResolveClick(Sender: TObject);
var F: TPJDecisionDialog; I: Integer; D: TAIDecision; Err: string; Done: Boolean;
begin
  I := SelectedDecision;
  if I < 0 then begin SetStatus(PJT('Selecione uma dúvida aberta.'), 2); Exit; end;
  D := Doc.Decisions[I];
  if D.State <> adsOpen then begin SetStatus(Format(PJT('%s já foi resolvida.'), [D.Id]), 2); Exit; end;
  if Doc.Mode = pmAssisted then begin ShowChat; Chat.AnswerDoubt(D.Id); Exit; end;
  F := TPJDecisionDialog.CreateAnswer(Self, D);
  try
    if F.ShowModal <> mrOK then Exit;
    Done := Doc.ResolveDecision(D.Id, F.MainText.Text, F.Evidence.Text, F.ApprovedBy.Text, Err);
  finally F.Free; end;
  RefreshAll;
  if not Done then SetStatus(Err, 3)
  else if Doc.DecisionLock <> '' then SetStatus(Format(PJT('%s resolvida. %s'), [D.Id, Doc.DecisionLock]), 2)
  else SetStatus(Format(PJT('%s resolvida.'), [D.Id]), 1);
end;

procedure TMultiProjectForm.BuildReportsPage(S: TScrollBox);
begin
  Lbl(S, 'Relatório HTML, dossiê de artefatos, impressão e PDF do Gantt e da rede: fase 8. ' +
    'Exportação para o XML do Microsoft Project e CSV: fase 10. ' +
    'O projeto já é salvo em .mproj (JSON) pelo botão Salvar.', 16, 50, 290, 120);
end;

procedure TMultiProjectForm.BuildTaskPage(S: TScrollBox);
var Y: Integer; C: TAIConstraintType;
begin
  Btn(S, 'Voltar', 16, 12, 90, sikArrowLeft, @TaskBack).Hint := 'Esc';
  Btn(S, 'Aplicar', 116, 12, 190, sikSave, @TaskApply).SetLook(sbsSolid, clSuitePrimary, sikSave);
  Y := 56;
  Section(S, '1  IDENTIFICAÇÃO', Y); Inc(Y, 26);
  TIdLabel := Lbl(S, '', 16, Y, 290, 20); Inc(Y, 22);
  TName := Edit(S, 'Nome', Y); Inc(Y, 52);
  TKind := Combo(S, 'Tipo', Y); Inc(Y, 54);
  TProcess := Combo(S, 'Processo de fabricação (peça)', Y); Inc(Y, 54);
  TState := Combo(S, 'Estado', Y); Inc(Y, 54);
  TMode := Combo(S, 'Agendamento', Y); Inc(Y, 60);
  Section(S, '2  DESCRIÇÕES', Y); Inc(Y, 26);
  TShort := Edit(S, 'Descrição curta', Y); Inc(Y, 52);
  TLong := Memo(S, 'Descrição longa', Y, 100); Inc(Y, 130);
  Section(S, '3  ESPECIFICAÇÃO TÉCNICA', Y); Inc(Y, 26);
  TTechGrid := TStringGrid.Create(Self);
  TTechGrid.Parent := S;
  TTechGrid.SetBounds(16, Y, 290, 130);
  TTechGrid.ColCount := 3; TTechGrid.FixedCols := 0; TTechGrid.RowCount := 9; TTechGrid.FixedRows := 1;
  TTechGrid.ColWidths[0] := 120; TTechGrid.ColWidths[1] := 110; TTechGrid.ColWidths[2] := 50;
  TTechGrid.Options := TTechGrid.Options + [goEditing, goTabs];
  Inc(Y, 136);
  TTechText := Edit(S, 'Observações técnicas', Y); Inc(Y, 60);
  Section(S, '4  ESPECIFICAÇÃO FUNCIONAL', Y); Inc(Y, 26);
  TFuncGrid := TStringGrid.Create(Self);
  TFuncGrid.Parent := S;
  TFuncGrid.SetBounds(16, Y, 290, 130);
  TFuncGrid.ColCount := 3; TFuncGrid.FixedCols := 0; TFuncGrid.RowCount := 7; TFuncGrid.FixedRows := 1;
  TFuncGrid.ColWidths[0] := 135; TFuncGrid.ColWidths[1] := 85; TFuncGrid.ColWidths[2] := 180;
  TFuncGrid.Options := TFuncGrid.Options + [goEditing, goTabs];
  Inc(Y, 134);
  Lbl(S, 'Estado: pendente, aprovado, reprovado ou dispensado.', 16, Y, 290, 20); Inc(Y, 28);
  Section(S, '5  DATAS', Y); Inc(Y, 26);
  TDuration := Edit(S, 'Duração (4h, 2d, 14eh, 1sem, 4h?)', Y); Inc(Y, 52);
  TTaskType := Combo(S, 'Tipo de tarefa (Trabalho = Duração x Unidades)', Y); Inc(Y, 54);
  TEffort := TCheckBox.Create(Self);
  TEffort.Parent := S;
  TEffort.SetBounds(16, Y, 290, 24);
  TEffort.Caption := 'Controlada pelo empenho';
  TEffort.Hint := 'Incluir ou retirar recursos mantém o trabalho total';
  TEffort.ShowHint := True;
  Inc(Y, 30);
  TWork := Edit(S, 'Trabalho (ex.: 16h); vazio sem recurso de trabalho', Y); Inc(Y, 52);
  TDatesLabel := Lbl(S, '', 16, Y, 290, 40); Inc(Y, 44);
  TConstraint := Combo(S, 'Restrição', Y); Inc(Y, 54);
  TConstraintDate := Edit(S, 'Data da restrição (dd/mm/aaaa hh:mm)', Y); Inc(Y, 52);
  TDeadline := Edit(S, 'Data limite (dd/mm/aaaa hh:mm)', Y); Inc(Y, 52);
  TCalendar := Combo(S, 'Calendário da tarefa', Y); Inc(Y, 60);
  Section(S, '6  VÍNCULO COM A FERRAMENTA', Y); Inc(Y, 26);
  TToolLabel := Lbl(S, '', 16, Y, 290, 44); Inc(Y, 50);
  ArtifactPathEdit := Edit(S, 'Arquivo (caminho copiável)', Y);
  ArtifactPathEdit.ReadOnly := True; Inc(Y, 54);
  ScriptEdit := Edit(S, 'Script da peça (caminho copiável)', Y);
  ScriptEdit.ReadOnly := True; Inc(Y, 54);
  ScriptButton := Btn(S, 'Ver o script', 16, Y, 290, sikTerminal, @ScriptClick); Inc(Y, 42);
  Btn(S, 'Vincular arquivo...', 16, Y, 290, sikImport, @LinkArtifactClick); Inc(Y, 42);
  Btn(S, 'Vincular documento...', 16, Y, 290, sikImport, @LinkDocumentClick); Inc(Y, 42);
  Btn(S, 'Organizar documentos da tarefa', 16, Y, 290, sikFolder, @OrganizeDocumentsClick); Inc(Y, 42);
  Btn(S, 'Verificar arquivo', 16, Y, 290, sikTests, @CheckArtifacts); Inc(Y, 42);
  OpenCNCButton := Btn(S, 'Abrir no MultiCNC', 16, Y, 290, sikSend, @OpenCNCClick); Inc(Y, 42);
  LatheButton:=Btn(S,'Gerar folha de torno...',16,Y,290,sikExport,@LatheSheetClick); Inc(Y,42);
  TEstimateLabel := Lbl(S, '', 16, Y, 290, 44); Inc(Y, 48);
  TEstimateLabel.Font.Color := clSuiteMuted;
  EstimateButton := Btn(S, 'Estimar pelo G-code', 16, Y, 180, sikPulse, @EstimateClick);
  EstimateButton.Hint := 'Tempo e filamento do MultiSlicer ou tempo do planejador do Grbl';
  EstimateButton.ShowHint := True;
  AcceptEstimateButton := Btn(S, 'Aplicar', 202, Y, 104, sikSave, @AcceptEstimateClick);
  AcceptEstimateButton.Hint := 'Usa a estimativa como duração e lança o filamento';
  AcceptEstimateButton.ShowHint := True;
  Inc(Y, 42);
  Section(S, '7  PREDECESSORAS E SUCESSORAS', Y); Inc(Y, 26);
  TPredLabel := Lbl(S, '', 16, Y, 290, 60); Inc(Y, 66);
  Section(S, '8  RECURSOS', Y); Inc(Y, 26);
  TResEdit := Edit(S, 'Recursos (ex.: Ana; Ender-3; Bruno[50%])', Y); Inc(Y, 54);
  Btn(S, 'Aplicar recursos', 16, Y, 290, sikSave, @TaskResApply); Inc(Y, 42);
  TResCombo := Combo(S, 'Adicionar recurso compatível', Y); Inc(Y, 54);
  TResUnits := Edit(S, 'Unidades (%), quantidade do material ou valor (R$)', Y); Inc(Y, 54);
  Btn(S, 'Adicionar', 16, Y, 290, sikNew, @TaskResAdd); Inc(Y, 42);
  TResInfo := Lbl(S, '', 16, Y, 290, 52); Inc(Y, 56);
  TPriority := Edit(S, 'Prioridade no nivelamento (0 a 1000)', Y); Inc(Y, 60);
  Section(S, 'CUSTOS', Y); Inc(Y, 26);
  TCostLabel := Lbl(S, '', 16, Y, 290, 52); Inc(Y, 56);
  TCostLabel.Font.Color := clSuiteText;
  TFixedCost := Edit(S, 'Custo fixo (R$): frete, serviço de terceiro', Y); Inc(Y, 52);
  TAccrual := Combo(S, 'Quando o custo fixo vence', Y); Inc(Y, 54);
  BOMButton := Btn(S, 'Lista de materiais do MultiAssembly', 16, Y, 290, sikLayers, @BOMClick); Inc(Y, 42);
  BOMButton.Hint := 'Lança os componentes comprados da montagem nesta tarefa de compra';
  BOMButton.ShowHint := True;
  Inc(Y, 8);
  Section(S, '9  ORIGEM E ANOTAÇÕES', Y); Inc(Y, 26);
  TOriginLabel := Lbl(S, 'Criada pelo usuário', 16, Y, 290, 20); Inc(Y, 24);
  TNotes := Memo(S, 'Anotações', Y, 80); Inc(Y, 110);
  Btn(S, 'Aplicar', 16, Y, 290, sikSave, @TaskApply).SetLook(sbsSolid, clSuitePrimary, sikSave);
end;

{ ---------------- idioma ---------------- }

procedure SetItems(C: TComboBox; const AItems: array of string);
var I, K: Integer;
begin
  K := Max(0, C.ItemIndex);
  C.Items.BeginUpdate;
  try
    C.Items.Clear;
    for I := 0 to High(AItems) do C.Items.Add(AItems[I]);
  finally
    C.Items.EndUpdate;
  end;
  if K < C.Items.Count then C.ItemIndex := K;
end;

{ Listas, tabelas e colunas: a traducao automatica da janela nao alcanca. }
procedure TMultiProjectForm.LocalizeLists;
var
  K: TPJTaskKind; Pr: TPJProcess; St: TPJTaskState; RT: TPJResourceType; MT: TPJMachineType;
  L: TAITaskLinkType; TT: TAITaskType; AC: TAICostAccrual; A: array of string; Sel, I: Integer;
  D: TStringList; Ct: TAIConstraintType;

  procedure Add(const T: string);
  begin
    SetLength(A, Length(A) + 1); A[High(A)] := T;
  end;

begin
  A := nil;
  SetItems(FilterCombo, [PJT('Todas as tarefas'), PJT('Críticas'), PJT('Atrasadas'), PJT('Sugeridas'),
    PJT('Cadeia selecionada'), PJT('Geradas por regra')]);
  SetItems(GroupCombo, [PJT('Agrupar: EAP'), PJT('Agrupar: tipo'), PJT('Agrupar: estado')]);
  Sel := KindCombo.ItemIndex;
  KindCombo.Items.Clear;
  for K := Low(K) to High(K) do
    if not (K in [tkSummary, tkMilestone]) then
    begin
      KindCombo.Items.AddObject(KindCaption(K), TObject(PtrInt(Ord(K))));
      if (Sel < 0) and (K = tkPart) then Sel := KindCombo.Items.Count - 1;
    end;
  KindCombo.ItemIndex := Sel;
  for L := Low(L) to High(L) do Add(PJT(LINK_CAPTIONS[L]));
  SetItems(RelType, A); A := nil;
  for RT := Low(RT) to High(RT) do Add(ResourceTypeCaption(RT));
  SetItems(RType, A); A := nil;
  for MT := Low(MT) to High(MT) do Add(MachineTypeCaption(MT));
  SetItems(RMachine, A); A := nil;
  for K := Low(K) to High(K) do Add(KindCaption(K));
  SetItems(TKind, A); A := nil;
  for Pr := Low(Pr) to High(Pr) do Add(PJT(PROCESS_CAPTIONS[Pr]));
  SetItems(TProcess, A); A := nil;
  for St := Low(St) to High(St) do Add(StateCaption(St));
  SetItems(TState, A); A := nil;
  for Ct := Low(Ct) to High(Ct) do Add(ConstraintCaption(Ct));
  SetItems(TConstraint, A); A := nil;
  SetItems(TMode, [PJT('Automático'), PJT('Manual')]);
  Add(PJT('Automático: máquina com duração fixa, pessoa com trabalho fixo'));
  for TT := Low(TT) to High(TT) do Add(PJT(AITaskTypeCaption(TT)));
  SetItems(TTaskType, A); A := nil;
  for AC := Low(AC) to High(AC) do Add(PJT(AICostAccrualCaption(AC)));
  SetItems(TAccrual, A);
  TTechGrid.Cells[0, 0] := PJT('Chave'); TTechGrid.Cells[1, 0] := PJT('Valor'); TTechGrid.Cells[2, 0] := PJT('Unid.');
  TFuncGrid.Cells[0, 0] := PJT('Critério de aceite'); TFuncGrid.Cells[1, 0] := PJT('Estado');
  TFuncGrid.Cells[2, 0] := PJT('Evidência / justificativa');
  { nomes dos dias, nas datas e no Gantt }
  D := TStringList.Create;
  try
    D.StrictDelimiter := True;
    D.CommaText := PJT('dom,seg,ter,qua,qui,sex,sáb');
    if D.Count = 7 then
      for I := 0 to 6 do DefaultFormatSettings.ShortDayNames[I + 1] := D[I];
  finally
    D.Free;
  end;
  Gantt.WeekdayLetters := PJT('D,S,T,Q,Q,S,S');
  Gantt.MonthNames := PJT('jan,fev,mar,abr,mai,jun,jul,ago,set,out,nov,dez');
  Team.MonthNames := Gantt.MonthNames;
  Team.ResourceCaption := PJT('Recurso');
  LocalizeGantt(Gantt);
  StyleBoard(Board);
end;

{ Botao cujo texto nao cabe com o icone fica sem ele: o texto vale mais. }
procedure TMultiProjectForm.FitButtons;
var I: Integer;
begin
  for I := 0 to High(FButtons) do
    with FButtons[I] do
      if (Button.Tag <> NO_ICON) and (Button.Caption <> '') then
      begin
        Bare := PJButtonNeeds(Button, True) > Button.Width;
        if Bare then Button.ClearIcon else Button.SetLook(Button.Style, Button.Accent, Icon);
      end;
end;

function TMultiProjectForm.ButtonShowsIcon(B: TSuiteButton): Boolean;
var I: Integer;
begin
  Result := (B.Tag <> NO_ICON) and not Chat.IsQuick(B);
  for I := 0 to High(FButtons) do
    if FButtons[I].Button = B then Result := Result and not FButtons[I].Bare;
end;

procedure TMultiProjectForm.RememberFlow;
var I, J: Integer; S: TWinControl;
begin
  FFlow := nil;
  for I := 0 to Pages.PageCount - 1 do
  begin
    S := TWinControl(Pages.Pages[I].Controls[0]);
    for J := 0 to S.ControlCount - 1 do
    begin
      SetLength(FFlow, Length(FFlow) + 1);
      with FFlow[High(FFlow)] do
      begin
        C := S.Controls[J]; Page := I; Top := C.Top; Height := C.Height;
      end;
    end;
  end;
end;

{ Os textos tem tamanho diferente em cada idioma (e com cada tarefa): o rotulo
  que nao cabe cresce e o resto da pagina desce o mesmo tanto. }
procedure TMultiProjectForm.ReflowPage(APage: Integer);
var
  I, J, Need, Shift: Integer; Bmp: TBitmap; R: TRect; Extra: array of Integer;
begin
  Extra := nil;
  SetLength(Extra, Length(FFlow));
  Bmp := TBitmap.Create;
  try
    Bmp.SetSize(4, 4);
    for I := 0 to High(FFlow) do
    begin
      Extra[I] := 0;
      if (FFlow[I].Page <> APage) or not (FFlow[I].C is TLabel) or not TLabel(FFlow[I].C).WordWrap then Continue;
      Bmp.Canvas.Font.Assign(TLabel(FFlow[I].C).Font);
      R := PJTextRect(Bmp.Canvas, FFlow[I].C.Caption, FFlow[I].C.Width);
      Need := Min(R.Bottom - R.Top, PJPx(180));
      if Need > FFlow[I].Height then Extra[I] := Need - FFlow[I].Height;
    end;
  finally
    Bmp.Free;
  end;
  for I := 0 to High(FFlow) do
  begin
    if FFlow[I].Page <> APage then Continue;
    Shift := 0;
    for J := 0 to High(FFlow) do
      if (Extra[J] > 0) and (FFlow[J].Top + FFlow[J].Height <= FFlow[I].Top + 4) and (J <> I) then Inc(Shift, Extra[J]);
    with FFlow[I] do
      if (C.Top <> Top + Shift) or (C.Height <> Height + Extra[I]) and (C is TLabel) then
        if C is TLabel then C.SetBounds(C.Left, Top + Shift, C.Width, Height + Extra[I])
        else C.Top := Top + Shift;
  end;
end;

procedure TMultiProjectForm.ApplyLanguage;
var I, X: Integer;
begin
  SuiteTranslateForm(Self); NameNav;
  { barra de vistas: largura pelo texto }
  X := ViewButtons[0].Left;
  for I := 0 to High(BarTools) do
  begin
    if I <= 3 then ViewButtons[I].Width := Max(PJPx(VIEW_WIDTHS[I]), PJButtonNeeds(ViewButtons[I], True));
    BarTools[I].Left := X;
    Inc(X, BarTools[I].Width + PJPx(6));
  end;
  ValidateButton.Width := Max(PJPx(120), PJButtonNeeds(ValidateButton, True));
  LockButton.Width := Max(PJPx(110), PJButtonNeeds(LockButton, True));
  GenerateButton.Width := Max(PJPx(150), PJButtonNeeds(GenerateButton, True));
  FormResizeUI(nil);      { a largura da lateral vem antes de escolher os icones }
  FitButtons;
  AskPanel.Relabel;
  if Chat <> nil then begin Chat.Relabel; Known.Rebuild; DocPanel.Relabel; SheetPanel.Relabel; ReviewPanel.Relabel; RefreshPhase; end;
  AskBusy(nil);
  for I := 0 to PAGE_TASK do ReflowPage(I);
end;

{ Troca na hora, sem perder etapa, selecao nem texto digitado e nao aplicado. }
procedure TMultiProjectForm.LangChange(Sender: TObject);
type
  TKeep = record C: TControl; Text: string; Index: Integer; end;
var
  Keep: array of TKeep; Crit: array of TPJCriterionState; I, J: Integer; C: TComponent; Held: Boolean;
  Tech, Func: TStringList;
begin
  Keep := nil; Crit := nil;
  Tech := TStringList.Create; Func := TStringList.Create;
  try
    for I := 0 to ComponentCount - 1 do
    begin
      C := Components[I];
      if not ((C is TCustomEdit) or (C is TComboBox) or (C is TCheckBox) or (C is TListBox)) then Continue;
      if (C is TCustomEdit) and TCustomEdit(C).ReadOnly then Continue;
      SetLength(Keep, Length(Keep) + 1);
      with Keep[High(Keep)] do
      begin
        C := TControl(Components[I]); Index := -1;
        if C is TCustomEdit then Text := TCustomEdit(C).Text
        else if C is TComboBox then Index := TComboBox(C).ItemIndex
        else if C is TListBox then Index := TListBox(C).ItemIndex
        else Index := Ord(TCheckBox(C).Checked);
      end;
    end;
    for I := 1 to TTechGrid.RowCount - 1 do
      for J := 0 to 2 do Tech.Add(TTechGrid.Cells[J, I]);
    SetLength(Crit, TFuncGrid.RowCount);
    for I := 1 to TFuncGrid.RowCount - 1 do
    begin
      for J := 0 to 2 do Func.Add(TFuncGrid.Cells[J, I]);
      Crit[I] := CriterionFromAny(TFuncGrid.Cells[1, I]);
    end;
    Held := FUpdating;
    FUpdating := True;
    try
      LocalizeLists;
      ApplyLanguage;
    finally
      FUpdating := Held;
    end;
    StatusLabel.Hint := '';
    StatusLabel.Caption := '';      { o aviso era de uma acao passada, no outro idioma }
    RefreshAll;
    RefreshFeasibility;
    if FSelectedId <> '' then LoadTaskPage;
    FUpdating := True;
    try
      for I := 0 to High(Keep) do
        with Keep[I] do
          if C is TCustomEdit then
          begin
            if TCustomEdit(C).Text <> Text then TCustomEdit(C).Text := Text;
          end
          else if C is TComboBox then
          begin
            if Index < TComboBox(C).Items.Count then TComboBox(C).ItemIndex := Index;
          end
          else if C is TListBox then
          begin
            if Index < TListBox(C).Items.Count then TListBox(C).ItemIndex := Index;
          end
          else TCheckBox(C).Checked := Index = 1;
      for I := 1 to TTechGrid.RowCount - 1 do
        for J := 0 to 2 do
          if (I - 1) * 3 + J < Tech.Count then TTechGrid.Cells[J, I] := Tech[(I - 1) * 3 + J];
      for I := 1 to TFuncGrid.RowCount - 1 do
        if (I - 1) * 3 + 2 < Func.Count then
        begin
          TFuncGrid.Cells[0, I] := Func[(I - 1) * 3];
          if Trim(Func[(I - 1) * 3 + 1]) = '' then TFuncGrid.Cells[1, I] := ''
          else TFuncGrid.Cells[1, I] := CriterionCaption(Crit[I]);
          TFuncGrid.Cells[2, I] := Func[(I - 1) * 3 + 2];
        end;
    finally
      FUpdating := False;
    end;
  finally
    Tech.Free; Func.Free;
  end;
  UpdateFooter;
end;

{ ---------------- layout ---------------- }

{ Aceitar e Recusar ficam lado a lado quando o texto cabe inteiro; senao, um
  embaixo do outro. }
procedure TMultiProjectForm.LayoutActions;
var Half, Y, W, H, Gap, Row: Integer;
begin
  if (ActionsPanel = nil) or (SideNowButton = nil) then Exit;
  W := FSideWidth; H := PJPx(34); Gap := PJPx(6); Row := PJPx(38);
  Half := (W - Gap) div 2; Y := PJPx(2);
  if (PJButtonNeeds(AcceptSuggestionButton, False) <= Half) and (PJButtonNeeds(RejectSuggestionButton, False) <= Half) then
  begin
    AcceptSuggestionButton.SetBounds(0, Y, Half, H);
    RejectSuggestionButton.SetBounds(Half + Gap, Y, Half, H);
  end
  else
  begin
    AcceptSuggestionButton.SetBounds(0, Y, W, H); Inc(Y, Row);
    RejectSuggestionButton.SetBounds(0, Y, W, H);
  end;
  Inc(Y, Row); SideAIButton.SetBounds(0, Y, W, H);
  Inc(Y, Row); SideNowButton.SetBounds(0, Y, W, H);
  ActionsPanel.Height := Y + H;
end;

{ Altura curta: primeiro sai a lista de cadeias, depois os botoes se aproximam,
  e so entao a lateral rola. As sugestoes nunca somem. }
procedure TMultiProjectForm.LayoutSidebar;
var S: TWinControl; I, Pitch, Top0, Room, Need, First: Integer; Scrolls: Boolean;
begin
  if SidebarBody = nil then Exit;
  { a lateral alarga um pouco quando Novo, Abrir ou Salvar nao cabem no idioma }
  FSideWidth := PJPx(190);
  for I := 0 to 3 do FSideWidth := Max(FSideWidth, Min(PJPx(236), 2 * PJButtonNeeds(FileButtons[I], False) + PJPx(6)));
  for I := 0 to 6 do Nav[I].Width := FSideWidth;
  for I := 0 to 3 do
  begin
    FileButtons[I].Width := (FSideWidth - PJPx(6)) div 2;
    if Odd(I) then FileButtons[I].Left := PJPx(12) + FSideWidth - FileButtons[I].Width;
  end;
  LayoutActions;
  S := SidebarBody.Parent;
  Need := ActionsPanel.Height + PJPx(46);   { titulo e uma linha da lista }
  Pitch := 44;
  First := 1;     { a conversa, ou o convite para comecar uma, vem antes das etapas }
  if S.Height - PJPx(428 + 44 * First) < Need then Pitch := 38;
  ChatButton.SetBounds(PJPx(12), PJPx(16), FSideWidth, Nav[0].Height);
  AIProjectButton.BoundsRect := ChatButton.BoundsRect;
  for I := 0 to 6 do Nav[I].Top := PJPx(16 + (I + First) * Pitch);
  Top0 := 24 + (7 + First) * Pitch;
  for I := 0 to 3 do FileButtons[I].Top := PJPx(Top0 + (I div 2) * IfThen(Pitch = 44, 40, 38));
  Top0 := PJPx(Top0 + IfThen(Pitch = 44, 84, 78));
  Room := S.Height - Top0 - PJPx(IfThen(Pitch = 44, 12, 6));
  Scrolls := Room < Need;
  S.Width := FSideWidth + PJPx(24) + IfThen(Scrolls, GetSystemMetrics(SM_CXVSCROLL), 0);
  SidebarBody.SetBounds(PJPx(12), Top0, FSideWidth, Max(Room, Need));
  ChainList.Visible := SidebarBody.Height >= ActionsPanel.Height + PJPx(120);
  ChainTitleLabel.Visible := ChainList.Visible;
  { mostrar de novo nao garante a ordem dos alinhados ao topo }
  if ChainList.Visible then
  begin
    SidebarBody.DisableAlign;
    try
      ChainTitleLabel.Top := 0; ChainList.Top := ChainTitleLabel.Height;
      SuggestTitleLabel.Top := ChainTitleLabel.Height + ChainList.Height;
    finally
      SidebarBody.EnableAlign;
    end;
  end;
end;

{ no assistido, embaixo ficam so Voltar e Avancar; a ferramenta da tarefa aparece
  nas vistas do projeto }
procedure TMultiProjectForm.LayoutWizard;
var X: Integer;
begin
  X := FooterPanel.ClientWidth - PJPx(18);
  NextButton.Width := Max(PJPx(190), PJButtonNeeds(NextButton, True)); NextButton.Left := X - NextButton.Width;
  BackButton.Width := Max(PJPx(110), PJButtonNeeds(BackButton, True)); BackButton.Left := NextButton.Left - BackButton.Width - PJPx(10);
  X := BackButton.Left;
  if OpenToolButton.Visible then begin OpenToolButton.Left := X - OpenToolButton.Width - PJPx(10); X := OpenToolButton.Left; end;
  if PauseButton.Visible then begin PauseButton.Left := X - PauseButton.Width - PJPx(10); X := PauseButton.Left; end;
  StatusLabel.Width := Max(120, X - PJPx(30)); InfoLabel.Width := StatusLabel.Width;
end;

procedure TMultiProjectForm.FormResizeUI(Sender: TObject);
var Assisted: Boolean;
begin
  if FooterPanel = nil then Exit;
  LayoutSidebar;
  Assisted := Doc.Mode = pmAssisted;
  BackButton.Visible := Assisted; NextButton.Visible := Assisted;
  ValidateButton.Visible := not Assisted; GenerateButton.Visible := not Assisted;
  OpenToolButton.Visible := not Assisted or not ((ChatPlace = cpCenter) or (ChatPlace = cpDoc) or (ChatPlace = cpSheet) or (ChatPlace = cpReview));
  if Assisted then
  begin
    LayoutWizard;
    if Gantt <> nil then Gantt.TableWidth := Min(PJPx(498), Max(PJPx(220), Gantt.ClientWidth - PJPx(280)));
    Exit;
  end;
  OpenToolButton.Left := FooterPanel.ClientWidth - OpenToolButton.Width - PJPx(18);
  GenerateButton.Left := OpenToolButton.Left - GenerateButton.Width - 10;
  ValidateButton.Left := GenerateButton.Left - ValidateButton.Width - 10;
  LockButton.Left := ValidateButton.Left - LockButton.Width - 10;
  PauseButton.Left := ValidateButton.Left - PauseButton.Width - 10;
  if PauseButton.Visible then StatusLabel.Width := Max(120, PauseButton.Left - 30)
  else if LockButton.Visible then StatusLabel.Width := Max(120, LockButton.Left - 30)
  else StatusLabel.Width := Max(120, ValidateButton.Left - 30);
  InfoLabel.Width := StatusLabel.Width;
  { a tabela do Gantt cede espaco ao grafico em janelas estreitas }
  if Gantt <> nil then
    Gantt.TableWidth := Min(PJPx(498), Max(PJPx(220), Gantt.ClientWidth - PJPx(280)));
end;

procedure TMultiProjectForm.ShowStep(N: Integer);
var I: Integer;
begin
  N := EnsureRange(N, 0, PAGE_TASK);
  CurrentStep := N;
  Pages.ActivePageIndex := N;
  for I := 0 to 6 do
    if I = N then Nav[I].SetLook(sbsSolid, clSuitePrimary)
    else Nav[I].SetLook(sbsSoft, clSuitePrimary);
  case N of
    0: LoadObjectivePage;
    2: LoadRelationsPage;
    3: LoadResourcesPage;
    4: LoadSchedulePage;
    5: begin StatusDateEdit.Text := FormatBRDateTime(Doc.StatusDate); LoadTrackPage; end;
    PAGE_TASK: LoadTaskPage;
  end;
  ReflowPage(N);
  { cada etapa sugere uma vista, como no LAYOUT }
  case N of
    1, 4: ShowView(VIEW_GANTT);
    2: ShowView(VIEW_NETWORK);
    3: ShowView(VIEW_TEAM);
    5: ShowView(VIEW_BOARD);
    else ShowView(CurrentView);
  end;
end;

procedure TMultiProjectForm.ShowView(V: Integer);
var I: Integer;
begin
  if not (V in [VIEW_GANTT, VIEW_NETWORK, VIEW_BOARD, VIEW_TEAM]) then Exit;
  CurrentView := V;
  ChatPlace := cpSide;           { abrir uma vista leva a conversa para o lado }
  PlaceChat;
  for I := 0 to 3 do
    if I = V then ViewButtons[I].SetLook(sbsSolid, clSuitePrimary)
    else ViewButtons[I].SetLook(sbsSoft, clSuitePrimary);
  if FSelectedId <> '' then SelectTask(FSelectedId);
end;

{ ---------------- documento ---------------- }

procedure TMultiProjectForm.NewProject(AMode: TPJProjectMode);
var D: TDateTime;
begin
  Doc.Clear;
  Doc.Name := PJT('Novo projeto');
  Doc.Mode := AMode;
  D := Date + 1;
  while DayOfWeek(D) in [1, 7] do D := D + 1;
  Doc.StartDate := D + EncodeTime(8, 0, 0, 0);
  Doc.ResetCalendars;
  Doc.ClearHistory;
  Doc.Modified := False;
  FileName := '';
  FDBProjectId := '';
  FDBRevision := 0;
  FDBArtifactProjectFile := '';
  FSelectedId := '';
  { a pagina da tarefa era do projeto anterior }
  if CurrentStep = PAGE_TASK then ShowStep(0);
  DropAsk;
  RefreshAll;
  if AMode = pmAssisted then
    SetStatus(PJT('Projeto assistido criado. Converse com o analista; depois faça a checagem de viabilidade.'), 2)
  else
    SetStatus(PJT('Defina o objetivo (etapa 1) e insira as tarefas (etapa 2), ou abra o exemplo (Demo).'));
end;

procedure TMultiProjectForm.LoadExample;
begin
  BuildMotorExample(Doc);
  FileName := '';
  FDBProjectId := '';
  FDBRevision := 0;
  FDBArtifactProjectFile := '';
  FSelectedId := '';
  DropAsk;
  RefreshAll;
  Gantt.FitToRows;
  Network.FitAll;
  Team.FitToBars;
  SetStatus(Format(PJT('Exemplo do motor DC: 17 tarefas, %d recursos e conflitos para nivelar (vista Equipe).'),
    [Doc.ResourceCount]), 1);
end;

procedure TMultiProjectForm.OpenFile(const AFileName: string);
begin
  try
    LoadProjectFile(Doc, AFileName);
  except
    on E: Exception do
    begin
      SetStatus(Format(PJT('Não foi possível abrir %s: %s'), [ExtractFileName(AFileName), PJTMsg(E.Message)]), 3);
      Exit;
    end;
  end;
  FileName := AFileName;
  FDBProjectId := '';
  FDBRevision := 0;
  FDBArtifactProjectFile := '';
  FSelectedId := '';
  DropAsk;
  RefreshAll;
  Gantt.FitToRows;
  Team.FitToBars;
  SetStatus(Format(PJT('Aberto: %s'), [AFileName]), 1);
end;

procedure TMultiProjectForm.SaveFile(const AFileName: string);
var LocalDoc: TPJProject; OldAnchor, FN: string; I, Lost: Integer;
begin
  Lost := 0;
  try
    OldAnchor := ArtifactProjectFile;
    if (OldAnchor <> '') and
      (ExtractFilePath(ExpandFileName(OldAnchor)) <> ExtractFilePath(ExpandFileName(AFileName))) then
    begin
      LocalDoc := TPJProject.Create;
      try
        ProjectFromJSONText(LocalDoc, ProjectToJSONText(Doc));
        for I := 0 to LocalDoc.Count - 1 do
        begin
          FN := PJArtifactFile(LocalDoc[I], OldAnchor);
          if FN <> '' then LocalDoc[I].Artifact.Path :=
            ExtractRelativePath(ExtractFilePath(ExpandFileName(AFileName)), FN);
        end;
        Lost := PJBringRefs(LocalDoc, OldAnchor, AFileName);
        SaveProjectFile(LocalDoc, AFileName);
        for I := 0 to Doc.Refs.Count - 1 do Doc.Refs.SetFile(Doc.Refs[I].Id, LocalDoc.Refs[I].Location, Doc.Refs[I].Hash);
        for I := 0 to Doc.Count - 1 do Doc[I].Artifact.Path := LocalDoc[I].Artifact.Path;
        Doc.ClearHistory; // history contains paths relative to the former root
        Doc.MarkSaved;
      finally LocalDoc.Free; end;
    end
    else begin Lost := PJBringRefs(Doc, OldAnchor, AFileName); SaveProjectFile(Doc, AFileName); end;
  except
    on E: Exception do
    begin
      SetStatus(Format(PJT('Não foi possível salvar: %s'), [PJTMsg(E.Message)]), 3);
      Exit;
    end;
  end;
  FileName := AFileName;
  FDBProjectId := '';
  FDBRevision := 0;
  FDBArtifactProjectFile := '';
  UpdateHeader;
  if Chat <> nil then Chat.Rebuild;
  if Lost > 0 then SetStatus(Format(PJT('Salvo, mas %d imagens não foram encontradas.'), [Lost]), 2)
  else SetStatus(Format(PJT('Salvo: %s'), [AFileName]), 1);
end;

function TMultiProjectForm.StatusText: string;
begin
  Result := StatusLabel.Caption;
end;

procedure TMultiProjectForm.SetStatus(const AText: string; AKind: Integer);
begin
  { 0 normal, 1 sucesso, 2 aviso, 3 erro }
  if (AKind > 0) and (AText <> FLoggedStatus) then
    case AKind of
      1: PJLog('TELA', AText);
      2: PJLog('AVISO', AText);
      3: PJLogError('tela', AText);
    end;
  FLoggedStatus := AText;
  StatusLabel.Caption := PJTMsg(AText);
  StatusLabel.Hint := StatusLabel.Caption;
  case AKind of
    1: StatusLabel.Font.Color := clSuiteSuccess;
    2: StatusLabel.Font.Color := clSuiteWarning;
    3: StatusLabel.Font.Color := clSuiteDanger;
  else
    StatusLabel.Font.Color := clSuiteText;
  StatusLabel.WordWrap := False; StatusLabel.ShowHint := True;   { o que nao couber aparece na dica }
  end;
end;

procedure TMultiProjectForm.UpdateHeader;
var S: string;
begin
  S := Doc.Name;
  if S = '' then S := PJT('Sem nome');
  S := S + '  ' + Format(PJT('•  rev. %s  •  %s'), [Doc.Revision, ProjectModeCaption(Doc.Mode)]);
  if Doc.Decisions.OpenCount > 0 then S := S + '  ' + Format(PJT('•  dúvidas abertas: %d'), [Doc.Decisions.OpenCount]);
  if (Doc.Mode = pmAssisted) and (Doc.Decisions.OpenCount = 0) and (Doc.Reviews.ActiveIndex >= 0) then S := S + '  ' + PJT('•  em revisão');
  if Doc.DecisionLock <> '' then S := S + ' ' + PJT('(parado)');
  if Doc.Modified then S := S + '  ' + PJT('•  alterado');
  Header.Setup('MultiProject', Format(PJT('%s  /  MultiSuite'), [S]), sikProject);
  Header.Invalidate;
  Caption := 'MultiProject • MultiSuite';
  if FDBProjectId <> '' then Caption := Caption + ' ' + Format(PJT('- %s [nuvem]'), [Doc.Name])
  else if FileName <> '' then Caption := Caption + ' ' + Format(PJT('- %s [local]'), [ExtractFileName(FileName)])
  else Caption := Caption + ' ' + PJT('[local]');
end;

procedure TMultiProjectForm.UpdateFooter;
var
  L: TPJIssues;
  N, I, Pre, Suc, Leaves: Integer;
  G: TAITaskGraph;
  Err, S: string;
  T: TPJTask;
begin
  L := Doc.Validate;
  N := Length(L) + Length(Sched.Issues);
  if not Sched.Valid then
    InfoLabel.Caption := Format(PJT('Cronograma não calculado: %s'), [PJTMsg(Sched.Error)])
  else
  begin
    InfoLabel.Caption := Format(PJT('%d avisos  •  Término previsto %s  •  Críticas: %d'), [N,
      FormatBRDateTime(Sched.ProjectFinish), Sched.CriticalCount]);
    if AICostTotal(Doc.ProjectCost) > 0.004 then
      InfoLabel.Caption := InfoLabel.Caption + '  ' + Format(PJT('•  Custo %s'), [AIFormatMoney(AICostTotal(Doc.ProjectCost))]);
    if Sched.OverloadCount > 0 then
      InfoLabel.Caption := InfoLabel.Caption + '  ' + Format(PJT('•  Superalocação: %d'), [Sched.OverloadCount]);
  end;
  if not Sched.Valid or (Sched.OverloadCount > 0) then InfoLabel.Font.Color := clSuiteDanger
  else if N > 0 then InfoLabel.Font.Color := clSuiteWarning
  else InfoLabel.Font.Color := clSuiteMuted;
  T := SelectedTask;
  if (T <> nil) and Sched.Valid and not Doc.HasChildren(Doc.IndexOfId(T.Id)) then
  begin
    G := BuildTaskGraph(Doc, Err);
    if G <> nil then
      try
        I := Doc.IndexOfId(T.Id);
        Pre := Length(G.AllPredecessors(I));
        Suc := Length(G.AllSuccessors(I));
        Leaves := 0;
        for N := 0 to Doc.Count - 1 do
          if not Doc.HasChildren(N) then Inc(Leaves);
        S := Format(PJT('%s  •  em cadeia com %d (antes %d, depois %d)  •  em paralelo com %d'),
          [T.Id, Pre + Suc, Pre, Suc, Max(0, Leaves - 1 - Pre - Suc)]);
        if Sched[I].Critical then S := S + '  ' + PJT('•  crítica');
        InfoLabel.Caption := InfoLabel.Caption + '     |     ' + S;
      finally
        G.Free;
      end;
  end;
  OpenToolButton.Enabled := (T <> nil);
  if T <> nil then OpenToolButton.Enabled := PJKindInfo(T.Kind).HasTool;
  OpenToolButton.Caption := PJT('Abrir na ferramenta');
  if (T <> nil) and (KindToolName(T.Kind) <> '') then OpenToolButton.Caption := Format(PJT('Abrir no %s'), [KindToolName(T.Kind)]);
  if (T<>nil) and (T.Kind=tkPCBFab) and SameText(T.TechValue('ferramenta_sugerida'),'RouterPCB') then OpenToolButton.Caption:=PJT('Abrir no RouterPCB');
  if (T<>nil) and (T.Kind=tkRouter) and SameText(T.TechValue('ferramenta_sugerida'),'MultiCAM') then OpenToolButton.Caption:=PJT('Abrir no MultiCAM');
  if (T <> nil) and PJKindInfo(T.Kind).Fabrication and PJIsGCode(T.Artifact.Path) and
    FileExists(PJArtifactFile(T, ArtifactProjectFile)) then OpenToolButton.Caption := PJT('Abrir no MultiCNC');
  { no assistido o rodape e do passo a passo }
  RefreshWizard;
end;

procedure TMultiProjectForm.RefreshChains;
var C: TPJChains; I: Integer;
begin
  ChainList.Items.BeginUpdate;
  try
    ChainList.Items.Clear;
    try
      C := TaskChains(Doc);
    except
      C := nil;
    end;
    for I := 0 to High(C) do
      ChainList.Items.Add(Format(PJT('Cadeia %d  (%d tarefas)'), [I + 1, Length(C[I])]));
  finally
    ChainList.Items.EndUpdate;
  end;
end;

procedure TMultiProjectForm.RefreshAll;
begin
  if FUpdating then Exit;
  FUpdating := True;
  try
    Sched.Compute;
    Options.HighlightCritical := CriticalBox.Checked;
    FillGantt(Gantt, Doc, Sched, Options);
    FillNetwork(Network, Doc, Sched);
    FillBoard(Board, Doc, Sched);
    FillTeam(Team, Doc, Sched, CriticalBox.Checked);
    RefreshChains;
    RefreshSuggestions;
    UpdateHeader;
    if FSelectedId <> '' then SelectTask(FSelectedId);
    UpdateFooter;
    case CurrentStep of
      2: LoadRelationsPage;
      3: LoadResourcesPage;
      4: LoadSchedulePage;
      5: LoadTrackPage;
      PAGE_TASK: LoadTaskPage;
    end;
    ReflowPage(CurrentStep);
    if (Chat <> nil) and (Doc.Mode = pmAssisted) then begin SheetPanel.Rebuild; ReviewPanel.Rebuild; Chat.Rebuild; DocPanel.Rebuild; end;
    RefreshPhase;
  finally
    FUpdating := False;
  end;
end;

procedure TMultiProjectForm.AsyncRefresh(Data: PtrInt);
begin
  FRefreshQueued := False;
  RefreshAll;
end;

procedure TMultiProjectForm.QueueRefresh;
begin
  if FRefreshQueued then Exit;
  FRefreshQueued := True;
  Application.QueueAsyncCall(@AsyncRefresh, 0);
end;

procedure TMultiProjectForm.AfterCommand(const AId: string);
begin
  if AId <> '' then FSelectedId := AId;
  RefreshAll;
end;

{ ---------------- selecao ---------------- }

function TMultiProjectForm.SelectedTask: TPJTask;
begin
  if FSelectedId = '' then Result := nil else Result := Doc.FindTask(FSelectedId);
end;

function TMultiProjectForm.CurrentTaskIndex: Integer;
begin
  if FSelectedId = '' then Result := -1 else Result := Doc.IndexOfId(FSelectedId);
end;

procedure TMultiProjectForm.SelectTask(const AId: string);
var Keep: Boolean;
begin
  Keep := FUpdating;
  FUpdating := True;
  try
    FSelectedId := AId;
    Gantt.SelectId(AId);
    Network.Selected := Network.IndexOfId(AId);
    Board.Selected := Board.IndexOfId(AId);
    Team.SelectId(AId);
  finally
    FUpdating := Keep;
  end;
  if not FUpdating then
  begin
    UpdateFooter;
    case CurrentStep of
      2: LoadRelationsPage;
      PAGE_TASK: LoadTaskPage;
    end;
    ReflowPage(CurrentStep);
  end;
end;

procedure TMultiProjectForm.GanttSelect(Sender: TObject; ARow: Integer);
begin
  if FUpdating or (ARow < 0) or (Gantt.Row(ARow).Id = '') then Exit;
  SelectTask(Gantt.Row(ARow).Id);
end;

procedure TMultiProjectForm.GanttDblClick(Sender: TObject; ARow: Integer);
begin
  if (ARow >= 0) and (Gantt.Row(ARow).Id <> '') then
  begin
    SelectTask(Gantt.Row(ARow).Id);
    ShowStep(PAGE_TASK);
  end;
end;

procedure TMultiProjectForm.GanttEdited(Sender: TObject; ARow, ACol: Integer; var AText: string;
  var Accept: Boolean);
var T: TPJTask; Err: string;
begin
  if InReview then begin Accept := False; Exit; end;
  T := Doc.FindTask(Gantt.Row(ARow).Id);
  if T = nil then begin Accept := False; Exit; end;
  Err := '';
  case ACol of
    GC_NAME:
      if Trim(AText) = '' then Err := PJT('a tarefa precisa de um nome')
      else if AText <> T.Name then
      begin
        Doc.BeginChange('Renomear tarefa');
        T.Name := Trim(AText);
        Doc.EndChange;
      end;
    GC_DUR:
      if Doc.SetDurationText(T.Id, AText, Err) then AText := Doc.FormatDur(T.Duration);
    GC_PRED:
      if Doc.SetPredecessorsText(T.Id, AText, Err) then AText := Doc.PredecessorsText(T.Id);
    GC_WORK:
      if Doc.SetWorkText(T.Id, AText, Err) then AText := Doc.FormatWork(Doc.TaskWork(T.Id));
    GC_COST:
      Err := PJT('o custo vem das taxas dos recursos e do custo fixo (página da tarefa)');
    GC_RES:
      begin
        AText := Trim(StringReplace(AText, Trim(PJ_OVERLOAD_MARK), '', [rfReplaceAll]));
        if Doc.SetResourcesText(T.Id, AText, Err) then AText := Doc.ResourcesText(T.Id);
      end;
  end;
  Accept := Err = '';
  if Accept then
  begin
    FSelectedId := T.Id;
    SetStatus('');
    QueueRefresh;
  end
  else
    SetStatus(T.Id + ': ' + Err, 3);
end;

function TMultiProjectForm.GanttWorkingDay(Sender: TObject; ADay: TDateTime): Boolean;
begin
  try
    Result := Doc.ProjectCalendar.IsWorkingDay(ADay);
  except
    Result := not (DayOfWeek(ADay) in [1, 7]);
  end;
end;

procedure TMultiProjectForm.GanttIcon(Sender: TObject; ACanvas: TCanvas; ARow: Integer; const ARect: TRect);
var I: Integer; K: TPJTaskKind;
begin
  I := Gantt.Row(ARow).Tag;
  if (I < 0) or (I >= Doc.Count) then Exit;
  if Doc.HasChildren(I) then K := tkSummary else K := Doc[I].Kind;
  ACanvas.Draw(ARect.Left, ARect.Top, FIcons[K]);
end;

procedure TMultiProjectForm.NetSelect(Sender: TObject; ANode: Integer);
begin
  if FUpdating or (ANode < 0) then Exit;
  SelectTask(Network.Node(ANode).Id);
end;

procedure TMultiProjectForm.NetDblClick(Sender: TObject; ANode: Integer);
begin
  if ANode < 0 then Exit;
  SelectTask(Network.Node(ANode).Id);
  ShowStep(PAGE_TASK);
end;

procedure TMultiProjectForm.NetLink(Sender: TObject; AFromNode, AToNode: Integer; AAlt: Boolean);
var A, B, Err: string; LT: TAITaskLinkType;
begin
  if InReview then Exit;
  A := Network.Node(AFromNode).Id;
  B := Network.Node(AToNode).Id;
  if AAlt then LT := atlSS else LT := atlFS;
  if Doc.AddLink(A, B, LT, AINoLag, False, Err) then
  begin
    SetStatus(Format(PJT('Vínculo %s -> %s (%s) criado.'), [A, B, AILinkTypeCode(LT)]), 1);
    FSelectedId := B;
    QueueRefresh;
  end
  else
    SetStatus(Err, 3);
end;

procedure TMultiProjectForm.BoardSelect(Sender: TObject; ACard: Integer);
begin
  if FUpdating or (ACard < 0) then Exit;
  SelectTask(Board.Card(ACard).Id);
end;

procedure TMultiProjectForm.BoardDblClick(Sender: TObject; ACard: Integer);
begin
  if ACard < 0 then Exit;
  SelectTask(Board.Card(ACard).Id);
  ShowStep(PAGE_TASK);
end;

procedure TMultiProjectForm.BoardMove(Sender: TObject; ACard, ANewColumn: Integer; var Accept: Boolean;
  var Reason: string);
var Id: string;
begin
  if InReview then begin Accept := False; Reason := PJT('Há uma revisão aberta: mudança de tarefa entra por ela.'); Exit; end;
  Id := Board.Card(ACard).Id;
  CheckArtifacts(nil);
  Accept := StateWorkspaceAllowed(BOARD_STATES[ANewColumn], Reason);
  if Accept then Accept := SetTaskState(Doc, Id, BOARD_STATES[ANewColumn], Reason);
  if Accept then
  begin
    SetStatus(Format('%s: %s', [Id, StateCaption(BOARD_STATES[ANewColumn])]), 1);
    FSelectedId := Id;
    QueueRefresh;
  end
  else
    SetStatus(Reason, 3);
end;

{ ---------------- barra e lateral ---------------- }

procedure TMultiProjectForm.NavClick(Sender: TObject);
begin
  ChatTab := False;              { a etapa clicada e o que a pessoa quer ver }
  ShowStep(TSuiteButton(Sender).Tag);
end;

procedure TMultiProjectForm.ViewClick(Sender: TObject);
begin
  ShowView(TSuiteButton(Sender).Tag);
end;

procedure TMultiProjectForm.ViewMenuClick(Sender: TObject);
begin
  if Sender is TMenuItem then ShowView(TMenuItem(Sender).Tag);
end;

procedure TMultiProjectForm.FitClick(Sender: TObject);
begin
  case CurrentView of
    VIEW_GANTT: Gantt.FitToRows;
    VIEW_NETWORK: Network.FitAll;
    VIEW_TEAM: Team.FitToBars;
  end;
end;

procedure TMultiProjectForm.ZoomInClick(Sender: TObject);
begin
  case CurrentView of
    VIEW_GANTT: Gantt.ZoomBy(1.4);
    VIEW_NETWORK: Network.Zoom(1.2);
    VIEW_TEAM: Team.ZoomBy(1.4);
  end;
end;

procedure TMultiProjectForm.ZoomOutClick(Sender: TObject);
begin
  case CurrentView of
    VIEW_GANTT: Gantt.ZoomBy(1 / 1.4);
    VIEW_NETWORK: Network.Zoom(1 / 1.2);
    VIEW_TEAM: Team.ZoomBy(1 / 1.4);
  end;
end;

procedure TMultiProjectForm.FilterChange(Sender: TObject);
begin
  if FUpdating then Exit;
  case FilterCombo.ItemIndex of
    1: Options.Filter := pfCritical;
    2: Options.Filter := pfLate;
    3: Options.Filter := pfSuggested;
    4: begin Options.Filter := pfChain; Options.FilterChain := Max(0, ChainList.ItemIndex); end;
    5: Options.Filter := pfRules;
  else
    Options.Filter := pfAll;
  end;
  Options.GroupBy := TPJGroupBy(EnsureRange(GroupCombo.ItemIndex, 0, Ord(High(TPJGroupBy))));
  RefreshAll;
end;

procedure TMultiProjectForm.ChainClick(Sender: TObject);
begin
  if FilterCombo.ItemIndex = 4 then FilterChange(Sender);
end;

procedure TMultiProjectForm.ObjectiveApplyForTest;
begin
  ObjectiveApply(nil);
end;

procedure TMultiProjectForm.PagesScrollForTest(APage: Integer);
var I: Integer;
begin
  for I := 0 to Pages.Pages[APage].ControlCount - 1 do
    if Pages.Pages[APage].Controls[I] is TScrollBox then
      with TScrollBox(Pages.Pages[APage].Controls[I]).VertScrollBar do Position := Range;
end;

procedure TMultiProjectForm.NewClickForTest;
begin
  NewClick(nil);
end;

function TMultiProjectForm.ConfirmDiscard: Boolean;
begin
  Result := not Doc.Modified or (MessageDlg('MultiProject', PJT('Descartar as alterações do projeto atual?'),
    mtConfirmation, [mbYes, mbNo], 0) = mrYes);
end;

{ botao Novo: as duas opcoes abrem embaixo dele }
procedure TMultiProjectForm.NewMenuClick(Sender: TObject);
var P: TPoint;
begin
  P := FileButtons[0].ClientToScreen(Point(0, FileButtons[0].Height));
  NewMenu.PopUp(P.X, P.Y);
end;

{ Ctrl+N: a mesma escolha, numa janela que explica cada opcao }
procedure TMultiProjectForm.NewClick(Sender: TObject);
var AMode: TPJProjectMode;
begin
  if not ConfirmDiscard then Exit;
  if PJAskProjectMode(Self, AMode) then StartProject(AMode);
end;

{ direto para a conversa, sem perguntar o modo }
procedure TMultiProjectForm.NewAIClick(Sender: TObject);
begin
  if not ConfirmDiscard then Exit;
  StartProject(pmAssisted);
end;

procedure TMultiProjectForm.NewPlainClick(Sender: TObject);
begin
  if ConfirmDiscard then StartProject(pmManual);
end;

procedure TMultiProjectForm.ShowTasks;
begin
  ChatTab := False;
  ShowView(CurrentView);
end;

procedure TMultiProjectForm.NewTaskClick(Sender: TObject);
begin
  ShowTasks;
  InsertClick(Sender);
  ShowStep(PAGE_TASK);
end;

procedure TMultiProjectForm.FindTaskClick(Sender: TObject);
var Id: string;
begin
  Id := PJFindTask(Self, Doc);
  if Id <> '' then GoToTask(Id);
end;

procedure TMultiProjectForm.GoToTask(const AId: string);
var I, Level: Integer;
begin
  if Doc.FindTask(AId) = nil then Exit;
  ShowTasks;
  { um filtro ligado esconderia a tarefa }
  if Gantt.IndexOfId(AId) < 0 then begin FilterCombo.ItemIndex := 0; FilterChange(nil); end;
  { e um resumo fechado tambem }
  I := Gantt.IndexOfId(AId);
  if I >= 0 then
  begin
    Level := Gantt.Row(I).Level;
    while I > 0 do
    begin
      Dec(I);
      if Gantt.Row(I).Level < Level then begin Level := Gantt.Row(I).Level; Gantt.SetCollapsed(I, False); end;
    end;
  end;
  SelectTask(AId);
  ShowStep(PAGE_TASK);
  if Gantt.IndexOfId(AId) >= 0 then Gantt.ScrollToRow(Gantt.IndexOfId(AId));
end;

function TMultiProjectForm.AboutText: string;
begin
  Result := 'MultiProject · MultiSuite · Maurinsoft' + LineEnding +
    PJT('Gestão de projetos mecânicos e eletrônicos') + LineEnding + LineEnding +
    Format(PJT('Versão: %s'), [PJ_APP_VERSION]) + LineEnding +
    Format(PJT('Compilação: %s'), [{$I %DATE%} + ' ' + {$I %TIME%}]) + LineEnding +
    Format(PJT('Programa: %s'), [ParamStr(0)]);
end;

procedure TMultiProjectForm.AboutClick(Sender: TObject);
begin
  MessageDlg(PJT('Sobre o MultiProject'), AboutText, mtInformation, [mbOK], 0);
end;

procedure TMultiProjectForm.ExitClick(Sender: TObject);
begin
  Close;           { FormCloseQuery pergunta se ha o que salvar }
end;

procedure TMultiProjectForm.StartProject(AMode: TPJProjectMode);
begin
  NewProject(AMode);
  ShowStep(0);
  if AMode = pmAssisted then ShowChat;
end;

procedure TMultiProjectForm.OpenClick(Sender: TObject);
var D: TOpenDialog;
begin
  if not ConfirmDiscard then Exit;
  D := TOpenDialog.Create(Self);
  try
    D.Filter := PJT('MultiProject (*.mproj)|*.mproj|Todos os arquivos|*.*');
    if D.Execute then OpenFile(D.FileName);
  finally
    D.Free;
  end;
end;

{ ---------------- banco PostgreSQL opcional ---------------- }

function TMultiProjectForm.SaveDatabase: Boolean;
var
  Id, JSONText: string;
  Revision: Int64;
begin
  Result := False;
  if not PJPGEnabled then
  begin
    SetStatus(PJT('O banco está desligado. Ligue em Projetos, Banco de dados do MultiCNC.'), 2);
    Exit;
  end;
  try
    JSONText := ProjectToJSONText(Doc);
    if FDBProjectId = '' then
    begin
      PJPGCreate(Doc.Name, JSONText, Id, Revision);
      FDBProjectId := Id;
      FDBArtifactProjectFile := ArtifactProjectFile;
    end
    else
      PJPGUpdate(FDBProjectId, Doc.Name, JSONText, FDBRevision, Revision);
    FDBRevision := Revision;
    FileName := '';
    Doc.MarkSaved;
    UpdateHeader;
    SetStatus(Format(PJT('Projeto salvo no PostgreSQL (revisão %s).'), [IntToStr(Revision)]), 1);
    Result := True;
  except
    on E: Exception do SetStatus(Format(PJT('PostgreSQL: %s'), [PJTMsg(E.Message)]), 3);
  end;
end;

procedure TMultiProjectForm.SaveDBClick(Sender: TObject);
begin
  SaveDatabase;
end;

procedure TMultiProjectForm.OpenDBClick(Sender: TObject);
var
  Projects: TPJStoredProjects;
  Index: Integer;
  ProjectName, JSONText: string;
  Revision: Int64;
  Temp: TPJProject;
begin
  if not PJPGEnabled then
  begin
    SetStatus(PJT('O banco está desligado. Ligue em Projetos, Banco de dados do MultiCNC.'), 2);
    Exit;
  end;
  try
    PJPGList(Projects);
    if not PJPGChooseProject(Self, Projects, Index) then Exit;
    if Doc.Modified and (MessageDlg('MultiProject',
      PJT('Descartar as alterações não salvas do projeto atual?'),
      mtConfirmation, [mbYes, mbNo], 0) <> mrYes) then Exit;
    PJPGRead(Projects[Index].Id, ProjectName, JSONText, Revision);
    Temp := TPJProject.Create;
    try
      ProjectFromJSONText(Temp, JSONText);
    finally
      Temp.Free;
    end;
    ProjectFromJSONText(Doc, JSONText);
    Doc.ClearHistory;
    Doc.MarkSaved;
    FDBProjectId := Projects[Index].Id;
    FDBRevision := Revision;
    FDBArtifactProjectFile := '';
    FileName := '';
    FSelectedId := '';
    DropAsk;
    RefreshAll;
    Gantt.FitToRows;
    Network.FitAll;
    Team.FitToBars;
    SetStatus(Format(PJT('Projeto PostgreSQL aberto: %s. Defina a pasta de artefatos no menu Projetos > Nuvem.'), [ProjectName]), 1);
    ChooseDBFolderClick(nil);
  except
    on E: Exception do SetStatus(Format(PJT('Falha ao abrir do PostgreSQL: %s'), [PJTMsg(E.Message)]), 3);
  end;
end;

procedure TMultiProjectForm.DeleteDBClick(Sender: TObject);
var
  Projects: TPJStoredProjects;
  Index: Integer;
  Revision: Int64;
begin
  if not PJPGEnabled then
  begin
    SetStatus(PJT('O banco está desligado. Ligue em Projetos, Banco de dados do MultiCNC.'), 2);
    Exit;
  end;
  try
    PJPGList(Projects);
    if not PJPGChooseProject(Self, Projects, Index) then Exit;
    if MessageDlg(PJT('Excluir no PostgreSQL'),
      Format(PJT('Excluir permanentemente "%s" do banco? Arquivos .mproj locais não serão apagados.'), [Projects[Index].Name]),
      mtConfirmation, [mbYes, mbNo], 0) <> mrYes then Exit;
    Revision := Projects[Index].Revision;
    if Projects[Index].Id = FDBProjectId then Revision := FDBRevision;
    PJPGDelete(Projects[Index].Id, Revision);
    if Projects[Index].Id = FDBProjectId then
    begin
      FileName := '';
      FDBProjectId := '';
      FDBRevision := 0;
      { Retain the local anchor until the user explicitly saves a new local file. }
      Doc.Modified := True;
      UpdateHeader;
    end;
    SetStatus(PJT('Projeto excluído apenas do PostgreSQL. Arquivos locais preservados.'), 1);
  except
    on E: Exception do SetStatus(Format(PJT('Falha ao excluir do PostgreSQL: %s'), [PJTMsg(E.Message)]), 3);
  end;
end;

procedure TMultiProjectForm.SaveClick(Sender: TObject);
begin
  if FDBProjectId <> '' then
    SaveDatabase
  else
    SaveLocalClick(Sender);
end;

function TMultiProjectForm.ArtifactProjectFile: string;
begin
  if FDBArtifactProjectFile <> '' then Result := FDBArtifactProjectFile
  else Result := FileName;
end;

procedure TMultiProjectForm.ChooseDBFolderClick(Sender: TObject);
var D: TSelectDirectoryDialog;
begin
  if FDBProjectId = '' then
  begin
    SetStatus(PJT('Abra ou salve um projeto no PostgreSQL primeiro.'), 2);
    Exit;
  end;
  D := TSelectDirectoryDialog.Create(Self);
  try
    D.Title := PJT('Selecione a pasta original dos artefatos deste projeto');
    if FDBArtifactProjectFile <> '' then
      D.InitialDir := ExtractFilePath(FDBArtifactProjectFile);
    if not D.Execute then Exit;
    FDBArtifactProjectFile := IncludeTrailingPathDelimiter(ExpandFileName(D.FileName)) +
      '.multiproject-' + FDBProjectId + '.mproj';
    CheckArtifacts(nil);
    RefreshAll;
    SetStatus(Format(PJT('Pasta local de artefatos: %s'), [ExtractFilePath(FDBArtifactProjectFile)]), 1);
  finally D.Free; end;
end;

function TMultiProjectForm.EnsureArtifactWorkspace: Boolean;
begin
  if ArtifactProjectFile = '' then
  begin
    if FDBProjectId <> '' then ChooseDBFolderClick(nil)
    else SaveLocalClick(nil);
  end;
  Result := ArtifactProjectFile <> '';
  if not Result then SetStatus(PJT('Defina a pasta local de artefatos antes de continuar.'), 2);
end;

function TMultiProjectForm.StateWorkspaceAllowed(ANew: TPJTaskState; out Reason: string): Boolean;
begin
  Result := not ((FDBProjectId <> '') and (ArtifactProjectFile = '') and
    (ANew in [tsInProgress, tsReview, tsDone]));
  Reason := '';
  if not Result then
    Reason := PJT('Defina a pasta de artefatos do projeto antes de iniciar, revisar ou concluir tarefas.');
end;

procedure TMultiProjectForm.SaveCopyClick(Sender: TObject);
var D: TSaveDialog; CopyDoc: TPJProject; I: Integer; FN: string;
begin
  if (FDBProjectId <> '') and not EnsureArtifactWorkspace then Exit;
  D := TSaveDialog.Create(Self);
  try
    D.Filter := PJT('MultiProject (*.mproj)|*.mproj');
    D.DefaultExt := 'mproj';
    D.Options := D.Options + [ofOverwritePrompt];
    D.FileName := StringReplace(Trim(Doc.Name), ' ', '_', [rfReplaceAll]) + '.mproj';
    if not D.Execute then Exit;
    CopyDoc := TPJProject.Create;
    try
      ProjectFromJSONText(CopyDoc, ProjectToJSONText(Doc));
      for I := 0 to CopyDoc.Count - 1 do
      begin
        FN := PJArtifactFile(CopyDoc[I], ArtifactProjectFile);
        if FN <> '' then CopyDoc[I].Artifact.Path :=
          ExtractRelativePath(ExtractFilePath(ExpandFileName(D.FileName)), FN);
      end;
      SaveProjectFile(CopyDoc, D.FileName);
      SetStatus(Format(PJT('Cópia local salva; projeto ativo preservado: %s'), [D.FileName]), 1);
    except on E: Exception do SetStatus(Format(PJT('Falha ao salvar cópia: %s'), [PJTMsg(E.Message)]), 3);
    end;
    CopyDoc.Free;
  finally D.Free; end;
end;

procedure TMultiProjectForm.SaveLocalClick(Sender: TObject);
begin
  if FileName <> '' then SaveFile(FileName) else SaveAsClick(Sender);
end;

{ o projeto aberto passa a ser o arquivo novo; o antigo fica como estava }
procedure TMultiProjectForm.SaveAsClick(Sender: TObject);
var D: TSaveDialog;
begin
  D := TSaveDialog.Create(Self);
  try
    D.Filter := PJT('MultiProject (*.mproj)|*.mproj');
    D.DefaultExt := 'mproj';
    D.Options := D.Options + [ofOverwritePrompt];
    if ArtifactProjectFile <> '' then D.InitialDir := ExtractFilePath(ArtifactProjectFile);
    D.FileName := StringReplace(Trim(Doc.Name), ' ', '_', [rfReplaceAll]) + '.mproj';
    if FileName <> '' then D.FileName := ExtractFileName(FileName);
    if D.Execute then SaveFile(D.FileName);
  finally
    D.Free;
  end;
end;

procedure TMultiProjectForm.DemoClick(Sender: TObject);
begin
  if not ConfirmDiscard then Exit;
  LoadExample;
end;

procedure TMultiProjectForm.ValidateClick(Sender: TObject);
var L: TPJIssues;
begin
  RefreshAll;
  ShowStep(4);
  L := Doc.Validate;
  if not Sched.Valid then SetStatus(Format(PJT('Cronograma não calculado: %s'), [PJTMsg(Sched.Error)]), 3)
  else if ErrorCount(L) > 0 then SetStatus(Format(PJT('%d erros na validação. Veja a lista na etapa 5.'), [ErrorCount(L)]), 3)
  else if Length(L) + Length(Sched.Issues) > 0 then
    SetStatus(Format(PJT('Plano válido com %d avisos.'), [Length(L) + Length(Sched.Issues)]), 2)
  else
    SetStatus(PJT('Plano válido, sem avisos.'), 1);
end;

procedure TMultiProjectForm.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  CanClose := True;
  if Doc.Modified then
    CanClose := MessageDlg('MultiProject', PJT('Sair sem salvar as alterações?'), mtConfirmation,
      [mbYes, mbNo], 0) = mrYes;
end;

{ F6: centro, painel direito e lateral, em roda }
procedure TMultiProjectForm.NextArea;
var C: TWinControl; K: Integer;

  function Inside(A: TWinControl): Boolean;
  var W: TWinControl;
  begin
    W := ActiveControl; Result := False;
    while W <> nil do begin if W = A then Exit(True); W := W.Parent; end;
  end;

  function FirstField: TWinControl;
  var L: TFPList; I: Integer;
  begin
    if Known.Visible then Exit(Known.List);
    if DocPanel.Side.Visible then Exit(DocPanel.Side);
    if SheetPanel.Side.Visible then if SheetPanel.Side.Parts.Visible then Exit(SheetPanel.Side.Parts) else Exit(SheetPanel.Side);
    if ReviewPanel.Side.Visible then Exit(ReviewPanel.Side);
    Result := nil;
    L := TFPList.Create;
    try
      Pages.ActivePage.GetTabOrderList(L);
      for I := 0 to L.Count - 1 do
        if TWinControl(L[I]).TabStop and TWinControl(L[I]).CanFocus and not (TObject(L[I]) is TScrollBox) then Exit(TWinControl(L[I]));
    finally
      L.Free;
    end;
  end;

  function Enter(A: Integer): Boolean;
  begin
    C := nil;
    case A of
      0: if DocPanel.Visible then C := DocPanel.View
         else if SheetPanel.Visible then C := SheetPanel.View
         else if ReviewPanel.Visible then C := ReviewPanel.Table
         else if Chat.Visible and (Chat.Parent = WorkPanel) then C := Chat.Input
         else case CurrentView of
           VIEW_NETWORK: C := Network;
           VIEW_BOARD: C := Board;
           VIEW_TEAM: C := Team;
           else C := Gantt;
         end;
      1: if Chat.Visible and (Chat.Parent = RightPanel) then C := Chat.Input
         else C := FirstField;
      else if ChatButton.Visible then C := ChatButton else C := AIProjectButton;
    end;
    Result := (C <> nil) and C.CanFocus;
    if Result then ActiveControl := C;
  end;

begin
  if Inside(WorkPanel) then K := 1 else if Inside(RightPanel) then K := 2 else K := 0;
  if not Enter(K) then Enter((K + 1) mod 3);
end;

procedure TMultiProjectForm.FormKey(Sender: TObject; var Key: Word; Shift: TShiftState);
var InText: Boolean;
begin
  if (Shift = []) and (Key = VK_F6) then begin NextArea; Key := 0; Exit; end;
  if (Shift = []) and (Key = VK_ESCAPE) and Chat.CancelWait then begin Key := 0; Exit; end;
  { nos campos de texto do painel, so os atalhos com Ctrl/F valem }
  InText := (ActiveControl is TCustomEdit) or (ActiveControl is TCustomGrid) or Gantt.Editing;
  if (ssCtrl in Shift) and not (ssShift in Shift) then
    case Key of
      VK_N: begin NewClick(nil); Key := 0; end;
      VK_F: begin FindTaskClick(nil); Key := 0; end;
      VK_O: begin OpenClick(nil); Key := 0; end;
      VK_S: begin SaveClick(nil); Key := 0; end;
      VK_J: if Doc.Mode = pmAssisted then begin ShowChat; Key := 0; end;
      VK_Z: if not InText then begin UndoClick(nil); Key := 0; end;
      VK_Y: if not InText then begin RedoClick(nil); Key := 0; end;
      VK_F2: begin LinkNextClick(nil); Key := 0; end;
      VK_1: begin ShowView(VIEW_GANTT); Key := 0; end;
      VK_2: begin ShowView(VIEW_NETWORK); Key := 0; end;
      VK_3: begin ShowView(VIEW_BOARD); Key := 0; end;
      VK_4: begin ShowView(VIEW_TEAM); Key := 0; end;
    end
  else if (ssCtrl in Shift) and (ssShift in Shift) and (Key = VK_F2) then
  begin
    if SelectedTask <> nil then
    begin
      RelPredEdit.Text := '';
      RelPredApply(nil);
    end;
    Key := 0;
  end
  else if (Shift = [ssShift]) and (Key = VK_F2) then
  begin
    ShowStep(PAGE_TASK);
    Key := 0;
  end
  else if (Shift = [ssAlt, ssShift]) and (Key = VK_RIGHT) then begin IndentClick(nil); Key := 0; end
  else if (Shift = [ssAlt, ssShift]) and (Key = VK_LEFT) then begin OutdentClick(nil); Key := 0; end
  else if (Shift = []) and not InText then
    case Key of
      VK_INSERT: begin InsertClick(nil); Key := 0; end;
      VK_DELETE: begin DeleteClick(nil); Key := 0; end;
      VK_F9: begin RecalcClick(nil); Key := 0; end;
      VK_ESCAPE: if CurrentStep = PAGE_TASK then begin TaskBack(nil); Key := 0; end;
    end
  else if (Shift = []) and (Key = VK_F9) then
  begin
    RecalcClick(nil);
    Key := 0;
  end;
end;

{ ---------------- etapa 1: objetivo ---------------- }

procedure TMultiProjectForm.LoadObjectivePage;
var I: Integer;
begin
  OName.Text := Doc.Name;
  OShort.Text := Doc.ObjectiveShort;
  OLong.Text := Doc.ObjectiveLong;
  OScope.Text := Doc.ObjectiveScope;
  OSuccess.Lines.Clear;
  for I := 0 to High(Doc.ObjectiveSuccess) do OSuccess.Lines.Add(Doc.ObjectiveSuccess[I].Text);
  OStart.Text := FormatBRDateTime(Doc.StartDate);
  OCalendar.Items.Clear;
  for I := 0 to Doc.CalendarCount - 1 do OCalendar.Items.Add(CalendarCaption(Doc.Calendars[I].Name));
  OCalendar.ItemIndex := Doc.IndexOfCalendar(Doc.ProjectCalendarName);
  ORevision.Text := Doc.Revision;
  OAuthor.Text := Doc.Author;
  GateBox.Checked := Doc.FabricationGate;
  RefreshFeasibility;
end;

procedure TMultiProjectForm.RefreshFeasibility;
begin
  FeasibilityButton.Enabled := (Doc.Mode = pmAssisted) and not Asker.Busy;
  AnalystButton.Enabled := Doc.Mode = pmAssisted;
  if Doc.Mode <> pmAssisted then
    FeasibilityLabel.Caption := PJT('Só no modo assistido.')
  else if Doc.FeasibilityLock <> '' then
    FeasibilityLabel.Caption := Doc.FeasibilityLock
  else
    FeasibilityLabel.Caption := Format(PJT('Viável e aceito: %s.'), [Doc.Feasibility[Doc.Feasibility.Count - 1].Id]);
end;

{ ---------------- perguntas a IA em segundo plano ---------------- }

procedure TMultiProjectForm.AskBusy(Sender: TObject);
var I: Integer; Wait: Boolean; Tip: string;
begin
  Wait := Asker.Busy;
  Tip := PJT('Aguardando a resposta');
  for I := 0 to High(FAIButtons) do
    with FAIButtons[I] do
    begin
      Button.Enabled := not Wait;
      if Wait then Button.Hint := Tip else Button.Hint := PJT(HintText);
      Button.ShowHint := Button.Hint <> '';
    end;
  for I := 0 to High(FAIItems) do FAIItems[I].Enabled := not Wait;
  if Chat <> nil then begin Chat.Rebuild; DocPanel.Rebuild; SheetPanel.Rebuild; ReviewPanel.Rebuild; RefreshPhase; end;
  RefreshFeasibility;
end;

procedure TMultiProjectForm.AddAIButton(B: TSuiteButton);
begin
  SetLength(FAIButtons, Length(FAIButtons) + 1);
  FAIButtons[High(FAIButtons)].Button := B;
  FAIButtons[High(FAIButtons)].HintText := B.Hint;
end;

procedure TMultiProjectForm.DropAsk;
begin
  if Asker = nil then Exit;
  Asker.Cancel;
  AskPanel.Clear;
  FAskAnswer := '';
  if Chat = nil then Exit;
  ChatTab := True;
  { o assistido abre na conversa; o manual, como sempre }
  if Doc.Mode = pmAssisted then ChatPlace := cpCenter else ChatPlace := cpSide;
  if FileName <> '' then
    if (FileExists(FileName) and FileIsReadOnly(FileName)) then Chat.ReadOnlyReason := 'Este arquivo é só para leitura. Salve uma cópia para conversar.' else Chat.ReadOnlyReason := ''
  else Chat.ReadOnlyReason := '';
  if Doc.Mode = pmAssisted then RightPanel.Width := Max(PJPx(336), PJPx(PJLocalInt('LarguraDaConversa', 336)));
  FGoOn := False;
  Agents.ReadOnly := Chat.ReadOnlyReason <> ''; Agents.ProjectOpened; if AgentWindow <> nil then AgentWindow.ShowNothing; Sync.ProjectOpened;
  Chat.ProjectOpened;
  Known.ProjectOpened;
  DocPanel.ReadOnly := Chat.ReadOnlyReason <> ''; DocPanel.ProjectOpened;
  SheetPanel.ReadOnly := DocPanel.ReadOnly; SheetPanel.ProjectOpened;
  ReviewPanel.ReadOnly := DocPanel.ReadOnly; ReviewPanel.ProjectOpened;
  PlaceChat;
end;

{ nada vai a um provedor sem este sim }
function TMultiProjectForm.Consent(const ATitle, AText: string): Boolean;
begin
  if Assigned(OnConsent) then Result := OnConsent(ATitle, AText)
  else Result := MessageDlg(ATitle, AText, mtConfirmation, [mbYes, mbNo], 0) = mrYes;
end;

function TMultiProjectForm.Typing: Boolean;
begin
  Result := Gantt.Editing or (CurrentStep = PAGE_TASK) or
    ((ActiveControl is TCustomEdit) and not TCustomEdit(ActiveControl).ReadOnly) or (ActiveControl is TCustomGrid);
end;

{ imagens soltas em qualquer lugar da janela vao para a conversa }
procedure TMultiProjectForm.FilesDropped(Sender: TObject; const AFiles: array of string);
begin
  if Doc.Mode <> pmAssisted then begin SetStatus(PJT('Imagens entram na conversa, no projeto com IA.'), 2); Exit; end;
  if not Chat.IsVisible then ShowChat;
  Chat.DropFiles(AFiles);
end;

{ ---------------- a conversa: no centro ou ao lado ---------------- }

procedure TMultiProjectForm.AnalystClick(Sender: TObject);
begin
  if Doc.Mode <> pmAssisted then begin SetStatus(PJT('A conversa com o analista é do modo assistido.'), 2); Exit; end;
  ShowChat;
end;

procedure TMultiProjectForm.ShowChat;
begin
  if Doc.Mode <> pmAssisted then Exit;
  ChatPlace := cpCenter;
  PlaceChat;
  Chat.FocusInput;
end;

{ ---------------- a documentacao (MA07) ---------------- }

procedure TMultiProjectForm.ShowDoc;
begin
  if Doc.Mode <> pmAssisted then Exit;
  ChatPlace := cpDoc; ChatTab := False;
  PlaceChat;
  if DocPanel.View.CanFocus then DocPanel.View.SetFocus;
end;

procedure TMultiProjectForm.DocWrite(AAI: Boolean);
begin
  if not DocPanel.Write(AAI) then Exit;
  { as tarefas ja existem: o texto se atualiza sem tirar a pessoa da conversa, e
    o trabalho segue }
  if Doc.Count > 0 then begin FGoOn := AAI; FGoConfirm := False; FGoRedo := True; ChatChanged(nil); end else ShowDoc;
end;

{ o texto ficou pronto: as fichas que a revisao mudou sao terminadas em seguida }
procedure TMultiProjectForm.GoOn(Data: PtrInt);
var I: Integer; Had: Boolean;
begin
  if not FGoOn or DocPanel.Writing then Exit;
  if FGoConfirm and Doc.DocCurrent and (Doc.DecisionLock = Doc.DocumentLock) and (Doc.DocumentLock <> '') then begin FGoConfirm := False; DocPanel.Confirm; Exit; end;
  { falta a pessoa confirmar o texto, ou alguem aprovar: espera }
  if Doc.DecisionLock <> '' then
  begin
    if (Doc.DecisionLock <> Doc.DocumentLock) and (Doc.DecisionLock <> Doc.ApprovalLock) then FGoOn := False;
    Exit;
  end;
  FGoOn := False;
  Had := False;
  for I := 0 to Doc.Count - 1 do Had := Had or (Doc[I].Sheet.WrittenAt > 0);
  if Had and Chat.CanGoOn then SheetPanel.Write('', FGoRedo);
end;

procedure TMultiProjectForm.DocRead(Sender: TObject);
begin
  ShowDoc;
end;

procedure TMultiProjectForm.DocWord(Sender: TObject);
begin
  DocPanel.SaveWord;
end;

{ da folha para o cartao da aprovacao }
procedure TMultiProjectForm.DocApproval(Sender: TObject; const ARef: string);
begin
  ChatTab := True; PlaceChat;
  if ARef = 'informar' then Chat.InformApproval
  else if ARef = 'lembrar' then Chat.RemindApproval
  else Chat.GoToLock;
end;

{ aprovado ou dispensado: com IA, ela propoe as tarefas; sem, a pessoa insere }
procedure TMultiProjectForm.PrepareTasks(Sender: TObject);
var Spec: TPJAskSpec; Why: string;
begin
  if PJLoadAskSpec(Spec, Why) then begin SheetPanel.AskList; Exit; end;
  ShowTasks;
  ShowStep(1);
  SetStatus(PJT('Insira as tarefas, ou configure a IA para ela propor.'));
end;

{ ---------------- as fichas (MA09) ---------------- }

procedure TMultiProjectForm.SheetShow(Sender: TObject);
begin
  if Doc.Mode <> pmAssisted then Exit;
  ChatPlace := cpSheet; ChatTab := False;
  PlaceChat;
  if SheetPanel.View.CanFocus then SheetPanel.View.SetFocus;
end;

{ a ficha continua no centro; a pergunta vai para o campo da conversa, ao lado }
procedure TMultiProjectForm.SheetAsk(const ALabel, AText: string; AEnd: TPJSheetEvent);
begin
  if ChatPlace <> cpCenter then begin ChatTab := True; PlaceChat; end;
  Chat.AskSheet(ALabel, AText, AEnd);
end;

procedure TMultiProjectForm.SheetClick(Sender: TObject);
begin
  if Doc.Mode <> pmAssisted then begin SetStatus(PJT('As fichas são do modo assistido.'), 2); Exit; end;
  SheetPanel.Open(FSelectedId);
end;

procedure TMultiProjectForm.PauseClick(Sender: TObject);
begin
  SheetPanel.Pause;
end;

procedure TMultiProjectForm.DocRetry(Sender: TObject);
begin
  DocPanel.WriteTexts;
end;

{ a folha continua no centro; a conversa abre ao lado }
procedure TMultiProjectForm.DocTalk(Sender: TObject; const ARef: string);
begin
  ChatTab := True; PlaceChat;
  Chat.Quote(ARef);
end;

procedure TMultiProjectForm.DocOrigin(Sender: TObject; const ARef: string);
begin
  ChatTab := True; PlaceChat;
  Chat.ShowOrigin(ARef);
end;

procedure TMultiProjectForm.DocStatus(Sender: TObject; const ARef: string);
begin
  SetStatus(ARef);
end;

function TMultiProjectForm.DocSaveAs(var AFile: string): Boolean;
var D: TSaveDialog;
begin
  if Assigned(OnDocSaveAs) then Exit(OnDocSaveAs(AFile));
  D := TSaveDialog.Create(Self);
  try
    D.Filter := PJT('Documento do Word (*.docx)|*.docx'); D.DefaultExt := 'docx';
    D.Options := D.Options + [ofOverwritePrompt];
    if ArtifactProjectFile <> '' then D.InitialDir := ExtractFilePath(ArtifactProjectFile);
    D.FileName := AFile;
    Result := D.Execute;
    if Result then AFile := D.FileName;
  finally
    D.Free;
  end;
end;

{ no assistido quem numera as etapas e a barra de cima: a lateral fica sem numero }
procedure TMultiProjectForm.NameNav;
var I: Integer; S: string;
begin
  for I := 0 to 6 do
  begin
    S := PJT(PJ_STEPS[I]);
    if Doc.Mode = pmAssisted then S := Trim(Copy(S, 2, MaxInt));
    if Nav[I].Caption <> S then Nav[I].Caption := S;
  end;
end;

procedure TMultiProjectForm.PlaceChat;
var Assisted, Center, Reading, Sheet, Rev: Boolean; I: Integer; Host: TWinControl;
begin
  if Chat = nil then Exit;
  Assisted := Doc.Mode = pmAssisted;
  Center := Assisted and (ChatPlace = cpCenter);
  Sheet := Assisted and (ChatPlace = cpSheet);
  Rev := Assisted and (ChatPlace = cpReview);
  Reading := Assisted and (ChatPlace = cpDoc) or Sheet or Rev;
  StepBar.Visible := Assisted;
  if Assisted then StepBar.Top := Header.Height;
  if TaskSheetButton.Visible <> Assisted then
  begin
    { a dica desce para dar lugar ao botao; no Tradicional fica onde sempre esteve }
    TaskSheetButton.Visible := Assisted;
    for I := 0 to High(FFlow) do
      if FFlow[I].C = FTaskTips then if Assisted then Inc(FFlow[I].Top, PJPx(42)) else Dec(FFlow[I].Top, PJPx(42));
    ReflowPage(1);
  end;
  NameNav;
  if ChatButton.Visible <> Assisted then begin ChatButton.Visible := Assisted; AIProjectButton.Visible := not Assisted; LayoutSidebar; end;
  { o que muda de lugar e o painel inteiro: rolagem, rascunho e espera vao junto }
  if Center then Host := WorkPanel else Host := RightPanel;
  if Chat.Parent <> Host then begin Chat.Visible := False; Chat.Parent := Host; end;
  BarPanel.Visible := not Center and not Reading;
  Gantt.Visible := not Center and not Reading and (CurrentView = VIEW_GANTT);
  Network.Visible := not Center and not Reading and (CurrentView = VIEW_NETWORK);
  Board.Visible := not Center and not Reading and (CurrentView = VIEW_BOARD);
  Team.Visible := not Center and not Reading and (CurrentView = VIEW_TEAM);
  DocPanel.Visible := Reading and not Sheet and not Rev; DocPanel.Side.Visible := DocPanel.Visible and not ChatTab;
  SheetPanel.Visible := Sheet; SheetPanel.Side.Visible := Sheet and not ChatTab;
  ReviewPanel.Visible := Rev; ReviewPanel.Side.Visible := Rev and not ChatTab;
  if Rev then TabProps.Caption := PJT('Revisão') else if Sheet then TabProps.Caption := PJT('Fichas') else if Reading then TabProps.Caption := PJT('Documentação') else TabProps.Caption := PJT('Propriedades');
  TabStrip.Visible := Assisted and not Center;
  Known.Visible := Center;
  Pages.Visible := not Assisted or (not Center and not Reading and not ChatTab);
  Chat.Visible := Center or (Assisted and ChatTab);
  RightSplitter.Visible := Assisted;
  if Assisted then RightSplitter.Left := RightPanel.Left - 1 else RightPanel.Width := PJPx(336);
  if ChatTab then begin TabChat.SetLook(sbsSolid, clSuitePrimary); TabProps.SetLook(sbsOutline, clSuitePrimary); end
  else begin TabChat.SetLook(sbsOutline, clSuitePrimary); TabProps.SetLook(sbsSolid, clSuitePrimary); end;
  if Center or Reading then for I := 0 to 6 do Nav[I].SetLook(sbsSoft, clSuitePrimary);
  if Center then ChatButton.SetLook(sbsSolid, clSuitePrimary, sikSend) else ChatButton.SetLook(sbsSoft, clSuitePrimary, sikSend);
  RefreshPhase;
end;

procedure TMultiProjectForm.TabClick(Sender: TObject);
begin
  if Sender = TabWide then begin ShowChat; Exit; end;
  ChatTab := Sender = TabChat;
  PlaceChat;
  if ChatTab then Chat.FocusInput;
end;

procedure TMultiProjectForm.KnownItem(Sender: TObject; const AItem: string);
begin
  Chat.ShowTopic(AItem);
end;

procedure TMultiProjectForm.LockClick(Sender: TObject);
begin
  { so falta ler: abre a documentacao }
  if (Doc.Docs.Count > 0) and Doc.DocCurrent and (Doc.DocumentLock <> '') and (Doc.DecisionLock = Doc.DocumentLock) then begin ShowDoc; Exit; end;
  if (Doc.Decisions.OpenCount = 0) and (Doc.Reviews.ActiveIndex >= 0) then
  begin
    if Doc.Mode = pmAssisted then ReviewPanel.Open else begin ChatTab := False; ShowStep(5); end;
    Exit;
  end;
  ShowChat;
  Chat.GoToLock;
end;

procedure TMultiProjectForm.KnownSee(Sender: TObject);
begin
  Chat.ShowUnderstanding;
end;

procedure TMultiProjectForm.SplitterMoved(Sender: TObject);
begin
  PJSetLocalInt('LarguraDaConversa', MulDiv(RightPanel.Width, 100, PJPx(100)));
end;

{ barra de fases e ponto laranja, do estado atual do projeto }
procedure TMultiProjectForm.RefreshLock;
var On_: Boolean;
begin
  if LockButton = nil then Exit;
  On_ := Doc.DecisionLock <> '';
  LockButton.Hint := Doc.DecisionLock; LockButton.ShowHint := True;
  if (SheetPanel <> nil) and (PauseButton.Visible <> SheetPanel.Running) then begin PauseButton.Visible := SheetPanel.Running; FormResizeUI(nil); end;
  if Doc.Mode = pmAssisted then On_ := False;      { o Avancar leva ate la }
  if On_ = LockButton.Visible then Exit;
  LockButton.Visible := On_;
  FormResizeUI(nil);
end;

procedure TMultiProjectForm.RefreshPhase;
const STATES: array[TPJPhaseState] of TAIStepState = (assFuture, assCurrent, assWaiting, assDone, assSkipped);
var Ph: TPJPhase; Info: TPJPhaseInfo; Wait: Boolean;
begin
  RefreshLock;
  if (Chat = nil) or (Doc.Mode <> pmAssisted) then
  begin
    if ChatDot <> nil then ChatDot.Visible := False;
    Exit;
  end;
  if StepBar.Count = 0 then
    for Ph := Low(Ph) to High(Ph) do StepBar.Add('', assFuture);
  if Known.Visible then Known.Rebuild;
  { voltar de etapa sem dizer por que deixa a pessoa perdida }
  if (FPhaseDoc = Doc.Id) and (Ord(PJPhase(Doc)) <> FPhase) then
  begin
    PJLogEvent('Etapa', 'mudou', Format('%d -> %d, %s', [FPhase + 1, Ord(PJPhase(Doc)) + 1, Doc.DecisionLock]));
    if (Ord(PJPhase(Doc)) < FPhase) and (Doc.DecisionLock <> '') then SetStatus(Doc.DecisionLock, 2);
  end;
  if (FPhaseDoc <> Doc.Id) or (Ord(PJPhase(Doc)) <> FPhase) then FLook := -1;
  FPhaseDoc := Doc.Id; FPhase := Ord(PJPhase(Doc));
  for Ph := Low(Ph) to High(Ph) do
  begin
    Info := PJPhaseInfo(Doc, Ph);
    StepBar.SetCaption(Ord(Ph), PhaseCaption(Ph));
    StepBar.SetState(Ord(Ph), STATES[Info.State], Info.Hint);
  end;
  RefreshWizard;
  Wait := Chat.WaitsPerson and not ((ChatPlace = cpCenter) or ChatTab);
  ChatDot.Visible := Wait;
  if Wait then
  begin
    ChatDot.SetBounds(ChatButton.Left + ChatButton.Width - PJPx(18), ChatButton.Top + (ChatButton.Height - PJPx(9)) div 2, PJPx(9), PJPx(9));
    ChatDot.BringToFront;
    ChatButton.Hint := PJT('A conversa espera por você (Ctrl+J)');
  end
  else ChatButton.Hint := PJT('Ir para a conversa (Ctrl+J)');
  ChatButton.ShowHint := True;
end;

{ ---------------- o assistente ---------------- }

{ a etapa que a pessoa esta olhando: a do projeto, ou uma anterior depois do Voltar }
function TMultiProjectForm.LookedPhase: Integer;
begin
  Result := Ord(PJPhase(Doc));
  if (FLook >= 0) and (FLook < Result) then Result := FLook;
end;

procedure TMultiProjectForm.RefreshWizard;
var N, Cur: Integer; S: string;
begin
  if (NextButton = nil) or (Chat = nil) or (Doc.Mode <> pmAssisted) then Exit;
  if OpenToolButton.Visible <> (ChatPlace = cpSide) then FormResizeUI(nil);
  Cur := Ord(PJPhase(Doc)); N := LookedPhase;
  BackButton.Enabled := N > 0;
  NextButton.Enabled := (N < Cur) or not (Chat.Working or DocPanel.Writing) and not ((Cur = Ord(phReady)) and (Doc.FinishedAt > 0));
  if N < Cur then S := Format(PJT('Você voltou para ver esta etapa. Avançar leva de volta à etapa %d.'), [Cur + 1])
  else if DocPanel.Writing then S := DocPanel.Progress
  else if (ChatPlace = cpDoc) and (Doc.DocumentLock <> '') and Doc.DocCurrent then S := Format(PJT('Próximo passo: %s'), [PJT('Confirmar a documentação')])
  else S := Chat.NextText;
  InfoLabel.Caption := Format(PJT('Etapa %d de %d: %s'), [N + 1, Ord(High(TPJPhase)) + 1, PhaseCaption(TPJPhase(N))]) + '  •  ' + S;
  InfoLabel.Hint := InfoLabel.Caption; InfoLabel.ShowHint := True;
  InfoLabel.Font.Color := clSuiteText;
  NextButton.Hint := S; NextButton.ShowHint := True;
end;

{ abre a tela da etapa }
procedure TMultiProjectForm.ShowPhase(N: Integer);
begin
  case TPJPhase(N) of
    phUnderstand: begin ShowChat; if Doc.Survey.Confirmed then Chat.ShowUnderstanding; end;
    phDocument: if Doc.Docs.Count > 0 then ShowDoc else begin ShowChat; Chat.GoToLock; end;
    phTasks: if Doc.Count > 0 then SheetPanel.Open('') else begin ShowChat; Chat.GoToLock; end;
  else
    begin ShowChat; Chat.GoToStep; end;
  end;
end;

procedure TMultiProjectForm.BackClick(Sender: TObject);
var N: Integer;
begin
  N := LookedPhase - 1;
  { aprovacao dispensada nao tem o que ver }
  if (N = Ord(phApprove)) and (Doc.ApprovalStatus.State = aasWaived) then Dec(N);
  if N < 0 then Exit;
  FLook := N; ShowPhase(N); RefreshWizard;
end;

procedure TMultiProjectForm.NextClick(Sender: TObject);
var N, Cur: Integer;
begin
  Cur := Ord(PJPhase(Doc)); N := LookedPhase;
  if N < Cur then
  begin
    Inc(N);
    if (N = Ord(phApprove)) and (N < Cur) and (Doc.ApprovalStatus.State = aasWaived) then Inc(N);
    if N >= Cur then FLook := -1 else FLook := N;
    ShowPhase(N);
  end
  else if (ChatPlace = cpDoc) and Doc.DocCurrent and (Doc.DocumentLock <> '') and not DocPanel.Writing then
  begin
    DocPanel.Confirm;
    if Doc.DocumentLock = '' then begin ShowChat; Chat.GoToStep; end;
  end
  else if ChatPlace <> cpCenter then begin ShowChat; Chat.GoToStep; end
  else Chat.Advance;
  RefreshWizard;
end;

procedure TMultiProjectForm.ChatOpenTask(Sender: TObject; const AId: string);
begin
  GoToTask(AId);
end;

{ fase feita ou atual: mostra o resultado; futura: diz o que falta }
procedure TMultiProjectForm.PhaseClick(Sender: TObject; AStep: Integer);
var R: TRect; P: TPoint;
begin
  if StepBar.Step(AStep).State in [assDone, assCurrent, assWaiting] then
  begin
    if AStep < Ord(PJPhase(Doc)) then FLook := AStep else FLook := -1;
    ShowPhase(AStep); RefreshWizard;
  end
  else
  begin
    if PhaseTip = nil then begin PhaseTip := THintWindow.Create(Self); PhaseTip.HideInterval := 5000; PhaseTip.AutoHide := True; end;
    R := PhaseTip.CalcHintRect(PJPx(320), StepBar.Step(AStep).Hint, nil);
    P := StepBar.ClientToScreen(Point(StepBar.StepRect(AStep).Left, StepBar.Height));
    OffsetRect(R, P.X, P.Y);
    PhaseTip.ActivateHint(R, StepBar.Step(AStep).Hint);
  end;
  SetStatus(StepBar.Step(AStep).Hint);
end;

procedure TMultiProjectForm.ChatChanged(Sender: TObject);
begin
  if CurrentStep = 0 then LoadObjectivePage;
  RefreshAll;
  if AgentWindow <> nil then AgentWindow.Renew;
  RefreshFeasibility;
  if FGoOn and not DocPanel.Writing then Application.QueueAsyncCall(@GoOn, 0);
end;

{ o parecer mora na conversa }
procedure TMultiProjectForm.FeasibilityClick(Sender: TObject);
begin
  if Doc.Mode <> pmAssisted then begin SetStatus(PJT('A checagem de viabilidade é do modo assistido.'), 2); Exit; end;
  ShowChat;
  Chat.GoToLock;
end;

function SameWords(const A, B: string): Boolean;
begin
  Result := Trim(AdjustLineBreaks(A, tlbsLF)) = Trim(AdjustLineBreaks(B, tlbsLF));
end;

procedure TMultiProjectForm.ObjectiveApply(Sender: TObject);
var D: TDateTime; I, N: Integer; Old: TPJCriteria; Err: string; L: TStringList;
begin
  if not TryParseBRDateTime(OStart.Text, D) or (D = 0) then
  begin
    SetStatus(PJT('Início inválido: use dd/mm/aaaa hh:mm'), 3);
    Exit;
  end;
  Old := Doc.ObjectiveSuccess;
  Doc.BeginChange('Editar objetivo');
  try
    Doc.Name := Trim(OName.Text);
    Doc.ObjectiveShort := Trim(OShort.Text);
    { o campo troca so o fim de linha: isso nao e mudar o objetivo, e nao pode
      derrubar a viabilidade ja aceita }
    if not SameWords(Doc.ObjectiveLong, OLong.Text) then Doc.ObjectiveLong := OLong.Text;
    if not SameWords(Doc.ObjectiveScope, OScope.Text) then Doc.ObjectiveScope := OScope.Text;
    N := 0;
    Doc.ObjectiveSuccess := nil;
    { no Windows, Lines devolve as linhas ja quebradas pela largura do campo, e um
      criterio comprido virava dois; o texto inteiro so tem as quebras da pessoa }
    L := TStringList.Create;
    try
    L.Text := OSuccess.Text;
    for I := 0 to L.Count - 1 do
      if Trim(L[I]) <> '' then
      begin
        SetLength(Doc.ObjectiveSuccess, N + 1);
        Doc.ObjectiveSuccess[N].Id := Format('OK-%d', [N + 1]);
        Doc.ObjectiveSuccess[N].Text := Trim(L[I]);
        { mantem estado e evidencia de criterio que ja existia com o mesmo texto }
        Doc.ObjectiveSuccess[N].State := csPending;
        Doc.ObjectiveSuccess[N].Evidence := '';
        if (N <= High(Old)) and (Old[N].Text = Doc.ObjectiveSuccess[N].Text) then
          Doc.ObjectiveSuccess[N] := Old[N];
        Inc(N);
      end;
    finally L.Free; end;
    Doc.StartDate := D;
    if OCalendar.ItemIndex >= 0 then Doc.ProjectCalendarName := Doc.Calendars[OCalendar.ItemIndex].Name;
    Doc.Revision := Trim(ORevision.Text);
    Doc.Author := Trim(OAuthor.Text);
    if not PJSetFabricationGate(Doc,GateBox.Checked,Err) then SetStatus(Err,3);
  finally
    Doc.EndChange;
  end;
  RefreshAll;
  if AgentWindow <> nil then AgentWindow.Renew;
  RefreshFeasibility;
  if Doc.FeasibilityLock <> '' then SetStatus(Format(PJT('Objetivo atualizado. %s'), [Doc.FeasibilityLock]), 2)
  else SetStatus(PJT('Objetivo atualizado.'), 1);
end;

{ ---------------- etapa 2: tarefas ---------------- }

function TMultiProjectForm.InsertAt: Integer;
var I: Integer;
begin
  { como no Project: a nova tarefa entra abaixo da selecionada (ou no fim) }
  I := CurrentTaskIndex;
  if I < 0 then Result := Doc.Count else Result := Doc.SubtreeEnd(I) + 1;
end;

procedure TMultiProjectForm.InsertClick(Sender: TObject);
var K: TPJTaskKind; T: TPJTask; At, Sel: Integer;
begin
  if InReview then Exit;
  K := tkPart;
  if KindCombo.ItemIndex >= 0 then K := TPJTaskKind(PtrInt(KindCombo.Items.Objects[KindCombo.ItemIndex]));
  At := InsertAt;
  Sel := CurrentTaskIndex;
  T := Doc.InsertTask(At, K, Format(PJT('Nova %s'), [LowerCase(KindCaption(K))]), PJT('Descreva a tarefa'));
  if (Sel >= 0) and (At < Doc.Count) then T.Level := Doc[Sel].Level;
  if K = tkPart then T.Process := prPrint3D;
  AfterCommand(T.Id);
  SetStatus(Format(PJT('%s inserida. Edite o nome na tabela ou em Detalhes.'), [T.Id]), 1);
end;

procedure TMultiProjectForm.InsertSummaryClick(Sender: TObject);
var T: TPJTask; Sel: Integer;
begin
  if InReview then Exit;
  Sel := CurrentTaskIndex;
  T := Doc.InsertTask(InsertAt, tkSummary, PJT('Novo subsistema'), PJT('Agrupa tarefas'));
  if Sel >= 0 then T.Level := Doc[Sel].Level;
  AfterCommand(T.Id);
end;

procedure TMultiProjectForm.InsertMilestoneClick(Sender: TObject);
var T: TPJTask; Sel: Integer;
begin
  if InReview then Exit;
  Sel := CurrentTaskIndex;
  T := Doc.InsertTask(InsertAt, tkMilestone, PJT('Novo marco'), PJT('Ponto de controle'));
  if Sel >= 0 then T.Level := Doc[Sel].Level;
  AfterCommand(T.Id);
end;

procedure TMultiProjectForm.IndentClick(Sender: TObject);
begin
  if InReview then Exit;
  if FSelectedId = '' then Exit;
  if Doc.Indent(FSelectedId) then AfterCommand
  else if Doc.LastError <> '' then SetStatus(Doc.LastError, 3)
  else SetStatus(PJT('Recuar: a tarefa precisa de uma irmã acima no mesmo nível.'), 2);
end;

procedure TMultiProjectForm.OutdentClick(Sender: TObject);
begin
  if InReview then Exit;
  if FSelectedId = '' then Exit;
  if Doc.Outdent(FSelectedId) then AfterCommand
  else if Doc.LastError <> '' then SetStatus(Doc.LastError, 3)
  else SetStatus(PJT('A tarefa já está no primeiro nível.'), 2);
end;

procedure TMultiProjectForm.UpClick(Sender: TObject);
begin
  if InReview then Exit;
  if (FSelectedId <> '') and Doc.MoveUp(FSelectedId) then AfterCommand;
end;

procedure TMultiProjectForm.DownClick(Sender: TObject);
begin
  if InReview then Exit;
  if (FSelectedId <> '') and Doc.MoveDown(FSelectedId) then AfterCommand;
end;

procedure TMultiProjectForm.DeleteClick(Sender: TObject);
var Id, NextId: string; I: Integer;
begin
  if InReview then Exit;
  if FSelectedId = '' then Exit;
  Id := FSelectedId;
  I := Doc.IndexOfId(Id);
  NextId := '';
  if (I >= 0) and (Doc.SubtreeEnd(I) + 1 < Doc.Count) then NextId := Doc[Doc.SubtreeEnd(I) + 1].Id
  else if I > 0 then NextId := Doc[I - 1].Id;
  if Doc.DeleteTask(Id) then
  begin
    FSelectedId := NextId;
    AfterCommand;
    SetStatus(Format(PJT('%s excluída (Ctrl+Z desfaz).'), [Id]), 1);
  end;
end;

procedure TMultiProjectForm.UndoClick(Sender: TObject);
var D: string;
begin
  D := Doc.UndoDescription;
  if Doc.Undo then
  begin
    AfterCommand;
    SetStatus(Format(PJT('Desfeito: %s'), [PJTMsg(D)]), 1);
  end;
end;

procedure TMultiProjectForm.RedoClick(Sender: TObject);
var D: string;
begin
  D := Doc.RedoDescription;
  if Doc.Redo then
  begin
    AfterCommand;
    SetStatus(Format(PJT('Refeito: %s'), [PJTMsg(D)]), 1);
  end;
end;

procedure TMultiProjectForm.TaskPageClick(Sender: TObject);
begin
  if SelectedTask <> nil then ShowStep(PAGE_TASK)
  else SetStatus(PJT('Selecione uma tarefa.'), 2);
end;

{ ---------------- etapa 3: relacoes ---------------- }

procedure TMultiProjectForm.LoadRelationsPage;
var T: TPJTask; I: Integer; L: TPJLink; S: string; Item: TAIPredecessorItem;
begin
  T := SelectedTask;
  RelList.Items.Clear;
  RelTarget.Items.Clear;
  if T = nil then
  begin
    RelTaskLabel.Caption := PJT('Selecione uma tarefa');
    RelPredEdit.Text := '';
    Exit;
  end;
  RelTaskLabel.Caption := T.Id + '  ' + T.Name;
  RelPredEdit.Text := Doc.PredecessorsText(T.Id);
  for I := 0 to Doc.Count - 1 do
    if Doc[I].Id <> T.Id then RelTarget.Items.Add(Doc[I].Id + '  ' + Doc[I].Name);
  if RelTarget.Items.Count > 0 then RelTarget.ItemIndex := 0;
  for I := 0 to Doc.LinkCount - 1 do
  begin
    L := Doc.Links[I];
    if not SameText(L.FromId, T.Id) and not SameText(L.ToId, T.Id) then Continue;
    Item.Id := ''; Item.LinkType := L.LinkType; Item.Lag := L.Lag;
    S := AIFormatPredecessor(Item, Doc.MinutesPerDay, Doc.MinutesPerWeek);
    if S = '' then S := 'TI';
    if L.Artifact then S := S + '  ' + PJT('[arquivo]');
    RelList.Items.AddObject(Format('%s -> %s   %s', [L.FromId, L.ToId, S]), TObject(PtrInt(I)));
  end;
end;

procedure TMultiProjectForm.RelPredApply(Sender: TObject);
var T: TPJTask; Err: string;
begin
  if InReview then Exit;
  T := SelectedTask;
  if T = nil then Exit;
  if Doc.SetPredecessorsText(T.Id, RelPredEdit.Text, Err) then
  begin
    AfterCommand(T.Id);
    SetStatus(Format(PJT('%s: predecessoras atualizadas.'), [T.Id]), 1);
  end
  else
    SetStatus(Err, 3);
end;

procedure TMultiProjectForm.RelAddClick(Sender: TObject);
var T: TPJTask; Target, Err: string; L: TAITaskLag;
begin
  if InReview then Exit;
  T := SelectedTask;
  if (T = nil) or (RelTarget.ItemIndex < 0) then Exit;
  Target := Copy(RelTarget.Items[RelTarget.ItemIndex], 1, Pos(' ', RelTarget.Items[RelTarget.ItemIndex]) - 1);
  if not AITryParseLag(RelLagEdit.Text, Doc.MinutesPerDay, Doc.MinutesPerWeek, L, Err) then
  begin
    SetStatus(Err, 3);
    Exit;
  end;
  if Doc.AddLink(T.Id, Target, TAITaskLinkType(Max(0, RelType.ItemIndex)), L, RelArtifact.Checked, Err) then
  begin
    AfterCommand(T.Id);
    SetStatus(Format(PJT('Vínculo %s -> %s criado.'), [T.Id, Target]), 1);
  end
  else
    SetStatus(Err, 3);
end;

procedure TMultiProjectForm.RelRemoveClick(Sender: TObject);
var I: Integer; L: TPJLink;
begin
  if InReview then Exit;
  if RelList.ItemIndex < 0 then Exit;
  I := PtrInt(RelList.Items.Objects[RelList.ItemIndex]);
  if (I < 0) or (I >= Doc.LinkCount) then Exit;
  L := Doc.Links[I];
  if Doc.RemoveLink(L.FromId, L.ToId) then AfterCommand;
end;

procedure TMultiProjectForm.LinkNextClick(Sender: TObject);
var I, J: Integer; Err: string;
begin
  if InReview then Exit;
  { Ctrl+F2 com selecao unica: vincula a selecionada a proxima tarefa (nao resumo) }
  I := CurrentTaskIndex;
  if I < 0 then Exit;
  J := I + 1;
  while (J < Doc.Count) and Doc.HasChildren(J) do Inc(J);
  if J >= Doc.Count then
  begin
    SetStatus(PJT('Não há tarefa abaixo para vincular.'), 2);
    Exit;
  end;
  if Doc.LinkChain([Doc[I].Id, Doc[J].Id], Err) then
  begin
    AfterCommand(Doc[J].Id);
    SetStatus(Format(PJT('Vínculo %s -> %s (TI) criado.'), [Doc[I].Id, Doc[J].Id]), 1);
  end
  else
    SetStatus(Err, 3);
end;

{ ---------------- etapa 4: calendarios ---------------- }

function TMultiProjectForm.SelectedResource: TPJResource;
var I: Integer;
begin
  Result := nil;
  if (ResList = nil) or (ResList.ItemIndex < 0) then Exit;
  I := PtrInt(ResList.Items.Objects[ResList.ItemIndex]);
  if (I >= 0) and (I < Doc.ResourceCount) then Result := Doc.Resources[I];
end;

procedure TMultiProjectForm.LoadResourcesPage;
var I, K: Integer; Res: TPJResource; S, KeepId: string;
begin
  { planilha de recursos }
  if SelectedResource <> nil then KeepId := SelectedResource.Id else KeepId := '';
  ResList.Items.BeginUpdate;
  try
    ResList.Items.Clear;
    for I := 0 to Doc.ResourceCount - 1 do
    begin
      Res := Doc.Resources[I];
      S := Res.Name + '  -  ' + ResourceCaption(Res);
      if Sched.Valid and Sched.ResourceOverallocated(Res.Id) then S := '(!) ' + S;
      ResList.Items.AddObject(S, TObject(PtrInt(I)));
    end;
  finally
    ResList.Items.EndUpdate;
  end;
  K := -1;
  for I := 0 to ResList.Items.Count - 1 do
    if (KeepId <> '') and SameText(Doc.Resources[PtrInt(ResList.Items.Objects[I])].Id, KeepId) then K := I;
  if (K < 0) and (ResList.Items.Count > 0) then K := 0;
  ResList.ItemIndex := K;
  RCalendar.Items.Clear;
  RCalendar.Items.Add(PJT('(calendário do projeto)'));
  for I := 0 to Doc.CalendarCount - 1 do RCalendar.Items.Add(CalendarCaption(Doc.Calendars[I].Name));
  ResSelect(nil);
  { calendarios }
  K := CalList.ItemIndex;
  CalList.Items.Clear;
  for I := 0 to Doc.CalendarCount - 1 do
    CalList.Items.Add(CalendarCaption(Doc.Calendars[I].Name) + IfThen(SameText(Doc.Calendars[I].Name, Doc.ProjectCalendarName), '  ' + PJT('(projeto)'), ''));
  if (K < 0) or (K >= CalList.Items.Count) then K := Max(0, Doc.IndexOfCalendar(Doc.ProjectCalendarName));
  if CalList.Items.Count > 0 then CalList.ItemIndex := K;
  CalSelect(nil);
end;

procedure TMultiProjectForm.CalSelect(Sender: TObject);
var C: TAIWorkCalendar; I: Integer; E: TAICalendarException;
begin
  CalExcList.Items.Clear;
  if (CalList.ItemIndex < 0) or (CalList.ItemIndex >= Doc.CalendarCount) then Exit;
  C := Doc.Calendars[CalList.ItemIndex];
  for I := 0 to C.ExceptionCount - 1 do
  begin
    E := C.ExceptionAt(I);
    CalExcList.Items.Add(FormatDateTime('dd"/"mm"/"yyyy ddd', E.Day) + '  ' + E.Name +
      IfThen(Length(E.Intervals) > 0, '  ' + PJT('(expediente especial)'), ''));
  end;
end;

procedure TMultiProjectForm.CalAddExceptionClick(Sender: TObject);
var D: TDateTime; C: TAIWorkCalendar;
begin
  if (CalList.ItemIndex < 0) or not TryParseBRDateTime(CalDateEdit.Text, D) or (D = 0) then
  begin
    SetStatus(PJT('Data inválida: use dd/mm/aaaa'), 3);
    Exit;
  end;
  C := Doc.Calendars[CalList.ItemIndex];
  Doc.BeginChange('Adicionar folga');
  try
    C.AddHoliday(D, Trim(CalNameEdit.Text));
  finally
    Doc.EndChange;
  end;
  RefreshAll;
  LoadResourcesPage;
  SetStatus(Format(PJT('Folga adicionada em %s.'), [C.Name]), 1);
end;

procedure TMultiProjectForm.CalRemoveExceptionClick(Sender: TObject);
var C: TAIWorkCalendar; E: TAICalendarException;
begin
  if (CalList.ItemIndex < 0) or (CalExcList.ItemIndex < 0) then Exit;
  C := Doc.Calendars[CalList.ItemIndex];
  E := C.ExceptionAt(CalExcList.ItemIndex);
  Doc.BeginChange('Remover folga');
  try
    C.RemoveException(E.Day);
  finally
    Doc.EndChange;
  end;
  RefreshAll;
  LoadResourcesPage;
end;

procedure TMultiProjectForm.CalNewClick(Sender: TObject);
var N: string; K: Integer;
begin
  K := 1;
  repeat
    N := 'calendario' + IntToStr(K);
    Inc(K);
  until Doc.IndexOfCalendar(N) < 0;
  Doc.AddCalendar(N, Doc.ProjectCalendar);
  RefreshAll;
  LoadResourcesPage;
  CalList.ItemIndex := Doc.IndexOfCalendar(N);
  CalSelect(nil);
  SetStatus(Format(PJT('Calendário "%s" criado a partir do calendário do projeto.'), [N]), 1);
end;

procedure TMultiProjectForm.ResSelect(Sender: TObject);
var Res: TPJResource; Peak, Money: Double; W: Int64; A: Integer;
begin
  Res := SelectedResource;
  RName.Text := ''; RRole.Text := ''; REmail.Text := ''; RUnits.Text := ''; RGroup.Text := '';
  RRate.Text := ''; RPerUse.Text := ''; RUnitCost.Text := '';
  RType.ItemIndex := -1; RMachine.ItemIndex := -1; RCalendar.ItemIndex := 0;
  ResInfo.Caption := IfThen(Doc.ResourceCount = 0, PJT('Nenhum recurso. Crie pessoas e máquinas acima.'), '');
  if Res = nil then Exit;
  RName.Text := Res.Name;
  RType.ItemIndex := Ord(Res.RType);
  RRole.Text := Res.Role;
  REmail.Text := Res.Email;
  RMachine.ItemIndex := Ord(Res.MachineType);
  RMachine.Enabled := Res.RType = rtMachine;
  if Res.RType = rtMaterial then RUnits.Text := Res.MaterialUnit
  else RUnits.Text := IntToStr(Round(Res.MaxUnits * 100));
  RCalendar.ItemIndex := Max(0, Doc.IndexOfCalendar(Res.CalendarName) + 1);
  if Res.CalendarName = '' then RCalendar.ItemIndex := 0;
  RGroup.Text := Res.Group;
  RRate.Text := AIFormatMoney(Res.Rate, '');
  RPerUse.Text := AIFormatMoney(Res.PerUse, '');
  RUnitCost.Text := AIFormatMoney(Res.UnitCost, '');
  RRate.Enabled := PJIsWorkResource(Res);
  RPerUse.Enabled := Res.RType <> rtCost;
  RUnitCost.Enabled := Res.RType = rtMaterial;
  Money := 0;
  for A in Doc.AssignmentsOfResource(Res.Id) do
    Money := Money + AICostTotal(Doc.AssignmentCost(Doc.Assignments[A]));
  if Sched.Valid then
  begin
    W := Sched.ResourceWork(Res.Id);
    Peak := Sched.ResourcePeak(Res.Id);
    ResInfo.Caption := Format(PJT('%s  •  %d tarefa(s)  •  trabalho %s  •  pico %d%%  •  %s'),
      [Res.Id, Length(Doc.AssignmentsOfResource(Res.Id)), Doc.FormatDur(AIMakeDuration(W, aduHour)), Round(Peak * 100),
       AIFormatMoney(Money)]);
    if Sched.ResourceOverallocated(Res.Id) then
    begin
      ResInfo.Caption := ResInfo.Caption + LineEnding + PJT('Superalocado: veja a vista Equipe ou nivele na etapa 5.');
      ResInfo.Font.Color := clSuiteDanger;
    end
    else
      ResInfo.Font.Color := clSuiteText;
  end;
  ReflowPage(3);
end;

procedure TMultiProjectForm.ResApply(Sender: TObject);
var Res, Other: TPJResource; U: Integer; Id: string; Rate, PerUse, UnitCost: Double;

  function Money(E: TEdit; const What: string; out V: Double): Boolean;
  begin
    V := 0;
    Result := (Trim(E.Text) = '') or (AITryParseMoney(E.Text, V) and (V >= 0));
    if not Result then SetStatus(Format(PJT('%s: um valor em R$, por exemplo 90 ou 1.250,00.'), [What]), 3);
  end;

begin
  Res := SelectedResource;
  if Res = nil then Exit;
  if Trim(RName.Text) = '' then begin SetStatus(PJT('O recurso precisa de um nome.'), 3); Exit; end;
  Other := Doc.FindResource(Trim(RName.Text));
  if (Other <> nil) and (Other <> Res) then
  begin
    SetStatus(Format(PJT('Já existe um recurso chamado "%s".'), [Trim(RName.Text)]), 3);
    Exit;
  end;
  U := 0;
  if (RType.ItemIndex <> Ord(rtMaterial)) and (RType.ItemIndex <> Ord(rtCost)) then
    if not TryStrToInt(Trim(StringReplace(RUnits.Text, '%', '', [])), U) or (U < 0) or (U > 10000) then
    begin
      SetStatus(PJT('Unidades máximas: um número em %, por exemplo 100 ou 200.'), 3);
      Exit;
    end;
  if not Money(RRate, PJT('Taxa por hora'), Rate) or not Money(RPerUse, PJT('Custo por uso'), PerUse) or
     not Money(RUnitCost, PJT('Custo unitário'), UnitCost) then Exit;
  Id := Res.Id;
  Doc.BeginChange('Editar recurso');
  try
    Res.Name := Trim(RName.Text);
    Res.RType := TPJResourceType(Max(0, RType.ItemIndex));
    Res.Role := Trim(RRole.Text);
    Res.Email := Trim(REmail.Text);
    if Res.RType = rtMachine then Res.MachineType := TPJMachineType(Max(0, RMachine.ItemIndex))
    else Res.MachineType := pmNone;
    if Res.RType = rtMaterial then
    begin
      Res.MaterialUnit := Trim(RUnits.Text);
      Res.MaxUnits := 0;
    end
    else if Res.RType = rtCost then Res.MaxUnits := 0
    else Res.MaxUnits := U / 100;
    if RCalendar.ItemIndex <= 0 then Res.CalendarName := ''
    else Res.CalendarName := Doc.Calendars[RCalendar.ItemIndex - 1].Name;
    Res.Group := Trim(RGroup.Text);
    if PJIsWorkResource(Res) then Res.Rate := Rate else Res.Rate := 0;
    if Res.RType <> rtCost then Res.PerUse := PerUse else Res.PerUse := 0;
    if Res.RType = rtMaterial then Res.UnitCost := UnitCost else Res.UnitCost := 0;
  finally
    Doc.EndChange;
  end;
  RefreshAll;
  SetStatus(Format(PJT('%s atualizado.'), [Res.Name]), 1);
end;

procedure TMultiProjectForm.ResNew(AType: TPJResourceType; const ABase: string);
var N: string; K, I: Integer; Res: TPJResource;
begin
  K := 1;
  N := ABase;
  while Doc.IndexOfResource(N) >= 0 do
  begin
    Inc(K);
    N := ABase + ' ' + IntToStr(K);
  end;
  Res := Doc.AddResource(N, AType);
  if AType = rtMachine then Res.Group := PJT('Oficina')
  else if AType = rtPerson then Res.Group := PJT('Equipe');
  if AType = rtMaterial then Res.MaterialUnit := 'kg';
  RefreshAll;
  LoadResourcesPage;
  for I := 0 to ResList.Items.Count - 1 do
    if Doc.Resources[PtrInt(ResList.Items.Objects[I])] = Res then ResList.ItemIndex := I;
  ResSelect(nil);
  if RName.CanFocus then RName.SetFocus;
  SetStatus(Format(PJT('%s criado: ajuste o nome e clique Aplicar.'), [Res.Id]), 1);
end;

procedure TMultiProjectForm.ResNewPerson(Sender: TObject);
begin
  ResNew(rtPerson, PJT('Nova pessoa'));
end;

procedure TMultiProjectForm.ResNewMachine(Sender: TObject);
begin
  ResNew(rtMachine, PJT('Nova máquina'));
end;

procedure TMultiProjectForm.ResNewMaterial(Sender: TObject);
begin
  ResNew(rtMaterial, PJT('Novo material'));
end;

procedure TMultiProjectForm.ResDelete(Sender: TObject);
var Res: TPJResource; N, Id: string;
begin
  if InReview then Exit;
  Res := SelectedResource;
  if Res = nil then Exit;
  N := Res.Name;
  Id := Res.Id;
  if Doc.DeleteResource(Id) then
  begin
    RefreshAll;
    SetStatus(Format(PJT('%s excluído, com as atribuições (Ctrl+Z desfaz).'), [N]), 1);
  end;
end;

procedure TMultiProjectForm.ResImport(Sender: TObject);
var NAdd, NUpd: Integer; Err: string;
begin
  if ImportMachines(Doc, '', NAdd, NUpd, Err) then
  begin
    RefreshAll;
    SetStatus(Format(PJT('Máquinas do MultiCNC: %d nova(s), %d atualizada(s).'), [NAdd, NUpd]), 1);
  end
  else
    SetStatus(Err, 3);
end;

procedure TMultiProjectForm.LevelClick(Sender: TObject);
var R: TPJLevelResult;
begin
  if InReview then Exit;
  R := LevelProject(Doc, LevelSlackBox.Checked);
  try
    AfterCommand;
    if R.Error <> '' then SetStatus(LevelSummary(R), 3)
    else if R.Unresolved.Count > 0 then SetStatus(LevelSummary(R), 2)
    else SetStatus(LevelSummary(R), 1);
  finally
    R.Unresolved.Free;
  end;
end;

procedure TMultiProjectForm.ClearLevelClick(Sender: TObject);
begin
  if InReview then Exit;
  if ClearLeveling(Doc) then
  begin
    AfterCommand;
    SetStatus(PJT('Nivelamento limpo: as datas voltaram ao cronograma original.'), 1);
  end
  else
    SetStatus(PJT('O projeto não está nivelado.'), 2);
end;

{ ---------------- vista Equipe ---------------- }

procedure TMultiProjectForm.TeamSelect(Sender: TObject; ABar: Integer);
begin
  if FUpdating or (ABar < 0) then Exit;
  SelectTask(Team.Bar(ABar).Id);
end;

procedure TMultiProjectForm.TeamDblClick(Sender: TObject; ABar: Integer);
begin
  if ABar < 0 then Exit;
  SelectTask(Team.Bar(ABar).Id);
  ShowStep(PAGE_TASK);
end;

procedure TMultiProjectForm.TeamReassign(Sender: TObject; ABar, ANewRow: Integer; var Accept: Boolean;
  var Reason: string);
var
  TaskId, NewId, OldId, Err: string;
  T: TPJTask;
  Res: TPJResource;
  A: Integer;
  U: Double;
  Need: TPJMachineTypes;
begin
  if InReview then begin Accept := False; Reason := PJT('Há uma revisão aberta: mudança de tarefa entra por ela.'); Exit; end;
  Accept := False;
  TaskId := Team.Bar(ABar).Id;
  T := Doc.FindTask(TaskId);
  if T = nil then Exit;
  A := Team.Bar(ABar).Tag;
  NewId := Team.Row(ANewRow).Id;
  OldId := '';
  U := 1;
  if (A >= 0) and (A < Doc.AssignmentCount) then
  begin
    OldId := Doc.Assignments[A].ResourceId;
    U := Doc.Assignments[A].Units;
  end;
  if NewId = PJ_TEAM_UNASSIGNED then
  begin
    if OldId = '' then Exit;
    Accept := True;
    Doc.Unassign(TaskId, OldId);
    SetStatus(Format(PJT('%s: %s removido da tarefa.'), [TaskId, Doc.FindResource(OldId).Name]), 1);
    FSelectedId := TaskId;
    QueueRefresh;
    Exit;
  end;
  Res := Doc.FindResource(NewId);
  if Res = nil then Exit;
  if Doc.IndexOfAssignment(TaskId, Res.Id) >= 0 then
  begin
    Reason := Format(PJT('%s já está com %s'), [TaskId, Res.Name]);
    SetStatus(Reason, 3);
    Exit;
  end;
  Need := MachineTypesFor(T.Kind);
  if Res.RType = rtMachine then
  begin
    if Need = [] then Reason := Format(PJT('%s (%s) não usa máquina'), [TaskId, KindCaption(T.Kind)])
    else if not (Res.MachineType in Need) then
      Reason := Format(PJT('%s (%s) precisa de %s; %s e %s'), [TaskId, KindCaption(T.Kind),
        MachineTypesCaption(Need), Res.Name, MachineTypeCaption(Res.MachineType)]);
    if Reason <> '' then
    begin
      SetStatus(Reason, 3);
      Exit;
    end;
  end;
  Doc.BeginChange('Reatribuir recurso');
  try
    if OldId <> '' then Doc.Unassign(TaskId, OldId);
    Accept := Doc.Assign(TaskId, Res.Id, U, Err);
  finally
    Doc.EndChange;
  end;
  if not Accept then
  begin
    Doc.Undo;
    Reason := Err;
    SetStatus(Err, 3);
    Exit;
  end;
  if OldId <> '' then
    SetStatus(Format('%s: %s -> %s.', [TaskId, Doc.FindResource(OldId).Name, Res.Name]), 1)
  else
    SetStatus(Format(PJT('%s atribuída a %s.'), [TaskId, Res.Name]), 1);
  FSelectedId := TaskId;
  QueueRefresh;
end;

{ ---------------- etapa 5: cronograma ---------------- }

procedure TMultiProjectForm.LoadSchedulePage;
var L: TPJIssues; I: Integer; S: string;
begin
  if Sched.Valid then
    SchedInfo.Caption := Format(PJT('Início %s') + LineEnding + PJT('Término previsto %s') + LineEnding + PJT('Tarefas críticas: %d') + LineEnding + PJT('Custo previsto %s'),
      [FormatBRDateTime(Sched.ProjectStart), FormatBRDateTime(Sched.ProjectFinish), Sched.CriticalCount,
       AIFormatMoney(AICostTotal(Doc.ProjectCost))])
  else
    SchedInfo.Caption := Format(PJT('Cronograma não calculado: %s'), [PJTMsg(Sched.Error)]);
  CritSlackEdit.Text := Doc.FormatDur(AIMakeDuration(Doc.CriticalSlack, aduHour));
  IssueList.Items.BeginUpdate;
  try
    IssueList.Items.Clear;
    L := Doc.Validate;
    for I := 0 to High(L) do
    begin
      if L[I].Severity = svError then S := PJT('ERRO') + '  ' else S := PJT('Aviso') + '  ';
      IssueList.Items.AddObject(S + PJTMsg(L[I].Message), TObject(PtrInt(Doc.IndexOfId(L[I].TaskId))));
    end;
    for I := 0 to High(Sched.Issues) do
      IssueList.Items.AddObject(Format(PJT('Cronograma  %s'), [PJTMsg(Sched.Issues[I].Message)]),
        TObject(PtrInt(Doc.IndexOfId(Sched.Issues[I].TaskId))));
    if IssueList.Items.Count = 0 then IssueList.Items.AddObject(PJT('Nenhum aviso.'), TObject(PtrInt(-1)));
  finally
    IssueList.Items.EndUpdate;
  end;
end;

procedure TMultiProjectForm.RecalcClick(Sender: TObject);
begin
  RefreshAll;
  if Sched.Valid then SetStatus(Format(PJT('Cronograma recalculado: término %s'), [FormatBRDateTime(Sched.ProjectFinish)]), 1)
  else SetStatus(Format(PJT('Cronograma não calculado: %s'), [PJTMsg(Sched.Error)]), 3);
end;

procedure TMultiProjectForm.CritSlackApply(Sender: TObject);
var D: TAIDuration; Err: string;
begin
  if not Doc.ParseDur(CritSlackEdit.Text, D, Err) then
  begin
    SetStatus(Err, 3);
    Exit;
  end;
  Doc.BeginChange('Limiar de crítica');
  Doc.CriticalSlack := D.Minutes;
  Doc.EndChange;
  RefreshAll;
end;

procedure TMultiProjectForm.IssueClick(Sender: TObject);
var I: Integer;
begin
  if IssueList.ItemIndex < 0 then Exit;
  I := PtrInt(IssueList.Items.Objects[IssueList.ItemIndex]);
  if (I >= 0) and (I < Doc.Count) then SelectTask(Doc[I].Id);
end;

{ ---------------- etapa 6: acompanhar ---------------- }

procedure TMultiProjectForm.StatusDateApply(Sender: TObject);
var D: TDateTime;
begin
  if not TryParseBRDateTime(StatusDateEdit.Text, D) then
  begin
    SetStatus(PJT('Data inválida: use dd/mm/aaaa'), 3);
    Exit;
  end;
  Doc.BeginChange('Data de status');
  Doc.StatusDate := D;
  Doc.EndChange;
  RefreshAll;
end;

procedure TMultiProjectForm.GenerateClick(Sender: TObject);
var N: Integer; Why: string;
begin
  if InReview then Exit;
  if (FDBProjectId <> '') and not EnsureArtifactWorkspace then Exit;
  CheckArtifacts(nil); N:=PJGenerateSuggestions(Doc,Why,ArtifactProjectFile); RefreshAll;
  if N<0 then SetStatus(Why,3)
  else if Why<>'' then SetStatus(Format(PJT('%d sugestões. %s'),[N,Why]),2)
  else SetStatus(Format(PJT('%d novas sugestões. Confira e aceite ou recuse na lateral.'),[N]),1);
end;

procedure TMultiProjectForm.ConfigureAIClick(Sender: TObject);
begin
  if not PJConfigureAI(Self) then Exit;
  SetStatus(PJT('Configuração da IA gravada'), 1);
  if Sender is TPJAskPanel then TPJAskPanel(Sender).Note('Configuração da IA gravada');
end;

const
  KEPT_PROJECT = 'Nada mudou no projeto.';

procedure TMultiProjectForm.GenerateAIClick(Sender: TObject);
begin
  if Trim(Doc.ObjectiveShort) = '' then begin SetStatus(PJT('Defina e aplique primeiro o objetivo do projeto'),2); Exit; end;
  if Doc.DecisionLock <> '' then begin SetStatus(Doc.DecisionLock,2); Exit; end;
  { no assistido a lista vem primeiro, e as fichas depois }
  if Doc.Mode = pmAssisted then begin ShowChat; SheetPanel.AskList; Exit; end;
  PlanAsk(nil);
end;

procedure TMultiProjectForm.PlanAsk(Sender: TObject);
var Spec: TPJAskSpec;
begin
  AskPanel.OnRetry := @PlanAsk;
  if Asker.Busy or not Asker.Configured(Spec, AskPanel, KEPT_PROJECT) then Exit;
  if Sender = nil then
    if not Consent(PJT('Gerar tarefas com IA'), Format(PJT('Enviar objetivo, critérios, nomes/descrições de tarefas, nomes dos documentos cadastrados e recursos (sem contatos) ao provedor %s / %s? Nenhum arquivo ou credencial do projeto será enviado no prompt.'), [PJProviderText(Spec.Provider), PJModelText(Spec)])) then Exit;
  Spec.MaxTokens := 8000;
  Spec.System := 'Você planeja projetos de engenharia. Gere somente o contrato JSON solicitado. Não execute ações.';
  Spec.Prompt := PJAIPlanPrompt(Doc);
  Spec.Context := ProjectToJSONText(Doc);
  Spec.Check := @PJCheckPlan;
  Asker.OnCancelled := nil;
  Asker.Start(Spec, AskPanel, 'Montando as tarefas', KEPT_PROJECT, @PlanEnd);
end;

procedure TMultiProjectForm.PlanEnd(AOk: Boolean; const AAnswer, AModel: string; ATries: Integer);
begin
  if not AOk then Exit;
  FAskAnswer := AAnswer; FAskModel := AModel; FAskTries := ATries;
  { quem esta digitando nao perde o campo: as sugestoes esperam um clique }
  if Typing then
  begin
    AskPanel.OnReady := @PlanUse;
    AskPanel.Ready(PJT('As tarefas propostas pela IA chegaram.'), PJT('Ver as sugestões'));
  end
  else PlanUse(nil);
end;

procedure TMultiProjectForm.PlanUse(Sender: TObject);
var N: Integer; Reason: string;
begin
  if InReview then Exit;
  AskPanel.Clear;
  { confere de novo: o projeto pode ter mudado durante a espera }
  N := PJImportAIPlan(Doc, PJExtractJSON(FAskAnswer), FAskModel, Reason);
  FAskAnswer := '';
  if N < 0 then SetStatus(Format(PJT('Plano recusado: %s'), [Reason]), 3)
  else
  begin
    RefreshAll;
    SetStatus(Format(PJT('%d tarefas propostas pela IA%s; revise e aceite ou recuse'),
      [N, IfThen(FAskTries > 1, ' ' + Format(PJT('(corrigido na %da tentativa)'), [FAskTries]), '')]), 1);
  end;
end;

procedure TMultiProjectForm.AssistantAIClick(Sender: TObject);
begin
  if Doc.Count = 0 then begin SetStatus(PJT('O projeto ainda não tem tarefas: use "Gerar com IA" ou crie as tarefas'), 2); Exit; end;
  CheckArtifacts(nil);
  Sched.Compute;
  if Consent(PJT('O que faço agora?'), PJLocalAdviceText(Doc, Sched) + LineEnding + LineEnding + PJT('Pedir também a orientação da IA (próximos passos, travas, riscos, prazos e replanejamento)? Vão nomes, estados, datas e conferências das tarefas; nenhum arquivo ou contato.')) then AdviceAsk(nil);
end;

procedure TMultiProjectForm.AdviceAsk(Sender: TObject);
var Spec: TPJAskSpec;
begin
  AskPanel.OnRetry := @AdviceAsk;
  if Asker.Busy or not Asker.Configured(Spec, AskPanel, KEPT_PROJECT) then Exit;
  Spec.MaxTokens := 6000;
  Spec.System := 'Você acompanha projetos de engenharia. Gere somente o contrato JSON solicitado. Não execute ações.';
  Spec.Prompt := PJAIAdvicePrompt(Doc, Sched, Now);
  Spec.Context := ProjectToJSONText(Doc);
  Spec.Check := @PJCheckAdvice;
  Asker.OnCancelled := nil;
  Asker.Start(Spec, AskPanel, 'Lendo o andamento das tarefas', KEPT_PROJECT, @AdviceEnd);
end;

procedure TMultiProjectForm.AdviceEnd(AOk: Boolean; const AAnswer, AModel: string; ATries: Integer);
begin
  if not AOk then Exit;
  FAskAnswer := AAnswer; FAskModel := AModel;
  { a janela com a orientacao so abre quando a pessoa pedir }
  AskPanel.OnReady := @AdviceUse;
  AskPanel.Ready(PJT('A orientação da IA chegou.'), PJT('Ver a orientação'));
end;

procedure TMultiProjectForm.AdviceUse(Sender: TObject);
var A: TPJAdvice; Reason, Why: string; N: Integer; ApplyUpd, ImportPlan: Boolean;
begin
  if InReview then Exit;
  AskPanel.Clear;
  Sched.Compute;
  if not PJParseAdvice(Doc, FAskAnswer, A, Reason) then
  begin
    { por exemplo, uma tarefa citada foi excluida enquanto a IA respondia }
    SetStatus(Format(PJT('A IA não respondeu de forma válida: %s'), [Reason]), 3);
    Exit;
  end;
  if not PJShowAdvice(Self, PJT('O que faço agora?'), PJLocalAdviceText(Doc, Sched) + LineEnding + LineEnding +
    Format(PJT('--- IA (%s) ---'), [FAskModel]) + LineEnding + PJAdviceText(Doc, A),
    Length(A.Updates) > 0, A.PlanJSON <> '', ApplyUpd, ImportPlan) then Exit;
  if ApplyUpd then
    if PJApplyDurationUpdates(Doc, A, N, Why) then SetStatus(Format(PJT('%d prazos atualizados pela IA (Ctrl+Z desfaz)'), [N]), 1)
    else SetStatus(Why, 3);
  if ImportPlan then
  begin
    N := PJImportAIPlan(Doc, A.PlanJSON, 'IA/assistente', Why);
    if N < 0 then SetStatus(Format(PJT('Replanejamento recusado: %s'), [Why]), 3)
    else SetStatus(Format(PJT('%d tarefas novas sugeridas pela IA; aceite ou recuse na lateral'), [N]), 1);
  end;
  RefreshAll;
end;

procedure TMultiProjectForm.RefreshSuggestions;
var I: Integer;
begin
  SuggestList.Items.BeginUpdate;
  try
    SuggestList.Items.Clear;
    for I:=0 to Doc.Count-1 do if Doc[I].State=tsSuggested then
      if Doc[I].Origin.By='ai' then SuggestList.Items.AddObject(Doc[I].Id+' ['+PJT('IA')+'] '+Doc[I].Name,TObject(PtrInt(I)))
      else SuggestList.Items.AddObject(Doc[I].Id+' ['+Doc[I].Origin.Rule+'] '+Doc[I].Name,TObject(PtrInt(I)));
  finally SuggestList.Items.EndUpdate; end;
  SuggestList.Enabled:=SuggestList.Items.Count>0;
  AcceptSuggestionButton.Enabled:=SuggestList.Enabled; RejectSuggestionButton.Enabled:=SuggestList.Enabled;
end;
procedure TMultiProjectForm.SuggestionOpen(Sender: TObject);
begin
  if SuggestList.ItemIndex<0 then Exit;
  SelectTask(Doc[PtrInt(SuggestList.Items.Objects[SuggestList.ItemIndex])].Id); ShowStep(PAGE_TASK);
end;
procedure TMultiProjectForm.DecideSuggestions(Accept: Boolean);
var IDs: TPJStrings; I: Integer; Why: string;
begin
  if InReview then Exit;
  IDs:=nil;
  for I:=0 to SuggestList.Items.Count-1 do if SuggestList.Selected[I] then
  begin
    SetLength(IDs,Length(IDs)+1); IDs[High(IDs)]:=Doc[PtrInt(SuggestList.Items.Objects[I])].Id;
  end;
  if PJDecideSuggestions(Doc,IDs,Accept,Why) then
  begin RefreshAll; SetStatus(PJT('Sugestões atualizadas. Ctrl+Z desfaz a decisão.'),1); end
  else SetStatus(Why,2);
end;
procedure TMultiProjectForm.AcceptSuggestions(Sender: TObject);
begin DecideSuggestions(True); end;
procedure TMultiProjectForm.RejectSuggestions(Sender: TObject);
begin DecideSuggestions(False); end;
procedure TMultiProjectForm.CreateFromTemplateFile(const AFileName: string; AMode: TPJProjectMode);
var Model: TPJProject;
begin
  Model:=TPJProject.Create;
  try
    LoadProjectFile(Model,AFileName); PJCreateFromTemplate(Doc,Model); Doc.Mode:=AMode;
    FileName:=''; FDBProjectId:=''; FDBRevision:=0; FDBArtifactProjectFile:='';
    FSelectedId:=''; RefreshAll; ShowStep(0);
    SetStatus(PJT('Novo projeto criado do modelo. Salve em sua pasta de trabalho.'),1);
  finally Model.Free; end;
end;
procedure TMultiProjectForm.TemplateClick(Sender: TObject);
var D: TOpenDialog; Root: string; AMode: TPJProjectMode;
begin
  if Doc.Modified and (MessageDlg('MultiProject',PJT('Descartar as alterações do projeto atual?'),mtConfirmation,[mbYes,mbNo],0)<>mrYes) then Exit;
  D:=TOpenDialog.Create(Self);
  try
    Root:=IncludeTrailingPathDelimiter(SuiteRootForExecutable(ParamStr(0)));
    D.InitialDir:=Root+'models'+DirectorySeparator+'multiproject';
    if not DirectoryExists(D.InitialDir) then D.InitialDir:=Root+'documentation'+DirectorySeparator+'models'+DirectorySeparator+'multiproject';
    D.Filter:=PJT('Modelos MultiProject|*.mproj;*.mpt');
    if D.Execute and PJAskProjectMode(Self,AMode) then
      try CreateFromTemplateFile(D.FileName,AMode); except on E: Exception do SetStatus(E.Message,3); end;
  finally D.Free; end;
end;
procedure TMultiProjectForm.LatheSheetClick(Sender: TObject);
var T: TPJTask; D: TSaveDialog; FN: string;
begin
  if InReview then Exit;
  T:=SelectedTask; if (T=nil) or (T.Kind<>tkLathe) then Exit;
  if not EnsureArtifactWorkspace then Exit;
  FN:=ExtractFilePath(ExpandFileName(ArtifactProjectFile))+PJDefaultArtifact(T.Kind,T.Id,T.Name);
  D:=TSaveDialog.Create(Self);
  try
    D.FileName:=FN; D.DefaultExt:='md'; D.Filter:=PJT('Folha de processo Markdown|*.md'); D.Options:=D.Options+[ofOverwritePrompt];
    if D.Execute then
    try
      PJSaveLatheSheet(Doc,T,D.FileName,True); PJLinkArtifact(Doc,T,ArtifactProjectFile,D.FileName);
      CheckArtifacts(nil); RefreshAll; SetStatus(Format(PJT('Folha de torno salva: %s'), [D.FileName]),1);
    except on E: Exception do SetStatus(E.Message,3); end;
  finally D.Free; end;
end;

procedure TMultiProjectForm.CheckArtifacts(Sender: TObject);
var W: string;
begin
  if FUpdating or FCheckingArtifacts or (ArtifactProjectFile = '') or (Doc = nil) then Exit;
  if (Sender = ArtifactTimer) and not Active then Exit;
  FCheckingArtifacts := True;
  try
    if PJRefreshArtifacts(Doc, ArtifactProjectFile, Sender <> ArtifactTimer, W) then
    begin
      UpdateHeader; UpdateFooter; QueueRefresh;
    end;
    if W <> '' then SetStatus(W, 2);
  finally FCheckingArtifacts := False; end;
end;

procedure TMultiProjectForm.LinkArtifactClick(Sender: TObject);
var D: TOpenDialog; T: TPJTask;
begin
  T := SelectedTask; if T = nil then Exit;
  if not EnsureArtifactWorkspace then Exit;
  D := TOpenDialog.Create(Self);
  try
    D.InitialDir := ExtractFilePath(ArtifactProjectFile); D.Options := D.Options + [ofFileMustExist];
    if D.Execute then
    begin
      PJLinkArtifact(Doc, T, ArtifactProjectFile, D.FileName); CheckArtifacts(nil); RefreshAll;
    end;
  finally D.Free; end;
end;

procedure TMultiProjectForm.LinkDocumentClick(Sender: TObject);
var D: TOpenDialog; T: TPJTask; Managed: string;
begin
  T := SelectedTask; if T = nil then Exit;
  if not EnsureArtifactWorkspace then Exit;
  D := TOpenDialog.Create(Self);
  try
    D.InitialDir := ExtractFilePath(ArtifactProjectFile);
    D.Options := D.Options + [ofFileMustExist];
    if D.Execute then
    try
      Managed := PJStoreTaskDocument(Doc, T, ArtifactProjectFile, D.FileName);
      PJAddTaskDocument(Doc, T, ArtifactProjectFile, Managed);
      SetStatus(Format(PJT('Documento organizado: %s'), [Managed]), 1); RefreshAll;
    except on E: Exception do SetStatus(E.Message, 3); end;
  finally D.Free; end;
end;

procedure TMultiProjectForm.OrganizeDocumentsClick(Sender: TObject);
var T: TPJTask; N, Pending: Integer;
begin
  T := SelectedTask; if T = nil then Exit;
  if not EnsureArtifactWorkspace then Exit;
  try
    N := PJOrganizeTaskDocuments(Doc, T, ArtifactProjectFile, Pending);
    SetStatus(Format(PJT('%d documentos organizados; %d indisponíveis'), [N, Pending]), 1);
    RefreshAll;
  except on E: Exception do SetStatus(E.Message, 3); end;
end;

{ quem aprova usa o mesmo programa, numa janela so dele (MA12) }
procedure TMultiProjectForm.PeopleClick(Sender: TObject);
begin
  PJShowPeople(Self);
end;

procedure TMultiProjectForm.DatabaseClick(Sender: TObject);
var S: string;
begin
  if not PJShowDatabase(Self) then Exit;
  if not PJPGEnabled then begin SetStatus(PJT('Banco desligado. Os projetos continuam em arquivos.'), 1); Exit; end;
  try
    PJBootstrapPostgres(S); SetStatus(PJT('Banco de dados ligado.'), 1);
  except
    { a mensagem do banco pode trazer endereco e usuario }
    on E: Exception do SetStatus(PJT('Configuração salva, mas não consegui entrar no banco. Use Testar a conexão para saber o motivo.'), 3);
  end;
end;

procedure TMultiProjectForm.LogClick(Sender: TObject);
begin
  if not FileExists(PJLogFilePath) or not OpenDocument(PJLogFilePath) then
    SetStatus(Format(PJT('Não consegui abrir o registro: %s'), [PJLogFilePath]), 2);
end;

procedure TMultiProjectForm.AppException(Sender: TObject; E: Exception);
var S: string;
begin
  S := 'sem tratamento';
  if Sender <> nil then S := S + ', em ' + Sender.ClassName;
  if (Sender is TComponent) and (TComponent(Sender).Name <> '') then S := S + ' ' + TComponent(Sender).Name;
  PJLogException(S, E);
  Application.ShowException(E);
end;

function TMultiProjectForm.DatabaseId: string;
begin
  Result := FDBProjectId;
end;

procedure TMultiProjectForm.ApproverClick(Sender: TObject);
begin
  PJShowApprover(Self);
end;

{ ---------------- o programa faz a tarefa (MA11) ---------------- }

function TMultiProjectForm.AgentTool(T: TPJTask; out ATool: TSuiteToolInfo): Boolean;
var R: TSuiteRegistry; N: Integer;
begin
  R := TSuiteRegistry.Create;
  try
    N := R.Find(PJKindInfo(T.Kind).Tool); Result := N >= 0;
    if Result then ATool := R.Tool(N);
  finally R.Free; end;
end;

function TMultiProjectForm.AgentProgram(T: TPJTask): string;
var Tool: TSuiteToolInfo;
begin
  Result := '';
  if AgentTool(T, Tool) then Result := ToolExecutable(Tool, SuiteRootForExecutable(ParamStr(0)), ExtractFilePath(ParamStr(0)));
  if not FileExists(Result) then Result := '';
end;

function TMultiProjectForm.AgentArtifact(T: TPJTask): string;
begin
  if not EnsureArtifactWorkspace then Exit('');
  Result := PJArtifactFile(T, ArtifactProjectFile);
  if Result = '' then Result := ExtractFilePath(ExpandFileName(ArtifactProjectFile)) + PJDefaultArtifact(T.Kind, T.Id, T.Name);
end;

function TMultiProjectForm.AgentLaunch(T: TPJTask; const AArtifact: string; out AErr: string): Boolean;
var Tool: TSuiteToolInfo; Root: string;
begin
  AErr := PJT('Ferramenta não cadastrada'); Result := False;
  if not AgentTool(T, Tool) then Exit;
  Root := ExtractFilePath(ExpandFileName(ArtifactProjectFile));
  if FileExists(AArtifact) then Result := TSuiteLauncher.LaunchArtifact(Tool, SuiteRootForExecutable(ParamStr(0)), Root, AArtifact, AErr, AArtifact + '.task.json')
  else Result := TSuiteLauncher.LaunchNew(Tool, SuiteRootForExecutable(ParamStr(0)), Root, AArtifact, AArtifact + '.task.json', AErr);
end;

procedure TMultiProjectForm.AgentOpenTool(Sender: TObject; const AId: string);
begin
  SelectTask(AId); OpenToolClick(Sender);
end;

{ so o andamento mudou: a conversa se refaz, o resto da tela nao }
procedure TMultiProjectForm.AgentProgress(Sender: TObject);
begin
  Chat.Rebuild; RefreshWizard;
  if AgentWindow <> nil then AgentWindow.Renew;
end;

{ o tempo anda no rodape: a pessoa ve que ha alguem trabalhando }
procedure TMultiProjectForm.AgentTick(Sender: TObject);
begin
  RefreshWizard;
end;

{ botao direito: escolhe a tarefa debaixo do ponteiro e diz o que da para fazer }
procedure TMultiProjectForm.TaskContext(Sender: TObject; MousePos: TPoint; var Handled: Boolean);
var T: TPJTask; K: Integer; Id, Why, App: string; P: TPoint;

  function Add(const ACaption: string; AClick: TNotifyEvent): TMenuItem;
  begin
    Result := TMenuItem.Create(TaskMenu); Result.Caption := ACaption; Result.OnClick := AClick; Result.Enabled := (AClick <> nil) or (ACaption = '-');
    TaskMenu.Items.Add(Result);
  end;

begin
  Handled := True; Id := '';
  { pelo teclado nao ha ponteiro: vale a selecionada }
  if (MousePos.X >= 0) and (MousePos.Y >= 0) then
  begin
    if Sender = Gantt then begin K := Gantt.RowAtY(MousePos.Y); if K >= 0 then Id := Gantt.Row(K).Id; end
    else if Sender = Network then begin K := Network.NodeAt(MousePos.X, MousePos.Y); if K >= 0 then Id := Network.Node(K).Id; end
    else if Sender = Board then begin K := Board.CardAt(MousePos.X, MousePos.Y); if K >= 0 then Id := Board.Card(K).Id; end
    else if Sender = Team then begin K := Team.BarAt(MousePos.X, MousePos.Y); if K >= 0 then Id := Team.Bar(K).Id; end;
    if Id = '' then Exit;
    SelectTask(Id);
  end
  else MousePos := Point(40, 40);
  T := SelectedTask;
  if T = nil then Exit;
  TaskMenu.Items.Clear; App := KindToolName(T.Kind);
  if T.Kind = tkPart then
  begin
    Why := Agents.Desk.CannotRedo(T);
    if (Why = '') and (Agents.OnProgram(T) = '') then Why := Format(PJT('O %s não está instalado junto do MultiProject.'), [App]);
    if (Why = '') and not SuiteProgramHasAgent(Agents.OnProgram(T)) then Why := Format(PJT('O %s instalado é antigo e não desenha com IA.'), [App]);
    if FileExists(PJArtifactFile(T, ArtifactProjectFile)) then Id := PJT('Gerar de novo com IA') else Id := PJT('Gerar com IA');
    if Why = '' then Add(Id, @RedoPartClick)
    else begin Add(Id, nil); Add(PJTMsg(Why), nil); end;
    if Agents.Desk.Find(T.Id) <> nil then Add(PJT('Ver o andamento'), @ProgressClick);
    if FileExists(PJScriptFile(T, ArtifactProjectFile)) then Add(PJT('Ver o script'), @ScriptClick);
    Add('-', nil);
  end;
  if App <> '' then Add(Format(PJT('Abrir no %s'), [App]), @OpenToolClick);
  Add(PJT('Página da tarefa'), @MenuTaskPageClick);
  P := TControl(Sender).ClientToScreen(MousePos);
  if TaskMenu.Tag = 0 then TaskMenu.PopUp(P.X, P.Y);      { 1 = teste, que so le os itens }
end;

procedure TMultiProjectForm.RedoPartClick(Sender: TObject);
var Id: string;
begin
  if SelectedTask = nil then Exit;
  Id := FSelectedId;
  if Agents.Redo(SelectedTask) or (Agents.Desk.Find(Id) <> nil) then ShowAgentProgress(Id);
end;

procedure TMultiProjectForm.ProgressClick(Sender: TObject);
begin
  if SelectedTask <> nil then ShowAgentProgress(SelectedTask.Id);
end;

{ no assistido o andamento e o cartao da conversa; no Tradicional, uma janela }
procedure TMultiProjectForm.ShowAgentProgress(const AId: string);
var K: Integer;
begin
  if (Doc.Mode = pmAssisted) and (Agents.Desk.Find(AId) <> nil) and (Agents.Desk.Find(AId).State <> jsAccepted) then
  begin
    ShowChat; Chat.Rebuild; K := Chat.View.IndexOfId('ag-' + AId);
    if K >= 0 then Chat.View.ScrollToItem(K) else Chat.View.ScrollToEnd;
    Exit;
  end;
  if AgentWindow = nil then AgentWindow := TPJAgentWindow.CreateFor(Self, Agents);
  AgentWindow.ShowTask(AId, AId + ' ' + Doc.FindTask(AId).Name);
end;

procedure TMultiProjectForm.ScriptClick(Sender: TObject);
begin
  if SelectedTask <> nil then Agents.ShowScriptFile(PJScriptFile(SelectedTask, ArtifactProjectFile));
end;

procedure TMultiProjectForm.MenuTaskPageClick(Sender: TObject);
begin
  if SelectedTask <> nil then ChatOpenTask(Sender, SelectedTask.Id);
end;

procedure TMultiProjectForm.OpenToolClick(Sender: TObject);
var T: TPJTask; Info: TPJKindInfo; FN, Err, Root: string; R: TSuiteRegistry; N: Integer; OK: Boolean;
begin
  T := SelectedTask; if T = nil then Exit;
  Info := PJKindInfo(T.Kind); if not Info.HasTool then Exit;
  if (T.Kind=tkPCBFab) and SameText(T.TechValue('ferramenta_sugerida'),'RouterPCB') then Info.Tool:=stiRouterPCB;
  { usinagem de peca do MultiCAD: o MultiCAM gera o G-code direto na tarefa }
  if (T.Kind=tkRouter) and SameText(T.TechValue('ferramenta_sugerida'),'MultiCAM') then Info.Tool:=stiMultiCAM;
  if not EnsureArtifactWorkspace then Exit;
  Root := ExtractFilePath(ExpandFileName(ArtifactProjectFile)); FN := PJArtifactFile(T, ArtifactProjectFile);
  if Info.Fabrication and PJIsGCode(FN) and FileExists(FN) then
  begin OpenCNCClick(Sender); Exit; end;
  if FN = '' then FN := Root + PJDefaultArtifact(T.Kind, T.Id, T.Name);
  if (Info.Tool=stiMultiCAM) and not PJIsGCode(FN) and not FileExists(FN) then FN := ChangeFileExt(FN, '.gcode');
  try
    if not ForceDirectories(ExtractFilePath(FN)) then raise Exception.Create(PJT('Não foi possível criar a pasta'));
    PJWriteTaskContext(Doc, T, ArtifactProjectFile, FN);
    R := TSuiteRegistry.Create;
    try
      N := R.Find(Info.Tool); if N < 0 then raise Exception.Create(PJT('Ferramenta não cadastrada'));
      if FileExists(FN) then OK := TSuiteLauncher.LaunchArtifact(R.Tool(N), SuiteRootForExecutable(ParamStr(0)), Root, FN, Err, FN + '.task.json')
      else OK := TSuiteLauncher.LaunchNew(R.Tool(N), SuiteRootForExecutable(ParamStr(0)), Root, FN, FN + '.task.json', Err);
    finally R.Free; end;
    if not OK then begin SetStatus(Err, 3); Exit; end;
    if T.Artifact.Path = '' then PJLinkArtifact(Doc, T, ArtifactProjectFile, FN);
    SetStatus(Format(PJT('Ferramenta aberta. Salve como: %s'), [FN]), 1); RefreshAll;
  except on E: Exception do SetStatus(E.Message, 3); end;
end;

procedure TMultiProjectForm.OpenCNCClick(Sender: TObject);
var T: TPJTask; FN, Err: string; R: TSuiteRegistry; N: Integer;
begin
  T := SelectedTask; if T = nil then Exit;
  if not EnsureArtifactWorkspace then Exit;
  CheckArtifacts(nil);
  FN := PJArtifactFile(T, ArtifactProjectFile);
  { G-code, ou o pacote .zip de impressora de resina (o MultiCNC confere e envia pelo pendrive ou Wi-Fi) }
  if not PJKindInfo(T.Kind).Fabrication or not FileExists(FN) or
     not (PJIsGCode(FN) or ((T.Kind = tkPrint3D) and SameText(ExtractFileExt(FN), '.zip'))) then
  begin SetStatus(PJT('Vincule o G-code (ou o pacote de resina .zip) da tarefa de fabricação'), 2); Exit; end;
  if (T.Artifact.Status <> 'valid') and (T.Artifact.Status <> 'ready') then
  begin SetStatus(Format(PJT('Arquivo de fabricação não verificado: %s'), [PJTMsg(T.Artifact.CheckMessage)]), 3); Exit; end;
  try PJWriteTaskContext(Doc, T, ArtifactProjectFile, FN);
  except on E: Exception do begin SetStatus(E.Message, 3); Exit; end; end;
  R := TSuiteRegistry.Create;
  try
    N := R.Find(stiMultiCNC);
    if (N >= 0) and not TSuiteLauncher.LaunchArtifact(R.Tool(N), SuiteRootForExecutable(ParamStr(0)),
      ExtractFilePath(ExpandFileName(ArtifactProjectFile)), FN, Err, FN + '.task.json') then SetStatus(Err, 3);
  finally R.Free; end;
end;

{ ---------------- pagina da tarefa ---------------- }

procedure TMultiProjectForm.LoadTaskPage;
var T: TPJTask; I, Idx: Integer; R: TAICPMResult; Tool, Succ: string; Cost: TAICostBreakdown;
begin
  T := SelectedTask;
  if T = nil then
  begin
    TIdLabel.Caption := PJT('Nenhuma tarefa selecionada');
    Exit;
  end;
  Idx := Doc.IndexOfId(T.Id);
  TIdLabel.Caption := Format(PJT('ID %s   •   EAP %s'), [T.Id, Doc.WBS(Idx)]);
  TName.Text := T.Name;
  TKind.ItemIndex := Ord(T.Kind);
  TProcess.ItemIndex := Ord(T.Process);
  TProcess.Enabled := T.Kind = tkPart;
  TState.ItemIndex := Ord(T.State);
  TMode.ItemIndex := Ord(T.Mode);
  TShort.Text := T.ShortDesc;
  TLong.Text := T.LongDesc;
  for I := 1 to TTechGrid.RowCount - 1 do
  begin
    TTechGrid.Cells[0, I] := ''; TTechGrid.Cells[1, I] := ''; TTechGrid.Cells[2, I] := '';
  end;
  if Length(T.TechItems) + 1 > TTechGrid.RowCount then TTechGrid.RowCount := Length(T.TechItems) + 3;
  for I := 0 to High(T.TechItems) do
  begin
    TTechGrid.Cells[0, I + 1] := T.TechItems[I].Key;
    TTechGrid.Cells[1, I + 1] := T.TechItems[I].Value;
    TTechGrid.Cells[2, I + 1] := T.TechItems[I].UnitName;
  end;
  TTechText.Text := T.TechText;
  for I := 1 to TFuncGrid.RowCount - 1 do
  begin
    TFuncGrid.Cells[0, I] := ''; TFuncGrid.Cells[1, I] := ''; TFuncGrid.Cells[2, I] := '';
  end;
  if Length(T.FuncSpec) + 1 > TFuncGrid.RowCount then TFuncGrid.RowCount := Length(T.FuncSpec) + 3;
  for I := 0 to High(T.FuncSpec) do
  begin
    TFuncGrid.Cells[0, I + 1] := T.FuncSpec[I].Text;
    TFuncGrid.Cells[1, I + 1] := CriterionCaption(T.FuncSpec[I].State);
    TFuncGrid.Cells[2, I + 1] := T.FuncSpec[I].Evidence;
  end;
  TDuration.Text := Doc.FormatDur(T.Duration);
  TDuration.Enabled := not Doc.HasChildren(Idx);
  if T.TaskTypeAuto then TTaskType.ItemIndex := 0 else TTaskType.ItemIndex := Ord(T.TaskType) + 1;
  TTaskType.Hint := Format(PJT('Agora: %s'), [PJT(AITaskTypeCaption(Doc.EffectiveTaskType(T)))]);
  TTaskType.ShowHint := True;
  TEffort.Checked := Doc.IsEffortDriven(T);
  TEffort.Enabled := Doc.EffectiveTaskType(T) <> attFixedWork;
  if Doc.TaskWork(T.Id) > 0 then TWork.Text := Doc.FormatWork(Doc.TaskWork(T.Id)) else TWork.Text := '';
  FLoadedWork := TWork.Text;
  TWork.Enabled := not Doc.HasChildren(Idx);
  TTaskType.Enabled := not Doc.HasChildren(Idx) and (T.Kind <> tkMilestone);
  if Sched.Valid then
  begin
    R := Sched[Idx];
    TDatesLabel.Caption := Format(PJT('Início %s   Término %s') + LineEnding + PJT('Margem total %s   livre %s%s'),
      [FormatBRDateTime(R.Start), FormatBRDateTime(R.Finish),
       Doc.FormatDur(AIMakeDuration(Abs(R.TotalSlack), aduHour)) + IfThen(R.TotalSlack < 0, ' ' + PJT('(negativa)'), ''),
       Doc.FormatDur(AIMakeDuration(R.FreeSlack, aduHour)), IfThen(R.Critical, '   ' + PJT('•   CRÍTICA'), '')]);
  end
  else
    TDatesLabel.Caption := PJT('Cronograma não calculado');
  TConstraint.ItemIndex := Ord(T.Constraint);
  TConstraintDate.Text := FormatBRDateTime(T.ConstraintDate);
  TDeadline.Text := FormatBRDateTime(T.Deadline);
  TCalendar.Items.Clear;
  TCalendar.Items.Add(PJT('(calendário do projeto)'));
  for I := 0 to Doc.CalendarCount - 1 do TCalendar.Items.Add(CalendarCaption(Doc.Calendars[I].Name));
  TCalendar.ItemIndex := Max(0, Doc.IndexOfCalendar(T.CalendarName) + 1);
  if T.CalendarName = '' then TCalendar.ItemIndex := 0;
  Tool := KindToolName(T.Kind);
  if Tool = '' then TToolLabel.Caption := PJT('Este tipo de tarefa não usa ferramenta da suíte.')
  else TToolLabel.Caption := Tool + ': ' + T.Artifact.Path + LineEnding + ArtifactStatusCaption(T.Artifact.Status) + IfThen(T.Artifact.CheckMessage <> '', ' - ', '') + PJTMsg(T.Artifact.CheckMessage) +
    IfThen(T.Artifact.RunStatus <> '', LineEnding + Format(PJT('Execução: %s em %s - %s'), [RunStatusCaption(T.Artifact.RunStatus), T.Artifact.RunAt, T.Artifact.RunMessage]), '');
  TToolLabel.Hint := TToolLabel.Caption; TToolLabel.ShowHint := True;
  ArtifactPathEdit.Text := PJArtifactFile(T, ArtifactProjectFile);
  ScriptEdit.Text := PJScriptFile(T, ArtifactProjectFile); ScriptButton.Enabled := FileExists(ScriptEdit.Text);
  LatheButton.Enabled := T.Kind=tkLathe;
  OpenCNCButton.Enabled := PJKindInfo(T.Kind).Fabrication and
    PJIsGCode(T.Artifact.Path) and FileExists(ArtifactPathEdit.Text);
  Succ := Doc.SuccessorsText(T.Id);
  TPredLabel.Caption := Format(PJT('Predecessoras: %s'), [IfThen(Doc.PredecessorsText(T.Id) = '', PJT('(nenhuma)'), Doc.PredecessorsText(T.Id))]) + LineEnding + Format(PJT('Sucessoras: %s'), [IfThen(Succ = '', PJT('(nenhuma)'), Succ)]);
  { recursos da tarefa }
  TResEdit.Text := Doc.ResourcesText(T.Id);
  TResCombo.Items.Clear;
  for I in CompatibleResources(Doc, T.Id) do
    TResCombo.Items.AddObject(Doc.Resources[I].Name + '  -  ' + ResourceCaption(Doc.Resources[I]),
      TObject(PtrInt(I)));
  if TResCombo.Items.Count > 0 then TResCombo.ItemIndex := 0;
  TResUnits.Text := '100';
  TResInfo.Caption := '';
  TResInfo.Font.Color := clSuiteMuted;
  if MachineTypesFor(T.Kind) <> [] then
    TResInfo.Caption := Format(PJT('Precisa de %s.'), [MachineTypesCaption(MachineTypesFor(T.Kind))]);
  if Sched.Valid and Sched.TaskOverallocated(T.Id) then
  begin
    TResInfo.Caption := TResInfo.Caption + IfThen(TResInfo.Caption <> '', LineEnding, '') + PJT('Conflito: um recurso desta tarefa está em outra ao mesmo tempo (vista Equipe).');
    TResInfo.Font.Color := clSuiteDanger;
  end;
  TPriority.Text := IntToStr(T.Priority);
  { custos }
  Cost := Doc.TaskCost(T.Id);
  TCostLabel.Caption := Format(PJT('Total %s') + LineEnding + PJT('Trabalho %s  •  uso %s') + LineEnding + PJT('Material %s  •  custo %s  •  fixo %s'),
    [AIFormatMoney(AICostTotal(Cost)), AIFormatMoney(Cost.Work), AIFormatMoney(Cost.PerUse),
     AIFormatMoney(Cost.Material), AIFormatMoney(Cost.Resource), AIFormatMoney(Cost.Fixed)]);
  TFixedCost.Text := AIFormatMoney(T.FixedCost, '');
  TAccrual.ItemIndex := Ord(T.FixedCostAccrual);
  BOMButton.Visible := T.Kind = tkPurchase;
  { estimativa da fabricacao }
  EstimateButton.Enabled := PJKindInfo(T.Kind).Fabrication;
  AcceptEstimateButton.Enabled := EstimateButton.Enabled and (T.Estimate.Minutes > 0);
  if not EstimateButton.Enabled then TEstimateLabel.Caption := PJT('Estimativa: só para impressão, router, laser e placa.')
  else TEstimateLabel.Caption := Format(PJT('Estimativa: %s'), [PJEstimateCaption(T.Estimate)]);
  TEstimateLabel.Hint := TEstimateLabel.Caption; TEstimateLabel.ShowHint := True;
  TOriginLabel.Caption := PJT('Criada pelo usuário');
  if T.Origin.By='rule' then
  begin
    TOriginLabel.Caption:=Format(PJT('Regra %s:'), [T.Origin.Rule]);
    for I:=0 to High(T.Origin.Sources) do TOriginLabel.Caption:=TOriginLabel.Caption+' '+T.Origin.Sources[I];
  end;
  TOriginLabel.Hint:=TOriginLabel.Caption; TOriginLabel.ShowHint:=True;
  TNotes.Text := T.Notes;
end;

procedure TMultiProjectForm.TaskResApply(Sender: TObject);
var T: TPJTask; Err: string;
begin
  if InReview then Exit;
  T := SelectedTask;
  if T = nil then Exit;
  if Doc.SetResourcesText(T.Id, TResEdit.Text, Err) then
  begin
    AfterCommand(T.Id);
    SetStatus(Format(PJT('%s: recursos atualizados.'), [T.Id]), 1);
  end
  else
    SetStatus(T.Id + ': ' + Err, 3);
end;

procedure TMultiProjectForm.TaskResAdd(Sender: TObject);
var T: TPJTask; Res: TPJResource; Err: string; U: Double; FS: TFormatSettings;
begin
  if InReview then Exit;
  T := SelectedTask;
  if (T = nil) or (TResCombo.ItemIndex < 0) then Exit;
  Res := Doc.Resources[PtrInt(TResCombo.Items.Objects[TResCombo.ItemIndex])];
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  if Res.RType = rtCost then
  begin
    if not AITryParseMoney(TResUnits.Text, U) or (U < 0) then
    begin
      SetStatus(PJT('Valor inválido: use o valor em R$, por exemplo 150 ou 1.250,00.'), 3);
      Exit;
    end;
  end
  else if not TryStrToFloat(StringReplace(Trim(StringReplace(TResUnits.Text, '%', '', [])), ',', '.', []), U, FS) then
  begin
    SetStatus(PJT('Unidades inválidas: use 100 (%) ou a quantidade do material.'), 3);
    Exit;
  end
  else if Res.RType <> rtMaterial then U := U / 100;
  if Doc.Assign(T.Id, Res.Id, U, Err) then
  begin
    AfterCommand(T.Id);
    SetStatus(Format(PJT('%s: %s atribuído.'), [T.Id, Res.Name]), 1);
  end
  else
    SetStatus(Err, 3);
end;


procedure TMultiProjectForm.TaskApply(Sender: TObject);
var
  T: TPJTask;
  D: TAIDuration;
  CD, DL: TDateTime;
  Err, DurErr: string;
  I, N, Prio: Integer;
  Fixed: Double;
  NewWork: Boolean;
  PreviousHash, PreviousCheckStatus: string;
  PreviousState: TPJTaskState;
begin
  if InReview then Exit;
  T := SelectedTask;
  if T = nil then Exit;
  if Trim(TName.Text) = '' then begin SetStatus(PJT('A tarefa precisa de um nome.'), 3); Exit; end;
  if Trim(TShort.Text) = '' then begin SetStatus(PJT('A tarefa precisa de uma descrição curta.'), 3); Exit; end;
  if not Doc.ParseDur(TDuration.Text, D, Err) then begin SetStatus(Format(PJT('Duração: %s'), [PJTMsg(Err)]), 3); Exit; end;
  if (TKind.ItemIndex = Ord(tkMilestone)) and (D.Minutes <> 0) then
  begin
    SetStatus(PJT('Marco tem duração zero.'), 3);
    Exit;
  end;
  if not TryParseBRDateTime(TConstraintDate.Text, CD) then begin SetStatus(PJT('Data da restrição inválida.'), 3); Exit; end;
  if not TryParseBRDateTime(TDeadline.Text, DL) then begin SetStatus(PJT('Data limite inválida.'), 3); Exit; end;
  if (TConstraint.ItemIndex > Ord(actALAP)) and (CD = 0) then
  begin
    SetStatus(Format(PJT('A restrição %s precisa de data.'), [AIConstraintCode(TAIConstraintType(TConstraint.ItemIndex))]), 3);
    Exit;
  end;
  if not TryStrToInt(Trim(TPriority.Text), Prio) or (Prio < 0) or (Prio > 1000) then
  begin
    SetStatus(PJT('Prioridade: um número de 0 a 1000 (padrão 500).'), 3);
    Exit;
  end;
  Fixed := 0;
  if (Trim(TFixedCost.Text) <> '') and (not AITryParseMoney(TFixedCost.Text, Fixed) or (Fixed < 0)) then
  begin
    SetStatus(PJT('Custo fixo: um valor em R$, por exemplo 150 ou 1.250,00.'), 3);
    Exit;
  end;
  NewWork := (Trim(TWork.Text) <> Trim(FLoadedWork)) and (Trim(TWork.Text) <> '');
  DurErr := '';
  PreviousHash := T.Artifact.Hash;
  PreviousCheckStatus := T.Artifact.Status;
  PreviousState := T.State;
  CheckArtifacts(nil);
  if (T.Artifact.Hash <> PreviousHash) or (T.Artifact.Status <> PreviousCheckStatus) or
     (T.State <> PreviousState) then
  begin
    RefreshAll;
    SetStatus(PJT('Artefato ou dependência mudou. Confira os critérios atualizados antes de aplicar.'), 2);
    Exit;
  end;
  Doc.BeginChange('Editar tarefa');
  try
    T.Name := Trim(TName.Text);
    if T.Kind <> TPJTaskKind(Max(0, TKind.ItemIndex)) then T.Artifact.Status := 'created';
    T.Kind := TPJTaskKind(Max(0, TKind.ItemIndex));
    T.Process := TPJProcess(Max(0, TProcess.ItemIndex));

    T.Mode := TPJScheduleMode(Max(0, TMode.ItemIndex));
    if (T.Mode = smManual) and (T.ManualStart = 0) and Sched.Valid then
      T.ManualStart := Sched[Doc.IndexOfId(T.Id)].Start;
    T.ShortDesc := Trim(TShort.Text);
    T.LongDesc := TLong.Text;
    T.TechItems := nil;
    for I := 1 to TTechGrid.RowCount - 1 do
      if Trim(TTechGrid.Cells[0, I]) <> '' then
        T.AddTechItem(Trim(TTechGrid.Cells[0, I]), Trim(TTechGrid.Cells[1, I]), Trim(TTechGrid.Cells[2, I]));
    T.TechText := TTechText.Text;
    N := 0;
    T.FuncSpec := nil;
    for I := 1 to TFuncGrid.RowCount - 1 do
      if Trim(TFuncGrid.Cells[0, I]) <> '' then
      begin
        Inc(N);
        T.AddCriterion(Format('F-%d', [N]), Trim(TFuncGrid.Cells[0, I]));
        T.FuncSpec[High(T.FuncSpec)].State := CriterionFromAny(TFuncGrid.Cells[1, I]);
        T.FuncSpec[High(T.FuncSpec)].Evidence := Trim(TFuncGrid.Cells[2, I]);
      end;
    { tipo antes da duracao: a regra nova vale para esta edicao }
    if TTaskType.ItemIndex <= 0 then T.TaskTypeAuto := True
    else
    begin
      T.TaskTypeAuto := False;
      T.TaskType := TAITaskType(TTaskType.ItemIndex - 1);
    end;
    T.EffortDriven := TEffort.Checked and (Doc.EffectiveTaskType(T) <> attFixedWork);
    if not Doc.HasChildren(Doc.IndexOfId(T.Id)) then
    begin
      if not Doc.SetTaskDuration(T.Id, D, DurErr) then DurErr := Format(PJT('Duração: %s'), [PJTMsg(DurErr)])
      else if NewWork and not Doc.SetWorkText(T.Id, TWork.Text, DurErr) then DurErr := Format(PJT('Trabalho: %s'), [PJTMsg(DurErr)]);
    end;
    T.FixedCost := Fixed;
    T.FixedCostAccrual := TAICostAccrual(Max(0, TAccrual.ItemIndex));
    T.Constraint := TAIConstraintType(Max(0, TConstraint.ItemIndex));
    T.ConstraintDate := CD;
    T.Deadline := DL;
    if TCalendar.ItemIndex <= 0 then T.CalendarName := ''
    else T.CalendarName := Doc.Calendars[TCalendar.ItemIndex - 1].Name;
    T.Notes := TNotes.Text;
    T.Priority := Prio;
    if StateWorkspaceAllowed(TPJTaskState(Max(0, TState.ItemIndex)), Err) then
      if CanSetState(Doc, T.Id, TPJTaskState(Max(0, TState.ItemIndex)), Err) then
        T.State := TPJTaskState(Max(0, TState.ItemIndex));
  finally
    Doc.EndChange;
  end;
  AfterCommand(T.Id);
  if DurErr <> '' then Err := Trim(DurErr + ' ' + Err);
  if Err <> '' then SetStatus(Err, 3) else SetStatus(Format(PJT('%s atualizada.'), [T.Id]), 1);
end;

procedure TMultiProjectForm.EstimateClick(Sender: TObject);
var T: TPJTask; R: TPJEstimateResult;
begin
  T := SelectedTask;
  if T = nil then Exit;
  if not EnsureArtifactWorkspace then Exit;
  R := PJEstimateTask(Doc, T.Id, ArtifactProjectFile);
  if not R.Ok then begin SetStatus(T.Id + ': ' + PJTMsg(R.Message), 2); Exit; end;
  Doc.SetEstimate(T.Id, R.Estimate);
  AfterCommand(T.Id);
  SetStatus(Format(PJT('%s: %s. Use Aplicar para trocar a duração.'), [T.Id, PJTMsg(R.Message)]), 1);
end;

procedure TMultiProjectForm.AcceptEstimateClick(Sender: TObject);
var T: TPJTask; Msg: string;
begin
  if InReview then Exit;
  T := SelectedTask;
  if T = nil then Exit;
  if Doc.AcceptEstimate(T.Id, Msg) then
  begin
    AfterCommand(T.Id);
    SetStatus(Format(PJT('%s: %s. Ctrl+Z desfaz.'), [T.Id, Msg]), 1);
  end
  else
    SetStatus(T.Id + ': ' + Msg, 3);
end;

procedure TMultiProjectForm.BOMClick(Sender: TObject);
var T: TPJTask; R: TPJBOMResult; FN: string;
begin
  if InReview then Exit;
  T := SelectedTask;
  if (T = nil) or (T.Kind <> tkPurchase) then Exit;
  if not EnsureArtifactWorkspace then Exit;
  FN := PJFindAssemblyFile(Doc, ArtifactProjectFile);
  R := PJImportBOM(Doc, T.Id, FN);
  if R.Ok then
  begin
    AfterCommand(T.Id);
    SetStatus(Format(PJT('%s. Informe o custo unitário na etapa 4 Recursos.'), [R.Message]), 1);
  end
  else
    SetStatus(R.Message, 2);
end;

procedure TMultiProjectForm.TaskApplyForTest;
begin
  TaskApply(nil);
end;

procedure TMultiProjectForm.InsertClickForTest;
begin
  InsertClick(nil);
end;

procedure TMultiProjectForm.IndentClickForTest;
begin
  IndentClick(nil);
end;

procedure TMultiProjectForm.UndoClickForTest;
begin
  UndoClick(nil);
end;

procedure TMultiProjectForm.LevelForTest(AWithinSlack: Boolean);
begin
  LevelSlackBox.Checked := AWithinSlack;
  LevelClick(nil);
end;

procedure TMultiProjectForm.ClearLevelForTest;
begin
  ClearLevelClick(nil);
end;

procedure TMultiProjectForm.ResApplyForTest;
begin
  ResApply(nil);
end;

procedure TMultiProjectForm.TaskResApplyForTest;
begin
  TaskResApply(nil);
end;

procedure TMultiProjectForm.TaskBack(Sender: TObject);
begin
  ShowStep(1);
end;

initialization
  PJTranslator := @SuiteTr;

end.
