unit mainform;

{$mode objfpc}{$H+}

interface

uses Classes, SysUtils, Forms, Controls, StdCtrls, ExtCtrls, ComCtrls,
  Dialogs, Graphics, Spin, Math, StrUtils, LazUTF8, LCLType, multisuite_numfmt,
  multicnc_types, multicnc_session, multicnc_simulator, multicnc_gcode_analyzer, multicnc_laser_config,
  multicnc_printer_profiles, multicnc_router_profiles, multicnc_laser_profiles, multicnc_equipment, ailistserialdevices, multisuite_icons,
  multisuite_controls, multisuite_i18n, multicnc_i18n, multisuite_gcode_writer, multicnc_preview, multicnc_accessories,
  multicnc_zeroassist_form, multicnc_zero_assist, multicnc_bed_calibration,
  multisuite_resin_catalog, multicnc_resin_job, multicnc_resin_net, multicnc_resin_export, multisuite_taskresult;

type
  TMainForm = class(TForm)
  private
    { programa grande: ProgramMemo mostra so um trecho, a partir desta linha }
    FViewFirst, FSearchLine: Integer;
    FViewPartial: Boolean;
    Session: TSimulationSession;
    Calibration: TBedCalibration;
    CalibrationTab: TTabSheet;
    CalZ, CalX, CalY, CalTravelZ: TFloatSpinEdit;
    CalStart, CalPrevious, CalNext, CalFinish: TSuiteButton;
    CalStatus: TLabel;
    procedure CreateCalibrationTab;
    procedure CalibrationClick(Sender: TObject);
    procedure UpdateCalibration;
  private
    Trace: TGCodeTrace;
    Envelope: TMachineEnvelope;
    Report: TGCodeReport;
    Preview: TGCodePreview;
    PreviewTab: TTabSheet;
    AccessoriesTab: TTabSheet;
    Accessories: TAccessoriesFrame;
    AnalysisLabel: TLabel;
    AnalysisWarnings: TMemo;
    PlaneChoice: TComboBox;
    BtnEnvelope, BtnReport: TSuiteButton;
    procedure AnalyzeProgram;
    procedure PlaneChanged(Sender: TObject);
    procedure AnalysisSettingsClick(Sender: TObject);
    procedure ExportAnalysisClick(Sender: TObject);

  private
    FEquipmentFile: string;
    EquipmentStore: TEquipmentStore;
    EquipmentCombo: TComboBox;
    EquipmentName: TEdit;
    EquipmentGroup: TGroupBox;
    EquipmentSummary: TLabel;
    BtnSaveEquipment, BtnDeleteEquipment, BtnNewEquipment: TSuiteButton;
    MachineType, ProtocolType: TComboBox;
    DeviceEdit, BaudCombo: TComboBox;
    HostEdit, PortEdit: TEdit;
    SerialDeviceList: TAIListSerialDevices;
    CommunicationMode: TComboBox;
    SerialPanel, TCPPanel: TPanel;
    BtnConnect, BtnOpen, BtnFraming, BtnStart, BtnPause, BtnResume, BtnOutline, BtnStop,
      BtnHome, BtnSetHome, BtnPhysicalHome, BtnZero, BtnStatus, BtnUnlock, BtnSend: TSuiteButton;
    BtnZeroAssist: TSuiteButton;
    ZeroAssist: TZeroAssistForm;
      BtnGoTo: TSuiteButton;
    JogButtons: array[0..5] of TSuiteButton;
    StepSize: TFloatSpinEdit;
    FeedRate: TSpinEdit;
    ProgramMemo, MemoLog: TMemo;
    EditCommand, SearchEdit: TEdit;
    Pages: TPageControl;
    ProgramTab, ConfigTab, ConsoleTab: TTabSheet;
    SearchResult: TLabel;
    StateLabel: TSuiteBadge;
    FileLabel, ProgramInfoLabel, ProgressLabel, PositionLabel, HomeLabel: TLabel;
    HeaderBar: TSuiteHeader;
    ActionsBar, DroPanel: TPanel;
    TabImages: TImageList;
    LastState: TSessionState;
    FStartAfterFraming, FFrameConfirmed: Boolean;
    Progress: TProgressBar;
    Timer: TTimer;
    Status: TStatusBar;

    { Config UI controls }
    ConfigScrollBox: TScrollBox;
    GbConnection: TGroupBox;

    { 3D Printer Profile & Temperature UI controls }
    GbPrinterProfile: TGroupBox;
    PrinterBrandCombo, PrinterModelCombo: TComboBox;
    PrinterSpecsLabel: TLabel;
    GbPrinterTemps: TGroupBox;
    GbRouterProfile: TGroupBox;
    RouterBrandCombo, RouterModelCombo: TComboBox;
    RouterSpecsLabel: TLabel;
    { Impressora de resina (MSLA): sem conexao serial, trabalho por pendrive }
    GbResinProfile: TGroupBox;
    ResinBrandCombo, ResinModelCombo: TComboBox;
    ResinSpecsLabel, ResinJobLabel: TLabel;
    { envio pela rede (Wi-Fi) }
    ResinLinkCombo: TComboBox;
    ResinHostEdit, ResinUserEdit, ResinPasswordEdit: TEdit;
    ResinPasswordLabel, ResinUserLabel, ResinNetLabel: TLabel;
    ResinStartCheck: TCheckBox;
    ResinNetButtons: array[0..2] of TSuiteButton;
    FTicking: Boolean;
    FResinNetBusy: Boolean;
    FResinJob: TResinJob;
    FHasResinJob: Boolean;
    FContractHeader: TSuiteGCodeHeader;
    FContractBounds: TSuiteBounds;
    FLastToolNumber: Integer;
    FLastToolName: string;
    FLastToolDiameter: Double;
    SpRouterX, SpRouterY, SpRouterZ: TFloatSpinEdit;
    SpConfigHotendTemp, SpConfigBedTemp: TSpinEdit;
    BtnApplyTemps, BtnCooldownTemps: TSuiteButton;
    LblConfigRealTemps: TLabel;

    { Main View Side Panel Temperature Indicators }
    GbSideTemperatures: TGroupBox;
    LblNozzleTemp, LblBedTemp, LblHeaterStatus: TLabel;

    { Laser UI controls }
    LaserContainer: TPanel;
    GbLaserProfile: TGroupBox;
    LaserBrandCombo, LaserModelCombo: TComboBox;
    LaserSpecsLabel: TLabel;
    SpLaserX, SpLaserY: TFloatSpinEdit;
    FUpdatingLaserSettings, FUpdatingCustomLaser: Boolean;
    LaserCustomPanel: TPanel;
    LaserCustomManufacturer, LaserCustomModel: TEdit;
    LaserOpticalPower: TFloatSpinEdit;
    LaserWavelength: TSpinEdit;
    LaserHasHoming: TCheckBox;
    GbWork, GbPower, GbSpeed, GbCut, GbDot, GbAir, GbControl: TGroupBox;
    RbModeCut, RbModeEngrave, RbModePerforate: TRadioButton;
    SpLaserPower, SpLaserMinPower, SpLaserMaxPower, SpLaserMaxS: TSpinEdit;
    SpSpeedEngrave, SpSpeedCut, SpSpeedTravel: TSpinEdit;
    ChkOverrideSpeed: TCheckBox;
    SpCutPasses, SpCutPassPower, SpCutPassFeed, SpCutPassDelay: TSpinEdit;
    SpCutPassZStep: TFloatSpinEdit;
    SpDotLengthOn, SpDotLengthOff: TFloatSpinEdit;
    SpDotPower, SpDotFeed: TSpinEdit;
    ChkAirAssist: TCheckBox;
    EditAirAssistOn, EditAirAssistOff: TEdit;
    RbLaserM4, RbLaserM3: TRadioButton;
    ChkFramingLaser: TCheckBox;
    SpFramingPower, SpFramingFeed: TSpinEdit;
    SpPreFireDelay, SpPostFireDelay: TSpinEdit;
    SpKerf: TFloatSpinEdit;
    ChkFrameBeforeStart: TCheckBox;

    procedure CreateEquipmentControls;
    procedure RefreshEquipmentList(const SelectedName: string);
    procedure EquipmentSelected(Sender: TObject);
    procedure EquipmentNameChanged(Sender: TObject);
    procedure SaveEquipmentClick(Sender: TObject);
    procedure DeleteEquipmentClick(Sender: TObject);
    procedure NewEquipmentClick(Sender: TObject);
    function CaptureEquipment: TEquipmentProfile;
    procedure ApplyEquipment(const Profile: TEquipmentProfile);
    function Panel(ParentControl: TWinControl; Alignment: TAlign; Size: Integer): TPanel;
    function LabelAt(ParentControl: TWinControl; const AText: string; X, Y: Integer): TLabel;
    function ButtonAt(ParentControl: TWinControl; const AText: string;
      X, Y, W: Integer; Handler: TNotifyEvent): TSuiteButton;
    procedure AddTabIcon(AKind: TSuiteIconKind; AColor: TColor);
    procedure HeaderResize(Sender: TObject);
    procedure ActionsResize(Sender: TObject);
    procedure FooterResize(Sender: TObject);
    procedure LayoutActions;
    procedure SidePaint(Sender: TObject);
    procedure ActionsPaint(Sender: TObject);
    procedure SearchClick(Sender: TObject);
    procedure SearchChanged(Sender: TObject);
    procedure SaveLogClick(Sender: TObject);
    procedure ClearLogClick(Sender: TObject);
    procedure Shortcut(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure DropFiles(Sender: TObject; const FileNames: array of string);
    procedure LoadProgram(const AFileName: string);
    procedure CommunicationChanged(Sender: TObject);
    procedure SelectionChanged(Sender: TObject);
    procedure ConnectClick(Sender: TObject);
    procedure OpenClick(Sender: TObject);
    procedure CommandClick(Sender: TObject);
    procedure FramingClick(Sender: TObject);
    function BeginFraming: Boolean;
    procedure OutlineClick(Sender: TObject);
    procedure ShowProgram(FirstLine: Integer);
    procedure ProgramRangeNote;
    procedure SearchLargeProgram(const Query: string);
    procedure JogClick(Sender: TObject);
    procedure Tick(Sender: TObject);
    procedure Log(const AText: string);
    procedure ZeroAssistClick(Sender: TObject);
    function CheckBlockDepth(out Msg: string): Boolean;
    procedure UpdateControls;
    procedure UpdateMachineTypeLayout;
    function AskTargetPosition(var AX, AY, AZ: Double): Boolean;
    procedure FeedRateChanged(Sender: TObject);
    procedure Closing(Sender: TObject; var CanClose: Boolean);
    procedure LaserBrandChanged(Sender: TObject);
    procedure LaserModelChanged(Sender: TObject);
    procedure LaserTravelChanged(Sender: TObject);
    procedure CustomLaserChanged(Sender: TObject);
    procedure LaserParamChanged(Sender: TObject);
    procedure SyncLaserSettingsToUI;
    procedure SyncLaserSettingsFromUI;
    procedure RefreshSerialPorts;
    procedure DeviceComboDropDown(Sender: TObject);
    procedure PrinterBrandChanged(Sender: TObject);
    procedure PrinterModelChanged(Sender: TObject);
    procedure ResinBrandChanged(Sender: TObject);
    procedure ResinModelChanged(Sender: TObject);
    procedure ResinOpenClick(Sender: TObject);
    procedure ResinCopyClick(Sender: TObject);
    procedure ResinLinkChanged(Sender: TObject);
    procedure ResinTestClick(Sender: TObject);
    procedure ResinSearchClick(Sender: TObject);
    procedure ResinSendClick(Sender: TObject);
    function ResinSelectedLink: TResinLink;
    function ResinNetSettings: TResinNetSettings;
    procedure StartResinNet(const AFile: string; ATest: Boolean; ASend: Boolean = True; const AExportTo: string = '');
    procedure ResinExportClick(Sender: TObject);
    function ResinCurrentModel(out M: TResinModel): Boolean;
    procedure ResinNetProgress(const Done, Total: Int64; const Stage: string);
    procedure ResinNetFinished(const AResult, AError: string; ATest: Boolean);
    function CheckResinJobUI: Boolean;
    procedure TempConfigChanged(Sender: TObject);
    procedure RouterBrandChanged(Sender: TObject);
    procedure RouterModelChanged(Sender: TObject);
    procedure RouterTravelChanged(Sender: TObject);
    function NewTravelSpin(AParent: TWinControl; AIndex: Integer; const AHint: string): TFloatSpinEdit;
    procedure ApplyTempsClick(Sender: TObject);
    procedure CooldownTempsClick(Sender: TObject);
  public
    constructor Create(AOwner: TComponent); override;
    constructor CreateWithEquipmentFile(AOwner: TComponent; const AFileName: string);
    procedure OpenProgramFile(const AFileName: string);
  public
    { tarefa do MultiProject (--task / --file): o resultado da execucao volta em <arquivo>.result.json }
    TaskFile, TaskArtifact: string;
    TaskRunStarted: TDateTime;
    procedure ReportTaskResult(const AStatus, AMsg: string);
  private
    AskingOperator: Boolean;
    AskedHold: Integer;      { ultima parada M0 ja perguntada }
    procedure AskOperator;
    function AskHold(const ATitle, AText: string): Boolean;
    function Ask(const ATitle, AText: string): Boolean;
  public
    { substitui a pergunta da parada M0 (testes) }
    OnAskHold: function(const ATitle, AText: string): Boolean of object;
    { pacote de camadas de impressora de resina (.zip) }
    procedure OpenResinJob(const AFileName: string);
    procedure OpenFile(const AFileName: string);
    procedure SetAnalysisEnvelope(const Value: TMachineEnvelope);
    procedure ApplyMachineEnvelope;
    property ProgramTrace: TGCodeTrace read Trace;
    property AnalysisReport: TGCodeReport read Report;
    destructor Destroy; override;
  end;

implementation

uses LazFileUtils, multisuite_limits;

procedure TMainForm.CreateCalibrationTab;
var Scroll: TScrollBox; L: TLabel;
  function SpinAt(const AName, CaptionText: string; Y: Integer; DefaultValue: Double): TFloatSpinEdit;
  begin
    LabelAt(Scroll,CaptionText,24,Y);
    Result:=TFloatSpinEdit.Create(Self); Result.Name:=AName; Result.Parent:=Scroll;
    Result.SetBounds(280,Y-3,130,30); Result.DecimalPlaces:=2;
    Result.MinValue:=0.01; Result.MaxValue:=10000; Result.Increment:=0.1; Result.Value:=DefaultValue;
  end;
begin
  Calibration:=TBedCalibration.Create(Session);
  CalibrationTab:=TTabSheet.Create(Self); CalibrationTab.Name:='CalibrationTab';
  CalibrationTab.PageControl:=Pages; CalibrationTab.Caption:='Calibração';
  Scroll:=TScrollBox.Create(Self); Scroll.Parent:=CalibrationTab; Scroll.Align:=alClient;
  L:=LabelAt(Scroll,'Calibração manual da mesa pelos quatro cantos',24,24);
  L.Font.Style:=[fsBold];
  CalZ:=SpinAt('CalibrationDistance','Distância da base / Z (mm)',80,2);
  CalX:=SpinAt('CalibrationMarginX','Margem X (mm)',128,5);
  CalY:=SpinAt('CalibrationMarginY','Margem Y (mm)',176,5);
  CalTravelZ:=SpinAt('CalibrationTravelZ','Altura de movimentação Z (mm)',224,10);
  CalTravelZ.MinValue:=10;
  L:=LabelAt(Scroll,'Antes de iniciar: defina Z zero na base e X/Y zero no canto da área útil. '+
    'Confira o curso X/Y/Z em Configurações. '+
    'O spindle/laser será desligado. Os deslocamentos usam a altura Z de movimentação e avanço de 300 mm/min.',24,278);
  L.AutoSize:=False; L.WordWrap:=True; L.SetBounds(24,278,560,85);
  CalStart:=ButtonAt(Scroll,'Iniciar calibração',24,378,190,@CalibrationClick);
  CalStart.Name:='CalibrationStart';
  CalPrevious:=ButtonAt(Scroll,'Canto anterior',24,433,180,@CalibrationClick);
  CalPrevious.Name:='CalibrationPrevious';
  CalNext:=ButtonAt(Scroll,'Próximo canto',220,433,180,@CalibrationClick);
  CalNext.Name:='CalibrationNext';
  CalFinish:=ButtonAt(Scroll,'Finalizar',416,433,150,@CalibrationClick);
  CalFinish.Name:='CalibrationFinish';
  CalStatus:=LabelAt(Scroll,'',24,498); CalStatus.AutoSize:=False;
  CalStatus.WordWrap:=True; CalStatus.SetBounds(24,498,550,90);
end;

procedure TMainForm.CalibrationClick(Sender: TObject);
begin
  if Assigned(Accessories) then Accessories.Suspend;
  if Sender=CalStart then Calibration.Start(CalX.Value,CalY.Value,CalZ.Value,300,CalTravelZ.Value)
  else if Sender=CalPrevious then Calibration.Navigate(-1)
  else if Sender=CalNext then Calibration.Navigate(1)
  else if Sender=CalFinish then Calibration.Finish;
  Log(Calibration.MessageText);
  UpdateControls;
end;

procedure TMainForm.UpdateCalibration;
var Ready: Boolean;
begin
  if not Assigned(Calibration) then Exit;
  Ready:=Session.Connected and Session.ControllerReady and
    (Session.MachineState=msIdle) and not Session.WaitingForReply and
    not (Session.State in [ssRunning,ssPaused,ssError]) and Session.SupportsAxis(axZ);
  CalStart.Enabled:=Ready and not Calibration.Active;
  CalPrevious.Enabled:=Ready and Calibration.Active and (Calibration.Stage=0) and (Calibration.Corner>0);
  CalNext.Enabled:=Ready and Calibration.Active and (Calibration.Stage=0) and (Calibration.Corner<3);
  CalFinish.Enabled:=Calibration.Active;
  CalZ.Enabled:=not Calibration.Active; CalX.Enabled:=CalZ.Enabled; CalY.Enabled:=CalZ.Enabled; CalTravelZ.Enabled:=CalZ.Enabled;
  CalStatus.Caption:=Calibration.MessageText;
  Accessories.Enabled:=not Calibration.Active;
  if Calibration.Active then Accessories.Suspend;
end;

function TMainForm.Panel(ParentControl: TWinControl; Alignment: TAlign; Size: Integer): TPanel;
begin
  Result := TPanel.Create(Self);
  Result.Parent := ParentControl;
  Result.BevelOuter := bvNone;
  Result.Color := clSuiteSurface;
  Result.ParentColor := False;
  Result.Align := Alignment;
  if Alignment in [alLeft, alRight] then Result.Width := Size else Result.Height := Size;
end;

function TMainForm.LabelAt(ParentControl: TWinControl; const AText: string; X, Y: Integer): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := ParentControl;
  Result.Caption := AText;
  Result.SetBounds(X, Y, 200, 24);
end;

procedure TMainForm.AddTabIcon(AKind: TSuiteIconKind; AColor: TColor);
var
  Bmp: TBitmap;
begin
  Bmp := RenderSuiteIcon(AKind, 16, AColor, sifNone, 2);
  try
    TabImages.Add(Bmp, nil);
  finally
    Bmp.Free;
  end;
end;

procedure TMainForm.HeaderResize(Sender: TObject);
begin
  if (HeaderBar = nil) or (BtnConnect = nil) then Exit;
  BtnConnect.Left := HeaderBar.RightEdge - BtnConnect.Width - 8;
  if EquipmentCombo <> nil then
    EquipmentCombo.Left := BtnConnect.Left - EquipmentCombo.Width - 14;
  if StateLabel <> nil then
  begin
    if EquipmentCombo <> nil then
      StateLabel.AnchorRight := EquipmentCombo.Left - 14
    else
      StateLabel.AnchorRight := BtnConnect.Left - 14;
    StateLabel.AutoFit;
  end;
end;

{ Distribui os botoes visiveis da barra de acoes; a parada de emergencia
  fica isolada a direita. }
procedure TMainForm.LayoutActions;
var X, Y, Extra: Integer;
  procedure NextRow;
  begin X := 16; Inc(Y, 46); end;
  procedure Place(B: TSuiteButton; AGapAfter: Integer);
  begin
    if (B = nil) or not B.Visible then Exit;
    if X + B.Width > ActionsBar.ClientWidth - 16 then NextRow;
    B.Left := X; B.Top := Y;
    Inc(X, B.Width + AGapAfter);
  end;
begin
  if (ActionsBar = nil) or (BtnStop = nil) then Exit;
  X := 16; Y := 14;
  Place(BtnOpen, 8); Place(BtnZeroAssist, 8); Place(BtnFraming, 8); Inc(X, 12);
  Place(BtnStart, 8); Place(BtnPause, 8); Place(BtnResume, 8);
  if Assigned(BtnOutline) and BtnOutline.Visible and
     (X + BtnOutline.Width + BtnStop.Width + 36 > ActionsBar.ClientWidth) then NextRow;
  Place(BtnOutline, 8);
  if X + 12 + BtnStop.Width > ActionsBar.ClientWidth - 16 then NextRow;
  BtnStop.Top := Y;
  BtnStop.Left := Max(X + 12, ActionsBar.ClientWidth - BtnStop.Width - 16);
  Extra := Y - 14;
  if Assigned(FileLabel) then FileLabel.Top := 60 + Extra;
  if Assigned(ProgramInfoLabel) then ProgramInfoLabel.Top := 78 + Extra;
  if ActionsBar.Height <> 100 + Extra then ActionsBar.Height := 100 + Extra;
end;

procedure TMainForm.FooterResize(Sender: TObject);
begin
  if Progress <> nil then
    Progress.Width := Max(50, TPanel(Sender).ClientWidth - 24);
end;

procedure TMainForm.ActionsResize(Sender: TObject);
begin
  LayoutActions;
end;

procedure TMainForm.SidePaint(Sender: TObject);
var
  P: TPanel;
begin
  P := TPanel(Sender);
  P.Canvas.Pen.Color := clSuiteBorder;
  P.Canvas.Line(P.Width - 1, 0, P.Width - 1, P.Height);
end;

procedure TMainForm.ActionsPaint(Sender: TObject);
var
  P: TPanel;
begin
  P := TPanel(Sender);
  P.Canvas.Pen.Color := clSuiteBorder;
  P.Canvas.Line(0, P.Height - 1, P.Width, P.Height - 1);
end;

function TMainForm.ButtonAt(ParentControl: TWinControl; const AText: string;
  X, Y, W: Integer; Handler: TNotifyEvent): TSuiteButton;
begin
  Result := TSuiteButton.Create(Self);
  Result.Parent := ParentControl;
  Result.Caption := AText;
  Result.SetBounds(X, Y, W, 34);
  Result.OnClick := Handler;
end;

const
  { Layout do painel lateral }
  SIDE_W  = 332;
  SIDE_X  = 20;
  COL_W   = 143;
  COL2_X  = 169;
  ROW1_Y  = 294;
  ROW2_Y  = 336;
  ROW3_Y  = 378;
  ROW_H   = 36;

constructor TMainForm.Create(AOwner: TComponent);
begin
  CreateWithEquipmentFile(AOwner, EquipmentFileName);
end;

constructor TMainForm.CreateWithEquipmentFile(AOwner: TComponent; const AFileName: string);
var
  Header: TSuiteHeader;
  Body, Side, Workspace, Actions, Footer, ConsoleBar, SearchBar, LogBar: TPanel;
  Title: TSuiteSectionTitle;
  L: TLabel; I: Integer;
  B: TSuiteButton;
  RL: TResinLink;
const
  JogNames: array[0..5] of string = ('X-', 'X+', 'Y-', 'Y+', 'Z-', 'Z+');
  JogIcons: array[0..5] of TSuiteIconKind = (sikArrowLeft, sikArrowRight,
    sikArrowDown, sikArrowUp, sikArrowDown, sikArrowUp);
begin
  inherited CreateNew(AOwner);
  FEquipmentFile := AFileName;
  Caption := 'MultiCNC | Control Panel';
  Position := poScreenCenter;
  SetBounds(0, 0, 1180, 800);
  Constraints.MinWidth := 1180;
  Constraints.MinHeight := 700;
  Font.Name := 'Segoe UI';
  Font.Size := 10;
  Color := clSuiteSurface;
  OnCloseQuery := @Closing;
  KeyPreview := True;
  OnKeyDown := @Shortcut;
  AllowDropFiles := True;
  OnDropFiles := @DropFiles;
  Trace := TGCodeTrace.Create;
  Envelope := DefaultEnvelope(300,300,100);
  Session := TSimulationSession.Create;
  Session.OnLog := @Log;

  { Top Header: faixa em degrade, estado e conexao }
  Header := TSuiteHeader.Create(Self);
  Header.Parent := Self;
  Header.Align := alTop;
  Header.Height := 76;
  Header.Setup('MultiCNC', 'Equipamentos e programas CNC', sikCNC);
  Header.OnResize := @HeaderResize;
  HeaderBar := Header;

  BtnConnect := ButtonAt(Header, 'Connect Device', 0, 19, 200, @ConnectClick);
  BtnConnect.Height := 38;
  BtnConnect.BackColor := clSuiteNavy2;
  BtnConnect.SetLook(sbsSolid, clSuitePrimary, sikPlug);

  StateLabel := TSuiteBadge.Create(Self);
  StateLabel.Name := 'ConnectionState';
  StateLabel.Parent := Header;
  StateLabel.SetBounds(600, 23, 160, 30);
  StateLabel.Caption := 'Disconnected';

  { Bottom Status Bar }
  Status := TStatusBar.Create(Self);
  Status.Parent := Self;
  Status.Align := alBottom;
  Status.SimplePanel := True;
  Status.SimpleText := 'Commands validated and sent with confirmation (ok). Keep physical emergency stop within reach.';

  { Main Body }
  Body := Panel(Self, alClient, 0);

  { Left Manual Jog & Indicator Panel }
  Side := Panel(Body, alLeft, SIDE_W);
  Side.Color := clSuiteCard;
  Side.OnPaint := @SidePaint;

  Title := TSuiteSectionTitle.CreateTitle(Self, 'MANUAL JOG', sikMove, clSuitePrimary);
  Title.Parent := Side;
  Title.SetBounds(SIDE_X, 14, 260, 22);

  L := LabelAt(Side, 'Step (mm)', SIDE_X, 42);
  L.AutoSize := False;
  L.Width := COL_W;
  L.Font.Size := 9;
  L.Font.Color := clSuiteMuted;
  StepSize := TFloatSpinEdit.Create(Self);
  StepSize.Parent := Side;
  StepSize.SetBounds(SIDE_X, 62, COL_W, 28);
  StepSize.MinValue := 0.01;
  StepSize.MaxValue := 100;
  StepSize.DecimalPlaces := 2;
  StepSize.Increment := 0.1;
  StepSize.Value := 1;

  L := LabelAt(Side, 'Feed rate (mm/min)', COL2_X, 42);
  L.AutoSize := False;
  L.Width := COL_W;
  L.Font.Size := 9;
  L.Font.Color := clSuiteMuted;
  FeedRate := TSpinEdit.Create(Self);
  FeedRate.Parent := Side;
  FeedRate.SetBounds(COL2_X, 62, COL_W, 28);
  FeedRate.MinValue := 1;
  FeedRate.MaxValue := 10000;
  FeedRate.Value := 500;
  FeedRate.OnChange := @FeedRateChanged;

  { Jog em cruz: XY a esquerda, Z a direita (X vermelho, Y verde, Z azul) }
  for I := 0 to 5 do begin
    JogButtons[I] := ButtonAt(Side, JogNames[I], 0, 0, 58, @JogClick);
    JogButtons[I].Tag := I;
    case I div 2 of
      0: JogButtons[I].SetLook(sbsSoft, clSuiteAxisX, JogIcons[I]);
      1: JogButtons[I].SetLook(sbsSoft, clSuiteAxisY, JogIcons[I]);
    else
      JogButtons[I].SetLook(sbsSoft, clSuiteAxisZ, JogIcons[I]);
    end;
  end;
  JogButtons[3].SetBounds(SIDE_X + 72, 104, 66, 44);   { Y+ }
  JogButtons[0].SetBounds(SIDE_X, 154, 66, 44);        { X- }
  JogButtons[1].SetBounds(SIDE_X + 144, 154, 66, 44);  { X+ }
  JogButtons[2].SetBounds(SIDE_X + 72, 204, 66, 44);   { Y- }
  JogButtons[5].SetBounds(SIDE_X + 222, 104, 70, 69);  { Z+ }
  JogButtons[4].SetBounds(SIDE_X + 222, 179, 70, 69);  { Z- }
  L := LabelAt(Side, 'XY', SIDE_X + 72, 154);
  L.AutoSize := False;
  L.SetBounds(SIDE_X + 72, 154, 66, 44);
  L.Alignment := taCenter;
  L.Layout := tlCenter;
  L.Font.Size := 9;
  L.Font.Style := [fsBold];
  L.Font.Color := clSuiteFaint;

  Title := TSuiteSectionTitle.CreateTitle(Self, 'MACHINE', sikGear, clSuitePrimary);
  Title.Parent := Side;
  Title.SetBounds(SIDE_X, 264, 260, 22);

  BtnHome := ButtonAt(Side, 'Go Home', SIDE_X, ROW1_Y, COL_W, @CommandClick);
  BtnHome.SetLook(sbsOutline, clSuitePrimary, sikHome);
  BtnHome.Hint := 'Return axes to recorded HOME position (G28).';
  BtnHome.ShowHint := True;
  BtnSetHome := ButtonAt(Side, 'Set Home Ref', COL2_X, ROW1_Y, COL_W, @CommandClick);
  BtnSetHome.SetLook(sbsOutline, clSuiteInfo, sikFlag);
  BtnSetHome.Hint := 'Record current axes position as application reference HOME (G28.1) without moving.';
  BtnSetHome.ShowHint := True;
  BtnGoTo := ButtonAt(Side, 'Go To Position', COL2_X, ROW1_Y, COL_W, @CommandClick);
  BtnGoTo.SetLook(sbsOutline, clSuiteInfo, sikPointer);
  BtnGoTo.Hint := 'Move the head to an absolute X/Y/Z position (G90 G0), checked against the machine travel.';
  BtnGoTo.ShowHint := True;
  BtnGoTo.Visible := False;

  BtnPhysicalHome := ButtonAt(Side, 'Physical Homing', SIDE_X, ROW2_Y, COL_W, @CommandClick);
  BtnPhysicalHome.Name := 'PhysicalHoming';
  BtnPhysicalHome.SetLook(sbsOutline, clSuitePrimary, sikTarget);
  BtnPhysicalHome.Hint := 'Run physical homing cycle on endstop switches ($H in GRBL / G28 in Marlin 3D).';
  BtnPhysicalHome.ShowHint := True;
  BtnZero := ButtonAt(Side, 'Zero Workpiece', COL2_X, ROW2_Y, COL_W, @CommandClick);
  BtnZero.SetLook(sbsOutline, clSuiteSuccess, sikOrigin);
  BtnZero.Hint := 'Set current position as workpiece coordinate origin (G92 X0 Y0 Z0).';
  BtnZero.ShowHint := True;

  BtnStatus := ButtonAt(Side, 'Status / Pos', SIDE_X, ROW3_Y, COL_W, @CommandClick);
  BtnStatus.SetLook(sbsOutline, clSuiteInfo, sikPulse);
  BtnStatus.Hint := 'Query machine state and position (? in GRBL / M114 in Marlin).';
  BtnStatus.ShowHint := True;
  BtnUnlock := ButtonAt(Side, 'Unlock', COL2_X, ROW3_Y, COL_W, @CommandClick);
  BtnUnlock.SetLook(sbsOutline, clSuiteWarning, sikUnlock);
  BtnUnlock.Hint := 'Unlock machine from alarm state ($X in GRBL / M999 in Marlin).';
  BtnUnlock.ShowHint := True;

  { Leitura de posicao (DRO) }
  Title := TSuiteSectionTitle.CreateTitle(Self, 'POSITION', sikGauge, clSuitePrimary);
  Title.Parent := Side;
  Title.SetBounds(SIDE_X, 424, 260, 22);

  DroPanel := TPanel.Create(Self);
  DroPanel.Parent := Side;
  DroPanel.BevelOuter := bvNone;
  DroPanel.Color := clSuiteNavy;
  DroPanel.SetBounds(SIDE_X, 450, COL_W * 2 + 6, 104);

  PositionLabel := LabelAt(DroPanel, 'Position: -', 14, 8);
  PositionLabel.Name := 'PositionLabel';
  PositionLabel.Caption := 'Position: -';
  PositionLabel.AutoSize := False;
  PositionLabel.SetBounds(14, 8, COL_W * 2 - 22, 56);
  PositionLabel.WordWrap := True;
  PositionLabel.Font.Name := 'Consolas';
  PositionLabel.Font.Size := 10;
  PositionLabel.Font.Color := SuiteRGB(110, 231, 183);

  HomeLabel := LabelAt(DroPanel, 'HOME: -', 14, 64);
  HomeLabel.Name := 'HomeLabel';
  HomeLabel.Caption := 'HOME: -';
  HomeLabel.AutoSize := False;
  HomeLabel.SetBounds(14, 64, COL_W * 2 - 22, 36);
  HomeLabel.WordWrap := True;
  HomeLabel.Font.Name := 'Consolas';
  HomeLabel.Font.Size := 9;
  HomeLabel.Font.Color := SuiteRGB(252, 211, 77);

  { 3D Printer Temperature Indicator Group in Side Panel }
  GbSideTemperatures := TGroupBox.Create(Self);
  GbSideTemperatures.Parent := Side;
  GbSideTemperatures.Caption := '3D Printer Temperatures';
  GbSideTemperatures.SetBounds(SIDE_X - 4, 562, COL_W * 2 + 14, 128);
  GbSideTemperatures.Visible := False;

  LabelAt(GbSideTemperatures, 'Nozzle / Hotend:', 10, 2);
  LblNozzleTemp := TLabel.Create(Self);
  LblNozzleTemp.Parent := GbSideTemperatures;
  LblNozzleTemp.SetBounds(10, 23, 215, 20);
  LblNozzleTemp.Font.Name := 'Consolas';
  LblNozzleTemp.Font.Style := [fsBold];
  LblNozzleTemp.Font.Size := 9;
  LblNozzleTemp.Font.Color := clSuiteDanger;
  LblNozzleTemp.Caption := 'Real: - C  |  Config: 200 C';

  LabelAt(GbSideTemperatures, 'Heated Bed:', 10, 46);
  LblBedTemp := TLabel.Create(Self);
  LblBedTemp.Parent := GbSideTemperatures;
  LblBedTemp.SetBounds(10, 67, 215, 20);
  LblBedTemp.Font.Name := 'Consolas';
  LblBedTemp.Font.Style := [fsBold];
  LblBedTemp.Font.Size := 9;
  LblBedTemp.Font.Color := clSuiteWarning;
  LblBedTemp.Caption := 'Real: - C  |  Config: 60 C';

  LblHeaterStatus := TLabel.Create(Self);
  LblHeaterStatus.Parent := GbSideTemperatures;
  LblHeaterStatus.SetBounds(10, 93, 215, 18);
  LblHeaterStatus.Font.Size := 8;
  LblHeaterStatus.Font.Color := clSuiteMuted;
  LblHeaterStatus.Caption := 'Heaters Standby / Off';

  { Workspace (Center / Right) }
  Workspace := Panel(Body, alClient, 0);
  Actions := Panel(Workspace, alTop, 100);
  Actions.Color := clSuiteCard;
  Actions.OnPaint := @ActionsPaint;
  Actions.OnResize := @ActionsResize;
  ActionsBar := Actions;

  BtnOpen := ButtonAt(Actions, 'Open Program...', 16, 14, 158, @OpenClick);
  BtnOpen.Height := 38;
  BtnOpen.ShowHint := True;
  BtnOpen.SetLook(sbsOutline, clSuitePrimary, sikFolder);
  BtnFraming := ButtonAt(Actions, 'Frame (Test)', 0, 14, 128, @FramingClick);
  BtnFraming.Height := 38;
  BtnFraming.SetLook(sbsOutline, SuiteRGB(124, 58, 237), sikFrame);
  BtnZeroAssist := ButtonAt(Actions, 'Zero pelo bloco', 0, 14, 158, @ZeroAssistClick);
  BtnZeroAssist.Name := 'ZeroAssist';
  BtnZeroAssist.Height := 38;
  BtnZeroAssist.SetLook(sbsOutline, clSuiteSuccess, sikOrigin);
  BtnZeroAssist.Hint := 'Router: informe a espessura do bloco, marque um canto do bloco (X/Y) e o topo (Z); o MultiCNC mostra e aplica o ponto zero do G-code e confere se o corte cabe na espessura (folga minima de 2 mm).';
  BtnZeroAssist.ShowHint := True;
  BtnStart := ButtonAt(Actions, 'Start', 0, 14, 100, @CommandClick);
  BtnStart.Height := 38;
  BtnStart.SetLook(sbsSolid, clSuiteSuccess, sikPlay);
  BtnPause := ButtonAt(Actions, 'Pause', 0, 14, 100, @CommandClick);
  BtnPause.Height := 38;
  BtnPause.SetLook(sbsSolid, clSuiteWarning, sikPause);
  BtnResume := ButtonAt(Actions, 'Resume', 0, 14, 110, @CommandClick);
  BtnResume.Height := 38;
  BtnResume.SetLook(sbsSoft, clSuitePrimary, sikPlay);
  BtnOutline := ButtonAt(Actions, 'Outline', 0, 14, 110, @OutlineClick);
  BtnOutline.Name := 'Outline';
  BtnOutline.Height := 38;
  BtnOutline.SetLook(sbsOutline, clSuiteInfo, sikFrame);
  BtnOutline.Hint := 'Trace the program XY limits with laser OFF; automatic feed targets 8 seconds including approach. Firmware limits may extend this time.';
  BtnOutline.ShowHint := True;
  BtnStop := ButtonAt(Actions, 'Emergency Stop', 0, 14, 168, @CommandClick);
  BtnStop.Height := 38;
  BtnStop.SetLook(sbsSolid, clSuiteDanger, sikStop);
  BtnStop.Hint := 'Stop the machine immediately.';
  BtnStop.ShowHint := True;

  FileLabel := LabelAt(Actions, 'No file opened', 16, 60);
  FileLabel.Font.Style := [fsBold];
  FileLabel.Font.Color := clSuiteText;
  ProgramInfoLabel := LabelAt(Actions, 'No program loaded', 16, 78);
  ProgramInfoLabel.Width := 800;
  ProgramInfoLabel.Font.Size := 9;
  ProgramInfoLabel.Font.Color := clSuiteMuted;
  ProgramInfoLabel.Anchors := [akLeft, akTop, akRight];
  ProgramInfoLabel.ShowHint := True;

  Footer := Panel(Workspace, alBottom, 62);
  ProgressLabel := LabelAt(Footer, '0 / 0 commands sent', 12, 6);
  ProgressLabel.Font.Color := clSuiteMuted;
  Progress := TProgressBar.Create(Self);
  Progress.Parent := Footer;
  Progress.SetBounds(12, 31, 610, 18);
  Footer.OnResize := @FooterResize;

  { Icones das abas }
  TabImages := TImageList.Create(Self);
  TabImages.Width := 16;
  TabImages.Height := 16;
  AddTabIcon(sikFile, clSuitePrimary);
  AddTabIcon(sikGear, clSuiteMuted);
  AddTabIcon(sikTerminal, clSuiteSuccess);

  Pages := TPageControl.Create(Self);
  Pages.Parent := Workspace;
  Pages.Align := alClient;
  Pages.BorderSpacing.Around := 8;
  Pages.Images := TabImages;

  { Tab 1: Program }
  ProgramTab := TTabSheet.Create(Self);
  ProgramTab.PageControl := Pages;
  ProgramTab.Caption := 'Program';
  ProgramTab.ImageIndex := 0;
  SearchBar := Panel(ProgramTab, alTop, 80);
  SearchBar.Color := clSuiteCard;
  L := LabelAt(SearchBar, 'Search in program (Ctrl+F)', 10, 4);
  L.Font.Size := 9;
  L.Font.Color := clSuiteMuted;
  SearchEdit := TEdit.Create(Self);
  SearchEdit.Name := 'ProgramSearch';
  SearchEdit.Parent := SearchBar;
  SearchEdit.SetBounds(10, 25, 300, 28);
  SearchEdit.Text := '';
  SearchEdit.TextHint := 'e.g.: G1, X10 or M3';
  SearchEdit.OnChange := @SearchChanged;
  B := ButtonAt(SearchBar, 'Next (F3)', 320, 22, 132, @SearchClick);
  B.Name := 'FindNext';
  B.Caption := 'Next (F3)';
  B.SetLook(sbsOutline, clSuitePrimary, sikSearch);
  SearchResult := LabelAt(SearchBar, 'Case-insensitive search.', 10, 58);
  SearchResult.Name := 'SearchResult';
  SearchResult.Caption := 'Case-insensitive search.';
  SearchResult.Font.Size := 9;
  SearchResult.Font.Color := clSuiteMuted;
  ProgramMemo := TMemo.Create(Self);
  ProgramMemo.Name := 'ProgramText';
  ProgramMemo.Parent := ProgramTab;
  ProgramMemo.Align := alClient;
  ProgramMemo.ReadOnly := True;
  ProgramMemo.WordWrap := False;
  ProgramMemo.ScrollBars := ssAutoBoth;
  ProgramMemo.Font.Name := 'Consolas';
  ProgramMemo.Text := 'Open a .nc, .gcode or .tap file to inspect and run.';

  { Tab 2: Config }
  ConfigTab := TTabSheet.Create(Self);
  ConfigTab.PageControl := Pages;
  ConfigTab.Caption := 'Config';
  ConfigTab.ImageIndex := 1;

  ConfigScrollBox := TScrollBox.Create(Self);
  ConfigScrollBox.Parent := ConfigTab;
  ConfigScrollBox.Align := alClient;
  ConfigScrollBox.BorderStyle := bsNone;
  ConfigScrollBox.HorzScrollBar.Tracking := True;
  ConfigScrollBox.VertScrollBar.Tracking := True;

  { Connection Settings Group inside Config }
  GbConnection := TGroupBox.Create(Self);
  GbConnection.Parent := ConfigScrollBox;
  GbConnection.Caption := 'Connection Settings';
  GbConnection.SetBounds(15, 10, 715, 100);

  LabelAt(GbConnection, 'Machine', 15, 5);
  MachineType := TComboBox.Create(Self);
  MachineType.Name := 'MachineType';
  MachineType.Parent := GbConnection;
  MachineType.SetBounds(15, 29, 140, 30);
  MachineType.Style := csDropDownList;
  MachineType.Items.Add('CNC Router');
  MachineType.Items.Add('CNC Laser');
  MachineType.Items.Add('3D Printer');
  MachineType.Items.Add('Resin 3D Printer (MSLA)');
  MachineType.ItemIndex := 0;
  MachineType.OnChange := @SelectionChanged;

  LabelAt(GbConnection, 'Protocol', 165, 5);
  ProtocolType := TComboBox.Create(Self);
  ProtocolType.Name := 'ProtocolType';
  ProtocolType.Parent := GbConnection;
  ProtocolType.SetBounds(165, 29, 115, 30);
  ProtocolType.Style := csDropDownList;
  ProtocolType.Items.Add('GRBL');
  ProtocolType.Items.Add('Marlin');
  ProtocolType.ItemIndex := 0;
  ProtocolType.OnChange := @SelectionChanged;

  LabelAt(GbConnection, 'Interface', 290, 5);
  CommunicationMode := TComboBox.Create(Self);
  CommunicationMode.Name := 'CommunicationMode';
  CommunicationMode.Parent := GbConnection;
  CommunicationMode.SetBounds(290, 29, 90, 28);
  CommunicationMode.Items.Add('Serial');
  CommunicationMode.Items.Add('TCP');
  CommunicationMode.Items.Add('Simulador local');
  CommunicationMode.ItemIndex := 0;
  CommunicationMode.Style := csDropDownList;
  CommunicationMode.OnChange := @CommunicationChanged;

  SerialPanel := TPanel.Create(Self);
  SerialPanel.Parent := GbConnection;
  SerialPanel.SetBounds(390, 0, 315, 75);
  SerialPanel.BevelOuter := bvNone;

  TCPPanel := TPanel.Create(Self);
  TCPPanel.Parent := GbConnection;
  TCPPanel.SetBounds(390, 0, 315, 75);
  TCPPanel.BevelOuter := bvNone;

  SerialDeviceList := TAIListSerialDevices.Create(Self);
  SerialDeviceList.IncludeSystemPorts := True;
  SerialDeviceList.IncludeUSBSerial := True;
  SerialDeviceList.IncludeBluetooth := True;

  LabelAt(SerialPanel, 'COM Port', 0, 5);
  DeviceEdit := TComboBox.Create(Self);
  DeviceEdit.Name := 'SerialPort';
  DeviceEdit.Parent := SerialPanel;
  DeviceEdit.SetBounds(0, 29, 140, 30);
  DeviceEdit.Style := csDropDownList;
  DeviceEdit.Hint := 'Serial COM ports detected in the system. Click to refresh.';
  DeviceEdit.ShowHint := True;
  DeviceEdit.OnDropDown := @DeviceComboDropDown;
  RefreshSerialPorts;

  LabelAt(SerialPanel, 'Baud Rate', 150, 5);
  BaudCombo := TComboBox.Create(Self);
  BaudCombo.Name := 'BaudRate';
  BaudCombo.Parent := SerialPanel;
  BaudCombo.SetBounds(150, 29, 130, 30);
  BaudCombo.Style := csDropDown;
  BaudCombo.Items.Add('115200');
  BaudCombo.Items.Add('250000');
  BaudCombo.Items.Add('57600');
  BaudCombo.Items.Add('38400');
  BaudCombo.Items.Add('19200');
  BaudCombo.Items.Add('9600');
  BaudCombo.Text := '115200';
  BaudCombo.Hint := 'Connection baud rate speed (bps).';
  BaudCombo.ShowHint := True;

  LabelAt(TCPPanel, 'Device IP Address', 0, 5);
  HostEdit := TEdit.Create(Self);
  HostEdit.Name := 'TCPHost';
  HostEdit.Parent := TCPPanel;
  HostEdit.SetBounds(0, 29, 160, 30);
  HostEdit.Text := '127.0.0.1';

  LabelAt(TCPPanel, 'TCP Port', 170, 5);
  PortEdit := TEdit.Create(Self);
  PortEdit.Name := 'TCPPort';
  PortEdit.Parent := TCPPanel;
  PortEdit.SetBounds(170, 29, 90, 30);
  PortEdit.Text := '9000';

  CommunicationChanged(Self);

  { CNC Router Brand & Model Profile Group }
  GbRouterProfile := TGroupBox.Create(Self);
  GbRouterProfile.Parent := ConfigScrollBox;
  GbRouterProfile.Caption := 'CNC Router Brand && Model Profile';
  GbRouterProfile.SetBounds(15, 120, 715, 290);
  GbRouterProfile.Visible := False;

  LabelAt(GbRouterProfile, 'Brand:', 15, 8);
  RouterBrandCombo := TComboBox.Create(Self);
  RouterBrandCombo.Name := 'RouterBrand';
  RouterBrandCombo.Parent := GbRouterProfile;
  RouterBrandCombo.SetBounds(15, 30, 220, 30);
  RouterBrandCombo.Style := csDropDownList;
  RouterBrandCombo.OnChange := @RouterBrandChanged;

  LabelAt(GbRouterProfile, 'Model:', 250, 8);
  RouterModelCombo := TComboBox.Create(Self);
  RouterModelCombo.Name := 'RouterModel';
  RouterModelCombo.Parent := GbRouterProfile;
  RouterModelCombo.SetBounds(250, 30, 300, 30);
  RouterModelCombo.Style := csDropDownList;
  RouterModelCombo.OnChange := @RouterModelChanged;

  LabelAt(GbRouterProfile, 'Machine travel X / Y / Z (mm) - filled by the profile, adjust to your machine:', 15, 68);
  SpRouterX := NewTravelSpin(GbRouterProfile, 0, 'X travel (mm)');
  SpRouterY := NewTravelSpin(GbRouterProfile, 1, 'Y travel (mm)');
  SpRouterZ := NewTravelSpin(GbRouterProfile, 2, 'Z travel (mm)');

  LabelAt(GbRouterProfile, 'Standard Factory Specifications:', 15, 130);
  RouterSpecsLabel := TLabel.Create(Self);
  RouterSpecsLabel.Parent := GbRouterProfile;
  RouterSpecsLabel.SetBounds(15, 154, 680, 110);
  RouterSpecsLabel.AutoSize := False;
  RouterSpecsLabel.ShowAccelChar := False;
  RouterSpecsLabel.WordWrap := True;
  RouterSpecsLabel.Font.Name := 'Consolas';
  RouterSpecsLabel.Font.Size := 9;
  RouterSpecsLabel.Font.Color := $00442200;

  GetRouterBrands(RouterBrandCombo.Items);
  if RouterBrandCombo.Items.Count > 0 then
  begin
    RouterBrandCombo.ItemIndex := 0;
    GetRouterModels(RouterBrandCombo.Text, RouterModelCombo.Items);
    if RouterModelCombo.Items.Count > 0 then
      RouterModelCombo.ItemIndex := 0;
  end;

  { 3D Printer Profile & Specifications Group }
  GbPrinterProfile := TGroupBox.Create(Self);
  GbPrinterProfile.Parent := ConfigScrollBox;
  GbPrinterProfile.Caption := '3D Printer Brand && Model Profile';
  GbPrinterProfile.SetBounds(15, 120, 715, 230);
  GbPrinterProfile.Visible := False;

  LabelAt(GbPrinterProfile, 'Brand:', 15, 8);
  PrinterBrandCombo := TComboBox.Create(Self);
  PrinterBrandCombo.Name := 'PrinterBrand';
  PrinterBrandCombo.Parent := GbPrinterProfile;
  PrinterBrandCombo.SetBounds(15, 30, 220, 30);
  PrinterBrandCombo.Style := csDropDownList;
  PrinterBrandCombo.OnChange := @PrinterBrandChanged;

  LabelAt(GbPrinterProfile, 'Model:', 250, 8);
  PrinterModelCombo := TComboBox.Create(Self);
  PrinterModelCombo.Name := 'PrinterModel';
  PrinterModelCombo.Parent := GbPrinterProfile;
  PrinterModelCombo.SetBounds(250, 30, 260, 30);
  PrinterModelCombo.Style := csDropDownList;
  PrinterModelCombo.OnChange := @PrinterModelChanged;

  LabelAt(GbPrinterProfile, 'Standard Factory Specifications:', 15, 68);
  PrinterSpecsLabel := TLabel.Create(Self);
  PrinterSpecsLabel.Parent := GbPrinterProfile;
  PrinterSpecsLabel.SetBounds(15, 92, 680, 125);
  PrinterSpecsLabel.AutoSize := False;
  PrinterSpecsLabel.ShowAccelChar := False;
  PrinterSpecsLabel.WordWrap := True;
  PrinterSpecsLabel.Font.Name := 'Consolas';
  PrinterSpecsLabel.Font.Size := 9;
  PrinterSpecsLabel.Font.Color := $00442200;

  { 3D Printer Temperature Configuration Group in Config Tab }
  GbPrinterTemps := TGroupBox.Create(Self);
  GbPrinterTemps.Parent := ConfigScrollBox;
  GbPrinterTemps.Caption := '3D Printer Temperature Configuration && Targets';
  GbPrinterTemps.SetBounds(15, 360, 715, 135);
  GbPrinterTemps.Visible := False;

  LabelAt(GbPrinterTemps, 'Nozzle Target (C):', 15, 6);
  SpConfigHotendTemp := TSpinEdit.Create(Self);
  SpConfigHotendTemp.Parent := GbPrinterTemps;
  SpConfigHotendTemp.SetBounds(15, 28, 120, 28);
  SpConfigHotendTemp.MinValue := 0;
  SpConfigHotendTemp.MaxValue := 300;
  SpConfigHotendTemp.Value := 200;
  SpConfigHotendTemp.Increment := 5;
  SpConfigHotendTemp.OnChange := @TempConfigChanged;

  LabelAt(GbPrinterTemps, 'Bed Target (C):', 155, 6);
  SpConfigBedTemp := TSpinEdit.Create(Self);
  SpConfigBedTemp.Parent := GbPrinterTemps;
  SpConfigBedTemp.SetBounds(155, 28, 120, 28);
  SpConfigBedTemp.MinValue := 0;
  SpConfigBedTemp.MaxValue := 130;
  SpConfigBedTemp.Value := 60;
  SpConfigBedTemp.Increment := 5;
  SpConfigBedTemp.OnChange := @TempConfigChanged;

  BtnApplyTemps := ButtonAt(GbPrinterTemps, 'Set Targets (M104/M140)', 295, 25, 220, @ApplyTempsClick);
  BtnApplyTemps.SetLook(sbsSolid, clSuiteWarning, sikFlame);
  BtnApplyTemps.Hint := 'Send target temperature commands to the 3D printer controller.';
  BtnApplyTemps.ShowHint := True;

  BtnCooldownTemps := ButtonAt(GbPrinterTemps, 'Cooldown Heaters', 525, 25, 175, @CooldownTempsClick);
  BtnCooldownTemps.SetLook(sbsSoft, clSuiteInfo, sikSnow);
  BtnCooldownTemps.Hint := 'Turn off nozzle and bed heaters (set targets to 0 C).';
  BtnCooldownTemps.ShowHint := True;

  LblConfigRealTemps := LabelAt(GbPrinterTemps, 'Live Equipment Readings: Nozzle: - C | Bed: - C', 15, 75);
  LblConfigRealTemps.SetBounds(15, 75, 680, 45);
  LblConfigRealTemps.AutoSize := False;
  LblConfigRealTemps.WordWrap := True;
  LblConfigRealTemps.Font.Name := 'Consolas';
  LblConfigRealTemps.Font.Size := 9;
  LblConfigRealTemps.Font.Color := $00442200;
  LblConfigRealTemps.Font.Style := [fsBold];

  { Initialize brands and models }
  GetPrinterBrands(PrinterBrandCombo.Items);
  if PrinterBrandCombo.Items.Count > 0 then
  begin
    PrinterBrandCombo.ItemIndex := 0;
    GetPrinterModels(PrinterBrandCombo.Text, PrinterModelCombo.Items);
    if PrinterModelCombo.Items.Count > 0 then
      PrinterModelCombo.ItemIndex := 0;
  end;

  { Resin (MSLA) printer profile: no serial link, the job goes on a USB drive }
  GbResinProfile := TGroupBox.Create(Self);
  GbResinProfile.Parent := ConfigScrollBox;
  GbResinProfile.Caption := 'Resin 3D Printer (MSLA) Brand && Model Profile';
  GbResinProfile.SetBounds(15, 120, 715, 500);
  GbResinProfile.Visible := False;
  LabelAt(GbResinProfile, 'Brand:', 15, 8);
  ResinBrandCombo := TComboBox.Create(Self);
  ResinBrandCombo.Name := 'ResinBrand';
  ResinBrandCombo.Parent := GbResinProfile;
  ResinBrandCombo.SetBounds(15, 30, 220, 30);
  ResinBrandCombo.Style := csDropDownList;
  ResinBrandCombo.OnChange := @ResinBrandChanged;
  LabelAt(GbResinProfile, 'Model:', 250, 8);
  ResinModelCombo := TComboBox.Create(Self);
  ResinModelCombo.Name := 'ResinModel';
  ResinModelCombo.Parent := GbResinProfile;
  ResinModelCombo.SetBounds(250, 30, 260, 30);
  ResinModelCombo.Style := csDropDownList;
  ResinModelCombo.OnChange := @ResinModelChanged;
  ResinSpecsLabel := TLabel.Create(Self);
  ResinSpecsLabel.Parent := GbResinProfile;
  ResinSpecsLabel.SetBounds(15, 70, 680, 110);
  ResinSpecsLabel.AutoSize := False;
  ResinSpecsLabel.ShowAccelChar := False;
  ResinSpecsLabel.WordWrap := True;
  ResinSpecsLabel.Font.Name := 'Consolas';
  ResinSpecsLabel.Font.Size := 9;
  ResinSpecsLabel.Font.Color := $00442200;
  with ButtonAt(GbResinProfile, 'Open resin job (.zip)...', 15, 186, 220, @ResinOpenClick) do
    SetLook(sbsSoft, clSuitePrimary, sikFolder);
  with ButtonAt(GbResinProfile, 'Copy to USB drive...', 245, 186, 200, @ResinCopyClick) do
    SetLook(sbsSolid, clSuitePrimary, sikExport);
  with ButtonAt(GbResinProfile, 'Export printer file...', 455, 186, 220, @ResinExportClick) do
    SetLook(sbsSoft, clSuitePrimary, sikSave);
  ResinJobLabel := TLabel.Create(Self);
  ResinJobLabel.Parent := GbResinProfile;
  ResinJobLabel.SetBounds(15, 228, 680, 84);
  ResinJobLabel.AutoSize := False;
  ResinJobLabel.ShowAccelChar := False;
  ResinJobLabel.WordWrap := True;
  ResinJobLabel.Caption := 'No resin job loaded. Slice in MultiSlicer (step 8, Resina) and open the .zip here.';
  { Envio pela rede: muitas impressoras de resina so tem Wi-Fi (sem USB para o PC) }
  LabelAt(GbResinProfile, 'Connection:', 15, 320);
  ResinLinkCombo := TComboBox.Create(Self);
  ResinLinkCombo.Name := 'ResinLink';
  ResinLinkCombo.Parent := GbResinProfile;
  ResinLinkCombo.SetBounds(15, 342, 300, 30);
  ResinLinkCombo.Style := csDropDownList;
  ResinLinkCombo.Items.Add('Automatic (from the catalog)');
  for RL := Low(TResinLink) to High(TResinLink) do ResinLinkCombo.Items.Add(RESIN_LINK_NAMES[RL]);
  ResinLinkCombo.ItemIndex := 0;
  ResinLinkCombo.OnChange := @ResinLinkChanged;
  LabelAt(GbResinProfile, 'Printer IP:', 330, 320);
  ResinHostEdit := TEdit.Create(Self);
  ResinHostEdit.Name := 'ResinHost';
  ResinHostEdit.Parent := GbResinProfile;
  ResinHostEdit.SetBounds(330, 342, 170, 30);
  ResinHostEdit.Text := '';
  ResinHostEdit.TextHint := '192.168.0.50';
  ResinPasswordLabel := LabelAt(GbResinProfile, 'Network password:', 515, 320);
  ResinPasswordEdit := TEdit.Create(Self);
  ResinPasswordEdit.Name := 'ResinPassword';
  ResinPasswordEdit.Parent := GbResinProfile;
  ResinPasswordEdit.SetBounds(515, 342, 180, 30);
  ResinPasswordEdit.PasswordChar := '*';
  ResinPasswordEdit.Text := '';
  ResinUserLabel := LabelAt(GbResinProfile, 'User (Digest, optional):', 15, 380);
  ResinUserEdit := TEdit.Create(Self);
  ResinUserEdit.Name := 'ResinUser';
  ResinUserEdit.Parent := GbResinProfile;
  ResinUserEdit.SetBounds(15, 402, 160, 30);
  ResinUserEdit.Text := '';
  ResinStartCheck := TCheckBox.Create(Self);
  ResinStartCheck.Parent := GbResinProfile;
  ResinStartCheck.SetBounds(200, 406, 300, 24);
  ResinStartCheck.Caption := 'Start printing after sending';
  ResinNetButtons[0] := ButtonAt(GbResinProfile, 'Test connection', 15, 442, 160, @ResinTestClick);
  ResinNetButtons[0].SetLook(sbsSoft, clSuitePrimary, sikPlug);
  ResinNetButtons[1] := ButtonAt(GbResinProfile, 'Search network', 185, 442, 160, @ResinSearchClick);
  ResinNetButtons[1].SetLook(sbsSoft, clSuitePrimary, sikSearch);
  ResinNetButtons[2] := ButtonAt(GbResinProfile, 'Send over Wi-Fi...', 355, 442, 200, @ResinSendClick);
  ResinNetButtons[2].SetLook(sbsSolid, clSuitePrimary, sikSend);
  ResinNetLabel := TLabel.Create(Self);
  ResinNetLabel.Parent := GbResinProfile;
  ResinNetLabel.SetBounds(565, 440, 140, 40);
  ResinNetLabel.AutoSize := False;
  ResinNetLabel.WordWrap := True;
  ResinNetLabel.ShowAccelChar := False;
  ResinNetLabel.Caption := '';
  GetResinBrands(ResinBrandCombo.Items);
  ResinBrandCombo.ItemIndex := ResinBrandCombo.Items.IndexOf('Creality');
  if ResinBrandCombo.ItemIndex < 0 then ResinBrandCombo.ItemIndex := 0;
  GetResinModels(ResinBrandCombo.Text, ResinModelCombo.Items);
  ResinModelCombo.ItemIndex := ResinModelCombo.Items.IndexOf('HALOT-R6');
  if ResinModelCombo.ItemIndex < 0 then ResinModelCombo.ItemIndex := 0;

  { Laser Brand & Model Profile, matching router/printer layout. }
  GbLaserProfile := TGroupBox.Create(Self);
  GbLaserProfile.Parent := ConfigScrollBox;
  GbLaserProfile.Caption := 'Laser Brand && Model Profile';
  GbLaserProfile.SetBounds(15, 120, 715, 365);
  GbLaserProfile.Visible := False;
  LabelAt(GbLaserProfile, 'Brand:', 15, 8);
  LaserBrandCombo := TComboBox.Create(Self);
  LaserBrandCombo.Name := 'LaserBrand';
  LaserBrandCombo.Parent := GbLaserProfile;
  LaserBrandCombo.SetBounds(15, 30, 220, 30);
  LaserBrandCombo.Style := csDropDownList;
  LaserBrandCombo.OnChange := @LaserBrandChanged;
  LabelAt(GbLaserProfile, 'Model:', 250, 8);
  LaserModelCombo := TComboBox.Create(Self);
  LaserModelCombo.Name := 'LaserModel';
  LaserModelCombo.Parent := GbLaserProfile;
  LaserModelCombo.SetBounds(250, 30, 440, 30);
  LaserModelCombo.Style := csDropDownList;
  LaserModelCombo.OnChange := @LaserModelChanged;
  LabelAt(GbLaserProfile, 'Work area X / Y (mm) - adjust to your machine; Z focus is manual:', 15, 68);
  SpLaserX := NewTravelSpin(GbLaserProfile, 0, 'X travel (mm)');
  SpLaserX.Name := 'LaserWorkX'; SpLaserX.OnChange := @LaserTravelChanged;
  SpLaserY := NewTravelSpin(GbLaserProfile, 1, 'Y travel (mm)');
  SpLaserY.Name := 'LaserWorkY'; SpLaserY.OnChange := @LaserTravelChanged;
  LaserSpecsLabel := TLabel.Create(Self);
  LaserSpecsLabel.Name := 'LaserSpecs';
  LaserSpecsLabel.Parent := GbLaserProfile;
  LaserSpecsLabel.AutoSize := False;
  LaserSpecsLabel.WordWrap := True;
  LaserSpecsLabel.ShowAccelChar := False;
  LaserSpecsLabel.SetBounds(15, 130, 680, 210);
  LaserSpecsLabel.Font.Size := 9;
  LaserCustomPanel := TPanel.Create(Self);
  LaserCustomPanel.Parent := GbLaserProfile;
  LaserCustomPanel.SetBounds(10, 125, 690, 120);
  LaserCustomPanel.BevelOuter := bvNone;
  LaserCustomPanel.Visible := False;
  LabelAt(LaserCustomPanel, 'Manufacturer (optional):', 5, 0);
  LaserCustomManufacturer := TEdit.Create(Self);
  LaserCustomManufacturer.Name := 'LaserCustomManufacturer';
  LaserCustomManufacturer.Parent := LaserCustomPanel;
  LaserCustomManufacturer.SetBounds(5, 22, 300, 26);
  LaserCustomManufacturer.Text := '';
  LaserCustomManufacturer.MaxLength := 120;
  LaserCustomManufacturer.OnChange := @CustomLaserChanged;
  LabelAt(LaserCustomPanel, 'Model (optional):', 335, 0);
  LaserCustomModel := TEdit.Create(Self);
  LaserCustomModel.Name := 'LaserCustomModel';
  LaserCustomModel.Parent := LaserCustomPanel;
  LaserCustomModel.SetBounds(335, 22, 335, 26);
  LaserCustomModel.Text := '';
  LaserCustomModel.MaxLength := 120;
  LaserCustomModel.OnChange := @CustomLaserChanged;
  LabelAt(LaserCustomPanel, 'Optical power (W):', 5, 55);
  LaserOpticalPower := TFloatSpinEdit.Create(Self);
  LaserOpticalPower.Name := 'LaserOpticalPowerW';
  LaserOpticalPower.Parent := LaserCustomPanel;
  LaserOpticalPower.SetBounds(5, 77, 150, 28);
  LaserOpticalPower.DecimalPlaces := 2;
  LaserOpticalPower.MinValue := 0; LaserOpticalPower.MaxValue := 1000;
  LaserOpticalPower.Increment := 0.5;
  LaserOpticalPower.OnChange := @CustomLaserChanged;
  LabelAt(LaserCustomPanel, 'Wavelength (nm; 0 = unknown):', 180, 55);
  LaserWavelength := TSpinEdit.Create(Self);
  LaserWavelength.Name := 'LaserWavelengthNM';
  LaserWavelength.Parent := LaserCustomPanel;
  LaserWavelength.SetBounds(180, 77, 150, 28);
  LaserWavelength.MinValue := 0; LaserWavelength.MaxValue := 20000;
  LaserWavelength.OnChange := @CustomLaserChanged;
  LaserHasHoming := TCheckBox.Create(Self);
  LaserHasHoming.Name := 'LaserHasHoming';
  LaserHasHoming.Parent := LaserCustomPanel;
  LaserHasHoming.SetBounds(360, 77, 310, 28);
  LaserHasHoming.Caption := 'Physical homing switches installed';
  LaserHasHoming.OnChange := @CustomLaserChanged;
  GetLaserBrands(LaserBrandCombo.Items);
  LaserBrandCombo.ItemIndex := 0;
  GetLaserModels(LaserBrandCombo.Text, LaserModelCombo.Items);
  LaserModelCombo.ItemIndex := 0;

  { Laser Container inside Config }
  LaserContainer := TPanel.Create(Self);
  LaserContainer.Parent := ConfigScrollBox;
  LaserContainer.SetBounds(0, 495, 740, 750);
  LaserContainer.BevelOuter := bvNone;
  LaserContainer.Visible := False;

  { Laser Group 1: Work Mode }
  GbWork := TGroupBox.Create(Self);
  GbWork.Parent := LaserContainer;
  GbWork.Caption := 'Work Mode';
  GbWork.SetBounds(15, 5, 320, 125);
  RbModeCut := TRadioButton.Create(Self);
  RbModeCut.Parent := GbWork;
  RbModeCut.Caption := 'Cutting';
  RbModeCut.SetBounds(15, 10, 120, 24);
  RbModeCut.Checked := True;
  RbModeCut.OnClick := @LaserParamChanged;
  RbModeEngrave := TRadioButton.Create(Self);
  RbModeEngrave.Parent := GbWork;
  RbModeEngrave.Caption := 'Engraving';
  RbModeEngrave.SetBounds(15, 40, 120, 24);
  RbModeEngrave.OnClick := @LaserParamChanged;
  RbModePerforate := TRadioButton.Create(Self);
  RbModePerforate.Parent := GbWork;
  RbModePerforate.Caption := 'Perforation / Dot';
  RbModePerforate.SetBounds(15, 70, 160, 24);
  RbModePerforate.OnClick := @LaserParamChanged;

  { Laser Group 2: Power }
  GbPower := TGroupBox.Create(Self);
  GbPower.Parent := LaserContainer;
  GbPower.Caption := 'Laser Power';
  GbPower.SetBounds(350, 5, 340, 185);
  LabelAt(GbPower, 'Laser power (%):', 15, 10);
  SpLaserPower := TSpinEdit.Create(Self);
  SpLaserPower.Name := 'LaserPowerPercent';
  SpLaserPower.Parent := GbPower;
  SpLaserPower.SetBounds(210, 6, 110, 26);
  SpLaserPower.MinValue := 0; SpLaserPower.MaxValue := 100; SpLaserPower.Value := 70;
  SpLaserPower.OnChange := @LaserParamChanged;

  LabelAt(GbPower, 'Minimum power (%):', 15, 45);
  SpLaserMinPower := TSpinEdit.Create(Self);
  SpLaserMinPower.Parent := GbPower;
  SpLaserMinPower.SetBounds(210, 41, 110, 26);
  SpLaserMinPower.MinValue := 0; SpLaserMinPower.MaxValue := 100; SpLaserMinPower.Value := 0;
  SpLaserMinPower.OnChange := @LaserParamChanged;

  LabelAt(GbPower, 'Maximum power (%):', 15, 80);
  SpLaserMaxPower := TSpinEdit.Create(Self);
  SpLaserMaxPower.Parent := GbPower;
  SpLaserMaxPower.SetBounds(210, 76, 110, 26);
  SpLaserMaxPower.MinValue := 0; SpLaserMaxPower.MaxValue := 100; SpLaserMaxPower.Value := 100;
  SpLaserMaxPower.OnChange := @LaserParamChanged;

  LabelAt(GbPower, 'Max S value ($30):', 15, 115);
  SpLaserMaxS := TSpinEdit.Create(Self);
  SpLaserMaxS.Parent := GbPower;
  SpLaserMaxS.SetBounds(210, 111, 110, 26);
  SpLaserMaxS.MinValue := 1; SpLaserMaxS.MaxValue := 65535; SpLaserMaxS.Value := 1000;
  SpLaserMaxS.OnChange := @LaserParamChanged;

  { Laser Group 3: Speed }
  GbSpeed := TGroupBox.Create(Self);
  GbSpeed.Parent := LaserContainer;
  GbSpeed.Caption := 'Feed Rates (mm/min)';
  GbSpeed.SetBounds(15, 140, 320, 185);
  LabelAt(GbSpeed, 'Engraving:', 15, 10);
  SpSpeedEngrave := TSpinEdit.Create(Self);
  SpSpeedEngrave.Name := 'LaserEngraveFeed';
  SpSpeedEngrave.Parent := GbSpeed;
  SpSpeedEngrave.SetBounds(190, 6, 115, 26);
  SpSpeedEngrave.MinValue := 1; SpSpeedEngrave.MaxValue := 50000; SpSpeedEngrave.Value := 3000;
  SpSpeedEngrave.OnChange := @LaserParamChanged;

  LabelAt(GbSpeed, 'Cutting:', 15, 45);
  SpSpeedCut := TSpinEdit.Create(Self);
  SpSpeedCut.Parent := GbSpeed;
  SpSpeedCut.SetBounds(190, 41, 115, 26);
  SpSpeedCut.MinValue := 1; SpSpeedCut.MaxValue := 20000; SpSpeedCut.Value := 800;
  SpSpeedCut.OnChange := @LaserParamChanged;

  LabelAt(GbSpeed, 'Rapid travel (G0):', 15, 80);
  SpSpeedTravel := TSpinEdit.Create(Self);
  SpSpeedTravel.Parent := GbSpeed;
  SpSpeedTravel.SetBounds(190, 76, 115, 26);
  SpSpeedTravel.MinValue := 1; SpSpeedTravel.MaxValue := 50000; SpSpeedTravel.Value := 5000;
  SpSpeedTravel.OnChange := @LaserParamChanged;

  ChkOverrideSpeed := TCheckBox.Create(Self);
  ChkOverrideSpeed.Parent := GbSpeed;
  ChkOverrideSpeed.Caption := 'Override file feed rates';
  ChkOverrideSpeed.SetBounds(15, 118, 280, 24);
  ChkOverrideSpeed.OnClick := @LaserParamChanged;

  { Laser Group 4: Cutting Passes }
  GbCut := TGroupBox.Create(Self);
  GbCut.Parent := LaserContainer;
  GbCut.Caption := 'Cutting Multi-Pass';
  GbCut.SetBounds(350, 200, 340, 215);
  LabelAt(GbCut, 'Pass count:', 15, 10);
  SpCutPasses := TSpinEdit.Create(Self);
  SpCutPasses.Parent := GbCut;
  SpCutPasses.SetBounds(210, 6, 110, 26);
  SpCutPasses.MinValue := 1; SpCutPasses.MaxValue := 100; SpCutPasses.Value := 1;
  SpCutPasses.OnChange := @LaserParamChanged;

  LabelAt(GbCut, 'Power per pass (%):', 15, 45);
  SpCutPassPower := TSpinEdit.Create(Self);
  SpCutPassPower.Parent := GbCut;
  SpCutPassPower.SetBounds(210, 41, 110, 26);
  SpCutPassPower.MinValue := 0; SpCutPassPower.MaxValue := 100; SpCutPassPower.Value := 100;
  SpCutPassPower.OnChange := @LaserParamChanged;

  LabelAt(GbCut, 'Feed rate per pass:', 15, 80);
  SpCutPassFeed := TSpinEdit.Create(Self);
  SpCutPassFeed.Parent := GbCut;
  SpCutPassFeed.SetBounds(210, 76, 110, 26);
  SpCutPassFeed.MinValue := 1; SpCutPassFeed.MaxValue := 20000; SpCutPassFeed.Value := 800;
  SpCutPassFeed.OnChange := @LaserParamChanged;

  LabelAt(GbCut, 'Pause per pass (ms):', 15, 115);
  SpCutPassDelay := TSpinEdit.Create(Self);
  SpCutPassDelay.Parent := GbCut;
  SpCutPassDelay.SetBounds(210, 111, 110, 26);
  SpCutPassDelay.MinValue := 0; SpCutPassDelay.MaxValue := 60000; SpCutPassDelay.Value := 0;
  SpCutPassDelay.OnChange := @LaserParamChanged;

  LabelAt(GbCut, 'Z step per pass (mm):', 15, 150);
  SpCutPassZStep := TFloatSpinEdit.Create(Self);
  SpCutPassZStep.Parent := GbCut;
  SpCutPassZStep.SetBounds(210, 146, 110, 26);
  SpCutPassZStep.MinValue := 0.0; SpCutPassZStep.MaxValue := 50.0; SpCutPassZStep.Value := 0.0;
  SpCutPassZStep.DecimalPlaces := 3; SpCutPassZStep.Increment := 0.1;
  SpCutPassZStep.OnChange := @LaserParamChanged;

  { Laser Group 5: Perforation / Dot }
  GbDot := TGroupBox.Create(Self);
  GbDot.Parent := LaserContainer;
  GbDot.Caption := 'Perforation / Dot Mode';
  GbDot.SetBounds(15, 335, 320, 185);
  LabelAt(GbDot, 'Length on (mm):', 15, 10);
  SpDotLengthOn := TFloatSpinEdit.Create(Self);
  SpDotLengthOn.Parent := GbDot;
  SpDotLengthOn.SetBounds(190, 6, 115, 26);
  SpDotLengthOn.MinValue := 0.1; SpDotLengthOn.MaxValue := 1000; SpDotLengthOn.Value := 5.0;
  SpDotLengthOn.DecimalPlaces := 1; SpDotLengthOn.Increment := 0.5;
  SpDotLengthOn.OnChange := @LaserParamChanged;

  LabelAt(GbDot, 'Length off (mm):', 15, 45);
  SpDotLengthOff := TFloatSpinEdit.Create(Self);
  SpDotLengthOff.Parent := GbDot;
  SpDotLengthOff.SetBounds(190, 41, 115, 26);
  SpDotLengthOff.MinValue := 0.1; SpDotLengthOff.MaxValue := 1000; SpDotLengthOff.Value := 2.0;
  SpDotLengthOff.DecimalPlaces := 1; SpDotLengthOff.Increment := 0.5;
  SpDotLengthOff.OnChange := @LaserParamChanged;

  LabelAt(GbDot, 'Power (%):', 15, 80);
  SpDotPower := TSpinEdit.Create(Self);
  SpDotPower.Parent := GbDot;
  SpDotPower.SetBounds(190, 76, 115, 26);
  SpDotPower.MinValue := 0; SpDotPower.MaxValue := 100; SpDotPower.Value := 70;
  SpDotPower.OnChange := @LaserParamChanged;

  LabelAt(GbDot, 'Feed rate (mm/min):', 15, 115);
  SpDotFeed := TSpinEdit.Create(Self);
  SpDotFeed.Parent := GbDot;
  SpDotFeed.SetBounds(190, 111, 115, 26);
  SpDotFeed.MinValue := 1; SpDotFeed.MaxValue := 20000; SpDotFeed.Value := 1000;
  SpDotFeed.OnChange := @LaserParamChanged;

  { Laser Group 6: Air Assist }
  GbAir := TGroupBox.Create(Self);
  GbAir.Parent := LaserContainer;
  GbAir.Caption := 'Air Assist';
  GbAir.SetBounds(350, 425, 340, 140);
  ChkAirAssist := TCheckBox.Create(Self);
  ChkAirAssist.Parent := GbAir;
  ChkAirAssist.Caption := 'Air assist enabled';
  ChkAirAssist.SetBounds(15, 10, 280, 24);
  ChkAirAssist.Checked := True;
  ChkAirAssist.OnClick := @LaserParamChanged;

  LabelAt(GbAir, 'Turn on command:', 15, 45);
  EditAirAssistOn := TEdit.Create(Self);
  EditAirAssistOn.Parent := GbAir;
  EditAirAssistOn.SetBounds(210, 41, 110, 26);
  EditAirAssistOn.Text := 'M8';
  EditAirAssistOn.OnChange := @LaserParamChanged;

  LabelAt(GbAir, 'Turn off command:', 15, 80);
  EditAirAssistOff := TEdit.Create(Self);
  EditAirAssistOff.Parent := GbAir;
  EditAirAssistOff.SetBounds(210, 76, 110, 26);
  EditAirAssistOff.Text := 'M9';
  EditAirAssistOff.OnChange := @LaserParamChanged;

  { Laser Group 7: Control & Framing }
  GbControl := TGroupBox.Create(Self);
  GbControl.Parent := LaserContainer;
  GbControl.Caption := 'Laser Control && Framing';
  GbControl.SetBounds(15, 530, 675, 205);

  RbLaserM4 := TRadioButton.Create(Self);
  RbLaserM4.Parent := GbControl;
  RbLaserM4.Caption := 'M4 - Dynamic power (Recommended GRBL)';
  RbLaserM4.SetBounds(15, 8, 300, 24);
  RbLaserM4.Checked := True;
  RbLaserM4.OnClick := @LaserParamChanged;

  RbLaserM3 := TRadioButton.Create(Self);
  RbLaserM3.Parent := GbControl;
  RbLaserM3.Caption := 'M3 - Constant power';
  RbLaserM3.SetBounds(340, 8, 280, 24);
  RbLaserM3.OnClick := @LaserParamChanged;

  ChkFramingLaser := TCheckBox.Create(Self);
  ChkFramingLaser.Parent := GbControl;
  ChkFramingLaser.Caption := 'Use framing laser (DISABLED by default)';
  ChkFramingLaser.SetBounds(15, 40, 400, 24);
  ChkFramingLaser.Checked := False;
  ChkFramingLaser.OnClick := @LaserParamChanged;

  LabelAt(GbControl, 'Framing power (%):', 15, 75);
  SpFramingPower := TSpinEdit.Create(Self);
  SpFramingPower.Parent := GbControl;
  SpFramingPower.SetBounds(210, 71, 90, 26);
  SpFramingPower.MinValue := 0; SpFramingPower.MaxValue := 10; SpFramingPower.Value := 1;
  SpFramingPower.OnChange := @LaserParamChanged;

  LabelAt(GbControl, 'Framing feed (mm/min):', 340, 75);
  SpFramingFeed := TSpinEdit.Create(Self);
  SpFramingFeed.Parent := GbControl;
  SpFramingFeed.SetBounds(550, 71, 100, 26);
  SpFramingFeed.MinValue := 1; SpFramingFeed.MaxValue := 20000; SpFramingFeed.Value := 3000;
  SpFramingFeed.OnChange := @LaserParamChanged;

  LabelAt(GbControl, 'Kerf / cut width (mm):', 15, 110);
  SpKerf := TFloatSpinEdit.Create(Self);
  SpKerf.Parent := GbControl;
  SpKerf.SetBounds(210, 106, 90, 26);
  SpKerf.MinValue := 0.0; SpKerf.MaxValue := 10.0; SpKerf.Value := 0.10;
  SpKerf.DecimalPlaces := 2; SpKerf.Increment := 0.05;
  SpKerf.OnChange := @LaserParamChanged;

  LabelAt(GbControl, 'Pre-fire delay (ms):', 340, 110);
  SpPreFireDelay := TSpinEdit.Create(Self);
  SpPreFireDelay.Parent := GbControl;
  SpPreFireDelay.SetBounds(440, 106, 70, 26);
  SpPreFireDelay.MinValue := 0; SpPreFireDelay.MaxValue := 5000; SpPreFireDelay.Value := 0;
  SpPreFireDelay.OnChange := @LaserParamChanged;

  LabelAt(GbControl, 'Post-fire delay (ms):', 525, 110);
  SpPostFireDelay := TSpinEdit.Create(Self);
  SpPostFireDelay.Parent := GbControl;
  SpPostFireDelay.SetBounds(620, 106, 70, 26);
  SpPostFireDelay.MinValue := 0; SpPostFireDelay.MaxValue := 5000; SpPostFireDelay.Value := 0;
  SpPostFireDelay.OnChange := @LaserParamChanged;

  ChkFrameBeforeStart := TCheckBox.Create(Self);
  ChkFrameBeforeStart.Parent := GbControl;
  ChkFrameBeforeStart.Caption := 'Execute framing before job start (prompts for confirmation)';
  ChkFrameBeforeStart.SetBounds(15, 145, 550, 24);
  ChkFrameBeforeStart.Checked := False;
  ChkFrameBeforeStart.OnClick := @LaserParamChanged;

  { Tab 3: Console }
  ConsoleTab := TTabSheet.Create(Self);
  ConsoleTab.PageControl := Pages;
  ConsoleTab.Caption := 'Console';
  ConsoleTab.ImageIndex := 2;
  LogBar := Panel(ConsoleTab, alTop, 50);
  LogBar.Color := clSuiteCard;
  ButtonAt(LogBar, 'Save Log...', 10, 8, 150, @SaveLogClick).SetLook(sbsOutline, clSuitePrimary, sikSave);
  B := ButtonAt(LogBar, 'Clear Console', 172, 8, 150, @ClearLogClick);
  B.Name := 'ClearConsole';
  B.Caption := 'Clear Console';
  B.SetLook(sbsOutline, clSuiteDanger, sikTrash);
  ConsoleBar := Panel(ConsoleTab, alBottom, 50);
  ConsoleBar.Color := clSuiteCard;
  BtnSend := ButtonAt(ConsoleBar, 'Send', 0, 8, 110, @CommandClick);
  BtnSend.SetLook(sbsSolid, clSuitePrimary, sikSend);
  BtnSend.Align := alRight;
  BtnSend.BorderSpacing.Around := 8;
  EditCommand := TEdit.Create(Self);
  EditCommand.Parent := ConsoleBar;
  EditCommand.Align := alClient;
  EditCommand.BorderSpacing.Left := 8;
  EditCommand.BorderSpacing.Top := 11;
  EditCommand.BorderSpacing.Bottom := 11;
  EditCommand.TextHint := 'Manual G-code command';
  MemoLog := TMemo.Create(Self);
  MemoLog.Name := 'ConsoleLog';
  MemoLog.Parent := ConsoleTab;
  MemoLog.Align := alClient;
  MemoLog.ReadOnly := True;
  MemoLog.ScrollBars := ssAutoBoth;
  MemoLog.WordWrap := False;
  MemoLog.Font.Name := 'Consolas';

  Pages.ActivePage := ProgramTab;
  PreviewTab := TTabSheet.Create(Self); PreviewTab.PageControl := Pages; PreviewTab.Caption := 'Trajetoria e analise';
  PlaneChoice := TComboBox.Create(Self); PlaneChoice.Parent := PreviewTab; PlaneChoice.Align := alTop; PlaneChoice.Style := csDropDownList;
  PlaneChoice.Items.Add('XY'); PlaneChoice.Items.Add('XZ'); PlaneChoice.Items.Add('YZ'); PlaneChoice.ItemIndex := 0; PlaneChoice.OnChange := @PlaneChanged;
  BtnEnvelope := ButtonAt(PreviewTab, 'Limites de analise...', 0,0,220,@AnalysisSettingsClick); BtnEnvelope.Align := alTop;
  BtnReport := ButtonAt(PreviewTab, 'Exportar relatorio...', 0,0,220,@ExportAnalysisClick); BtnReport.Align := alTop;
  AnalysisLabel := TLabel.Create(Self); AnalysisLabel.Parent := PreviewTab; AnalysisLabel.Align := alTop; AnalysisLabel.AutoSize := False; AnalysisLabel.Height := 120;
  AnalysisWarnings := TMemo.Create(Self); AnalysisWarnings.Parent := PreviewTab; AnalysisWarnings.Align := alBottom; AnalysisWarnings.Height := 110; AnalysisWarnings.ReadOnly := True;
  Preview := TGCodePreview.Create(Self); Preview.Name := 'TrajectoryPreview'; Preview.Parent := PreviewTab; Preview.Align := alClient; Preview.SetProgram(Trace, Envelope);
  AccessoriesTab:=TTabSheet.Create(Self); AccessoriesTab.Name:='AccessoriesTab';
  AccessoriesTab.PageControl:=Pages; AccessoriesTab.Caption:='Acessórios';
  Accessories:=TAccessoriesFrame.CreateForSession(Self,Session,
    IncludeTrailingPathDelimiter(GetAppConfigDir(False))+'joystick.ini');
  Accessories.Name:='Accessories'; Accessories.Parent:=AccessoriesTab; Accessories.Align:=alClient;
  CreateCalibrationTab;
  Timer := TTimer.Create(Self);
  Timer.Enabled := False;
  Timer.Interval := 100;
  Timer.OnTimer := @Tick;

  { Identifica o binario em execucao: ajuda a confirmar qual build o log mostra. }
  Log(Format('MultiCNC build %s %s (%s-%s, FPC %s). Serial: 8N1, Windows DTR/RTS, COM10+ supported.',
    [{$I %DATE%}, {$I %TIME%}, {$I %FPCTARGETCPU%}, {$I %FPCTARGETOS%}, {$I %FPCVERSION%}]));

  SyncLaserSettingsToUI;
  SelectionChanged(MachineType);
  UpdateMachineTypeLayout;
  UpdateControls;
  HeaderResize(nil);
  CreateEquipmentControls;
  UpdateControls;
end;

destructor TMainForm.Destroy;
begin
  { um envio pela rede em andamento chama a tela no fim: espera terminar }
  while FResinNetBusy do
  begin
    CheckSynchronize(50);
    Sleep(10);
  end;
  if Assigned(Timer) then Timer.Enabled := False;
  FreeAndNil(Accessories);
  { a janela guarda a sessao e tem temporizador: sai antes dela }
  FreeAndNil(ZeroAssist);
  EquipmentStore.Free;
  Calibration.Free;
  Session.Free;
  Trace.Free;
  SerialDeviceList.Free;
  inherited Destroy;
end;

procedure TMainForm.CreateEquipmentControls;
var I: Integer;
begin
  EquipmentStore := TEquipmentStore.Create(FEquipmentFile);
  for I := 0 to ConfigScrollBox.ControlCount - 1 do
    ConfigScrollBox.Controls[I].Top := ConfigScrollBox.Controls[I].Top + 150;
  EquipmentGroup := TGroupBox.Create(Self);
  EquipmentGroup.Parent := ConfigScrollBox;
  EquipmentGroup.Caption := 'Equipamentos salvos';
  EquipmentGroup.SetBounds(15, 10, 715, 140);
  EquipmentGroup.Hint := 'Arquivo do cadastro: ' + EquipmentStore.FileName;
  EquipmentGroup.ShowHint := True;
  LabelAt(EquipmentGroup, 'Dê um nome à configuração atual', 15, 5);
  EquipmentCombo := TComboBox.Create(Self);
  EquipmentCombo.Name := 'SavedEquipment';
  EquipmentCombo.Parent := HeaderBar;
  EquipmentCombo.SetBounds(0, 24, 245, 28);
  EquipmentCombo.TextHint := 'Escolha um equipamento salvo';
  EquipmentCombo.Hint := 'Selecione o nome salvo para carregar a configuracao.';
  EquipmentCombo.ShowHint := True;
  EquipmentCombo.Style := csDropDownList;
  EquipmentCombo.OnChange := @EquipmentSelected;

  EquipmentName := TEdit.Create(Self);
  EquipmentName.Name := 'EquipmentName';
  EquipmentName.Parent := EquipmentGroup;
  EquipmentName.SetBounds(15, 29, 680, 28);
  EquipmentName.Text := '';
  EquipmentName.TextHint := 'Ex.: Router TTC3018';
  EquipmentName.MaxLength := 120;
  BtnSaveEquipment := ButtonAt(EquipmentGroup, 'Salvar', 15, 66, 130, @SaveEquipmentClick);
  BtnSaveEquipment.Name := 'SaveEquipment';
  BtnSaveEquipment.SetLook(sbsSolid, clSuitePrimary, sikSave);
  BtnNewEquipment := ButtonAt(EquipmentGroup, 'Novo nome', 155, 66, 140, @NewEquipmentClick);
  BtnNewEquipment.Name := 'NewEquipment';
  BtnNewEquipment.SetLook(sbsOutline, clSuitePrimary, sikGear);
  BtnDeleteEquipment := ButtonAt(EquipmentGroup, 'Excluir', 305, 66, 130, @DeleteEquipmentClick);
  BtnDeleteEquipment.Name := 'DeleteEquipment';
  BtnDeleteEquipment.SetLook(sbsOutline, clSuiteDanger, sikTrash);
  EquipmentSummary := LabelAt(EquipmentGroup, 'Configure abaixo, informe um nome e clique em Salvar.', 15, 108);
  EquipmentSummary.AutoSize := False;
  EquipmentSummary.SetBounds(15, 108, 680, 23);
  EquipmentSummary.ShowAccelChar := False;
  EquipmentSummary.Font.Size := 9;
  EquipmentName.OnChange := @EquipmentNameChanged;
  try
    EquipmentStore.Load;
    RefreshEquipmentList('');
  except
    on E: Exception do
    begin
      EquipmentSummary.Caption := 'Nao foi possivel ler o cadastro. Consulte o Console.';
      Log('Cadastro de equipamentos preservado: ' + E.Message + ' | ' + EquipmentStore.FileName);
    end;
  end;
  HeaderResize(nil);
end;

procedure TMainForm.RefreshEquipmentList(const SelectedName: string);
var I: Integer;
begin
  EquipmentCombo.Items.BeginUpdate;
  try
    EquipmentCombo.Items.Clear;
    for I := 0 to EquipmentStore.Count - 1 do EquipmentCombo.Items.Add(EquipmentStore.Item(I).Name);
    EquipmentCombo.ItemIndex := EquipmentStore.Find(SelectedName);
  finally
    EquipmentCombo.Items.EndUpdate;
  end;
end;

function TMainForm.CaptureEquipment: TEquipmentProfile;
begin
  Result := DefaultEquipmentProfile;
  Result.Name := Trim(EquipmentName.Text);
  Result.MachineType := TMachineType(MachineType.ItemIndex);
  Result.ProtocolIndex := ProtocolType.ItemIndex;
  Result.ConnectionMode := CommunicationMode.ItemIndex;
  Result.SerialPort := Trim(DeviceEdit.Text);
  Result.BaudRate := StrToIntDef(Trim(BaudCombo.Text), 0);
  Result.Host := Trim(HostEdit.Text);
  Result.TCPPort := StrToIntDef(Trim(PortEdit.Text), 0);
  if Result.MachineType = mtRouter then
  begin
    Result.Brand := RouterBrandCombo.Text;
    Result.Model := RouterModelCombo.Text;
    Result.WorkX := SpRouterX.Value; Result.WorkY := SpRouterY.Value; Result.WorkZ := SpRouterZ.Value;
  end
  else
  begin
    if Result.MachineType = mtLaser then
    begin
      Result.Brand := LaserBrandCombo.Text;
      Result.Model := LaserModelCombo.Text;
      if SameText(Result.Brand, 'CUSTOM') then
      begin
        Result.LaserManufacturer := Trim(LaserCustomManufacturer.Text);
        Result.LaserModelName := Trim(LaserCustomModel.Text);
        Result.LaserOpticalPowerW := LaserOpticalPower.Value;
        Result.LaserWavelengthNM := LaserWavelength.Value;
        Result.LaserHasHoming := LaserHasHoming.Checked;
      end;
    end;
    if Result.MachineType = mtPrinter3D then
    begin
      Result.Brand := PrinterBrandCombo.Text;
      Result.Model := PrinterModelCombo.Text;
    end;
    if Result.MachineType = mtResin3D then
    begin
      Result.Brand := ResinBrandCombo.Text;
      Result.Model := ResinModelCombo.Text;
      if ResinLinkCombo.ItemIndex > 0 then Result.ResinLink := RESIN_LINK_IDS[TResinLink(ResinLinkCombo.ItemIndex - 1)]
      else Result.ResinLink := '';
      Result.ResinHost := Trim(ResinHostEdit.Text);
      Result.ResinUser := Trim(ResinUserEdit.Text);
      Result.ResinPassword := ResinPasswordEdit.Text;
    end;
    Result.WorkX := Session.EnvelopeX; Result.WorkY := Session.EnvelopeY; Result.WorkZ := Session.EnvelopeZ;
  end;
end;

procedure TMainForm.ApplyEquipment(const Profile: TEquipmentProfile);
var Router: TRouterProfile; Printer: TPrinterProfile; Laser: TLaserProfile;
begin
  if Session.Connected then raise Exception.Create('Desconecte o equipamento atual para escolher outro.');
  ValidateEquipment(Profile);
  { Confere o perfil antes de alterar qualquer campo da tela. }
  if (Profile.MachineType = mtRouter) and
     not FindRouterProfile(Profile.Brand, Profile.Model, Router) then
    raise Exception.Create('O perfil de Router salvo nao esta disponivel nesta versao.');
  if (Profile.MachineType = mtResin3D) and (FindResinModel(Profile.Brand, Profile.Model) < 0) then
    raise Exception.Create('O perfil de impressora de resina salvo nao esta disponivel nesta versao.');
  if (Profile.MachineType = mtPrinter3D) and
     not FindPrinterProfile(Profile.Brand, Profile.Model, Printer) then
    raise Exception.Create('O perfil de impressora salvo nao esta disponivel nesta versao.');
  if (Profile.MachineType = mtLaser) and
     ((Profile.Brand <> '') or (Profile.Model <> '')) and
     not FindLaserProfile(Profile.Brand, Profile.Model, Laser) then
    raise Exception.Create('O perfil de laser salvo nao esta disponivel nesta versao.');
  MachineType.ItemIndex := Ord(Profile.MachineType);
  if Profile.MachineType = mtRouter then
  begin
    RouterBrandCombo.ItemIndex := RouterBrandCombo.Items.IndexOf(Profile.Brand);
    GetRouterModels(Profile.Brand, RouterModelCombo.Items);
    RouterModelCombo.ItemIndex := RouterModelCombo.Items.IndexOf(Profile.Model);
  end
  else if Profile.MachineType = mtLaser then
  begin
    { Cadastros anteriores não tinham marca/modelo para laser. }
    if (Profile.Brand = '') and (Profile.Model = '') then
      LaserBrandCombo.ItemIndex := LaserBrandCombo.Items.IndexOf('Generic')
    else LaserBrandCombo.ItemIndex := LaserBrandCombo.Items.IndexOf(Profile.Brand);
    GetLaserModels(LaserBrandCombo.Text, LaserModelCombo.Items);
    if Profile.Model = '' then LaserModelCombo.ItemIndex := 0
    else LaserModelCombo.ItemIndex := LaserModelCombo.Items.IndexOf(Profile.Model);
    if LaserModelCombo.ItemIndex >= 0 then
      LaserModelCombo.Text := LaserModelCombo.Items[LaserModelCombo.ItemIndex];
  end
  else if Profile.MachineType = mtPrinter3D then
  begin
    PrinterBrandCombo.ItemIndex := PrinterBrandCombo.Items.IndexOf(Profile.Brand);
    GetPrinterModels(Profile.Brand, PrinterModelCombo.Items);
    PrinterModelCombo.ItemIndex := PrinterModelCombo.Items.IndexOf(Profile.Model);
  end
  else if Profile.MachineType = mtResin3D then
  begin
    ResinBrandCombo.ItemIndex := ResinBrandCombo.Items.IndexOf(Profile.Brand);
    GetResinModels(Profile.Brand, ResinModelCombo.Items);
    ResinModelCombo.ItemIndex := ResinModelCombo.Items.IndexOf(Profile.Model);
    if Profile.ResinLink = '' then ResinLinkCombo.ItemIndex := 0
    else ResinLinkCombo.ItemIndex := Ord(ResinLinkFromId(Profile.ResinLink, rlUSB)) + 1;
    ResinHostEdit.Text := Profile.ResinHost;
    ResinUserEdit.Text := Profile.ResinUser;
    ResinPasswordEdit.Text := Profile.ResinPassword;
  end;
  SelectionChanged(MachineType);
  { Os perfis preenchem valores de fabrica: os valores salvos prevalecem. }
  ProtocolType.ItemIndex := Profile.ProtocolIndex;
  CommunicationMode.ItemIndex := Profile.ConnectionMode;
  CommunicationChanged(nil);
  if Profile.SerialPort <> '' then
  begin
    DeviceEdit.ItemIndex := DeviceEdit.Items.IndexOf(Profile.SerialPort);
    if DeviceEdit.ItemIndex < 0 then DeviceEdit.ItemIndex := DeviceEdit.Items.Add(Profile.SerialPort);
  end
  else DeviceEdit.ItemIndex := -1;
  BaudCombo.Text := IntToStr(Profile.BaudRate);
  HostEdit.Text := Profile.Host; PortEdit.Text := IntToStr(Profile.TCPPort);
  if Profile.MachineType = mtRouter then
  begin
    SpRouterX.Value := Profile.WorkX; SpRouterY.Value := Profile.WorkY; SpRouterZ.Value := Profile.WorkZ;
  end;
  if Profile.MachineType = mtLaser then
  begin
    SpLaserX.OnChange := nil; SpLaserY.OnChange := nil;
    try
      SpLaserX.Value := Profile.WorkX; SpLaserY.Value := Profile.WorkY;
    finally
      SpLaserX.OnChange := @LaserTravelChanged; SpLaserY.OnChange := @LaserTravelChanged;
    end;
  end;
  if (Profile.MachineType = mtLaser) and SameText(Profile.Brand, 'CUSTOM') then
  begin
    FUpdatingCustomLaser := True;
    try
      LaserCustomManufacturer.Text := Profile.LaserManufacturer;
      LaserCustomModel.Text := Profile.LaserModelName;
      LaserOpticalPower.Value := Profile.LaserOpticalPowerW;
      LaserWavelength.Value := Profile.LaserWavelengthNM;
      LaserHasHoming.Checked := Profile.LaserHasHoming;
    finally
      FUpdatingCustomLaser := False;
    end;
    CustomLaserChanged(nil);
  end;
  Session.SetWorkEnvelope(Profile.WorkX, Profile.WorkY, Profile.WorkZ);
  ApplyMachineEnvelope;
  EquipmentName.Text := Profile.Name;
  EquipmentSummary.Caption := Profile.Name + ' | ' + MachineType.Text + ' | ' +
    Trim(Profile.Brand + ' ' + Profile.Model) + ' | ' +
    IfThen(Profile.ConnectionMode = 1, Profile.Host + ':' + IntToStr(Profile.TCPPort), Profile.SerialPort);
  Log('Equipamento selecionado: ' + Profile.Name + '. Configuracao carregada; clique em Connect Device para conectar.');
  UpdateControls;
end;

procedure TMainForm.EquipmentSelected(Sender: TObject);
begin
  if Assigned(Accessories) then Accessories.Suspend;
  if EquipmentCombo.ItemIndex < 0 then Exit;
  try
    ApplyEquipment(EquipmentStore.Item(EquipmentCombo.ItemIndex));
  except
    on E: Exception do begin Log('Equipamento nao carregado: ' + E.Message); UpdateControls; end;
  end;
end;

procedure TMainForm.EquipmentNameChanged(Sender: TObject);
begin
  if Assigned(BtnSaveEquipment) then UpdateControls;
end;

procedure TMainForm.SaveEquipmentClick(Sender: TObject);
var Profile: TEquipmentProfile;
begin
  if Session.State in [ssRunning, ssPaused] then Exit;
  try
    Profile := CaptureEquipment;
    EquipmentStore.Put(Profile);
    EquipmentName.Text := Trim(Profile.Name);
    RefreshEquipmentList(Profile.Name);
    EquipmentSummary.Caption := 'Salvo: ' + Profile.Name + ' | ' + MachineType.Text +
      '. Selecione este nome na proxima vez.';
    Log('Equipamento salvo: ' + Profile.Name + ' | ' + EquipmentStore.FileName);
  except
    on E: Exception do
    begin
      EquipmentSummary.Caption := 'Nao foi possivel salvar: ' + E.Message;
      EquipmentSummary.Hint := EquipmentSummary.Caption;
      EquipmentSummary.ShowHint := True;
      Log(EquipmentSummary.Caption);
    end;
  end;
  UpdateControls;
end;

procedure TMainForm.NewEquipmentClick(Sender: TObject);
begin
  if Session.Connected then Exit;
  EquipmentCombo.ItemIndex := -1;
  EquipmentName.Text := '';
  EquipmentSummary.Caption := 'A configuracao atual foi mantida. Informe outro nome para salvar um novo equipamento.';
  EquipmentName.SetFocus;
  UpdateControls;
end;

procedure TMainForm.DeleteEquipmentClick(Sender: TObject);
var Index: Integer; EquipmentTitle: string;
begin
  if Session.Connected then Exit;
  Index := EquipmentCombo.ItemIndex;
  if Index < 0 then Exit;
  EquipmentTitle := EquipmentStore.Item(Index).Name;
  if MessageDlg('Excluir equipamento', 'Excluir "' + EquipmentTitle + '" do cadastro?', mtConfirmation, [mbYes, mbNo], 0) <> mrYes then Exit;
  try
    EquipmentStore.Remove(Index);
    RefreshEquipmentList('');
    EquipmentName.Text := '';
    EquipmentSummary.Caption := 'Equipamento excluido: ' + EquipmentTitle;
    Log('Equipamento excluido do cadastro: ' + EquipmentTitle);
  except
    on E: Exception do Log('Nao foi possivel excluir: ' + E.Message);
  end;
  UpdateControls;
end;

procedure TMainForm.RefreshSerialPorts;
var
  CurrentPort: string;
  Ports: TStringList;
  I: Integer;
begin
  if not Assigned(SerialDeviceList) or not Assigned(DeviceEdit) then Exit;
  CurrentPort := Trim(DeviceEdit.Text);
  Ports := TStringList.Create;
  try
    SerialDeviceList.Refresh;
    SerialDeviceList.GetDeviceNames(Ports);
    DeviceEdit.Items.BeginUpdate;
    try
      DeviceEdit.Items.Clear;
      for I := 0 to Ports.Count - 1 do
        DeviceEdit.Items.Add(Ports[I]);
    finally
      DeviceEdit.Items.EndUpdate;
    end;

    if CurrentPort <> '' then
    begin
      DeviceEdit.ItemIndex := DeviceEdit.Items.IndexOf(CurrentPort);
      { Nunca substitui uma porta salva ausente por outro equipamento. }
      if DeviceEdit.ItemIndex < 0 then
        DeviceEdit.ItemIndex := DeviceEdit.Items.Add(CurrentPort);
    end;

    if (DeviceEdit.ItemIndex < 0) and (DeviceEdit.Items.Count > 0) then
      DeviceEdit.ItemIndex := 0;
  finally
    Ports.Free;
  end;
end;

procedure TMainForm.DeviceComboDropDown(Sender: TObject);
begin
  RefreshSerialPorts;
end;

function TMainForm.NewTravelSpin(AParent: TWinControl; AIndex: Integer;
  const AHint: string): TFloatSpinEdit;
begin
  Result := TFloatSpinEdit.Create(Self);
  Result.Parent := AParent;
  Result.SetBounds(15 + AIndex * 130, 92, 120, 28);
  Result.DecimalPlaces := 1;
  Result.Increment := 1;
  Result.MinValue := 1;
  Result.MaxValue := 3000;
  Result.Hint := AHint + ': useful travel that limits jog and moves.';
  Result.ShowHint := True;
  Result.OnChange := @RouterTravelChanged;
end;

procedure TMainForm.LaserBrandChanged(Sender: TObject);
begin
  if Session.Connected then Exit;
  GetLaserModels(LaserBrandCombo.Text, LaserModelCombo.Items);
  if LaserModelCombo.Items.Count > 0 then
  begin
    LaserModelCombo.ItemIndex := 0;
    LaserModelCombo.Text := LaserModelCombo.Items[0];
    LaserModelChanged(nil);
  end;
end;

procedure TMainForm.LaserModelChanged(Sender: TObject);
var P: TLaserProfile;
begin
  if Session.Connected then Exit;
  if not FindLaserProfile(LaserBrandCombo.Text, LaserModelCombo.Text, P) then Exit;
  LaserCustomPanel.Visible := SameText(P.Brand, 'CUSTOM');
  if LaserCustomPanel.Visible then
  begin
    GbLaserProfile.Height := 485;
    LaserSpecsLabel.Top := 250;
  end
  else
  begin
    GbLaserProfile.Height := 365;
    LaserSpecsLabel.Top := 130;
  end;
  LaserContainer.Top := GbLaserProfile.Top + GbLaserProfile.Height + 10;
  BaudCombo.Text := IntToStr(P.BaudRate);
  ProtocolType.ItemIndex := 0;
  SpLaserX.OnChange := nil; SpLaserY.OnChange := nil;
  try
    SpLaserX.Value := P.WorkX; SpLaserY.Value := P.WorkY;
  finally
    SpLaserX.OnChange := @LaserTravelChanged; SpLaserY.OnChange := @LaserTravelChanged;
  end;
  Session.SetWorkEnvelope(P.WorkX, P.WorkY, 0);
  ApplyMachineEnvelope;
  Session.PhysicalHomingAllowed := P.HasHoming;
  Session.LaserSettings := LaserSettingsForProfile(P);
  SyncLaserSettingsToUI;
  LaserSpecsLabel.Caption := LaserProfileSummary(P);
  LaserSpecsLabel.Hint := P.SourceURL;
  LaserSpecsLabel.ShowHint := P.SourceURL <> '';
  if LaserCustomPanel.Visible then CustomLaserChanged(nil);
  Log(Format('Laser profile applied: %s %s (Area: %.1fx%.1f mm, Baud: %d). Parameters are editable suggestions.',
    [P.Brand, P.Model, P.WorkX, P.WorkY, P.BaudRate], InvariantFS));
  UpdateControls;
end;

procedure TMainForm.LaserTravelChanged(Sender: TObject);
begin
  if (MachineType.ItemIndex <> Ord(mtLaser)) or Session.Connected then Exit;
  Session.SetWorkEnvelope(SpLaserX.Value, SpLaserY.Value, 0);
  ApplyMachineEnvelope;
  CustomLaserChanged(nil);
end;

procedure TMainForm.CustomLaserChanged(Sender: TObject);
var P: TLaserProfile;
begin
  if FUpdatingCustomLaser or Session.Connected or
     (MachineType.ItemIndex <> Ord(mtLaser)) or
     not SameText(LaserBrandCombo.Text, 'CUSTOM') then Exit;
  if not FindLaserProfile('CUSTOM', 'CUSTOM Laser', P) then Exit;
  P.WorkX := SpLaserX.Value; P.WorkY := SpLaserY.Value;
  P.OpticalPowerW := LaserOpticalPower.Value;
  P.WavelengthNM := LaserWavelength.Value;
  P.HasHoming := LaserHasHoming.Checked;
  P.Notes := 'Dados personalizados informados pelo operador: ' +
    Trim(LaserCustomManufacturer.Text + ' ' + LaserCustomModel.Text) +
    '. Salve o equipamento pelo nome para restaurar estes parâmetros.';
  LaserSpecsLabel.Caption := LaserProfileSummary(P);
  Session.PhysicalHomingAllowed := P.HasHoming;
  UpdateControls;
end;

procedure TMainForm.RouterBrandChanged(Sender: TObject);
begin
  GetRouterModels(RouterBrandCombo.Text, RouterModelCombo.Items);
  if RouterModelCombo.Items.Count > 0 then
  begin
    RouterModelCombo.ItemIndex := 0;
    RouterModelChanged(nil);
  end
  else
    RouterSpecsLabel.Caption := 'No models available for selected brand.';
end;

procedure TMainForm.RouterModelChanged(Sender: TObject);
var
  Prof: TRouterProfile;
begin
  Session.RouterSpindleMaxRPM:=0;
  if not FindRouterProfile(RouterBrandCombo.Text, RouterModelCombo.Text, Prof) then
  begin
    RouterSpecsLabel.Caption := 'Profile not found.';
    Exit;
  end;
  BaudCombo.Text := IntToStr(Prof.BaudRate);
  if not Session.Connected then ProtocolType.ItemIndex := 0;
  Session.PhysicalHomingAllowed := not Prof.DisablePhysicalHoming;
  Session.RouterSpindleMaxRPM:=Prof.SpindleMaxRPM;
  { Preenche o curso sem disparar tres atualizacoes parciais do envelope. }
  SpRouterX.OnChange := nil; SpRouterY.OnChange := nil; SpRouterZ.OnChange := nil;
  try
    SpRouterX.Value := Prof.WorkX;
    SpRouterY.Value := Prof.WorkY;
    SpRouterZ.Value := Prof.WorkZ;
  finally
    SpRouterX.OnChange := @RouterTravelChanged;
    SpRouterY.OnChange := @RouterTravelChanged;
    SpRouterZ.OnChange := @RouterTravelChanged;
  end;
  Session.SetWorkEnvelope(SpRouterX.Value, SpRouterY.Value, SpRouterZ.Value);
  ApplyMachineEnvelope;
  RouterSpecsLabel.Caption := Format(
    'Brand & Model: %s %s' + LineEnding +
    'Work Area (X x Y x Z): %.1f x %.1f x %.1f mm' + LineEnding +
    'Default Baud: %d | Protocol / Firmware: %s' + LineEnding +
    'Spindle: %s' + LineEnding +
    'Notes: %s',
    [Prof.Brand, Prof.Model, Prof.WorkX, Prof.WorkY, Prof.WorkZ,
     Prof.BaudRate, Prof.Firmware, SpindleText(Prof), Prof.Notes], InvariantFS);
  Log(Format('CNC Router profile applied: %s %s (Table: %.1fx%.1fx%.1f mm, Baud: %d)',
    [Prof.Brand, Prof.Model, Prof.WorkX, Prof.WorkY, Prof.WorkZ, Prof.BaudRate], InvariantFS));
  UpdateControls;
end;

procedure TMainForm.RouterTravelChanged(Sender: TObject);
begin
  if MachineType.ItemIndex <> 0 then Exit;
  Session.SetWorkEnvelope(SpRouterX.Value, SpRouterY.Value, SpRouterZ.Value);
  ApplyMachineEnvelope;
end;

procedure TMainForm.ResinBrandChanged(Sender: TObject);
begin
  GetResinModels(ResinBrandCombo.Text, ResinModelCombo.Items);
  if ResinModelCombo.Items.Count > 0 then ResinModelCombo.ItemIndex := 0;
  ResinModelChanged(nil);
end;

procedure TMainForm.ResinModelChanged(Sender: TObject);
var K: Integer; M: TResinModel;
begin
  K := FindResinModel(ResinBrandCombo.Text, ResinModelCombo.Text);
  if K < 0 then
  begin
    ResinSpecsLabel.Caption := 'Model not found in the resin catalog.';
    Exit;
  end;
  M := RESIN_MODELS[K];
  Session.SetWorkEnvelope(M.X, M.Y, M.Z);
  ResinSpecsLabel.Caption := ResinModelSummary(M) + LineEnding +
    Format('Camada %.3f..%.3f mm. Ponto de partida: exposicao %.1f s, base %.0f s x %d camadas, elevacao %.0f mm a %.0f mm/min.',
      [M.MinLayer, M.MaxLayer, M.Exposure, M.BottomExposure, M.BottomLayers, M.LiftHeight, M.LiftSpeed], InvariantFS) +
    LineEnding + M.Notes + LineEnding + 'Fonte: ' + M.SourceURL;
  if FHasResinJob then CheckResinJobUI;
  ResinLinkChanged(nil);
end;

function TMainForm.CheckResinJobUI: Boolean;
var K, I: Integer; Errors, Warnings: TStringList; Txt: string;
begin
  Result := False;
  if not FHasResinJob then Exit;
  K := FindResinModel(ResinBrandCombo.Text, ResinModelCombo.Text);
  Errors := TStringList.Create; Warnings := TStringList.Create;
  try
    if K >= 0 then CheckResinJob(FResinJob, RESIN_MODELS[K], Errors, Warnings)
    else Errors.Add('Escolha a impressora de resina.');
    Txt := ExtractFileName(FResinJob.FileName) + LineEnding + ResinJobSummary(FResinJob);
    for I := 0 to Errors.Count - 1 do Txt := Txt + LineEnding + 'ERRO: ' + Errors[I];
    for I := 0 to Warnings.Count - 1 do Txt := Txt + LineEnding + 'Aviso: ' + Warnings[I];
    if Errors.Count = 0 then Txt := Txt + LineEnding + 'Pacote conferido para esta impressora.';
    ResinJobLabel.Caption := Txt;
    if Errors.Count > 0 then ResinJobLabel.Font.Color := clSuiteDanger
    else ResinJobLabel.Font.Color := clDefault;
    Result := Errors.Count = 0;
  finally
    Errors.Free; Warnings.Free;
  end;
end;

procedure TMainForm.OpenResinJob(const AFileName: string);
var Err: string; K: Integer;
begin
  if not LoadResinJob(AFileName, FResinJob, Err) then
  begin
    FHasResinJob := False;
    Log('Pacote de resina: ' + Err);
    MessageDlg('Resin job', Err, mtError, [mbOK], 0);
    Exit;
  end;
  FHasResinJob := True;
  if not Session.Connected and (MachineType.ItemIndex <> Ord(mtResin3D)) then
  begin
    MachineType.ItemIndex := Ord(mtResin3D);
    SelectionChanged(MachineType);
  end;
  { o pacote do MultiSlicer traz o codigo da maquina: seleciona se o usuario
    ainda nao tem um equipamento de resina escolhido com outra tela }
  K := FindResinModel('', FResinJob.MachineCode);
  if (K >= 0) and ((RESIN_MODELS[K].ResX <> FResinJob.ResX) or (RESIN_MODELS[K].ResY <> FResinJob.ResY)) then K := -1;
  if (K >= 0) and (FindResinModel(ResinBrandCombo.Text, ResinModelCombo.Text) <> K) and
     (EquipmentCombo.ItemIndex < 0) then
  begin
    ResinBrandCombo.ItemIndex := ResinBrandCombo.Items.IndexOf(RESIN_MODELS[K].Brand);
    GetResinModels(ResinBrandCombo.Text, ResinModelCombo.Items);
    ResinModelCombo.ItemIndex := ResinModelCombo.Items.IndexOf(RESIN_MODELS[K].Model);
  end;
  ResinModelChanged(nil);
  FileLabel.Caption := ExtractFileName(AFileName);
  FileLabel.Hint := AFileName;
  Pages.ActivePage := ConfigTab;
  Log('Pacote de resina aberto: ' + AFileName);
  Log(ResinJobSummary(FResinJob));
  if CheckResinJobUI then Log('Pacote conferido para ' + ResinBrandCombo.Text + ' ' + ResinModelCombo.Text + '.')
  else Log('Pacote com erros para a impressora escolhida: veja a aba Config.');
end;

procedure TMainForm.ResinOpenClick(Sender: TObject);
var D: TOpenDialog;
begin
  D := TOpenDialog.Create(Self);
  try
    D.Title := 'Open Resin Job';
    D.Filter := 'Resin job package|*.zip|All files|*.*';
    D.Options := [ofFileMustExist, ofEnableSizing];
    if D.Execute then OpenResinJob(D.FileName);
  finally
    D.Free;
  end;
end;

procedure TMainForm.ResinCopyClick(Sender: TObject);
var D: TSelectDirectoryDialog; Dest: string; M: TResinModel;
begin
  if not FHasResinJob then
  begin
    Log('Abra um pacote de resina (.zip) antes de copiar.');
    Exit;
  end;
  if not CheckResinJobUI then
  begin
    Log('O pacote nao confere com a impressora escolhida. Corrija antes de copiar.');
    Exit;
  end;
  D := TSelectDirectoryDialog.Create(Self);
  try
    D.Title := 'USB drive (or folder) for the resin printer';
    if not D.Execute then Exit;
    if ResinCurrentModel(M) and ResinCanExport(M) then
    begin
      { a impressora le o formato nativo: converte direto no pendrive }
      Dest := IncludeTrailingPathDelimiter(D.FileName) + ExtractFileName(ResinExportFileName(FResinJob, M));
      Log('Convertendo para ' + Dest + '...');
      StartResinNet('', False, False, Dest);
      Exit;
    end;
    try
      Dest := CopyResinJob(FResinJob, D.FileName);
      ReportTaskResult('sent', 'Pacote copiado para ' + Dest + '.');
      Log('Pacote copiado para ' + Dest + '. Se a impressora nao ler o ZIP, converta no ' +
        'software do fabricante (HALOT BOX, CHITUBOX ou UVtools) para o formato nativo.');
    except
      on E: Exception do Log('Falha ao copiar: ' + E.Message);
    end;
  finally
    D.Free;
  end;
end;

{ ---------------- envio pela rede (Wi-Fi) ---------------- }

type
  TResinNetThread = class(TThread)
  private
    FForm: TMainForm;
    FSettings: TResinNetSettings;
    FFile, FStage, FResult, FError: string;
    FTest, FSend: Boolean;
    FJob: TResinJob;
    FModel: TResinModel;
    FExportTo: string;
    FDone, FTotal: Int64;
    FLastPct: Integer;
    procedure Progress(const Done, Total: Int64; const Stage: string);
    procedure SyncProgress;
    procedure SyncFinished;
  protected
    procedure Execute; override;
  public
    constructor Create(AForm: TMainForm; const S: TResinNetSettings; const AFile: string; ATest, ASend: Boolean;
      const AJob: TResinJob; const AModel: TResinModel; const AExportTo: string);
  end;

constructor TResinNetThread.Create(AForm: TMainForm; const S: TResinNetSettings; const AFile: string;
  ATest, ASend: Boolean; const AJob: TResinJob; const AModel: TResinModel; const AExportTo: string);
begin
  FForm := AForm;
  FSettings := S;
  FFile := AFile;
  FTest := ATest;
  FSend := ASend;
  FJob := AJob;
  FModel := AModel;
  FExportTo := AExportTo;
  FLastPct := -1;
  FreeOnTerminate := True;
  inherited Create(False);
end;

procedure TResinNetThread.Progress(const Done, Total: Int64; const Stage: string);
var Pct: Integer;
begin
  if Total > 0 then Pct := Round(Done * 100 / Total) else Pct := 0;
  if Pct = FLastPct then Exit;
  FLastPct := Pct;
  FDone := Done; FTotal := Total; FStage := Stage;
  Synchronize(@SyncProgress);
end;

procedure TResinNetThread.SyncProgress;
begin
  FForm.ResinNetProgress(FDone, FTotal, FStage);
end;

procedure TResinNetThread.SyncFinished;
begin
  FForm.ResinNetFinished(FResult, FError, FTest);
end;

procedure TResinNetThread.Execute;
begin
  try
    if FExportTo <> '' then
    begin
      FResult := ExportResinJob(FJob, FModel, FExportTo, @Progress);
      FFile := FExportTo;
      FLastPct := -1;
    end;
    if FTest then FResult := ResinTestConnection(FSettings)
    else if FSend then FResult := Trim(FResult + ' ' + ResinSendFile(FSettings, FFile, @Progress));
  except
    on E: Exception do FError := E.Message;
  end;
  Synchronize(@SyncFinished);
end;

function TMainForm.ResinSelectedLink: TResinLink;
var K: Integer;
begin
  if ResinLinkCombo.ItemIndex > 0 then Exit(TResinLink(ResinLinkCombo.ItemIndex - 1));
  K := FindResinModel(ResinBrandCombo.Text, ResinModelCombo.Text);
  if K >= 0 then Result := RESIN_MODELS[K].Link else Result := rlUSB;
end;

procedure TMainForm.ResinLinkChanged(Sender: TObject);
var L: TResinLink; Net: Boolean; I: Integer;
begin
  if (ResinLinkCombo = nil) or (ResinNetButtons[2] = nil) then Exit;
  L := ResinSelectedLink;
  Net := L <> rlUSB;
  ResinHostEdit.Enabled := Net;
  ResinPasswordEdit.Enabled := Net and (L <> rlSdcpWS);
  ResinPasswordLabel.Caption := IfThen(L = rlPrusaLink, 'API key or password:', 'Network password:');
  ResinUserEdit.Visible := L = rlPrusaLink;
  ResinUserLabel.Visible := L = rlPrusaLink;
  ResinStartCheck.Enabled := Net;
  for I := 0 to High(ResinNetButtons) do ResinNetButtons[I].Enabled := Net and not FResinNetBusy;
  ResinNetButtons[1].Enabled := (L = rlSdcpWS) and not FResinNetBusy;
  if not FResinNetBusy then
    case L of
      rlUSB: ResinNetLabel.Caption := 'USB drive only.';
      rlHalot: ResinNetLabel.Caption := 'Password: HALOT screen, Network.';
      rlSdcpWS: ResinNetLabel.Caption := 'No password needed.';
      rlPrusaLink: ResinNetLabel.Caption := 'PrusaLink: Settings > Network.';
    end;
end;

function TMainForm.ResinNetSettings: TResinNetSettings;
begin
  Result := DefaultResinNetSettings;
  Result.Link := ResinSelectedLink;
  Result.Host := Trim(ResinHostEdit.Text);
  Result.Password := ResinPasswordEdit.Text;
  Result.User := Trim(ResinUserEdit.Text);
  Result.StartPrint := ResinStartCheck.Checked;
end;

function TMainForm.ResinCurrentModel(out M: TResinModel): Boolean;
var K: Integer;
begin
  K := FindResinModel(ResinBrandCombo.Text, ResinModelCombo.Text);
  Result := K >= 0;
  if Result then M := RESIN_MODELS[K] else M := Default(TResinModel);
end;

procedure TMainForm.StartResinNet(const AFile: string; ATest: Boolean; ASend: Boolean; const AExportTo: string);
var S: TResinNetSettings; M: TResinModel;
begin
  if FResinNetBusy then Exit;
  S := ResinNetSettings;
  ResinCurrentModel(M);
  if not ATest and not ASend then
  begin
    FResinNetBusy := True;
    ResinLinkChanged(nil);
    ResinNetLabel.Caption := 'Converting...';
    TResinNetThread.Create(Self, S, AFile, False, False, FResinJob, M, AExportTo);
    Exit;
  end;
  if S.Link = rlUSB then
  begin
    Log('Esta impressora recebe o arquivo so pelo pendrive (escolha outra conexao se ela tiver Wi-Fi).');
    Exit;
  end;
  if S.Host = '' then
  begin
    Log('Informe o IP da impressora de resina (aparece na tela dela, em Rede/Wi-Fi).');
    ResinHostEdit.SetFocus;
    Exit;
  end;
  FResinNetBusy := True;
  ResinLinkChanged(nil);
  if ATest then ResinNetLabel.Caption := 'Testing...'
  else if AExportTo <> '' then ResinNetLabel.Caption := 'Converting...'
  else ResinNetLabel.Caption := 'Sending 0%';
  TResinNetThread.Create(Self, S, AFile, ATest, ASend, FResinJob, M, AExportTo);
end;

procedure TMainForm.ResinNetProgress(const Done, Total: Int64; const Stage: string);
begin
  if Pos('Convert', Stage) > 0 then
  begin
    ResinNetLabel.Caption := Format('Converting %d%%', [Round(Done * 100 / Max(1, Total))]);
    Status.SimpleText := Format('%s: camada %d de %d', [Stage, Done, Total]);
    Exit;
  end;
  if Total > 0 then
    ResinNetLabel.Caption := Format('Sending %d%%', [Round(Done * 100 / Total)])
  else ResinNetLabel.Caption := Stage;
  Status.SimpleText := Format('%s: %.1f de %.1f MB', [Stage, Done / 1048576, Total / 1048576], InvariantFS);
end;

procedure TMainForm.ResinNetFinished(const AResult, AError: string; ATest: Boolean);
begin
  FResinNetBusy := False;
  { programa fechando: nenhuma janela nem controle a atualizar }
  if csDestroying in ComponentState then Exit;
  ResinLinkChanged(nil);
  if AError <> '' then
  begin
    ResinNetLabel.Caption := IfThen(ATest, 'Test failed.', 'Failed.');
    Log(IfThen(ATest, 'Teste de conexao: ', 'Impressora de resina: ') + AError);
    MessageDlg('Resin printer', AError, mtError, [mbOK], 0);
  end
  else
  begin
    ResinNetLabel.Caption := IfThen(ATest, 'Printer OK.', 'Done.');
    Log(AResult);
    if not ATest and (Pos('enviado', AResult) > 0) then
      ReportTaskResult('sent', AResult + ' A impressora imprime sozinha: confirme o fim da impressao no MultiProject.');
    Status.SimpleText := AResult;
  end;
end;

procedure TMainForm.ResinTestClick(Sender: TObject);
begin
  StartResinNet('', True);
end;

procedure TMainForm.ResinSearchClick(Sender: TObject);
var Found: TResinFoundPrinters; I: Integer;
begin
  Screen.Cursor := crHourGlass;
  try
    try
      Found := ResinDiscoverSDCP(3000);
    except
      on E: Exception do begin Log('Busca na rede: ' + E.Message); Exit; end;
    end;
  finally
    Screen.Cursor := crDefault;
  end;
  if Length(Found) = 0 then
  begin
    Log('Nenhuma impressora Elegoo/CHITU respondeu na rede. Confira se o computador e a impressora estao ' +
      'na mesma rede Wi-Fi; a HALOT e a Prusa nao respondem a esta busca: digite o IP mostrado na tela delas.');
    Exit;
  end;
  for I := 0 to High(Found) do
    Log(Format('Encontrada: %s %s "%s" em %s (firmware %s).',
      [Found[I].Brand, Found[I].Machine, Found[I].Name, Found[I].Host, Found[I].Firmware]));
  ResinHostEdit.Text := Found[0].Host;
  if Length(Found) > 1 then Log('Mais de uma impressora: confira o IP escolhido no campo Printer IP.');
end;

procedure TMainForm.ResinSendClick(Sender: TObject);
var D: TOpenDialog; K: Integer; Native, Dest: string; L: TResinLink; M: TResinModel;
begin
  L := ResinSelectedLink;
  K := FindResinModel(ResinBrandCombo.Text, ResinModelCombo.Text);
  if K >= 0 then Native := RESIN_MODELS[K].NativeFormat else Native := '';
  if FHasResinJob and ResinCurrentModel(M) and ResinCanExport(M) and CheckResinJobUI then
  begin
    Dest := ResinExportFileName(FResinJob, M);
    case MessageDlg('Send over Wi-Fi', Format('Convert %s to %s and send it to the printer?' + LineEnding +
      '(No = choose another printer file)', [ExtractFileName(FResinJob.FileName), ExtractFileName(Dest)]),
      mtConfirmation, [mbYes, mbNo, mbCancel], 0) of
      mrYes:
        begin
          Log('Convertendo ' + ExtractFileName(FResinJob.FileName) + ' e enviando para ' + ResinHostEdit.Text + '...');
          StartResinNet('', False, True, Dest);
          Exit;
        end;
      mrNo: ;
    else
      Exit;
    end;
  end;
  D := TOpenDialog.Create(Self);
  try
    D.Title := 'Printer file to send over Wi-Fi';
    D.Filter := ResinNativeFilter(Native);
    D.Options := [ofFileMustExist, ofEnableSizing];
    if FHasResinJob then D.InitialDir := ExtractFilePath(FResinJob.FileName);
    if not D.Execute then Exit;
    if not ResinLinkAcceptsFile(L, D.FileName, Native) then
    begin
      Log(Format('A impressora nao le %s pela rede. O pacote .zip do MultiSlicer precisa ser convertido para ' +
        '.%s no %s ou no UVtools (File > Convert to) antes do envio.',
        [ExtractFileExt(D.FileName), Native, IfThen(K >= 0, RESIN_MODELS[K].Workflow, 'software do fabricante')]));
      Exit;
    end;
    Log('Enviando ' + D.FileName + ' para ' + ResinHostEdit.Text + ' (' + RESIN_LINK_NAMES[L] + ')...');
    StartResinNet(D.FileName, False);
  finally
    D.Free;
  end;
end;

procedure TMainForm.ResinExportClick(Sender: TObject);
var D: TSaveDialog; M: TResinModel;
begin
  if not FHasResinJob then
  begin
    Log('Abra um pacote de resina (.zip) antes de converter.');
    Exit;
  end;
  if not ResinCurrentModel(M) or not CheckResinJobUI then
  begin
    Log('O pacote nao confere com a impressora escolhida. Corrija antes de converter.');
    Exit;
  end;
  if not ResinCanExport(M) then
  begin
    Log(Format('O MultiCNC ainda nao grava o formato .%s (%s %s): converta o pacote no %s ou no UVtools.',
      [M.NativeFormat, M.Brand, M.Model, M.Workflow]));
    Exit;
  end;
  D := TSaveDialog.Create(Self);
  try
    D.Title := 'Save printer file';
    D.Filter := ResinNativeFilter(M.NativeFormat);
    D.DefaultExt := ResinExportExt(M);
    D.FileName := ResinExportFileName(FResinJob, M);
    D.InitialDir := ExtractFilePath(FResinJob.FileName);
    D.Options := [ofOverwritePrompt, ofEnableSizing];
    if not D.Execute then Exit;
    Log('Convertendo para ' + D.FileName + '...');
    StartResinNet('', False, False, D.FileName);
  finally
    D.Free;
  end;
end;

procedure TMainForm.PrinterBrandChanged(Sender: TObject);
begin
  GetPrinterModels(PrinterBrandCombo.Text, PrinterModelCombo.Items);
  if PrinterModelCombo.Items.Count > 0 then
  begin
    PrinterModelCombo.ItemIndex := 0;
    PrinterModelChanged(nil);
  end
  else
    PrinterSpecsLabel.Caption := 'No models available for selected brand.';
end;

procedure TMainForm.PrinterModelChanged(Sender: TObject);
var
  Prof: TPrinterProfile;
  BedStr: string;
begin
  if FindPrinterProfile(PrinterBrandCombo.Text, PrinterModelCombo.Text, Prof) then
  begin
    if Prof.BaudRate>0 then BaudCombo.Text := IntToStr(Prof.BaudRate) else BaudCombo.Text:='';
    Session.SetWorkEnvelope(Prof.VolumeX, Prof.VolumeY, Prof.VolumeZ);
    Session.SetThermalLimits(Prof.MaxHotendTemp, Prof.MaxBedTemp);
    ApplyMachineEnvelope;

    SpConfigHotendTemp.MaxValue := Prof.MaxHotendTemp;
    if SpConfigHotendTemp.Value > Prof.MaxHotendTemp then
      SpConfigHotendTemp.Value := Prof.MaxHotendTemp;

    SpConfigBedTemp.MaxValue := Prof.MaxBedTemp;
    if SpConfigBedTemp.Value > Prof.MaxBedTemp then
      SpConfigBedTemp.Value := Prof.MaxBedTemp;

    if Prof.HasHeatedBed then
    begin
      BedStr := 'Yes';
      SpConfigBedTemp.Enabled := True;
      if SpConfigBedTemp.Value = 0 then SpConfigBedTemp.Value := 60;
    end
    else
    begin
      BedStr := 'No';
      SpConfigBedTemp.Value := 0;
      SpConfigBedTemp.Enabled := False;
    end;

    PrinterSpecsLabel.Caption := Format(
      'Brand & Model: %s %s' + LineEnding +
      'Build Volume (X x Y x Z): %.0f x %.0f x %.0f mm' + LineEnding +
      'Default Baud: %d | Protocol / Firmware: %s' + LineEnding +
      'Max Safe Hotend Temp: %d C | Max Safe Bed Temp: %d C (Heated: %s)' + LineEnding +
      'Filament Diameter: %.2f mm' + LineEnding +
      'Notes: %s',
      [Prof.Brand, Prof.Model,
       Prof.VolumeX, Prof.VolumeY, Prof.VolumeZ,
       Prof.BaudRate, Prof.Firmware,
       Prof.MaxHotendTemp, Prof.MaxBedTemp, BedStr,
       Prof.FilamentDiameter, Prof.Notes]);
    if Prof.CatalogOnly then PrinterSpecsLabel.Caption:=PrinterProfileSummary(Prof)+LineEnding+
      Format('Bico/mesa: %d / %d C | Fonte conferida: %s',[Prof.MaxHotendTemp,Prof.MaxBedTemp,Prof.VerifiedOn])+
      LineEnding+Prof.Notes+LineEnding+Prof.SourceURL;
    Log(Format('3D Printer profile applied: %s %s (Table: %.0fx%.0fx%.0f mm, Baud: %d, MaxHotend: %d C, MaxBed: %d C)',
      [Prof.Brand, Prof.Model, Prof.VolumeX, Prof.VolumeY, Prof.VolumeZ, Prof.BaudRate, Prof.MaxHotendTemp, Prof.MaxBedTemp]));
  end
  else
    PrinterSpecsLabel.Caption := 'Profile not found.';
end;

procedure TMainForm.TempConfigChanged(Sender: TObject);
var
  Prof: TPrinterProfile;
  MaxHotend, MaxBed: Integer;
begin
  MaxHotend := DEFAULT_MAX_HOTEND_TEMP;
  MaxBed := DEFAULT_MAX_BED_TEMP;
  if FindPrinterProfile(PrinterBrandCombo.Text, PrinterModelCombo.Text, Prof) then
  begin
    MaxHotend := Prof.MaxHotendTemp;
    MaxBed := Prof.MaxBedTemp;
  end;

  if SpConfigHotendTemp.Value > MaxHotend then
  begin
    SpConfigHotendTemp.Value := MaxHotend;
    Log(Format('AVISO DE SEGURANÇA: Temperatura do bico limitada a %d C conforme especificações do fabricante.', [MaxHotend]));
  end;

  if SpConfigBedTemp.Value > MaxBed then
  begin
    SpConfigBedTemp.Value := MaxBed;
    Log(Format('AVISO DE SEGURANÇA: Temperatura da cama limitada a %d C conforme especificações do fabricante.', [MaxBed]));
  end;

  UpdateControls;
end;

procedure TMainForm.ApplyTempsClick(Sender: TObject);
var
  Prof: TPrinterProfile;
  MaxHotend, MaxBed: Integer;
begin
  if not Session.Connected then
  begin
    Log('Connect to 3D printer before setting temperatures.');
    Exit;
  end;

  MaxHotend := DEFAULT_MAX_HOTEND_TEMP;
  MaxBed := DEFAULT_MAX_BED_TEMP;
  if FindPrinterProfile(PrinterBrandCombo.Text, PrinterModelCombo.Text, Prof) then
  begin
    MaxHotend := Prof.MaxHotendTemp;
    MaxBed := Prof.MaxBedTemp;
  end;

  if SpConfigHotendTemp.Value > MaxHotend then
  begin
    MessageDlg('Bloqueio de Segurança Térmica',
      Format('A temperatura solicitada para o bico (%d C) ultrapassa o limite seguro do fabricante (%d C).' + LineEnding +
             'O valor foi corrigido para evitar superaquecimento e queima do bico/extrusor.',
             [SpConfigHotendTemp.Value, MaxHotend]), mtWarning, [mbOK], 0);
    SpConfigHotendTemp.Value := MaxHotend;
  end;

  if SpConfigBedTemp.Enabled and (SpConfigBedTemp.Value > MaxBed) then
  begin
    MessageDlg('Bloqueio de Segurança Térmica',
      Format('A temperatura solicitada para a cama (%d C) ultrapassa o limite seguro do fabricante (%d C).' + LineEnding +
             'O valor foi corrigido para evitar danos à cama aquecida.',
             [SpConfigBedTemp.Value, MaxBed]), mtWarning, [mbOK], 0);
    SpConfigBedTemp.Value := MaxBed;
  end;

  { mesa em 0 tambem e enviada: M140 S0 desliga }
  if not Session.SetHotendTemperature(SpConfigHotendTemp.Value) or
    (SpConfigBedTemp.Enabled and not Session.SetBedTemperature(SpConfigBedTemp.Value)) then
  begin
    Log(Format(SuiteTr('Temperatura não aplicada: %s'), [Session.LastError]));
    UpdateControls;
    Exit;
  end;
  Log(Format('Sent Temperature Targets: Nozzle = %.0f C (Max: %d C), Bed = %.0f C (Max: %d C) (M104/M140)',
    [Double(SpConfigHotendTemp.Value), MaxHotend, Double(SpConfigBedTemp.Value), MaxBed], InvariantFS));
  UpdateControls;
end;

procedure TMainForm.CooldownTempsClick(Sender: TObject);
var OK: Boolean;
begin
  if not Session.Connected then
  begin
    Log('Connect to 3D printer before cooling down.');
    Exit;
  end;
  OK := Session.SetHotendTemperature(0);
  OK := Session.SetBedTemperature(0) and OK;
  if not OK then
  begin
    Log(Format(SuiteTr('Aquecedores podem continuar ligados: %s'), [Session.LastError]));
    UpdateControls;
    Exit;
  end;
  Log('Cooldown heaters: Nozzle and Bed target set to 0 C (M104 S0, M140 S0)');
  UpdateControls;
end;

procedure TMainForm.SyncLaserSettingsToUI;
var S: TLaserSettings;
begin
  S := Session.LaserSettings;
  FUpdatingLaserSettings := True;
  try
    RbModeCut.Checked := S.WorkMode = lwmCut;
    RbModeEngrave.Checked := S.WorkMode = lwmEngrave;
    RbModePerforate.Checked := S.WorkMode = lwmPerforate;
    SpLaserPower.Value := Round(S.LaserPower);
    SpLaserMinPower.Value := Round(S.MinPower);
    SpLaserMaxPower.Value := Round(S.MaxPower);
    SpLaserMaxS.Value := S.MaxS;
    SpSpeedEngrave.Value := Round(S.EngraveFeed);
    SpSpeedCut.Value := Round(S.CutFeed);
    SpSpeedTravel.Value := Round(S.RapidFeed);
    ChkOverrideSpeed.Checked := S.OverrideSpeeds;
    SpCutPasses.Value := S.PassCount;
    SpCutPassPower.Value := Round(S.PassPower);
    SpCutPassFeed.Value := Round(S.PassFeed);
    SpCutPassDelay.Value := S.PassPauseMS;
    SpCutPassZStep.Value := S.PassZStep;
    SpDotLengthOn.Value := S.PerforateOnLength;
    SpDotLengthOff.Value := S.PerforateOffLength;
    SpDotPower.Value := Round(S.PerforatePower);
    SpDotFeed.Value := Round(S.PerforateFeed);
    ChkAirAssist.Checked := S.AirAssist;
    EditAirAssistOn.Text := S.AirAssistOnCmd;
    EditAirAssistOff.Text := S.AirAssistOffCmd;
    RbLaserM4.Checked := S.ControlMode = lcmM4Dynamic;
    RbLaserM3.Checked := S.ControlMode = lcmM3Constant;
    ChkFramingLaser.Checked := S.FramingLaser;
    SpFramingPower.Value := Round(S.FramingPower);
    SpFramingFeed.Value := Round(S.FramingFeed);
    SpPreFireDelay.Value := S.PreFireMS;
    SpPostFireDelay.Value := S.PostFireMS;
    SpKerf.Value := S.Kerf;
    ChkFrameBeforeStart.Checked := S.FrameBeforeStart;
  finally FUpdatingLaserSettings := False; end;
end;

procedure TMainForm.SyncLaserSettingsFromUI;
var S: TLaserSettings;
begin
  S := Session.LaserSettings;
  if RbModeEngrave.Checked then S.WorkMode := lwmEngrave
  else if RbModePerforate.Checked then S.WorkMode := lwmPerforate
  else S.WorkMode := lwmCut;

  S.LaserPower := SpLaserPower.Value;
  S.MinPower := SpLaserMinPower.Value;
  S.MaxPower := SpLaserMaxPower.Value;
  S.MaxS := SpLaserMaxS.Value;
  S.EngraveFeed := SpSpeedEngrave.Value;
  S.CutFeed := SpSpeedCut.Value;
  S.RapidFeed := SpSpeedTravel.Value;
  S.OverrideSpeeds := ChkOverrideSpeed.Checked;
  S.PassCount := SpCutPasses.Value;
  S.PassPower := SpCutPassPower.Value;
  S.PassFeed := SpCutPassFeed.Value;
  S.PassPauseMS := SpCutPassDelay.Value;
  S.PassZStep := SpCutPassZStep.Value;
  S.PerforateOnLength := SpDotLengthOn.Value;
  S.PerforateOffLength := SpDotLengthOff.Value;
  S.PerforatePower := SpDotPower.Value;
  S.PerforateFeed := SpDotFeed.Value;
  S.AirAssist := ChkAirAssist.Checked;
  S.AirAssistOnCmd := Trim(EditAirAssistOn.Text);
  S.AirAssistOffCmd := Trim(EditAirAssistOff.Text);
  if RbLaserM3.Checked then S.ControlMode := lcmM3Constant
  else S.ControlMode := lcmM4Dynamic;
  S.FramingLaser := ChkFramingLaser.Checked;
  S.FramingPower := SpFramingPower.Value;
  S.FramingFeed := SpFramingFeed.Value;
  S.PreFireMS := SpPreFireDelay.Value;
  S.PostFireMS := SpPostFireDelay.Value;
  S.Kerf := SpKerf.Value;
  S.FrameBeforeStart := ChkFrameBeforeStart.Checked;

  Session.LaserSettings := S;
end;

procedure TMainForm.LaserParamChanged(Sender: TObject);
begin
  if FUpdatingLaserSettings then Exit;
  SyncLaserSettingsFromUI;
  UpdateControls;
end;

{ Profundidade contra a espessura do bloco: a da janela Zero pelo bloco (se
  aberta para este programa) ou a do cabecalho do G-code (MS-STOCK T). Sem
  espessura conhecida nao ha o que conferir. }
function TMainForm.CheckBlockDepth(out Msg: string): Boolean;
var B: TBlockPlacement; D, A: Double;
begin
  Msg := '';
  if (ZeroAssist <> nil) and (ZeroAssist.ProgramText = Session.ProgramText) then
    Exit(ZeroAssist.DepthOK(Msg));
  B := BlockPlacement(Session.ProgramLines);
  Result := CheckCutDepth(B, B.Thickness, MIN_DEPTH_CLEARANCE, D, A, Msg) or (B.Thickness <= 0);
end;

{ Zero pelo bloco: janela nao modal (o jog continua na principal) }
procedure TMainForm.ZeroAssistClick(Sender: TObject);
begin
  if Session.Count = 0 then
  begin
    Log('Abra um programa antes: o zero e calculado pelo inicio do corte.');
    Exit;
  end;
  { mesmo programa: reabre a janela com a espessura e as marcacoes }
  if (ZeroAssist <> nil) and (ZeroAssist.ProgramText = Session.ProgramText) then
  begin
    ZeroAssist.Show;
    Exit;
  end;
  FreeAndNil(ZeroAssist);
  ZeroAssist := TZeroAssistForm.CreateAssist(Self, Session, Session.ProgramLines, @Log);
  if not ZeroAssist.Block.Valid then
    Log('Zero pelo bloco: o programa nao tem movimento de corte (G1/G2/G3).');
  ZeroAssist.Show;
end;

procedure TMainForm.Log(const AText: string);
var Parts: TStringList; Stamp: string; I: Integer;
begin
  { Cada linha recebe o horario: blocos RX/TX com varias linhas ficam legiveis. }
  Stamp := FormatDateTime('hh:nn:ss', Now) + '  ';
  Parts := TStringList.Create;
  MemoLog.Lines.BeginUpdate;
  try
    Parts.Text := AText;
    for I := 0 to Parts.Count - 1 do
      if Trim(Parts[I]) <> '' then
        MemoLog.Lines.Add(Stamp + Trim(Parts[I]));
    while MemoLog.Lines.Count > 1000 do MemoLog.Lines.Delete(0);
    MemoLog.SelStart := UTF8Length(MemoLog.Text);
  finally
    MemoLog.Lines.EndUpdate;
    Parts.Free;
  end;
end;

procedure TMainForm.UpdateControls;
const StateNames: array[TSessionState] of string = ('Desconectado', 'Pronto',
  'Executando', 'Pausado', 'Finalizado', 'Interrompido', 'Falhou');
var
  Busy, Manual, Alarm: Boolean; I: Integer; P, H: TMachinePosition; Info: string;
  T: TPrinterTemperatures; HRealStr, BRealStr, HStat: string;
  RouterProfile: TRouterProfile;
  LaserProfile: TLaserProfile;
begin
  if not Session.Connected then begin
    Session.PhysicalHomingAllowed := True;
    if (MachineType.ItemIndex = 0) and
       FindRouterProfile(RouterBrandCombo.Text, RouterModelCombo.Text, RouterProfile) then
      Session.PhysicalHomingAllowed := not RouterProfile.DisablePhysicalHoming;
    if (MachineType.ItemIndex = Ord(mtLaser)) and
       FindLaserProfile(LaserBrandCombo.Text, LaserModelCombo.Text, LaserProfile) then
    begin
      if SameText(LaserProfile.Brand, 'CUSTOM') then
        Session.PhysicalHomingAllowed := LaserHasHoming.Checked
      else Session.PhysicalHomingAllowed := LaserProfile.HasHoming;
    end;
  end;
  UpdateCalibration;
  Busy := (Session.State in [ssRunning, ssPaused]) or Calibration.Active;
  Manual := Session.Connected and Session.ControllerReady and not Busy;
  Alarm := Session.MachineState = msAlarm;
  StateLabel.Caption := StateNames[Session.State];
  if Session.Connected and not Session.ControllerReady then
    StateLabel.Caption := 'Aguardando controladora...';
  if Alarm then StateLabel.Caption := 'Conectada | ALARME (Unlock)';
  if Session.Connected and (Session.MachineState = msConnecting) then
    StateLabel.Caption := 'Aguardando reinicio do GRBL...';
  if Alarm or (Session.State = ssError) then
    StateLabel.DotColor := clSuiteDanger
  else if not Session.Connected then
    StateLabel.DotColor := clSuiteNeutral
  else if not Session.ControllerReady then
    StateLabel.DotColor := clSuiteWarning
  else
    case Session.State of
      ssRunning: StateLabel.DotColor := clSuitePrimary;
      ssPaused, ssStopped: StateLabel.DotColor := clSuiteWarning;
    else
      StateLabel.DotColor := clSuiteSuccess;
    end;
  if Session.Connected then
  begin
    P := Session.Position;
    PositionLabel.Caption := Format('Machine: %s' + LineEnding + 'X %9.3f  Y %9.3f' + LineEnding + 'Z %9.3f',
      [MachineStateToString(Session.MachineState), P.X, P.Y, P.Z], InvariantFS);
    if Session.HomePositionSet then
    begin
      H := Session.HomePosition;
      HomeLabel.Caption := Format('HOME ref: X %.3f' + LineEnding + 'Y %.3f  Z %.3f (G28.1)', [H.X, H.Y, H.Z], InvariantFS);
    end
    else
      HomeLabel.Caption := 'HOME: [Not referenced]';
  end
  else
  begin
    PositionLabel.Caption := 'Position: -';
    HomeLabel.Caption := 'HOME: -';
  end;

  { 3D Printer Temperature Indicator Updates }
  if MachineType.ItemIndex = 2 then
  begin
    T := Session.Temperatures;
    if Session.Connected and T.HasReadings then
    begin
      HRealStr := Format('%.1f C', [T.HotendActual], InvariantFS);
      BRealStr := Format('%.1f C', [T.BedActual], InvariantFS);

      if (T.HotendTarget > 0) or (T.BedTarget > 0) then
        HStat := Format('Target active: Nozzle %.0f C | Bed %.0f C', [T.HotendTarget, T.BedTarget], InvariantFS)
      else
        HStat := 'Heaters Standby / Off';

      LblNozzleTemp.Caption := Format('Real: %s  |  Alvo: %.0f C', [HRealStr, T.HotendTarget], InvariantFS);
      LblBedTemp.Caption := Format('Real: %s  |  Alvo: %.0f C', [BRealStr, T.BedTarget], InvariantFS);
      if ((T.HotendTarget > 0) and (T.HotendActual < T.HotendTarget - 2)) or
         ((T.BedTarget > 0) and (T.BedActual < T.BedTarget - 2)) then begin
        HStat := 'Aquecendo | ' + HStat;
        if Session.State = ssRunning then StateLabel.Caption := 'Aquecendo / executando';
      end;
      LblHeaterStatus.Caption := HStat;

      LblConfigRealTemps.Caption := Format('Live Equipment Readings: Nozzle: %s (Target: %.0f C) | Bed: %s (Target: %.0f C)',
        [HRealStr, T.HotendTarget, BRealStr, T.BedTarget], InvariantFS);
    end
    else
    begin
      LblNozzleTemp.Caption := Format('Real: - C  |  Config: %.0f C', [1.0 * SpConfigHotendTemp.Value], InvariantFS);
      LblBedTemp.Caption := Format('Real: - C  |  Config: %.0f C', [1.0 * SpConfigBedTemp.Value], InvariantFS);
      if Session.Connected and not Session.ControllerReady then
        LblHeaterStatus.Caption := 'Initializing Marlin...'
      else if Session.Connected then
        LblHeaterStatus.Caption := 'Reading temperatures...'
      else
        LblHeaterStatus.Caption := 'Heaters Disconnected';
      LblConfigRealTemps.Caption := 'Live Equipment Readings: [Not connected or no reading yet]';
    end;
  end;

  if Assigned(EquipmentCombo) then
  begin
    EquipmentCombo.Enabled := not Session.Connected and not EquipmentStore.LoadFailed;
    EquipmentName.Enabled := not Busy and not EquipmentStore.LoadFailed;
    BtnSaveEquipment.Enabled := not Busy and not EquipmentStore.LoadFailed and (Trim(EquipmentName.Text) <> '');
    BtnDeleteEquipment.Enabled := not Session.Connected and not EquipmentStore.LoadFailed and
      (EquipmentCombo.ItemIndex >= 0);
    BtnNewEquipment.Enabled := not Session.Connected and not EquipmentStore.LoadFailed;
  end;
  MachineType.Enabled := not Session.Connected;
  ProtocolType.Enabled := not Session.Connected;
  CommunicationMode.Enabled := not Session.Connected;
  HostEdit.Enabled := not Session.Connected;
  PortEdit.Enabled := not Session.Connected;
  DeviceEdit.Enabled := not Session.Connected;
  BaudCombo.Enabled := not Session.Connected;
  if Assigned(LaserBrandCombo) then
  begin
    LaserBrandCombo.Enabled := not Session.Connected;
    LaserModelCombo.Enabled := not Session.Connected;
    SpLaserX.Enabled := not Session.Connected;
    SpLaserY.Enabled := not Session.Connected;
    LaserCustomPanel.Enabled := not Session.Connected;
  end;
  if Assigned(PrinterBrandCombo) then PrinterBrandCombo.Enabled := not Session.Connected;
  if Assigned(PrinterModelCombo) then PrinterModelCombo.Enabled := not Session.Connected;
  if Assigned(RouterBrandCombo) then
  begin
    RouterBrandCombo.Enabled := not Session.Connected;
    RouterModelCombo.Enabled := not Session.Connected;
    SpRouterX.Enabled := not Session.Connected;
    SpRouterY.Enabled := not Session.Connected;
    SpRouterZ.Enabled := not Session.Connected;
  end;

  if Session.Connected then
  begin
    BtnConnect.Caption := 'Disconnect';
    BtnConnect.SetLook(sbsSoft, clSuiteDanger, sikPower);
  end
  else
  begin
    BtnConnect.Caption := 'Connect Device';
    BtnConnect.SetLook(sbsSolid, clSuitePrimary, sikPlug);
  end;
  BtnConnect.Enabled := not Busy;
  BtnOpen.Enabled := not Busy;
  BtnFraming.Enabled := Session.Connected and Session.ControllerReady and not Busy and not Alarm and (Session.Count > 0);
  BtnZeroAssist.Enabled := (Session.Count > 0) and not Busy;
  BtnStart.Enabled := Session.Connected and Session.ControllerReady and not Busy and not Alarm and (Session.Count > 0) and
    (Report.Errors = 0);
  BtnPause.Enabled := Session.State = ssRunning;
  BtnResume.Enabled := Session.State = ssPaused;
  BtnOutline.Enabled := Session.Connected and Session.ControllerReady and not Busy and
    (Session.MachineState = msIdle) and (Session.Count > 0) and
    (MachineType.ItemIndex = Ord(mtLaser));
  BtnStop.Enabled := Session.Connected;
  BtnHome.Enabled := Manual and not Alarm and
    (Session.PhysicalHomingAllowed or Session.HomePositionSet);
  BtnSetHome.Visible := MachineType.ItemIndex <> 2;
  BtnSetHome.Enabled := Manual and not Alarm and (MachineType.ItemIndex <> 2);
  BtnPhysicalHome.Hint := 'Homing fisico por sensores de fim de curso.';
  if not Session.PhysicalHomingAllowed then
    BtnPhysicalHome.Hint := 'Este perfil nao possui homing. Defina a origem manualmente.';
  BtnPhysicalHome.Enabled := Session.PhysicalHomingAllowed and Manual;
  BtnGoTo.Enabled := Manual and not Alarm and (MachineType.ItemIndex = 2);
  BtnZero.Visible := MachineType.ItemIndex <> 2;
  BtnZero.Enabled := Manual and not Alarm and (MachineType.ItemIndex <> 2);
  BtnStatus.Enabled := Session.Connected;
  BtnUnlock.Enabled := Manual;
  if Alarm then
    BtnUnlock.Hint := 'Controladora reconhecida em alarme. Verifique a causa e use Unlock ($X) para desbloquear.'
  else
    BtnUnlock.Hint := 'Unlock machine from alarm state ($X in GRBL / M999 in Marlin).';
  BtnSend.Enabled := Manual;
  EditCommand.Enabled := Manual;
  StepSize.Enabled := Manual and not Alarm;
  FeedRate.Enabled := Manual and not Alarm;
  for I := 0 to 5 do JogButtons[I].Enabled := Manual and not Alarm and Session.SupportsAxis(TAxis(I div 2));
  Progress.Max := Session.Count;
  if Progress.Max = 0 then Progress.Max := 1;
  Progress.Position := Session.Completed;
  ProgressLabel.Caption := Format('%d / %d confirmados (%.0f%%)',
    [Session.Completed, Session.Count, 100.0*Session.Completed/Max(1,Session.Count)], InvariantFS);
  if Session.Connected and (MachineType.ItemIndex=Ord(mtPrinter3D)) then begin
    if Session.RequestedFeed>=0 then ProgressLabel.Caption:=ProgressLabel.Caption+
      Format(' | Avanco sol.: %.1f mm/s',[Session.RequestedFeed/60],InvariantFS);
    if Session.RequestedFan>=0 then ProgressLabel.Caption:=ProgressLabel.Caption+
      Format(' | Vent. 0 sol.: %.0f%%',[Session.RequestedFan],InvariantFS);
    if (Session.State=ssRunning) and (StateLabel.Caption='Executando') and Session.WaitingForReply then
      StateLabel.Caption:='Executando | aguardando resposta';
  end;

  { Program and Work Area Info }
  if Session.Count > 0 then
  begin
    FileLabel.Caption := ExtractFileName(Session.FileName);
    FileLabel.Hint := Session.FileName;
    if Session.Bounds.HasMotion then
      Info := Format('Bounds: %.2f x %.2f mm | X: %.2f -> %.2f mm | Y: %.2f -> %.2f mm',
        [BoundsWidth(Session.Bounds), BoundsHeight(Session.Bounds),
         Session.Bounds.MinX, Session.Bounds.MaxX,
         Session.Bounds.MinY, Session.Bounds.MaxY], InvariantFS)
    else
      Info := 'Bounds: non-dimensional motion path';

    if MachineType.ItemIndex = 1 then { CNC Laser }
      Info := Info + ' | ' + LaserSummaryString(Session.LaserSettings);

    ProgramInfoLabel.Caption := Info;
    ProgramInfoLabel.Hint := Info;
  end
  else
  begin
    FileLabel.Caption := 'No file opened';
    FileLabel.Hint := '';
    ProgramInfoLabel.Caption := 'No program loaded';
    ProgramInfoLabel.Hint := '';
  end;

  Timer.Enabled := Session.Connected;
end;

{ Dialogo do "Go To Position": X/Y/Z absolutos, limitados ao curso do perfil. }
function TMainForm.AskTargetPosition(var AX, AY, AZ: Double): Boolean;
var
  Dlg: TForm;
  Edits: array[0..2] of TFloatSpinEdit;
  BtnOK, BtnCancel: TButton;
  Travel: array[0..2] of Double;
  Values: array[0..2] of Double;
  I: Integer;
  L: TLabel;
const
  Names: array[0..2] of string = ('X (mm)', 'Y (mm)', 'Z (mm)');
begin
  Result := False;
  Travel[0] := Session.EnvelopeX;
  Travel[1] := Session.EnvelopeY;
  Travel[2] := Session.EnvelopeZ;
  Values[0] := AX; Values[1] := AY; Values[2] := AZ;
  Dlg := TForm.CreateNew(nil);
  try
    Dlg.Caption := 'Go To Position';
    Dlg.BorderStyle := bsDialog;
    Dlg.Position := poOwnerFormCenter;
    Dlg.Font.Assign(Font);
    Dlg.Color := clSuiteSurface;
    Dlg.SetBounds(0, 0, 300, 210);
    for I := 0 to 2 do
    begin
      L := TLabel.Create(Dlg);
      L.Parent := Dlg;
      L.Caption := Names[I];
      L.SetBounds(20, 22 + I * 40, 70, 24);
      Edits[I] := TFloatSpinEdit.Create(Dlg);
      Edits[I].Parent := Dlg;
      Edits[I].SetBounds(100, 18 + I * 40, 170, 28);
      Edits[I].DecimalPlaces := 2;
      Edits[I].Increment := 1;
      Edits[I].MinValue := 0;
      if Travel[I] > 0 then Edits[I].MaxValue := Travel[I] else Edits[I].MaxValue := 1000;
      Edits[I].Value := EnsureRange(Values[I], Edits[I].MinValue, Edits[I].MaxValue);
      if Travel[I] > 0 then
        Edits[I].Hint := Format('0 to %.0f mm (machine travel)', [Travel[I]], InvariantFS);
      Edits[I].ShowHint := True;
    end;
    BtnOK := TButton.Create(Dlg);
    BtnOK.Parent := Dlg;
    BtnOK.Caption := 'Move';
    BtnOK.Default := True;
    BtnOK.ModalResult := mrOK;
    BtnOK.SetBounds(100, 140, 82, 32);
    BtnCancel := TButton.Create(Dlg);
    BtnCancel.Parent := Dlg;
    BtnCancel.Caption := 'Cancel';
    BtnCancel.Cancel := True;
    BtnCancel.ModalResult := mrCancel;
    BtnCancel.SetBounds(188, 140, 82, 32);
    if Dlg.ShowModal = mrOK then
    begin
      AX := Edits[0].Value;
      AY := Edits[1].Value;
      AZ := Edits[2].Value;
      Result := True;
    end;
  finally
    Dlg.Free;
  end;
end;

procedure TMainForm.UpdateMachineTypeLayout;
begin
  { Barra de acoes: o enquadramento (framing) so existe no laser }
  BtnFraming.Visible := MachineType.ItemIndex = 1;
  BtnZeroAssist.Visible := MachineType.ItemIndex = Ord(mtRouter);
  BtnOutline.Visible := MachineType.ItemIndex = Ord(mtLaser);
  LaserContainer.Visible := MachineType.ItemIndex = 1;
  GbLaserProfile.Visible := MachineType.ItemIndex = 1;
  GbPrinterProfile.Visible := MachineType.ItemIndex = 2;
  GbRouterProfile.Visible := MachineType.ItemIndex = 0;
  GbResinProfile.Visible := MachineType.ItemIndex = Ord(mtResin3D);
  GbPrinterTemps.Visible := MachineType.ItemIndex = 2;
  GbSideTemperatures.Visible := MachineType.ItemIndex = 2;

  if MachineType.ItemIndex = 2 then { 3D Printer }
  begin
    PrinterModelChanged(nil);
    BtnSetHome.Visible := False;
    BtnZero.Visible := False;
    BtnHome.SetBounds(SIDE_X, ROW1_Y, COL_W, ROW_H);
    BtnGoTo.SetBounds(COL2_X, ROW1_Y, COL_W, ROW_H);
    BtnGoTo.Visible := True;
    BtnPhysicalHome.SetBounds(SIDE_X, ROW2_Y, COL_W * 2 + 6, ROW_H);
    HomeLabel.Visible := False;
    DroPanel.Height := 68;
  end
  else { CNC Router / CNC Laser }
  begin
    BtnGoTo.Visible := False;
    BtnHome.SetBounds(SIDE_X, ROW1_Y, COL_W, ROW_H);
    BtnSetHome.SetBounds(COL2_X, ROW1_Y, COL_W, ROW_H);
    BtnSetHome.Visible := True;
    BtnPhysicalHome.SetBounds(SIDE_X, ROW2_Y, COL_W, ROW_H);
    BtnZero.SetBounds(COL2_X, ROW2_Y, COL_W, ROW_H);
    BtnZero.Visible := True;
    HomeLabel.Visible := True;
    DroPanel.Height := 104;
  end;
  GbSideTemperatures.Top := DroPanel.Top + DroPanel.Height + 10;
  BtnStatus.SetBounds(SIDE_X, ROW3_Y, COL_W, ROW_H);
  BtnUnlock.SetBounds(COL2_X, ROW3_Y, COL_W, ROW_H);
  LayoutActions;
end;

procedure TMainForm.SelectionChanged(Sender: TObject);
var
  SavedBaud: string;
begin
  if Assigned(Accessories) then Accessories.Suspend;
  SavedBaud := Trim(BaudCombo.Text);
  BaudCombo.Items.BeginUpdate;
  try
    BaudCombo.Items.Clear;
    case MachineType.ItemIndex of
      0: { CNC Router }
      begin
        BtnOpen.Hint := 'Open CNC program (.nc, .tap, .cnc, .ngc, .gcode) - Ctrl+O';
        if Sender = MachineType then ProtocolType.ItemIndex := 0;
        { Standard CNC Router baud rates (GRBL) }
        BaudCombo.Items.Add('115200'); { Standard for GRBL 1.1 / 3018-PRO }
        BaudCombo.Items.Add('250000'); { High-speed 32-bit controllers }
        BaudCombo.Items.Add('57600');
        BaudCombo.Items.Add('38400');
        BaudCombo.Items.Add('19200');
        BaudCombo.Items.Add('9600');   { Legacy GRBL 0.8/0.9 }
        if (SavedBaud <> '') and (BaudCombo.Items.IndexOf(SavedBaud) >= 0) then
          BaudCombo.Text := SavedBaud
        else
          BaudCombo.Text := '115200';
        { Curso e baud vem do perfil de marca/modelo selecionado. }
        RouterModelChanged(nil);
      end;
      1: { CNC Laser }
      begin
        BtnOpen.Hint := 'Open CNC / Laser program (.nc, .tap, .cnc, .ngc, .gcode) - Ctrl+O';
        if Sender = MachineType then ProtocolType.ItemIndex := 0;
        { Standard CNC Laser baud rates (GRBL Laser Mode) }
        BaudCombo.Items.Add('115200'); { Standard for GRBL 1.1f Laser Mode (LaserGRBL/LightBurn) }
        BaudCombo.Items.Add('230400'); { Standard for 32-bit laser engravers (Sculpfun, Atomstack, xTool) }
        BaudCombo.Items.Add('250000'); { High-speed 32-bit boards }
        BaudCombo.Items.Add('57600');
        BaudCombo.Items.Add('38400');
        BaudCombo.Items.Add('19200');
        BaudCombo.Items.Add('9600');   { Legacy diode lasers }
        if (SavedBaud <> '') and (BaudCombo.Items.IndexOf(SavedBaud) >= 0) then
          BaudCombo.Text := SavedBaud
        else
          BaudCombo.Text := '115200';
        LaserModelChanged(nil);
      end;
      2: { 3D Printer }
      begin
        BtnOpen.Hint := 'Open 3D printer G-code (.gcode, .gco, .nc, .ngc) - Ctrl+O';
        if Sender = MachineType then ProtocolType.ItemIndex := 1;
        { Standard 3D Printer baud rates (Marlin) }
        BaudCombo.Items.Add('115200'); { Creality, Prusa, Elegoo }
        BaudCombo.Items.Add('250000'); { Anycubic, Artillery, RAMPS }
        BaudCombo.Items.Add('57600');
        BaudCombo.Items.Add('38400');
        BaudCombo.Items.Add('19200');
        BaudCombo.Items.Add('9600');
        PrinterModelChanged(nil);
      end;
      3: { Resin 3D Printer (MSLA) }
      begin
        BtnOpen.Hint := 'Open resin job package (.zip with PNG layers + run.gcode) - Ctrl+O';
        BaudCombo.Items.Add('115200');
        ResinModelChanged(nil);
      end;
    end;
  finally
    BaudCombo.Items.EndUpdate;
  end;
  UpdateMachineTypeLayout;
  UpdateControls;
end;

procedure TMainForm.CommunicationChanged(Sender: TObject);
begin
  SerialPanel.Visible := CommunicationMode.ItemIndex = 0;
  TCPPanel.Visible := CommunicationMode.ItemIndex = 1;
  if SerialPanel.Visible and Assigned(SerialDeviceList) then
    RefreshSerialPorts;
end;

procedure TMainForm.ConnectClick(Sender: TObject);
var Endpoint: string; Baud, PortNumber: Integer; Simulator: TSimulatorTransport; Printer:TPrinterProfile;
begin
  if not Session.Connected and (MachineType.ItemIndex = Ord(mtResin3D)) then
  begin
    Log('Impressora de resina (MSLA): nao ha conexao serial. Abra o pacote .zip, confira e copie para o pendrive, ' +
      'ou use "Send over Wi-Fi" na aba Config para mandar o arquivo nativo da impressora pela rede.');
    Exit;
  end;
  if not Session.Connected and (MachineType.ItemIndex=Ord(mtPrinter3D)) and
    (CommunicationMode.ItemIndex<>2) and
    FindPrinterProfile(PrinterBrandCombo.Text,PrinterModelCombo.Text,Printer) and Printer.CatalogOnly then begin
    Log('Catalogo dimensional: conexao direta ainda nao integrada. Use '+Printer.Workflow+'.');
    Exit;
  end;
  if Assigned(Accessories) then Accessories.Suspend;
  if not Session.Connected and (CommunicationMode.ItemIndex = 2) then begin
    Simulator := TSimulatorTransport.Create;
    Simulator.DeferredReplies := True;
    if Session.ConnectTransport(TMachineType(MachineType.ItemIndex), TProtocolKind(ProtocolType.ItemIndex), Simulator, Simulator) then
      Log('Simulador local conectado. Os movimentos sao estimados e nao acionam equipamentos.');
    UpdateControls; Exit;
  end;
  if Session.Connected then begin
    Session.Disconnect;
    Log('Device disconnected.');
  end else begin
    Baud := 115200;
    if CommunicationMode.ItemIndex = 0 then begin
      Endpoint := Trim(DeviceEdit.Text);
      if (Endpoint = '') or (Pos(':', Endpoint) > 0) then begin
        Log('No serial port selected. Connect device and select port.'); Exit;
      end;
      if not TryStrToInt(Trim(BaudCombo.Text), Baud) or (Baud <= 0) then begin
        Log('Please enter a valid positive baud rate.'); Exit;
      end;
    end else begin
      if (Trim(HostEdit.Text) = '') or (Pos(':', HostEdit.Text) > 0) then begin
        Log('Enter device IPv4 address in IP field.'); Exit;
      end;
      if not TryStrToInt(Trim(PortEdit.Text), PortNumber) or
         (PortNumber < 1) or (PortNumber > 65535) then begin
        Log('TCP port must be between 1 and 65535.'); Exit;
      end;
      Endpoint := Trim(HostEdit.Text) + ':' + IntToStr(PortNumber);
    end;
    try
      SyncLaserSettingsFromUI;
      if CommunicationMode.ItemIndex = 0 then
        Log(Format('Connecting to %s at %d baud (8N1) | Machine: %s | Protocol: %s ...',
          [Endpoint, Baud, MachineType.Text, ProtocolType.Text]))
      else
        Log(Format('Connecting to %s over TCP | Machine: %s | Protocol: %s ...',
          [Endpoint, MachineType.Text, ProtocolType.Text]));
      if (MachineType.ItemIndex = 2) and (ProtocolType.ItemIndex <> 1) then
        Log('Warning: 3D Printer selected with GRBL protocol. Creality/Prusa/Anycubic printers run Marlin.');
      if (MachineType.ItemIndex <> 2) and (ProtocolType.ItemIndex = 1) then
        Log('Warning: CNC machine selected with Marlin protocol. Printer handshake and temperatures only run for 3D Printer.');
      if Session.Connect(TMachineType(MachineType.ItemIndex),
        TProtocolKind(ProtocolType.ItemIndex), Endpoint, Baud) then
      begin
        Log('Connected: ' + MachineType.Text + ' / ' + ProtocolType.Text + ' at ' + Endpoint);
        if (MachineType.ItemIndex = 2) and (ProtocolType.ItemIndex = 1) then
          Log('Marlin conectado. Aguardando inicializacao da controladora antes do handshake M115/M105...')
        else if ProtocolType.ItemIndex = 0 then
          Log('Porta aberta. Aguardando resposta GRBL; consulta de estado (?) sem movimento.');
      end
      else
      begin
        Log('Failed to connect to ' + Endpoint + ': ' + Session.LastError);
        if CommunicationMode.ItemIndex = 0 then
          Log('Tip: close other programs that use the port, check Device Manager for the COM number, then click the COM list to refresh it.');
      end;
    except
      on E: Exception do Log('Connection failure: ' + E.Message);
    end;
  end;
  UpdateControls;
end;

procedure TMainForm.OpenClick(Sender: TObject);
var D: TOpenDialog;
begin
  D := TOpenDialog.Create(Self);
  try
    D.Title := 'Open Program';
    if MachineType.ItemIndex = Ord(mtResin3D) then begin
      D.Title := 'Open Resin Job';
      D.Filter := 'Resin job package|*.zip|All files|*.*';
    end else if MachineType.ItemIndex = 2 then begin
      D.Title := 'Open 3D Printer G-code';
      D.Filter := 'G-code files|*.gcode;*.gco;*.nc;*.ngc|All files|*.*';
    end else begin
      D.Title := 'Open CNC / Laser Program';
      D.Filter := 'CNC programs|*.nc;*.tap;*.cnc;*.ngc;*.gcode|All files|*.*';
    end;
    D.Options := [ofFileMustExist, ofEnableSizing];
    if not D.Execute then Exit;
    OpenProgramFile(D.FileName);
  finally
    D.Free;
    UpdateControls;
  end;
end;

procedure TMainForm.LoadProgram(const AFileName: string);
var OldCursor: TCursor;
begin
  OldCursor := Screen.Cursor;
  Screen.Cursor := crHourGlass;   { um arquivo grande leva alguns segundos }
  try try
    Session.LoadFile(AFileName);
    ShowProgram(0);
    Envelope.RequireSpindleForCut := MachineType.ItemIndex <> Ord(mtPrinter3D);
    AnalyzeProgram;
    ProgramMemo.SelStart := 0;
    SearchEdit.Clear;
    ProgramRangeNote;
    Pages.ActivePage := PreviewTab;
    FileLabel.Caption := ExtractFileName(Session.FileName);
    FileLabel.Hint := Session.FileName;
    Pages.ActivePage := ProgramTab;
    Log('Program loaded: ' + Session.FileName);
    if Session.Bounds.HasMotion then
      Log(Format('Workpiece dimensions: %.2f x %.2f mm (X: %.2f..%.2f, Y: %.2f..%.2f)',
        [BoundsWidth(Session.Bounds), BoundsHeight(Session.Bounds),
         Session.Bounds.MinX, Session.Bounds.MaxX,
         Session.Bounds.MinY, Session.Bounds.MaxY], InvariantFS));
  except
    on E: Exception do begin
      Screen.Cursor := OldCursor;
      MessageDlg('Could not open file', E.Message, mtError, [mbOK], 0);
    end;
  end;
  finally Screen.Cursor := OldCursor; end;
  UpdateControls;
end;

{ Abre um programa vindo da suite (LaserArt / LaserPCB via --file).
  O cabecalho define a maquina:
  - "; <Ferramenta> -> MultiCNC (CNC Router)" (RouterPCB, MakeRouter, furacao do
    LaserPCB) -> CNC Router. Se houver as linhas "; MS-..." do contrato
    (docs/CONTRATO_GCODE.md), o log mostra o ponto de zero, o material e a caixa;
  - "; LaserPCB -> MultiCNC (CNC Router)": furacao do LaserPCB -> CNC Router;
  - "; LaserArt" ou "; LaserPCB": laser. A potencia (S) e as passadas ja
    estao no G-code, entao Pass count = 1 e override de velocidade desligado;
  - "; MultiSlicer -> MultiCNC (Impressora 3D)" ou "; MS-MACHINE: printer3d":
    impressora 3D (Marlin). O log mostra impressora, material, temperaturas,
    tempo e filamento, e avisa se a caixa das pecas nao cabe no volume do
    equipamento selecionado.
  Nada e enviado a maquina: o usuario conecta e inicia normalmente. }
procedure TMainForm.OpenProgramFile(const AFileName: string);
type
  TSuiteOrigin = (soNone, soLaser, soRouter, soPrinter);
var
  SL: TStringList;
  I: Integer;
  Origin: TSuiteOrigin;
  HasContract: Boolean;
  H: TSuiteGCodeHeader;
  HB: TSuiteBounds;
  Blk: TBlockPlacement;
  DD, DA: Double;
  DMsg: string;
begin
  HasContract := False;
  if (AFileName = '') or not FileExists(AFileName) then Exit;
  if IsResinPackage(AFileName) then
  begin
    OpenResinJob(AFileName);
    Exit;
  end;
  { acima do limite: LoadProgram recusa e avisa, sem ler o arquivo todo aqui }
  if FileSizeUtf8(AFileName) > MULTICNC_MAX_PROGRAM_BYTES then
  begin
    LoadProgram(AFileName);
    Exit;
  end;
  Origin := soNone;
  SL := TStringList.Create;
  try
    try
      SL.LoadFromFile(AFileName);
      HasContract := SuiteParseHeader(SL, H, HB);
      if HasContract and SameText(H.Machine, 'printer3d') then Origin := soPrinter
      else
      for I := 0 to Min(SL.Count, 40) - 1 do
        if (Pos(';', SL[I]) = 1) and (Pos(' -> MultiCNC (Impressora 3D)', SL[I]) > 0) then
        begin
          Origin := soPrinter;
          Break;
        end
        else if (Pos(';', SL[I]) = 1) and (Pos(' -> MultiCNC (CNC Router)', SL[I]) > 0) then
        begin
          Origin := soRouter;
          Break;
        end
        else if (Pos('; LaserArt', SL[I]) = 1) or (Pos('; LaserPCB', SL[I]) = 1) then
        begin
          Origin := soLaser;
          Break;
        end;
    except
      Origin := soNone;
    end;
  finally
    SL.Free;
  end;
  if (Origin = soPrinter) and not Session.Connected then
  begin
    if MachineType.ItemIndex <> Ord(mtPrinter3D) then
    begin
      MachineType.ItemIndex := Ord(mtPrinter3D);
      SelectionChanged(MachineType);   { seleciona Marlin e os baud de impressora }
    end;
    Log(Format('Programa do %s: maquina Impressora 3D.', [IfThen(H.Origin <> '', H.Origin, 'fatiador')]));
  end;
  FContractBounds.Valid := False;
  if Origin = soPrinter then
  begin
    if (H.Printer <> '') or (H.Material <> '') then
      Log(Format('Impressora: %s | Material: %s', [IfThen(H.Printer <> '', H.Printer, '-'),
        IfThen(H.Material <> '', H.Material, '-')]));
    if H.HotendTemp > 0 then
      Log(Format('Temperaturas: bico %.0f C (1a camada %.0f C), mesa %.0f C (1a camada %.0f C).',
        [H.HotendTemp, H.FirstHotendTemp, H.BedTemp, H.FirstBedTemp], InvariantFS));
    if H.PrintSeconds > 0 then
      Log(Format('Tempo estimado %d h %.2d min, %.0f camadas, filamento %.2f m / %.1f g.',
        [Trunc(H.PrintSeconds / 3600), Trunc(H.PrintSeconds / 60) mod 60, H.Layers, H.FilamentM, H.FilamentG],
        InvariantFS));
    if HB.Valid then
    begin
      Log(Format('Caixa das pecas: X %.1f..%.1f  Y %.1f..%.1f  Z ate %.1f mm.',
        [HB.X0, HB.X1, HB.Y0, HB.Y1, HB.Z1], InvariantFS));
      { volume do equipamento selecionado (perfil de marca/modelo ou cadastro) }
      if ((Session.EnvelopeX > 0) and ((HB.X0 < -0.01) or (HB.X1 > Session.EnvelopeX + 0.01))) or
         ((Session.EnvelopeY > 0) and ((HB.Y0 < -0.01) or (HB.Y1 > Session.EnvelopeY + 0.01))) or
         ((Session.EnvelopeZ > 0) and (HB.Z1 > Session.EnvelopeZ + 0.01)) then
        Log(Format('ATENCAO: as pecas nao cabem no volume do equipamento (%.0f x %.0f x %.0f mm). ' +
          'Confira a impressora selecionada ou refaca o fatiamento no MultiSlicer.',
          [Session.EnvelopeX, Session.EnvelopeY, Session.EnvelopeZ], InvariantFS))
      else if Session.EnvelopeX > 0 then
        Log(Format('Cabe no volume do equipamento (%.0f x %.0f x %.0f mm).',
          [Session.EnvelopeX, Session.EnvelopeY, Session.EnvelopeZ], InvariantFS));
    end;
  end;
  if (Origin in [soLaser, soRouter]) and not Session.Connected then
  begin
    if Origin = soRouter then
    begin
      if MachineType.ItemIndex <> 0 then
      begin
        MachineType.ItemIndex := 0;
        SelectionChanged(MachineType);
      end;
      if HasContract then
      begin
        FContractHeader := H;
        FContractBounds := HB;
        Log(Format('Programa do %s: maquina CNC Router. Zero XY=%s Z=%s (%s).',
          [H.Origin, H.DatumXY, H.DatumZ,
           IfThen(H.DatumZ = 'TABLE', 'Z na mesa', 'Z no topo do material')], InvariantFS));
        if H.ZeroText <> '' then
          Log('Zero da peca: ' + H.ZeroText);
        if (H.StageIndex > 0) or (H.ToolName <> '') then
          Log(Format('Etapa %d/%d (%s) | Ferramenta T%d "%s" (D=%.2f mm).',
            [Max(1, H.StageIndex), Max(1, H.StageCount), IfThen(H.StageName <> '', H.StageName, '-'),
             Max(1, H.ToolNumber), H.ToolName, H.ToolDiameter], InvariantFS));
        if (FLastToolNumber > 0) and (H.ToolName <> '') and
           ((H.ToolNumber <> FLastToolNumber) or (H.ToolName <> FLastToolName) or
            (Abs(H.ToolDiameter - FLastToolDiameter) > 0.01)) then
          Log(Format('ATENCAO: Troque a ferramenta para T%d "%s" (D=%.2f mm) antes de iniciar.',
            [Max(1, H.ToolNumber), H.ToolName, H.ToolDiameter], InvariantFS));
        if H.ToolName <> '' then
        begin
          FLastToolNumber := Max(1, H.ToolNumber);
          FLastToolName := H.ToolName;
          FLastToolDiameter := H.ToolDiameter;
        end;
        if (H.StockW > 0) and (H.StockH > 0) then
          Log(Format('Material %.1f x %.1f x %.1f mm. Leve a fresa ao ponto de zero, use Zero Workpiece e confira com Frame (Test).',
            [H.StockW, H.StockH, H.StockT], InvariantFS));
        if HB.Valid then
          Log(Format('Caixa do trabalho (com a fresa): X %.1f..%.1f  Y %.1f..%.1f  Z %.1f..%.1f mm.',
            [HB.X0, HB.X1, HB.Y0, HB.Y1, HB.Z0, HB.Z1], InvariantFS));
        if H.StockT > 0 then
        begin
          SL := TStringList.Create;
          try
            SL.LoadFromFile(AFileName);
            Blk := BlockPlacement(SL);
            if CheckCutDepth(Blk, Blk.Thickness, MIN_DEPTH_CLEARANCE, DD, DA, DMsg) then Log(DMsg)
            else Log('ATENCAO: ' + DMsg + ' O inicio fica bloqueado.');
          finally
            SL.Free;
          end;
        end;
      end
      else
        Log('Programa de PCB (RouterPCB/LaserPCB): maquina CNC Router. Zere X/Y no canto da placa e Z na superficie do cobre.');
    end
    else
    begin
      if MachineType.ItemIndex <> 1 then
      begin
        MachineType.ItemIndex := 1;
        SelectionChanged(MachineType);
      end;
      SpCutPasses.Value := 1;
      ChkOverrideSpeed.Checked := False;
      SyncLaserSettingsFromUI;
      Log('Arquivo de laser: maquina CNC Laser, Pass count = 1, override desligado (S e passadas vem do arquivo).');
    end;
  end;
  LoadProgram(AFileName);
end;

procedure TMainForm.OpenFile(const AFileName: string);
begin
 if Session.State in [ssRunning,ssPaused] then raise Exception.Create('Pare o programa antes de abrir outro arquivo.');
 OpenProgramFile(AFileName);
end;

{ A analise usa a mesa da maquina escolhida. Router e laser: zero na peca. }
procedure TMainForm.ApplyMachineEnvelope;
var Z: Double; Kind: TMachineType;
begin
  if (Preview = nil) or (Session.State in [ssRunning, ssPaused]) then Exit;
  if (Session.EnvelopeX <= 0) or (Session.EnvelopeY <= 0) then Exit;
  Kind := TMachineType(EnsureRange(MachineType.ItemIndex, 0, Ord(High(TMachineType))));
  Z := Session.EnvelopeZ;
  if Z <= 0 then Z := 100;
  Envelope := DefaultEnvelope(Session.EnvelopeX, Session.EnvelopeY, Z);
  if Kind = mtPrinter3D then
  begin
    { volume da mesa e deslocamentos de ate 300 mm/s, nao os de router }
    Envelope.MaxFeed := 18000;
    Envelope.RapidFeed := 18000;
    Envelope.Acceleration := 1000;
    Envelope.RequireSpindleForCut := False;
  end
  else
    Envelope.PartZero := Kind in [mtRouter, mtLaser];
  if Session.Count > 0 then AnalyzeProgram else Preview.SetProgram(Trace, Envelope);
end;

procedure TMainForm.SetAnalysisEnvelope(const Value: TMachineEnvelope);
begin
  if Session.State in [ssRunning, ssPaused] then
    raise Exception.Create('Pare a simulacao antes de alterar os limites.');
  ValidateEnvelope(Value);
  Envelope := Value; AnalyzeProgram; UpdateControls;
end;

procedure TMainForm.AnalyzeProgram;
var W: TStringList;
begin
  if Session.Count = 0 then begin Preview.SetProgram(Trace, Envelope); Exit; end;
  W := TStringList.Create;
  try
    Report := TGCodeAnalyzer.Analyze(Session.ProgramLines, Envelope, W, Trace);
    AnalysisWarnings.Lines.Assign(W);
    AnalysisLabel.Caption := Format('%d movimentos | %d arcos | %d erros | %d avisos',
      [Report.Motions, Report.Arcs, Report.Errors, W.Count]) + LineEnding +
      Format('Corte: %.1f mm | Rapido: %.1f mm | Tempo estimado: %s',
      [Report.CutLength, Report.RapidLength, FormatDuration(Report.EstimatedSeconds)]) + LineEnding +
      Format('Trajetoria: X %.2f..%.2f | Y %.2f..%.2f | Z %.2f..%.2f mm',
      [Report.MinX, Report.MaxX, Report.MinY, Report.MaxY, Report.MinZ, Report.MaxZ]) + LineEnding +
      Format('Limites: X %.1f..%.1f | Y %.1f..%.1f | Z %.1f..%.1f mm',
      [Envelope.MinX, Envelope.MaxX, Envelope.MinY, Envelope.MaxY, Envelope.MinZ, Envelope.MaxZ]) + LineEnding +
      'Origem de trabalho assumida: X0 Y0 Z0. Tempo e trajetoria sao estimativas.';
    if Report.Incomplete and not Report.LimitReached then AnalysisWarnings.Lines.Insert(0,
      'Analise parcial: coordenadas de maquina, homing ou probe dependem do controlador.');
    if Trace.Truncated then AnalysisWarnings.Lines.Add(Format(
      'Programa grande: o desenho mostra 1 de cada %d movimentos. Limites, erros e Outline usam o programa inteiro.', [Trace.Stride]));
    AnalysisWarnings.Visible := AnalysisWarnings.Lines.Count > 0;
    Preview.SetProgram(Trace, Envelope);
    if Report.Errors > 0 then
      Status.SimpleText := 'Erros na analise: confira a aba Trajetoria e analise antes de simular.'
    else if Report.Incomplete then Status.SimpleText := 'Analise parcial. Confira os avisos.'
    else Status.SimpleText := 'Analise concluida. Revise limites, trajetoria e avisos antes de simular.';
  finally W.Free; end;
end;

procedure TMainForm.PlaneChanged(Sender: TObject);
begin Preview.Plane := TPreviewPlane(PlaneChoice.ItemIndex); end;

procedure TMainForm.AnalysisSettingsClick(Sender: TObject);
const Names: array[0..9] of string = ('X minimo (mm)', 'X maximo (mm)', 'Y minimo (mm)',
  'Y maximo (mm)', 'Z minimo (mm)', 'Z maximo (mm)', 'Avanco maximo (mm/min)',
  'Avanco rapido (mm/min)', 'Aceleracao XY (mm/s2)', 'Aceleracao Z (mm/s2)');
var D: TForm; Edits: array[0..9] of TFloatSpinEdit; Values: array[0..9] of Double;
  I: Integer; L: TLabel; B: TButton; E: TMachineEnvelope;
begin
  D := TForm.CreateNew(Self);
  try
    D.Caption := 'Limites para analise e simulacao'; D.Position := poOwnerFormCenter;
    D.SetBounds(0, 0, 430, 500); D.BorderStyle := bsDialog;
    Values[0] := Envelope.MinX; Values[1] := Envelope.MaxX;
    Values[2] := Envelope.MinY; Values[3] := Envelope.MaxY;
    Values[4] := Envelope.MinZ; Values[5] := Envelope.MaxZ;
    Values[6] := Envelope.MaxFeed; Values[7] := Envelope.RapidFeed;
    Values[8] := Envelope.Acceleration; Values[9] := Envelope.AccelerationZ;
    for I := 0 to 9 do begin
      L := TLabel.Create(D); L.Parent := D; L.SetBounds(12, 14 + I * 38, 225, 25); L.Caption := Names[I];
      Edits[I] := TFloatSpinEdit.Create(D); Edits[I].Parent := D;
      Edits[I].SetBounds(244, 10 + I * 38, 170, 30); Edits[I].MinValue := -1000000;
      Edits[I].MaxValue := 1000000; Edits[I].DecimalPlaces := 3; Edits[I].Value := Values[I];
    end;
    L := TLabel.Create(D); L.Parent := D; L.SetBounds(12, 396, 402, 32);
    L.Caption := 'Informe limites no sistema de coordenadas do programa.';
    B := TButton.Create(D); B.Parent := D; B.SetBounds(190, 442, 105, 32);
    B.Caption := 'Aplicar'; B.ModalResult := mrOK; B.Default := True;
    B := TButton.Create(D); B.Parent := D; B.SetBounds(309, 442, 105, 32);
    B.Caption := 'Cancelar'; B.ModalResult := mrCancel; B.Cancel := True;
    if D.ShowModal <> mrOK then Exit;
    E := Envelope; E.MinX := Edits[0].Value; E.MaxX := Edits[1].Value;
    E.MinY := Edits[2].Value; E.MaxY := Edits[3].Value;
    E.MinZ := Edits[4].Value; E.MaxZ := Edits[5].Value;
    E.MaxFeed := Edits[6].Value; E.RapidFeed := Edits[7].Value;
    E.Acceleration := Edits[8].Value; E.AccelerationZ := Edits[9].Value;
    try SetAnalysisEnvelope(E);
    except on Ex: Exception do MessageDlg('Limites invalidos', Ex.Message, mtError, [mbOK], 0); end;
  finally D.Free; end;
end;

procedure TMainForm.ExportAnalysisClick(Sender: TObject);
var D: TSaveDialog; Lines: TStringList;
begin
  D := TSaveDialog.Create(Self); Lines := TStringList.Create;
  try
    D.Filter := 'Relatorio de texto|*.txt'; D.DefaultExt := 'txt';
    D.FileName := ChangeFileExt(ExtractFileName(Session.FileName), '-analise.txt');
    D.Options := [ofOverwritePrompt, ofPathMustExist, ofEnableSizing];
    if not D.Execute then Exit;
    Lines.Add('MultiCNC - Analise de G-code'); Lines.Add('Arquivo: ' + Session.FileName);
    Lines.Add(AnalysisLabel.Caption); Lines.Add(''); Lines.AddStrings(AnalysisWarnings.Lines);
    try Lines.SaveToFile(D.FileName); Status.SimpleText := 'Relatorio salvo: ' + D.FileName;
    except on E: Exception do MessageDlg('Falha ao salvar', E.Message, mtError, [mbOK], 0); end;
  finally Lines.Free; D.Free; end;
end;


procedure TMainForm.DropFiles(Sender: TObject; const FileNames: array of string);
begin
  if Length(FileNames) <> 1 then begin
    Status.SimpleText := 'Only drop one G-code file at a time.';
    Exit;
  end;
  if Session.State in [ssRunning, ssPaused] then begin
    Status.SimpleText := 'Stop the program before opening another file.';
    Exit;
  end;
  { mesmo caminho do contexto da suite: reconhece a origem pelo cabecalho }
  OpenProgramFile(FileNames[0]);
end;

procedure TMainForm.SearchChanged(Sender: TObject);
begin
  ProgramMemo.SelStart := 0;
  ProgramMemo.SelLength := 0;
  SearchResult.Caption := 'Press Enter or F3 to search. Search wraps to start.';
  FSearchLine := -1;
end;

const
  { o campo de texto do Windows leva varios segundos com centenas de milhares de
    linhas: acima do limite mostra um trecho. A sessao tem sempre o programa todo. }
  FULL_VIEW_LINES = 100000;
  PART_VIEW_LINES = 20000;

procedure TMainForm.ShowProgram(FirstLine: Integer);
var L: TStringList; I: Integer; P: TStrings;
begin
  P := Session.ProgramLines;
  FSearchLine := -1;
  FViewFirst := 0;
  FViewPartial := P.Count > FULL_VIEW_LINES;
  if not FViewPartial then begin ProgramMemo.Text := P.Text; Exit; end;
  FViewFirst := EnsureRange(FirstLine, 0, P.Count - PART_VIEW_LINES);
  L := TStringList.Create;
  try
    for I := FViewFirst to FViewFirst + PART_VIEW_LINES - 1 do L.Add(P[I]);
    ProgramMemo.Text := L.Text;
  finally L.Free; end;
end;

procedure TMainForm.ProgramRangeNote;
begin
  if FViewPartial then
    SearchResult.Caption := Format('Linhas %d a %d de %d. A busca percorre o programa inteiro.',
      [FViewFirst + 1, FViewFirst + PART_VIEW_LINES, Session.ProgramLines.Count]);
end;

{ uma ocorrencia por linha; troca o trecho mostrado quando precisa }
procedure TMainForm.SearchLargeProgram(const Query: string);
var P: TStrings; N, I, K, Found, Column, Offset: Integer; Wrapped: Boolean;
begin
  P := Session.ProgramLines;
  N := P.Count; Found := -1; Column := 0; K := 0;
  for I := 1 to N do begin
    K := (FSearchLine + I) mod N;
    Column := Pos(Query, UpperCase(P[K]));
    if Column > 0 then begin Found := K; Break; end;
  end;
  if Found < 0 then begin SearchResult.Caption := 'Text not found.'; Exit; end;
  Wrapped := Found <= FSearchLine;
  if (Found < FViewFirst) or (Found >= FViewFirst + PART_VIEW_LINES) then
    ShowProgram(Found - PART_VIEW_LINES div 2);
  FSearchLine := Found;
  Pages.ActivePage := ProgramTab;
  Offset := UTF8Length(Copy(P[Found], 1, Column - 1));
  for I := FViewFirst to Found - 1 do Inc(Offset, UTF8Length(P[I]) + Length(LineEnding));
  ProgramMemo.SelStart := Offset;
  ProgramMemo.SelLength := UTF8Length(Query);
  SearchResult.Caption := Format('Command %d in loaded program', [Found + 1]);
  if Wrapped then SearchResult.Caption := SearchResult.Caption + ' (wrapped to beginning)';
  ProgramMemo.HideSelection := False;
end;

procedure TMainForm.SearchClick(Sender: TObject);
var Source, Query: string; Offset, FoundAt, LineNo, I: Integer; Wrapped: Boolean;
begin
  Query := UpperCase(SearchEdit.Text);
  if Query = '' then begin SearchResult.Caption := 'Please enter text to search.'; Exit; end;
  if FViewPartial then begin SearchLargeProgram(Query); Exit; end;
  Source := UpperCase(ProgramMemo.Text);
  Offset := Length(UTF8Copy(Source, 1, ProgramMemo.SelStart + ProgramMemo.SelLength)) + 1;
  FoundAt := PosEx(Query, Source, Offset);
  Wrapped := (FoundAt = 0) and (Offset > 1);
  if Wrapped then FoundAt := PosEx(Query, Source, 1);
  if FoundAt = 0 then begin SearchResult.Caption := 'Text not found.'; Exit; end;
  Pages.ActivePage := ProgramTab;
  ProgramMemo.SelStart := UTF8Length(Copy(Source, 1, FoundAt - 1));
  ProgramMemo.SelLength := UTF8Length(Query);
  LineNo := 1;
  for I := 1 to FoundAt - 1 do if Source[I] = #10 then Inc(LineNo);
  SearchResult.Caption := Format('Command %d in loaded program', [LineNo]);
  if Wrapped then SearchResult.Caption := SearchResult.Caption + ' (wrapped to beginning)';
  ProgramMemo.HideSelection := False;
end;

procedure TMainForm.Shortcut(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Shift = [ssCtrl]) and (Key = Ord('O')) then begin
    if BtnOpen.Enabled then OpenClick(Sender);
    Key := 0;
  end else if (Shift = [ssCtrl]) and (Key = Ord('F')) then begin
    Pages.ActivePage := ProgramTab;
    SearchEdit.SetFocus;
    SearchEdit.SelectAll;
    Key := 0;
  end else if ((Shift = []) and (Key = VK_F3)) or
    ((Shift = []) and (Key = VK_RETURN) and (ActiveControl = SearchEdit)) then begin
    SearchClick(Sender);
    Key := 0;
  end;
end;

procedure TMainForm.SaveLogClick(Sender: TObject);
var D: TSaveDialog;
begin
  D := TSaveDialog.Create(Self);
  try
    D.Title := 'Save Console Log';
    D.Filter := 'Text file|*.txt';
    D.DefaultExt := 'txt';
    D.FileName := 'multicnc-' + FormatDateTime('yyyymmdd-hhnnss', Now) + '.txt';
    D.Options := [ofOverwritePrompt, ofPathMustExist, ofEnableSizing];
    if D.Execute then
      try
        if Session.SessionLogFile<>'' then Session.SaveSessionLog(D.FileName)
        else MemoLog.Lines.SaveToFile(D.FileName);
        Status.SimpleText := 'Log saved: ' + D.FileName;
      except
        on E: Exception do MessageDlg('Failed to save log', E.Message, mtError, [mbOK], 0);
      end;
  finally
    D.Free;
  end;
end;

procedure TMainForm.ClearLogClick(Sender: TObject);
begin
  MemoLog.Clear;
  Status.SimpleText := 'Console cleared. Machine remains in current state.';
end;

procedure TMainForm.OutlineClick(Sender: TObject);
begin
  if not Session.RunOutline then Log('Outline rejected: ' + Session.LastError);
  UpdateControls;
end;

procedure TMainForm.FramingClick(Sender: TObject);
begin
  BeginFraming;
end;

function TMainForm.BeginFraming: Boolean;
var FramingGCode: TStringList; PowerS: Integer; FrameBounds: TGCodeBounds;
    LaserOn: Boolean; SafeZ: Double;
begin
  Result:=False;
  if not Session.Connected then
  begin
    Log('Connect the equipment before framing.');
    Exit;
  end;
  if Session.Count = 0 then
  begin
    Log('No program loaded for framing.');
    Exit;
  end;
  FrameBounds := Session.Bounds;
  if FContractBounds.Valid then
  begin
    FrameBounds.HasMotion := True;
    FrameBounds.MinX := FContractBounds.X0;
    FrameBounds.MaxX := FContractBounds.X1;
    FrameBounds.MinY := FContractBounds.Y0;
    FrameBounds.MaxY := FContractBounds.Y1;
    FrameBounds.MinZ := FContractBounds.Z0;
    FrameBounds.MaxZ := FContractBounds.Z1;
  end;
  if not FrameBounds.HasMotion then
  begin
    Log('Could not determine program bounds for framing.');
    Exit;
  end;
  SyncLaserSettingsFromUI;
  { so a laser acende no contorno: na router o M3 ligaria o spindle }
  LaserOn := (MachineType.ItemIndex = Ord(mtLaser)) and Session.LaserSettings.FramingLaser;
  SafeZ := NaN;
  if Session.EnvelopeZ > 0 then
  begin
    { altura de viagem do proprio programa; so sobe, nunca desce }
    SafeZ := EnsureRange(Max(FrameBounds.MaxZ, 5), 0, Session.EnvelopeZ);
    if Session.Position.Z >= SafeZ then SafeZ := NaN;
  end;
  if LaserOn then
    PowerS := LaserCalcPowerS(Session.LaserSettings, Min(Session.LaserSettings.FramingPower, Session.LaserSettings.MaxPower))
  else
    PowerS := 0;

  FramingGCode := TGCodeAnalyzer.BuildFramingGCode(FrameBounds,
    Session.LaserSettings.FramingFeed, LaserOn, PowerS,
    Session.LaserSettings.ControlMode = lcmM4Dynamic, SafeZ);
  try
    Log(Format('Framing: X(%.2f..%.2f) Y(%.2f..%.2f) at %.0f mm/min | Laser: %s',
      [FrameBounds.MinX, FrameBounds.MaxX, FrameBounds.MinY, FrameBounds.MaxY,
       Session.LaserSettings.FramingFeed,
       IfThen(LaserOn, Format('ON in test mode (%.0f%% = S%d)', [Session.LaserSettings.FramingPower, PowerS]), 'OFF')],
      InvariantFS));
    Result:=Session.RunFraming(FramingGCode);
    if not Result then
      Log('Failed to start framing: ' + Session.LastError);
  finally
    FramingGCode.Free;
  end;
  UpdateControls;
end;

procedure TMainForm.CommandClick(Sender: TObject);
var OK: Boolean; PosHome, Target: TMachinePosition; CompatibilityError, DepthMsg: string;
begin
  if Calibration.Active then
  begin
    if Sender = BtnStop then Calibration.Finish
    else if Sender <> BtnStatus then Exit;
  end;
  if Assigned(Accessories) then Accessories.Suspend;
  OK := False;
  if Sender = BtnStart then
  begin
    if not Session.Connected then
    begin
      Log('Machine disconnected.');
      Exit;
    end;
    if Session.Count = 0 then
    begin
      Log('No program loaded.');
      Exit;
    end;
    { router: o corte nao pode passar da espessura do bloco menos a folga
      (minimo 2 mm) - a fresa entraria na mesa e quebraria }
    if (MachineType.ItemIndex = Ord(mtRouter)) and not CheckBlockDepth(DepthMsg) then
    begin
      MessageDlg('Corte mais fundo que o bloco', DepthMsg + LineEnding + LineEnding +
        'Inicio bloqueado. Ajuste a profundidade no programa ou informe a espessura correta em Zero pelo bloco.',
        mtError, [mbOK], 0);
      Log('Inicio bloqueado: ' + DepthMsg);
      Exit;
    end;
    if not Session.ValidateProgram(CompatibilityError) then begin
      Log('Programa bloqueado: '+CompatibilityError);Exit;
    end;
    if Session.MachineState in [msAlarm, msError] then
    begin
      Log('Machine in alarm or error: unlock or home before starting.');
      Exit;
    end;

    if Report.Errors > 0 then begin
      if AnalysisWarnings.Lines.Count > 0 then DepthMsg := Trim(AnalysisWarnings.Lines[0]) else DepthMsg := '';
      Log(Format(SuiteTr('Início bloqueado pela análise do programa (%d erros). Primeiro: %s'), [Report.Errors, DepthMsg]));
      Exit;
    end;
    if not FFrameConfirmed then
    begin
      DepthMsg := Session.TravelWarning;
      if (DepthMsg <> '') and not Ask(SuiteTr('Confira a posição do zero'),
        SuiteTr('Contando do zero da peça, o trabalho sai de 0 até o curso da máquina:') + LineEnding + LineEnding +
        DepthMsg + LineEnding + LineEnding +
        SuiteTr('Com o zero no centro ou no meio da mesa isso é normal. Há espaço livre para esse movimento?')) then
      begin
        Log(SuiteTr('Início cancelado: confira a posição do zero na mesa.'));
        Exit;
      end;
    end;
    SyncLaserSettingsFromUI;

    { Execute framing before start in laser mode if enabled }
    if (MachineType.ItemIndex = 1) and Session.LaserSettings.FrameBeforeStart and not FFrameConfirmed then
    begin
      if FStartAfterFraming then Exit;
      FStartAfterFraming:=BeginFraming;
      Exit; { Tick aguarda a barreira antes de perguntar; nunca inicia aqui. }
    end;

    OK := Session.Start;
  end
  else if Sender = BtnPause then
  begin
    if Session.PauseStopsJob and not Ask(SuiteTr('Pausar o laser'),
      SuiteTr('Pausar vai interromper o trabalho. Parar agora?')) then Exit;
    OK := Session.Pause;
  end
  else if Sender = BtnResume then
  begin
    { parada M0: retomar pede a mesma confirmacao }
    if Session.WaitingOperator then begin AskOperator; UpdateControls; Exit; end;
    OK := Session.Resume;
  end
  else if Sender = BtnStop then begin FStartAfterFraming:=False; OK := Session.Stop; end
  else if Sender = BtnHome then OK := Session.Home(FeedRate.Value)
  else if Sender = BtnSetHome then begin
    OK := Session.SetHome(PosHome);
    if OK then begin
      Log(Format('Set Home Ref: position recorded as HOME at X: %.3f, Y: %.3f, Z: %.3f (G28.1 stored, no motion)',
        [PosHome.X, PosHome.Y, PosHome.Z], InvariantFS));
      UpdateControls;
      Exit;
    end;
  end
  else if Sender = BtnPhysicalHome then OK := Session.PhysicalHoming
  else if Sender = BtnGoTo then begin
    Target := Session.Position;
    if not AskTargetPosition(Target.X, Target.Y, Target.Z) then Exit;
    OK := Session.MoveTo(Target.X, Target.Y, Target.Z, FeedRate.Value);
    if OK then
      Log(Format('Go To: X %.3f Y %.3f Z %.3f at F%d',
        [Target.X, Target.Y, Target.Z, FeedRate.Value], InvariantFS));
  end
  else if Sender = BtnZero then begin OK := Session.Zero; if OK then UpdateControls; end
  else if Sender = BtnStatus then OK := Session.Status
  else if Sender = BtnUnlock then OK := Session.Unlock
  else if Sender = BtnSend then begin
    OK := Session.Send(EditCommand.Text);
    if OK then EditCommand.Clear;
  end;
  if OK and (Sender = BtnSend) then
    Log('Comando aceito para envio. A confirmacao da controladora aparece como ok/error no log.')
  else if OK and (Sender=BtnStart) then
    Log('Start: envio iniciado; aguardando confirmações ok/error da controladora.')
  else if OK then Log(TSuiteButton(Sender).Caption + ': OK')
  else Log('Action rejected: ' + Session.LastError);
  UpdateControls;
end;

procedure TMainForm.JogClick(Sender: TObject);
var Index: Integer; Distance: Double;
begin
  if Assigned(Accessories) then Accessories.Suspend;
  Index := TControl(Sender).Tag;
  Distance := StepSize.Value;
  if Index mod 2 = 0 then Distance := -Distance;
  if not Session.Jog(TAxis(Index div 2), Distance, FeedRate.Value) then
    Log('Motion rejected: ' + Session.LastError);
  UpdateControls;
end;

procedure TMainForm.Tick(Sender: TObject);
begin
  { uma janela aberta dentro de Poll/Tick roda o temporizador de novo }
  if FTicking then Exit;
  FTicking := True;
  try try
    Session.Poll;
    Session.Tick;
    Calibration.Tick;
  except
    on E: Exception do begin Calibration.Finish; Session.Stop; Log('Execution failure: ' + E.Message); end;
  end;
  finally FTicking := False; end;
  if Session.State <> LastState then
  begin
    case Session.State of
      ssRunning: if LastState in [ssIdle, ssDone, ssStopped, ssError] then TaskRunStarted := Now;
      ssDone:
        begin
          Log('Program completed: all lines confirmed by controller.');
          ReportTaskResult('done', 'Programa concluido: todas as linhas confirmadas pelo controlador.');
        end;
      ssStopped: if LastState in [ssRunning, ssPaused] then
        ReportTaskResult('stopped', 'Programa parado pelo operador.');
      ssError:
        begin
          Log('Program aborted: ' + Session.LastError);
          ReportTaskResult('failed', Session.LastError);
        end;
    end;
    LastState := Session.State;
  end;
  UpdateControls;
  if FStartAfterFraming and not Session.FramingActive then begin
    FStartAfterFraming:=False;
    if Session.FramingCompleted and (Session.State=ssIdle) and Session.Connected then begin
      if MessageDlg(SuiteTr('Confirmação do posicionamento'),
        SuiteTr('Contorno concluído pela controladora. A peça está posicionada corretamente para iniciar?'),
        mtConfirmation,[mbYes,mbNo],0,mbNo)=mrYes then begin
        if Session.FramingCompleted and (Session.State=ssIdle) and Session.Connected then begin
          FFrameConfirmed:=True;
          try CommandClick(BtnStart); finally FFrameConfirmed:=False; end;
        end else Log('Inicio cancelado: estado da controladora alterado.');
      end else Log('Inicio cancelado pelo operador apos o contorno.');
    end else Log('Inicio cancelado: contorno nao concluido.');
  end;
  { por ultimo: a janela segura este Tick, mas o temporizador continua }
  if Session.WaitingOperator and (Session.HoldSerial <> AskedHold) then
  begin
    AskOperator;
    UpdateControls;
  end;
end;

function TMainForm.Ask(const ATitle, AText: string): Boolean;
begin
  if Assigned(OnAskHold) then Result := OnAskHold(ATitle, AText)
  else Result := AskHold(ATitle, AText);
end;

function TMainForm.AskHold(const ATitle, AText: string): Boolean;
begin
  Result := MessageDlg(ATitle, AText, mtConfirmation, [mbYes, mbNo], 0, mbNo) = mrYes;
end;

{ Parada programada: so continua com a resposta do operador. }
procedure TMainForm.AskOperator;
var MsgTitle, MsgText: string; Go: Boolean;
begin
  if AskingOperator or not Session.WaitingOperator then Exit;
  AskedHold := Session.HoldSerial;
  if Session.OperatorFlipFace then
  begin
    MsgTitle := 'Trocar a face da placa';
    MsgText := 'O programa parou e o laser está desligado.' + LineEnding + LineEnding +
      '1. Vire a placa da esquerda para a direita, como a página de um livro.' + LineEnding +
      '2. Encoste a placa no mesmo canto em que ela estava.' + LineEnding +
      '3. Não mova a máquina nem o zero.' + LineEnding + LineEnding +
      'A placa já está virada e presa? Sim = continuar e LIGAR O LASER.';
  end
  else
  begin
    MsgTitle := 'Parada programada (M0)';
    MsgText := 'O programa parou e espera por você.' + LineEnding + LineEnding;
    if Session.OperatorText <> '' then MsgText := MsgText + Session.OperatorText + LineEnding + LineEnding;
    if Session.ToolRestarts then
      MsgText := MsgText + SuiteTr('ATENÇÃO: ao continuar, o spindle ou o laser volta a ligar. Afaste as mãos.') + LineEnding + LineEnding;
    MsgText := MsgText + 'Já pode continuar?';
  end;
  AskingOperator := True;
  try
    if Assigned(OnAskHold) then Go := OnAskHold(MsgTitle, MsgText) else Go := AskHold(MsgTitle, MsgText);
  finally AskingOperator := False; end;
  { a maquina pode ter caido ou sido parada com a pergunta aberta }
  if not Session.WaitingOperator then Exit;
  if not Go then Log('Programa continua parado. Use Retomar quando estiver pronto, ou Parar para encerrar.')
  else if Session.Resume then Log('Operador confirmou: programa retomado.')
  else Log('Action rejected: ' + Session.LastError);
end;

procedure TMainForm.ReportTaskResult(const AStatus, AMsg: string);
var Err, Machine: string;
begin
  if (TaskFile = '') or (TaskArtifact = '') then Exit;
  if EquipmentCombo <> nil then Machine := EquipmentCombo.Text else Machine := '';
  if SuiteWriteTaskResult(TaskArtifact, TaskFile, 'MultiCNC', AStatus, Machine, AMsg, TaskRunStarted, Err) then
    Log('MultiProject: resultado "' + AStatus + '" registrado para ' + ExtractFileName(TaskArtifact) + '.')
  else
    Log('MultiProject: nao foi possivel registrar o resultado (' + Err + ').');
end;

procedure TMainForm.FeedRateChanged(Sender: TObject);
begin
  if Session.Connected and (Session.State = ssIdle) and (FeedRate.Value > 0) then
    Session.SetFeedRate(FeedRate.Value);
end;

procedure TMainForm.Closing(Sender: TObject; var CanClose: Boolean);
begin
  if Assigned(Accessories) then Accessories.Suspend;
  CanClose := True;
  if Session.State in [ssRunning, ssPaused] then begin
    CanClose := MessageDlg('Program in Progress',
      'Stop the machine and close application?', mtConfirmation, [mbYes, mbNo], 0) = mrYes;
    if CanClose then Session.Stop;
  end;
  { ociosa, mas com aquecedor ou spindle ligado: Disconnect desliga antes de sair }
  if CanClose and Session.Connected then Session.Disconnect;
end;

end.
