program test_safety_shutdown;

{ Desligamento garantido, limites de temperatura, M0 na router, contorno, curso
  da maquina e transformacao do laser. Transporte falso: nenhuma porta real. }

{$mode objfpc}{$H+}
{$interfaces corba}

uses
  Classes, SysUtils, multicnc_types, multicnc_interfaces, multicnc_laser_config,
  multicnc_programstop, multicnc_session, multicnc_safety, multicnc_printer_profiles,
  multicnc_gcode_analyzer, multicnc_arcbounds, multicnc_grbl_status, Math;

type
  { controladora que so confirma quando o teste manda }
  TManual = class(IMultiCNCTransport)
    Open: Boolean;
    Waiting: Integer;
    OnData: TTransportDataEvent;
    OnState: TTransportStateEvent;
    function Connect: Boolean;
    procedure Disconnect;
    function IsConnected: Boolean;
    function Send(const AData: string): Boolean;
    procedure Poll;
    procedure SetOnData(AEvent: TTransportDataEvent);
    procedure SetOnState(AEvent: TTransportStateEvent);
    function GetName: string;
    procedure Ack(N: Integer);
  end;

var
  S: TSimulationSession;
  T: TManual;
  Checks: Integer = 0;
  { fora do transporte: a sessao o libera ao desconectar }
  Sent: TStringList;
  Realtime: string;

procedure Check(V: Boolean; const Msg: string);
begin
  Inc(Checks);
  if not V then
  begin
    Writeln(Sent.Text);
    Writeln('FAIL: ', Msg);
    Halt(1);
  end;
end;

function TManual.Connect: Boolean;
begin
  Open := True;
  Result := True;
end;

procedure TManual.Disconnect;
begin
  Open := False;
end;

function TManual.IsConnected: Boolean;
begin
  Result := Open;
end;

function TManual.Send(const AData: string): Boolean;
begin
  Result := Open;
  if Pos(#10, AData) = 0 then begin Realtime:=Realtime+AData; Exit;end;
  Sent.Add(Trim(AData));
  Inc(Waiting);
end;

procedure TManual.Poll;
begin
end;

procedure TManual.SetOnData(AEvent: TTransportDataEvent);
begin
  OnData := AEvent;
end;

procedure TManual.SetOnState(AEvent: TTransportStateEvent);
begin
  OnState := AEvent;
end;

function TManual.GetName: string;
begin
  Result := 'manual';
end;

procedure TManual.Ack(N: Integer);
begin
  while (N > 0) and (Waiting > 0) do
  begin
    Dec(N);
    Dec(Waiting);
    OnData('ok'#13#10);
  end;
end;

function After(L: TStrings; const A: string; From: Integer): Integer;
var I: Integer;
begin
  for I := From + 1 to L.Count - 1 do if L[I] = A then Exit(I);
  Result := -1;
end;

procedure Prepare(Kind: TMachineType; Proto: TProtocolKind; const Lines: array of string);
var
  L: TStringList;
  FN: string;
  I: Integer;
begin
  S.Free;
  S := TSimulationSession.Create;
  L := TStringList.Create;
  FN := GetTempFileName(GetTempDir, 'cnc');
  try
    for I := 0 to High(Lines) do L.Add(Lines[I]);
    L.SaveToFile(FN);
    S.LoadFile(FN);
  finally
    DeleteFile(FN);
    L.Free;
  end;
  Sent.Clear;
  Realtime := '';
  T := TManual.Create;
  Check(S.ConnectTransport(Kind, Proto, T, T), 'conectar');
end;

{ primeira resposta da controladora }
procedure Ready(Kind: TProtocolKind);
var Limit: QWord;
begin
  if Kind = pkGRBL then T.OnData('Grbl 1.1h ['#39'$'#39' for help]'#10'<Idle|MPos:0,0,0|FS:0,0>'#10)
  else T.OnData('FIRMWARE_NAME:Marlin 2.1'#10'ok'#10);
  Limit := GetTickCount64 + 8000;
  repeat
    S.Tick;
    T.Ack(20);
    Sleep(5);
  until S.ControllerReady or (GetTickCount64 > Limit);
  Check(S.ControllerReady, 'controladora pronta');
  S.Tick;
  T.Ack(20);
  Sent.Clear;
  Realtime := '';
end;

procedure TestShutdown;
begin
  { parado, mas pre-aquecido: desconectar desliga }
  Prepare(mtPrinter3D, pkMarlin, ['G28']);
  Ready(pkMarlin);
  Check(S.SetHotendTemperature(200), 'aquecer bico');
  S.Disconnect;
  Check((Sent.IndexOf('M104 S0') >= 0) and (Sent.IndexOf('M140 S0') >= 0), 'desconectar ocioso desliga aquecedores');

  { travado em M109: nenhum ok chega, e o desligamento sai assim mesmo }
  Prepare(mtPrinter3D, pkMarlin, ['G28', 'M109 S200', 'G1 X10 F600']);
  Ready(pkMarlin);
  Check(S.Start, 'impressao iniciada: ' + S.LastError);
  T.Ack(1); S.Tick;
  S.Stop;
  Check((Sent.IndexOf('M108') >= 0) and (Sent.IndexOf('M410') >= 0) and
    (Sent.IndexOf('M104 S0') > Sent.IndexOf('M410')), 'parar durante M109 nao espera ok');

  { spindle ligado a mao e sessao ociosa }
  Prepare(mtRouter, pkGRBL, ['G1 X1 F100']);
  Ready(pkGRBL);
  Check(S.Send('M3 S1000'), 'spindle manual: ' + S.LastError);
  T.Ack(5);
  S.Disconnect;
  Check(Sent.IndexOf('M5') > Sent.IndexOf('M3 S1000'), 'desconectar desliga o spindle manual');

  { nada ligado: nenhum comando a mais }
  Prepare(mtRouter, pkGRBL, ['G1 X1 F100']);
  Ready(pkGRBL);
  S.Disconnect;
  Check(Sent.Count = 0, 'desconectar sem carga nao envia nada');
end;

procedure TestThermal;
var Why: string;
begin
  Check(not TSafetyValidator.CheckCommand(msIdle, 'N10 M104 S500', Why), 'numero de linha nao burla');
  Check(not TSafetyValidator.CheckCommand(msIdle, '(aquece) M104 S500', Why), 'comentario antes nao burla');
  Check(not TSafetyValidator.CheckCommand(msIdle, 'M104 S200 R500', Why), 'R junto com S e conferido');
  Check(not TSafetyValidator.CheckCommand(msIdle, 'm190 r400', Why), 'minusculas e mesa');
  Check(TSafetyValidator.CheckCommand(msIdle, 'M104 S200 ; S500', Why), 'comentario nao e temperatura');
  Check(TSafetyValidator.CheckCommand(msIdle, 'M106 S255', Why), 'ventilador nao e temperatura');
  Check(TSafetyValidator.CheckCommand(msIdle, 'M117 M104 S500', Why), 'texto da tela nao e comando');
  Check(not TSafetyValidator.CheckCommand(msIdle, 'M104 S280', Why, 260, 100), 'limite da impressora escolhida');
  Check(not ValidateHotendTemperature(NaN, 260, Why), 'NaN no bico');
  Check(not ValidateBedTemperature(Infinity, 100, Why), 'infinito na mesa');
  Prepare(mtPrinter3D, pkMarlin, ['G28']);
  Ready(pkMarlin);
  Check(not S.SetHotendTemperature(900) and (S.LastError <> ''), 'recusa informa o motivo na sessao');
end;

procedure TestRouterM0;
var I: Integer; Rest, Txt: string; Flip: Boolean;
begin
  Check(SplitProgramStop('G0 Z10 M0', Rest, Txt, Flip) and (Rest = 'G0 Z10'), 'M0 em linha composta: ' + Rest);
  Check(SplitProgramStop('N20 M5 M00 (troque a broca)', Rest, Txt, Flip) and (Rest = 'M5') and
    (Txt = 'troque a broca'), 'M5 M00 com numero de linha');
  Check(not IsProgramStop('M117 M0', Txt, Flip) and not IsProgramStop('M07', Txt, Flip), 'texto e M07 nao param');
  Prepare(mtRouter, pkGRBL, ['M3 S12000', 'G1 X10 F100', 'G4 P1 S5', 'G0 Z10 M0', 'G1 X20']);
  Ready(pkGRBL);
  Check(S.Start, 'router iniciada: ' + S.LastError);
  for I := 1 to 10 do begin T.Ack(5); S.Tick; end;
  Check(S.WaitingOperator, 'espera o operador');
  Check(Sent[Sent.Count - 1] = 'M5', 'spindle desligado no M0');
  Check(Sent.IndexOf('G0 Z10') = Sent.Count - 2, 'subiu antes de parar');
  Check(Sent.IndexOf('G1 X20') < 0, 'nada passa da parada');
  Check(S.ToolRestarts, 'a tela avisa que o spindle religa');
  Check(S.Resume, 'retomar');
  for I := 1 to 5 do begin T.Ack(5); S.Tick; end;
  Check((Sent.IndexOf('M3 S12000') = 0) and (Sent.IndexOf('G4 P3') > 0) and
    (Sent[Sent.IndexOf('G4 P3') - 1] = 'M3 S12000') and
    (Sent.IndexOf('G1 X20') > Sent.IndexOf('G4 P3')), 'religa com a rotacao certa e espera');
end;

procedure TestBounds;
var B: TGCodeBounds; L: TStringList; Env: TMachineEnvelope; R: TGCodeReport; Why: string; A: TArcBounds;
begin
  Prepare(mtRouter, pkGRBL, ['G0 X-20 Y-20', 'G1 X20 Y20 F100']);
  S.SetWorkEnvelope(300, 300, 80);
  Check(S.ValidateProgram(Why), 'zero no centro aceito: ' + Why);
  Check(Pos('X', S.TravelWarning) > 0, 'e avisado');
  Prepare(mtRouter, pkGRBL, ['G0 X0 Y0', 'G1 X320 Y20 F100']);
  S.SetWorkEnvelope(300, 300, 80);
  Check(not S.ValidateProgram(Why), 'largura maior que a mesa recusada');
  Prepare(mtRouter, pkGRBL, ['(seguro) G0 Z10 (recuo)', '(so comentario)', 'G1 X1 F100']);
  Check(S.Count = 2, 'comando entre comentarios nao e descartado');
  Prepare(mtRouter, pkGRBL, ['G1 X1 F100 ; comentário com acento, interrogação? e um texto bem longo que passa do limite de 79']);
  Check(S.ValidateProgram(Why), 'comentario longo nao derruba o trabalho: ' + Why);
  Ready(pkGRBL);
  Check(S.Start, 'inicia: ' + S.LastError);
  Check(Sent.IndexOf('G1 X1 F100') >= 0, 'so o comando e enviado');

  L := TStringList.Create;
  try
    L.Text := 'G0 X10 Y0'#10'G2 I-10 J0 F100';
    TGCodeAnalyzer.Analyze(L, B);
    Check((Abs(B.MinX + 10) < 1e-6) and (Abs(B.MaxY - 10) < 1e-6) and (Abs(B.MinY + 10) < 1e-6), 'circulo completo so com I/J');
    A := ArcBounds(0, 0, 10, 0, 0, 0, 5, False, True, True);
    Check((Abs(A.MaxB - 5) < 1e-6) and (Abs(A.MinB) < 1e-6), 'arco com R, horario');
    A := ArcBounds(0, 0, 10, 0, 0, 0, -10, False, True, False);
    Check(A.MaxA - A.MinA > 19.9, 'R negativo pede o arco maior');

    Env := DefaultEnvelope(400, 400, 80);
    Env.PartZero := True; Env.RequireSpindleForCut := False;
    L.Text := 'G21'#10'G28'#10'G29'#10'M117 Peca G55 X900'#10'G10'#10'G11'#10'G1 X-20 Y0 F100'#10'G1 X350 Y10';
    R := TGCodeAnalyzer.Analyze(L, Env, nil);
    Check(R.Errors = 0, 'laser 400: X350, X-20 e codigos do Marlin sem erro: ' + IntToStr(R.Errors));
    L.Text := 'G21'#10'G1 X-20 Y0 F100'#10'G1 X390 Y10';
    R := TGCodeAnalyzer.Analyze(L, Env, nil);
    Check(R.Errors = 1, 'largura 410 em mesa de 400 e erro');
    Env.PartZero := False;
    L.Text := 'G21'#10'G28'#10'G1 X500 Y10 F100';
    R := TGCodeAnalyzer.Analyze(L, Env, nil);
    Check(R.Errors > 0, 'programa 2D depois do G28 continua conferido');

    B := TGCodeAnalyzer.EmptyBounds;
    B.HasMotion := True; B.MaxX := 10; B.MaxY := 10;
  finally L.Free; end;
  L := TGCodeAnalyzer.BuildFramingGCode(B, 1000, True, 20, True, 7);
  try
    Check((L.IndexOf('M4 S20') > 0) and (L.IndexOf('M3 S20') < 0), 'contorno usa o M4 escolhido');
    Check((L.IndexOf('G0 Z7.000') > 0) and (L.IndexOf('G0 Z7.000') < L.IndexOf('M4 S20')), 'sobe antes de andar');
  finally L.Free; end;
end;

procedure TestLaser;
var Src, O: TStringList; L: TLaserSettings; Limited: Boolean; I, N: Integer;
begin
  Src := TStringList.Create;
  try
    Src.Text := 'G20'#10'G91'#10'G0 X1 F999'#10'M3 S900'#10'G1 X1 F1.5e2'#10'M30';
    L := DefaultLaserSettings;
    L.WorkMode := lwmEngrave; L.PassCount := 2; L.MaxPower := 70; L.LaserPower := 70;
    L.OverrideSpeeds := True; L.EngraveFeed := 800;
    O := TransformGCodeForLaser(Src, L, Limited);
    try
      Check(Limited, 'limite de potencia informado');
      N := 0;
      for I := 0 to O.Count - 1 do if O[I] = 'M30' then Inc(N);
      Check(N = 1, 'M30 so na ultima passada');
      I := After(O, 'M5 S0', O.IndexOf('G1 X1 F800')) ;
      Check(O.IndexOf('G1 X1 F800') > 0, 'expoente do F nao vira lixo');
      Check(I > 0, 'laser apagado entre passadas ao gravar');
      Check((After(O, 'G21', I) > I) and (After(O, 'G90', I) > I), 'G21 e G90 voltam entre passadas');
    finally O.Free; end;
  finally Src.Free; end;
end;

procedure TestFirmwareState;
var P: TGrblStatusParser; I: Integer;
begin
  { pausa feita na maquina: a sessao acompanha e Retomar funciona }
  Prepare(mtRouter, pkGRBL, ['G1 X1 F100', 'G1 X2', 'G1 X3']);
  Ready(pkGRBL);
  Check(S.Start, 'iniciar');
  T.OnData('<Hold:0|MPos:0,0,0|FS:0,0>'#10); S.Tick;
  Check(S.State = ssPaused, 'Hold da controladora pausa a sessao');
  Check(S.Resume and (Pos('~', Realtime) > 0), 'Retomar envia ~');
  { ligou travado: o banner nao libera movimento }
  Prepare(mtRouter, pkGRBL, ['G1 X1 F100']);
  T.OnData('Grbl 1.1h ['#39'$'#39' for help]'#10'[MSG:'#39'$H'#39'|'#39'$X'#39' to unlock]'#10); S.Tick;
  Check(S.MachineState = msAlarm, 'travado depois do banner fica em alarme');
  { pausa do laser com $32=1 lido: retomavel e sem reset }
  Prepare(mtLaser, pkGRBL, ['M4 S200', 'G1 X1 F100', 'G1 X2', 'G1 X3']);
  Ready(pkGRBL);
  T.OnData('$32=1'#10);
  Check(not S.PauseStopsJob, '$32=1 permite a pausa normal');
  Check(S.Start and S.Pause and (S.State = ssPaused), 'pausa o laser');
  Check((Pos('!', Realtime) > 0) and (Pos(#24, Realtime) = 0), 'feed hold, sem reset');
  P := TGrblStatusParser.Create;
  try
    P.ParseLine('GrblHAL 1.1f');
    P.ParseLine('[MSG:Warning: config from fluidnc ignored]');
    Check(P.Firmware = gfGrblHAL, 'a palavra fluidnc numa mensagem nao troca o firmware');
  finally P.Free; end;
  { silencio }
  Prepare(mtRouter, pkGRBL, ['G1 X1 F100']);
  Ready(pkGRBL);
  for I := 1 to 3 do begin S.Poll; S.Tick; end;
  Check(S.Connected, 'sessao segue aberta');
end;

begin
  Sent := TStringList.Create;
  TestShutdown;
  TestThermal;
  TestRouterM0;
  TestBounds;
  TestLaser;
  TestFirmwareState;
  S.Free;
  Writeln('PASS: ', Checks, ' checks (desligamento, temperatura, M0, curso, contorno, laser e pausa)');
end.
