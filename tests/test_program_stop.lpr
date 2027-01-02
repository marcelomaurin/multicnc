program test_program_stop;

{ Parada M0 / troca de face: nada passa da parada sem o operador, o laser fica
  desligado e o programa retoma do ponto certo. }

{$mode objfpc}{$H+}
{$interfaces corba}

uses
  Classes, SysUtils, multicnc_types, multicnc_interfaces, multicnc_laser_config,
  multicnc_programstop, multicnc_session;

type
  { controladora que so confirma quando o teste manda }
  TManual = class(IMultiCNCTransport)
    Open: Boolean;
    Sent: TStringList;
    Realtime:string;
    Waiting: Integer;
    OnData: TTransportDataEvent;
    OnState: TTransportStateEvent;
    constructor Create;
    destructor Destroy; override;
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

procedure Check(V: Boolean; const Msg: string);
begin
  Inc(Checks);
  if not V then
  begin
    if Assigned(T) then Writeln(T.Sent.Text);
    Writeln('FAIL: ', Msg);
    Halt(1);
  end;
end;

constructor TManual.Create;
begin
  Sent := TStringList.Create;
end;

destructor TManual.Destroy;
begin
  Sent.Free;
  inherited Destroy;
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

procedure Prepare(Kind: TMachineType; const Lines: array of string);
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
  T := TManual.Create;
  Check(S.ConnectTransport(Kind, pkGRBL, T, T), 'conectar');
end;

procedure RunAll;
var
  I: Integer;
begin
  for I := 1 to 60 do
  begin
    T.Ack(100);
    S.Tick;
  end;
end;

function Sent(const Line: string): Integer;
begin
  Result := T.Sent.IndexOf(Line);
end;

const
  FLIP = 'M0 (MSG,TROCAR FACE: vire a placa)';
var
  Txt: string;
  Flip2: Boolean;
  L: TLaserSettings;
  Frame:TStringList;
  N: Integer;
begin
  { reconhecimento }
  Check(IsProgramStop(FLIP, Txt, Flip2) and Flip2 and (Txt = 'TROCAR FACE: vire a placa'), 'marca de troca de face');
  Check(IsProgramStop('N20 m00 ; broca 1.0', Txt, Flip2) and not Flip2 and (Txt = 'broca 1.0'), 'M00 com numero e comentario');
  Check(IsProgramStop('M0', Txt, Flip2) and (Txt = ''), 'M0 sozinho');
  Check(not IsProgramStop('M05', Txt, Flip2) and not IsProgramStop('G1 X0 M3', Txt, Flip2) and
    not IsProgramStop('; M0', Txt, Flip2) and not IsProgramStop('M03 S10', Txt, Flip2), 'o que nao e parada');

  { laser, duas faces }
  Prepare(mtLaser, ['G21', 'M4 S200', 'G1 X10 F600', 'M5', 'G0 X0 Y0', FLIP, 'M4 S300', 'G1 X20 F500', 'M5']);
  L := S.LaserSettings;
  L.WorkMode := lwmCut; L.PassCount := 1; L.AirAssist := False; L.OverrideSpeeds := False; L.ControlMode := lcmM4Dynamic;
  S.LaserSettings := L;
  Check(S.Start, 'iniciar: ' + S.LastError);
  Check((S.State = ssRunning) and not S.WaitingOperator, 'ainda nao pergunta com movimento pendente');
  Check(Sent('G1 X20 F500') < 0, 'a segunda face nao foi adiantada para o buffer');
  RunAll;
  Check(S.WaitingOperator and S.OperatorFlipFace and (S.State = ssPaused), 'parou para trocar a face');
  Check((T.Sent.Count > 0) and (T.Sent[T.Sent.Count - 1] = 'M5'), 'o ultimo comando antes da troca desliga o laser');
  for N := 0 to T.Sent.Count - 1 do Check(Pos('M0', T.Sent[N]) <> 1, 'M0 nao vai para a controladora');
  N := T.Sent.Count;
  RunAll;
  Check((T.Sent.Count = N) and S.WaitingOperator, 'nada e enviado enquanto espera');
  Check(not S.Send('G0 X5') and not S.Jog(axX, 1, 100), 'sem movimento manual durante a troca');
  Check(S.Resume, 'confirmar');
  RunAll;
  Check((S.State = ssDone) and (Sent('M4 S300') = N) and (Sent('G1 X20 F500') > N), 'segunda face concluida');
  Check(not S.WaitingOperator, 'sem pergunta pendente no fim');

  { M0 com o laser ligado no programa: religa igual }
  Prepare(mtLaser, ['M4 S200', 'G1 X10 F600', 'M0', 'G1 X20']);
  S.LaserSettings := L;
  Check(S.Start, 'iniciar 2');
  RunAll;
  N := T.Sent.Count;
  Check(S.WaitingOperator and not S.OperatorFlipFace and (T.Sent[N - 1] = 'M5'), 'pausa comum tambem apaga o laser');
  Check(S.Resume and (T.Sent[N] = 'M4 S200'), 'laser volta como estava');
  RunAll;
  Check(S.State = ssDone, 'fim 2');

  { parar durante a espera }
  Prepare(mtLaser, ['M4 S200', 'G1 X10 F600', 'M5', FLIP, 'G1 X20']);
  S.LaserSettings := L;
  Check(S.Start, 'iniciar 3');
  RunAll;
  Check(S.WaitingOperator and S.Stop, 'parar na troca');
  Check(not S.WaitingOperator and not S.Resume and (Sent('G1 X20') < 0), 'parado: a segunda face nao sai');

  { duas paradas seguidas contam como duas }
  Prepare(mtLaser, ['G0 X1', 'M0', 'M0', 'G0 X2']);
  S.LaserSettings := L;
  Check(S.Start, 'iniciar 4');
  RunAll;
  N := S.HoldSerial;
  Check(S.WaitingOperator and S.Resume, 'primeira');
  RunAll;
  Check(S.WaitingOperator and (S.HoldSerial = N + 1) and (Sent('G0 X2') < 0), 'segunda pergunta de novo');

  { passadas repetidas do MultiCNC bagunçariam as faces }
  Prepare(mtLaser, ['M4 S200', 'G1 X10 F600', FLIP, 'G1 X20']);
  L.PassCount := 3;
  S.LaserSettings := L;
  Check(not S.Start and (Pos('1 passada', S.LastError) > 0) and (T.Sent.Count = 0), 'bloqueia repeticao por passada');

  { router: troca de broca; o spindle e do programa }
  Prepare(mtRouter, ['M3 S10000', 'G1 X10 F300', 'M5', 'M0 (MSG,Broca 1.0 mm)', 'M3 S10000', 'G1 X20']);
  Check(S.Start, 'iniciar router: ' + S.LastError);
  RunAll;
  Check(S.WaitingOperator and (S.OperatorText = 'Broca 1.0 mm'), 'router para e mostra a broca');
  Check(S.Resume, 'retomar router');
  RunAll;
  Check(S.State = ssDone, 'router conclui');


  Prepare(mtLaser, ['M4 S200', 'G1 X10 F600', 'G1 X20']);
  L.PassCount:=1; S.LaserSettings:=L;
  Check(S.Start and (S.State=ssRunning),'laser ativo para teste de pausa');
  Check(S.Pause and (S.State=ssStopped),'pausa manual do laser interrompe');
  Check((Pos(#24,T.Realtime)>0) and not S.Resume,'solicitou reset, sem retomar');
  { regra do projeto: erro para o laser na hora; na router nao ha reset no meio
    do movimento (test_streaming confere o mesmo) }
  Prepare(mtLaser, ['M3 S1000','G1 X10 F100','G1 X20']);
  S.LaserSettings:=L;
  Check(S.Start,'laser ativo para testar falha');
  T.OnData('error:22'#10); S.Tick;
  Check((S.State=ssError) and (Pos(#24,T.Realtime)>0),'erro no laser solicita parada imediata');
  Prepare(mtRouter, ['M3 S1000','G1 X10 F100','G1 X20']);
  Check(S.Start,'router ativo para testar falha');
  N:=T.Sent.Count;
  T.OnData('error:22'#10); S.Tick;
  Check((S.State=ssError) and (Pos(#24,T.Realtime)=0) and (T.Sent.Count=N),'erro na router descarta a fila, sem reset');
  { acks dos movimentos nao concluem contorno sem a barreira }
  Prepare(mtLaser,['G0 X1','G1 X10 F100']);
  Frame:=TStringList.Create;
  try
    Frame.Add('G0 X1'); Frame.Add('G1 X10 F100');
    S.SetWorkEnvelope(20,20,0);
    Check(S.RunFraming(Frame) and S.FramingActive and not S.FramingCompleted,'inicia contorno');
    T.Ack(2); S.Tick;
    Check(S.FramingActive and not S.FramingCompleted and (Sent('G4 P0')>=0),'espera barreira do planner');
    Check(not S.Start,'bloqueia trabalho enquanto contorno ativo');
    T.Ack(2); S.Tick;
    Check(S.FramingCompleted and (S.State=ssIdle) and (S.Count=2),'barreira confirmada restaura programa');
    Check(S.RunFraming(Frame),'contorno seguinte');
    T.OnData('error:22'#10); S.Tick;
    Check(not S.FramingCompleted and not S.FramingActive and (S.State=ssError),'falha invalida o contorno');
    Prepare(mtLaser,['G0 X1','G1 X30 F100']);
    S.SetWorkEnvelope(20,20,0);
    Check(not S.Start and (T.Sent.Count=0),'programa excede curso X antes de enviar');
    Frame.Add('G1 Y30');
    Check(not S.RunFraming(Frame) and (T.Sent.Count=0),'contorno fora do curso Y bloqueado');
    Prepare(mtRouter,['G0 Z8','G1 Z-8 F100']);
    S.SetWorkEnvelope(20,20,10);
    Check(not S.Start and (T.Sent.Count=0),'amplitude Z excede curso sem excluir corte negativo');
    Prepare(mtRouter,['G0 Z2','G1 Z-5 F100']);
    S.SetWorkEnvelope(20,20,10);
    Check(S.Start,'corte router com Z negativo valido');
  finally Frame.Free; end;
  S.Free;
  S := nil;
  Writeln('PASS: ', Checks, ' checks (M0, troca de face, pausa e falha)');
end.
