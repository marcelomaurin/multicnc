program test_multiarm_ui;

{ Teste da interface nativa do MultiArm com o driver de teste (simulacao):
  abertura sem conexao, exemplo, validacao, conexao e habilitacao,
  execucao ate o fim, PARAR, perda de comunicacao e reconhecimento da falha,
  ensino de uma posicao e ida e volta do arquivo .marm.

  test_multiarm_ui [--shots <pasta>]  grava capturas de cada etapa (PNG). }

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Classes, SysUtils, Math, Forms, Graphics,
  airobot_model, airobot_driver, airobot_fakedriver,
  multiarm_catalog, multiarm_program, multiarm_runner, multiarm_serialdriver, multiarm_main, aijoystick, multiarm_joystick, multisuite_i18n, StdCtrls, Controls;

var
  Checks, Failures: Integer;
  F: TMultiArmForm;
  ShotDir, FN: string;
  I, N: Integer;
  JoyS: TMAJoystickSettings;
  InSt: TAIJoystickState;
  InitCount: Integer;
  Pose: TAIRobotJointValues;
  S: string;
  Last: TMAStep;
  ProbedPorts, LastConfirmMsg, DoctorPort: string;
  ConfirmCalls: Integer;
  ConfirmAnswer, FakeLinkOpened: Boolean;

type
  TUIFakeLink = class(TMALink)
  public
    Opened: Boolean;
    Sent: TStringList;
    constructor Create;
    destructor Destroy; override;
    function Open(out AError: string): Boolean; override;
    procedure Close; override;
    function IsOpen: Boolean; override;
    function Send(const AData: string; out AError: string): Boolean; override;
    procedure Poll; override;
    function Describe: string; override;
    procedure Push(const AData: string);
  end;

var
  LastUILink: TUIFakeLink = nil;

constructor TUIFakeLink.Create;
begin
  inherited Create;
  Sent := TStringList.Create;
end;

destructor TUIFakeLink.Destroy;
begin
  Sent.Free;
  if LastUILink = Self then LastUILink := nil;
  inherited Destroy;
end;

function TUIFakeLink.Open(out AError: string): Boolean;
begin
  AError := '';
  Opened := True;
  FakeLinkOpened := True;
  Result := True;
end;

procedure TUIFakeLink.Close;
begin
  Opened := False;
end;

function TUIFakeLink.IsOpen: Boolean;
begin
  Result := Opened;
end;

function TUIFakeLink.Send(const AData: string; out AError: string): Boolean;
begin
  AError := '';
  Sent.Add(Trim(AData));
  Result := True;
end;

procedure TUIFakeLink.Poll;
begin
end;

function TUIFakeLink.Describe: string;
begin
  Result := 'UI-FAKE';
end;

procedure TUIFakeLink.Push(const AData: string);
begin
  if Assigned(OnData) then OnData(AData);
end;

function FakeCreateUILink(const APort: string; ABaud: Integer): TMALink;
begin
  LastUILink := TUIFakeLink.Create;
  Result := LastUILink;
end;

procedure FakeListPorts(AList: TStrings);
begin
  AList.Clear;
  AList.Add('COM3');
  AList.Add('COM7');
end;

function FakeConfirmDetect(const ACaption, AMsg: string): Boolean;
begin
  Inc(ConfirmCalls);
  LastConfirmMsg := AMsg;
  Result := ConfirmAnswer;
end;

function FakeProbeDoctor(AForm: TObject; const APort: string; out AVersion: string): Boolean;
begin
  if ProbedPorts <> '' then ProbedPorts := ProbedPorts + ',';
  ProbedPorts := ProbedPorts + APort;
  Result := (DoctorPort <> '') and (APort = DoctorPort);
  if Result then AVersion := 'v1.2' else AVersion := '';
end;

procedure Check(Cond: Boolean; const Msg: string);
begin
  Inc(Checks);
  if not Cond then
  begin
    Inc(Failures);
    Writeln('FALHA: ', Msg);
  end;
end;

procedure Pump(AMs: Integer = 200);
var T0: QWord;
begin
  T0 := GetTickCount64;
  repeat
    Application.ProcessMessages;
    CheckSynchronize(0);
    Sleep(5);
  until GetTickCount64 - T0 >= QWord(AMs);
end;

procedure Shot(const Name: string);
var B: TBitmap; P: TPortableNetworkGraphic;
begin
  if ShotDir = '' then Exit;
  Pump(150);
  B := F.GetFormImage;
  P := TPortableNetworkGraphic.Create;
  try
    P.Assign(B);
    P.SaveToFile(IncludeTrailingPathDelimiter(ShotDir) + Name + '.png');
  finally
    P.Free;
    B.Free;
  end;
end;

function WaitRunner(ATimeoutMs: Integer): Boolean;
var T0: QWord;
begin
  T0 := GetTickCount64;
  while F.Runner.Busy and (GetTickCount64 - T0 < QWord(ATimeoutMs)) do Pump(20);
  Result := not F.Runner.Busy;
end;

begin
  ShotDir := '';
  for I := 1 to ParamCount - 1 do
    if ParamStr(I) = '--shots' then ShotDir := ParamStr(I + 1);
  if ShotDir <> '' then ForceDirectories(ShotDir);
  RequireDerivedFormResource := False;
  Application.Initialize;
  SuiteSetLang(slPtBR, False);
  Application.CreateForm(TMultiArmForm, F);
  F.Show;
  Pump;

  { abre sem conexao e sem movimento }
  Check(F.Driver.State = rdsDisconnected, 'abre desconectado');
  Check((F.Driver is TMADoctorDriver) and not F.Driver.Simulated, 'conexao comeca no driver real do Doctor');
  Check(F.Prog.Profile.Id = 'doctor.robo01', 'robo inicial e o Doctor');
  Check(HasTrack(F.Prog.Profile), 'Doctor comeca com a esteira');
  Check(F.Prog.Profile.AllowedMode = ramPhysicalAllowed, 'perfil do Doctor permite movimento fisico (com autorizacao)');
  Shot('1_robo');
  for I := 0 to F.ComponentCount - 1 do
    if (F.Components[I] is TScrollBox) and TScrollBox(F.Components[I]).IsVisible then
      TScrollBox(F.Components[I]).VertScrollBar.Position := 760;
  Application.ProcessMessages;
  Shot('1b_robo_firmware');

  { T2: procurar portas nao abre porta; detectar pergunta (padrao Nao) e preserva porta }
  MAListPorts := @FakeListPorts;
  MAConfirmDetect := @FakeConfirmDetect;
  MAProbeDoctor := @FakeProbeDoctor;
  try
    F.PortCombo.Text := 'COM5';
    F.FwPortCombo.Text := 'COM5';
    ProbedPorts := '';
    ConfirmCalls := 0;
    F.PortsRefreshClick(F.PortCombo);
    F.FwPortsClick(F.FwPortCombo);
    Check((ProbedPorts = '') and (ConfirmCalls = 0), 'Procurar portas nao abre nenhuma porta');
    Check((F.PortCombo.Items.Count = 2) and (F.PortCombo.Text = 'COM5'), 'Procurar portas lista e mantem porta escolhida');

    ConfirmAnswer := False;
    DoctorPort := 'COM7';
    ProbedPorts := '';
    ConfirmCalls := 0;
    F.DetectDoctorClick(nil);
    Check((ConfirmCalls = 1) and (Pos('COM3', LastConfirmMsg) > 0) and (Pos('COM7', LastConfirmMsg) > 0) and
      (Pos('reiniciar', LastConfirmMsg) > 0), 'Detectar pergunta mostrando as portas e avisando sobre reinicio');
    Check(ProbedPorts = '', 'resposta Nao nao abre nenhuma porta');
    Check((F.PortCombo.Text = 'COM5') and (F.FwPortCombo.Text = 'COM5'), 'resposta Nao mantem a porta escolhida');

    ConfirmAnswer := True;
    DoctorPort := '';
    ProbedPorts := '';
    F.DetectDoctorClick(nil);
    Check((Pos('COM3', ProbedPorts) > 0) and (Pos('COM7', ProbedPorts) > 0), 'Detectar com Sim testa as portas');
    Check((F.PortCombo.Text = 'COM5') and (F.FwPortCombo.Text = 'COM5'), 'sem Doctor mantem a porta escolhida');

    ConfirmAnswer := True;
    DoctorPort := 'COM7';
    ProbedPorts := '';
    F.DetectDoctorClick(nil);
    Check((Pos('COM7 - Doctor (v1.2)', F.PortCombo.Text) > 0) and
      (Pos('COM7 - Doctor (v1.2)', F.FwPortCombo.Text) > 0), 'Doctor achado quando existe');
  finally
    MAListPorts := nil;
    MAConfirmDetect := nil;
    MAProbeDoctor := nil;
  end;

  { T9: conectar ao Doctor pergunta (padrao Nao), usa pose BRACO: e espera MAN para ajuda }
  MAConfirmConnect := @FakeConfirmDetect;
  MACreateSerialLink := @FakeCreateUILink;
  try
    F.PortCombo.Text := 'COM7';
    ConfirmAnswer := False;
    FakeLinkOpened := False;
    LastUILink := nil;
    F.ConnectClick(nil);
    Check((F.Driver.State = rdsDisconnected) and (not FakeLinkOpened), 'T9 UI: Nao na confirmacao nao abre a porta');

    ConfirmAnswer := True;
    F.ConnectClick(nil);
    Check((F.Driver.State = rdsConnected) and (LastUILink <> nil) and LastUILink.Opened, 'T9 UI: Sim abre a porta');
    Check(SameValue(F.Driver.JointPositions[1], -89), 'T9 UI: pose inicial -89 apos conectar');
    F.EnableClick(nil);
    Check((F.Driver.State = rdsConnected) and (LastUILink.Sent.Count = 0), 'T9 UI: nao habilita nem envia antes de MAN para ajuda');
    LastUILink.Push('BRACO:1=100'#10'MAN para ajuda'#10);
    Pump(50);
    Check(SameValue(F.Driver.JointPositions[1], 10), 'T9 UI: pose segue BRACO:1=100');
    Check(TMASerialRobotDriver(F.Driver).BootReady, 'T9 UI: MAN para ajuda libera partida');
    { T3 UI: mensagem de PARAR muda entre protocolo sem parada (Doctor) e com parada }
    F.StopClick(nil);
    Check((Pos('termina no equipamento', F.StatusText) > 0) and (Pos('parada fisica', F.StatusText) > 0),
      'T3 UI: PARAR no Doctor avisa que movimento termina no equipamento: ' + F.StatusText);
    F.Driver.Disconnect;
    Pump;
  finally
    MAConfirmConnect := nil;
    MACreateSerialLink := nil;
  end;

  { exemplo e validacao }
  F.DemoClick(nil);
  Pump;
  Check(F.Prog.Count = 14, 'exemplo com 14 passos');
  Check(HasTrack(F.Prog.Profile) and (F.Prog.Profile.JointCount = 4), 'Doctor do exemplo sobre a esteira');
  F.ValidateClick(nil);
  Check(Pos('valida', F.StatusText) > 0, 'exemplo valido: ' + F.StatusText);
  Shot('2_sequencia');

  { executar sem habilitar e recusado }
  F.RunClick(nil);
  Check(not F.Runner.Busy, 'execucao recusada com o robo desconectado');

  { equipamento real desconectado: Habilitar leva a etapa Conexao, nada se move }
  F.EnableToggleClick(nil);
  Pump;
  Check(F.Driver.State = rdsDisconnected, 'sem conexao Habilitar nao liga o equipamento');
  Shot('2b_conexao');
  { simulacao: modo separado, fora da lista de drivers }
  F.SetSimulation(True);
  Check(F.Driver.Simulated, 'simulacao ligada pela barra');

  { conectar, habilitar e executar ate o fim }
  F.EnableToggleClick(nil);
  Pump;
  Check(F.Driver.State = rdsEnabled, 'conectado e habilitado');
  TAIRobotFakeDriver(F.Driver).TimeScale := 6;
  F.ShowStep(3);
  F.RunClick(nil);
  Pump(400);
  Check(F.Runner.Busy, 'sequencia em execucao');
  Shot('3_execucao');
  Check(WaitRunner(60000), 'sequencia termina');
  Check(F.Runner.State = mrsFinished, 'sequencia concluida: ' + F.Runner.Message);
  Last := F.Prog[F.Prog.Count - 1];
  Pose := F.Driver.JointPositions;
  Check((Length(Pose) = Length(Last.Joints)) and SameValue(Pose[0], Last.Joints[0], 0.05) and
    SameValue(Pose[1], Last.Joints[1], 0.05), 'robo termina na ultima pose ensinada');
  Check(SameValue(Pose[0], 225, 0.05), 'esteira volta ao meio do curso');
  Shot('4_concluida');

  { PARAR no meio }
  TAIRobotFakeDriver(F.Driver).TimeScale := 0.5;
  F.RunClick(nil);
  Pump(200);
  F.StopClick(nil);
  Pump;
  Check(F.Runner.State = mrsStopped, 'PARAR interrompe a sequencia');
  Check(Pos('Parado pelo operador', F.StatusText) > 0, 'T3 UI: PARAR em modo com parada usa mensagem padrao');
  Check(F.Driver.State = rdsEnabled, 'robo parado e ainda habilitado');

  { perda de comunicacao: a sequencia para e o robo fica em falha }
  F.RunClick(nil);
  Pump(200);
  F.LinkLossClick(nil);
  Pump(300);
  Check(F.Runner.State = mrsFailed, 'perda de comunicacao interrompe');
  Check(F.Driver.State = rdsFault, 'robo em falha');
  F.ShowStep(1);
  Shot('5_falha');
  F.ResetClick(nil);
  Pump;
  Check(F.Driver.State = rdsConnected, 'reconhecer falha volta desabilitado');

  { ensinar: grava a pose do robo }
  N := F.Prog.Count;
  F.ShowStep(2);
  F.RecordPoseClick(nil);
  Check(F.Prog.Count = N + 1, 'gravar posicao acrescenta um passo');
  Shot('6_manual');
  F.ShowStep(4);
  Check(Pos('MOVEJUNTAS=', F.ScriptText) > 0, 'script gerado da sequencia');
  F.SetScriptText('# teste'#10'VELOCIDADE=50'#10'MOVEESTEIRA=100'#10'MOVESERVO=1,120'#10'GARRA=100');
  S := F.TranslateScriptTo('doctor');
  Check((Pos('MOVESERVO=1,120', S) > 0) and (Pos('MOVESERVO=4,120', S) > 0), 'traduz para o Doctor: ' + S);
  S := F.TranslateScriptTo('ssc32');
  Check((Pos('#0P1833T2000', S) > 0) and (Pos('ERRO', S) > 0), 'SSC-32 traduz o servo e recusa a esteira: ' + S);
  S := F.TranslateScriptTo('gcode');
  Check(Pos('G1 B100.00', S) > 0, 'G-code leva a esteira ao eixo B: ' + S);
  Shot('7_script');

  { idioma: textos do MultiArm seguem o idioma da suite }
  SuiteSetLang(slDeDE, False);
  SuiteTranslateForm(F);
  F.ShowStep(1);
  Pump;
  S := '';
  for I := 0 to F.ComponentCount - 1 do
    if F.Components[I] is TControl then S := S + '|' + TControl(F.Components[I]).Caption;
  Check((Pos('|Verbinden', S) > 0) and (Pos('|Ausführen', S) > 0) and (Pos('Simulation (ohne Gerät)', S) > 0),
    'interface traduzida para o alemao');
  Shot('8_deutsch');
  SuiteSetLang(slPtBR, False);
  SuiteTranslateForm(F);
  S := '';
  for I := 0 to F.ComponentCount - 1 do
    if F.Components[I] is TControl then S := S + '|' + TControl(F.Components[I]).Caption;
  Check(Pos('|Conectar', S) > 0, 'volta ao portugues');
  F.ScriptToSequence;
  Check(F.Prog.Count = 3, 'script vira 3 passos na sequencia: ' + F.StatusText);
  N := F.Prog.Count;

  { ida e volta do arquivo }
  FN := GetTempDir + 'test_multiarm_ui.marm';
  F.Prog.SaveToFile(FN);
  F.Driver.Disconnect;
  Pump;
  Check(F.OpenFile(FN), 'abre o .marm salvo');
  Check(F.Prog.Count = N, 'arquivo com todos os passos');
  DeleteFile(FN);

  F.Prog.Modified := False;
  { T5: controle manual por joystick }
  F.SetSimulation(True);
  if F.Driver.State = rdsDisconnected then F.Driver.Connect;
  if F.Driver.State = rdsConnected then F.Driver.Enable;
  F.ShowStep(PAGE_MANUAL);
  Pump;
  JoyS := DefaultMAJoystickSettings;
  JoyS.Enabled := True;
  JoyS.DeviceID := 'fake-ui-joy';
  JoyS.SafetyButton := ajLB;
  JoyS.RecordButton := ajY;
  JoyS.JointAxes[0] := 0;
  JoyS.DeadZone := 0.20;
  JoyS.StepDeg := 8.0;
  F.ApplyJoystickSettings(JoyS);
  F.SaveSettings;
  F.LoadSettings;
  Check(F.JoySettings.Enabled and (F.JoySettings.SafetyButton = ajLB),
    'T5 UI: configuracao do joystick salva e relida');

  InitCount := F.Prog.Count;
  InSt := Default(TAIJoystickState);
  InSt.Connected := True;
  InSt.DeviceID := 'fake-ui-joy';
  InSt.Axes[0] := 0.8;
  F.StepJoystick(InSt, 100);
  Check(not F.JoyControl.OwnMotion, 'T5 UI: sem seguranca nao envia');

  InSt.Controls[ajLB] := True;
  InSt.Axes[0] := 0.15;
  F.StepJoystick(InSt, 200);
  Check(not F.JoyControl.OwnMotion, 'T5 UI: zona morta nao envia');

  InSt.Axes[0] := 1.0;
  InSt.Controls[ajY] := True;
  F.StepJoystick(InSt, 300);
  Check(F.JoyControl.OwnMotion, 'T5 UI: envia movimento com seguranca ativa');
  Check(F.Prog.Count = InitCount + 1, 'T5 UI: botao Gravar posicao registra passo');

  InSt.Controls[ajLB] := False;
  F.StepJoystick(InSt, 400);
  Check(not F.JoyControl.OwnMotion, 'T5 UI: soltar seguranca para envio');

  { T6: ponto de parada e desfazer/refazer na sequencia }
  F.ShowStep(PAGE_SEQ);
  Pump;
  Check(F.Prog.Count > 0, 'T6 UI: sequencia tem passos');
  F.BreakCheck.Checked := True;
  Pump;
  Check(F.Prog[F.Prog.Count - 1].Breakpoint, 'T6 UI: marca ponto de parada no passo');
  F.UndoSequence;
  Pump;
  Check(not F.Prog[F.Prog.Count - 1].Breakpoint, 'T6 UI: desfazer remove ponto de parada');
  F.RedoSequence;
  Pump;
  Check(F.Prog[F.Prog.Count - 1].Breakpoint, 'T6 UI: refazer restaura ponto de parada');

  F.Prog.Modified := False;
  F.Free;
  if Failures = 0 then
    Writeln('MultiArm UI: OK checks=', Checks)
  else
  begin
    Writeln('MultiArm UI: ', Failures, ' falha(s) em ', Checks, ' verificacoes');
    Halt(1);
  end;
end.
