program test_multiarm_pascal;
{ Linguagem .mpas: comandos, erros com linha, recusa tratavel, PARAR em qualquer
  ponto, alarme, depuracao e conversao da sequencia ensinada. Driver simulado. }
{$mode objfpc}{$H+}
uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Classes, SysUtils, Math, airobot_model, airobot_driver, airobot_fakedriver,
  multiarm_catalog, multiarm_program, multiarm_protocol, multiarm_runner, multiarm_pascal;

type
  THost = class
    Log: TStringList;
    Answer: Boolean;
    StopAt, FaultAt, LossAt, DisableAt: string;   // age quando este texto aparece no registro
    StopAfterMs: Integer;
    StopWhenMoving: Boolean;
    PauseSeen: Integer;
    PausedLines: string;
    StepOver: Boolean;
    T0: QWord;
    SentAtStop: Integer;
    procedure DoLog(const S: string);
    procedure Idle(Sender: TObject);
    procedure Change(Sender: TObject);
    function Ask(const S: string): Boolean;
    procedure Reset;
  end;

var
  Passed: Integer;
  D: TAIRobotFakeDriver;
  P: TMAPascal;
  H: THost;

procedure Check(B: Boolean; const Msg: string);
begin
  if not B then
  begin
    Writeln('FAIL: ', Msg);
    Writeln('  estado=', MA_PAS_STATE_NAMES[P.State], ' msg=', P.Message, ' linha=', P.ErrorLine, ':', P.ErrorCol);
    Writeln('  registro=', H.Log.CommaText);
    System.Halt(1);
  end;
  Inc(Passed);
end;

procedure THost.DoLog(const S: string);
begin
  Log.Add(S);
  if (StopAt <> '') and (S = StopAt) then begin P.Stop; SentAtStop := D.Transmissions; end;
  if (FaultAt <> '') and (S = FaultAt) then D.SimulateFault('alarme de teste');
  if (LossAt <> '') and (S = LossAt) then D.SimulateLinkLoss;
  if (DisableAt <> '') and (S = DisableAt) then D.Disable;
end;

procedure THost.Idle(Sender: TObject);
begin
  if (StopAfterMs > 0) and (Integer(GetTickCount64 - T0) >= StopAfterMs) and P.Busy then
  begin
    P.Stop; SentAtStop := D.Transmissions; StopAfterMs := 0;
  end;
  if StopWhenMoving and (D.State = rdsMoving) then
  begin
    P.Stop; SentAtStop := D.Transmissions; StopWhenMoving := False;
  end;
  if P.State = mpsPaused then
  begin
    Inc(PauseSeen);
    PausedLines := PausedLines + IntToStr(P.CurrentLine) + ' ';
    if StepOver then P.Step else P.Continue;
  end;
end;

procedure THost.Change(Sender: TObject);
begin
end;

function THost.Ask(const S: string): Boolean;
begin
  Log.Add('? ' + S);
  Result := Answer;
end;

procedure THost.Reset;
begin
  Log.Clear; StopAt := ''; FaultAt := ''; LossAt := ''; DisableAt := ''; StopAfterMs := 0; StopWhenMoving := False;
  PauseSeen := 0; PausedLines := ''; StepOver := False; T0 := GetTickCount64; SentAtStop := -1;
end;

{ o driver volta ao normal depois de alarme ou cabo solto }
procedure Ready;
begin
  if D.State = rdsFault then D.ResetFault;
  if D.State = rdsDisconnected then D.Connect;
  if D.State = rdsConnected then D.Enable;
  if D.State <> rdsEnabled then begin Writeln('driver nao voltou: ', RobotDriverStateToStr(D.State)); System.Halt(1); end;
end;

procedure UseModel(ATrack: Boolean);
var M: TAIRobotModel;
begin
  D.Disconnect;
  M := TAIRobotModel.Create;
  try
    BuildCatalogModel(CatalogIndexOf('doctor.robo01'), M);
    if M.Id <> 'doctor.robo01' then begin Writeln('sem Doctor no catalogo'); System.Halt(1); end;
    if ATrack then AddTrack(M, 450) else RemoveTrack(M);
    if not D.SetModel(M) then begin Writeln('modelo recusado'); System.Halt(1); end;
  finally M.Free; end;
  Ready;
end;

function Run(const ABody: string): Boolean;
begin
  Ready;
  Result := P.Run(ABody);
end;

function Prog(const ABody: string): string;
begin
  Result := 'program T;'#10'begin'#10 + ABody + #10'end.';
end;

function J(I: Integer): Double;
begin
  Result := D.JointPositions[I];
end;

function Near(A, B: Double; T: Double = 1e-3): Boolean;
begin
  Result := Abs(A - B) <= T;
end;

procedure TestCommands;
var N: Integer;
begin
  UseModel(True);
  H.Reset;
  Check(Run(Prog('Robo.Velocidade(80); Robo.MoverJunta(1, 120); Robo.MoverJunta(3, 45);')), 'move juntas');
  Check(Near(J(1), 30) and Near(J(3), -45), 'angulo 90 = centro');
  Check(Run(Prog('Esteira.MoverPara(100); if Abs(Esteira.Posicao - 100) > 0.01 then Falhar(''esteira'');')) and Near(J(0), 100), 'esteira');
  Check(Run(Prog('Robo.MoverJuntas([50, 90, 150, 30]);')) and Near(J(0), 50) and Near(J(1), 0) and Near(J(2), 60) and Near(J(3), -60),
    'todas as juntas');
  Check(Run(Prog('Garra.Fechar;')) and Near(D.GripperValue, D.Model.Gripper.MinValue), 'fecha a garra');
  Check(Run(Prog('Garra.Abrir;')) and Near(D.GripperValue, D.Model.Gripper.MaxValue), 'abre a garra');
  Check(Run(Prog('Garra.Posicionar(50);')) and
    Near(D.GripperValue, (D.Model.Gripper.MaxValue + D.Model.Gripper.MinValue) / 2), 'garra ao meio');
  Check(Run(Prog('Robo.MoverPara(150, 40, 60);'#10 +
    'if (Abs(Robo.X - 150) > 0.5) or (Abs(Robo.Y - 40) > 0.5) or (Abs(Robo.Z - 60) > 0.5) then Falhar(''longe'');')), 'vai ao ponto');
  Check(Run(Prog('Robo.Inicio;')) and Near(J(1), D.Model.Joints[1].HomeValue) and Near(J(2), D.Model.Joints[2].HomeValue), 'inicio');
  H.Reset;
  Check(Run('program T; var i: Integer; s: string; begin for i := 1 to 3 do s := s + IntToStr(i);'#10 +
    'Registrar(Format(''%s %.1f %d'', [s, 2.5, 7])); Esperar(30); if Perguntar(''Seguir?'') then Registrar(''sim'') else Registrar(''nao''); end.') and
    (H.Log[0] = '123 2.5 7') and (H.Log[1] = '? Seguir?') and (H.Log[2] = 'nao'), 'texto, espera e pergunta');
  { linha do padrao, comando do usuario e passos }
  Check(Run(Prog('Robo.Comando(''MOVESERVO=1,100''); Robo.Comando(''MOVEESTEIRA=20'');')) and Near(J(1), 10) and Near(J(0), 20), 'padrao');
  SetLength(P.Macros, 1); P.Macros[0].Name := 'PEGAR'; P.Macros[0].Body := 'MOVESERVO=1,80'#10'GARRA=100';
  Check(Run(Prog('Robo.Comando(''PEGAR'');')) and Near(J(1), -10) and Near(D.GripperValue, D.Model.Gripper.MinValue), 'comando do usuario');
  P.Macros := nil;
  Check(not Run(Prog('Robo.Comando(''MOVEDIR=10'');')) and (Pos('mm por passo', P.Message) > 0), 'passos sem escala');
  P.MmPerStep := 0.5;
  Check(Run(Prog('Robo.Comando(''MOVEDIR=10'');')) and Near(J(0), 25), 'passos com escala');
  P.MmPerStep := 0;
  Check(not Run(Prog('Robo.Comando(''NADA=1'');')) and not Run(Prog('Robo.Comando(''POSFIMSERVA'');')), 'comando errado ou so do equipamento');
  N := D.Transmissions;
  Check(not Run(Prog('Robo.Comando(''PARAR''); Robo.MoverJunta(1, 90);')) and (P.State = mpsStopped) and (D.Transmissions = N), 'PARAR no programa');
  { constantes, registros, matrizes e procedimentos do proprio programa }
  H.Reset;
  Check(Run('program T; const Passo = 10; type TP = record A: Double; end; var L: array of TP; i: Integer;'#10 +
    'procedure Ir(const Q: TP); begin Robo.MoverJunta(1, Q.A); end;'#10 +
    'begin SetArrayLength(L, 3); for i := 0 to GetArrayLength(L) - 1 do begin L[i].A := 90 + i * Passo; Ir(L[i]); end; end.') and
    Near(J(1), 20), 'estrutura do Pascal');
  { sem esteira }
  UseModel(False);
  Check(not Run(Prog('Esteira.MoverPara(10);')) and (Pos('esteira', P.Message) > 0), 'sem esteira');
  Check(Run(Prog('Robo.MoverJunta(1, 95);')) and Near(J(0), 5), 'juntas sem esteira');
end;

procedure TestCompile;
var N: Integer;
begin
  N := D.Transmissions;
  Check(not P.Check('program T;'#10'begin'#10'  Robo.Mover(1);'#10'end.') and (P.ErrorLine = 3) and (P.ErrorCol > 0) and
    P.Messages[0].IsError, 'comando que nao existe, linha 3');
  Check(not P.Check('program T;'#10'var a: Integer;'#10'begin'#10'  a := ''x'';'#10'end.') and (P.ErrorLine = 4), 'tipo errado, linha 4');
  { o PascalScript tolera a falta do ponto e virgula entre comandos: os dois tem de ser executados }
  Check(Run('program T;'#10'begin'#10'  Garra.Abrir'#10'  Garra.Fechar;'#10'end.') and (D.Transmissions = N + 2), 'sem ponto e virgula');
  N := D.Transmissions;
  Check(not P.Check('program T;'#10'begin'#10'  if True then begin'#10'  Garra.Fechar;'#10'end.') and (P.ErrorLine >= 5), 'falta um end');
  Check(not P.Check(''), 'vazio');
  Check(not P.Check('program T; function MessageBeep(a: Cardinal): Boolean; external ''MessageBeep@user32.dll stdcall''; begin MessageBeep(0); end.'),
    'external recusado');
  Check(not P.Check('program T; uses SysUtils; begin end.'), 'outras units nao existem');
  Check(not P.Check(Prog('DeleteFile(''x'');')), 'sem acesso a arquivo');
  Check(P.Check(Prog('Garra.Abrir;')) and (P.Message = ''), 'certo compila');
  Check(not Run(Prog('Garra.Abrir; erro;')) and (P.State = mpsFailed) and (D.Transmissions = N), 'com erro nada e enviado');
  D.Disable;
  Check(not P.Run(Prog('Garra.Abrir;')) and (Pos('habilite', P.Message) > 0) and (D.Transmissions = N), 'robo desabilitado');
  Ready;
end;

procedure TestRefused;
var N: Integer;
begin
  UseModel(False);
  Run(Prog('Robo.Inicio;'));
  N := D.Transmissions;
  H.Reset;
  Check(Run(Prog('try Robo.MoverJunta(1, 500); Registrar(''passou''); except Registrar(''recusado''); end;'#10 +
    'try Robo.MoverPara(5000, 0, 100); except Registrar(''longe''); end;'#10 +
    'try Robo.MoverPara(150, 0, -30); except Registrar(''mesa''); end;'#10 +
    'try Robo.MoverJunta(9, 90); except Registrar(''junta''); end;'#10 +
    'try Robo.Velocidade(0); except Registrar(''velocidade''); end;'#10 +
    'try Falhar(''meu''); except Registrar(MotivoDoErro); end;')) and
    (Pos('recusado,longe,mesa,junta,velocidade', H.Log.CommaText) = 1) and (Pos('meu', H.Log[5]) > 0) and
    (D.Transmissions = N), 'recusas tratadas pelo programa');
  Check(not Run('program T;'#10'begin'#10'  Garra.Abrir;'#10'  Robo.MoverJunta(1, 500);'#10'  Garra.Fechar;'#10'end.') and
    (P.State = mpsFailed) and (P.ErrorLine = 4) and (D.Transmissions = N + 1), 'recusa sem tratamento para na linha 4');
  Check(not Run('program T; var a, b: Integer; begin a := 1; b := 0; a := a div b; end.') and (P.State = mpsFailed), 'divisao por zero');
  { vai por baixo da mesa }
  Check(Run(Prog('Robo.MoverJuntas([90, 90, 90]);')), 'braco esticado');
end;

procedure TestStop;
const
  LOOPS: array[0..4] of string = (
    'while True do ;',
    'while True do begin try Robo.MoverJunta(1, 95); Robo.MoverJunta(1, 85); except end; end;',
    'while True do try Falhar(''x''); except end;',
    'repeat Esperar(5); until False;',
    'while True do begin try Garra.Abrir; finally Garra.Fechar; end; end;');
var I, N: Integer; T0: QWord; Q: Double;
begin
  UseModel(False);
  for I := 0 to High(LOOPS) do
  begin
    H.Reset; H.StopAfterMs := 80; T0 := GetTickCount64;
    Check(not Run(Prog(LOOPS[I])) and (P.State = mpsStopped), 'PARAR no laco ' + IntToStr(I));
    Check(GetTickCount64 - T0 < 1500, 'para logo, laco ' + IntToStr(I));
    N := D.Transmissions; Sleep(60);
    Check((D.Transmissions = N) and (N = H.SentAtStop) and (D.State = rdsEnabled), 'nada depois do PARAR, laco ' + IntToStr(I));
  end;
  { no meio do movimento, com except e finally tentando mover }
  D.TimeScale := 1;
  H.Reset; H.StopWhenMoving := True;
  Run(Prog('try try Robo.Velocidade(1); Robo.MoverJunta(1, 170); except Garra.Fechar; Robo.Inicio; Registrar(''except''); end;'#10 +
    'finally Garra.Fechar; Robo.Inicio; Registrar(''finally''); end; Robo.Inicio; Registrar(''depois'');'));
  Check((P.State = mpsStopped) and (H.Log.Count = 0) and (D.Transmissions = H.SentAtStop), 'nem except nem finally movem depois do PARAR');
  Q := J(0); Sleep(50); Check(Near(J(0), Q) and (Q < 79), 'o braco parou no caminho');
  D.TimeScale := 200;
  H.Reset; H.StopAt := 'a';
  Run(Prog('Registrar(''a''); Garra.Fechar; Registrar(''b'');'));
  Check((P.State = mpsStopped) and (H.Log.CommaText = 'a') and (D.Transmissions = H.SentAtStop), 'PARAR entre comandos');
  { depois de parar, o proximo programa roda }
  Check(Run(Prog('Garra.Abrir;')), 'roda de novo');
  P.MaxRunMs := 100; H.Reset;
  Check(not Run(Prog('while True do ;')) and (P.State = mpsStopped) and (Pos('Tempo', P.Message) > 0), 'tempo maximo');
  P.MaxRunMs := MA_PASCAL_MAX_MS;
end;

procedure TestFaults;
var N: Integer;
begin
  UseModel(False);
  H.Reset; H.FaultAt := 'x';
  N := D.Transmissions;
  Run(Prog('try Registrar(''x''); Garra.Fechar; except Registrar(''except''); end; Garra.Abrir; Registrar(''fim'');'));
  Check((P.State = mpsFailed) and (Pos('alarme de teste', P.Message) > 0) and (H.Log.CommaText = 'x') and (D.Transmissions = N),
    'alarme nao pode ser ignorado');
  H.Reset; H.LossAt := 'x';
  Run(Prog('Registrar(''x''); try Garra.Fechar; except end; Registrar(''fim'');'));
  Check((P.State = mpsFailed) and (H.Log.CommaText = 'x'), 'perda de comunicacao');
  H.Reset; H.DisableAt := 'x';
  Run(Prog('Registrar(''x''); try Garra.Fechar; except end; Registrar(''fim'');'));
  Check((P.State = mpsFailed) and (H.Log.CommaText = 'x'), 'robo desabilitado no meio');
  Ready;
end;

procedure TestDebug;
const SRC = 'program T;'#10'var i: Integer;'#10'begin'#10'  i := 1;'#10'  Garra.Abrir;'#10'  i := i + 1;'#10'  Garra.Fechar;'#10'end.';
begin
  UseModel(False);
  H.Reset; P.SetBreakpoints([5, 7]);
  Check(Run(SRC) and (H.PauseSeen = 2) and (H.PausedLines = '5 7 '), 'pontos de parada ' + H.PausedLines);
  P.SetBreakpoints([]);
  H.Reset; H.StepOver := True; P.StartPaused;
  Check(Run(SRC) and (Pos('4 5 6 7 ', H.PausedLines) > 0), 'passo a passo ' + H.PausedLines);
  H.Reset;
  Check(Run(SRC) and (H.PauseSeen = 0), 'depois volta a correr direto');
end;

procedure TestSequence;
var S: TMAProgram; R: TMARunner; Q1, Q2: TAIRobotJointValues; G1: Double; I, N1, N2: Integer; Src: string; T0: QWord;
begin
  UseModel(True);
  S := TMAProgram.Create; R := TMARunner.Create(D, S);
  try
    S.Name := '3 caixas (teste)';
    S.SetProfile(D.Model);
    S.Add(MoveStep('ir }'#10'end.', [120.25, 10.5, 40.125, -60.333333], 0.755));
    S.Add(GripperStep('pegar', D.Model.Gripper.MinValue + 7));
    S.Add(WaitStep('', 20));
    S.Add(MoveStep('voltar', [30, -20, 55, -80], 0.3));
    Run(Prog('Robo.Inicio; Garra.Abrir;'));
    N1 := D.Transmissions; T0 := GetTickCount64;
    Check(R.Start(0, 1, False), 'sequencia comeca: ' + R.Message);
    while R.Busy and (GetTickCount64 - T0 < 20000) do begin R.Poll; CheckSynchronize; Sleep(1); end;
    Check(R.State = mrsFinished, 'sequencia termina');
    N1 := D.Transmissions - N1; Q1 := Copy(D.JointPositions); G1 := D.GripperValue;
    Src := SequenceToPascal(S);
    Run(Prog('Robo.Inicio; Garra.Abrir;'));
    N2 := D.Transmissions;
    Check(P.Check(Src), 'o programa gerado compila'#10 + Src);
    Check(Run(Src), 'o programa gerado roda');
    N2 := D.Transmissions - N2; Q2 := Copy(D.JointPositions);
    for I := 0 to High(Q1) do Check(Near(Q1[I], Q2[I], 1e-5), 'mesma junta ' + IntToStr(I));
    Check(Near(G1, D.GripperValue, 1e-4) and (N1 = N2), 'mesma garra e mesmos comandos');
    Check((Pos('Robo.Velocidade(75.5);', Src) > 0) and (Pos('program Sequencia3_caixas_teste;', Src) = 1), 'velocidade e nome');
  finally R.Free; S.Free; end;
end;

begin
  D := TAIRobotFakeDriver.Create(nil); H := THost.Create; H.Log := TStringList.Create;
  D.EventMode := remDirect; D.TimeScale := 200; D.AckDelayMs := 0;
  P := TMAPascal.Create(D);
  P.OnIdle := @H.Idle; P.OnLog := @H.DoLog; P.OnAsk := @H.Ask;
  DefaultFormatSettings.DecimalSeparator := ',';
  try
    TestCommands;
    TestCompile;
    TestRefused;
    TestStop;
    TestFaults;
    TestDebug;
    TestSequence;
    Writeln('MultiArm Pascal: OK checks=', Passed);
  finally P.Free; D.Free; H.Log.Free; H.Free; end;
end.
