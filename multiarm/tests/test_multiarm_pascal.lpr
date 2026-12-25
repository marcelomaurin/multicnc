program test_multiarm_pascal;
{ Linguagem .mpas: comandos, erros com linha, recusa tratavel, PARAR em qualquer
  ponto, alarme, depuracao e conversao da sequencia ensinada. Driver simulado. }
{$mode objfpc}{$H+}
uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Classes, SysUtils, Math, airobot_model, airobot_driver, airobot_fakedriver,
  airobot_tablecal, airobot_objects, multiarm_vision,
  multiarm_catalog, multiarm_program, multiarm_protocol, multiarm_runner, multiarm_pascal;

type
  THost = class
    Log: TStringList;
    Answer: Boolean;
    StopAt, FaultAt, LossAt, DisableAt: string;   // age quando este texto aparece no registro
    SwapEmptyCam: TMAFakeCameraSource;
    SwapEmptyImg: TAIVisionImage;
    StopAfterMs: Integer;
    StopWhenMoving: Boolean;
    PauseSeen: Integer;
    PausedLines: string;
    StepOver: Boolean;
    ReadsLeft: Integer;      // le as variaveis esta quantidade de vezes em cada pausa
    ResumedByRead: Boolean;
    VarNames: string;
    T0: QWord;
    SentAtStop: Integer;
    procedure DoLog(const S: string);
    procedure Idle(Sender: TObject);
    procedure Change(Sender: TObject);
    function Ask(const S: string): Boolean;
    procedure Reset;
  end;

  { guarda as posicoes enviadas ao robo }
  TRecordDriver = class(TAIRobotFakeDriver)
  protected
    function DoSendMoveJoints(const ACommand: TAIRobotCommandInfo; out AError: string): Boolean; override;
  public
    Sent: array of TAIRobotJointValues;
  end;

  TRealLikeDriver = class(TAIRobotFakeDriver)
  protected
    function IsSimulated: Boolean; override;
  end;

var
  Passed: Integer;
  D: TRecordDriver;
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

function TRealLikeDriver.IsSimulated: Boolean;
begin
  Result := False;
end;

function TRecordDriver.DoSendMoveJoints(const ACommand: TAIRobotCommandInfo; out AError: string): Boolean;
begin
  SetLength(Sent, Length(Sent) + 1);
  Sent[High(Sent)] := Copy(ACommand.Target);
  Result := inherited DoSendMoveJoints(ACommand, AError);
end;

{ menor altura entre duas posicoes, do jeito que o robo se move }
function LowestZ(const A, B: TAIRobotJointValues): Double;
var J, K: Integer; Q: TAIRobotJointValues;
begin
  Result := 1e9; Q := Copy(A);
  if P.SequentialJoints then
  begin
    for J := 0 to High(Q) do
      for K := 0 to 50 do
      begin
        Q[J] := A[J] + (B[J] - A[J]) * K / 50;
        Result := Min(Result, D.Model.ForwardKinematics(Q).P.Z);
      end;
  end
  else
    for K := 0 to 50 do
    begin
      for J := 0 to High(Q) do Q[J] := A[J] + (B[J] - A[J]) * K / 50;
      Result := Min(Result, D.Model.ForwardKinematics(Q).P.Z);
    end;
end;

procedure THost.DoLog(const S: string);
begin
  Log.Add(S);
  if (StopAt <> '') and (S = StopAt) then begin P.Stop; SentAtStop := D.Transmissions; end;
  if (FaultAt <> '') and (S = FaultAt) then D.SimulateFault('alarme de teste');
  if (LossAt <> '') and (S = LossAt) then D.SimulateLinkLoss;
  if (DisableAt <> '') and (S = DisableAt) then D.Disable;
  if (SwapEmptyCam <> nil) and (SwapEmptyImg <> nil) and (S = 'transferiu_1') then
  begin
    SwapEmptyCam.PushFrame(SwapEmptyImg, nil, True, 0);
    SwapEmptyCam := nil;
  end;
end;

procedure THost.Idle(Sender: TObject);
var Vars: TMAPasVariables; I: Integer;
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
    if ReadsLeft > 0 then
    begin
      Dec(ReadsLeft);
      P.ReadVariables(Vars);
      if P.State <> mpsPaused then ResumedByRead := True;
      VarNames := '';
      for I := 0 to High(Vars) do VarNames := VarNames + Vars[I].Name + '=' + Vars[I].Value + ' ';
      Exit;
    end;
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
  SwapEmptyCam := nil; SwapEmptyImg := nil;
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
  Check(Run(Prog('Robo.MoverJuntas([90, 90, 90]);')), 'braco esticado, juntas ao mesmo tempo');
  { a mesa vale para movimento por junta, nao so para MoverPara. O Doctor move uma por vez }
  UseModel(False);
  P.SequentialJoints := True;
  Check(Run(Prog('Robo.Inicio;')), 'inicio antes do braco esticado');
  N := D.Transmissions;
  Check(not Run(Prog('Robo.MoverJuntas([90, 90, 90]);')) and (Pos('abaixo da mesa', P.Message) > 0) and
    (D.Transmissions = N), 'MoverJuntas por baixo da mesa recusado sem enviar: ' + P.Message);
  Check(not Run(Prog('Robo.MoverJunta(2, 1);')) and (Pos('abaixo da mesa', P.Message) > 0) and
    (D.Transmissions = N), 'MoverJunta por baixo da mesa recusado sem enviar: ' + P.Message);
  Check(not Run(Prog('Robo.Comando(''MOVESERVO=2,1'');')) and (Pos('abaixo da mesa', P.Message) > 0) and
    (D.Transmissions = N), 'comando padrao por baixo da mesa recusado sem enviar: ' + P.Message);
  Check(Run(Prog('Robo.MoverJunta(3, 90); Robo.MoverJunta(2, 90);')), 'braco esticado, cotovelo primeiro');
  P.SequentialJoints := False;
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
  { mostrar as variaveis nao pode retomar o programa }
  H.Reset; P.SetBreakpoints([6]); H.ReadsLeft := 20; H.ResumedByRead := False;
  Check(Run(SRC) and (H.PauseSeen = 1) and not H.ResumedByRead, 'ler variaveis retomou o programa pausado');
  Check(Trim(UpperCase(H.VarNames)) = 'I=1', 'variaveis na pausa: ' + H.VarNames);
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

procedure TestVisionAndTrajectory;
var
  Store, Store2: TMAVisionStore;
  CamEntry: TMACameraEntry;
  FakeCam: TMAFakeCameraSource;
  EmptyImg, FrameImg, SmallImg: TAIVisionImage;
  EmptyDepth, FrameDepth: TAIDepthMap;
  Det: TAIDetectedObjects;
  Err, JsonPath, SampleDir: string;
  BeforeSend: Integer;
  RealDrv: TRealLikeDriver;
  RealPas: TMAPascal;
  Src: TStringList;
  X, Y, SlotId1, SlotId2, I, WarnCount: Integer;
  SX1, SY1, SX2, SY2, DiagR: Double;
  ReuseImg: TAIVisionImage;
  ImgPtr: Pointer;
  BigDet: TAIDetectedObject;
  BadSL: TStringList;
  OrigAreaX, TX, TY, TZ, MinTransferZ: Double;
  HeapBefore, HeapAfter: PtrUInt;
  ModeIdx, SampleIdx, ValidCount: Integer;
  ObjImg03: TAIVisionImage;

  procedure PaintRect(Img: TAIVisionImage; X0, Y0, X1, Y1: Integer; R, G, B: Byte);
  var PX, PY: Integer;
  begin
    for PY := Y0 to Y1 do
      for PX := X0 to X1 do
        Img.SetPixel(PX, PY, R, G, B);
  end;

  procedure CheckSample(const AFileName: string);
  var SPath: string;
  begin
    SPath := SampleDir + AFileName;
    Check(FileExists(SPath), 'exemplo ausente: ' + SPath);
    Src.LoadFromFile(SPath);
    H.Reset; Ready;
    Store.ClearRuntimeSlots('');
    Check(P.Run(Src.Text), 'sample ' + AFileName + ' rodou sem erro: ' + P.Message);
  end;

begin
  UseModel(False);
  Ready;
  Store := TMAVisionStore.Create;
  FakeCam := TMAFakeCameraSource.Create(True);
  EmptyImg := TAIVisionImage.Create(640, 480);
  FrameImg := TAIVisionImage.Create(640, 480);
  SmallImg := TAIVisionImage.Create(320, 240);
  EmptyDepth := nil; FrameDepth := nil;
  try
    for Y := 0 to 479 do
      for X := 0 to 639 do
      begin
        EmptyImg.SetPixel(X, Y, 40, 40, 40);
        FrameImg.SetPixel(X, Y, 40, 40, 40);
      end;
    for Y := 0 to 239 do
      for X := 0 to 319 do
        SmallImg.SetPixel(X, Y, 40, 40, 40);

    { objeto azul dentro da area 'entrada' em torno de (200, 0) }
    PaintRect(FrameImg, 280, 230, 320, 270, 30, 80, 230);

    CamEntry := Store.AddOrUpdateCamera('cam_mesa', mckFake, 0, '');
    CamEntry.Calibration.Clear;
    CamEntry.Calibration.AddPoint(100, 100, 100, -120);
    CamEntry.Calibration.AddPoint(500, 100, 300, -120);
    CamEntry.Calibration.AddPoint(500, 400, 300, 120);
    CamEntry.Calibration.AddPoint(100, 400, 100, 120);
    Check(CamEntry.Calibration.Solve(640, 480, Err), 'calibracao 4 pontos: ' + Err);
    CamEntry.EmptyImage.Assign(EmptyImg);
    CamEntry.HasEmptyTable := True;

    CamEntry := Store.AddOrUpdateCamera('mesa', mckFake, 0, '');
    CamEntry.Calibration.Clear;
    CamEntry.Calibration.AddPoint(100, 100, 100, -120);
    CamEntry.Calibration.AddPoint(500, 100, 300, -120);
    CamEntry.Calibration.AddPoint(500, 400, 300, 120);
    CamEntry.Calibration.AddPoint(100, 400, 100, 120);
    Check(CamEntry.Calibration.Solve(640, 480, Err), 'calibracao mesa: ' + Err);
    CamEntry.EmptyImage.Assign(EmptyImg);
    CamEntry.HasEmptyTable := True;

    Check(Store.DefineArea('entrada', Poly2D([160, -60, 240, -60, 240, 20, 160, 20]), Err), 'area entrada: ' + Err);
    Check(Store.DefineArea('saida', Poly2D([175, 20, 235, 20, 235, 70, 175, 70]), Err), 'area saida: ' + Err);
    Check(Store.DefineArea('saida_pequena', Poly2D([230, 20, 275, 20, 275, 65, 230, 65]), Err), 'area saida_pequena: ' + Err);
    Check(Store.DefineArea('azul', Poly2D([140, 20, 200, 20, 200, 70, 140, 70]), Err), 'area azul: ' + Err);
    Check(Store.DefineArea('vermelho', Poly2D([140, 30, 185, 30, 185, 75, 140, 75]), Err), 'area vermelho: ' + Err);
    Check(Store.DefineArea('verde', Poly2D([190, 30, 235, 30, 235, 75, 190, 75]), Err), 'area verde: ' + Err);

    Store.Detector.SetEmptyTable(EmptyImg, EmptyDepth);
    Check(Store.Detector.Detect(FrameImg, FrameDepth, CamEntry.Calibration,
      Store.FindArea('entrada').Points, 20, Store.Catalog, Det, Err), 'detect inicial: ' + Err);
    Check(Length(Det) = 1, '1 objeto sintetico detectado');
    Store.Catalog.Teach('bloco_azul', Det[0]);

    FakeCam.PushFrame(FrameImg, FrameDepth, True, 0);
    Store.SetCameraOverride('cam_mesa', FakeCam);
    Store.SetCameraOverride('mesa', FakeCam);
    P.VisionStore := Store;

    { 1. Camera.Usar / Capturar (sucesso, perda de sinal e recusa) }
    H.Reset; Ready;
    Check(P.Run(
      'var ok1: Boolean; e1, e2: string; begin ' +
      '  try Camera.Capturar; except e1 := MotivoDoErro; end; ' +
      '  try Camera.Usar(''nao_existe''); except e2 := MotivoDoErro; end; ' +
      '  Camera.Usar(''cam_mesa''); ' +
      '  ok1 := Camera.Capturar; ' +
      '  Registrar(''ok1='' + Format(''%d'', [Ord(ok1)])); ' +
      '  Registrar(''e1='' + e1); Registrar(''e2='' + e2); ' +
      'end.'), 'camera usar/capturar');
    Check(H.Log.IndexOf('ok1=1') >= 0, 'Camera.Capturar retornou True');
    Check(Pos('e1=Nenhuma camera', H.Log.Text) > 0, 'Capturar sem Usar recusado');
    Check(Pos('e2=Camera "nao_existe"', H.Log.Text) > 0, 'Usar camera inexistente recusado');

    FakeCam.SetSignalLost(True);
    H.Reset; Ready;
    Check(P.Run('begin Camera.Usar(''cam_mesa''); if not Camera.Capturar then Registrar(''sem_sinal''); end.'),
      'camera sem sinal retorna False');
    Check(H.Log.IndexOf('sem_sinal') >= 0, 'Capturar sem sinal retornou False');
    FakeCam.SetSignalLost(False);

    { 2. Visao.DetectarTodos, Visao.Detectar, altura do catalogo, nome nao ensinado e Ignorar }
    H.Reset; Ready;
    Check(P.Run(
      'var L1, L2, L3, L4: TObjetos; eArea, eUnk: string; begin ' +
      '  Camera.Usar(''cam_mesa''); ' +
      '  Camera.Capturar; ' +
      '  L1 := Visao.DetectarTodos(''entrada'', 20); ' +
      '  L2 := Visao.Detectar(''bloco_azul'', ''entrada''); ' +
      '  try Visao.Detectar(''nao_ensinado'', ''entrada''); except eUnk := MotivoDoErro; end; ' +
      '  Visao.Ignorar(L1[0], ''teste''); ' +
      '  L3 := Visao.DetectarTodos(''entrada'', 20); ' +
      '  Camera.Capturar; ' +
      '  L4 := Visao.DetectarTodos(''entrada'', 20); ' +
      '  try Visao.DetectarTodos(''nao_existe'', 20); except eArea := MotivoDoErro; end; ' +
      '  Registrar(Format(''%d,%d,%d,%d,%s'', [Length(L1), Length(L2), Length(L3), Length(L4), L2[0].Nome])); ' +
      '  Registrar(''eArea='' + eArea); Registrar(''eUnk='' + eUnk); ' +
      'end.'), 'visao detectar e ignorar');
    Check(H.Log.IndexOf('1,1,0,0,bloco_azul') >= 0, 'Detectar/Ignorar persistiu apos recaptura');
    Check(Pos('eArea=Area "nao_existe"', H.Log.Text) > 0, 'Detectar area inexistente recusado');
    Check(Pos('eUnk=Objeto "nao_ensinado"', H.Log.Text) > 0, 'Detectar nome nao ensinado recusado');

    { Altura do catalogo: objeto ensinado com 60 mm usa 60 mm (nao 20 mm fixo), e 0 mm sem profundidade recusa }
    BigDet := Det[0];
    BigDet.Height := 60.0;
    Store.Catalog.Teach('bloco_alto', BigDet);
    H.Reset; Ready;
    Check(P.Run(
      'var L: TObjetos; begin ' +
      '  Camera.Usar(''cam_mesa''); Camera.Capturar; ' +
      '  L := Visao.Detectar(''bloco_alto'', ''entrada''); ' +
      '  Registrar(Format(''h=%d,n=%d'', [Round(L[0].Altura), Length(L)])); ' +
      'end.'), 'altura do catalogo 60mm');
    Check(H.Log.IndexOf('h=60,n=1') >= 0, 'Detectar usou altura 60 mm do catalogo');

    BigDet.Height := 0;
    Store.Catalog.Teach('bloco_sem_alt', BigDet);
    H.Reset; Ready;
    Check(P.Run(
      'var err: string; begin ' +
      '  Camera.Usar(''cam_mesa''); Camera.Capturar; ' +
      '  try Visao.Detectar(''bloco_sem_alt'', ''entrada''); except err := MotivoDoErro; end; ' +
      '  Registrar(''eAlt='' + err); ' +
      'end.'), 'objeto sem altura e sem profundidade recusado');
    Check(Pos('eAlt=Objeto "bloco_sem_alt" sem altura', H.Log.Text) > 0, 'sem altura e sem profundidade recusado');
    Store.Catalog.Delete('bloco_alto');
    Store.Catalog.Delete('bloco_sem_alt');

    { 3. Seguranca: imagem antiga (> 2000 ms) e resolucao errada nao movem o robo }
    FakeCam.SetAgeMs(2500);
    H.Reset; Ready;
    BeforeSend := D.Transmissions;
    Check(P.Run(
      'var err: string; begin ' +
      '  Camera.Usar(''cam_mesa''); Camera.Capturar; ' +
      '  try Visao.DetectarTodos(''entrada'', 20); except err := MotivoDoErro; end; ' +
      '  Registrar(err); ' +
      'end.'), 'imagem antiga recusada');
    Check(Pos('Imagem antiga', H.Log.Text) > 0, 'mensagem de imagem antiga');
    Check(D.Transmissions = BeforeSend, 'imagem antiga nunca move o robo');
    FakeCam.SetAgeMs(0);

    FakeCam.PushFrame(SmallImg, FrameDepth, True, 0);
    H.Reset; Ready;
    BeforeSend := D.Transmissions;
    Check(P.Run(
      'var err: string; begin ' +
      '  Camera.Usar(''cam_mesa''); Camera.Capturar; ' +
      '  try Visao.DetectarTodos(''entrada'', 20); except err := MotivoDoErro; end; ' +
      '  Registrar(err); ' +
      'end.'), 'resolucao errada recusada');
    Check(Pos('Resolucao da imagem', H.Log.Text) > 0, 'mensagem de resolucao errada');
    Check(D.Transmissions = BeforeSend, 'resolucao errada nunca move o robo');
    FakeCam.PushFrame(FrameImg, FrameDepth, True, 0);

    { Seguranca: imagem simulada com robo real recusada e zero transmissoes }
    RealDrv := TRealLikeDriver.Create(nil);
    RealDrv.EventMode := remDirect; RealDrv.TimeScale := 200; RealDrv.AckDelayMs := 0;
    RealDrv.SetModel(D.Model);
    RealDrv.Connect;
    RealDrv.AuthorizePhysicalMotion('operador');
    RealDrv.Enable;
    RealPas := TMAPascal.Create(RealDrv);
    RealPas.VisionStore := Store;
    RealPas.OnLog := @H.DoLog;
    try
      H.Reset;
      Check(RealPas.Run(
        'var err: string; begin ' +
        '  Camera.Usar(''cam_mesa''); Camera.Capturar; ' +
        '  try Visao.DetectarTodos(''entrada'', 20); except err := MotivoDoErro; end; ' +
        '  Registrar(err); ' +
        'end.'), 'imagem simulada com robo real recusada: ' + RealPas.Message);
      Check(Pos('Imagem simulada nao pode ser usada com o robo real', H.Log.Text) > 0,
        'mensagem de imagem simulada em robo real');
      Check(RealDrv.Transmissions = 0, 'robo real nao recebeu movimento com imagem simulada');
    finally
      RealPas.Free;
      RealDrv.Free;
    end;

    { 4. Areas: Definir, LugarLivre, Ocupar, area cheia nao move, Limpar }
    H.Reset; Ready;
    BeforeSend := D.Transmissions;
    Check(P.Run(
      'var L: TObjetos; S1, S2, S3: TLugar; eDef, eOc: string; begin ' +
      '  try Areas.Definir(''curta'', [0, 0, 10, 0]); except eDef := MotivoDoErro; end; ' +
      '  Camera.Usar(''cam_mesa''); Camera.Capturar; ' +
      '  L := Visao.DetectarTodos(''entrada'', 20); ' +
      '  S1 := Areas.LugarLivre(''saida_pequena'', L[0], 15); ' +
      '  if S1.Livre then Areas.Ocupar(S1); ' +
      '  S2 := Areas.LugarLivre(''saida_pequena'', L[0], 15); ' +
      '  try Areas.Ocupar(S2); except eOc := MotivoDoErro; end; ' +
      '  if S2.Livre then Robo.MoverPara(S2.X, S2.Y, 60); ' +
      '  Areas.Limpar(''saida_pequena''); ' +
      '  S3 := Areas.LugarLivre(''saida_pequena'', L[0], 15); ' +
      '  Registrar(Format(''%d,%d,%d'', [Ord(S1.Livre), Ord(S2.Livre), Ord(S3.Livre)])); ' +
      '  Registrar(''eDef='' + eDef); Registrar(''eOc='' + eOc); ' +
      'end.'), 'areas definir/lugarlivre/ocupar/limpar');
    Check(H.Log.IndexOf('1,0,1') >= 0, 'area cheia retornou Livre=False e Limpar liberou');
    Check(D.Transmissions = BeforeSend, 'area cheia nao enviou movimento');
    Check(Pos('eDef=Area precisa', H.Log.Text) > 0, 'Definir com 2 pontos recusado');
    Check(Pos('eOc=Lugar invalido', H.Log.Text) > 0, 'Ocupar lugar ocupado recusado');

    { 5. Robo.Calcular e Robo.Seguir: Calcular nao move, Seguir apos mover recusa }
    H.Reset; Ready;
    BeforeSend := D.Transmissions;
    Check(P.Run(
      'var T, TBad: TTrajetoria; eMov, eBad: string; begin ' +
      '  T := Robo.Calcular(200, 0, 60, 120); ' +
      '  Registrar(Format(''calc=%d'', [Ord(T.Valida)])); ' +
      '  TBad := Robo.Calcular(200, 0, -10, 120); ' +
      '  try Robo.Seguir(TBad); except eBad := MotivoDoErro; end; ' +
      '  Registrar(''eBad='' + eBad); ' +
      '  Robo.Seguir(T); ' +
      '  T := Robo.Calcular(200, 30, 60, 120); ' +
      '  Robo.MoverJunta(1, 20); ' +
      '  try Robo.Seguir(T); except eMov := MotivoDoErro; end; ' +
      '  Registrar(''eMov='' + eMov); ' +
      'end.'), 'robo calcular e seguir');
    Check(H.Log.IndexOf('calc=1') >= 0, 'Robo.Calcular retornou Valida=True');
    Check(D.Transmissions > BeforeSend, 'Robo.Seguir moveu o robo');
    Check(Pos('eBad=Trajetoria invalida', H.Log.Text) > 0, 'Seguir trajetoria invalida recusado');
    Check(Pos('eMov=O robo mudou de posicao', H.Log.Text) > 0, 'Seguir apos mover recusado');

    { Calcular sozinho nunca transmite ao robo }
    H.Reset; Ready;
    BeforeSend := D.Transmissions;
    Check(P.Run('var T: TTrajetoria; begin T := Robo.Calcular(200, 0, 60, 120); end.'), 'Calcular sozinho');
    Check(D.Transmissions = BeforeSend, 'Calcular nao transmitiu movimento');

    { 6. SaveToFile / LoadFromFile de multiarm_vision }
    JsonPath := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'test_multiarm_visao.json';
    if FileExists(JsonPath) then DeleteFile(JsonPath);
    Check(Store.SaveToFile(JsonPath), 'SaveToFile');
    Store2 := TMAVisionStore.Create;
    try
      Check(Store2.LoadFromFile(JsonPath, Err), 'LoadFromFile: ' + Err);
      Check(Store2.FindCamera('cam_mesa') <> nil, 'camera carregada do JSON');
      Check(Store2.FindCamera('cam_mesa').Calibration.Valid, 'calibracao carregada do JSON');
      Check(Store2.FindCamera('cam_mesa').HasEmptyTable, 'mesa vazia carregada do JSON');
      Check(Store2.FindArea('entrada') <> nil, 'area carregada do JSON');
      Check(Store2.Catalog.IndexOf('bloco_azul') >= 0, 'catalogo carregado do JSON');
    finally
      Store2.Free;
      if FileExists(JsonPath) then DeleteFile(JsonPath);
    end;

    { 7. Compilar e rodar exemplos em samples/visao/ }
    SampleDir := ExpandFileName(ExtractFilePath(ParamStr(0)) + '..' + PathDelim + 'samples' + PathDelim + 'visao' + PathDelim);
    Src := TStringList.Create;
    try
      CheckSample('01_testar_deteccao.mpas');
      Store.Catalog.Delete('bloco_azul');
      Store.Catalog.Teach('peca', Det[0]);
      CheckSample('02_mover_um_objeto.mpas');
      { 03 com objeto real (~55x55 mm) na entrada: transfere 1 e depois esvazia }
      ObjImg03 := TAIVisionImage.Create(640, 480);
      try
        for Y := 0 to 479 do
          for X := 0 to 639 do
            ObjImg03.SetPixel(X, Y, 40, 40, 40);
        { 1 objeto normal em (~185, -38) e 1 objeto fora do alcance em (~135, -80) }
        PaintRect(ObjImg03, 255, 190, 285, 220, 30, 80, 230);
        PaintRect(ObjImg03, 155, 135, 185, 165, 30, 80, 230);
        FakeCam.PushFrame(ObjImg03, FrameDepth, True, 0);
        H.Reset; Ready;
        H.SwapEmptyCam := FakeCam; H.SwapEmptyImg := EmptyImg;
        Store.ClearRuntimeSlots('');
        Store.OccupySlot('saida', 999, 135, 35, 35);
        Src.LoadFromFile(SampleDir + '03_esvaziar_area.mpas');
        Check(P.Run(StringReplace(Src.Text, 'Areas.Ocupar(Lugar);',
          'Areas.Ocupar(Lugar); Registrar(''transferiu_1'');', [])),
          '03_esvaziar_area com objeto real: ' + P.Message);
        Check(H.Log.IndexOf('Objetos transferidos: 1') >= 0, '03_esvaziar_area transferiu 1 objeto');
      finally
        H.SwapEmptyCam := nil; H.SwapEmptyImg := nil;
        ObjImg03.Free;
      end;
      FakeCam.PushFrame(EmptyImg, FrameDepth, True, 0);
      CheckSample('03_esvaziar_area.mpas');
      BigDet := Det[0]; BigDet.Width := 15; BigDet.Length := 15; BigDet.Color[0] := 200; BigDet.Color[1] := 40; BigDet.Color[2] := 40;
      Store.Catalog.Teach('parafuso', BigDet);
      BigDet.Width := 30; BigDet.Length := 30; BigDet.Color[0] := 40; BigDet.Color[1] := 200; BigDet.Color[2] := 40;
      Store.Catalog.Teach('porca', BigDet);
      CheckSample('04_separar_por_tipo.mpas');
    finally
      Src.Free;
    end;

    { 8. external recusado em tempo de compilacao }
    H.Reset; Ready;
    Check(not P.Run('procedure Foo; external ''kernel32.dll''; begin Foo; end.'), 'external recusado na compilacao');

    { 9. Objetos 100x100 na saida (folga 10): sem sobreposicao, inteiros na area e cruzamento entre areas }
    Store.ClearRuntimeSlots('');
    Check(Store.DefineArea('area_100', Poly2D([0, 0, 320, 0, 320, 180, 0, 180]), Err), 'area_100: ' + Err);
    Check(Store.DefineArea('area_100_b', Poly2D([50, 0, 350, 0, 350, 180, 50, 180]), Err), 'area_100_b: ' + Err);
    DiagR := 0.5 * Sqrt(Sqr(100.0) + Sqr(100.0));
    Check(Store.FindFreeSlot('area_100', 100, 100, 10, SlotId1, SX1, SY1, Err), 'slot1 100x100: ' + Err);
    Check((SX1 >= DiagR - 0.1) and (SY1 >= DiagR - 0.1) and (SX1 <= 320 - DiagR + 0.1) and (SY1 <= 180 - DiagR + 0.1),
      'objeto1 inteiro dentro da area');
    Store.OccupySlot('area_100', SlotId1, SX1, SY1, 0);
    Check(Store.FindFreeSlot('area_100_b', 100, 100, 10, SlotId2, SX2, SY2, Err), 'slot2 100x100 em area cruzada: ' + Err);
    Check(Hypot(SX2 - SX1, SY2 - SY1) >= 2 * DiagR + 10 - 0.1, 'dois objetos 100x100 nao se sobrepoem');

    { 10. Conferir (P.Check) valida nomes de camera, objeto e area com aviso }
    Check(P.Check(
      'const ENT = ''entrada''; AREA_FALTA = ''nao_existe''; '#10 +
      'begin'#10 +
      '  Areas.Definir(''dinamica'', [0, 0, 100, 0, 100, 100]);'#10 +
      '  Camera.Usar(''cam_mesa'');'#10 +
      '  Camera.Usar(''cam_falta'');'#10 +
      '  Visao.Detectar(''obj_falta'', ENT);'#10 +
      '  Visao.DetectarTodos(''dinamica'', 20);'#10 +
      '  Visao.DetectarTodos(AREA_FALTA, 20);'#10 +
      'end.'), 'Check com avisos de nomes');
    WarnCount := 0;
    for I := 0 to High(P.Messages) do
    begin
      Check(not P.Messages[I].IsError, 'aviso de nome nao e erro');
      if Pos('dinamica', P.Messages[I].Text) > 0 then
        Check(False, 'area definida no proprio programa nao gera aviso');
      Inc(WarnCount);
    end;
    if WarnCount <> 3 then
      for I := 0 to High(P.Messages) do Writeln('  MSG[', I, ']: ', P.Messages[I].Text);
    Check(WarnCount = 3, Format('Check emitiu %d avisos (esperado 3)', [WarnCount]));

    { 11. ReadFrame reutiliza o objeto de imagem (sem vazamento em 200 capturas) }
    ReuseImg := TAIVisionImage.Create(1, 1);
    ImgPtr := Pointer(ReuseImg);
    try
      FakeCam.PushFrame(FrameImg, FrameDepth, True, 0);
      FakeCam.ReadFrame(ReuseImg, FrameDepth);
      HeapBefore := GetHeapStatus.TotalAllocated;
      for I := 1 to 200 do
      begin
        Check(FakeCam.ReadFrame(ReuseImg, FrameDepth), 'ReadFrame reutilizado');
        Check(Pointer(ReuseImg) = ImgPtr, 'ReadFrame nao realocou TAIVisionImage');
      end;
      HeapAfter := GetHeapStatus.TotalAllocated;
      Check(HeapAfter <= HeapBefore + 64 * 1024, '200 capturas sem vazamento de memoria');
    finally
      ReuseImg.Free;
    end;

    { 12. Capturar recusa imagem tirada antes do fim do ultimo movimento }
    FakeCam.SetAgeMs(0);
    H.Reset; Ready;
    Check(P.Run(
      'begin ' +
      '  Camera.Usar(''cam_mesa''); ' +
      '  Robo.MoverJunta(1, 15); ' +
      '  if Camera.Capturar then Registrar(''cap_ok''); ' +
      'end.'), 'capturar apos movimento com quadro novo');
    Check(H.Log.IndexOf('cap_ok') >= 0, 'quadro pos-movimento aceito');

    FakeCam.SetAgeMs(2500);
    H.Reset; Ready;
    Check(P.Run(
      'begin ' +
      '  Camera.Usar(''cam_mesa''); ' +
      '  Robo.MoverJunta(1, 20); ' +
      '  if not Camera.Capturar then Registrar(''cap_antigo_recusado''); ' +
      'end.'), 'capturar quadro pre-movimento recusado');
    Check(H.Log.IndexOf('cap_antigo_recusado') >= 0, 'quadro tirado antes do movimento recusado');
    FakeCam.SetAgeMs(0);

    { 13. Cadastro em pasta compartilhada Maurinsoft\MultiSuite }
    Check(Pos('Maurinsoft', TMAVisionStore.DefaultFilePath) > 0, 'DefaultFilePath usa Maurinsoft\\MultiSuite');

    { 14. Cadastro: nome com barra, profundidade da mesa vazia e JSON invalido nao apaga dados }
    CamEntry := Store.AddOrUpdateCamera('mesa/1', mckFake, 0, '');
    CamEntry.EmptyImage.Assign(EmptyImg);
    SetLength(CamEntry.EmptyDepth, 640 * 480);
    CamEntry.EmptyDepth[0] := 750;
    CamEntry.HasEmptyTable := True;
    JsonPath := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'test_visao_depth.json';
    Check(Store.SaveToFile(JsonPath), 'SaveToFile com mesa/1 e profundidade');
    Store2 := TMAVisionStore.Create;
    BadSL := TStringList.Create;
    try
      Check(Store2.LoadFromFile(JsonPath, Err), 'LoadFromFile com mesa/1 e profundidade: ' + Err);
      Check(Store2.FindCamera('mesa/1') <> nil, 'camera mesa/1 carregada');
      Check((Length(Store2.FindCamera('mesa/1').EmptyDepth) = 640 * 480) and
            (Store2.FindCamera('mesa/1').EmptyDepth[0] = 750), 'profundidade da mesa vazia preservada');
      { JSON com tipo errado nao gera excecao e preserva Store2 }
      BadSL.Text := '{"format":"MultiArm.Vision","cameras":"tipo_errado"}';
      BadSL.SaveToFile(JsonPath);
      Check(not Store2.LoadFromFile(JsonPath, Err), 'JSON com tipo errado retorna False');
      Check(Store2.FindCamera('mesa/1') <> nil, 'Store2 preservado apos LoadFromFile falhar');
      { um item estragado tambem recusa: se fosse pulado, a gravacao seguinte o apagaria }
      BadSL.Text := '{"format":"MultiArm.Vision","cameras":[5]}';
      BadSL.SaveToFile(JsonPath);
      Check((not Store2.LoadFromFile(JsonPath, Err)) and (Err <> ''), 'camera estragada recusa o arquivo');
      BadSL.Text := '{"format":"MultiArm.Vision","areas":[{"name":"a","points":[{"x":0,"y":0},7,{"x":9,"y":9}]}]}';
      BadSL.SaveToFile(JsonPath);
      Check((not Store2.LoadFromFile(JsonPath, Err)) and (Err <> ''), 'ponto estragado recusa o arquivo');
      Check(Store2.FindCamera('mesa/1') <> nil, 'cadastro preservado com item estragado');
    finally
      BadSL.Free;
      Store2.Free;
      if FileExists(JsonPath) then DeleteFile(JsonPath);
    end;

    { 15. Areas.Definir nao altera cadastro, recusa poligono cruzado e area > 2000 mm }
    OrigAreaX := Store.FindArea('entrada').Points[0].X;
    H.Reset; Ready;
    Check(P.Run(
      'var eCross, eBig: string; begin ' +
      '  Areas.Definir(''entrada'', [0, 0, 50, 0, 50, 50, 0, 50]); ' +
      '  try Areas.Definir(''cruz'', [0, 0, 100, 100, 100, 0, 0, 100]); except eCross := MotivoDoErro; end; ' +
      '  try Areas.Definir(''enorme'', [0, 0, 3000, 0, 3000, 3000, 0, 3000]); except eBig := MotivoDoErro; end; ' +
      '  Registrar(''eCross='' + eCross); Registrar(''eBig='' + eBig); ' +
      'end.'), 'areas runtime/ValidPolygon/limite');
    Check(Abs(Store.FindArea('entrada').Points[0].X - OrigAreaX) < 0.001,
      'Areas.Definir nao alterou a area cadastrada do usuario');
    Check(Pos('eCross=', H.Log.Text) > 0, 'poligono cruzado recusado');
    Check(Pos('eBig=Area muito grande', H.Log.Text) > 0, 'area > 2000 mm recusada');

    { 16. Areas.Ocupar recusa SlotId desconhecido }
    H.Reset; Ready;
    Check(P.Run(
      'var L: TLugar; err: string; begin ' +
      '  L.Id := 99999; L.Area := ''entrada''; L.X := 180; L.Y := 0; L.Livre := True; ' +
      '  try Areas.Ocupar(L); except err := MotivoDoErro; end; ' +
      '  Registrar(''eUnkSlot='' + err); ' +
      'end.'), 'Ocupar com Id desconhecido recusado');
    Check(Pos('eUnkSlot=Lugar desconhecido', H.Log.Text) > 0, 'mensagem de lugar desconhecido');

    { 17. 70 caminhos em cada modo (ensaiado com 200): altura medida no caminho enviado ao robo, amostrado mais fino que a conferencia }
    for ModeIdx := 0 to 1 do
    begin
      P.SequentialJoints := ModeIdx = 1;
      ValidCount := 0;
      MinTransferZ := 1e9;
      for SampleIdx := 0 to 69 do
      begin
        TX := 125 + (SampleIdx * 37) mod 105;
        TY := -90 + (SampleIdx * 53) mod 181;
        TZ := 15 + (SampleIdx * 19) mod 50;
        H.Reset; Ready;
        D.Sent := nil;
        Check(P.Run(
          'var T: TTrajetoria; begin Robo.Inicio; ' +
          '  T := Robo.Calcular(' + IntToStr(Round(TX)) + ', ' + IntToStr(Round(TY)) + ', ' + IntToStr(Round(TZ)) + ', 80); ' +
          '  if T.Valida then begin Registrar(''ok''); Robo.Seguir(T); end else Registrar(''motivo='' + T.Motivo); end.'), 'Calcular caminhos: ' + P.Message);
        if H.Log.IndexOf('ok') >= 0 then
        begin
          Inc(ValidCount);
          { 0 = Inicio, 1 = subida; do 1 ao penultimo e o trecho do meio; o ultimo e a descida }
          Check(Length(D.Sent) >= 4, 'caminho enviado com subida, meio e descida');
          for I := 2 to High(D.Sent) - 1 do
            MinTransferZ := Min(MinTransferZ, LowestZ(D.Sent[I - 1], D.Sent[I]));
          with D.Model.ForwardKinematics(D.Sent[High(D.Sent)]).P do
            Check(Hypot(X - Round(TX), Y - Round(TY)) + Abs(Z - Round(TZ)) < 1, 'chegou ao ponto pedido');
        end
        else
          Check(Length(H.Log[0]) > 12, 'recusa sem motivo');
      end;
      Check(ValidCount > 10, Format('poucos caminhos validos no modo %d: %d', [ModeIdx, ValidCount]));
      Check(MinTransferZ >= 78.5, Format('modo %d desceu a Z=%.1f com altura segura 80', [ModeIdx, MinTransferZ]));
      Writeln('modo ', ModeIdx, ': ', ValidCount, ' de 70 caminhos, menor Z ', MinTransferZ:0:1);
    end;
    P.SequentialJoints := False;
  finally
    P.VisionStore := nil;
    Store.Free;
    FakeCam.Free;
    EmptyImg.Free;
    FrameImg.Free;
    SmallImg.Free;
  end;
end;

begin
  D := TRecordDriver.Create(nil); H := THost.Create; H.Log := TStringList.Create;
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
    TestVisionAndTrajectory;
    Writeln('MultiArm Pascal: OK checks=', Passed);
  finally P.Free; D.Free; H.Log.Free; H.Free; end;
end.
