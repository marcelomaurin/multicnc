program test_multiarm_core;

{ MultiArm - nucleo sem interface: catalogo, sequencia (.marm) e executor
  sobre o driver de teste da biblioteca CHATGPT. Nenhum equipamento fisico. }

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Classes, SysUtils, Math, airobot_model, airobot_driver, airobot_fakedriver,
  multiarm_catalog, multiarm_program, multiarm_runner, multiarm_doctor_track;

var
  Passed: Integer;

procedure Check(B: Boolean; const Msg: string);
begin
  if not B then begin Writeln('FAIL: ', Msg); Halt(1); end;
  Inc(Passed);
end;

function Q(const V: array of Double): TAIRobotJointValues;
var I: Integer;
begin
  SetLength(Result, Length(V));
  for I := 0 to High(V) do Result[I] := V[I];
end;

procedure TestCatalog;
var I, Profiles: Integer; M: TAIRobotModel; E: TMACatalogEntry; Errs: TStringList; F: TAIRobotPoses;
begin
  M := TAIRobotModel.Create; Errs := TStringList.Create;
  try
    Profiles := 0;
    Check(CatalogCount >= 4, 'catalogo com ao menos 4 entradas');
    for I := 0 to CatalogCount - 1 do
    begin
      E := CatalogEntry(I);
      Check(CatalogIndexOf(E.Id) = I, 'id unico: ' + E.Id);
      if not BuildCatalogModel(I, M) then
      begin
        Check(not E.HasProfile, 'entrada sem perfil declarada: ' + E.Id);
        Continue;
      end;
      Inc(Profiles);
      if not M.Validate(Errs) then Writeln(Errs.Text);
      Check(Errs.Count = 0, 'perfil valido ' + E.Id);
      Check(M.Id = E.Id, 'id do perfil = id do catalogo');
      Check(M.AllowedMode = ramSimulationOnly, 'catalogo nunca libera movimento fisico: ' + E.Id);
      F := M.JointFrames(M.HomePosition);
      Check(Length(F) = M.JointCount + 1, 'referenciais + TCP');
      Check(F[High(F)].P.Z > 0, 'TCP acima da bancada na posicao inicial: ' + E.Id);
    end;
    Check(Profiles >= 4, 'quatro perfis cinematicos');
    Check(not CatalogEntry(CatalogIndexOf('generic.delta3')).HasProfile, 'delta so como descricao');
    Check(not BuildCatalogModel(CatalogIndexOf('generic.delta3'), M), 'delta nao gera perfil serial');
  finally Errs.Free; M.Free; end;
end;

procedure TestProgram;
var M: TAIRobotModel; P, P2: TMAProgram; Errs: TStringList; Err, FN: string; S: TMAStep;
begin
  M := TAIRobotModel.Create; P := TMAProgram.Create; P2 := TMAProgram.Create; Errs := TStringList.Create;
  try
    BuildCatalogModel(CatalogIndexOf('doctor.robo01'), M);
    RemoveTrack(M);   { braco sem esteira: 4 juntas }
    P.SetProfile(M);
    P.Name := 'Pega e coloca';
    P.Add(MoveStep('Aproximar', Q([10, 40, -80, -20]), 0.5));
    P.Add(GripperStep('Abrir', 25));
    P.Add(WaitStep('Assentar', 120));
    P.Add(MoveStep('Levar', Q([-30.25, 55, -85, -10]), 1));
    Check(P.Count = 4, 'quatro passos');
    if not P.Validate(M, Errs) then Writeln(Errs.Text);
    Check(Errs.Count = 0, 'sequencia valida');
    Check(Pos('MoveJoints([10, 40, -80, -20], 0.50);', P.ToPascalPreview) > 0, 'previa Pascal');

    { ida e volta sem perder posicoes, parametros, ordem e tempo }
    FN := GetTempDir + 'test_multiarm_core.marm';
    P.SaveToFile(FN);
    Check(not P.Modified, 'salvar limpa a alteracao');
    Check(P2.LoadFromFile(FN, Err), 'abrir: ' + Err);
    DeleteFile(FN);
    Check(P2.Name = 'Pega e coloca', 'nome');
    Check(P2.Count = 4, 'quantidade');
    Check(P2.RobotId = 'doctor.robo01', 'perfil embutido');
    Check(P2.Profile.JointCount = 4, 'juntas do perfil');
    S := P2[3];
    Check((S.Kind = mskMove) and SameValue(S.Joints[0], -30.25) and SameValue(S.Speed, 1), 'passo de movimento');
    Check((P2[1].Kind = mskGripper) and SameValue(P2[1].Gripper, 25), 'passo de garra');
    Check((P2[2].Kind = mskWait) and (P2[2].WaitMs = 120), 'passo de espera');
    Check(P2.ToJSON = P.ToJSON, 'JSON identico apos ida e volta');

    { edicao }
    P2.Move(3, 0);
    Check(P2[0].Name = 'Levar', 'mover passo');
    P2.Delete(0);
    Check((P2.Count = 3) and (P2[0].Name = 'Aproximar'), 'excluir passo');

    { validacao antes da transmissao }
    P.Add(MoveStep('Fora', Q([0, 0, 0, 120]), 0.5));
    Check(not P.Validate(M, Errs), 'limite de junta recusado');
    P.Delete(P.Count - 1);
    P.Add(MoveStep('Juntas', Q([0, 0]), 0.5));
    Check(not P.Validate(M, Errs), 'quantidade de juntas recusada');
    P.Delete(P.Count - 1);
    P.Add(GripperStep('Garra', 99));
    Check(not P.Validate(M, Errs), 'curso da garra recusado');
    P.Delete(P.Count - 1);
    P.Add(MoveStep('Vel', Q([0, 0, 0, 0]), 0));
    Check(not P.Validate(M, Errs), 'velocidade zero recusada');
    P.Delete(P.Count - 1);

    { arquivo invalido nao altera o que esta aberto }
    Check(not P2.LoadFromJSON('{"format":"Outro"}', Err), 'formato errado recusado');
    Check(not P2.LoadFromJSON('{"format":"MultiArm.Program","schema_version":2}', Err), 'versao futura recusada');
    Check(not P2.LoadFromJSON('{"format":"MultiArm.Program","schema_version":1,"profile":' + M.ToJSON +
      ',"steps":[{"kind":"voar"}]}', Err), 'passo desconhecido recusado');
    Check(not P2.LoadFromJSON('nao e json', Err), 'texto qualquer recusado');
    Check(P2.Count = 3, 'sequencia aberta preservada apos erro');
  finally Errs.Free; P2.Free; P.Free; M.Free; end;
end;

procedure TestTrack;
var M, M2: TAIRobotModel; P: TMAProgram; Err: string; F0, F1: TAIRobotPoses; Q0: TAIRobotJointValues; Errs: TStringList;
begin
  M := TAIRobotModel.Create; M2 := TAIRobotModel.Create; P := TMAProgram.Create;
  try
    { o Doctor vem com esteira; os genericos nao }
    BuildCatalogModel(CatalogIndexOf('doctor.robo01'), M);
    Check(HasTrack(M) and (M.JointCount = 5), 'Doctor com esteira: 5 juntas');
    Check(SameValue(TrackLength(M), 450) and SameValue(M.Joints[0].HomeValue, 225), 'curso medido da esteira do Doctor (450 mm, inicio no meio)');
    Check(M.Joints[0].Kind = jkPrismatic, 'esteira e prismatica');
    BuildCatalogModel(CatalogIndexOf('generic.articulated6'), M2);
    Check(not HasTrack(M2) and (M2.JointCount = 6), 'articulado sem esteira');

    { a esteira leva o braco inteiro: so a coordenada ao longo dela muda }
    Q0 := M.HomePosition;
    F0 := M.JointFrames(Q0);
    Q0[0] := Q0[0] + 100;
    F1 := M.JointFrames(Q0);
    Check(SameValue(F1[High(F1)].P.Y - F0[High(F0)].P.Y, 100, 1e-6) and
      SameValue(F1[High(F1)].P.X, F0[High(F0)].P.X, 1e-6) and SameValue(F1[High(F1)].P.Z, F0[High(F0)].P.Z, 1e-6),
      'mover 100 mm na esteira desloca o TCP 100 mm');

    { acrescentar e retirar em qualquer braco }
    AddTrack(M2, 800);
    Check(HasTrack(M2) and (M2.JointCount = 7) and SameValue(TrackLength(M2), 800), 'esteira acrescentada ao articulado');
    Check(M2.Joints[1].Name = 'J1 Base', 'juntas originais preservadas em ordem');
    AddTrack(M2, 300);
    Check((M2.JointCount = 7) and SameValue(TrackLength(M2), 300), 'trocar o curso nao duplica a esteira');
    RemoveTrack(M2);
    Check(not HasTrack(M2) and (M2.JointCount = 6) and (M2.Joints[0].Name = 'J1 Base'), 'esteira retirada');
    Check(M2.Id = 'generic.articulated6', 'perfil preservado');

    { sequencia acompanha a esteira }
    RemoveTrack(M);
    P.SetProfile(M);
    P.Add(MoveStep('A', Q([10, 40, -80, -20]), 0.5));
    P.Add(WaitStep('W', 10));
    Check(P.InsertJointValue(0, 4, 250) = 1, 'um passo ganhou a esteira');
    Check((Length(P[0].Joints) = 5) and SameValue(P[0].Joints[0], 250) and SameValue(P[0].Joints[1], 10), 'valor da esteira na frente');
    AddTrack(M, 500);
    P.SetProfile(M);
    Errs := TStringList.Create;
    try Check(P.Validate(M, Errs), 'sequencia valida com a esteira'); finally Errs.Free; end;
    Check(P.LoadFromJSON(P.ToJSON, Err) and HasTrack(P.Profile), 'esteira sobrevive ao arquivo: ' + Err);
    Check(P.RemoveJointValue(0, 5) = 1, 'retirar a esteira ajusta o passo');
    Check((Length(P[0].Joints) = 4) and SameValue(P[0].Joints[0], 10), 'juntas do braco preservadas');
  finally P.Free; M2.Free; M.Free; end;
end;

procedure TestDoctorTrack;
var R: TDoctorTrackReader; Mm: Double; Err: string;
begin
  R := TDoctorTrackReader.Create;
  try
    Check(DOCTOR_CMD_TRAVEL = 'POSFIMSERVA'#10, 'consulta termina so com LF');
    Check(DOCTOR_CMD_CALIBRATE = 'CALIBRACAO'#10, 'calibracao termina so com LF');
    { respostas em pedacos, com CRLF, e o valor impresso durante a calibracao }
    R.Feed('flgFIMA1=ON'#13#10'POSFIMSE');
    Check(R.TravelCount = 0, 'linha incompleta ainda nao conta');
    R.Feed('RVA=3150'#13#10'CALIBRACAO'#13#10'POSFIMSERVA=3200'#10'flgComando=false'#10);
    Check((R.TravelCount = 2) and (R.TravelSteps = 3200), 'vale o ultimo POSFIMSERVA=');
    Check(not R.UnknownCommand, 'sem comando desconhecido');
    Check(R.DoneCount = 1, 'fim de comando contado');
    R.Feed('Cmd nao reconhecido'#10'POSFIMSERVA=abc'#10);
    Check(R.UnknownCommand and (R.TravelSteps = 3200), 'texto invalido nao muda o curso');
    R.Reset;
    Check((R.TravelCount = 0) and (R.TravelSteps = 0), 'reset');

    Check(DoctorTravelMm(3200, 0.15, Mm, Err) and SameValue(Mm, 480), 'passos x mm por passo');
    Check(not DoctorTravelMm(0, 0.15, Mm, Err) and (Pos('calibrada', Err) > 0), 'curso zero pede calibracao');
    Check(not DoctorTravelMm(3200, 0, Mm, Err), 'sem mm por passo recusa');
    Check(not DoctorTravelMm(3200, 10, Mm, Err), 'curso absurdo recusado');
  finally R.Free; end;
end;

procedure RunUntilDone(R: TMARunner; ATimeoutMs: Integer);
var T0: QWord;
begin
  T0 := GetTickCount64;
  while R.State = mrsRunning do
  begin
    CheckSynchronize(0);
    R.Poll;
    Sleep(2);
    if GetTickCount64 - T0 > QWord(ATimeoutMs) then Break;
  end;
end;

procedure TestRunner;
var
  M: TAIRobotModel; P: TMAProgram; D: TAIRobotFakeDriver; R: TMARunner; Pos: TAIRobotJointValues;
  Sent: Integer;
begin
  M := TAIRobotModel.Create; P := TMAProgram.Create;
  D := TAIRobotFakeDriver.Create(nil);
  R := TMARunner.Create(D, P);
  try
    D.EventMode := remDirect;
    D.TimeScale := 50;
    BuildCatalogModel(CatalogIndexOf('doctor.robo01'), M);
    RemoveTrack(M);   { braco sem esteira: 4 juntas }
    P.SetProfile(M);
    P.Add(MoveStep('A', Q([20, 30, -60, 0]), 1));
    P.Add(GripperStep('Fechar', 5));
    P.Add(WaitStep('Espera', 20));
    P.Add(MoveStep('B', Q([-20, 45, -70, -10]), 1));
    Check(D.SetModel(M), 'perfil no driver');

    Check(not R.Start(0, 1, False), 'sem conexao nao executa');
    Check(D.Connect and D.Enable, 'driver de teste conectado e habilitado');

    Check(R.Start(0, 2, False), 'inicia: ' + R.Message);
    RunUntilDone(R, 20000);
    Check(R.State = mrsFinished, 'concluida: ' + R.Message);
    Check(R.Cycle = 2, 'duas repeticoes');
    Pos := D.JointPositions;
    Check(SameValue(Pos[0], -20, 0.01) and SameValue(Pos[3], -10, 0.01), 'termina na ultima pose');
    Check(SameValue(D.GripperValue, 5, 0.01), 'garra na posicao gravada');
    Check(D.Transmissions = 6, Format('3 comandos x 2 repeticoes transmitidos (%d)', [D.Transmissions]));

    { passo a passo }
    Check(R.Start(0, 1, True), 'passo a passo inicia');
    RunUntilDone(R, 10000);
    Check((R.State = mrsPaused) and (R.CurrentIndex = 1), 'para apos o primeiro passo');
    Check(R.Continue, 'continua');
    RunUntilDone(R, 10000);
    Check((R.State = mrsPaused) and (R.CurrentIndex = 2), 'para apos o segundo passo');
    R.Stop;
    Check(R.State = mrsStopped, 'parar encerra');

    { sequencia invalida: nada e transmitido }
    Sent := D.Transmissions;
    P.Add(MoveStep('Fora', Q([0, 0, 0, 170]), 1));
    Check(not R.Start(0, 1, False), 'sequencia invalida nao comeca');
    Check(D.Transmissions = Sent, 'nada transmitido com passo invalido');
    P.Delete(P.Count - 1);

    { falha de comunicacao no meio interrompe }
    D.TimeScale := 0.05;
    Check(R.Start(0, 1, False), 'inicia para teste de falha');
    D.SimulateLinkLoss;
    RunUntilDone(R, 5000);
    Check(R.State = mrsFailed, 'perda de comunicacao interrompe a sequencia');
    Check(D.State = rdsFault, 'robo em falha');
    Check(not R.Start(0, 1, False), 'nao reinicia em falha');
  finally
    R.Free;
    D.Free;
    P.Free;
    M.Free;
  end;
end;

begin
  TestCatalog;
  TestProgram;
  TestTrack;
  TestDoctorTrack;
  TestRunner;
  Writeln('MultiArm core: OK checks=', Passed);
end.
