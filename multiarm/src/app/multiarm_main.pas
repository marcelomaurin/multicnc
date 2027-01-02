unit multiarm_main;

{ Tela do MultiArm no padrao da MultiSuite (mesmo esqueleto do MakeRouter e
  do MultiProject): cabecalho, lateral com as etapas, barra da vista, vista
  do braco ao centro, painel de propriedades de 336 px e rodape com Validar,
  Habilitar e PARAR.

  Etapas: 1 Robo (catalogo e perfil), 2 Conexao (equipamento real: Doctor
  ou braco serial com tradutor), 3 Manual (juntas, garra e gravacao por
  ensino), 4 Sequencia (passos, edicao e execucao), 5 Script (comandos do
  padrao MultiArm, traducao e editor de comandos) e 6 Visao (tarefas V01 a V06).

  Seguranca (R12): o robo comeca desconectado e desabilitado. Movimento
  fisico exige perfil que o permita, porta escolhida e a confirmacao do
  operador ao habilitar (que vale ate desconectar). A simulacao e um modo
  separado (caixa Simulacao na lateral), fora da lista de drivers. A
  sequencia inteira e validada antes de transmitir; PARAR e Esc param o robo
  e a execucao a qualquer momento. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls,
  Dialogs, LCLType, Clipbrd, IniFiles, Menus,
  multisuite_controls, multisuite_icons, multisuite_i18n,
  airobot_model, airobot_driver, airobot_fakedriver,
  multiarm_catalog, multiarm_program, multiarm_runner, multiarm_view, multiarm_camview, multiarm_doctor_track,
  multiarm_protocol, multiarm_script, multiarm_serialdriver, multiarm_seriallink, multiarm_cmdeditor,
  multiarm_vision, airobot_tablecal, airobot_objects, airobot_kinematics,
  multiarm_pascal, multiarm_ide, multiarm_guard, multiarm_audit,
  aijoystick, multiarm_joystick,
  multisuite_paths, multicnc_chatgpt_serial, multiarm_gemini, multiarm_servocal, multiarm_servocalform, multiarm_liveform, multiarm_i18n;

const
  MA_APP_VERSION = '0.1.0.0';
  MA_STEP_COUNT = 6;
  MA_STEPS: array[0..MA_STEP_COUNT - 1] of string =
    ('1  Robo', '2  Conexao', '3  Manual', '4  Sequencia', '5  Script', '6  Visao');
  MA_STEP_ICONS: array[0..MA_STEP_COUNT - 1] of TSuiteIconKind =
    (sikArm, sikPlug, sikMove, sikLayers, sikTerminal, sikEye);
  PAGE_ROBOT = 0; PAGE_CONN = 1; PAGE_MANUAL = 2; PAGE_SEQ = 3; PAGE_SCRIPT = 4; PAGE_VISION = 5;

type
  TMAListPortsProc = procedure(AList: TStrings);
  TMAConfirmDetectFunc = function(const ACaption, AMsg: string): Boolean;
  TMAProbeDoctorFunc = function(AForm: TObject; const APort: string; out AVersion: string): Boolean;
  TMACreateSerialLinkFunc = function(const APort: string; ABaud: Integer): TMALink;
  TMAPickExeFunc = function(out APath: string): Boolean of object;
  TMAAskBoolFunc = function(out AAnswer: Boolean): Boolean of object;
  TMALaunchAppFunc = function(const AExe, AArg: string): Boolean of object;
  TMACheckRunningFunc = function(const AExe: string): Boolean of object;
  TMAFindExeFunc = function(const ASaved: string): string of object;

  TJointControl = record
    Title, Value: TLabel;
    Bar: TTrackBar;
  end;

  TMultiArmForm = class(TForm)
  private
    FProg: TMAProgram;
    FDriver: TAIRobotDriver;
    FRunner: TMARunner;
    FTarget: TAIRobotJointValues;
    FTargetGripper: Double;
    FTargetDirty: Boolean;
    FArmCal: TMAServoCalibrator;        // so a conta; nada move
    FArmPlan: TMAPosePlan;
    FArmPose: TAIRobotJointValues;      // pose do programa no primeiro ponto; vazia = robo desligado
    FCamLive: TMACameraSource;          // imagem ao vivo da etapa Visao
    FCamLiveOwned, FCamLivePolling: Boolean;
    FCamLiveTry, FCamLiveFrame: QWord;
    FCamLiveImg: TAIVisionImage;
    CamLiveBtn: TSuiteButton;
    ArmCalLbl: TLabel;
    FFileName: string;
    FUpdating: Boolean;
    FCatalogIndex: Integer;
    FStep: Integer;
    FLastTelemetry: string;
    FLib: TMAProtocolLibrary;
    FSimulate: Boolean;
    FDriverIds: array of string;
    FScriptFile: string;
    Timer: TTimer;
    MainMenuBar: TMainMenu;
    MenuFile, MenuDevice, MenuWebcam, MenuKinect, MenuSettings, MenuAbout: TMenuItem;
    Header: TSuiteHeader;
    Pages: TPageControl;
    Nav: array[0..MA_STEP_COUNT - 1] of TSuiteButton;
    View: TMAArmView;
    CamView: TMACameraView;
    StepList: TListBox;
    SideInfo: TLabel;
    LogMemo: TMemo;
    { rodape }
    FooterPanel: TPanel;
    StateBadge: TSuiteBadge;
    Status, Detail: TLabel;
    ValidateButton, EnableButton, StopButton: TSuiteButton;
    MoveButton, IdeButton, EditInMNoteButton: TSuiteButton;
    CamViewToggleBtn, AboutButton: TSuiteButton;
    FMNote2Exe: string;
    FIdeServer: TMAIdeServer;
    FVisionStore: TMAVisionStore;
    FGuard: TMAMotionGuard;
    FCalForm: TMAServoCalForm;
    FLiveForm: TMALiveForm;
    FPascalRunner: TMAPascal;
    FIdeDialog: TForm;
    GuardSideLbl, GuardPageLbl: TLabel;
    GuardAreaBox: TComboBox;
    GuardToggleBtn, GuardReleaseBtn: TSuiteButton;
    { barra }
    ShowTargetBox, SimBox: TCheckBox;
    { robo }
    CatalogBox: TComboBox;
    RobotInfo: TLabel;
    TrackBox: TCheckBox;
    TrackLenEdit: TEdit;
    FwPortBox: TComboBox;
    FwMmStepEdit: TEdit;
    FwResultLbl: TLabel;
    FwReadButton, FwCalibrateButton: TSuiteButton;
    FTrackReader: TDoctorTrackReader;
    FSerialBusy, FSerialCancel, FCloseAfterIdeStop, FPrevIdeBusy: Boolean;
    FBootTimeoutWarned, FPrevBootReady, FPrevPascalBusy: Boolean;
    FScriptModified, FVisionSaveBlocked, FVisionCapturing: Boolean;
    FVisionLoadError: string;
    FOnPickMNote2Exe: TMAPickExeFunc;
    FOnAskStartIde: TMAAskBoolFunc;
    FOnConfirmKinect: TMAAskBoolFunc;
    FOnAskScriptDiscard: TMAAskBoolFunc;
    FOnAskPascal: TMAPasAskEvent;
    FOnLaunchMNote2: TMALaunchAppFunc;
    FOnCheckMNote2Running: TMACheckRunningFunc;
    FOnFindMNote2: TMAFindExeFunc;
    { conexao }
    DriverBox, PortBox, DialectBox: TComboBox;
    DriverInfo, TelemetryLbl, DialectLbl: TLabel;
    PhysicalBox: TCheckBox;
    ConnectButton, DisconnectButton, EnableButton2, DisableButton, ResetButton, LinkLossButton: TSuiteButton;
    { manual }
    ManualScroll: TScrollBox;
    JointsHost, ManualRest: TPanel;
    Joints: array of TJointControl;
    SpeedBar, GripBar: TTrackBar;
    SpeedLbl, GripLbl: TLabel;
    LiveBox: TCheckBox;
    { joystick manual }
    FJoystick: TAIJoystick;
    FJoyControl: TMAJoystickControl;
    FJoySettings: TMAJoystickSettings;
    FJoyDevIds: TStringList;
    JoyEnabledBox, JoyInvertBox: TCheckBox;
    JoyDevBox, JoyJointBox, JoyAxisBox, JoySafetyBox, JoyGripOpenBox, JoyGripCloseBox, JoyRecBox: TComboBox;
    JoyStatusLbl: TLabel;
    { sequencia }
    ProgNameEdit, StepNameEdit, StepSpeedEdit, StepGripEdit, StepWaitEdit, CyclesEdit: TEdit;
    StepKindLbl, StepJointsLbl, RunLbl: TLabel;
    StepBreakBox: TCheckBox;
    RunButton, StepButton, PauseButton, ContinueButton, HaltButton, SeqUndoBtn, SeqRedoBtn: TSuiteButton;
    { script }
    ScriptMemo, ScriptEdit, TransMemo: TMemo;
    TransDialectBox: TComboBox;
    ScriptLineLbl: TLabel;
    PascalCheckBtn, PascalRunBtn, PascalPauseBtn: TSuiteButton;
    { visao }
    CamBox, CamKindBox, CamDeviceBox, DetAreaBox: TComboBox;
    CamSourceLbl: TLabel;
    CamBrowseBtn: TSuiteButton;
    CamNameEdit, CamSourceEdit, CalXEdit, CalYEdit, AreaNameEdit, AreaLineEdit,
      ObjNameEdit, ObjHeightEdit, DetHeightEdit,
      TrajXEdit, TrajYEdit, TrajZEdit, TrajSafeZEdit: TEdit;
    CalInfoLbl, VisionInfoLbl: TLabel;
    function Btn(AParent: TWinControl; const AText: string; X, Y, W: Integer;
      AIcon: TSuiteIconKind; AHandler: TNotifyEvent): TSuiteButton;
    function Lbl(AParent: TWinControl; const AText: string; X, Y, W, H: Integer): TLabel;
    function Title(AParent: TWinControl; const AText: string; Y: Integer): TLabel;
    function Field(AParent: TWinControl; const ACaption, AValue: string; Y: Integer): TEdit;
    function Combo(AParent: TWinControl; const ACaption: string; Y: Integer): TComboBox;
    procedure BuildSidebar(S: TPanel);
    procedure BuildMainMenu;
    procedure BuildFooter;
    procedure BuildBar(B: TPanel);
    procedure BuildRobotPage(S: TScrollBox);
    procedure BuildConnPage(S: TScrollBox);
    procedure BuildManualPage(S: TScrollBox);
    procedure BuildSeqPage(S: TScrollBox);
    procedure BuildScriptPage(S: TScrollBox);
    procedure BuildVisionPage(S: TScrollBox);
    procedure RebuildJointControls;
    procedure CreateDriver(const AId: string);
    procedure ApplyProfile;
    procedure SelectCatalog(AIndex: Integer);
    function EnsureDisconnected(const AWhy: string): Boolean;
    function ConfirmDiscard: Boolean;
    procedure LoadDemo;
    procedure RefreshRobotInfo;
    procedure RefreshStepList;
    procedure LoadStepEditor;
    procedure RefreshScript;
    procedure UpdateControls;
    procedure UpdateHeader;
    procedure UpdateTargetLabels;
    procedure SetStatus(const AText: string; AKind: Integer = 0);
    procedure Log(const S: string);
    function CurrentPose: TAIRobotJointValues;
    function SelectedStep: Integer;
    procedure InsertStep(const S: TMAStep);
    function ParseNum(E: TEdit; const What: string; out V: Double): Boolean;
    { eventos }
    procedure TimerTick(Sender: TObject);
    procedure DriverState(Sender: TObject);
    procedure DriverFault(Sender: TObject; const AMessage: string);
    procedure DriverCommand(Sender: TObject; const ACommand: TAIRobotCommandInfo);
    procedure RunnerChange(Sender: TObject);
    procedure RunnerLog(const S: string);
    procedure FormKey(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure FormResizeUI(Sender: TObject);
    procedure FormShowUI(Sender: TObject);
    procedure FormCloseQueryUI(Sender: TObject; var CanClose: Boolean);
    procedure NavClick(Sender: TObject);
    procedure NewClick(Sender: TObject);
    procedure OpenClick(Sender: TObject);
    procedure SaveClick(Sender: TObject);
    procedure SaveAsClick(Sender: TObject);
    procedure ViewPresetClick(Sender: TObject);
    procedure FitClick(Sender: TObject);
    procedure ZoomInClick(Sender: TObject);
    procedure ZoomOutClick(Sender: TObject);
    procedure ShowTargetChange(Sender: TObject);
    procedure CatalogChange(Sender: TObject);
    procedure ImportProfileClick(Sender: TObject);
    procedure ImportArmClick(Sender: TObject);
    procedure ExportProfileClick(Sender: TObject);
    procedure TrackApplyClick(Sender: TObject);
    procedure FwCalibrateClick(Sender: TObject);
    procedure DetectDoctorPorts;
    procedure QuerySerialPorts(AList: TStrings);
    function ConfirmDetect(const ACaption, AMsg: string): Boolean;
    function ConfirmConnect(const ACaption, AMsg: string): Boolean;
    function ProbeDoctorPort(const APort: string; out AVersion: string): Boolean;
    procedure FwSerialData(const AData: string);
    procedure ReadTrackFromFirmware(ACalibrate: Boolean);
    procedure DriverChange(Sender: TObject);
    procedure DisconnectClick(Sender: TObject);
    procedure JointBarChange(Sender: TObject);
    procedure SpeedBarChange(Sender: TObject);
    procedure GripBarChange(Sender: TObject);
    procedure GripperClick(Sender: TObject);
    function JoySettingsFile: string;
    procedure RefreshJoystickDevices;
    procedure UpdateJoystickUI;
    procedure JoyRefreshClick(Sender: TObject);
    procedure JoyParamChange(Sender: TObject);
    procedure JoyJointChange(Sender: TObject);
    function JoyMoveJoints(const Target: TAIRobotJointValues; Speed: Double): Boolean;
    function JoyGripper(OpenDir: Boolean): Boolean;
    procedure JoyRecordPose;
    procedure JoyStop;
    procedure RecordGripClick(Sender: TObject);
    procedure RecordWaitClick(Sender: TObject);
    procedure StepListClick(Sender: TObject);
    procedure StepListDblClick(Sender: TObject);
    procedure ProgNameChange(Sender: TObject);
    procedure StepApplyClick(Sender: TObject);
    procedure StepUseTargetClick(Sender: TObject);
    procedure StepShowClick(Sender: TObject);
    procedure StepUpClick(Sender: TObject);
    procedure StepDownClick(Sender: TObject);
    procedure StepDuplicateClick(Sender: TObject);
    procedure StepDeleteClick(Sender: TObject);
    procedure StepBreakChange(Sender: TObject);
    procedure SeqUndoClick(Sender: TObject);
    procedure SeqRedoClick(Sender: TObject);
    procedure StepRunClick(Sender: TObject);
    procedure PauseClick(Sender: TObject);
    procedure ContinueClick(Sender: TObject);
    procedure HaltClick(Sender: TObject);
    procedure ScriptRefreshClick(Sender: TObject);
    procedure ScriptCopyClick(Sender: TObject);
    procedure EditInMNoteClick(Sender: TObject);
    function IdeApproval(const AProgramName, ASource: string): Boolean;
    procedure IdeStopRequested(Sender: TObject);
    procedure IdeIdle(Sender: TObject);
    function MotionBusy: Boolean;
    function VisionLocked: Boolean;
    procedure SelectVisionCamera(const AName: string);
    procedure SimChange(Sender: TObject);
    procedure DialectBoxChange(Sender: TObject);
    procedure EditCommandsClick(Sender: TObject);
    procedure ScriptFromSeqClick(Sender: TObject);
    procedure ScriptToSeqClick(Sender: TObject);
    procedure ScriptOpenClick(Sender: TObject);
    procedure ScriptSaveClick(Sender: TObject);
    procedure ScriptSamplesClick(Sender: TObject);
    procedure ScriptEditChanged(Sender: TObject);
    function ConfirmScriptDiscard: Boolean;
    function PascalAsk(const AQuestion: string): Boolean;
    procedure LoadVisionStoreAtStartup;
    function SaveVisionStore(out AError: string): Boolean;
    procedure ScriptTranslateClick(Sender: TObject);
    procedure ScriptTransCopyClick(Sender: TObject);
    procedure CamViewToggleClick(Sender: TObject);
    procedure CamBoxChange(Sender: TObject);
    procedure CamKindChange(Sender: TObject);
    procedure CamDeviceChange(Sender: TObject);
    procedure CamBrowseClick(Sender: TObject);
    procedure MenuSelectWebcamClick(Sender: TObject);
    procedure MenuSelectKinectClick(Sender: TObject);
    procedure MenuSelectFileCamClick(Sender: TObject);
    procedure MenuRefreshDevicesClick(Sender: TObject);
    procedure ExitMenuClick(Sender: TObject);
    procedure SettingsMenuClick(Sender: TObject);
    function CalDriver: TAIRobotDriver;
    function CalModel: TAIRobotModel;
    function CalMayStart(out AReason: string): Boolean;
    procedure CalBusyChanged(Sender: TObject);
    procedure CalPoseChanged(Sender: TObject);
    procedure AuditMenuClick(Sender: TObject);
    procedure RefreshCamDeviceBox;
    procedure SyncCamSourceControls;
    procedure VisionSaveCamClick(Sender: TObject);
    procedure VisionCaptureClick(Sender: TObject);
    procedure CamLivePoll;
    procedure ArmCalPrompt;
    procedure ArmCalPoint(Sender: TObject; AU, AV: Double);
    procedure ArmCalReset;
    function ArmCalPose: TAIRobotJointValues;
    function ViewArmTarget: TAIRobotJointValues;
    procedure ViewArmDrag(Sender: TObject; const APose: TAIRobotJointValues; AJoint: Integer; ADone: Boolean);
    procedure VisionCalModeClick(Sender: TObject);
    procedure VisionCalSolveClick(Sender: TObject);
    procedure VisionCalClearClick(Sender: TObject);
    procedure VisionEmptyTableClick(Sender: TObject);
    procedure VisionDrawAreaClick(Sender: TObject);
    procedure VisionCopyAreaClick(Sender: TObject);
    procedure VisionInsertAreaClick(Sender: TObject);
    procedure VisionTeachObjClick(Sender: TObject);
    procedure VisionDetectClick(Sender: TObject);
    procedure VisionShowTrajClick(Sender: TObject);
    procedure CamViewCalClick(Sender: TObject; AU, AV: Double);
    procedure CamViewAreaDrawn(Sender: TObject; const APoly: TAIPolygon2D);
    procedure CamViewObjSelected(Sender: TObject; const AObj: TAIDetectedObject);
    procedure CamViewToolError(const AErr: string);
    procedure RefreshVisionCombos;
    procedure SetShowCamView(AShow: Boolean);
    procedure DriverTraffic(Sender: TObject; AOutgoing: Boolean; const ALine: string);
    procedure LoadProtocols;
    procedure SaveProtocols;
    procedure FillDialectBoxes;
    function MmPerStep: Double;
    function SelectedDialect(ABox: TComboBox): TMADialect;
    function ConfirmPhysicalProfile: Boolean;
    function AuthorizePhysical: Boolean;
    function SetupRealDriver: Boolean;
    procedure IdeGetNames(ACameras, AAreas, AObjects: TStrings);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    function OpenFile(const AFileName: string): Boolean;
    { usados pelos botoes e pelo teste de interface (tests/test_multiarm_ui) }
    procedure ShowStep(N: Integer);
    procedure ServoCalClick(Sender: TObject);
    { etapa Visao: camera ao vivo e calibracao do braco pelos pontos }
    procedure CamLiveClick(Sender: TObject);
    procedure CamLiveOff;
    function CamLiveOn: Boolean;
    procedure ArmCalMarkClick(Sender: TObject);
    procedure ArmCalSolveClick(Sender: TObject);
    procedure ArmCalClearClick(Sender: TObject);
    procedure ArmCalRemoveClick(Sender: TObject);
    property ArmCalInfo: TLabel read ArmCalLbl;
    property ArmView: TMAArmView read View;
    property MoveOnRelease: TCheckBox read LiveBox;
    procedure LiveClick(Sender: TObject);
    property ServoCalForm: TMAServoCalForm read FCalForm;
    property LiveForm: TMALiveForm read FLiveForm;
    procedure DemoClick(Sender: TObject);
    procedure EnableToggleClick(Sender: TObject);
    procedure StopClick(Sender: TObject);
    procedure ValidateClick(Sender: TObject);
    procedure ResetClick(Sender: TObject);
    procedure LinkLossClick(Sender: TObject);
    procedure RecordPoseClick(Sender: TObject);
    procedure FwPortsClick(Sender: TObject);
    procedure FwReadClick(Sender: TObject);
    function IdeCheckBusy: Boolean;
    procedure PortsRefreshClick(Sender: TObject);
    procedure DetectDoctorClick(Sender: TObject);
    procedure ConnectClick(Sender: TObject);
    procedure EnableClick(Sender: TObject);
    procedure LangChanged(Sender: TObject);
    procedure IdeToggleClick(Sender: TObject);
    procedure AboutClick(Sender: TObject);
    procedure PascalCheckClick(Sender: TObject);
    procedure PascalRunClick(Sender: TObject);
    procedure PascalPauseClick(Sender: TObject);
    function AboutText: string;
    function VisionSaveCamera(const AName: string; AKind: TMACameraSourceKind;
      AIndex: Integer; const AFilePath: string): Boolean;
    function VisionCapture(const ACamName: string; out AError: string): Boolean;
    function VisionAddCalPoint(const ACamName: string; AU, AV, AX, AY: Double;
      out AError: string): Boolean;
    function VisionSolveCal(const ACamName: string; out AMeanErr, AMaxErr: Double;
      out AError: string): Boolean;
    function VisionSaveEmptyTable(const ACamName: string; out AError: string): Boolean;
    function VisionDrawAreaFromPixels(const ACamName, AAreaName: string;
      U1, V1, U2, V2: Double; out ACodeLine, AError: string): Boolean;
    function VisionTeachObjectFromRect(const ACamName, AObjName: string;
      U1, V1, U2, V2, AHeightMm: Double; out AError: string): Boolean;
    function VisionTestDetect(const ACamName, AAreaName: string; AHeightMm: Double;
      out ACount: Integer; out AError: string): Boolean;
    function VisionShowTrajectory(AX, AY, AZ, ASafeZ: Double; out AError: string): Boolean;
    procedure GuardTripped(Sender: TObject; const AReason: string);
    function SerialGuardCheck(Sender: TObject; out AReason: string; out AWait: Boolean): Boolean;
    function GuardAllowsPort: Boolean;
    function GuardText(const AReason: string): string;
    function GuardAllowsMotion(out AReason: string): Boolean;
    procedure UpdateGuardUI;
    property MotionGuard: TMAMotionGuard read FGuard;
    property VisionGuardAreaBox: TComboBox read GuardAreaBox;
    procedure GuardToggleClick(Sender: TObject);
    procedure GuardReleaseClick(Sender: TObject);
    property VisionStore: TMAVisionStore read FVisionStore;
    property VisionSaveBlocked: Boolean read FVisionSaveBlocked;
    property CameraView: TMACameraView read CamView;
    property PascalRunner: TMAPascal read FPascalRunner;
    property MmStepEdit: TEdit read FwMmStepEdit;
    property VisionCamNameEdit: TEdit read CamNameEdit;
    property VisionCamKindBox: TComboBox read CamKindBox;
    property VisionCamBox: TComboBox read CamBox;
    property Target: TAIRobotJointValues read FTarget;
    property VisionCamDeviceBox: TComboBox read CamDeviceBox;
    property VisionCamSourceEdit: TEdit read CamSourceEdit;
    property MainMenu: TMainMenu read MainMenuBar;
    property WebcamMenu: TMenuItem read MenuWebcam;
    property KinectMenu: TMenuItem read MenuKinect;
    procedure RefreshDeviceMenus;
    function SelectCameraDevice(AKind: TMACameraSourceKind; AIndex: Integer;
      const ALabel: string = ''): Boolean;
    property VisionCalXEdit: TEdit read CalXEdit;
    property VisionCalYEdit: TEdit read CalYEdit;
    property VisionAreaNameEdit: TEdit read AreaNameEdit;
    property VisionAreaLineEdit: TEdit read AreaLineEdit;
    property VisionObjNameEdit: TEdit read ObjNameEdit;
    property VisionObjHeightEdit: TEdit read ObjHeightEdit;
    property VisionDetAreaBox: TComboBox read DetAreaBox;
    property VisionDetHeightEdit: TEdit read DetHeightEdit;
    property VisionTrajXEdit: TEdit read TrajXEdit;
    property VisionTrajYEdit: TEdit read TrajYEdit;
    property VisionTrajZEdit: TEdit read TrajZEdit;
    property VisionTrajSafeZEdit: TEdit read TrajSafeZEdit;
    property PortCombo: TComboBox read PortBox;
    property FwPortCombo: TComboBox read FwPortBox;
    procedure RunClick(Sender: TObject);
    procedure DisableClick(Sender: TObject);
    procedure HomeClick(Sender: TObject);
    procedure CopyPoseClick(Sender: TObject);
    procedure MoveClick(Sender: TObject);
    property Prog: TMAProgram read FProg;
    property Driver: TAIRobotDriver read FDriver;
    property Runner: TMARunner read FRunner;
    property BreakCheck: TCheckBox read StepBreakBox;
    property SpeedField: TEdit read StepSpeedEdit;
    procedure UndoSequence;
    procedure RedoSequence;
    property JoyControl: TMAJoystickControl read FJoyControl;
    property JoySettings: TMAJoystickSettings read FJoySettings;
    procedure LoadSettings;
    procedure SaveSettings;
    procedure ApplyJoystickSettings(const S: TMAJoystickSettings);
    procedure StepJoystick(const Input: TAIJoystickState; NowMS: QWord);
    property Protocols: TMAProtocolLibrary read FLib;
    property IdeServer: TMAIdeServer read FIdeServer;
    function EditInMNoteWithFile(const AFilePath: string; out AMessage: string): Boolean;
    property OnPickMNote2Exe: TMAPickExeFunc read FOnPickMNote2Exe write FOnPickMNote2Exe;
    property OnAskStartIde: TMAAskBoolFunc read FOnAskStartIde write FOnAskStartIde;
    property OnConfirmKinect: TMAAskBoolFunc read FOnConfirmKinect write FOnConfirmKinect;
    property OnAskScriptDiscard: TMAAskBoolFunc read FOnAskScriptDiscard write FOnAskScriptDiscard;
    property OnAskPascal: TMAPasAskEvent read FOnAskPascal write FOnAskPascal;
    property OnLaunchMNote2: TMALaunchAppFunc read FOnLaunchMNote2 write FOnLaunchMNote2;
    property OnFindMNote2: TMAFindExeFunc read FOnFindMNote2 write FOnFindMNote2;
    property OnCheckMNote2Running: TMACheckRunningFunc read FOnCheckMNote2Running write FOnCheckMNote2Running;
    function StatusText: string;
    { simulacao (sem equipamento): modo separado dos drivers reais }
    procedure SetSimulation(ASimulate: Boolean);
    { para o teste de interface }
    function ScriptText: string;
    procedure SetScriptText(const AText: string);
    function TranslateScriptTo(const ADialectId: string): string;
    procedure ScriptToSequence;
  end;

var
  MultiArmForm: TMultiArmForm;
  MAListPorts: TMAListPortsProc = nil;
  MAConfirmDetect: TMAConfirmDetectFunc = nil;
  MAConfirmConnect: TMAConfirmDetectFunc = nil;
  MAProbeDoctor: TMAProbeDoctorFunc = nil;
  MACreateSerialLink: TMACreateSerialLinkFunc = nil;

function MultiArmSamplesDir(const AAppDir: string): string;

var
  { testes: a janela do MultiArm esta na frente? }
  AppJoyWindowActiveHook: function: Boolean = nil;

implementation

uses
  LCLIntf, Process, multiarm_language{$IFDEF WINDOWS}, Windows, JwaTlHelp32{$ENDIF};

var
  FS: TFormatSettings;
  AppSharedCams: TMASharedCameraHub = nil;

function AppSharedCameraFactory(AEntry: TMACameraEntry; out AError: string): TMACameraSource;
var Raw: TMACameraSource;
begin
  Result := nil;
  if AEntry = nil then Exit;
  if AppSharedCams <> nil then
  begin
    Raw := AppSharedCams.FindOpenSource(SharedCameraKey(AEntry));
    if Raw <> nil then
      Exit(AppSharedCams.AcquireReader(SharedCameraKey(AEntry), Raw, False));
  end;
  Raw := AppCameraFactory(AEntry, AError);
  if Raw = nil then Exit;
  if AppSharedCams <> nil then
    Result := AppSharedCams.AcquireReader(SharedCameraKey(AEntry), Raw, True)
  else
    Result := Raw;
end;

function Fmt(V: Double): string;
begin
  Result := FormatFloat('0.##', V, FS);
end;

function JointUnit(K: TAIRobotJointKind): string;
begin
  if K = jkRevolute then Result := SuiteTr('graus') else Result := 'mm';
end;

{ ---------------- construcao ---------------- }

function TMultiArmForm.Btn(AParent: TWinControl; const AText: string; X, Y, W: Integer;
  AIcon: TSuiteIconKind; AHandler: TNotifyEvent): TSuiteButton;
begin
  Result := TSuiteButton.Create(Self);
  Result.Parent := AParent;
  Result.SetBounds(X, Y, W, 34);
  Result.Caption := AText;
  Result.SetLook(sbsSoft, clSuitePrimary, AIcon);
  Result.OnClick := AHandler;
end;

function TMultiArmForm.Lbl(AParent: TWinControl; const AText: string; X, Y, W, H: Integer): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := AParent;
  Result.AutoSize := False;
  Result.SetBounds(X, Y, W, H);
  Result.WordWrap := True;
  Result.Caption := AText;
  Result.Font.Color := clSuiteMuted;
end;

function TMultiArmForm.Title(AParent: TWinControl; const AText: string; Y: Integer): TLabel;
begin
  Result := Lbl(AParent, AText, 16, Y, 290, 20);
  Result.Font.Style := [fsBold];
  Result.Font.Color := clSuiteText;
end;

function TMultiArmForm.Field(AParent: TWinControl; const ACaption, AValue: string; Y: Integer): TEdit;
begin
  Lbl(AParent, ACaption, 16, Y, 290, 18);
  Result := TEdit.Create(Self);
  Result.Parent := AParent;
  Result.SetBounds(16, Y + 20, 290, 28);
  Result.Text := AValue;
end;

function TMultiArmForm.Combo(AParent: TWinControl; const ACaption: string; Y: Integer): TComboBox;
begin
  Lbl(AParent, ACaption, 16, Y, 290, 18);
  Result := TComboBox.Create(Self);
  Result.Parent := AParent;
  Result.SetBounds(16, Y + 20, 290, 30);
  Result.Style := csDropDownList;
end;

constructor TMultiArmForm.Create(AOwner: TComponent);
var
  Sidebar, Work, Bar: TPanel;
  Page: TTabSheet;
  Scroll: TScrollBox;
  I: Integer;
begin
  inherited CreateNew(AOwner, 1);
  Caption := 'MultiArm • MultiSuite';
  Width := 1280; Height := 860;
  Constraints.MinWidth := 1060; Constraints.MinHeight := 680;
  Position := poScreenCenter;
  Font.Name := SUITE_FONT; Font.Size := 10;
  Color := clSuiteSurface;
  KeyPreview := True;
  OnKeyDown := @FormKey;
  OnCloseQuery := @FormCloseQueryUI;
  FUpdating := True;
  FCatalogIndex := -1;
  FProg := TMAProgram.Create;
  FTrackReader := TDoctorTrackReader.Create;
  FLib := TMAProtocolLibrary.Create;
  LoadProtocols;

  Header := TSuiteHeader.Create(Self);
  Header.OnLangChange := @LangChanged;
  Header.Parent := Self; Header.Align := alTop; Header.Height := 72;
  Header.Setup('MultiArm', 'Automacao com bracos roboticos  /  MultiSuite', sikArm);
  AboutButton := TSuiteButton.Create(Self);
  AboutButton.Parent := Header;
  AboutButton.Align := alRight;
  AboutButton.Width := 92;
  AboutButton.BorderSpacing.Top := 16;
  AboutButton.BorderSpacing.Bottom := 16;
  AboutButton.BorderSpacing.Right := 6;
  AboutButton.Caption := 'Sobre';
  AboutButton.SetLook(sbsSoft, clSuitePrimary, sikSearch);
  AboutButton.OnClick := @AboutClick;

  BuildMainMenu;
  BuildFooter;

  Sidebar := TPanel.Create(Self);
  Sidebar.Parent := Self; Sidebar.Align := alLeft; Sidebar.Width := 214;
  Sidebar.BevelOuter := bvNone; Sidebar.Color := clSuiteCard;
  BuildSidebar(Sidebar);

  Pages := TPageControl.Create(Self);
  Pages.Parent := Self; Pages.Align := alRight; Pages.Width := 336;
  Pages.ShowTabs := False;
  for I := 0 to MA_STEP_COUNT - 1 do
  begin
    Page := TTabSheet.Create(Self);
    Page.PageControl := Pages;
    Page.Caption := MA_STEPS[I];
    Scroll := TScrollBox.Create(Self);
    Scroll.Parent := Page; Scroll.Align := alClient;
    Scroll.BorderStyle := bsNone; Scroll.Color := clSuiteCard;
    Scroll.HorzScrollBar.Visible := False;
    Scroll.VertScrollBar.Tracking := True;
    Lbl(Scroll, MA_STEPS[I], 16, 16, 260, 30).Font.Style := [fsBold];
    case I of
      PAGE_ROBOT: BuildRobotPage(Scroll);
      PAGE_CONN: BuildConnPage(Scroll);
      PAGE_MANUAL: BuildManualPage(Scroll);
      PAGE_SEQ: BuildSeqPage(Scroll);
      PAGE_SCRIPT: BuildScriptPage(Scroll);
      PAGE_VISION: BuildVisionPage(Scroll);
    end;
  end;

  Work := TPanel.Create(Self);
  Work.Parent := Self; Work.Align := alClient;
  Work.BevelOuter := bvNone; Work.Color := clSuiteSurface;
  Bar := TPanel.Create(Self);
  Bar.Parent := Work; Bar.Align := alTop; Bar.Height := 52;
  Bar.BevelOuter := bvNone; Bar.Color := clSuiteSurface;
  BuildBar(Bar);
  LogMemo := TMemo.Create(Self);
  LogMemo.Parent := Work; LogMemo.Align := alBottom; LogMemo.Height := 112;
  LogMemo.ReadOnly := True; LogMemo.ScrollBars := ssVertical;
  LogMemo.BorderSpacing.Around := 8;
  LogMemo.Color := clSuiteCard; LogMemo.Font.Color := clSuiteText;
  LogMemo.Font.Size := 9;
  View := TMAArmView.Create(Self);
  View.Parent := Work; View.Align := alClient;
  View.OnArmDrag := @ViewArmDrag;
  View.OnArmTarget := @ViewArmTarget;
  View.BorderSpacing.Left := 8; View.BorderSpacing.Right := 8;
  CamView := TMACameraView.Create(Self);
  CamView.Parent := Work; CamView.Align := alClient;
  CamView.BorderSpacing.Left := 8; CamView.BorderSpacing.Right := 8;
  CamView.Visible := False;
  CamView.OnCalibrationClick := @CamViewCalClick;
  CamView.OnArmClick := @ArmCalPoint;
  CamView.OnAreaDrawn := @CamViewAreaDrawn;
  FArmCal := TMAServoCalibrator.Create;
  FCamLiveImg := TAIVisionImage.Create(0, 0);
  CamView.OnObjectSelected := @CamViewObjSelected;
  CamView.OnToolError := @CamViewToolError;

  Timer := TTimer.Create(Self);
  Timer.Interval := 40;
  Timer.OnTimer := @TimerTick;

  OnResize := @FormResizeUI;
  OnShow := @FormShowUI;

  MACameraFactory := @AppSharedCameraFactory;
  FVisionStore := TMAVisionStore.Create;
  FGuard := TMAMotionGuard.Create;
  FGuard.OnTrip := @GuardTripped;
  FJoystick := TAIJoystick.Create(nil);
  FJoyDevIds := TStringList.Create;
  FJoySettings := DefaultMAJoystickSettings;
  FJoyControl := TMAJoystickControl.Create;
  FJoyControl.OnMoveJoints := @JoyMoveJoints;
  FJoyControl.OnGripper := @JoyGripper;
  FJoyControl.OnRecordPose := @JoyRecordPose;
  FJoyControl.OnStop := @JoyStop;
  CamView.Store := FVisionStore;
  LoadVisionStoreAtStartup;
  FillDialectBoxes;
  CreateDriver(MA_DRIVER_DOCTOR);
  FIdeServer := TMAIdeServer.Create(FDriver, FProg.Profile.ModelName);
  FIdeServer.OnRequestApproval := @IdeApproval;
  FIdeServer.OnStopRequested := @IdeStopRequested;
  FIdeServer.OnMayResume := @GuardAllowsMotion;
  FIdeServer.OnIdeIdle := @IdeIdle;
  FIdeServer.OnCheckBusy := @IdeCheckBusy;
  FIdeServer.OnGetNames := @IdeGetNames;
  FIdeServer.OnLog := @RunnerLog;
  RefreshVisionCombos;
  FUpdating := False;
  MultiArmAudit.SetLogFile(SuiteConfigDir + 'auditarm.log');
  SelectCatalog(0);
  FProg.Modified := False;
  Log(Format('MultiArm %s. %s', [MA_APP_VERSION, SuiteTr('Robo desconectado e desabilitado. Equipamento na etapa 2 Conexao; ' +
    'para ensaiar sem equipamento, marque Simulacao na lateral.')]));
  ShowStep(PAGE_ROBOT);
  UpdateHeader;
  LoadSettings;
  MultiArmAudit.Write(acSystem, 'INICIO', 'MultiArm ' + MA_APP_VERSION);
  Timer.Enabled := True;
end;

destructor TMultiArmForm.Destroy;
begin
  MultiArmAudit.Write(acSystem, 'ENCERRAMENTO', '');
  if Timer <> nil then Timer.Enabled := False;
  if FIdeServer <> nil then
  begin
    FIdeServer.StopServer;
    while FIdeServer.Busy do
    begin
      Application.ProcessMessages;
      Sleep(5);
    end;
  end;
  if FPascalRunner <> nil then FPascalRunner.Stop;
  FreeAndNil(FCalForm);
  FreeAndNil(FLiveForm);
  if FCamLiveOwned then FreeAndNil(FCamLive);
  FreeAndNil(FCamLiveImg);
  FreeAndNil(FArmCal);
  FreeAndNil(FPascalRunner);
  FreeAndNil(FIdeServer);
  FreeAndNil(FJoyControl);
  FreeAndNil(FJoystick);
  FreeAndNil(FJoyDevIds);
  FreeAndNil(FGuard);
  FreeAndNil(FVisionStore);
  FreeAndNil(FRunner);
  if FDriver <> nil then
  begin
    FDriver.OnStateChange := nil; FDriver.OnFault := nil; FDriver.OnCommand := nil;
    if FDriver.State <> rdsDisconnected then FDriver.Disconnect;
    FreeAndNil(FDriver);
  end;
  FProg.Free;
  FTrackReader.Free;
  FLib.Free;
  inherited Destroy;
end;

procedure TMultiArmForm.BuildMainMenu;

  function Item(AParent: TMenuItem; const ACaption: string; AClick: TNotifyEvent;
    AShortCut: TShortCut = 0): TMenuItem;
  begin
    Result := TMenuItem.Create(MainMenuBar);
    Result.Caption := ACaption;
    Result.OnClick := AClick;
    Result.ShortCut := AShortCut;
    AParent.Add(Result);
  end;

begin
  MainMenuBar := TMainMenu.Create(Self);
  Menu := MainMenuBar;

  MenuFile := Item(MainMenuBar.Items, SuiteTr('Arquivo'), nil);
  Item(MenuFile, SuiteTr('Abrir...'), @OpenClick, ShortCut(VK_O, [ssCtrl]));
  Item(MenuFile, SuiteTr('Salvar'), @SaveClick, ShortCut(VK_S, [ssCtrl]));
  Item(MenuFile, SuiteTr('Salvar como...'), @SaveAsClick, ShortCut(VK_S, [ssCtrl, ssShift]));

  MenuSettings := Item(MainMenuBar.Items, SuiteTr('Configuracoes'), nil);
  Item(MenuSettings, SuiteTr('Parametros...'), @SettingsMenuClick);
  Item(MenuSettings, SuiteTr('Calibrar servos pela camera...'), @ServoCalClick);
  Item(MenuSettings, SuiteTr('Camera ao vivo e gravacao...'), @LiveClick);
  MenuDevice := Item(MenuSettings, SuiteTr('Dispositivo'), nil);
  MenuWebcam := Item(MenuDevice, SuiteTr('Webcam'), nil);
  MenuKinect := Item(MenuDevice, SuiteTr('Kinect'), nil);
  Item(MenuDevice, SuiteTr('Arquivo de imagem...'), @MenuSelectFileCamClick);
  Item(MenuDevice, '-', nil);
  Item(MenuDevice, SuiteTr('Atualizar dispositivos'), @MenuRefreshDevicesClick);
  Item(MenuSettings, SuiteTr('Editor de comandos...'), @EditCommandsClick);
  Item(MenuSettings, SuiteTr('Auditoria (auditarm.log)...'), @AuditMenuClick);

  MenuAbout := Item(MainMenuBar.Items, SuiteTr('Sobre'), @AboutClick);
  Item(MainMenuBar.Items, SuiteTr('Sair'), @ExitMenuClick, ShortCut(VK_F4, [ssAlt]));
end;

procedure TMultiArmForm.BuildSidebar(S: TPanel);
var I: Integer;
begin
  for I := 0 to MA_STEP_COUNT - 1 do
  begin
    Nav[I] := Btn(S, MA_STEPS[I], 12, 16 + I * 44, 190, MA_STEP_ICONS[I], @NavClick);
    Nav[I].Tag := I;
  end;
  Btn(S, 'Novo', 12, 290, 92, sikNew, @NewClick);
  Btn(S, 'Abrir', 110, 290, 92, sikFolder, @OpenClick);
  Btn(S, 'Salvar', 12, 330, 114, sikSave, @SaveClick);
  with Btn(S, 'Demo', 132, 330, 70, sikWand, @DemoClick) do
  begin
    Hint := 'Sequencia de exemplo: pegar e colocar com o braco Doctor (simulacao)';
    ShowHint := True;
  end;
  { simulacao: modo de ensaio separado da lista de equipamentos }
  SimBox := TCheckBox.Create(Self);
  SimBox.Parent := S; SimBox.SetBounds(14, 374, 190, 24);
  SimBox.Caption := 'Simulacao (sem equipamento)';
  SimBox.Hint := 'Ensaia na vista sem enviar nada ao braco. Desmarque para usar o equipamento da etapa Conexao.';
  SimBox.ShowHint := True;
  SimBox.OnChange := @SimChange;
  Lbl(S, 'SEQUENCIA', 16, 410, 180, 20).Font.Style := [fsBold];
  StepList := TListBox.Create(Self);
  StepList.Parent := S;
  StepList.SetBounds(12, 434, 190, 170);
  StepList.Anchors := [akLeft, akTop, akRight, akBottom];
  StepList.OnClick := @StepListClick;
  StepList.OnDblClick := @StepListDblClick;
  GuardSideLbl := Lbl(S, 'Vigia: vigia desligada', 16, 586, 184, 22);
  GuardSideLbl.Align := alBottom;
  GuardSideLbl.BorderSpacing.Left := 12;
  GuardSideLbl.BorderSpacing.Right := 12;
  SideInfo := Lbl(S, '', 16, 610, 184, 64);
  SideInfo.Align := alBottom;
  SideInfo.BorderSpacing.Around := 12;
end;

procedure TMultiArmForm.BuildFooter;
begin
  FooterPanel := TPanel.Create(Self);
  FooterPanel.Parent := Self; FooterPanel.Align := alBottom; FooterPanel.Height := 66;
  FooterPanel.BevelOuter := bvNone; FooterPanel.Color := clSuiteCard;
  StateBadge := TSuiteBadge.Create(Self);
  StateBadge.Parent := FooterPanel; StateBadge.SetBounds(18, 17, 170, 32);
  StateBadge.Caption := 'desconectado'; StateBadge.DotColor := clSuiteNeutral;
  Status := Lbl(FooterPanel, 'Escolha o robo, conecte o driver de teste e ensine a sequencia.', 202, 8, 420, 26);
  Status.Font.Color := clSuiteText;
  Detail := Lbl(FooterPanel, '', 202, 36, 420, 22);
  ValidateButton := Btn(FooterPanel, 'Validar', 0, 15, 120, sikTests, @ValidateClick);
  EnableButton := Btn(FooterPanel, 'Habilitar', 0, 15, 140, sikUnlock, @EnableToggleClick);
  StopButton := Btn(FooterPanel, 'PARAR (Esc)', 0, 15, 150, sikStop, @StopClick);
  StopButton.SetLook(sbsSolid, clSuiteDanger, sikStop);
  StopButton.Hint := 'Para o robo e a sequencia. Nao substitui a parada de emergencia fisica do equipamento.';
  StopButton.ShowHint := True;
end;

procedure TMultiArmForm.BuildBar(B: TPanel);
var Bt: TSuiteButton;
begin
  Bt := Btn(B, '3D', 8, 9, 52, sikEye, @ViewPresetClick); Bt.Tag := Ord(mvp3D);
  Bt := Btn(B, 'Frente', 64, 9, 74, sikArrowUp, @ViewPresetClick); Bt.Tag := Ord(mvpFront);
  Bt := Btn(B, 'Lado', 142, 9, 68, sikArrowRight, @ViewPresetClick); Bt.Tag := Ord(mvpSide);
  Bt := Btn(B, 'Topo', 214, 9, 68, sikArrowDown, @ViewPresetClick); Bt.Tag := Ord(mvpTop);
  Btn(B, 'Ajustar', 286, 9, 106, sikFit, @FitClick);
  Btn(B, '', 396, 9, 32, sikZoomIn, @ZoomInClick).Hint := 'Ampliar';
  Btn(B, '', 430, 9, 32, sikZoomOut, @ZoomOutClick).Hint := 'Reduzir';
  ShowTargetBox := TCheckBox.Create(Self);
  ShowTargetBox.Parent := B; ShowTargetBox.SetBounds(468, 14, 112, 24);
  ShowTargetBox.Caption := 'Mostrar alvo'; ShowTargetBox.Checked := True;
  ShowTargetBox.OnChange := @ShowTargetChange;
  CamViewToggleBtn := Btn(B, 'Vista: Camera', 584, 9, 144, sikEye, @CamViewToggleClick);
end;

procedure TMultiArmForm.BuildRobotPage(S: TScrollBox);
var I: Integer; E: TMACatalogEntry;
begin
  CatalogBox := Combo(S, 'Robo do catalogo', 52);
  for I := 0 to CatalogCount - 1 do
  begin
    E := CatalogEntry(I);
    if E.HasProfile then CatalogBox.Items.Add(E.Title)
    else CatalogBox.Items.Add(E.Title + ' (somente descricao)');
  end;
  CatalogBox.OnChange := @CatalogChange;
  RobotInfo := Lbl(S, '', 16, 108, 290, 420);
  RobotInfo.Font.Color := clSuiteText;
  Title(S, 'ESTEIRA', 536);
  Lbl(S, 'Eixo linear sob o braco (carro do modulo de transporte). Nem todo braco tem.',
    16, 558, 290, 38);
  TrackBox := TCheckBox.Create(Self);
  TrackBox.Parent := S; TrackBox.SetBounds(16, 598, 290, 24);
  TrackBox.Caption := 'Braco sobre esteira';
  TrackLenEdit := Field(S, 'Curso da esteira (mm)', '500', 626);
  Btn(S, 'Aplicar esteira', 16, 682, 290, sikTarget, @TrackApplyClick).SetLook(sbsSolid, clSuitePrimary, sikTarget);
  Title(S, 'CURSO PELO FIRMWARE DOCTOR', 734);
  Lbl(S, 'O firmware conta os passos de um fim de curso ao outro (CALIBRACAO / POSFIMSERVA). ' +
    'Deixe mm por passo vazio para calcular pelo curso medido; preenchido, calcula o curso.', 16, 756, 290, 74);
  FwPortBox := Combo(S, 'Porta serial (9600)', 832);
  FwPortBox.Style := csDropDown;
  FwPortBox.Width := 196;
  Btn(S, '', 218, 852, 42, sikRedo, @FwPortsClick).Hint := 'Procurar portas';
  Btn(S, '', 264, 852, 42, sikSearch, @DetectDoctorClick).Hint := 'Detectar porta do Doctor (9600 bps)';
  FwMmStepEdit := Field(S, 'mm por passo (vazio = calcular)', '', 890);
  FwReadButton := Btn(S, 'Ler curso', 16, 948, 290, sikImport, @FwReadClick);
  FwReadButton.Hint := 'Pede POSFIMSERVA. Abrir a porta pode reiniciar a placa e levar o carro ao inicio.';
  FwReadButton.ShowHint := True;
  FwCalibrateButton := Btn(S, 'Calibrar e ler', 16, 988, 290, sikPulse, @FwCalibrateClick);
  FwCalibrateButton.SetLook(sbsSoft, clSuiteWarning, sikPulse);
  FwCalibrateButton.Hint := 'Envia CALIBRACAO: o carro vai ate os dois fins de curso. Depois le POSFIMSERVA.';
  FwCalibrateButton.ShowHint := True;
  FwResultLbl := Lbl(S, '', 16, 1028, 290, 58);
  FwResultLbl.Font.Color := clSuiteText;
  Title(S, 'PERFIL', 1092);
  Btn(S, 'Importar perfil...', 16, 1118, 290, sikImport, @ImportProfileClick).Hint :=
    'Perfil JSON CHATGPT.RobotProfile (juntas, limites, garra, comunicacao)';
  Btn(S, 'Importar TAI_Arm_robot...', 16, 1158, 290, sikImport, @ImportArmClick).Hint :=
    'JSON do componente TAI_Arm_robot (biblioteca CHATGPT); a geometria e conferida e avisada';
  Btn(S, 'Exportar perfil...', 16, 1198, 290, sikExport, @ExportProfileClick);
  Lbl(S, 'Trocar o robo ou a esteira exige o driver desconectado. O perfil fica gravado dentro da sequencia (.marm).',
    16, 1202, 290, 60);
end;

procedure TMultiArmForm.BuildConnPage(S: TScrollBox);
begin
  DriverBox := Combo(S, 'Equipamento (driver)', 52);
  DriverBox.OnChange := @DriverChange;
  DriverInfo := Lbl(S, '', 16, 106, 290, 40);
  PortBox := Combo(S, 'Porta serial', 150);
  PortBox.Style := csDropDown;
  PortBox.Width := 196;
  Btn(S, '', 218, 170, 42, sikRedo, @PortsRefreshClick).Hint := 'Procurar portas';
  Btn(S, '', 264, 170, 42, sikSearch, @DetectDoctorClick).Hint := 'Detectar porta do Doctor (9600 bps)';
  DialectLbl := Lbl(S, 'Protocolo do braco (tradutor)', 16, 206, 290, 18);
  DialectBox := TComboBox.Create(Self);
  DialectBox.Parent := S; DialectBox.SetBounds(16, 226, 290, 30);
  DialectBox.Style := csDropDownList;
  DialectBox.OnChange := @DialectBoxChange;
  Btn(S, 'Editor de comandos...', 16, 264, 290, sikTerminal, @EditCommandsClick);
  Title(S, 'SEGURANCA', 314);
  Lbl(S, 'O braco se move de verdade. Habilitar pede a confirmacao do operador, que vale ate ' +
    'desconectar. Para ensaiar sem equipamento, marque Simulacao na lateral.', 16, 336, 290, 74);
  PhysicalBox := TCheckBox.Create(Self);
  PhysicalBox.Parent := S; PhysicalBox.SetBounds(16, 410, 290, 24);
  PhysicalBox.Caption := 'Movimento fisico autorizado';
  PhysicalBox.Enabled := False;
  PhysicalBox.Hint := 'Marcado quando o operador confirma ao habilitar; desconectar revoga';
  PhysicalBox.ShowHint := True;
  Title(S, 'LIGACAO', 446);
  ConnectButton := Btn(S, 'Conectar', 16, 470, 140, sikPlug, @ConnectClick);
  DisconnectButton := Btn(S, 'Desconectar', 166, 470, 140, sikPower, @DisconnectClick);
  EnableButton2 := Btn(S, 'Habilitar', 16, 510, 140, sikUnlock, @EnableClick);
  DisableButton := Btn(S, 'Desabilitar', 166, 510, 140, sikStop, @DisableClick);
  ResetButton := Btn(S, 'Reconhecer falha', 16, 550, 290, sikFlag, @ResetClick);
  ResetButton.Hint := 'Limpa a falha; o robo volta desabilitado e precisa ser habilitado de novo';
  ResetButton.ShowHint := True;
  LinkLossButton := Btn(S, 'Simular perda de comunicacao', 16, 590, 290, sikPulse, @LinkLossClick);
  LinkLossButton.Hint := 'Somente na simulacao: confere que a sequencia para em seguranca';
  LinkLossButton.ShowHint := True;
  Title(S, 'TELEMETRIA', 640);
  TelemetryLbl := Lbl(S, '', 16, 664, 290, 260);
  TelemetryLbl.Font.Color := clSuiteText;
end;

procedure TMultiArmForm.BuildManualPage(S: TScrollBox);
var B: TSuiteButton; I: Integer;
begin
  ManualScroll := S;
  Lbl(S, 'Ajuste as juntas ou arraste o braco no desenho. "Mover para o alvo" envia; "Mover ao soltar" envia a cada ajuste.',
    16, 48, 290, 58);
  JointsHost := TPanel.Create(Self);
  JointsHost.Parent := S; JointsHost.BevelOuter := bvNone;
  JointsHost.Color := clSuiteCard; JointsHost.SetBounds(0, 108, 320, 10);
  ManualRest := TPanel.Create(Self);
  ManualRest.Parent := S; ManualRest.BevelOuter := bvNone;
  ManualRest.Color := clSuiteCard; ManualRest.SetBounds(0, 120, 320, 930);

  SpeedLbl := Lbl(ManualRest, 'Velocidade 50%', 16, 0, 290, 18);
  SpeedBar := TTrackBar.Create(Self);
  SpeedBar.Parent := ManualRest; SpeedBar.SetBounds(12, 20, 298, 30);
  SpeedBar.Min := 5; SpeedBar.Max := 100; SpeedBar.Position := 50; SpeedBar.TickStyle := tsNone;
  SpeedBar.OnChange := @SpeedBarChange;
  GripLbl := Lbl(ManualRest, 'Garra', 16, 56, 290, 18);
  GripBar := TTrackBar.Create(Self);
  GripBar.Parent := ManualRest; GripBar.SetBounds(12, 76, 298, 30);
  GripBar.TickStyle := tsNone;
  GripBar.OnChange := @GripBarChange;
  LiveBox := TCheckBox.Create(Self);
  LiveBox.Parent := ManualRest; LiveBox.SetBounds(16, 112, 290, 24);
  LiveBox.Caption := 'Mover ao soltar (jog)';
  B := Btn(ManualRest, 'Mover para o alvo', 16, 144, 290, sikPlay, @MoveClick);
  MoveButton := B;
  B.SetLook(sbsSolid, clSuitePrimary, sikPlay);
  Btn(ManualRest, 'Inicio', 16, 184, 92, sikHome, @HomeClick).Hint := 'Alvo na posicao inicial do perfil';
  Btn(ManualRest, 'Pose', 114, 184, 92, sikCopy, @CopyPoseClick).Hint := 'Alvo = pose atual do robo';
  Btn(ManualRest, 'Garra', 212, 184, 94, sikSend, @GripperClick).Hint := 'Envia o curso da garra';
  Title(ManualRest, 'ENSINAR', 236);
  Lbl(ManualRest, 'Grava depois do passo selecionado. Com o robo conectado grava a pose do robo; desconectado, a pose alvo.',
    16, 258, 290, 58);
  Btn(ManualRest, 'Gravar posicao', 16, 318, 290, sikFlag, @RecordPoseClick).SetLook(sbsSolid, clSuiteSuccess, sikFlag);
  Btn(ManualRest, 'Gravar garra', 16, 358, 140, sikSend, @RecordGripClick);
  Btn(ManualRest, 'Gravar espera', 166, 358, 140, sikPause, @RecordWaitClick);

  Title(ManualRest, 'JOYSTICK', 406);
  JoyEnabledBox := TCheckBox.Create(Self);
  JoyEnabledBox.Parent := ManualRest; JoyEnabledBox.SetBounds(16, 430, 290, 24);
  JoyEnabledBox.Caption := 'Usar joystick na etapa Manual';
  JoyEnabledBox.OnChange := @JoyParamChange;

  JoyDevBox := Combo(ManualRest, 'Dispositivo', 458);
  JoyDevBox.Width := 200;
  JoyDevBox.OnChange := @JoyParamChange;
  Btn(ManualRest, 'Atualizar', 222, 476, 84, sikPlug, @JoyRefreshClick);

  JoyJointBox := Combo(ManualRest, 'Junta para mapear', 514);
  JoyJointBox.OnChange := @JoyJointChange;
  JoyAxisBox := Combo(ManualRest, 'Eixo da junta', 570);
  JoyAxisBox.Items.Add('Nenhum');
  for I := 0 to AIJoystickAxes - 1 do
    JoyAxisBox.Items.Add(MAJoystickAxisName(I));
  JoyAxisBox.OnChange := @JoyParamChange;

  JoyInvertBox := TCheckBox.Create(Self);
  JoyInvertBox.Parent := ManualRest; JoyInvertBox.SetBounds(16, 628, 290, 24);
  JoyInvertBox.Caption := 'Inverter eixo da junta';
  JoyInvertBox.OnChange := @JoyParamChange;

  JoySafetyBox := Combo(ManualRest, 'Botao de seguranca (obrig.)', 654);
  JoyGripOpenBox := Combo(ManualRest, 'Botao abrir garra', 710);
  JoyGripCloseBox := Combo(ManualRest, 'Botao fechar garra', 766);
  JoyRecBox := Combo(ManualRest, 'Botao gravar posicao', 822);

  for I := 0 to AIJoystickControls do
  begin
    if I > 0 then JoySafetyBox.Items.AddObject(MAJoystickButtonName(I), TObject(PtrInt(I)));
    JoyGripOpenBox.Items.AddObject(MAJoystickButtonName(I), TObject(PtrInt(I)));
    JoyGripCloseBox.Items.AddObject(MAJoystickButtonName(I), TObject(PtrInt(I)));
    JoyRecBox.Items.AddObject(MAJoystickButtonName(I), TObject(PtrInt(I)));
  end;
  JoySafetyBox.OnChange := @JoyParamChange;
  JoyGripOpenBox.OnChange := @JoyParamChange;
  JoyGripCloseBox.OnChange := @JoyParamChange;
  JoyRecBox.OnChange := @JoyParamChange;

  JoyStatusLbl := Lbl(ManualRest, 'Joystick desativado', 16, 880, 290, 36);
end;

procedure TMultiArmForm.BuildSeqPage(S: TScrollBox);
begin
  ProgNameEdit := Field(S, 'Nome da sequencia', '', 52);
  ProgNameEdit.OnChange := @ProgNameChange;
  Title(S, 'PASSO SELECIONADO', 112);
  StepKindLbl := Lbl(S, 'Nenhum passo selecionado.', 16, 134, 290, 20);
  StepNameEdit := Field(S, 'Nome do passo', '', 158);
  StepSpeedEdit := Field(S, 'Velocidade (% da maxima de cada junta)', '50', 214);
  StepGripEdit := Field(S, 'Garra (curso)', '0', 270);
  StepWaitEdit := Field(S, 'Espera (ms)', '500', 326);
  StepBreakBox := TCheckBox.Create(Self);
  StepBreakBox.Parent := S; StepBreakBox.SetBounds(16, 380, 290, 24);
  StepBreakBox.Caption := 'Ponto de parada antes deste passo';
  StepBreakBox.OnChange := @StepBreakChange;
  StepJointsLbl := Lbl(S, '', 16, 408, 290, 40);
  Btn(S, 'Aplicar', 16, 448, 290, sikTarget, @StepApplyClick).SetLook(sbsSolid, clSuitePrimary, sikTarget);
  Btn(S, 'Usar alvo', 16, 488, 140, sikFlag, @StepUseTargetClick).Hint := 'Substitui as juntas do passo pela pose alvo';
  Btn(S, 'Ver no alvo', 166, 488, 140, sikEye, @StepShowClick).Hint := 'Leva o alvo para as juntas do passo (sem mover o robo)';
  Btn(S, 'Subir', 16, 528, 92, sikArrowUp, @StepUpClick);
  Btn(S, 'Descer', 114, 528, 92, sikArrowDown, @StepDownClick);
  Btn(S, 'Duplicar', 212, 528, 94, sikCopy, @StepDuplicateClick);
  Btn(S, 'Excluir passo', 16, 568, 290, sikTrash, @StepDeleteClick);
  SeqUndoBtn := Btn(S, 'Desfazer', 16, 608, 140, sikUndo, @SeqUndoClick);
  SeqRedoBtn := Btn(S, 'Refazer', 166, 608, 140, sikRedo, @SeqRedoClick);
  Title(S, 'EXECUCAO', 656);
  CyclesEdit := Field(S, 'Repeticoes', '1', 678);
  RunButton := Btn(S, 'Executar', 16, 736, 140, sikPlay, @RunClick);
  RunButton.SetLook(sbsSolid, clSuiteSuccess, sikPlay);
  StepButton := Btn(S, 'Passo a passo', 166, 736, 140, sikArrowRight, @StepRunClick);
  PauseButton := Btn(S, 'Pausar', 16, 776, 92, sikPause, @PauseClick);
  ContinueButton := Btn(S, 'Seguir', 114, 776, 92, sikPlay, @ContinueClick);
  HaltButton := Btn(S, 'Parar', 212, 776, 94, sikStop, @HaltClick);
  RunLbl := Lbl(S, 'A execucao comeca no passo selecionado. Toda a sequencia e validada antes do primeiro movimento.',
    16, 820, 290, 74);
end;

procedure TMultiArmForm.BuildScriptPage(S: TScrollBox);

  function Mono(Y, H: Integer; AReadOnly: Boolean): TMemo;
  begin
    Result := TMemo.Create(Self);
    Result.Parent := S; Result.SetBounds(16, Y, 290, H);
    Result.ReadOnly := AReadOnly; Result.ScrollBars := ssBoth; Result.WordWrap := False;
    Result.Font.Name := {$IFDEF WINDOWS}'Consolas'{$ELSE}'monospace'{$ENDIF};
    Result.Font.Size := 9;
  end;

begin
  Lbl(S, 'Padrao MultiArm com a sintaxe do Doctor (MOVESERVO=eixo,angulo; 90 = centro) e os seus comandos.',
    16, 48, 290, 58);
  ScriptEdit := Mono(110, 250, False);
  ScriptEdit.OnChange := @ScriptEditChanged;
  Btn(S, 'Da sequencia', 16, 370, 140, sikImport, @ScriptFromSeqClick).Hint :=
    'Escreve a sequencia da etapa 4 como script';
  Btn(S, 'Para a sequencia', 166, 370, 140, sikExport, @ScriptToSeqClick).Hint :=
    'Converte o script em passos da sequencia (validados antes de executar)';
  Btn(S, 'Abrir...', 16, 410, 140, sikFolder, @ScriptOpenClick);
  Btn(S, 'Salvar...', 166, 410, 140, sikSave, @ScriptSaveClick);
  Btn(S, 'Exemplos...', 16, 450, 290, sikFolder, @ScriptSamplesClick);
  Title(S, 'PROGRAMA (.MPAS)', 494);
  PascalCheckBtn := Btn(S, 'Conferir', 16, 518, 140, sikFlag, @PascalCheckClick);
  PascalRunBtn := Btn(S, 'Executar', 166, 518, 140, sikPlay, @PascalRunClick);
  PascalRunBtn.SetLook(sbsSolid, clSuiteSuccess, sikPlay);
  PascalPauseBtn := Btn(S, 'Pausar', 16, 558, 290, sikPause, @PascalPauseClick);
  ScriptLineLbl := Lbl(S, 'Linha: -  |  parado', 16, 598, 290, 22);
  Title(S, 'TRADUZIR PARA O PROTOCOLO', 630);
  TransDialectBox := TComboBox.Create(Self);
  TransDialectBox.Parent := S; TransDialectBox.SetBounds(16, 654, 290, 30);
  TransDialectBox.Style := csDropDownList;
  Btn(S, 'Traduzir', 16, 694, 140, sikRedo, @ScriptTranslateClick);
  Btn(S, 'Copiar', 166, 694, 140, sikCopy, @ScriptTransCopyClick);
  TransMemo := Mono(736, 150, True);
  Btn(S, 'Editor de comandos...', 16, 896, 290, sikTerminal, @EditCommandsClick)
    .SetLook(sbsSolid, clSuitePrimary, sikTerminal);
  Title(S, 'PREVIA PASCAL', 942);
  ScriptMemo := Mono(966, 110, True);
  Btn(S, 'Copiar previa Pascal', 16, 1084, 290, sikCopy, @ScriptCopyClick);
  IdeButton := Btn(S, 'Ligar IDE (MNote2)', 16, 1128, 290, sikTerminal, @IdeToggleClick);
  EditInMNoteButton := Btn(S, 'Editar no MNote2', 16, 1170, 290, sikTerminal, @EditInMNoteClick);
end;

procedure TMultiArmForm.BuildVisionPage(S: TScrollBox);
begin
  Title(S, '1. CAMERAS', 50);
  CamBox := Combo(S, 'Camera cadastrada', 74);
  CamBox.OnChange := @CamBoxChange;
  CamNameEdit := Field(S, 'Nome da camera', 'cam_mesa', 132);
  CamKindBox := Combo(S, 'Tipo (arquivo, webcam, Kinect)', 188);
  CamKindBox.Items.Add('Arquivo');
  CamKindBox.Items.Add('Webcam');
  CamKindBox.Items.Add('Kinect');
  CamKindBox.ItemIndex := 0;
  CamKindBox.OnChange := @CamKindChange;
  CamSourceLbl := Lbl(S, 'Arquivo de imagem ou indice (0, 1...)', 16, 246, 290, 18);
  CamSourceEdit := TEdit.Create(Self);
  CamSourceEdit.Parent := S;
  CamSourceEdit.SetBounds(16, 266, 290, 28);
  CamDeviceBox := TComboBox.Create(Self);
  CamDeviceBox.Parent := S;
  CamDeviceBox.SetBounds(16, 266, 290, 30);
  CamDeviceBox.Style := csDropDownList;
  CamDeviceBox.Visible := False;
  CamDeviceBox.OnChange := @CamDeviceChange;
  CamBrowseBtn := Btn(S, 'Procurar...', 16, 302, 140, sikFolder, @CamBrowseClick);
  Btn(S, 'Salvar', 166, 302, 140, sikSave, @VisionSaveCamClick);
  Btn(S, 'Capturar', 166, 342, 140, sikImage, @VisionCaptureClick);
  CamLiveBtn := Btn(S, 'Ver ao vivo', 16, 342, 140, sikEye, @CamLiveClick);
  CamLiveBtn.SetLook(sbsSolid, clSuitePrimary, sikEye);

  Title(S, '2. CALIBRAR O BRACO', 390);
  Lbl(S, 'Camera nivelada e de lado para o braco. Clique nos eixos do braco e na ponta da garra; Calcular ajusta os angulos do programa.',
    16, 412, 290, 54);
  Btn(S, 'Marcar no braco', 16, 470, 290, sikTarget, @ArmCalMarkClick).SetLook(sbsSolid, clSuitePrimary, sikTarget);
  Btn(S, 'Calcular', 16, 510, 140, sikFlag, @ArmCalSolveClick);
  Btn(S, 'Limpar', 166, 510, 140, sikTrash, @ArmCalClearClick);
  Btn(S, 'Remover calibracao do braco', 16, 550, 290, sikUndo, @ArmCalRemoveClick);
  ArmCalLbl := Lbl(S, '', 16, 584, 290, 40);

  Title(S, '3. CALIBRAR MESA (4+ PONTOS)', 626);
  Lbl(S, 'Robo X, Y (mm) para o proximo clique na imagem:', 16, 648, 290, 36);
  CalXEdit := Field(S, 'X robo (mm)', '150', 686);
  CalXEdit.SetBounds(16, 706, 138, 28);
  Lbl(S, 'Y robo (mm)', 168, 686, 138, 18);
  CalYEdit := TEdit.Create(Self);
  CalYEdit.Parent := S; CalYEdit.SetBounds(168, 706, 138, 28); CalYEdit.Text := '0';
  Btn(S, 'Marcar na imagem', 16, 742, 290, sikTarget, @VisionCalModeClick);
  Btn(S, 'Calcular', 16, 782, 140, sikFlag, @VisionCalSolveClick);
  Btn(S, 'Limpar', 166, 782, 140, sikTrash, @VisionCalClearClick);
  CalInfoLbl := Lbl(S, 'Pontos: 0  |  nao calibrada', 16, 820, 290, 36);

  Title(S, '4. MESA VAZIA E AREAS', 864);
  Btn(S, 'Guardar mesa vazia', 16, 888, 290, sikSave, @VisionEmptyTableClick);
  AreaNameEdit := Field(S, 'Nome da area', 'entrada', 930);
  Btn(S, 'Desenhar area', 16, 986, 140, sikFrame, @VisionDrawAreaClick);
  Btn(S, 'Copiar linha', 166, 986, 140, sikCopy, @VisionCopyAreaClick);
  AreaLineEdit := Field(S, 'Linha Areas.Definir(...)', '', 1026);
  AreaLineEdit.ReadOnly := True;
  Btn(S, 'Inserir no script', 16, 1082, 290, sikImport, @VisionInsertAreaClick);

  Title(S, '5. ENSINAR, DETECTAR E TRAJETORIA', 1128);
  ObjNameEdit := Field(S, 'Nome do objeto', 'peca', 1152);
  ObjHeightEdit := Field(S, 'Altura (mm)', '20', 1208);
  Btn(S, 'Ensinar objeto', 16, 1264, 290, sikOrigin, @VisionTeachObjClick);
  DetAreaBox := Combo(S, 'Area para detectar', 1306);
  DetHeightEdit := Field(S, 'Altura para deteccao (mm)', '20', 1362);
  Btn(S, 'Testar deteccao', 16, 1418, 290, sikEye, @VisionDetectClick)
    .SetLook(sbsSolid, clSuitePrimary, sikEye);
  TrajXEdit := Field(S, 'Destino X (mm)', '180', 1460);
  TrajXEdit.SetBounds(16, 1480, 138, 28);
  Lbl(S, 'Destino Y (mm)', 168, 1460, 138, 18);
  TrajYEdit := TEdit.Create(Self);
  TrajYEdit.Parent := S; TrajYEdit.SetBounds(168, 1480, 138, 28); TrajYEdit.Text := '0';
  TrajZEdit := Field(S, 'Destino Z (mm)', '20', 1516);
  TrajZEdit.SetBounds(16, 1536, 138, 28);
  Lbl(S, 'Altura segura (mm)', 168, 1516, 138, 18);
  TrajSafeZEdit := TEdit.Create(Self);
  TrajSafeZEdit.Parent := S; TrajSafeZEdit.SetBounds(168, 1536, 138, 28); TrajSafeZEdit.Text := '80';
  Btn(S, 'Ver trajetoria no braco', 16, 1574, 290, sikRedo, @VisionShowTrajClick);
  VisionInfoLbl := Lbl(S, 'Testar deteccao nao move o braco.', 16, 1616, 290, 60);

  Title(S, '6. VIGIA DE PESSOA', 1684);
  GuardAreaBox := Combo(S, 'Area vigiada', 1708);
  GuardToggleBtn := Btn(S, 'Ligar vigia', 16, 1764, 140, sikEye, @GuardToggleClick);
  GuardReleaseBtn := Btn(S, 'Liberar vigia', 166, 1764, 140, sikUnlock, @GuardReleaseClick);
  GuardPageLbl := Lbl(S, 'vigia desligada', 16, 1804, 290, 40);
  Lbl(S, 'Ajuda visual: nao e protecao de seguranca; a camera erra e atrasa. Braco que entra na zona tambem dispara. Corte de energia e distancia continuam obrigatorios.',
    16, 1848, 290, 72);
end;

{ ---------------- robo e driver ---------------- }

procedure TMultiArmForm.CreateDriver(const AId: string);
var I: Integer;
begin
  FreeAndNil(FRunner);
  if FDriver <> nil then
  begin
    FDriver.OnStateChange := nil; FDriver.OnFault := nil; FDriver.OnCommand := nil;
    if FDriver.State <> rdsDisconnected then FDriver.Disconnect;
    FreeAndNil(FDriver);
  end;
  FDriver := CreateRobotDriver(AId, nil);
  if FDriver = nil then raise Exception.Create('Driver nao registrado: ' + AId);
  if FDriver is TMASerialRobotDriver then
  begin
    TMASerialRobotDriver(FDriver).OnTraffic := @DriverTraffic;
    TMASerialRobotDriver(FDriver).OnGuardCheck := @SerialGuardCheck;
    if FGuard <> nil then
      TMASerialRobotDriver(FDriver).MaxChunkDeg := FGuard.MaxChunkDeg;
  end;
  if FGuard <> nil then FGuard.RequireLive := not FDriver.Simulated;
  FDriver.EventMode := remQueued;
  FDriver.OnStateChange := @DriverState;
  FDriver.OnFault := @DriverFault;
  FDriver.OnCommand := @DriverCommand;
  FDriver.SetModel(FProg.Profile);
  FRunner := TMARunner.Create(FDriver, FProg);
  FRunner.OnChange := @RunnerChange;
  FRunner.OnLog := @RunnerLog;
  if (FPascalRunner <> nil) and FPascalRunner.Busy then FPascalRunner.Stop;
  FreeAndNil(FPascalRunner);
  FPascalRunner := TMAPascal.Create(FDriver);
  FPascalRunner.OnLog := @RunnerLog;
  FPascalRunner.OnIdle := @IdeIdle;
  FPascalRunner.OnAsk := @PascalAsk;
  FPascalRunner.VisionStore := FVisionStore;
  FPascalRunner.SequentialJoints := Pos('doctor.', FProg.Profile.Id) = 1;
  if FIdeServer <> nil then FIdeServer.UpdateDriver(FDriver, FProg.Profile.ModelName);
  if DriverBox <> nil then
  begin
    FUpdating := True;
    try
      { so equipamentos reais; a simulacao fica na lateral }
      SetLength(FDriverIds, 2);
      FDriverIds[0] := MA_DRIVER_DOCTOR;
      FDriverIds[1] := MA_DRIVER_TRANSLATED;
      if DriverBox.Items.Count <> Length(FDriverIds) then
      begin
        DriverBox.Items.Clear;
        for I := 0 to High(FDriverIds) do DriverBox.Items.Add(SuiteTr(RobotDriverDescription(FDriverIds[I])));
      end;
      for I := 0 to High(FDriverIds) do
        if FDriverIds[I] = AId then DriverBox.ItemIndex := I;
      if FDriver.Simulated then
        DriverInfo.Caption := SuiteTr('Simulacao ligada: nada e enviado ao equipamento.')
      else if AId = MA_DRIVER_DOCTOR then
        DriverInfo.Caption := SuiteTr('Protocolo nativo do Doctor (MOVESERVO, MOVEPASSO...), 9600 bps.')
      else
        DriverInfo.Caption := SuiteTr('Os comandos do padrao saem traduzidos para o protocolo escolhido abaixo.');
    finally FUpdating := False; end;
  end;
  if SpeedLbl <> nil then UpdateTargetLabels;
end;

procedure TMultiArmForm.ApplyProfile;
var M: TAIRobotModel;
begin
  M := FProg.Profile;
  FDriver.SetModel(M);
  FTarget := M.HomePosition;
  if M.Gripper.Present then FTargetGripper := M.Gripper.MaxValue else FTargetGripper := 0;
  FTargetDirty := False;
  View.SetModel(M);
  View.SetPose(FTarget, FTargetGripper);
  if FPascalRunner <> nil then
    FPascalRunner.SequentialJoints := Pos('doctor.', M.Id) = 1;
  RebuildJointControls;
  RefreshRobotInfo;
  RefreshStepList;
  UpdateControls;
end;

function TMultiArmForm.EnsureDisconnected(const AWhy: string): Boolean;
begin
  { o programa usa o modelo e o driver ate a chamada dele voltar }
  if ((FPascalRunner <> nil) and FPascalRunner.Busy) or ((FIdeServer <> nil) and FIdeServer.Busy) then
  begin
    SetStatus(SuiteTr('Pare o programa antes de continuar.'), 2);
    Exit(False);
  end;
  Result := FDriver.State = rdsDisconnected;
  if Result then Exit;
  if MessageDlg('MultiArm', AWhy + ' exige o robo desconectado. Parar e desconectar agora?',
    mtConfirmation, [mbYes, mbNo], 0) <> mrYes then Exit;
  FRunner.Stop;
  FDriver.Disconnect;
  Log(Format(SuiteTr('Robo desconectado para %s.'), [LowerCase(AWhy)]));
  Result := True;
end;

function TMultiArmForm.ConfirmDiscard: Boolean;
begin
  Result := not FProg.Modified;
  if Result then Exit;
  case MessageDlg('MultiArm', 'A sequencia "' + FProg.Name + '" tem alteracoes nao salvas. Salvar?',
    mtConfirmation, [mbYes, mbNo, mbCancel], 0) of
    mrYes: begin SaveClick(nil); Result := not FProg.Modified; end;
    mrNo: Result := True;
  else
    Result := False;
  end;
end;

procedure TMultiArmForm.SelectCatalog(AIndex: Integer);
var M: TAIRobotModel; E: TMACatalogEntry; I, Bad: Integer;
begin
  if (AIndex < 0) or (AIndex >= CatalogCount) then Exit;
  E := CatalogEntry(AIndex);
  if not E.HasProfile then
  begin
    MessageDlg(E.Title, E.Notes, mtInformation, [mbOK], 0);
    FUpdating := True;
    try CatalogBox.ItemIndex := FCatalogIndex; finally FUpdating := False; end;
    Exit;
  end;
  if not EnsureDisconnected('Trocar o robo') then
  begin
    FUpdating := True;
    try CatalogBox.ItemIndex := FCatalogIndex; finally FUpdating := False; end;
    Exit;
  end;
  M := TAIRobotModel.Create;
  try
    BuildCatalogModel(AIndex, M);
    Bad := 0;
    for I := 0 to FProg.Count - 1 do
      if (FProg[I].Kind = mskMove) and (Length(FProg[I].Joints) <> M.JointCount) then Inc(Bad);
    if (Bad > 0) and (MessageDlg('MultiArm', Format(SuiteTr('%d passo(s) foram ensinados para outro numero de juntas e ' +
      'ficarao invalidos (Validar aponta quais). Trocar o robo mesmo assim?'), [Bad]),
      mtConfirmation, [mbYes, mbNo], 0) <> mrYes) then
    begin
      FUpdating := True;
      try CatalogBox.ItemIndex := FCatalogIndex; finally FUpdating := False; end;
      Exit;
    end;
    FProg.SetProfile(M);
  finally M.Free; end;
  FCatalogIndex := AIndex;
  FUpdating := True;
  try CatalogBox.ItemIndex := AIndex; finally FUpdating := False; end;
  ApplyProfile;
  Log(Format(SuiteTr('Robo: %s (%s).'), [E.Title, SuiteTr(MA_STAGE_NAMES[E.Stage])]));
  UpdateHeader;
end;

procedure TMultiArmForm.RefreshRobotInfo;
var M: TAIRobotModel; S: string; I, Idx: Integer; J: TAIRobotJointDef;
begin
  M := FProg.Profile;
  Idx := CatalogIndexOf(M.Id);
  S := M.Manufacturer + ' - ' + M.ModelName + LineEnding;
  S := S + 'Id: ' + M.Id + LineEnding;
  S := S + SuiteTr('Tipo: ') + SuiteTr(MA_KIND_TITLES[M.Kind]);
  if M.Collaborative then S := S + ' (cobot)';
  S := S + LineEnding;
  if Idx >= 0 then S := S + SuiteTr('Estagio: ') + SuiteTr(MA_STAGE_NAMES[CatalogEntry(Idx).Stage]) + LineEnding
  else S := S + SuiteTr('Estagio: perfil importado') + LineEnding;
  S := S + LineEnding + Format(SuiteTr('JUNTAS (%d)'), [M.JointCount]) + LineEnding;
  for I := 0 to M.JointCount - 1 do
  begin
    J := M.Joints[I];
    S := S + '  ' + Format(SuiteTr('%s: %s..%s %s, inicio %s'), [SuiteTr(J.Name), Fmt(J.MinValue), Fmt(J.MaxValue),
      JointUnit(J.Kind), Fmt(J.HomeValue)]) + LineEnding;
  end;
  if M.Gripper.Present then
    S := S + Format(SuiteTr('Garra: %s, curso %s..%s'), [SuiteTr(M.Gripper.Kind), Fmt(M.Gripper.MinValue), Fmt(M.Gripper.MaxValue)]) + LineEnding
  else S := S + SuiteTr('Garra: nao descrita') + LineEnding;
  S := S + SuiteTr('Capacidades: ') + CapabilitiesText(M.Capabilities) + LineEnding;
  S := S + SuiteTr('Protocolo: ') + M.Communication.Protocol;
  if M.Communication.Transport <> '' then S := S + ' / ' + M.Communication.Transport;
  S := S + LineEnding;
  if M.AllowedMode = ramSimulationOnly then S := S + SuiteTr('Modo permitido: somente simulacao') + LineEnding
  else S := S + SuiteTr('Modo permitido: fisico com autorizacao') + LineEnding;
  if M.Description <> '' then S := S + LineEnding + M.Description;
  RobotInfo.Caption := S;
  FUpdating := True;
  try
    TrackBox.Checked := HasTrack(M);
    if HasTrack(M) then TrackLenEdit.Text := Fmt(TrackLength(M));
  finally FUpdating := False; end;
end;

procedure TMultiArmForm.RebuildJointControls;
var I, Y, Lo, Hi: Integer; M: TAIRobotModel; J: TAIRobotJointDef;
begin
  FUpdating := True;
  try
    for I := 0 to High(Joints) do
    begin
      Joints[I].Title.Free; Joints[I].Value.Free; Joints[I].Bar.Free;
    end;
    M := FProg.Profile;
    SetLength(Joints, M.JointCount);
    Y := 0;
    for I := 0 to M.JointCount - 1 do
    begin
      J := M.Joints[I];
      Joints[I].Title := Lbl(JointsHost, Format(SuiteTr('%s  (%s..%s %s)'), [SuiteTr(J.Name), Fmt(J.MinValue), Fmt(J.MaxValue),
        JointUnit(J.Kind)]), 16, Y, 210, 18);
      Joints[I].Value := Lbl(JointsHost, '', 226, Y, 80, 18);
      Joints[I].Value.Alignment := taRightJustify;
      Joints[I].Value.Font.Color := clSuiteText;
      Joints[I].Value.Font.Style := [fsBold];
      Joints[I].Bar := TTrackBar.Create(Self);
      Joints[I].Bar.Parent := JointsHost;
      Joints[I].Bar.SetBounds(12, Y + 18, 298, 30);
      Joints[I].Bar.TickStyle := tsNone;
      Lo := Ceil(J.MinValue); Hi := Floor(J.MaxValue);
      if Hi <= Lo then Hi := Lo + 1;
      Joints[I].Bar.Min := Lo; Joints[I].Bar.Max := Hi;
      Joints[I].Bar.Position := Round(EnsureRange(FTarget[I], Lo, Hi));
      Joints[I].Bar.Tag := I;
      Joints[I].Bar.OnChange := @JointBarChange;
      Inc(Y, 54);
    end;
    JointsHost.Height := Max(10, Y);
    ManualRest.Top := JointsHost.Top + JointsHost.Height + 6;
    if M.Gripper.Present then
    begin
      GripBar.Enabled := True;
      GripBar.Min := Ceil(M.Gripper.MinValue);
      GripBar.Max := Max(GripBar.Min + 1, Floor(M.Gripper.MaxValue));
      GripBar.Position := Round(FTargetGripper);
    end
    else
      GripBar.Enabled := False;
  finally FUpdating := False; end;
  UpdateTargetLabels;
  if JoyJointBox <> nil then
  begin
    JoyJointBox.Items.BeginUpdate;
    try
      JoyJointBox.Items.Clear;
      for I := 0 to M.JointCount - 1 do
        JoyJointBox.Items.Add(Format('J%d: %s', [I + 1, M.Joints[I].Name]));
      if JoyJointBox.Items.Count > 0 then JoyJointBox.ItemIndex := 0;
    finally
      JoyJointBox.Items.EndUpdate;
    end;
    UpdateJoystickUI;
  end;
end;

procedure TMultiArmForm.UpdateTargetLabels;
var I: Integer; M: TAIRobotModel;
begin
  M := FProg.Profile;
  for I := 0 to High(Joints) do
    if I < Length(FTarget) then
      Joints[I].Value.Caption := Fmt(FTarget[I]) + ' ' + JointUnit(M.Joints[I].Kind);
  if (FDriver is TMADoctorDriver) and not FDriver.Simulated then
    SpeedLbl.Caption := Format(SuiteTr('Velocidade %d%% (Doctor: servos usam velocidade fixa)'), [SpeedBar.Position])
  else
    SpeedLbl.Caption := Format(SuiteTr('Velocidade %d%% da maxima de cada junta'), [SpeedBar.Position]);
  if M.Gripper.Present then GripLbl.Caption := Format(SuiteTr('Garra (%s): %s'), [SuiteTr(M.Gripper.Kind), Fmt(FTargetGripper)])
  else GripLbl.Caption := SuiteTr('Garra: o robo nao tem garra descrita');
end;

{ ---------------- utilitarios ---------------- }

function TMultiArmForm.StatusText: string;
begin
  Result := Status.Caption;
end;

procedure TMultiArmForm.SetStatus(const AText: string; AKind: Integer);
begin
  Status.Caption := SuiteTr(AText);
  case AKind of
    1: Status.Font.Color := clSuiteSuccess;
    2: Status.Font.Color := clSuiteWarning;
    3: Status.Font.Color := clSuiteDanger;
  else
    Status.Font.Color := clSuiteText;
  end;
end;

procedure TMultiArmForm.Log(const S: string);
begin
  LogMemo.Lines.Add(FormatDateTime('hh:nn:ss', Now) + '  ' + SuiteTr(S));
  while LogMemo.Lines.Count > 500 do LogMemo.Lines.Delete(0);
  LogMemo.SelStart := Length(LogMemo.Text);
end;

function TMultiArmForm.CurrentPose: TAIRobotJointValues;
begin
  if FDriver.State <> rdsDisconnected then Result := FDriver.JointPositions
  else Result := Copy(FTarget);
end;

function TMultiArmForm.SelectedStep: Integer;
begin
  Result := StepList.ItemIndex;
  if (Result < 0) or (Result >= FProg.Count) then Result := -1;
end;

procedure TMultiArmForm.InsertStep(const S: TMAStep);
var I: Integer;
begin
  I := SelectedStep + 1;
  if I <= 0 then I := FProg.Count;
  FProg.PushUndo;
  FProg.Insert(I, S);
  RefreshStepList;
  StepList.ItemIndex := I;
  LoadStepEditor;
  UpdateHeader;
end;

function TMultiArmForm.ParseNum(E: TEdit; const What: string; out V: Double): Boolean;
var T: string;
begin
  T := StringReplace(Trim(E.Text), ',', '.', [rfReplaceAll]);
  Result := TryStrToFloat(T, V, FS) and not IsNan(V) and not IsInfinite(V);
  if not Result then
  begin
    SetStatus(Format(SuiteTr('%s: numero invalido'), [SuiteTr(What)]), 3);
    E.SetFocus;
  end;
end;

procedure TMultiArmForm.RefreshStepList;
var I, Keep: Integer; S: TMAStep;
begin
  Keep := StepList.ItemIndex;
  StepList.Items.BeginUpdate;
  try
    StepList.Items.Clear;
    for I := 0 to FProg.Count - 1 do
    begin
      S := FProg[I];
      if S.Breakpoint then
        StepList.Items.Add(Format(SuiteTr('%d  [||] %s'), [I + 1, S.Name]))
      else
        StepList.Items.Add(Format(SuiteTr('%d  %s'), [I + 1, S.Name]));
    end;
  finally StepList.Items.EndUpdate; end;
  if Keep >= StepList.Items.Count then Keep := StepList.Items.Count - 1;
  StepList.ItemIndex := Keep;
  SideInfo.Caption := Format(SuiteTr('%d passo(s)'), [FProg.Count]) + LineEnding + Format(SuiteTr('Robo: %s'), [FProg.Profile.ModelName]);
  if Pages.ActivePageIndex = PAGE_SCRIPT then RefreshScript;
end;

procedure TMultiArmForm.LoadStepEditor;
var I: Integer; S: TMAStep;
begin
  FUpdating := True;
  try
    ProgNameEdit.Text := FProg.Name;
    I := SelectedStep;
    if I < 0 then
    begin
      StepKindLbl.Caption := SuiteTr('Nenhum passo selecionado.');
      StepNameEdit.Text := ''; StepJointsLbl.Caption := '';
      if StepBreakBox <> nil then begin StepBreakBox.Checked := False; StepBreakBox.Enabled := False; end;
      if SeqUndoBtn <> nil then SeqUndoBtn.Enabled := FProg.CanUndo;
      if SeqRedoBtn <> nil then SeqRedoBtn.Enabled := FProg.CanRedo;
      Exit;
    end;
    S := FProg[I];
    if StepBreakBox <> nil then begin StepBreakBox.Enabled := True; StepBreakBox.Checked := S.Breakpoint; end;
    if SeqUndoBtn <> nil then SeqUndoBtn.Enabled := FProg.CanUndo;
    if SeqRedoBtn <> nil then SeqRedoBtn.Enabled := FProg.CanRedo;
    StepKindLbl.Caption := Format(SuiteTr('Passo %d: %s'), [I + 1, SuiteTr(MA_STEP_KIND_TITLES[S.Kind])]);
    StepNameEdit.Text := S.Name;
    StepSpeedEdit.Text := Fmt(S.Speed * 100);
    StepGripEdit.Text := Fmt(S.Gripper);
    StepWaitEdit.Text := IntToStr(S.WaitMs);
    StepSpeedEdit.Enabled := S.Kind = mskMove;
    StepGripEdit.Enabled := S.Kind = mskGripper;
    StepWaitEdit.Enabled := S.Kind = mskWait;
    if S.Kind = mskMove then StepJointsLbl.Caption := Format(SuiteTr('Juntas: %s'), [StepSummary(S)])
    else StepJointsLbl.Caption := '';
    if (S.Kind = mskMove) and (Length(S.Joints) = FProg.Profile.JointCount) then
      View.SetGhost(S.Joints, ShowTargetBox.Checked);
  finally FUpdating := False; end;
end;

procedure TMultiArmForm.RefreshScript;
begin
  ScriptMemo.Lines.Text := SequenceToPascal(FProg);
end;

procedure TMultiArmForm.UpdateHeader;
var S: string;
begin
  S := FProg.Name + '  •  ' + FProg.Profile.ModelName;
  if FProg.Modified then S := S + '  •  alterado';
  Header.Setup('MultiArm', S + '  /  MultiSuite', sikArm);
  Header.Invalidate;
  Caption := 'MultiArm • MultiSuite';
  if FFileName <> '' then Caption := Caption + ' - ' + ExtractFileName(FFileName);
  if FProg.Modified then Caption := Caption + ' *';
end;

procedure TMultiArmForm.UpdateControls;
var St: TAIRobotDriverState; Busy, SeqBusy, IdeBusy, PasBusy, Fake, WaitBoot: Boolean;
begin
  if FDriver = nil then Exit;
  St := FDriver.State;
  SeqBusy := (FRunner <> nil) and FRunner.Busy;
  IdeBusy := (FIdeServer <> nil) and FIdeServer.Busy;
  PasBusy := (FPascalRunner <> nil) and FPascalRunner.Busy;
  FPrevIdeBusy := IdeBusy;
  FPrevPascalBusy := PasBusy;
  Busy := SeqBusy or IdeBusy or PasBusy;
  Fake := FDriver.Simulated;
  WaitBoot := (FDriver is TMADoctorDriver) and (St = rdsConnected) and not TMASerialRobotDriver(FDriver).BootReady;
  StateBadge.Caption := SuiteTr(RobotDriverStateToStr(St));
  case St of
    rdsDisconnected: StateBadge.DotColor := clSuiteNeutral;
    rdsConnected: StateBadge.DotColor := clSuiteInfo;
    rdsEnabled: StateBadge.DotColor := clSuiteSuccess;
    rdsMoving, rdsPaused: StateBadge.DotColor := clSuiteWarning;
    rdsFault: StateBadge.DotColor := clSuiteDanger;
  end;
  ConnectButton.Enabled := St = rdsDisconnected;
  DisconnectButton.Enabled := St <> rdsDisconnected;
  EnableButton2.Enabled := (St = rdsConnected) and not WaitBoot;
  DisableButton.Enabled := St in [rdsEnabled, rdsMoving, rdsPaused];
  ResetButton.Enabled := St = rdsFault;
  LinkLossButton.Visible := Fake;
  LinkLossButton.Enabled := Fake and (St <> rdsDisconnected) and (St <> rdsFault);
  DriverBox.Enabled := (St = rdsDisconnected) and not FSimulate;
  PortBox.Enabled := DriverBox.Enabled;
  DialectBox.Enabled := DriverBox.Enabled;
  DialectBox.Visible := (FDriver is TMASerialRobotDriver) and not (FDriver is TMADoctorDriver);
  DialectLbl.Visible := DialectBox.Visible;
  PhysicalBox.Checked := (not Fake) and (FDriver.AuthorizedBy <> '');
  if PhysicalBox.Checked then
    PhysicalBox.Caption := SuiteTr('Movimento fisico autorizado') + ' (' + FDriver.AuthorizedBy + ')'
  else PhysicalBox.Caption := SuiteTr('Movimento fisico autorizado');
  SimBox.Enabled := St = rdsDisconnected;
  CatalogBox.Enabled := not Busy;
  if St in [rdsEnabled, rdsMoving, rdsPaused] then
  begin
    EnableButton.Caption := SuiteTr('Desabilitar');
    EnableButton.SetLook(sbsSoft, clSuiteWarning, sikStop);
  end
  else
  begin
    EnableButton.Caption := SuiteTr('Habilitar');
    EnableButton.SetLook(sbsSoft, clSuitePrimary, sikUnlock);
  end;
  EnableButton.Enabled := (St <> rdsFault) and not WaitBoot;
  if MoveButton <> nil then MoveButton.Enabled := (St = rdsEnabled) and not Busy;
  RunButton.Enabled := (St = rdsEnabled) and not Busy and (FProg.Count > 0);
  StepButton.Enabled := RunButton.Enabled;
  PauseButton.Enabled := SeqBusy and (FRunner.State = mrsRunning);
  ContinueButton.Enabled := SeqBusy and (FRunner.State = mrsPaused);
  HaltButton.Enabled := SeqBusy;
  if FRunner <> nil then
  begin
    Detail.Caption := SuiteTr('Sequencia') + ' ' + SuiteTr(MA_RUN_STATE_NAMES[FRunner.State]);
    if FRunner.Busy then
      Detail.Caption := Detail.Caption + '  ' + Format(SuiteTr('•  passo %d de %d  •  repeticao %d de %d'),
        [FRunner.CurrentIndex + 1, FProg.Count, FRunner.Cycle, FRunner.Cycles]);
    if FDriver.Simulated then Detail.Caption := Detail.Caption + '  •  ' + SuiteTr('simulacao');
  end;
  if FDriver.Simulated then View.Caption := SuiteTr('Simulacao (sem equipamento)')
  else View.Caption := SuiteTr('EQUIPAMENTO FISICO') + ' - ' + DriverBox.Text;
  if PascalRunBtn <> nil then PascalRunBtn.Enabled := not Busy;
  if PascalPauseBtn <> nil then
  begin
    PascalPauseBtn.Enabled := PasBusy;
    if (FPascalRunner <> nil) and (FPascalRunner.State = mpsPaused) then
      PascalPauseBtn.Caption := SuiteTr('Continuar')
    else
      PascalPauseBtn.Caption := SuiteTr('Pausar');
  end;
  if (ScriptLineLbl <> nil) and (FPascalRunner <> nil) then
  begin
    if FPascalRunner.State = mpsRunning then
      ScriptLineLbl.Caption := Format(SuiteTr('Linha: %d  |  executando'), [FPascalRunner.CurrentLine])
    else if FPascalRunner.State = mpsPaused then
      ScriptLineLbl.Caption := Format(SuiteTr('Linha: %d  |  pausado'), [FPascalRunner.CurrentLine])
    else if FPascalRunner.State = mpsStopped then
      ScriptLineLbl.Caption := Format(SuiteTr('Linha: %d  |  parado'), [FPascalRunner.CurrentLine])
    else
      ScriptLineLbl.Caption := SuiteTr('Linha: -  |  parado');
  end;
end;

procedure TMultiArmForm.ShowStep(N: Integer);
var I: Integer;
begin
  N := EnsureRange(N, 0, MA_STEP_COUNT - 1);
  FStep := N;
  Pages.ActivePageIndex := N;
  for I := 0 to MA_STEP_COUNT - 1 do
    if I = N then Nav[I].SetLook(sbsSolid, clSuitePrimary, MA_STEP_ICONS[I])
    else Nav[I].SetLook(sbsSoft, clSuitePrimary, MA_STEP_ICONS[I]);
  if N = PAGE_SCRIPT then
  begin
    RefreshScript;
    if Trim(ScriptEdit.Text) = '' then ScriptEdit.Text := ProgramToScript(FProg);
  end;
  if N = PAGE_SEQ then LoadStepEditor;
  if N = PAGE_VISION then
  begin
    RefreshVisionCombos;
    SetShowCamView(True);
  end
  else
  begin
    CamLiveOff;
    SetShowCamView(False);
  end;
  View.CancelArmDrag;
  View.CanDragArm := N = PAGE_MANUAL;
end;

{ ---------------- laco e eventos do driver ---------------- }

procedure TMultiArmForm.TimerTick(Sender: TObject);
var Pose: TAIRobotJointValues; Grip: Double; S: string; F: TAIRobotPoses; Id: Int64;
  PasWasBusy: Boolean;
begin
  if FDriver = nil then Exit;
  if FCloseAfterIdeStop and (not FVisionCapturing) and
     ((FIdeServer = nil) or not FIdeServer.Busy) and
     ((FPascalRunner = nil) or not FPascalRunner.Busy) then
  begin
    FCloseAfterIdeStop := False;
    Close;
    Exit;
  end;
  if FDriver is TMASerialRobotDriver then TMASerialRobotDriver(FDriver).Poll;
  if (FDriver is TMADoctorDriver) and (FDriver.State = rdsConnected) and
    TMASerialRobotDriver(FDriver).BootReady and not FPrevBootReady then
  begin
    FPrevBootReady := True;
    if TMASerialRobotDriver(FDriver).BootTimedOut and not FBootTimeoutWarned then
    begin
      FBootTimeoutWarned := True;
      Log('Prazo de inicializacao do Doctor esgotado (sem "MAN para ajuda").');
      SetStatus('Prazo de inicializacao do Doctor esgotado (sem "MAN para ajuda"): confira a placa antes de habilitar.', 2);
    end
    else
      SetStatus('Doctor pronto. O robo esta desabilitado: clique em Habilitar para permitir movimento.', 1);
    UpdateControls;
  end;
  FRunner.Poll;
  if FCalForm <> nil then FCalForm.Poll;
  if FLiveForm <> nil then FLiveForm.Poll;
  CamLivePoll;
  if FJoySettings.Enabled and (FJoystick <> nil) and (FJoyControl <> nil) then
  begin
    FJoystick.DeviceID := FJoySettings.DeviceID;
    FJoystick.Poll;
    StepJoystick(FJoystick.State, GetTickCount64);
  end;
  if FPascalRunner <> nil then
  begin
    if FPascalRunner.Busy and (ScriptLineLbl <> nil) then
    begin
      if FPascalRunner.State = mpsPaused then S := SuiteTr('pausado')
      else S := SuiteTr('executando');
      ScriptLineLbl.Caption := Format(SuiteTr('Linha: %d  |  %s'),
        [FPascalRunner.CurrentLine, S]);
    end;
  end;
  if FIdeServer <> nil then
  begin
    FIdeServer.Poll;
    if FIdeServer.Busy <> FPrevIdeBusy then UpdateControls;
  end;
  if FGuard <> nil then FGuard.Poll;
  UpdateGuardUI;
  { quem manda agora e o programa: o ajuste feito no meio nao fica guardado para mover depois }
  if MotionBusy then
  begin
    FTargetDirty := False;
    View.CancelArmDrag;
  end;
  { ajuste feito desligado, ou antes de marcar a opcao, nao vira movimento depois }
  if not LiveBox.Checked or not (FDriver.State in [rdsEnabled, rdsMoving]) then FTargetDirty := False;
  if FTargetDirty and (FDriver.State = rdsEnabled) and not View.ArmDragging and (LCLIntf.GetKeyState(VK_LBUTTON) >= 0) then
  begin
    if not GuardAllowsMotion(S) then
    begin
      FTargetDirty := False;
      SetStatus(S, 3);
    end
    else
    begin
      FTargetDirty := False;
      Id := FDriver.MoveJoints(FTarget, SpeedBar.Position / 100);
      if FDriver.CommandStatus(Id) in [rcsRejected, rcsFailed] then SetStatus(Format(SuiteTr('Movimento recusado: %s'), [FDriver.LastError]), 3);
    end;
  end;
  if FDriver.State <> rdsDisconnected then
  begin
    Pose := FDriver.JointPositions;
    Grip := FDriver.GripperValue;
    if Length(Pose) <> FProg.Profile.JointCount then Pose := Copy(FTarget);
    View.SetPose(Pose, Grip);
    if SelectedStep < 0 then View.SetGhost(FTarget, ShowTargetBox.Checked);
  end
  else
  begin
    Pose := Copy(FTarget);
    Grip := FTargetGripper;
    View.SetPose(Pose, Grip);
    if SelectedStep < 0 then View.SetGhost(FTarget, False);
  end;
  S := Format(SuiteTr('Estado: %s'), [SuiteTr(RobotDriverStateToStr(FDriver.State))]) + LineEnding;
  case FDriver.PositionSource of
    rpsUnknown: S := S + SuiteTr('Posicao: desconhecida');
    rpsCommanded: S := S + SuiteTr('Posicao: comandada (sem leitura do equipamento)');
    rpsEstimated: S := S + SuiteTr('Posicao: estimada');
    rpsMeasured: S := S + SuiteTr('Posicao: medida');
  end;
  if Length(Pose) > 0 then S := S + LineEnding + Format(SuiteTr('Juntas: %s'), [StepSummary(MoveStep('', Pose, 1))])
  else S := S + LineEnding + Format(SuiteTr('Juntas: %s'), ['']);
  if FProg.Profile.Gripper.Present then S := S + LineEnding + Format(SuiteTr('Garra: %s'), [Fmt(Grip)]);
  try
    if Length(Pose) = FProg.Profile.JointCount then
    begin
      F := FProg.Profile.JointFrames(Pose);
      S := S + LineEnding + Format(SuiteTr('TCP: X %s  Y %s  Z %s mm'),
        [Fmt(F[High(F)].P.X), Fmt(F[High(F)].P.Y), Fmt(F[High(F)].P.Z)]);
    end;
  except
  end;
  if FDriver.FaultMessage <> '' then S := S + LineEnding + Format(SuiteTr('Falha: %s'), [FDriver.FaultMessage]);
  if S <> FLastTelemetry then
  begin
    FLastTelemetry := S;
    TelemetryLbl.Caption := S;
  end;
end;

procedure TMultiArmForm.DriverState(Sender: TObject);
begin
  UpdateControls;
end;

procedure TMultiArmForm.DriverFault(Sender: TObject; const AMessage: string);
begin
  Log(Format(SuiteTr('FALHA: %s'), [AMessage]));
  MultiArmAudit.Write(acConnection, 'FALHA', AMessage);
  SetStatus(Format(SuiteTr('Falha: %s. Reconheca a falha (etapa 2) e habilite de novo.'), [AMessage]), 3);
  UpdateControls;
end;

procedure TMultiArmForm.DriverCommand(Sender: TObject; const ACommand: TAIRobotCommandInfo);
begin
  if ACommand.Status in [rcsRejected, rcsFailed] then
    Log(Format(SuiteTr('Comando %d %s: %s'), [ACommand.Id, RobotCommandStatusToStr(ACommand.Status), ACommand.Message]));
end;

procedure TMultiArmForm.RunnerChange(Sender: TObject);
begin
  if FRunner = nil then Exit;
  if FRunner.Busy and (FRunner.CurrentIndex >= 0) and (FRunner.CurrentIndex < StepList.Items.Count) then
  begin
    { o fantasma mostra para onde o robo esta indo }
    StepList.ItemIndex := FRunner.CurrentIndex;
    LoadStepEditor;
  end;
  case FRunner.State of
    mrsFinished:
      begin
        { concluida: a proxima execucao comeca do primeiro passo }
        StepList.ItemIndex := -1;
        SetStatus(FRunner.Message, 1);
      end;
    mrsFailed: SetStatus(FRunner.Message, 3);
    mrsStopped, mrsPaused: SetStatus(FRunner.Message, 2);
    mrsRunning: SetStatus(Format(SuiteTr('Executando passo %d: %s'), [FRunner.CurrentIndex + 1,
      FProg[FRunner.CurrentIndex].Name]));
  end;
  UpdateControls;
end;

procedure TMultiArmForm.RunnerLog(const S: string);
begin
  Log(S);
end;

{ ---------------- janela ---------------- }

procedure TMultiArmForm.FormKey(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_ESCAPE then
  begin
    StopClick(nil);
    Key := 0;
  end
  else if (Key = VK_S) and (ssCtrl in Shift) then
  begin
    SaveClick(nil);
    Key := 0;
  end;
end;

procedure TMultiArmForm.FormResizeUI(Sender: TObject);
begin
  if FooterPanel = nil then Exit;
  StopButton.Left := FooterPanel.ClientWidth - StopButton.Width - 18;
  EnableButton.Left := StopButton.Left - EnableButton.Width - 10;
  ValidateButton.Left := EnableButton.Left - ValidateButton.Width - 10;
  Status.Width := Max(120, ValidateButton.Left - Status.Left - 12);
  Detail.Width := Status.Width;
end;

procedure TMultiArmForm.LangChanged(Sender: TObject);
var I, Keep: Integer;
begin
  SuiteTranslateForm(Self);
  Keep := DriverBox.ItemIndex;
  FUpdating := True;
  try
    DriverBox.Items.Clear;
    for I := 0 to High(FDriverIds) do DriverBox.Items.Add(SuiteTr(RobotDriverDescription(FDriverIds[I])));
    DriverBox.ItemIndex := Keep;
  finally FUpdating := False; end;
  RefreshRobotInfo;
  RebuildJointControls;
  RefreshStepList;
  LoadStepEditor;
  FLastTelemetry := '';
  TimerTick(nil);
  if VisionInfoLbl <> nil then
    VisionInfoLbl.Caption := SuiteTr('Testar deteccao nao move o braco.');
  UpdateGuardUI;
  UpdateControls;
  UpdateHeader;
  SyncCamSourceControls;
  RefreshDeviceMenus;
end;

procedure TMultiArmForm.FormShowUI(Sender: TObject);
begin
  if SuiteCurrentLang <> slPtBR then LangChanged(nil);
  FormResizeUI(Sender);
  View.Fit;
end;

procedure TMultiArmForm.FormCloseQueryUI(Sender: TObject; var CanClose: Boolean);
begin
  if FSerialBusy then
  begin
    FSerialCancel := True;
    CanClose := False;
    Exit;
  end;
  if FVisionCapturing or ((FIdeServer <> nil) and FIdeServer.Busy) or
     ((FPascalRunner <> nil) and FPascalRunner.Busy) then
  begin
    if FIdeServer <> nil then FIdeServer.StopServer;
    if FPascalRunner <> nil then FPascalRunner.Stop;
    FCloseAfterIdeStop := True;
    CanClose := False;
    Exit;
  end;
  CanClose := ConfirmDiscard;
  if CanClose then
  begin
    if FIdeServer <> nil then FIdeServer.StopServer;
    if FPascalRunner <> nil then FPascalRunner.Stop;
    if FRunner <> nil then FRunner.Stop;
    if FCalForm <> nil then FCalForm.Cancel(SuiteTr('Ensaio cancelado.'));
    if (FDriver <> nil) and (FDriver.State <> rdsDisconnected) then FDriver.Disconnect;
  end;
end;

procedure TMultiArmForm.NavClick(Sender: TObject);
begin
  ShowStep(TSuiteButton(Sender).Tag);
end;

{ ---------------- arquivo ---------------- }

procedure TMultiArmForm.NewClick(Sender: TObject);
begin
  if MotionBusy then begin SetStatus('Pare a execucao antes de comecar outra sequencia.', 2); Exit; end;
  if not ConfirmDiscard then Exit;
  FProg.Clear;
  FFileName := '';
  RefreshStepList;
  LoadStepEditor;
  FProg.Modified := False;
  UpdateHeader;
  MultiArmAudit.Write(acFile, 'NOVO', FProg.Profile.ModelName);
  SetStatus(Format(SuiteTr('Nova sequencia para %s. Use a etapa 3 para ensinar as posicoes.'), [FProg.Profile.ModelName]));
end;

function TMultiArmForm.OpenFile(const AFileName: string): Boolean;
var Err: string; Tmp: TMAProgram;
begin
  Result := False;
  if not EnsureDisconnected('Abrir uma sequencia') then Exit;
  Tmp := TMAProgram.Create;
  try
    if not Tmp.LoadFromFile(AFileName, Err) then
    begin
      MessageDlg('MultiArm', 'Nao foi possivel abrir ' + ExtractFileName(AFileName) + ':' + LineEnding + Err,
        mtError, [mbOK], 0);
      Exit;
    end;
    if not FProg.LoadFromJSON(Tmp.ToJSON, Err) then
    begin
      MessageDlg('MultiArm', Err, mtError, [mbOK], 0);
      Exit;
    end;
  finally Tmp.Free; end;
  FFileName := AFileName;
  FCatalogIndex := CatalogIndexOf(FProg.RobotId);
  FUpdating := True;
  try CatalogBox.ItemIndex := FCatalogIndex; finally FUpdating := False; end;
  ApplyProfile;
  StepList.ItemIndex := -1;
  LoadStepEditor;
  FProg.Modified := False;
  UpdateHeader;
  Log(Format(SuiteTr('Aberto: %s'), [AFileName]));
  MultiArmAudit.Write(acFile, 'ABRIR', AFileName);
  SetStatus(Format(SuiteTr('"%s": %d passo(s) para %s.'), [FProg.Name, FProg.Count, FProg.Profile.ModelName]), 1);
  Result := True;
end;

procedure TMultiArmForm.OpenClick(Sender: TObject);
var D: TOpenDialog;
begin
  if MotionBusy then begin SetStatus('Pare a execucao antes de abrir outra sequencia.', 2); Exit; end;
  if not ConfirmDiscard then Exit;
  D := TOpenDialog.Create(Self);
  try
    D.Filter := 'Sequencia MultiArm (*.marm)|*.marm|Todos os arquivos|*.*';
    D.DefaultExt := 'marm';
    if D.Execute then OpenFile(D.FileName);
  finally D.Free; end;
end;

procedure TMultiArmForm.SaveAsClick(Sender: TObject);
var D: TSaveDialog;
begin
  D := TSaveDialog.Create(Self);
  try
    D.Filter := 'Sequencia MultiArm (*.marm)|*.marm';
    D.DefaultExt := 'marm';
    D.Options := D.Options + [ofOverwritePrompt];
    D.FileName := FProg.Name + '.marm';
    if not D.Execute then Exit;
    FFileName := D.FileName;
  finally D.Free; end;
  SaveClick(nil);
end;

procedure TMultiArmForm.SaveClick(Sender: TObject);
begin
  if FFileName = '' then begin SaveAsClick(nil); Exit; end;
  try
    FProg.SaveToFile(FFileName);
  except on E: Exception do
    begin
      MessageDlg('MultiArm', 'Nao foi possivel salvar: ' + E.Message, mtError, [mbOK], 0);
      Exit;
    end;
  end;
  UpdateHeader;
  Log(Format(SuiteTr('Salvo: %s'), [FFileName]));
  MultiArmAudit.Write(acFile, 'SALVAR', FFileName);
  SetStatus(Format(SuiteTr('Sequencia salva em %s.'), [ExtractFileName(FFileName)]), 1);
end;

procedure TMultiArmForm.LoadDemo;
  function Q(const V: array of Double): TAIRobotJointValues;
  var I: Integer;
  begin
    SetLength(Result, Length(V));
    for I := 0 to High(V) do Result[I] := V[I];
  end;
begin
  FProg.Clear;
  FProg.Name := 'Pegar e colocar (demo)';
  FProg.Description := 'Leva a peca de A para B com o braco Doctor sobre a esteira, em simulacao.';
  { juntas: esteira (mm), base, ombro, cotovelo, punho; A fica a direita, B mais adiante na esteira }
  FProg.Add(MoveStep('Inicio', Q([225, 0, 60, -90]), 0.6));
  FProg.Add(MoveStep('Esteira ate A', Q([120, 0, 60, -90]), 0.8));
  FProg.Add(MoveStep('Aproximar de A', Q([120, 35, 40, -70]), 0.6));
  FProg.Add(GripperStep('Abrir pinca', 25));
  FProg.Add(MoveStep('Descer em A', Q([120, 35, 30, -70]), 0.3));
  FProg.Add(GripperStep('Fechar pinca', 6));
  FProg.Add(WaitStep('Assentar a pega', 300));
  FProg.Add(MoveStep('Subir de A', Q([120, 35, 45, -70]), 0.3));
  FProg.Add(MoveStep('Esteira ate B', Q([360, 35, 45, -70]), 0.8));
  FProg.Add(MoveStep('Girar para B', Q([360, -40, 45, -70]), 0.6));
  FProg.Add(MoveStep('Descer em B', Q([360, -40, 30, -70]), 0.3));
  FProg.Add(GripperStep('Soltar', 25));
  FProg.Add(MoveStep('Subir de B', Q([360, -40, 45, -70]), 0.3));
  FProg.Add(MoveStep('Voltar ao inicio', Q([225, 0, 60, -90]), 0.6));
end;

procedure TMultiArmForm.DemoClick(Sender: TObject);
var Doctor: Integer;
begin
  if MotionBusy then begin SetStatus('Pare a execucao antes de abrir o exemplo.', 2); Exit; end;
  if not ConfirmDiscard then Exit;
  Doctor := CatalogIndexOf('doctor.robo01');
  if (FCatalogIndex <> Doctor) or not HasTrack(FProg.Profile) then
  begin
    FProg.Clear;
    FCatalogIndex := -1;
    SelectCatalog(Doctor);
    if FCatalogIndex <> Doctor then Exit;
  end;
  LoadDemo;
  FFileName := '';
  FProg.Modified := False;
  RefreshStepList;
  StepList.ItemIndex := 0;
  LoadStepEditor;
  UpdateHeader;
  ShowStep(PAGE_SEQ);
  Log(Format(SuiteTr('Exemplo carregado: %s.'), [FProg.Name]));
  SetStatus('Exemplo pronto. Conecte e habilite o driver de teste (etapa 2) e clique em Executar.', 1);
end;

{ ---------------- barra da vista ---------------- }

procedure TMultiArmForm.ViewPresetClick(Sender: TObject);
begin
  View.SetPreset(TMAViewPreset(TSuiteButton(Sender).Tag));
end;

procedure TMultiArmForm.FitClick(Sender: TObject);
begin
  View.Fit;
end;

procedure TMultiArmForm.ZoomInClick(Sender: TObject);
begin
  View.ZoomBy(1.25);
end;

procedure TMultiArmForm.ZoomOutClick(Sender: TObject);
begin
  View.ZoomBy(0.8);
end;

procedure TMultiArmForm.ShowTargetChange(Sender: TObject);
begin
  if SelectedStep >= 0 then LoadStepEditor
  else View.SetGhost(FTarget, ShowTargetBox.Checked and (FDriver.State <> rdsDisconnected));
end;

{ ---------------- etapa 1: robo ---------------- }

procedure TMultiArmForm.CatalogChange(Sender: TObject);
begin
  if FUpdating then Exit;
  SelectCatalog(CatalogBox.ItemIndex);
end;

procedure TMultiArmForm.ImportProfileClick(Sender: TObject);
var D: TOpenDialog; M: TAIRobotModel; Err: string; L: TStringList;
begin
  if not EnsureDisconnected('Importar um perfil') then Exit;
  D := TOpenDialog.Create(Self);
  M := TAIRobotModel.Create;
  L := TStringList.Create;
  try
    D.Filter := 'Perfil de robo (*.json)|*.json|Todos os arquivos|*.*';
    if not D.Execute then Exit;
    if not M.LoadFromFile(D.FileName, Err) then
    begin
      MessageDlg('MultiArm', 'Perfil recusado: ' + Err, mtError, [mbOK], 0);
      Exit;
    end;
    if not M.Validate(L) then
    begin
      MessageDlg('MultiArm', 'Perfil invalido:' + LineEnding + L.Text, mtError, [mbOK], 0);
      Exit;
    end;
    FProg.SetProfile(M);
    FCatalogIndex := CatalogIndexOf(M.Id);
    FUpdating := True;
    try CatalogBox.ItemIndex := FCatalogIndex; finally FUpdating := False; end;
    ApplyProfile;
    UpdateHeader;
    if M.Warnings.Count > 0 then Log(Format(SuiteTr('Avisos do perfil: %s'), [M.Warnings.CommaText]));
    Log(Format(SuiteTr('Perfil importado: %s'), [D.FileName]));
    SetStatus(Format(SuiteTr('Perfil %s importado.'), [M.Id]), 1);
  finally L.Free; M.Free; D.Free; end;
end;

procedure TMultiArmForm.ImportArmClick(Sender: TObject);
var D: TOpenDialog; M: TAIRobotModel; Err: string; S: TStringList; L: TStringList;
begin
  if not EnsureDisconnected('Importar um perfil') then Exit;
  D := TOpenDialog.Create(Self);
  M := TAIRobotModel.Create;
  S := TStringList.Create;
  L := TStringList.Create;
  try
    D.Filter := 'TAI_Arm_robot (*.json)|*.json|Todos os arquivos|*.*';
    if not D.Execute then Exit;
    S.LoadFromFile(D.FileName);
    if not M.ImportArmRobotJSON(S.Text, Err) then
    begin
      MessageDlg('MultiArm', 'Nao foi possivel importar: ' + Err, mtError, [mbOK], 0);
      Exit;
    end;
    if M.Id = '' then M.Id := 'importado.' + ChangeFileExt(ExtractFileName(D.FileName), '');
    if not M.Validate(L) then
    begin
      MessageDlg('MultiArm', 'Perfil invalido:' + LineEnding + L.Text, mtError, [mbOK], 0);
      Exit;
    end;
    M.AllowedMode := ramSimulationOnly;
    FProg.SetProfile(M);
    FCatalogIndex := -1;
    FUpdating := True;
    try CatalogBox.ItemIndex := -1; finally FUpdating := False; end;
    ApplyProfile;
    UpdateHeader;
    if M.Warnings.Count > 0 then
      MessageDlg('MultiArm', 'Importado com avisos:' + LineEnding + M.Warnings.Text, mtWarning, [mbOK], 0);
    Log(Format(SuiteTr('TAI_Arm_robot importado: %s (somente simulacao).'), [D.FileName]));
  finally L.Free; S.Free; M.Free; D.Free; end;
end;

procedure TMultiArmForm.ExportProfileClick(Sender: TObject);
var D: TSaveDialog;
begin
  D := TSaveDialog.Create(Self);
  try
    D.Filter := 'Perfil de robo (*.json)|*.json';
    D.DefaultExt := 'json';
    D.Options := D.Options + [ofOverwritePrompt];
    D.FileName := FProg.Profile.Id + '.json';
    if not D.Execute then Exit;
    FProg.Profile.SaveToFile(D.FileName);
    Log(Format(SuiteTr('Perfil exportado: %s'), [D.FileName]));
    SetStatus('Perfil exportado.', 1);
  finally D.Free; end;
end;

procedure TMultiArmForm.TrackApplyClick(Sender: TObject);
var M: TAIRobotModel; L: Double; Old, N: Integer; Had: Boolean;
begin
  if MotionBusy then begin SetStatus('Pare a execucao antes de mudar a esteira.', 2); Exit; end;
  if TrackBox.Checked then
  begin
    if not ParseNum(TrackLenEdit, 'Curso da esteira', L) then Exit;
    if (L <= 0) or (L > 10000) then begin SetStatus('Curso da esteira entre 1 e 10000 mm.', 3); Exit; end;
  end
  else L := 0;
  if not EnsureDisconnected('Mudar a esteira') then
  begin
    FUpdating := True;
    try TrackBox.Checked := HasTrack(FProg.Profile); finally FUpdating := False; end;
    Exit;
  end;
  M := TAIRobotModel.Create;
  try
    M.Assign(FProg.Profile);
    Old := M.JointCount;
    Had := HasTrack(M);
    N := 0;
    if TrackBox.Checked then
    begin
      AddTrack(M, L);
      { passos ja ensinados ganham a esteira parada no meio do curso }
      if not Had then N := FProg.InsertJointValue(0, Old, M.Joints[0].HomeValue);
      Log(Format(SuiteTr('Esteira de %s mm no robo %s.'), [Fmt(L), M.ModelName]));
    end
    else if Had then
    begin
      RemoveTrack(M);
      N := FProg.RemoveJointValue(0, Old);
      Log(Format(SuiteTr('Esteira retirada do robo %s.'), [M.ModelName]));
    end;
    FProg.SetProfile(M);
  finally M.Free; end;
  ApplyProfile;
  UpdateHeader;
  if N > 0 then
    SetStatus(Format(SuiteTr('Esteira atualizada; %d passo(s) ajustado(s). Use Validar para conferir os limites.'), [N]), 2)
  else
    SetStatus('Esteira atualizada.', 1);
end;

function SettingsFile: string;
begin
  Result := SuiteConfigDir + 'multiarm.ini';
end;

procedure TMultiArmForm.LoadSettings;
var Ini: TIniFile; I: Integer;
begin
  FwPortsClick(nil);
  QuerySerialPorts(PortBox.Items);
  try
    Ini := TIniFile.Create(SettingsFile);
    try
      FwPortBox.Text := Ini.ReadString('doctor', 'port', FwPortBox.Text);
      FwMmStepEdit.Text := Ini.ReadString('doctor', 'mm_per_step', '');
      PortBox.Text := Ini.ReadString('arm', 'port', FwPortBox.Text);
      I := FLib.IndexOfDialect(Ini.ReadString('arm', 'dialect', 'padrao'));
      if I >= 0 then DialectBox.ItemIndex := I;
      if Ini.ReadString('arm', 'driver', MA_DRIVER_DOCTOR) = MA_DRIVER_TRANSLATED then
        CreateDriver(MA_DRIVER_TRANSLATED);
      FMNote2Exe := Trim(Ini.ReadString('ide', 'mnote2', ''));
      MultiArmAudit.LoadFromIni(Ini);
      MultiArmAudit.SetLogFile(SuiteConfigDir + 'auditarm.log');
    finally Ini.Free; end;
    ApplyJoystickSettings(LoadMAJoystickSettings(JoySettingsFile));
  except
  end;
end;

procedure TMultiArmForm.SaveSettings;
var Ini: TIniFile;
begin
  try
    ForceDirectories(ExtractFileDir(SettingsFile));
    Ini := TIniFile.Create(SettingsFile);
    try
      Ini.WriteString('doctor', 'port', ExtractSerialPortName(FwPortBox.Text));
      Ini.WriteString('doctor', 'mm_per_step', Trim(FwMmStepEdit.Text));
      Ini.WriteString('arm', 'port', ExtractSerialPortName(PortBox.Text));
      if SelectedDialect(DialectBox) <> nil then Ini.WriteString('arm', 'dialect', SelectedDialect(DialectBox).Id);
      if (FDriver <> nil) and not FDriver.Simulated and (DriverBox.ItemIndex >= 0) then
        Ini.WriteString('arm', 'driver', FDriverIds[DriverBox.ItemIndex]);
      if Trim(FMNote2Exe) <> '' then
        Ini.WriteString('ide', 'mnote2', FMNote2Exe);
      MultiArmAudit.SaveToIni(Ini);
    finally Ini.Free; end;
    SaveMAJoystickSettings(JoySettingsFile, FJoySettings);
  except on E: Exception do Log(Format(SuiteTr('Nao foi possivel gravar as preferencias: %s'), [E.Message])); end;
end;

procedure TMultiArmForm.QuerySerialPorts(AList: TStrings);
begin
  if Assigned(MAListPorts) then
    MAListPorts(AList)
  else
    ListSerialPorts(AList);
end;

function TMultiArmForm.ConfirmDetect(const ACaption, AMsg: string): Boolean;
begin
  if Assigned(MAConfirmDetect) then
    Result := MAConfirmDetect(ACaption, AMsg)
  else
    Result := MessageDlg(ACaption, AMsg, mtWarning, [mbYes, mbNo], 0, mbNo) = mrYes;
end;

function TMultiArmForm.ConfirmConnect(const ACaption, AMsg: string): Boolean;
begin
  if Assigned(MAConfirmConnect) then
    Result := MAConfirmConnect(ACaption, AMsg)
  else
    Result := MessageDlg(ACaption, AMsg, mtWarning, [mbYes, mbNo], 0, mbNo) = mrYes;
end;

function TMultiArmForm.ProbeDoctorPort(const APort: string; out AVersion: string): Boolean;
var
  Port0: TChatGPTSerialTransport;

  procedure WaitDetect(AMs: Integer);
  var W0: QWord;
  begin
    W0 := GetTickCount64;
    while (GetTickCount64 - W0 < QWord(AMs)) and not FSerialCancel and Port0.IsConnected do
    begin
      Port0.Poll;
      if FTrackReader.IsDoctor then Break;
      Application.ProcessMessages;
      Sleep(10);
    end;
  end;

begin
  Result := False;
  AVersion := '';
  if Assigned(MAProbeDoctor) then
  begin
    Result := MAProbeDoctor(Self, APort, AVersion);
    Exit;
  end;
  FTrackReader.Reset;
  Port0 := TChatGPTSerialTransport.Create(APort, DOCTOR_BAUD);
  try
    Port0.SetOnData(@FwSerialData);
    if Port0.Connect then
    begin
      WaitDetect(DOCTOR_BOOT_WAIT_MS);
      if not FTrackReader.IsDoctor and not FSerialCancel and Port0.IsConnected then
      begin
        Port0.Send(DOCTOR_CMD_TRAVEL);
        WaitDetect(1200);
      end;
      Port0.Disconnect;
    end;
  finally
    Port0.Free;
  end;
  Result := FTrackReader.IsDoctor;
  AVersion := FTrackReader.Version;
end;

procedure TMultiArmForm.FwPortsClick(Sender: TObject);
var Keep: string;
begin
  Keep := ExtractSerialPortName(FwPortBox.Text);
  QuerySerialPorts(FwPortBox.Items);
  if Keep <> '' then FwPortBox.Text := Keep
  else if FwPortBox.Items.Count > 0 then FwPortBox.ItemIndex := 0;
  if Sender <> nil then
    SetStatus(Format(SuiteTr('%d porta(s) serial encontrada(s).'), [FwPortBox.Items.Count]));
end;

procedure TMultiArmForm.DetectDoctorClick(Sender: TObject);
begin
  DetectDoctorPorts;
end;

procedure TMultiArmForm.DetectDoctorPorts;
var
  Raw, Labeled: TStringList;
  I: Integer;
  P, Detected, PortLabel, PortList, Msg, Ver, KeepPort, KeepFwPort: string;
begin
  if FSerialBusy then Exit;
  if MotionBusy then
  begin
    SetStatus('Pare a sequencia antes de detectar a porta.', 2);
    Exit;
  end;
  if not FDriver.Simulated and (FDriver.State <> rdsDisconnected) then
  begin
    SetStatus('Desconecte o equipamento antes de detectar as portas.', 2);
    Exit;
  end;
  if not GuardAllowsPort then Exit;

  Raw := TStringList.Create;
  Labeled := TStringList.Create;
  try
    QuerySerialPorts(Raw);
    if Raw.Count = 0 then
    begin
      SetStatus('Nenhuma porta serial encontrada.', 2);
      Exit;
    end;

    PortList := Trim(StringReplace(Trim(Raw.Text), LineEnding, ', ', [rfReplaceAll]));
    Msg := Format(SuiteTr('Testar as portas (%s) a %d bps para detectar o Doctor?') + LineEnding + LineEnding +
      SuiteTr('Abrir a porta serial pode reiniciar placas ligadas nela (laser, CNC ou outro equipamento) e mover o braco do Doctor.'),
      [PortList, DOCTOR_BAUD]);
    if not ConfirmDetect('MultiArm - ' + SuiteTr('detectar Doctor'), Msg) then
    begin
      SetStatus('Deteccao cancelada.', 2);
      Exit;
    end;

    KeepPort := PortBox.Text;
    KeepFwPort := FwPortBox.Text;
    FSerialBusy := True;
    FSerialCancel := False;
    if FwReadButton <> nil then FwReadButton.Enabled := False;
    if FwCalibrateButton <> nil then FwCalibrateButton.Enabled := False;
    Detected := '';
    try
      for I := 0 to Raw.Count - 1 do
      begin
        if FSerialCancel or not GuardAllowsPort then begin FSerialCancel := True; Break; end;
        P := Trim(Raw[I]);
        SetStatus(Format(SuiteTr('Testando %s a %d bps (%d/%d)...'), [P, DOCTOR_BAUD, I + 1, Raw.Count]));
        if ProbeDoctorPort(P, Ver) then
        begin
          PortLabel := P + ' - Doctor';
          if Ver <> '' then PortLabel := PortLabel + ' (' + Ver + ')';
          Labeled.Add(PortLabel);
          if Detected = '' then Detected := PortLabel;
          Log(Format(SuiteTr('Auto-deteccao: %s em %d bps.'), [PortLabel, DOCTOR_BAUD]));
        end
        else
          Labeled.Add(Format(SuiteTr('%s (sem resposta Doctor)'), [P]));
      end;

      PortBox.Items.Assign(Labeled);
      FwPortBox.Items.Assign(Labeled);
      if Detected <> '' then
      begin
        PortBox.Text := Detected;
        FwPortBox.Text := Detected;
        SaveSettings;
        SetStatus(Format(SuiteTr('Doctor detectado: %s (%d bps).'), [Detected, DOCTOR_BAUD]), 1);
      end
      else
      begin
        PortBox.Text := KeepPort;
        FwPortBox.Text := KeepFwPort;
        if FSerialCancel then
          SetStatus('Deteccao cancelada.', 2)
        else
          SetStatus('Doctor nao respondeu em nenhuma porta serial a 9600 bps.', 2);
      end;
    finally
      FSerialBusy := False;
      if FwReadButton <> nil then FwReadButton.Enabled := True;
      if FwCalibrateButton <> nil then FwCalibrateButton.Enabled := True;
    end;
  finally
    Raw.Free;
    Labeled.Free;
  end;
end;

procedure TMultiArmForm.FwSerialData(const AData: string);
begin
  FTrackReader.Feed(AData);
end;

procedure TMultiArmForm.FwReadClick(Sender: TObject);
begin
  ReadTrackFromFirmware(False);
end;

procedure TMultiArmForm.FwCalibrateClick(Sender: TObject);
begin
  ReadTrackFromFirmware(True);
end;

procedure TMultiArmForm.ReadTrackFromFirmware(ACalibrate: Boolean);
var
  Port, Msg, Err: string; MmStep, Mm: Double; Port0: TChatGPTSerialTransport;
  T0: QWord; Timeout: Integer; I, Shown: Integer; Steps: Int64; Ok: Boolean;

  procedure Wait(AMs: Integer);
  var W0: QWord;
  begin
    W0 := GetTickCount64;
    while (GetTickCount64 - W0 < QWord(AMs)) and not FSerialCancel and Port0.IsConnected do
    begin
      Port0.Poll;
      Application.ProcessMessages;
      Sleep(10);
    end;
  end;

begin
  if FSerialBusy then Exit;
  if MotionBusy then begin SetStatus('Pare a sequencia antes de falar com o firmware.', 2); Exit; end;
  if not GuardAllowsPort then Exit;
  if not FDriver.Simulated and (FDriver.State <> rdsDisconnected) then
  begin
    SetStatus('Desconecte o equipamento (etapa Conexao) antes de ler o curso: a porta e a mesma.', 2);
    Exit;
  end;
  Port := ExtractSerialPortName(FwPortBox.Text);
  if Port = '' then begin SetStatus('Escolha a porta serial do Doctor.', 3); Exit; end;
  { sem mm por passo: usa o curso conhecido (etapa Esteira) para calcular }
  if Trim(FwMmStepEdit.Text) = '' then MmStep := 0
  else
  begin
    if not ParseNum(FwMmStepEdit, 'mm por passo', MmStep) then Exit;
    if MmStep <= 0 then begin SetStatus('mm por passo deve ser maior que zero.', 3); Exit; end;
  end;
  if (MmStep = 0) and not (HasTrack(FProg.Profile) and (TrackLength(FProg.Profile) > 0)) then
  begin
    SetStatus('Informe os mm por passo ou ligue a esteira com o curso medido.', 3);
    Exit;
  end;
  if ACalibrate then
    Msg := 'O braco e a esteira do Doctor VAO SE MOVER em ' + Port + ':' + LineEnding +
      '- abrir a porta pode reiniciar a placa, levando o carro ao inicio e os servos do braco para 1 grau (garra fechada);' + LineEnding +
      '- CALIBRACAO leva o carro ate o fim de curso final e de volta ao inicio.' + LineEnding + LineEnding +
      'O firmware nao tem limite de tempo nem comando de parada da esteira: mantenha a parada ' +
      'de emergencia (corte de energia) ao alcance e o trilho livre.' + LineEnding + LineEnding +
      'Mover a esteira agora?'
  else
    Msg := 'Ler o curso em ' + Port + ' (POSFIMSERVA).' + LineEnding + LineEnding +
      'Abrir a porta pode reiniciar a placa: os servos do braco se movem na hora (1 grau, garra fechada) e o carro vai ao inicio. ' +
      'Depois de reiniciar o curso volta a 0 e sera preciso "Calibrar e ler".' + LineEnding + LineEnding +
      'Continuar?';
  if MessageDlg('MultiArm - esteira do Doctor', Msg, mtWarning, [mbYes, mbNo], 0, mbNo) <> mrYes then Exit;
  if not GuardAllowsPort then Exit;

  FSerialBusy := True;
  FSerialCancel := False;
  FwReadButton.Enabled := False; FwCalibrateButton.Enabled := False;
  FTrackReader.Reset;
  Port0 := TChatGPTSerialTransport.Create(Port, DOCTOR_BAUD);
  Ok := False;
  try
    Port0.SetOnData(@FwSerialData);
    SetStatus(Format(SuiteTr('Abrindo %s...'), [Port]));
    Log(Format(SuiteTr('Firmware Doctor: abrindo %s a %d bps.'), [Port, DOCTOR_BAUD]));
    if not Port0.Connect then
    begin
      SetStatus(Format(SuiteTr('Nao abriu %s: %s'), [Port, Port0.LastError]), 3);
      Log(Format(SuiteTr('Firmware Doctor: %s'), [Port0.LastError]));
      Exit;
    end;
    SetStatus('Aguardando a placa iniciar...');
    Wait(DOCTOR_BOOT_WAIT_MS);
    Shown := FTrackReader.Lines.Count;
    FTrackReader.Reset;
    { a placa leva segundos para iniciar: a zona pode ter mudado }
    if FSerialCancel then begin SetStatus('Deteccao cancelada.', 2); Exit; end;
    if ACalibrate and not GuardAllowsPort then Exit;
    if ACalibrate then
    begin
      Port0.Send(DOCTOR_CMD_CALIBRATE);
      Log('Firmware Doctor: CALIBRACAO enviado (a esteira se move).');
      Timeout := DOCTOR_CALIBRATE_TIMEOUT_MS;
    end
    else
    begin
      Timeout := DOCTOR_QUERY_TIMEOUT_MS;
    end;
    Port0.Send(DOCTOR_CMD_TRAVEL);
    SetStatus('Aguardando o firmware (Esc cancela a espera)...');
    T0 := GetTickCount64;
    while not FSerialCancel and Port0.IsConnected and (GetTickCount64 - T0 < QWord(Timeout)) do
    begin
      { a calibracao confirma antes de acabar: espera o fim dela e a consulta seguinte }
      if ACalibrate and FTrackReader.CalibrationDone then Break;
      if (not ACalibrate) and (FTrackReader.TravelCount > 0) then Break;
      if FTrackReader.UnknownCommand then Break;
      Wait(50);
    end;
    Port0.Poll;
    for I := 0 to FTrackReader.Lines.Count - 1 do Log('  < ' + FTrackReader.Lines[I]);
    if FSerialCancel then
    begin
      SetStatus('Espera cancelada. O firmware continua o que comecou: a esteira so para no fim de curso.', 2);
      Exit;
    end;
    if FTrackReader.UnknownCommand then
    begin
      SetStatus('O firmware nao reconheceu o comando: confira a versao do Transporte_firmware.', 3);
      Exit;
    end;
    if (FTrackReader.TravelCount = 0) or (ACalibrate and not FTrackReader.CalibrationDone) then
    begin
      if Shown = 0 then
        SetStatus(Format(SuiteTr('Sem resposta de %s. Confira a porta, o cabo e se e o modulo de transporte.'), [Port]), 3)
      else
        SetStatus('O firmware respondeu, mas sem POSFIMSERVA dentro do tempo.', 3);
      Exit;
    end;
    if ACalibrate then Steps := FTrackReader.MaxTravelSteps else Steps := FTrackReader.TravelSteps;
    if (MmStep = 0) and (Steps > 0) then
    begin
      { curso medido / passos contados pelo firmware }
      MmStep := TrackLength(FProg.Profile) / Steps;
      FwMmStepEdit.Text := FormatFloat('0.######', MmStep);
      Log(Format(SuiteTr('Firmware Doctor: %s mm / %d passos = %s mm por passo.'),
        [Fmt(TrackLength(FProg.Profile)), Steps, FwMmStepEdit.Text]));
    end;
    if not DoctorTravelMm(Steps, MmStep, Mm, Err) then
    begin
      FwResultLbl.Caption := Format(SuiteTr('Firmware: %d passos.'), [Steps]);
      SetStatus(Err, 3);
      Exit;
    end;
    Ok := True;
  finally
    Port0.Disconnect;
    Port0.Free;
    FSerialBusy := False;
    FwReadButton.Enabled := True; FwCalibrateButton.Enabled := True;
  end;
  if not Ok then Exit;
  SaveSettings;
  FwResultLbl.Caption := Format(SuiteTr('Firmware: %d passos x %s mm = %s mm de curso.'),
    [Steps, Fmt(MmStep), Fmt(Mm)]);
  Log(Format(SuiteTr('Firmware Doctor: curso %d passos = %s mm.'), [Steps, Fmt(Mm)]));
  FUpdating := True;
  try
    TrackBox.Checked := True;
    TrackLenEdit.Text := Fmt(Mm);
  finally FUpdating := False; end;
  TrackApplyClick(nil);
  FProg.Profile.Communication.SerialPort := Port;
  if Pos('Esteira atualizada', StatusText) > 0 then
    SetStatus(Format(SuiteTr('Curso da esteira: %s mm (%d passos), lido do firmware. %s'),
      [Fmt(Mm), Steps, SuiteTr('O firmware conta de 50 em 50 passos: essa e a folga da medida.')]), 1);
end;

{ ---------------- etapa 2: conexao ---------------- }

procedure TMultiArmForm.DriverChange(Sender: TObject);
begin
  if FUpdating or (DriverBox.ItemIndex < 0) then Exit;
  { o driver nao pode ser trocado com um programa da IDE ainda usando o atual }
  if (FDriver.State <> rdsDisconnected) or MotionBusy then Exit;
  CreateDriver(FDriverIds[DriverBox.ItemIndex]);
  SaveSettings;
  UpdateControls;
end;

procedure TMultiArmForm.ConnectClick(Sender: TObject);
var Port, Msg: string;
begin
  if not FDriver.Simulated then
  begin
    if not GuardAllowsPort then Exit;
    if not ConfirmPhysicalProfile then Exit;
    if FDriver is TMADoctorDriver then
    begin
      Port := ExtractSerialPortName(PortBox.Text);
      if Port = '' then
      begin
        SetStatus('Escolha a porta serial do equipamento.', 3);
        Exit;
      end;
      Msg := Format(SuiteTr('Abrir a porta %s para conectar ao Doctor?') + LineEnding + LineEnding +
        SuiteTr('A placa pode reiniciar ao abrir a porta e os servos se movem na hora para a posicao inicial (1 grau, garra fechada).'),
        [Port]);
      if not ConfirmConnect('MultiArm - ' + SuiteTr('conectar Doctor'), Msg) then
      begin
        SetStatus('Conexao cancelada: a porta continua fechada.', 2);
        UpdateControls;
        Exit;
      end;
    end;
    { de novo: a pergunta pode ter ficado aberta um bom tempo }
    if not GuardAllowsPort then begin UpdateControls; Exit; end;
    if not SetupRealDriver then Exit;
  end;
  FDriver.SetModel(FProg.Profile);
  ApplySavedServoCal(FDriver, FProg.Profile);
  if FDriver.Connect then
  begin
    FBootTimeoutWarned := False;
    FPrevBootReady := (not (FDriver is TMADoctorDriver)) or TMASerialRobotDriver(FDriver).BootReady;
    if FDriver.Simulated then Log(SuiteTr('Simulacao conectada (nada e enviado ao equipamento).'))
    else Log(Format(SuiteTr('Conectado: %s em %s.'), [DriverBox.Text, TMASerialRobotDriver(FDriver).Link.Describe]));
    if (FDriver is TMADoctorDriver) and not FPrevBootReady then
      SetStatus('Conectado ao Doctor: aguardando inicializacao (MAN para ajuda)...', 2)
    else
      SetStatus('Conectado. O robo esta desabilitado: clique em Habilitar para permitir movimento.', 1);
  end
  else
  begin
    Log(Format(SuiteTr('Conexao recusada: %s'), [FDriver.LastError]));
    SetStatus(Format(SuiteTr('Conexao recusada: %s'), [FDriver.LastError]), 3);
  end;
  UpdateControls;
end;

procedure TMultiArmForm.DisconnectClick(Sender: TObject);
begin
  FRunner.Stop;
  FDriver.Disconnect;
  FTarget := CurrentPose;
  Log('Desconectado.');
  MultiArmAudit.Write(acConnection, 'DESCONECTAR', '');
  SetStatus('Desconectado.');
  UpdateControls;
end;

procedure TMultiArmForm.EnableClick(Sender: TObject);
begin
  if (FDriver is TMADoctorDriver) and not TMASerialRobotDriver(FDriver).BootReady then
  begin
    SetStatus('Aguarde o Doctor terminar de iniciar (MAN para ajuda) antes de habilitar.', 2);
    UpdateControls;
    Exit;
  end;
  if not FDriver.Simulated and (FDriver.AuthorizedBy = '') and not AuthorizePhysical then
  begin
    SetStatus('Habilitacao cancelada: o braco continua parado.', 2);
    UpdateControls;
    Exit;
  end;
  { habilitar energiza os servos }
  if not FDriver.Simulated and not GuardAllowsPort then begin UpdateControls; Exit; end;
  if FDriver.Enable then
  begin
    FTarget := FDriver.JointPositions;
    RebuildJointControls;
    Log(Format(SuiteTr('Robo habilitado (%s).'), [RobotDriverStateToStr(FDriver.State)]));
    SetStatus('Robo habilitado. PARAR ou Esc param tudo a qualquer momento.', 1);
  end
  else
  begin
    Log(Format(SuiteTr('Habilitacao recusada: %s'), [FDriver.LastError]));
    SetStatus(Format(SuiteTr('Habilitacao recusada: %s'), [FDriver.LastError]), 3);
  end;
  UpdateControls;
end;

procedure TMultiArmForm.DisableClick(Sender: TObject);
begin
  FRunner.Stop;
  FDriver.Disable;
  Log('Robo desabilitado.');
  MultiArmAudit.Write(acConnection, 'DESABILITAR', '');
  { a placa confirma BRACOOFF, mas nao solta os servos }
  if FDriver is TMADoctorDriver then
    SetStatus('Robo desabilitado no programa. Os servos do Doctor continuam com forca: para soltar o braco, corte a energia.', 2)
  else
    SetStatus('Robo desabilitado.');
  UpdateControls;
end;

procedure TMultiArmForm.ResetClick(Sender: TObject);
begin
  if FDriver.ResetFault then
  begin
    Log('Falha reconhecida pelo operador. Robo desabilitado.');
    SetStatus('Falha reconhecida. Habilite o robo para continuar.', 2);
  end;
  UpdateControls;
end;

procedure TMultiArmForm.LinkLossClick(Sender: TObject);
begin
  if FDriver is TAIRobotFakeDriver then
  begin
    Log('Teste: perda de comunicacao simulada.');
    TAIRobotFakeDriver(FDriver).SimulateLinkLoss;
  end;
end;

procedure TMultiArmForm.EnableToggleClick(Sender: TObject);
begin
  if FDriver.State in [rdsEnabled, rdsMoving, rdsPaused] then
  begin
    DisableClick(nil);
    Exit;
  end;
  if FDriver.State = rdsDisconnected then
  begin
    if not FDriver.Simulated then
    begin
      SetStatus('Conecte o equipamento na etapa 2.', 2);
      ShowStep(PAGE_CONN);
      Exit;
    end;
    ConnectClick(nil);
    if FDriver.State = rdsDisconnected then Exit;
  end;
  EnableClick(nil);
end;

procedure TMultiArmForm.StopClick(Sender: TObject);
begin
  FSerialCancel := True;
  View.CancelArmDrag;
  if (FIdeServer <> nil) and (FIdeServer.PascalRunner <> nil) then FIdeServer.PascalRunner.Stop;
  if FPascalRunner <> nil then FPascalRunner.Stop;
  if FRunner <> nil then FRunner.Stop;
  if FCalForm <> nil then FCalForm.Cancel(SuiteTr('Parado pelo operador.'));
  if FDriver <> nil then FDriver.Stop;
  FTargetDirty := False;
  Log('PARAR acionado pelo operador.');
  MultiArmAudit.Write(acSafety, 'PARAR', 'Acionado pelo operador');
  if (FDriver is TMASerialRobotDriver) and (not FDriver.Simulated) and
    (not TMASerialRobotDriver(FDriver).SupportsStopCommand) then
    SetStatus('Envio parado. O movimento atual termina no equipamento; emergencia e na parada fisica.', 2)
  else
    SetStatus('Parado pelo operador.', 2);
  UpdateControls;
end;

procedure TMultiArmForm.ValidateClick(Sender: TObject);
var L: TStringList; I: Integer;
begin
  L := TStringList.Create;
  try
    if FProg.Validate(FProg.Profile, L) then
    begin
      Log(Format(SuiteTr('Validacao: %d passo(s) dentro dos limites de %s.'), [FProg.Count, FProg.Profile.ModelName]));
      SetStatus(Format(SuiteTr('Sequencia valida: %d passo(s), limites, garra e velocidades conferidos.'), [FProg.Count]), 1);
    end
    else
    begin
      for I := 0 to L.Count - 1 do Log(Format(SuiteTr('Validacao: %s'), [L[I]]));
      SetStatus(Format(SuiteTr('%d problema(s): %s'), [L.Count, L[0]]), 3);
    end;
  finally L.Free; end;
end;

{ ---------------- etapa 3: manual ---------------- }

procedure TMultiArmForm.JointBarChange(Sender: TObject);
var I: Integer;
begin
  if FUpdating then Exit;
  I := TTrackBar(Sender).Tag;
  if (I < 0) or (I >= Length(FTarget)) then Exit;
  FTarget[I] := TTrackBar(Sender).Position;
  FTargetDirty := True;
  if SelectedStep >= 0 then StepList.ItemIndex := -1;
  UpdateTargetLabels;
  if FDriver.State = rdsDisconnected then View.SetPose(FTarget, FTargetGripper)
  else View.SetGhost(FTarget, ShowTargetBox.Checked);
end;

function TMultiArmForm.ViewArmTarget: TAIRobotJointValues;
begin
  Result := FTarget;
end;

{ arrastar o braco no desenho = mexer no controle daquela junta }
procedure TMultiArmForm.ViewArmDrag(Sender: TObject; const APose: TAIRobotJointValues; AJoint: Integer; ADone: Boolean);
begin
  if MotionBusy or (Length(APose) <> Length(FTarget)) or (AJoint > High(Joints)) then
  begin
    View.CancelArmDrag;
    Exit;
  end;
  if SelectedStep >= 0 then StepList.ItemIndex := -1;
  FTarget := Copy(APose);
  FUpdating := True;
  try
    Joints[AJoint].Bar.Position := Round(FTarget[AJoint]);
  finally FUpdating := False; end;
  UpdateTargetLabels;
  if FDriver.State = rdsDisconnected then View.SetPose(FTarget, FTargetGripper);
  View.SetGhost(FTarget, FDriver.State <> rdsDisconnected);
  if not ADone then Exit;
  FTargetDirty := True;
  if FDriver.State = rdsDisconnected then
    SetStatus('So o desenho mudou. Para o braco real acompanhar, conecte, habilite e marque Mover ao soltar.')
  else if not (FDriver.State in [rdsEnabled, rdsMoving]) then
    SetStatus('So o desenho mudou. Habilite o robo para o braco acompanhar.', 2)
  else if not LiveBox.Checked then
    SetStatus('Alvo ajustado. Clique em Mover para o alvo, ou marque Mover ao soltar.');
end;

procedure TMultiArmForm.SpeedBarChange(Sender: TObject);
begin
  UpdateTargetLabels;
end;

procedure TMultiArmForm.GripBarChange(Sender: TObject);
begin
  if FUpdating then Exit;
  FTargetGripper := GripBar.Position;
  UpdateTargetLabels;
  if FDriver.State = rdsDisconnected then View.SetPose(FTarget, FTargetGripper);
end;

procedure TMultiArmForm.MoveClick(Sender: TObject);
var Id: Int64; Info: TAIRobotCommandInfo; Err: string;
begin
  if MotionBusy then begin SetStatus('A sequencia esta em execucao.', 2); Exit; end;
  if not GuardAllowsMotion(Err) then begin SetStatus(Err, 3); Exit; end;
  Id := FDriver.MoveJoints(FTarget, SpeedBar.Position / 100);
  FTargetDirty := False;
  if FDriver.CommandInfo(Id, Info) and (Info.Status in [rcsRejected, rcsFailed]) then
    SetStatus(Format(SuiteTr('Movimento recusado: %s'), [Info.Message]), 3)
  else
  begin
    MultiArmAudit.Write(acMotion, 'MOVER_ALVO', StepSummary(MoveStep('', FTarget, 1)));
    SetStatus('Movendo para o alvo...');
  end;
end;

procedure TMultiArmForm.HomeClick(Sender: TObject);
begin
  FTarget := FProg.Profile.HomePosition;
  FTargetDirty := True;
  StepList.ItemIndex := -1;
  RebuildJointControls;
  if FDriver.State = rdsDisconnected then View.SetPose(FTarget, FTargetGripper);
end;

procedure TMultiArmForm.CopyPoseClick(Sender: TObject);
begin
  FTarget := CurrentPose;
  FTargetDirty := False;
  RebuildJointControls;
end;

procedure TMultiArmForm.GripperClick(Sender: TObject);
var Id: Int64; Info: TAIRobotCommandInfo; Err: string;
begin
  if MotionBusy then begin SetStatus('A sequencia esta em execucao.', 2); Exit; end;
  if not GuardAllowsMotion(Err) then begin SetStatus(Err, 3); Exit; end;
  Id := FDriver.SetGripper(FTargetGripper);
  if FDriver.CommandInfo(Id, Info) and (Info.Status = rcsRejected) then
    SetStatus(Format(SuiteTr('Garra recusada: %s'), [Info.Message]), 3)
  else
    SetStatus(Format(SuiteTr('Garra: %s'), [Fmt(FTargetGripper)]));
end;

procedure TMultiArmForm.RecordPoseClick(Sender: TObject);
var P: TAIRobotJointValues; Msg: string;
begin
  P := CurrentPose;
  if not FProg.Profile.WithinLimits(P, Msg) then
  begin
    SetStatus(Format(SuiteTr('Pose fora dos limites: %s'), [Msg]), 3);
    Exit;
  end;
  InsertStep(MoveStep(Format(SuiteTr('Posicao %d'), [FProg.Count + 1]), P, SpeedBar.Position / 100));
  Log(Format(SuiteTr('Gravado: %s'), [StepSummary(MoveStep('', P, SpeedBar.Position / 100))]));
end;

procedure TMultiArmForm.RecordGripClick(Sender: TObject);
begin
  if not FProg.Profile.Gripper.Present then begin SetStatus('O robo nao tem garra descrita.', 2); Exit; end;
  InsertStep(GripperStep(Format(SuiteTr('Garra %s'), [Fmt(FTargetGripper)]), FTargetGripper));
end;

procedure TMultiArmForm.RecordWaitClick(Sender: TObject);
begin
  InsertStep(WaitStep('Esperar', 500));
end;

{ ---------------- etapa 4: sequencia ---------------- }

procedure TMultiArmForm.StepListClick(Sender: TObject);
begin
  LoadStepEditor;
end;

procedure TMultiArmForm.StepListDblClick(Sender: TObject);
begin
  ShowStep(PAGE_SEQ);
end;

procedure TMultiArmForm.ProgNameChange(Sender: TObject);
begin
  if FUpdating then Exit;
  FProg.Name := Trim(ProgNameEdit.Text);
  FProg.Modified := True;
  UpdateHeader;
end;

procedure TMultiArmForm.StepApplyClick(Sender: TObject);
var I: Integer; S: TMAStep; V: Double; Msg: string;
begin
  I := SelectedStep;
  if I < 0 then begin SetStatus('Selecione um passo na lista SEQUENCIA.', 2); Exit; end;
  S := FProg[I];
  S.Name := Trim(StepNameEdit.Text);
  case S.Kind of
    mskMove:
      begin
        if not ParseNum(StepSpeedEdit, 'Velocidade', V) then Exit;
        if (V <= 0) or (V > 100) then begin SetStatus('Velocidade entre 1 e 100%.', 3); Exit; end;
        S.Speed := V / 100;
      end;
    mskGripper:
      begin
        if not ParseNum(StepGripEdit, 'Garra', V) then Exit;
        if not FProg.Profile.Gripper.Present or (V < FProg.Profile.Gripper.MinValue) or
          (V > FProg.Profile.Gripper.MaxValue) then
        begin
          SetStatus(Format(SuiteTr('Garra fora do curso %s..%s.'), [Fmt(FProg.Profile.Gripper.MinValue),
            Fmt(FProg.Profile.Gripper.MaxValue)]), 3);
          Exit;
        end;
        S.Gripper := V;
      end;
    mskWait:
      begin
        if not ParseNum(StepWaitEdit, 'Espera', V) then Exit;
        if (V < 0) or (V > MA_MAX_WAIT_MS) then
        begin
          SetStatus(Format(SuiteTr('Espera entre 0 e %d ms.'), [MA_MAX_WAIT_MS]), 3);
          Exit;
        end;
        S.WaitMs := Round(V);
      end;
  end;
  if (S.Kind = mskMove) and not FProg.Profile.WithinLimits(S.Joints, Msg) then
    SetStatus(Format(SuiteTr('Atencao: %s'), [Msg]), 2)
  else
    SetStatus(Format(SuiteTr('Passo %d atualizado.'), [I + 1]), 1);
  FProg.PushUndo;   { so depois de conferir: valor recusado nao gasta o desfazer }
  FProg[I] := S;
  RefreshStepList;
  LoadStepEditor;
  UpdateHeader;
end;

procedure TMultiArmForm.StepUseTargetClick(Sender: TObject);
var I: Integer; S: TMAStep;
begin
  I := SelectedStep;
  if (I < 0) or (FProg[I].Kind <> mskMove) then begin SetStatus('Selecione um passo de movimento.', 2); Exit; end;
  FProg.PushUndo;
  S := FProg[I];
  S.Joints := Copy(FTarget);
  FProg[I] := S;
  LoadStepEditor;
  UpdateHeader;
  SetStatus(Format(SuiteTr('Passo %d agora usa a pose alvo.'), [I + 1]), 1);
end;

procedure TMultiArmForm.StepShowClick(Sender: TObject);
var I: Integer;
begin
  I := SelectedStep;
  if (I < 0) or (FProg[I].Kind <> mskMove) then begin SetStatus('Selecione um passo de movimento.', 2); Exit; end;
  if Length(FProg[I].Joints) <> FProg.Profile.JointCount then
  begin
    SetStatus('O passo foi gravado para outro numero de juntas.', 3);
    Exit;
  end;
  FTarget := Copy(FProg[I].Joints);
  FTargetDirty := False;
  RebuildJointControls;
  if FDriver.State = rdsDisconnected then View.SetPose(FTarget, FTargetGripper);
  SetStatus(Format(SuiteTr('Alvo = passo %d. Use "Mover para o alvo" (etapa 3) para levar o robo ate ele.'), [I + 1]));
end;

procedure TMultiArmForm.StepUpClick(Sender: TObject);
var I: Integer;
begin
  I := SelectedStep;
  if I <= 0 then Exit;
  FProg.PushUndo;
  FProg.Move(I, I - 1);
  RefreshStepList;
  StepList.ItemIndex := I - 1;
  UpdateHeader;
end;

procedure TMultiArmForm.StepDownClick(Sender: TObject);
var I: Integer;
begin
  I := SelectedStep;
  if (I < 0) or (I >= FProg.Count - 1) then Exit;
  FProg.PushUndo;
  FProg.Move(I, I + 1);
  RefreshStepList;
  StepList.ItemIndex := I + 1;
  UpdateHeader;
end;

procedure TMultiArmForm.StepDuplicateClick(Sender: TObject);
var I: Integer; S: TMAStep;
begin
  I := SelectedStep;
  if I < 0 then Exit;
  S := FProg[I];
  S.Name := S.Name + ' (copia)';
  InsertStep(S);
end;

procedure TMultiArmForm.StepDeleteClick(Sender: TObject);
var I: Integer;
begin
  if MotionBusy then begin SetStatus('Pare a execucao antes de excluir passos.', 2); Exit; end;
  I := SelectedStep;
  if I < 0 then Exit;
  FProg.PushUndo;
  FProg.Delete(I);
  RefreshStepList;
  if FProg.Count > 0 then StepList.ItemIndex := Min(I, FProg.Count - 1);
  LoadStepEditor;
  UpdateHeader;
end;

procedure TMultiArmForm.StepBreakChange(Sender: TObject);
var
  I: Integer;
  S: TMAStep;
begin
  if FUpdating then Exit;
  I := SelectedStep;
  if I < 0 then Exit;
  FProg.PushUndo;
  S := FProg[I];
  S.Breakpoint := StepBreakBox.Checked;
  FProg[I] := S;
  RefreshStepList;
  LoadStepEditor;
  UpdateHeader;
end;

procedure TMultiArmForm.UndoSequence;
begin
  if MotionBusy then begin SetStatus('Pare a execucao antes de desfazer.', 2); Exit; end;
  if not FProg.Undo then Exit;
  RefreshStepList;
  LoadStepEditor;
  UpdateHeader;
end;

procedure TMultiArmForm.RedoSequence;
begin
  if MotionBusy then begin SetStatus('Pare a execucao antes de refazer.', 2); Exit; end;
  if not FProg.Redo then Exit;
  RefreshStepList;
  LoadStepEditor;
  UpdateHeader;
end;

procedure TMultiArmForm.SeqUndoClick(Sender: TObject);
begin
  UndoSequence;
end;

procedure TMultiArmForm.SeqRedoClick(Sender: TObject);
begin
  RedoSequence;
end;

procedure TMultiArmForm.RunClick(Sender: TObject);
var N: Integer; From: Integer; Err: string;
begin
  N := StrToIntDef(Trim(CyclesEdit.Text), 0);
  if (N < 1) or (N > 10000) then begin SetStatus('Repeticoes entre 1 e 10000.', 3); Exit; end;
  { entre um movimento e outro da calibracao o robo parece livre }
  if (FCalForm <> nil) and FCalForm.Busy then
  begin
    SetStatus('A calibracao ja esta em andamento.', 2);
    Exit;
  end;
  if MotionBusy then
  begin
    SetStatus('A sequencia esta em execucao.', 2);
    Exit;
  end;
  if not GuardAllowsMotion(Err) then begin SetStatus(Err, 3); Exit; end;
  From := Max(0, SelectedStep);
  if FRunner.Start(From, N, Sender = StepButton) then
    Log(Format(SuiteTr('Executando "%s".'), [FProg.Name]))
  else
  begin
    SetStatus(FRunner.Message, 3);
    Log(Format(SuiteTr('Execucao recusada: %s'), [FRunner.Message]));
  end;
  UpdateControls;
end;

procedure TMultiArmForm.StepRunClick(Sender: TObject);
begin
  RunClick(StepButton);
end;

procedure TMultiArmForm.PauseClick(Sender: TObject);
begin
  if not FRunner.Pause then SetStatus(FRunner.Message, 3);
  UpdateControls;
end;

procedure TMultiArmForm.ContinueClick(Sender: TObject);
var Err: string;
begin
  if not GuardAllowsMotion(Err) then begin SetStatus(Err, 3); Exit; end;
  if not FRunner.Continue then SetStatus(FRunner.Message, 3);
  UpdateControls;
end;

procedure TMultiArmForm.HaltClick(Sender: TObject);
begin
  FRunner.Stop;
  UpdateControls;
end;

{ ---------------- etapa 5: script ---------------- }

procedure TMultiArmForm.ScriptRefreshClick(Sender: TObject);
begin
  RefreshScript;
end;

procedure TMultiArmForm.ScriptCopyClick(Sender: TObject);
begin
  RefreshScript;
  Clipboard.AsText := ScriptMemo.Lines.Text;
  SetStatus('Previa copiada.', 1);
end;

function FindMNote2Executable(const ASavedPath: string): string;
var
  AppDir, Cand, PathEnv, Dir: string;
  SepPos: Integer;
begin
  if (Trim(ASavedPath) <> '') and FileExists(ASavedPath) then
    Exit(ASavedPath);
  AppDir := ExtractFilePath(ParamStr(0));
  {$IFDEF WINDOWS}
  Cand := AppDir + 'MNote2.exe';
  if FileExists(Cand) then Exit(Cand);
  Cand := ExpandFileName(AppDir + '..\MNote2.exe');
  if FileExists(Cand) then Exit(Cand);
  Cand := IncludeTrailingPathDelimiter(SysUtils.GetEnvironmentVariable('LOCALAPPDATA')) +
    'Programs\MNote2\MNote2.exe';
  if FileExists(Cand) then Exit(Cand);
  Cand := IncludeTrailingPathDelimiter(SysUtils.GetEnvironmentVariable('ProgramFiles')) +
    'MNote2\MNote2.exe';
  if FileExists(Cand) then Exit(Cand);
  Cand := IncludeTrailingPathDelimiter(SysUtils.GetEnvironmentVariable('ProgramFiles(x86)')) +
    'MNote2\MNote2.exe';
  if FileExists(Cand) then Exit(Cand);
  PathEnv := SysUtils.GetEnvironmentVariable('PATH');
  while PathEnv <> '' do
  begin
    SepPos := Pos(';', PathEnv);
    if SepPos > 0 then
    begin
      Dir := Trim(Copy(PathEnv, 1, SepPos - 1));
      Delete(PathEnv, 1, SepPos);
    end
    else
    begin
      Dir := Trim(PathEnv);
      PathEnv := '';
    end;
    if Dir <> '' then
    begin
      Cand := IncludeTrailingPathDelimiter(Dir) + 'MNote2.exe';
      if FileExists(Cand) then Exit(Cand);
    end;
  end;
  {$ELSE}
  Cand := AppDir + 'MNote2';
  if FileExists(Cand) then Exit(Cand);
  {$ENDIF}
  Result := '';
end;

function IsMNote2ExeRunning(const AExe: string): Boolean;
{$IFDEF WINDOWS}
var
  Snap: THandle;
  PE: TProcessEntry32;
begin
  Result := False;
  Snap := CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
  if Snap = INVALID_HANDLE_VALUE then Exit;
  try
    FillChar(PE, SizeOf(PE), 0);
    PE.dwSize := SizeOf(PE);
    if Process32First(Snap, PE) then
    begin
      repeat
        if SameText(ExtractFileName(StrPas(PE.szExeFile)), ExtractFileName(AExe)) then
          Exit(True);
      until not Process32Next(Snap, PE);
    end;
  finally
    CloseHandle(Snap);
  end;
end;
{$ELSE}
begin
  Result := False;
end;
{$ENDIF}

{ Arquivo que vai para o MNote2. Ele pode ter sido editado la, entao um arquivo
  que ja existe nunca e regravado: ao lado do .mpas fica o texto gerado (.base).
  Sequencia igual a do ultimo arquivo: devolve o mesmo, com as edicoes do usuario.
  Sequencia diferente: cria o proximo numero. }
function SequenceFileForEditor(AProg: TMAProgram): string;
var
  Dir, Base, Text: string; N: Integer; SL: TStringList;
begin
  Dir := IncludeTrailingPathDelimiter(SuiteConfigDir) + 'programas' + PathDelim;
  ForceDirectories(Dir);
  SL := TStringList.Create;
  try
    SL.Text := SequenceToPascal(AProg);
    Text := SL.Text;
    N := 1;
    while FileExists(Dir + Format('sequencia_%d.mpas', [N])) do Inc(N);
    if N > 1 then
    begin
      Result := Dir + Format('sequencia_%d.mpas', [N - 1]);
      Base := ChangeFileExt(Result, '.base');
      if FileExists(Base) then
      begin
        SL.LoadFromFile(Base);
        if SL.Text = Text then Exit;
      end;
    end;
    Result := Dir + Format('sequencia_%d.mpas', [N]);
    SL.Text := Text;
    SL.SaveToFile(Result);
    SL.SaveToFile(ChangeFileExt(Result, '.base'));
  finally SL.Free; end;
end;

procedure SaveMultiArmLanguageFile;
var
  Dir, Path, TmpPath, Content, Existing: string;
  FS: TFileStream;
begin
  Dir := IncludeTrailingPathDelimiter(SuiteConfigDir);
  ForceDirectories(Dir);
  Path := Dir + MA_LANGUAGE_FILE;
  Content := LanguageToJSON;
  if FileExists(Path) then
  begin
    try
      FS := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
      try
        SetLength(Existing, FS.Size);
        if FS.Size > 0 then FS.ReadBuffer(Existing[1], FS.Size);
        if Existing = Content then Exit;
      finally
        FS.Free;
      end;
    except
    end;
  end;
  { sem este arquivo o MNote2 usa a copia dele: falha ao gravar nao pode
    interromper quem chamou, que ja pode ter ligado o canal }
  TmpPath := Path + '.tmp.' + IntToStr(GetTickCount64);
  try
    FS := TFileStream.Create(TmpPath, fmCreate);
    try
      if Length(Content) > 0 then FS.WriteBuffer(Content[1], Length(Content));
    finally
      FS.Free;
    end;
  except
    SysUtils.DeleteFile(TmpPath);
    Exit;
  end;
  if FileExists(Path) then SysUtils.DeleteFile(Path);
  if not RenameFile(TmpPath, Path) then
  begin
    try SysUtils.DeleteFile(TmpPath); except end;
  end;
end;

function TMultiArmForm.EditInMNoteWithFile(const AFilePath: string;
  out AMessage: string): Boolean;
var
  TargetFile, Exe, Picked, Err: string;
  Dlg: TOpenDialog;
  WantStartIde, Running: Boolean;
  P: TProcess;
begin
  Result := False;
  AMessage := '';
  TargetFile := Trim(AFilePath);
  if TargetFile <> '' then
  begin
    if not FileExists(TargetFile) then
    begin
      AMessage := Format(SuiteTr('Arquivo nao encontrado: %s'), [TargetFile]);
      Exit;
    end;
  end
  else
  begin
    try
      TargetFile := SequenceFileForEditor(FProg);
    except
      on E: Exception do begin AMessage := E.Message; Exit; end;
    end;
  end;

  if Assigned(FOnFindMNote2) then Exe := FOnFindMNote2(FMNote2Exe)
  else Exe := FindMNote2Executable(FMNote2Exe);
  if Exe = '' then
  begin
    if Assigned(FOnPickMNote2Exe) then
    begin
      if FOnPickMNote2Exe(Picked) and (Trim(Picked) <> '') and FileExists(Picked) then
      begin
        FMNote2Exe := Picked;
        Exe := Picked;
        SaveSettings;
      end;
    end
    else
    begin
      Dlg := TOpenDialog.Create(Self);
      try
        Dlg.Title := SuiteTr('Localizar executavel do MNote2');
        {$IFDEF WINDOWS}
        Dlg.Filter := 'MNote2 (MNote2.exe)|MNote2.exe|Executavel (*.exe)|*.exe';
        {$ELSE}
        Dlg.Filter := 'MNote2 (*)|*';
        {$ENDIF}
        Dlg.Options := [ofFileMustExist, ofPathMustExist];
        if Dlg.Execute then
        begin
          FMNote2Exe := Dlg.FileName;
          Exe := Dlg.FileName;
          SaveSettings;
        end;
      finally
        Dlg.Free;
      end;
    end;
  end;

  if Exe = '' then
  begin
    AMessage := SuiteTr('MNote2 nao encontrado.');
    Exit;
  end;

  SaveMultiArmLanguageFile;

  if (FIdeServer <> nil) and (not FIdeServer.Active) then
  begin
    WantStartIde := False;
    if Assigned(FOnAskStartIde) then
      FOnAskStartIde(WantStartIde)
    else
      WantStartIde := MessageDlg(SuiteTr('Canal local da IDE'),
        SuiteTr('Ligar o canal local da IDE para o MNote2 agora?'),
        mtConfirmation, [mbYes, mbNo], 0) = mrYes;
    if WantStartIde then
    begin
      if FIdeServer.Start(Err) then
      begin
        if IdeButton <> nil then IdeButton.Caption := SuiteTr('Desligar IDE (MNote2)');
        Log(Format(SuiteTr('Canal local da IDE ligado em 127.0.0.1:%d.'), [FIdeServer.Port]));
      end
      else
        Log(Err);
    end;
  end;

  if Assigned(FOnCheckMNote2Running) then
    Running := FOnCheckMNote2Running(Exe)
  else
    Running := IsMNote2ExeRunning(Exe);
  if Running then
  begin
    { o MNote2 aberto nao recebe arquivo de fora: dizer qual abrir }
    try Clipboard.AsText := TargetFile; except end;
    AMessage := Format(SuiteTr('MNote2 ja esta aberto. Abra nele o arquivo (caminho copiado): %s'), [TargetFile]);
    Exit(True);
  end;

  if Assigned(FOnLaunchMNote2) then
    Result := FOnLaunchMNote2(Exe, TargetFile)
  else
  begin
    P := TProcess.Create(nil);
    try
      try
        P.Executable := Exe;
        P.Parameters.Add(TargetFile);
        P.Options := [];
        P.Execute;
        Result := True;
      except
        on E: Exception do AMessage := E.Message;
      end;
    finally
      P.Free;
    end;
  end;
end;

procedure TMultiArmForm.EditInMNoteClick(Sender: TObject);
var
  Msg: string;
begin
  if not EditInMNoteWithFile('', Msg) then
  begin
    if Msg <> '' then SetStatus(Msg, 2);
  end
  else if Msg <> '' then
    SetStatus(Msg, 1);
end;

procedure TMultiArmForm.IdeToggleClick(Sender: TObject);
var
  Err: string;
begin
  if FIdeServer = nil then Exit;
  if FIdeServer.Active then
  begin
    FIdeServer.StopServer;
    IdeButton.Caption := SuiteTr('Ligar IDE (MNote2)');
    Log(SuiteTr('Canal local da IDE desligado.'));
    SetStatus(SuiteTr('Canal local da IDE desligado.'), 1);
  end
  else if FIdeServer.Start(Err) then
  begin
    SaveMultiArmLanguageFile;
    IdeButton.Caption := SuiteTr('Desligar IDE (MNote2)');
    Log(Format(SuiteTr('Canal local da IDE ligado em 127.0.0.1:%d.'), [FIdeServer.Port]));
    SetStatus(Format(SuiteTr('Canal local da IDE ligado em 127.0.0.1:%d.'), [FIdeServer.Port]), 1);
  end
  else
  begin
    Log(Err);
    SetStatus(Err, 3);
  end;
end;

function TMultiArmForm.IdeApproval(const AProgramName, ASource: string): Boolean;
{ janela de tamanho fixo e texto com rolagem: num programa longo, a mensagem
  comum passaria da tela e esconderia o fim do programa e os botoes }
var
  L: TLabel; M: TMemo; Foot: TPanel; Y, N: TButton; Why: string;
begin
  FIdeDialog := TForm.CreateNew(nil);
  try
    FIdeDialog.Caption := SuiteTr('Confirmar execucao da IDE');
    FIdeDialog.Position := poScreenCenter;
    FIdeDialog.BorderStyle := bsSizeable;
    FIdeDialog.BorderIcons := [biSystemMenu];
    FIdeDialog.SetBounds(0, 0, 680, 480);
    FIdeDialog.Constraints.MinWidth := 420;
    FIdeDialog.Constraints.MinHeight := 260;
    L := TLabel.Create(FIdeDialog);
    L.Parent := FIdeDialog; L.Align := alTop; L.WordWrap := True; L.BorderSpacing.Around := 12;
    L.Caption := Format(SuiteTr('A IDE MNote2 pediu para executar "%s" no robo real. Autoriza este programa?'),
      [AProgramName]);
    Foot := TPanel.Create(FIdeDialog);
    Foot.Parent := FIdeDialog; Foot.Align := alBottom; Foot.Height := 52; Foot.BevelOuter := bvNone;
    N := TButton.Create(FIdeDialog);
    N.Parent := Foot; N.SetBounds(568, 10, 100, 32); N.Anchors := [akTop, akRight];
    N.Left := Foot.ClientWidth - 112;
    N.Caption := SuiteTr('Nao'); N.ModalResult := mrNo; N.Default := True; N.Cancel := True;
    Y := TButton.Create(FIdeDialog);
    Y.Parent := Foot; Y.SetBounds(N.Left - 112, 10, 100, 32); Y.Anchors := [akTop, akRight];
    Y.Caption := SuiteTr('Sim'); Y.ModalResult := mrYes;
    M := TMemo.Create(FIdeDialog);
    M.Parent := FIdeDialog; M.Align := alClient; M.ReadOnly := True; M.ScrollBars := ssAutoBoth;
    M.WordWrap := False; M.Font.Name := 'Consolas'; M.BorderSpacing.Left := 12; M.BorderSpacing.Right := 12;
    M.Lines.Text := ASource;
    FIdeDialog.ActiveControl := N;
    Result := FIdeDialog.ShowModal = mrYes;
    { a pessoa pode ter entrado com a pergunta aberta }
    if Result and not GuardAllowsMotion(Why) then
    begin
      Result := False;
      SetStatus(Why, 3);
    end;
  finally
    FreeAndNil(FIdeDialog);
  end;
end;

procedure TMultiArmForm.IdeStopRequested(Sender: TObject);
begin
  if FIdeDialog <> nil then FIdeDialog.ModalResult := mrNo;
  if FRunner <> nil then FRunner.Stop;
  if FCalForm <> nil then FCalForm.Cancel(SuiteTr('Parado pelo operador.'));
  if FDriver <> nil then FDriver.Stop;
  FTargetDirty := False;
  UpdateControls;
end;

procedure TMultiArmForm.IdeIdle(Sender: TObject);
var
  S: string;
begin
  if FDriver is TMASerialRobotDriver then TMASerialRobotDriver(FDriver).Poll;
  if (FIdeServer <> nil) and (FIdeServer.Busy <> FPrevIdeBusy) then UpdateControls;
  if FPascalRunner <> nil then
  begin
    if FPascalRunner.Busy <> FPrevPascalBusy then UpdateControls
    else if FPascalRunner.Busy and (ScriptLineLbl <> nil) then
    begin
      if FPascalRunner.State = mpsPaused then S := SuiteTr('pausado')
      else S := SuiteTr('executando');
      ScriptLineLbl.Caption := Format(SuiteTr('Linha: %d  |  %s'),
        [FPascalRunner.CurrentLine, S]);
    end;
  end;
  Application.ProcessMessages;
end;

function TMultiArmForm.MotionBusy: Boolean;
begin
  Result := ((FRunner <> nil) and FRunner.Busy) or
            ((FIdeServer <> nil) and FIdeServer.Busy) or
            ((FCalForm <> nil) and FCalForm.Busy) or
            ((FPascalRunner <> nil) and FPascalRunner.Busy);
end;

{ mudar camera, calibracao, area ou objeto no meio de um programa mudaria para
  onde o braco vai; e a captura atende a tela enquanto espera a imagem }
function TMultiArmForm.VisionLocked: Boolean;
begin
  Result := True;
  if MotionBusy then
    SetStatus(SuiteTr('Pare a execucao antes de usar as ferramentas da camera.'), 2)
  else if FVisionCapturing then
    SetStatus(SuiteTr('Aguarde a captura da camera.'), 2)
  else
    Result := False;
end;

function TMultiArmForm.IdeCheckBusy: Boolean;
var GuardErr: string;
begin
  Result := FVisionCapturing or ((FRunner <> nil) and FRunner.Busy) or
            ((FPascalRunner <> nil) and FPascalRunner.Busy) or
            ((FCalForm <> nil) and FCalForm.Busy) or
            ((FGuard <> nil) and FGuard.Enabled and (FGuard.MotionReady(GuardErr) = mrStop));
end;

procedure TMultiArmForm.IdeGetNames(ACameras, AAreas, AObjects: TStrings);
begin
  if FVisionStore = nil then Exit;
  FVisionStore.ListNames(ACameras, AAreas, AObjects);
end;

{ ---------------- equipamento real, simulacao e protocolos ---------------- }

function ProtocolsFile: string;
begin
  Result := SuiteConfigDir + 'multiarm_protocolos.json';
end;

procedure TMultiArmForm.LoadProtocols;
var E: string;
begin
  if not FileExists(ProtocolsFile) then Exit;
  if not FLib.LoadFromFile(ProtocolsFile, E) then
    Log(Format(SuiteTr('Protocolos do usuario nao carregados (%s): %s'), [ProtocolsFile, E]));
end;

procedure TMultiArmForm.SaveProtocols;
begin
  try
    ForceDirectories(ExtractFileDir(ProtocolsFile));
    FLib.SaveToFile(ProtocolsFile);
  except on E: Exception do
    Log(Format(SuiteTr('Nao foi possivel gravar os protocolos: %s'), [E.Message]));
  end;
end;

procedure TMultiArmForm.FillDialectBoxes;
var I, A, B: Integer; IdA, IdB: string;
begin
  IdA := ''; IdB := '';
  if SelectedDialect(DialectBox) <> nil then IdA := SelectedDialect(DialectBox).Id;
  if SelectedDialect(TransDialectBox) <> nil then IdB := SelectedDialect(TransDialectBox).Id;
  DialectBox.Items.Clear;
  TransDialectBox.Items.Clear;
  A := -1; B := -1;
  for I := 0 to FLib.DialectCount - 1 do
  begin
    DialectBox.Items.Add(FLib.Dialects[I].Name);
    TransDialectBox.Items.Add(FLib.Dialects[I].Name);
    if FLib.Dialects[I].Id = IdA then A := I;
    if FLib.Dialects[I].Id = IdB then B := I;
  end;
  if A < 0 then A := FLib.IndexOfDialect('padrao');
  if B < 0 then B := FLib.IndexOfDialect('doctor');
  DialectBox.ItemIndex := A;
  TransDialectBox.ItemIndex := B;
end;

function TMultiArmForm.SelectedDialect(ABox: TComboBox): TMADialect;
begin
  Result := nil;
  if (ABox = nil) or (ABox.ItemIndex < 0) or (ABox.ItemIndex >= FLib.DialectCount) then Exit;
  Result := FLib.Dialects[ABox.ItemIndex];
end;

function TMultiArmForm.MmPerStep: Double;
var V: Double;
begin
  Result := 0;
  if (FwMmStepEdit <> nil) and TryStrToFloat(StringReplace(Trim(FwMmStepEdit.Text), ',', '.', []), V, FS) and
    (V > 0) then
    Result := V;
end;

procedure TMultiArmForm.SetSimulation(ASimulate: Boolean);
begin
  if (FDriver <> nil) and ((FDriver.State <> rdsDisconnected) or MotionBusy) then
  begin
    SetStatus('Desconecte antes de trocar entre simulacao e equipamento.', 2);
    FUpdating := True;
    try SimBox.Checked := FSimulate; finally FUpdating := False; end;
    Exit;
  end;
  FSimulate := ASimulate;
  FUpdating := True;
  try SimBox.Checked := ASimulate; finally FUpdating := False; end;
  if ASimulate then CreateDriver('fake')
  else if DriverBox.ItemIndex >= 0 then CreateDriver(FDriverIds[DriverBox.ItemIndex])
  else CreateDriver(MA_DRIVER_DOCTOR);
  if ASimulate then
  begin
    Log(SuiteTr('Simulacao ligada: os movimentos aparecem so na vista.'));
    SetStatus('Simulacao ligada: nada e enviado ao equipamento.', 1);
  end
  else
  begin
    Log(SuiteTr('Simulacao desligada: o equipamento da etapa Conexao sera usado.'));
    SetStatus('Equipamento real: conecte na etapa 2.');
  end;
  UpdateControls;
end;

procedure TMultiArmForm.SimChange(Sender: TObject);
begin
  if FUpdating then Exit;
  SetSimulation(SimBox.Checked);
end;

procedure TMultiArmForm.PortsRefreshClick(Sender: TObject);
var Keep: string;
begin
  Keep := ExtractSerialPortName(PortBox.Text);
  QuerySerialPorts(PortBox.Items);
  if Keep <> '' then PortBox.Text := Keep
  else if PortBox.Items.Count > 0 then PortBox.ItemIndex := 0;
  if Sender <> nil then
    SetStatus(Format(SuiteTr('%d porta(s) serial encontrada(s).'), [PortBox.Items.Count]));
end;

procedure TMultiArmForm.DialectBoxChange(Sender: TObject);
begin
  if FUpdating then Exit;
  if SelectedDialect(DialectBox) <> nil then
    DriverInfo.Caption := SelectedDialect(DialectBox).Notes;
  SaveSettings;
end;

procedure TMultiArmForm.EditCommandsClick(Sender: TObject);
var Id: string;
begin
  Id := 'padrao';
  if SelectedDialect(DialectBox) <> nil then Id := SelectedDialect(DialectBox).Id;
  if (Pages.ActivePageIndex = PAGE_SCRIPT) and (SelectedDialect(TransDialectBox) <> nil) then
    Id := SelectedDialect(TransDialectBox).Id;
  if not EditProtocols(Self, FLib, Id) then Exit;
  SaveProtocols;
  FillDialectBoxes;
  Log(Format(SuiteTr('Protocolos e comandos salvos em %s.'), [ProtocolsFile]));
  SetStatus('Protocolos e comandos salvos.', 1);
end;

procedure TMultiArmForm.DriverTraffic(Sender: TObject; AOutgoing: Boolean; const ALine: string);
begin
  if AOutgoing then
  begin
    Log('> ' + ALine);
    MultiArmAudit.Write(acSerial, 'TX', ALine);
  end
  else if Copy(ALine, 1, 6) <> 'BRACO:' then
  begin
    Log('< ' + ALine);
    MultiArmAudit.Write(acSerial, 'RX', ALine);
  end;
end;

function TMultiArmForm.ConfirmPhysicalProfile: Boolean;
var M: TAIRobotModel;
begin
  M := FProg.Profile;
  Result := M.AllowedMode = ramPhysicalAllowed;
  if Result then Exit;
  if MessageDlg('MultiArm', Format(SuiteTr('O perfil "%s" foi feito so para simulacao e nao descreve um braco real ' +
    '(medidas e limites podem nao bater com o seu equipamento).'), [M.ModelName]) + LineEnding + LineEnding +
    SuiteTr('Liberar movimento fisico neste perfil? A liberacao fica gravada na sequencia.'),
    mtWarning, [mbYes, mbNo], 0) <> mrYes then
  begin
    SetStatus('Perfil so de simulacao: conexao cancelada.', 2);
    Exit(False);
  end;
  M.AllowedMode := ramPhysicalAllowed;
  FProg.Modified := True;
  Log(Format(SuiteTr('Movimento fisico liberado no perfil %s pelo operador.'), [M.ModelName]));
  Result := True;
end;

function TMultiArmForm.SetupRealDriver: Boolean;
var D: TMASerialRobotDriver; Dl: TMADialect; Port: string;
begin
  Result := False;
  if not (FDriver is TMASerialRobotDriver) then Exit;
  D := TMASerialRobotDriver(FDriver);
  Port := ExtractSerialPortName(PortBox.Text);
  if Port = '' then
  begin
    SetStatus('Escolha a porta serial do equipamento.', 3);
    Exit;
  end;
  if not (D is TMADoctorDriver) then
  begin
    Dl := SelectedDialect(DialectBox);
    if Dl = nil then begin SetStatus('Escolha o protocolo do braco.', 3); Exit; end;
    D.SetDialect(Dl);
  end;
  D.SourceMmPerStep := MmPerStep;
  if Assigned(MACreateSerialLink) then
    D.SetLink(MACreateSerialLink(Port, D.Dialect.BaudRate))
  else
    D.SetLink(TMASerialLink.Create(Port, D.Dialect.BaudRate));
  SaveSettings;
  Result := True;
end;

function TMultiArmForm.AuthorizePhysical: Boolean;
var Who: string;
begin
  Who := SysUtils.GetEnvironmentVariable({$IFDEF WINDOWS}'USERNAME'{$ELSE}'USER'{$ENDIF});
  if Who = '' then Who := 'operador';
  Result := MessageDlg('MultiArm - ' + SuiteTr('movimento fisico'),
    Format(SuiteTr('O braco "%s" VAI SE MOVER de verdade (%s).'), [FProg.Profile.ModelName, DriverBox.Text]) +
    LineEnding + LineEnding +
    SuiteTr('- area do braco e da esteira livre de pessoas e objetos;') + LineEnding +
    SuiteTr('- parada de emergencia (corte de energia) ao alcance: PARAR e Esc so param o envio de comandos;') +
    LineEnding + SuiteTr('- o comando em andamento termina no equipamento.') + LineEnding + LineEnding +
    SuiteTr('Autorizar o movimento fisico ate desconectar?'), mtWarning, [mbYes, mbNo], 0) = mrYes;
  if not Result then Exit;
  FDriver.AuthorizePhysicalMotion(Who);
  Log(Format(SuiteTr('Movimento fisico autorizado por %s.'), [Who]));
end;

{ ---------------- script de comandos ---------------- }

function TMultiArmForm.ScriptText: string;
begin
  Result := ScriptEdit.Text;
end;

procedure TMultiArmForm.SetScriptText(const AText: string);
begin
  ScriptEdit.Text := AText;
end;

procedure TMultiArmForm.ScriptFromSeqClick(Sender: TObject);
begin
  if not ConfirmScriptDiscard then Exit;
  ScriptEdit.Text := ProgramToScript(FProg);
  FScriptModified := False;
  SetStatus(Format(SuiteTr('Script gerado a partir de %d passo(s) da sequencia.'), [FProg.Count]), 1);
end;

procedure TMultiArmForm.ScriptToSequence;
var
  L: TMAScriptLines; Errs, Warns: TStringList; Tmp: TMAProgram; I: Integer; E: string;
begin
  if MotionBusy then begin SetStatus('Pare a sequencia antes de troca-la.', 2); Exit; end;
  Errs := TStringList.Create; Warns := TStringList.Create; Tmp := TMAProgram.Create;
  try
    if not ParseScript(ScriptEdit.Text, FLib.Macros, L, Errs) or
      not ScriptToProgram(L, FProg.Profile, MmPerStep, Tmp, Errs, Warns) then
    begin
      for I := 0 to Errs.Count - 1 do Log(Format(SuiteTr('Script: %s'), [Errs[I]]));
      SetStatus(Format(SuiteTr('%d problema(s) no script: %s'), [Errs.Count, Errs[0]]), 3);
      Exit;
    end;
    for I := 0 to Warns.Count - 1 do Log(Format(SuiteTr('Script: %s'), [Warns[I]]));
    if not Tmp.Validate(FProg.Profile, Errs) then
    begin
      for I := 0 to Errs.Count - 1 do Log(Format(SuiteTr('Script: %s'), [Errs[I]]));
      SetStatus(Format(SuiteTr('O script sai dos limites do robo: %s'), [Errs[0]]), 3);
      Exit;
    end;
    Tmp.Name := FProg.Name;
    Tmp.Description := FProg.Description;
    if not FProg.LoadFromJSON(Tmp.ToJSON, E) then begin SetStatus(E, 3); Exit; end;
    FProg.Modified := True;
    RefreshStepList;
    UpdateHeader;
    UpdateControls;
    SetStatus(Format(SuiteTr('Sequencia trocada pelo script: %d passo(s), limites conferidos.'), [FProg.Count]), 1);
  finally Tmp.Free; Warns.Free; Errs.Free; end;
end;

procedure TMultiArmForm.ScriptToSeqClick(Sender: TObject);
begin
  if (FProg.Count > 0) and (MessageDlg('MultiArm', SuiteTr('Trocar os passos da sequencia pelos do script?'),
    mtConfirmation, [mbYes, mbNo], 0) <> mrYes) then Exit;
  ScriptToSequence;
  if FProg.Count > 0 then ShowStep(PAGE_SEQ);
end;

procedure TMultiArmForm.ScriptOpenClick(Sender: TObject);
var D: TOpenDialog;
begin
  if not ConfirmScriptDiscard then Exit;
  D := TOpenDialog.Create(Self);
  try
    D.Filter := SuiteTr('Programa MultiArm') + ' (*.mpas;*.mas)|*.mpas;*.mas|' +
      SuiteTr('Texto') + ' (*.txt)|*.txt|*|*';
    if not D.Execute then Exit;
    ScriptEdit.Lines.LoadFromFile(D.FileName);
    FScriptFile := D.FileName;
    FScriptModified := False;
    SetStatus(Format(SuiteTr('Script aberto: %s'), [ExtractFileName(D.FileName)]), 1);
  finally D.Free; end;
end;

procedure TMultiArmForm.ScriptSaveClick(Sender: TObject);
var D: TSaveDialog;
begin
  D := TSaveDialog.Create(Self);
  try
    D.Filter := SuiteTr('Programa MultiArm') + ' (*.mpas;*.mas)|*.mpas;*.mas|' +
      SuiteTr('Texto') + ' (*.txt)|*.txt';
    D.DefaultExt := 'mpas';
    D.FileName := FScriptFile;
    D.Options := D.Options + [ofOverwritePrompt];
    if not D.Execute then Exit;
    ScriptEdit.Lines.SaveToFile(D.FileName);
    FScriptFile := D.FileName;
    FScriptModified := False;
    SetStatus(Format(SuiteTr('Script salvo: %s'), [ExtractFileName(D.FileName)]), 1);
  finally D.Free; end;
end;

function TMultiArmForm.TranslateScriptTo(const ADialectId: string): string;
var I: Integer;
begin
  I := FLib.IndexOfDialect(ADialectId);
  if I >= 0 then TransDialectBox.ItemIndex := I;
  ScriptTranslateClick(nil);
  Result := TransMemo.Text;
end;

procedure TMultiArmForm.ScriptTranslateClick(Sender: TObject);
var
  L: TMAScriptLines; Items: TMATransItems; Errs, Warns: TStringList; D: TMADialect; Ok: Boolean;
  I: Integer; T: string;
begin
  D := SelectedDialect(TransDialectBox);
  if D = nil then Exit;
  Errs := TStringList.Create; Warns := TStringList.Create;
  try
    Ok := ParseScript(ScriptEdit.Text, FLib.Macros, L, Errs) and
      TranslateScript(L, D, ContextFromModel(FProg.Profile, MmPerStep), Items, Errs, Warns);
    T := TransItemsToText(Items, True);
    for I := 0 to Warns.Count - 1 do T := T + '  // ' + SuiteTr('aviso') + ': ' + Warns[I] + LineEnding;
    for I := 0 to Errs.Count - 1 do T := T + '  // ' + SuiteTr('ERRO') + ': ' + Errs[I] + LineEnding;
    TransMemo.Text := T;
    if Ok then
      SetStatus(Format(SuiteTr('Traduzido para %s: %d linha(s), %d aviso(s).'),
        [D.Name, Length(Items), Warns.Count]), 1)
    else
      SetStatus(Format(SuiteTr('%d problema(s) na traducao para %s: %s'), [Errs.Count, D.Name, Errs[0]]), 3);
  finally Warns.Free; Errs.Free; end;
end;

procedure TMultiArmForm.ScriptTransCopyClick(Sender: TObject);
var L: TStringList; I: Integer;
begin
  L := TStringList.Create;
  try
    L.Text := TransMemo.Text;
    for I := L.Count - 1 downto 0 do
      if Copy(TrimLeft(L[I]), 1, 2) = '//' then L.Delete(I);
    Clipboard.AsText := L.Text;
  finally L.Free; end;
  SetStatus('Traducao copiada (sem as anotacoes).', 1);
end;

{ ---------------- Sobre, programa .mpas e visao ---------------- }

function TMultiArmForm.AboutText: string;
begin
  Result := 'MultiArm ' + MA_APP_VERSION + '  •  MultiSuite' + LineEnding +
    SuiteTr('Automacao com bracos roboticos') + LineEnding + LineEnding +
    SuiteTr('Interpretador de programas: PascalScript (RemObjects Software), incluido com o Lazarus.');
end;

procedure TMultiArmForm.AboutClick(Sender: TObject);
var
  Dlg: TForm;
  InfoLbl: TLabel;
  OkBtn: TButton;
begin
  Dlg := TForm.CreateNew(Self, 1);
  try
    Dlg.Caption := SuiteTr('Sobre o MultiArm');
    Dlg.Width := 460; Dlg.Height := 210;
    Dlg.Position := poOwnerFormCenter;
    Dlg.BorderStyle := bsDialog;
    Dlg.Color := clSuiteCard;
    Dlg.Font.Name := SUITE_FONT;
    Dlg.Font.Size := 10;

    InfoLbl := TLabel.Create(Dlg);
    InfoLbl.Parent := Dlg;
    InfoLbl.SetBounds(20, 20, 420, 110);
    InfoLbl.WordWrap := True;
    InfoLbl.Font.Color := clSuiteText;
    InfoLbl.Caption := AboutText;

    OkBtn := TButton.Create(Dlg);
    OkBtn.Parent := Dlg;
    OkBtn.SetBounds(340, 148, 100, 34);
    OkBtn.Caption := 'OK';
    OkBtn.ModalResult := mrOk;
    OkBtn.Default := True;
    Dlg.ShowModal;
  finally
    Dlg.Free;
  end;
end;

procedure TMultiArmForm.PascalCheckClick(Sender: TObject);
begin
  if FPascalRunner = nil then Exit;
  FPascalRunner.VisionStore := FVisionStore;
  if FPascalRunner.Check(ScriptEdit.Text) then
  begin
    if FPascalRunner.Message <> '' then Log(FPascalRunner.Message);
    SetStatus(SuiteTr('Programa Pascal valido.'), 1);
    Log(SuiteTr('Conferencia do programa: OK.'));
  end
  else
  begin
    SetStatus(FPascalRunner.Message, 3);
    Log(Format(SuiteTr('Erro ao conferir: %s'), [FPascalRunner.Message]));
  end;
end;

procedure TMultiArmForm.ScriptEditChanged(Sender: TObject);
begin
  FScriptModified := True;
end;

function TMultiArmForm.ConfirmScriptDiscard: Boolean;
begin
  if not FScriptModified then Exit(True);
  if Assigned(FOnAskScriptDiscard) then
    Exit(FOnAskScriptDiscard(Result) and Result);
  Result := MessageDlg(SuiteTr('Programa alterado'),
    SuiteTr('Descartar alteracoes nao salvas no script?'),
    mtConfirmation, [mbYes, mbNo], 0) = mrYes;
end;

function TMultiArmForm.PascalAsk(const AQuestion: string): Boolean;
begin
  if Assigned(FOnAskPascal) then
    Exit(FOnAskPascal(AQuestion));
  Result := MessageDlg(SuiteTr('Pergunta do programa'), AQuestion,
    mtConfirmation, [mbYes, mbNo], 0) = mrYes;
end;

procedure TMultiArmForm.LoadVisionStoreAtStartup;
var
  Path, BakPath, Err: string;
  Src, Dst: TFileStream;
begin
  if FVisionStore = nil then Exit;
  Path := TMAVisionStore.DefaultFilePath;
  if not FileExists(Path) then Exit;
  if not FVisionStore.LoadFromFile(Path, Err) then
  begin
    FVisionSaveBlocked := True;
    FVisionLoadError := Err;
    BakPath := Path + '.bak.' + IntToStr(GetTickCount64);
    try
      Src := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
      try
        Dst := TFileStream.Create(BakPath, fmCreate);
        try
          Dst.CopyFrom(Src, 0);
        finally
          Dst.Free;
        end;
      finally
        Src.Free;
      end;
      Log(Format(SuiteTr('Copia de seguranca do cadastro de visao salva em %s.'), [BakPath]));
    except
    end;
    Log(Format(SuiteTr('Erro ao ler cadastro de visao: %s. Gravacao bloqueada.'), [Err]));
    SetStatus(Format(SuiteTr('Erro ao ler cadastro de visao (%s): gravacao bloqueada.'), [Err]), 3);
  end;
end;

function TMultiArmForm.SaveVisionStore(out AError: string): Boolean;
begin
  AError := '';
  if FVisionStore = nil then Exit(False);
  if FVisionSaveBlocked then
  begin
    AError := Format(SuiteTr('Gravacao bloqueada para proteger o cadastro anterior (%s).'),
      [FVisionLoadError]);
    SetStatus(AError, 3);
    Log(AError);
    Exit(False);
  end;
  Result := FVisionStore.SaveToFile;
  if not Result then
  begin
    AError := SuiteTr('Falha ao gravar o cadastro de visao.');
    SetStatus(AError, 3);
    Log(AError);
  end;
end;

procedure TMultiArmForm.PascalRunClick(Sender: TObject);
var Err: string;
begin
  if FPascalRunner = nil then Exit;
  if MotionBusy or FVisionCapturing then
  begin
    SetStatus(SuiteTr('Ja existe uma execucao em andamento.'), 2);
    Exit;
  end;
  if not GuardAllowsMotion(Err) then begin SetStatus(Err, 3); Exit; end;
  if (FDriver <> nil) and (not FDriver.Simulated) then
  begin
    if not ConfirmPhysicalProfile then Exit;
    if not AuthorizePhysical then Exit;
    if not GuardAllowsMotion(Err) then begin SetStatus(Err, 3); Exit; end;
  end;
  FPascalRunner.VisionStore := FVisionStore;
  FPascalRunner.SequentialJoints := Pos('doctor.', FProg.Profile.Id) = 1;
  SetStatus(SuiteTr('Executando programa Pascal...'), 1);
  UpdateControls;
  FPascalRunner.Run(ScriptEdit.Text);
  if FPascalRunner.State = mpsFinished then
    SetStatus(SuiteTr('Programa Pascal concluido.'), 1)
  else if FPascalRunner.State = mpsStopped then
    SetStatus(SuiteTr('Programa Pascal parado.'), 2)
  else
  begin
    SetStatus(FPascalRunner.Message, 3);
    Log(Format(SuiteTr('Erro ao executar: %s'), [FPascalRunner.Message]));
  end;
  UpdateControls;
end;

procedure TMultiArmForm.PascalPauseClick(Sender: TObject);
var Err: string;
begin
  if FPascalRunner = nil then Exit;
  if FPascalRunner.State = mpsRunning then
    FPascalRunner.Pause
  else if FPascalRunner.State = mpsPaused then
  begin
    if not GuardAllowsMotion(Err) then begin SetStatus(Err, 3); Exit; end;
    FPascalRunner.Continue;
  end;
  UpdateControls;
end;

{ instalado: multiarm\samples ao lado do programa; na bin\ do projeto: ..\multiarm\samples;
  compilado em src\app: ..\..\samples }
function MultiArmSamplesDir(const AAppDir: string): string;
const
  PLACES: array[0..3] of string = ('multiarm/samples/visao', 'samples/visao',
    '../multiarm/samples/visao', '../../samples/visao');
var I: Integer;
begin
  for I := 0 to High(PLACES) do
  begin
    Result := ExpandFileName(IncludeTrailingPathDelimiter(AAppDir) + SetDirSeparators(PLACES[I]));
    if DirectoryExists(Result) then Exit;
  end;
  Result := '';
end;

procedure TMultiArmForm.ScriptSamplesClick(Sender: TObject);
var
  D: TOpenDialog;
  Cand: string;
begin
  if not ConfirmScriptDiscard then Exit;
  D := TOpenDialog.Create(Self);
  try
    D.Filter := SuiteTr('Programa MultiArm') + ' (*.mpas)|*.mpas|*|*';
    Cand := MultiArmSamplesDir(ExtractFileDir(ParamStr(0)));
    if Cand <> '' then D.InitialDir := Cand;
    if not D.Execute then Exit;
    ScriptEdit.Lines.LoadFromFile(D.FileName);
    FScriptFile := D.FileName;
    FScriptModified := False;
    SetStatus(Format(SuiteTr('Exemplo aberto: %s'), [ExtractFileName(D.FileName)]), 1);
  finally
    D.Free;
  end;
end;

procedure TMultiArmForm.SetShowCamView(AShow: Boolean);
begin
  if (CamView = nil) or (View = nil) then Exit;
  CamView.Visible := AShow;
  View.Visible := not AShow;
  if CamViewToggleBtn <> nil then
  begin
    if AShow then CamViewToggleBtn.Caption := SuiteTr('Vista: Braco')
    else CamViewToggleBtn.Caption := SuiteTr('Vista: Camera');
  end;
end;

procedure TMultiArmForm.CamViewToggleClick(Sender: TObject);
begin
  if CamView = nil then Exit;
  SetShowCamView(not CamView.Visible);
end;

procedure TMultiArmForm.RefreshVisionCombos;
var
  I: Integer;
  Sel, AreaSel: string;
  Cam: TMACameraEntry;
begin
  if (FVisionStore = nil) or (CamBox = nil) then Exit;
  Sel := CamBox.Text;
  CamBox.Items.Clear;
  for I := 0 to FVisionStore.CameraCount - 1 do
    CamBox.Items.Add(FVisionStore.CameraAt(I).Name);
  if (Sel <> '') and (CamBox.Items.IndexOf(Sel) >= 0) then
    CamBox.ItemIndex := CamBox.Items.IndexOf(Sel)
  else if CamBox.Items.Count > 0 then
    CamBox.ItemIndex := 0;
  if CamBox.ItemIndex >= 0 then
  begin
    Cam := FVisionStore.FindCamera(CamBox.Text);
    if Cam <> nil then
    begin
      CamView.CameraName := Cam.Name;
      CamNameEdit.Text := Cam.Name;
      case Cam.Kind of
        mckFile: begin CamKindBox.ItemIndex := 0; CamSourceEdit.Text := Cam.FilePath; end;
        mckWebcam: begin CamKindBox.ItemIndex := 1; CamSourceEdit.Text := IntToStr(Cam.CameraIndex); end;
        mckKinectV1: begin CamKindBox.ItemIndex := 2; CamSourceEdit.Text := IntToStr(Cam.CameraIndex); end;
      end;
      if CalInfoLbl <> nil then
      begin
        if Cam.Calibration.Valid then
          CalInfoLbl.Caption := Format(SuiteTr('Pontos: %d  |  erro medio %.2f mm (max %.2f)'),
            [Cam.Calibration.PointCount, Cam.Calibration.MeanError, Cam.Calibration.MaxError], FS)
        else
          CalInfoLbl.Caption := Format(SuiteTr('Pontos: %d  |  nao calibrada'),
            [Cam.Calibration.PointCount]);
      end;
    end;
  end;
  if DetAreaBox <> nil then
  begin
    AreaSel := DetAreaBox.Text;
    DetAreaBox.Items.Clear;
    for I := 0 to FVisionStore.AreaCount - 1 do
      DetAreaBox.Items.Add(FVisionStore.AreaAt(I).Name);
    if (AreaSel <> '') and (DetAreaBox.Items.IndexOf(AreaSel) >= 0) then
      DetAreaBox.ItemIndex := DetAreaBox.Items.IndexOf(AreaSel)
    else if DetAreaBox.Items.Count > 0 then
      DetAreaBox.ItemIndex := 0;
  end;
  if GuardAreaBox <> nil then
  begin
    AreaSel := GuardAreaBox.Text;
    GuardAreaBox.Items.Clear;
    for I := 0 to FVisionStore.AreaCount - 1 do
      GuardAreaBox.Items.Add(FVisionStore.AreaAt(I).Name);
    if (AreaSel <> '') and (GuardAreaBox.Items.IndexOf(AreaSel) >= 0) then
      GuardAreaBox.ItemIndex := GuardAreaBox.Items.IndexOf(AreaSel)
    else
      GuardAreaBox.ItemIndex := -1;   // quem escolhe a zona e o operador
  end;
  SyncCamSourceControls;
  RefreshDeviceMenus;
end;

procedure TMultiArmForm.SyncCamSourceControls;
var
  IsFile: Boolean;
begin
  if (CamKindBox = nil) or (CamSourceEdit = nil) then Exit;
  IsFile := CamKindBox.ItemIndex = 0;
  CamSourceEdit.Visible := IsFile;
  if CamDeviceBox <> nil then CamDeviceBox.Visible := not IsFile;
  if CamSourceLbl <> nil then
  begin
    if IsFile then CamSourceLbl.Caption := SuiteTr('Arquivo de imagem')
    else CamSourceLbl.Caption := SuiteTr('Dispositivo (webcam / Kinect)');
  end;
  if CamBrowseBtn <> nil then
  begin
    if IsFile then CamBrowseBtn.Caption := SuiteTr('Procurar...')
    else CamBrowseBtn.Caption := SuiteTr('Atualizar');
  end;
  if not IsFile then RefreshCamDeviceBox;
end;

procedure TMultiArmForm.RefreshCamDeviceBox;
var
  K: TMACameraSourceKind;
  Devs: TStringList;
  I, TargetIdx, MatchRow: Integer;
begin
  if (CamDeviceBox = nil) or (CamKindBox = nil) then Exit;
  if CamKindBox.ItemIndex = 2 then K := mckKinectV1
  else if CamKindBox.ItemIndex = 1 then K := mckWebcam
  else Exit;
  TargetIdx := StrToIntDef(Trim(CamSourceEdit.Text), 0);
  Devs := TStringList.Create;
  try
    ListAppCameraDevices(K, Devs);
    CamDeviceBox.Items.BeginUpdate;
    try
      CamDeviceBox.Items.Clear;
      MatchRow := -1;
      for I := 0 to Devs.Count - 1 do
      begin
        CamDeviceBox.Items.Add(Devs[I]);
        if ParseCameraDeviceIndex(Devs[I], -1) = TargetIdx then
          MatchRow := I;
      end;
      if CamDeviceBox.Items.Count = 0 then
      begin
        CamDeviceBox.Items.Add(Format(SuiteTr('%d - Padrao (nenhum detectado)'), [TargetIdx]));
        MatchRow := 0;
      end
      else if MatchRow < 0 then
      begin
        MatchRow := 0;
        CamSourceEdit.Text := IntToStr(ParseCameraDeviceIndex(CamDeviceBox.Items[0], 0));
      end;
      CamDeviceBox.ItemIndex := MatchRow;
    finally
      CamDeviceBox.Items.EndUpdate;
    end;
  finally
    Devs.Free;
  end;
end;

procedure TMultiArmForm.CamKindChange(Sender: TObject);
begin
  if FUpdating then Exit;
  if (CamKindBox <> nil) and (CamKindBox.ItemIndex in [1, 2]) then
    if StrToIntDef(Trim(CamSourceEdit.Text), -1) < 0 then
      CamSourceEdit.Text := '0';
  SyncCamSourceControls;
end;

procedure TMultiArmForm.CamDeviceChange(Sender: TObject);
var
  Idx: Integer;
begin
  if FUpdating or (CamDeviceBox = nil) or (CamDeviceBox.ItemIndex < 0) then Exit;
  Idx := ParseCameraDeviceIndex(CamDeviceBox.Text, 0);
  if CamSourceEdit <> nil then CamSourceEdit.Text := IntToStr(Idx);
end;

procedure TMultiArmForm.RefreshDeviceMenus;
var
  Devs: TStringList;
  ActiveCam: TMACameraEntry;
  ActiveKind: TMACameraSourceKind;
  ActiveIdx, I, DevIdx: Integer;
  HasActive: Boolean;

  procedure FillSub(AParent: TMenuItem; AKind: TMACameraSourceKind;
    const AEmptyText: string; AHandler: TNotifyEvent);
  var
    MI: TMenuItem;
    J: Integer;
  begin
    if AParent = nil then Exit;
    AParent.Clear;
    Devs.Clear;
    ListAppCameraDevices(AKind, Devs);
    if Devs.Count = 0 then
    begin
      MI := TMenuItem.Create(AParent);
      MI.Caption := SuiteTr(AEmptyText);
      MI.Enabled := False;
      AParent.Add(MI);
      Exit;
    end;
    for J := 0 to Devs.Count - 1 do
    begin
      DevIdx := ParseCameraDeviceIndex(Devs[J], J);
      MI := TMenuItem.Create(AParent);
      MI.Caption := Devs[J];
      MI.Tag := DevIdx;
      MI.RadioItem := True;
      MI.Checked := HasActive and (ActiveKind = AKind) and (ActiveIdx = DevIdx);
      MI.OnClick := AHandler;
      AParent.Add(MI);
    end;
  end;

begin
  if (MenuWebcam = nil) and (MenuKinect = nil) then Exit;
  HasActive := False;
  ActiveKind := mckFile;
  ActiveIdx := 0;
  if (FVisionStore <> nil) and (CamBox <> nil) and (CamBox.Text <> '') then
  begin
    ActiveCam := FVisionStore.FindCamera(CamBox.Text);
    if ActiveCam <> nil then
    begin
      HasActive := True;
      ActiveKind := ActiveCam.Kind;
      ActiveIdx := ActiveCam.CameraIndex;
    end;
  end;
  if not HasActive and (CamKindBox <> nil) then
  begin
    if CamKindBox.ItemIndex = 1 then
    begin
      HasActive := True;
      ActiveKind := mckWebcam;
      ActiveIdx := StrToIntDef(Trim(CamSourceEdit.Text), 0);
    end
    else if CamKindBox.ItemIndex = 2 then
    begin
      HasActive := True;
      ActiveKind := mckKinectV1;
      ActiveIdx := StrToIntDef(Trim(CamSourceEdit.Text), 0);
    end;
  end;
  Devs := TStringList.Create;
  try
    FillSub(MenuWebcam, mckWebcam, '(nenhuma webcam detectada)', @MenuSelectWebcamClick);
    FillSub(MenuKinect, mckKinectV1, '(nenhum Kinect detectado)', @MenuSelectKinectClick);
  finally
    Devs.Free;
  end;
  if MenuWebcam <> nil then
    MenuWebcam.Checked := HasActive and (ActiveKind = mckWebcam);
  if MenuKinect <> nil then
    MenuKinect.Checked := HasActive and (ActiveKind = mckKinectV1);
  I := 0;
  if I < 0 then Exit;
end;

function TMultiArmForm.SelectCameraDevice(AKind: TMACameraSourceKind;
  AIndex: Integer; const ALabel: string): Boolean;
var
  CamName, Desc: string;
begin
  Result := False;
  if VisionLocked then Exit;
  if CamNameEdit <> nil then CamName := Trim(CamNameEdit.Text)
  else CamName := '';
  if (CamName = '') and (CamBox <> nil) then CamName := Trim(CamBox.Text);
  if CamName = '' then CamName := 'cam_mesa';
  if ALabel <> '' then Desc := ALabel
  else if AKind = mckKinectV1 then Desc := Format('Kinect %d', [AIndex])
  else Desc := Format('Webcam %d', [AIndex]);
  if VisionSaveCamera(CamName, AKind, AIndex, '') then
  begin
    SetStatus(Format(SuiteTr('Dispositivo selecionado: %s'), [Desc]), 1);
    Log(Format(SuiteTr('Dispositivo de camera "%s": %s'), [CamName, Desc]));
    MultiArmAudit.Write(acVision, 'DISPOSITIVO_CAMERA', CamName + ' -> ' + Desc);
    Result := True;
  end;
end;

procedure TMultiArmForm.MenuSelectWebcamClick(Sender: TObject);
var
  MI: TMenuItem;
begin
  if not (Sender is TMenuItem) then Exit;
  MI := TMenuItem(Sender);
  SelectCameraDevice(mckWebcam, MI.Tag, MI.Caption);
end;

procedure TMultiArmForm.MenuSelectKinectClick(Sender: TObject);
var
  MI: TMenuItem;
begin
  if not (Sender is TMenuItem) then Exit;
  MI := TMenuItem(Sender);
  SelectCameraDevice(mckKinectV1, MI.Tag, MI.Caption);
end;

procedure TMultiArmForm.MenuSelectFileCamClick(Sender: TObject);
begin
  if VisionLocked then Exit;
  if CamKindBox <> nil then
  begin
    CamKindBox.ItemIndex := 0;
    SyncCamSourceControls;
  end;
  CamBrowseClick(Sender);
end;

procedure TMultiArmForm.MenuRefreshDevicesClick(Sender: TObject);
begin
  RefreshCamDeviceBox;
  RefreshDeviceMenus;
  SetStatus(SuiteTr('Lista de dispositivos de camera atualizada.'), 1);
end;

procedure TMultiArmForm.ExitMenuClick(Sender: TObject);
begin
  Close;
end;

{ ---------------- etapa Visao: ao vivo e calibracao do braco ---------------- }

function TMultiArmForm.CamLiveOn: Boolean;
begin
  Result := FCamLive <> nil;
end;

procedure TMultiArmForm.CamLiveOff;
begin
  if FCamLive = nil then Exit;
  if FCamLiveOwned then FCamLive.Free;
  FCamLive := nil; FCamLiveOwned := False;
  CamLiveBtn.Caption := SuiteTr('Ver ao vivo');
  if CamView.StatusText = SuiteTr('Ao vivo.') then CamView.StatusText := '';
  CamView.Invalidate;
end;

procedure TMultiArmForm.CamLiveClick(Sender: TObject);
var Src: TMACameraSource; Cam: TMACameraEntry; Owned, Ok: Boolean; Nam, Err: string;
begin
  if CamLiveOn then begin CamLiveOff; Exit; end;
  if FVisionCapturing then begin SetStatus('Aguarde a captura da camera.', 2); Exit; end;
  Nam := Trim(CamBox.Text);
  Cam := FVisionStore.FindCamera(Nam);
  if Cam = nil then begin SetStatus('Cadastre uma camera na etapa Visao.', 2); Exit; end;
  if Cam.Kind = mckKinectV1 then
  begin
    Ok := False;
    if Assigned(FOnConfirmKinect) then FOnConfirmKinect(Ok)
    else Ok := MessageDlg(SuiteTr('Kinect'), SuiteTr('Ao abrir o Kinect, o motor de inclinacao pode se mover. Continuar?'),
      mtConfirmation, [mbYes, mbNo], 0) = mrYes;
    if not Ok then begin SetStatus('Abertura do Kinect cancelada pelo operador.', 2); Exit; end;
  end;
  Err := '';
  Src := FVisionStore.AcquireCameraSource(Nam, Owned, Err);
  if Src = nil then begin SetStatus(Err, 3); Exit; end;
  if (AppSharedCams <> nil) and not (Src is TMASharedCameraReader) then
  begin
    Src := AppSharedCams.AcquireReader(Nam, Src, Owned);
    Owned := True;
  end;
  if not Src.Open then
  begin
    Err := Src.LastError;
    if Err = '' then Err := 'Falha ao abrir a camera.';
    if Owned then Src.Free;
    SetStatus(Err, 3);
    Exit;
  end;
  FCamLive := Src; FCamLiveOwned := Owned;
  FCamLiveTry := 0; FCamLiveFrame := GetTickCount64;
  CamView.CameraName := Nam;
  SetShowCamView(True);
  CamLiveBtn.Caption := SuiteTr('Parar video');
  SetStatus('Esperando a imagem da camera...');
end;

procedure TMultiArmForm.CamLivePoll;
var T: QWord; D: TAIDepthMap;
begin
  if (FCamLive = nil) or FCamLivePolling or FVisionCapturing then Exit;
  T := GetTickCount64;
  if T - FCamLiveTry < 80 then Exit;
  FCamLiveTry := T;
  FCamLivePolling := True;
  try
    if FCamLive.Grab and (FCamLive.State <> mcsNoSignal) and FCamLive.ReadFrame(FCamLiveImg, D) and (FCamLiveImg.Width > 0) then
    begin
      if CamView.StatusText <> SuiteTr('Ao vivo.') then
      begin
        CamView.StatusText := SuiteTr('Ao vivo.');
        CamView.ClearDetected;
        if CamView.Mode = ctmArmPoints then ArmCalPrompt else SetStatus('Ao vivo.', 1);
      end;
      FCamLiveFrame := T;
      CamView.SetImageAndDepth(FCamLiveImg, D);
    end
    else if T - FCamLiveFrame > 8000 then
    begin
      CamLiveOff;
      SetStatus('A camera nao mandou imagem nova.', 3);
    end;
  finally FCamLivePolling := False; end;
end;

{ pose que o programa acha que o braco tem; vazia sem o braco real habilitado }
function TMultiArmForm.ArmCalPose: TAIRobotJointValues;
begin
  Result := nil;
  if (FDriver is TMASerialRobotDriver) and (FDriver.State = rdsEnabled) then Result := Copy(FDriver.JointPositions);
end;

procedure TMultiArmForm.ArmCalReset;
begin
  FArmPose := nil;
  CamView.ArmMarks := nil;
  ArmCalLbl.Caption := '';
  CamView.Invalidate;
end;

procedure TMultiArmForm.ArmCalPrompt;
var N, K: Integer; S: string; M: TAIRobotModel;
begin
  M := FProg.Profile;
  N := Length(CamView.ArmMarks);
  if N > Length(FArmPlan.Joints) then
    S := SuiteTr('Pontos marcados. Clique em Calcular.')
  else
  begin
    if N = 0 then K := FArmPlan.Joints[0].Plan.JointIndex else K := FArmPlan.Joints[N - 1].Plan.JointIndex + 1;
    if K < M.JointCount then
      S := Format(SuiteTr('Ponto %d de %d: clique no eixo da junta %s.'), [N + 1, Length(FArmPlan.Joints) + 1, SuiteTr(M.Joints[K].Name)])
    else
      S := Format(SuiteTr('Ponto %d de %d: clique na ponta da garra, no meio dos dois dedos.'), [N + 1, Length(FArmPlan.Joints) + 1]);
  end;
  CamView.ArmHint := S;
  SetStatus(S, 1);
  CamView.Invalidate;
end;

procedure TMultiArmForm.ArmCalMarkClick(Sender: TObject);
begin
  if VisionLocked then Exit;
  FArmPlan := BuildPosePlan(FProg.Profile);
  if Length(FArmPlan.Joints) = 0 then begin SetStatus('Este braco nao pode ser medido pela foto.', 3); Exit; end;
  SetShowCamView(True);
  ArmCalReset;
  CamView.Mode := ctmArmPoints;
  if not CamView.HasImage and not CamLiveOn then
  begin
    CamLiveClick(nil);
    if not CamLiveOn then Exit;
  end;
  ArmCalPrompt;
end;

function SamePoseValues(const A, B: TAIRobotJointValues): Boolean;
var I: Integer;
begin
  Result := Length(A) = Length(B);
  if Result then for I := 0 to High(A) do if Abs(A[I] - B[I]) > 0.01 then Exit(False);
end;

procedure TMultiArmForm.ArmCalPoint(Sender: TObject; AU, AV: Double);
var Mk: TMACamMarks; N, K: Integer;
begin
  if VisionLocked or (Length(FArmPlan.Joints) = 0) then Exit;
  if FDriver.State = rdsMoving then begin SetStatus('Espere o braco parar para marcar os pontos.', 2); Exit; end;
  { completo ou de outra posicao: comeca de novo }
  if (Length(CamView.ArmMarks) > Length(FArmPlan.Joints)) or
    ((Length(CamView.ArmMarks) > 0) and not SamePoseValues(FArmPose, ArmCalPose)) then ArmCalReset;
  Mk := Copy(CamView.ArmMarks);
  N := Length(Mk);
  if N = 0 then FArmPose := ArmCalPose;
  SetLength(Mk, N + 1);
  Mk[N].U := AU; Mk[N].V := AV;
  if N = 0 then K := FArmPlan.Joints[0].Plan.JointIndex else K := FArmPlan.Joints[N - 1].Plan.JointIndex + 1;
  if K < FProg.Profile.JointCount then Mk[N].Text := SuiteTr(FProg.Profile.Joints[K].Name)
  else Mk[N].Text := SuiteTr('Garra');
  CamView.ArmMarks := Mk;
  ArmCalPrompt;
end;

procedure TMultiArmForm.ArmCalClearClick(Sender: TObject);
begin
  ArmCalReset;
  if CamView.Mode = ctmArmPoints then ArmCalPrompt;
end;

{ os pontos marcados viram a calibracao: o programa passa a mostrar e a usar os
  angulos da imagem. O braco nao se move }
procedure TMultiArmForm.ArmCalSolveClick(Sender: TObject);
var Ord_: TMAIntArray; P: TMAImagePoints; D: TAIDepthMap; I, N: Integer; Err, S: string; M: TAIRobotModel; R: TMAPoseReading;
begin
  if VisionLocked then Exit;
  if (Length(FArmPlan.Joints) = 0) or (Length(CamView.ArmMarks) <= Length(FArmPlan.Joints)) then
  begin
    SetStatus('Clique em Marcar no braco e marque todos os pontos antes de calcular.', 2);
    Exit;
  end;
  if (Length(FArmPose) > 0) and not SamePoseValues(FArmPose, ArmCalPose) then
  begin
    ArmCalReset;
    SetStatus('O braco mudou de posicao depois dos pontos. Marque de novo.', 2);
    Exit;
  end;
  M := FProg.Profile;
  Ord_ := ClickOrder(FArmPlan);
  P := nil;
  SetLength(P, Length(FArmPlan.Labels));
  for I := 0 to High(Ord_) do
  begin
    P[Ord_[I]].Found := True;
    P[Ord_[I]].X := CamView.ArmMarks[I].U; P[Ord_[I]].Y := CamView.ArmMarks[I].V;
  end;
  { com o Kinect ao vivo as distancias corrigem a camera fora de frente }
  D := nil;
  if CamLiveOn and not FCamLive.ReadDepthOnColor(D) then D := nil;
  if not FArmCal.MeasurePoints(FArmPlan, P, FArmPose, CamView.Image.Width, CamView.Image.Height, D, Err) then
  begin
    SetStatus(Err, 3);
    ArmCalLbl.Caption := '';
    Exit;
  end;
  S := '';
  for I := 0 to High(FArmCal.Readings) do
  begin
    R := FArmCal.Readings[I];
    if S <> '' then S := S + LineEnding;
    if Length(FArmPose) = 0 then
      S := S + Format(SuiteTr('%s: %.1f graus na imagem'), [SuiteTr(M.Joints[R.JointIndex].Name), R.Real], FS)
    else
      S := S + Format(SuiteTr('%s: imagem %.1f, programa %.1f'), [SuiteTr(M.Joints[R.JointIndex].Name), R.Real, R.Expected], FS);
  end;
  ArmCalLbl.Caption := S;
  Log(StringReplace(S, LineEnding, '; ', [rfReplaceAll]));
  if Length(FArmPose) = 0 then
  begin
    SetStatus('Angulos medidos, mas nada foi ajustado: conecte e habilite o braco real, marque os pontos e calcule de novo.', 2);
    Exit;
  end;
  N := ApplyPoseReadings(TMASerialRobotDriver(FDriver), M, FArmCal.Readings, @Log);
  if N > 0 then
  begin
    MultiArmAudit.Write(acMotion, 'CALIBRAR_BRACO', StringReplace(S, LineEnding, '; ', [rfReplaceAll]));
    CalPoseChanged(nil);
    SetStatus('Braco calibrado: o programa agora usa os angulos da imagem. Mova o braco e repita para conferir.', 1);
  end
  else
    SetStatus('O programa ja mostra os angulos da foto: nada para ajustar.', 1);
  { a conta ja foi usada: outro Calcular precisa de pontos novos }
  FArmPose := nil;
  CamView.ArmMarks := nil;
  CamView.Mode := ctmView;
  CamView.Invalidate;
end;

procedure TMultiArmForm.ArmCalRemoveClick(Sender: TObject);
begin
  if VisionLocked then Exit;
  if not (FDriver is TMASerialRobotDriver) then
  begin
    SetStatus('Desligue a simulacao para mexer na correcao do braco real.', 2);
    Exit;
  end;
  if FDriver.State = rdsMoving then begin SetStatus('Espere o braco parar.', 2); Exit; end;
  if RemoveServoCal(TMASerialRobotDriver(FDriver), FProg.Profile) = 0 then
  begin
    SetStatus('O braco nao tem calibracao guardada.');
    Exit;
  end;
  ArmCalReset;
  CalPoseChanged(nil);
  SetStatus('Calibracao do braco removida.', 1);
end;

{ ---------------- calibracao dos servos pela camera ---------------- }

function TMultiArmForm.CalDriver: TAIRobotDriver;
begin
  Result := FDriver;
end;

function TMultiArmForm.CalModel: TAIRobotModel;
begin
  Result := FProg.Profile;
end;

function TMultiArmForm.CalMayStart(out AReason: string): Boolean;
begin
  AReason := '';
  Result := not MotionBusy and not FVisionCapturing and not FSerialBusy;
  if not Result then AReason := SuiteTr('Pare a execucao antes de usar as ferramentas da camera.')
  else Result := GuardAllowsMotion(AReason);
end;

{ o alvo antigo levaria o braco de volta para o angulo sem correcao }
procedure TMultiArmForm.CalPoseChanged(Sender: TObject);
begin
  if FDriver.State = rdsDisconnected then Exit;
  CopyPoseClick(nil);
end;

procedure TMultiArmForm.CalBusyChanged(Sender: TObject);
begin
  UpdateControls;
end;

procedure TMultiArmForm.ServoCalClick(Sender: TObject);
var H: TMAServoCalHost;
begin
  if (FCalForm <> nil) and (FCalForm.Visible or FCalForm.Busy) then
  begin
    FCalForm.Show;
    Exit;
  end;
  FreeAndNil(FCalForm);   // perfil, cameras e idioma podem ter mudado
  H := Default(TMAServoCalHost);
  H.Driver := @CalDriver; H.Model := @CalModel;
  H.Vision := FVisionStore;
  H.MayStart := @CalMayStart; H.MayMove := @GuardAllowsMotion;
  H.Confirm := @ConfirmConnect; H.Log := @Log;
  H.StopClick := @StopClick; H.BusyChanged := @CalBusyChanged; H.ShowLive := @LiveClick;
  H.PoseChanged := @CalPoseChanged;
  FCalForm := TMAServoCalForm.CreateFor(nil, H);
  FCalForm.Show;
end;

{ abre ja ligada: o clique do operador e o pedido para mostrar a camera }
procedure TMultiArmForm.LiveClick(Sender: TObject);
var H: TMAServoCalHost; Cam: string;
begin
  if (FLiveForm <> nil) and FLiveForm.Live then
  begin
    FLiveForm.Show;
    Exit;
  end;
  FreeAndNil(FLiveForm);   // cameras e idioma podem ter mudado
  H := Default(TMAServoCalHost);
  H.Driver := @CalDriver; H.Model := @CalModel;
  H.Vision := FVisionStore; H.Log := @Log; H.StopClick := @StopClick;
  FLiveForm := TMALiveForm.CreateFor(nil, H);
  FLiveForm.Show;
  Cam := '';
  if (FCalForm <> nil) and FCalForm.Visible then Cam := FCalForm.CameraField.Text;
  FLiveForm.TurnOn(Cam);
end;

procedure TMultiArmForm.SettingsMenuClick(Sender: TObject);
var
  Dlg: TForm;
  PortEd: TComboBox;
  MmEd, MNoteEd: TEdit;
  SimChk: TCheckBox;
  SaveBtn, CancelBtn: TButton;
begin
  Dlg := TForm.CreateNew(Self, 1);
  try
    Dlg.Caption := SuiteTr('Parametros');
    Dlg.Width := 480; Dlg.Height := 300;
    Dlg.Position := poOwnerFormCenter;
    Dlg.BorderStyle := bsDialog;
    Dlg.Color := clSuiteCard;
    Dlg.Font.Name := SUITE_FONT;
    Dlg.Font.Size := 10;

    Lbl(Dlg, SuiteTr('Porta serial padrao'), 20, 18, 200, 18);
    PortEd := TComboBox.Create(Dlg);
    PortEd.Parent := Dlg;
    PortEd.SetBounds(20, 40, 210, 28);
    if PortBox <> nil then
    begin
      PortEd.Items.Assign(PortBox.Items);
      PortEd.Text := PortBox.Text;
    end;

    Lbl(Dlg, SuiteTr('Passo da esteira (mm/passo)'), 250, 18, 210, 18);
    MmEd := TEdit.Create(Dlg);
    MmEd.Parent := Dlg;
    MmEd.SetBounds(250, 40, 210, 28);
    if FwMmStepEdit <> nil then MmEd.Text := FwMmStepEdit.Text;

    SimChk := TCheckBox.Create(Dlg);
    SimChk.Parent := Dlg;
    SimChk.SetBounds(20, 86, 440, 24);
    SimChk.Caption := SuiteTr('Simulacao (sem equipamento)');
    if SimBox <> nil then SimChk.Checked := SimBox.Checked;

    Lbl(Dlg, SuiteTr('Executavel do MNote2 (IDE)'), 20, 124, 440, 18);
    MNoteEd := TEdit.Create(Dlg);
    MNoteEd.Parent := Dlg;
    MNoteEd.SetBounds(20, 146, 440, 28);
    MNoteEd.Text := FMNote2Exe;

    SaveBtn := TButton.Create(Dlg);
    SaveBtn.Parent := Dlg;
    SaveBtn.SetBounds(250, 232, 100, 34);
    SaveBtn.Caption := SuiteTr('Salvar');
    SaveBtn.ModalResult := mrOk;
    SaveBtn.Default := True;

    CancelBtn := TButton.Create(Dlg);
    CancelBtn.Parent := Dlg;
    CancelBtn.SetBounds(360, 232, 100, 34);
    CancelBtn.Caption := SuiteTr('Cancelar');
    CancelBtn.ModalResult := mrCancel;
    CancelBtn.Cancel := True;

    if Dlg.ShowModal = mrOk then
    begin
      if PortBox <> nil then PortBox.Text := Trim(PortEd.Text);
      if FwPortBox <> nil then FwPortBox.Text := Trim(PortEd.Text);
      if FwMmStepEdit <> nil then FwMmStepEdit.Text := Trim(MmEd.Text);
      FMNote2Exe := Trim(MNoteEd.Text);
      if (SimBox <> nil) and (SimBox.Checked <> SimChk.Checked) and not MotionBusy then
        SimBox.Checked := SimChk.Checked;
      SaveSettings;
      MultiArmAudit.Write(acSettings, 'PARAMETROS', 'Porta=' + Trim(PortEd.Text) + ' Sim=' + BoolToStr(SimChk.Checked, True));
      SetStatus(SuiteTr('Parametros salvos.'), 1);
    end;
  finally
    Dlg.Free;
  end;
end;

procedure TMultiArmForm.AuditMenuClick(Sender: TObject);
var
  Dlg: TForm;
  EnChk: TCheckBox;
  CatChks: array[TMAAuditCategory] of TCheckBox;
  C: TMAAuditCategory;
  Y, Col: Integer;
  PathLbl: TLabel;
  LogView: TMemo;
  ClearBtn, SaveBtn, CloseBtn: TButton;
  Cfg: TMAAuditConfig;
begin
  Cfg := MultiArmAudit.Config;
  Dlg := TForm.CreateNew(Self, 1);
  try
    Dlg.Caption := SuiteTr('Auditoria (auditarm.log)');
    Dlg.Width := 680; Dlg.Height := 520;
    Dlg.Position := poOwnerFormCenter;
    Dlg.BorderStyle := bsDialog;
    Dlg.Color := clSuiteCard;
    Dlg.Font.Name := SUITE_FONT;
    Dlg.Font.Size := 10;

    EnChk := TCheckBox.Create(Dlg);
    EnChk.Parent := Dlg;
    EnChk.SetBounds(18, 16, 420, 24);
    EnChk.Caption := SuiteTr('Ativar registro de auditoria (auditarm.log)');
    EnChk.Checked := Cfg.Enabled;

    PathLbl := Lbl(Dlg, Cfg.LogFile, 18, 44, 644, 18);
    PathLbl.Font.Color := clSuiteMuted;

    Col := 0;
    Y := 72;
    for C := Low(TMAAuditCategory) to High(TMAAuditCategory) do
    begin
      CatChks[C] := TCheckBox.Create(Dlg);
      CatChks[C].Parent := Dlg;
      CatChks[C].SetBounds(18 + Col * 324, Y, 314, 24);
      CatChks[C].Caption := SuiteTr(AuditCategoryTitle(C));
      CatChks[C].Checked := C in Cfg.Categories;
      if Col = 0 then Col := 1
      else begin Col := 0; Inc(Y, 26); end;
    end;
    if Col = 1 then Inc(Y, 26);

    Lbl(Dlg, SuiteTr('Ultimos registros'), 18, Y + 6, 300, 18);
    LogView := TMemo.Create(Dlg);
    LogView.Parent := Dlg;
    LogView.SetBounds(18, Y + 28, 644, 464 - (Y + 28) - 12);
    LogView.ReadOnly := True;
    LogView.ScrollBars := ssBoth;
    LogView.WordWrap := False;
    LogView.Font.Name := 'Consolas';
    LogView.Font.Size := 9;
    LogView.Lines.Text := MultiArmAudit.ReadTail(200);

    ClearBtn := TButton.Create(Dlg);
    ClearBtn.Parent := Dlg;
    ClearBtn.SetBounds(18, 472, 120, 34);
    ClearBtn.Caption := SuiteTr('Limpar log');
    ClearBtn.ModalResult := mrRetry;

    SaveBtn := TButton.Create(Dlg);
    SaveBtn.Parent := Dlg;
    SaveBtn.SetBounds(452, 472, 100, 34);
    SaveBtn.Caption := SuiteTr('Salvar');
    SaveBtn.ModalResult := mrOk;
    SaveBtn.Default := True;

    CloseBtn := TButton.Create(Dlg);
    CloseBtn.Parent := Dlg;
    CloseBtn.SetBounds(562, 472, 100, 34);
    CloseBtn.Caption := SuiteTr('Fechar');
    CloseBtn.ModalResult := mrCancel;
    CloseBtn.Cancel := True;

    case Dlg.ShowModal of
      mrRetry:
        begin
          MultiArmAudit.Clear;
          SetStatus(SuiteTr('Log de auditoria limpo.'), 1);
        end;
      mrOk:
        begin
          Cfg.Enabled := EnChk.Checked;
          Cfg.Categories := [];
          for C := Low(TMAAuditCategory) to High(TMAAuditCategory) do
            if CatChks[C].Checked then Include(Cfg.Categories, C);
          MultiArmAudit.Configure(Cfg);
          SaveSettings;
          MultiArmAudit.Write(acSettings, 'AUDITORIA', 'Opcoes atualizadas');
          SetStatus(SuiteTr('Opcoes de auditoria salvas.'), 1);
        end;
    end;
  finally
    Dlg.Free;
  end;
end;

{ a camera salva ou capturada passa a ser a escolhida; sem isso a tela voltava para
  a primeira, e o Salvar seguinte gravava por cima dela }
procedure TMultiArmForm.SelectVisionCamera(const AName: string);
begin
  if CamBox = nil then Exit;
  if CamBox.Items.IndexOf(AName) < 0 then CamBox.Items.Add(AName);
  CamBox.ItemIndex := CamBox.Items.IndexOf(AName);
  RefreshVisionCombos;
end;

procedure TMultiArmForm.CamBoxChange(Sender: TObject);
begin
  CamLiveOff;
  { a imagem na tela e de outra camera: calibrar sobre ela seria um erro }
  if (CamView <> nil) and not SameText(CamView.CameraName, CamBox.Text) then CamView.ClearImage;
  RefreshVisionCombos;
end;

procedure TMultiArmForm.CamBrowseClick(Sender: TObject);
var
  D: TOpenDialog;
begin
  if (CamKindBox <> nil) and (CamKindBox.ItemIndex in [1, 2]) then
  begin
    RefreshCamDeviceBox;
    RefreshDeviceMenus;
    SetStatus(SuiteTr('Lista de dispositivos de camera atualizada.'), 1);
    Exit;
  end;
  D := TOpenDialog.Create(Self);
  try
    D.Filter := SuiteTr('Imagens') + ' (*.png;*.jpg;*.jpeg;*.bmp)|*.png;*.jpg;*.jpeg;*.bmp|*|*';
    if D.Execute then
    begin
      CamKindBox.ItemIndex := 0;
      CamSourceEdit.Text := D.FileName;
      SyncCamSourceControls;
    end;
  finally
    D.Free;
  end;
end;

function TMultiArmForm.VisionSaveCamera(const AName: string;
  AKind: TMACameraSourceKind; AIndex: Integer; const AFilePath: string): Boolean;
var
  OldCam: TMACameraEntry;
  ChangedTypeOrIdx: Boolean;
  SaveErr: string;
begin
  Result := False;
  if (FVisionStore = nil) or (Trim(AName) = '') then Exit;
  OldCam := FVisionStore.FindCamera(Trim(AName));
  ChangedTypeOrIdx := (OldCam <> nil) and ((OldCam.Kind <> AKind) or (OldCam.CameraIndex <> AIndex));
  OldCam := FVisionStore.AddOrUpdateCamera(Trim(AName), AKind, AIndex, AFilePath);
  if ChangedTypeOrIdx and (OldCam <> nil) then
  begin
    OldCam.Calibration.Clear;
    OldCam.HasEmptyTable := False;
    SetLength(OldCam.EmptyDepth, 0);
    if CamView <> nil then CamView.ClearImage;
    SetStatus(SuiteTr('Tipo ou indice da camera alterado: calibre a mesa novamente.'), 2);
  end;
  if not SaveVisionStore(SaveErr) then Exit;
  if (CamView <> nil) and not SameText(CamView.CameraName, Trim(AName)) then CamView.ClearImage;
  SelectVisionCamera(OldCam.Name);
  Result := True;
end;

procedure TMultiArmForm.VisionSaveCamClick(Sender: TObject);
var
  K: TMACameraSourceKind;
  Idx: Integer;
  Path: string;
begin
  if VisionLocked then Exit;
  Idx := 0; Path := '';
  case CamKindBox.ItemIndex of
    1: begin K := mckWebcam; Idx := StrToIntDef(Trim(CamSourceEdit.Text), 0); end;
    2: begin K := mckKinectV1; Idx := StrToIntDef(Trim(CamSourceEdit.Text), 0); end;
  else
    K := mckFile; Path := Trim(CamSourceEdit.Text);
  end;
  if Trim(CamNameEdit.Text) = '' then
  begin
    SetStatus(SuiteTr('Informe o nome da camera.'), 2);
    Exit;
  end;
  CamLiveOff;
  SetStatus('');
  { VisionSaveCamera ja explica quando a gravacao falha ou a calibracao foi apagada }
  if VisionSaveCamera(CamNameEdit.Text, K, Idx, Path) and (StatusText = '') then
    SetStatus(Format(SuiteTr('Camera "%s" salva.'), [Trim(CamNameEdit.Text)]), 1);
end;

function TMultiArmForm.VisionCapture(const ACamName: string; out AError: string): Boolean;
var
  Cam: TMACameraEntry;
  Src: TMACameraSource;
  Owned, ConfirmKinect, GotFrame: Boolean;
  Img: TAIVisionImage;
  Depth: TAIDepthMap;
  StartTick: QWord;
begin
  Result := False;
  AError := '';
  if FVisionStore = nil then Exit;
  Cam := FVisionStore.FindCamera(ACamName);
  if (Cam <> nil) and (Cam.Kind = mckKinectV1) then
  begin
    ConfirmKinect := False;
    if Assigned(FOnConfirmKinect) then
      FOnConfirmKinect(ConfirmKinect)
    else
      ConfirmKinect := MessageDlg(SuiteTr('Kinect'),
        SuiteTr('Ao abrir o Kinect, o motor de inclinacao pode se mover. Continuar?'),
        mtConfirmation, [mbYes, mbNo], 0) = mrYes;
    if not ConfirmKinect then
    begin
      AError := SuiteTr('Abertura do Kinect cancelada pelo operador.');
      Exit;
    end;
  end;
  Src := FVisionStore.AcquireCameraSource(ACamName, Owned, AError);
  if Src = nil then Exit;
  if (AppSharedCams <> nil) and (not (Src is TMASharedCameraReader)) then
  begin
    Src := AppSharedCams.AcquireReader(ACamName, Src, Owned);
    Owned := True;
  end;
  Img := TAIVisionImage.Create(0, 0);
  FVisionCapturing := True;
  try
    if not Src.Open then
    begin
      AError := Src.LastError;
      if AError = '' then AError := SuiteTr('Falha ao abrir a camera.');
      Exit;
    end;
    GotFrame := False;
    StartTick := GetTickCount64;
    while not GotFrame do
    begin
      if Src.Grab and Src.ReadFrame(Img, Depth) then
      begin
        GotFrame := True;
        Break;
      end;
      if (Cam <> nil) and (Cam.Kind = mckFile) then Break;
      if GetTickCount64 - StartTick >= 2000 then Break;
      Application.ProcessMessages;
      Sleep(40);
    end;
    if not GotFrame then
    begin
      AError := Src.LastError;
      if AError = '' then AError := SuiteTr('Falha ao capturar quadro da camera.');
      Exit;
    end;
    if CamView <> nil then
    begin
      if Cam <> nil then SelectVisionCamera(Cam.Name);
      CamView.CameraName := Trim(ACamName);
      if Src.IsSimulated then
        CamView.StatusText := SuiteTr('Simulada')
      else
        CamView.StatusText := '';
      CamView.SetImageAndDepth(Img, Depth);
      CamView.ClearDetected;
    end;
    Result := True;
  finally
    FVisionCapturing := False;
    if Owned then Src.Free;
    Img.Free;
  end;
end;

procedure TMultiArmForm.VisionCaptureClick(Sender: TObject);
var
  Err, Nam: string;
begin
  if VisionLocked then Exit;
  Nam := Trim(CamNameEdit.Text);
  if Nam = '' then Nam := Trim(CamBox.Text);
  if VisionCapture(Nam, Err) then
  begin
    SetShowCamView(True);
    SetStatus(Format(SuiteTr('Quadro capturado de "%s".'), [Nam]), 1);
  end
  else
    SetStatus(Err, 3);
end;

function TMultiArmForm.VisionAddCalPoint(const ACamName: string;
  AU, AV, AX, AY: Double; out AError: string): Boolean;
var
  Cam: TMACameraEntry;
begin
  Result := False;
  AError := '';
  if FVisionStore = nil then Exit;
  Cam := FVisionStore.FindCamera(ACamName);
  if Cam = nil then
  begin
    AError := Format(SuiteTr('Camera nao cadastrada: %s'), [ACamName]);
    Exit;
  end;
  Cam.Calibration.AddPoint(AU, AV, AX, AY);
  RefreshVisionCombos;
  Result := True;
end;

function TMultiArmForm.VisionSolveCal(const ACamName: string;
  out AMeanErr, AMaxErr: Double; out AError: string): Boolean;
var
  Cam: TMACameraEntry;
  W, H: Integer;
begin
  Result := False;
  AMeanErr := 0; AMaxErr := 0; AError := '';
  if FVisionStore = nil then Exit;
  Cam := FVisionStore.FindCamera(ACamName);
  if Cam = nil then
  begin
    AError := Format(SuiteTr('Camera nao cadastrada: %s'), [ACamName]);
    Exit;
  end;
  W := 640; H := 480;
  if (CamView <> nil) and CamView.HasImage then
  begin
    W := CamView.Image.Width;
    H := CamView.Image.Height;
  end;
  Result := Cam.Calibration.Solve(W, H, AError);
  if Result then
  begin
    AMeanErr := Cam.Calibration.MeanError;
    AMaxErr := Cam.Calibration.MaxError;
    if not SaveVisionStore(AError) then Exit(False);
    RefreshVisionCombos;
  end;
end;

procedure TMultiArmForm.VisionCalModeClick(Sender: TObject);
begin
  if VisionLocked then Exit;
  if CamView = nil then Exit;
  SetShowCamView(True);
  CamView.Mode := ctmCalibrate;
  SetStatus(SuiteTr('Clique em 4 ou mais pontos na imagem informando X e Y do robo.'), 1);
end;

procedure TMultiArmForm.VisionCalSolveClick(Sender: TObject);
var
  MeanE, MaxE: Double;
  Err, Nam: string;
begin
  if VisionLocked then Exit;
  Nam := Trim(CamNameEdit.Text);
  if Nam = '' then Nam := Trim(CamBox.Text);
  if VisionSolveCal(Nam, MeanE, MaxE, Err) then
    SetStatus(Format(SuiteTr('Mesa calibrada: erro medio %.2f mm (max %.2f mm).'), [MeanE, MaxE], FS), 1)
  else
    SetStatus(Err, 3);
end;

procedure TMultiArmForm.VisionCalClearClick(Sender: TObject);
var
  Cam: TMACameraEntry;
  Err: string;
begin
  if VisionLocked then Exit;
  if FVisionStore = nil then Exit;
  Cam := FVisionStore.FindCamera(Trim(CamNameEdit.Text));
  if Cam = nil then Exit;
  Cam.Calibration.Clear;
  SaveVisionStore(Err);
  RefreshVisionCombos;
  if CamView <> nil then CamView.Invalidate;
end;

procedure TMultiArmForm.CamViewCalClick(Sender: TObject; AU, AV: Double);
var
  RX, RY: Double;
  Cam: TMACameraEntry;
  I: Integer;
  Err: string;
begin
  if VisionLocked then Exit;
  if not ParseNum(CalXEdit, 'X robo', RX) then Exit;
  if not ParseNum(CalYEdit, 'Y robo', RY) then Exit;
  Cam := FVisionStore.FindCamera(CamView.CameraName);
  if Cam <> nil then
    for I := 0 to Cam.Calibration.PointCount - 1 do
      if SameValue(Cam.Calibration[I].X, RX, 0.01) and SameValue(Cam.Calibration[I].Y, RY, 0.01) then
      begin
        SetStatus(Format(SuiteTr('X %.1f, Y %.1f ja foi usado no ponto %d. Digite a posicao deste ponto na mesa antes de clicar.'),
          [RX, RY, I + 1], FS), 2);
        Exit;
      end;
  if VisionAddCalPoint(CamView.CameraName, AU, AV, RX, RY, Err) then
    Log(Format(SuiteTr('Ponto de calibracao: pixel (%.0f, %.0f) -> robo (%.1f, %.1f) mm.'),
      [AU, AV, RX, RY], FS))
  else
    SetStatus(Err, 3);
end;

function TMultiArmForm.VisionSaveEmptyTable(const ACamName: string; out AError: string): Boolean;
var
  Cam: TMACameraEntry;
begin
  Result := False;
  AError := '';
  if (FVisionStore = nil) or (CamView = nil) or (not CamView.HasImage) then
  begin
    AError := SuiteTr('Capture uma imagem da mesa vazia antes de guardar.');
    Exit;
  end;
  Cam := FVisionStore.FindCamera(ACamName);
  if Cam = nil then
  begin
    AError := Format(SuiteTr('Camera nao cadastrada: %s'), [ACamName]);
    Exit;
  end;
  Cam.EmptyImage.Assign(CamView.Image);
  Cam.EmptyDepth := Copy(CamView.Depth);
  Cam.HasEmptyTable := True;
  FVisionStore.Detector.SetEmptyTable(Cam.EmptyImage, Cam.EmptyDepth);
  if not SaveVisionStore(AError) then Exit;
  Result := True;
end;

procedure TMultiArmForm.VisionEmptyTableClick(Sender: TObject);
var
  Err, Nam: string;
begin
  if VisionLocked then Exit;
  Nam := Trim(CamNameEdit.Text);
  if Nam = '' then Nam := Trim(CamBox.Text);
  if VisionSaveEmptyTable(Nam, Err) then
    SetStatus(SuiteTr('Foto da mesa vazia guardada.'), 1)
  else
    SetStatus(Err, 3);
end;

function TMultiArmForm.VisionDrawAreaFromPixels(const ACamName, AAreaName: string;
  U1, V1, U2, V2: Double; out ACodeLine, AError: string): Boolean;
var
  Poly: TAIPolygon2D;
  Nam, EscNam: string;
begin
  Result := False;
  ACodeLine := '';
  AError := '';
  Nam := Trim(AAreaName);
  if Nam = '' then
  begin
    AError := SuiteTr('Informe o nome da area.');
    Exit;
  end;
  if (FVisionStore = nil) or (CamView = nil) then Exit;
  CamView.CameraName := Trim(ACamName);
  if not CamView.BuildAreaPolygonFromPixels(U1, V1, U2, V2, Poly, AError) then Exit;
  if not FVisionStore.DefineArea(Nam, Poly, AError) then Exit;
  if not SaveVisionStore(AError) then Exit;
  EscNam := StringReplace(Nam, '''', '''''', [rfReplaceAll]);
  ACodeLine := Format('Areas.Definir(''%s'', [%.1f, %.1f, %.1f, %.1f, %.1f, %.1f, %.1f, %.1f]);',
    [EscNam, Poly[0].X, Poly[0].Y, Poly[1].X, Poly[1].Y,
     Poly[2].X, Poly[2].Y, Poly[3].X, Poly[3].Y], FS);
  if AreaLineEdit <> nil then AreaLineEdit.Text := ACodeLine;
  try Clipboard.AsText := ACodeLine; except end;
  RefreshVisionCombos;
  CamView.Invalidate;
  Result := True;
end;

procedure TMultiArmForm.VisionDrawAreaClick(Sender: TObject);
begin
  if VisionLocked then Exit;
  if CamView = nil then Exit;
  SetShowCamView(True);
  CamView.Mode := ctmDrawArea;
  SetStatus(SuiteTr('Arraste um retangulo sobre a imagem para definir a area.'), 1);
end;

procedure TMultiArmForm.CamViewAreaDrawn(Sender: TObject; const APoly: TAIPolygon2D);
var
  Nam, EscNam, Err, CodeLine: string;
begin
  if VisionLocked then Exit;
  Nam := Trim(AreaNameEdit.Text);
  if Nam = '' then Nam := 'area';
  if Length(APoly) < 3 then Exit;
  if FVisionStore.DefineArea(Nam, APoly, Err) then
  begin
    if not SaveVisionStore(Err) then Exit;
    EscNam := StringReplace(Nam, '''', '''''', [rfReplaceAll]);
    if Length(APoly) >= 4 then
      CodeLine := Format('Areas.Definir(''%s'', [%.1f, %.1f, %.1f, %.1f, %.1f, %.1f, %.1f, %.1f]);',
        [EscNam, APoly[0].X, APoly[0].Y, APoly[1].X, APoly[1].Y,
         APoly[2].X, APoly[2].Y, APoly[3].X, APoly[3].Y], FS)
    else
      CodeLine := Format('Areas.Definir(''%s'', [%.1f, %.1f, %.1f, %.1f, %.1f, %.1f]);',
        [EscNam, APoly[0].X, APoly[0].Y, APoly[1].X, APoly[1].Y, APoly[2].X, APoly[2].Y], FS);
    AreaLineEdit.Text := CodeLine;
    try Clipboard.AsText := CodeLine; except end;
    RefreshVisionCombos;
    SetStatus(Format(SuiteTr('Area "%s" salva e linha copiada.'), [Nam]), 1);
  end
  else
    SetStatus(Err, 3);
end;

procedure TMultiArmForm.VisionCopyAreaClick(Sender: TObject);
begin
  if (AreaLineEdit = nil) or (Trim(AreaLineEdit.Text) = '') then Exit;
  try Clipboard.AsText := AreaLineEdit.Text; except end;
  SetStatus(SuiteTr('Linha Areas.Definir copiada.'), 1);
end;

procedure TMultiArmForm.VisionInsertAreaClick(Sender: TObject);
begin
  if (AreaLineEdit = nil) or (Trim(AreaLineEdit.Text) = '') or (ScriptEdit = nil) then Exit;
  ScriptEdit.Lines.Add('  ' + AreaLineEdit.Text);
  SetStatus(SuiteTr('Linha Areas.Definir inserida no script.'), 1);
end;

function TMultiArmForm.VisionTeachObjectFromRect(const ACamName, AObjName: string;
  U1, V1, U2, V2, AHeightMm: Double; out AError: string): Boolean;
var
  Obj: TAIDetectedObject;
  Nam: string;
begin
  Result := False;
  AError := '';
  Nam := Trim(AObjName);
  if Nam = '' then
  begin
    AError := SuiteTr('Informe o nome do objeto.');
    Exit;
  end;
  if (FVisionStore = nil) or (CamView = nil) then Exit;
  CamView.CameraName := Trim(ACamName);
  if not CamView.ComputeObjectFromRect(U1, V1, U2, V2, AHeightMm, Obj, AError) then Exit;
  try
    FVisionStore.Catalog.Teach(Nam, Obj);
  except
    on E: Exception do
    begin
      AError := E.Message;
      Exit;
    end;
  end;
  if not SaveVisionStore(AError) then Exit;
  Result := True;
end;

procedure TMultiArmForm.VisionTeachObjClick(Sender: TObject);
var
  H: Double;
begin
  if VisionLocked then Exit;
  if CamView = nil then Exit;
  if not ParseNum(ObjHeightEdit, 'Altura', H) then Exit;
  CamView.TeachHeightMm := H;
  SetShowCamView(True);
  CamView.Mode := ctmTeachObject;
  SetStatus(SuiteTr('Arraste um retangulo sobre o objeto para ensina-lo.'), 1);
end;

procedure TMultiArmForm.CamViewObjSelected(Sender: TObject; const AObj: TAIDetectedObject);
var
  Nam, Err: string;
begin
  if VisionLocked then Exit;
  Nam := Trim(ObjNameEdit.Text);
  if Nam = '' then Nam := 'peca';
  try
    FVisionStore.Catalog.Teach(Nam, AObj);
    if not SaveVisionStore(Err) then Exit;
    SetStatus(Format(SuiteTr('Objeto "%s" ensinado (%.1f x %.1f x %.1f mm).'),
      [Nam, AObj.Width, AObj.Length, AObj.Height], FS), 1);
  except
    on E: Exception do
      SetStatus(E.Message, 3);
  end;
end;

procedure TMultiArmForm.CamViewToolError(const AErr: string);
begin
  SetStatus(AErr, 3);
end;

function TMultiArmForm.VisionTestDetect(const ACamName, AAreaName: string;
  AHeightMm: Double; out ACount: Integer; out AError: string): Boolean;
var
  Cam: TMACameraEntry;
  Area: TMAAreaEntry;
  Objs: TAIDetectedObjects;
  I: Integer;
begin
  Result := False;
  ACount := 0;
  AError := '';
  if (FVisionStore = nil) or (CamView = nil) or (not CamView.HasImage) then
  begin
    AError := SuiteTr('Capture uma imagem antes de testar a deteccao.');
    Exit;
  end;
  Cam := FVisionStore.FindCamera(ACamName);
  if (Cam = nil) or (not Cam.Calibration.Valid) then
  begin
    AError := SuiteTr('Calibre a mesa antes de testar a deteccao.');
    Exit;
  end;
  if not Cam.HasEmptyTable then
  begin
    AError := SuiteTr('Guarde a foto da mesa vazia antes de testar a deteccao.');
    Exit;
  end;
  Area := FVisionStore.FindArea(AAreaName);
  if Area = nil then
  begin
    AError := Format(SuiteTr('Area nao encontrada: %s'), [AAreaName]);
    Exit;
  end;

  FVisionStore.Detector.SetEmptyTable(Cam.EmptyImage, Cam.EmptyDepth);
  if Cam.HasLensPos then
    FVisionStore.Detector.SetCamera(Cam.CamX, Cam.CamY, Cam.CamZ)
  else
    FVisionStore.Detector.ClearCamera;

  if not FVisionStore.Detector.Detect(CamView.Image, CamView.Depth, Cam.Calibration,
    Area.Points, Math.Max(0.0, AHeightMm), FVisionStore.Catalog, Objs, AError) then Exit;

  CamView.CameraName := Cam.Name;
  CamView.SetDetected(Objs);
  ACount := Length(Objs);
  if (ACount > 0) and (TrajXEdit <> nil) and (TrajYEdit <> nil) and (TrajZEdit <> nil) then
  begin
    TrajXEdit.Text := Format('%.1f', [Objs[0].X], FS);
    TrajYEdit.Text := Format('%.1f', [Objs[0].Y], FS);
    TrajZEdit.Text := Format('%.1f', [Math.Max(5.0, Objs[0].Height)], FS);
  end;
  for I := 0 to High(Objs) do
    Log(Format(SuiteTr('Detectado: %s em (%.1f, %.1f) mm  ang=%.0f°  conf=%.0f%%'),
      [Objs[I].Name, Objs[I].X, Objs[I].Y, Objs[I].Angle, Objs[I].Confidence], FS));
  Result := True;
end;

procedure TMultiArmForm.VisionDetectClick(Sender: TObject);
var
  Cnt: Integer;
  Err, Nam, AreaNam: string;
  H: Double;
begin
  if VisionLocked then Exit;
  Nam := Trim(CamNameEdit.Text);
  if Nam = '' then Nam := Trim(CamBox.Text);
  AreaNam := '';
  if DetAreaBox <> nil then AreaNam := Trim(DetAreaBox.Text);
  if AreaNam = '' then AreaNam := Trim(AreaNameEdit.Text);
  H := 20.0;
  if DetHeightEdit <> nil then
    if not ParseNum(DetHeightEdit, 'Altura', H) then Exit;
  if VisionTestDetect(Nam, AreaNam, H, Cnt, Err) then
  begin
    SetShowCamView(True);
    if VisionInfoLbl <> nil then
      VisionInfoLbl.Caption := Format(SuiteTr('Detectados: %d objeto(s) sem mover o braco.'), [Cnt]);
    SetStatus(Format(SuiteTr('Deteccao concluida: %d objeto(s).'), [Cnt]), 1);
  end
  else
    SetStatus(Err, 3);
end;

function TMultiArmForm.VisionShowTrajectory(AX, AY, AZ, ASafeZ: Double;
  out AError: string): Boolean;
var
  Pts: TAIRobotVec3Array;
  Q1: TAIRobotJointValues;
  IKRes: TAIRobotIKResult;
begin
  Result := False;
  AError := '';
  if FPascalRunner = nil then Exit;
  FPascalRunner.SequentialJoints := Pos('doctor.', FProg.Profile.Id) = 1;
  if not FPascalRunner.PreviewTrajectory(CurrentPose, AX, AY, AZ, ASafeZ, Pts, AError) then
    Exit;
  if View <> nil then
  begin
    IKRes := SolveInverseKinematics(FProg.Profile, Vec3(AX, AY, AZ), CurrentPose);
    if IKRes.Success then
    begin
      Q1 := IKRes.Joints;
      View.SetGhost(Q1, True);
    end;
    View.SetTrajectory(Pts, True);
  end;
  SetShowCamView(False);
  Result := True;
end;

procedure TMultiArmForm.VisionShowTrajClick(Sender: TObject);
var
  TX, TY, TZ, TSafeZ: Double;
  Err: string;
begin
  if VisionLocked then Exit;
  TX := 180; TY := 0; TZ := 20; TSafeZ := 80;
  if (TrajXEdit <> nil) and not ParseNum(TrajXEdit, 'Destino X', TX) then Exit;
  if (TrajYEdit <> nil) and not ParseNum(TrajYEdit, 'Destino Y', TY) then Exit;
  if (TrajZEdit <> nil) and not ParseNum(TrajZEdit, 'Destino Z', TZ) then Exit;
  if (TrajSafeZEdit <> nil) and not ParseNum(TrajSafeZEdit, 'Altura segura', TSafeZ) then Exit;
  if VisionShowTrajectory(TX, TY, TZ, TSafeZ, Err) then
    SetStatus(Format(SuiteTr('Trajetoria prevista para (%.0f, %.0f, %.0f) mm sem mover o braco.'),
      [TX, TY, TZ], FS), 1)
  else
  begin
    SetStatus(Err, 3);
    Log(Format(SuiteTr('Trajetoria recusada: %s'), [Err]));
  end;
end;

procedure TMultiArmForm.GuardTripped(Sender: TObject; const AReason: string);
begin
  StopClick(nil);
  if FIdeDialog <> nil then FIdeDialog.ModalResult := mrNo;
  Log(Format(SuiteTr('Vigia interrompeu o movimento: %s'), [GuardText(AReason)]));
  SetStatus(Format(SuiteTr('Vigia interrompeu: %s'), [GuardText(AReason)]), 3);
  UpdateGuardUI;
end;

function TMultiArmForm.SerialGuardCheck(Sender: TObject; out AReason: string; out AWait: Boolean): Boolean;
var R: TMAMotionReady;
begin
  AReason := '';
  AWait := False;
  if FGuard = nil then Exit(True);
  R := FGuard.MotionReady(AReason);
  AWait := R = mrWait;
  Result := R = mrGo;
end;

{ para o que passa pelo driver: com a imagem so atrasada, o driver segura o envio }
function TMultiArmForm.GuardAllowsMotion(out AReason: string): Boolean;
begin
  AReason := '';
  if FGuard = nil then Exit(True);
  Result := FGuard.MotionReady(AReason) <> mrStop;
  AReason := GuardText(AReason);
  UpdateGuardUI;
end;

{ para o que abre a porta do Doctor: ele se move na hora, sem passar pela fila do driver }
function TMultiArmForm.GuardAllowsPort: Boolean;
var Why: string;
begin
  if FGuard = nil then Exit(True);
  Result := FGuard.CheckMotionAllowed(Why);
  if not Result then SetStatus(GuardText(Why), 3);
  UpdateGuardUI;
end;

{ motivo da vigia no idioma da tela. Estes vem da biblioteca e estao na tabela:
  'Zona livre (sem detector de corpo).' 'Camera sem sinal.' 'Imagem velha (> 1000 ms).'
  'Imagem analisada velha (> 1000 ms).' 'Foto de referencia com tamanho diferente da imagem.'
  'Aguardando confirmacao de zona livre (1 s continuo).'
  'A zona nao esta igual a foto da mesa vazia: %s' 'Vigia nao pode ligar: %s' }
function TMultiArmForm.GuardText(const AReason: string): string;
const
  ZONE_CHANGED = 'Mudanca na zona (';
  PREFIXES: array[0..1] of string = ('A zona nao esta igual a foto da mesa vazia: ', 'Vigia nao pode ligar: ');
var I, P: Integer;
begin
  for I := 0 to High(PREFIXES) do
    if Pos(PREFIXES[I], AReason) = 1 then
      Exit(Format(SuiteTr(PREFIXES[I] + '%s'), [GuardText(Copy(AReason, Length(PREFIXES[I]) + 1, MaxInt))]));
  P := Pos('%;', AReason);
  if (Pos(ZONE_CHANGED, AReason) = 1) and (P > 0) then
    Exit(Format(SuiteTr('Mudanca na zona (%s%%; sem detector de corpo).'),
      [Copy(AReason, Length(ZONE_CHANGED) + 1, P - Length(ZONE_CHANGED) - 1)]));
  Result := SuiteTr(AReason);
end;

procedure TMultiArmForm.UpdateGuardUI;
var StTxt, Rsn: string;
begin
  if FGuard = nil then Exit;
  StTxt := SuiteTr(FGuard.StateText);
  Rsn := GuardText(FGuard.Reason);
  if GuardSideLbl <> nil then
    GuardSideLbl.Caption := Format(SuiteTr('Vigia: %s'), [StTxt]);
  if GuardPageLbl <> nil then
  begin
    if FGuard.Enabled and (Rsn <> '') then
      GuardPageLbl.Caption := StTxt + ' - ' + Rsn
    else
      GuardPageLbl.Caption := StTxt;
  end;
  if GuardToggleBtn <> nil then
  begin
    if FGuard.Enabled then GuardToggleBtn.Caption := SuiteTr('Desligar vigia')
    else GuardToggleBtn.Caption := SuiteTr('Ligar vigia');
  end;
  if GuardReleaseBtn <> nil then
    GuardReleaseBtn.Enabled := FGuard.Enabled and FGuard.Tripped;
  if (CamView <> nil) and (not FGuard.Enabled) then
    CamView.SetGuardZone(nil, False);
end;

procedure TMultiArmForm.GuardToggleClick(Sender: TObject);
var
  CamName, AreaName, Err: string;
  Cam: TMACameraEntry;
  Area: TMAAreaEntry;
  Src: TMACameraSource;
  Owned: Boolean;
  PxZone: TAIPolygon2D;
  I: Integer;
  U, V: Double;
begin
  if FGuard = nil then Exit;
  if FGuard.Enabled then
  begin
    FGuard.Disable;
    if CamView <> nil then CamView.SetGuardZone(nil, False);
    if FDriver is TMASerialRobotDriver then TMASerialRobotDriver(FDriver).MaxChunkDeg := 0;
    Log(SuiteTr('Vigia desligada pelo operador.'));
    SetStatus('Vigia desligada.');
    UpdateGuardUI;
    Exit;
  end;
  { o movimento que ja saiu nao foi dividido em trechos }
  if MotionBusy or (FDriver.State in [rdsMoving, rdsPaused]) then
  begin
    SetStatus('Pare o movimento antes de ligar a vigia.', 2);
    Exit;
  end;
  if (CamBox <> nil) and (CamBox.ItemIndex >= 0) then CamName := Trim(CamBox.Text)
  else CamName := Trim(CamNameEdit.Text);
  Cam := FVisionStore.FindCamera(CamName);
  if Cam = nil then
  begin
    SetStatus(SuiteTr('Cadastre e selecione uma camera antes de ligar a vigia.'), 3);
    Exit;
  end;
  if not Cam.HasEmptyTable then
  begin
    SetStatus(SuiteTr('Guarde a mesa vazia antes de ligar a vigia.'), 3);
    Exit;
  end;
  if not Cam.Calibration.Valid then
  begin
    SetStatus(SuiteTr('Calibre a mesa antes de ligar a vigia.'), 3);
    Exit;
  end;
  if (GuardAreaBox <> nil) and (GuardAreaBox.ItemIndex >= 0) then
    AreaName := Trim(GuardAreaBox.Text)
  else
    AreaName := '';
  Area := FVisionStore.FindArea(AreaName);
  if (Area = nil) or (Length(Area.Points) < 3) then
  begin
    SetStatus(SuiteTr('Escolha uma area cadastrada para vigiar antes de ligar a vigia.'), 3);
    Exit;
  end;
  SetLength(PxZone, Length(Area.Points));
  for I := 0 to High(Area.Points) do
  begin
    if not Cam.Calibration.TableToPixel(Area.Points[I].X, Area.Points[I].Y, U, V) then
    begin
      SetStatus(SuiteTr('Nao foi possivel converter a area vigiada para pixels.'), 3);
      Exit;
    end;
    PxZone[I].X := U;
    PxZone[I].Y := V;
  end;
  Src := FVisionStore.AcquireCameraSource(CamName, Owned, Err);
  if Src = nil then
  begin
    SetStatus(Err, 3);
    Exit;
  end;
  if (AppSharedCams <> nil) and (not (Src is TMASharedCameraReader)) then
  begin
    Src := AppSharedCams.AcquireReader(CamName, Src, Owned);
    Owned := True;
  end;
  FGuard.RequireLive := not FDriver.Simulated;
  if not FGuard.Enable(Src, Owned, PxZone, Cam.EmptyImage, Err) then
  begin
    if Owned then Src.Free;
    Err := GuardText(Err);
    SetStatus(Err, 3);
    Log(Format(SuiteTr('Vigia recusada: %s'), [Err]));
    UpdateGuardUI;
    Exit;
  end;
  if CamView <> nil then CamView.SetGuardZone(PxZone, True);
  if FDriver is TMASerialRobotDriver then
    TMASerialRobotDriver(FDriver).MaxChunkDeg := FGuard.MaxChunkDeg;
  Log(Format(SuiteTr('Vigia ligada na camera "%s" (area "%s").'), [CamName, AreaName]));
  SetStatus('Vigia ligada (ajuda visual; nao substitui protecao fisica).', 1);
  UpdateGuardUI;
end;

procedure TMultiArmForm.GuardReleaseClick(Sender: TObject);
var Err: string;
begin
  if FGuard = nil then Exit;
  if not FGuard.Acknowledge(Err) then
  begin
    SetStatus(GuardText(Err), 3);
    UpdateGuardUI;
    Exit;
  end;
  Log(SuiteTr('Vigia liberada pelo operador.'));
  SetStatus('Vigia liberada (area livre).', 1);
  UpdateGuardUI;
end;

function TMultiArmForm.JoySettingsFile: string;
begin
  Result := SuiteConfigDir + 'multiarm_joystick.ini';
end;

procedure TMultiArmForm.RefreshJoystickDevices;
var
  I, Sel: Integer;
begin
  if (FJoystick = nil) or (JoyDevBox = nil) or (FJoyDevIds = nil) then Exit;
  FJoystick.RefreshDevices;
  FUpdating := True;
  try
    JoyDevBox.Items.BeginUpdate;
    try
      JoyDevBox.Items.Clear;
      FJoyDevIds.Clear;
      JoyDevBox.Items.Add(SuiteTr('Automatico (primeiro disponivel)'));
      FJoyDevIds.Add('');
      Sel := 0;
      for I := 0 to High(FJoystick.Devices) do
      begin
        JoyDevBox.Items.Add(FJoystick.Devices[I].Name);
        FJoyDevIds.Add(FJoystick.Devices[I].ID);
        if FJoystick.Devices[I].ID = FJoySettings.DeviceID then Sel := I + 1;
      end;
      JoyDevBox.ItemIndex := Sel;
    finally
      JoyDevBox.Items.EndUpdate;
    end;
  finally
    FUpdating := False;
  end;
end;

procedure TMultiArmForm.UpdateJoystickUI;
  procedure SelectBtn(CB: TComboBox; BtnVal: Integer);
  var K: Integer;
  begin
    if CB = nil then Exit;
    for K := 0 to CB.Items.Count - 1 do
      if PtrInt(CB.Items.Objects[K]) = BtnVal then
      begin
        CB.ItemIndex := K;
        Exit;
      end;
    if CB.Items.Count > 0 then CB.ItemIndex := 0;
  end;
var
  J: Integer;
begin
  if JoyEnabledBox = nil then Exit;
  FUpdating := True;
  try
    JoyEnabledBox.Checked := FJoySettings.Enabled;
    if (FJoyDevIds <> nil) and (FJoyDevIds.Count = 0) then
    begin
      JoyDevBox.Items.Clear;
      JoyDevBox.Items.Add(SuiteTr('Automatico (primeiro disponivel)'));
      FJoyDevIds.Add('');
      JoyDevBox.ItemIndex := 0;
    end
    else if (FJoyDevIds <> nil) and (JoyDevBox <> nil) then
      JoyDevBox.ItemIndex := Max(0, FJoyDevIds.IndexOf(FJoySettings.DeviceID));

    J := JoyJointBox.ItemIndex;
    if (J >= 0) and (J < MA_JOY_MAX_JOINTS) then
    begin
      JoyAxisBox.ItemIndex := EnsureRange(FJoySettings.JointAxes[J] + 1, 0, JoyAxisBox.Items.Count - 1);
      JoyInvertBox.Checked := FJoySettings.InvertAxes[J];
    end;
    SelectBtn(JoySafetyBox, FJoySettings.SafetyButton);
    SelectBtn(JoyGripOpenBox, FJoySettings.GripOpenButton);
    SelectBtn(JoyGripCloseBox, FJoySettings.GripCloseButton);
    SelectBtn(JoyRecBox, FJoySettings.RecordButton);
    if (FJoyControl <> nil) and (JoyStatusLbl <> nil) then
      JoyStatusLbl.Caption := SuiteTr(FJoyControl.Status);
  finally
    FUpdating := False;
  end;
end;

procedure TMultiArmForm.ApplyJoystickSettings(const S: TMAJoystickSettings);
begin
  FJoySettings := S;
  ValidateMAJoystickSettings(FJoySettings);
  if FJoyControl <> nil then FJoyControl.Settings := FJoySettings;
  UpdateJoystickUI;
end;

procedure TMultiArmForm.JoyRefreshClick(Sender: TObject);
begin
  RefreshJoystickDevices;
end;

procedure TMultiArmForm.JoyJointChange(Sender: TObject);
begin
  UpdateJoystickUI;
end;

procedure TMultiArmForm.JoyParamChange(Sender: TObject);
  function SelectedBtn(CB: TComboBox; Fallback: Integer): Integer;
  begin
    if (CB <> nil) and (CB.ItemIndex >= 0) then
      Result := PtrInt(CB.Items.Objects[CB.ItemIndex])
    else
      Result := Fallback;
  end;
var
  J: Integer;
begin
  if FUpdating then Exit;
  FJoySettings.Enabled := JoyEnabledBox.Checked;
  if (JoyDevBox.ItemIndex >= 0) and (FJoyDevIds <> nil) and (JoyDevBox.ItemIndex < FJoyDevIds.Count) then
    FJoySettings.DeviceID := FJoyDevIds[JoyDevBox.ItemIndex];
  J := JoyJointBox.ItemIndex;
  if (J >= 0) and (J < MA_JOY_MAX_JOINTS) then
  begin
    FJoySettings.JointAxes[J] := JoyAxisBox.ItemIndex - 1;
    FJoySettings.InvertAxes[J] := JoyInvertBox.Checked;
  end;
  FJoySettings.SafetyButton := SelectedBtn(JoySafetyBox, FJoySettings.SafetyButton);
  FJoySettings.GripOpenButton := SelectedBtn(JoyGripOpenBox, 0);
  FJoySettings.GripCloseButton := SelectedBtn(JoyGripCloseBox, 0);
  FJoySettings.RecordButton := SelectedBtn(JoyRecBox, 0);
  ApplyJoystickSettings(FJoySettings);
  SaveMAJoystickSettings(JoySettingsFile, FJoySettings);
end;

function TMultiArmForm.JoyMoveJoints(const Target: TAIRobotJointValues; Speed: Double): Boolean;
var
  Err: string;
  Id: Int64;
  Info: TAIRobotCommandInfo;
  Prev: TAIRobotJointValues;
begin
  Result := False;
  if MotionBusy or (FDriver = nil) or (FDriver.State <> rdsEnabled) then Exit;
  if not GuardAllowsMotion(Err) then Exit;
  Prev := FTarget;
  FTarget := Copy(Target);
  Id := FDriver.MoveJoints(FTarget, Speed);
  Result := not (FDriver.CommandInfo(Id, Info) and (Info.Status in [rcsRejected, rcsFailed]));
  if not Result then
  begin
    FTarget := Prev;
    SetStatus(Format(SuiteTr('Movimento recusado: %s'), [Info.Message]), 3);
  end;
end;

function TMultiArmForm.JoyGripper(OpenDir: Boolean): Boolean;
var
  Err: string;
  Id: Int64;
  Info: TAIRobotCommandInfo;
  StepVal: Double;
begin
  Result := False;
  if MotionBusy or (FDriver = nil) or (FDriver.State <> rdsEnabled) then Exit;
  if not FProg.Profile.Gripper.Present then Exit;
  if not GuardAllowsMotion(Err) then Exit;
  StepVal := Math.Max(1.0, (FProg.Profile.Gripper.MaxValue - FProg.Profile.Gripper.MinValue) * 0.15);
  if OpenDir then FTargetGripper := FTargetGripper + StepVal
  else FTargetGripper := FTargetGripper - StepVal;
  FTargetGripper := EnsureRange(FTargetGripper, FProg.Profile.Gripper.MinValue, FProg.Profile.Gripper.MaxValue);
  Id := FDriver.SetGripper(FTargetGripper);
  Result := not (FDriver.CommandInfo(Id, Info) and (Info.Status = rcsRejected));
end;

procedure TMultiArmForm.JoyRecordPose;
begin
  RecordPoseClick(nil);
end;

procedure TMultiArmForm.JoyStop;
begin
  { rdsMoving incluido: soltar o botao no meio do movimento tem de parar o braco }
  if (FDriver <> nil) and (FDriver.State in [rdsEnabled, rdsMoving]) then
    FDriver.Stop;
end;

procedure TMultiArmForm.StepJoystick(const Input: TAIJoystickState; NowMS: QWord);
var
  ActivePageOk, RobotEn: Boolean;
begin
  if FJoyControl = nil then Exit;
  { com outra janela ou um dialogo na frente o joystick nao move }
  if Assigned(AppJoyWindowActiveHook) then ActivePageOk := AppJoyWindowActiveHook()
  else ActivePageOk := Visible and Application.Active and (Screen.ActiveCustomForm = Self);
  ActivePageOk := ActivePageOk and (FStep = PAGE_MANUAL);
  FJoyControl.Moving := (FDriver <> nil) and (FDriver.State = rdsMoving);
  RobotEn := (FDriver <> nil) and ((FDriver.State = rdsEnabled) or
    (FJoyControl.Moving and FJoyControl.OwnMotion));
  FJoyControl.Update(Input, ActivePageOk, RobotEn, MotionBusy, FProg.Profile,
    CurrentPose, SpeedBar.Position / 100.0, NowMS);
  if (JoyStatusLbl <> nil) and (JoyStatusLbl.Caption <> SuiteTr(FJoyControl.Status)) then
    JoyStatusLbl.Caption := SuiteTr(FJoyControl.Status);
end;

initialization
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  AppSharedCams := TMASharedCameraHub.Create;

finalization
  FreeAndNil(AppSharedCams);
end.
