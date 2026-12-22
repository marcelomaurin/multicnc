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
    property OnTraffic: TMATrafficEvent read FOnTraffic write FOnTraffic;
  end;

  TMADoctorDriver = class(TMASerialRobotDriver)
  public
    constructor Create(AOwner: TComponent); override;
  end;

const
  MA_DRIVER_DOCTOR = 'doctor';
  MA_DRIVER_TRANSLATED = 'tradutor';

implementation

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

procedure TMASerialRobotDriver.Fault(const AMsg: string);
begin
  ClearQueue;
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
  ClearQueue;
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
var Std: string;
begin
  if FStopHold then
  begin
    AError := 'Aguarde o movimento interrompido terminar antes de enviar novo comando.';
    Exit(False);
  end;
  Std := MoveToStandard(Model, FLastPose, ACommand.Target, FDialect.Template(ckMoveJoints) <> '');
  FNoAckDelayMs := Round(FDialect.TimeBaseMs / Max(0.01, ACommand.SpeedFraction));
  Result := Enqueue(SpeedLine(ACommand.SpeedFraction) + Std, AError);
  if not Result then Exit;
  FActiveCmd := ACommand.Id;
  FActiveIsGripper := False;
  FTarget := Copy(ACommand.Target);
end;

function TMASerialRobotDriver.DoSendGripper(const ACommand: TAIRobotCommandInfo; out AError: string): Boolean;
begin
  if FStopHold then
  begin
    AError := 'Aguarde o movimento interrompido terminar antes de enviar novo comando.';
    Exit(False);
  end;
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
  ClearQueue;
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
var Now: QWord; Item: TMATransItem; Id: Int64;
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
    if Now >= FHoldUntil then FStopHold := False;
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
    Id := FActiveCmd;
    FActiveCmd := 0;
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
