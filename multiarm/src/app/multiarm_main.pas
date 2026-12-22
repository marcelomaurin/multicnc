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
  Dialogs, LCLType, Clipbrd, IniFiles,
  multisuite_controls, multisuite_icons, multisuite_i18n,
  airobot_model, airobot_driver, airobot_fakedriver,
  multiarm_catalog, multiarm_program, multiarm_runner, multiarm_view, multiarm_doctor_track,
  multiarm_protocol, multiarm_script, multiarm_serialdriver, multiarm_seriallink, multiarm_cmdeditor,
  multiarm_pascal,
  multisuite_paths, multicnc_chatgpt_serial, multiarm_i18n;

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
    Header: TSuiteHeader;
    Pages: TPageControl;
    Nav: array[0..MA_STEP_COUNT - 1] of TSuiteButton;
    View: TMAArmView;
    StepList: TListBox;
    SideInfo: TLabel;
    LogMemo: TMemo;
    { rodape }
    FooterPanel: TPanel;
    StateBadge: TSuiteBadge;
    Status, Detail: TLabel;
    ValidateButton, EnableButton, StopButton: TSuiteButton;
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
    FSerialBusy, FSerialCancel: Boolean;
    FBootTimeoutWarned, FPrevBootReady: Boolean;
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
    { sequencia }
    ProgNameEdit, StepNameEdit, StepSpeedEdit, StepGripEdit, StepWaitEdit, CyclesEdit: TEdit;
    StepKindLbl, StepJointsLbl, RunLbl: TLabel;
    RunButton, StepButton, PauseButton, ContinueButton, HaltButton: TSuiteButton;
    { script }
    ScriptMemo, ScriptEdit, TransMemo: TMemo;
    TransDialectBox: TComboBox;
    function Btn(AParent: TWinControl; const AText: string; X, Y, W: Integer;
      AIcon: TSuiteIconKind; AHandler: TNotifyEvent): TSuiteButton;
    function Lbl(AParent: TWinControl; const AText: string; X, Y, W, H: Integer): TLabel;
    function Title(AParent: TWinControl; const AText: string; Y: Integer): TLabel;
    function Field(AParent: TWinControl; const ACaption, AValue: string; Y: Integer): TEdit;
    function Combo(AParent: TWinControl; const ACaption: string; Y: Integer): TComboBox;
    procedure BuildSidebar(S: TPanel);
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
    procedure FwReadClick(Sender: TObject);
    procedure FwCalibrateClick(Sender: TObject);
    procedure DetectDoctorPorts;
    procedure QuerySerialPorts(AList: TStrings);
    function ConfirmDetect(const ACaption, AMsg: string): Boolean;
    function ConfirmConnect(const ACaption, AMsg: string): Boolean;
    function ProbeDoctorPort(const APort: string; out AVersion: string): Boolean;
    procedure FwSerialData(const AData: string);
    procedure ReadTrackFromFirmware(ACalibrate: Boolean);
    procedure LoadSettings;
    procedure SaveSettings;
    procedure DriverChange(Sender: TObject);
    procedure DisconnectClick(Sender: TObject);
    procedure DisableClick(Sender: TObject);
    procedure JointBarChange(Sender: TObject);
    procedure SpeedBarChange(Sender: TObject);
    procedure GripBarChange(Sender: TObject);
    procedure CopyPoseClick(Sender: TObject);
    procedure GripperClick(Sender: TObject);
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
    procedure StepRunClick(Sender: TObject);
    procedure PauseClick(Sender: TObject);
    procedure ContinueClick(Sender: TObject);
    procedure HaltClick(Sender: TObject);
    procedure ScriptRefreshClick(Sender: TObject);
    procedure ScriptCopyClick(Sender: TObject);
    procedure SimChange(Sender: TObject);
    procedure LangChanged(Sender: TObject);
    procedure DialectBoxChange(Sender: TObject);
    procedure EditCommandsClick(Sender: TObject);
    procedure ScriptFromSeqClick(Sender: TObject);
    procedure ScriptToSeqClick(Sender: TObject);
    procedure ScriptOpenClick(Sender: TObject);
    procedure ScriptSaveClick(Sender: TObject);
    procedure ScriptTranslateClick(Sender: TObject);
    procedure ScriptTransCopyClick(Sender: TObject);
    procedure DriverTraffic(Sender: TObject; AOutgoing: Boolean; const ALine: string);
    procedure LoadProtocols;
    procedure SaveProtocols;
    procedure FillDialectBoxes;
    function MmPerStep: Double;
    function SelectedDialect(ABox: TComboBox): TMADialect;
    function ConfirmPhysicalProfile: Boolean;
    function AuthorizePhysical: Boolean;
    function SetupRealDriver: Boolean;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    function OpenFile(const AFileName: string): Boolean;
    { usados pelos botoes e pelo teste de interface (tests/test_multiarm_ui) }
    procedure ShowStep(N: Integer);
    procedure DemoClick(Sender: TObject);
    procedure EnableToggleClick(Sender: TObject);
    procedure StopClick(Sender: TObject);
    procedure ValidateClick(Sender: TObject);
    procedure ResetClick(Sender: TObject);
    procedure LinkLossClick(Sender: TObject);
    procedure RecordPoseClick(Sender: TObject);
    procedure FwPortsClick(Sender: TObject);
    procedure PortsRefreshClick(Sender: TObject);
    procedure DetectDoctorClick(Sender: TObject);
    procedure ConnectClick(Sender: TObject);
    procedure EnableClick(Sender: TObject);
    property PortCombo: TComboBox read PortBox;
    property FwPortCombo: TComboBox read FwPortBox;
    procedure RunClick(Sender: TObject);
    procedure HomeClick(Sender: TObject);
    procedure MoveClick(Sender: TObject);
    property Prog: TMAProgram read FProg;
    property Driver: TAIRobotDriver read FDriver;
    property Runner: TMARunner read FRunner;
    property Protocols: TMAProtocolLibrary read FLib;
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

implementation

var
  FS: TFormatSettings;

function Fmt(V: Double): string;
begin
  Result := FormatFloat('0.##', V, FS);
end;

function JointUnit(K: TAIRobotJointKind): string;
begin
  if K = jkRevolute then Result := 'graus' else Result := 'mm';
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
  View.BorderSpacing.Left := 8; View.BorderSpacing.Right := 8;

  Timer := TTimer.Create(Self);
  Timer.Interval := 40;
  Timer.OnTimer := @TimerTick;

  OnResize := @FormResizeUI;
  OnShow := @FormShowUI;

  FillDialectBoxes;
  CreateDriver(MA_DRIVER_DOCTOR);
  FUpdating := False;
  SelectCatalog(0);
  FProg.Modified := False;
  Log('MultiArm ' + MA_APP_VERSION + '. ' + SuiteTr('Robo desconectado e desabilitado. Equipamento na etapa 2 Conexao; ' +
    'para ensaiar sem equipamento, marque Simulacao na lateral.'));
  ShowStep(PAGE_ROBOT);
  UpdateHeader;
  LoadSettings;
  Timer.Enabled := True;
end;

destructor TMultiArmForm.Destroy;
begin
  if Timer <> nil then Timer.Enabled := False;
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
  Btn(S, 'Salvar', 12, 330, 92, sikSave, @SaveClick);
  with Btn(S, 'Demo', 110, 330, 92, sikWand, @DemoClick) do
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
  Bt := Btn(B, '3D', 12, 9, 64, sikEye, @ViewPresetClick); Bt.Tag := Ord(mvp3D);
  Bt := Btn(B, 'Frente', 82, 9, 84, sikArrowUp, @ViewPresetClick); Bt.Tag := Ord(mvpFront);
  Bt := Btn(B, 'Lado', 172, 9, 76, sikArrowRight, @ViewPresetClick); Bt.Tag := Ord(mvpSide);
  Bt := Btn(B, 'Topo', 254, 9, 76, sikArrowDown, @ViewPresetClick); Bt.Tag := Ord(mvpTop);
  Btn(B, 'Ajustar', 342, 9, 96, sikFit, @FitClick);
  Btn(B, '', 444, 9, 42, sikZoomIn, @ZoomInClick).Hint := 'Ampliar';
  Btn(B, '', 492, 9, 42, sikZoomOut, @ZoomOutClick).Hint := 'Reduzir';
  ShowTargetBox := TCheckBox.Create(Self);
  ShowTargetBox.Parent := B; ShowTargetBox.SetBounds(548, 14, 150, 24);
  ShowTargetBox.Caption := 'Mostrar alvo'; ShowTargetBox.Checked := True;
  ShowTargetBox.OnChange := @ShowTargetChange;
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
  FwReadButton := Btn(S, 'Ler curso', 16, 948, 140, sikImport, @FwReadClick);
  FwReadButton.Hint := 'Pede POSFIMSERVA. Abrir a porta pode reiniciar a placa e levar o carro ao inicio.';
  FwReadButton.ShowHint := True;
  FwCalibrateButton := Btn(S, 'Calibrar e ler', 166, 948, 140, sikPulse, @FwCalibrateClick);
  FwCalibrateButton.SetLook(sbsSoft, clSuiteWarning, sikPulse);
  FwCalibrateButton.Hint := 'Envia CALIBRACAO: o carro vai ate os dois fins de curso. Depois le POSFIMSERVA.';
  FwCalibrateButton.ShowHint := True;
  FwResultLbl := Lbl(S, '', 16, 988, 290, 58);
  FwResultLbl.Font.Color := clSuiteText;
  Title(S, 'PERFIL', 1052);
  Btn(S, 'Importar perfil...', 16, 1078, 290, sikImport, @ImportProfileClick).Hint :=
    'Perfil JSON CHATGPT.RobotProfile (juntas, limites, garra, comunicacao)';
  Btn(S, 'Importar TAI_Arm_robot...', 16, 1118, 290, sikImport, @ImportArmClick).Hint :=
    'JSON do componente TAI_Arm_robot (biblioteca CHATGPT); a geometria e conferida e avisada';
  Btn(S, 'Exportar perfil...', 16, 1158, 290, sikExport, @ExportProfileClick);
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
var B: TSuiteButton;
begin
  ManualScroll := S;
  Lbl(S, 'Ajuste o alvo de cada junta. Com o robo habilitado, "Mover para o alvo" envia; "Mover ao soltar" envia a cada ajuste.',
    16, 48, 290, 58);
  JointsHost := TPanel.Create(Self);
  JointsHost.Parent := S; JointsHost.BevelOuter := bvNone;
  JointsHost.Color := clSuiteCard; JointsHost.SetBounds(0, 108, 320, 10);
  ManualRest := TPanel.Create(Self);
  ManualRest.Parent := S; ManualRest.BevelOuter := bvNone;
  ManualRest.Color := clSuiteCard; ManualRest.SetBounds(0, 120, 320, 520);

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
  StepJointsLbl := Lbl(S, '', 16, 382, 290, 40);
  Btn(S, 'Aplicar', 16, 424, 290, sikTarget, @StepApplyClick).SetLook(sbsSolid, clSuitePrimary, sikTarget);
  Btn(S, 'Usar alvo', 16, 464, 140, sikFlag, @StepUseTargetClick).Hint := 'Substitui as juntas do passo pela pose alvo';
  Btn(S, 'Ver no alvo', 166, 464, 140, sikEye, @StepShowClick).Hint := 'Leva o alvo para as juntas do passo (sem mover o robo)';
  Btn(S, 'Subir', 16, 504, 92, sikArrowUp, @StepUpClick);
  Btn(S, 'Descer', 114, 504, 92, sikArrowDown, @StepDownClick);
  Btn(S, 'Duplicar', 212, 504, 94, sikCopy, @StepDuplicateClick);
  Btn(S, 'Excluir passo', 16, 544, 290, sikTrash, @StepDeleteClick);
  Title(S, 'EXECUCAO', 596);
  CyclesEdit := Field(S, 'Repeticoes', '1', 618);
  RunButton := Btn(S, 'Executar', 16, 676, 140, sikPlay, @RunClick);
  RunButton.SetLook(sbsSolid, clSuiteSuccess, sikPlay);
  StepButton := Btn(S, 'Passo a passo', 166, 676, 140, sikArrowRight, @StepRunClick);
  PauseButton := Btn(S, 'Pausar', 16, 716, 92, sikPause, @PauseClick);
  ContinueButton := Btn(S, 'Seguir', 114, 716, 92, sikPlay, @ContinueClick);
  HaltButton := Btn(S, 'Parar', 212, 716, 94, sikStop, @HaltClick);
  RunLbl := Lbl(S, 'A execucao comeca no passo selecionado. Toda a sequencia e validada antes do primeiro movimento.',
    16, 760, 290, 74);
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
  Btn(S, 'Da sequencia', 16, 370, 140, sikImport, @ScriptFromSeqClick).Hint :=
    'Escreve a sequencia da etapa 4 como script';
  Btn(S, 'Para a sequencia', 166, 370, 140, sikExport, @ScriptToSeqClick).Hint :=
    'Converte o script em passos da sequencia (validados antes de executar)';
  Btn(S, 'Abrir...', 16, 410, 140, sikFolder, @ScriptOpenClick);
  Btn(S, 'Salvar...', 166, 410, 140, sikSave, @ScriptSaveClick);
  Title(S, 'TRADUZIR PARA O PROTOCOLO', 462);
  TransDialectBox := TComboBox.Create(Self);
  TransDialectBox.Parent := S; TransDialectBox.SetBounds(16, 486, 290, 30);
  TransDialectBox.Style := csDropDownList;
  Btn(S, 'Traduzir', 16, 526, 140, sikRedo, @ScriptTranslateClick);
  Btn(S, 'Copiar', 166, 526, 140, sikCopy, @ScriptTransCopyClick);
  TransMemo := Mono(568, 170, True);
  Btn(S, 'Editor de comandos...', 16, 748, 290, sikTerminal, @EditCommandsClick)
    .SetLook(sbsSolid, clSuitePrimary, sikTerminal);
  Title(S, 'PREVIA PASCAL', 802);
  ScriptMemo := Mono(826, 120, True);
  Btn(S, 'Copiar previa Pascal', 16, 956, 290, sikCopy, @ScriptCopyClick);
end;

procedure TMultiArmForm.BuildVisionPage(S: TScrollBox);
begin
  Lbl(S, 'Visao e IA ainda nao estao nesta versao. O que entra, pela ordem da fila (multiarm/docs/tasks.md):',
    16, 48, 290, 56);
  Lbl(S, '• V01  captura de varias cameras com identificacao e sincronismo' + LineEnding +
    '• V02  calibracao (camera fixa ou na junta) e referenciais' + LineEnding +
    '• V03  deteccao da peca, pose e confianca' + LineEnding +
    '• V04  fusao de cameras' + LineEnding +
    '• V05  correcao da pose nominal com replanejamento limitado' + LineEnding +
    '• V06  conferencia da pega, do destino e da montagem' + LineEnding +
    '• A03 / A04  configuracao das cameras e integracao a sequencia',
    16, 108, 290, 220).Font.Color := clSuiteText;
  Lbl(S, 'Regra: peca ausente, ambigua, fora de alcance ou com pouca confianca para o robo; ' +
    'a IA nunca substitui a validacao deterministica dos limites.', 16, 340, 290, 76);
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
  if FDriver is TMASerialRobotDriver then TMASerialRobotDriver(FDriver).OnTraffic := @DriverTraffic;
  FDriver.EventMode := remQueued;
  FDriver.OnStateChange := @DriverState;
  FDriver.OnFault := @DriverFault;
  FDriver.OnCommand := @DriverCommand;
  FDriver.SetModel(FProg.Profile);
  FRunner := TMARunner.Create(FDriver, FProg);
  FRunner.OnChange := @RunnerChange;
  FRunner.OnLog := @RunnerLog;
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
  RebuildJointControls;
  RefreshRobotInfo;
  RefreshStepList;
  UpdateControls;
end;

function TMultiArmForm.EnsureDisconnected(const AWhy: string): Boolean;
begin
  Result := FDriver.State = rdsDisconnected;
  if Result then Exit;
  if MessageDlg('MultiArm', AWhy + ' exige o robo desconectado. Parar e desconectar agora?',
    mtConfirmation, [mbYes, mbNo], 0) <> mrYes then Exit;
  FRunner.Stop;
  FDriver.Disconnect;
  Log('Robo desconectado para ' + LowerCase(AWhy) + '.');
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
  Log('Robo: ' + E.Title + ' (' + MA_STAGE_NAMES[E.Stage] + ').');
  UpdateHeader;
end;

procedure TMultiArmForm.RefreshRobotInfo;
var M: TAIRobotModel; S: string; I, Idx: Integer; J: TAIRobotJointDef;
begin
  M := FProg.Profile;
  Idx := CatalogIndexOf(M.Id);
  S := M.Manufacturer + ' - ' + M.ModelName + LineEnding;
  S := S + 'Id: ' + M.Id + LineEnding;
  S := S + 'Tipo: ' + MA_KIND_TITLES[M.Kind];
  if M.Collaborative then S := S + ' (cobot)';
  S := S + LineEnding;
  if Idx >= 0 then S := S + 'Estagio: ' + MA_STAGE_NAMES[CatalogEntry(Idx).Stage] + LineEnding
  else S := S + 'Estagio: perfil importado' + LineEnding;
  S := S + LineEnding + Format(SuiteTr('JUNTAS (%d)'), [M.JointCount]) + LineEnding;
  for I := 0 to M.JointCount - 1 do
  begin
    J := M.Joints[I];
    S := S + Format(SuiteTr('  %s: %s..%s %s, inicio %s'), [J.Name, Fmt(J.MinValue), Fmt(J.MaxValue),
      JointUnit(J.Kind), Fmt(J.HomeValue)]) + LineEnding;
  end;
  if M.Gripper.Present then
    S := S + Format(SuiteTr('Garra: %s, curso %s..%s'), [M.Gripper.Kind, Fmt(M.Gripper.MinValue), Fmt(M.Gripper.MaxValue)]) + LineEnding
  else S := S + 'Garra: nao descrita' + LineEnding;
  S := S + 'Capacidades: ' + CapabilitiesText(M.Capabilities) + LineEnding;
  S := S + 'Protocolo: ' + M.Communication.Protocol;
  if M.Communication.Transport <> '' then S := S + ' / ' + M.Communication.Transport;
  S := S + LineEnding;
  if M.AllowedMode = ramSimulationOnly then S := S + 'Modo permitido: somente simulacao' + LineEnding
  else S := S + 'Modo permitido: fisico com autorizacao' + LineEnding;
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
      Joints[I].Title := Lbl(JointsHost, Format(SuiteTr('%s  (%s..%s %s)'), [J.Name, Fmt(J.MinValue), Fmt(J.MaxValue),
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
  if M.Gripper.Present then GripLbl.Caption := Format(SuiteTr('Garra (%s): %s'), [M.Gripper.Kind, Fmt(FTargetGripper)])
  else GripLbl.Caption := 'Garra: o robo nao tem garra descrita';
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
    SetStatus(What + ': numero invalido', 3);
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
      StepList.Items.Add(Format(SuiteTr('%d  %s'), [I + 1, S.Name]));
    end;
  finally StepList.Items.EndUpdate; end;
  if Keep >= StepList.Items.Count then Keep := StepList.Items.Count - 1;
  StepList.ItemIndex := Keep;
  SideInfo.Caption := Format('%d passo(s)' + LineEnding + 'Robo: %s', [FProg.Count, FProg.Profile.ModelName]);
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
      StepKindLbl.Caption := 'Nenhum passo selecionado.';
      StepNameEdit.Text := ''; StepJointsLbl.Caption := '';
      Exit;
    end;
    S := FProg[I];
    StepKindLbl.Caption := Format(SuiteTr('Passo %d: %s'), [I + 1, MA_STEP_KIND_TITLES[S.Kind]]);
    StepNameEdit.Text := S.Name;
    StepSpeedEdit.Text := Fmt(S.Speed * 100);
    StepGripEdit.Text := Fmt(S.Gripper);
    StepWaitEdit.Text := IntToStr(S.WaitMs);
    StepSpeedEdit.Enabled := S.Kind = mskMove;
    StepGripEdit.Enabled := S.Kind = mskGripper;
    StepWaitEdit.Enabled := S.Kind = mskWait;
    if S.Kind = mskMove then StepJointsLbl.Caption := 'Juntas: ' + StepSummary(S)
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
var St: TAIRobotDriverState; Busy, Fake, WaitBoot: Boolean;
begin
  if FDriver = nil then Exit;
  St := FDriver.State;
  Busy := (FRunner <> nil) and FRunner.Busy;
  Fake := FDriver.Simulated;
  WaitBoot := (FDriver is TMADoctorDriver) and (St = rdsConnected) and not TMASerialRobotDriver(FDriver).BootReady;
  StateBadge.Caption := RobotDriverStateToStr(St);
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
    EnableButton.Caption := 'Desabilitar';
    EnableButton.SetLook(sbsSoft, clSuiteWarning, sikStop);
  end
  else
  begin
    EnableButton.Caption := 'Habilitar';
    EnableButton.SetLook(sbsSoft, clSuitePrimary, sikUnlock);
  end;
  EnableButton.Enabled := (St <> rdsFault) and not WaitBoot;
  RunButton.Enabled := (St = rdsEnabled) and not Busy and (FProg.Count > 0);
  StepButton.Enabled := RunButton.Enabled;
  PauseButton.Enabled := Busy and (FRunner.State = mrsRunning);
  ContinueButton.Enabled := Busy and (FRunner.State = mrsPaused);
  HaltButton.Enabled := Busy;
  if FRunner <> nil then
  begin
    Detail.Caption := 'Sequencia ' + MA_RUN_STATE_NAMES[FRunner.State];
    if FRunner.Busy then
      Detail.Caption := Detail.Caption + Format(SuiteTr('  •  passo %d de %d  •  repeticao %d de %d'),
        [FRunner.CurrentIndex + 1, FProg.Count, FRunner.Cycle, FRunner.Cycles]);
    if FDriver.Simulated then Detail.Caption := Detail.Caption + '  •  simulacao';
  end;
  if FDriver.Simulated then View.Caption := SuiteTr('Simulacao (sem equipamento)')
  else View.Caption := SuiteTr('EQUIPAMENTO FISICO') + ' - ' + DriverBox.Text;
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
end;

{ ---------------- laco e eventos do driver ---------------- }

procedure TMultiArmForm.TimerTick(Sender: TObject);
var Pose: TAIRobotJointValues; Grip: Double; S: string; F: TAIRobotPoses; Id: Int64;
begin
  if FDriver = nil then Exit;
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
  if FTargetDirty and LiveBox.Checked and (FDriver.State = rdsEnabled) and not FRunner.Busy then
  begin
    FTargetDirty := False;
    Id := FDriver.MoveJoints(FTarget, SpeedBar.Position / 100);
    if FDriver.CommandStatus(Id) = rcsRejected then SetStatus('Movimento recusado: ' + FDriver.LastError, 3);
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
  S := 'Estado: ' + RobotDriverStateToStr(FDriver.State) + LineEnding;
  case FDriver.PositionSource of
    rpsUnknown: S := S + 'Posicao: desconhecida';
    rpsCommanded: S := S + 'Posicao: comandada (sem leitura do equipamento)';
    rpsEstimated: S := S + 'Posicao: estimada';
    rpsMeasured: S := S + 'Posicao: medida';
  end;
  S := S + LineEnding + 'Juntas: ';
  if Length(Pose) > 0 then S := S + StepSummary(MoveStep('', Pose, 1));
  if FProg.Profile.Gripper.Present then S := S + LineEnding + 'Garra: ' + Fmt(Grip);
  try
    if Length(Pose) = FProg.Profile.JointCount then
    begin
      F := FProg.Profile.JointFrames(Pose);
      S := S + LineEnding + Format(SuiteTr('TCP: X %s  Y %s  Z %s mm'),
        [Fmt(F[High(F)].P.X), Fmt(F[High(F)].P.Y), Fmt(F[High(F)].P.Z)]);
    end;
  except
  end;
  if FDriver.FaultMessage <> '' then S := S + LineEnding + 'Falha: ' + FDriver.FaultMessage;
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
  Log('FALHA: ' + AMessage);
  SetStatus('Falha: ' + AMessage + '. Reconheca a falha (etapa 2) e habilite de novo.', 3);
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
  UpdateControls;
  UpdateHeader;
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
  CanClose := ConfirmDiscard;
  if CanClose then
  begin
    if FRunner <> nil then FRunner.Stop;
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
  if FRunner.Busy then begin SetStatus('Pare a execucao antes de comecar outra sequencia.', 2); Exit; end;
  if not ConfirmDiscard then Exit;
  FProg.Clear;
  FFileName := '';
  RefreshStepList;
  LoadStepEditor;
  FProg.Modified := False;
  UpdateHeader;
  SetStatus('Nova sequencia para ' + FProg.Profile.ModelName + '. Use a etapa 3 para ensinar as posicoes.');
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
  Log('Aberto: ' + AFileName);
  SetStatus(Format(SuiteTr('"%s": %d passo(s) para %s.'), [FProg.Name, FProg.Count, FProg.Profile.ModelName]), 1);
  Result := True;
end;

procedure TMultiArmForm.OpenClick(Sender: TObject);
var D: TOpenDialog;
begin
  if FRunner.Busy then begin SetStatus('Pare a execucao antes de abrir outra sequencia.', 2); Exit; end;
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
  Log('Salvo: ' + FFileName);
  SetStatus('Sequencia salva em ' + ExtractFileName(FFileName) + '.', 1);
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
  FProg.Add(MoveStep('Descer em A', Q([120, 35, 20, -45]), 0.3));
  FProg.Add(GripperStep('Fechar pinca', 6));
  FProg.Add(WaitStep('Assentar a pega', 300));
  FProg.Add(MoveStep('Subir de A', Q([120, 35, 45, -70]), 0.3));
  FProg.Add(MoveStep('Esteira ate B', Q([360, 35, 45, -70]), 0.8));
  FProg.Add(MoveStep('Girar para B', Q([360, -40, 45, -70]), 0.6));
  FProg.Add(MoveStep('Descer em B', Q([360, -40, 20, -45]), 0.3));
  FProg.Add(GripperStep('Soltar', 25));
  FProg.Add(MoveStep('Subir de B', Q([360, -40, 45, -70]), 0.3));
  FProg.Add(MoveStep('Voltar ao inicio', Q([225, 0, 60, -90]), 0.6));
end;

procedure TMultiArmForm.DemoClick(Sender: TObject);
var Doctor: Integer;
begin
  if FRunner.Busy then begin SetStatus('Pare a execucao antes de abrir o exemplo.', 2); Exit; end;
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
  Log('Exemplo carregado: ' + FProg.Name + '.');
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
    if M.Warnings.Count > 0 then Log('Avisos do perfil: ' + M.Warnings.CommaText);
    Log('Perfil importado: ' + D.FileName);
    SetStatus('Perfil ' + M.Id + ' importado.', 1);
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
    Log('TAI_Arm_robot importado: ' + D.FileName + ' (somente simulacao).');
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
    Log('Perfil exportado: ' + D.FileName);
    SetStatus('Perfil exportado.', 1);
  finally D.Free; end;
end;

procedure TMultiArmForm.TrackApplyClick(Sender: TObject);
var M: TAIRobotModel; L: Double; Old, N: Integer; Had: Boolean;
begin
  if FRunner.Busy then begin SetStatus('Pare a execucao antes de mudar a esteira.', 2); Exit; end;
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
      Log('Esteira retirada do robo ' + M.ModelName + '.');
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
    finally Ini.Free; end;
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
    finally Ini.Free; end;
  except on E: Exception do Log('Nao foi possivel gravar as preferencias: ' + E.Message); end;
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
  if (FRunner <> nil) and FRunner.Busy then
  begin
    SetStatus('Pare a sequencia antes de detectar a porta.', 2);
    Exit;
  end;
  if not FDriver.Simulated and (FDriver.State <> rdsDisconnected) then
  begin
    SetStatus('Desconecte o equipamento antes de detectar as portas.', 2);
    Exit;
  end;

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
        if FSerialCancel then Break;
        P := Trim(Raw[I]);
        SetStatus(Format(SuiteTr('Testando %s a %d bps (%d/%d)...'), [P, DOCTOR_BAUD, I + 1, Raw.Count]));
        if ProbeDoctorPort(P, Ver) then
        begin
          PortLabel := P + ' - Doctor';
          if Ver <> '' then PortLabel := PortLabel + ' (' + Ver + ')';
          Labeled.Add(PortLabel);
          if Detected = '' then Detected := PortLabel;
          Log('Auto-deteccao: ' + PortLabel + ' em ' + IntToStr(DOCTOR_BAUD) + ' bps.');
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
  T0: QWord; Timeout: Integer; Need, I, Shown: Integer; Ok: Boolean;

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
  if FRunner.Busy then begin SetStatus('Pare a sequencia antes de falar com o firmware.', 2); Exit; end;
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

  FSerialBusy := True;
  FSerialCancel := False;
  FwReadButton.Enabled := False; FwCalibrateButton.Enabled := False;
  FTrackReader.Reset;
  Port0 := TChatGPTSerialTransport.Create(Port, DOCTOR_BAUD);
  Ok := False;
  try
    Port0.SetOnData(@FwSerialData);
    SetStatus('Abrindo ' + Port + '...');
    Log('Firmware Doctor: abrindo ' + Port + ' a ' + IntToStr(DOCTOR_BAUD) + ' bps.');
    if not Port0.Connect then
    begin
      SetStatus('Nao abriu ' + Port + ': ' + Port0.LastError, 3);
      Log('Firmware Doctor: ' + Port0.LastError);
      Exit;
    end;
    SetStatus('Aguardando a placa iniciar...');
    Wait(DOCTOR_BOOT_WAIT_MS);
    Shown := FTrackReader.Lines.Count;
    FTrackReader.Reset;
    if ACalibrate then
    begin
      Port0.Send(DOCTOR_CMD_CALIBRATE);
      Log('Firmware Doctor: CALIBRACAO enviado (a esteira se move).');
      Timeout := DOCTOR_CALIBRATE_TIMEOUT_MS;
      Need := 2;
    end
    else
    begin
      Timeout := DOCTOR_QUERY_TIMEOUT_MS;
      Need := 1;
    end;
    Port0.Send(DOCTOR_CMD_TRAVEL);
    SetStatus('Aguardando o firmware (Esc cancela a espera)...');
    T0 := GetTickCount64;
    while not FSerialCancel and Port0.IsConnected and (GetTickCount64 - T0 < QWord(Timeout)) do
    begin
      { fim: os comandos enviados terminaram e chegou a resposta do POSFIMSERVA }
      if (FTrackReader.DoneCount >= Need) and (FTrackReader.TravelCount > 0) then Break;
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
    if FTrackReader.TravelCount = 0 then
    begin
      if Shown = 0 then
        SetStatus('Sem resposta de ' + Port + '. Confira a porta, o cabo e se e o modulo de transporte.', 3)
      else
        SetStatus('O firmware respondeu, mas sem POSFIMSERVA dentro do tempo.', 3);
      Exit;
    end;
    if (MmStep = 0) and (FTrackReader.TravelSteps > 0) then
    begin
      { curso medido / passos contados pelo firmware }
      MmStep := TrackLength(FProg.Profile) / FTrackReader.TravelSteps;
      FwMmStepEdit.Text := FormatFloat('0.######', MmStep);
      Log(Format(SuiteTr('Firmware Doctor: %s mm / %d passos = %s mm por passo.'),
        [Fmt(TrackLength(FProg.Profile)), FTrackReader.TravelSteps, FwMmStepEdit.Text]));
    end;
    if not DoctorTravelMm(FTrackReader.TravelSteps, MmStep, Mm, Err) then
    begin
      FwResultLbl.Caption := Format(SuiteTr('Firmware: %d passos.'), [FTrackReader.TravelSteps]);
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
    [FTrackReader.TravelSteps, Fmt(MmStep), Fmt(Mm)]);
  Log(Format(SuiteTr('Firmware Doctor: curso %d passos = %s mm.'), [FTrackReader.TravelSteps, Fmt(Mm)]));
  FUpdating := True;
  try
    TrackBox.Checked := True;
    TrackLenEdit.Text := Fmt(Mm);
  finally FUpdating := False; end;
  TrackApplyClick(nil);
  FProg.Profile.Communication.SerialPort := Port;
  if Pos('Esteira atualizada', StatusText) > 0 then
    SetStatus(Format(SuiteTr('Curso da esteira: %s mm (%d passos), lido do firmware. %s'),
      [Fmt(Mm), FTrackReader.TravelSteps, 'O valor pode ficar ate alguns blocos de 50 passos abaixo do real.']), 1);
end;

{ ---------------- etapa 2: conexao ---------------- }

procedure TMultiArmForm.DriverChange(Sender: TObject);
begin
  if FUpdating or (DriverBox.ItemIndex < 0) then Exit;
  if FDriver.State <> rdsDisconnected then Exit;
  CreateDriver(FDriverIds[DriverBox.ItemIndex]);
  SaveSettings;
  UpdateControls;
end;

procedure TMultiArmForm.ConnectClick(Sender: TObject);
var Port, Msg: string;
begin
  if not FDriver.Simulated then
  begin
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
    if not SetupRealDriver then Exit;
  end;
  FDriver.SetModel(FProg.Profile);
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
    Log('Conexao recusada: ' + FDriver.LastError);
    SetStatus('Conexao recusada: ' + FDriver.LastError, 3);
  end;
  UpdateControls;
end;

procedure TMultiArmForm.DisconnectClick(Sender: TObject);
begin
  FRunner.Stop;
  FDriver.Disconnect;
  FTarget := CurrentPose;
  Log('Desconectado.');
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
  if FDriver.Enable then
  begin
    FTarget := FDriver.JointPositions;
    RebuildJointControls;
    Log('Robo habilitado (' + RobotDriverStateToStr(FDriver.State) + ').');
    SetStatus('Robo habilitado. PARAR ou Esc param tudo a qualquer momento.', 1);
  end
  else
  begin
    Log('Habilitacao recusada: ' + FDriver.LastError);
    SetStatus('Habilitacao recusada: ' + FDriver.LastError, 3);
  end;
  UpdateControls;
end;

procedure TMultiArmForm.DisableClick(Sender: TObject);
begin
  FRunner.Stop;
  FDriver.Disable;
  Log('Robo desabilitado.');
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
  if FRunner <> nil then FRunner.Stop;
  if FDriver <> nil then FDriver.Stop;
  FTargetDirty := False;
  Log('PARAR acionado pelo operador.');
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
      for I := 0 to L.Count - 1 do Log('Validacao: ' + L[I]);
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
var Id: Int64; Info: TAIRobotCommandInfo;
begin
  if FRunner.Busy then begin SetStatus('A sequencia esta em execucao.', 2); Exit; end;
  Id := FDriver.MoveJoints(FTarget, SpeedBar.Position / 100);
  FTargetDirty := False;
  if FDriver.CommandInfo(Id, Info) and (Info.Status = rcsRejected) then
    SetStatus('Movimento recusado: ' + Info.Message, 3)
  else
    SetStatus('Movendo para o alvo...');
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
var Id: Int64; Info: TAIRobotCommandInfo;
begin
  if FRunner.Busy then begin SetStatus('A sequencia esta em execucao.', 2); Exit; end;
  Id := FDriver.SetGripper(FTargetGripper);
  if FDriver.CommandInfo(Id, Info) and (Info.Status = rcsRejected) then
    SetStatus('Garra recusada: ' + Info.Message, 3)
  else
    SetStatus('Garra: ' + Fmt(FTargetGripper));
end;

procedure TMultiArmForm.RecordPoseClick(Sender: TObject);
var P: TAIRobotJointValues; Msg: string;
begin
  P := CurrentPose;
  if not FProg.Profile.WithinLimits(P, Msg) then
  begin
    SetStatus('Pose fora dos limites: ' + Msg, 3);
    Exit;
  end;
  InsertStep(MoveStep(Format(SuiteTr('Posicao %d'), [FProg.Count + 1]), P, SpeedBar.Position / 100));
  Log('Gravado: ' + StepSummary(MoveStep('', P, SpeedBar.Position / 100)));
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
    SetStatus('Atencao: ' + Msg, 2)
  else
    SetStatus(Format(SuiteTr('Passo %d atualizado.'), [I + 1]), 1);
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
  SetStatus('Alvo = passo ' + IntToStr(I + 1) + '. Use "Mover para o alvo" (etapa 3) para levar o robo ate ele.');
end;

procedure TMultiArmForm.StepUpClick(Sender: TObject);
var I: Integer;
begin
  I := SelectedStep;
  if I <= 0 then Exit;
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
  if FRunner.Busy then begin SetStatus('Pare a execucao antes de excluir passos.', 2); Exit; end;
  I := SelectedStep;
  if I < 0 then Exit;
  FProg.Delete(I);
  RefreshStepList;
  if FProg.Count > 0 then StepList.ItemIndex := Min(I, FProg.Count - 1);
  LoadStepEditor;
  UpdateHeader;
end;

procedure TMultiArmForm.RunClick(Sender: TObject);
var N: Integer; From: Integer;
begin
  N := StrToIntDef(Trim(CyclesEdit.Text), 0);
  if (N < 1) or (N > 10000) then begin SetStatus('Repeticoes entre 1 e 10000.', 3); Exit; end;
  From := Max(0, SelectedStep);
  if FRunner.Start(From, N, Sender = StepButton) then
    Log('Executando "' + FProg.Name + '".')
  else
  begin
    SetStatus(FRunner.Message, 3);
    Log('Execucao recusada: ' + FRunner.Message);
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
begin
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
    Log(SuiteTr('Protocolos do usuario nao carregados') + ' (' + ProtocolsFile + '): ' + E);
end;

procedure TMultiArmForm.SaveProtocols;
begin
  try
    ForceDirectories(ExtractFileDir(ProtocolsFile));
    FLib.SaveToFile(ProtocolsFile);
  except on E: Exception do
    Log(SuiteTr('Nao foi possivel gravar os protocolos') + ': ' + E.Message);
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
  if (FDriver <> nil) and (FDriver.State <> rdsDisconnected) then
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
  if AOutgoing then Log('> ' + ALine)
  else if Copy(ALine, 1, 6) <> 'BRACO:' then Log('< ' + ALine);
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
  Who := GetEnvironmentVariable({$IFDEF WINDOWS}'USERNAME'{$ELSE}'USER'{$ENDIF});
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
  ScriptEdit.Text := ProgramToScript(FProg);
  SetStatus(Format(SuiteTr('Script gerado a partir de %d passo(s) da sequencia.'), [FProg.Count]), 1);
end;

procedure TMultiArmForm.ScriptToSequence;
var
  L: TMAScriptLines; Errs, Warns: TStringList; Tmp: TMAProgram; I: Integer; E: string;
begin
  if FRunner.Busy then begin SetStatus('Pare a sequencia antes de troca-la.', 2); Exit; end;
  Errs := TStringList.Create; Warns := TStringList.Create; Tmp := TMAProgram.Create;
  try
    if not ParseScript(ScriptEdit.Text, FLib.Macros, L, Errs) or
      not ScriptToProgram(L, FProg.Profile, MmPerStep, Tmp, Errs, Warns) then
    begin
      for I := 0 to Errs.Count - 1 do Log('Script: ' + Errs[I]);
      SetStatus(Format(SuiteTr('%d problema(s) no script: %s'), [Errs.Count, Errs[0]]), 3);
      Exit;
    end;
    for I := 0 to Warns.Count - 1 do Log('Script: ' + Warns[I]);
    if not Tmp.Validate(FProg.Profile, Errs) then
    begin
      for I := 0 to Errs.Count - 1 do Log('Script: ' + Errs[I]);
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
  D := TOpenDialog.Create(Self);
  try
    D.Filter := SuiteTr('Script MultiArm') + ' (*.mas)|*.mas|' + SuiteTr('Texto') + ' (*.txt)|*.txt|*|*';
    if not D.Execute then Exit;
    ScriptEdit.Lines.LoadFromFile(D.FileName);
    FScriptFile := D.FileName;
    SetStatus(Format(SuiteTr('Script aberto: %s'), [ExtractFileName(D.FileName)]), 1);
  finally D.Free; end;
end;

procedure TMultiArmForm.ScriptSaveClick(Sender: TObject);
var D: TSaveDialog;
begin
  D := TSaveDialog.Create(Self);
  try
    D.Filter := SuiteTr('Script MultiArm') + ' (*.mas)|*.mas|' + SuiteTr('Texto') + ' (*.txt)|*.txt';
    D.DefaultExt := 'mas';
    D.FileName := FScriptFile;
    D.Options := D.Options + [ofOverwritePrompt];
    if not D.Execute then Exit;
    ScriptEdit.Lines.SaveToFile(D.FileName);
    FScriptFile := D.FileName;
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

initialization
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
end.
