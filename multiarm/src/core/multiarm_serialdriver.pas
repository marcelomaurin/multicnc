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
  Classes, SysUtils, Math, airobot_model, airobot_driver, multiarm_protocol, multiarm_script;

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

  TMASerialRobotDriver = class(TAIRobotDriver)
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
    FOnTraffic: TMATrafficEvent;
    FLastSent: string;
    FChunkTargets: array of TAIRobotJointValues;
    FChunkIndex: Integer;
    FChunkSpeed: Double;
    FHeldPose: TAIRobotJointValues;   // onde termina o trecho interrompido que ja saiu
    FMaxChunkDeg: Double;
    FOnGuardCheck: TMASerialGuardCheckEvent;
    procedure ChunkReached(const APose: TAIRobotJointValues);
    function GuardRefuses(out AReason: string; out AWait: Boolean): Boolean;
    procedure LinkData(const AData: string);
    procedure HandleLine(const ALine: string);
    procedure ApplyDoctorServoFeedback(AAxis, AAngle: Integer);
    procedure ClearQueue;
    procedure ResetDoctorPose;
    function Enqueue(const AStdScript: string; out AError: string): Boolean;
    procedure SendRaw(const AText: string);
    procedure Fault(const AMsg: string);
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
    property Dialect: TMADialect read FDialect;
    property Link: TMALink read FLink;
    procedure Poll;
    function Busy: Boolean;
    function SupportsStopCommand: Boolean;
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
var I: Integer;
begin
  SetLength(FEstimatedPose, Model.JointCount);
  for I := 0 to Model.JointCount - 1 do
    if Model.Joints[I].Kind = jkPrismatic then FEstimatedPose[I] := Model.Joints[I].HomeValue
    else FEstimatedPose[I] := EnsureRange(1 - MA_SERVO_CENTER, Model.Joints[I].MinValue, Model.Joints[I].MaxValue);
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
  if Trim(FDialect.ReplyOk) <> '' then Until0 := FSentAt + QWord(CommandTimeoutMs);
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
        FEstimatedPose[I] := EnsureRange(AAngle - MA_SERVO_CENTER,
          Model.Joints[I].MinValue, Model.Joints[I].MaxValue);
        ReportPositions(FEstimatedPose, rpsUnknown);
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
    if Pos('MAN para ajuda', ALine) > 0 then
    begin
      FBootReady := True;
      FBootTimedOut := False;
      FReadyAt := GetTickCount64;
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
    if Now - FSentAt > QWord(CommandTimeoutMs) then
      Fault(Format('Sem confirmacao do equipamento em %d s para "%s"', [CommandTimeoutMs div 1000, FLastSent]));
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
    Item := FQueue[0];
    Delete(FQueue, 0, 1);
    if Item.Text = '' then
    begin
      if Item.HostWaitMs > 0 then FWaitUntil := Now + QWord(Item.HostWaitMs);
      Exit;
    end;
    if FActiveCmd <> 0 then ReportAccepted(FActiveCmd);
    SendRaw(Item.Text);
    if State = rdsFault then Exit;
    FSentAt := Now;
    if Trim(FDialect.ReplyOk) <> '' then FAwaitAck := True
    else FWaitUntil := Now + QWord(Max(0, FNoAckDelayMs));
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
