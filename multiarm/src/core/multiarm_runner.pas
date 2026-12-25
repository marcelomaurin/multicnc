unit multiarm_runner;

{ MultiArm - executor deterministico da sequencia (R04, base de L06 no app).

  Nao tem linha propria: o chamador chama Poll periodicamente (um TTimer na
  interface, um laco nos testes). Cada passo so avanca quando o driver
  informa o comando como CONCLUIDO; recebido nao basta. Comando rejeitado,
  com falha ou cancelado interrompe a execucao, e o robo nao recebe o passo
  seguinte. Antes de comecar, a sequencia inteira e validada contra o perfil
  do driver (limites, garra, quantidade de juntas): nada e transmitido se
  algum passo for invalido.

  Modos: executar tudo (com N repeticoes) ou passo a passo (para depois de
  cada passo e espera Continue). Pause pausa o movimento no driver quando ele
  suporta; Stop para o robo e encerra. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, airobot_model, airobot_driver, multiarm_program, multiarm_table;

type
  TMARunState = (mrsIdle, mrsRunning, mrsPaused, mrsFinished, mrsStopped, mrsFailed);

  TMARunner = class
  private
    FDriver: TAIRobotDriver;
    FProgram: TMAProgram;
    FState: TMARunState;
    FIndex: Integer;
    FCycle, FCycles: Integer;
    FSingleStep: Boolean;
    FCommand: Int64;
    FWaitStart: QWord;
    FWaitLeft: Int64;
    FWaiting: Boolean;
    FMessage: string;
    FOnChange: TNotifyEvent;
    FOnLog: TGetStrProc;
    procedure SetState(AState: TMARunState; const AMessage: string = '');
    procedure Log(const S: string);
    procedure Issue;
    procedure Advance;
  public
    constructor Create(ADriver: TAIRobotDriver; AProgram: TMAProgram);
    { ACycles >= 1. False com Message quando nao pode comecar }
    function Start(AFromIndex, ACycles: Integer; ASingleStep: Boolean): Boolean;
    procedure Poll;
    function Pause: Boolean;
    function Continue: Boolean;
    procedure Stop;
    function Busy: Boolean;
    property State: TMARunState read FState;
    property CurrentIndex: Integer read FIndex;
    property Cycle: Integer read FCycle;
    property Cycles: Integer read FCycles;
    property SingleStep: Boolean read FSingleStep write FSingleStep;
    property Message: string read FMessage;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    property OnLog: TGetStrProc read FOnLog write FOnLog;
  end;

const
  MA_RUN_STATE_NAMES: array[TMARunState] of string =
    ('parada', 'executando', 'pausada', 'concluida', 'interrompida', 'falhou');

implementation

constructor TMARunner.Create(ADriver: TAIRobotDriver; AProgram: TMAProgram);
begin
  inherited Create;
  FDriver := ADriver;
  FProgram := AProgram;
  FState := mrsIdle;
  FIndex := -1;
end;

procedure TMARunner.SetState(AState: TMARunState; const AMessage: string);
begin
  FState := AState;
  FMessage := AMessage;
  if Assigned(FOnChange) then FOnChange(Self);
end;

procedure TMARunner.Log(const S: string);
begin
  if Assigned(FOnLog) then FOnLog(S);
end;

function TMARunner.Busy: Boolean;
begin
  Result := FState in [mrsRunning, mrsPaused];
end;

function TMARunner.Start(AFromIndex, ACycles: Integer; ASingleStep: Boolean): Boolean;
var Errors: TStringList;
begin
  Result := False;
  if Busy then begin FMessage := 'A sequencia ja esta em execucao'; Exit; end;
  if FProgram.Count = 0 then begin FMessage := 'Sequencia vazia: grave ao menos um passo'; Exit; end;
  if FDriver.State <> rdsEnabled then
  begin
    FMessage := 'Robo ' + RobotDriverStateToStr(FDriver.State) + ': conecte e habilite antes de executar';
    Exit;
  end;
  Errors := TStringList.Create;
  try
    if not FProgram.Validate(FDriver.Model, Errors) then
    begin
      FMessage := 'Sequencia invalida para este robo. ' + Errors[0];
      Exit;
    end;
  finally Errors.Free; end;
  FIndex := EnsureRange(AFromIndex, 0, FProgram.Count - 1);
  FCycles := Max(1, ACycles);
  FCycle := 1;
  FSingleStep := ASingleStep;
  FCommand := 0;
  FWaiting := False;
  SetState(mrsRunning, '');
  Log(Format('Execucao iniciada no passo %d (%d repeticao(oes))', [FIndex + 1, FCycles]));
  if FProgram[FIndex].Breakpoint then
    SetState(mrsPaused, Format('Ponto de parada: passo %d', [FIndex + 1]))
  else
    Issue;
  Result := FState in [mrsRunning, mrsPaused];
end;

procedure TMARunner.Issue;
var S: TMAStep; Info: TAIRobotCommandInfo; Err: string;
begin
  S := FProgram[FIndex];
  if Assigned(FOnChange) then FOnChange(Self);
  if (S.Kind = mskMove) and (FDriver.State = rdsEnabled) and
    not DriverPathAboveTable(FDriver, S.Joints, Pos('doctor.', FDriver.Model.Id) = 1, Err) then
  begin
    FCommand := 0;
    SetState(mrsFailed, Format('Passo %d recusado: %s', [FIndex + 1, Err]));
    Log(FMessage);
    Exit;
  end;
  case S.Kind of
    mskMove: FCommand := FDriver.MoveJoints(S.Joints, S.Speed);
    mskGripper: FCommand := FDriver.SetGripper(S.Gripper);
    mskWait:
      begin
        FCommand := 0;
        FWaiting := True;
        FWaitLeft := S.WaitMs;
        FWaitStart := GetTickCount64;
        Exit;
      end;
  end;
  if FDriver.CommandInfo(FCommand, Info) and (Info.Status = rcsRejected) then
  begin
    FDriver.Stop;
    SetState(mrsFailed, Format('Passo %d recusado: %s', [FIndex + 1, Info.Message]));
    Log(FMessage);
  end;
end;

procedure TMARunner.Advance;
begin
  FCommand := 0;
  FWaiting := False;
  Inc(FIndex);
  if FIndex >= FProgram.Count then
  begin
    if FCycle >= FCycles then
    begin
      FIndex := FProgram.Count - 1;
      SetState(mrsFinished, 'Sequencia concluida');
      Log(Format('Sequencia concluida (%d repeticao(oes))', [FCycles]));
      Exit;
    end;
    Inc(FCycle);
    FIndex := 0;
    Log(Format('Repeticao %d de %d', [FCycle, FCycles]));
  end;
  if FProgram[FIndex].Breakpoint then
  begin
    SetState(mrsPaused, Format('Ponto de parada: passo %d', [FIndex + 1]));
    Exit;
  end;
  if FSingleStep then
  begin
    SetState(mrsPaused, Format('Passo a passo: proximo e o passo %d', [FIndex + 1]));
    Exit;
  end;
  Issue;
end;

procedure TMARunner.Poll;
var St: TAIRobotCommandStatus; Info: TAIRobotCommandInfo;
begin
  if FState <> mrsRunning then Exit;
  if FDriver.State = rdsFault then
  begin
    SetState(mrsFailed, 'Robo em falha: ' + FDriver.FaultMessage);
    Log(FMessage);
    Exit;
  end;
  if FWaiting then
  begin
    if Int64(GetTickCount64 - FWaitStart) >= FWaitLeft then Advance;
    Exit;
  end;
  if FCommand = 0 then Exit;
  St := FDriver.CommandStatus(FCommand);
  case St of
    rcsCompleted: Advance;
    rcsRejected, rcsFailed, rcsCancelled:
      begin
        FDriver.CommandInfo(FCommand, Info);
        SetState(mrsFailed, Format('Passo %d %s: %s', [FIndex + 1, RobotCommandStatusToStr(St), Info.Message]));
        Log(FMessage);
      end;
  end;
end;

function TMARunner.Pause: Boolean;
begin
  Result := False;
  if FState <> mrsRunning then Exit;
  if FWaiting then
  begin
    FWaitLeft := Max(0, FWaitLeft - Int64(GetTickCount64 - FWaitStart));
    Result := True;
  end
  else if (FCommand <> 0) and (FDriver.State = rdsMoving) then
    Result := FDriver.Pause
  else
    Result := True;
  if Result then SetState(mrsPaused, Format('Pausada no passo %d', [FIndex + 1]))
  else FMessage := 'O robo nao aceitou a pausa: ' + FDriver.LastError;
end;

function TMARunner.Continue: Boolean;
begin
  Result := False;
  if FState <> mrsPaused then Exit;
  if FDriver.State = rdsPaused then
  begin
    if not FDriver.Resume then begin FMessage := 'O robo nao retomou: ' + FDriver.LastError; Exit; end;
  end
  else if FDriver.State <> rdsEnabled then
  begin
    FMessage := 'Robo ' + RobotDriverStateToStr(FDriver.State) + ': habilite para continuar';
    Exit;
  end;
  SetState(mrsRunning, '');
  if FWaiting then FWaitStart := GetTickCount64
  else if FCommand = 0 then Issue;
  Result := True;
end;

procedure TMARunner.Stop;
begin
  if not Busy then Exit;
  FDriver.Stop;
  FCommand := 0;
  FWaiting := False;
  SetState(mrsStopped, Format('Interrompida no passo %d', [FIndex + 1]));
  Log(FMessage);
end;

end.
