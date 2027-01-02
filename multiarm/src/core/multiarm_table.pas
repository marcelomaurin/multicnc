unit multiarm_table;

{ Confere se um movimento de juntas passaria abaixo da mesa (Z = 0 do perfil).
  Olha a origem de cada junta e a ponta da garra; nao conhece a espessura das
  pecas nem outros obstaculos. Sem tela e sem porta serial: o multiarmc usa. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, airobot_model, airobot_driver;

const
  TABLE_TOLERANCE = 0.5;   // mm

type
  { driver do braco real: ele sabe de onde o movimento parte e em que ordem as
    juntas andam no protocolo em uso }
  TMATableDriver = class(TAIRobotDriver)
  public
    function SequentialJoints: Boolean; virtual; abstract;
    function TableClear(const ATarget: TAIRobotJointValues; out AError: string): Boolean; virtual; abstract;
  end;

{ altura da origem de cada junta e, por ultimo, da ponta da garra }
function PoseHeights(AModel: TAIRobotModel; const APose: TAIRobotJointValues): TAIRobotJointValues;
{ ate onde cada ponto pode descer: a mesa, ou onde ele ja esta se for abaixo dela }
function TableFloors(AModel: TAIRobotModel; const APose: TAIRobotJointValues): TAIRobotJointValues;
function PoseAboveFloors(AModel: TAIRobotModel; const APose, AFloors: TAIRobotJointValues;
  out AError: string): Boolean;
{ falso quando o caminho desce abaixo da mesa; o que ja esta abaixo dela so pode subir }
function JointPathAboveTable(AModel: TAIRobotModel; const AFrom, ATarget: TAIRobotJointValues;
  ASequential: Boolean; out AError: string): Boolean;
{ uma junta vai de APose a ALow, passa por todo o curso ate AHigh e volta: o ensaio
  da calibracao inteiro, conferido antes de comecar }
function SweepAboveTable(AModel: TAIRobotModel; const APose: TAIRobotJointValues; AJoint: Integer;
  ALow, AHigh: Double; out AError: string): Boolean;
{ a mesma conferencia para qualquer driver, com a posicao atual dele. ASimSequential
  so vale no simulador: no braco real quem diz a ordem das juntas e o protocolo }
function DriverPathAboveTable(ADriver: TAIRobotDriver; const ATarget: TAIRobotJointValues;
  ASimSequential: Boolean; out AError: string): Boolean;

implementation

function PoseHeights(AModel: TAIRobotModel; const APose: TAIRobotJointValues): TAIRobotJointValues;
var I: Integer; Frames: TAIRobotPoses;
begin
  Frames := AModel.JointFrames(APose);
  SetLength(Result, Length(Frames));
  for I := 0 to High(Frames) do Result[I] := Frames[I].P.Z;
end;

function TableFloors(AModel: TAIRobotModel; const APose: TAIRobotJointValues): TAIRobotJointValues;
var I: Integer;
begin
  Result := PoseHeights(AModel, APose);
  for I := 0 to High(Result) do Result[I] := Min(0, Result[I]);
end;

function PoseAboveFloors(AModel: TAIRobotModel; const APose, AFloors: TAIRobotJointValues;
  out AError: string): Boolean;
var I: Integer; H: TAIRobotJointValues; What: string; F: TFormatSettings;
begin
  AError := '';
  Result := True;
  H := PoseHeights(AModel, APose);
  for I := 0 to High(H) do
    if IsNan(H[I]) or IsInfinite(H[I]) then
    begin
      AError := 'Posicao invalida: o alvo nao e um numero finito';
      Exit(False);
    end;
  for I := 0 to High(H) do
    if H[I] < AFloors[I] - TABLE_TOLERANCE then
    begin
      F := DefaultFormatSettings; F.DecimalSeparator := '.';
      if I = High(H) then What := 'a garra' else What := 'o braco';
      AError := Format('O movimento passa abaixo da mesa: %s chegaria a Z=%.1f mm', [What, H[I]], F);
      Exit(False);
    end;
end;

function JointPathAboveTable(AModel: TAIRobotModel; const AFrom, ATarget: TAIRobotJointValues;
  ASequential: Boolean; out AError: string): Boolean;
var I, K, Steps: Integer; Floors, Q: TAIRobotJointValues;

  function StepsFor(J: Integer): Integer;
  var D: Double;
  begin
    D := Abs(ATarget[J] - AFrom[J]);
    if AModel.Joints[J].Kind = jkPrismatic then D := D / 5 else D := D / 2;
    Result := Ceil(D);
  end;

begin
  AError := '';
  Result := True;
  { quantidade errada de juntas: quem recusa e a conferencia de limites }
  if (Length(ATarget) <> AModel.JointCount) or (Length(AFrom) <> AModel.JointCount) then Exit;
  for I := 0 to High(AFrom) do
    if IsNan(AFrom[I]) or IsInfinite(AFrom[I]) or IsNan(ATarget[I]) or IsInfinite(ATarget[I]) then
    begin
      AError := 'Posicao invalida: o alvo nao e um numero finito';
      Exit(False);
    end;
  Floors := TableFloors(AModel, AFrom);
  Q := Copy(AFrom);
  if ASequential then
  begin
    for I := 0 to High(AFrom) do
    begin
      Steps := StepsFor(I);
      for K := 1 to Steps do
      begin
        Q[I] := AFrom[I] + (ATarget[I] - AFrom[I]) * K / Steps;
        if not PoseAboveFloors(AModel, Q, Floors, AError) then Exit(False);
      end;
    end;
    Exit;
  end;
  Steps := 0;
  for I := 0 to High(AFrom) do Steps := Max(Steps, StepsFor(I));
  for K := 1 to Steps do
  begin
    for I := 0 to High(AFrom) do Q[I] := AFrom[I] + (ATarget[I] - AFrom[I]) * K / Steps;
    if not PoseAboveFloors(AModel, Q, Floors, AError) then Exit(False);
  end;
end;

function SweepAboveTable(AModel: TAIRobotModel; const APose: TAIRobotJointValues; AJoint: Integer;
  ALow, AHigh: Double; out AError: string): Boolean;
var Low, High: TAIRobotJointValues;
begin
  Low := Copy(APose); Low[AJoint] := ALow;
  High := Copy(APose); High[AJoint] := AHigh;
  Result := JointPathAboveTable(AModel, APose, Low, True, AError) and
    JointPathAboveTable(AModel, Low, High, True, AError) and
    JointPathAboveTable(AModel, High, APose, True, AError);
end;

function DriverPathAboveTable(ADriver: TAIRobotDriver; const ATarget: TAIRobotJointValues;
  ASimSequential: Boolean; out AError: string): Boolean;
begin
  if ADriver is TMATableDriver then
    Result := TMATableDriver(ADriver).TableClear(ATarget, AError)
  else
    Result := JointPathAboveTable(ADriver.Model, ADriver.JointPositions, ATarget, ASimSequential, AError);
end;

end.
