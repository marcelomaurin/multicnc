unit simuform;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses multisuite_numfmt, Math, aitcpserver, Classes, SysUtils, Forms, Controls, StdCtrls, ExtCtrls, ComCtrls, Dialogs,
  aimarlinserialdevice, aimarlinsimulator, aivirtualserialpair, multicnc_print3d_view, simu_table_config_form, Graphics, Spin,
  multisuite_icons, multisuite_controls, multisuite_i18n, simucnc_i18n, simucnc_protocol, simucnc_halot_form;
type
  TMainForm = class(TForm)
  private
    DeviceEdit, PeerEdit, BaudEdit, SetupEdit: TEdit;
    ConnectButton, PairButton, ClearButton, ResetButton: TSuiteButton;
    ConfigButton, ResinButton: TSuiteButton;
    MachineButtons: array[0..2] of TSuiteButton;
    HeaderBar: TSuiteHeader;
    LeftScroll: TScrollBox;
    LeftBar, RightBar, Toolbar, Dro, Center: TPanel;
    CompactPages: TPageControl;
    ControlsPage, ViewPage, LogPage: TTabSheet;
    LayoutReady, LayoutBusy, Compact: Boolean;
    ViewButtons: array[0..2] of TSuiteButton;
    StateBadge: TSuiteBadge;
    FrameCheck:TCheckBox;
    RealPositionLabel, RefPositionLabel, RefIconLabel, HomeStatusLabel, LaserStatus:TLabel;
    TemperaturePanel: TPanel;
    LblSimHotend, LblSimBed, LblSimTempStatus: TLabel;
    SpSimHotendTarget, SpSimBedTarget: TSpinEdit;
    BtnSetSimHotend, BtnSetSimBed, BtnSimCooldown, BtnSimInstantHeat: TSuiteButton;
    CodeList:TListBox;
    CommandBuffer:string;
    SerialWire, TCPWire: TSimuProtocol;
    LaserPower:Double;
    procedure ResinClick(Sender:TObject);
    procedure LayoutChanged(Sender: TObject);
    procedure ApplyLayout(Data: PtrInt);
    procedure ReflowToolbar;
    procedure ToolbarResize(Sender: TObject);
    function GetActiveSimulator: TAIMarlinSimulator;
    procedure SetSimHotendClick(Sender: TObject);
    procedure SetSimBedClick(Sender: TObject);
    procedure SimCooldownClick(Sender: TObject);
    procedure SimInstantHeatClick(Sender: TObject);
    procedure CaptureCommands(const Data:string);
    procedure UpdateLaserStatus;
    procedure ViewClick(Sender:TObject);
    procedure FrameChanged(Sender:TObject);
    procedure ConfigClick(Sender:TObject);
    function IsMarlin:Boolean;
    procedure WireLine(Sender: TObject; const AText: string);
    procedure UpdateConnectionControls;
    procedure SerialReceive(Sender:TObject; const AText:string);
  private
    View: TPrint3DView; LogMemo: TMemo; Timer: TTimer; Status: TStatusBar;
    MachineCombo, ModeCombo, ProtocolCombo: TComboBox;
    SerialPanel, TCPPanel: TPanel;
    procedure ModeChanged(Sender: TObject);
    procedure MachineChanged(Sender: TObject);
    function SideLabel(AParent: TWinControl; const AText: string; X, Y, W: Integer): TLabel;
    function SideButton(AParent: TWinControl; const AText: string; X, Y, W, H: Integer;
      AStyle: TSuiteButtonStyle; AAccent: TColor; AIcon: TSuiteIconKind; AHandler: TNotifyEvent): TSuiteButton;
    function SectionTitle(AParent: TWinControl; const AText: string; AIcon: TSuiteIconKind; Y: Integer): TSuiteSectionTitle;
    procedure CardPaint(Sender: TObject);
    procedure HeaderResize(Sender: TObject);
    procedure DroResize(Sender: TObject);
    procedure MachineButtonClick(Sender: TObject);
    procedure ProtocolChanged(Sender: TObject);
    procedure UpdateMachineButtons;
    procedure UpdateStateBadge;
    procedure LangChanged(Sender: TObject);
    procedure UpdateViewTitle;
    procedure ApplyMachineDefaults;
  private
    TCP: TAITCPServer;
    TCPMarlin: TAIMarlinSimulator;
    HostEdit, PortEdit: TEdit;
    TCPButton: TSuiteButton;
    LastTick: QWord;
    FLastDroW: Integer;
    TCPResetPending: Boolean;
    procedure TCPClick(Sender: TObject);
    procedure TCPData(Sender: TObject; const Data: string);
    function TCPPrintCommand(const Line:string):string;
    procedure TCPResponse(Sender: TObject; const Data: string);
    procedure TCPConnected(Sender: TObject);
    procedure TCPDisconnected(Sender: TObject);
  private
    Device: TAIMarlinSerialDevice; PairManager: TAIVirtualSerialPair;
    procedure ConnectClick(Sender: TObject); procedure PairClick(Sender: TObject); procedure ClearClick(Sender: TObject);
    procedure ResetClick(Sender: TObject); procedure Tick(Sender: TObject);
    procedure Traffic(Sender: TObject; const AText: string);
    procedure Motion(Sender: TObject; const A, B: TAIMarlinPosition; Material: Double);
    procedure Log(const S: string);
    procedure InitRouterStock(Sim: TAIMarlinSimulator);
  public constructor Create(AOwner: TComponent); override; destructor Destroy; override;
  end;
implementation
uses
  {$IFDEF WINDOWS}Windows, ShellApi,{$ENDIF}
  StrUtils;
const
  SB_W = 284;      { largura das barras laterais }
  SB_X = 16;       { margem interna }
  SB_IW = 251;     { largura util }
  SB_HALF = 122;   { meia largura }
  SB_X2 = 145;     { segunda coluna }
  SIMU_UI_FONT = {$IFDEF WINDOWS}'Segoe UI'{$ELSE}'default'{$ENDIF};
  SIMU_MONO_FONT = {$IFDEF WINDOWS}'Consolas'{$ELSE}'monospace'{$ENDIF};
  DEFAULT_DEVICE_PORT = {$IFDEF WINDOWS}'COM4'{$ELSE}'/dev/ttyUSB0'{$ENDIF};
  DEFAULT_PEER_PORT = {$IFDEF WINDOWS}'COM3'{$ELSE}'/dev/ttyUSB1'{$ENDIF};
  DEFAULT_SETUPC_PATH = {$IFDEF WINDOWS}'C:\Program Files (x86)\com0com\setupc.exe'{$ELSE}''{$ENDIF};

function IsLoopbackHost(const Host: string): Boolean;
var H: string;
begin
  H := LowerCase(Trim(Host));
  Result := (H = '127.0.0.1') or (H = 'localhost') or (H = '::1');
end;

function StripGCodeComments(const S: string): string;
var I, Depth: Integer;
begin
  Result := ''; Depth := 0;
  for I := 1 to Length(S) do
  begin
    if (S[I] = ';') and (Depth = 0) then Break;
    if S[I] = '(' then begin Inc(Depth); Continue; end;
    if S[I] = ')' then begin if Depth > 0 then Dec(Depth); Continue; end;
    if Depth = 0 then Result := Result + S[I];
  end;
end;

function TMainForm.SideLabel(AParent: TWinControl; const AText: string; X, Y, W: Integer): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := AParent;
  Result.AutoSize := False;
  Result.SetBounds(X, Y, W, 18);
  Result.Caption := AText;
  Result.Font.Size := 9;
  Result.Font.Color := clSuiteMuted;
end;

function TMainForm.SideButton(AParent: TWinControl; const AText: string; X, Y, W, H: Integer;
  AStyle: TSuiteButtonStyle; AAccent: TColor; AIcon: TSuiteIconKind; AHandler: TNotifyEvent): TSuiteButton;
begin
  Result := TSuiteButton.Create(Self);
  Result.Parent := AParent;
  Result.SetBounds(X, Y, W, H);
  Result.Caption := AText;
  Result.SetLook(AStyle, AAccent, AIcon);
  Result.OnClick := AHandler;
  Result.ShowHint := True;
end;

function TMainForm.SectionTitle(AParent: TWinControl; const AText: string;
  AIcon: TSuiteIconKind; Y: Integer): TSuiteSectionTitle;
begin
  Result := TSuiteSectionTitle.CreateTitle(Self, AText, AIcon, clSuitePrimary);
  Result.Parent := AParent;
  Result.SetBounds(SB_X, Y, SB_IW, 22);
end;

procedure TMainForm.CardPaint(Sender: TObject);
var
  P: TPanel;
begin
  P := TPanel(Sender);
  P.Canvas.Pen.Color := clSuiteBorder;
  if P.Align = alLeft then
    P.Canvas.Line(P.Width - 1, 0, P.Width - 1, P.Height)
  else if P.Align = alRight then
    P.Canvas.Line(0, 0, 0, P.Height)
  else
    P.Canvas.Line(0, P.Height - 1, P.Width, P.Height - 1);
end;

procedure TMainForm.HeaderResize(Sender: TObject);
begin
  if (HeaderBar = nil) or (StateBadge = nil) then Exit;
  StateBadge.Visible := not Compact;
  StateBadge.AnchorRight := HeaderBar.RightEdge - 8;
  StateBadge.AutoFit;
end;

procedure TMainForm.MachineButtonClick(Sender: TObject);
begin
  if TCP.Active or Device.Serial.Active then Exit;
  if (Sender is TControl) and (MachineCombo.ItemIndex <> TControl(Sender).Tag) then
  begin
    MachineCombo.ItemIndex := TControl(Sender).Tag;
    MachineChanged(MachineCombo);
  end;
end;

procedure TMainForm.UpdateMachineButtons;
const
  Accents: array[0..2] of array[0..2] of Byte = ((234, 88, 12), (37, 99, 235), (124, 58, 237));
  Icons: array[0..2] of TSuiteIconKind = (sikSlicer, sikCAM, sikLaserPCB);
var
  I: Integer;
  C: TColor;
begin
  for I := 0 to 2 do
    if Assigned(MachineButtons[I]) then
    begin
      C := RGBToColor(Accents[I][0], Accents[I][1], Accents[I][2]);
      if MachineCombo.ItemIndex = I then
        MachineButtons[I].SetLook(sbsSolid, C, Icons[I])
      else
        MachineButtons[I].SetLook(sbsOutline, C, Icons[I]);
    end;
end;

procedure TMainForm.LangChanged(Sender: TObject);
begin
  { traduz a janela e refaz os textos que o programa monta (estado, status) }
  SuiteTranslateForm(Self);
  FrameCheck.Caption := SuiteTr('Volume');
  if Assigned(CompactPages) then
  begin
    ControlsPage.Caption := SuiteTr('EQUIPAMENTO');
    ViewPage.Caption := SuiteTr('Simulação');
    LogPage.Caption := SuiteTr('REGISTRO');
  end;
  if TCP.Active then
    if TCP.Connected then Status.SimpleText:=SuiteTr('TCP conectado')
    else Status.SimpleText:=SuiteTr('Servidor TCP escutando - aguardando controladora')
  else if Device.Serial.Active then
    if IsMarlin then Status.SimpleText:=SuiteTr('Marlin virtual ativo em')+' '+DeviceEdit.Text
    else Status.SimpleText:=SuiteTr('Serial ativa em')+' '+DeviceEdit.Text
  else Status.SimpleText:=SuiteTr('Porta virtual desligada');
  if TCP.Active then
  begin
    TCPButton.Caption:=SuiteTr('Parar TCP');
    TCPButton.Hint:=SuiteTr('Para o servidor TCP e desconecta a controladora');
  end
  else
  begin
    TCPButton.Caption:=SuiteTr('Iniciar TCP');
    TCPButton.Hint:=SuiteTr('Inicia o servidor TCP de G-code');
  end;
  if Device.Serial.Active then ConnectButton.Caption:=SuiteTr('Parar serial')
  else ConnectButton.Caption:=SuiteTr('Iniciar serial');
  UpdateStateBadge;
  UpdateViewTitle;
  if LayoutReady then LayoutChanged(Self);
  if View <> nil then View.Invalidate;
end;

procedure TMainForm.UpdateStateBadge;
begin
  if StateBadge = nil then Exit;
  if TCP.Active then
  begin
    if TCP.Connected then
    begin
      StateBadge.Caption := SuiteTr('TCP: controladora conectada');
      StateBadge.DotColor := clSuiteSuccess;
    end
    else
    begin
      StateBadge.Caption := SuiteTr('TCP: aguardando controladora');
      StateBadge.DotColor := clSuiteWarning;
    end;
  end
  else if Device.Serial.Active then
  begin
    StateBadge.Caption := SuiteTr('Serial ativa em') + ' ' + Trim(DeviceEdit.Text);
    StateBadge.DotColor := clSuiteSuccess;
  end
  else
  begin
    StateBadge.Caption := SuiteTr('Simulador desligado');
    StateBadge.DotColor := clSuiteNeutral;
  end;
end;

constructor TMainForm.Create(AOwner: TComponent);
var
  Header: TSuiteHeader;
  LogHead: TPanel;
  L: TLabel; B: TSuiteButton; I, Y: Integer;
begin
  inherited CreateNew(AOwner);
  Caption := 'SimuCNC - Simulador de equipamento CNC';
  Position := poScreenCenter;
  SetBounds(0, 0, Min(1300,Screen.Width-32), Min(820,Screen.Height-80));
  Constraints.MinWidth := 540;
  Constraints.MinHeight := 440;
  if SIMU_UI_FONT <> 'default' then Font.Name := SIMU_UI_FONT;
  Font.Size := 10;
  Color := clSuiteSurface;
  ShowHint := True;

  { Cabecalho }
  Header := TSuiteHeader.Create(Self); Header.Name := 'SimuHeader';
  Header.Parent := Self;
  Header.Align := alTop;
  Header.Height := 72;
  Header.Setup('SimuCNC', 'Simulador de equipamentos: impressora 3D, CNC router e CNC laser', sikCNC);
  Header.OnResize := @HeaderResize;
  Header.OnLangChange := @LangChanged;
  HeaderBar := Header;
  StateBadge := TSuiteBadge.Create(Self);
  StateBadge.Parent := Header;
  StateBadge.SetBounds(900, 21, 200, 30);
  StateBadge.Caption := 'Simulador desligado';

  Status := TStatusBar.Create(Self); Status.Parent := Self; Status.Align := alBottom;
  Status.SimplePanel := True; Status.SimpleText := 'Porta virtual desligada';

  { ---------------- Barra esquerda: equipamento, conexao, temperatura }
  LeftScroll := TScrollBox.Create(Self); LeftScroll.Name := 'MachineScroll';
  LeftScroll.Parent := Self; LeftScroll.Align := alLeft; LeftScroll.Width := SB_W+24;
  LeftScroll.AutoScroll := True; LeftScroll.BorderStyle := bsNone;
  LeftScroll.Color := clSuiteCard; LeftScroll.ParentColor := False;
  LeftBar := TPanel.Create(Self); LeftBar.Parent := LeftScroll;
  LeftBar.SetBounds(0,0,SB_W,690); LeftBar.BevelOuter := bvNone; LeftBar.Color := clSuiteCard;
  LeftBar.ParentColor := False; LeftBar.OnPaint := @CardPaint;

  SectionTitle(LeftBar, 'EQUIPAMENTO', sikGear, 14);
  MachineCombo := TComboBox.Create(Self); MachineCombo.Parent := LeftBar; MachineCombo.Visible := False;
  MachineCombo.Style := csDropDownList; MachineCombo.Items.Add('Impressora 3D');
  MachineCombo.Items.Add('CNC Router'); MachineCombo.Items.Add('CNC Laser');
  MachineCombo.ItemIndex := 0; MachineCombo.OnChange := @MachineChanged;
  for I := 0 to 2 do
  begin
    MachineButtons[I] := SideButton(LeftBar, MachineCombo.Items[I], SB_X, 42 + I * 46, SB_IW, 40,
      sbsOutline, clSuitePrimary, sikCNC, @MachineButtonClick);
    MachineButtons[I].Tag := I;
  end;
  MachineButtons[0].Hint := 'Impressora 3D cartesiana (Marlin): mesa aquecida, hotend e filamento';
  MachineButtons[1].Hint := 'CNC Router (GRBL): portico, spindle e fresa entalhando madeira';
  MachineButtons[2].Hint := 'CNC Laser (GRBL): modulo laser gravando/cortando a chapa';

  ResinButton := SideButton(LeftBar, 'Impressora de resina', SB_X, 180, SB_IW, 40,
    sbsOutline, clSuitePrimary, sikSlicer, @ResinClick);
  ResinButton.Hint := 'Abre o simulador da impressora de resina Creality HALOT-R6';
  Y := 232;
  SectionTitle(LeftBar, 'CONEXÃO', sikPlug, Y);
  SideLabel(LeftBar, 'Comunicação', SB_X, Y + 28, SB_HALF);
  ModeCombo := TComboBox.Create(Self); ModeCombo.Parent := LeftBar;
  ModeCombo.SetBounds(SB_X, Y + 48, SB_HALF, 28);
  ModeCombo.Items.Add('Serial'); ModeCombo.Items.Add('TCP'); ModeCombo.ItemIndex := 0;
  ModeCombo.Style := csDropDownList; ModeCombo.OnChange := @ModeChanged;
  ModeCombo.Hint := 'Interface de comunicacao (porta serial virtual ou rede TCP)';
  SideLabel(LeftBar, 'Protocolo', SB_X2, Y + 28, SB_HALF);
  ProtocolCombo := TComboBox.Create(Self); ProtocolCombo.Parent := LeftBar;
  ProtocolCombo.SetBounds(SB_X2, Y + 48, SB_HALF, 28);
  ProtocolCombo.Style := csDropDownList; ProtocolCombo.Items.Add('Marlin'); ProtocolCombo.Items.Add('GRBL');
  ProtocolCombo.ItemIndex := 0;
  ProtocolCombo.Hint := 'Dialeto do firmware (Marlin 3D ou GRBL router/laser)';
  ProtocolCombo.OnChange := @ProtocolChanged;

  SerialPanel := TPanel.Create(Self); SerialPanel.Parent := LeftBar; SerialPanel.BevelOuter := bvNone;
  SerialPanel.Color := clSuiteCard; SerialPanel.ParentColor := False;
  SerialPanel.SetBounds(0, Y + 86, SB_W - 1, 196);
  TCPPanel := TPanel.Create(Self); TCPPanel.Parent := LeftBar; TCPPanel.BevelOuter := bvNone;
  TCPPanel.Color := clSuiteCard; TCPPanel.ParentColor := False;
  TCPPanel.SetBounds(0, Y + 86, SB_W - 1, 196);

  SideLabel(SerialPanel, 'Porta serial', SB_X, 0, SB_HALF);
  DeviceEdit := TEdit.Create(Self); DeviceEdit.Parent := SerialPanel; DeviceEdit.SetBounds(SB_X, 20, SB_HALF, 28);
  DeviceEdit.Text := DEFAULT_DEVICE_PORT; DeviceEdit.Hint := 'Porta serial virtual aberta pelo SimuCNC';
  SideLabel(SerialPanel, 'Baud', SB_X2, 0, SB_HALF);
  BaudEdit := TEdit.Create(Self); BaudEdit.Parent := SerialPanel; BaudEdit.SetBounds(SB_X2, 20, SB_HALF, 28);
  BaudEdit.Text := '115200'; BaudEdit.Hint := 'Velocidade da porta serial';
  SideLabel(SerialPanel, 'COM do MultiCNC (par virtual)', SB_X, 54, SB_IW);
  PeerEdit := TEdit.Create(Self); PeerEdit.Parent := SerialPanel; PeerEdit.SetBounds(SB_X, 74, SB_HALF, 28);
  PeerEdit.Text := DEFAULT_PEER_PORT; PeerEdit.Hint := 'Porta serial virtual usada pelo MultiCNC';
  ConnectButton := SideButton(SerialPanel, 'Iniciar serial', SB_X2, 72, SB_HALF, 32,
    sbsSolid, clSuiteSuccess, sikPlay, @ConnectClick);
  ConnectButton.Hint := 'Abre ou fecha a porta serial virtual';
  SideLabel(SerialPanel, 'setupc.exe (com0com)', SB_X, 112, SB_IW);
  SetupEdit := TEdit.Create(Self); SetupEdit.Parent := SerialPanel; SetupEdit.SetBounds(SB_X, 132, SB_IW, 28);
  SetupEdit.Text := DEFAULT_SETUPC_PATH;
  SetupEdit.Hint := 'Caminho do setupc.exe do com0com';
  PairButton := SideButton(SerialPanel, 'Criar par virtual', SB_X, 164, SB_IW, 30,
    sbsOutline, clSuitePrimary, sikPlug, @PairClick);
  PairButton.Hint := 'Cria o par de portas COM virtuais com o com0com';

  SideLabel(TCPPanel, 'IP local', SB_X, 0, SB_HALF);
  HostEdit := TEdit.Create(Self); HostEdit.Parent := TCPPanel; HostEdit.SetBounds(SB_X, 20, SB_HALF, 28);
  HostEdit.Text := '127.0.0.1'; HostEdit.Hint := 'Endereco local de escuta (padrao seguro: 127.0.0.1)';
  SideLabel(TCPPanel, 'Porta TCP', SB_X2, 0, SB_HALF);
  PortEdit := TEdit.Create(Self); PortEdit.Parent := TCPPanel; PortEdit.SetBounds(SB_X2, 20, SB_HALF, 28);
  PortEdit.Text := '9000'; PortEdit.Hint := 'Porta TCP de escuta (ex.: 9000)';
  TCPButton := SideButton(TCPPanel, 'Iniciar TCP', SB_X, 58, SB_IW, 34,
    sbsSolid, clSuiteSuccess, sikPlay, @TCPClick);
  TCPButton.Hint := 'Inicia ou para o servidor TCP de G-code';
  L := SideLabel(TCPPanel, 'G-code via TCP local em 127.0.0.1. Evite expor em 0.0.0.0 em redes compartilhadas (protocolo sem autenticacao).', SB_X, 100, SB_IW);
  L.Height := 54; L.WordWrap := True;

  Y := Y + 290;
  TemperaturePanel := TPanel.Create(Self); TemperaturePanel.Parent := LeftBar;
  TemperaturePanel.BevelOuter := bvNone; TemperaturePanel.Color := clSuiteCard;
  TemperaturePanel.ParentColor := False; TemperaturePanel.ShowHint := True;
  TemperaturePanel.SetBounds(0, Y, SB_W - 1, 196);
  with TSuiteSectionTitle.CreateTitle(Self, 'TEMPERATURA', sikThermo, clSuiteWarning) do
  begin
    Parent := TemperaturePanel; SetBounds(SB_X, 0, SB_IW, 22);
  end;
  LblSimHotend := SideLabel(TemperaturePanel, 'Bico: 25.0 °C / 0 °C', SB_X, 30, SB_IW);
  LblSimHotend.Font.Style := [fsBold]; LblSimHotend.Font.Color := clSuiteText;
  LblSimHotend.Hint := 'Temperatura atual e alvo do bico (°C)';
  SpSimHotendTarget := TSpinEdit.Create(Self); SpSimHotendTarget.Parent := TemperaturePanel;
  SpSimHotendTarget.SetBounds(SB_X, 50, SB_HALF, 28); SpSimHotendTarget.MinValue := 0;
  SpSimHotendTarget.MaxValue := 320; SpSimHotendTarget.Value := 200;
  SpSimHotendTarget.Hint := 'Temperatura alvo do bico (M104)';
  BtnSetSimHotend := SideButton(TemperaturePanel, 'Definir bico', SB_X2, 49, SB_HALF, 30,
    sbsSoft, clSuiteWarning, sikFlame, @SetSimHotendClick);
  BtnSetSimHotend.Hint := 'Aplica a temperatura alvo do bico';
  LblSimBed := SideLabel(TemperaturePanel, 'Mesa: 25.0 °C / 0 °C', SB_X, 86, SB_IW);
  LblSimBed.Font.Style := [fsBold]; LblSimBed.Font.Color := clSuiteText;
  LblSimBed.Hint := 'Temperatura atual e alvo da mesa aquecida (°C)';
  SpSimBedTarget := TSpinEdit.Create(Self); SpSimBedTarget.Parent := TemperaturePanel;
  SpSimBedTarget.SetBounds(SB_X, 106, SB_HALF, 28); SpSimBedTarget.MinValue := 0;
  SpSimBedTarget.MaxValue := 150; SpSimBedTarget.Value := 60;
  SpSimBedTarget.Hint := 'Temperatura alvo da mesa (M140)';
  BtnSetSimBed := SideButton(TemperaturePanel, 'Definir mesa', SB_X2, 105, SB_HALF, 30,
    sbsSoft, clSuiteWarning, sikFlame, @SetSimBedClick);
  BtnSetSimBed.Hint := 'Aplica a temperatura alvo da mesa';
  BtnSimCooldown := SideButton(TemperaturePanel, 'Desligar', SB_X, 144, SB_HALF, 30,
    sbsOutline, clSuiteInfo, sikSnow, @SimCooldownClick);
  BtnSimCooldown.Hint := 'Desliga bico e mesa (alvo 0 °C)';
  BtnSimInstantHeat := SideButton(TemperaturePanel, 'Aquecer ja', SB_X2, 144, SB_HALF, 30,
    sbsOutline, clSuiteDanger, sikFlame, @SimInstantHeatClick);
  BtnSimInstantHeat.Hint := 'Atinge a temperatura alvo instantaneamente (teste rapido)';
  LblSimTempStatus := SideLabel(TemperaturePanel, 'Aquecedores desligados', SB_X, 178, SB_IW);
  LblSimTempStatus.Font.Style := [fsBold];
  LblSimTempStatus.Hint := 'Estado do sistema termico simulado';

  { ---------------- Barra direita: G-code recebido e registro }
  RightBar := TPanel.Create(Self); RightBar.Name := 'TrafficPanel'; RightBar.Parent := Self; RightBar.Align := alRight;
  RightBar.Width := SB_W; RightBar.BevelOuter := bvNone; RightBar.Color := clSuiteCard;
  RightBar.ParentColor := False; RightBar.OnPaint := @CardPaint;
  LogHead := TPanel.Create(Self); LogHead.Parent := RightBar; LogHead.Align := alTop; LogHead.Height := 40;
  LogHead.BevelOuter := bvNone; LogHead.Color := clSuiteCard; LogHead.ParentColor := False;
  SectionTitle(LogHead, 'G-CODE RECEBIDO', sikFile, 12);
  LogMemo := TMemo.Create(Self); LogMemo.Parent := RightBar; LogMemo.Align := alBottom; LogMemo.Height := 190;
  LogMemo.ReadOnly := True; LogMemo.ScrollBars := ssAutoBoth; LogMemo.Font.Name := SIMU_MONO_FONT; LogMemo.Font.Size := 8;
  LogMemo.BorderSpacing.Left := 10; LogMemo.BorderSpacing.Right := 10; LogMemo.BorderSpacing.Bottom := 10;
  LogMemo.Hint := 'Registro de comunicacao e diagnostico';
  LogHead := TPanel.Create(Self); LogHead.Parent := RightBar; LogHead.Align := alBottom; LogHead.Height := 44;
  LogHead.BevelOuter := bvNone; LogHead.Color := clSuiteCard; LogHead.ParentColor := False;
  SectionTitle(LogHead, 'REGISTRO', sikTerminal, 14);
  ClearButton := SideButton(LogHead, 'Limpar', SB_W - 106, 8, 92, 28, sbsOutline, clSuiteDanger, sikTrash, @ClearClick);
  ClearButton.Hint := 'Limpa a janela de registro';
  CodeList := TListBox.Create(Self); CodeList.Name := 'ReceivedGCode'; CodeList.Parent := RightBar; CodeList.Align := alClient;
  CodeList.Font.Name := SIMU_MONO_FONT; CodeList.Font.Size := 10;
  CodeList.BorderSpacing.Left := 10; CodeList.BorderSpacing.Right := 10;
  CodeList.Hint := 'Fluxo de G-code recebido (ultima linha destacada)';

  { ---------------- Centro: barra de vista, 3D e leitura de posicao }
  Center := TPanel.Create(Self); Center.Name := 'SimulationPanel'; Center.Parent := Self; Center.Align := alClient;
  Center.Caption := ''; Center.BevelOuter := bvNone; Center.Color := clSuiteSurface; Center.ParentColor := False;

  Toolbar := TPanel.Create(Self); Toolbar.Name := 'ViewToolbar'; Toolbar.Parent := Center; Toolbar.Align := alTop; Toolbar.Height := 52;
  Toolbar.Caption := ''; Toolbar.BevelOuter := bvNone; Toolbar.Color := clSuiteCard; Toolbar.ParentColor := False;
  Toolbar.OnPaint := @CardPaint;
  for I := 0 to 2 do
  begin
    case I of
      0: B := SideButton(Toolbar, 'Perspectiva', 12, 10, 114, 32, sbsOutline, clSuitePrimary, sikCAD, @ViewClick);
      1: B := SideButton(Toolbar, 'Topo', 132, 10, 78, 32, sbsOutline, clSuitePrimary, sikArrowDown, @ViewClick);
    else
      B := SideButton(Toolbar, 'Frente', 216, 10, 86, 32, sbsOutline, clSuitePrimary, sikFrame, @ViewClick);
    end;
    B.Tag := I;
    ViewButtons[I] := B;
    case I of
      0: B.Hint := 'Vista em perspectiva (isometrica)';
      1: B.Hint := 'Vista de topo (plano XY)';
      2: B.Hint := 'Vista frontal (plano XZ)';
    end;
  end;
  FrameCheck := TCheckBox.Create(Self); FrameCheck.Name := 'WorkVolumeCheck'; FrameCheck.Parent := Toolbar; FrameCheck.Caption := SuiteTr('Volume');
  FrameCheck.SetBounds(314, 15, 100, 24); FrameCheck.AutoSize := True; FrameCheck.OnChange := @FrameChanged;
  FrameCheck.Hint := 'Mostra ou oculta o contorno do volume de trabalho';
  ConfigButton := SideButton(Toolbar, 'Mesa', 398, 10, 110, 32, sbsOutline, clSuitePrimary, sikGear, @ConfigClick);
  ConfigButton.Hint := 'Dimensões da mesa e limites de trabalho (X, Y, Z)';
  ResetButton := SideButton(Toolbar, 'Limpar peça', 484, 10, 120, 32, sbsOutline, clSuiteDanger, sikTrash, @ResetClick);
  ResetButton.Hint := 'Limpa a peça 3D, o histórico de trajetória e reinicia o simulador';
  Toolbar.OnResize := @ToolbarResize;

  Dro := TPanel.Create(Self); Dro.Name := 'PositionPanel'; Dro.Parent := Center; Dro.Align := alBottom; Dro.Height := 66;
  Dro.Caption := ''; Dro.BevelOuter := bvNone; Dro.Color := clSuiteNavy; Dro.ParentColor := False;
  RealPositionLabel := TLabel.Create(Self); RealPositionLabel.Parent := Dro; RealPositionLabel.SetBounds(16, 9, 560, 22);
  RealPositionLabel.Font.Size := 11; RealPositionLabel.Font.Name := SIMU_MONO_FONT; RealPositionLabel.Font.Style := [fsBold];
  RealPositionLabel.Font.Color := RGBToColor(110, 231, 183);
  RealPositionLabel.Caption := 'MPos  X    0.000   Y    0.000   Z    0.000 mm';
  RealPositionLabel.Hint := 'Posição real da máquina (MPos) - coordenadas físicas absolutas';
  RefPositionLabel := TLabel.Create(Self); RefPositionLabel.Parent := Dro; RefPositionLabel.SetBounds(16, 35, 560, 22);
  RefPositionLabel.Font.Size := 11; RefPositionLabel.Font.Name := SIMU_MONO_FONT; RefPositionLabel.Font.Style := [fsBold];
  RefPositionLabel.Font.Color := RGBToColor(252, 211, 77);
  RefPositionLabel.Caption := 'WPos  X    0.000   Y    0.000   Z    0.000 mm';
  RefPositionLabel.Hint := 'Posição de trabalho (WPos) - deslocada pela origem G92';
  HomeStatusLabel := TLabel.Create(Self); HomeStatusLabel.Parent := Dro; HomeStatusLabel.SetBounds(560, 9, 260, 22);
  HomeStatusLabel.Font.Size := 9; HomeStatusLabel.Font.Style := [fsBold];
  HomeStatusLabel.Caption := 'HOME G28: não definido'; HomeStatusLabel.Font.Color := clSuiteFaint;
  HomeStatusLabel.Hint := 'Referência HOME armazenada (G28.1)';
  HomeStatusLabel.Anchors := [akTop, akLeft];
  RefIconLabel := TLabel.Create(Self); RefIconLabel.Parent := Dro; RefIconLabel.SetBounds(560, 35, 260, 22);
  RefIconLabel.Font.Size := 9; RefIconLabel.Font.Style := [fsBold];
  RefIconLabel.Caption := 'Origem: zero físico'; RefIconLabel.Font.Color := clSuiteFaint;
  RefIconLabel.Hint := 'Origem física da máquina ativa (sem deslocamento G92)';
  RefIconLabel.Anchors := [akTop, akLeft];
  LaserStatus := TLabel.Create(Self); LaserStatus.Parent := Dro; LaserStatus.SetBounds(560, 22, 120, 22);
  LaserStatus.Visible := False;
  LaserStatus.Caption := 'Laser: 0'; LaserStatus.Hint := 'Potencia simulada do laser/spindle (S0..S1000)';
  Dro.OnResize := @DroResize;

  View := TPrint3DView.Create(Self); View.Name := 'PrinterView'; View.Parent := Center; View.Align := alClient;

  { Em telas pequenas, as mesmas instancias passam a abas. Nenhum estado
    de conexao, G-code ou peca 3D e descartado ao redimensionar. }
  CompactPages := TPageControl.Create(Self); CompactPages.Name := 'CompactPages';
  CompactPages.Parent := Self; CompactPages.Align := alClient; CompactPages.Visible := False;
  ControlsPage := TTabSheet.Create(Self); ControlsPage.PageControl := CompactPages; ControlsPage.Caption := 'EQUIPAMENTO';
  ViewPage := TTabSheet.Create(Self); ViewPage.PageControl := CompactPages; ViewPage.Caption := 'Simulação';
  LogPage := TTabSheet.Create(Self); LogPage.PageControl := CompactPages; LogPage.Caption := 'REGISTRO';
  CompactPages.ActivePage := ControlsPage;

  PairManager:=TAIVirtualSerialPair.Create(Self);
  Device:=TAIMarlinSerialDevice.Create(Self); Device.OnTraffic:=@Traffic; Device.Simulator.OnMotion:=@Motion;
  Device.Serial.OnRXReceive:=@SerialReceive; { trata os comandos de tempo real do GRBL }
  TCP:=TAITCPServer.Create(Self); TCP.OnData:=@TCPData;
  TCP.OnConnect:=@TCPConnected; TCP.OnDisconnect:=@TCPDisconnected;
  TCPMarlin:=TAIMarlinSimulator.Create(Self); TCPMarlin.OnMotion:=@Motion;
  TCPMarlin.OnResponse:=@TCPResponse;
  SerialWire:=TSimuProtocol.Create(Device.Simulator);
  TCPWire:=TSimuProtocol.Create(TCPMarlin);
  SerialWire.OnLine:=@WireLine; TCPWire.OnLine:=@WireLine;
  SerialWire.OnTranslate:=@TCPPrintCommand; TCPWire.OnTranslate:=@TCPPrintCommand;
  LastTick:=GetTickCount64;
  Timer:=TTimer.Create(Self); Timer.Interval:=33; Timer.OnTimer:=@Tick; Timer.Enabled:=True;
  ModeChanged(Self);
  MachineChanged(Self);
  if FindCmdLineSwitch('laser') then begin MachineCombo.ItemIndex:=2; MachineChanged(Self); end;
  if FindCmdLineSwitch('router') then begin MachineCombo.ItemIndex:=1; MachineChanged(Self); end;
  if FindCmdLineSwitch('grbl') then begin ProtocolCombo.ItemIndex:=ProtocolCombo.Items.IndexOf('GRBL'); ProtocolChanged(Self); end;
  if FindCmdLineSwitch('tcp') then begin ModeCombo.ItemIndex:=1; ModeChanged(Self); TCPClick(Self); end;
  UpdateViewTitle;
  UpdateStateBadge;
  UpdateConnectionControls;
  LayoutReady := True;
  OnResize := @LayoutChanged;
  LangChanged(Self);
  LayoutChanged(Self);
end;

procedure TMainForm.LayoutChanged(Sender: TObject);
begin
  { trocar o Parent dentro do alinhamento da LCL derruba a janela: agenda }
  if not LayoutReady or LayoutBusy then Exit;
  Application.RemoveAsyncCalls(Self);
  Application.QueueAsyncCall(@ApplyLayout, 0);
end;

procedure TMainForm.ApplyLayout(Data: PtrInt);
var Small: Boolean;
begin
  if not LayoutReady or LayoutBusy then Exit;
  LayoutBusy := True;
  try
    Small := ClientWidth < 1180 * HeaderBar.Height div 72;
    if Small <> Compact then
    begin
      Compact := Small;
      if Compact then
      begin
        LeftScroll.Parent := ControlsPage; LeftScroll.Align := alClient;
        Center.Parent := ViewPage; Center.Align := alClient;
        RightBar.Parent := LogPage; RightBar.Align := alClient;
        CompactPages.Visible := True;
        HeaderBar.Setup('SimuCNC','',sikCNC);
      end
      else
      begin
        CompactPages.Visible := False;
        LeftScroll.Parent := Self; LeftScroll.Align := alLeft;
        LeftScroll.Width := (SB_W+24)*HeaderBar.Height div 72;
        RightBar.Parent := Self; RightBar.Align := alRight;
        RightBar.Width := SB_W*HeaderBar.Height div 72;
        Center.Parent := Self; Center.Align := alClient;
        HeaderBar.Setup('SimuCNC','Simulador de equipamentos: impressora 3D, CNC router e CNC laser',sikCNC);
      end;
    end;
    HeaderResize(nil);
    ReflowToolbar;
    DroResize(Dro);
  finally
    LayoutBusy := False;
  end;
end;

procedure TMainForm.ToolbarResize(Sender: TObject);
begin
  if LayoutReady and not LayoutBusy then LayoutChanged(Self);
end;

procedure TMainForm.ReflowToolbar;
var X, Y, H, Gap, I: Integer;
    Items: array[0..5] of TControl;
begin
  if not Assigned(ResetButton) then Exit;
  Items[0]:=ViewButtons[0]; Items[1]:=ViewButtons[1]; Items[2]:=ViewButtons[2];
  Items[3]:=FrameCheck; Items[4]:=ConfigButton; Items[5]:=ResetButton;
  Gap:=Max(6,HeaderBar.Height div 9); X:=Gap; Y:=Gap; H:=0;
  for I:=Low(Items) to High(Items) do
  begin
    if Items[I] is TSuiteButton then
      Items[I].Width:=Max(84,Canvas.TextWidth(TSuiteButton(Items[I]).Caption)+42);
    if (X>Gap) and (X+Items[I].Width+Gap>Toolbar.ClientWidth) then
    begin X:=Gap; Inc(Y,H+Gap); H:=0; end;
    Items[I].Left:=X; Items[I].Top:=Y;
    Inc(X,Items[I].Width+Gap); H:=Max(H,Items[I].Height);
  end;
  Toolbar.Height:=Y+H+Gap;
end;

procedure TMainForm.DroResize(Sender: TObject);
var Pad, LineH, SecondX, TargetH: Integer;
begin
  if not LayoutReady or not Assigned(Dro) then Exit;
  Pad:=Max(8,HeaderBar.Height div 5);
  LineH:=Max(22,RealPositionLabel.Height+4);
  SecondX:=Max(RealPositionLabel.Width,RefPositionLabel.Width)+2*Pad;
  RealPositionLabel.Left:=Pad; RealPositionLabel.Top:=Pad div 2;
  RefPositionLabel.Left:=Pad; RefPositionLabel.Top:=Pad div 2+LineH;
  if (SecondX+Max(HomeStatusLabel.Width,RefIconLabel.Width)+Pad)<=Dro.ClientWidth then
  begin
    HomeStatusLabel.Left:=SecondX; HomeStatusLabel.Top:=RealPositionLabel.Top;
    RefIconLabel.Left:=SecondX; RefIconLabel.Top:=RefPositionLabel.Top;
    TargetH:=Pad+2*LineH;
  end
  else
  begin
    HomeStatusLabel.Left:=Pad; HomeStatusLabel.Top:=Pad div 2+2*LineH;
    RefIconLabel.Left:=Pad; RefIconLabel.Top:=Pad div 2+3*LineH;
    TargetH:=Pad+4*LineH;
  end;
  if Dro.Height<>TargetH then Dro.Height:=TargetH;
end;

{ Mesa padrao de cada equipamento (igual aos perfis do MultiCNC):
  impressora 220x220x250, router 3018 300x180x45, laser 400x400. }
procedure TMainForm.ApplyMachineDefaults;
var
  X, Y, Z: Double;
begin
  if not Assigned(View) then Exit;
  case MachineCombo.ItemIndex of
    1: begin X := 300; Y := 180; Z := 45; end;
    2: begin X := 400; Y := 400; Z := 10; end;
  else
    begin X := 220; Y := 220; Z := 250; end;
  end;
  View.SetBuildVolume(X, Y, Z);
  if Assigned(TCPMarlin) then TCPMarlin.SetBuildVolume(X, Y, Z);
  if Assigned(Device) then Device.Simulator.SetBuildVolume(X, Y, Z);
end;

procedure TMainForm.ProtocolChanged(Sender: TObject);
begin
  if Assigned(TCPWire) then TCPWire.Grbl:=not IsMarlin;
  if Assigned(SerialWire) then SerialWire.Grbl:=not IsMarlin;
  UpdateViewTitle;
end;

procedure TMainForm.UpdateViewTitle;
begin
  if Assigned(View) and (MachineCombo.ItemIndex >= 0) and (ProtocolCombo.ItemIndex >= 0) then
    View.InfoTitle := SuiteTr(MachineCombo.Items[MachineCombo.ItemIndex]) + '  |  ' +
      ProtocolCombo.Items[ProtocolCombo.ItemIndex];
end;
destructor TMainForm.Destroy;
begin
  Application.RemoveAsyncCalls(Self);
  Timer.Enabled:=False;
  TCP.OnDisconnect:=nil; TCP.Stop; Device.Close;
  FreeAndNil(TCPWire); FreeAndNil(SerialWire);
  inherited Destroy;
end;
procedure TMainForm.ViewClick(Sender:TObject);
begin case TControl(Sender).Tag of 0:View.ResetView;1:View.TopView;2:View.FrontView;end;end;
procedure TMainForm.FrameChanged(Sender:TObject);
begin View.ShowFrame:=FrameCheck.Checked;end;
procedure TMainForm.ResinClick(Sender:TObject);
var F:THalotSimForm;
begin
  if TCP.Active or Device.Serial.Active then Exit;
  F:=THalotSimForm.Create(nil);
  try F.ShowModal; finally F.Free; end;
  HeaderBar.SyncLanguage;
  LangChanged(Self);
end;
procedure TMainForm.ConfigClick(Sender:TObject);
var X,Y,Z:Double;
begin
  if TCP.Active or Device.Serial.Active then Exit;
  X := View.VolumeX;
  Y := View.VolumeY;
  Z := View.VolumeZ;
  if not TTableConfigForm.Execute(X, Y, Z) then Exit;
  View.SetBuildVolume(X,Y,Z);
  TCPMarlin.SetBuildVolume(X,Y,Z);
  Device.Simulator.SetBuildVolume(X,Y,Z);
  Log(Format('Mesa configurada: X %.1f mm, Y %.1f mm, Z %.1f mm',[X,Y,Z],InvariantFS));
end;
procedure TMainForm.Log(const S:string); begin LogMemo.Lines.Add(FormatDateTime('hh:nn:ss',Now)+'  '+Trim(S)); while LogMemo.Lines.Count>1000 do LogMemo.Lines.Delete(0); end;
procedure TMainForm.CaptureCommands(const Data:string);
var I:Integer; Line:string;
begin
  for I:=1 to Length(Data) do begin
    if Data[I] in [#10,#13] then begin
      Line:=Trim(CommandBuffer);CommandBuffer:='';
      if Line<>'' then begin
        CodeList.Items.Add(Line);
        while CodeList.Items.Count>2000 do CodeList.Items.Delete(0);
        CodeList.ItemIndex:=CodeList.Items.Count-1;CodeList.TopIndex:=Max(0,CodeList.Items.Count-15);
        if (Pos('$J=',UpperCase(Line))=1) and IsMarlin then
          Log('Jog GRBL recebido com SimuCNC em Marlin; altere o protocolo para GRBL.');
      end;
    end else if Length(CommandBuffer)<4096 then CommandBuffer:=CommandBuffer+Data[I];
  end;
end;
procedure TMainForm.UpdateLaserStatus;
begin
  if Assigned(LaserStatus) then
    if LaserPower>0 then LaserStatus.Caption:=Format(SuiteTr('Laser LIGADO  S%.0f (%.0f%%)'),[LaserPower,LaserPower/10],InvariantFS)
    else LaserStatus.Caption:=SuiteTr('Laser desligado');
end;
function TMainForm.IsMarlin:Boolean;
begin Result:=(ProtocolCombo.ItemIndex>=0) and (ProtocolCombo.Items[ProtocolCombo.ItemIndex]='Marlin'); end;
{ Enquadramento e comandos em tempo real são comuns aos dois transportes. }
procedure TMainForm.WireLine(Sender: TObject; const AText: string);
begin
  CaptureCommands(AText+#10);
end;

procedure TMainForm.SerialReceive(Sender:TObject; const AText:string);
begin
  Traffic(Device,'RX '+AText);
  SerialWire.Feed(AText);
end;

procedure TMainForm.Traffic(Sender:TObject; const AText:string);
begin
  if Copy(AText,1,4)='TX <' then Exit;
  Log(AText);
end;
procedure TMainForm.Motion(Sender:TObject; const A,B:TAIMarlinPosition; Material:Double);
var Power:Double;
begin
  { A potência vem do estado do simulador no instante do movimento,
    não das linhas recebidas antecipadamente. }
  if Sender is TAIMarlinSimulator then begin
    Power:=TAIMarlinSimulator(Sender).State.LaserPower;
    { GRBL em modo laser ($32=1): movimento rapido (G0) nunca queima. }
    if TAIMarlinSimulator(Sender).RapidMove then Power:=0;
  end
  else Power:=LaserPower;
  case MachineCombo.ItemIndex of
    1: begin
         { Router: potencia do spindle, inclusive em G0 (a fresa continua girando) }
         if Sender is TAIMarlinSimulator then Power:=TAIMarlinSimulator(Sender).State.LaserPower;
         View.AddCutMotion(A,B,Power,(Sender is TAIMarlinSimulator) and TAIMarlinSimulator(Sender).RapidMove);
       end;
    2: if Power>0 then View.AddLaserMotion(A,B,Power) else View.AddMotion(Sender,A,B,0);
  else
    View.AddMotion(Sender,A,B,Material);
  end;
end;
procedure TMainForm.PairClick(Sender:TObject);
var
  SetupPath, PortA, PortB, ErrText: string;
  Args: TStringList;
  {$IFDEF WINDOWS}
  SEI: TShellExecuteInfoW;
  VerbW, FileW, ParamsW, DirW: UnicodeString;
  ExitCode, WaitRes, LastErr: DWORD;
  {$ENDIF}
begin
  SetupPath := Trim(SetupEdit.Text);
  PortA := Trim(DeviceEdit.Text);
  PortB := Trim(PeerEdit.Text);
  if (SetupPath = '') or not FileExists(SetupPath) then
  begin
    Log('Falha ao criar par: setupc.exe nao encontrado em "' + SetupPath + '".');
    Exit;
  end;
  if not SameText(ExtractFileName(SetupPath), 'setupc.exe') then
  begin
    Log('Falha ao criar par: o executavel deve ser o setupc.exe do com0com.');
    Exit;
  end;
  Args := TStringList.Create;
  try
    if not TAIVirtualSerialPair.BuildCreateArguments(PortA, PortB, Args, ErrText) then
    begin
      Log('Falha ao criar par: ' + ErrText);
      Exit;
    end;
    PairManager.SetupExecutable := SetupPath;
    {$IFDEF WINDOWS}
    { SimuCNC executa como asInvoker; pede elevacao UAC sob demanda apenas para o setupc.exe. }
    FillChar(SEI, SizeOf(SEI), 0);
    VerbW := 'runas';
    FileW := UTF8Decode(ExpandFileName(SetupPath));
    ParamsW := UTF8Decode(Args[0] + ' ' + Args[1] + ' ' + Args[2]);
    DirW := UTF8Decode(ExtractFileDir(ExpandFileName(SetupPath)));
    SEI.cbSize := SizeOf(SEI);
    SEI.fMask := SEE_MASK_NOCLOSEPROCESS;
    SEI.Wnd := Handle;
    SEI.lpVerb := PWideChar(VerbW);
    SEI.lpFile := PWideChar(FileW);
    SEI.lpParameters := PWideChar(ParamsW);
    SEI.lpDirectory := PWideChar(DirW);
    SEI.nShow := SW_HIDE;
    if not ShellExecuteExW(@SEI) then
    begin
      LastErr := GetLastError;
      if LastErr = ERROR_CANCELLED then
        Log('Criacao de par cancelada: privilegio de administrador necessario para o com0com.')
      else
        Log('Falha ao solicitar elevacao para setupc.exe: ' + SysErrorMessage(LastErr));
      Exit;
    end;
    try
      WaitRes := WaitForSingleObject(SEI.hProcess, 30000);
      if WaitRes = WAIT_TIMEOUT then
      begin
        Log('Falha ao criar par: tempo esgotado aguardando setupc.exe.');
        Exit;
      end;
      ExitCode := 1;
      GetExitCodeProcess(SEI.hProcess, ExitCode);
      if ExitCode <> 0 then
      begin
        Log(Format('Falha ao criar par: setupc.exe retornou codigo %d.', [ExitCode]));
        Exit;
      end;
    finally
      if SEI.hProcess <> 0 then CloseHandle(SEI.hProcess);
    end;
    Log('Par virtual criado (elevado): ' + UpperCase(PortA) + ' <-> ' + UpperCase(PortB));
    {$ELSE}
    if PairManager.CreatePair(PortA, PortB) then
      Log('Par virtual criado: ' + PortA + ' <-> ' + PortB)
    else
      Log('Falha ao criar par: ' + PairManager.LastError + ' ' + PairManager.LastOutput);
    {$ENDIF}
  finally
    Args.Free;
  end;
end;

procedure TMainForm.UpdateConnectionControls;
var Busy: Boolean; I: Integer;
begin
  Busy:=TCP.Active or Device.Serial.Active;
  ModeCombo.Enabled:=not Busy;
  ProtocolCombo.Enabled:=not Busy;
  ConfigButton.Enabled:=not Busy;
  ResinButton.Enabled:=not Busy;
  for I:=Low(MachineButtons) to High(MachineButtons) do
    MachineButtons[I].Enabled:=not Busy;
  DeviceEdit.Enabled:=not Busy; BaudEdit.Enabled:=not Busy;
  PeerEdit.Enabled:=not Busy; SetupEdit.Enabled:=not Busy;
  HostEdit.Enabled:=not Busy; PortEdit.Enabled:=not Busy;
  ConnectButton.Enabled:=not TCP.Active;
  TCPButton.Enabled:=not Device.Serial.Active;
  PairButton.Enabled:=not Busy;
end;

procedure TMainForm.ConnectClick(Sender:TObject);
begin
  if TCP.Active then begin Log('Pare o servidor TCP antes de iniciar a serial.'); Exit; end;
  if Device.Serial.Active then
  begin
    Device.Close; SerialWire.Reset(False);
    ConnectButton.Caption:=SuiteTr('Iniciar serial');
    ConnectButton.SetLook(sbsSolid,clSuiteSuccess,sikPlay);
    Status.SimpleText:=SuiteTr('Porta virtual desligada'); Log('Porta fechada.');
  end
  else
  begin
    SerialWire.Grbl:=not IsMarlin;
    SerialWire.Reset(False); CommandBuffer:=''; CodeList.Clear; View.ClearPrint;
    if Device.Open(Trim(DeviceEdit.Text),StrToIntDef(BaudEdit.Text,115200)) then
    begin
      InitRouterStock(Device.Simulator);
      ConnectButton.Caption:=SuiteTr('Parar serial');
      ConnectButton.SetLook(sbsSoft,clSuiteDanger,sikStop);
      if IsMarlin then Status.SimpleText:=SuiteTr('Marlin virtual ativo em')+' '+DeviceEdit.Text
      else Status.SimpleText:=SuiteTr('Serial ativa em')+' '+DeviceEdit.Text;
      Log(Status.SimpleText);
    end
    else Log('Falha ao abrir porta: '+Device.LastError);
  end;
  UpdateConnectionControls;
  UpdateStateBadge;
end;
function TMainForm.GetActiveSimulator: TAIMarlinSimulator;
begin
  if TCP.Active then Result := TCPMarlin else Result := Device.Simulator;
end;

procedure TMainForm.SetSimHotendClick(Sender: TObject);
var Sim: TAIMarlinSimulator;
begin
  Sim := GetActiveSimulator;
  if Assigned(Sim) then
  begin
    Sim.SetHotendTarget(SpSimHotendTarget.Value);
    Log(Format('Simulador: Temperatura alvo do bico alterada para %d °C', [SpSimHotendTarget.Value]));
  end;
end;

procedure TMainForm.SetSimBedClick(Sender: TObject);
var Sim: TAIMarlinSimulator;
begin
  Sim := GetActiveSimulator;
  if Assigned(Sim) then
  begin
    Sim.SetBedTarget(SpSimBedTarget.Value);
    Log(Format('Simulador: Temperatura alvo da cama alterada para %d °C', [SpSimBedTarget.Value]));
  end;
end;

procedure TMainForm.SimCooldownClick(Sender: TObject);
var Sim: TAIMarlinSimulator;
begin
  Sim := GetActiveSimulator;
  if Assigned(Sim) then
  begin
    Sim.SetHotendTarget(0);
    Sim.SetBedTarget(0);
    SpSimHotendTarget.Value := 0;
    SpSimBedTarget.Value := 0;
    Log('Simulador: Aquecedores desligados (resfriamento acionado).');
  end;
end;

procedure TMainForm.SimInstantHeatClick(Sender: TObject);
var Sim: TAIMarlinSimulator;
begin
  Sim := GetActiveSimulator;
  if Assigned(Sim) then
  begin
    if Sim.State.HotendTarget > 0 then
      Sim.SetHotendActual(Sim.State.HotendTarget)
    else if SpSimHotendTarget.Value > 0 then
    begin
      Sim.SetHotendTarget(SpSimHotendTarget.Value);
      Sim.SetHotendActual(SpSimHotendTarget.Value);
    end;

    if Sim.State.BedTarget > 0 then
      Sim.SetBedActual(Sim.State.BedTarget)
    else if SpSimBedTarget.Value > 0 then
    begin
      Sim.SetBedTarget(SpSimBedTarget.Value);
      Sim.SetBedActual(SpSimBedTarget.Value);
    end;

    Log(Format('Simulador: Aquecimento instantâneo acionado (Bico=%.1f °C, Cama=%.1f °C).',
      [Sim.State.Hotend, Sim.State.Bed], InvariantFS));
  end;
end;

procedure TMainForm.InitRouterStock(Sim: TAIMarlinSimulator);
var
  OldResp: TAIMarlinResponseEvent;
  OldMot: TAIMarlinMotionEvent;
  STop: Double;
begin
  if (Sim = nil) or (MachineCombo.ItemIndex <> 1) or not Assigned(View) then Exit;
  STop := Math.Min(22.0, Math.Max(5.0, Double(View.VolumeZ) * 0.5));
  OldResp := Sim.OnResponse;
  OldMot := Sim.OnMotion;
  Sim.OnResponse := nil;
  Sim.OnMotion := nil;
  try
    Sim.AllowZ := True;
    Sim.Receive('G90' + #10 + Format('G0 Z%.2f F6000', [STop], InvariantFS) + #10);
    Sim.Advance(10);
    Sim.Receive('G92 Z0' + #10);
    Sim.Advance(0); { conclui G92 sem enviar ACK interno ao controlador }
    View.StockTop := STop;
    View.SetPosition(Sim.State.Position);
  finally
    Sim.OnMotion := OldMot;
    Sim.OnResponse := OldResp;
  end;
end;

procedure TMainForm.ResetClick(Sender:TObject);
begin
  LaserPower:=0; View.ClearPrint;
  CommandBuffer:='';
  if TCP.Active then begin TCPWire.Reset; InitRouterStock(TCPMarlin); end
  else begin SerialWire.Reset(Device.Serial.Active); InitRouterStock(Device.Simulator); end;
  if Assigned(SpSimHotendTarget) then SpSimHotendTarget.Value := 0;
  if Assigned(SpSimBedTarget) then SpSimBedTarget.Value := 0;
  Log('Simulador reiniciado.');
end;
procedure TMainForm.ClearClick(Sender:TObject); begin LogMemo.Clear; end;
procedure TMainForm.ModeChanged(Sender:TObject);
begin
  SerialPanel.Visible:=ModeCombo.ItemIndex=0;
  TCPPanel.Visible:=ModeCombo.ItemIndex=1;
end;
procedure TMainForm.MachineChanged(Sender:TObject);
begin
  if Assigned(TCP) and Assigned(Device) and (TCP.Active or Device.Serial.Active) then Exit;
  if Assigned(TCPWire) then TCPWire.Reset(False);
  if Assigned(SerialWire) then SerialWire.Reset(False);
  ProtocolCombo.Items.BeginUpdate;
  try
    ProtocolCombo.Items.Clear;
    if MachineCombo.ItemIndex=0 then begin
      ProtocolCombo.Items.Add('Marlin'); ProtocolCombo.Items.Add('GRBL'); ProtocolCombo.ItemIndex:=0;
    end else begin
      ProtocolCombo.Items.Add('GRBL'); ProtocolCombo.ItemIndex:=0;
    end;
  finally ProtocolCombo.Items.EndUpdate; end;
  LaserPower:=0;
  if Assigned(TemperaturePanel) then
  begin
    TemperaturePanel.Visible := MachineCombo.ItemIndex = 0;
    if TemperaturePanel.Visible then LeftBar.Height:=TemperaturePanel.Top+TemperaturePanel.Height+16
    else LeftBar.Height:=SerialPanel.Top+SerialPanel.Height+16;
  end;
  if Assigned(View) then begin
    View.MachineKind:=TSimMachineKind(MachineCombo.ItemIndex); View.Invalidate;
    if Assigned(TCPMarlin) then TCPMarlin.AllowZ:=MachineCombo.ItemIndex<>2;
    if Assigned(Device) then Device.Simulator.AllowZ:=MachineCombo.ItemIndex<>2;
  end;
  ApplyMachineDefaults;
  if Assigned(TCPMarlin) then InitRouterStock(TCPMarlin);
  if Assigned(Device) then InitRouterStock(Device.Simulator);
  UpdateMachineButtons;
  ProtocolChanged(Self);
  Log('Equipamento selecionado: '+MachineCombo.Items[MachineCombo.ItemIndex]+' / protocolo '+ProtocolCombo.Items[ProtocolCombo.ItemIndex]);
end;
procedure TMainForm.TCPClick(Sender:TObject);
var BindHost: string;
begin
  if TCP.Active then begin TCP.Stop; TCPWire.Reset(False); TCPResetPending:=False; end
  else begin
    if Device.Serial.Active then begin Log('Pare a serial antes de iniciar TCP.'); Exit; end;
    BindHost := Trim(HostEdit.Text);
    if BindHost = '' then begin BindHost := '127.0.0.1'; HostEdit.Text := BindHost; end;
    if not IsLoopbackHost(BindHost) then
    begin
      if Visible and not FindCmdLineSwitch('tcp') then
        if MessageDlg('Aviso de seguranca TCP',
          'O servidor TCP do SimuCNC nao possui autenticacao. Escutar em "' + BindHost +
          '" expoe o simulador fora desta maquina (127.0.0.1). Deseja continuar?',
          mtWarning, [mbYes, mbNo], 0) <> mrYes then Exit;
      Log('AVISO: servidor TCP sem autenticacao escutando fora de loopback (' + BindHost + ').');
    end;
    TCPWire.Grbl:=not IsMarlin; TCPWire.Reset(False);
    if not TCP.Start(BindHost,StrToIntDef(PortEdit.Text,0)) then begin
      Log('Falha TCP: '+TCP.LastError); Exit;
    end;
    Log('TCP escutando em '+BindHost+':'+PortEdit.Text);
  end;
  if TCP.Active then begin TCPButton.Caption:=SuiteTr('Parar TCP'); TCPButton.SetLook(sbsSoft,clSuiteDanger,sikStop); TCPButton.Hint:=SuiteTr('Para o servidor TCP e desconecta a controladora'); Status.SimpleText:=SuiteTr('Servidor TCP escutando - aguardando controladora'); end
  else begin TCPButton.Caption:=SuiteTr('Iniciar TCP'); TCPButton.SetLook(sbsSolid,clSuiteSuccess,sikPlay); TCPButton.Hint:=SuiteTr('Inicia o servidor TCP de G-code'); Status.SimpleText:=SuiteTr('Servidor TCP parado'); end;
  UpdateStateBadge;
  UpdateConnectionControls;
end;
function TMainForm.TCPPrintCommand(const Line:string):string;
var U,Token,Allowed:string; J,K,Code:Integer; C:Char; V,Spin:Double; FS:TFormatSettings;
    Seen:set of Char;
begin
  Result:=Line;
  U:=UpperCase(Trim(StripGCodeComments(Line)));
  if (U='') or (U[1]<>'M') then Exit;
  J:=2;K:=J;while (J<=Length(U)) and (U[J] in ['0'..'9']) do Inc(J);
  if not TryStrToInt(Copy(U,K,J-K),Code) then Exit;
  { Router: converte RPM (ex.: M3 S18000) para escala 0..1000 aceita pelo simulador }
  if (MachineCombo.ItemIndex = 1) and (Code in [3,4]) then
  begin
    J := PosEx('S', U, J);
    if J > 0 then
    begin
      K := J + 1;
      while (K <= Length(U)) and (U[K] in ['0'..'9', '+', '-', '.', ',', 'E']) do Inc(K);
      FS := DefaultFormatSettings; FS.DecimalSeparator := '.'; FS.ThousandSeparator := #0;
      Token := StringReplace(Copy(U, J + 1, K - J - 1), ',', '.', [rfReplaceAll]);
      if TryStrToFloat(Token, V, FS) and not IsNan(V) and not IsInfinite(V) and (V > 1000) then
      begin
        Spin := EnsureRange(V / 24.0, 1.0, 1000.0);
        Result := Copy(U, 1, J) + IntToStr(Round(Spin)) + Copy(U, K, MaxInt);
      end;
    end;
    Exit;
  end;
  if not IsMarlin then Exit;
  case Code of 73:Allowed:='PR';486:Allowed:='TS';200:Allowed:='D';else Exit;end;
  Seen:=[];FS:=DefaultFormatSettings;FS.DecimalSeparator:='.';FS.ThousandSeparator:=#0;
  while J<=Length(U) do begin
    if U[J] in [' ',#9] then begin Inc(J);Continue;end;
    C:=U[J];Inc(J);if (Pos(C,Allowed)=0) or (C in Seen) then Exit;Include(Seen,C);
    K:=J;while (J<=Length(U)) and (U[J] in ['0'..'9','-','+','.','E']) do Inc(J);
    Token:=Copy(U,K,J-K);if not TryStrToFloat(Token,V,FS) or IsNan(V) or IsInfinite(V) then Exit;
    if (Code=200) and (V<>0) then Exit;
    if (Code=73) and ((V<0) or (V>1e9) or ((C='P') and (V>100))) then Exit;
    if (Code=486) and ((V < -1) or (V > 1e9) or (Frac(V) <> 0)) then Exit;
  end;
  if Seen=[] then Exit;
  { Metadata and length-mode selection do not change simulated mechanics.
    Queue a zero dwell so their acknowledgement remains ordered AFTER motion.
    Volumetric E, mesh compensation, pressure advance and arcs remain unsupported. }
  Result:='G4 P0';
end;
procedure TMainForm.TCPData(Sender:TObject; const Data:string);
begin
  if IsMarlin or (Data <> '?') then Log('TCP RX '+Data);
  TCPWire.Feed(Data);
end;
procedure TMainForm.TCPResponse(Sender:TObject; const Data:string);
begin
  if TCP.Connected then TCP.Send(Data);
  if Copy(Data,1,1)<>'<' then Log('TCP TX '+Data);
end;
procedure TMainForm.TCPConnected(Sender:TObject);
begin
  TCPResetPending:=False; LaserPower:=0; Log('Controladora TCP conectada');
  Status.SimpleText:=SuiteTr('TCP conectado');CommandBuffer:='';CodeList.Clear; View.ClearPrint; TCPWire.Reset;
  InitRouterStock(TCPMarlin);
  UpdateStateBadge;
end;
procedure TMainForm.TCPDisconnected(Sender:TObject);
begin
  { A desconexão pode ocorrer dentro de OnResponse: adie Reset até sair
    de Advance/Feed para não alterar a fila do núcleo de forma reentrante. }
  LaserPower:=0; CommandBuffer:=''; TCPResetPending:=True; TCPMarlin.Pause;
  Log('Controladora TCP desconectada'); Status.SimpleText:=SuiteTr('TCP aguardando controladora');
  UpdateStateBadge;
end;
procedure TMainForm.Tick(Sender:TObject);
var NowTick: QWord; Dt: Double; Sim: TAIMarlinSimulator; RealPos, RefPos: TAIMarlinPosition;
    S, H: string; Col: TColor; DroDirty: Boolean;
begin
  NowTick:=GetTickCount64; Dt:=(NowTick-LastTick)/1000; LastTick:=NowTick;
  if Dt<0 then Dt:=0 else if Dt>0.2 then Dt:=0.2;
  if TCP.Active then
  begin
    TCP.Poll;
    if TCPResetPending then begin TCPWire.Reset(False); TCPResetPending:=False; end;
    if TCP.Connected then
    begin
      TCPMarlin.Advance(Dt);
      if TCP.Connected then TCPWire.Pump;
      if TCPResetPending then begin TCPWire.Reset(False); TCPResetPending:=False; end;
    end;
  end
  else if Device.Serial.Active then
  begin
    Device.Poll(Dt);
    if Device.Serial.Active then SerialWire.Pump
    else begin
      SerialWire.Reset(False); CommandBuffer:='';
      ConnectButton.Caption:=SuiteTr('Iniciar serial');
      ConnectButton.SetLook(sbsSolid,clSuiteSuccess,sikPlay);
      Status.SimpleText:=SuiteTr('Porta virtual desligada');
      UpdateConnectionControls; UpdateStateBadge;
    end;
  end;
  if TCP.Active then Sim := TCPMarlin else Sim := Device.Simulator;
  RealPos := Sim.State.Position;
  RefPos := Sim.WorkPosition;
  if not SameValue(LaserPower, Sim.State.LaserPower, 1e-6) then
  begin
    LaserPower := Sim.State.LaserPower;
    UpdateLaserStatus;
  end;
  View.SetToolState(Sim.State.LaserPower, Sim.RapidMove);
  View.SetTemperatures(Sim.State.Hotend, Sim.State.HotendTarget, Sim.State.Bed, Sim.State.BedTarget);
  { Router: o zero de trabalho em Z (G92) marca a superficie do bloco }
  if (MachineCombo.ItemIndex = 1) and Sim.G92Active and ((RealPos.Z - RefPos.Z) > 0.5) then
    View.StockTop := (RealPos.Z - RefPos.Z)
  else
    View.StockTop := 0;
  View.SetPosition(RealPos);
  if TCP.Active and (StateBadge <> nil) and
     ((TCP.Connected and (StateBadge.DotColor <> clSuiteSuccess)) or
      ((not TCP.Connected) and (StateBadge.DotColor = clSuiteSuccess))) then
    UpdateStateBadge;
  DroDirty := Assigned(Dro) and (Dro.ClientWidth <> FLastDroW);
  S := Format('MPos X %.3f  Y %.3f  Z %.3f mm', [RealPos.X, RealPos.Y, RealPos.Z], InvariantFS);
  if RealPositionLabel.Caption <> S then begin RealPositionLabel.Caption := S; DroDirty := True; end;
  S := Format('WPos X %.3f  Y %.3f  Z %.3f mm', [RefPos.X, RefPos.Y, RefPos.Z], InvariantFS);
  if RefPositionLabel.Caption <> S then begin RefPositionLabel.Caption := S; DroDirty := True; end;
  if Sim.G28HomeSet then
  begin
    S := Format('HOME G28: %.1f, %.1f, %.1f', [Sim.G28Home.X, Sim.G28Home.Y, Sim.G28Home.Z], InvariantFS);
    Col := RGBToColor(125, 211, 252);
    H := SuiteTr('Referência HOME armazenada (G28.1)') + Format(': X=%.3f, Y=%.3f, Z=%.3f',
      [Sim.G28Home.X, Sim.G28Home.Y, Sim.G28Home.Z], InvariantFS);
  end
  else
  begin
    S := SuiteTr('HOME G28: não definido');
    Col := clSuiteFaint;
    H := S;
  end;
  if (HomeStatusLabel.Caption <> S) or (HomeStatusLabel.Font.Color <> Col) then
  begin
    HomeStatusLabel.Caption := S; HomeStatusLabel.Font.Color := Col; HomeStatusLabel.Hint := H;
    DroDirty := True;
  end;
  if Sim.G92Active then
  begin
    S := SuiteTr('Origem: G92 ativa (zero da peça)');
    Col := RGBToColor(74, 222, 128);
    H := S;
  end
  else
  begin
    S := SuiteTr('Origem: zero físico');
    Col := clSuiteFaint;
    H := SuiteTr('Origem física da máquina ativa (sem deslocamento G92)');
  end;
  if (RefIconLabel.Caption <> S) or (RefIconLabel.Font.Color <> Col) then
  begin
    RefIconLabel.Caption := S; RefIconLabel.Font.Color := Col; RefIconLabel.Hint := H;
    DroDirty := True;
  end;
  if Assigned(TemperaturePanel) and TemperaturePanel.Visible then
  begin
    S := Format(SuiteTr('Bico: %.1f °C / %.0f °C'), [Sim.State.Hotend, Sim.State.HotendTarget], InvariantFS);
    if Sim.State.HotendTarget > 0 then
    begin
      if Abs(Sim.State.Hotend - Sim.State.HotendTarget) <= 2 then Col := $00008800 else Col := $000055CC;
    end
    else Col := clSuiteText;
    if (LblSimHotend.Caption <> S) or (LblSimHotend.Font.Color <> Col) then
    begin LblSimHotend.Caption := S; LblSimHotend.Font.Color := Col; end;

    S := Format(SuiteTr('Mesa: %.1f °C / %.0f °C'), [Sim.State.Bed, Sim.State.BedTarget], InvariantFS);
    if Sim.State.BedTarget > 0 then
    begin
      if Abs(Sim.State.Bed - Sim.State.BedTarget) <= 2 then Col := $00008800 else Col := $000055CC;
    end
    else Col := clSuiteText;
    if (LblSimBed.Caption <> S) or (LblSimBed.Font.Color <> Col) then
    begin LblSimBed.Caption := S; LblSimBed.Font.Color := Col; end;

    if (not SpSimHotendTarget.Focused) and (Round(Sim.State.HotendTarget) <> SpSimHotendTarget.Value) then
      SpSimHotendTarget.Value := Round(Sim.State.HotendTarget);
    if (not SpSimBedTarget.Focused) and (Round(Sim.State.BedTarget) <> SpSimBedTarget.Value) then
      SpSimBedTarget.Value := Round(Sim.State.BedTarget);

    if (Sim.State.HotendTarget > 0) or (Sim.State.BedTarget > 0) then
    begin
      if ((Sim.State.HotendTarget = 0) or (Abs(Sim.State.Hotend - Sim.State.HotendTarget) <= 2)) and
         ((Sim.State.BedTarget = 0) or (Abs(Sim.State.Bed - Sim.State.BedTarget) <= 2)) then
      begin S := SuiteTr('Temperatura estabilizada'); Col := $00008800; end
      else
      begin S := SuiteTr('Aquecendo...'); Col := $000055CC; end;
    end
    else
    begin S := SuiteTr('Aquecedores desligados'); Col := clSuiteMuted; end;
    if (LblSimTempStatus.Caption <> S) or (LblSimTempStatus.Font.Color <> Col) then
    begin LblSimTempStatus.Caption := S; LblSimTempStatus.Font.Color := Col; end;
  end;
  if DroDirty and Assigned(Dro) then
  begin
    FLastDroW := Dro.ClientWidth;
    DroResize(Dro);
  end;
end;
end.
