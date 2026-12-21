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
  multiarm_catalog, multiarm_program, multiarm_runner, multiarm_serialdriver, multiarm_main, multisuite_i18n, StdCtrls, Controls;

var
  Checks, Failures: Integer;
  F: TMultiArmForm;
  ShotDir, FN: string;
  I, N: Integer;
  Pose: TAIRobotJointValues;
  S: string;
  Last: TMAStep;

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
  F.Free;
  if Failures = 0 then
    Writeln('MultiArm UI: OK checks=', Checks)
  else
  begin
    Writeln('MultiArm UI: ', Failures, ' falha(s) em ', Checks, ' verificacoes');
    Halt(1);
  end;
end.
