unit multiarm_serialdriver;

{ MultiArm - driver de braco real por linha de texto (porta serial).

  Cada movimento vira linhas do padrao MultiArm (MoveToStandard), que o
  tradutor converte para o dialeto do equipamento. As linhas saem uma por vez:
  a proxima so vai depois da confirmacao do equipamento (ReplyOk do dialeto;
  no Doctor, flgComando=false, que o firmware imprime ao terminar cada
  comando). Sem confirmacao no dialeto, espera o tempo estimado do movimento.

  Seguranca: herda as regras de TAIRobotDriver (perfil que permita movimento
  fisico, autorizacao do operador, limites conferidos antes de transmitir).
  Resposta de erro falha o comando; falta de resposta no prazo, porta fechada
  ou erro de escrita levam o driver a falha e esvaziam a fila.

  A porta fica atras de TMALink para os testes usarem uma ligacao de teste;
  a ligacao serial real esta em multiarm_seriallink (aplicativo).

  Drivers registrados: 'doctor' (dialeto Doctor fixo) e 'tradutor' (dialeto
  escolhido pelo usuario). Poll deve ser chamado pelo timer do aplicativo. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, airobot_model, airobot_driver, multiarm_protocol, multiarm_script,
  multiarm_table;

type
  TMALinkDataEvent = procedure(const AData: string) of object;

  TMALink = class
  public
    OnData: TMALinkDataEvent;
    function Open(out AError: string): Boolean; virtual; abstract;
    procedure Close; virtual; abstract;
    function IsOpen: Boolean; virtual; abstract;
    function Send(const AData: string; out AError: string): Boolean; virtual; abstract;
    procedure Poll; virtual; abstract;
    function Describe: string; virtual; abstract;
  end;

  TMATrafficEvent = procedure(Sender: TObject; AOutgoing: Boolean; const ALine: string) of object;
  { False = nao envie. Com AWait, a imagem ainda esta atrasada: o comando fica na
    fila e a pergunta se repete no proximo Poll; sem AWait, o movimento acaba }
  TMASerialGuardCheckEvent = function(Sender: TObject; out AReason: string;
    out AWait: Boolean): Boolean of object;

  TMASerialRobotDriver = class(TMATableDriver)
  private
    FLink: TMALink;
    FDialect: TMADialect;
    FQueue: array of TMATransItem;
    FAwaitAck: Boolean;
    FSentAt, FReadyAt, FWaitUntil: QWord;
    FActiveCmd: Int64;
    FActiveIsGripper: Boolean;
    FTarget: TAIRobotJointValues;
    FGripTarget: Double;
    FLastPose: TAIRobotJointValues;
    FPartial: string;
    FNoAckDelayMs: Integer;
    FBootReady: Boolean;
    FBootTimedOut: Boolean;
    FStopHold: Boolean;       // PARAR sem comando de parada: o movimento ainda termina na placa
    FHoldUntil: QWord;
    FEstimatedPose: TAIRobotJointValues;
    FTrackSteps, FTrackMaxSteps: Integer;
    FOnTraffic: TMATrafficEvent;
    FLastSent: string;
    FChunkTargets: array of TAIRobotJointValues;
    FChunkIndex: Integer;
    FChunkSpeed: Double;
    FHeldPose: TAIRobotJointValues;   // onde termina o trecho interrompido que ja saiu
    FMaxChunkDeg: Double;
    FOnGuardCheck: TMASerialGuardCheckEvent;
    FCorrections: TMAServoCorrections;
    FBaseAxes: TMADialectAxes;        // eixos do dialeto sem a correcao dos servos
    FCorrectionsPending: Boolean;
    FLimitEnd: Boolean;               // sensor do fim da esteira encostado (FLGFIMA2)
    FBeltAsk: Boolean;                // falta perguntar a placa se o ultimo trecho encostou
    FAckTimeoutMs: Int64;             // prazo da linha que esta esperando confirmacao
    FBootPose: TAIRobotJointValues;   // onde o firmware deixa o braco ao ligar, ate ele sair de la
    procedure ApplyCorrections;
    function ServoReaches(const ATarget: TAIRobotJointValues; out AError: string): Boolean;
    procedure ChunkReached(const APose: TAIRobotJointValues);
    function GuardRefuses(out AReason: string; out AWait: Boolean): Boolean;
    procedure LinkData(const AData: string);
    procedure HandleLine(const ALine: string);
    function ServoToJoint(AAxis: Integer; AAngle: Double): Double;
    function BeltStep: Boolean;
    procedure SendLine(const AText: string);
    procedure ReportEstimated;
    procedure ApplyDoctorServoFeedback(AAxis, AAngle: Integer);
    procedure ClearQueue;
    procedure ResetDoctorPose;
    function Enqueue(const AStdScript: string; out AError: string): Boolean;
    procedure SendRaw(const AText: string);
    procedure Fault(const AMsg: string);
    procedure LeaveBootPose(const APose: TAIRobotJointValues);
    function AckTimeoutFor(const AText: string): Int64;
  protected
    function DriverCapabilities: TAIRobotCapabilities; override;
    function IsSimulated: Boolean; override;
    function DoConnect(out AError: string): Boolean; override;
    procedure DoDisconnect; override;
    function DoEnable(out AError: string): Boolean; override;
    procedure DoDisable; override;
    function DoSendMoveJoints(const ACommand: TAIRobotCommandInfo; out AError: string): Boolean; override;
    function DoSendGripper(const ACommand: TAIRobotCommandInfo; out AError: string): Boolean; override;
    procedure DoStop; override;
  public
    SourceMmPerStep: Double;
    BootWaitMs: Integer;        // espera depois de abrir a porta (Arduino reinicia)
    CommandTimeoutMs: Integer;  // prazo da confirmacao de cada linha
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { a ligacao passa a ser do driver (so desconectado) }
    procedure SetLink(ALink: TMALink);
    procedure SetDialect(ADialect: TMADialect);
    { correcao medida pela camera, um item por junta do braco (sem a esteira).
      Vale a partir do proximo movimento; nao move nada }
    procedure SetServoCorrections(const ACorr: TMAServoCorrections);
    property ServoCorrections: TMAServoCorrections read FCorrections;
    property Dialect: TMADialect read FDialect;
    property Link: TMALink read FLink;
    procedure Poll;
    function Busy: Boolean;
    function SupportsStopCommand: Boolean;
    { este protocolo move uma junta de cada vez }
    function SequentialJoints: Boolean; override;
    { confere se o movimento passaria abaixo da mesa (Z = 0), na ordem em que as
      juntas andam neste protocolo. Ao sair da posicao de partida do Doctor, que
      fica rente a mesa, so o destino e conferido }
    function TableClear(const ATarget: TAIRobotJointValues; out AError: string): Boolean; override;
    property BootReady: Boolean read FBootReady;
    property BootTimedOut: Boolean read FBootTimedOut;
    property LastSent: string read FLastSent;
    property MaxChunkDeg: Double read FMaxChunkDeg write FMaxChunkDeg;
    property OnGuardCheck: TMASerialGuardCheckEvent read FOnGuardCheck write FOnGuardCheck;
    property OnTraffic: TMATrafficEvent read FOnTraffic write FOnTraffic;
  end;

  TMADoctorDriver = class(TMASerialRobotDriver)
  public
    constructor Create(AOwner: TComponent); override;
  end;

const
  MA_DRIVER_DOCTOR = 'doctor';
  MA_DRIVER_TRANSLATED = 'tradutor';

{ Divide um movimento de juntas em trechos onde nenhuma junta rotativa muda mais
  que AMaxDeg graus (padrao 10). Retorna ao menos 1 pose (ATarget). }
function SplitJointMoveChunks(AModel: TAIRobotModel;
  const AFrom, ATarget: TAIRobotJointValues;
  AMaxDeg: Double = 10.0;
  ASequential: Boolean = False): specialize TArray<TAIRobotJointValues>;

implementation

const
  { MAXSPEED 64 rpm x 128 passos por volta, no Transporte_firmware }
  DOCTOR_STEPS_PER_SECOND = 64 * 128 / 60;
  { a placa so le o fim de curso entre um comando e outro }
  BELT_BLOCK = 100;
  { o curso medido passa do sensor em ate um bloco de 50 passos do firmware }
  BELT_SLACK = 50;

function SplitJointMoveChunks(AModel: TAIRobotModel;
  const AFrom, ATarget: TAIRobotJointValues;
  AMaxDeg: Double; ASequential: Boolean): specialize TArray<TAIRobotJointValues>;
var
  I, K, Steps, N, Count: Integer;
  MaxD, D, T: Double;
  P, Cur: TAIRobotJointValues;
begin
  Result := nil;
  N := Length(ATarget);
  if N = 0 then Exit;
  if (AMaxDeg <= 0) or (Length(AFrom) <> N) then
  begin
    SetLength(Result, 1);
    Result[0] := Copy(ATarget);
    Exit;
  end;
  if ASequential then
  begin
    Cur := Copy(AFrom);
    Count := 0;
    for I := 0 to N - 1 do
    begin
      D := Abs(ATarget[I] - Cur[I]);
      if (AModel <> nil) and (I < AModel.JointCount) and
         (AModel.Joints[I].Kind = jkPrismatic) then
        D := D * 0.2;
      if D <= 1e-6 then System.Continue;
      Steps := Max(1, Ceil(D / AMaxDeg));
      for K := 1 to Steps do
      begin
        T := K / Steps;
        P := Copy(Cur);
        P[I] := Cur[I] + (ATarget[I] - Cur[I]) * T;
        Inc(Count);
        SetLength(Result, Count);
        Result[Count - 1] := P;
      end;
      Cur[I] := ATarget[I];
    end;
    if Count = 0 then
    begin
      SetLength(Result, 1);
      Result[0] := Copy(ATarget);
    end;
    Exit;
  end;
  MaxD := 0;
  for I := 0 to N - 1 do
  begin
    D := Abs(ATarget[I] - AFrom[I]);
    if (AModel <> nil) and (I < AModel.JointCount) and
       (AModel.Joints[I].Kind = jkPrismatic) then
      D := D * 0.2;
    if D > MaxD then MaxD := D;
  end;
  Steps := Max(1, Ceil(MaxD / AMaxDeg));
  SetLength(Result, Steps);
  for K := 1 to Steps do
  begin
    T := K / Steps;
    SetLength(P, N);
    for I := 0 to N - 1 do
      P[I] := AFrom[I] + (ATarget[I] - AFrom[I]) * T;
    Result[K - 1] := P;
  end;
end;

constructor TMASerialRobotDriver.Create(AOwner: TComponent);
var Lib: TMAProtocolLibrary;
begin
  inherited Create(AOwner);
  FDialect := TMADialect.Create;
  Lib := TMAProtocolLibrary.Create;
  try FDialect.Assign(Lib.FindDialect('padrao')); finally Lib.Free; end;
  BootWaitMs := 3000;
  CommandTimeoutMs := 30000;
end;

destructor TMASerialRobotDriver.Destroy;
begin
  if FLink <> nil then FLink.Close;
  FLink.Free;
  FDialect.Free;
  inherited Destroy;
end;

procedure TMASerialRobotDriver.SetLink(ALink: TMALink);
begin
  if State <> rdsDisconnected then raise Exception.Create('Troque a porta com o robo desconectado');
  FLink.Free;
  FLink := ALink;
  if FLink <> nil then FLink.OnData := @LinkData;
end;

procedure TMASerialRobotDriver.SetDialect(ADialect: TMADialect);
begin
  if State <> rdsDisconnected then raise Exception.Create('Troque o protocolo com o robo desconectado');
  FDialect.Assign(ADialect);
  FBaseAxes := nil;
  FCorrectionsPending := Length(FCorrections) > 0;
end;

procedure TMASerialRobotDriver.SetServoCorrections(const ACorr: TMAServoCorrections);
begin
  FCorrections := Copy(ACorr);
  FCorrectionsPending := True;
  if not Busy then ApplyCorrections;
end;

procedure TMASerialRobotDriver.ApplyCorrections;
var I, J, Off: Integer; A, B: Double; Old: array of TMADialectAxis;

  { o servo esta onde estava: muda so o angulo que o programa le nele }
  procedure Reread(var APose: TAIRobotJointValues);
  var K: Integer;
  begin
    if Length(APose) <> Model.JointCount then Exit;
    for K := 0 to Min(High(Old), Model.JointCount - 1 - Off) do
      if (Model.Joints[K + Off].Kind = jkRevolute) and (FDialect.Axes[K].Scale <> 0) then
        APose[K + Off] := (APose[K + Off] * Old[K].Scale + Old[K].Offset - FDialect.Axes[K].Offset) / FDialect.Axes[K].Scale;
  end;

begin
  FCorrectionsPending := False;
  if FBaseAxes = nil then FBaseAxes := Copy(FDialect.Axes);
  SetLength(Old, Length(FDialect.Axes));
  for I := 0 to High(Old) do Old[I] := FDialect.Axes[I];
  FDialect.Axes := Copy(FBaseAxes);
  Off := 0;
  if (Model.JointCount > 0) and (Model.Joints[0].Kind = jkPrismatic) then Off := 1;
  for I := 0 to Min(High(FCorrections), High(FBaseAxes)) do
  begin
    J := I + Off;
    if not FCorrections[I].Active or (Abs(FCorrections[I].Scale) < 0.5) or (J >= Model.JointCount) then Continue;
    with FBaseAxes[I] do
    begin
      A := Model.Joints[J].MinValue * Scale + Offset;
      B := Model.Joints[J].MaxValue * Scale + Offset;
    end;
    { real = S * pedido + O, entao pedido = (real - O) / S }
    FDialect.Axes[I].Scale := FBaseAxes[I].Scale / FCorrections[I].Scale;
    FDialect.Axes[I].Offset := FBaseAxes[I].Offset -
      FBaseAxes[I].Scale * FCorrections[I].Offset / FCorrections[I].Scale;
    FDialect.Axes[I].Limited := True;
    FDialect.Axes[I].MinOut := Min(A, B);
    FDialect.Axes[I].MaxOut := Max(A, B);
  end;
  FLastPose := nil;   // o mesmo angulo agora pede outro valor: reenvia todas as juntas
  Reread(FEstimatedPose);
  Reread(FBootPose);
  if (State <> rdsDisconnected) and (Length(FEstimatedPose) = Model.JointCount) then ReportEstimated;
end;

{ a posicao mostrada fica no curso do perfil; a guardada nao perde o que passou dele }
procedure TMASerialRobotDriver.ReportEstimated;
var P: TAIRobotJointValues; I: Integer;
begin
  P := Copy(FEstimatedPose);
  for I := 0 to High(P) do P[I] := EnsureRange(P[I], Model.Joints[I].MinValue, Model.Joints[I].MaxValue);
  ReportPositions(P, rpsUnknown);
end;

{ com a correcao, parte do curso da junta pode ficar fora do servo: recusa em vez
  de parar antes e dizer que chegou }
function TMASerialRobotDriver.ServoReaches(const ATarget: TAIRobotJointValues; out AError: string): Boolean;
var I, Off: Integer; V, A, B: Double;
begin
  Result := True;
  AError := '';
  Off := 0;
  if (Model.JointCount > 0) and (Model.Joints[0].Kind = jkPrismatic) then Off := 1;
  for I := 0 to High(FDialect.Axes) do
    with FDialect.Axes[I] do
    begin
      if not Limited or (Scale = 0) or (I + Off > High(ATarget)) then Continue;
      V := ATarget[I + Off] * Scale + Offset;
      if (V >= MinOut - 2 * Abs(Scale)) and (V <= MaxOut + 2 * Abs(Scale)) then Continue;
      A := (MinOut - Offset) / Scale; B := (MaxOut - Offset) / Scale;
      AError := Format('A junta %s nao chega a %.0f graus: com a correcao, o servo vai de %.0f a %.0f.',
        [Model.Joints[I + Off].Name, JointToStdAngle(ATarget[I + Off]),
         JointToStdAngle(Min(A, B)), JointToStdAngle(Max(A, B))]);
      Exit(False);
    end;
end;

function TMASerialRobotDriver.SequentialJoints: Boolean;
begin
  Result := FDialect.Template(ckMoveJoints) = '';
end;

function TMASerialRobotDriver.TableClear(const ATarget: TAIRobotJointValues; out AError: string): Boolean;
var From: TAIRobotJointValues;
begin
  AError := '';
  if Length(ATarget) <> Model.JointCount then Exit(True);
  { pelo desenho, nenhuma saida da posicao de partida fica toda acima da mesa }
  if Length(FBootPose) = Model.JointCount then
    Exit(PoseAboveFloors(Model, ATarget, TableFloors(Model, FBootPose), AError));
  if Length(FLastPose) = Model.JointCount then From := FLastPose
  else From := JointPositions;
  Result := JointPathAboveTable(Model, From, ATarget, SequentialJoints, AError);
end;

{ girar a base ou andar com a esteira nao tira o braco da posicao de partida }
procedure TMASerialRobotDriver.LeaveBootPose(const APose: TAIRobotJointValues);
var A, B: TAIRobotJointValues; I: Integer;
begin
  if Length(FBootPose) <> Model.JointCount then Exit;
  A := PoseHeights(Model, FBootPose);
  B := PoseHeights(Model, APose);
  for I := 0 to High(A) do
    if Abs(A[I] - B[I]) > TABLE_TOLERANCE then begin FBootPose := nil; Exit; end;
end;

{ a placa so confirma quando a esteira chega: um curso longo passa dos 30 s }
function TMASerialRobotDriver.AckTimeoutFor(const AText: string): Int64;
var P: Integer; N, Steps: Int64;
begin
  Result := CommandTimeoutMs;
  if not (Self is TMADoctorDriver) then Exit;
  P := Pos('=', AText);
  if (P = 0) or not TryStrToInt64(Trim(Copy(AText, P + 1, MaxInt)), N) then Exit;
  Steps := 0;
  { posicao absoluta: a distancia sai da ultima POSSERVA= informada pela placa }
  if Copy(AText, 1, P) = 'MOVEPASSO=' then Steps := Abs(N - FTrackSteps)
  else if (Copy(AText, 1, P) = 'MOVEDIR=') or (Copy(AText, 1, P) = 'MOVEESQ=') then Steps := Abs(N);
  Result := Result + Ceil(Steps / DOCTOR_STEPS_PER_SECOND * 1.2 * 1000);
end;

function TMASerialRobotDriver.DriverCapabilities: TAIRobotCapabilities;
begin
  Result := [rcJointMove, rcStop, rcTelemetry];
  if FDialect.Template(ckGripper) <> '' then Include(Result, rcGripper);
  if (FDialect.Template(ckSpeed) <> '') or (Pos('{tempo}', FDialect.Templates.Text) > 0) or
    (Pos('{feed}', FDialect.Templates.Text) > 0) then Include(Result, rcSpeedControl);
end;

function TMASerialRobotDriver.IsSimulated: Boolean;
begin
  Result := False;
end;

procedure TMASerialRobotDriver.ClearQueue;
begin
  { FStopHold e FHoldUntil ficam: limpar a fila nao termina o movimento na placa }
  SetLength(FQueue, 0);
  FAwaitAck := False;
  FWaitUntil := 0;
  FBeltAsk := False;
end;

{ o trecho foi confirmado: passa a ser a posicao de partida do proximo movimento.
  O Doctor so informa os servos; a esteira ficaria na posicao de antes }
procedure TMASerialRobotDriver.ChunkReached(const APose: TAIRobotJointValues);
begin
  if Length(APose) <> Model.JointCount then Exit;
  FEstimatedPose := Copy(APose);
  ReportPositions(FEstimatedPose, rpsCommanded);
end;

function TMASerialRobotDriver.GuardRefuses(out AReason: string; out AWait: Boolean): Boolean;
begin
  AReason := '';
  AWait := False;
  Result := Assigned(FOnGuardCheck) and not FOnGuardCheck(Self, AReason, AWait);
end;

procedure TMASerialRobotDriver.Fault(const AMsg: string);
begin
  ClearQueue;
  FHeldPose := nil;
  SetLength(FChunkTargets, 0);
  FChunkIndex := 0;
  FActiveCmd := 0;
  FLastPose := nil;   // posicao real desconhecida depois de uma falha
  ReportFault(AMsg);
end;

{ setup() do firmware Doctor chama Retorna_Servos: servos 1..3 em 1 grau (-89) e garra fechada (120) }
procedure TMASerialRobotDriver.ResetDoctorPose;
var I, Arm: Integer;
begin
  Arm := 0;
  SetLength(FEstimatedPose, Model.JointCount);
  for I := 0 to Model.JointCount - 1 do
    if Model.Joints[I].Kind = jkPrismatic then FEstimatedPose[I] := Model.Joints[I].MinValue
    else
    begin
      Inc(Arm);
      FEstimatedPose[I] := EnsureRange(ServoToJoint(Arm, 1), Model.Joints[I].MinValue, Model.Joints[I].MaxValue);
    end;
  FBootPose := Copy(FEstimatedPose);
  FTrackSteps := 0;
  FLimitEnd := False;
  ReportPositions(FEstimatedPose, rpsUnknown);
  if Model.Gripper.Present then ReportGripper(Model.Gripper.MinValue);
end;

function TMASerialRobotDriver.DoConnect(out AError: string): Boolean;
var Home: TAIRobotJointValues; I: Integer;
begin
  AError := '';
  if FLink = nil then
  begin
    AError := 'Escolha a porta serial do equipamento';
    Exit(False);
  end;
  ClearQueue;
  FPartial := '';
  FActiveCmd := 0;
  FLastPose := nil;
  FTrackSteps := 0;
  FTrackMaxSteps := 0;
  FBootPose := nil;
  Result := FLink.Open(AError);
  if not Result then Exit;
  FReadyAt := GetTickCount64 + QWord(Max(0, BootWaitMs));
  FBootTimedOut := False;
  FStopHold := False;
  FBootReady := (not (Self is TMADoctorDriver)) or (BootWaitMs <= 0);
  if Self is TMADoctorDriver then ResetDoctorPose
  else
  begin
    { posicao real ainda desconhecida: mostra a inicial do perfil como estimativa }
    SetLength(Home, Model.JointCount);
    for I := 0 to Model.JointCount - 1 do Home[I] := Model.Joints[I].HomeValue;
    FEstimatedPose := Copy(Home);
    ReportPositions(Home, rpsUnknown);
  end;
end;

procedure TMASerialRobotDriver.DoDisconnect;
begin
  FStopHold := False;
  FHeldPose := nil;
  ClearQueue;
  SetLength(FChunkTargets, 0);
  FChunkIndex := 0;
  FActiveCmd := 0;
  if FLink <> nil then FLink.Close;
end;

function TMASerialRobotDriver.DoEnable(out AError: string): Boolean;
begin
  AError := '';
  if FStopHold then
  begin
    AError := 'Aguarde o movimento interrompido terminar antes de enviar novo comando.';
    Exit(False);
  end;
  if (Self is TMADoctorDriver) and not FBootReady then
  begin
    AError := 'Aguarde o Doctor terminar de iniciar (MAN para ajuda) antes de habilitar.';
    Exit(False);
  end;
  Result := True;
  if FDialect.Template(ckEnable) <> '' then
    Result := Enqueue(MA_COMMANDS[ckEnable].Name, AError);
end;

procedure TMASerialRobotDriver.DoDisable;
var E: string;
begin
  ClearQueue;
  if FDialect.Template(ckDisable) <> '' then Enqueue(MA_COMMANDS[ckDisable].Name, E);
end;

function TMASerialRobotDriver.Enqueue(const AStdScript: string; out AError: string): Boolean;
var
  L: TMAScriptLines; Items: TMATransItems; Errs, Warns: TStringList; I, N: Integer;
  Ctx: TMATransContext;
begin
  AError := '';
  Errs := TStringList.Create;
  Warns := TStringList.Create;
  try
    Ctx := ContextFromModel(Model, SourceMmPerStep);
    Result := ParseScript(AStdScript, nil, L, Errs) and TranslateScript(L, FDialect, Ctx, Items, Errs, Warns);
    if not Result then
    begin
      AError := 'Tradutor (' + FDialect.Name + '): ' + Trim(StringReplace(Errs.Text, LineEnding, '; ', [rfReplaceAll]));
      Exit;
    end;
    N := Length(FQueue);
    SetLength(FQueue, N + Length(Items));
    for I := 0 to High(Items) do FQueue[N + I] := Items[I];
  finally Errs.Free; Warns.Free; end;
end;

function SpeedLine(ASpeed: Double): string;
begin
  Result := 'VELOCIDADE=' + IntToStr(EnsureRange(Round(ASpeed * 100), 1, 100)) + LineEnding;
end;

function TMASerialRobotDriver.DoSendMoveJoints(const ACommand: TAIRobotCommandInfo; out AError: string): Boolean;
var
  Std, GuardErr: string;
  StartPose: TAIRobotJointValues;
  Chunks: specialize TArray<TAIRobotJointValues>;
  I: Integer;
  Wait: Boolean;
begin
  if FStopHold then
  begin
    AError := 'Aguarde o movimento interrompido terminar antes de enviar novo comando.';
    Exit(False);
  end;
  if FCorrectionsPending then ApplyCorrections;
  if not ServoReaches(ACommand.Target, AError) then Exit(False);
  if not TableClear(ACommand.Target, AError) then Exit(False);
  { se for so esperar, o comando entra na fila e o Poll segura o envio }
  if GuardRefuses(GuardErr, Wait) and not Wait then
  begin
    AError := GuardErr;
    Exit(False);
  end;
  SetLength(FChunkTargets, 0);
  FChunkIndex := 0;
  FChunkSpeed := ACommand.SpeedFraction;
  if Length(FLastPose) = Model.JointCount then StartPose := FLastPose
  else StartPose := JointPositions;
  if (FMaxChunkDeg > 0) and (Length(StartPose) = Model.JointCount) then
  begin
    Chunks := SplitJointMoveChunks(Model, StartPose, ACommand.Target, FMaxChunkDeg,
      FDialect.Template(ckMoveJoints) = '');
    SetLength(FChunkTargets, Length(Chunks));
    for I := 0 to High(Chunks) do FChunkTargets[I] := Chunks[I];
    FChunkIndex := 1;
    { posicao desconhecida (FLastPose vazio): manda todas as juntas, sem supor nada }
    Std := MoveToStandard(Model, FLastPose, FChunkTargets[0], FDialect.Template(ckMoveJoints) <> '');
  end
  else
    Std := MoveToStandard(Model, FLastPose, ACommand.Target, FDialect.Template(ckMoveJoints) <> '');
  FNoAckDelayMs := Round(FDialect.TimeBaseMs / Max(0.01, ACommand.SpeedFraction));
  Result := Enqueue(SpeedLine(ACommand.SpeedFraction) + Std, AError);
  if not Result then
  begin
    SetLength(FChunkTargets, 0);
    FChunkIndex := 0;
    Exit;
  end;
  if Length(FChunkTargets) > 0 then
    FLastPose := Copy(FChunkTargets[0]);
  FActiveCmd := ACommand.Id;
  FActiveIsGripper := False;
  FTarget := Copy(ACommand.Target);
end;

function TMASerialRobotDriver.DoSendGripper(const ACommand: TAIRobotCommandInfo; out AError: string): Boolean;
var GuardErr: string; Wait: Boolean;
begin
  if FStopHold then
  begin
    AError := 'Aguarde o movimento interrompido terminar antes de enviar novo comando.';
    Exit(False);
  end;
  if GuardRefuses(GuardErr, Wait) and not Wait then
  begin
    AError := GuardErr;
    Exit(False);
  end;
  SetLength(FChunkTargets, 0);
  FChunkIndex := 0;
  FNoAckDelayMs := FDialect.TimeBaseMs;
  Result := Enqueue('GARRA=' + FormatStdNum(GripperToPct(Model, ACommand.GripperValue)), AError);
  if not Result then Exit;
  FActiveCmd := ACommand.Id;
  FActiveIsGripper := True;
  FGripTarget := ACommand.GripperValue;
end;

function TMASerialRobotDriver.SupportsStopCommand: Boolean;
begin
  Result := Trim(FDialect.Template(ckStop)) <> '';
end;

procedure TMASerialRobotDriver.DoStop;
var
  T: string;
  Items: TMATransItems;
  L: TMAScriptLines;
  Errs: TStringList;
  Ctx: TMATransContext;
  WasInFlight: Boolean;
  Until0: QWord;
begin
  { so o que ja saiu pela porta: comando ainda na fila simplesmente some }
  WasInFlight := FAwaitAck or ((Trim(FDialect.ReplyOk) = '') and (FActiveCmd <> 0) and (GetTickCount64 < FWaitUntil));
  Until0 := FWaitUntil;
  if Trim(FDialect.ReplyOk) <> '' then Until0 := FSentAt + QWord(FAckTimeoutMs);
  FHeldPose := nil;
  if WasInFlight and (Length(FChunkTargets) > 0) and (Length(FQueue) = 0) then
    FHeldPose := Copy(FLastPose);
  ClearQueue;
  SetLength(FChunkTargets, 0);
  FChunkIndex := 0;
  FActiveCmd := 0;
  FLastPose := nil;
  T := FDialect.Template(ckStop);
  if (T = '') or (FLink = nil) or not FLink.IsOpen then
  begin
    if (T = '') and WasInFlight and (FLink <> nil) and FLink.IsOpen then
    begin
      FStopHold := True;
      FHoldUntil := Until0;
    end;
    Exit;
  end;
  FStopHold := False;
  Errs := TStringList.Create;
  try
    Ctx := ContextFromModel(Model, SourceMmPerStep);
    if ParseScript('PARAR', nil, L, Errs) and TranslateScript(L, FDialect, Ctx, Items, Errs, nil) and
      (Length(Items) > 0) then
      SendRaw(Items[0].Text);
  finally Errs.Free; end;
end;

procedure TMASerialRobotDriver.SendRaw(const AText: string);
var E: string;
begin
  FLastSent := AText;
  if Assigned(FOnTraffic) then FOnTraffic(Self, True, AText);
  if not FLink.Send(AText + FDialect.LineEndChars, E) then
    Fault('Falha ao escrever na porta: ' + E);
end;

procedure TMASerialRobotDriver.LinkData(const AData: string);
var I: Integer;
begin
  for I := 1 to Length(AData) do
    if AData[I] in [#10, #13] then
    begin
      if Trim(FPartial) <> '' then HandleLine(Trim(FPartial));
      FPartial := '';
    end
    else
      FPartial := FPartial + AData[I];
  if Length(FPartial) > 4096 then FPartial := '';
end;

{ angulo do servo informado pela placa -> angulo da junta, com a correcao }
function TMASerialRobotDriver.ServoToJoint(AAxis: Integer; AAngle: Double): Double;
begin
  if (AAxis >= 1) and (AAxis <= Length(FDialect.Axes)) and (FDialect.Axes[AAxis - 1].Scale <> 0) then
    Result := (AAngle - FDialect.Axes[AAxis - 1].Offset) / FDialect.Axes[AAxis - 1].Scale
  else
    Result := AAngle - MA_SERVO_CENTER;
end;

procedure TMASerialRobotDriver.ApplyDoctorServoFeedback(AAxis, AAngle: Integer);
var
  I, ArmIdx: Integer;
  Frac, Grip: Double;
begin
  if (AAxis >= 1) and (AAxis <= 3) then
  begin
    if Length(FEstimatedPose) <> Model.JointCount then Exit;
    ArmIdx := 0;
    for I := 0 to Model.JointCount - 1 do
    begin
      if Model.Joints[I].Kind = jkPrismatic then Continue;
      Inc(ArmIdx);
      if ArmIdx = AAxis then
      begin
        FEstimatedPose[I] := EnsureRange(ServoToJoint(AAxis, AAngle),
          Model.Joints[I].MinValue, Model.Joints[I].MaxValue);
        ReportEstimated;
        Break;
      end;
    end;
  end
  else if (AAxis = 4) and Model.Gripper.Present and (FDialect.GripClosed <> FDialect.GripOpen) then
  begin
    Frac := (AAngle - FDialect.GripClosed) / (FDialect.GripOpen - FDialect.GripClosed);
    Grip := Model.Gripper.MinValue + EnsureRange(Frac, 0, 1) * (Model.Gripper.MaxValue - Model.Gripper.MinValue);
    ReportGripper(Grip);
  end;
end;

procedure TMASerialRobotDriver.HandleLine(const ALine: string);
var
  K: TMAReplyKind;
  Id: Int64;
  S, Left, Right: string;
  P, Axis, Angle: Integer;
begin
  if Assigned(FOnTraffic) then FOnTraffic(Self, False, ALine);
  if Self is TMADoctorDriver then
  begin
    if (Pos('Starting modules', ALine) > 0) and (FBootReady or (State in [rdsEnabled, rdsMoving, rdsPaused])) then
    begin
      FStopHold := False;
      { ela inicia de novo, com os servos andando: vale a mesma espera da conexao }
      FBootReady := False;
      FBootTimedOut := False;
      FReadyAt := GetTickCount64 + QWord(Max(0, BootWaitMs));
      Fault('A placa Doctor reiniciou durante o uso: fila limpa e pose invalida.');
      ResetDoctorPose;
      Exit;
    end;
    if (Pos('MAN para ajuda', ALine) > 0) or (Pos('ATIVABRACO', ALine) > 0) then
    begin
      FBootReady := True;
      FBootTimedOut := False;
      FReadyAt := GetTickCount64;
    end
    else if Copy(ALine, 1, 12) = 'POSFIMSERVA=' then
    begin
      if TryStrToInt(Trim(Copy(ALine, 13, MaxInt)), P) and (P > 0) then
        FTrackMaxSteps := P;
    end
    else if UpperCase(Copy(ALine, 1, 9)) = 'FLGFIMA2=' then
      FLimitEnd := UpperCase(Trim(Copy(ALine, 10, MaxInt))) = 'ON'
    else if Copy(ALine, 1, 9) = 'POSSERVA=' then
    begin
      if TryStrToInt(Trim(Copy(ALine, 10, MaxInt)), P) then
      begin
        FTrackSteps := P;
        if (Length(FEstimatedPose) = Model.JointCount) and (Model.JointCount > 0) and
          (Model.Joints[0].Kind = jkPrismatic) then
        begin
          if FTrackSteps <= 0 then
            FEstimatedPose[0] := Model.Joints[0].MinValue
          { a mesma escala dos comandos enviados; a proporcao do curso so sem ela }
          else if SourceMmPerStep > 0 then
            FEstimatedPose[0] := EnsureRange(Model.Joints[0].MinValue + FTrackSteps * SourceMmPerStep,
              Model.Joints[0].MinValue, Model.Joints[0].MaxValue)
          else if FTrackMaxSteps > 0 then
            FEstimatedPose[0] := EnsureRange(
              Model.Joints[0].MinValue + (FTrackSteps / FTrackMaxSteps) *
              (Model.Joints[0].MaxValue - Model.Joints[0].MinValue),
              Model.Joints[0].MinValue, Model.Joints[0].MaxValue);
          ReportEstimated;
        end;
      end;
    end
    else if Copy(ALine, 1, 6) = 'BRACO:' then
    begin
      S := Copy(ALine, 7, MaxInt);
      P := Pos('=', S);
      if P > 1 then
      begin
        Left := Trim(Copy(S, 1, P - 1));
        Right := Trim(Copy(S, P + 1, MaxInt));
        if TryStrToInt(Left, Axis) and TryStrToInt(Right, Angle) then
          ApplyDoctorServoFeedback(Axis, Angle);
      end;
    end;
  end;
  if not (FAwaitAck or FStopHold) then Exit;
  K := FDialect.ClassifyReply(ALine);
  { a unica resposta desta consulta: a placa nao manda flgComando=false depois dela }
  if (Self is TMADoctorDriver) and (Trim(FLastSent) = 'POSFIMSERVA') and (Copy(ALine, 1, 12) = 'POSFIMSERVA=') then K := rkOk;
  if K = rkOk then
  begin
    FAwaitAck := False;
    if FStopHold then ChunkReached(FHeldPose);
    FHeldPose := nil;
    FStopHold := False;
  end
  else if K = rkError then
  begin
    Id := FActiveCmd;
    ClearQueue;
    FStopHold := False;
    FActiveCmd := 0;
    FLastPose := nil;
    if Id <> 0 then ReportFailed(Id, 'O equipamento recusou "' + FLastSent + '": ' + ALine);
  end;
end;

function TMASerialRobotDriver.Busy: Boolean;
begin
  Result := FStopHold or FAwaitAck or (Length(FQueue) > 0) or (FActiveCmd <> 0);
end;

procedure TMASerialRobotDriver.SendLine(const AText: string);
begin
  if FActiveCmd <> 0 then ReportAccepted(FActiveCmd);
  SendRaw(AText);
  if State = rdsFault then Exit;
  FSentAt := GetTickCount64;
  FAckTimeoutMs := AckTimeoutFor(AText);
  if Trim(FDialect.ReplyOk) <> '' then FAwaitAck := True
  else FWaitUntil := FSentAt + QWord(Max(0, FNoAckDelayMs));
end;

{ O firmware do Doctor anda o MOVEPASSO inteiro sem olhar o fim de curso. Aqui o
  percurso sai em trechos, e entre eles um MOVEDIR=0, que nao move nada: a placa le
  os sensores antes de responder (POSFIMSERVA nao serve, ela nao confirma), entao o aviso FLGFIMA2 chega antes do proximo
  trecho. No inicio do trilho a propria placa zera a posicao e o percurso continua
  dali. True = ja cuidou da vez; False = o comando pode sair como esta }
function TMASerialRobotDriver.BeltStep: Boolean;
var T: string; N, D: Int64; Id: Int64;
begin
  Result := False;
  if not (Self is TMADoctorDriver) or (Length(FQueue) = 0) then Exit;
  T := Trim(FQueue[0].Text);
  if (Copy(T, 1, 10) <> 'MOVEPASSO=') or not TryStrToInt64(Copy(T, 11, MaxInt), N) then Exit;
  if FBeltAsk then
  begin
    FBeltAsk := False;
    SendLine('MOVEDIR=0');
    Exit(True);
  end;
  D := N - FTrackSteps;
  if FLimitEnd and (D > 0) then
  begin
    Result := True;
    if D <= BELT_SLACK then begin Delete(FQueue, 0, 1); Exit; end;
    Id := FActiveCmd;
    ClearQueue;
    SetLength(FChunkTargets, 0);
    FChunkIndex := 0;
    FActiveCmd := 0;
    FLastPose := nil;
    if Id <> 0 then
      ReportFailed(Id, Format('A esteira encostou no fim de curso em %d passos, antes do destino (%d). Confira os mm por passo com Calibrar e ler.',
        [FTrackSteps, N]));
    Exit;
  end;
  if Abs(D) <= BELT_BLOCK then Exit;
  N := FTrackSteps + Sign(D) * BELT_BLOCK;
  SendLine('MOVEPASSO=' + IntToStr(N));
  FTrackSteps := N;   // a placa confirma com POSSERVA=
  FBeltAsk := True;
  Result := True;
end;

procedure TMASerialRobotDriver.Poll;
var Now: QWord; Item: TMATransItem; Id: Int64; GuardErr, Std: string; Wait: Boolean;
begin
  if (FLink = nil) or (State = rdsDisconnected) then Exit;
  if not FLink.IsOpen then
  begin
    if State <> rdsFault then Fault('A porta ' + FLink.Describe + ' fechou (cabo desligado?)');
    Exit;
  end;
  FLink.Poll;
  if State = rdsFault then Exit;
  Now := GetTickCount64;
  if not FBootReady and (Now >= FReadyAt) then
  begin
    FBootReady := True;
    FBootTimedOut := True;
  end;
  if FStopHold then
  begin
    if Now >= FHoldUntil then
    begin
      { sem resposta no protocolo, o prazo e o proprio fim do movimento }
      if Trim(FDialect.ReplyOk) = '' then ChunkReached(FHeldPose);
      FHeldPose := nil;
      FStopHold := False;
    end;
    Exit;
  end;
  if FAwaitAck then
  begin
    if Now - FSentAt > QWord(FAckTimeoutMs) then
      Fault(Format('Sem confirmacao do equipamento em %d s para "%s"', [FAckTimeoutMs div 1000, FLastSent]));
    Exit;
  end;
  if (Now < FReadyAt) or (Now < FWaitUntil) then Exit;
  if Length(FQueue) > 0 then
  begin
    { a vigia responde antes de cada linha de movimento, e nao so antes do trecho }
    if (FActiveCmd <> 0) and (FQueue[0].Text <> '') and GuardRefuses(GuardErr, Wait) then
    begin
      if Wait then Exit;
      Id := FActiveCmd;
      if Id <> 0 then   // a vigia pode ja ter chamado PARAR aqui dentro
      begin
        DoStop;
        ReportFailed(Id, GuardErr);
      end;
      Exit;
    end;
    if Length(FQueue) = 0 then Exit;
    if BeltStep then Exit;
    Item := FQueue[0];
    Delete(FQueue, 0, 1);
    if Item.Text = '' then
    begin
      if Item.HostWaitMs > 0 then FWaitUntil := Now + QWord(Item.HostWaitMs);
      Exit;
    end;
    SendLine(Item.Text);
    if (Self is TMADoctorDriver) and (Copy(Item.Text, 1, 10) = 'MOVEPASSO=') then
      FTrackSteps := StrToInt64Def(Trim(Copy(Item.Text, 11, MaxInt)), FTrackSteps);
    Exit;
  end;
  if FActiveCmd <> 0 then
  begin
    if (not FActiveIsGripper) and (FChunkIndex < Length(FChunkTargets)) then
    begin
      ChunkReached(FLastPose);
      Std := MoveToStandard(Model, FLastPose, FChunkTargets[FChunkIndex], FDialect.Template(ckMoveJoints) <> '');
      if not Enqueue(SpeedLine(FChunkSpeed) + Std, GuardErr) then
      begin
        Id := FActiveCmd;
        DoStop;
        ReportFailed(Id, GuardErr);
        Exit;
      end;
      FLastPose := Copy(FChunkTargets[FChunkIndex]);
      Inc(FChunkIndex);
      Exit;
    end;
    Id := FActiveCmd;
    FActiveCmd := 0;
    SetLength(FChunkTargets, 0);
    FChunkIndex := 0;
    if FActiveIsGripper then ReportGripper(FGripTarget)
    else
    begin
      LeaveBootPose(FTarget);
      FLastPose := Copy(FTarget);
      FEstimatedPose := Copy(FTarget);  { base das proximas linhas BRACO: (elas nao trazem a esteira) }
      ReportPositions(FTarget, rpsCommanded);
    end;
    ReportCompleted(Id);
  end;
end;

constructor TMADoctorDriver.Create(AOwner: TComponent);
var Lib: TMAProtocolLibrary;
begin
  inherited Create(AOwner);
  Lib := TMAProtocolLibrary.Create;
  try FDialect.Assign(Lib.FindDialect('doctor')); finally Lib.Free; end;
  { o setup() do firmware leva os servos ao inicio (uns 3 s) e ainda inicia tela,
    impressora e cartao: o prazo so vale para placa que nao avisa que terminou }
  BootWaitMs := 20000;
end;

initialization
  RegisterRobotDriver(MA_DRIVER_DOCTOR, 'Doctor - firmware de transporte (porta serial)', TMADoctorDriver);
  RegisterRobotDriver(MA_DRIVER_TRANSLATED, 'Braco por porta serial com tradutor de comandos', TMASerialRobotDriver);
end.
