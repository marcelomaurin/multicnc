unit multiarm_joystick;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, IniFiles,
  aijoystick, multicnc_joystick, airobot_model;

const
  MA_JOY_MAX_JOINTS = 16;

type
  TMAJoystickSettings = record
    Enabled: Boolean;
    DeviceID: string;
    SafetyButton: Integer;
    GripOpenButton: Integer;
    GripCloseButton: Integer;
    RecordButton: Integer;
    JointAxes: array[0..MA_JOY_MAX_JOINTS - 1] of Integer;
    InvertAxes: array[0..MA_JOY_MAX_JOINTS - 1] of Boolean;
    DeadZone: Double;
    StepDeg: Double;
    SpeedScale: Double;
  end;

  TMAJoystickMoveEvent = function(const Target: TAIRobotJointValues; Speed: Double): Boolean of object;
  TMAJoystickGripEvent = function(OpenDir: Boolean): Boolean of object;
  TMAJoystickActionEvent = procedure of object;

  { Gate puro de joystick para o MultiArm: sem driver, UI ou acesso direto a porta. }
  TMAJoystickControl = class
  private
    FSettings: TMAJoystickSettings;
    FDeviceID, FStatus: string;
    FLastPulse: QWord;
    FOwnMotion, FMoving: Boolean;
    FPrevGripOpen, FPrevGripClose, FPrevRecord: Boolean;
    FOnMoveJoints: TMAJoystickMoveEvent;
    FOnGripper: TMAJoystickGripEvent;
    FOnRecordPose: TMAJoystickActionEvent;
    FOnStop: TMAJoystickActionEvent;
    procedure SetSettings(const Value: TMAJoystickSettings);
    procedure StopOwned;
  public
    constructor Create;
    procedure Suspend;
    procedure Update(const Input: TAIJoystickState;
      Active, RobotEnabled, SeqRunning: Boolean;
      Profile: TAIRobotModel; const CurrentPose: TAIRobotJointValues;
      ManualSpeedScale: Double; NowMS: QWord);
    property Settings: TMAJoystickSettings read FSettings write SetSettings;
    property OwnMotion: Boolean read FOwnMotion;
    { o robo ainda executa o ultimo envio: nao manda outro, so vigia a parada }
    property Moving: Boolean read FMoving write FMoving;
    property Status: string read FStatus;
    property OnMoveJoints: TMAJoystickMoveEvent read FOnMoveJoints write FOnMoveJoints;
    property OnGripper: TMAJoystickGripEvent read FOnGripper write FOnGripper;
    property OnRecordPose: TMAJoystickActionEvent read FOnRecordPose write FOnRecordPose;
    property OnStop: TMAJoystickActionEvent read FOnStop write FOnStop;
  end;

function DefaultMAJoystickSettings: TMAJoystickSettings;
procedure ValidateMAJoystickSettings(var S: TMAJoystickSettings);
function MAJoystickBindingsValid(const S: TMAJoystickSettings): Boolean;
function LoadMAJoystickSettings(const FileName: string): TMAJoystickSettings;
procedure SaveMAJoystickSettings(const FileName: string; const S: TMAJoystickSettings);
function MAJoystickButtonName(Btn: Integer): string;
function MAJoystickAxisName(Ax: Integer): string;

implementation

function DefaultMAJoystickSettings: TMAJoystickSettings;
var
  I: Integer;
begin
  Result := Default(TMAJoystickSettings);
  Result.Enabled := False;
  Result.SafetyButton := ajLB;
  Result.GripOpenButton := ajA;
  Result.GripCloseButton := ajB;
  Result.RecordButton := ajY;
  for I := 0 to MA_JOY_MAX_JOINTS - 1 do
  begin
    if I < AIJoystickAxes then Result.JointAxes[I] := I
    else Result.JointAxes[I] := -1;
    Result.InvertAxes[I] := False;
  end;
  Result.DeadZone := 0.20;
  Result.StepDeg := 5.0;
  Result.SpeedScale := 0.50;
end;

procedure ValidateMAJoystickSettings(var S: TMAJoystickSettings);
var
  I: Integer;
  Base: TJoystickSettings;
begin
  { Reaproveita a validacao de zona morta do multicnc_joystick. }
  Base := DefaultJoystickSettings;
  Base.DeadZone := S.DeadZone;
  ValidateJoystickSettings(Base);
  S.DeadZone := Base.DeadZone;

  S.SafetyButton := EnsureRange(S.SafetyButton, 1, AIJoystickControls);
  S.GripOpenButton := EnsureRange(S.GripOpenButton, 0, AIJoystickControls);
  S.GripCloseButton := EnsureRange(S.GripCloseButton, 0, AIJoystickControls);
  S.RecordButton := EnsureRange(S.RecordButton, 0, AIJoystickControls);
  for I := 0 to MA_JOY_MAX_JOINTS - 1 do
    S.JointAxes[I] := EnsureRange(S.JointAxes[I], -1, AIJoystickAxes - 1);
  if IsNan(S.StepDeg) or IsInfinite(S.StepDeg) then S.StepDeg := 5.0;
  S.StepDeg := EnsureRange(S.StepDeg, 0.2, 30.0);
  if IsNan(S.SpeedScale) or IsInfinite(S.SpeedScale) then S.SpeedScale := 0.50;
  S.SpeedScale := EnsureRange(S.SpeedScale, 0.05, 1.0);
end;

function MAJoystickBindingsValid(const S: TMAJoystickSettings): Boolean;
  function FreeBtn(B: Integer): Boolean;
  begin
    Result := (B = 0) or (B <> S.SafetyButton);
  end;
begin
  if (S.SafetyButton < 1) or (S.SafetyButton > AIJoystickControls) then Exit(False);
  Result := FreeBtn(S.GripOpenButton) and FreeBtn(S.GripCloseButton) and FreeBtn(S.RecordButton) and
    ((S.GripOpenButton = 0) or (S.GripCloseButton = 0) or (S.GripOpenButton <> S.GripCloseButton)) and
    ((S.GripOpenButton = 0) or (S.RecordButton = 0) or (S.GripOpenButton <> S.RecordButton)) and
    ((S.GripCloseButton = 0) or (S.RecordButton = 0) or (S.GripCloseButton <> S.RecordButton));
end;

{ numero sempre com ponto no arquivo; aceita a virgula gravada por versoes antigas }
function IniFloat(Ini: TIniFile; const Key: string; Default: Double): Double;
var FS: TFormatSettings;
begin
  FS := DefaultFormatSettings; FS.DecimalSeparator := '.'; FS.ThousandSeparator := #0;
  Result := StrToFloatDef(StringReplace(Trim(Ini.ReadString('Joystick', Key, '')), ',', '.', []), Default, FS);
end;

procedure PutFloat(Ini: TIniFile; const Key: string; V: Double);
var FS: TFormatSettings;
begin
  FS := DefaultFormatSettings; FS.DecimalSeparator := '.'; FS.ThousandSeparator := #0;
  Ini.WriteString('Joystick', Key, FloatToStr(V, FS));
end;

function LoadMAJoystickSettings(const FileName: string): TMAJoystickSettings;
var
  Ini: TMemIniFile;
  I: Integer;
begin
  Result := DefaultMAJoystickSettings;
  if not FileExists(FileName) then Exit;
  Ini := TMemIniFile.Create(FileName);
  try
    Result.Enabled := Ini.ReadBool('Joystick', 'Enabled', Result.Enabled);
    Result.DeviceID := Ini.ReadString('Joystick', 'Device', '');
    Result.SafetyButton := Ini.ReadInteger('Joystick', 'SafetyButton', Result.SafetyButton);
    Result.GripOpenButton := Ini.ReadInteger('Joystick', 'GripOpenButton', Result.GripOpenButton);
    Result.GripCloseButton := Ini.ReadInteger('Joystick', 'GripCloseButton', Result.GripCloseButton);
    Result.RecordButton := Ini.ReadInteger('Joystick', 'RecordButton', Result.RecordButton);
    Result.DeadZone := IniFloat(Ini, 'DeadZone', Result.DeadZone);
    Result.StepDeg := IniFloat(Ini, 'StepDeg', Result.StepDeg);
    Result.SpeedScale := IniFloat(Ini, 'SpeedScale', Result.SpeedScale);
    for I := 0 to MA_JOY_MAX_JOINTS - 1 do
    begin
      Result.JointAxes[I] := Ini.ReadInteger('Joystick', 'JointAxis' + IntToStr(I), Result.JointAxes[I]);
      Result.InvertAxes[I] := Ini.ReadBool('Joystick', 'JointInvert' + IntToStr(I), Result.InvertAxes[I]);
    end;
  finally
    Ini.Free;
  end;
  ValidateMAJoystickSettings(Result);
end;

procedure SaveMAJoystickSettings(const FileName: string; const S: TMAJoystickSettings);
var
  Ini: TMemIniFile;
  V: TMAJoystickSettings;
  I: Integer;
begin
  V := S;
  ValidateMAJoystickSettings(V);
  if ExtractFileDir(FileName) <> '' then ForceDirectories(ExtractFileDir(FileName));
  Ini := TMemIniFile.Create(FileName);
  try
    Ini.WriteBool('Joystick', 'Enabled', V.Enabled);
    Ini.WriteString('Joystick', 'Device', V.DeviceID);
    Ini.WriteInteger('Joystick', 'SafetyButton', V.SafetyButton);
    Ini.WriteInteger('Joystick', 'GripOpenButton', V.GripOpenButton);
    Ini.WriteInteger('Joystick', 'GripCloseButton', V.GripCloseButton);
    Ini.WriteInteger('Joystick', 'RecordButton', V.RecordButton);
    PutFloat(Ini, 'DeadZone', V.DeadZone);
    PutFloat(Ini, 'StepDeg', V.StepDeg);
    PutFloat(Ini, 'SpeedScale', V.SpeedScale);
    for I := 0 to MA_JOY_MAX_JOINTS - 1 do
    begin
      Ini.WriteInteger('Joystick', 'JointAxis' + IntToStr(I), V.JointAxes[I]);
      Ini.WriteBool('Joystick', 'JointInvert' + IntToStr(I), V.InvertAxes[I]);
    end;
    Ini.UpdateFile;
  finally
    Ini.Free;
  end;
end;

function MAJoystickButtonName(Btn: Integer): string;
begin
  case Btn of
    0: Result := 'Nenhum';
    ajA: Result := 'A (1)';
    ajB: Result := 'B (2)';
    ajX: Result := 'X (3)';
    ajY: Result := 'Y (4)';
    ajLB: Result := 'LB (5)';
    ajRB: Result := 'RB (6)';
    ajLT: Result := 'LT (33)';
    ajRT: Result := 'RT (34)';
  else
    Result := Format('Botao %d', [Btn]);
  end;
end;

function MAJoystickAxisName(Ax: Integer): string;
begin
  case Ax of
    -1: Result := 'Nenhum';
    0: Result := 'Eixo 1 (X esq)';
    1: Result := 'Eixo 2 (Y esq)';
    2: Result := 'Eixo 3 (X dir)';
    3: Result := 'Eixo 4 (Y dir)';
    4: Result := 'Eixo 5 (Z / gatilhos)';
    5: Result := 'Eixo 6';
  else
    Result := Format('Eixo %d', [Ax + 1]);
  end;
end;

{ TMAJoystickControl }

constructor TMAJoystickControl.Create;
begin
  inherited Create;
  FSettings := DefaultMAJoystickSettings;
  FStatus := 'Joystick desativado';
end;

procedure TMAJoystickControl.StopOwned;
begin
  FPrevGripOpen := False;
  FPrevGripClose := False;
  FPrevRecord := False;
  if not FOwnMotion then Exit;
  FOwnMotion := False;
  if Assigned(FOnStop) then FOnStop;
end;

procedure TMAJoystickControl.Suspend;
begin
  StopOwned;
  FLastPulse := 0;
end;

procedure TMAJoystickControl.SetSettings(const Value: TMAJoystickSettings);
begin
  Suspend;
  FSettings := Value;
  ValidateMAJoystickSettings(FSettings);
end;

procedure TMAJoystickControl.Update(const Input: TAIJoystickState;
  Active, RobotEnabled, SeqRunning: Boolean;
  Profile: TAIRobotModel; const CurrentPose: TAIRobotJointValues;
  ManualSpeedScale: Double; NowMS: QWord);
var
  J, Ax, Count: Integer;
  SafetyHeld, GripOpenNow, GripCloseNow, RecNow, Moved: Boolean;
  Target: TAIRobotJointValues;
  V, Delta, Speed, JointMin, JointMax, MaxSpdRatio: Double;
begin
  if not FSettings.Enabled then
  begin
    Suspend;
    FStatus := 'Joystick desativado';
    Exit;
  end;
  if not Input.Connected then
  begin
    Suspend;
    FDeviceID := '';
    FStatus := 'Aguardando joystick';
    Exit;
  end;
  if FDeviceID <> Input.DeviceID then
  begin
    Suspend;
    FDeviceID := Input.DeviceID;
  end;
  if not Active then
  begin
    Suspend;
    FStatus := 'Suspenso: janela inativa ou dialogo aberto';
    Exit;
  end;
  if SeqRunning then
  begin
    Suspend;
    FStatus := 'Bloqueado: sequencia em execucao';
    Exit;
  end;
  if not RobotEnabled then
  begin
    Suspend;
    FStatus := 'Robo desabilitado';
    Exit;
  end;
  if Profile = nil then
  begin
    Suspend;
    FStatus := 'Sem perfil de robo';
    Exit;
  end;
  if not MAJoystickBindingsValid(FSettings) then
  begin
    Suspend;
    FStatus := 'Escolha botoes diferentes para seguranca, garra e gravar';
    Exit;
  end;

  SafetyHeld := (FSettings.SafetyButton > 0) and Input.Controls[FSettings.SafetyButton];
  if not SafetyHeld then
  begin
    StopOwned;
    FStatus := 'Segure o botao de seguranca para mover';
    Exit;
  end;

  { Acoes discretas por borda de subida com o botao de seguranca pressionado }
  GripOpenNow := (FSettings.GripOpenButton > 0) and Input.Controls[FSettings.GripOpenButton];
  GripCloseNow := (FSettings.GripCloseButton > 0) and Input.Controls[FSettings.GripCloseButton];
  RecNow := (FSettings.RecordButton > 0) and Input.Controls[FSettings.RecordButton];

  if RecNow and not FPrevRecord then
    if Assigned(FOnRecordPose) then FOnRecordPose;
  if GripOpenNow and not FPrevGripOpen then
    if Assigned(FOnGripper) then FOnGripper(True);
  if GripCloseNow and not FPrevGripClose then
    if Assigned(FOnGripper) then FOnGripper(False);

  FPrevRecord := RecNow;
  FPrevGripOpen := GripOpenNow;
  FPrevGripClose := GripCloseNow;

  Target := Copy(CurrentPose);
  { pose incompleta: sem saber onde a junta esta, nada se move }
  Count := Min(Min(Profile.JointCount, MA_JOY_MAX_JOINTS), Length(CurrentPose));
  Moved := False;

  for J := 0 to Count - 1 do
  begin
    Ax := FSettings.JointAxes[J];
    if (Ax < 0) or (Ax >= AIJoystickAxes) then Continue;
    V := Input.Axes[Ax];
    if IsNan(V) or IsInfinite(V) then Continue;
    V := EnsureRange(V, -1.0, 1.0);
    if Abs(V) <= FSettings.DeadZone then Continue;
    Delta := Sign(V) * (Abs(V) - FSettings.DeadZone) / (1.0 - FSettings.DeadZone);
    if FSettings.InvertAxes[J] then Delta := -Delta;
    JointMin := Profile.Joints[J].MinValue;
    JointMax := Profile.Joints[J].MaxValue;
    Target[J] := EnsureRange(Target[J] + Delta * FSettings.StepDeg, JointMin, JointMax);
    if not SameValue(Target[J], CurrentPose[J], 1e-4) then
      Moved := True;
  end;

  if not Moved then
  begin
    StopOwned;
    FStatus := 'Pronto: seguranca ativa';
    Exit;
  end;

  if FOwnMotion and FMoving then Exit;
  if (FLastPulse <> 0) and (NowMS - FLastPulse < 80) then Exit;

  MaxSpdRatio := EnsureRange(ManualSpeedScale, 0.05, 1.0);
  Speed := EnsureRange(Min(MaxSpdRatio, FSettings.SpeedScale), 0.05, 1.0);
  if Assigned(FOnMoveJoints) and FOnMoveJoints(Target, Speed) then
  begin
    FOwnMotion := True;
    FLastPulse := NowMS;
    FStatus := 'Movendo pelo joystick';
  end
  else
  begin
    Suspend;
    FStatus := 'Movimento recusado';
  end;
end;

end.
