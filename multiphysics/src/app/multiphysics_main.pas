unit multiphysics_main;

{ MultiPhysics - simulacao fisica, no padrao visual da suite.

  Abre sem opcoes: so Novo teste e Abrir teste. Cada tipo de teste tem a sua
  lista de etapas (multiphysics_tests), mostrada a esquerda e percorrida com
  Avancar ate a analise e o resultado. A pagina da etapa fica a direita; no
  centro fica a vista 3D, o grafico ou a placa, conforme o teste. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, StrUtils, Forms, Controls, Graphics, Dialogs, StdCtrls, ExtCtrls,
  ComCtrls, Spin, LCLType, LMessages, IniFiles, multisuite_numfmt, multisuite_controls, multisuite_icons,
  multisuite_context, multisuite_taskrefs, multiphysics_types, multiphysics_materials, multiphysics_vector,
  multiphysics_geometry, multiphysics_mesh, multiphysics_project, multiphysics_analysis,
  multiphysics_scenario, multiphysics_environment, multiphysics_rigidbody,
  multiphysics_buoyancy, multiphysics_runtime, multiphysics_runtime_types,
  multiphysics_graph, multiphysics_graph_runtime, multiphysics_machine_runtime,
  multiphysics_machine_faults, multiphysics_netlist, multiphysics_units,
  multiphysics_view3d, multiphysics_chart, multiphysics_assembly_import, multiphysics_mcad_import, multiphysics_coupling,
  multiphysics_sparse, DateUtils, multiphysics_hydro, multiphysics_history,
  multiphysics_stl, multiphysics_ccx, multiphysics_cfd, multiphysics_boardstation, multiphysics_tests,
  multiphysics_wizard, multiphysics_fatigue, multiphysics_degradation, multiphysics_components,
  multiphysics_cnc_program, multisuite_i18n, EditBtn, Process, multiphysics_region, multiphysics_bending, multiphysics_study, multiphysics_fem, aimotionaxis, multiphysics_axis_input, multiphysics_axis_chart,
  multiphysics_studydoc, multiphysics_docdialog, multiphysics_conclusions;

const
  MAX_STEPS = 9;
  PLACE_H = 206;  { altura do quadro de marcar na peca }
  BEND_H = 386;   { altura do quadro do ensaio de flexao }

type
  { graficos do ensaio, na ordem da lista }
  TStudyChart = (scForce, scSupports, scSupportForce, scSupportMoment, scDeflection, scShear, scMoment, scStress, scSafety);

  TViewDir = record
    Caption: string;
    W: Integer;
    Icon: TSuiteIconKind;
    Yaw, Pitch: Double;
  end;

const
  { frente = lado de menor Y, com X para a direita }
  VIEW_DIRS: array[0..6] of TViewDir = (
    (Caption: 'Iso'; W: 64; Icon: sikFrame; Yaw: -35; Pitch: 25),
    (Caption: 'Superior'; W: 94; Icon: sikArrowDown; Yaw: 0; Pitch: 90),
    (Caption: 'Inferior'; W: 90; Icon: sikArrowUp; Yaw: 0; Pitch: -90),
    (Caption: 'Frente'; W: 82; Icon: sikRect; Yaw: 0; Pitch: 0),
    (Caption: 'Trás'; W: 72; Icon: sikRect; Yaw: 180; Pitch: 0),
    (Caption: 'Esquerda'; W: 98; Icon: sikArrowRight; Yaw: 90; Pitch: 0),
    (Caption: 'Direita'; W: 86; Icon: sikArrowLeft; Yaw: -90; Pitch: 0));
  PLACE_ICON: array[1..3] of TSuiteIconKind = (sikTarget, sikTarget, sikArrowDown);
  TURN_ICON: array[0..3] of TSuiteIconKind = (sikArrowLeft, sikArrowRight, sikArrowUp, sikArrowDown);

type
  { resolve em segundo plano: a janela continua respondendo e pode cancelar }
  TSolveThread = class(TThread)
  private
    FRun: TAnalysisRun;
    FKind: TAnalysisKind;
    FCFD: TCFDSolver;
    FAxis: Boolean;
    FAxisConfig: TAIAxisConfig;
    FAxisCommand: TAIAxisCommand;
    function AxisCancelCheck: Boolean;
    procedure Solve;
  public
    Ok: Boolean;
    AxisRunResult: TAIAxisResult;
    AxisTrialSpeed, AxisRunMargin: Double;
    constructor CreateAxis(const C: TAIAxisConfig; const M: TAIAxisCommand);
    constructor Create(ARun: TAnalysisRun; AKind: TAnalysisKind);
    { escoamento: roda o solver ja montado }
    constructor CreateCFD(ACFD: TCFDSolver);
    procedure Execute; override;
  end;

  TMultiPhysicsForm = class(TForm)
  private
    SolveThread: TSolveThread;
    SolveTimer: TTimer;
    SolveKind: TAnalysisKind;
    SolveStart: TDateTime;
    NextBtn, BackBtn, PageSolveBtn, PageCFDBtn: TSuiteButton;
    P: TPhysicsProject;
    { teste aberto }
      FKind: TTestKind;
    LbCut, LbCutPos: TLabel;
    FSteps: TTestSteps;
    Wizard: TTestWizard;
    Toolbar: TPanel;
    FBusy: Boolean;
    NewDestination: string;       { --new: onde salvar o teste que o assistente criar }
    PendingHeat: Double;          { W do motor, para a primeira peca do teste termico }
    FResultText: string;          { resultado dos testes que nao sao de pecas }
    FCNC: TCNCProgramResult;
    { ultimo resultado, para as conclusoes do documento }
    LifeLast: TLifeResult;
    DragLast: TFluidEstimate;
    FloatLast: TFlotation;
    FloatCurve: THeelCurve;
    FDocAsk: TDocAsk;
    FDocTarget: string;
    FOnDocDialog: TNotifyEvent;
    AxisResult: TAIAxisResult;
    AxisChart: TVirtualAxisChart;
    AxisTryButton, AxisKeepButton, AxisEventButton: TSuiteButton;
    AxisChosenSpeedMS, AxisLastMargin: Double;
    AxisLastConfig: TAIAxisConfig;
    AxisLastCommand: TAIAxisCommand;
    LbAxisResult, LbAxisConclusion, LbAxisTime: TLabel;
    AxisSketch: TPaintBox;
    AxisFrictionButton, AxisMotorExample: TSuiteButton;
    AxisLabels: array of record Key, Caption: string; LabelControl: TLabel; Step: TTestStep; end;
    CbAxisTransmission, CbAxisTorqueUnit: TComboBox;
    CkAxisLocked: TCheckBox;
    { campos das etapas que nao sao de pecas, gravados em "inputs" }
    FInputs: array of record Key: string; Control: TControl; Step: TTestStep; end;
    DefaultInputs: TStringList;
    Titles: array[TTestStep] of TLabel;
    LbTest, LbTestDate: TLabel;
    EdTestDate: TDateEdit;
    MmTestDesc: TMemo;
    LsTestFiles: TListBox;
    LbKind, LbReady, LbModes, LbStressFree, LbFluid, LbTunnel, LbBody, LbFloat, LbLife, LbCheck, LbNet: TLabel;
    EdStressFree, EdTunnelSide: TFloatSpinEdit;
    FBCKinds: array of TBoundaryKind;
    { fadiga }
    CbLifeMat, CbLifeMode: TComboBox;
    EdSu, EdSe, EdLifeYield, EdThick, EdTempC, EdHumid, EdChloride, EdAcid, EdCorrBase, EdHorizon: TFloatSpinEdit;
    CkLimit: TCheckBox;
    EdLoad: array[0..2, 0..2] of TFloatSpinEdit;
    { motor }
    EdM: array[0..14] of TFloatSpinEdit;
    CbMotorFault: TComboBox;
    MotorTime, MotorAngle: Double;
    FMCADInfo: TMCADImportResult;
    { CNC }
    EdAxis: array[0..2, 0..7] of TFloatSpinEdit;
    MmGCode: TMemo;
    LsIssues: TListBox;
    procedure BuildAxisPages;
    procedure AxisTranslate;
    procedure AxisInputChange(Sender: TObject);
    procedure AxisRefreshInputs;
    procedure AxisSketchPaint(Sender: TObject);
    procedure AxisFrictionClick(Sender: TObject);
    procedure AxisMotorExampleClick(Sender: TObject);
    function AxisProblem(Stage: Integer): string;
    procedure AxisCalc;
    procedure AxisRender;
    procedure AxisKeepClick(Sender: TObject);
    procedure AxisEventClick(Sender: TObject);
    procedure AxisTryClick(Sender: TObject);
    procedure Reg(Step: TTestStep; const Key: string; C: TControl);
    procedure CollectInputs(L: TStrings);
    procedure ApplyInputs(L: TStrings);
    function IsModified: Boolean;
    function DiscardOk: Boolean;
    procedure MarkSaved;
    procedure ReplaceModel(const State: string);
    procedure EnterTest(Kind: TTestKind);
    procedure ShowWizard(AShow: Boolean);
    procedure UpdateNav;
    function StepIndex: Integer;
    function StepProblem(S: TTestStep): string;
    procedure GoStep(S: TTestStep);
    procedure NextClick(Sender: TObject);
    procedure BackClick(Sender: TObject);
    procedure WizardStart(Sender: TObject);
    procedure WizardOpen(Sender: TObject);
    procedure WizardCancel(Sender: TObject);
    procedure LangChange(Sender: TObject);
    procedure TestDataChange(Sender: TObject);
    procedure FluidChange(Sender: TObject);
    procedure StressFreeChange(Sender: TObject);
    procedure LoadExample(Kind: TTestKind);
    function BoardExampleFile: string;
    procedure AddTestFile(const FN: string);
    procedure LoadTestFile(const FN: string);
    procedure ApplyPendingHeat;
    procedure FillBCKinds;
    function FEMKind: TAnalysisKind;
    function CenterControl: TWinControl;
    function CNCSetup: TCNCSetup;
    procedure MotorSetup;
    procedure SetTestResult(const S: string);
    procedure LifeMaterialChange(Sender: TObject);
    procedure LifeCalc;
    procedure CheckProgramClick(Sender: TObject);
    procedure IssueClick(Sender: TObject);
    procedure OpenTextClick(Sender: TObject);
    procedure MotorFaultClick(Sender: TObject);
    procedure MotorPreset(Sender: TObject);
    procedure BuildDataPage(S: TScrollBox);
    procedure BuildContactsPage(S: TScrollBox);
    procedure BuildFluidPage(S: TScrollBox);
    procedure BuildTunnelPage(S: TScrollBox);
    procedure BuildBodyPage(S: TScrollBox);
    procedure BuildFloatPage(S: TScrollBox);
    procedure BuildLifePages;
    procedure BuildMotorPages;
    procedure BuildCNCPages;
    procedure BuildNetPages;
  private
    History: TPhysicsHistory;
    HistoryLoading: Boolean;
    SavedState: string;
    UndoButton, RedoButton: TSuiteButton;
    STLPreview: TFEMMesh;
    ManagerProcess: TProcess;
    ManagerTimer: TTimer;
    ManagerOutput: string;
    { escoamento externo (CFD) }
    CFD: TCFDSolver;
    HasCFD: Boolean;
    SolveIsCFD: Boolean;
    CFDLines: TCFDLines;
    CFDSurface: TDoubleArrayCFD;
    CFDFitKind: Integer;     { -1 = ainda nao enquadrado; 0 = dominio; 1 = corpo }
    CbFlowDir, CbCutAxis: TComboBox;
    EdCFDRes: TSpinEdit;
    EdCutPos: TFloatSpinEdit;
    CkLoads, CkUndeformed: TCheckBox;
    procedure StartCFD(Sync: Boolean);
    procedure FinishCFD(Ok: Boolean);
    procedure ShowCFDField;
    procedure CFDClick(Sender: TObject);
    function StudyName: string;
    function SelectField(const Prefix: string): Boolean;
    procedure RecordHistory;
    procedure ResetHistory;
    procedure UndoClick(Sender: TObject);
    procedure RedoClick(Sender: TObject);
    procedure RestoreHistory(const State: string);
    procedure SettingsChange(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure InspectSTLClick(Sender: TObject);
    procedure InspectSTLFile(const FN: string);
    procedure ManageCCXClick(Sender: TObject);
    procedure ManagerTick(Sender: TObject);
  private
    Run: TAnalysisRun;
    HasResult: Boolean;
    FUpdating: Boolean;
    FStep: TTestStep;
    Boxes: array[TTestStep] of TScrollBox;
    { estrutura }
    Header: TSuiteHeader;
    Badge: TSuiteBadge;
    Footer, Sidebar, Work, ViewBar: TPanel;
    StatusLabel, InfoLabel: TLabel;
    Nav: array[0..MAX_STEPS - 1] of TSuiteButton;
    Tree: TTreeView;
    Pages: TPageControl;
    View: TPhysicsView3D;
    Chart: TPhysicsChart;
    StudyBar: TPanel;
    CbStudy: TComboBox;
    BtStudyBig: TSuiteButton;
    FStudyKind: TStudyChart;
    FStudyBig: Boolean;
    Log: TMemo;
    LogSplit: TSplitter;
    { 1 montagem }
    EdProjectName: TEdit;
    CbPrimKind, CbAxis: TComboBox;
    EdPartID: TEdit;
    EdDim: array[0..3] of TFloatSpinEdit;
    LbDim: array[0..3] of TLabel;
    LbParts: TListBox;
    EdPos, EdRot: array[0..2] of TFloatSpinEdit;
    CkSuppressed: TCheckBox;
    LbContacts: TListBox;
    { 2 materiais }
    LbMatParts: TListBox;
    CbMaterial: TComboBox;
    EdE, EdNu, EdRho, EdK, EdAlpha, EdYield, EdUltimate: TFloatSpinEdit;
    { 3 cargas }
    LbBCs: TListBox;
    EdBCName: TEdit;
    CbBCKind, CbBCPart, CbBCFace: TComboBox;
    EdVec: array[0..2] of TFloatSpinEdit;
    EdVal1, EdVal2: TFloatSpinEdit;
    LbVecUnit, LbVal1, LbVal2: TLabel;
    CkDof: array[0..2] of TCheckBox;
    BendBox, BCBox, PlaceBox: TPanel;
    PlaceBtn: array[1..3] of TSuiteButton;
    FPlace: Integer;
    CkPlaceLine, CkPlaceRamp: TCheckBox;
    EdPlaceForce: TFloatSpinEdit;
    CbBend, CbBendDir, CbBCRegion: TComboBox;
    EdBendCount, EdBendSteps: TSpinEdit;
    EdBendForce, EdBendMargin, EdBendPos, EdBendFrom: TFloatSpinEdit;
    CkBendAuto, CkBendRamp, CkBCRamp: TCheckBox;
    LbBendCount, LbBendMargin, LbBendSteps, LbBendHelp, LbBCPos: TLabel;
    EdBCPos: array[0..2] of TFloatSpinEdit;
    { 4 malha }
    EdMeshSize: TFloatSpinEdit;
    CkQuadratic, CkConvergence: TCheckBox;
    LbMeshInfo: TLabel;
    { 5 resolver }
    CbSolver: TComboBox;
    EdModes: TSpinEdit;
    EdCCX: TEdit;
    { 6 resultados }
    CbField: TComboBox;
    EdScale: TFloatSpinEdit;
    CkAnimate, CkDeformed: TCheckBox;
    LbSummary: TLabel;
    BtExportCSV, BtExportVTK: TSuiteButton;
    { 7 sistema }
    Runtime: TSimulationRuntime;
    RuntimeTimer: TTimer;
    LbRuntime: TLabel;
    { 8 maquina }
    Machine: TMachineRuntime;
    EdTarget: array[0..2] of TFloatSpinEdit;
    EdFeed: TFloatSpinEdit;
    CbFault, CbFaultAxis: TComboBox;
    LbMachine: TLabel;
    { 9 circuito }
    MmNetlist: TMemo;
    Station: TBoardStation;       { placa do MakePCB/LaserPCB com o programa rodando }
    { 10 ambiente }
    Scenario: TSimulationScenario;
    CbEnv: TComboBox;
    EdFlow, EdArea, EdVolume, EdCd, EdMass, EdAltitude: TFloatSpinEdit;
    SoundSpeed: Double;

    function Btn(AParent: TWinControl; const AText: string; X, Y, W, H: Integer;
      AIcon: TSuiteIconKind; Handler: TNotifyEvent): TSuiteButton;
    function Lbl(AParent: TWinControl; const AText: string; X, Y, W, H: Integer): TLabel;
    function Num(AParent: TWinControl; const ACaption: string; X, Y, W: Integer;
      AMin, AMax, AValue: Double; ADec: Integer): TFloatSpinEdit;
    function Combo(AParent: TWinControl; const ACaption: string; X, Y, W: Integer): TComboBox;
    procedure BuildPages;
    procedure BuildAssemblyPage(S: TScrollBox);
    procedure BuildMaterialsPage(S: TScrollBox);
    procedure BuildLoadsPage(S: TScrollBox);
    procedure BuildMeshPage(S: TScrollBox);
    procedure BuildSolvePage(S: TScrollBox);
    procedure BuildResultsPage(S: TScrollBox);
    procedure BuildMachinePage(S: TScrollBox);
    procedure ShowStep(S: TTestStep);
    procedure SetStatus(const S: string);
    procedure RefreshAll;
    procedure RefreshTree;
    procedure RefreshPartLists;
    procedure RefreshBCList;
    procedure RefreshFaceCombo;
    procedure UpdateBCUnits;
    procedure UpdatePrimLabels;
    procedure ShowMarks(AsGlyphs: Boolean = False);
    procedure ShowResultField;
    procedure ApplySettingsFromUI;
    function SelectedPart: TPhysicsPart;
    function BCFromUI(out B: TBoundaryCondition): Boolean;
    procedure LoadProjectFile(const FN: string);
    { eventos }
    procedure NavClick(Sender: TObject);
    procedure NewClick(Sender: TObject);
    procedure OpenClick(Sender: TObject);
    procedure SaveClick(Sender: TObject);
    procedure PrimKindChange(Sender: TObject);
    procedure AddPartClick(Sender: TObject);
    procedure PartListClick(Sender: TObject);
    procedure ApplyPartClick(Sender: TObject);
    procedure DeletePartClick(Sender: TObject);
    procedure ImportAssemblyClick(Sender: TObject);
    procedure ImportAssemblyFile(const FN: string);
    procedure ImportMCADFile(const FN: string);
    procedure ApplyMCADColors;
    procedure ViewHideFaceClick(Sender: TObject);
    procedure ViewHidePartClick(Sender: TObject);
    procedure ViewShowAllClick(Sender: TObject);
    procedure DetectContactsClick(Sender: TObject);
    procedure DeleteContactClick(Sender: TObject);
    procedure RefreshContacts;
    procedure MatPartListClick(Sender: TObject);
    procedure MaterialChange(Sender: TObject);
    procedure ApplyMaterialClick(Sender: TObject);
    procedure ApplyMaterialAllClick(Sender: TObject);
    procedure BCKindChange(Sender: TObject);
    procedure BCPartChange(Sender: TObject);
    procedure BCListClick(Sender: TObject);
    procedure FillLoadCombos;
    procedure BendChange(Sender: TObject);
    procedure BendClick(Sender: TObject);
    function BendingText: string;
    function HasStudy: Boolean;
    function HasSupportMoment: Boolean;
    function StudyApplies(K: TStudyChart): Boolean;
    procedure FillStudyChart(C: TPhysicsChart; K: TStudyChart);
    procedure ShowStudy;
    function StudyFile(const Base: string; K: TStudyChart): string;
    procedure SaveStudyImages(const Base: string);
    procedure StudyChange(Sender: TObject);
    procedure StudyStepClick(Sender: TObject);
    procedure StudyBigClick(Sender: TObject);
    procedure StudyCSVClick(Sender: TObject);
    procedure AddBCClick(Sender: TObject);
    procedure UpdateBCClick(Sender: TObject);
    procedure DeleteBCClick(Sender: TObject);
    procedure ViewPickFace(Sender: TObject; FaceTag: Integer; const TagName: string);
    procedure MeshClick(Sender: TObject);
    procedure SolveClick(Sender: TObject);
    function PrepareSolve(out K: TAnalysisKind): Boolean;
    procedure SolveSync;
    procedure FinishSolve(K: TAnalysisKind; Ok: Boolean);
    procedure SolveTimerTick(Sender: TObject);
    procedure SetBusy(Busy: Boolean);
    procedure BrowseCCXClick(Sender: TObject);
    procedure SaveConfig;
    procedure LoadConfig;
    procedure FieldChange(Sender: TObject);
    procedure ExportCSVClick(Sender: TObject);
    procedure ReportClick(Sender: TObject);
    function ControlPng(C: TWinControl; W, H: Integer): string;
    function BitmapPng(Bmp: TBitmap): string;
    function ChartPng(C: TPhysicsChart): string;
    procedure DocPictures(D: TStudyDoc);
    procedure DocCharts(D: TStudyDoc);
    function InputLabel(Index: Integer): string;
    procedure DocInputs(D: TStudyDoc);
    procedure DocResult(D: TStudyDoc);
    procedure DocConclusions(D: TStudyDoc);
    function HasDocument: Boolean;
    procedure ExportVTKClick(Sender: TObject);
    procedure ViewFitClick(Sender: TObject);
    procedure ViewDirClick(Sender: TObject);
    procedure ViewTurnClick(Sender: TObject);
    procedure PlaceClick(Sender: TObject);
    procedure SetPlaceMode(AMode: Integer);
    procedure PlaceAt(FaceTag: Integer; const TagName: string);
    procedure UpdateViewHelp;
    procedure RuntimeStartClick(Sender: TObject);
    procedure RuntimePauseClick(Sender: TObject);
    procedure RuntimeStopClick(Sender: TObject);
    procedure RuntimeTick(Sender: TObject);
    procedure ChartCSVClick(Sender: TObject);
    procedure MachineCreateClick(Sender: TObject);
    procedure MachineMoveClick(Sender: TObject);
    procedure MachineFaultClick(Sender: TObject);
    procedure MachineHomeClick(Sender: TObject);
    procedure MachineClearFaultsClick(Sender: TObject);
    procedure RuntimeToFEMClick(Sender: TObject);
    procedure CircuitSolveClick(Sender: TObject);
    procedure BoardStatus(const S: string);
    procedure OpenBoardFile(const FN: string);
    procedure EnvChange(Sender: TObject);
    procedure EstimateClick(Sender: TObject);
    procedure AssemblyFlotationClick(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure CaptureTick(Sender: TObject);
    procedure HeaderResize(Sender: TObject);
    procedure FooterResize(Sender: TObject);
    procedure SetBadge(const ACaption: string; AColor: TColor);
  public
    procedure ApplySuiteContext(const Ctx: TSuiteContext);
    { abre um teste novo, como o botao Iniciar do assistente }
    procedure StartTest(Kind: TTestKind; ADate: TDateTime; const Desc: string; Files: TStrings; Example: Boolean);
    { documento completo do estudo; quem chama libera }
    function BuildDocument: TStudyDoc;
    procedure SaveReport(const FN: string);
    procedure SaveTo(const FN: string);
    property BoardStation: TBoardStation read Station;
    property TestKind: TTestKind read FKind;
    property Step: TTestStep read FStep;
    property Steps: TTestSteps read FSteps;
    property ResultText: string read FResultText;
    { so para testes: resposta da IA de mentira, destino sem perguntar e acesso a janela }
    property DocAsk: TDocAsk read FDocAsk write FDocAsk;
    property DocTarget: string read FDocTarget write FDocTarget;
    property OnDocDialog: TNotifyEvent read FOnDocDialog write FOnDocDialog;
    property Solving: TSolveThread read SolveThread;
    property Project: TPhysicsProject read P;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  end;

implementation

const
  DEMO_NETLIST =
    '* Filtro RC com degrau de 10 V'#13#10 +
    'V1 in 0 10'#13#10 +
    'R1 in out 1k'#13#10 +
    'C1 out 0 1u'#13#10 +
    '.tran 10u 5m'#13#10 +
    '.probe in out'#13#10;
  DEMO_GCODE =
    '; Bolsao de 60 x 40 mm, 2 mm de fundo'#13#10 +
    'G21 G90'#13#10'M3 S10000'#13#10'G0 X10 Y10 Z5'#13#10'G1 Z-2 F300'#13#10'G1 X70 F900'#13#10'G1 Y50'#13#10'G1 X10'#13#10'G1 Y10'#13#10 +
    'G0 Z5'#13#10'G0 X40 Y20'#13#10'G1 Z-2 F300'#13#10'G2 X40 Y40 I0 J10 F900'#13#10'G2 X40 Y20 I0 J-10'#13#10'G0 Z5'#13#10'G0 X0 Y0'#13#10'M5'#13#10;

function StepIcon(S: TTestStep): TSuiteIconKind;
begin
  case S of
    tsData: Result := sikFile;
    tsParts: Result := sikAssembly;
    tsContacts: Result := sikCopy;
    tsMaterial, tsLifeMaterial: Result := sikLayers;
    tsLoads, tsLifeLoads: Result := sikTarget;
    tsMesh: Result := sikPolygon;
    tsSolve, tsTunnel, tsMotorRun, tsBoardRun: Result := sikPlay;
    tsResults, tsNetResult, tsAxisResult: Result := sikEye;
    tsLifeResult: Result := sikGauge;
    tsFluid: Result := sikThermo;
    tsBody, tsFloat: Result := sikPulse;
    tsMotor, tsAxisMotor: Result := sikPower;
    tsAxes, tsAxisLoad, tsAxisMove: Result := sikCNC;
    tsProgram, tsNetlist: Result := sikTerminal;
    tsProgramCheck, tsBoardCheck: Result := sikSearch;
    tsMachine: Result := sikFlame;
    tsBoardFile: Result := sikPCB;
    else Result := sikChevron;
  end;
end;

{ ---------------- construcao ---------------- }

function TMultiPhysicsForm.Btn(AParent: TWinControl; const AText: string; X, Y, W, H: Integer;
  AIcon: TSuiteIconKind; Handler: TNotifyEvent): TSuiteButton;
begin
  Result := TSuiteButton.Create(Self);
  Result.Parent := AParent;
  Result.SetBounds(X, Y, W, H);
  Result.Caption := AText;
  Result.SetLook(sbsSoft, clSuitePrimary, AIcon);
  Result.OnClick := Handler;
end;

function TMultiPhysicsForm.Lbl(AParent: TWinControl; const AText: string; X, Y, W, H: Integer): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := AParent;
  Result.AutoSize := False;
  Result.WordWrap := True;
  Result.SetBounds(X, Y, W, H);
  Result.Caption := AText;
  Result.Font.Color := clSuiteMuted;
end;

function TMultiPhysicsForm.Num(AParent: TWinControl; const ACaption: string; X, Y, W: Integer;
  AMin, AMax, AValue: Double; ADec: Integer): TFloatSpinEdit;
begin
  { campos em duas colunas (140 px): o rotulo nao invade a coluna vizinha }
  if ACaption <> '' then Lbl(AParent, ACaption, X, Y, IfThen(W <= 140, W + 8, Max(W + 40, 306 - X)), 18).BringToFront;
  Result := TFloatSpinEdit.Create(Self);
  Result.Parent := AParent;
  Result.SetBounds(X, Y + 19, W, 26);
  Result.MinValue := AMin;
  Result.MaxValue := AMax;
  Result.DecimalPlaces := ADec;
  Result.Value := AValue;
end;

function TMultiPhysicsForm.Combo(AParent: TWinControl; const ACaption: string; X, Y, W: Integer): TComboBox;
begin
  if ACaption <> '' then Lbl(AParent, ACaption, X, Y, W, 18);
  Result := TComboBox.Create(Self);
  Result.Parent := AParent;
  Result.SetBounds(X, Y + 19, W, 26);
  Result.Style := csDropDownList;
end;

constructor TMultiPhysicsForm.Create(AOwner: TComponent);
var
  I, X: Integer;
  B: TSuiteButton;
begin
  inherited CreateNew(AOwner, 1);
  Caption := 'MultiPhysics • MultiSuite';
  { Reserva espaço para a moldura e a barra de título; não corta a página
    direita nem o seletor de idioma em 1024x768. Mantém o tamanho ideal em
    monitores maiores. }
  Width := Min(1360, Max(1, Screen.WorkAreaWidth - 24));
  Height := Min(880, Max(1, Screen.WorkAreaHeight - 32));
  Constraints.MinWidth := Min(980, Width);
  Constraints.MinHeight := Min(670, Height);
  Position := poScreenCenter;
  Font.Name := SUITE_FONT; Font.Size := 10;
  Color := clSuiteSurface;
  KeyPreview := True;
  OnCloseQuery := @FormCloseQuery;
  if FileExists(ExtractFilePath(ParamStr(0)) + 'multiphysics.ico') then
    Icon.LoadFromFile(ExtractFilePath(ParamStr(0)) + 'multiphysics.ico');

  P := TPhysicsProject.Create;
  History := TPhysicsHistory.Create;
  HistoryLoading := True;
  STLPreview := TFEMMesh.Create;
  ManagerTimer := TTimer.Create(Self);
  ManagerTimer.Enabled := False;
  ManagerTimer.Interval := 200;
  ManagerTimer.OnTimer := @ManagerTick;
  OnKeyDown := @FormKeyDown;
  Run := TAnalysisRun.Create(P);
  Runtime := TSimulationRuntime.Create;
  Machine := TMachineRuntime.Create;
  Scenario := MarineScenario;
  RuntimeTimer := TTimer.Create(Self);
  RuntimeTimer.Enabled := False;
  RuntimeTimer.Interval := 30;
  RuntimeTimer.OnTimer := @RuntimeTick;
  FUpdating := True;

  Header := TSuiteHeader.Create(Self);
  Header.Parent := Self;
  Header.Align := alTop;
  Header.Height := 72;
  Header.Setup('MultiPhysics', 'Testes por simulação: peças, ar e água, máquinas e eletrônica', sikPhysics);
  Badge := TSuiteBadge.Create(Self);
  Badge.Name := 'ResultBadge';
  Badge.Parent := Header;
  Badge.SetBounds(Header.ClientWidth - 330, 22, 300, 28);
  Header.OnResize := @HeaderResize;
  SetBadge('Sem resultado', clSuiteFaint);

  Footer := TPanel.Create(Self);
  Footer.Parent := Self;
  Footer.Align := alBottom;
  Footer.Height := 58;
  Footer.BevelOuter := bvNone;
  Footer.Color := clSuiteCard;
  StatusLabel := Lbl(Footer, 'Pronto.', 18, 8, 760, 22);
  StatusLabel.Name := 'StatusLine'; StatusLabel.Caption := 'Pronto.';
  StatusLabel.Font.Color := clSuiteText;
  StatusLabel.Font.Style := [fsBold];
  InfoLabel := Lbl(Footer, '', 18, 30, 760, 22);
  InfoLabel.Name := 'DocumentInfo';
  NextBtn := Btn(Footer, 'Avançar', 0, 11, 150, 36, sikArrowRight, @NextClick);
  NextBtn.Name := 'TestNext';
  NextBtn.Caption := 'Avançar';
  NextBtn.Anchors := [akTop, akRight];
  NextBtn.Left := Footer.ClientWidth - 166;
  NextBtn.SetLook(sbsSolid, clSuitePrimary, sikArrowRight);
  BackBtn := Btn(Footer, 'Voltar', 0, 11, 110, 36, sikArrowLeft, @BackClick);
  BackBtn.Name := 'TestBack';
  BackBtn.Caption := 'Voltar';
  BackBtn.Anchors := [akTop, akRight];
  BackBtn.Left := Footer.ClientWidth - 284;
  Footer.OnResize := @FooterResize;
  FooterResize(nil);
  SolveTimer := TTimer.Create(Self);
  SolveTimer.Enabled := False;
  SolveTimer.Interval := 200;
  SolveTimer.OnTimer := @SolveTimerTick;

  Toolbar := TPanel.Create(Self);
  Toolbar.Parent := Self;
  Toolbar.Align := alTop;
  Toolbar.Top := 100;
  Toolbar.Height := 46;
  Toolbar.BevelOuter := bvNone;
  Toolbar.Color := clSuiteCard;
  Btn(Toolbar, 'Novo teste', 12, 7, 116, 32, sikNew, @NewClick);
  Btn(Toolbar, 'Abrir', 134, 7, 84, 32, sikFolder, @OpenClick);
  Btn(Toolbar, 'Salvar', 224, 7, 88, 32, sikSave, @SaveClick);
  UndoButton := Btn(Toolbar, 'Desfazer', 326, 7, 128, 32, sikUndo, @UndoClick);
  RedoButton := Btn(Toolbar, 'Refazer', 460, 7, 120, 32, sikRedo, @RedoClick);
  Btn(Toolbar, 'Documento', 586, 7, 120, 32, sikFile, @ReportClick);

  Sidebar := TPanel.Create(Self);
  Sidebar.Parent := Self;
  Sidebar.Align := alLeft;
  Sidebar.Width := 236;
  Sidebar.BevelOuter := bvNone;
  Sidebar.Color := clSuiteCard;
  LbTest := Lbl(Sidebar, '', 14, 10, 210, 22);
  LbTest.Font.Style := [fsBold];
  LbTest.Font.Size := 12;
  LbTest.Font.Color := clSuiteText;
  LbTestDate := Lbl(Sidebar, '', 14, 34, 210, 18);
  for I := 0 to MAX_STEPS - 1 do
  begin
    Nav[I] := Btn(Sidebar, '', 12, 60 + I * 37, 212, 32, sikChevron, @NavClick);
    Nav[I].Tag := I;
    Nav[I].Name := 'TestStep' + IntToStr(I);
    Nav[I].Caption := '';
  end;
  Tree := TTreeView.Create(Self);
  Tree.Parent := Sidebar;
  Tree.SetBounds(12, 360, 212, 200);
  Tree.Anchors := [akLeft, akTop, akRight];
  Tree.ReadOnly := True;
  Tree.BorderStyle := bsNone;
  Tree.Color := SuiteRGB(248, 250, 252);

  Pages := TPageControl.Create(Self);
  Pages.Parent := Self;
  Pages.Align := alRight;
  Pages.Width := 340;
  Pages.ShowTabs := False;

  Work := TPanel.Create(Self);
  Work.Parent := Self;
  Work.Align := alClient;
  Work.BevelOuter := bvNone;
  Work.Color := clSuiteSurface;
  ViewBar := TPanel.Create(Self);
  ViewBar.Parent := Work;
  ViewBar.Align := alTop;
  ViewBar.Height := 84;
  ViewBar.BevelOuter := bvNone;
  ViewBar.Color := clSuiteSurface;
  Btn(ViewBar, 'Ajustar', 10, 7, 92, 32, sikFit, @ViewFitClick);
  X := 106;
  for I := 0 to High(VIEW_DIRS) do
  begin
    B := Btn(ViewBar, VIEW_DIRS[I].Caption, X, 7, VIEW_DIRS[I].W, 32, VIEW_DIRS[I].Icon, @ViewDirClick);
    B.Name := 'ViewDir' + IntToStr(I);
    B.Tag := I;
    Inc(X, VIEW_DIRS[I].W + 4);
  end;
  { giro por botao, para quem nao usa o mouse }
  for I := 0 to 3 do
  begin
    B := Btn(ViewBar, '', 10 + I * 42, 45, 38, 32, TURN_ICON[I], @ViewTurnClick);
    B.Name := 'ViewTurn' + IntToStr(I);
    B.Caption := '';
    B.Hint := 'Girar a peça'; B.ShowHint := True;
    B.Tag := I;
  end;
  Btn(ViewBar, 'Ocultar face', 186, 45, 120, 32, sikEye, @ViewHideFaceClick);
  Btn(ViewBar, 'Ocultar peça', 310, 45, 122, 32, sikEye, @ViewHidePartClick);
  Btn(ViewBar, 'Mostrar tudo', 436, 45, 122, 32, sikFit, @ViewShowAllClick);

  Log := TMemo.Create(Self);
  Log.Name := 'SimulationLog';
  Log.Parent := Work;
  Log.Align := alBottom;
  Log.Height := 150;
  Log.ScrollBars := ssAutoVertical;
  Log.ReadOnly := True;
  Log.Font.Name := 'Consolas';
  Log.Font.Size := 9;
  Log.BorderStyle := bsNone;
  LogSplit := TSplitter.Create(Self);
  LogSplit.Name := 'SimulationLogSplit';
  LogSplit.Parent := Work;
  LogSplit.Align := alBottom;
  LogSplit.Height := 5;

  View := TPhysicsView3D.Create(Self);
  View.Name := 'MainView';
  View.Parent := Work;
  View.Align := alClient;
  View.OnPickFace := @ViewPickFace;
  StudyBar := TPanel.Create(Self);
  StudyBar.Name := 'StudyBar'; StudyBar.Caption := '';
  StudyBar.Parent := Work;
  StudyBar.Align := alTop;
  StudyBar.Height := 42;
  StudyBar.BevelOuter := bvNone;
  StudyBar.Color := clSuiteSurface;
  StudyBar.Visible := False;
  with Lbl(StudyBar, 'Gráfico do ensaio', 12, 12, 126, 20) do
  begin
    Font.Style := [fsBold];
    Font.Color := clSuiteText;
  end;
  CbStudy := TComboBox.Create(Self);
  CbStudy.Name := 'StudyChart';
  CbStudy.Parent := StudyBar;
  CbStudy.Style := csDropDownList;
  CbStudy.DropDownCount := 12;
  CbStudy.SetBounds(146, 9, 250, 26);
  CbStudy.OnChange := @StudyChange;
  with Btn(StudyBar, '', 402, 5, 38, 32, sikArrowLeft, @StudyStepClick) do begin Name := 'StudyPrev'; Caption := ''; Tag := -1; end;
  with Btn(StudyBar, '', 444, 5, 38, 32, sikArrowRight, @StudyStepClick) do begin Name := 'StudyNext'; Caption := ''; Tag := 1; end;
  BtStudyBig := Btn(StudyBar, 'Ampliar', 490, 5, 108, 32, sikFit, @StudyBigClick);
  BtStudyBig.Name := 'StudyBig'; BtStudyBig.Caption := 'Ampliar';
  Btn(StudyBar, 'Exportar CSV', 602, 5, 128, 32, sikExport, @StudyCSVClick);

  Chart := TPhysicsChart.Create(Self);
  Chart.Name := 'MainChart';
  Chart.Parent := Work;
  Chart.Align := alClient;
  Chart.Visible := False;
  AxisChart := TVirtualAxisChart.Create(Self);
  AxisChart.Name := 'VirtualAxisChart'; AxisChart.Parent := Work; AxisChart.Align := alClient; AxisChart.Visible := False;
  AxisSketch := TPaintBox.Create(Self); AxisSketch.Parent := Work; AxisSketch.Align := alClient;
  AxisSketch.Visible := False; AxisSketch.OnPaint := @AxisSketchPaint;
  BuildPages;      { o teste de placa monta o desenho dentro de Work }

  Wizard := TTestWizard.Create(Self);
  Wizard.Parent := Self;
  Wizard.Align := alClient;
  Wizard.BoardExample := BoardExampleFile <> '';
  Wizard.OnStart := @WizardStart;
  Wizard.OnOpen := @WizardOpen;
  Wizard.OnCancel := @WizardCancel;
  Header.OnLangChange := @LangChange;
  DefaultInputs := TStringList.Create;
  FUpdating := False;
  CollectInputs(DefaultInputs);
  FillBCKinds;
  LoadConfig;
  RefreshAll;
  ShowWizard(True);

  { multiphysics.exe --capture=<tipo de teste> arquivo.png: abre o exemplo do
    tipo, vai ate o resultado, salva a imagem da janela e sai }
  if Application.HasOption('capture') then
    with TTimer.Create(Self) do
    begin
      Interval := 400;
      OnTimer := @CaptureTick;
      Enabled := True;
    end;

  HistoryLoading := False;
  ResetHistory;
  ApplySuiteContext(ReadSuiteContext);
  { Header.OnLangChange desativa a tradução automática do cabeçalho. }
  LangChange(nil);
end;

procedure TMultiPhysicsForm.ApplySuiteContext(const Ctx: TSuiteContext);
var
  L: TStringList;
  Ext: string;
begin
  L := TStringList.Create;
  try
    if (Ctx.FileName <> '') and FileExists(Ctx.FileName) then
    begin
      Ext := LowerCase(ExtractFileExt(Ctx.FileName));
      if Ext = MPHYS_EXT then LoadProjectFile(Ctx.FileName)
      else if IsBoardFile(Ctx.FileName) or IsFirmwareFile(Ctx.FileName) then OpenBoardFile(Ctx.FileName)
      else if Ext = '.stl' then InspectSTLFile(Ctx.FileName)
      else if (Ext = '.massembly') or (Ext = '.mcad') then
      begin
        { a montagem e a peca servem a varios testes: falta escolher qual }
        L.Add(Ctx.FileName);
        ShowWizard(True);
        Wizard.ShowKinds(L);
      end
      else SetStatus('Formato de arquivo não suportado: ' + Ext);
    end
    else if Ctx.NewFileName <> '' then
    begin
      if FileExists(Ctx.NewFileName) then
        SetStatus('O destino já existe. Abra o arquivo para evitar sobrescrever.')
      else if SameText(ExtractFileExt(Ctx.NewFileName), MPHYS_EXT) then
      begin
        try
          SuiteTaskInputs(Ctx.TaskFile, ['.massembly'], L);
          if L.Count > 1 then
          begin
            Log.Lines.Add('Mais de uma montagem de entrada; escolha a correta no assistente.');
            end;
        except
          on E: Exception do Log.Lines.Add('Contexto: ' + E.Message);
        end;
        NewDestination := Ctx.NewFileName;
        P.FileName := NewDestination;
        P.Name := ChangeFileExt(ExtractFileName(NewDestination), '');
        RefreshAll;
        ResetHistory;
        SavedState := '';
        ShowWizard(True);
        if L.Count = 1 then Wizard.ShowKinds(L) else Wizard.ShowKinds;
        SetStatus('Teste novo: ' + NewDestination + '. Salve para criar o arquivo.');
      end
      else SetStatus('Teste novo exige extensão .mphys');
    end
    else if Ctx.FileName <> '' then SetStatus('Arquivo não encontrado: ' + Ctx.FileName);
  finally
    L.Free;
  end;
  if Ctx.ProjectRoot <> '' then Log.Lines.Add('Projeto da suíte: ' + Ctx.ProjectRoot);
  if Ctx.TaskFile <> '' then Log.Lines.Add('Tarefa da suíte: ' + Ctx.TaskFile);
end;

destructor TMultiPhysicsForm.Destroy;
begin
  if SolveThread <> nil then
  begin
    FEMCancelRequested := True;
    if CFD <> nil then CFD.CancelRequested := True;
    SolveThread.Terminate;
    SolveThread.WaitFor;
    FreeAndNil(SolveThread);
  end;
  CFD.Free;
  RuntimeTimer.Enabled := False;
  ManagerTimer.Enabled := False;
  // FormCloseQuery impede fechar enquanto o gerenciador instala.
  ManagerProcess.Free;
  View.SetMesh(nil);
  STLPreview.Free;
  History.Free;
  DefaultInputs.Free;
  Machine.Free;
  Runtime.Free;
  Run.Free;
  P.Free;
  inherited Destroy;
end;

procedure TMultiPhysicsForm.BuildPages;
var
  St: TTestStep;
  Page: TTabSheet;
  S: TScrollBox;
begin
  for St := Low(TTestStep) to High(TTestStep) do
  begin
    Page := TTabSheet.Create(Self);
    Page.PageControl := Pages;
    S := TScrollBox.Create(Self);
    S.Parent := Page;
    S.Align := alClient;
    S.BorderStyle := bsNone;
    S.Color := clSuiteCard;
    S.HorzScrollBar.Visible := False;
    Boxes[St] := S;
    Titles[St] := Lbl(S, StepTitle(tkStatic, St), 16, 12, 290, 26);
    Titles[St].Font.Style := [fsBold];
    Titles[St].Font.Color := clSuiteText;
    Titles[St].Font.Size := 12;
  end;
  BuildDataPage(Boxes[tsData]);
  BuildAssemblyPage(Boxes[tsParts]);
  BuildContactsPage(Boxes[tsContacts]);
  BuildMaterialsPage(Boxes[tsMaterial]);
  BuildLoadsPage(Boxes[tsLoads]);
  BuildMeshPage(Boxes[tsMesh]);
  BuildSolvePage(Boxes[tsSolve]);
  BuildResultsPage(Boxes[tsResults]);
  BuildLifePages;
  BuildFluidPage(Boxes[tsFluid]);
  BuildTunnelPage(Boxes[tsTunnel]);
  BuildBodyPage(Boxes[tsBody]);
  BuildFloatPage(Boxes[tsFloat]);
  BuildMotorPages;
  BuildCNCPages;
  BuildMachinePage(Boxes[tsMachine]);
  Station := TBoardStation.CreateStation(Self, Boxes[tsBoardFile], Boxes[tsBoardCheck], Boxes[tsBoardRun], Work, 44);
  Station.OnStatus := @BoardStatus;
  Reg(tsBoardFile, 'board_supply_v', TControl(Station.FindComponent('BoardSupply')));
  Reg(tsBoardFile, 'board_net_plus', TControl(Station.FindComponent('BoardPlus')));
  Reg(tsBoardFile, 'board_net_minus', TControl(Station.FindComponent('BoardMinus')));
  BuildNetPages;
  BuildAxisPages;
  { Todas as páginas são criadas uma vez, inclusive as ainda ocultas. }
  SuiteTranslateForm(Self);
end;

procedure TMultiPhysicsForm.ResetHistory;
begin
  History.Reset(P.ToJSON(False));
  UndoButton.Enabled := False;
  RedoButton.Enabled := False;
  MarkSaved;
  RefreshTree;
end;

procedure TMultiPhysicsForm.RecordHistory;
begin
  if HistoryLoading or FUpdating or (History = nil) then Exit;
  if History.Push(P.ToJSON(False)) then
  begin
    HasResult := False;
    HasCFD := False;
    if View <> nil then
    begin
      View.ClearScalar;
      View.ClearDisplacement;
      SetBadge('Sem resultado', clSuiteFaint);
    end;
  end;
  UndoButton.Enabled := History.CanUndo;
  RedoButton.Enabled := History.CanRedo;
end;

procedure TMultiPhysicsForm.SettingsChange(Sender: TObject);
begin
  if FUpdating or HistoryLoading then Exit;
  if (Run.Mesh.FaceCount > 0) and (P.PartCount > 0) and (Length(P.Part(0).Primitives) = 0) then
  begin
    View.SetMesh(Run.Mesh);
    ApplyMCADColors;
    View.Message := '';
    ShowMarks;
    LbMeshInfo.Caption := Format(SuiteTr('%d nós, %d faces de contorno (MultiCAD)'),
      [Run.Mesh.NodeCount, Run.Mesh.FaceCount]);
    if Sender <> nil then SetStatus(SuiteTr('Malha MultiCAD pronta.'));
    Exit;
  end;
  ApplySettingsFromUI;
  P.Modified := True;
  RecordHistory;
end;

procedure TMultiPhysicsForm.RestoreHistory(const State: string);
begin
  if State = '' then Exit;
  HistoryLoading := True;
  try
    View.SetMesh(nil);
    ReplaceModel(State);
    Run.Mesh.Clear;
    HasResult := False;
    HasCFD := False;
    SetBadge('Sem resultado', clSuiteFaint);
    RefreshAll;
  finally
    HistoryLoading := False;
  end;
  UndoButton.Enabled := History.CanUndo;
  RedoButton.Enabled := History.CanRedo;
  RefreshTree;
  SetStatus('Estado restaurado. Gere a malha novamente antes de resolver.');
end;

procedure TMultiPhysicsForm.UndoClick(Sender: TObject);
begin
  if (SolveThread <> nil) or (ManagerProcess <> nil) or RuntimeTimer.Enabled then Exit;
  RestoreHistory(History.Undo);
end;

procedure TMultiPhysicsForm.RedoClick(Sender: TObject);
begin
  if (SolveThread <> nil) or (ManagerProcess <> nil) or RuntimeTimer.Enabled then Exit;
  RestoreHistory(History.Redo);
end;

procedure TMultiPhysicsForm.FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if not (ssCtrl in Shift) then Exit;
  { Editores de texto preservam o proprio Ctrl+Z. Os botoes sempre editam o projeto. }
  if (ActiveControl is TCustomEdit) or (ActiveControl is TCustomMemo) then Exit;
  if Key = VK_Z then
  begin
    if ssShift in Shift then RedoClick(nil) else UndoClick(nil);
    Key := 0;
  end
  else if Key = VK_Y then begin RedoClick(nil); Key := 0; end;
end;

procedure TMultiPhysicsForm.InspectSTLClick(Sender: TObject);
var
  D: TOpenDialog;
begin
  if (SolveThread <> nil) or (ManagerProcess <> nil) then Exit;
  D := TOpenDialog.Create(Self);
  try
    D.Filter := 'Superfície STL (*.stl)|*.stl';
    if D.Execute then InspectSTLFile(D.FileName);
  finally
    D.Free;
  end;
end;

procedure TMultiPhysicsForm.InspectSTLFile(const FN: string);
var
  R: TSTLInspection;
  DensityText, Summary: string;
  Density: Double;
begin
  { inspecao avulsa: mostra so a vista, sem etapas }
  if FKind = tkNone then
  begin
    ShowWizard(False);
    Sidebar.Visible := False; Pages.Visible := False;
    NextBtn.Visible := False; BackBtn.Visible := False;
    Station.Center.Visible := False;
    ViewBar.Visible := True;
  end;
  HasResult := False;
  View.SetMesh(nil);
  try
    R := InspectSTL(FN, STLPreview);
    View.SetMesh(STLPreview);
    View.FitView;
    View.Message := 'STL em mm: inspeção geométrica, sem elementos FEM';
    Chart.Visible := False;
    View.Visible := True;
    Summary := Format('%d triângulos. ', [R.Triangles]) + R.Message;
    if R.Closed then
    begin
      Summary := Summary + Format(' Volume: %.6g m3.', [R.Volume]);
      DensityText := '7850';
      if InputQuery('Massa do STL', 'Densidade uniforme (kg/m3), entrada STL em mm:', DensityText) then
        if TryStrToFloat(StringReplace(Trim(DensityText), ',', '.', []), Density, InvariantFS) and (Density > 0) and not IsNan(Density) and not IsInfinite(Density) then
          Summary := Summary + Format(' Massa estimada: %.6g kg.', [R.Volume * Density]);
    end;
    Log.Lines.Add(FN + ': ' + Summary);
    SetStatus(Summary);
    SetBadge('ESTIMATIVA - inspeção STL', clSuiteFaint);
  except
    on E: Exception do
    begin
      View.SetMesh(nil);
      MessageDlg('STL inválido', E.Message, mtError, [mbOK], 0);
    end;
  end;
end;

procedure TMultiPhysicsForm.ManageCCXClick(Sender: TObject);
var
  D: TOpenDialog;
  Script, Base, Manifest, ManagerAction, ApprovedVersion: string;
  I: Integer;
begin
  if (SolveThread <> nil) or (ManagerProcess <> nil) or RuntimeTimer.Enabled then
  begin
    SetStatus('Pare a simulação antes de gerenciar o CalculiX.');
    Exit;
  end;
  if TComponent(Sender).Tag = 0 then
  begin
    EdCCX.Text := FindCCX;
    Run.CCXExe := EdCCX.Text;
    if EdCCX.Text = '' then SetStatus('CalculiX não encontrado. Instale um pacote homologado ou selecione o executável.')
    else begin SaveConfig; SetStatus('CalculiX detectado: ' + EdCCX.Text); end;
    Exit;
  end;
  {$IFNDEF WINDOWS}
  MessageDlg('CalculiX', 'O gerenciador de pacotes atual e exclusivo do Windows.', mtInformation, [mbOK], 0);
  Exit;
  {$ENDIF}
  Base := ExtractFilePath(ParamStr(0));
  Script := Base + 'solvers' + PathDelim + 'calculix_manager.ps1';
  for I := 0 to 5 do
  begin
    if FileExists(Script) then Break;
    { fora da instalacao, so dentro da copia de trabalho do projeto: um script
      qualquer numa pasta acima nao e executado }
    Script := IncludeTrailingPathDelimiter(Base) + 'installer' + PathDelim + 'windows' + PathDelim + 'calculix_manager.ps1';
    if FileExists(Script) and FileExists(IncludeTrailingPathDelimiter(Base) + 'multiphysics/src/app/multiphysics_main.pas') then Break;
    Script := '';
    Base := ExtractFileDir(ExcludeTrailingPathDelimiter(Base));
  end;
  if not FileExists(Script) then
  begin
    SetStatus('Gerenciador CalculiX não encontrado nesta instalação.');
    Exit;
  end;
  Manifest := ''; ApprovedVersion := '';
  if TComponent(Sender).Tag = 1 then
  begin
    ApprovedVersion := ApprovedCCXVersion(ExtractFilePath(Script) + 'calculix_catalog.json');
    if ApprovedVersion = '' then
    begin
      D := TOpenDialog.Create(Self);
      try
        D.Title := 'Manifesto CalculiX homologado (versão, URL, SHA256, executable, licenseFile)';
        D.Filter := 'Manifesto JSON (*.json)|*.json';
        if not D.Execute then Exit;
        Manifest := D.FileName;
      finally
        D.Free;
      end;
    end;
    ManagerAction := 'Install';
  end
  else ManagerAction := 'Rollback';
  if MessageDlg('CalculiX', 'Executar ' + ManagerAction + ' ' + ApprovedVersion + '? O pacote será testado antes de ativar. ' +
    'A versão atual será preservada em caso de falha.', mtConfirmation, [mbYes, mbNo], 0) <> mrYes then Exit;
  ManagerProcess := TProcess.Create(nil);
  try
    ManagerProcess.Executable := GetEnvironmentVariable('WINDIR') + '\System32\WindowsPowerShell\v1.0\powershell.exe';
    ManagerProcess.Parameters.Add('-NoProfile');
    ManagerProcess.Parameters.Add('-NonInteractive');
    ManagerProcess.Parameters.Add('-ExecutionPolicy'); ManagerProcess.Parameters.Add('Bypass');
    ManagerProcess.Parameters.Add('-File'); ManagerProcess.Parameters.Add(Script);
    ManagerProcess.Parameters.Add('-Action'); ManagerProcess.Parameters.Add(ManagerAction);
    if Manifest <> '' then
    begin
      ManagerProcess.Parameters.Add('-ManifestPath'); ManagerProcess.Parameters.Add(Manifest);
    end;
    if ApprovedVersion <> '' then
    begin
      ManagerProcess.Parameters.Add('-Version'); ManagerProcess.Parameters.Add(ApprovedVersion);
    end;
    ManagerProcess.Options := [poUsePipes, poStderrToOutPut, poNoConsole];
    ManagerProcess.Execute;
    ManagerOutput := '';
    ManagerTimer.Enabled := True;
    Sidebar.Enabled := False;
    Pages.Enabled := False;
    NextBtn.Enabled := False;
    SetStatus('Gerenciando CalculiX. Download e benchmark em segundo plano...');
  except
    on E: Exception do
    begin
      FreeAndNil(ManagerProcess);
      MessageDlg('CalculiX', E.Message, mtError, [mbOK], 0);
    end;
  end;
end;

procedure TMultiPhysicsForm.ManagerTick(Sender: TObject);
var
  Buf: array[0..4095] of Char;
  N, Code: Integer;
  Chunk: string;
begin
  if ManagerProcess = nil then Exit;
  while ManagerProcess.Output.NumBytesAvailable > 0 do
  begin
    N := ManagerProcess.Output.Read(Buf, SizeOf(Buf));
    SetString(Chunk, PChar(@Buf[0]), N);
    if Length(ManagerOutput) < 1024 * 1024 then ManagerOutput := ManagerOutput + Chunk;
  end;
  if ManagerProcess.Running then Exit;
  Code := ManagerProcess.ExitStatus;
  ManagerTimer.Enabled := False;
  FreeAndNil(ManagerProcess);
  Sidebar.Enabled := True; Pages.Enabled := True; NextBtn.Enabled := True;
  Log.Lines.Add(ManagerOutput);
  if Code = 0 then
  begin
    EdCCX.Text := FindCCX;
    Run.CCXExe := EdCCX.Text;
    SaveConfig;
    SetStatus('CalculiX verificado. Caminho: ' + EdCCX.Text);
  end
  else SetStatus('Falha ao gerenciar CalculiX. Veja o log; a versão ativa foi preservada.');
end;

procedure TMultiPhysicsForm.BuildDataPage(S: TScrollBox);
begin
  Lbl(S, 'Nome', 16, 44, 290, 18);
  EdProjectName := TEdit.Create(Self);
  EdProjectName.Parent := S;
  EdProjectName.SetBounds(16, 63, 290, 26);
  EdProjectName.OnChange := @TestDataChange;
  Lbl(S, 'Tipo de teste', 16, 98, 290, 18);
  LbKind := Lbl(S, '', 16, 117, 290, 56);
  LbKind.Font.Color := clSuiteText;
  Lbl(S, 'Data do teste', 16, 178, 290, 18);
  EdTestDate := TDateEdit.Create(Self);
  EdTestDate.Name := 'TestDateEdit';
  EdTestDate.Parent := S;
  EdTestDate.SetBounds(16, 197, 140, 26);
  EdTestDate.OnChange := @TestDataChange;
  Lbl(S, 'Descrição', 16, 232, 290, 18);
  MmTestDesc := TMemo.Create(Self);
  MmTestDesc.Name := 'TestDescEdit';
  MmTestDesc.Clear;
  MmTestDesc.Parent := S;
  MmTestDesc.SetBounds(16, 251, 290, 110);
  MmTestDesc.ScrollBars := ssAutoVertical;
  MmTestDesc.OnChange := @TestDataChange;
  Lbl(S, 'Arquivos usados', 16, 370, 290, 18);
  LsTestFiles := TListBox.Create(Self);
  LsTestFiles.Name := 'TestFilesList';
  LsTestFiles.Parent := S;
  LsTestFiles.SetBounds(16, 389, 290, 90);
end;

procedure TMultiPhysicsForm.BuildAssemblyPage(S: TScrollBox);
var
  I: Integer;
begin
  Btn(S, 'Importar montagem (.massembly)', 16, 44, 290, 32, sikImport, @ImportAssemblyClick);
  Lbl(S, 'NOVA PEÇA', 16, 90, 290, 18).Font.Style := [fsBold];
  CbPrimKind := Combo(S, 'Forma', 16, 110, 180);
  CbPrimKind.Items.CommaText := '"Caixa","Cilindro","Tubo","Perfil L"';
  CbPrimKind.ItemIndex := 0;
  CbPrimKind.OnChange := @PrimKindChange;
  CbAxis := Combo(S, 'Eixo', 206, 110, 100);
  CbAxis.Items.CommaText := 'x,y,z';
  CbAxis.ItemIndex := 2;
  for I := 0 to 3 do
  begin
    LbDim[I] := Lbl(S, '', 16 + (I mod 2) * 150, 162 + (I div 2) * 50, 140, 18);
    EdDim[I] := Num(S, '', 16 + (I mod 2) * 150, 162 + (I div 2) * 50, 140, 0.01, 100000, 10, 2);
  end;
  Lbl(S, 'ID da peça', 16, 264, 140, 18);
  EdPartID := TEdit.Create(Self);
  EdPartID.Name := 'PartIDEdit';
  EdPartID.Text := '';
  EdPartID.Parent := S;
  EdPartID.SetBounds(16, 283, 140, 26);
  Btn(S, 'Adicionar peça', 166, 280, 140, 32, sikNew, @AddPartClick);
  Lbl(S, 'PEÇAS', 16, 326, 290, 18).Font.Style := [fsBold];
  LbParts := TListBox.Create(Self);
  LbParts.Parent := S;
  LbParts.SetBounds(16, 346, 290, 100);
  LbParts.OnClick := @PartListClick;
  for I := 0 to 2 do
  begin
    EdPos[I] := Num(S, 'Pos. ' + Chr(Ord('X') + I) + ' (mm)', 16 + I * 98, 454, 90, -1e6, 1e6, 0, 2);
    EdRot[I] := Num(S, 'Giro ' + Chr(Ord('X') + I) + ' (graus)', 16 + I * 98, 504, 90, -360, 360, 0, 1);
  end;
  CkSuppressed := TCheckBox.Create(Self);
  CkSuppressed.Parent := S;
  CkSuppressed.SetBounds(16, 558, 290, 22);
  CkSuppressed.Caption := 'Suprimida (fora da análise)';
  Btn(S, 'Aplicar', 16, 586, 140, 32, sikSave, @ApplyPartClick);
  Btn(S, 'Excluir peça', 166, 586, 140, 32, sikTrash, @DeletePartClick);
  Btn(S, 'Inspecionar STL (sem FEM)', 16, 632, 290, 32, sikSearch, @InspectSTLClick);
  UpdatePrimLabels;
end;

procedure TMultiPhysicsForm.BuildContactsPage(S: TScrollBox);
begin
  Btn(S, 'Detectar contatos', 16, 44, 140, 32, sikSearch, @DetectContactsClick);
  Btn(S, 'Excluir contato', 166, 44, 140, 32, sikTrash, @DeleteContactClick);
  LbContacts := TListBox.Create(Self);
  LbContacts.Parent := S;
  LbContacts.SetBounds(16, 84, 290, 200);
  Lbl(S, 'Contato colado: as faces encostadas (ou volumes sobrepostos) das duas peças se movem juntas, ' +
    'sem atrito nem separação. Peça sem contato e sem fixação fica solta e a análise é recusada.', 16, 294, 290, 80);
end;

procedure TMultiPhysicsForm.BuildMaterialsPage(S: TScrollBox);
var
  I: Integer;
begin
  Lbl(S, 'Peça', 16, 44, 290, 18);
  LbMatParts := TListBox.Create(Self);
  LbMatParts.Parent := S;
  LbMatParts.SetBounds(16, 63, 290, 110);
  LbMatParts.OnClick := @MatPartListClick;
  CbMaterial := Combo(S, 'Material da biblioteca', 16, 182, 290);
  for I := 0 to MaterialCount - 1 do CbMaterial.Items.Add(MaterialByIndex(I).Name);
  CbMaterial.OnChange := @MaterialChange;
  EdE := Num(S, 'E (GPa)', 16, 234, 140, 0.0001, 2000, 200, 3);
  EdNu := Num(S, 'Poisson', 166, 234, 140, 0, 0.4999, 0.3, 3);
  EdRho := Num(S, 'Densidade (kg/m3)', 16, 284, 140, 0.001, 100000, 7850, 1);
  EdK := Num(S, 'Condutividade (W/m K)', 166, 284, 140, 0.0001, 10000, 50, 3);
  EdAlpha := Num(S, 'Dilatação (1e-6/K)', 16, 334, 140, 0, 1000, 12, 2);
  EdYield := Num(S, 'Escoamento (MPa)', 166, 334, 140, 0, 100000, 250, 1);
  EdUltimate := Num(S, 'Ruptura (MPa)', 16, 384, 140, 0, 100000, 400, 1);
  Lbl(S, 'Deixe 0 se não souber: a ruptura não será estimada.', 166, 386, 140, 54);
  EdUltimate.Name := 'UltimateEdit';
  Btn(S, 'Aplicar à peça', 16, 442, 140, 32, sikSave, @ApplyMaterialClick);
  Btn(S, 'Aplicar a todas', 166, 442, 140, 32, sikCopy, @ApplyMaterialAllClick);
  Lbl(S, 'Os valores podem ser ajustados depois de escolher o material; o projeto guarda as propriedades da peça.',
    16, 486, 290, 50);
end;

procedure TMultiPhysicsForm.BuildLoadsPage(S: TScrollBox);
var
  I: Integer;

  function Group(Y, H: Integer): TPanel;
  begin
    Result := TPanel.Create(Self);
    Result.Parent := S;
    Result.BevelOuter := bvNone;
    Result.Color := clSuiteCard;
    Result.Caption := '';
    Result.SetBounds(0, Y, 312, H);
  end;

  function Tick(AParent: TWinControl; const ACaption: string; X, Y, W: Integer): TCheckBox;
  begin
    Result := TCheckBox.Create(Self);
    Result.Parent := AParent;
    Result.SetBounds(X, Y, W, 22);
    Result.Caption := ACaption;
  end;

begin
  { apoio e forca onde a pessoa clicar }
  PlaceBox := Group(44, PLACE_H);
  with Lbl(PlaceBox, 'Marcar na peça', 16, 0, 290, 20) do
  begin
    Font.Style := [fsBold];
    Font.Color := clSuiteText;
  end;
  PlaceBtn[1] := Btn(PlaceBox, 'Apoio fixo', 16, 26, 104, 32, PLACE_ICON[1], @PlaceClick);
  PlaceBtn[2] := Btn(PlaceBox, 'Rolete', 124, 26, 90, 32, PLACE_ICON[2], @PlaceClick);
  PlaceBtn[3] := Btn(PlaceBox, 'Força', 218, 26, 88, 32, PLACE_ICON[3], @PlaceClick);
  for I := 1 to 3 do begin PlaceBtn[I].Tag := I; PlaceBtn[I].Name := 'Place' + IntToStr(I); end;
  CkPlaceLine := Tick(PlaceBox, 'De lado a lado da peça (não só um ponto)', 16, 66, 290);
  CkPlaceLine.Name := 'PlaceLine';
  CkPlaceLine.Checked := True;
  EdPlaceForce := Num(PlaceBox, 'Força (N)', 16, 92, 140, 0, 1e9, 100, 2);
  EdPlaceForce.Name := 'PlaceForce';
  CkPlaceRamp := Tick(PlaceBox, 'Até a ruptura', 166, 113, 140);
  CkPlaceRamp.Name := 'PlaceRamp';
  CkPlaceRamp.Checked := True;
  Lbl(PlaceBox, 'Escolha, gire a peça e clique no lugar, em qualquer face. O apoio fixo prende; o rolete só segura ' +
    'na direção da face.', 16, 144, 290, 54);

  { ensaio de flexao: monta apoios e forca de uma vez }
  BendBox := Group(44 + PLACE_H, BEND_H);
  with Lbl(BendBox, 'Ensaio de flexão', 16, 0, 290, 20) do
  begin
    Font.Style := [fsBold];
    Font.Color := clSuiteText;
  end;
  CbBend := Combo(BendBox, 'Apoios', 16, 24, 190);
  CbBend.Name := 'BendKind';
  CbBend.OnChange := @BendChange;
  LbBendCount := Lbl(BendBox, 'Quantos', 216, 24, 90, 18);
  EdBendCount := TSpinEdit.Create(Self);
  EdBendCount.Name := 'BendCount';
  EdBendCount.Parent := BendBox;
  EdBendCount.SetBounds(216, 43, 90, 26);
  EdBendCount.MinValue := 3; EdBendCount.MaxValue := 20; EdBendCount.Value := 3;
  EdBendForce := Num(BendBox, 'Força (N)', 16, 74, 140, 0, 1e9, 100, 2);
  EdBendForce.Name := 'BendForce';
  LbBendMargin := Lbl(BendBox, 'Ponta até o apoio (mm)', 166, 74, 140, 18);
  EdBendMargin := Num(BendBox, '', 166, 74, 140, 0, 1e6, 0, 2);
  EdBendMargin.Name := 'BendMargin';
  CbBendDir := Combo(BendBox, 'Sentido da força', 16, 124, 140);
  CbBendDir.Name := 'BendDir';
  EdBendPos := Num(BendBox, 'Posição da força (mm)', 166, 124, 140, 0, 1e6, 0, 2);
  EdBendPos.Name := 'BendPos';
  CkBendAuto := Tick(BendBox, 'Força onde a peça mais flete', 16, 174, 290);
  CkBendAuto.Name := 'BendAuto';
  CkBendAuto.Checked := True;
  CkBendAuto.OnChange := @BendChange;
  CkBendRamp := Tick(BendBox, 'Força variável: mostra a força de ruptura', 16, 198, 290);
  CkBendRamp.Name := 'BendRamp';
  CkBendRamp.Checked := True;
  CkBendRamp.OnChange := @BendChange;
  EdBendFrom := Num(BendBox, 'Força inicial (N)', 16, 224, 140, 0, 1e9, 0, 2);
  LbBendSteps := Lbl(BendBox, 'Passos da curva', 166, 224, 140, 18);
  EdBendSteps := TSpinEdit.Create(Self);
  EdBendSteps.Parent := BendBox;
  EdBendSteps.SetBounds(166, 243, 140, 26);
  EdBendSteps.MinValue := 1; EdBendSteps.MaxValue := 200; EdBendSteps.Value := 20;
  with Btn(BendBox, 'Montar ensaio', 16, 280, 290, 34, sikTarget, @BendClick) do
  begin
    Name := 'BendApply';
    SetLook(sbsSolid, clSuitePrimary, sikTarget);
  end;
  LbBendHelp := Lbl(BendBox, 'Posições medidas a partir da ponta de menor coordenada, no maior lado da peça. ' +
    'Montar troca os apoios e as forças que a peça já tem.', 16, 320, 290, 54);
  Reg(tsLoads, 'bend_force_n', EdBendForce);
  Reg(tsLoads, 'bend_margin_mm', EdBendMargin);
  Reg(tsLoads, 'bend_supports', EdBendCount);

  { condicoes, uma a uma }
  BCBox := Group(44 + PLACE_H + BEND_H, 740);
  with Lbl(BCBox, 'Apoios e cargas da peça', 16, 0, 290, 20) do
  begin
    Font.Style := [fsBold];
    Font.Color := clSuiteText;
  end;
  LbBCs := TListBox.Create(Self);
  LbBCs.Name := 'BCList';
  LbBCs.Parent := BCBox;
  LbBCs.SetBounds(16, 24, 290, 100);
  LbBCs.OnClick := @BCListClick;
  Lbl(BCBox, 'Nome', 16, 130, 290, 18);
  EdBCName := TEdit.Create(Self);
  EdBCName.Parent := BCBox;
  EdBCName.SetBounds(16, 149, 290, 26);
  CbBCKind := Combo(BCBox, 'Tipo', 16, 180, 290);
  CbBCKind.Name := 'BCKind';
  CbBCKind.OnChange := @BCKindChange;
  CbBCPart := Combo(BCBox, 'Peça', 16, 230, 140);
  CbBCPart.OnChange := @BCPartChange;
  CbBCFace := Combo(BCBox, 'Face (ou clique na vista)', 166, 230, 140);
  CbBCFace.Name := 'BCFace'; CbBCFace.ItemWidth := 340;      { nome de face do CAD e comprido }
  CbBCRegion := Combo(BCBox, 'Onde se aplica', 16, 280, 290);
  CbBCRegion.Name := 'BCRegion';
  CbBCRegion.OnChange := @BCKindChange;
  LbBCPos := Lbl(BCBox, 'Ponto X, Y, Z (mm): clique na peça para marcar', 16, 330, 290, 18);
  for I := 0 to 2 do
  begin
    EdBCPos[I] := Num(BCBox, '', 16 + I * 98, 330, 90, -1e6, 1e6, 0, 3);
    EdBCPos[I].Name := 'BCPos' + Chr(Ord('X') + I);
  end;
  LbVecUnit := Lbl(BCBox, 'Vetor', 16, 380, 290, 18);
  for I := 0 to 2 do
  begin
    EdVec[I] := Num(BCBox, '', 16 + I * 98, 380, 90, -1e9, 1e9, 0, 3);
    EdVec[I].Name := 'BCVec' + Chr(Ord('X') + I);
    Lbl(BCBox, Chr(Ord('X') + I), 16 + I * 98 + 92, 403, 10, 18);
  end;
  CkBCRamp := Tick(BCBox, 'Força variável: cresce até o valor acima', 16, 432, 290);
  CkBCRamp.Name := 'BCRamp';
  CkBCRamp.OnChange := @BCKindChange;
  LbVal1 := Lbl(BCBox, 'Valor', 16, 458, 140, 18);
  EdVal1 := Num(BCBox, '', 16, 458, 140, -1e12, 1e12, 0, 3);
  LbVal2 := Lbl(BCBox, 'Valor 2', 166, 458, 140, 18);
  EdVal2 := Num(BCBox, '', 166, 458, 140, -1e12, 1e12, 0, 3);
  Lbl(BCBox, 'Graus de liberdade fixos', 16, 508, 290, 18);
  for I := 0 to 2 do
  begin
    CkDof[I] := Tick(BCBox, Chr(Ord('X') + I), 16 + I * 70, 526, 60);
    CkDof[I].Checked := True;
  end;
  Btn(BCBox, 'Incluir', 16, 558, 92, 32, sikNew, @AddBCClick);
  Btn(BCBox, 'Atualizar', 115, 558, 92, 32, sikSave, @UpdateBCClick);
  Btn(BCBox, 'Excluir', 214, 558, 92, 32, sikTrash, @DeleteBCClick);
  Lbl(BCBox, 'Força: total em N, repartida pela área da face. Pressão em MPa (positiva empurra para dentro). ' +
    'Deslocamento em mm. Temperatura em C, fluxo em W/m2, convecção h em W/m2K e ambiente em C, potência em W na peça inteira.',
    16, 598, 290, 96);
  LbStressFree := Lbl(BCBox, 'Temperatura de montagem, sem tensão (C)', 16, 692, 290, 18);
  EdStressFree := Num(BCBox, '', 16, 692, 140, -270, 2000, 20, 1);
  EdStressFree.OnChange := @StressFreeChange;
  FillLoadCombos;
  BendChange(nil);
end;

{ listas no idioma atual, sem perder a escolha }
procedure TMultiPhysicsForm.FillLoadCombos;

  procedure Fill(C: TComboBox; const Items: array of string);
  var
    I, Sel: Integer;
  begin
    Sel := Max(0, C.ItemIndex);
    C.Items.Clear;
    for I := 0 to High(Items) do C.Items.Add(SuiteTr(Items[I]));
    C.ItemIndex := Sel;
  end;

begin
  if CbBend.Items.Count = 0 then CbBend.ItemIndex := -1;
  Fill(CbBend, ['Biapoiada (dois apoios)', 'Multiapoiada', 'Um apoio (engastada)']);
  Fill(CbBendDir, ['Para baixo', '-X', '+X', '-Y', '+Y', '-Z', '+Z']);
  Fill(CbBCRegion, ['Face inteira', 'Ponto', 'Linha ao longo de X', 'Linha ao longo de Y', 'Linha ao longo de Z']);
end;

procedure TMultiPhysicsForm.BendChange(Sender: TObject);
begin
  LbBendCount.Visible := CbBend.ItemIndex = 1; EdBendCount.Visible := CbBend.ItemIndex = 1;
  LbBendMargin.Enabled := CbBend.ItemIndex <> 2; EdBendMargin.Enabled := CbBend.ItemIndex <> 2;
  EdBendPos.Enabled := not CkBendAuto.Checked;
  EdBendFrom.Enabled := CkBendRamp.Checked; EdBendSteps.Enabled := CkBendRamp.Checked;
end;

procedure TMultiPhysicsForm.BendClick(Sender: TObject);
const
  KINDS: array[0..2] of TBendingKind = (bnTwoSupports, bnManySupports, bnCantilever);
var
  S: TBendingSetup;
  Err, Msg: string;
  Part: Integer;
begin
  if P.PartCount = 0 then begin SetStatus(SuiteTr('Adicione ou importe uma peça antes.')); Exit; end;
  if Run.Mesh.ElemCount = 0 then MeshClick(nil);
  Part := EnsureRange(CbBCPart.ItemIndex, 0, P.PartCount - 1);
  S := BendingSetup(KINDS[EnsureRange(CbBend.ItemIndex, 0, 2)]);
  S.Supports := EdBendCount.Value;
  S.Margin := MmToM(EdBendMargin.Value);
  S.Force := EdBendForce.Value;
  if not CkBendAuto.Checked then S.ForcePos := MmToM(EdBendPos.Value);
  case CbBendDir.ItemIndex of
    1: S.Down := V3(-1, 0, 0);
    2: S.Down := V3(1, 0, 0);
    3: S.Down := V3(0, -1, 0);
    4: S.Down := V3(0, 1, 0);
    5: S.Down := V3(0, 0, -1);
    6: S.Down := V3(0, 0, 1);
  end;
  S.Ramp := CkBendRamp.Checked;
  S.RampFrom := EdBendFrom.Value;
  S.RampSteps := EdBendSteps.Value;
  S.NmClamp := SuiteTr('Engaste'); S.NmSupport := SuiteTr('Apoio');
  S.NmSpin := SuiteTr('Trava de giro'); S.NmForce := SuiteTr('Força');
  if not BuildBendingTest(P, Run.Mesh, Part, S, Err) then
  begin
    if Err = 'along' then Msg := 'A força aponta ao longo da peça: isso não flete. Escolha outro sentido.'
    else if Err = 'force' then Msg := 'Informe uma força maior que zero.'
    else if Err = 'margin' then Msg := 'A distância da ponta até o apoio é grande demais para esta peça.'
    else if Err = 'pos' then Msg := 'A posição da força está fora da peça.'
    else if Err = 'onsupport' then Msg := 'A força está em cima de um apoio: mude a posição da força.'
    else if Err = 'ramp' then Msg := 'A força inicial precisa ser menor que a força final.'
    else Msg := 'Gere a malha da peça antes de montar o ensaio.';
    SetStatus(SuiteTr(Msg));
    Exit;
  end;
  RefreshBCList;
  RefreshTree;
  ShowMarks;
  UpdateNav;
  SetStatus(SuiteTr('Ensaio montado. Confira os apoios e a força na vista e clique em Avançar.'));
end;

procedure TMultiPhysicsForm.BuildMeshPage(S: TScrollBox);
begin
  EdMeshSize := Num(S, 'Tamanho dos elementos (mm)', 16, 44, 140, 0.05, 1000, 5, 2);
  EdMeshSize.Name := 'MeshSizeEdit';
  CkQuadratic := TCheckBox.Create(Self);
  CkQuadratic.Parent := S;
  CkQuadratic.SetBounds(16, 100, 290, 22);
  CkQuadratic.Caption := 'Elementos quadráticos TET10 (recomendado)';
  CkQuadratic.Checked := True;
  CkConvergence := TCheckBox.Create(Self);
  CkConvergence.Parent := S;
  CkConvergence.SetBounds(16, 126, 290, 22);
  CkConvergence.Caption := 'Estudo de convergência (para ENGENHARIA)';
  CkConvergence.Checked := True;
  Btn(S, 'Gerar malha', 16, 160, 140, 32, sikPolygon, @MeshClick);
  LbMeshInfo := Lbl(S, '', 16, 204, 290, 140);
  LbMeshInfo.Font.Color := clSuiteText;
  Lbl(S, 'Cada forma vira uma seção triangulada extrudada em camadas. TET4 é rígido demais em flexão; ' +
    'use TET10 para estrutural e modal. A convergência resolve de novo com elementos 1,5x maiores e compara.',
    16, 350, 290, 90);
end;

procedure TMultiPhysicsForm.BuildSolvePage(S: TScrollBox);
var
  B: TSuiteButton;
begin
  LbReady := Lbl(S, '', 16, 44, 290, 50);
  LbReady.Font.Color := clSuiteText;
  CbSolver := Combo(S, 'Solucionador', 16, 96, 140);
  CbSolver.Items.CommaText := '"FEM próprio","CalculiX (ccx)"';
  CbSolver.ItemIndex := 0;
  LbModes := Lbl(S, 'Modos', 166, 96, 140, 18);
  EdModes := TSpinEdit.Create(Self);
  EdModes.Parent := S;
  EdModes.SetBounds(166, 115, 140, 26);
  EdModes.MinValue := 1; EdModes.MaxValue := 30; EdModes.Value := 6;
  Lbl(S, 'Executável do CalculiX (ccx)', 16, 146, 290, 18);
  EdCCX := TEdit.Create(Self);
  EdCCX.Parent := S;
  EdCCX.SetBounds(16, 165, 220, 26);
  Btn(S, '...', 242, 162, 64, 30, sikFolder, @BrowseCCXClick);
  B := Btn(S, 'Analisar', 16, 204, 290, 36, sikPlay, @SolveClick);
  B.SetLook(sbsSolid, clSuitePrimary, sikPlay);
  PageSolveBtn := B;
  Lbl(S, 'FEM próprio: Cholesky esparso ou em perfil (o de menor custo), ou gradiente conjugado em modelos ' +
    'grandes. CalculiX: o mesmo modelo vai para o ccx (.inp) e o resultado volta do .frd; o ccx não vem no ' +
    'instalador. Use as opções abaixo para gerenciar o pacote opcional. Resultado sem convergência sai como ESTIMATIVA.',
    16, 252, 290, 120);
  B := Btn(S, 'Detectar CalculiX', 16, 380, 290, 32, sikSearch, @ManageCCXClick); B.Tag := 0;
  B := Btn(S, 'Instalar / atualizar CalculiX', 16, 420, 290, 32, sikImport, @ManageCCXClick); B.Tag := 1;
  B := Btn(S, 'Restaurar CalculiX anterior', 16, 460, 290, 32, sikUndo, @ManageCCXClick); B.Tag := 2;
  CbSolver.OnChange := @SettingsChange;
  EdModes.OnChange := @SettingsChange;
  EdMeshSize.OnChange := @SettingsChange;
  CkQuadratic.OnChange := @SettingsChange; CkConvergence.OnChange := @SettingsChange;
end;

procedure TMultiPhysicsForm.BuildResultsPage(S: TScrollBox);

  function Check(const ACaption: string; X, Y: Integer; AChecked: Boolean): TCheckBox;
  begin
    Result := TCheckBox.Create(Self);
    Result.Parent := S;
    Result.SetBounds(X, Y, 140, 22);
    Result.Caption := ACaption;
    Result.Checked := AChecked;
    Result.OnClick := @FieldChange;
  end;

begin
  CbField := Combo(S, 'Gráfico', 16, 44, 290);
  CbField.OnChange := @FieldChange;
  CkDeformed := Check('Deformada', 16, 96, True);
  CkAnimate := Check('Animar', 166, 96, False);
  CkUndeformed := Check('Contorno original', 16, 120, True);
  CkLoads := Check('Fixações e cargas', 166, 120, True);
  EdScale := Num(S, 'Escala (0 = automática)', 16, 146, 140, 0, 1e9, 0, 1);
  EdScale.OnChange := @FieldChange;
  LbCut := Lbl(S, 'Plano do corte', 16, 198, 140, 18);
  CbCutAxis := Combo(S, '', 16, 198, 140);
  CbCutAxis.Items.CommaText := '"Normal a X","Normal a Y","Normal a Z"';
  CbCutAxis.ItemIndex := 2;
  CbCutAxis.OnChange := @FieldChange;
  LbCutPos := Lbl(S, 'Posição do corte (%)', 166, 198, 140, 18);
  EdCutPos := Num(S, '', 166, 198, 140, 0, 100, 50, 0);
  EdCutPos.OnChange := @FieldChange;
  LbSummary := Lbl(S, 'Resolva uma análise para ver os resultados.', 16, 252, 290, 300);
  LbSummary.Name := 'ResultSummary'; LbSummary.Caption := 'Resolva uma análise para ver os resultados.';
  LbSummary.Font.Color := clSuiteText;
  BtExportCSV := Btn(S, 'Exportar CSV', 16, 560, 140, 32, sikExport, @ExportCSVClick);
  BtExportVTK := Btn(S, 'Exportar VTK (ParaView)', 166, 560, 140, 32, sikExport, @ExportVTKClick);
end;


procedure TMultiPhysicsForm.BuildMachinePage(S: TScrollBox);
var
  I: Integer;
begin
  Btn(S, 'Religar com os dados da máquina', 16, 44, 290, 32, sikCNC, @MachineCreateClick);
  for I := 0 to 2 do
    EdTarget[I] := Num(S, 'Alvo ' + Chr(Ord('X') + I) + ' (mm)', 16 + I * 98, 86, 90, -1000, 10000, 0, 2);
  EdTarget[0].Value := 100; EdTarget[1].Value := 50; EdTarget[2].Value := -20;
  EdFeed := Num(S, 'Velocidade (mm/s)', 16, 136, 140, 0.1, 1000, 40, 1);
  Btn(S, 'Mover', 166, 152, 140, 32, sikPlay, @MachineMoveClick);
  CbFaultAxis := Combo(S, 'Eixo', 16, 196, 90);
  CbFaultAxis.Items.CommaText := 'X,Y,Z';
  CbFaultAxis.ItemIndex := 0;
  CbFault := Combo(S, 'Falha', 116, 196, 190);
  CbFault.Items.CommaText := '"Circuito aberto","Curto-circuito","Eixo travado","Sensor falhou","Fim de curso preso","Corrosão","Oxidação","Sobrecorrente"';
  CbFault.ItemIndex := 2;
  Btn(S, 'Injetar falha', 16, 248, 140, 32, sikFlame, @MachineFaultClick);
  Btn(S, 'Limpar falhas', 166, 248, 140, 32, sikClose, @MachineClearFaultsClick);
  Btn(S, 'Referenciar eixos (X, Y, Z)', 16, 288, 290, 32, sikHome, @MachineHomeClick);
  LbMachine := Lbl(S, '', 16, 330, 290, 140);
  LbMachine.Font.Color := clSuiteText;
end;


procedure TMultiPhysicsForm.BoardStatus(const S: string);
begin
  if (StatusLabel <> nil) and not FUpdating then SetStatus(S);
end;


{ placa (.mpcb, .lpcb) ou programa (.hex, firmware.msfw.json) }
procedure TMultiPhysicsForm.OpenBoardFile(const FN: string);
var
  L: TStringList;
begin
  { com o teste de placa aberto, o arquivo entra nele }
  if (FKind = tkBoard) and not Wizard.Visible then
  begin
    LoadTestFile(FN);
    ShowStep(tsBoardCheck);
    Exit;
  end;
  L := TStringList.Create;
  try
    L.Add(FN);
    StartTest(tkBoard, Date, ExtractFileName(FN), L, False);
  finally
    L.Free;
  end;
  if Station.HasBoard then ShowStep(tsBoardCheck);
end;

{ ---------------- fluido, tunel, corpo e casco ---------------- }

procedure TMultiPhysicsForm.BuildFluidPage(S: TScrollBox);
begin
  CbEnv := Combo(S, 'Fluido', 16, 44, 140);
  CbEnv.Items.CommaText := 'Ar,Água,Vácuo';
  CbEnv.ItemIndex := 0;
  CbEnv.OnChange := @FluidChange;
  Reg(tsFluid, 'fluid', CbEnv);
  EdAltitude := Num(S, 'Altitude (m, só ar)', 166, 44, 140, 0, 20000, 0, 0);
  EdAltitude.OnChange := @FluidChange;
  Reg(tsFluid, 'altitude_m', EdAltitude);
  EdFlow := Num(S, 'Velocidade (m/s)', 16, 96, 140, -1e4, 1e4, 2, 3);
  EdFlow.OnChange := @FluidChange;
  Reg(tsFluid, 'speed_m_s', EdFlow);
  LbFluid := Lbl(S, '', 16, 156, 290, 130);
  LbFluid.Font.Color := clSuiteText;
  Lbl(S, 'Altitude 0: ar a 20 C ao nível do mar. Acima disso vale a atmosfera padrão (ISA). ' +
    'Acima de Mach 0,3 o ar comprime e estas contas deixam de valer.', 16, 296, 290, 80);
end;

procedure TMultiPhysicsForm.BuildTunnelPage(S: TScrollBox);
begin
  CbFlowDir := Combo(S, 'Direção do escoamento', 16, 44, 140);
  CbFlowDir.Items.CommaText := '+X,-X,+Y,-Y,+Z,-Z';
  CbFlowDir.ItemIndex := 0;
  CbFlowDir.OnChange := @FluidChange;
  Reg(tsTunnel, 'flow_direction', CbFlowDir);
  Lbl(S, 'Resolução (células)', 166, 44, 140, 18);
  EdCFDRes := TSpinEdit.Create(Self);
  EdCFDRes.Name := 'CFDResolution';
  EdCFDRes.Parent := S;
  EdCFDRes.SetBounds(166, 63, 140, 26);
  EdCFDRes.MinValue := 24; EdCFDRes.MaxValue := 160; EdCFDRes.Value := 64;
  EdCFDRes.OnChange := @FluidChange;
  Reg(tsTunnel, 'cells', EdCFDRes);
  EdTunnelSide := Num(S, 'Folga dos lados (x)', 16, 98, 140, 0.5, 3, 0.8, 1);
  EdTunnelSide.OnChange := @FluidChange;
  Reg(tsTunnel, 'side_margin', EdTunnelSide);
  PageCFDBtn := Btn(S, 'Simular escoamento', 16, 158, 290, 36, sikPlay, @CFDClick);
  PageCFDBtn.SetLook(sbsSolid, clSuitePrimary, sikPlay);
  LbTunnel := Lbl(S, 'Folga em tamanhos da peça. A caixa em volta aperta o escoamento e aumenta a força. O resumo mostra o Cd medido e o ' +
    'corrigido para ar livre. Folga maior aperta menos, mas pede mais células.', 16, 206, 290, 96);
  Lbl(S, 'Lattice Boltzmann com turbulência de Smagorinsky. Sempre ESTIMATIVA: a grade não resolve a camada limite e ' +
    'simula um Reynolds menor que o real (o resumo mostra os dois). Mais células = mais fiel e mais lento.', 16, 308, 290, 110);
end;

procedure TMultiPhysicsForm.BuildBodyPage(S: TScrollBox);
begin
  EdArea := Num(S, 'Área de frente (m2)', 16, 44, 140, 0, 1e6, 1, 4);
  Reg(tsBody, 'area_m2', EdArea);
  EdCd := Num(S, 'Coeficiente de arrasto', 166, 44, 140, 0, 10, 0.8, 3);
  Reg(tsBody, 'cd', EdCd);
  EdVolume := Num(S, 'Volume (m3)', 16, 94, 140, 0, 1e6, 0.1, 4);
  Reg(tsBody, 'volume_m3', EdVolume);
  EdMass := Num(S, 'Massa do corpo (kg)', 166, 94, 140, 0, 1e9, 100, 2);
  Reg(tsBody, 'mass_kg', EdMass);
  Btn(S, 'Calcular', 16, 152, 290, 34, sikPulse, @EstimateClick).SetLook(sbsSolid, clSuitePrimary, sikPulse);
  LbBody := Lbl(S, '', 16, 198, 290, 170);
  LbBody.Font.Color := clSuiteText;
  Lbl(S, 'Cd típicos: esfera 0,47; cubo 1,05; disco de frente 1,17; perfil fino 0,05. ' +
    'Conta de fórmula: ESTIMATIVA. Para medir o Cd de uma peça use o teste Escoamento 3D.', 16, 376, 290, 90);
end;

procedure TMultiPhysicsForm.BuildFloatPage(S: TScrollBox);
begin
  Btn(S, 'Calcular de novo', 16, 44, 290, 34, sikPulse, @AssemblyFlotationClick).SetLook(sbsSolid, clSuitePrimary, sikPulse);
  LbFloat := Lbl(S, '', 16, 90, 290, 250);
  LbFloat.Font.Color := clSuiteText;
  Lbl(S, 'Usa a malha e a massa das peças. O casco inclina em torno do eixo X com o peso constante. Braço positivo ' +
    'endireita; onde a curva cruza o zero o casco vira. Casco fechado e água parada: ESTIMATIVA.', 16, 350, 290, 100);
end;

{ ---------------- fadiga e corrosao ---------------- }

procedure TMultiPhysicsForm.BuildLifePages;
var
  S: TScrollBox;
  I: Integer;
begin
  S := Boxes[tsLifeMaterial];
  CbLifeMat := Combo(S, 'Material', 16, 44, 290);
  for I := 0 to MaterialCount - 1 do CbLifeMat.Items.Add(MaterialByIndex(I).Name);
  CbLifeMat.ItemIndex := FindMaterial('Aco carbono');
  CbLifeMat.OnChange := @LifeMaterialChange;
  Reg(tsLifeMaterial, 'material', CbLifeMat);
  EdSu := Num(S, 'Ruptura (MPa)', 16, 96, 140, 1, 10000, 400, 1); Reg(tsLifeMaterial, 'su_mpa', EdSu);
  EdLifeYield := Num(S, 'Limite de escoamento (MPa)', 166, 96, 140, 1, 10000, 250, 1); Reg(tsLifeMaterial, 'yield_mpa', EdLifeYield);
  EdSe := Num(S, 'Fadiga 1e6 ciclos (MPa)', 16, 146, 140, 0.1, 10000, 150, 1); Reg(tsLifeMaterial, 'se_mpa', EdSe);
  EdThick := Num(S, 'Espessura (mm)', 166, 146, 140, 0.01, 10000, 10, 2); Reg(tsLifeMaterial, 'thickness_mm', EdThick);
  CkLimit := TCheckBox.Create(Self);
  CkLimit.Parent := S;
  CkLimit.SetBounds(16, 200, 290, 22);
  CkLimit.Caption := 'Tem limite de fadiga (aços e titânio)';
  CkLimit.Checked := True;
  Reg(tsLifeMaterial, 'has_limit', CkLimit);
  Lbl(S, 'AMBIENTE', 16, 232, 290, 18).Font.Style := [fsBold];
  EdTempC := Num(S, 'Temperatura (C)', 16, 252, 140, -50, 200, 25, 1); Reg(tsLifeMaterial, 'temperature_c', EdTempC);
  EdHumid := Num(S, 'Umidade do ar (%)', 166, 252, 140, 0, 100, 40, 0); Reg(tsLifeMaterial, 'humidity_pct', EdHumid);
  EdChloride := Num(S, 'Sal (0 = sem, 1 = mar)', 16, 302, 140, 0, 10, 0, 2); Reg(tsLifeMaterial, 'chloride', EdChloride);
  EdAcid := Num(S, 'Acidez (0 = neutro)', 166, 302, 140, 0, 10, 0, 2); Reg(tsLifeMaterial, 'acidity', EdAcid);
  EdCorrBase := Num(S, 'Corrosão (mm/ano)', 16, 352, 140, 0, 50, 0.1, 3); Reg(tsLifeMaterial, 'corrosion_mm_year', EdCorrBase);
  Lbl(S, 'Ruptura e fadiga saem como sugestão pelo escoamento do material: confira na ficha do fornecedor. O limite de fadiga ' +
    'deve já considerar acabamento, tamanho e entalhe da peça.', 16, 410, 290, 90);

  S := Boxes[tsLifeLoads];
  Lbl(S, 'Tensão máxima e mínima em cada ciclo e quantos ciclos por dia. Linha com zero ciclos e carga parada; ' +
    'linha toda em zero não conta.', 16, 44, 290, 56);
  for I := 0 to 2 do
  begin
    EdLoad[I, 0] := Num(S, Format('%d: Máx. (MPa)', [I + 1]), 16, 106 + I * 52, 90, -10000, 10000, IfThen(I = 0, 120, 0), 1);
    EdLoad[I, 1] := Num(S, 'Mín. (MPa)', 114, 106 + I * 52, 90, -10000, 10000, 0, 1);
    EdLoad[I, 2] := Num(S, 'Ciclos por dia', 212, 106 + I * 52, 94, 0, 1e9, IfThen(I = 0, 1000, 0), 0);
    Reg(tsLifeLoads, Format('load%d_max', [I + 1]), EdLoad[I, 0]);
    Reg(tsLifeLoads, Format('load%d_min', [I + 1]), EdLoad[I, 1]);
    Reg(tsLifeLoads, Format('load%d_cycles_day', [I + 1]), EdLoad[I, 2]);
  end;
  CbLifeMode := Combo(S, 'Esforço', 16, 270, 180);
  CbLifeMode.Items.CommaText := '"Tração","Flexão de chapa"';
  CbLifeMode.ItemIndex := 0;
  Reg(tsLifeLoads, 'mode', CbLifeMode);
  EdHorizon := Num(S, 'Prazo (anos)', 206, 270, 100, 1, 200, 20, 0);
  Reg(tsLifeLoads, 'horizon_years', EdHorizon);
  Lbl(S, 'A corrosão afina a peça e a tensão sobe: na tração na mesma proporção, na flexão com o quadrado. ' +
    'A tensão máxima de uma peça sai do teste Resistência de peça.', 16, 330, 290, 80);

  S := Boxes[tsLifeResult];
  LbLife := Lbl(S, '', 16, 44, 290, 330);
  LbLife.Font.Color := clSuiteText;
  Lbl(S, 'Curva S-N de Basquin, média corrigida por Goodman e dano somado por Miner. Sem ensaio do material: ESTIMATIVA.',
    16, 384, 290, 60);
  Btn(S, 'Exportar CSV', 16, 450, 140, 32, sikExport, @ChartCSVClick);
end;

{ ---------------- motor ---------------- }

procedure TMultiPhysicsForm.BuildMotorPages;
const
  CAP: array[0..14] of string = ('Tensão da fonte (V)', 'Corrente máxima (A)', 'Resist. da fonte (ohm)',
    'Resist. do motor (ohm)', 'Indutância (mH)', 'Constante Kt = Ke', 'Inércia do motor (kg m2)', 'Atrito (N m s)',
    'Resistência térmica (°C/W)', 'Capacidade térmica (J/°C)', 'Inércia da carga (kg m2)', 'Torque da carga (N m)',
    'Velocidade (rad/s)', 'Ganho P', 'Ganho I');
  KEYS: array[0..14] of string = ('supply_v', 'max_current_a', 'supply_ohm', 'motor_ohm', 'inductance_mh', 'kt',
    'motor_inertia', 'viscous_friction', 'rth', 'cth', 'load_inertia', 'load_torque', 'setpoint', 'kp', 'ki');
  DEF: array[0..14] of Double = (24, 10, 0.05, 2, 0, 0.08, 0.002, 0.001, 2, 100, 0.01, 0, 100, 0.02, 0.01);
var
  S: TScrollBox;
  I: Integer;
begin
  S := Boxes[tsMotor];
  for I := 0 to 14 do
  begin
    Lbl(S, CAP[I], 16 + (I mod 2) * 150, 44 + (I div 2) * 66, 148, 34);
    EdM[I] := Num(S, '', 16 + (I mod 2) * 150, 59 + (I div 2) * 66, 140, IfThen(I in [2, 4, 7, 11, 13, 14], 0, 0.00001), 1e6,
      DEF[I], IfThen(I in [0, 1, 9, 12], 2, 5));
    if I = 8 then begin EdM[I].Hint := 'Elevação de temperatura por watt dissipado.'; EdM[I].ShowHint := True; end;
    if I = 9 then begin EdM[I].Hint := 'Energia necessária para elevar a temperatura em um grau.'; EdM[I].ShowHint := True; end;
    if I = 11 then EdM[I].MinValue := -1e6;
    Reg(tsMotor, KEYS[I], EdM[I]);
  end;
  Lbl(S, 'Fonte, ponte PWM, motor DC, carga e controlador PI. Os dados do motor estão na ficha dele; ' +
    'indutância zero despreza o atraso da corrente.', 16, 582, 290, 70);

  S := Boxes[tsMotorRun];
  Btn(S, 'Ligar', 16, 44, 92, 32, sikPlay, @RuntimeStartClick);
  Btn(S, 'Pausar', 115, 44, 92, 32, sikPause, @RuntimePauseClick);
  Btn(S, 'Zerar', 214, 44, 92, 32, sikUndo, @RuntimeStopClick);
  LbRuntime := Lbl(S, '', 16, 88, 290, 130);
  LbRuntime.Font.Color := clSuiteText;
  CbMotorFault := Combo(S, 'Falha', 16, 226, 180);
  CbMotorFault.Items.CommaText := '"Fonte cai para a metade","Eixo pesado (carga x10)","Sensor de velocidade solto","PWM preso em 100%"';
  CbMotorFault.ItemIndex := 0;
  Btn(S, 'Injetar falha', 206, 242, 100, 32, sikFlame, @MotorFaultClick);
  Btn(S, 'Desfazer falhas', 16, 282, 290, 32, sikClose, @MotorPreset);
  Btn(S, 'Exportar CSV', 16, 324, 140, 32, sikExport, @ChartCSVClick);
  Btn(S, 'Perdas -> térmica', 166, 324, 140, 32, sikThermo, @RuntimeToFEMClick);
  Lbl(S, 'As falhas entram com o motor rodando. "Perdas -> térmica" abre um teste térmico com o calor do motor neste instante. ' +
    'Modelo reduzido: ESTIMATIVA.', 16, 366, 290, 80);
end;

{ ---------------- eixo virtual ---------------- }
procedure TMultiPhysicsForm.BuildAxisPages;
var
  S: TScrollBox;
  E: TEdit;
  M: TMemo;

  procedure LabelField(St: TTestStep; const Key, Caption: string; X,Y,W,H: Integer);
  var I: Integer;
  begin
    I := Length(AxisLabels);
    SetLength(AxisLabels, I + 1);
    AxisLabels[I].Step := St;
    AxisLabels[I].Key := Key;
    AxisLabels[I].Caption := Caption;
    AxisLabels[I].LabelControl := Lbl(Boxes[St], Caption, X,Y,W,H);
  end;

  procedure Field(St: TTestStep; const Key, Caption: string; Index: Integer);
  var X,Y: Integer;
  begin
    X := 16 + (Index mod 2) * 150;
    Y := 44 + (Index div 2) * 65;
    if St = tsAxisLoad then Inc(Y, 60);
    LabelField(St, Key, Caption, X,Y,140,36);
    E := TEdit.Create(Self); E.Parent := Boxes[St];
    E.Name := Key; E.SetBounds(X,Y+36,140,26);
    E.OnChange := @AxisInputChange;
    Reg(St, Key, E);
  end;
begin
  S := Boxes[tsAxisLoad];
  LabelField(tsAxisLoad, 'axis_transmission', 'Transmissão', 16,44,290,20);
  CbAxisTransmission := Combo(S, '', 16,64,290);
  CbAxisTransmission.Name := 'axis_transmission';
  CbAxisTransmission.OnChange := @AxisInputChange;
  Reg(tsAxisLoad, 'axis_transmission', CbAxisTransmission);
  Field(tsAxisLoad, 'axis_lead_mm', 'Passo do fuso (mm/volta)', 0);
  Field(tsAxisLoad, 'axis_belt_pitch_mm', 'Passo da correia (mm)', 1);
  Field(tsAxisLoad, 'axis_belt_teeth', 'Dentes da polia', 2);
  Field(tsAxisLoad, 'axis_efficiency', 'Rendimento (0 a 1)', 3);
  Field(tsAxisLoad, 'axis_mass_kg', 'Massa (kg)', 4);
  Field(tsAxisLoad, 'axis_incline_deg', 'Inclinação (graus)', 5);
  Field(tsAxisLoad, 'axis_friction_n', 'Atrito (N)', 6);
  Field(tsAxisLoad, 'axis_cut_n', 'Força de corte (N)', 7);
  Field(tsAxisLoad, 'axis_min_mm', 'Início do curso (mm)', 8);
  Field(tsAxisLoad, 'axis_max_mm', 'Fim do curso (mm)', 9);
  Field(tsAxisLoad, 'axis_transmission_inertia', 'Inércia da transmissão (kg m2)', 10);
  Field(tsAxisMotor, 'axis_motor_inertia', 'Inércia do motor (kg m2)', 0);
  Field(tsAxisMotor, 'axis_holding_nm', 'Torque parado (unidade abaixo)', 1);
  Field(tsAxisMotor, 'axis_steps_turn', 'Passos por volta', 2);
  Field(tsAxisMotor, 'axis_no_load_mm_s', 'Velocidade sem torque (mm/s)', 3);
  Field(tsAxisMove, 'axis_microsteps', 'Micropassos por passo', 0);
  Field(tsAxisMove, 'axis_start_mm', 'Posição inicial (mm)', 1);
  Field(tsAxisMove, 'axis_target_mm', 'Posição desejada (mm)', 2);
  Field(tsAxisMove, 'axis_speed_mm_s', 'Velocidade (mm/s)', 3);
  Field(tsAxisMove, 'axis_accel_mm_s2', 'Aceleração (mm/s2)', 4);
  Field(tsAxisMove, 'axis_dt_ms', 'Intervalo de simulação (ms)', 5);
  CkAxisLocked := TCheckBox.Create(Self); CkAxisLocked.Parent := S;
  CkAxisLocked.Name := 'axis_locked'; CkAxisLocked.SetBounds(16,504,290,26);
  CkAxisLocked.OnChange := @AxisInputChange;
  Reg(tsAxisLoad, 'axis_locked', CkAxisLocked);
  AxisFrictionButton := Btn(S, 'Atrito de exemplo: 5 N (estimativa)',16,536,290,32,sikCopy,@AxisFrictionClick);
  S := Boxes[tsAxisMotor];
  LabelField(tsAxisMotor, 'axis_torque_unit', 'Unidade do torque (parado e curva)', 16,180,290,20);
  CbAxisTorqueUnit := Combo(S,'',16,200,290);
  CbAxisTorqueUnit.Name := 'axis_torque_unit';
  CbAxisTorqueUnit.Items.Add('N m'); CbAxisTorqueUnit.Items.Add('N cm'); CbAxisTorqueUnit.Items.Add('kgf cm');
  CbAxisTorqueUnit.ItemIndex := 0;
  CbAxisTorqueUnit.OnChange := @AxisInputChange;
  Reg(tsAxisMotor, 'axis_torque_unit', CbAxisTorqueUnit);
  LabelField(tsAxisMotor, 'axis_curve', 'Curva: rpm; torque (uma linha por ponto)', 16,250,290,38);
  M := TMemo.Create(Self); M.Parent := S; M.Name := 'axis_curve';
  M.SetBounds(16,290,290,130); M.ScrollBars := ssAutoVertical;
  M.OnChange := @AxisInputChange; Reg(tsAxisMotor, 'axis_curve', M);
  LabelField(tsAxisMotor, '', 'Sem curva, informe a velocidade sem torque. O resultado será uma estimativa.', 16,430,290,60);
  AxisMotorExample := Btn(S, 'Motor do exemplo (estimativa)',16,495,290,32,sikCopy,@AxisMotorExampleClick);
  LabelField(tsAxisMove, '', 'Micropasso aumenta a resolução, não a força.', 16,250,290,50);
  LbAxisTime := Lbl(Boxes[tsAxisMove], '', 16,310,290,70);
  LbAxisTime.Name := 'VirtualAxisTime';
  S := Boxes[tsAxisResult];
  LbAxisConclusion := Lbl(S, '', 16,44,290,74);
  LbAxisConclusion.Name := 'VirtualAxisConclusion';
  LbAxisConclusion.Font.Style := [fsBold]; LbAxisConclusion.Font.Size := 12;
  LbAxisResult := Lbl(S, '', 16,124,290,280);
  LbAxisResult.Font.Color := clSuiteText;
  AxisEventButton := Btn(S, 'Ver instante da falha', 16,412,290,32,sikSearch,@AxisEventClick);
  AxisKeepButton := Btn(S, 'Guardar para comparar', 16,450,290,32,sikCopy,@AxisKeepClick);
  AxisTryButton := Btn(S, '', 16,488,290,32,sikPlay,@AxisTryClick);
  AxisTryButton.Name := 'VirtualAxisTry';
  AxisTryButton.Visible := False;
  AxisTranslate;
end;

procedure TMultiPhysicsForm.AxisTranslate;
var I, K: Integer; Old: Boolean;
begin
  Old := FUpdating; FUpdating := True;
  try
  for I := 0 to High(AxisLabels) do
    AxisLabels[I].LabelControl.Caption := SuiteTr(AxisLabels[I].Caption);
  K := CbAxisTransmission.ItemIndex;
  CbAxisTransmission.Items.Clear;
  CbAxisTransmission.Items.Add(SuiteTr('Fuso'));
  CbAxisTransmission.Items.Add(SuiteTr('Correia'));
  CbAxisTransmission.ItemIndex := K;
  CkAxisLocked.Caption := SuiteTr('Eixo travado');
  AxisKeepButton.Caption := SuiteTr('Guardar para comparar');
  AxisEventButton.Caption := SuiteTr('Ver instante da falha');
  AxisFrictionButton.Caption := SuiteTr('Atrito de exemplo: 5 N (estimativa)');
  AxisMotorExample.Caption := SuiteTr('Motor do exemplo (estimativa)');
  finally FUpdating := Old; end;
end;

procedure TMultiPhysicsForm.AxisInputChange(Sender: TObject);
begin
  if FUpdating or (FKind <> tkVirtualAxis) then Exit;
  FResultText := '';
  AxisResult := Default(TAIAxisResult);
  AxisRefreshInputs;
  UpdateNav;
end;

procedure TMultiPhysicsForm.AxisRefreshInputs;
var I: Integer; K, HintKey: string; ShowField: Boolean;
  L: TStringList; C: TAIAxisConfig; M: TAIAxisCommand; Problem: string;
begin
  if FKind <> tkVirtualAxis then Exit;
  for I := 0 to High(AxisLabels) do
  begin
    K := AxisLabels[I].Key;
    ShowField := True;
    if K = 'axis_lead_mm' then ShowField := CbAxisTransmission.ItemIndex = 0;
    if (K = 'axis_belt_pitch_mm') or (K = 'axis_belt_teeth') then ShowField := CbAxisTransmission.ItemIndex = 1;
    AxisLabels[I].LabelControl.Visible := ShowField;
  end;
  for I := 0 to High(FInputs) do
  begin
    K := FInputs[I].Key;
    if Pos('axis_',K) <> 1 then Continue;
    if K = 'axis_lead_mm' then FInputs[I].Control.Visible := CbAxisTransmission.ItemIndex = 0;
    if (K = 'axis_belt_pitch_mm') or (K = 'axis_belt_teeth') then
      FInputs[I].Control.Visible := CbAxisTransmission.ItemIndex = 1;
    HintKey := '';
    if (K='axis_lead_mm') or (K='axis_belt_pitch_mm') or (K='axis_belt_teeth') then HintKey := 'Consulte as dimensões do fabricante da transmissão.';
    if (K='axis_efficiency') or (K='axis_transmission_inertia') then HintKey := 'Use dados da transmissão; informe zero apenas quando desprezível.';
    if (K='axis_mass_kg') or (K='axis_incline_deg') or (K='axis_friction_n') or (K='axis_cut_n') then HintKey := 'Use valores medidos da carga; zero deve ser uma escolha explicita.';
    if (K='axis_min_mm') or (K='axis_max_mm') or (K='axis_start_mm') or (K='axis_target_mm') then HintKey := 'Posições na mesma referência do eixo; confira o curso físico.';
    if (K='axis_holding_nm') or (K='axis_motor_inertia') or (K='axis_steps_turn') or (K='axis_no_load_mm_s') or (K='axis_curve') then HintKey := 'Consulte a ficha do motor e a curva do conjunto motor e acionamento.';
    if (K='axis_speed_mm_s') or (K='axis_accel_mm_s2') or (K='axis_microsteps') or (K='axis_dt_ms') then HintKey := 'Use os valores do comando e do acionamento; o intervalo controla a resolução temporal.';
    if HintKey <> '' then begin FInputs[I].Control.Hint := SuiteTr(HintKey); FInputs[I].Control.ShowHint := True; end;
  end;
  AxisSketch.Invalidate;
  L := TStringList.Create;
  try
    CollectInputs(L);
    if ReadAxisInputs(L,3,C,M,Problem) then
      LbAxisTime.Caption := Format(SuiteTr('Tempo ideal do percurso: %.3f s'),[AxisTravelTime(M)])
    else LbAxisTime.Caption := SuiteTr('Preencha os dados para calcular o tempo.');
    if FStep = tsAxisMotor then
    begin
      Chart.Clear;
      Chart.Title := SuiteTr('Torque');
      Chart.SetX('rpm','');
      if ReadAxisInputs(L,2,C,M,Problem) then
      begin
        Chart.AddSeries(SuiteTr('Disponível'),'N m',clSuitePrimary);
        if Length(C.Curve)>0 then
          for I := 0 to High(C.Curve) do
            Chart.AddSample(RadSToRpm(C.Curve[I].SpeedRadS),[C.Curve[I].TorqueNm])
        else
        begin
          Chart.Title := SuiteTr('Torque')+' - '+SuiteTr('ESTIMATIVA');
          Chart.AddSample(0,[C.HoldingTorqueNm]);
          Chart.AddSample(RadSToRpm(C.NoLoadSpeedRadS),[0]);
        end;
      end;
      Chart.Invalidate;
    end;
  finally L.Free; end;
end;

procedure TMultiPhysicsForm.AxisSketchPaint(Sender: TObject);
var CV: TCanvas; X0,X1,Y,I: Integer;
begin
  CV := AxisSketch.Canvas;
  CV.Brush.Color := clSuiteCard; CV.FillRect(AxisSketch.ClientRect);
  if (AxisSketch.Width<160) or (AxisSketch.Height<100) then Exit;
  X0 := 50; X1 := AxisSketch.Width-50; Y := AxisSketch.Height div 2;
  CV.Font.Color := clSuiteText;
  CV.Pen.Color := clSuiteMuted;
  CV.Brush.Color := clSuitePrimary;
  CV.Rectangle(X0-25,Y-25,X0+25,Y+25);
  CV.Brush.Color := clSuiteCard;
  if CbAxisTransmission.ItemIndex=0 then
  begin
    CV.TextOut(X0,Y-80,SuiteTr('Fuso'));
    CV.Rectangle(X0+25,Y-7,X1,Y+7);
    for I := 0 to (X1-X0-30) div 12 do
      CV.Line(X0+25+I*12,Y-7,X0+31+I*12,Y+7);
  end
  else if CbAxisTransmission.ItemIndex=1 then
  begin
    CV.TextOut(X0,Y-80,SuiteTr('Correia'));
    CV.Ellipse(X0,Y-17,X0+34,Y+17); CV.Ellipse(X1-34,Y-17,X1,Y+17);
    CV.Line(X0+17,Y-17,X1-17,Y-17); CV.Line(X0+17,Y+17,X1-17,Y+17);
  end
  else begin CV.TextOut(X0,Y-80,SuiteTr('Transmissão')); Exit; end;
  CV.Brush.Color := clSuitePrimary;
  I := (X0+X1) div 2;
  CV.Rectangle(I-30,Y-50,I+30,Y-12);
  CV.Brush.Color := clSuiteCard;
  CV.TextOut(I-25,Y-74,SuiteTr('Massa (kg)'));
  CV.Pen.Color := clSuiteDanger;
  CV.Line(I,Y-12,I,Y+42); CV.Line(I,Y+42,I-6,Y+34); CV.Line(I,Y+42,I+6,Y+34);
end;

procedure TMultiPhysicsForm.AxisFrictionClick(Sender: TObject);
var I: Integer;
begin
  for I := 0 to High(FInputs) do
    if FInputs[I].Key='axis_friction_n' then
    begin TEdit(FInputs[I].Control).Text := '5'; Break; end;
end;

procedure TMultiPhysicsForm.AxisMotorExampleClick(Sender: TObject);
var I: Integer; L: TStringList;
begin
  L := TStringList.Create;
  try
    AxisReferenceInputs(L);
    for I := L.Count-1 downto 0 do
      if not (L.Names[I]='axis_motor_inertia') and not (L.Names[I]='axis_holding_nm') and
        not (L.Names[I]='axis_steps_turn') and not (L.Names[I]='axis_no_load_mm_s') and not (L.Names[I]='axis_curve') and not (L.Names[I]='axis_torque_unit') then L.Delete(I);
    ApplyInputs(L);
    AxisInputChange(nil);
  finally L.Free; end;
end;

function TMultiPhysicsForm.AxisProblem(Stage: Integer): string;
var L: TStringList; C: TAIAxisConfig; M: TAIAxisCommand; Key: string; I: Integer;
begin
  Result := '';
  L := TStringList.Create;
  try
    CollectInputs(L);
    if Ord(FStep) = Ord(tsAxisLoad) + Stage - 1 then
      for I := 0 to High(AxisLabels) do
        if AxisLabels[I].Step = FStep then AxisLabels[I].LabelControl.Font.Color := clSuiteMuted;
    if ReadAxisInputs(L, Stage, C, M, Key) then Exit;
    for I := 0 to High(AxisLabels) do
      if AxisLabels[I].Key = Key then
      begin
        AxisLabels[I].LabelControl.Font.Color := clSuiteDanger;
        Exit(SuiteTr('Preencha ou corrija:') + ' ' + SuiteTr(AxisLabels[I].Caption));
      end;
    Result := SuiteTr('Preencha ou corrija:') + ' ' + Key;
  finally L.Free; end;
end;

procedure TMultiPhysicsForm.AxisCalc;
var L: TStringList; C: TAIAxisConfig; M: TAIAxisCommand; Key: string;
begin
  if FBusy or (SolveThread<>nil) then Exit;
  Chart.Clear;
  AxisTryButton.Visible := False;
  AxisChosenSpeedMS := 0;
  AxisResult := Default(TAIAxisResult);
  AxisChart.SetResult(AxisResult);
  FResultText := '';
  LbAxisConclusion.Caption := ''; LbAxisResult.Caption := '';
  AxisEventButton.Enabled := False; AxisKeepButton.Enabled := False;
  L := TStringList.Create;
  try
    CollectInputs(L);
    if not ReadAxisInputs(L, 3, C, M, Key) then
    begin
      LbAxisConclusion.Caption := AxisProblem(3); LbAxisConclusion.Font.Color := clSuiteDanger;
      SetStatus(LbAxisConclusion.Caption); Exit;
    end;
    AxisLastConfig := C; AxisLastCommand := M;
  finally L.Free; end;
  SolveStart := Now;
  LbAxisConclusion.Caption := SuiteTr('Simulando eixo virtual...');
  LbAxisConclusion.Font.Color := clSuiteText;
  SetStatus(LbAxisConclusion.Caption);
  SetBusy(True);
  SolveThread := TSolveThread.CreateAxis(C,M);
  SolveTimer.Enabled := True;
end;

procedure TMultiPhysicsForm.AxisRender;
var C: TAIAxisConfig; M: TAIAxisCommand; Txt, Conclusion: string; Margin: Double;
begin
  C := AxisLastConfig; M := AxisLastCommand;
  AxisTryButton.Visible := False;
  AxisEventButton.Enabled := False; AxisKeepButton.Enabled := False;
    if not AxisResult.Valid then
    begin
      if AxisResult.Cancelled then LbAxisConclusion.Caption := SuiteTr('Simulação cancelada')
      else LbAxisConclusion.Caption := SuiteTr('Simulação inconclusiva'); LbAxisConclusion.Font.Color := clSuiteDanger;
      LbAxisResult.Caption := SuiteTr(AxisResult.ErrorText);
      SetStatus(LbAxisConclusion.Caption);
      SetBadge(LbAxisConclusion.Caption, clSuiteDanger);
      FResultText := '';
      Exit;
    end;
    if AxisResult.Stalled then
      Txt := Format(SuiteTr('O eixo perde passo aos %.4f s'), [AxisResult.StallTimeS])
    else if AxisResult.LimitReached then
      Txt := Format(SuiteTr('Fim de curso aos %.4f s'), [AxisResult.LimitTimeS])
    else Txt := SuiteTr('Movimento concluido sem perda de passos');
    Conclusion := Txt;
    LbAxisConclusion.Font.Color := clSuiteDanger;
    Margin := AxisLastMargin;
    if not (AxisResult.Stalled or AxisResult.LimitReached or AxisResult.LoadMayFall) then
    begin
      if Margin < 0.30 then begin Conclusion := SuiteTr('Atende no limite'); LbAxisConclusion.Font.Color := clSuiteWarning; end
      else begin Conclusion := SuiteTr('Atende com folga'); LbAxisConclusion.Font.Color := clSuiteSuccess; end;
      Txt := Txt + LineEnding + Conclusion + ' (' + FormatFloat('0.0',100*Margin) + '%)';
    end;
    if AxisResult.Stalled or AxisResult.LimitReached or AxisResult.LoadMayFall then Conclusion := SuiteTr('Não atende') + ': ' + Conclusion;
    if C.Locked and AxisResult.Stalled then Conclusion := SuiteTr('Eixo travado');
    { Risco gravitacional tem precedencia no resumo: pode ocorrer ate parado. }
    if AxisResult.LoadMayFall then Conclusion := SuiteTr('Atenção: a carga pode cair');
    if Length(AxisResult.Samples)>0 then
      Txt := Txt + LineEnding + Format(SuiteTr('Posição final real: %.3f mm de %.3f mm'),[MToMm(AxisResult.Samples[High(AxisResult.Samples)].ActualM),MToMm(M.TargetM)]);
    if (M.TargetM <> M.StartM) and (AxisResult.PeakSpeedMS < M.SpeedMS*(1-1e-8)) then
      Txt := Txt + LineEnding + Format(SuiteTr('Chega a %.1f de %.1f mm/s; percurso curto'),[MToMm(AxisResult.PeakSpeedMS),MToMm(M.SpeedMS)]);
    Txt := Txt + LineEnding + SuiteTr('ESTIMATIVA') + LineEnding +
      Format(SuiteTr('Duração: %.4f s; passos perdidos: %d'), [AxisResult.DurationS, AxisResult.LostSteps]);
    if AxisResult.LoadMayFall then Txt := Txt + LineEnding + SuiteTr('Atenção: a carga pode cair');
    Txt := Txt + LineEnding + SuiteTr('Não simula ressonância, corrente, elasticidade ou temperatura.');
    if AxisChosenSpeedMS>0 then
    begin
      Txt := Txt + LineEnding + Format(SuiteTr('O que resolveria: %.1f mm/s (simulado)'), [MToMm(AxisChosenSpeedMS)]);
      AxisTryButton.Caption := Format(SuiteTr('Testar com %.1f mm/s'),[MToMm(AxisChosenSpeedMS)]);
      AxisTryButton.Visible := True;
    end;
    LbAxisConclusion.Caption := Conclusion;
    LbAxisResult.Caption := Txt;
    AxisEventButton.Enabled := AxisResult.Stalled or AxisResult.LimitReached;
    AxisKeepButton.Enabled := True;
    SetStatus(Conclusion);
    SetTestResult(Txt);
    SetBadge(SuiteTr('Eixo virtual') + ': ' + SuiteTr('ESTIMATIVA'), clSuiteWarning);

end;

procedure TMultiPhysicsForm.AxisKeepClick(Sender: TObject);
begin
  AxisChart.KeepComparison;
end;

procedure TMultiPhysicsForm.AxisEventClick(Sender: TObject);
begin
  AxisChart.ShowEvent;
end;

procedure TMultiPhysicsForm.AxisTryClick(Sender: TObject);
var I: Integer; V: Double;
begin
  V := AxisChosenSpeedMS;
  if V<=0 then Exit;
  AxisChart.KeepComparison;
  for I := 0 to High(FInputs) do
    if FInputs[I].Key = 'axis_speed_mm_s' then
    begin
      TEdit(FInputs[I].Control).Text := FloatToStr(MToMm(V),InvariantFS);
      Break;
    end;
  AxisCalc;
end;

{ ---------------- maquina CNC ---------------- }

procedure TMultiPhysicsForm.BuildCNCPages;
const
  CAP: array[0..7] of string = ('Início do curso (mm)', 'Fim do curso (mm)', 'Zero da peça (mm)', 'Velocidade máxima (mm/min)',
    'Aceleração (mm/s2)', 'Torque do motor (N m)', 'Velocidade sem torque (mm/min)', 'Torque da carga (N m)');
  KEYS: array[0..7] of string = ('min', 'max', 'zero', 'max_speed', 'accel', 'torque', 'no_load_speed', 'load_torque');
var
  S: TScrollBox;
  I, K: Integer;
  D: TCNCSetup;
  V: Double;
begin
  D := DefaultCNCSetup;
  S := Boxes[tsAxes];
  for K := 0 to 2 do Lbl(S, CNC_AXIS[K], 16 + K * 98, 44, 90, 18).Font.Style := [fsBold];
  for I := 0 to 7 do
  begin
    Lbl(S, CAP[I], 16, 64 + I * 50, 290, 18);
    for K := 0 to 2 do
    begin
      case I of
        0: V := D.Axes[K].MinMM;
        1: V := D.Axes[K].MaxMM;
        2: V := D.Offset[K];
        3: V := D.Axes[K].MaxSpeed;
        4: V := D.Axes[K].Accel;
        5: V := D.Axes[K].Torque;
        6: V := D.Axes[K].NoLoadSpeed;
        else V := D.Axes[K].LoadTorque;
      end;
      EdAxis[K, I] := Num(S, '', 16 + K * 98, 64 + I * 50, 90, IfThen(I <= 2, -1e5, 0), 1e6, V, IfThen(I in [5, 7], 3, 1));
      Reg(tsAxes, LowerCase(CNC_AXIS[K]) + '_' + KEYS[I], EdAxis[K, I]);
    end;
  end;
  Lbl(S, 'Zero da peça: onde fica, na máquina, o ponto X0 Y0 Z0 do programa.', 16, 470, 290, 40);

  S := Boxes[tsProgram];
  Btn(S, 'Abrir G-code...', 16, 44, 290, 32, sikFolder, @OpenTextClick);
  MmGCode := TMemo.Create(Self);
  MmGCode.Name := 'GCodeMemo';
  MmGCode.Clear;
  MmGCode.Parent := S;
  MmGCode.SetBounds(16, 86, 290, 460);
  MmGCode.Font.Name := 'Consolas';
  MmGCode.ScrollBars := ssAutoBoth;
  MmGCode.WordWrap := False;
  Reg(tsProgram, 'gcode', MmGCode);

  S := Boxes[tsProgramCheck];
  LbCheck := Lbl(S, '', 16, 44, 290, 170);
  LbCheck.Font.Color := clSuiteText;
  LsIssues := TListBox.Create(Self);
  LsIssues.Name := 'CNCIssues';
  LsIssues.Parent := S;
  LsIssues.SetBounds(16, 220, 290, 220);
  LsIssues.OnClick := @IssueClick;
  Btn(S, 'Verificar de novo', 16, 450, 290, 32, sikSearch, @CheckProgramClick);
  Lbl(S, 'Azul: corte. Verde: movimento rápido. Vermelho: linha com erro. A caixa é o curso da máquina. ' +
    'E só cálculo: nada é enviado para a máquina.', 16, 492, 290, 70);
end;

{ ---------------- netlist ---------------- }

procedure TMultiPhysicsForm.BuildNetPages;
var
  S: TScrollBox;
begin
  S := Boxes[tsNetlist];
  Btn(S, 'Abrir netlist...', 16, 44, 290, 32, sikFolder, @OpenTextClick);
  MmNetlist := TMemo.Create(Self);
  MmNetlist.Name := 'NetlistMemo';
  MmNetlist.Clear;
  MmNetlist.Parent := S;
  MmNetlist.SetBounds(16, 86, 290, 300);
  MmNetlist.Font.Name := 'Consolas';
  MmNetlist.ScrollBars := ssAutoBoth;
  MmNetlist.WordWrap := False;
  Reg(tsNetlist, 'netlist', MmNetlist);
  Lbl(S, 'R, C, L, V, I (DC, SIN, PULSE, AC), D, Q, M, E, S e .model. Uma análise por vez: ' +
    '.tran passo fim, .dc fonte início fim passo ou .ac dec pontos início fim. .probe escolhe os nós do gráfico.', 16, 394, 290, 90);

  S := Boxes[tsNetResult];
  Btn(S, 'Resolver circuito', 16, 44, 290, 34, sikPlay, @CircuitSolveClick).SetLook(sbsSolid, clSuitePrimary, sikPlay);
  LbNet := Lbl(S, '', 16, 90, 290, 380);
  LbNet.Font.Color := clSuiteText;
  Btn(S, 'Exportar CSV', 16, 480, 140, 32, sikExport, @ChartCSVClick);
end;

{ ---------------- utilidades ---------------- }

procedure TMultiPhysicsForm.SetStatus(const S: string);
begin
  StatusLabel.Caption := S;
end;

{ ---------------- teste aberto e suas etapas ---------------- }

procedure TMultiPhysicsForm.Reg(Step: TTestStep; const Key: string; C: TControl);
var
  I: Integer;
begin
  { chave repetida faria um teste ler o campo de outro }
  for I := 0 to High(FInputs) do if FInputs[I].Key = Key then raise Exception.Create('campo repetido: ' + Key);
  SetLength(FInputs, Length(FInputs) + 1);
  FInputs[High(FInputs)].Key := Key;
  FInputs[High(FInputs)].Control := C;
  FInputs[High(FInputs)].Step := Step;
end;

procedure TMultiPhysicsForm.CollectInputs(L: TStrings);
var
  I: Integer;
  C: TControl;
  V: string;
begin
  L.Clear;
  for I := 0 to High(FInputs) do
  begin
    if (L = P.Inputs) and not HasStep(FSteps, FInputs[I].Step) then Continue;
    C := FInputs[I].Control;
    if C is TFloatSpinEdit then V := FloatToStr(TFloatSpinEdit(C).Value, InvariantFS)
    else if C is TSpinEdit then V := IntToStr(TSpinEdit(C).Value)
    else if C = CbAxisTransmission then V := IntToStr(CbAxisTransmission.ItemIndex)
    else if C is TComboBox then V := TComboBox(C).Text
    else if C is TCheckBox then V := IfThen(TCheckBox(C).Checked, '1', '0')
    else if C is TMemo then
      V := StringReplace(StringReplace(TrimRight(TMemo(C).Lines.Text), #13#10, #10, [rfReplaceAll]), #10, '\n', [rfReplaceAll])
    else if C is TEdit then V := Trim(TEdit(C).Text)
    else Continue;
    L.Add(FInputs[I].Key + '=' + V);
  end;
  { placa ou programa trocados pelos botoes da etapa }
  if (L = P.Inputs) and (FKind = tkBoard) and Station.HasBoard and (Station.Board.FileName <> '') and
    (P.TestFiles.IndexOf(Station.Board.FileName) < 0) then
  begin
    for I := P.TestFiles.Count - 1 downto 0 do if not IsFirmwareFile(P.TestFiles[I]) then P.TestFiles.Delete(I);
    P.TestFiles.Insert(0, Station.Board.FileName);
  end;
  if (L = P.Inputs) and (FKind = tkBoard) and (Station.ProgramFile <> '') and (P.TestFiles.IndexOf(Station.ProgramFile) < 0) then
  begin
    { firmware.msfw.json aponta para o .hex: fica o .json }
    for I := P.TestFiles.Count - 1 downto 0 do
      if SameText(ExtractFileExt(P.TestFiles[I]), '.hex') then P.TestFiles.Delete(I);
    if P.TestFiles.Count = 1 then P.TestFiles.Add(Station.ProgramFile);
  end;
end;

procedure TMultiPhysicsForm.ApplyInputs(L: TStrings);
var
  I, K: Integer;
  C: TControl;
  V: string;
  D: Double;
  Old: Boolean;
begin
  Old := FUpdating;
  FUpdating := True;
  try
    for I := 0 to High(FInputs) do
    begin
      K := L.IndexOfName(FInputs[I].Key);
      if K < 0 then Continue;
      V := L.ValueFromIndex[K];
      C := FInputs[I].Control;
      if C is TFloatSpinEdit then begin if TryStrToFloat(V, D, InvariantFS) then TFloatSpinEdit(C).Value := D; end
      else if C is TSpinEdit then TSpinEdit(C).Value := StrToIntDef(V, TSpinEdit(C).Value)
      else if C = CbAxisTransmission then CbAxisTransmission.ItemIndex := EnsureRange(StrToIntDef(V, -1), -1, 1)
      else if C = CbAxisTorqueUnit then CbAxisTorqueUnit.ItemIndex := CbAxisTorqueUnit.Items.IndexOf(V)
      else if C is TComboBox then begin if TComboBox(C).Items.IndexOf(V) >= 0 then TComboBox(C).ItemIndex := TComboBox(C).Items.IndexOf(V); end
      else if C is TCheckBox then TCheckBox(C).Checked := V = '1'
      else if C is TMemo then TMemo(C).Text := StringReplace(V, '\n', LineEnding, [rfReplaceAll])
      else if C is TEdit then TEdit(C).Text := V;
    end;
  finally
    FUpdating := Old;
  end;
  EnvChange(nil);
end;

procedure TMultiPhysicsForm.MarkSaved;
begin
  CollectInputs(P.Inputs);
  SavedState := P.ToJSON;
  P.Modified := False;
end;

function TMultiPhysicsForm.IsModified: Boolean;
begin
  CollectInputs(P.Inputs);
  Result := P.ToJSON <> SavedState;
end;

function TMultiPhysicsForm.DiscardOk: Boolean;
begin
  Result := (FKind = tkNone) or not IsModified or
    (MessageDlg('MultiPhysics', 'Descartar as alteracoes do teste atual?', mtConfirmation, [mbYes, mbNo], 0) = mrYes);
end;

{ troca pecas e condicoes sem perder a identificacao do teste }
procedure TMultiPhysicsForm.ReplaceModel(const State: string);
var
  Kind, Desc, Nm, FN, Fs, Ins: string;
  D: TDateTime;
begin
  Kind := P.TestKind; Desc := P.TestDescription; Nm := P.Name; FN := P.FileName; D := P.TestDate;
  Fs := P.TestFiles.Text; Ins := P.Inputs.Text;
  P.FromJSON(State);
  P.TestKind := Kind; P.TestDescription := Desc; P.Name := Nm; P.FileName := FN; P.TestDate := D;
  P.TestFiles.Text := Fs; P.Inputs.Text := Ins;
end;

procedure TMultiPhysicsForm.AddTestFile(const FN: string);
begin
  if P.TestFiles.IndexOf(FN) < 0 then P.TestFiles.Add(FN);
end;

procedure TMultiPhysicsForm.ShowWizard(AShow: Boolean);
begin
  if AShow then Wizard.CanCancel := FKind <> tkNone;
  Wizard.Visible := AShow;
  Toolbar.Visible := not AShow;
  Toolbar.Top := Header.Height;
  Footer.Visible := not AShow;
  Sidebar.Visible := not AShow;
  Pages.Visible := not AShow;
  Work.Visible := not AShow;
  Badge.Visible := not AShow;
  NextBtn.Visible := not AShow;
  BackBtn.Visible := not AShow;
end;

{ mostra as etapas do tipo escolhido }
procedure TMultiPhysicsForm.EnterTest(Kind: TTestKind);
var
  S: TTestStep;
  Mech: Boolean;
begin
  FKind := Kind;
  P.TestKind := TEST_INFO[Kind].Code;
  FSteps := StepsOf(Kind, P.PartCount > 1);
  for S := Low(TTestStep) to High(TTestStep) do Titles[S].Caption := SuiteTr(StepTitle(Kind, S));
  LbKind.Caption := SuiteTr(TEST_INFO[Kind].Title) + LineEnding + SuiteTr(TEST_INFO[Kind].Description);
  Mech := Kind = tkThermoMech;
  EdStressFree.Visible := Mech; LbStressFree.Visible := Mech;
  BendBox.Visible := FKind in [tkStatic, tkContact, tkThermoMech];
  PlaceBox.Visible := BendBox.Visible;
  BCBox.Top := IfThen(BendBox.Visible, 44 + PLACE_H + BEND_H, 44);
  CkPlaceRamp.Visible := FKind <> tkThermoMech;
  SetPlaceMode(0);
  CkBendRamp.Visible := FKind <> tkThermoMech;
  CkBendRamp.Checked := CkBendRamp.Visible;
  EdModes.Visible := Kind = tkModal; LbModes.Visible := Kind = tkModal;
  CbCutAxis.Visible := Kind = tkCFD; EdCutPos.Visible := Kind = tkCFD;
  LbCut.Visible := Kind = tkCFD; LbCutPos.Visible := Kind = tkCFD;
  Tree.Visible := IsPartsKind(Kind);
  Chart.Clear;
  Chart.Title := '';
  FResultText := '';
  AxisResult := Default(TAIAxisResult);
  AxisChart.Reset;
  FillBCKinds;
  ShowWizard(False);
end;

procedure TMultiPhysicsForm.StartTest(Kind: TTestKind; ADate: TDateTime; const Desc: string; Files: TStrings; Example: Boolean);
var
  I, Pass: Integer;
begin
  RuntimeTimer.Enabled := False;
  HistoryLoading := True;
  try
    View.SetMesh(nil);
    View.Message := '';
    P.Clear;
    Run.Mesh.Clear;
    HasResult := False;
    HasCFD := False;
    SetBadge('Sem resultado', clSuiteFaint);
    Log.Clear;
    SetStatus('');
    Station.CloseAll;
    Machine.Clear;
    EdPartID.Text := '';
    ApplyInputs(DefaultInputs);
    P.TestKind := TEST_INFO[Kind].Code;
    P.TestDate := ADate;
    P.TestDescription := Desc;
    P.Name := TEST_INFO[Kind].Title + ' ' + FormatDateTime('yyyy-mm-dd', ADate);
    if NewDestination <> '' then
    begin
      P.FileName := NewDestination;
      P.Name := ChangeFileExt(ExtractFileName(NewDestination), '');
    end;
    if Kind in [tkCFD, tkDrag] then CbEnv.ItemIndex := 0;
    if Kind = tkFloat then CbEnv.ItemIndex := 1;
    EnvChange(nil);
    EnterTest(Kind);
    if Example then LoadExample(Kind);
    if Files <> nil then
      { a placa antes do programa }
      for Pass := 0 to 1 do
        for I := 0 to Files.Count - 1 do
          if SameText(ExtractFileExt(Files[I]), '.hex') = (Pass = 1) then LoadTestFile(Files[I]);
  finally
    HistoryLoading := False;
  end;
  RefreshAll;
  if P.PartCount > 0 then MeshClick(nil);
  ApplyPendingHeat;
  ResetHistory;
  if NewDestination <> '' then SavedState := '';
  NewDestination := '';
  RefreshTree;
  ShowStep(FSteps[1]);
end;

procedure TMultiPhysicsForm.WizardStart(Sender: TObject);
begin
  if not DiscardOk then Exit;
  StartTest(Wizard.Kind, Wizard.TestDate, Wizard.Description, Wizard.Files, Wizard.UseExample);
end;

procedure TMultiPhysicsForm.WizardOpen(Sender: TObject);
begin
  OpenClick(nil);
end;

procedure TMultiPhysicsForm.WizardCancel(Sender: TObject);
begin
  PendingHeat := 0;
  ShowWizard(False);
  ShowStep(FStep);
end;

procedure TMultiPhysicsForm.LangChange(Sender: TObject);
var
  S: TTestStep;
  Old: Boolean;
begin
  Old := FUpdating;
  FUpdating := True;
  try
    SuiteTranslateForm(Self);
  finally
    FUpdating := Old;
  end;
  FillLoadCombos;
  UpdateViewHelp;
  AxisTranslate;
  AxisChart.Invalidate;
  if FKind = tkNone then Exit;
  AxisRefreshInputs;
  if (FKind = tkVirtualAxis) and (FStep = tsAxisResult) and not FBusy then
    if AxisResult.Valid or (AxisResult.ErrorText<>'') then AxisRender;
  for S := Low(TTestStep) to High(TTestStep) do Titles[S].Caption := SuiteTr(StepTitle(FKind, S));
  LbKind.Caption := SuiteTr(TEST_INFO[FKind].Title) + LineEnding + SuiteTr(TEST_INFO[FKind].Description);
  if FStep = tsLoads then begin UpdateBCUnits; ShowMarks; end;
  if (FStep = tsResults) and HasResult and not FBusy then ShowResultField;
  UpdateNav;
end;

procedure TMultiPhysicsForm.TestDataChange(Sender: TObject);
begin
  if FUpdating then Exit;
  P.Name := EdProjectName.Text;
  if EdTestDate.Date = NullDate then P.TestDate := 0 else P.TestDate := EdTestDate.Date;
  P.TestDescription := Trim(MmTestDesc.Text);
  UpdateNav;
end;

procedure TMultiPhysicsForm.StressFreeChange(Sender: TObject);
begin
  if FUpdating or HistoryLoading then Exit;
  P.StressFreeTemp := EdStressFree.Value;
  RefreshTree;
end;

procedure TMultiPhysicsForm.LoadTestFile(const FN: string);
var
  Ext: string;
  Draft: TPhysicsProject;
begin
  Ext := LowerCase(ExtractFileExt(FN));
  try
    if Ext = '.massembly' then ImportAssemblyFile(FN)
    else if Ext = '.mcad' then ImportMCADFile(FN)
    else if Ext = MPHYS_EXT then
    begin
      Draft := TPhysicsProject.Create;
      try
        Draft.LoadFromFile(FN);
        ReplaceModel(Draft.ToJSON(False));
      finally
        Draft.Free;
      end;
      AddTestFile(FN);
      RefreshAll;
    end
    else if FKind = tkBoard then
    begin
      if IsBoardFile(FN) then Station.LoadBoard(FN) else Station.LoadProgram(FN);
      AddTestFile(FN);
    end
    else if FKind = tkCNC then begin MmGCode.Lines.LoadFromFile(FN); AddTestFile(FN); end
    else if FKind = tkNetlist then begin MmNetlist.Lines.LoadFromFile(FN); AddTestFile(FN); end;
    Log.Lines.Add('Arquivo do teste: ' + FN);
  except
    on E: Exception do
    begin
      Log.Lines.Add('Erro ao abrir ' + FN + ': ' + E.Message);
      SetStatus(E.Message);
    end;
  end;
  LsTestFiles.Items.Assign(P.TestFiles);
end;

{ placa de exemplo: ao lado do programa instalado ou na arvore do projeto }
function TMultiPhysicsForm.BoardExampleFile: string;
const
  REL = 'projects/samples/arduino/01_semaforo/semaforo.mpcb';
var
  Base: string;
  I: Integer;
begin
  Base := ExtractFilePath(ParamStr(0));
  for I := 0 to 4 do
  begin
    Result := IncludeTrailingPathDelimiter(Base) + SetDirSeparators(REL);
    if FileExists(Result) then Exit;
    Base := ExtractFileDir(ExcludeTrailingPathDelimiter(Base));
    if Base = '' then Break;
  end;
  Result := '';
end;

procedure TMultiPhysicsForm.LoadExample(Kind: TTestKind);
var
  AxisInputs: TStringList;
  Part: TPhysicsPart;
  B: TBoundaryCondition;

  procedure Add(const ID, Nm, Mat: string; const Prim: TGeoPrimitive);
  begin
    Part := TPhysicsPart.Create;
    Part.ID := ID; Part.Name := Nm;
    Part.Material := MaterialByIndex(FindMaterial(Mat));
    Part.AddPrimitive(Prim);
    P.AddPart(Part);
  end;

begin
  P.Settings.MeshSize := 0.005;
  case Kind of
    tkStatic, tkThermal, tkThermoMech, tkModal:
      begin
        Add('VIGA', 'Viga de aço 200 x 10 x 20 mm', 'Aco carbono', BoxPrim('b', V3(0, 0, 0), V3(0.2, 0.01, 0.02)));
        if Kind <> tkThermal then P.AddBC(NewBC('Engaste', 'VIGA', 'xmin', bkFixed));
        if Kind in [tkStatic, tkThermoMech] then
        begin
          B := NewBC('Carga na ponta', 'VIGA', 'xmax', bkForce); B.Z := -100; P.AddBC(B);
        end;
        if Kind in [tkThermal, tkThermoMech] then
        begin
          B := NewBC('Base quente', 'VIGA', 'xmin', bkTemperature); B.Value := 80; P.AddBC(B);
          B := NewBC('Ar ambiente', 'VIGA', '', bkConvection); B.Value := 15; B.Value2 := 20; P.AddBC(B);
        end;
      end;
    tkContact:
      begin
        Add('BASE', 'Base de aço 120 x 80 x 10 mm', 'Aco carbono', BoxPrim('b', V3(0, 0, 0), V3(0.12, 0.08, 0.01)));
        Add('COLUNA', 'Coluna de alumínio 20 x 20 x 100 mm', 'Aluminio', BoxPrim('c', V3(0.05, 0.03, 0.01), V3(0.02, 0.02, 0.1)));
        P.AddBC(NewBC('Base presa', 'BASE', 'zmin', bkFixed));
        B := NewBC('Empurrão no topo', 'COLUNA', 'zmax', bkForce); B.X := 100; P.AddBC(B);
        DetectContacts(P, 0.0002, nil);
        P.Settings.MeshSize := 0.008;
      end;
    tkCFD:
      begin
        Add('CILINDRO', 'Cilindro D 100 x 120 mm', 'Aco carbono', CylPrim('c', 'Z', V3(0, 0, 0), 0.05, 0.12));
        P.Settings.MeshSize := 0.01;
      end;
    tkFloat:
      begin
        Add('CASCO', 'Bloco de madeira 1000 x 400 x 200 mm', 'Madeira generica', BoxPrim('b', V3(0, -0.2, 0), V3(1, 0.4, 0.2)));
        P.Settings.MeshSize := 0.05;
      end;
    tkVirtualAxis:
      begin
        AxisInputs := TStringList.Create;
        try
          AxisReferenceInputs(AxisInputs);
          ApplyInputs(AxisInputs);
        finally
          AxisInputs.Free;
        end;
      end;
    tkCNC: MmGCode.Text := DEMO_GCODE;
    tkNetlist: MmNetlist.Text := DEMO_NETLIST;
    tkBoard:
      if BoardExampleFile <> '' then
      begin
        LoadTestFile(BoardExampleFile);
        LoadTestFile(ChangeFileExt(BoardExampleFile, '.hex'));
      end;
  end;
end;

{ calor do motor levado para a primeira peca do teste termico }
procedure TMultiPhysicsForm.ApplyPendingHeat;
var
  B: TBoundaryCondition;
begin
  if (PendingHeat <= 0) or not (FKind in [tkThermal, tkThermoMech]) or (P.PartCount = 0) then Exit;
  B := NewBC('Perdas do motor', P.Part(0).ID, '', bkHeatPower);
  B.Value := PendingHeat;
  P.AddBC(B);
  Log.Lines.Add(Format('Perdas do motor: %.3f W em %s', [PendingHeat, P.Part(0).ID]));
  PendingHeat := 0;
  RefreshBCList;
  RefreshTree;
end;

function TMultiPhysicsForm.FEMKind: TAnalysisKind;
begin
  case FKind of
    tkThermal: Result := akThermal;
    tkThermoMech: Result := akThermoMechanical;
    tkModal: Result := akModal;
    else Result := akStatic;
  end;
end;

{ so as condicoes que o tipo de teste usa; e as que o arquivo ja tiver }
procedure TMultiPhysicsForm.FillBCKinds;
var
  K: TBoundaryKind;
  Kinds: TBoundaryKinds;
  I: Integer;
  Old: string;
const
  ORDER: array[0..8] of TBoundaryKind = (bkFixed, bkDisplacement, bkForce, bkPressure, bkGravity, bkTemperature,
    bkHeatFlux, bkConvection, bkHeatPower);
begin
  Kinds := AllowedBC(FKind);
  for I := 0 to P.BCCount - 1 do Include(Kinds, P.BC(I).Kind);
  Old := CbBCKind.Text;
  CbBCKind.Items.Clear;
  FBCKinds := nil;
  for K in ORDER do
    if K in Kinds then
    begin
      SetLength(FBCKinds, Length(FBCKinds) + 1);
      FBCKinds[High(FBCKinds)] := K;
      CbBCKind.Items.Add(BoundaryKindName(K));
    end;
  CbBCKind.ItemIndex := Max(0, CbBCKind.Items.IndexOf(Old));
  UpdateBCUnits;
end;

function TMultiPhysicsForm.StepIndex: Integer;
begin
  for Result := 0 to High(FSteps) do if FSteps[Result] = FStep then Exit;
  Result := 0;
end;

{ o que falta para a etapa valer; '' = pronta }
function TMultiPhysicsForm.StepProblem(S: TTestStep): string;
var
  I: Integer;
  L: TStringList;
  Loads: Boolean;
begin
  Result := '';
  case S of
    tsParts:
      begin
        Result := 'adicione ou importe ao menos uma peça';
        for I := 0 to P.PartCount - 1 do if not P.Part(I).Suppressed then Exit('');
      end;
    tsContacts:
      if (FKind = tkContact) and (P.ContactCount = 0) then Result := 'detecte os contatos entre as peças';
    tsLoads:
      begin
        ApplySettingsFromUI;
        L := TStringList.Create;
        try
          if not P.Validate(L) then Exit(L[0]);
        finally
          L.Free;
        end;
        if FKind = tkModal then
        begin
          for I := 0 to P.BCCount - 1 do if P.BC(I).Kind in [bkFixed, bkDisplacement] then Exit;
          Exit('fixe ao menos uma face');
        end;
        if FKind in [tkStatic, tkContact] then
        begin
          { existe a carga, mas em zero: o calculo so devolveria zeros }
          Loads := False;
          for I := 0 to P.BCCount - 1 do Loads := Loads or (P.BC(I).Kind in [bkForce, bkPressure, bkGravity]);
          if not HasMechanicalLoad(P) then
            if Loads then Result := 'a força está em zero, e sem carga a peça não flete: informe a força em N'
            else Result := 'inclua uma força, pressão, gravidade ou deslocamento';
        end;
      end;
    tsMesh: if Run.Mesh.ElemCount = 0 then Result := 'gere a malha';
    tsSolve: if not HasResult then Result := 'clique em Analisar';
    tsFluid:
      if (FKind = tkFloat) and (Scenario.Environment.Density <= 0) then Result := 'escolha um fluido com densidade'
      else if FKind = tkCFD then
      begin
        if Scenario.Environment.Density <= 0 then Result := 'vácuo não tem escoamento: escolha ar ou água'
        else if EdFlow.Value = 0 then Result := 'informe a velocidade do fluido';
      end;
    tsTunnel: if not HasCFD then Result := 'clique em Simular';
    tsAxes:
      for I := 0 to 2 do
        if EdAxis[I, 1].Value <= EdAxis[I, 0].Value then Result := 'o fim do curso deve ser maior que o início no eixo ' + CNC_AXIS[I];
    tsProgram: if Trim(MmGCode.Text) = '' then Result := 'abra ou digite o G-code';
    tsBoardFile: if not Station.HasBoard then Result := 'abra a placa';
    tsNetlist: if Trim(MmNetlist.Text) = '' then Result := 'abra ou digite a netlist';
    tsAxisLoad: Result := AxisProblem(1);
    tsAxisMotor: Result := AxisProblem(2);
    tsAxisMove: Result := AxisProblem(3);
  end;
end;

procedure TMultiPhysicsForm.UpdateNav;
var
  I, Bad: Integer;
begin
  if (Wizard = nil) or (FKind = tkNone) then Exit;
  Bad := Length(FSteps);
  for I := High(FSteps) downto 0 do if StepProblem(FSteps[I]) <> '' then Bad := I;
  for I := 0 to MAX_STEPS - 1 do
  begin
    Nav[I].Visible := I <= High(FSteps);
    if not Nav[I].Visible then Continue;
    Nav[I].Caption := Format('%d  %s', [I + 1, SuiteTr(StepTitle(FKind, FSteps[I]))]);
    if FSteps[I] = FStep then Nav[I].SetLook(sbsSolid, clSuitePrimary, StepIcon(FSteps[I]))
    else if I > Bad then Nav[I].SetLook(sbsOutline, clSuiteNeutral, StepIcon(FSteps[I]))
    else if I < StepIndex then Nav[I].SetLook(sbsSoft, clSuiteSuccess, StepIcon(FSteps[I]))
    else Nav[I].SetLook(sbsSoft, clSuitePrimary, StepIcon(FSteps[I]));
  end;
  Tree.Top := 60 + 37 * Length(FSteps) + 12;
  Tree.Height := Max(80, Sidebar.ClientHeight - Tree.Top - 12);
  LbTest.Caption := SuiteTr(TEST_INFO[FKind].Title);
  if P.TestDate = 0 then LbTestDate.Caption := SuiteTr('sem data')
  else LbTestDate.Caption := FormatDateTime('dd"/"mm"/"yyyy', P.TestDate);
  BackBtn.Enabled := (StepIndex > 0) and not FBusy;
  if FBusy then
  begin
    NextBtn.Caption := SuiteTr('Cancelar');
    NextBtn.SetLook(sbsSolid, clSuiteDanger, sikStop);
  end
  else if (FStep = tsSolve) and not HasResult then
  begin
    NextBtn.Caption := SuiteTr('Analisar');
    NextBtn.SetLook(sbsSolid, clSuitePrimary, sikPlay);
  end
  else if (FStep = tsTunnel) and not HasCFD then
  begin
    NextBtn.Caption := SuiteTr('Simular');
    NextBtn.SetLook(sbsSolid, clSuitePrimary, sikPlay);
  end
  else if (FStep = tsAxisResult) and not AxisResult.Valid then
  begin
    NextBtn.Caption := SuiteTr('Simular');
    NextBtn.SetLook(sbsSolid, clSuitePrimary, sikPlay);
  end
  else if StepIndex = High(FSteps) then
  begin
    NextBtn.Caption := SuiteTr('Documento');
    NextBtn.SetLook(sbsSolid, clSuiteSuccess, sikFile);
  end
  else
  begin
    NextBtn.Caption := SuiteTr('Avançar');
    NextBtn.SetLook(sbsSolid, clSuitePrimary, sikArrowRight);
  end;
  if FStep = tsSolve then
    LbReady.Caption := Format('%s: %d peça(s), %d condição(ões), malha de %d nos.', [SuiteTr(TEST_INFO[FKind].Title),
      P.PartCount, P.BCCount, Run.Mesh.NodeCount]);
end;

{ clique do usuario: nao pula etapa incompleta }
procedure TMultiPhysicsForm.GoStep(S: TTestStep);
var
  I: Integer;
  Msg: string;
begin
  if FBusy then Exit;
  for I := 0 to High(FSteps) do
  begin
    if FSteps[I] = S then Break;
    Msg := StepProblem(FSteps[I]);
    if Msg = '' then Continue;
    { malha some ao desfazer: refaz sem incomodar }
    if FSteps[I] = tsMesh then
    begin
      MeshClick(nil);
      if StepProblem(tsMesh) = '' then Continue;
    end;
    if FSteps[I] <> FStep then ShowStep(FSteps[I]);
    SetStatus(SuiteTr(StepTitle(FKind, FSteps[I])) + ': ' + SuiteTr(Msg) + '.');
    Exit;
  end;
  ShowStep(S);
end;

procedure TMultiPhysicsForm.NextClick(Sender: TObject);
begin
  if FBusy or ((FStep = tsSolve) and not HasResult) then
  begin
    if not FBusy and (StepProblem(tsLoads) <> '') then GoStep(tsSolve) else SolveClick(nil);
  end
  else if (FStep = tsTunnel) and not HasCFD then StartCFD(False)
  else if (FStep = tsAxisResult) and not AxisResult.Valid then AxisCalc
  else if StepIndex = High(FSteps) then ReportClick(nil)
  else GoStep(FSteps[StepIndex + 1]);
end;

procedure TMultiPhysicsForm.BackClick(Sender: TObject);
begin
  if StepIndex > 0 then ShowStep(FSteps[StepIndex - 1]);
end;

function TMultiPhysicsForm.CenterControl: TWinControl;
begin
  if Station.Center.Visible then Result := Station.View
  else if View.Visible then Result := View
  else if AxisChart.Visible then Result := AxisChart
  else Result := Chart;
end;

procedure TMultiPhysicsForm.SetTestResult(const S: string);
begin
  FResultText := S;
  SetBadge(TEST_INFO[FKind].Title + ': ESTIMATIVA', clSuiteWarning);
end;

procedure TMultiPhysicsForm.ShowStep(S: TTestStep);
begin
  if FKind = tkNone then Exit;
  if not HasStep(FSteps, S) then S := FSteps[0];
  FStep := S;
  Sidebar.Visible := True; Pages.Visible := True;
  Pages.ActivePageIndex := Ord(S);
  SuiteTranslateForm(Boxes[S]);
  Station.Center.Visible := FKind = tkBoard;
  AxisChart.Visible := S = tsAxisResult;
  { O eixo virtual tem o resumo no painel direito. Liberar toda a altura
    dos gráficos apenas nessa etapa; conservar o log dos demais ensaios. }
  Log.Visible := S <> tsAxisResult;
  LogSplit.Visible := Log.Visible;
  AxisSketch.Visible := S = tsAxisLoad;
  if (FKind = tkMotor) and (S = tsMotorRun) and (Run.Mesh.FaceCount > 0) then
  begin
    View.Align := alLeft;
    View.Width := Max(280, Work.ClientWidth div 2);
    View.Visible := True;
    Chart.Align := alClient;
    Chart.Visible := True;
  end
  else
  begin
    View.Align := alClient;
    View.Visible := (IsPartsKind(FKind) and (S <> tsFloat)) or (S = tsProgramCheck);
    Chart.Align := alClient;
    Chart.Visible := not View.Visible and not Station.Center.Visible and not AxisChart.Visible and not AxisSketch.Visible;
  end;
  if S <> tsLoads then SetPlaceMode(0) else UpdateViewHelp;
  if FKind = tkVirtualAxis then AxisRefreshInputs;
  ViewBar.Visible := View.Visible;
  StudyBar.Visible := False;
  if S <> tsMotorRun then RuntimeTimer.Enabled := False;
  if S <> tsBoardRun then Station.Pause;
  if IsPartsKind(FKind) and (P.PartCount > 0) and (Run.Mesh.ElemCount = 0) and not FBusy then MeshClick(nil);
  case S of
    tsLoads: ShowMarks;
    tsResults: ShowResultField;
    tsLifeResult: LifeCalc;
    tsBody: EstimateClick(nil);
    tsFloat: AssemblyFlotationClick(nil);
    tsProgramCheck: CheckProgramClick(nil);
    tsMachine: if Machine.AxisCount = 0 then MachineCreateClick(nil);
    tsNetResult: CircuitSolveClick(nil);
    tsAxisResult: AxisCalc;
    tsBoardCheck: if Station.HasBoard then begin Station.Analyze; SetBadge(TEST_INFO[FKind].Title + ': ESTIMATIVA', clSuiteWarning); end;
    tsMotorRun: if MotorTime = 0 then RuntimeStopClick(nil);
    tsMotor: MotorTime := 0;
  end;
  UpdateNav;
end;

procedure TMultiPhysicsForm.NavClick(Sender: TObject);
begin
  if TComponent(Sender).Tag <= High(FSteps) then GoStep(FSteps[TComponent(Sender).Tag]);
end;

function TMultiPhysicsForm.SelectedPart: TPhysicsPart;
begin
  Result := nil;
  if (LbParts.ItemIndex >= 0) and (LbParts.ItemIndex < P.PartCount) then Result := P.Part(LbParts.ItemIndex);
end;

procedure TMultiPhysicsForm.RefreshAll;
begin
  FUpdating := True;
  try
    EdProjectName.Text := P.Name;
    EdMeshSize.Value := MToMm(P.Settings.MeshSize);
    CkQuadratic.Checked := P.Settings.Quadratic;
    CkConvergence.Checked := P.Settings.CheckConvergence;
    EdModes.Value := Max(1.0, P.Settings.Modes);
    { 0 = sem data; mostrar 30/12/1899 seria falso }
    if P.TestDate = 0 then EdTestDate.Date := NullDate else EdTestDate.Date := P.TestDate;
    MmTestDesc.Text := P.TestDescription;
    LsTestFiles.Items.Assign(P.TestFiles);
    if IsNan(P.StressFreeTemp) then EdStressFree.Value := P.Environment.AmbientTemperature
    else EdStressFree.Value := P.StressFreeTemp;
    CbSolver.ItemIndex := EnsureRange(P.Settings.Solver, 0, 1);
  finally
    FUpdating := False;
  end;
  FillBCKinds;
  RefreshPartLists;
  RefreshBCList;
  RefreshContacts;
  RefreshTree;
end;

procedure TMultiPhysicsForm.RefreshContacts;
var
  I: Integer;
begin
  LbContacts.Items.BeginUpdate;
  try
    LbContacts.Items.Clear;
    for I := 0 to P.ContactCount - 1 do
      LbContacts.Items.Add(P.Contact(I).Name + ' (colado)');
  finally
    LbContacts.Items.EndUpdate;
  end;
end;

procedure TMultiPhysicsForm.ApplyMCADColors;
var
  I: Integer;
begin
  if not FMCADInfo.Ok then Exit;
  for I := 0 to High(FMCADInfo.Parts) do
    if FMCADInfo.Parts[I].Color <> clNone then
      View.SetPartColor(I, FMCADInfo.Parts[I].Color);
end;

procedure TMultiPhysicsForm.ImportMCADFile(const FN: string);
var
  L: TStringList;
  I: Integer;
begin
  L := TStringList.Create;
  try
    Screen.Cursor := crHourGlass;
    try
      if not multiphysics_mcad_import.ImportMCADFile(FN, P, Run.Mesh, L, FMCADInfo) then
      begin
        MessageDlg(SuiteTr('Importar MultiCAD'), Format(SuiteTr('Nenhuma peça sólida encontrada em %s.'), [FN]) + LineEnding + L.Text, mtWarning, [mbOK], 0);
        Exit;
      end;
    finally
      Screen.Cursor := crDefault;
    end;
    AddTestFile(FN);
    Log.Lines.Add('--- Importação MultiCAD ---');
    for I := 0 to L.Count - 1 do Log.Lines.Add(L[I]);
    HasResult := False;
    View.SetMesh(Run.Mesh);
    ApplyMCADColors;
    View.Message := P.Name + ' (MultiCAD)';
    RefreshAll;
    RefreshTree;
    SetStatus(Format(SuiteTr('Modelo MultiCAD importado: %d peças, %d faces.'), [P.PartCount, Run.Mesh.FaceCount]));
  finally
    L.Free;
  end;
end;

procedure TMultiPhysicsForm.ViewHideFaceClick(Sender: TObject);
var
  T: Integer;
begin
  T := View.SelectedTag;
  if T < 0 then
  begin
    SetStatus(SuiteTr('Clique em uma face na vista 3D para ocultar.'));
    Exit;
  end;
  View.SetFaceTagVisible(T, False);
  View.SelectedTag := -1;
  SetStatus('Face ocultada (simulação mantida).');
end;

procedure TMultiPhysicsForm.ViewHidePartClick(Sender: TObject);
var
  T, F, PIdx: Integer;
begin
  T := View.SelectedTag;
  if T < 0 then
  begin
    SetStatus(SuiteTr('Clique em uma peça na vista 3D para ocultar.'));
    Exit;
  end;
  PIdx := -1;
  for F := 0 to Run.Mesh.FaceCount - 1 do
    if (Run.Mesh.Faces[F].Tag = T) and (Run.Mesh.Faces[F].Elem >= 0) and (Run.Mesh.Faces[F].Elem < Run.Mesh.ElemCount) then
    begin
      PIdx := Run.Mesh.Elems[Run.Mesh.Faces[F].Elem].Part;
      Break;
    end;
  if PIdx < 0 then Exit;
  View.SetPartVisible(PIdx, False);
  View.SelectedTag := -1;
  SetStatus(Format('Peça "%s" ocultada (simulação mantida).', [Run.Mesh.PartNames[PIdx]]));
end;

procedure TMultiPhysicsForm.ViewShowAllClick(Sender: TObject);
begin
  View.ShowAllHidden;
  SetStatus('Todas as peças e faces visíveis.');
end;

procedure TMultiPhysicsForm.ImportAssemblyFile(const FN: string);
var
  L: TStringList;
  Draft: TPhysicsProject;
  I: Integer;
begin
  L := TStringList.Create;
  Draft := TPhysicsProject.Create;
  try
    try
      Screen.Cursor := crHourGlass;
      try
        if not multiphysics_assembly_import.ImportAssemblyFile(FN, Draft, L) then
        begin
          MessageDlg('Importar montagem', 'Nenhuma peça com geometria na montagem.'#13#10 + L.Text, mtWarning, [mbOK], 0);
          Exit;
        end;
      finally
        Screen.Cursor := crDefault;
      end;
      ReplaceModel(Draft.ToJSON(False));
      P.AssemblyFile := FN;
      AddTestFile(FN);
      Log.Lines.Add('--- Importação ---');
      for I := 0 to L.Count - 1 do Log.Lines.Add(L[I]);
      HasResult := False;
      View.SetMesh(nil);
      RefreshAll;
      MeshClick(nil);
      ResetHistory;
      SavedState := '';
      ApplyPendingHeat;
      RefreshTree;
      SetStatus(Format('Montagem importada: %d peças, %d contatos. Confira materiais e fixações.', [P.PartCount, P.ContactCount]));
    except
      on E: Exception do MessageDlg('Não foi possível importar', E.Message, mtError, [mbOK], 0);
    end;
  finally
    Draft.Free;
    L.Free;
  end;
end;

procedure TMultiPhysicsForm.RefreshTree;
var
  R, N: TTreeNode;
  I: Integer;
  B: TBoundaryCondition;
begin
  RecordHistory;
  Tree.Items.BeginUpdate;
  try
    Tree.Items.Clear;
    R := Tree.Items.Add(nil, P.Name);
    N := Tree.Items.AddChild(R, Format('Peças (%d)', [P.PartCount]));
    for I := 0 to P.PartCount - 1 do
      Tree.Items.AddChild(N, P.Part(I).ID + ' - ' + P.Part(I).Material.Name);
    N := Tree.Items.AddChild(R, Format('Condições (%d)', [P.BCCount]));
    for I := 0 to P.BCCount - 1 do
    begin
      B := P.BC(I);
      Tree.Items.AddChild(N, B.Name + ' (' + BoundaryKindName(B.Kind) + ')');
    end;
    N := Tree.Items.AddChild(R, Format('Contatos (%d)', [P.ContactCount]));
    for I := 0 to P.ContactCount - 1 do Tree.Items.AddChild(N, P.Contact(I).Name);
    if HasResult then
      Tree.Items.AddChild(R, 'Resultado: ' + AnalysisKindName(Run.Kind) + ' - ' + FidelityName(Run.Fidelity))
    else if HasCFD then
      Tree.Items.AddChild(R, 'Resultado: escoamento externo (CFD) - ESTIMATIVA');
    R.Expand(True);
  finally
    Tree.Items.EndUpdate;
  end;
  if P.FileName <> '' then InfoLabel.Caption := P.FileName + IfThen(IsModified, ' (alterado)', '')
  else InfoLabel.Caption := SuiteTr('Teste ainda não salvo');
  { pecas acrescentadas: a etapa Contatos aparece ou some }
  if FKind <> tkNone then FSteps := StepsOf(FKind, P.PartCount > 1);
  UpdateNav;
end;

procedure TMultiPhysicsForm.RefreshPartLists;
var
  I, Sel, MSel: Integer;
  Txt: string;
begin
  Sel := LbParts.ItemIndex; MSel := LbMatParts.ItemIndex;
  LbParts.Items.BeginUpdate; LbMatParts.Items.BeginUpdate;
  try
    LbParts.Items.Clear; LbMatParts.Items.Clear;
    CbBCPart.Items.Clear;
    for I := 0 to P.PartCount - 1 do
    begin
      Txt := Format('%s  (%s, %.3f kg)', [P.Part(I).ID, P.Part(I).Material.Name, P.Part(I).Mass]);
      if P.Part(I).Suppressed then Txt := Txt + ' [suprimida]';
      LbParts.Items.Add(Txt);
      LbMatParts.Items.Add(P.Part(I).ID + ' - ' + P.Part(I).Material.Name);
      CbBCPart.Items.Add(P.Part(I).ID);
    end;
  finally
    LbParts.Items.EndUpdate; LbMatParts.Items.EndUpdate;
  end;
  if (Sel >= 0) and (Sel < LbParts.Count) then LbParts.ItemIndex := Sel;
  if (MSel >= 0) and (MSel < LbMatParts.Count) then LbMatParts.ItemIndex := MSel;
  if (CbBCPart.ItemIndex < 0) and (CbBCPart.Items.Count > 0) then CbBCPart.ItemIndex := 0;
  RefreshFaceCombo;
  if EdPartID.Text = '' then EdPartID.Text := 'PECA' + IntToStr(P.PartCount + 1);
end;

procedure TMultiPhysicsForm.RefreshBCList;
var
  I, Sel: Integer;
  B: TBoundaryCondition;
begin
  Sel := LbBCs.ItemIndex;
  LbBCs.Items.BeginUpdate;
  try
    LbBCs.Items.Clear;
    for I := 0 to P.BCCount - 1 do
    begin
      B := P.BC(I);
      LbBCs.Items.Add(Format('%s: %s em %s/%s', [B.Name, BoundaryKindName(B.Kind), B.TargetID,
        IfThen(B.TargetFace = '', '(todas)', B.TargetFace)]) +
        IfThen(B.Region = rgPoint, ' (' + SuiteTr('ponto') + ')', IfThen(B.Region > rgPoint, ' (' + SuiteTr('linha') + ')', '')) +
        IfThen(B.Ramp, ' ~', ''));
    end;
  finally
    LbBCs.Items.EndUpdate;
  end;
  if (Sel >= 0) and (Sel < LbBCs.Count) then LbBCs.ItemIndex := Sel;
end;

procedure TMultiPhysicsForm.RefreshFaceCombo;
var
  Part: TPhysicsPart;
  I, J: Integer;
  Names: TStringList;
  Seen: TStringList;
begin
  CbBCFace.Items.Clear;
  CbBCFace.Items.Add('(todas as faces)');
  if (CbBCPart.ItemIndex >= 0) and (CbBCPart.ItemIndex < P.PartCount) then
  begin
    Part := P.Part(CbBCPart.ItemIndex);
    Names := TStringList.Create; Seen := TStringList.Create;
    try
      { peca do CAD: as faces do desenho }
      if Part.Shape <> nil then
        for I := 0 to Part.Shape.FaceNames.Count - 1 do CbBCFace.Items.Add(Part.ID + '/' + Part.Shape.FaceNames[I])
      else
      for I := 0 to High(Part.Primitives) do
      begin
        Names.CommaText := PrimFaceNames(Part.Primitives[I]);
        for J := 0 to Names.Count - 1 do
        begin
          { nome curto (vale em todas as primitivas) e nome completo }
          if Seen.IndexOf(Names[J]) < 0 then Seen.Add(Names[J]);
          if Length(Part.Primitives) > 1 then
            CbBCFace.Items.Add(Part.ID + '/' + Part.Primitives[I].ID + '/' + Names[J]);
        end;
      end;
      for J := 0 to Seen.Count - 1 do CbBCFace.Items.Insert(1 + J, Seen[J]);
    finally
      Seen.Free; Names.Free;
    end;
  end;
  CbBCFace.ItemIndex := 0;
end;

procedure TMultiPhysicsForm.UpdatePrimLabels;
const
  CAP: array[0..3, 0..3] of string = (
    ('Comprimento X (mm)', 'Largura Y (mm)', 'Altura Z (mm)', ''),
    ('Raio (mm)', 'Altura (mm)', '', ''),
    ('Raio externo (mm)', 'Raio interno (mm)', 'Altura (mm)', ''),
    ('Aba U (mm)', 'Aba V (mm)', 'Espessura (mm)', 'Comprimento (mm)'));
  DEF: array[0..3, 0..3] of Double = ((200, 10, 20, 0), (10, 100, 0, 0), (20, 16, 100, 0), (40, 30, 5, 200));
var
  K, I: Integer;
begin
  K := Max(0, CbPrimKind.ItemIndex);
  for I := 0 to 3 do
  begin
    LbDim[I].Caption := CAP[K, I];
    EdDim[I].Visible := CAP[K, I] <> '';
    if EdDim[I].Visible then EdDim[I].Value := DEF[K, I];
  end;
  CbAxis.Enabled := K > 0;
end;

procedure TMultiPhysicsForm.UpdateBCUnits;
var
  K: TBoundaryKind;
  I: Integer;
  Local, Ramp: Boolean;
begin
  K := FBCKinds[EnsureRange(CbBCKind.ItemIndex, 0, High(FBCKinds))];
  for I := 0 to 2 do EdVec[I].Enabled := K in [bkDisplacement, bkForce, bkGravity];
  for I := 0 to 2 do CkDof[I].Enabled := K in [bkFixed, bkDisplacement];
  Local := K in [bkFixed, bkDisplacement, bkForce];
  Ramp := (K = bkForce) and CkBCRamp.Checked;
  CbBCRegion.Enabled := Local;
  for I := 0 to 2 do EdBCPos[I].Enabled := Local and (CbBCRegion.ItemIndex > 0);
  CkBCRamp.Enabled := (K = bkForce) and (FKind in [tkStatic, tkContact]);
  EdVal1.Enabled := Ramp or (K in [bkPressure, bkTemperature, bkHeatFlux, bkConvection, bkHeatPower]);
  EdVal2.Enabled := Ramp or (K = bkConvection);
  CbBCFace.Enabled := not (K in [bkGravity, bkHeatPower]);
  CbBCPart.Enabled := K <> bkGravity;
  case K of
    bkDisplacement: LbVecUnit.Caption := 'Deslocamento (mm)';
    bkForce: LbVecUnit.Caption := 'Força total (N)';
    bkGravity: LbVecUnit.Caption := 'Aceleração da gravidade (m/s2)';
    else LbVecUnit.Caption := 'Vetor (não usado)';
  end;
  case K of
    bkPressure: LbVal1.Caption := 'Pressão (MPa)';
    bkTemperature: LbVal1.Caption := 'Temperatura (C)';
    bkHeatFlux: LbVal1.Caption := 'Fluxo (W/m2)';
    bkConvection: LbVal1.Caption := 'h (W/m2 K)';
    bkHeatPower: LbVal1.Caption := 'Potência (W)';
    else if Ramp then LbVal1.Caption := SuiteTr('Força inicial (N)')
    else LbVal1.Caption := 'Valor (não usado)';
  end;
  if K = bkConvection then LbVal2.Caption := 'T ambiente (C)'
  else if Ramp then
  begin
    LbVal2.Caption := SuiteTr('Passos da curva');
    if EdVal2.Value < 1 then EdVal2.Value := 20;
  end
  else LbVal2.Caption := 'Valor 2 (não usado)';
end;

function TMultiPhysicsForm.BCFromUI(out B: TBoundaryCondition): Boolean;
var
  K: TBoundaryKind;
  Face: string;
begin
  Result := False;
  K := FBCKinds[EnsureRange(CbBCKind.ItemIndex, 0, High(FBCKinds))];
  if (K <> bkGravity) and (CbBCPart.ItemIndex < 0) then
  begin
    SetStatus('Escolha a peça da condição.');
    Exit;
  end;
  Face := '';
  if (CbBCFace.ItemIndex > 0) and CbBCFace.Enabled then Face := CbBCFace.Text;
  B := NewBC(Trim(EdBCName.Text), '', Face, K);
  if K <> bkGravity then B.TargetID := CbBCPart.Text;
  if B.Name = '' then B.Name := BoundaryKindName(K) + ' ' + IntToStr(P.BCCount + 1);
  case K of
    bkDisplacement: begin B.X := MmToM(EdVec[0].Value); B.Y := MmToM(EdVec[1].Value); B.Z := MmToM(EdVec[2].Value); end;
    bkForce, bkGravity: begin B.X := EdVec[0].Value; B.Y := EdVec[1].Value; B.Z := EdVec[2].Value; end;
  end;
  case K of
    bkPressure: B.Value := MPaToPa(EdVal1.Value);
    bkTemperature, bkHeatFlux, bkConvection, bkHeatPower: B.Value := EdVal1.Value;
  end;
  if K = bkConvection then B.Value2 := EdVal2.Value;
  if (K = bkForce) and (Abs(B.X) + Abs(B.Y) + Abs(B.Z) = 0) then
  begin
    SetStatus(SuiteTr('A força está em zero: informe o valor em X, Y ou Z, em N. O sinal menos aponta para baixo no eixo Z.'));
    Exit;
  end;
  if (K in [bkFixed, bkDisplacement, bkForce]) and (CbBCRegion.ItemIndex > 0) then
  begin
    B.Region := CbBCRegion.ItemIndex;
    B.PX := MmToM(EdBCPos[0].Value); B.PY := MmToM(EdBCPos[1].Value); B.PZ := MmToM(EdBCPos[2].Value);
  end;
  if (K = bkForce) and CkBCRamp.Checked and CkBCRamp.Enabled then
  begin
    B.Ramp := True;
    B.Value := EdVal1.Value;
    B.Value2 := EnsureRange(EdVal2.Value, 1, 200);
    if (B.Value < 0) or (B.Value >= Sqrt(Sqr(B.X) + Sqr(B.Y) + Sqr(B.Z))) then
    begin
      SetStatus(SuiteTr('A força inicial precisa ser menor que a força final.'));
      Exit;
    end;
  end;
  if K in [bkFixed, bkDisplacement] then
  begin
    B.DofMask := Ord(CkDof[0].Checked) or (Ord(CkDof[1].Checked) shl 1) or (Ord(CkDof[2].Checked) shl 2);
    if B.DofMask = 7 then B.DofMask := 0;
    if (B.DofMask = 0) and not (CkDof[0].Checked or CkDof[1].Checked or CkDof[2].Checked) then
    begin
      SetStatus('Marque ao menos um grau fixo.');
      Exit;
    end;
  end;
  Result := True;
end;

procedure TMultiPhysicsForm.ShowMarks(AsGlyphs: Boolean);
var
  I, J: Integer;
  B: TBoundaryCondition;
  Clr: TColor;
  Arrow: TVector3;
  FaceName, Prefix: string;
  Hit: Boolean;
  Glyph: Integer;
  Tags: TIntArray;
  Info: TRegionInfo;
  RG: TRegionGlyph;
  Txt: string;
begin
  View.ClearMarks;
  if View = nil then Exit;
  for I := 0 to P.BCCount - 1 do
  begin
    B := P.BC(I);
    case B.Kind of
      bkFixed, bkDisplacement: Clr := SuiteRGB(80, 120, 220);
      bkForce, bkPressure: Clr := SuiteRGB(230, 120, 90);
      bkTemperature, bkHeatFlux: Clr := SuiteRGB(240, 170, 60);
      bkConvection: Clr := SuiteRGB(90, 190, 200);
      else Continue;
    end;
    if B.Kind = bkForce then Arrow := V3(B.X, B.Y, B.Z) else Arrow := V3(0, 0, 0);
    { nos resultados: so simbolos (setas verdes nas fixacoes, vermelhas nas cargas) }
    if AsGlyphs then
    begin
      case B.Kind of
        bkFixed, bkDisplacement: Glyph := 1;
        bkPressure: Glyph := 2;
        bkForce: Glyph := 3;
        else Continue;
      end;
    end
    else
      Glyph := 0;
    Prefix := B.TargetID + '/';
    Tags := nil;
    for J := 0 to Run.Mesh.FaceNames.Count - 1 do
    begin
      FaceName := Run.Mesh.FaceNames[J];
      if not SameText(Copy(FaceName, 1, Length(Prefix)), Prefix) then Continue;
      if B.TargetFace = '' then Hit := True
      else if Pos('/', B.TargetFace) > 0 then Hit := SameText(FaceName, B.TargetFace)
      else Hit := SameText(Copy(FaceName, LastDelimiter('/', FaceName) + 1, MaxInt), B.TargetFace);
      if not Hit then Continue;
      if B.Region = rgFace then View.AddMark(J, Clr, Arrow, Glyph)
      else
      begin
        SetLength(Tags, Length(Tags) + 1);
        Tags[High(Tags)] := J;
      end;
    end;
    if (B.Region <> rgFace) and (Length(Tags) > 0) then
    begin
      Txt := B.Name;
      if B.Kind = bkForce then
      begin
        RG := rgForce;
        Txt := Txt + ' ' + IfThen(B.Ramp, FormatForce(B.Value) + ' ' + SuiteTr('a') + ' ', '') + FormatForce(VLength(Arrow));
      end
      else if B.DofMask in [0, 7] then RG := rgPin
      else RG := rgRoller;
      View.AddRegionMark(RegionPoints(Run.Mesh, Tags, B.Region, V3(B.PX, B.PY, B.PZ), Info), RG, Arrow, Txt);
    end;
  end;
end;

procedure TMultiPhysicsForm.ApplySettingsFromUI;
begin
  P.Settings.MeshSize := MmToM(EdMeshSize.Value);
  P.Settings.Quadratic := CkQuadratic.Checked;
  P.Settings.CheckConvergence := CkConvergence.Checked;
  P.Settings.Modes := EdModes.Value;
  P.Settings.Solver := Max(0, CbSolver.ItemIndex);
  Run.CCXExe := Trim(EdCCX.Text);
  case FKind of
    tkStatic, tkContact: P.Settings.Physics := [pkStructural];
    tkThermal: P.Settings.Physics := [pkThermal];
    tkThermoMech: P.Settings.Physics := [pkStructural, pkThermal];
    tkModal: P.Settings.Physics := [pkModal];
    tkCFD: P.Settings.Physics := [pkFluidDrag];
  end;
end;

{ ---------------- arquivo ---------------- }

procedure TMultiPhysicsForm.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  CanClose := ManagerProcess = nil;
  if not CanClose then
  begin
    SetStatus('Aguarde a conclusão da instalação do CalculiX antes de sair.');
    Exit;
  end;
  if IsModified then
    CanClose := MessageDlg('MultiPhysics', 'O teste foi alterado e não foi salvo. Sair mesmo assim?',
      mtConfirmation, [mbYes, mbNo], 0) = mrYes;
end;

procedure TMultiPhysicsForm.CaptureTick(Sender: TObject);
var
  Mode, FN: string;
  Bmp: TBitmap;
  Png: TPortableNetworkGraphic;
  I: Integer;
  K: TTestKind;
  L: TStringList;
begin
  TTimer(Sender).Enabled := False;
  Mode := LowerCase(Application.GetOptionValue('capture'));
  FN := ParamStr(ParamCount);
  L := TStringList.Create;
  try
    { nomes antigos dos modos continuam valendo }
    if (Mode = 'materials') or (Mode = 'loads') or (Pos('bending', Mode) = 1) or (Mode = 'mesh') or (Mode = 'thread') then K := tkStatic
    else if Pos('assembly', Mode) = 1 then K := tkContact
    else if Pos('cfd', Mode) = 1 then K := tkCFD
    else if Mode = 'system' then K := tkMotor
    else if Mode = 'circuit' then K := tkNetlist
    else if Mode = 'environment' then K := tkFloat
    else K := KindFromCode(Mode);
    if Mode = 'kinds' then Wizard.ShowKinds
    else if (Mode <> 'home') and (K <> tkNone) then
    begin
      if Wizard.Files.Count > 0 then L.Assign(Wizard.Files);
      StartTest(K, Date, 'Captura de tela', L, L.Count = 0);
      if (K = tkContact) and (L.Count > 0) and (P.FindPart('FRAME') >= 0) then P.AddBC(NewBC('Base', 'FRAME', 'zmin', bkFixed));
      if (K = tkContact) and (L.Count > 0) then CkConvergence.Checked := False;
      if Mode = 'materials' then begin ShowStep(tsMaterial); LbMatParts.ItemIndex := 0; MatPartListClick(nil); end
      else if Mode = 'loads' then ShowStep(tsLoads)
      else if Pos('bending', Mode) = 1 then
      begin
        ShowStep(tsLoads);
        if Mode = 'bendingunder' then
        begin
          { por baixo, com apoios marcados pelo clique }
          while P.BCCount > 0 do P.DeleteBC(0);
          View.SetView(-35, -35); View.Repaint; Application.ProcessMessages;
          PlaceClick(PlaceBtn[1]);
          View.Perform(LM_LBUTTONDOWN, 1, ((View.Height div 2) shl 16) or (View.Width div 2));
          View.Perform(LM_LBUTTONUP, 0, ((View.Height div 2) shl 16) or (View.Width div 2));
          View.Repaint;
        end;
        if Pos('bending3', Mode) = 1 then CbBend.ItemIndex := 1;
        if Pos('bending1', Mode) = 1 then CbBend.ItemIndex := 2;
        BendChange(nil);
        EdBendForce.Value := 1000;
        if Mode <> 'bendingunder' then BendClick(nil);
        if Pos('result', Mode) > 0 then SolveSync;
        { --study=<pasta>: todos os graficos do ensaio, um arquivo por grafico }
        if Application.HasOption('study') and HasStudy then SaveStudyImages(IncludeTrailingPathDelimiter(Application.GetOptionValue('study')) + Mode);
        if Mode = 'bendingmanual' then
        begin
          LbBCs.ItemIndex := P.BCCount - 1; BCListClick(nil);
          Boxes[tsLoads].VertScrollBar.Position := PLACE_H + BEND_H;
        end;
      end
      else if Mode = 'mesh' then ShowStep(tsMesh)
      else if Mode = 'assembly' then ShowStep(tsParts)
      else if IsFEMKind(K) then
      begin
        SolveSync;
        CkAnimate.Checked := False;
        if K = tkStatic then begin SelectField('Tensão'); ShowResultField; end;
      end
      else if K = tkCFD then
      begin
        EdCFDRes.Value := 56;
        StartCFD(True);
        if Mode = 'cfdcut' then SelectField('Corte: velocidade')
        else if Mode = 'cfdpressure' then SelectField('Pressão na superfície');
        ShowResultField;
      end
      else
      begin
        ShowStep(FSteps[High(FSteps)]);
        if K = tkVirtualAxis then
        begin
          while SolveThread<>nil do begin Application.ProcessMessages; Sleep(5); end;
          if not AxisResult.Valid then
          begin
            ExitCode := 1;
            Application.Terminate;
            Exit;
          end;
        end;
        if K = tkMotor then
        begin
          RuntimeStartClick(nil);
          for I := 1 to 300 do RuntimeTick(nil);
          RuntimePauseClick(nil);
        end;
        if K = tkCNC then ShowStep(tsProgramCheck);
      end;
    end;
  finally
    L.Free;
  end;
  { --doc=<arquivo>: o documento do estudo }
  if Application.HasOption('doc') and HasDocument then
    try
      SaveReport(Application.GetOptionValue('doc'));
    except
      { sem ninguem na frente, uma mensagem na tela seguraria o programa }
      on E: Exception do
      begin
        L := TStringList.Create;
        L.Add(E.ClassName + ': ' + E.Message);
        L.Add(BackTraceStrFunc(ExceptAddr));
        for I := 0 to ExceptFrameCount - 1 do L.Add(BackTraceStrFunc(ExceptFrames[I]));
        L.SaveToFile(FN + '.erro.txt');
        Halt(1);
      end;
    end;
  Application.ProcessMessages;
  Repaint;
  Application.ProcessMessages;
  Bmp := GetFormImage;
  Png := TPortableNetworkGraphic.Create;
  try
    Png.Assign(Bmp);
    Png.SaveToFile(FN);
  finally
    Png.Free;
    Bmp.Free;
  end;
  Application.Terminate;
end;

procedure TMultiPhysicsForm.SetBadge(const ACaption: string; AColor: TColor);
begin
  Badge.Caption := SuiteTr(ACaption);
  Badge.DotColor := AColor;
  HeaderResize(nil);
end;

procedure TMultiPhysicsForm.HeaderResize(Sender: TObject);
begin
  Badge.Left := Max(0, Header.RightEdge - Badge.Width - 24);
end;

procedure TMultiPhysicsForm.FooterResize(Sender: TObject);
begin
  { Deixa os dois botões acessíveis mesmo com a janela estreita. }
  StatusLabel.Width := Max(1, Footer.ClientWidth - 310);
  InfoLabel.Width := StatusLabel.Width;
end;

function ConfigFile: string;
begin
  Result := GetAppConfigDir(False) + 'multiphysics.ini';
end;

procedure TMultiPhysicsForm.LoadConfig;
var
  Ini: TIniFile;
begin
  EdCCX.Text := Run.CCXExe;
  try
    Ini := TIniFile.Create(ConfigFile);
    try
      if Ini.ReadString('calculix', 'exe', '') <> '' then EdCCX.Text := Ini.ReadString('calculix', 'exe', '');
    finally
      Ini.Free;
    end;
  except
    { configuracao e opcional }
  end;
  Run.CCXExe := EdCCX.Text;
end;

procedure TMultiPhysicsForm.SaveConfig;
var
  Ini: TIniFile;
begin
  try
    ForceDirectories(GetAppConfigDir(False));
    Ini := TIniFile.Create(ConfigFile);
    try
      Ini.WriteString('calculix', 'exe', Trim(EdCCX.Text));
    finally
      Ini.Free;
    end;
  except
    { sem permissao: segue sem guardar }
  end;
end;

procedure TMultiPhysicsForm.BrowseCCXClick(Sender: TObject);
var
  D: TOpenDialog;
begin
  D := TOpenDialog.Create(Self);
  try
    D.Filter := 'CalculiX (ccx*.exe)|ccx*.exe|Executáveis (*.exe)|*.exe|Todos|*.*';
    if D.Execute then
    begin
      EdCCX.Text := D.FileName;
      Run.CCXExe := D.FileName;
      SaveConfig;
    end;
  finally
    D.Free;
  end;
end;

procedure TMultiPhysicsForm.NewClick(Sender: TObject);
begin
  if (SolveThread <> nil) or (ManagerProcess <> nil) then Exit;
  RuntimePauseClick(nil);
  Station.Pause;
  Wizard.Files.Clear;
  Wizard.Description := '';
  ShowWizard(True);
  Wizard.ShowKinds;
end;

procedure TMultiPhysicsForm.LoadProjectFile(const FN: string);
var
  Draft: TPhysicsProject;
  K: TTestKind;
  Ph: TPhysicsKind;
  Used: array of TPhysicsKind;
  Files: TStringList;
  I: Integer;
begin
  Draft := TPhysicsProject.Create;
  Files := TStringList.Create;
  try
    try
      { Valida em outro documento: arquivo invalido nao apaga o teste aberto. }
      Draft.LoadFromFile(FN);
      K := KindFromCode(Draft.TestKind);
      if K = tkNone then
      begin
        { arquivo anterior ao assistente: o tipo sai da analise que ele pedia }
        Used := nil;
        for Ph := Low(TPhysicsKind) to High(TPhysicsKind) do
          if Ph in Draft.Settings.Physics then
          begin
            SetLength(Used, Length(Used) + 1);
            Used[High(Used)] := Ph;
          end;
        K := InferKind(Used, Draft.ContactCount);
      end;
      if Draft.TestDate = 0 then Draft.TestDate := FileDateToDateTime(FileAge(FN));
      RuntimeTimer.Enabled := False;
      HistoryLoading := True;
      try
        View.SetMesh(nil);
        View.Message := '';
        Run.Mesh.Clear;
        HasResult := False;
        HasCFD := False;
        SetBadge('Sem resultado', clSuiteFaint);
        Log.Clear;
        Station.CloseAll;
        Machine.Clear;
        P.FromJSON(Draft.ToJSON);
        P.TestDate := Draft.TestDate;
        P.FileName := Draft.FileName;
        ApplyInputs(DefaultInputs);
        ApplyInputs(Draft.Inputs);
        EnterTest(K);
        if (K = tkBoard) or ((P.PartCount > 0) and (Length(P.Part(0).Primitives) = 0)) then
        begin
          Files.Assign(Draft.TestFiles);
          for I := 0 to Files.Count - 1 do
          begin
            if FileExists(Files[I]) then LoadTestFile(Files[I])
            else if FileExists(ExpandFileName(ExtractFilePath(FN) + Files[I])) then
              LoadTestFile(ExpandFileName(ExtractFilePath(FN) + Files[I]))
            else if K = tkBoard then Log.Lines.Add('Arquivo não encontrado: ' + Files[I]);
          end;
          P.Name := Draft.Name;
          P.TestDescription := Draft.TestDescription;
          ApplyInputs(Draft.Inputs);
          if K = tkBoard then Station.ApplySupply;
        end;
      finally
        HistoryLoading := False;
      end;
      NewDestination := '';
      RefreshAll;
      if P.PartCount > 0 then MeshClick(nil);
      ResetHistory;
      Log.Lines.Add('Aberto ' + FN);
      ShowStep(tsData);
      SetStatus('Teste aberto: ' + ExtractFileName(FN));
    except
      on E: Exception do MessageDlg('Não foi possível abrir', E.Message, mtError, [mbOK], 0);
    end;
  finally
    Files.Free;
    Draft.Free;
  end;
end;

procedure TMultiPhysicsForm.SaveTo(const FN: string);
begin
  ApplySettingsFromUI;
  CollectInputs(P.Inputs);
  P.SaveToFile(FN);
  MarkSaved;
  RecordHistory;
  RefreshTree;
  SetStatus('Salvo em ' + FN);
end;

procedure TMultiPhysicsForm.OpenClick(Sender: TObject);
var
  D: TOpenDialog;
begin
  if (SolveThread <> nil) or (ManagerProcess <> nil) then Exit;
  D := TOpenDialog.Create(Self);
  try
    D.Filter := 'Teste do MultiPhysics (*.mphys)|*.mphys|Placa ou programa (*.mpcb;*.lpcb;*.hex;*.msfw.json)|*.mpcb;*.lpcb;*.hex;*.msfw.json|Todos os arquivos|*.*';
    if D.Execute then
    begin
      if not DiscardOk then Exit;
      if IsBoardFile(D.FileName) or IsFirmwareFile(D.FileName) then
      begin
        OpenBoardFile(D.FileName);
        Exit;
      end;
      LoadProjectFile(D.FileName);
    end;
  finally
    D.Free;
  end;
end;

procedure TMultiPhysicsForm.SaveClick(Sender: TObject);
var
  D: TSaveDialog;
  FN: string;
begin
  if (SolveThread <> nil) or (ManagerProcess <> nil) then Exit;
  FN := P.FileName;
  if FN = '' then
  begin
    D := TSaveDialog.Create(Self);
    try
      D.Filter := 'Teste do MultiPhysics (*.mphys)|*.mphys';
      D.DefaultExt := 'mphys';
      D.FileName := P.Name + MPHYS_EXT;
      D.Options := D.Options + [ofOverwritePrompt];
      if not D.Execute then Exit;
      FN := D.FileName;
    finally
      D.Free;
    end;
  end;
  try
    SaveTo(FN);
  except
    on E: Exception do MessageDlg('Não foi possível salvar', E.Message, mtError, [mbOK], 0);
  end;
end;



{ ---------------- 1 montagem ---------------- }

procedure TMultiPhysicsForm.PrimKindChange(Sender: TObject);
begin
  UpdatePrimLabels;
end;

procedure TMultiPhysicsForm.AddPartClick(Sender: TObject);
var
  Part: TPhysicsPart;
  ID: string;
  Ax: Char;
  D: array[0..3] of Double;
  I: Integer;
begin
  ID := UpperCase(Trim(EdPartID.Text));
  if (ID = '') or (Pos('/', ID) > 0) then begin SetStatus('Informe um ID sem barra.'); Exit; end;
  if P.FindPart(ID) >= 0 then begin SetStatus('Já existe uma peça ' + ID + '.'); Exit; end;
  for I := 0 to 3 do D[I] := MmToM(EdDim[I].Value);
  Ax := CbAxis.Text[1];
  Part := TPhysicsPart.Create;
  Part.ID := ID; Part.Name := ID;
  Part.Material := MaterialByIndex(FindMaterial('Aco carbono'));
  case CbPrimKind.ItemIndex of
    1: Part.AddPrimitive(CylPrim('c', Ax, V3(0, 0, 0), D[0], D[1]));
    2:
      begin
        if D[1] >= D[0] then begin Part.Free; SetStatus('Raio interno deve ser menor que o externo.'); Exit; end;
        Part.AddPrimitive(CylPrim('t', Ax, V3(0, 0, 0), D[0], D[2], D[1]));
      end;
    3:
      begin
        if (D[2] >= D[0]) or (D[2] >= D[1]) then begin Part.Free; SetStatus('Espessura deve ser menor que as abas.'); Exit; end;
        Part.AddPrimitive(PrismPrim('l', Ax, V3(0, 0, 0), D[3],
          [V2(0, 0), V2(D[0], 0), V2(D[0], D[2]), V2(D[2], D[2]), V2(D[2], D[1]), V2(0, D[1])]));
      end;
    else Part.AddPrimitive(BoxPrim('b', V3(0, 0, 0), V3(D[0], D[1], D[2])));
  end;
  P.AddPart(Part);
  EdPartID.Text := '';
  RefreshPartLists;
  LbParts.ItemIndex := P.PartCount - 1;
  PartListClick(nil);
  RefreshTree;
  MeshClick(nil);
  ApplyPendingHeat;
  SetStatus('Peça ' + ID + ' adicionada (aço carbono). Ajuste o material na etapa Materiais.');
end;

procedure TMultiPhysicsForm.PartListClick(Sender: TObject);
var
  Part: TPhysicsPart;
begin
  Part := SelectedPart;
  if Part = nil then Exit;
  EdPos[0].Value := MToMm(Part.Position.X);
  EdPos[1].Value := MToMm(Part.Position.Y);
  EdPos[2].Value := MToMm(Part.Position.Z);
  EdRot[0].Value := Part.RotX; EdRot[1].Value := Part.RotY; EdRot[2].Value := Part.RotZ;
  CkSuppressed.Checked := Part.Suppressed;
  if (Run.Mesh.ElemCount > 0) and (LbParts.ItemIndex < Run.Mesh.PartNames.Count) then
    with Run.Mesh.MassProperties(LbParts.ItemIndex, Part.Material.Density) do
      SetStatus(Format('%s: massa %.4f kg, centro (%.1f, %.1f, %.1f) mm, Ixx %.3g Iyy %.3g Izz %.3g kg m2 (malha)',
        [Part.ID, Mass, Center.X * 1000, Center.Y * 1000, Center.Z * 1000, Ixx, Iyy, Izz]));
end;

procedure TMultiPhysicsForm.ApplyPartClick(Sender: TObject);
var
  Part: TPhysicsPart;
begin
  Part := SelectedPart;
  if Part = nil then begin SetStatus('Selecione uma peça na lista.'); Exit; end;
  Part.Position := V3(MmToM(EdPos[0].Value), MmToM(EdPos[1].Value), MmToM(EdPos[2].Value));
  Part.RotX := EdRot[0].Value; Part.RotY := EdRot[1].Value; Part.RotZ := EdRot[2].Value;
  Part.Suppressed := CkSuppressed.Checked;
  P.Modified := True;
  RefreshPartLists;
  RefreshTree;
  MeshClick(nil);
end;

procedure TMultiPhysicsForm.ImportAssemblyClick(Sender: TObject);
var
  D: TOpenDialog;
begin
  if (SolveThread <> nil) or (ManagerProcess <> nil) then Exit;
  if (P.PartCount > 0) and (MessageDlg('Importar montagem', 'Substituir as peças deste teste pela montagem?',
    mtConfirmation, [mbYes, mbNo], 0) <> mrYes) then Exit;
  D := TOpenDialog.Create(Self);
  try
    D.Filter := 'Montagem MultiAssembly (*.massembly;*.massembly)|*.massembly;*.massembly|Todos os arquivos|*.*';
    if D.Execute then ImportAssemblyFile(D.FileName);
  finally
    D.Free;
  end;
end;

procedure TMultiPhysicsForm.DetectContactsClick(Sender: TObject);
var
  N: Integer;
begin
  N := P.ContactCount;
  DetectContacts(P, 0.0002, nil);
  RefreshContacts;
  RefreshTree;
  SetStatus(Format('%d contato(s) novo(s) pelas caixas envolventes que se tocam.', [P.ContactCount - N]));
end;

procedure TMultiPhysicsForm.DeleteContactClick(Sender: TObject);
begin
  if (LbContacts.ItemIndex < 0) or (LbContacts.ItemIndex >= P.ContactCount) then Exit;
  P.DeleteContact(LbContacts.ItemIndex);
  RefreshContacts;
  RefreshTree;
end;

procedure TMultiPhysicsForm.DeletePartClick(Sender: TObject);
begin
  if SelectedPart = nil then Exit;
  P.DeletePart(LbParts.ItemIndex);
  RefreshAll;
  MeshClick(nil);
end;

{ ---------------- 2 materiais ---------------- }

procedure TMultiPhysicsForm.MatPartListClick(Sender: TObject);
var
  M: TMaterial;
begin
  if (LbMatParts.ItemIndex < 0) or (LbMatParts.ItemIndex >= P.PartCount) then Exit;
  M := P.Part(LbMatParts.ItemIndex).Material;
  FUpdating := True;
  try
    CbMaterial.ItemIndex := FindMaterial(M.Name);
    EdE.Value := M.YoungModulus / 1e9;
    EdNu.Value := M.Poisson;
    EdRho.Value := M.Density;
    EdK.Value := M.ThermalConductivity;
    EdAlpha.Value := M.ThermalExpansion * 1e6;
    EdYield.Value := M.YieldStrength / 1e6;
    EdUltimate.Value := M.UltimateStrength / 1e6;
  finally
    FUpdating := False;
  end;
end;

procedure TMultiPhysicsForm.MaterialChange(Sender: TObject);
var
  M: TMaterial;
begin
  if FUpdating or (CbMaterial.ItemIndex < 0) then Exit;
  M := MaterialByIndex(CbMaterial.ItemIndex);
  EdE.Value := M.YoungModulus / 1e9;
  EdNu.Value := M.Poisson;
  EdRho.Value := M.Density;
  EdK.Value := M.ThermalConductivity;
  EdAlpha.Value := M.ThermalExpansion * 1e6;
  EdYield.Value := M.YieldStrength / 1e6;
  EdUltimate.Value := M.UltimateStrength / 1e6;
end;

procedure TMultiPhysicsForm.ApplyMaterialClick(Sender: TObject);
var
  M: TMaterial;
  Part: TPhysicsPart;
begin
  if (LbMatParts.ItemIndex < 0) or (LbMatParts.ItemIndex >= P.PartCount) then
  begin
    SetStatus('Selecione a peça.');
    Exit;
  end;
  Part := P.Part(LbMatParts.ItemIndex);
  if CbMaterial.ItemIndex >= 0 then M := MaterialByIndex(CbMaterial.ItemIndex) else M := Part.Material;
  M.YoungModulus := EdE.Value * 1e9;
  M.Poisson := EdNu.Value;
  M.Density := EdRho.Value;
  M.ThermalConductivity := EdK.Value;
  M.ThermalExpansion := EdAlpha.Value * 1e-6;
  M.YieldStrength := EdYield.Value * 1e6;
  M.UltimateStrength := EdUltimate.Value * 1e6;
  Part.Material := M;
  P.Modified := True;
  RefreshPartLists;
  RefreshTree;
  SetStatus(Format('Material de %s: %s', [Part.ID, M.Name]));
end;

procedure TMultiPhysicsForm.ApplyMaterialAllClick(Sender: TObject);
var
  I: Integer;
begin
  HistoryLoading := True;
  try
    for I := 0 to P.PartCount - 1 do
    begin
      LbMatParts.ItemIndex := I;
      ApplyMaterialClick(nil);
    end;
  finally
    HistoryLoading := False;
  end;
  RecordHistory;
end;

{ ---------------- 3 cargas ---------------- }

procedure TMultiPhysicsForm.BCKindChange(Sender: TObject);
begin
  UpdateBCUnits;
end;

procedure TMultiPhysicsForm.BCPartChange(Sender: TObject);
begin
  RefreshFaceCombo;
end;

procedure TMultiPhysicsForm.BCListClick(Sender: TObject);
var
  B: TBoundaryCondition;
  I: Integer;
begin
  if (LbBCs.ItemIndex < 0) or (LbBCs.ItemIndex >= P.BCCount) then Exit;
  B := P.BC(LbBCs.ItemIndex);
  EdBCName.Text := B.Name;
  CbBCKind.ItemIndex := CbBCKind.Items.IndexOf(BoundaryKindName(B.Kind));
  CbBCRegion.ItemIndex := EnsureRange(B.Region, 0, 4);
  CkBCRamp.Checked := B.Ramp;
  EdBCPos[0].Value := MToMm(B.PX); EdBCPos[1].Value := MToMm(B.PY); EdBCPos[2].Value := MToMm(B.PZ);
  CbBCPart.ItemIndex := P.FindPart(B.TargetID);
  RefreshFaceCombo;
  I := CbBCFace.Items.IndexOf(B.TargetFace);
  { peca de uma forma so: a lista traz o nome curto. Sem isto, Atualizar trocaria a face por todas }
  if I < 0 then I := CbBCFace.Items.IndexOf(Copy(B.TargetFace, LastDelimiter('/', B.TargetFace) + 1, MaxInt));
  if I >= 0 then CbBCFace.ItemIndex := I else CbBCFace.ItemIndex := 0;
  case B.Kind of
    bkDisplacement: begin EdVec[0].Value := MToMm(B.X); EdVec[1].Value := MToMm(B.Y); EdVec[2].Value := MToMm(B.Z); end;
    bkForce, bkGravity: begin EdVec[0].Value := B.X; EdVec[1].Value := B.Y; EdVec[2].Value := B.Z; end;
  end;
  if B.Kind = bkPressure then EdVal1.Value := PaToMPa(B.Value) else EdVal1.Value := B.Value;
  EdVal2.Value := B.Value2;
  UpdateBCUnits;
  for I := 0 to 2 do CkDof[I].Checked := (B.DofMask = 0) or ((B.DofMask and (1 shl I)) <> 0);
end;

procedure TMultiPhysicsForm.AddBCClick(Sender: TObject);
var
  B: TBoundaryCondition;
begin
  if not BCFromUI(B) then Exit;
  P.AddBC(B);
  RefreshBCList;
  LbBCs.ItemIndex := P.BCCount - 1;
  RefreshTree;
  ShowMarks;
  SetStatus('Condição "' + B.Name + '" adicionada.');
end;

procedure TMultiPhysicsForm.UpdateBCClick(Sender: TObject);
var
  B: TBoundaryCondition;
begin
  if (LbBCs.ItemIndex < 0) or (LbBCs.ItemIndex >= P.BCCount) then
  begin
    SetStatus('Selecione a condição na lista.');
    Exit;
  end;
  if not BCFromUI(B) then Exit;
  P.SetBC(LbBCs.ItemIndex, B);
  RefreshBCList;
  RefreshTree;
  ShowMarks;
end;

procedure TMultiPhysicsForm.DeleteBCClick(Sender: TObject);
begin
  if (LbBCs.ItemIndex < 0) or (LbBCs.ItemIndex >= P.BCCount) then Exit;
  P.DeleteBC(LbBCs.ItemIndex);
  RefreshBCList;
  RefreshTree;
  ShowMarks;
end;

procedure TMultiPhysicsForm.ViewPickFace(Sender: TObject; FaceTag: Integer; const TagName: string);
var
  Parts: TStringList;
  I: Integer;
begin
  SetStatus('Face: ' + TagName);
  if FStep <> tsLoads then Exit;
  if FPlace > 0 then
  begin
    PlaceAt(FaceTag, TagName);
    Exit;
  end;
  EdBCPos[0].Value := MToMm(View.PickedPoint.X);
  EdBCPos[1].Value := MToMm(View.PickedPoint.Y);
  EdBCPos[2].Value := MToMm(View.PickedPoint.Z);
  Parts := TStringList.Create;
  try
    Parts.Delimiter := '/';
    Parts.StrictDelimiter := True;
    Parts.DelimitedText := TagName;
    if Parts.Count < 3 then Exit;
    CbBCPart.ItemIndex := P.FindPart(Parts[0]);
    RefreshFaceCombo;
    I := CbBCFace.Items.IndexOf(TagName);
    if I < 0 then I := CbBCFace.Items.IndexOf(Parts[2]);
    if I >= 0 then CbBCFace.ItemIndex := I;
  finally
    Parts.Free;
  end;
end;

{ ---------------- 4 malha / 5 resolver ---------------- }

procedure TMultiPhysicsForm.MeshClick(Sender: TObject);
var
  Q: TMeshQuality;
  I: Integer;
begin
  if (Run.Mesh.FaceCount > 0) and (P.PartCount > 0) and (Length(P.Part(0).Primitives) = 0) then
  begin
    View.SetMesh(Run.Mesh);
    ApplyMCADColors;
    View.Message := '';
    ShowMarks;
    LbMeshInfo.Caption := Format(SuiteTr('%d nós, %d faces de contorno (MultiCAD)'),
      [Run.Mesh.NodeCount, Run.Mesh.FaceCount]);
    if Sender <> nil then SetStatus(SuiteTr('Malha MultiCAD pronta.'));
    Exit;
  end;
  ApplySettingsFromUI;
  Screen.Cursor := crHourGlass;
  try
    if not Run.MeshOnly(Q) then
    begin
      View.SetMesh(nil);
      LbMeshInfo.Caption := IfThen(Run.Message <> '', Run.Message, SuiteTr('Nenhuma peça com geometria.'));
      Exit;
    end;
  finally
    Screen.Cursor := crDefault;
  end;
  HasResult := False;
  View.SetMesh(Run.Mesh);
  if (Length(FMCADInfo.Parts) = P.PartCount) and (P.PartCount > 0) and (P.Part(0).Shape <> nil) then ApplyMCADColors;
  View.Message := '';
  ShowMarks;
  LbMeshInfo.Caption := Format('%d nós, %d elementos TET%d'#13#10'%d faces de contorno'#13#10 +
    'Forma mínima %.2f, média %.2f'#13#10'Elementos ruins (< 0,1): %d'#13#10'Invertidos: %d'#13#10'Volume %.4g cm3',
    [Run.Mesh.NodeCount, Run.Mesh.ElemCount, Run.Mesh.NodesPerElement, Run.Mesh.FaceCount,
     Q.MinShape, Q.MeanShape, Q.Poor, Q.Inverted, Run.Mesh.Volume * 1e6]);
  for I := 0 to High(Run.Shapes) do
    if Run.Shapes[I].Ok then
    begin
      LbMeshInfo.Caption := LbMeshInfo.Caption + #13#10 + SuiteTr('Forma do desenho do MultiCAD');
      Break;
    end;
  if Sender <> nil then SetStatus('Malha gerada.');
end;

constructor TSolveThread.CreateAxis(const C: TAIAxisConfig; const M: TAIAxisCommand);
begin
  inherited Create(True);
  FAxis := True;
  FAxisConfig := C; FAxisCommand := M;
  Start;
end;

function TSolveThread.AxisCancelCheck: Boolean;
begin
  Result := Terminated;
end;

constructor TSolveThread.Create(ARun: TAnalysisRun; AKind: TAnalysisKind);
begin
  FRun := ARun;
  FKind := AKind;
  inherited Create(False);
end;

constructor TSolveThread.CreateCFD(ACFD: TCFDSolver);
begin
  FCFD := ACFD;
  inherited Create(False);
end;

procedure TSolveThread.Execute;
begin
  try
    Solve;
  except
    { sem isto a thread morre calada e a tela mostra um resultado pela metade }
    on E: Exception do
    begin
      Ok := False;
      if FRun <> nil then FRun.Message := 'Erro no cálculo: ' + E.Message;
      if FCFD <> nil then FCFD.Message := 'Erro no cálculo: ' + E.Message;
    end;
  end;
end;

procedure TSolveThread.Solve;
var Trial: TAIAxisResult; Alternative: TAIAxisCommand; I: Integer; Available: Double;
begin
  if FAxis then
  begin
    AxisRunResult := RunMotionAxis(FAxisConfig,FAxisCommand,@AxisCancelCheck);
    Ok := AxisRunResult.Valid;
    if not Ok or Terminated then Exit;
    AxisRunMargin := 1;
    for I := 0 to High(AxisRunResult.Samples) do
    begin
      if Terminated then Exit;
      Available := AxisRunResult.Samples[I].AvailableNm;
      if Available > 0 then
        AxisRunMargin := Min(AxisRunMargin,(Available-Abs(AxisRunResult.Samples[I].RequiredNm))/Available)
      else if Abs(AxisRunResult.Samples[I].RequiredNm)>0 then AxisRunMargin := -1;
    end;
    if AxisRunResult.Stalled and not (FAxisConfig.Locked or AxisRunResult.LoadMayFall or AxisRunResult.LimitReached) then
    begin
      Alternative := FAxisCommand; Alternative.SpeedMS := Alternative.SpeedMS/2;
      Trial := RunMotionAxis(FAxisConfig,Alternative,@AxisCancelCheck);
      if Trial.Valid and not (Trial.Stalled or Trial.LimitReached or Trial.LoadMayFall) then
        AxisTrialSpeed := Alternative.SpeedMS;
    end;
  end
  else if FCFD <> nil then
    Ok := FCFD.Run
  else
    Ok := FRun.Run(FKind);
end;

function TMultiPhysicsForm.PrepareSolve(out K: TAnalysisKind): Boolean;
begin
  Result := False;
  if ManagerProcess <> nil then Exit;
  ApplySettingsFromUI;
  if StepProblem(tsLoads) <> '' then
  begin
    ShowStep(tsLoads);
    SetStatus(SuiteTr('Não calculado') + ': ' + SuiteTr(StepProblem(tsLoads)) + '.');
    Exit;
  end;
  K := FEMKind;
  if (P.Settings.Solver = 1) and not FileExists(Run.CCXExe) then
  begin
    MessageDlg('CalculiX', 'Informe o executável do CalculiX (ccx) na etapa Resolver, ou use o FEM próprio.',
      mtWarning, [mbOK], 0);
    ShowStep(tsSolve);
    Exit;
  end;
  SaveConfig;
  Result := True;
end;

procedure TMultiPhysicsForm.SetBusy(Busy: Boolean);
var
  I: Integer;
begin
  Pages.Enabled := not Busy;
  Toolbar.Enabled := not Busy;
  BackBtn.Enabled := not Busy;
  FBusy := Busy;
  for I := 0 to MAX_STEPS - 1 do Nav[I].Enabled := not Busy;
  UpdateNav;
end;

{ Resolver: em segundo plano; clicar de novo durante o calculo cancela }
procedure TMultiPhysicsForm.SolveClick(Sender: TObject);
var
  K: TAnalysisKind;
begin
  if SolveThread <> nil then
  begin
    if SolveThread.FAxis then
    begin
      SolveThread.Terminate;
      SetStatus(SuiteTr('Cancelando simulação...'));
      Exit;
    end;
    FEMCancelRequested := True;
    if SolveIsCFD and (CFD <> nil) then CFD.CancelRequested := True;
    SetStatus('Cancelando...');
    Exit;
  end;
  if FKind = tkCFD then
  begin
    StartCFD(False);
    Exit;
  end;
  if not PrepareSolve(K) then Exit;
  SolveIsCFD := False;
  SolveKind := K;
  SolveStart := Now;
  SetStatus('Resolvendo ' + AnalysisKindName(K) + '...');
  SetBusy(True);
  { a thread reconstroi Run.Mesh: a vista nao pode pinta-la durante o calculo }
  View.SetMesh(nil);
  View.Message := 'Resolvendo ' + AnalysisKindName(K) + '...';
  SolveThread := TSolveThread.Create(Run, K);
  SolveTimer.Enabled := True;
end;

procedure TMultiPhysicsForm.SolveTimerTick(Sender: TObject);
var
  Ok: Boolean;
begin
  if SolveThread = nil then begin SolveTimer.Enabled := False; Exit; end;
  if not SolveThread.Finished then
  begin
    if SolveThread.FAxis then
    begin
      if not SolveThread.AxisCancelCheck then
        SetStatus(Format(SuiteTr('Simulando eixo virtual: %d s'),[SecondsBetween(Now,SolveStart)]));
      Exit;
    end;
    if SolveIsCFD then
    begin
      SetStatus(Format('Escoamento: %.0f%% (passo %d de %d), %d s - clique em Cancelar para interromper',
        [100 * CFD.Progress, CFD.Steps, CFD.MaxSteps, SecondsBetween(Now, SolveStart)]));
      View.Message := Format('Simulando escoamento... %.0f%%', [100 * CFD.Progress]);
      View.Invalidate;
    end
    else
      SetStatus(Format('Resolvendo %s... %d s (clique em Cancelar para interromper)',
        [AnalysisKindName(SolveKind), SecondsBetween(Now, SolveStart)]));
    Exit;
  end;
  SolveTimer.Enabled := False;
  SolveThread.WaitFor;
  if SolveThread.FAxis then
  begin
    if SolveThread.AxisCancelCheck then
    begin
      AxisResult := Default(TAIAxisResult);
      AxisResult.Cancelled := True; AxisResult.ErrorText := 'Simulação cancelada';
    end
    else AxisResult := SolveThread.AxisRunResult;
    AxisLastMargin := SolveThread.AxisRunMargin;
    AxisChosenSpeedMS := SolveThread.AxisTrialSpeed;
    FreeAndNil(SolveThread);
    SetBusy(False);
    AxisChart.SetResult(AxisResult);
    AxisRender;
    Exit;
  end;
  Ok := SolveThread.Ok;
  FreeAndNil(SolveThread);
  SetBusy(False);
  if SolveIsCFD then FinishCFD(Ok) else FinishSolve(SolveKind, Ok);
end;

{ mesma resolucao sem thread (captura de tela por linha de comando) }
procedure TMultiPhysicsForm.SolveSync;
var
  K: TAnalysisKind;
  Ok: Boolean;
begin
  if FKind = tkCFD then
  begin
    StartCFD(True);
    Exit;
  end;
  if not PrepareSolve(K) then Exit;
  Screen.Cursor := crHourGlass;
  try
    Ok := Run.Run(K);
  finally
    Screen.Cursor := crDefault;
  end;
  FinishSolve(K, Ok);
end;

procedure TMultiPhysicsForm.FinishSolve(K: TAnalysisKind; Ok: Boolean);
var
  I: Integer;
begin
  HasResult := Ok;
  HasCFD := False;
  Log.Lines.Add('--- ' + AnalysisKindName(K) + ' ---');
  for I := 0 to Run.Log.Count - 1 do Log.Lines.Add(Run.Log[I]);
  if not HasResult then
  begin
    SetStatus(SuiteTr('Não resolvido') + ': ' + SuiteTr(Run.Message));
    SetBadge('Não resolvido', clSuiteDanger);
    View.SetMesh(Run.Mesh);
    RefreshTree;
    Exit;
  end;
  if Run.Fidelity = flEngineering then
    SetBadge(AnalysisKindName(K) + ': ENGENHARIA', clSuiteSuccess)
  else
    SetBadge(AnalysisKindName(K) + ': ESTIMATIVA', clSuiteWarning);
  SetStatus(Format('%s resolvida em %d ms (%s).', [AnalysisKindName(K), Run.ElapsedMs, FidelityName(Run.Fidelity)]));
  { a peca nao aguenta: isto vale mais que a confianca do calculo }
  if (K in [akStatic, akThermoMechanical]) and (Run.StaticRes.MinSafety < 1) then
  begin
    SetBadge(Format(SuiteTr('A peça não aguenta: fator de segurança %.2f'), [Run.StaticRes.MinSafety]), clSuiteDanger);
    SetStatus(Format(SuiteTr('A tensão passa do escoamento do material: fator de segurança %.2f, menor que 1.'), [Run.StaticRes.MinSafety]));
    Log.Lines.Add(Format(SuiteTr('A tensão passa do escoamento do material: fator de segurança %.2f, menor que 1.'), [Run.StaticRes.MinSafety]));
  end;
  View.SetMesh(Run.Mesh);
  CbField.Items.Clear;
  case K of
    akStatic: CbField.Items.CommaText := '"Deslocamento resultante (URES)","Deslocamento X (UX)","Deslocamento Y (UY)",' +
      '"Deslocamento Z (UZ)","Tensão de von Mises","Fator de segurança"';
    akThermal: CbField.Items.CommaText := '"Temperatura"';
    akThermoMechanical: CbField.Items.CommaText := '"Deslocamento resultante (URES)","Deslocamento X (UX)","Deslocamento Y (UY)",' +
      '"Deslocamento Z (UZ)","Tensão de von Mises","Fator de segurança","Temperatura"';
    akModal:
      for I := 0 to High(Run.ModalRes.Freq) do
        CbField.Items.Add(Format('Modo %d: %.2f Hz', [I + 1, Run.ModalRes.Freq[I]]));
  end;
  CbField.ItemIndex := 0;
  CkAnimate.Checked := K = akModal;
  RefreshTree;
  ShowStep(tsResults);
end;

{ ---------------- 6 resultados ---------------- }

procedure TMultiPhysicsForm.ShowResultField;
var
  V: array of Double;
  I, NN, Mode: Integer;
  S: Double;
  Txt: string;
begin
  if HasCFD then
  begin
    ShowCFDField;
    Exit;
  end;
  if not HasResult then
  begin
    View.ClearScalar;
    View.ClearDisplacement;
    Exit;
  end;
  NN := Run.Mesh.NodeCount;
  CkDeformed.Enabled := Run.Kind <> akModal; CkAnimate.Enabled := True; CkUndeformed.Enabled := True;
  CkLoads.Enabled := Run.Kind <> akModal; EdScale.Enabled := True;
  CbCutAxis.Enabled := False; EdCutPos.Enabled := False;
  View.ClearMarks;
  View.ClearOverlay;
  View.Animate := False;
  View.ShowUndeformed := CkUndeformed.Checked;
  if CkLoads.Checked and (Run.Kind <> akModal) then ShowMarks(True);
  V := nil;
  Txt := CbField.Text;
  if Run.Kind = akModal then
  begin
    Mode := Max(0, CbField.ItemIndex);
    if Mode <= High(Run.ModalRes.Shapes) then
    begin
      SetLength(V, NN);
      for I := 0 to NN - 1 do
        V[I] := Sqrt(Sqr(Run.ModalRes.Shapes[Mode][3 * I]) + Sqr(Run.ModalRes.Shapes[Mode][3 * I + 1]) + Sqr(Run.ModalRes.Shapes[Mode][3 * I + 2]));
      View.SetScalar(V, SuiteTr('Forma modal'), 'rel.');
      S := EdScale.Value;
      if S = 0 then S := View.AutoScale(Run.ModalRes.Shapes[Mode]);
      View.SetDisplacement(Run.ModalRes.Shapes[Mode], S);
      View.Animate := CkAnimate.Checked;
    end;
  end
  else
  begin
    SetLength(V, NN);
    if Pos('Temperatura', Txt) = 1 then
    begin
      for I := 0 to NN - 1 do V[I] := Run.ThermalRes.T[I];
      View.SetScalar(V, SuiteTr('Temperatura'), '°C');
    end
    else if Pos('Tensão', Txt) = 1 then
    begin
      for I := 0 to NN - 1 do V[I] := Run.StaticRes.VonMises[I] / 1e6;
      View.SetScalar(V, 'von Mises', 'MPa');
    end
    else if Pos('Fator', Txt) = 1 then
    begin
      { cada no com o escoamento da propria peca }
      for I := 0 to NN - 1 do
        if I <= High(Run.StaticRes.NodeSafety) then V[I] := Min(10, Run.StaticRes.NodeSafety[I]) else V[I] := 10;
      View.SetScalar(V, SuiteTr('Fator de segurança (máx. 10)'), '');
    end
    else if (Length(Run.StaticRes.U) = 3 * NN) and (Pos('(U', Txt) > 0) and (Pos('(URES)', Txt) = 0) then
    begin
      { componente: UX, UY ou UZ }
      Mode := Ord(Txt[Pos('(U', Txt) + 2]) - Ord('X');
      for I := 0 to NN - 1 do V[I] := 1000 * Run.StaticRes.U[3 * I + EnsureRange(Mode, 0, 2)];
      View.SetScalar(V, 'U' + Chr(Ord('X') + EnsureRange(Mode, 0, 2)), 'mm');
    end
    else if Length(Run.StaticRes.U) = 3 * NN then
    begin
      for I := 0 to NN - 1 do
        V[I] := 1000 * Sqrt(Sqr(Run.StaticRes.U[3 * I]) + Sqr(Run.StaticRes.U[3 * I + 1]) + Sqr(Run.StaticRes.U[3 * I + 2]));
      View.SetScalar(V, 'URES', 'mm');
    end;
    if CkDeformed.Checked and (Length(Run.StaticRes.U) = 3 * NN) then
    begin
      S := EdScale.Value;
      if S = 0 then S := View.AutoScale(Run.StaticRes.U);
      View.SetDisplacement(Run.StaticRes.U, S);
      View.Animate := CkAnimate.Checked;
    end
    else
      View.ClearDisplacement;
  end;
  { resumo }
  Txt := AnalysisKindName(Run.Kind) + #13#10 + 'Fidelidade: ' + FidelityName(Run.Fidelity);
  if Run.Fidelity <> flEngineering then Txt := Txt + #13#10 + '(' + Run.FidelityReason + ')';
  if Run.Convergence >= 0 then Txt := Txt + Format(#13#10'Variação entre malhas: %.2f%%', [Run.Convergence * 100]);
  Txt := Txt + Format(#13#10'Malha: %d nós, %d elementos', [Run.Mesh.NodeCount, Run.Mesh.ElemCount]);
  case Run.Kind of
    akStatic, akThermoMechanical:
      begin
        Txt := Txt + #13#10#13#10'Deslocamento máximo: ' + FormatLength(Run.StaticRes.MaxDisp);
        Txt := Txt + #13#10'von Mises máximo: ' + FormatStress(Run.StaticRes.MaxVonMises);
        if Run.StaticRes.MinSafety < 1e30 then Txt := Txt + Format(#13#10'Fator de segurança mínimo: %.2f', [Run.StaticRes.MinSafety]);
        Txt := Txt + Format(#13#10'Reação: (%s, %s, %s)', [FormatForce(Run.StaticRes.Reaction.X),
          FormatForce(Run.StaticRes.Reaction.Y), FormatForce(Run.StaticRes.Reaction.Z)]);
        if Run.Kind = akThermoMechanical then
          Txt := Txt + Format(#13#10'Temperatura: %.1f a %.1f C', [Run.ThermalRes.MinT, Run.ThermalRes.MaxT]);
      end;
    akThermal:
      Txt := Txt + Format(#13#10#13#10'Temperatura: %.2f a %.2f C'#13#10'Calor pelas faces fixas: %.3f W',
        [Run.ThermalRes.MinT, Run.ThermalRes.MaxT, Run.ThermalRes.HeatIn]);
    akModal:
      begin
        Txt := Txt + #13#10;
        for I := 0 to High(Run.ModalRes.Freq) do
        begin
          Txt := Txt + Format(#13#10'Modo %d: %.2f Hz', [I + 1, Run.ModalRes.Freq[I]]);
          if I <= High(Run.ModalRes.EffMass) then
            Txt := Txt + Format('  (massa efetiva x %.0f%% y %.0f%% z %.0f%%)', [100 * Run.ModalRes.EffMass[I][0],
              100 * Run.ModalRes.EffMass[I][1], 100 * Run.ModalRes.EffMass[I][2]]);
        end;
      end;
  end;
  if Run.Kind in [akStatic, akThermoMechanical] then Txt := BendingText + Txt;
  LbSummary.Caption := Txt;
  LbSummary.Top := 204;
  LbSummary.Constraints.MaxWidth := 290;
  LbSummary.AutoSize := True;
  BtExportCSV.Top := Max(560, LbSummary.Top + LbSummary.Height + 14);
  BtExportVTK.Top := BtExportCSV.Top;
  ShowStudy;
  { cabecalho do grafico: modelo, estudo, tipo de grafico, escala }
  Txt := 'Modelo: ' + P.Name + #10'Estudo: ' + AnalysisKindName(Run.Kind) + ' (' + FidelityName(Run.Fidelity) + ')' +
    #10'Tipo de gráfico: ' + CbField.Text;
  if View.DispScale <> 0 then
    if (Run.Kind = akModal) or CkDeformed.Checked then
      Txt := Txt + #10'Escala de deformação: ' + FormatFloat('0.##', View.DispScale);
  View.Message := Txt;
end;

{ apoios, flecha no ponto da forca e forcas de escoamento e de ruptura }
function TMultiPhysicsForm.BendingText: string;
var
  I: Integer;
  T: string;
  W: Double;
  L: TStringList;
  Rm: TRampResult;

  { sem o residuo da conta: 5E-9 N e zero }
  function Fz(V, Whole: Double): string;
  begin
    if Abs(V) < 1e-4 * Whole then V := 0;
    Result := FormatForce(V);
  end;

  function Mm(V: Double): string;
  begin
    if Abs(V) >= 1e-5 then Result := FormatFloat('0.###', V * 1000) else Result := FormatFloat('0.######', V * 1000);
    Result := Result + ' mm';
  end;

  procedure Line(const S: string);
  begin
    Result := Result + #13#10 + S;
  end;

  function PartsYield: string;
  begin
    if Rm.YieldFactor * Rm.FinalForce <= Rm.FinalForce then Result := SuiteTr('dentro do ensaio')
    else Result := SuiteTr('acima da força máxima do ensaio; estimada pela mesma reta');
  end;

begin
  Result := '';
  W := VLength(Run.StaticRes.Applied);
  Rm := Run.StaticRes.Ramp;
  if (Length(Run.Regions) = 0) and (Length(Run.Supports) = 0) and not Rm.Active then Exit;
  if Rm.Active then
  begin
    Result := SuiteTr('FORÇA VARIÁVEL (ESTIMATIVA)');
    if Rm.YieldFactor >= 0 then
      Line(Format(SuiteTr('Começa a deformar de vez: %s, com flecha de %s'), [FormatForce(Rm.YieldFactor * Rm.FinalForce), Mm(Rm.YieldDisp)]) +
        ' (' + PartsYield + ').')
    else if Rm.MissingYield <> '' then
      Line(Format(SuiteTr('Escoamento: informe o limite do material de %s na etapa Materiais.'), [Rm.MissingYield]));
    if Rm.BreakFactor >= 0 then
      Line(Format(SuiteTr('Ruptura estimada: %s, com flecha de %s'), [FormatForce(Rm.BreakFactor * Rm.FinalForce), Mm(Rm.BreakDisp)]) + '.')
    else if Rm.MissingUltimate <> '' then
      Line(Format(SuiteTr('Ruptura: informe a tensão de ruptura do material de %s na etapa Materiais.'), [Rm.MissingUltimate]));
    Line(SuiteTr('Cálculo linear: metal dúctil costuma dobrar e aguentar mais que isso antes de quebrar. Confirme com ensaio real.'));
    Line('');
  end;
  if (Length(Run.Regions) > 0) or (Length(Run.Supports) > 0) then
  begin
    Line(SuiteTr('PONTOS DO ENSAIO'));
    for I := 0 to High(Run.Supports) do
    begin
      with Run.Supports[I] do
        T := Format(SuiteTr('%s: reação (%s, %s, %s)'), [Name, Fz(F0.X + F1.X, W), Fz(F0.Y + F1.Y, W), Fz(F0.Z + F1.Z, W)]);
      if HasStudy and (SupportMoment(Run.Study, Run.Supports[I], 1) > 1e-3 * W * Run.Study.Height) then
        T := T + ', ' + Format(SuiteTr('momento %s N·m'), [FormatFloat('0.##', SupportMoment(Run.Study, Run.Supports[I], 1))]);
      Line(T);
    end;
    for I := 0 to High(Run.Regions) do
      if Run.Regions[I].Kind = flForce then
        Line(Format(SuiteTr('%s: a peça cede %s nesse ponto'), [Run.Regions[I].Name,
          Mm(VDot(Run.Regions[I].Disp, VNormalize(Run.Regions[I].Vec)))]))
      else if Length(Run.Supports) = 0 then
        Line(Format(SuiteTr('%s: reação (%s, %s, %s)'), [Run.Regions[I].Name, Fz(Run.Regions[I].Reaction.X, W),
          Fz(Run.Regions[I].Reaction.Y, W), Fz(Run.Regions[I].Reaction.Z, W)]));
  end;
  if Length(Run.Regions) > 0 then
    Line(SuiteTr('A tensão não conta o amassado embaixo do apoio e da força.'));
  L := TStringList.Create;
  try
    L.Delimiter := '|'; L.StrictDelimiter := True;
    for I := 0 to Run.Notes.Count - 1 do
    begin
      L.DelimitedText := Run.Notes[I];
      T := '';
      if (L[0] = 'moved') and (L.Count = 3) then
        T := Format(SuiteTr('%s: o ponto não estava na superfície e foi levado %s mm até ela.'), [L[1], L[2]])
      else if (L[0] = 'block') and (L.Count = 3) then
        T := Format(SuiteTr('%s foi calculada como bloco maciço, mas a peça real ocupa só %s%% dele: a peça real flete mais e quebra com menos força.'), [L[1], L[2]])
      else if (L[0] = 'shape') and (L.Count = 3) then
        T := Format(SuiteTr('%s: a malha ficou %s%% diferente do volume do desenho. Diminua o tamanho dos elementos.'), [L[1], L[2]])
      else if (L[0] = 'coarse') and (L.Count = 3) then
        T := Format(SuiteTr('%s: detalhes demais para o tamanho pedido; a malha usou elementos de %s mm.'), [L[1], L[2]])
      else if (L[0] = 'lift') and (L.Count = 2) then
        T := Format(SuiteTr('%s: a peça levantaria desse apoio, e a conta supõe que ele a segura.'), [L[1]])
      else if (L[0] = 'large') and (L.Count = 2) then
        T := Format(SuiteTr('A flecha é %s%% do tamanho da peça: grande demais para o cálculo linear.'), [L[1]]);
      if T <> '' then Line(SuiteTr('Atenção') + ': ' + T);
    end;
  finally
    L.Free;
  end;
  Result := TrimLeft(Result) + #13#10#13#10;
end;

{ ---------------- graficos do ensaio ---------------- }

const
  STUDY_NAME: array[TStudyChart] of string = ('Força x flexão', 'Esforço em cada apoio', 'Esforço nos apoios x força',
    'Momento nos apoios x força', 'Flecha ao longo da peça', 'Esforço cortante', 'Momento fletor',
    'Tensão ao longo da peça', 'Fator de segurança x força');

function TMultiPhysicsForm.HasStudy: Boolean;
begin
  Result := HasResult and not HasCFD and (Run.Kind = akStatic) and Run.Study.HasForce;
end;

{ o momento so interessa em apoio que prende o giro (engaste) }
function TMultiPhysicsForm.HasSupportMoment: Boolean;
var
  I: Integer;
begin
  Result := False;
  if not HasStudy then Exit;
  for I := 0 to High(Run.Supports) do
    if SupportMoment(Run.Study, Run.Supports[I], 1) > 1e-3 * VLength(Run.StaticRes.Applied) * Run.Study.Height then Exit(True);
end;

function TMultiPhysicsForm.StudyApplies(K: TStudyChart): Boolean;
begin
  Result := HasStudy;
  case K of
    scSupports, scSupportForce: Result := Result and (Length(Run.Supports) > 0);
    scSupportMoment: Result := Result and HasSupportMoment;
  end;
end;

procedure TMultiPhysicsForm.FillStudyChart(C: TPhysicsChart; K: TStudyChart);
const
  { cores separadas na luz e no matiz, para distinguir as linhas dos apoios }
  LINE_COLORS: array[0..5] of TColor = ($00C06020, $002080E0, $0040A040, $003030D0, $00A040A0, $00808020);
var
  Rm: TRampResult;
  St: TBendingStudy;
  Mat: TMaterial;
  I, J, Best, N: Integer;
  F, W, TopF, Safety: Double;
  V: array of Double;

  { 4 algarismos, sem zeros sobrando }
  function Sig(X: Double): string;
  begin
    if Abs(X) < 1e-9 then Result := '0'
    else if Abs(X) >= 1000 then Result := FormatFloat('0', X)
    else if Abs(X) >= 100 then Result := FormatFloat('0.#', X)
    else if Abs(X) >= 10 then Result := FormatFloat('0.##', X)
    else if Abs(X) >= 0.01 then Result := FormatFloat('0.###', X)
    else Result := FormatFloat('0.#####', X);
  end;

  function Mm(X: Double): string;
  begin
    if Abs(X) < 1e-7 then X := 0;
    Result := Sig(X * 1000) + ' mm';
  end;

  function Nm(X: Double): string;
  begin
    Result := FormatFloat('0.##', X) + ' N·m';
  end;

  { fator da carga na amostra I e a forca correspondente }
  function Factor(I_: Integer): Double;
  begin
    if Rm.Active then Result := Rm.XFactor[I_] else Result := TopF * I_ / N;
  end;

  function Effort(const E: TSupportEffort; AF: Double; Moment: Boolean): Double;
  var
    Q: TSupportEffort;
  begin
    Q := E;
    if not Rm.Active then
    begin
      { carga fixa: tudo cresce junto }
      Q.F1 := VAdd(E.F0, E.F1); Q.F0 := V3(0, 0, 0);
      Q.M1 := VAdd(E.M0, E.M1); Q.M0 := V3(0, 0, 0);
    end;
    if Moment then Result := SupportMoment(St, Q, AF) else Result := SupportForce(St, Q, AF);
  end;

  procedure ForceMarks;
  begin
    C.AddMarker(W, SuiteTr('Fim do ensaio') + ': ' + FormatForce(W), clSuiteMuted);
    if (Safety > 0) and (Safety <= TopF * 1.000001) then
      C.AddMarker(Safety * W, SuiteTr('Escoamento') + ': ' + FormatForce(Safety * W), clSuiteWarning);
    if Rm.Active and (Rm.BreakFactor >= 0) and (Rm.BreakFactor <= TopF * 1.000001) then
      C.AddMarker(Rm.BreakFactor * W, SuiteTr('Ruptura') + ': ' + FormatForce(Rm.BreakFactor * W), clSuiteDanger);
  end;

  procedure Along(const X, Y: TDoubleArray; Scale: Double; const AName, AUnit: string; AsLength: Boolean);
  var
    Q: Integer;
  begin
    C.SetX(SuiteTr('Posição na peça') + ' ' + Chr(Ord('X') + St.L), 'mm');
    C.SetY(AName, AUnit);
    if not St.Beam then begin C.Note := SuiteTr(St.Reason); Exit; end;
    if St.Short then C.Note := SuiteTr('Peça curta para uma viga: use como aproximação.')
    else if St.Skew then C.Note := SuiteTr('Há carga também fora deste plano: o gráfico mostra só o plano principal.');
    C.AddSeries(AName, AUnit, clDefault);
    Best := 0;
    for Q := 0 to High(X) do
    begin
      C.AddSample(X[Q] * 1000, [Y[Q] * Scale]);
      if Abs(Y[Q]) > Abs(Y[Best]) * (1 + 1e-6) then Best := Q;
    end;
    for Q := 0 to High(St.Places) do
      if St.Places[Q].Support then C.AddMarker(St.Places[Q].X * 1000, St.Places[Q].Name, clSuiteSuccess)
      else C.AddMarker(St.Places[Q].X * 1000, St.Places[Q].Name, clSuiteDanger);
    if AsLength and (Length(X) > 0) then
      C.AddPoint(X[Best] * 1000, Y[Best] * Scale, Sig(Y[Best] * Scale) + ' ' + AUnit + ' (' + Mm(X[Best]) + ')', clSuitePrimary);
  end;

begin
  C.Clear;
  if not HasStudy then Exit;
  Rm := Run.StaticRes.Ramp;
  St := Run.Study;
  Mat := P.Part(Run.Mesh.Elems[0].Part).Material;
  C.Title := SuiteTr(STUDY_NAME[K]);
  if Run.Fidelity <> flEngineering then C.Title := C.Title + ' (' + SuiteTr('ESTIMATIVA') + ')';
  N := 40; TopF := 1; Safety := -1;
  if Rm.Active then
  begin
    W := Rm.FinalForce; TopF := Rm.XFactor[N]; Safety := Rm.YieldFactor;
  end
  else
  begin
    W := VLength(Run.StaticRes.Applied);
    if Run.StaticRes.MinSafety < 50 then Safety := Run.StaticRes.MinSafety;
    if Safety > 1 then TopF := Safety;
  end;
  if (W <= 0) and (K in [scForce, scSupportForce, scSupportMoment, scSafety]) then
  begin
    C.SetY(SuiteTr('Força'), 'N');
    C.Note := SuiteTr('Sem força aplicada: este gráfico precisa de uma força.');
    Exit;
  end;
  case K of
    scForce:
      begin
        C.SetX(SuiteTr('Flecha'), 'mm');
        C.SetY(SuiteTr('Força'), 'N');
        C.AddSeries(SuiteTr('Força'), 'N', clDefault);
        for I := 0 to N do
          if Rm.Active then C.AddSample(Rm.XDisp[I] * 1000, [Rm.XFactor[I] * W])
          else C.AddSample(Factor(I) * Run.StaticRes.MaxDisp * 1000, [Factor(I) * W]);
        C.AddPoint(Run.StaticRes.MaxDisp * 1000, W, SuiteTr('Fim do ensaio') + ': ' + FormatForce(W) + ', ' + Mm(Run.StaticRes.MaxDisp), clSuiteMuted);
        if (Safety > 0) and (Safety <= TopF * 1.000001) then
        begin
          if Rm.Active then F := Rm.YieldDisp else F := Safety * Run.StaticRes.MaxDisp;
          C.AddPoint(F * 1000, Safety * W, SuiteTr('Escoamento') + ': ' + FormatForce(Safety * W) + ', ' + Mm(F), clSuiteWarning);
        end;
        if Rm.Active and (Rm.BreakFactor >= 0) and (Rm.BreakFactor <= TopF * 1.000001) then
          C.AddPoint(Rm.BreakDisp * 1000, Rm.BreakFactor * W, SuiteTr('Ruptura') + ': ' + FormatForce(Rm.BreakFactor * W) + ', ' + Mm(Rm.BreakDisp), clSuiteDanger);
      end;
    scSupports:
      begin
        C.SetY(SuiteTr('Força no apoio'), 'N');
        C.Note := Format(SuiteTr('Com a força de %s. Negativo: a peça puxa o apoio.'), [FormatForce(W)]);
        for I := 0 to High(Run.Supports) do
        begin
          F := SupportForce(St, Run.Supports[I], 1);
          if Abs(F) < 1e-6 * W then F := 0;
          if SupportMoment(St, Run.Supports[I], 1) > 1e-3 * W * St.Height then
            C.AddBar(Run.Supports[I].Name, F, FormatForce(F) + ' / ' + Nm(SupportMoment(St, Run.Supports[I], 1)), clSuitePrimary)
          else
            C.AddBar(Run.Supports[I].Name, F, FormatForce(F), clSuitePrimary);
        end;
      end;
    scSupportForce, scSupportMoment:
      begin
        C.SetX(SuiteTr('Força'), 'N');
        if K = scSupportForce then C.SetY(SuiteTr('Força no apoio'), 'N') else C.SetY(SuiteTr('Momento no apoio'), 'N·m');
        SetLength(V, Min(6, Length(Run.Supports)));
        for J := 0 to High(V) do C.AddSeries(Run.Supports[J].Name, '', LINE_COLORS[J]);
        for I := 0 to N do
        begin
          for J := 0 to High(V) do V[J] := Effort(Run.Supports[J], Factor(I), K = scSupportMoment);
          C.AddSample(Factor(I) * W, V);
        end;
        if Length(Run.Supports) > 6 then C.Note := SuiteTr('Mostra os seis primeiros apoios; o gráfico por apoio mostra todos.');
        ForceMarks;
      end;
    scDeflection: Along(St.DX, St.Defl, 1000, SuiteTr('Flecha'), 'mm', True);
    scShear: Along(St.X, St.V, 1, SuiteTr('Esforço cortante'), 'N', True);
    scMoment: Along(St.X, St.M, 1, SuiteTr('Momento fletor'), 'N·m', True);
    scStress:
      begin
        Along(St.SX, St.Stress, 1e-6, SuiteTr('Tensão'), 'MPa', True);
        if St.Beam then
        begin
          if Mat.YieldStrength > 0 then C.AddLimit(Mat.YieldStrength / 1e6, SuiteTr('Escoamento') + ': ' + FormatStress(Mat.YieldStrength), clSuiteWarning);
          if Mat.UltimateStrength > 0 then C.AddLimit(Mat.UltimateStrength / 1e6, SuiteTr('Ruptura') + ': ' + FormatStress(Mat.UltimateStrength), clSuiteDanger);
        end;
      end;
    scSafety:
      begin
        C.SetX(SuiteTr('Força'), 'N');
        C.SetY(SuiteTr('Fator de segurança'), '-');
        if Safety <= 0 then
        begin
          C.Note := SuiteTr('Informe a tensão de escoamento do material na etapa Materiais, ou aumente a força.');
          Exit;
        end;
        C.Note := SuiteTr('Folga até a peça deformar de vez. Acima de 10 aparece como 10.');
        C.AddSeries(SuiteTr('Fator de segurança'), '-', clDefault);
        for I := 0 to N do
        begin
          if Rm.Active then F := Rm.XSafety[I]
          else if Factor(I) > 0 then F := Safety / Factor(I)
          else F := 10;
          C.AddSample(Factor(I) * W, [Min(10, F)]);
        end;
        C.AddLimit(1, SuiteTr('Limite: 1'), clSuiteDanger);
        ForceMarks;
      end;
  end;
end;

{ a curva principal mantem o nome antigo }
function TMultiPhysicsForm.StudyFile(const Base: string; K: TStudyChart): string;
begin
  if K = scForce then Result := Base + '-curva.png' else Result := Base + '-grafico' + IntToStr(Ord(K) + 1) + '.png';
end;

procedure TMultiPhysicsForm.SaveStudyImages(const Base: string);
var
  K: TStudyChart;
  C: TPhysicsChart;
  Bmp: TBitmap;
  Png: TPortableNetworkGraphic;
begin
  C := TPhysicsChart.Create(nil);
  try
    for K := Low(TStudyChart) to High(TStudyChart) do
    begin
      if not StudyApplies(K) then Continue;
      FillStudyChart(C, K);
      Bmp := TBitmap.Create; Png := TPortableNetworkGraphic.Create;
      try
        Bmp.SetSize(900, 340);
        C.DrawTo(Bmp.Canvas, 900, 340);
        Png.Assign(Bmp);
        Png.SaveToFile(StudyFile(Base, K));
      finally
        Png.Free; Bmp.Free;
      end;
    end;
  finally
    C.Free;
  end;
end;

{ o grafico do ensaio fica embaixo da peca, com a lista para trocar }
procedure TMultiPhysicsForm.ShowStudy;
var
  K: TStudyChart;
begin
  if not View.Visible and not Chart.Visible then Exit;
  StudyBar.Visible := HasStudy and (FStep = tsResults);
  if not StudyBar.Visible then
  begin
    Chart.Visible := False;
    View.Align := alClient;
    Exit;
  end;
  if not StudyApplies(FStudyKind) then FStudyKind := scForce;
  CbStudy.Items.Clear;
  for K := Low(TStudyChart) to High(TStudyChart) do
    if StudyApplies(K) then
    begin
      CbStudy.Items.AddObject(SuiteTr(STUDY_NAME[K]), TObject(PtrUInt(Ord(K))));
      if K = FStudyKind then CbStudy.ItemIndex := CbStudy.Items.Count - 1;
    end;
  Log.Visible := False; LogSplit.Visible := False;
  View.Align := alTop;
  if FStudyBig then View.Height := Max(90, Work.ClientHeight div 6)
  else View.Height := Max(150, Work.ClientHeight div 2 - 40);
  if FStudyBig then BtStudyBig.Caption := SuiteTr('Reduzir') else BtStudyBig.Caption := SuiteTr('Ampliar');
  { de cima para baixo: barra da vista, vista, barra do grafico, grafico }
  ViewBar.Top := 0;
  View.Top := ViewBar.Height;
  StudyBar.Top := View.Top + View.Height + 1;
  Chart.Align := alClient;
  Chart.Visible := True;
  FillStudyChart(Chart, FStudyKind);
end;

procedure TMultiPhysicsForm.StudyChange(Sender: TObject);
begin
  if CbStudy.ItemIndex < 0 then Exit;
  FStudyKind := TStudyChart(PtrUInt(CbStudy.Items.Objects[CbStudy.ItemIndex]));
  FillStudyChart(Chart, FStudyKind);
end;

procedure TMultiPhysicsForm.StudyStepClick(Sender: TObject);
begin
  if CbStudy.Items.Count = 0 then Exit;
  CbStudy.ItemIndex := (CbStudy.ItemIndex + TComponent(Sender).Tag + CbStudy.Items.Count) mod CbStudy.Items.Count;
  StudyChange(nil);
end;

procedure TMultiPhysicsForm.StudyBigClick(Sender: TObject);
begin
  FStudyBig := not FStudyBig;
  ShowStudy;
end;

procedure TMultiPhysicsForm.StudyCSVClick(Sender: TObject);
var
  D: TSaveDialog;
begin
  D := TSaveDialog.Create(Self);
  try
    D.Filter := 'CSV (*.csv)|*.csv';
    D.DefaultExt := 'csv';
    D.FileName := P.Name + ' - ' + CbStudy.Text + '.csv';
    if not D.Execute then Exit;
    Chart.SaveCSV(D.FileName);
    SetStatus(SuiteTr('CSV salvo em') + ' ' + D.FileName);
  finally
    D.Free;
  end;
end;

procedure TMultiPhysicsForm.FieldChange(Sender: TObject);
begin
  if FStep = tsResults then ShowResultField;
end;

procedure TMultiPhysicsForm.ExportCSVClick(Sender: TObject);
var
  D: TSaveDialog;
  L: TStringList;
  I: Integer;
  Line: string;
  M: TFEMMesh;

  function F(V: Double): string;
  begin
    Result := FloatToStr(V, InvariantFS);
  end;

begin
  if HasCFD then
  begin
    { escoamento: pressao na superficie por no; a grade completa vai no VTK }
    D := TSaveDialog.Create(Self);
    L := TStringList.Create;
    try
      D.Filter := 'CSV (*.csv)|*.csv';
      D.DefaultExt := 'csv';
      D.FileName := P.Name + '_escoamento.csv';
      if not D.Execute then Exit;
      M := Run.Mesh;
      L.Add('# MultiPhysics - escoamento externo (Lattice Boltzmann) - fidelidade ESTIMATIVA');
      L.Add('# ' + StringReplace(CFD.Summary, #13#10, #10'# ', [rfReplaceAll]));
      L.Add('no;x_m;y_m;z_m;pressao_superficie_pa');
      for I := 0 to M.NodeCount - 1 do
        if (I <= High(CFDSurface)) then
          L.Add(IntToStr(I) + ';' + F(M.Nodes[I].X) + ';' + F(M.Nodes[I].Y) + ';' + F(M.Nodes[I].Z) + ';' + F(CFDSurface[I]));
      L.SaveToFile(D.FileName);
      SetStatus('CSV salvo em ' + D.FileName + ' (campo completo: use VTK).');
    finally
      L.Free;
      D.Free;
    end;
    Exit;
  end;
  if not HasResult then begin SetStatus('Resolva uma análise antes.'); Exit; end;
  D := TSaveDialog.Create(Self);
  L := TStringList.Create;
  try
    D.Filter := 'CSV (*.csv)|*.csv';
    D.DefaultExt := 'csv';
    D.FileName := P.Name + '_resultado.csv';
    if not D.Execute then Exit;
    M := Run.Mesh;
    L.Add('# MultiPhysics - ' + AnalysisKindName(Run.Kind) + ' - fidelidade ' + FidelityName(Run.Fidelity));
    Line := 'no;x_m;y_m;z_m';
    if Length(Run.StaticRes.U) = 3 * M.NodeCount then Line := Line + ';ux_m;uy_m;uz_m;von_mises_pa';
    if Length(Run.ThermalRes.T) = M.NodeCount then Line := Line + ';temperatura_c';
    L.Add(Line);
    for I := 0 to M.NodeCount - 1 do
    begin
      Line := IntToStr(I) + ';' + F(M.Nodes[I].X) + ';' + F(M.Nodes[I].Y) + ';' + F(M.Nodes[I].Z);
      if Length(Run.StaticRes.U) = 3 * M.NodeCount then
        Line := Line + ';' + F(Run.StaticRes.U[3 * I]) + ';' + F(Run.StaticRes.U[3 * I + 1]) + ';' +
          F(Run.StaticRes.U[3 * I + 2]) + ';' + F(Run.StaticRes.VonMises[I]);
      if Length(Run.ThermalRes.T) = M.NodeCount then Line := Line + ';' + F(Run.ThermalRes.T[I]);
      L.Add(Line);
    end;
    if Run.Kind = akModal then
      for I := 0 to High(Run.ModalRes.Freq) do L.Add(Format('# modo %d: %s Hz', [I + 1, F(Run.ModalRes.Freq[I])]));
    L.SaveToFile(D.FileName);
    SetStatus('CSV salvo em ' + D.FileName);
  finally
    L.Free;
    D.Free;
  end;
end;

{ ---------------- documento do estudo ---------------- }

{ pinta o controle num tamanho fixo, sem depender do tamanho da janela }
function TMultiPhysicsForm.ControlPng(C: TWinControl; W, H: Integer): string;
var
  A: TAlign;
  B: TRect;
  Bmp: TBitmap;
  V: Boolean;
begin
  A := C.Align; B := C.BoundsRect; V := C.Visible;
  Bmp := TBitmap.Create;
  try
    { controle escondido sairia preto }
    C.Visible := True; C.HandleNeeded;
    C.Align := alNone;
    C.SetBounds(0, 0, W, H);
    Bmp.SetSize(C.ClientWidth, C.ClientHeight);
    C.PaintTo(Bmp.Canvas, 0, 0);
    Result := BitmapPng(Bmp);
  finally
    Bmp.Free;
    C.BoundsRect := B; C.Align := A; C.Visible := V;
  end;
end;

function TMultiPhysicsForm.BitmapPng(Bmp: TBitmap): string;
var
  Png: TPortableNetworkGraphic;
  S: TStringStream;
begin
  Png := TPortableNetworkGraphic.Create; S := TStringStream.Create('');
  try
    Png.Assign(Bmp); Png.SaveToStream(S);
    Result := S.DataString;
  finally
    S.Free; Png.Free;
  end;
end;

function TMultiPhysicsForm.ChartPng(C: TPhysicsChart): string;
var
  Bmp: TBitmap;
begin
  Bmp := TBitmap.Create;
  try
    Bmp.SetSize(1000, 380);
    C.DrawTo(Bmp.Canvas, 1000, 380);
    Result := BitmapPng(Bmp);
  finally
    Bmp.Free;
  end;
end;

{ a peca e o que foi posto nela, por varios lados, e depois os campos do resultado }
procedure TMultiPhysicsForm.DocPictures(D: TStudyDoc);
const
  SIDES: array[0..2] of Integer = (1, 3, 5);     { superior, frente, esquerda }
var
  Y0, P0: Double;
  Help, Msg, Setup: string;
  I, F0: Integer;
  Anim: Boolean;

  function Shot(H: Integer; Zoom: Double = 1.3): string;
  begin
    View.HelpText := ''; View.Message := '';
    View.Zoom := Zoom;
    Result := ControlPng(View, 1000, H);
    View.Zoom := 1;
  end;

  procedure Field(Index: Integer);
  begin
    if Index >= CbField.Items.Count then Exit;
    CbField.ItemIndex := Index;
    ShowResultField;
    if HasCFD then View.SetView(Y0, P0) else View.SetView(-35, 25);
    { o escoamento passa alem da peca }
    D.Image(Shot(430, IfThen(HasCFD, 0.75, 1.3)), CbField.Items[Index]);
  end;

begin
  if FKind = tkBoard then
  begin
    if Station.HasBoard then begin D.Heading(SuiteTr('Imagens')); D.Image(ControlPng(Station.View, 1000, 620), SuiteTr('Placa')); end;
    Exit;
  end;
  if not (IsPartsKind(FKind) or (FKind = tkCNC) or ((FKind = tkMotor) and FMCADInfo.Ok)) then Exit;
  D.Heading(SuiteTr('Imagens'));
  Y0 := View.Yaw; P0 := View.Pitch; Help := View.HelpText; Msg := View.Message;
  F0 := CbField.ItemIndex; Anim := CkAnimate.Checked;
  try
    if FKind in [tkCNC, tkMotor] then
    begin
      if FKind = tkCNC then Setup := SuiteTr('Caminho da ferramenta e curso da máquina. Azul: corte. Verde: movimento rápido. Vermelho: erro.') else Setup := SuiteTr('Peças');
      D.Image(Shot(560), Setup);
      Exit;
    end;
    View.ClearScalar; View.ClearDisplacement; View.ClearOverlay;
    if HasResult then ShowMarks(FKind <> tkThermal) else View.ClearMarks;
    View.FitView; View.SetView(-35, 25);
    if P.BCCount > 0 then Setup := SuiteTr('Peças, apoios e cargas') else Setup := SuiteTr('Peças');
    D.Image(Shot(430), Setup);
    for I := 0 to High(SIDES) do
    begin
      View.SetView(VIEW_DIRS[SIDES[I]].Yaw, VIEW_DIRS[SIDES[I]].Pitch);
      if I < 2 then D.Image(Shot(560), SuiteTr(VIEW_DIRS[SIDES[I]].Caption), True);
    end;
    if not (HasResult or HasCFD) then Exit;
    CkAnimate.Checked := False;
    if HasCFD then begin Field(0); Field(2); Field(4); end
    else
      case Run.Kind of
        akModal: for I := 0 to Min(5, CbField.Items.Count - 1) do Field(I);
        akThermal: Field(0);
        akThermoMechanical: begin Field(6); Field(0); Field(4); if Run.StaticRes.MinSafety < 10 then Field(5); end;
        else begin Field(0); Field(4); if Run.StaticRes.MinSafety < 10 then Field(5); end;
      end;
  finally
    if CbField.Items.Count > 0 then CbField.ItemIndex := F0;
    CkAnimate.Checked := Anim;
    View.HelpText := Help;
    if HasResult or HasCFD then begin ShowResultField; if HasResult then View.FitView; end
    else begin View.Message := Msg; if IsPartsKind(FKind) then View.FitView; end;
    View.SetView(Y0, P0);
  end;
end;

procedure TMultiPhysicsForm.DocCharts(D: TStudyDoc);
var
  K: TStudyChart;
  C: TPhysicsChart;
  I: Integer;
  Lo, Hi, Last: Double;
begin
  if HasStudy then
  begin
    D.Heading(SuiteTr('Gráficos'));
    if not Run.Study.Beam then D.Note(SuiteTr(Run.Study.Reason));
    C := TPhysicsChart.Create(nil);
    try
      for K := Low(TStudyChart) to High(TStudyChart) do
        if StudyApplies(K) and (Run.Study.Beam or not (K in [scDeflection, scShear, scMoment, scStress])) then
        begin
          FillStudyChart(C, K);
          D.Image(ChartPng(C), SuiteTr(STUDY_NAME[K]));
        end;
    finally
      C.Free;
    end;
    Exit;
  end;
  if (FKind = tkVirtualAxis) and AxisResult.Valid then
  begin
    D.Heading(SuiteTr('Gráficos'));
    D.Image(ControlPng(AxisChart, 1000, 700), SuiteTr('Eixo virtual'));
    Exit;
  end;
  if IsFEMKind(FKind) or (FKind in [tkCFD, tkBoard]) or (Chart.SampleCount < 2) then Exit;
  D.Heading(SuiteTr('Gráficos'));
  D.Image(ChartPng(Chart), Chart.Title);
  D.BeginTable([SuiteTr('Curva'), SuiteTr('Menor'), SuiteTr('Maior'), SuiteTr('No fim')]);
  for I := 0 to Chart.SeriesCount - 1 do
  begin
    Chart.SeriesInfo(I, Lo, Hi, Last);
    if Abs(Last) < 1e-9 * Max(Abs(Lo), Abs(Hi)) then Last := 0;
    D.Row([Chart.SeriesLabel(I), Sig4(Lo), Sig4(Hi), Sig4(Last)]);
  end;
  D.EndTable;
end;

{ o rotulo que a pessoa ve em cima do campo }
function TMultiPhysicsForm.InputLabel(Index: Integer): string;
var
  C: TControl;
  L: TLabel;
  I, Best: Integer;
begin
  C := FInputs[Index].Control; Result := '';
  if C is TCheckBox then Exit(TCheckBox(C).Caption);
  Best := -1;
  for I := 0 to C.Parent.ControlCount - 1 do
    if C.Parent.Controls[I] is TLabel then
    begin
      L := TLabel(C.Parent.Controls[I]);
      if (L.Caption = '') or (L.Top >= C.Top) or (L.Left > C.Left + 4) or (L.Left + L.Width <= C.Left) then Continue;
      if L.Top > Best then begin Best := L.Top; Result := L.Caption; end;
    end;
  if Result = '' then Result := FInputs[Index].Key;
end;

{ o nome fica sem acento no arquivo; no documento, como se escreve }
function MaterialTitle(const S: string): string;
const
  PLAIN: array[0..6] of string = ('Aco', 'Aluminio', 'Latao', 'Titanio', 'Ceramica', 'generic', 'rigido');
  FULL: array[0..6] of string = ('Aço', 'Alumínio', 'Latão', 'Titânio', 'Cerâmica', 'genéric', 'rígido');
var
  I: Integer;
begin
  Result := S;
  for I := 0 to High(PLAIN) do Result := StringReplace(Result, PLAIN[I], FULL[I], [rfReplaceAll]);
end;

procedure TMultiPhysicsForm.DocInputs(D: TStudyDoc);
var
  I, J: Integer;
  B: TBoundaryCondition;
  Lo, Hi: TVector3;
  C: TControl;
  V, Where: string;
  Big: TStringList;
  F: Double;

  function Mm3(X, Y, Z: Double): string;
  begin
    Result := Sig4(X * 1000) + ' x ' + Sig4(Y * 1000) + ' x ' + Sig4(Z * 1000);
  end;

  function OrDash(X, K: Double): string;
  begin
    if X <= 0 then Result := SuiteTr('não informado') else Result := Sig4(X * K);
  end;

  function Bounds(Part: Integer): Boolean;
  var
    E, N: Integer;
  begin
    Result := False;
    for E := 0 to Run.Mesh.ElemCount - 1 do
      if Run.Mesh.Elems[E].Part = Part then
        for N := 0 to Min(3, Run.Mesh.NodesPerElement - 1) do
          with Run.Mesh.Nodes[Run.Mesh.Elems[E].N[N]] do
          begin
            if not Result then begin Lo := V3(X, Y, Z); Hi := Lo; Result := True; end;
            Lo := V3(Min(Lo.X, X), Min(Lo.Y, Y), Min(Lo.Z, Z));
            Hi := V3(Max(Hi.X, X), Max(Hi.Y, Y), Max(Hi.Z, Z));
          end;
  end;

  function Value: string;
  begin
    case B.Kind of
      bkForce, bkGravity:
        begin
          Result := Format('(%s, %s, %s) ', [Sig4(B.X), Sig4(B.Y), Sig4(B.Z)]) + IfThen(B.Kind = bkForce, 'N', 'm/s²');
          if B.Ramp then Result := FormatForce(B.Value) + ' ' + SuiteTr('a') + ' ' + FormatForce(VLength(V3(B.X, B.Y, B.Z))) + ', ' + Result;
        end;
      bkDisplacement: Result := Format('(%s, %s, %s) mm', [Sig4(B.X * 1000), Sig4(B.Y * 1000), Sig4(B.Z * 1000)]);
      bkPressure: Result := FormatStress(B.Value);
      bkTemperature: Result := Sig4(B.Value) + ' °C';
      bkHeatFlux: Result := Sig4(B.Value) + ' W/m²';
      bkConvection: Result := Sig4(B.Value) + ' W/m²K, ' + Sig4(B.Value2) + ' °C';
      bkHeatPower: Result := Sig4(B.Value) + ' W';
      else Result := '';
    end;
    if B.Kind in [bkFixed, bkDisplacement] then
      Result := Trim(Result + ' ' + SuiteTr('preso em') + ' ' + IfThen((B.DofMask = 0) or (B.DofMask and 1 <> 0), 'X ', '') +
        IfThen((B.DofMask = 0) or (B.DofMask and 2 <> 0), 'Y ', '') + IfThen((B.DofMask = 0) or (B.DofMask and 4 <> 0), 'Z', ''));
  end;

begin
  D.Heading(SuiteTr('Dados informados'));
  if IsPartsKind(FKind) then
  begin
    D.SubHeading(SuiteTr('Peças'));
    D.BeginTable([SuiteTr('Peça'), SuiteTr('Tamanho (mm)'), SuiteTr('Massa') + ' (kg)', SuiteTr('Material')]);
    for I := 0 to P.PartCount - 1 do
    begin
      if P.Part(I).Suppressed then Continue;
      V := '-'; if Bounds(I) then V := Mm3(Hi.X - Lo.X, Hi.Y - Lo.Y, Hi.Z - Lo.Z);
      D.Row([P.Part(I).ID, V, Sig4(P.Part(I).Mass), SuiteTr(MaterialTitle(P.Part(I).Material.Name))]);
    end;
    D.EndTable;
    if FKind <> tkCFD then
    begin
      D.SubHeading(SuiteTr('Materiais'));
      if FKind in [tkThermal, tkThermoMech] then
        D.BeginTable([SuiteTr('Material'), 'kg/m³', 'E (GPa)', SuiteTr('Escoamento') + ' (MPa)', 'W/m·K', '1e-6/K', SuiteTr('Uso até') + ' (°C)'])
      else
        D.BeginTable([SuiteTr('Material'), 'kg/m³', 'E (GPa)', 'Poisson', SuiteTr('Escoamento') + ' (MPa)', SuiteTr('Ruptura') + ' (MPa)']);
      for I := 0 to P.PartCount - 1 do
      begin
        V := '';
        for J := 0 to I - 1 do if P.Part(J).Material.Name = P.Part(I).Material.Name then V := '=';
        if V <> '' then Continue;
        with P.Part(I).Material do
          if FKind in [tkThermal, tkThermoMech] then
            D.Row([SuiteTr(MaterialTitle(Name)), Sig4(Density), Sig4(YoungModulus / 1e9), OrDash(YieldStrength, 1e-6), Sig4(ThermalConductivity),
              Sig4(ThermalExpansion * 1e6), OrDash(MaxServiceTemperature, 1)])
          else
            D.Row([SuiteTr(MaterialTitle(Name)), Sig4(Density), Sig4(YoungModulus / 1e9), Sig4(Poisson), OrDash(YieldStrength, 1e-6), OrDash(UltimateStrength, 1e-6)]);
      end;
      D.EndTable;
    end;
    if (P.BCCount > 0) and IsFEMKind(FKind) then
    begin
      D.SubHeading(SuiteTr('Apoios, cargas e temperaturas'));
      D.BeginTable([SuiteTr('Nome'), SuiteTr('Tipo'), SuiteTr('Lugar'), SuiteTr('Valor')]);
      for I := 0 to P.BCCount - 1 do
      begin
        B := P.BC(I);
        Where := B.TargetID;
        if B.TargetFace <> '' then Where := Where + ', ' + SuiteTr('face') + ' ' + Copy(B.TargetFace, LastDelimiter('/', B.TargetFace) + 1, MaxInt);
        if B.Region <> rgFace then
          Where := Where + ', ' + SuiteTr(IfThen(B.Region = 1, 'ponto', 'linha')) + Format(' (%s, %s, %s) mm', [Sig4(B.PX * 1000), Sig4(B.PY * 1000), Sig4(B.PZ * 1000)]);
        D.Row([B.Name, SuiteTr(BoundaryKindName(B.Kind)), Where, Value]);
      end;
      D.EndTable;
    end;
    if P.ContactCount > 0 then
    begin
      D.SubHeading(SuiteTr('Contatos'));
      D.BeginTable([SuiteTr('Nome'), SuiteTr('Peças')]);
      for I := 0 to P.ContactCount - 1 do D.Row([P.Contact(I).Name, P.Contact(I).PartA + ' + ' + P.Contact(I).PartB]);
      D.EndTable;
    end;
    if IsFEMKind(FKind) then
    begin
      D.SubHeading(SuiteTr('Malha e cálculo'));
      D.BeginTable([]);
      D.Row([SuiteTr('Tamanho dos elementos'), Sig4(P.Settings.MeshSize * 1000) + ' mm']);
      D.Row([SuiteTr('Malha'), Format('%d / %d TET%d', [Run.Mesh.NodeCount, Run.Mesh.ElemCount, Run.Mesh.NodesPerElement])]);
      for I := 0 to High(Run.Shapes) do
        if Run.Shapes[I].Ok and (I < P.PartCount) then
          D.Row([SuiteTr('Forma do desenho do MultiCAD'), Format(SuiteTr('%s: volume da malha igual a %s%% do volume do desenho'),
            [P.Part(I).ID, Sig4(100 * Run.Shapes[I].MeshVolume / Run.Shapes[I].ShapeVolume)])]);
      D.Row([SuiteTr('Solucionador'), IfThen(P.Settings.Solver = 1, 'CalculiX', SuiteTr('FEM próprio'))]);
      D.EndTable;
    end;
  end;
  { maquina: uma linha por dado, uma coluna por eixo }
  if FKind = tkCNC then
  begin
    D.BeginTable([SuiteTr('Eixo'), 'X', 'Y', 'Z']);
    for J := 0 to 7 do
      for I := 0 to High(FInputs) do
        if FInputs[I].Control = EdAxis[0, J] then
          D.Row([InputLabel(I), Sig4(EdAxis[0, J].Value), Sig4(EdAxis[1, J].Value), Sig4(EdAxis[2, J].Value)]);
    D.EndTable;
  end;
  if FKind = tkLife then
  begin
    D.BeginTable([SuiteTr('Carga'), SuiteTr('Tensão máxima') + ' (MPa)', SuiteTr('Tensão mínima') + ' (MPa)', SuiteTr('Ciclos por dia')]);
    for J := 0 to High(EdLoad) do
      if (EdLoad[J, 0].Value <> 0) or (EdLoad[J, 1].Value <> 0) then
        D.Row([IntToStr(J + 1), Sig4(EdLoad[J, 0].Value), Sig4(EdLoad[J, 1].Value), Sig4(EdLoad[J, 2].Value)]);
    D.EndTable;
  end;
  { campos das etapas deste teste, com o rotulo da tela }
  Big := TStringList.Create;
  try
    J := 0;
    for I := 0 to High(FInputs) do
    begin
      if not HasStep(FSteps, FInputs[I].Step) or (IsFEMKind(FKind)) then Continue;
      C := FInputs[I].Control;
      { campo que nao vale para a escolha feita (correia, com fuso) fica fora }
      if not C.Visible then Continue;
      if (FKind = tkCNC) and (Pos('_', FInputs[I].Key) = 2) then Continue;
      if (FKind = tkLife) and (Pos('load', FInputs[I].Key) = 1) and (Pos('_', FInputs[I].Key) = 6) then Continue;
      if C is TFloatSpinEdit then V := Sig4(TFloatSpinEdit(C).Value)
      else if C is TSpinEdit then V := IntToStr(TSpinEdit(C).Value)
      else if C is TComboBox then V := MaterialTitle(TComboBox(C).Text)
      else if C is TCheckBox then V := SuiteTr(IfThen(TCheckBox(C).Checked, 'sim', 'não'))
      else if C is TEdit then
      begin
        V := Trim(TEdit(C).Text); Where := StringReplace(V, '.', DefaultFormatSettings.DecimalSeparator, []);
        if TryStrToFloat(Where, F) then V := Where;
      end
      else if C is TMemo then begin Big.AddObject(TMemo(C).Lines.Text, TObject(PtrInt(I))); Continue; end
      else Continue;
      if J = 0 then
      begin
        if IsPartsKind(FKind) then D.SubHeading(SuiteTr('Outros dados'));
        D.BeginTable([]);
      end;
      Inc(J);
      D.Row([InputLabel(I), V]);
    end;
    if J > 0 then D.EndTable;
    for I := 0 to Big.Count - 1 do
      if Trim(Big[I]) <> '' then
      begin
        J := PtrInt(Big.Objects[I]);
        if FInputs[J].Key = 'gcode' then D.SubHeading('G-code')
        else if FInputs[J].Key = 'netlist' then D.SubHeading('Netlist')
        else D.SubHeading(InputLabel(J));
        { programa longo: o comeco basta para reconhecer }
        if Length(Big[I]) > 6000 then D.Pre(Copy(Big[I], 1, 6000) + LineEnding + '...') else D.Pre(Big[I]);
      end;
  finally
    Big.Free;
  end;
end;

procedure TMultiPhysicsForm.DocResult(D: TStudyDoc);
var
  I, B: Integer;
  Txt: string;
  Lo, Hi: Double;

  procedure Peak(const Name, AUnit: string; const X, V: TDoubleArray; K: Double);
  var
    J: Integer;
  begin
    if Length(V) = 0 then Exit;
    B := 0;
    for J := 1 to High(V) do if Abs(V[J]) > Abs(V[B]) then B := J;
    D.Row([Name, Sig4(V[B] * K) + ' ' + AUnit, Sig4(X[B] * 1000) + ' mm']);
  end;

begin
  D.Heading(SuiteTr('Resultado'));
  if HasResult then
  begin
    D.BeginTable([SuiteTr('Grandeza'), SuiteTr('Valor')]);
    if Run.Kind in [akStatic, akThermoMechanical] then
    begin
      D.Row([SuiteTr('Deslocamento máximo'), FormatLength(Run.StaticRes.MaxDisp)]);
      D.Row([SuiteTr('Tensão máxima (von Mises)'), FormatStress(Run.StaticRes.MaxVonMises)]);
      if Run.StaticRes.MinSafety < 1e30 then D.Row([SuiteTr('Menor fator de segurança'), Sig4(Run.StaticRes.MinSafety)]);
      D.Row([SuiteTr('Carga total aplicada'), FormatForce(VLength(Run.StaticRes.Applied))]);
    end;
    if Run.Kind in [akThermal, akThermoMechanical] then
      for I := 0 to P.PartCount - 1 do
        if PartTemp(Run, I, Lo, Hi) then D.Row([SuiteTr('Temperatura') + ', ' + P.Part(I).ID, Sig4(Lo) + ' ' + SuiteTr('a') + ' ' + Sig4(Hi) + ' °C']);
    if Run.Kind = akThermal then D.Row([SuiteTr('Calor pelas faces com temperatura fixa'), Sig4(Run.ThermalRes.HeatIn) + ' W']);
    if Run.Kind = akModal then
      for I := 0 to High(Run.ModalRes.Freq) do
      begin
        Txt := Sig4(Run.ModalRes.Freq[I]) + ' Hz';
        if I <= High(Run.ModalRes.EffMass) then
          Txt := Txt + Format(' (%s: X %.0f%%, Y %.0f%%, Z %.0f%%)', [SuiteTr('massa que participa'), 100 * Run.ModalRes.EffMass[I][0],
            100 * Run.ModalRes.EffMass[I][1], 100 * Run.ModalRes.EffMass[I][2]]);
        D.Row([SuiteTr('Modo') + ' ' + IntToStr(I + 1), Txt]);
      end;
    if Run.Convergence >= 0 then D.Row([SuiteTr('Variação entre malhas'), Sig2(100 * Run.Convergence) + '%']);
    D.EndTable;
    if HasStudy and Run.Study.Beam then
    begin
      D.BeginTable([SuiteTr('Maior valor ao longo da peça'), SuiteTr('Valor'), SuiteTr('Posição na peça')]);
      Peak(SuiteTr('Esforço cortante'), 'N', Run.Study.X, Run.Study.V, 1);
      Peak(SuiteTr('Momento fletor'), 'N·m', Run.Study.X, Run.Study.M, 1);
      Peak(SuiteTr('Flecha'), 'mm', Run.Study.DX, Run.Study.Defl, 1000);
      Peak(SuiteTr('Tensão'), 'MPa', Run.Study.SX, Run.Study.Stress, 1e-6);
      D.EndTable;
    end;
    if Run.Kind in [akStatic, akThermoMechanical] then
    begin
      Txt := Trim(BendingText);
      if Txt <> '' then D.Text(Txt);
    end;
    Exit;
  end;
  if HasCFD then Txt := LbSummary.Caption
  else if FKind = tkBoard then Txt := Station.ReportText
  else Txt := FResultText;
  D.Pre(Txt);
end;

procedure TMultiPhysicsForm.DocConclusions(D: TStudyDoc);
var
  M: TMotorNumbers;
  S: TSimulationSnapshot;
  Lo, Hi, Last: Double;
  I: Integer;
begin
  D.Heading(SuiteTr('Conclusões'));
  if HasResult then
  begin
    ConcludeFEM(D, Run, P);
    for I := 0 to Run.Notes.Count - 1 do
      if Pos('block|', Run.Notes[I]) = 1 then
      begin
        D.Finding(fmWarn, SuiteTr('Há peça calculada como bloco maciço, diferente do desenho: a peça real flete mais e quebra com menos força.'));
        Break;
      end;
  end
  else if HasCFD then ConcludeCFD(D, CFD)
  else
    case FKind of
      tkDrag: ConcludeDrag(D, DragLast.DragForce, DragLast.Speed, DragLast.BuoyancyForce, EdMass.Value * 9.80665,
        IfThen(SoundSpeed > 0, MachNumber(EdFlow.Value, SoundSpeed), 0));
      tkFloat: ConcludeFloat(D, FloatLast, FloatCurve);
      tkLife: ConcludeLife(D, LifeLast, EdHorizon.Value);
      tkMotor:
        begin
          S := Runtime.Snapshot;
          M.Seconds := S.Clock.Time; M.SetPoint := EdM[12].Value; M.Speed := S.Mechanical.Velocity; M.LimitCurrent := EdM[1].Value;
          M.PWM := S.Control.PWM; M.Temp := S.Thermal.Temperature;
          Chart.SeriesInfo(1, Lo, Hi, Last); M.PeakCurrent := Max(Abs(Lo), Abs(Hi));
          M.TempStart := Chart.Value(3, 0);
          { ainda esquenta se subiu no ultimo decimo do ensaio }
          M.Heating := M.Temp - Chart.Value(3, Round(0.9 * (Chart.SampleCount - 1))) > 0.02 * Max(0.5, M.Temp - M.TempStart);
          ConcludeMotor(D, M);
        end;
      tkCNC: begin ConcludeCNC(D, FCNC); if Machine.TripReason <> '' then D.Finding(fmBad, SuiteTr('A máquina simulada desarmou:') + ' ' + Machine.TripReason); end;
      tkBoard: ConcludeBoard(D, Station.Findings, Station.Sim.MCU.Seconds);
      tkNetlist:
        begin
          D.Finding(fmOk, SuiteTr('O circuito foi resolvido.'));
          for I := 0 to Chart.SeriesCount - 1 do
          begin
            if Chart.SampleCount < 2 then Break;
            Chart.SeriesInfo(I, Lo, Hi, Last);
            D.Finding(fmInfo, Format(SuiteTr('%s vai de %s a %s e termina em %s.'), [Chart.SeriesLabel(I), Sig4(Lo), Sig4(Hi), Sig4(Last)]));
          end;
        end;
      tkVirtualAxis: ConcludeAxis(D, AxisResult, AxisLastCommand, AxisLastMargin, AxisChosenSpeedMS);
    end;
end;

function TMultiPhysicsForm.HasDocument: Boolean;
begin
  Result := HasResult or HasCFD or (FResultText <> '') or ((FKind = tkBoard) and Station.HasBoard);
end;

function TMultiPhysicsForm.BuildDocument: TStudyDoc;
var
  I: Integer;
  Txt: string;
begin
  Result := TStudyDoc.Create;
  Screen.Cursor := crHourGlass;
  try
    try
      Result.Title := P.Name;
      Result.Lang := SUITE_LANG_CODES[SuiteCurrentLang];
      Result.RightToLeft := SuiteCurrentLang = slArSA;
      Result.BeginTable([]);
      Result.Row([SuiteTr('Tipo de teste'), SuiteTr(TEST_INFO[FKind].Title)]);
      if P.TestDate = 0 then Txt := SuiteTr('sem data') else Txt := FormatDateTime('dd"/"mm"/"yyyy', P.TestDate);
      Result.Row([SuiteTr('Data'), Txt]);
      if Trim(P.TestDescription) <> '' then Result.Row([SuiteTr('Descrição'), P.TestDescription]);
      Txt := '';
      for I := 0 to P.TestFiles.Count - 1 do Txt := Txt + IfThen(Txt <> '', #10, '') + ExtractFileName(StringReplace(P.TestFiles[I], '\', '/', [rfReplaceAll]));
      if Txt <> '' then Result.Row([SuiteTr('Arquivos'), Txt]);
      if HasResult then
        Result.Row([SuiteTr('Confiança'), SuiteTr(FidelityName(Run.Fidelity)) + IfThen(Run.FidelityReason <> '', ': ' + SuiteTr(Run.FidelityReason), '')])
      else
        Result.Row([SuiteTr('Confiança'), SuiteTr('ESTIMATIVA')]);
      Result.EndTable;
      DocConclusions(Result);
      DocInputs(Result);
      DocPictures(Result);
      DocCharts(Result);
      DocResult(Result);
      Result.Heading(SuiteTr('Limites do cálculo'));
      StudyLimits(Result, FKind);
      Result.PlaceAI;
      if HasResult then
      begin
        Result.Heading(SuiteTr('Registro do solver'));
        Result.Pre(Run.Log.Text);
      end;
      Result.Note(Format(SuiteTr('Gerado pelo MultiPhysics em %s.'), [DateTimeToStr(Now)]) + ' ' +
        SuiteTr('ENGENHARIA = FEM com malha verificada e convergência < 5%; ESTIMATIVA = sem essa verificação. Nenhum resultado é VALIDADO sem comparação com ensaio ou referência.'));
    except
      Result.Free;
      raise;
    end;
  finally
    Screen.Cursor := crDefault;
  end;
end;

{ sem perguntar nada: .pdf ou .html }
procedure TMultiPhysicsForm.SaveReport(const FN: string);
var
  D: TStudyDoc;
  E: string;
begin
  D := BuildDocument;
  try
    if WriteStudyDoc(D, FN, E) = '' then raise Exception.Create(E);
    SetStatus(SuiteTr('Documento salvo em') + ' ' + FN);
  finally
    D.Free;
  end;
end;

procedure TMultiPhysicsForm.ReportClick(Sender: TObject);
var
  D: TStudyDoc;
  W: TStudyDocDialog;
  FN: string;
  I: Integer;
begin
  if FBusy then Exit;
  if not HasDocument then
  begin
    SetStatus(SuiteTr('Vá até o resultado do teste antes de criar o documento.'));
    Exit;
  end;
  if (FKind = tkMotor) and (Runtime.Snapshot.Clock.State = simRunning) then RuntimePauseClick(nil);
  if (FKind = tkBoard) and Station.Running then Station.Pause;
  FN := P.Name;
  for I := 1 to Length(FN) do if FN[I] in ['\', '/', ':', '*', '?', '"', '<', '>', '|'] then FN[I] := '-';
  if P.FileName <> '' then FN := ExtractFilePath(ExpandFileName(P.FileName)) + FN;
  D := nil; W := nil;
  try
    try
      D := BuildDocument;
      W := TStudyDocDialog.CreateFor(Self, D, FN + '.pdf', DocAsk);
      W.TargetFile := DocTarget; W.OpenAfter := DocTarget = '';
      if Assigned(OnDocDialog) then OnDocDialog(W);
      if W.ShowModal = mrOk then SetStatus(SuiteTr('Documento salvo em') + ' ' + W.Saved);
    except
      on E: Exception do MessageDlg(SuiteTr('Documento'), E.Message, mtError, [mbOK], 0);
    end;
  finally
    W.Free; D.Free;
  end;
end;

procedure TMultiPhysicsForm.ExportVTKClick(Sender: TObject);
var
  D: TSaveDialog;
  Empty: array of Double;
begin
  if Run.Mesh.ElemCount = 0 then begin SetStatus('Gere a malha ou resolva antes.'); Exit; end;
  D := TSaveDialog.Create(Self);
  try
    D.Filter := 'VTK legado (*.vtk)|*.vtk';
    D.DefaultExt := 'vtk';
    D.FileName := P.Name + IfThen(HasCFD, '_escoamento', '') + '.vtk';
    if not D.Execute then Exit;
    if HasCFD then
    begin
      CFD.SaveVTK(D.FileName);
      SetStatus('VTK do escoamento (grade com velocidade e pressão) salvo em ' + D.FileName + '.');
      Exit;
    end;
    Empty := nil;
    if HasResult then
      Run.Mesh.SaveVTK(D.FileName, Run.StaticRes.U, Run.StaticRes.VonMises, Run.ThermalRes.T)
    else
      Run.Mesh.SaveVTK(D.FileName, Empty, Empty, Empty);
    SetStatus('VTK salvo em ' + D.FileName + ' (abra no ParaView).');
  finally
    D.Free;
  end;
end;

procedure TMultiPhysicsForm.ViewFitClick(Sender: TObject);
begin
  View.FitView;
end;

procedure TMultiPhysicsForm.ViewDirClick(Sender: TObject);
begin
  with VIEW_DIRS[EnsureRange(TComponent(Sender).Tag, 0, High(VIEW_DIRS))] do View.SetView(Yaw, Pitch);
end;

procedure TMultiPhysicsForm.ViewTurnClick(Sender: TObject);
begin
  case TComponent(Sender).Tag of
    0: View.Orbit(-15, 0);
    1: View.Orbit(15, 0);
    2: View.Orbit(0, -15);
    else View.Orbit(0, 15);
  end;
end;

{ ---------------- apoio e forca pelo clique ---------------- }

procedure TMultiPhysicsForm.UpdateViewHelp;
begin
  if (FStep = tsLoads) and (FPlace > 0) then
    View.HelpText := SuiteTr('Clique na peça para marcar. Arraste para girar.')
  else
    View.HelpText := SuiteTr('Arraste para girar a peça. Botão direito move, roda aproxima.');
  View.Invalidate;
end;

{ 0 = nada; 1 = apoio fixo; 2 = rolete; 3 = forca }
procedure TMultiPhysicsForm.SetPlaceMode(AMode: Integer);
var
  I: Integer;
begin
  FPlace := AMode;
  for I := 1 to 3 do
    if I = FPlace then PlaceBtn[I].SetLook(sbsSolid, clSuitePrimary, PLACE_ICON[I])
    else PlaceBtn[I].SetLook(sbsSoft, clSuitePrimary, PLACE_ICON[I]);
  if FPlace > 0 then View.Cursor := crCross else View.Cursor := crDefault;
  UpdateViewHelp;
end;

procedure TMultiPhysicsForm.PlaceClick(Sender: TObject);
begin
  if P.PartCount = 0 then begin SetStatus(SuiteTr('Adicione ou importe uma peça antes.')); Exit; end;
  if FPlace = TComponent(Sender).Tag then
  begin
    SetPlaceMode(0);
    SetStatus(SuiteTr('Marcação desligada.'));
    Exit;
  end;
  SetPlaceMode(TComponent(Sender).Tag);
  SetStatus(SuiteTr('Clique na peça no lugar desejado. Gire para ver as outras faces. Clique no botão de novo para parar.'));
end;

procedure TMultiPhysicsForm.PlaceAt(FaceTag: Integer; const TagName: string);
const
  KINDS: array[1..3] of TPlacedKind = (plFixed, plRoller, plForce);
var
  B: TBoundaryCondition;
  I, N, Part: Integer;
  Base: string;

  function Used(const S: string): Boolean;
  var
    J: Integer;
  begin
    Result := False;
    for J := 0 to P.BCCount - 1 do if SameText(P.BC(J).Name, S) then Exit(True);
  end;

begin
  Part := P.FindPart(Copy(TagName, 1, Pos('/', TagName) - 1));
  if Part < 0 then Exit;
  if (FPlace = 3) and (EdPlaceForce.Value <= 0) then
  begin
    SetStatus(SuiteTr('Informe uma força maior que zero.'));
    Exit;
  end;
  if FPlace = 3 then Base := SuiteTr('Força') else Base := SuiteTr('Apoio');
  N := 1;
  while Used(Base + ' ' + IntToStr(N)) do Inc(N);
  B := PlacedCondition(Run.Mesh, Part, FaceTag, View.PickedPoint, KINDS[FPlace], CkPlaceLine.Checked,
    EdPlaceForce.Value, Base + ' ' + IntToStr(N));
  if (FPlace = 3) and CkPlaceRamp.Visible and CkPlaceRamp.Checked then
  begin
    B.Ramp := True;
    B.Value2 := 20;
  end;
  P.AddBC(B);
  RefreshBCList;
  LbBCs.ItemIndex := P.BCCount - 1;
  BCListClick(nil);
  RefreshTree;
  ShowMarks;
  UpdateNav;
  I := LastDelimiter('/', TagName);
  SetStatus(Format(SuiteTr('%s em X %s, Y %s, Z %s mm, face %s.'), [B.Name, FormatFloat('0.##', MToMm(B.PX)),
    FormatFloat('0.##', MToMm(B.PY)), FormatFloat('0.##', MToMm(B.PZ)), Copy(TagName, I + 1, MaxInt)]));
end;

{ ---------------- escoamento externo (CFD) ---------------- }

function TMultiPhysicsForm.StudyName: string;
begin
  if HasCFD then Result := 'Escoamento externo (CFD)'
  else Result := AnalysisKindName(Run.Kind);
end;

function TMultiPhysicsForm.SelectField(const Prefix: string): Boolean;
var
  I: Integer;
begin
  for I := 0 to CbField.Items.Count - 1 do
    if Pos(Prefix, CbField.Items[I]) = 1 then
    begin
      CbField.ItemIndex := I;
      Exit(True);
    end;
  Result := False;
end;

procedure TMultiPhysicsForm.CFDClick(Sender: TObject);
begin
  if SolveThread <> nil then SolveClick(nil) else StartCFD(False);
end;

{ monta a grade em torno da malha da montagem e roda o Lattice Boltzmann;
  Sync = sem thread (captura de tela por linha de comando) }
procedure TMultiPhysicsForm.StartCFD(Sync: Boolean);
var
  Q: TMeshQuality;
  S: TCFDSettings;
  Ok: Boolean;
  Env: TEnvironmentModel;
begin
  if (SolveThread <> nil) or (ManagerProcess <> nil) then Exit;
  ApplySettingsFromUI;
  Env := Scenario.Environment;
  if (Env.Density <= 0) or (Env.DynamicViscosity <= 0) then
  begin
    SetStatus('Escoamento: escolha Ar ou Água na etapa Fluido (vácuo não tem escoamento).');
    ShowStep(tsFluid);
    Exit;
  end;
  if Abs(EdFlow.Value) <= 0 then
  begin
    SetStatus('Escoamento: informe a velocidade do fluido.');
    ShowStep(tsFluid);
    Exit;
  end;
  if (Run.Mesh.FaceCount > 0) and (P.PartCount > 0) and (Length(P.Part(0).Primitives) = 0) then
    Ok := True
  else
  begin
    Screen.Cursor := crHourGlass;
    try
      Ok := Run.MeshOnly(Q);
    finally
      Screen.Cursor := crDefault;
    end;
  end;
  if not Ok then
  begin
    SetStatus('Escoamento: nenhuma peça com geometria.');
    Exit;
  end;
  HasResult := False;
  HasCFD := False;
  View.SetMesh(Run.Mesh);
  ApplyMCADColors;
  FreeAndNil(CFD);
  CFD := TCFDSolver.Create;
  S := DefaultCFDSettings;
  case CbFlowDir.ItemIndex of
    1: S.FlowDir := V3(-1, 0, 0);
    2: S.FlowDir := V3(0, 1, 0);
    3: S.FlowDir := V3(0, -1, 0);
    4: S.FlowDir := V3(0, 0, 1);
    5: S.FlowDir := V3(0, 0, -1);
    else S.FlowDir := V3(1, 0, 0);
  end;
  if EdFlow.Value < 0 then S.FlowDir := VScale(S.FlowDir, -1);
  S.Speed := Abs(EdFlow.Value);
  S.Density := Env.Density;
  S.Viscosity := Env.DynamicViscosity;
  S.Resolution := EdCFDRes.Value;
  S.Side := EdTunnelSide.Value;
  if not CFD.Setup(Run.Mesh, S) then
  begin
    SetStatus('Escoamento: ' + CFD.Message);
    Log.Lines.Add('Escoamento recusado: ' + CFD.Message);
    Exit;
  end;
  P.Environment.FluidDensity := S.Density;
  P.Environment.FluidViscosity := S.Viscosity;
  P.Environment.FlowX := S.FlowDir.X * S.Speed;
  P.Environment.FlowY := S.FlowDir.Y * S.Speed;
  P.Environment.FlowZ := S.FlowDir.Z * S.Speed;
  { registra agora a mudanca do projeto: o RefreshTree do fim nao pode
    tomar o resultado novo por obsoleto }
  RecordHistory;
  Log.Lines.Add(Format('--- Escoamento externo: %s a %.3g m/s, grade %d x %d x %d (%d células), até %d passos ---',
    [Env.Name, S.Speed, CFD.NX, CFD.NY, CFD.NZ, CFD.N, CFD.MaxSteps]));
  SolveIsCFD := True;
  SolveStart := Now;
  if Sync then
  begin
    Screen.Cursor := crHourGlass;
    try
      Ok := CFD.Run;
    finally
      Screen.Cursor := crDefault;
    end;
    FinishCFD(Ok);
    Exit;
  end;
  SetBusy(True);
  View.Message := 'Simulando escoamento...';
  SetStatus('Simulando escoamento...');
  SolveThread := TSolveThread.CreateCFD(CFD);
  SolveTimer.Enabled := True;
end;

procedure TMultiPhysicsForm.FinishCFD(Ok: Boolean);
var
  L: TStringList;
  I: Integer;
begin
  HasResult := False;
  HasCFD := Ok;
  if not Ok then
  begin
    Log.Lines.Add('Escoamento não resolvido: ' + CFD.Message);
    SetStatus('Escoamento não resolvido: ' + CFD.Message);
    SetBadge('Não resolvido', clSuiteDanger);
    View.Message := '';
    View.Invalidate;
    RefreshTree;
    Exit;
  end;
  CFDLines := CFD.Streamlines(11, 7, 1.6);
  CFDSurface := CFD.SurfacePressure(Run.Mesh);
  L := TStringList.Create;
  try
    L.Text := CFD.Summary;
    for I := 0 to L.Count - 1 do Log.Lines.Add(L[I]);
  finally
    L.Free;
  end;
  SetBadge('Escoamento: ESTIMATIVA', clSuiteWarning);
  SetStatus(Format('Escoamento resolvido em %d s: força %.3g N, Cd %.2f (ESTIMATIVA).',
    [SecondsBetween(Now, SolveStart), VDot(CFD.Drag, CFD.S.FlowDir), CFD.FreeDragCoefficient]));
  CbField.Items.CommaText := '"Trajetórias (velocidade)","Trajetórias (pressão)","Corte: velocidade","Corte: pressão",' +
    '"Pressão na superfície"';
  CbField.ItemIndex := 0;
  CFDFitKind := -1;
  { camera do lado de onde vem o escoamento (face frontal visivel) }
  if Abs(CFD.S.FlowDir.Z) < 0.9 then
    View.SetView(RadToDeg(ArcTan2(CFD.S.FlowDir.X, CFD.S.FlowDir.Y)) - 55, 25);
  RefreshTree;
  ShowStep(tsResults);
end;

procedure TMultiPhysicsForm.ShowCFDField;
var
  I, J, K, Fld: Integer;
  Pts: array of TVector3;
  Vals: array of Double;
  Lo, Hi, V: Double;
  Sl: TCFDSlice;
  Txt, PlotUnit, PlotTitle: string;
begin
  View.ClearScalar;
  View.ClearDisplacement;
  View.ClearMarks;
  View.ClearOverlay;
  if (CFD = nil) or not HasCFD then Exit;
  CkDeformed.Enabled := False; CkAnimate.Enabled := False; CkUndeformed.Enabled := False;
  CkLoads.Enabled := False; EdScale.Enabled := False;
  CbCutAxis.Enabled := CbField.ItemIndex in [2, 3]; EdCutPos.Enabled := CbCutAxis.Enabled;
  View.SetDomainBox(CFD.BoxLo, CFD.BoxHi);
  Fld := Max(0, CbField.ItemIndex);
  Lo := MaxDouble; Hi := -MaxDouble;
  Txt := '';
  if Fld in [1, 3, 4] then begin PlotTitle := 'Pressão'; PlotUnit := 'Pa'; end
  else begin PlotTitle := 'Velocidade'; PlotUnit := 'm/s'; end;
  case Fld of
    0, 1:
      for I := 0 to High(CFDLines) do
      begin
        { um ponto a cada dois: meia celula por passo e mais do que a tela mostra }
        K := (Length(CFDLines[I].Pts) + 1) div 2;
        SetLength(Pts, K); SetLength(Vals, K);
        for J := 0 to K - 1 do
        begin
          Pts[J] := CFDLines[I].Pts[Min(2 * J, High(CFDLines[I].Pts))];
          if Fld = 0 then V := CFDLines[I].Speed[Min(2 * J, High(CFDLines[I].Pts))]
          else V := CFDLines[I].Press[Min(2 * J, High(CFDLines[I].Pts))];
          Vals[J] := V;
          Lo := Min(Lo, V); Hi := Max(Hi, V);
        end;
        View.AddPolyline(Pts, Vals);
      end;
    2, 3:
      begin
        Sl := CFD.Slice(Max(0, CbCutAxis.ItemIndex), EdCutPos.Value / 100);
        for I := 0 to High(Sl.Speed) do
        begin
          if Fld = 2 then V := Sl.Speed[I] else V := Sl.Press[I];
          View.AddQuad(Sl.Corner[4 * I], Sl.Corner[4 * I + 1], Sl.Corner[4 * I + 2], Sl.Corner[4 * I + 3], V);
          Lo := Min(Lo, V); Hi := Max(Hi, V);
        end;
        Txt := Format(#10'Plano: %s = %.4g m', [Chr(Ord('X') + Sl.Axis), Sl.Coord]);
      end;
    else
      View.SetScalar(CFDSurface, PlotTitle, PlotUnit);
  end;
  if Fld <> 4 then
  begin
    if Lo > Hi then begin Lo := 0; Hi := 1; end;
    if Fld = 0 then Lo := 0;
    View.SetLegend(Lo, Hi, PlotTitle, PlotUnit);
  end;
  { trajetorias e cortes: enquadra o dominio; pressao na superficie: o corpo }
  if (Fld = 4) and (CFDFitKind <> 1) then
  begin
    View.FitView;
    CFDFitKind := 1;
  end
  else if (Fld <> 4) and (CFDFitKind <> 0) then
  begin
    View.FitBox(CFD.BoxLo, CFD.BoxHi);
    CFDFitKind := 0;
  end;
  View.Message := 'Modelo: ' + P.Name + #10'Estudo: Escoamento externo (CFD) - ESTIMATIVA' +
    #10'Tipo de gráfico: ' + CbField.Text + Txt +
    Format(#10'Fluido: %s a %.3g m/s, direção %s', [Scenario.Environment.Name, CFD.S.Speed, CbFlowDir.Text]);
  LbSummary.Caption := 'Escoamento externo (Lattice Boltzmann D3Q19)'#13#10'Fidelidade: ESTIMATIVA'#13#10#13#10 + CFD.Summary;
end;


{ ---------------- motor ---------------- }

procedure TMultiPhysicsForm.MotorSetup;
var
  S: TPowerSupply;
  M: TDCMotor;
  L: TAxisLoad;
  C: TPIDController;
begin
  S := Runtime.PSU; M := Runtime.Motor; L := Runtime.Load; C := Runtime.Controller;
  S.NominalVoltage := EdM[0].Value; S.MaxCurrent := EdM[1].Value; S.InternalResistance := EdM[2].Value;
  M.Resistance := EdM[3].Value; M.Inductance := EdM[4].Value / 1000; M.Kt := EdM[5].Value; M.Ke := M.Kt;
  M.Inertia := EdM[6].Value; M.ViscousFriction := EdM[7].Value;
  M.ThermalResistance := EdM[8].Value; M.ThermalCapacity := EdM[9].Value;
  L.Inertia := EdM[10].Value; L.ExternalTorque := EdM[11].Value;
  C.Kp := EdM[13].Value; C.Ki := EdM[14].Value;
  Runtime.PSU := S; Runtime.Motor := M; Runtime.Load := L; Runtime.Controller := C;
  Runtime.SetPoint := EdM[12].Value;
  Runtime.SensorGain := 1;
  Runtime.ControlEnabled := True;
end;

procedure TMultiPhysicsForm.RuntimeStartClick(Sender: TObject);
begin
  Runtime.Start;
  RuntimeTimer.Enabled := True;
  SetStatus('Simulação ligada.');
end;

procedure TMultiPhysicsForm.RuntimePauseClick(Sender: TObject);
begin
  Runtime.Pause;
  RuntimeTimer.Enabled := False;
end;

{ Zerar: volta ao instante 0, com os dados da etapa Fonte e motor }
procedure TMultiPhysicsForm.RuntimeStopClick(Sender: TObject);
var
  C: TPIDController;
begin
  RuntimeTimer.Enabled := False;
  Runtime.Reset;
  Runtime.Dt := 0.002;
  C := Runtime.Controller; C.Integral := 0; C.PreviousError := 0; Runtime.Controller := C;
  MotorSetup;
  MotorTime := 1e-9;
  MotorAngle := 0;
  View.ClearPartRotations;
  View.Invalidate;
  Chart.Clear;
  Chart.Title := 'Motor e controle (ESTIMATIVA)';
  Chart.AddSeries('Velocidade', 'rad/s', clDefault);
  Chart.AddSeries('Corrente', 'A', clDefault);
  Chart.AddSeries('Tensão da fonte', 'V', clDefault);
  Chart.AddSeries('Temperatura', 'C', clDefault);
  Chart.AddSeries('PWM', '%', clDefault);
  LbRuntime.Caption := 'Clique em Ligar.';
  FResultText := '';
end;

procedure TMultiPhysicsForm.RuntimeTick(Sender: TObject);
var
  S: TSimulationSnapshot;
  I: Integer;
begin
  if Runtime.Snapshot.Clock.State <> simRunning then Exit;
  for I := 1 to 15 do Runtime.Step;
  S := Runtime.Snapshot;
  MotorTime := S.Clock.Time;
  MotorAngle := MotorAngle + S.Mechanical.Velocity * Runtime.Dt * 15;
  if FMCADInfo.Ok and View.Visible then
  begin
    for I := 0 to High(FMCADInfo.Parts) do
      if FMCADInfo.Parts[I].Rotating then
        View.SetPartRotation(I, FMCADInfo.Parts[I].Origin, FMCADInfo.Parts[I].Axis, MotorAngle);
    View.Invalidate;
  end;
  Chart.AddSample(S.Clock.Time, [S.Mechanical.Velocity, S.Electrical.TotalCurrent, S.Electrical.BusVoltage,
    S.Thermal.Temperature, S.Control.PWM * 100]);
  LbRuntime.Caption := Format('Tempo %.2f s'#13#10'Velocidade %.1f de %.1f rad/s'#13#10'Fonte %.2f V, %.2f A'#13#10 +
    'Torque %.3f N m'#13#10'Calor %.2f W, motor a %.1f C'#13#10'PWM %.0f%%',
    [S.Clock.Time, S.Mechanical.Velocity, S.Control.SetPoint, S.Electrical.BusVoltage, S.Electrical.TotalCurrent,
     S.Mechanical.Torque, S.Thermal.HeatPower, S.Thermal.Temperature, S.Control.PWM * 100]);
  FResultText := LbRuntime.Caption;
  if Sender <> nil then SetTestResult(LbRuntime.Caption);
  if Chart.SampleCount > 4000 then RuntimePauseClick(nil);
end;

procedure TMultiPhysicsForm.MotorFaultClick(Sender: TObject);
var
  S: TPowerSupply;
  L: TAxisLoad;
begin
  case CbMotorFault.ItemIndex of
    0: begin S := Runtime.PSU; S.NominalVoltage := EdM[0].Value / 2; Runtime.PSU := S; end;
    1: begin L := Runtime.Load; L.Inertia := EdM[10].Value * 10; L.ExternalTorque := Max(0.05, Abs(EdM[11].Value) * 10); Runtime.Load := L; end;
    2: Runtime.SensorGain := 0;
    3: begin Runtime.ControlEnabled := False; Runtime.ManualPWM := 1; end;
  end;
  Log.Lines.Add(Format('Falha em t = %.2f s: %s', [Runtime.Snapshot.Clock.Time, CbMotorFault.Text]));
  SetStatus('Falha: ' + CbMotorFault.Text);
end;

procedure TMultiPhysicsForm.MotorPreset(Sender: TObject);
begin
  MotorSetup;
  SetStatus('Falhas desfeitas.');
end;

{ leva o calor do motor para um teste termico novo }
procedure TMultiPhysicsForm.RuntimeToFEMClick(Sender: TObject);
var
  W: Double;
begin
  W := Runtime.Snapshot.Thermal.HeatPower;
  if W <= 0 then begin SetStatus('Ligue o motor antes: ainda não há perdas.'); Exit; end;
  RuntimePauseClick(nil);
  PendingHeat := W;
  Wizard.Files.Clear;
  ShowWizard(True);
  Wizard.ShowKinds;
  Wizard.ShowData(tkThermal);
  Wizard.Description := Format('Calor do motor: %.3f W (%s)', [W, P.Name]);
end;

procedure TMultiPhysicsForm.ChartCSVClick(Sender: TObject);
var
  D: TSaveDialog;
begin
  if Chart.SampleCount = 0 then begin SetStatus('Sem dados no gráfico.'); Exit; end;
  D := TSaveDialog.Create(Self);
  try
    D.Filter := 'CSV (*.csv)|*.csv';
    D.DefaultExt := 'csv';
    D.FileName := P.Name + '.csv';
    if D.Execute then
    begin
      Chart.SaveCSV(D.FileName);
      SetStatus('CSV salvo em ' + D.FileName);
    end;
  finally
    D.Free;
  end;
end;

{ ---------------- fadiga e corrosao ---------------- }

procedure TMultiPhysicsForm.LifeMaterialChange(Sender: TObject);
var
  M: TMaterial;
  Steel: Boolean;
  Ult: Double;
begin
  if FUpdating or (CbLifeMat.ItemIndex < 0) then Exit;
  M := MaterialByIndex(CbLifeMat.ItemIndex);
  Steel := (Pos('Aco', M.Name) = 1) or (Pos('Ferro', M.Name) = 1) or (Pos('Titanio', M.Name) = 1);
  EdLifeYield.Value := M.YieldStrength / 1e6;
  Ult := M.UltimateStrength;
  if Ult > 0 then EdSu.Value := Ult / 1e6
  else EdSu.Value := 1.6 * M.YieldStrength / 1e6;   { sem dado na biblioteca: estimativa, dita abaixo }
  EdSe.Value := IfThen(Steel, 0.375, 0.3) * EdSu.Value;
  CkLimit.Checked := Steel;
  EdCorrBase.Value := IfThen((Pos('Aco carbono', M.Name) = 1) or (Pos('Ferro', M.Name) = 1), 0.1, 0.005);
  if Ult > 0 then SetStatus(SuiteTr('Ruptura da biblioteca de materiais; limite de fadiga estimado. Confira na ficha do material.'))
  else SetStatus(SuiteTr('Ruptura estimada pelo escoamento: confira na ficha do material.'));
end;

function YearsText(Y: Double): string;
begin
  if IsInfinite(Y) or (Y > 1e6) then Result := 'não falha no modelo'
  else if Y < 1 then Result := Format('%.1f dias', [Y * 365.25])
  else Result := Format('%.1f anos', [Y]);
end;

procedure TMultiPhysicsForm.LifeCalc;
var
  M: TFatigueMaterial;
  L: TFatigueLoads;
  R: TLifeResult;
  E: TCorrosionEnvironment;
  I: Integer;
  Rate: Double;
  Txt: string;
begin
  M.Su := EdSu.Value * 1e6; M.Se := EdSe.Value * 1e6; M.HasLimit := CkLimit.Checked;
  L := nil;
  for I := 0 to 2 do
    if (EdLoad[I, 0].Value <> 0) or (EdLoad[I, 1].Value <> 0) then
    begin
      SetLength(L, Length(L) + 1);
      with L[High(L)] do
      begin
        MaxStress := Max(EdLoad[I, 0].Value, EdLoad[I, 1].Value) * 1e6;
        MinStress := Min(EdLoad[I, 0].Value, EdLoad[I, 1].Value) * 1e6;
        CyclesPerDay := EdLoad[I, 2].Value;
      end;
    end;
  E.TemperatureC := EdTempC.Value; E.RelativeHumidity := EdHumid.Value / 100;
  E.ChlorideFactor := EdChloride.Value; E.AcidityFactor := EdAcid.Value; E.OxygenFactor := 1;
  Rate := CorrosionRateMMYear(E, EdCorrBase.Value);
  R := EstimateLife(M, EdLifeYield.Value * 1e6, L, EdThick.Value, Rate, EdHorizon.Value, IfThen(CbLifeMode.ItemIndex = 1, 2, 1));
  LifeLast := R;
  Chart.Clear;
  Chart.Title := 'Vida útil (ESTIMATIVA)';
  Chart.SetX('t', 'anos');
  if not R.Ok then
  begin
    LbLife.Caption := R.Message;
    FResultText := '';
    SetStatus(R.Message);
    Exit;
  end;
  Chart.AddSeries('Espessura', 'mm', clDefault);
  Chart.AddSeries('Tensão máxima', 'MPa', clDefault);
  Chart.AddSeries('Dano por fadiga', '%', clDefault);
  for I := 0 to High(R.History) do
    Chart.AddSample(R.History[I].Years, [R.History[I].Thickness, R.History[I].MaxStress / 1e6, 100 * R.History[I].Damage]);
  Txt := R.Message + #13#10#13#10 + 'Vida com corrosão: ' + YearsText(R.LifeYears) + #13#10'Só fadiga: ' + YearsText(R.FatigueYears) + #13#10;
  if IsInfinite(R.Cycles) then Txt := Txt + 'Ciclos até a falha: sem limite'
  else Txt := Txt + Format('Ciclos até a falha: %.3g', [R.Cycles]);
  Txt := Txt + Format(#13#10'Corrosão: %.4f mm por ano'#13#10'Segurança da peça nova: %.2f'#13#10'Dano no prazo: %.0f%%',
    [Rate, R.SafetyStatic, 100 * Min(R.Damage, 99)]);
  LbLife.Caption := Txt;
  SetTestResult(Txt);
  SetStatus(R.Message);
end;

{ ---------------- maquina CNC ---------------- }

function TMultiPhysicsForm.CNCSetup: TCNCSetup;
var
  K: Integer;
begin
  Result := DefaultCNCSetup;
  for K := 0 to 2 do
    with Result.Axes[K] do
    begin
      MinMM := EdAxis[K, 0].Value; MaxMM := EdAxis[K, 1].Value;
      Result.Offset[K] := EdAxis[K, 2].Value;
      MaxSpeed := EdAxis[K, 3].Value; Accel := EdAxis[K, 4].Value; Torque := EdAxis[K, 5].Value;
      NoLoadSpeed := EdAxis[K, 6].Value; LoadTorque := EdAxis[K, 7].Value;
    end;
  Result.RapidSpeed := Max(EdAxis[0, 3].Value, EdAxis[1, 3].Value);
end;

procedure TMultiPhysicsForm.CheckProgramClick(Sender: TObject);
var
  S: TCNCSetup;
  I, J: Integer;
  V: Double;
  A, B, Lo, Hi: TVector3;
  Txt: string;
begin
  S := CNCSetup;
  FCNC := RunCNCProgram(MmGCode.Text, S);
  LsIssues.Items.Clear;
  for I := 0 to High(FCNC.Issues) do
    LsIssues.Items.Add(Format('%s, linha %d: %s', [IfThen(CNCIssueIsError(FCNC.Issues[I].Kind), 'ERRO', 'Aviso'),
      FCNC.Issues[I].Line, FCNC.Issues[I].Text]));
  if Length(FCNC.Issues) = 0 then LsIssues.Items.Add('Nenhum problema encontrado.');
  View.ClearScalar; View.ClearDisplacement; View.ClearMarks; View.ClearOverlay;
  Lo := V3(S.Axes[0].MinMM, S.Axes[1].MinMM, S.Axes[2].MinMM);
  Hi := V3(S.Axes[0].MaxMM, S.Axes[1].MaxMM, S.Axes[2].MaxMM);
  View.SetDomainBox(Lo, Hi);
  A := V3(S.Offset[0], S.Offset[1], S.Offset[2]);
  for I := 0 to High(FCNC.Points) do
  begin
    B := V3(FCNC.Points[I].X, FCNC.Points[I].Y, FCNC.Points[I].Z);
    V := IfThen(FCNC.Points[I].Rapid, 1, 0);
    for J := 0 to High(FCNC.Issues) do
      if CNCIssueIsError(FCNC.Issues[J].Kind) and (FCNC.Issues[J].Line = FCNC.Points[I].Line) then V := 2;
    View.AddPolyline([A, B], [V, V]);
    A := B;
  end;
  View.SetLegend(0, 2, '0 corte, 1 rápido, 2 erro', '');
  View.FitBox(Lo, Hi);
  Txt := FCNC.Message + #13#10#13#10 + Format('%d linhas, %d movimentos'#13#10'Tempo %d min %d s'#13#10'Corte %.0f mm, rápido %.0f mm',
    [FCNC.Lines, FCNC.Moves, Trunc(FCNC.TotalTime) div 60, Round(FCNC.TotalTime) mod 60, FCNC.CutLength, FCNC.RapidLength]);
  if FCNC.Moves > 0 then
    for I := 0 to 2 do Txt := Txt + Format(#13#10'%s: de %.1f a %.1f mm (curso %.0f a %.0f)',
      [CNC_AXIS[I], FCNC.MinP[I], FCNC.MaxP[I], S.Axes[I].MinMM, S.Axes[I].MaxMM]);
  LbCheck.Caption := Txt;
  View.Message := StringReplace(FCNC.Message, #13#10, #10, [rfReplaceAll]);
  SetTestResult(Txt + #13#10#13#10 + LsIssues.Items.Text);
  SetStatus(FCNC.Message);
end;

procedure TMultiPhysicsForm.IssueClick(Sender: TObject);
begin
  if (LsIssues.ItemIndex < 0) or (LsIssues.ItemIndex > High(FCNC.Issues)) then Exit;
  with FCNC.Issues[LsIssues.ItemIndex] do
    if (Line > 0) and (Line <= MmGCode.Lines.Count) then
      SetStatus(Format('Linha %d (%s): %s', [Line, Trim(MmGCode.Lines[Line - 1]), Text]))
    else SetStatus(Text);
end;

{ G-code ou netlist, conforme o teste }
procedure TMultiPhysicsForm.OpenTextClick(Sender: TObject);
var
  D: TOpenDialog;
  Mask: string;
begin
  D := TOpenDialog.Create(Self);
  try
    Mask := '*' + StringReplace(TEST_INFO[FKind].Files, ';.', ';*.', [rfReplaceAll]);
    D.Filter := SuiteTr(TEST_INFO[FKind].Title) + '|' + Mask + '|' + SuiteTr('Todos os arquivos') + '|*.*';
    if not D.Execute then Exit;
    P.TestFiles.Clear;
    LoadTestFile(D.FileName);
    UpdateNav;
  finally
    D.Free;
  end;
end;

procedure TMultiPhysicsForm.MachineCreateClick(Sender: TObject);
var
  S: TCNCSetup;
  K: Integer;
begin
  S := CNCSetup;
  Machine.Clear;
  for K := 0 to 2 do
    with Machine.AddAxis(CNC_AXIS[K], S.Axes[K].MinMM, S.Axes[K].MaxMM, IfThen(K = 2, 400, 80), S.Axes[K].Torque) do
    begin
      Accel := S.Axes[K].Accel;
      NoLoadSpeed := S.Axes[K].NoLoadSpeed / 60;
    end;
  Machine.SetSpindle(12000);
  Machine.Start;
  Chart.Clear;
  Chart.Title := 'Movimento dos eixos (ESTIMATIVA)';
  Chart.AddSeries('X', 'mm', clSuiteAxisX);
  Chart.AddSeries('Y', 'mm', clSuiteAxisY);
  Chart.AddSeries('Z', 'mm', clSuiteAxisZ);
  Chart.AddSeries('Spindle', 'rpm', clDefault);
  LbMachine.Caption := 'Máquina simulada ligada, com os dados da etapa Máquina.';
end;

procedure TMultiPhysicsForm.MachineMoveClick(Sender: TObject);
var
  I, K: Integer;
  T0: Double;
  Txt: string;
begin
  if Machine.AxisCount = 0 then MachineCreateClick(nil);
  for K := 0 to 2 do Machine.CommandAxis(CNC_AXIS[K], EdTarget[K].Value, EdFeed.Value);
  T0 := Machine.Time;
  Chart.Clear;
  Chart.AddSeries('X', 'mm', clSuiteAxisX);
  Chart.AddSeries('Y', 'mm', clSuiteAxisY);
  Chart.AddSeries('Z', 'mm', clSuiteAxisZ);
  Chart.AddSeries('Spindle', 'rpm', clDefault);
  for I := 1 to 6000 do
  begin
    Machine.Step;
    if I mod 20 = 0 then
      Chart.AddSample(Machine.Time - T0, [Machine.Axis(0).State.PositionMM, Machine.Axis(1).State.PositionMM,
        Machine.Axis(2).State.PositionMM, Machine.SpindleRPM]);
    if Machine.TripReason <> '' then Break;
  end;
  Txt := '';
  for K := 0 to Machine.AxisCount - 1 do
    with Machine.Axis(K) do
      Txt := Txt + Format('%s = %.3f mm, passos perdidos %d%s'#13#10, [Name, State.PositionMM, State.LostSteps,
        IfThen(State.AtMin or State.AtMax, ' (fim de curso)', '')]);
  Txt := Txt + Format('Spindle %.0f rpm', [Machine.SpindleRPM]);
  if Machine.TripReason <> '' then Txt := Txt + #13#10'DESARME: ' + Machine.TripReason;
  LbMachine.Caption := Txt;
  SetTestResult(Txt);
  Log.Lines.Add('Movimento: ' + StringReplace(Txt, #13#10, ' | ', [rfReplaceAll]));
end;

procedure TMultiPhysicsForm.MachineHomeClick(Sender: TObject);
var
  K: Integer;
  Txt: string;
begin
  if Machine.AxisCount = 0 then MachineCreateClick(nil);
  Machine.Start;
  Txt := '';
  for K := 0 to Machine.AxisCount - 1 do
    if Machine.HomeAxis(Machine.Axis(K).Name, 30) then
      Txt := Txt + Format('%s: referenciado (posição real %.3f mm)'#13#10, [Machine.Axis(K).Name, Machine.Axis(K).State.PositionMM])
    else
      Txt := Txt + Machine.Axis(K).Name + ': fim de curso não encontrado'#13#10;
  if Machine.TripReason <> '' then Txt := Txt + 'DESARME: ' + Machine.TripReason;
  LbMachine.Caption := Txt;
  SetTestResult(Txt);
  Log.Lines.Add('Homing: ' + StringReplace(Txt, #13#10, ' | ', [rfReplaceAll]));
end;

procedure TMultiPhysicsForm.MachineClearFaultsClick(Sender: TObject);
var
  K: Integer;
begin
  for K := 0 to Machine.AxisCount - 1 do
  begin
    ClearAxisFaults(Machine.Axis(K));
    Machine.Axis(K).Motor.RunningTorque := EdAxis[K, 5].Value;
    Machine.Axis(K).Command.Enabled := True;
  end;
  Machine.Start;
  SetStatus('Falhas removidas; máquina religada.');
end;

procedure TMultiPhysicsForm.MachineFaultClick(Sender: TObject);
begin
  if Machine.AxisCount = 0 then MachineCreateClick(nil);
  InjectAxisFault(Machine.Axis(CbFaultAxis.ItemIndex), TMachineFault(CbFault.ItemIndex + 1));
  Log.Lines.Add(Format('Falha no eixo %s: %s', [CbFaultAxis.Text, MachineFaultName(TMachineFault(CbFault.ItemIndex + 1))]));
  SetStatus('Falha causada. Execute um movimento para ver o efeito.');
end;

{ ---------------- circuito ---------------- }

procedure TMultiPhysicsForm.CircuitSolveClick(Sender: TObject);
var
  R: TNetlistResult;
  I, K, Stride: Integer;
  V: array of Double;
  Txt: string;
begin
  R := RunNetlist(MmNetlist.Text);
  try
    Chart.Clear;
    if not R.Ok then
    begin
      LbNet.Caption := R.Message;
      FResultText := '';
      SetBadge('Não resolvido', clSuiteDanger);
      SetStatus('Circuito: ' + R.Message);
      Exit;
    end;
    Txt := 'Tensões em corrente contínua:'#13#10;
    for I := 0 to R.DCNodes.Count - 1 do Txt := Txt + '  V(' + R.DCNodes.Names[I] + ') = ' + R.DCNodes.ValueFromIndex[I] + ' V'#13#10;
    if R.Ignored <> '' then Txt := Txt + #13#10'Parâmetros ignorados: ' + R.Ignored + #13#10;
    case R.Sweep of
      nsTran: begin Chart.Title := 'Circuito no tempo'; Chart.SetX('t', 's'); end;
      nsDC: begin Chart.Title := 'Varredura da fonte'; Chart.SetX(R.XLabel, ''); end;
      nsAC: begin Chart.Title := 'Resposta em frequência'; Chart.SetX('f', 'Hz', True); end;
      else Chart.Title := 'Só ponto DC: acrescente .tran, .dc ou .ac para ver o gráfico';
    end;
    if R.Sweep <> nsNone then
    begin
      for I := 0 to R.Probes.Count - 1 do
        if R.Sweep = nsAC then
        begin
          Chart.AddSeries('V(' + R.Probes[I] + ')', 'dB', clDefault);
          Chart.AddSeries('fase ' + R.Probes[I], 'graus', clDefault);
        end
        else Chart.AddSeries('V(' + R.Probes[I] + ')', 'V', clDefault);
      Stride := Max(1, Length(R.Times) div 2000);
      SetLength(V, Chart.SeriesCount);
      K := 0;
      while K <= High(R.Times) do
      begin
        for I := 0 to R.Probes.Count - 1 do
          if R.Sweep = nsAC then
          begin
            V[2 * I] := 20 * Log10(Max(R.Values[K][I], 1e-12));
            V[2 * I + 1] := R.Phases[K][I];
          end
          else V[I] := R.Values[K][I];
        Chart.AddSample(R.Times[K], V);
        Inc(K, Stride);
      end;
    end;
    LbNet.Caption := Txt + #13#10 + R.Message;
    SetTestResult(LbNet.Caption);
    SetStatus('Circuito resolvido: ' + R.Message);
  finally
    FreeNetlistResult(R);
  end;
end;

{ ---------------- fluido ---------------- }

procedure TMultiPhysicsForm.FluidChange(Sender: TObject);
begin
  if FUpdating then Exit;
  EnvChange(nil);
  if HasCFD then
  begin
    HasCFD := False;
    View.ClearOverlay;
    View.ClearScalar;
    SetBadge('Sem resultado', clSuiteFaint);
  end;
  UpdateNav;
end;

procedure TMultiPhysicsForm.EnvChange(Sender: TObject);
var
  A: TAtmosphere;
  E: TEnvironmentModel;
begin
  SoundSpeed := 0;
  case CbEnv.ItemIndex of
    0: Scenario.Environment := AirEnvironment;
    2: Scenario.Environment := VacuumEnvironment;
    else Scenario.Environment := WaterEnvironment;
  end;
  if CbEnv.ItemIndex = 0 then
  begin
    A := ISAAtmosphere(EdAltitude.Value);
    SoundSpeed := A.SoundSpeed;
    if EdAltitude.Value > 0 then
    begin
      Scenario.Environment.Name := Format('Ar a %.0f m', [A.Altitude]);
      Scenario.Environment.Temperature := A.Temperature - 273.15;
      Scenario.Environment.Pressure := A.Pressure;
      Scenario.Environment.Density := A.Density;
      Scenario.Environment.DynamicViscosity := A.Viscosity;
    end;
  end;
  EdAltitude.Enabled := CbEnv.ItemIndex = 0;
  E := Scenario.Environment;
  LbFluid.Caption := Format('%s: %.1f C'#13#10'Densidade %.4g kg/m3'#13#10'Viscosidade %.3g Pa s', [E.Name, E.Temperature, E.Density, E.DynamicViscosity]);
  if SoundSpeed > 0 then
    LbFluid.Caption := LbFluid.Caption + Format(#13#10'Som %.0f m/s, Mach %.2f', [SoundSpeed, MachNumber(EdFlow.Value, SoundSpeed)]);
end;

procedure TMultiPhysicsForm.EstimateClick(Sender: TObject);
var
  R, Q: TFluidEstimate;
  I: Integer;
  V, Weight: Double;
  Txt, Warn: string;
begin
  Scenario.Environment.FlowX := EdFlow.Value;
  R := EstimateFluidLoads(Scenario.Environment, EdArea.Value, EdCd.Value, EdVolume.Value);
  Weight := EdMass.Value * 9.80665;
  DragLast := R;
  Txt := Format('Pressão dinâmica: %.4g Pa'#13#10'Arrasto: %.4g N'#13#10'Potência para vencer o arrasto: %.4g W'#13#10#13#10 +
    'Peso: %.4g N'#13#10'Empuxo: %.4g N'#13#10, [R.DynamicPressure, R.DragForce, R.DragForce * Abs(R.Speed), Weight, R.BuoyancyForce]);
  if Abs(R.BuoyancyForce - Weight) <= 0.01 * Weight then Txt := Txt + 'Fica parado no meio do fluido'
  else if R.BuoyancyForce > Weight then Txt := Txt + 'Sobe' else Txt := Txt + 'Desce';
  Warn := '';
  if SoundSpeed > 0 then Warn := CompressibilityWarning(MachNumber(EdFlow.Value, SoundSpeed));
  if Warn <> '' then Txt := Txt + #13#10#13#10'AVISO: ' + Warn;
  LbBody.Caption := Txt;
  Chart.Clear;
  Chart.Title := 'Arrasto pela velocidade (ESTIMATIVA)';
  Chart.SetX('v', 'm/s');
  Chart.AddSeries('Arrasto', 'N', clDefault);
  Chart.AddSeries('Potência', 'W', clDefault);
  V := Scenario.Environment.FlowX;
  for I := 0 to 60 do
  begin
    Scenario.Environment.FlowX := I / 30 * Max(1e-6, Abs(V));
    Q := EstimateFluidLoads(Scenario.Environment, EdArea.Value, EdCd.Value, EdVolume.Value);
    Chart.AddSample(Scenario.Environment.FlowX, [Q.DragForce, Q.DragForce * Scenario.Environment.FlowX]);
  end;
  Scenario.Environment.FlowX := V;
  SetTestResult(Txt);
  SetStatus(Format('Arrasto %.4g N, empuxo %.4g N (ESTIMATIVA)', [R.DragForce, R.BuoyancyForce]));
end;

procedure TMultiPhysicsForm.AssemblyFlotationClick(Sender: TObject);
var
  I, Best: Integer;
  Mass, Rho, Van: Double;
  G: TVector3;
  MP: TMassProperties;
  F: TFlotation;
  C: THeelCurve;
  Txt: string;
begin
  if (P.PartCount = 0) or (Run.Mesh.ElemCount = 0) then begin SetStatus('Adicione ou importe peças antes.'); Exit; end;
  Mass := 0; G := V3(0, 0, 0);
  for I := 0 to P.PartCount - 1 do
  begin
    if P.Part(I).Suppressed then Continue;
    MP := Run.Mesh.MassProperties(I, P.Part(I).Material.Density);
    Mass := Mass + MP.Mass;
    G := VAdd(G, VScale(MP.Center, MP.Mass));
  end;
  if Mass <= 0 then begin SetStatus('Massa nula: confira materiais e malha.'); Exit; end;
  G := VScale(G, 1 / Mass);
  Rho := Scenario.Environment.Density;
  F := SolveFlotation(Run.Mesh, Mass, Rho, G, 2);
  FloatLast := F; FloatCurve := nil;
  Txt := F.Message + #13#10#13#10 + Format('Massa %.3f kg'#13#10'Centro de gravidade (%.1f, %.1f, %.1f) mm'#13#10'Fluido %.4g kg/m3',
    [Mass, G.X * 1000, G.Y * 1000, G.Z * 1000, Rho]);
  Chart.Clear;
  Chart.Title := 'Estabilidade: braço de endireitamento (ESTIMATIVA)';
  Chart.SetX('inclinação', 'graus');
  if F.Ok then
  begin
    Txt := Txt + Format(#13#10'Calado %.1f mm'#13#10'Centro de empuxo (%.1f, %.1f, %.1f) mm'#13#10'GM %.1f mm',
      [F.Draft * 1000, F.CenterOfBuoyancy.X * 1000, F.CenterOfBuoyancy.Y * 1000, F.CenterOfBuoyancy.Z * 1000, F.GM * 1000]);
    C := RightingCurve(Run.Mesh, Mass, Rho, G, 180, 5);
    FloatCurve := C;
    Chart.AddSeries('Braço GZ', 'mm', clDefault);
    Chart.AddSeries('Calado', 'mm', clDefault);
    Best := 0;
    for I := 0 to High(C) do
    begin
      Chart.AddSample(C[I].Angle, [C[I].GZ * 1000, C[I].Draft * 1000]);
      if C[I].GZ > C[Best].GZ then Best := I;
    end;
    Van := VanishingAngle(C);
    if Length(C) > 0 then Txt := Txt + Format(#13#10'Maior braço %.1f mm a %.0f graus', [C[Best].GZ * 1000, C[Best].Angle]);
    if Van > 0 then Txt := Txt + Format(#13#10'Vira a partir de %.0f graus', [Van]);
  end;
  LbFloat.Caption := Txt;
  SetTestResult(Txt);
  SetStatus(F.Message);
end;

end.
