program test_multiarm_core;

{ MultiArm - nucleo sem interface: catalogo, sequencia (.marm) e executor
  sobre o driver de teste da biblioteca CHATGPT. Nenhum equipamento fisico. }

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Classes, SysUtils, Math, airobot_model, airobot_driver, airobot_fakedriver,
  multiarm_catalog, multiarm_program, multiarm_runner, multiarm_doctor_track,
  multiarm_protocol, multiarm_script, multiarm_table, multiarm_serialdriver, multiarm_pascal,
  aijoystick, multiarm_joystick;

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
      { so o Doctor, que tem driver real, libera movimento fisico (ainda exige autorizacao do operador) }
      Check((M.AllowedMode = ramPhysicalAllowed) = (E.Id = 'doctor.robo01'), 'movimento fisico so no perfil com driver real: ' + E.Id);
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
    P.Add(MoveStep('Aproximar', Q([10, 40, -80]), 0.5));
    P.Add(GripperStep('Abrir', 25));
    P.Add(WaitStep('Assentar', 120));
    P.Add(MoveStep('Levar', Q([-30.25, 55, -85]), 1));
    Check(P.Count = 4, 'quatro passos');
    if not P.Validate(M, Errs) then Writeln(Errs.Text);
    Check(Errs.Count = 0, 'sequencia valida');
    Check(Pos('Robo.MoverJuntas([100, 130, 10]);', SequenceToPascal(P)) > 0, 'previa Pascal');

    { ida e volta sem perder posicoes, parametros, ordem e tempo }
    FN := GetTempDir + 'test_multiarm_core.marm';
    P.SaveToFile(FN);
    Check(not P.Modified, 'salvar limpa a alteracao');
    Check(P2.LoadFromFile(FN, Err), 'abrir: ' + Err);
    DeleteFile(FN);
    Check(P2.Name = 'Pega e coloca', 'nome');
    Check(P2.Count = 4, 'quantidade');
    Check(P2.RobotId = 'doctor.robo01', 'perfil embutido');
    Check(P2.Profile.JointCount = 3, 'juntas do perfil');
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
    P.Add(MoveStep('Fora', Q([0, 0, 120]), 0.5));
    Check(not P.Validate(M, Errs), 'limite de junta recusado');
    P.Delete(P.Count - 1);
    P.Add(MoveStep('Juntas', Q([0, 0]), 0.5));
    Check(not P.Validate(M, Errs), 'quantidade de juntas recusada');
    P.Delete(P.Count - 1);
    P.Add(GripperStep('Garra', 99));
    Check(not P.Validate(M, Errs), 'curso da garra recusado');
    P.Delete(P.Count - 1);
    P.Add(MoveStep('Vel', Q([0, 0, 0]), 0));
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
    Check(HasTrack(M) and (M.JointCount = 4), 'Doctor com esteira: 4 juntas');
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
    P.Add(MoveStep('A', Q([10, 40, -80]), 0.5));
    P.Add(WaitStep('W', 10));
    Check(P.InsertJointValue(0, 3, 250) = 1, 'um passo ganhou a esteira');
    Check((Length(P[0].Joints) = 4) and SameValue(P[0].Joints[0], 250) and SameValue(P[0].Joints[1], 10), 'valor da esteira na frente');
    AddTrack(M, 500);
    P.SetProfile(M);
    Errs := TStringList.Create;
    try Check(P.Validate(M, Errs), 'sequencia valida com a esteira'); finally Errs.Free; end;
    Check(P.LoadFromJSON(P.ToJSON, Err) and HasTrack(P.Profile), 'esteira sobrevive ao arquivo: ' + Err);
    Check(P.RemoveJointValue(0, 4) = 1, 'retirar a esteira ajusta o passo');
    Check((Length(P[0].Joints) = 3) and SameValue(P[0].Joints[0], 10), 'juntas do braco preservadas');
  finally P.Free; M2.Free; M.Free; end;
end;

{ comandos que sairiam para a placa; 0 = recusado }
function PassosDoctor(const ACmd: string): Integer;
var L: TMAScriptLines; Items: TMATransItems; E, W: TStringList; Lib: TMAProtocolLibrary; M: TAIRobotModel;
begin
  E := TStringList.Create; W := TStringList.Create; Lib := TMAProtocolLibrary.Create; M := TAIRobotModel.Create;
  try
    BuildCatalogModel(CatalogIndexOf('doctor.robo01'), M);
    if ParseScript(ACmd, nil, L, E) and
      TranslateScript(L, Lib.FindDialect('doctor'), ContextFromModel(M, 0.01), Items, E, W) then Result := Length(Items)
    else Result := 0;
  finally E.Free; W.Free; Lib.Free; M.Free; end;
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
    Check((R.TravelCount = 0) and (R.TravelSteps = 0) and not R.IsDoctor, 'reset');
    R.Feed('Starting modules...'#13#10'Bem vindo'#13#10'DOCTOR - Automacao Laboratorial'#13#10'Versao:0.10'#13#10);
    Check(R.IsDoctor and (R.Version = '0.10'), 'detecta banner e versao do Doctor');
    { o que o firmware da placa imprime numa CALIBRACAO inteira }
    R.Reset;
    R.Feed('Iniciando Calibracao'#10'Retornando carro'#10'posSERVA=0'#10'flgComando=false'#10'Avancando carro'#10 +
      'FLGFIMA2=ON'#10'POSFIMSERVA=9050'#10'Retornando carro'#10'FLGFIMA2=OFF'#10'POSFIMSERVA=8950'#10'flgComando=false'#10);
    Check(not R.CalibrationDone and (R.DoneCount = 2), 'calibracao: confirmacao adiantada nao e o fim');
    R.Feed('Fim de calibracao'#10'flgComando=false'#10);
    Check(not R.CalibrationDone, 'calibracao: espera a consulta feita depois dela');
    R.Feed('POSFIMSERVA=8950'#10'flgComando=false'#10);
    Check(R.CalibrationDone and (R.MaxTravelSteps = 9050) and (R.TravelSteps = 8950), 'calibracao: vale o encosto no fim de curso');
    Check(PassosDoctor('MOVEPASSO=32767') = 1, 'esteira: 32767 passos vao');
    Check(PassosDoctor('MOVEPASSO=32768') = 0, 'esteira: passo que viraria negativo na placa e recusado');
    R.Reset;
    Check(not R.CalibrationDone and (R.MaxTravelSteps = 0), 'calibracao: reset');
    R.Feed('flgComando=false'#10);
    Check(not R.IsDoctor, 'flgComando isolado nao identifica Doctor');
    R.Feed('POSFIMSERVA=0'#10);
    Check(R.IsDoctor, 'POSFIMSERVA identifica Doctor');
    Check(ExtractSerialPortName('COM3 - Doctor (0.10)') = 'COM3', 'extrai porta com rotulo');
    Check(ExtractSerialPortName('  COM12  ') = 'COM12', 'extrai porta limpa');

    Check(DoctorTravelMm(3200, 0.15, Mm, Err) and SameValue(Mm, 480), 'passos x mm por passo');
    Check(not DoctorTravelMm(0, 0.15, Mm, Err) and (Pos('calibrada', Err) > 0), 'curso zero pede calibracao');
    Check(not DoctorTravelMm(3200, 0, Mm, Err), 'sem mm por passo recusa');
    Check(not DoctorTravelMm(3200, 10, Mm, Err), 'curso absurdo recusado');
  finally R.Free; end;
end;

function Tr(Lib: TMAProtocolLibrary; const AId, AScript: string; const Ctx: TMATransContext;
  out AOut: string; AErrors, AWarnings: TStrings): Boolean;
var L: TMAScriptLines; Items: TMATransItems;
begin
  AOut := '';
  Result := ParseScript(AScript, Lib.Macros, L, AErrors) and
    TranslateScript(L, Lib.FindDialect(AId), Ctx, Items, AErrors, AWarnings);
  AOut := Trim(TransItemsToText(Items, False));
end;

procedure TestProtocol;
var
  Lib, Lib2: TMAProtocolLibrary; Ctx: TMATransContext; Errs, Warns: TStringList; O, Err: string;
  L: TMAScriptLines; Items: TMATransItems; D: TMADialect; M: TAIRobotModel; P, P2: TMAProgram; I: Integer;
begin
  Lib := TMAProtocolLibrary.Create; Errs := TStringList.Create; Warns := TStringList.Create;
  M := TAIRobotModel.Create; P := TMAProgram.Create; P2 := TMAProgram.Create;
  try
    Check(Lib.DialectCount = 4, 'quatro dialetos prontos');
    Check(Lib.FindDialect('doctor').Builtin, 'Doctor e dialeto pronto');
    { leitura }
    Check(ParseScript('# comentario'#10'movesERVO = 1, 45'#10'; outro'#10'GARRA=100', nil, L, Errs) and
      (Length(L) = 2) and (L[0].Kind = ckMoveServo) and (L[0].Text = 'MOVESERVO=1,45') and (L[1].LineNo = 4),
      'leitura com comentarios e minusculas');
    Errs.Clear;
    Check(not ParseScript('MOVESERVO=1'#10'XYZ=3'#10'ESPERA=abc', nil, L, Errs) and (Errs.Count = 3) and
      (Pos('Linha 2', Errs[1]) = 1), 'erros por linha: ' + Errs.Text);

    Ctx := Default(TMATransContext);
    Ctx.SourceMmPerStep := 0.15;
    Ctx.ArmJoints := 3;
    SetLength(Ctx.HomeAngles, 3);
    Ctx.HomeAngles[0] := 90; Ctx.HomeAngles[1] := 150; Ctx.HomeAngles[2] := 0;
    Ctx.TrackLengthMm := 450;

    { Doctor: o proprio protocolo }
    Errs.Clear;
    Check(Tr(Lib, 'doctor', 'MOVESERVO=2,120'#10'GARRA=0'#10'GARRA=100'#10'MOVEPASSO=1000'#10'MOVEESTEIRA=150'#10'CALIBRACAO',
      Ctx, O, Errs, Warns) and (O = 'MOVESERVO=2,120' + LineEnding + 'MOVESERVO=4,50' + LineEnding + 'MOVESERVO=4,120' + LineEnding +
      'MOVEPASSO=1000' + LineEnding + 'MOVEPASSO=1000' + LineEnding + 'CALIBRACAO'), 'Doctor fala o proprio protocolo: ' + O + Errs.Text);
    Check(Tr(Lib, 'doctor', 'HOME', Ctx, O, Errs, Warns) and
      (O = 'MOVESERVO=1,90' + LineEnding + 'MOVESERVO=2,150' + LineEnding + 'MOVESERVO=3,0'), 'HOME vira um MOVESERVO por servo: ' + O);
    Check(not Tr(Lib, 'doctor', 'MOVESERVO=4,90', Ctx, O, Errs, Warns), 'eixo 4 nao e junta do braco (e a pinca)');
    Errs.Clear;
    Check(Tr(Lib, 'doctor', 'ESPERA=500', Ctx, O, Errs, Warns) and (O = ''), 'espera do Doctor fica no computador');
    ParseScript('ESPERA=500', nil, L, Errs);
    TranslateScript(L, Lib.FindDialect('doctor'), Ctx, Items, Errs, Warns);
    Check((Length(Items) = 1) and (Items[0].HostWaitMs = 500), 'item de espera no computador');
    Check(Lib.FindDialect('doctor').ClassifyReply('flgComando=false') = rkOk, 'Doctor confirma com flgComando=false');
    Check(Lib.FindDialect('doctor').ClassifyReply('Cmd nao reconhecido') = rkError, 'Doctor recusa');

    { SSC-32: pulso = 1500 + 11,1 us por grau }
    Check(Tr(Lib, 'ssc32', 'MOVESERVO=1,90'#10'MOVEJUNTAS=90,180,0'#10'VELOCIDADE=50'#10'GARRA=100', Ctx, O, Errs, Warns) and
      (O = '#0P1500T1000' + LineEnding + '#0P1500#1P2500#2P500T1000' + LineEnding + '#5P2000T2000'), 'SSC-32: ' + O + Errs.Text);
    Warns.Clear;
    Check(Tr(Lib, 'ssc32', 'MAN'#10'PARAR', Ctx, O, Errs, Warns) and (Warns.Count = 2), 'informativos pulados com aviso');
    Check(not Tr(Lib, 'ssc32', 'MOVEESTEIRA=100', Ctx, O, Errs, Warns), 'sem esteira recusa movimento');
    Errs.Clear;

    { G-code }
    Check(Tr(Lib, 'gcode', 'MOVEJUNTAS=90,100,80'#10'ESPERA=1500'#10'HOME'#10'MOVEPASSO=1000', Ctx, O, Errs, Warns) and
      (O = 'G1 X0.00 Y10.00 Z-10.00 F3000.00' + LineEnding + 'G4 P1.500' + LineEnding + '$H' + LineEnding + 'G1 B150.00 F3000.00'),
      'G-code: ' + O + Errs.Text);
    Ctx.SourceMmPerStep := 0;
    Check(not Tr(Lib, 'gcode', 'MOVEPASSO=1000', Ctx, O, Errs, Warns) and (Pos('mm por passo', Errs.Text) > 0),
      'passos sem mm por passo recusados');
    Errs.Clear;
    Ctx.SourceMmPerStep := 0.15;

    { padrao: sai como esta }
    Ctx.ArmJoints := 0;
    Check(Tr(Lib, 'padrao', 'MOVEJUNTAS=90,45'#10'GARRA=30'#10'MOVEESTEIRA=12.5', Ctx, O, Errs, Warns) and
      (O = 'MOVEJUNTAS=90,45' + LineEnding + 'GARRA=30' + LineEnding + 'MOVEESTEIRA=12.5'), 'padrao: ' + O + Errs.Text);
    Ctx.ArmJoints := 3;

    { comandos do usuario }
    Check(Lib.SetMacro('pegar', 'pega a peca', 'GARRA=0'#10'MOVESERVO=2,{1}'#10'GARRA=100', Err), 'macro criada: ' + Err);
    Check(not Lib.SetMacro('MOVESERVO', '', 'GARRA=0', Err), 'macro nao pode ter nome de comando');
    Check(not Lib.SetMacro('ruim', '', 'NAOEXISTE=1', Err), 'macro com linha invalida recusada');
    Check(ParseScript('PEGAR=120', Lib.Macros, L, Errs) and (Length(L) = 3) and (L[1].Text = 'MOVESERVO=2,120') and
      (L[1].Macro = 'PEGAR') and (L[1].LineNo = 1), 'macro expandida');
    Check(not ParseScript('PEGAR', Lib.Macros, L, Errs), 'macro sem argumento');
    Errs.Clear;
    Lib.SetMacro('A1', '', 'GARRA=0', Err);
    Lib.SetMacro('B1', '', 'A1', Err);
    Lib.Macros[Lib.MacroIndex('A1')].Body := 'B1';
    Check(not ParseScript('A1', Lib.Macros, L, Errs) and (Pos('laco', Errs.Text) > 0), 'laco entre macros detectado');
    Lib.DeleteMacro(Lib.MacroIndex('A1')); Lib.DeleteMacro(Lib.MacroIndex('B1'));
    Errs.Clear;

    { dialeto do usuario e arquivo }
    D := Lib.AddCopy(Lib.FindDialect('ssc32'), 'Meu braco');
    D.SetTemplate(ckGripper, '#7P{garra}');
    D.Axes[0].Channel := '9';
    Check(not D.Builtin and (Lib.DialectCount = 5), 'copia editavel');
    Lib2 := TMAProtocolLibrary.Create;
    try
      Check(Lib2.LoadFromJSON(Lib.ToJSON, Err), 'biblioteca volta do arquivo: ' + Err);
      Check((Lib2.DialectCount = 5) and (Lib2.FindDialect(D.Id) <> nil) and
        (Lib2.FindDialect(D.Id).Template(ckGripper) = '#7P{garra}') and (Lib2.FindDialect(D.Id).Axes[0].Channel = '9') and
        (Lib2.MacroIndex('PEGAR') >= 0), 'dialeto e macro preservados');
      Check(not Lib2.LoadFromJSON('{"format":"x"}', Err) and (Lib2.DialectCount = 5), 'arquivo invalido nao muda nada');
    finally Lib2.Free; end;
    D.SetTemplate(ckMoveServo, 'P{naoexiste}');
    Check(not Tr(Lib, D.Id, 'MOVESERVO=1,90', Ctx, O, Errs, Warns) and (Pos('naoexiste', Errs.Text) > 0),
      'marcador desconhecido no modelo');
    Errs.Clear;

    { script <-> sequencia }
    BuildCatalogModel(CatalogIndexOf('doctor.robo01'), M);
    Check(ParseScript('VELOCIDADE=50'#10'MOVEESTEIRA=100'#10'MOVESERVO=1,120'#10'GARRA=100'#10'ESPERA=200'#10'HOME'#10'MAN',
      nil, L, Errs), 'script de teste');
    Warns.Clear;
    Check(ScriptToProgram(L, M, 0.15, P, Errs, Warns) and (P.Count = 5) and (Warns.Count = 1), 'script vira 5 passos: ' + Errs.Text);
    Check(SameValue(P[0].Joints[0], 100) and SameValue(P[1].Joints[1], 30) and SameValue(P[1].Speed, 0.5),
      'esteira, servo e velocidade');
    Check((P[2].Kind = mskGripper) and SameValue(P[2].Gripper, 0) and (P[3].WaitMs = 200), 'garra fechada e espera');
    Check(P.Validate(M, Errs), 'sequencia do script valida');
    ParseScript('MOVESERVO=2,200', nil, L, Errs);
    Check(ScriptToProgram(L, M, 0.15, P, Errs, Warns) and not P.Validate(M, Errs), 'limite da junta vem da validacao');
    Errs.Clear;
    ParseScript('MOVESERVO=4,90', nil, L, Errs);
    Check(not ScriptToProgram(L, M, 0.15, P, Errs, Warns), 'eixo inexistente');
    Errs.Clear;
    ParseScript('MOVEPASSO=100', nil, L, Errs);
    Check(not ScriptToProgram(L, M, 0, P, Errs, Warns), 'passos sem mm por passo');
    Errs.Clear;
    { ida e volta }
    ParseScript('VELOCIDADE=40'#10'MOVEJUNTAS=100,120,30'#10'MOVEESTEIRA=300'#10'GARRA=25'#10'ESPERA=10', nil, L, Errs);
    ScriptToProgram(L, M, 0.15, P, Errs, Warns);
    P.Name := 'ida e volta';
    Check(ParseScript(ProgramToScript(P), nil, L, Errs) and ScriptToProgram(L, M, 0.15, P2, Errs, Warns), 'sequencia volta a script');
    Check(P2.Count = P.Count, 'mesmo numero de passos');
    for I := 0 to P.Count - 1 do
      if P[I].Kind = mskMove then
        Check(SameValue(P[I].Joints[1], P2[I].Joints[1], 1e-6) and SameValue(P[I].Joints[0], P2[I].Joints[0], 1e-6) and
          SameValue(P[I].Speed, P2[I].Speed), 'passo igual ' + IntToStr(I));
    Check(MoveToStandard(M, P[0].Joints, P[1].Joints, False) = 'MOVEESTEIRA=300' + LineEnding, 'so a esteira mudou');
  finally P2.Free; P.Free; M.Free; Warns.Free; Errs.Free; Lib.Free; end;
end;

type
  { ligacao de teste: guarda o que foi enviado e responde como o firmware }
  TTestLink = class(TMALink)
  public
    Opened: Boolean;
    Sent: TStringList;
    Reply: string;       // resposta a cada linha ('' = nao responde)
    Pending: string;
    FailOpen: Boolean;
    constructor Create;
    destructor Destroy; override;
    function Open(out AError: string): Boolean; override;
    procedure Close; override;
    function IsOpen: Boolean; override;
    function Send(const AData: string; out AError: string): Boolean; override;
    procedure Poll; override;
    function Describe: string; override;
  end;

constructor TTestLink.Create;
begin
  Sent := TStringList.Create;
  Reply := 'flgComando=false';
end;
destructor TTestLink.Destroy; begin Sent.Free; inherited Destroy; end;
function TTestLink.Open(out AError: string): Boolean;
begin
  AError := '';
  if FailOpen then begin AError := 'porta ocupada'; Exit(False); end;
  Opened := True; Result := True;
end;
procedure TTestLink.Close; begin Opened := False; end;
function TTestLink.IsOpen: Boolean; begin Result := Opened; end;
function TTestLink.Send(const AData: string; out AError: string): Boolean;
begin
  AError := '';
  Sent.Add(TrimRight(AData));
  Check(Copy(AData, Length(AData), 1) = #10, 'linha termina em LF');
  if Reply <> '' then Pending := Pending + 'BRACO:1=90'#13#10 + Reply + #13#10;
  Result := True;
end;
procedure TTestLink.Poll;
var S: string;
begin
  if (Pending <> '') and Assigned(OnData) then
  begin
    S := Pending; Pending := '';
    { chega em dois pedacos, como numa porta serial }
    OnData(Copy(S, 1, 5)); OnData(Copy(S, 6, MaxInt));
  end;
end;
function TTestLink.Describe: string; begin Result := 'TESTE'; end;

function PollUntil(D: TMASerialRobotDriver; AId: Int64; AMaxMs: Integer): TAIRobotCommandStatus;
var T0: QWord;
begin
  T0 := GetTickCount64;
  repeat
    D.Poll;
    Result := D.CommandStatus(AId);
    if Result in [rcsCompleted, rcsRejected, rcsFailed, rcsCancelled] then Exit;
    if D.State = rdsFault then Exit;
    Sleep(1);
  until GetTickCount64 - T0 > QWord(AMaxMs);
end;

procedure TestSerialDriver;
var
  M: TAIRobotModel; D: TMASerialRobotDriver; L: TTestLink; Q: TAIRobotJointValues; Id: Int64; MmBefore: Double;
  St: TAIRobotCommandStatus; Lib: TMAProtocolLibrary; Info: TAIRobotCommandInfo;
begin
  M := TAIRobotModel.Create;
  D := TAIRobotDriver(CreateRobotDriver(MA_DRIVER_DOCTOR, nil)) as TMASerialRobotDriver;
  L := TTestLink.Create;
  try
    Check(D is TMADoctorDriver, 'driver Doctor registrado');
    Check(D.BootWaitMs >= 15000, 'T9: prazo cobre a partida do Doctor (servos ao inicio levam uns 3 s)');
    Check(not D.Simulated, 'driver Doctor e fisico');
    BuildCatalogModel(CatalogIndexOf('doctor.robo01'), M);
    D.EventMode := remDirect;
    Check(D.SetModel(M), 'perfil no driver');
    Check(not D.Connect, 'sem porta nao conecta');
    L.FailOpen := True;
    D.SetLink(L);
    Check(not D.Connect, 'porta ocupada nao conecta');
    L.FailOpen := False;
    D.BootWaitMs := 0;
    D.SourceMmPerStep := 0.15;
    Check(D.Connect, 'conecta pela ligacao de teste');
    Check(not D.Enable, 'sem autorizacao do operador nao habilita');
    D.AuthorizePhysicalMotion('teste');
    Check(D.Enable, 'habilita com autorizacao');
    Q := Copy(D.JointPositions);
    Q[0] := 150; Q[1] := 30; Q[2] := 60; Q[3] := -90;
    Id := D.MoveJoints(Q, 0.5);
    St := PollUntil(D, Id, 2000);
    Check(St = rcsCompleted, 'movimento confirmado pelo firmware: ' + RobotCommandStatusToStr(St) + ' ' + D.FaultMessage);
    Check(L.Sent.IndexOf('ATIVABRACO') = 0, 'habilitar liga os servos');
    Check((L.Sent.IndexOf('MOVEPASSO=1000') > 0) and (L.Sent.IndexOf('MOVESERVO=1,120') > 0) and
      (L.Sent.IndexOf('MOVESERVO=2,150') > 0) and (L.Sent.IndexOf('MOVESERVO=3,0') > 0),
      'esteira e servos no protocolo do Doctor: ' + L.Sent.CommaText);
    Check((D.PositionSource = rpsCommanded) and SameValue(D.JointPositions[1], 30), 'posicao comandada');
    { so o que mudou sai na proxima }
    L.Sent.Clear;
    Q[2] := 70;
    Id := D.MoveJoints(Q, 0.5);
    Check(PollUntil(D, Id, 2000) = rcsCompleted, 'segundo movimento');
    Check(Trim(L.Sent.Text) = 'MOVESERVO=2,160', 'so o servo que mudou: ' + L.Sent.CommaText);
    L.OnData('BRACO:1=121'#10);
    Check(SameValue(D.JointPositions[0], 150) and SameValue(D.JointPositions[1], 31) and
      SameValue(D.JointPositions[2], 70), 'T9: BRACO: muda so o servo informado, sem voltar a esteira');
    L.Sent.Clear;
    Id := D.SetGripper(M.Gripper.MinValue);
    Check((PollUntil(D, Id, 2000) = rcsCompleted) and (Trim(L.Sent.Text) = 'MOVESERVO=4,120'), 'pinca fechada no servo 4: ' + L.Sent.CommaText);
    { recusa do equipamento }
    L.Reply := 'Cmd nao reconhecido';
    Q[2] := 75;
    Id := D.MoveJoints(Q, 0.5);
    Check((PollUntil(D, Id, 2000) = rcsFailed) and D.CommandInfo(Id, Info) and (Pos('recusou', Info.Message) > 0),
      'recusa do firmware falha o comando: ' + Info.Message);
    { sem resposta: falha por prazo. A esteira ja esta em 1000, como a placa informa }
    L.OnData('POSSERVA=1000'#10);
    L.Reply := '';
    D.CommandTimeoutMs := 50;
    Q[2] := 80;
    Id := D.MoveJoints(Q, 0.5);
    PollUntil(D, Id, 2000);
    Check((D.State = rdsFault) and (Pos('Sem confirmacao', D.FaultMessage) > 0), 'sem confirmacao leva a falha: ' + D.FaultMessage);
    Check(D.ResetFault, 'reconhece a falha');
    { porta que fecha sozinha }
    L.Reply := 'flgComando=false';
    D.CommandTimeoutMs := 30000;
    Check(D.Enable, 'habilita de novo');
    L.Opened := False;
    D.Poll;
    Check((D.State = rdsFault) and (Pos('fechou', D.FaultMessage) > 0), 'porta fechada leva a falha');
    D.Disconnect;
    { limites conferidos antes de transmitir }
    L.Opened := False;
    Check(D.Connect, 'reconecta');
    Check(not D.Enable, 'desconectar revoga a autorizacao');
    D.AuthorizePhysicalMotion('teste');
    Check(D.Enable, 'habilita com nova autorizacao');
    L.Sent.Clear;
    Q[2] := 300;
    Id := D.MoveJoints(Q, 0.5);
    Check((D.CommandStatus(Id) = rcsRejected) and (L.Sent.Count = 0), 'fora do limite nao sai pela porta');
    D.Disconnect;

    { T9: partida do Doctor, pose inicial -89/fechada, linhas BRACO: e espera MAN para ajuda }
    D.BootWaitMs := 3000;
    L.Sent.Clear;
    Check(D.Connect, 'T9: conecta com espera de partida');
    Q := Copy(D.JointPositions);
    Check(SameValue(Q[1], -89) and SameValue(Q[2], -89) and SameValue(Q[3], -89) and
      SameValue(D.GripperValue, M.Gripper.MinValue), 'T9: pose inicial do setup (-89 e garra fechada)');
    D.AuthorizePhysicalMotion('teste');
    Check((not D.Enable) and (L.Sent.Count = 0), 'T9: nao habilita nem envia antes de MAN para ajuda');
    L.OnData('BRACO:1=90'#10'BRACO:2=45'#10'BRACO:3=120'#10'BRACO:4=50'#10);
    Q := Copy(D.JointPositions);
    Check(SameValue(Q[1], 0) and SameValue(Q[2], -45) and SameValue(Q[3], 30) and
      SameValue(D.GripperValue, M.Gripper.MaxValue), 'T9: pose acompanha linhas BRACO:');
    Check((not D.BootReady) and (not D.Enable) and (L.Sent.Count = 0), 'T9: ainda bloqueado antes de MAN para ajuda');
    L.OnData('MAN para ajuda'#10);
    Check(D.BootReady and (not D.BootTimedOut), 'T9: MAN para ajuda libera partida');
    Check(D.Enable, 'T9: habilita depois de MAN para ajuda');
    { sem mm por passo: proporcao do curso; com ele: a escala dos comandos }
    MmBefore := D.SourceMmPerStep;
    D.SourceMmPerStep := 0;
    L.OnData('POSFIMSERVA=1000'#10'POSSERVA=500'#10);
    Q := Copy(D.JointPositions);
    Check(SameValue(Q[0], 225, 0.1), 'T9: POSSERVA/POSFIMSERVA sincroniza esteira no desenho');
    D.SourceMmPerStep := 0.2;
    L.OnData('POSSERVA=500'#10);
    Q := Copy(D.JointPositions);
    Check(SameValue(Q[0], 100, 0.1), Format('T9: com mm por passo a esteira usa a escala dos comandos: %.1f', [Q[0]]));
    D.SourceMmPerStep := MmBefore;
    L.OnData('POSSERVA=0'#10);
    Q := Copy(D.JointPositions);
    Check(SameValue(Q[0], 0, 0.1), 'T9: POSSERVA=0 volta esteira para origem');
    D.Disconnect;
    D.BootWaitMs := 20;
    Check(D.Connect, 'T9: conecta para teste de prazo');
    Sleep(35);
    D.Poll;
    Check(D.BootReady and D.BootTimedOut, 'T9: prazo esgotado sinaliza BootTimedOut');
    D.Disconnect;

    { T3: PARAR sem comando de parada bloqueia novo envio ate confirmacao ou prazo }
    D.BootWaitMs := 0;
    D.CommandTimeoutMs := 30000;
    L.Reply := '';
    Check(D.Connect, 'T3: conecta Doctor');
    D.AuthorizePhysicalMotion('teste');
    Check(D.Enable, 'T3: habilita');
    L.Sent.Clear;
    Q := Copy(D.JointPositions);
    Q[1] := 15;
    Id := D.MoveJoints(Q, 0.5);
    D.Poll;
    Check(L.Sent.Count = 1, 'T3: movimento em andamento enviado');
    D.Stop;
    L.Sent.Clear;
    Q[1] := 25;
    Id := D.MoveJoints(Q, 0.5);
    Check((D.CommandStatus(Id) = rcsFailed) and (L.Sent.Count = 0) and D.Busy,
      'T3: nenhum comando novo sai antes da confirmacao do movimento interrompido');
    L.OnData('flgComando=false'#10);
    Check(not D.Busy, 'T3: confirmacao do movimento interrompido libera novo envio');
    Q[1] := 30;
    Id := D.MoveJoints(Q, 0.5);
    Check(not (D.CommandStatus(Id) in [rcsRejected, rcsFailed]), 'T3: aceita novo comando apos confirmacao');
    { T3 item 4: reinicio da placa durante o uso entra em falha e limpa a fila }
    L.OnData('Starting modules...'#10);
    Check((D.State = rdsFault) and (Pos('reiniciou', D.FaultMessage) > 0) and (not D.Busy),
      'T3: Starting modules durante o uso leva a falha e limpa fila');
    { a placa ainda esta iniciando, com os servos andando: reconhecer a falha nao libera }
    D.BootWaitMs := 20000;
    D.Disconnect;
    Check(D.Connect, 'T3: reconecta');
    L.OnData('MAN para ajuda'#10);
    D.AuthorizePhysicalMotion('teste');
    Check(D.Enable, 'T3: habilita depois da partida');
    L.OnData('Starting modules...'#10);
    Check(D.State = rdsFault, 'T3: reinicio em falha');
    Check(D.ResetFault, 'T3: reconhece a falha');
    D.Poll;
    D.AuthorizePhysicalMotion('teste');
    Check(not D.Enable, 'T3: placa ainda iniciando nao habilita');
    Check(SameValue(D.JointPositions[1], -89), 'T3: a pose estimada volta a ser a da partida');
    L.OnData('MAN para ajuda'#10);
    D.AuthorizePhysicalMotion('teste');
    Check(D.Enable, 'T3: habilita quando a placa termina de iniciar');

    { nem PARAR de novo nem desabilitar encurtam a espera }
    L.Sent.Clear;
    D.CommandTimeoutMs := 500;
    Q := Copy(D.JointPositions); Q[1] := -60;
    D.MoveJoints(Q, 0.5); D.Poll;
    Check(L.Sent.Count = 1, 'T3: movimento enviado');
    D.Stop; D.Stop; D.Poll;
    Check(D.Busy, 'T3: segundo PARAR mantem a espera');
    D.Disable; D.Poll; D.Poll;
    D.AuthorizePhysicalMotion('teste');
    Check(D.Busy and not D.Enable, 'T3: desabilitar nao encerra a espera');
    Check(L.Sent.Count = 1, 'T3: o comando de desabilitar tambem espera');
    { fim do prazo sem confirmacao }
    Sleep(550); D.Poll; D.Poll;
    Check(L.Sent.Count = 2, 'T3: depois do prazo ele sai');
    L.OnData('flgComando=false'#10);
    D.AuthorizePhysicalMotion('teste');
    Check(not D.Busy, 'T3: o fim do prazo libera');
    Check(D.Enable, 'T3: habilita depois do prazo: ' + D.LastError + ' ' + RobotDriverStateToStr(D.State));
    D.CommandTimeoutMs := 30000;

    { nada foi enviado: nao ha o que esperar }
    L.Sent.Clear;
    Q[1] := -50; D.MoveJoints(Q, 0.5);
    D.Stop;
    Check((L.Sent.Count = 0) and not D.Busy, 'T3: PARAR antes do envio nao bloqueia');
    D.Disconnect;
  finally D.Free; M.Free; end;

  { tradutor: mesmo movimento em outro protocolo; perfil so de simulacao nao habilita }
  M := TAIRobotModel.Create;
  D := TAIRobotDriver(CreateRobotDriver(MA_DRIVER_TRANSLATED, nil)) as TMASerialRobotDriver;
  L := TTestLink.Create;
  Lib := TMAProtocolLibrary.Create;
  try
    BuildCatalogModel(CatalogIndexOf('doctor.robo01'), M);
    RemoveTrack(M);
    D.EventMode := remDirect;
    D.SetModel(M);
    D.SetDialect(Lib.FindDialect('gcode'));
    L.Reply := 'ok';
    D.SetLink(L);
    D.BootWaitMs := 0;
    D.AuthorizePhysicalMotion('teste');
    Check(D.Connect and D.Enable, 'tradutor conecta');
    D.Poll; D.Poll;
    Check(L.Sent.CommaText = '$X', 'habilitar no G-code: ' + L.Sent.CommaText);
    L.Sent.Clear;
    SetLength(Q, 3); Q[0] := 10; Q[1] := 20; Q[2] := -30;
    Id := D.MoveJoints(Q, 1);
    Check(PollUntil(D, Id, 2000) = rcsCompleted, 'G-code confirmado com ok');
    Check(Trim(L.Sent.Text) = 'G1 X10.00 Y20.00 Z-30.00 F3000.00', 'movimento traduzido: ' + L.Sent.CommaText);
    D.Disconnect;
    M.AllowedMode := ramSimulationOnly;
    D.SetModel(M);
    Check(D.Connect and not D.Enable, 'perfil so de simulacao bloqueia o fisico');
    D.Disconnect;
  finally Lib.Free; D.Free; M.Free; end;
end;

{ nenhum movimento do braco real passa abaixo da mesa, venha de onde vier }
procedure TestTableGuard;
var
  M: TAIRobotModel; D: TMASerialRobotDriver; L: TTestLink; Q: TAIRobotJointValues; Id: Int64;
  Info: TAIRobotCommandInfo; P: TMAProgram; R: TMARunner; T0: QWord; Err: string;

  procedure Go(ATrack, ABase, AShoulder, AElbow: Double);
  begin
    SetLength(Q, 4); Q[0] := ATrack; Q[1] := ABase; Q[2] := AShoulder; Q[3] := AElbow;
    L.Sent.Clear;
    Id := D.MoveJoints(Q, 0.5);
    PollUntil(D, Id, 2000);
    D.CommandInfo(Id, Info);
  end;

  procedure WaitSent(const ALine: string);
  var T: QWord;
  begin
    T := GetTickCount64;
    while (L.Sent.IndexOf(ALine) < 0) and (GetTickCount64 - T < 2000) do begin D.Poll; Sleep(1); end;
    Check(L.Sent.IndexOf(ALine) >= 0, 'esteira: enviou ' + ALine + ' [' + L.Sent.CommaText + '] ' +
      RobotCommandStatusToStr(D.CommandStatus(Id)) + ' ' + D.LastError);
  end;

begin
  M := TAIRobotModel.Create; P := TMAProgram.Create;
  D := TAIRobotDriver(CreateRobotDriver(MA_DRIVER_DOCTOR, nil)) as TMASerialRobotDriver;
  R := TMARunner.Create(D, P);
  L := TTestLink.Create;
  try
    BuildCatalogModel(CatalogIndexOf('doctor.robo01'), M);
    D.EventMode := remDirect; D.SetModel(M); D.SetLink(L);
    D.BootWaitMs := 0; D.SourceMmPerStep := 0.05;
    D.AuthorizePhysicalMotion('teste');
    Check(D.Connect, 'mesa: conecta');
    D.AuthorizePhysicalMotion('teste');
    Check(D.Enable, 'mesa: habilita');
    D.Poll;
    { saida da posicao de partida }
    Go(0, -89, -40, -60);
    Check((Info.Status = rcsFailed) and (Pos('abaixo da mesa', Info.Message) > 0) and (L.Sent.Count = 0),
      'mesa: destino abaixo dela recusado ja na saida: ' + Info.Message);
    Go(0, 0, -89, -89);
    Check(Info.Status = rcsCompleted, 'mesa: na partida a base gira: ' + Info.Message);
    Go(0, 0, 60, -90);
    Check(Info.Status = rcsCompleted, 'mesa: depois de girar a base ainda sai da partida: ' + Info.Message);
    { daqui em diante vale o caminho inteiro }
    Go(0, 0, -89, -90);
    Check((Info.Status = rcsFailed) and (Pos('abaixo da mesa', Info.Message) > 0) and (L.Sent.Count = 0) and
      (D.State = rdsEnabled), 'mesa: destino abaixo dela nao sai pela porta: ' + Info.Message);
    Go(0, 0, 0, 0);
    Check((Info.Status = rcsFailed) and (Pos('abaixo da mesa', Info.Message) > 0) and (L.Sent.Count = 0),
      'mesa: destino bom com caminho por baixo tambem e recusado: ' + Info.Message);
    Go(0, 0, 60, 0);
    Check(Info.Status = rcsCompleted, 'mesa: cotovelo primeiro passa: ' + Info.Message);
    Go(0, 0, 0, 0);
    Check(Info.Status = rcsCompleted, 'mesa: e o ombro depois tambem: ' + Info.Message);
    { ensaio da calibracao: conferido inteiro antes de comecar }
    Check(SweepAboveTable(M, M.HomePosition, 3, -90, -30, Err), 'mesa: ensaio do cotovelo a partir do inicio: ' + Err);
    Check(not SweepAboveTable(M, M.HomePosition, 2, 0, 60, Err) and (Pos('abaixo da mesa', Err) > 0),
      'mesa: ensaio do ombro que desceria demais recusado: ' + Err);
    Check(not SweepAboveTable(M, M.HomePosition, 2, 60, 0, Err), 'mesa: vale tambem quando so o fim do curso desce');
    { sequencia gravada }
    P.SetProfile(M);
    SetLength(Q, 4); Q[0] := 0; Q[1] := 0; Q[2] := -60; Q[3] := 0;
    P.Add(MoveStep('baixo', Q, 0.5));
    L.Sent.Clear;
    R.Start(0, 1, False);
    Check((R.State = mrsFailed) and (Pos('abaixo da mesa', R.Message) > 0) and (L.Sent.Count = 0),
      'mesa: passo gravado abaixo dela recusado: ' + R.Message);
    { as juntas andam juntas ou uma por vez: caminhos diferentes }
    Check(not JointPathAboveTable(M, M.HomePosition, Q, True, Err) and (Err <> ''), 'mesa: conferencia direta');
    { prazo da esteira: 450 mm a 0,05 mm por passo sao 9000 passos, uns 66 s }
    L.Reply := ''; D.CommandTimeoutMs := 50;
    SetLength(Q, 4); Q[0] := 450; Q[1] := 0; Q[2] := 0; Q[3] := 0;
    L.Sent.Clear;
    Id := D.MoveJoints(Q, 0.5);
    T0 := GetTickCount64;
    while GetTickCount64 - T0 < 300 do begin D.Poll; Sleep(5); end;
    Check((L.Sent.IndexOf('MOVEPASSO=100') >= 0) and (D.State = rdsMoving),
      'esteira: curso longo espera alem do prazo fixo: ' + D.FaultMessage);
    L.Reply := 'flgComando=false';
    L.OnData('POSSERVA=100'#10'flgComando=false'#10);
    Check((PollUntil(D, Id, 20000) = rcsCompleted) and (L.Sent.IndexOf('MOVEPASSO=9000') > 0), 'esteira: termina quando a placa confirma');
    L.Reply := '';
    Q[0] := 300;
    L.Sent.Clear;
    Id := D.MoveJoints(Q, 0.5);
    WaitSent('MOVEPASSO=8900');
    D.Stop;
    Check(D.Busy, 'esteira: PARAR espera o movimento terminar');
    T0 := GetTickCount64;
    while GetTickCount64 - T0 < 300 do begin D.Poll; Sleep(5); end;
    Check(D.Busy, 'esteira: PARAR usa o mesmo prazo');
    L.OnData('Erro: fim de curso, a esteira parou em 8995'#10);
    Check(not D.Busy, 'esteira: aviso de fim de curso encerra a espera');
    L.Reply := '';
    L.OnData('POSSERVA=0'#10);
    Q[0] := 0.5;
    Id := D.MoveJoints(Q, 0.5);
    WaitSent('MOVEPASSO=10');
    L.OnData('Erro: fim de curso, a esteira parou em 0'#10'flgComando=false'#10);
    D.CommandInfo(Id, Info);
    Check((Info.Status = rcsFailed) and (Pos('fim de curso', Info.Message) > 0), 'esteira: fim de curso falha o movimento: ' + Info.Message);
    D.Disconnect;
  finally R.Free; P.Free; D.Free; M.Free; end;
end;

{ a esteira como o firmware da placa faz: le os sensores antes de cada comando e
  anda o percurso inteiro sem olhar para eles }
type
  TBeltLink = class(TTestLink)
  public
    Pos0, Phys, SensorEnd, MaxPhys, MaxStep: Integer;   // posicao contada e a real do carro
    A1, A2: Boolean;
    function Send(const AData: string; out AError: string): Boolean; override;
  end;

function TBeltLink.Send(const AData: string; out AError: string): Boolean;
var T, R: string; N: Integer; B: Boolean;
begin
  Reply := '';
  Result := inherited Send(AData, AError);
  T := Trim(AData); R := '';
  B := Phys <= 0;
  if B <> A1 then
  begin
    A1 := B;
    R := R + 'flgFIMA1=' + BoolToStr(B, 'ON', 'OFF') + #10;
    if B and (Pos0 > 50) then begin Pos0 := 0; R := R + 'posSERVA RESETADO!'#10; end;
    R := R + 'POSSERVA=' + IntToStr(Pos0) + #10;
  end;
  B := Phys >= SensorEnd;
  if B <> A2 then
  begin
    A2 := B;
    R := R + 'FLGFIMA2=' + BoolToStr(B, 'ON', 'OFF') + #10'POSFIMSERVA=' + IntToStr(Pos0) + #10;
  end;
  if T = 'POSFIMSERVA' then begin Pending := Pending + R + 'POSFIMSERVA=0'#10'Comando processado'#10; Exit; end;
  N := 0;
  if Copy(T, 1, 10) = 'MOVEPASSO=' then N := StrToInt(Copy(T, 11, 9)) - Pos0
  else if Copy(T, 1, 8) = 'MOVEDIR=' then N := StrToInt(Copy(T, 9, 9));
  MaxStep := Max(MaxStep, Abs(N));
  Inc(Pos0, N); Inc(Phys, N);
  MaxPhys := Max(MaxPhys, Phys);
  Pending := Pending + R + 'POSSERVA=' + IntToStr(Pos0) + #10'flgComando=false'#10;
end;

procedure TestBelt;
var M: TAIRobotModel; D: TMADoctorDriver; L: TBeltLink; Q: TAIRobotJointValues; Id: Int64; Info: TAIRobotCommandInfo; N, I: Integer;

  function Go(AMm: Double): TAIRobotCommandStatus;
  begin
    Q[0] := AMm;
    Id := D.MoveJoints(Q, 0.5);
    Result := PollUntil(D, Id, 20000);
    D.CommandInfo(Id, Info);
  end;

begin
  M := TAIRobotModel.Create; D := TMADoctorDriver.Create(nil);
  try
    BuildCatalogModel(CatalogIndexOf('doctor.robo01'), M);
    D.EventMode := remDirect; D.BootWaitMs := 0; D.SourceMmPerStep := 0.05;
    D.SetModel(M);
    L := TBeltLink.Create; L.SensorEnd := 9010; L.A1 := True;
    D.SetLink(L);
    Check(D.Connect, 'esteira simulada: conecta');
    D.AuthorizePhysicalMotion('teste');
    Check(D.Enable, 'esteira simulada: habilita');
    Q := M.HomePosition;
    Check((Go(450) = rcsCompleted) and (L.Phys = 9000) and (L.MaxStep <= 100), Format('esteira: curso inteiro em trechos curtos: %d, trecho %d', [L.Phys, L.MaxStep]));
    L.SensorEnd := 8960;
    Check((Go(400) = rcsCompleted) and (Go(450) = rcsCompleted) and (L.Phys >= 8960), 'esteira: encostar no fim do curso medido nao e erro: ' + Info.Message);
    { mm por passo errado: o fim chega muito antes do destino }
    Check(Go(100) = rcsCompleted, 'esteira: volta');
    L.SensorEnd := 3020; L.MaxPhys := 0;
    Check((Go(300) = rcsFailed) and (Pos('fim de curso', Info.Message) > 0) and (L.MaxPhys < 3120),
      Format('esteira: para no fim de curso: %d ', [L.MaxPhys]) + Info.Message);
    N := L.Sent.Count;
    for I := 1 to 20 do D.Poll;
    Check((L.Sent.Count = N) and (D.State = rdsEnabled), 'esteira: depois do fim de curso nada mais sai');
    Check((Go(50) = rcsCompleted) and (L.Phys = 1000), 'esteira: do fim de curso ainda da para voltar');
    { contagem perdida: o carro chega ao inicio antes da conta e a placa zera }
    L.Phys := 400;
    Check((Go(10) = rcsCompleted) and (L.Phys >= -100) and (L.Pos0 = 200), Format('esteira: inicio encontrado antes da conta: %d %d', [L.Phys, L.Pos0]));
    { PARAR no meio do percurso }
    Q[0] := 140;
    Id := D.MoveJoints(Q, 0.5);
    I := L.Pos0;
    while L.Pos0 = I do D.Poll;
    D.Stop;
    I := L.Pos0;
    for N := 1 to 50 do D.Poll;
    Check((L.Pos0 = I) and (I < 2800) and not D.Busy, 'esteira: PARAR vale no meio do percurso');
  finally D.Free; M.Free; end;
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
    P.Add(MoveStep('A', Q([20, 50, -60]), 1));
    P.Add(GripperStep('Fechar', 5));
    P.Add(WaitStep('Espera', 20));
    P.Add(MoveStep('B', Q([-20, 45, -70]), 1));
    Check(D.SetModel(M), 'perfil no driver');

    Check(not R.Start(0, 1, False), 'sem conexao nao executa');
    Check(D.Connect and D.Enable, 'driver de teste conectado e habilitado');

    Check(R.Start(0, 2, False), 'inicia: ' + R.Message);
    RunUntilDone(R, 20000);
    Check(R.State = mrsFinished, 'concluida: ' + R.Message);
    Check(R.Cycle = 2, 'duas repeticoes');
    Pos := D.JointPositions;
    Check(SameValue(Pos[0], -20, 0.01) and SameValue(Pos[2], -70, 0.01), 'termina na ultima pose');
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
    P.Add(MoveStep('Fora', Q([0, 0, 170]), 1));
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

type
  TGuardBridge = class
  public
    Allowed: Boolean;
    Reason: string;
    Wait: Boolean;
    function CheckGuard(Sender: TObject; out AReason: string; out AWait: Boolean): Boolean;
  end;

function TGuardBridge.CheckGuard(Sender: TObject; out AReason: string; out AWait: Boolean): Boolean;
begin
  AWait := Wait;
  Result := Allowed;
  if not Result then AReason := Reason else AReason := '';
end;

procedure TestPersonGuard;
var
  Drv: TMADoctorDriver;
  Link: TTestLink;
  M: TAIRobotModel;
  Bridge: TGuardBridge;
  Chunks: specialize TArray<TAIRobotJointValues>;
  FromP, ToP: TAIRobotJointValues;
  SentAfterTrip, I, K, S: Integer;
  MinZ1, MinZ2, Z: Double;
  SegA, SegB: TAIRobotJointValues;
begin
  Drv := TMADoctorDriver.Create(nil);
  Link := TTestLink.Create;
  M := TAIRobotModel.Create;
  Bridge := TGuardBridge.Create;
  try
    { 1. Divisao sequencial em trechos de <= 10 graus }
    FromP := Q([0, 90, 90, 90]);
    ToP := Q([0, 125, 90, 90]);
    BuildCatalogModel(CatalogIndexOf('doctor.robo01'), M);
    Chunks := SplitJointMoveChunks(M, FromP, ToP, 10.0, True);
    Check(Length(Chunks) = 4, 'P2 35 graus divididos em 4 trechos');

    { 1b. 2000 caminhos aleatorios: menor Z com trechos sequenciais igual ao caminho sem trechos }
    RandSeed := 42;
    for I := 1 to 2000 do
    begin
      SetLength(FromP, M.JointCount);
      SetLength(ToP, M.JointCount);
      for K := 0 to M.JointCount - 1 do
      begin
        FromP[K] := M.Joints[K].MinValue + Random * (M.Joints[K].MaxValue - M.Joints[K].MinValue);
        ToP[K] := M.Joints[K].MinValue + Random * (M.Joints[K].MaxValue - M.Joints[K].MinValue);
      end;
      { menor Z sem trechos (junta por junta na ordem do Doctor) }
      MinZ1 := 1e9;
      SegA := Copy(FromP);
      for K := 0 to M.JointCount - 1 do
      begin
        for S := 0 to 180 do
        begin
          SegB := Copy(SegA);
          SegB[K] := SegA[K] + (ToP[K] - SegA[K]) * (S / 180.0);
          Z := M.ForwardKinematics(SegB).P.Z;
          if Z < MinZ1 then MinZ1 := Z;
        end;
        SegA[K] := ToP[K];
      end;
      { menor Z com trechos sequenciais de 10 graus }
      Chunks := SplitJointMoveChunks(M, FromP, ToP, 10.0, True);
      MinZ2 := 1e9;
      SegA := Copy(FromP);
      for K := 0 to High(Chunks) do
      begin
        for S := 0 to 4 do
        begin
          SetLength(SegB, M.JointCount);
          for SentAfterTrip := 0 to M.JointCount - 1 do
            SegB[SentAfterTrip] := SegA[SentAfterTrip] + (Chunks[K][SentAfterTrip] - SegA[SentAfterTrip]) * (S / 4.0);
          Z := M.ForwardKinematics(SegB).P.Z;
          if Z < MinZ2 then MinZ2 := Z;
        end;
        SegA := Copy(Chunks[K]);
      end;
      Check(Abs(MinZ1 - MinZ2) <= 1.0, Format('P2 caminho %d menor Z igual (%.2f vs %.2f)', [I, MinZ1, MinZ2]));
    end;

    { 2. Doctor + link falso: envia 1o trecho, vigia acusa -> nenhum trecho seguinte sai }
    Drv.SetModel(M);
    Drv.SetLink(Link);
    Link.Reply := 'OK';
    Drv.BootWaitMs := 0;
    Check(Drv.Connect, 'P2 doctor conecta');
    Link.Pending := 'MAN para ajuda' + LineEnding;
    Drv.Poll;
    Drv.AuthorizePhysicalMotion('op');
    Check(Drv.Enable, 'P2 habilita');
    Bridge.Allowed := True;
    Drv.MaxChunkDeg := 10.0;
    Drv.OnGuardCheck := @Bridge.CheckGuard;
    Link.Sent.Clear;
    Check(Drv.MoveJoints(Q([225, 125, 60, -90]), 1.0) > 0, 'P2 inicia movimento em trechos');
    Drv.Poll; { envia o 1o trecho }
    SentAfterTrip := Link.Sent.Count;
    Check(SentAfterTrip >= 1, 'P2 enviou 1o trecho');

    { Vigia acusa pessoa / nao sei -> proximo Poll bloqueia 2o trecho }
    Bridge.Allowed := False;
    Bridge.Reason := 'Pessoa detectada na zona';
    for I := 1 to 5 do
    begin
      Link.Pending := 'OK' + LineEnding;
      Drv.Poll;
    end;
    Check(Link.Sent.Count = SentAfterTrip, 'P2 nenhum trecho sai depois de pessoa/nao sei');
    Check(Drv.CommandStatus(Drv.MoveJoints(Q([225, 90, 60, -90]), 1.0)) in [rcsRejected, rcsFailed],
      'P2 novo movimento recusado enquanto vigia bloqueia');
    Check(Link.Sent.Count = SentAfterTrip, 'P2 nada transmitido apos bloqueio');
  finally
    Drv.Disconnect;
    Drv.Free;
    M.Free;
    Bridge.Free;
  end;
end;

{ Revisao da P2: posicao depois de uma parada. O Doctor nao conta onde esta a
  esteira, e o protocolo padrao nao conta nada: o que ja saiu tem de valer }
procedure TestGuardStopPose;
var
  Drv: TMASerialRobotDriver;
  Link: TTestLink;
  M: TAIRobotModel;
  Home, P: TAIRobotJointValues;
  Id: Int64;
  I, N, Moves: Integer;
  T0: QWord;

  function CountMoves(const APrefix: string): Integer;
  var K: Integer;
  begin
    Result := 0;
    for K := 0 to Link.Sent.Count - 1 do
      if Pos(APrefix, Link.Sent[K]) = 1 then Inc(Result);
  end;

begin
  M := TAIRobotModel.Create;
  Link := TTestLink.Create;
  Drv := TMADoctorDriver.Create(nil);
  try
    BuildCatalogModel(CatalogIndexOf('doctor.robo01'), M);
    Drv.SetModel(M);
    Drv.SetLink(Link);
    Drv.BootWaitMs := 0;
    Drv.SourceMmPerStep := 0.5;
    Check(Drv.Connect, 'P2 parada: conecta');
    Drv.AuthorizePhysicalMotion('op');
    Check(Drv.Enable, 'P2 parada: habilita');
    Drv.MaxChunkDeg := 10;
    Home := Copy(Drv.JointPositions);
    P := Copy(Home);
    Id := Drv.MoveJoints(P, 1);
    Check(PollUntil(Drv, Id, 3000) = rcsCompleted, 'P2 parada: vai ao ponto de partida');

    { esteira anda em trechos; PARAR depois do segundo }
    P[0] := P[0] + 200;
    Link.Sent.Clear;
    Drv.MoveJoints(P, 1);
    T0 := GetTickCount64;
    while (CountMoves('MOVEPASSO') < 2) and (GetTickCount64 - T0 < 3000) do Drv.Poll;
    Check(CountMoves('MOVEPASSO') = 2, 'P2 parada: dois trechos da esteira sairam');
    Drv.Stop;
    for I := 1 to 5 do Drv.Poll;
    Check(Abs(Drv.JointPositions[0] - (Home[0] + 100)) < 1,
      Format('P2 parada: a posicao mostra os trechos ja feitos (%.1f)', [Drv.JointPositions[0]]));

    { voltar ao inicio tem de mandar a esteira de volta }
    Link.Sent.Clear;
    Id := Drv.MoveJoints(Home, 1);
    Check(PollUntil(Drv, Id, 3000) = rcsCompleted, 'P2 parada: volta ao inicio');
    Check(CountMoves('MOVEPASSO') >= 2, Format('P2 parada: a volta move a esteira em trechos (%d comandos)',
      [CountMoves('MOVEPASSO')]));
  finally
    Drv.Disconnect;
    Drv.Free;
  end;

  { posicao desconhecida: ir para a pose estimada tambem tem de sair pela porta }
  Drv := TMASerialRobotDriver.Create(nil);
  Link := TTestLink.Create;
  try
    BuildCatalogModel(CatalogIndexOf('doctor.robo01'), M);
    RemoveTrack(M);
    Drv.SetModel(M);
    Link.Reply := 'OK';
    Drv.SetLink(Link);
    Drv.BootWaitMs := 0;
    Check(Drv.Connect, 'P2 pose desconhecida: conecta');
    Drv.AuthorizePhysicalMotion('op');
    Check(Drv.Enable, 'P2 pose desconhecida: habilita');
    Drv.MaxChunkDeg := 10;
    T0 := GetTickCount64;
    while Drv.Busy and (GetTickCount64 - T0 < 1000) do Drv.Poll;
    Link.Sent.Clear;
    Id := Drv.MoveJoints(M.HomePosition, 1);
    Drv.CommandStatus(Id);
    PollUntil(Drv, Id, 3000);
    Moves := 0;
    for N := 0 to Link.Sent.Count - 1 do
      if Pos('MOVE', Link.Sent[N]) = 1 then Inc(Moves);
    Check(Moves > 0, 'P2 pose desconhecida: o primeiro movimento e enviado');
  finally
    Drv.Disconnect;
    Drv.Free;
    M.Free;
  end;
end;

type
  TJoySink = class
  public
    MoveCount, GripCount, RecCount, StopCount: Integer;
    LastTarget: TAIRobotJointValues;
    LastSpeed: Double;
    LastOpen: Boolean;
    function OnMove(const Target: TAIRobotJointValues; Speed: Double): Boolean;
    function OnGrip(OpenDir: Boolean): Boolean;
    procedure OnRec;
    procedure OnStop;
  end;

function TJoySink.OnMove(const Target: TAIRobotJointValues; Speed: Double): Boolean;
begin
  Inc(MoveCount);
  LastTarget := Copy(Target);
  LastSpeed := Speed;
  Result := True;
end;

function TJoySink.OnGrip(OpenDir: Boolean): Boolean;
begin
  Inc(GripCount);
  LastOpen := OpenDir;
  Result := True;
end;

procedure TJoySink.OnRec;
begin
  Inc(RecCount);
end;

procedure TJoySink.OnStop;
begin
  Inc(StopCount);
end;

procedure TestJoystick;
var
  Ctrl: TMAJoystickControl;
  Sink: TJoySink;
  S, S2: TMAJoystickSettings;
  M: TAIRobotModel;
  Pose: TAIRobotJointValues;
  InSt: TAIJoystickState;
  IniFile: string;
begin
  M := TAIRobotModel.Create;
  Ctrl := TMAJoystickControl.Create;
  Sink := TJoySink.Create;
  IniFile := GetTempDir + 'test_multiarm_joy.ini';
  try
    BuildCatalogModel(CatalogIndexOf('doctor.robo01'), M);
    S := DefaultMAJoystickSettings;
    S.Enabled := True;
    S.DeviceID := 'joy-sim-1';
    S.SafetyButton := ajLB;
    S.GripOpenButton := ajA;
    S.GripCloseButton := ajB;
    S.RecordButton := ajY;
    S.JointAxes[0] := 0;
    S.InvertAxes[0] := True;
    S.DeadZone := 0.25;
    S.StepDeg := 10.0;
    S.SpeedScale := 0.40;
    Ctrl.Settings := S;
    Ctrl.OnMoveJoints := @Sink.OnMove;
    Ctrl.OnGripper := @Sink.OnGrip;
    Ctrl.OnRecordPose := @Sink.OnRec;
    Ctrl.OnStop := @Sink.OnStop;

    Pose := M.HomePosition;
    InSt := Default(TAIJoystickState);
    InSt.Connected := True;
    InSt.DeviceID := 'joy-sim-1';
    InSt.Axes[0] := 0.9;
    InSt.Controls[ajY] := True;

    { 1. Sem botao de seguranca: nada e enviado }
    Ctrl.Update(InSt, True, True, False, M, Pose, 0.80, 100);
    Check((Sink.MoveCount = 0) and (Sink.RecCount = 0) and not Ctrl.OwnMotion,
      'T5: sem botao de seguranca nada e enviado');

    { 2. Zona morta: eixo abaixo de DeadZone nao move }
    InSt.Controls[ajY] := False;
    InSt.Controls[ajLB] := True;
    InSt.Axes[0] := 0.20;
    Ctrl.Update(InSt, True, True, False, M, Pose, 0.80, 200);
    Check(Sink.MoveCount = 0, 'T5: zona morta bloqueia micro-oscilacao');

    { 3. Com seguranca, robo desabilitado ou sequencia rodando: nada sai }
    InSt.Axes[0] := 0.8;
    Ctrl.Update(InSt, True, False, False, M, Pose, 0.80, 300);
    Check(Sink.MoveCount = 0, 'T5: robo desabilitado nao move pelo joystick');
    Ctrl.Update(InSt, True, True, True, M, Pose, 0.80, 350);
    Check(Sink.MoveCount = 0, 'T5: sequencia em execucao bloqueia joystick');

    { 4. Com seguranca, habilitado e parado: move, respeita limite e velocidade }
    Pose[0] := M.Joints[0].MaxValue - 2.0;
    InSt.Axes[0] := -1.0; { InvertAxes[0]=True => +StepDeg = +10, deve grampear no MaxValue }
    Ctrl.Update(InSt, True, True, False, M, Pose, 0.30, 400);
    Check((Sink.MoveCount = 1) and Ctrl.OwnMotion, 'T5: move com botao de seguranca');
    Check(SameValue(Sink.LastTarget[0], M.Joints[0].MaxValue, 1e-4),
      'T5: limite da junta nao e ultrapassado');
    Check(Sink.LastSpeed <= 0.30 + 1e-6, 'T5: velocidade respeita teto manual/perfil');

    { 5. Soltar o botao de seguranca para o envio }
    InSt.Controls[ajLB] := False;
    Ctrl.Update(InSt, True, True, False, M, Pose, 0.30, 500);
    Check((Sink.StopCount = 1) and not Ctrl.OwnMotion, 'T5: soltar seguranca para envio');

    { 6. Desconectar joystick durante movimento para o envio }
    InSt.Controls[ajLB] := True;
    InSt.Axes[0] := 0.9;
    Ctrl.Update(InSt, True, True, False, M, Pose, 0.50, 650);
    Check(Ctrl.OwnMotion, 'T5: retoma movimento');
    InSt.Connected := False;
    Ctrl.Update(InSt, True, True, False, M, Pose, 0.50, 750);
    Check((Sink.StopCount = 2) and not Ctrl.OwnMotion, 'T5: desconectar para envio');

    { 7. Persistencia INI }
    if FileExists(IniFile) then DeleteFile(IniFile);
    SaveMAJoystickSettings(IniFile, S);
    S2 := LoadMAJoystickSettings(IniFile);
    Check(S2.Enabled and (S2.DeviceID = 'joy-sim-1') and (S2.SafetyButton = ajLB) and
      (S2.RecordButton = ajY) and (S2.JointAxes[0] = 0) and S2.InvertAxes[0] and
      SameValue(S2.DeadZone, 0.25, 1e-4), 'T5: associacao salva e relida');
  finally
    if FileExists(IniFile) then DeleteFile(IniFile);
    Sink.Free;
    Ctrl.Free;
    M.Free;
  end;
end;

procedure TestBreakpointsAndUndo;
var
  P, P2: TMAProgram;
  Drv: TAIRobotFakeDriver;
  R: TMARunner;
  S0, S1: TMAStep;
  JsonNoBp, Err, FN: string;
  T0: QWord;
begin
  P := TMAProgram.Create;
  P2 := TMAProgram.Create;
  Drv := TAIRobotFakeDriver.Create(nil);
  R := TMARunner.Create(Drv, P);
  FN := GetTempDir + 'test_bp_undo.marm';
  try
    BuildCatalogModel(CatalogIndexOf('doctor.robo01'), P.Profile);
    Drv.SetModel(P.Profile);
    Check(Drv.Connect and Drv.Enable, 'T6: fake driver conecta e habilita');

    S0 := MoveStep('Passo A', P.Profile.HomePosition, 0.8);
    S1 := WaitStep('Espera B', 10);
    P.Add(S0);
    P.Add(S1);

    { 1. .marm antigo sem campo breakpoint abre com Breakpoint=False }
    JsonNoBp := P.ToJSON;
    Check(P2.LoadFromJSON(JsonNoBp, Err), 'T6: .marm sem breakpoint abre: ' + Err);
    Check(not P2[0].Breakpoint and not P2[1].Breakpoint, 'T6: default Breakpoint=False');

    { 2. Salvar e reler preserva ponto de parada }
    P.PushUndo;
    S1 := P[1];
    S1.Breakpoint := True;
    P[1] := S1;
    P.SaveToFile(FN);
    Check(P2.LoadFromFile(FN, Err), 'T6: carrega .marm com breakpoint: ' + Err);
    Check((not P2[0].Breakpoint) and P2[1].Breakpoint, 'T6: ponto de parada salvo e relido');

    { 3. Desfazer e refazer devolve sequencia exata }
    Check(P.Undo, 'T6: Undo disponivel');
    Check(not P[1].Breakpoint, 'T6: Undo restaura estado anterior');
    Check(P.Redo, 'T6: Redo disponivel');
    Check(P[1].Breakpoint, 'T6: Redo restaura ponto de parada');

    P.PushUndo;
    P.Delete(0);
    Check(P.Count = 1, 'T6: Delete remove passo');
    Check(P.Undo and (P.Count = 2) and (P[0].Name = 'Passo A'), 'T6: Undo restaura passo excluido');
    Check(P.Redo and (P.Count = 1), 'T6: Redo reaplica exclusao');
    P.Undo;

    { 4. Executor pausa antes do ponto de parada na 1a e na 2a repeticao }
    Check(R.Start(0, 2, False), 'T6: inicia 2 repeticoes');
    T0 := GetTickCount64;
    while (R.State = mrsRunning) and (GetTickCount64 - T0 < 2000) do
    begin
      R.Poll;
      Sleep(5);
    end;
    Check((R.State = mrsPaused) and (R.CurrentIndex = 1) and (R.Cycle = 1),
      'T6: pausa antes do passo com breakpoint na 1a repeticao');
    Check(R.Continue, 'T6: Seguir apos 1a parada');
    T0 := GetTickCount64;
    while (R.State = mrsRunning) and (GetTickCount64 - T0 < 2000) do
    begin
      R.Poll;
      Sleep(5);
    end;
    Check((R.State = mrsPaused) and (R.CurrentIndex = 1) and (R.Cycle = 2),
      'T6: pausa antes do passo com breakpoint tambem na 2a repeticao');
    Check(R.Continue, 'T6: Seguir apos 2a parada');
    T0 := GetTickCount64;
    while (R.State = mrsRunning) and (GetTickCount64 - T0 < 2000) do
    begin
      R.Poll;
      Sleep(5);
    end;
    Check(R.State = mrsFinished, 'T6: conclui apos ultima repeticao');
  finally
    if FileExists(FN) then DeleteFile(FN);
    R.Free;
    Drv.Free;
    P2.Free;
    P.Free;
  end;
end;

begin
  TestCatalog;
  TestProgram;
  TestTrack;
  TestDoctorTrack;
  TestBelt;
  TestProtocol;
  TestSerialDriver;
  TestTableGuard;
  TestRunner;
  TestPersonGuard;
  TestGuardStopPose;
  TestJoystick;
  TestBreakpointsAndUndo;
  Writeln('MultiArm core: OK checks=', Passed);
end.
