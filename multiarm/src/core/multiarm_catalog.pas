unit multiarm_catalog;

{ MultiArm - catalogo de robos (R02, R03, E09).

  Cada entrada indica ate onde o equipamento chegou (estagio): descricao,
  driver, testado, simulacao ou hardware. O estagio informa o que existe;
  nao e uma promessa de suporte. Os perfis sao TAIRobotModel da biblioteca
  CHATGPT (airobot_model), no formato CHATGPT.RobotProfile.

  Convencao: mm e graus; Z para cima; cada junta gira/desliza a partir do
  zero mecanico. Nos servos do Doctor o valor da junta e relativo ao centro
  do servo (servo = 90 + valor); a conversao para o protocolo fica no driver
  Doctor (tarefa L03), nao aqui.

  A geometria do Doctor e provisoria ate o inventario do projeto mecanico
  (tarefa D02). Os perfis genericos sao didaticos, para ensinar e simular.

  Esteira: eixo linear opcional sob o braco (o carro do modulo de transporte
  do Doctor). Nem todo braco tem: no catalogo ela vem ligada so no Doctor e
  pode ser acrescentada ou retirada de qualquer perfil. Vira a primeira junta
  (prismatica, ao longo de Y, 0..curso, centrada na bancada), de modo que
  driver, validacao, ensino e sequencia a tratam como mais um eixo. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, airobot_model;

type
  TMAStage = (masDescription, masDriver, masTested, masSimulation, masHardware);

  TMACatalogEntry = record
    Id: string;
    Title: string;
    Kind: TAIRobotKind;
    Stage: TMAStage;
    Notes: string;
    { False: so descricao, sem perfil cinematico serial (ex.: delta) }
    HasProfile: Boolean;
    { esteira ligada por padrao e seu curso (mm) }
    TrackDefault: Boolean;
    TrackLength: Double;
  end;

const
  MA_STAGE_NAMES: array[TMAStage] of string =
    ('somente descricao', 'driver escrito', 'driver testado', 'simulacao', 'hardware ensaiado');
  MA_KIND_TITLES: array[TAIRobotKind] of string =
    ('Articulado', 'SCARA', 'Cartesiano', 'Cilindrico', 'Polar', 'Paralelo / delta');

function CatalogCount: Integer;
function CatalogEntry(AIndex: Integer): TMACatalogEntry;
function CatalogIndexOf(const AId: string): Integer;
{ preenche AModel com o perfil da entrada; False se a entrada nao tem perfil }
function BuildCatalogModel(AIndex: Integer; AModel: TAIRobotModel): Boolean;
function CapabilitiesText(ACaps: TAIRobotCapabilities): string;

const
  MA_TRACK_JOINT = 'Esteira';
  MA_TRACK_DEFAULT_LENGTH = 500;
  { curso medido da esteira do Doctor (21/12/2026) }
  MA_DOCTOR_TRACK_LENGTH = 450;

{ True quando a primeira junta e a esteira }
function HasTrack(AModel: TAIRobotModel): Boolean;
function TrackLength(AModel: TAIRobotModel): Double;
{ acrescenta (ou troca o curso de) a esteira como primeira junta }
procedure AddTrack(AModel: TAIRobotModel; ALength: Double);
procedure RemoveTrack(AModel: TAIRobotModel);

implementation

const
  ENTRY_COUNT = 5;
  TRACK_SPEED = 100; // mm/s, provisorio ate D02

function Entry(const AId, ATitle: string; AKind: TAIRobotKind; AStage: TMAStage;
  const ANotes: string; AHasProfile: Boolean): TMACatalogEntry;
begin
  Result.Id := AId; Result.Title := ATitle; Result.Kind := AKind; Result.Stage := AStage;
  Result.Notes := ANotes; Result.HasProfile := AHasProfile;
  Result.TrackDefault := False; Result.TrackLength := MA_TRACK_DEFAULT_LENGTH;
end;

function CatalogCount: Integer;
begin
  Result := ENTRY_COUNT;
end;

function CatalogEntry(AIndex: Integer): TMACatalogEntry;
begin
  case AIndex of
    0:
      begin
        Result := Entry('doctor.robo01', 'Doctor - braco de 3 servos com pinca', rkArticulated, masDriver,
          'Doctor com o firmware de transporte (Transporte_firmware.ino): servos 1 a 3 do braco ' +
          '(MOVESERVO=eixo,angulo, 0 a 180 graus, 90 = centro) e a pinca no servo 4 (50 aberta, ' +
          '120 fechada). A esteira vem ligada, com 450 mm de curso medido. Driver serial Doctor ' +
          'na etapa Conexao; a geometria (comprimentos) ainda e provisoria (tarefa D02).', True);
        Result.TrackDefault := True;
        Result.TrackLength := MA_DOCTOR_TRACK_LENGTH;
      end;
    1: Result := Entry('generic.articulated6', 'Articulado de 6 eixos (didatico)', rkArticulated, masSimulation,
         'Perfil generico para ensinar e simular. Nao corresponde a um fabricante. ' +
         'Os drivers UR, ABB, KUKA, FANUC, Yaskawa, Dobot e UFACTORY sao as tarefas E02 a E08.', True);
    2: Result := Entry('generic.scara4', 'SCARA de 4 eixos (didatico)', rkSCARA, masSimulation,
         'Dois bracos horizontais, eixo vertical prismatico e giro da ferramenta.', True);
    3: Result := Entry('generic.cartesian3', 'Cartesiano XYZ (didatico)', rkCartesian, masSimulation,
         'Portico de tres eixos lineares com pinca.', True);
    4: Result := Entry('generic.delta3', 'Paralelo / delta de 3 bracos', rkDelta, masDescription,
         'Cadeia fechada: o modelo serial de juntas nao representa o delta. Fica no ' +
         'catalogo como descricao ate existir cinematica propria (tarefa L05).', False);
  else
    raise Exception.CreateFmt('Entrada %d fora do catalogo', [AIndex]);
  end;
end;

function CatalogIndexOf(const AId: string): Integer;
var I: Integer;
begin
  for I := 0 to CatalogCount - 1 do
    if SameText(CatalogEntry(I).Id, AId) then Exit(I);
  Result := -1;
end;

procedure Common(M: TAIRobotModel; const E: TMACatalogEntry; const AMaker, AName: string);
begin
  M.Clear;
  M.Id := E.Id;
  M.Manufacturer := AMaker;
  M.ModelName := AName;
  M.Description := E.Notes;
  M.Kind := E.Kind;
  M.AllowedMode := ramSimulationOnly;
  M.Communication.Protocol := 'fake';
  M.Communication.Transport := 'none';
end;

procedure Gripper(M: TAIRobotModel; const AKind: string; AMin, AMax: Double);
begin
  M.Gripper.Present := True;
  M.Gripper.Kind := AKind;
  M.Gripper.MinValue := AMin;
  M.Gripper.MaxValue := AMax;
end;

function BuildCatalogModel(AIndex: Integer; AModel: TAIRobotModel): Boolean;
var E: TMACatalogEntry;
begin
  E := CatalogEntry(AIndex);
  Result := E.HasProfile;
  if not Result then Exit;
  case AIndex of
    0:
      begin
        Common(AModel, E, 'Maurinsoft / Doctor', 'Robo01');
        { servos 0..180 com centro em 90: juntas -90..90 a partir do centro }
        AModel.AddJoint('Base', jkRevolute, Vec3(0, 0, 1), Vec3(0, 0, 70), -90, 90, 0, 60);
        AModel.AddJoint('Ombro', jkRevolute, Vec3(0, -1, 0), Vec3(0, 0, 0), -90, 90, 60, 60);
        AModel.AddJoint('Cotovelo', jkRevolute, Vec3(0, -1, 0), Vec3(105, 0, 0), -90, 90, -90, 60);
        { o firmware de transporte tem 3 servos de braco; o servo 4 e a pinca }
        AModel.TcpOffset := Vec3(155, 0, 0);
        Gripper(AModel, 'pinca', 0, 30);
        AModel.AllowedMode := ramPhysicalAllowed;
        AModel.Capabilities := [rcJointMove, rcGripper, rcSpeedControl, rcPause, rcStop, rcTelemetry, rcTeachMode];
        AModel.Communication.Protocol := 'doctor';
        AModel.Communication.Transport := 'serial';
        AModel.Communication.BaudRate := 9600;
        AModel.Communication.ProtocolVersion := 'Transporte_firmware 0.10 (MOVESERVO=eixo,angulo)';
      end;
    1:
      begin
        Common(AModel, E, 'Generico', 'Articulado 6R');
        AModel.AddJoint('J1 Base', jkRevolute, Vec3(0, 0, 1), Vec3(0, 0, 160), -170, 170, 0, 120);
        AModel.AddJoint('J2 Ombro', jkRevolute, Vec3(0, -1, 0), Vec3(0, 0, 0), -90, 135, 70, 90);
        AModel.AddJoint('J3 Cotovelo', jkRevolute, Vec3(0, -1, 0), Vec3(280, 0, 0), -160, 150, -110, 120);
        AModel.AddJoint('J4 Antebraco', jkRevolute, Vec3(1, 0, 0), Vec3(60, 0, 0), -180, 180, 0, 180);
        AModel.AddJoint('J5 Punho', jkRevolute, Vec3(0, -1, 0), Vec3(240, 0, 0), -120, 120, -50, 180);
        AModel.AddJoint('J6 Flange', jkRevolute, Vec3(1, 0, 0), Vec3(0, 0, 0), -180, 180, 0, 240);
        AModel.TcpOffset := Vec3(80, 0, 0);
        Gripper(AModel, 'garra paralela', 0, 60);
        AModel.Capabilities := [rcJointMove, rcGripper, rcSpeedControl, rcPause, rcStop, rcTelemetry, rcTeachMode];
      end;
    2:
      begin
        Common(AModel, E, 'Generico', 'SCARA 4 eixos');
        AModel.AddJoint('J1 Braco', jkRevolute, Vec3(0, 0, 1), Vec3(0, 0, 220), -130, 130, 0, 180);
        AModel.AddJoint('J2 Antebraco', jkRevolute, Vec3(0, 0, 1), Vec3(225, 0, 0), -145, 145, 45, 180);
        AModel.AddJoint('J3 Vertical', jkPrismatic, Vec3(0, 0, -1), Vec3(175, 0, 0), 0, 150, 40, 200);
        AModel.AddJoint('J4 Giro', jkRevolute, Vec3(0, 0, 1), Vec3(0, 0, 0), -180, 180, 0, 360);
        AModel.TcpOffset := Vec3(0, 0, -50);
        Gripper(AModel, 'pinca', 0, 40);
        AModel.Capabilities := [rcJointMove, rcGripper, rcSpeedControl, rcPause, rcStop, rcTelemetry, rcTeachMode];
      end;
    3:
      begin
        Common(AModel, E, 'Generico', 'Portico XYZ');
        AModel.AddJoint('X', jkPrismatic, Vec3(1, 0, 0), Vec3(-200, -150, 0), 0, 400, 200, 150);
        AModel.AddJoint('Y', jkPrismatic, Vec3(0, 1, 0), Vec3(0, 0, 0), 0, 300, 150, 150);
        AModel.AddJoint('Z', jkPrismatic, Vec3(0, 0, -1), Vec3(0, 0, 300), 0, 200, 60, 100);
        AModel.TcpOffset := Vec3(0, 0, -40);
        Gripper(AModel, 'pinca', 0, 40);
        AModel.Capabilities := [rcJointMove, rcGripper, rcSpeedControl, rcPause, rcStop, rcTelemetry, rcTeachMode];
      end;
  end;
  if E.TrackDefault then AddTrack(AModel, E.TrackLength);
end;

function HasTrack(AModel: TAIRobotModel): Boolean;
begin
  Result := (AModel <> nil) and (AModel.JointCount > 0) and (AModel.Joints[0].Kind = jkPrismatic) and
    SameText(AModel.Joints[0].Name, MA_TRACK_JOINT);
end;

function TrackLength(AModel: TAIRobotModel): Double;
begin
  if HasTrack(AModel) then Result := AModel.Joints[0].MaxValue - AModel.Joints[0].MinValue
  else Result := 0;
end;

procedure SetJointList(AModel: TAIRobotModel; const ADefs: TAIRobotJointDefs);
var T: TAIRobotModel; I: Integer;
begin
  T := TAIRobotModel.Create;
  try
    T.Id := AModel.Id; T.Manufacturer := AModel.Manufacturer; T.ModelName := AModel.ModelName;
    T.Description := AModel.Description; T.Kind := AModel.Kind; T.Collaborative := AModel.Collaborative;
    T.BaseOffset := AModel.BaseOffset; T.BaseYawDeg := AModel.BaseYawDeg; T.TcpOffset := AModel.TcpOffset;
    T.Gripper := AModel.Gripper; T.Communication := AModel.Communication;
    T.Capabilities := AModel.Capabilities; T.AllowedMode := AModel.AllowedMode;
    for I := 0 to High(ADefs) do
      T.AddJoint(ADefs[I].Name, ADefs[I].Kind, ADefs[I].Axis, ADefs[I].Offset, ADefs[I].MinValue,
        ADefs[I].MaxValue, ADefs[I].HomeValue, ADefs[I].MaxVelocity, ADefs[I].MaxAcceleration);
    AModel.Assign(T);
  finally T.Free; end;
end;

procedure RemoveTrack(AModel: TAIRobotModel);
var D: TAIRobotJointDefs; I: Integer;
begin
  if not HasTrack(AModel) then Exit;
  SetLength(D, AModel.JointCount - 1);
  for I := 1 to AModel.JointCount - 1 do D[I - 1] := AModel.Joints[I];
  SetJointList(AModel, D);
end;

procedure AddTrack(AModel: TAIRobotModel; ALength: Double);
var D: TAIRobotJointDefs; I, Start: Integer;
begin
  if not (ALength > 0) then raise Exception.Create('Curso da esteira deve ser maior que zero');
  if HasTrack(AModel) then Start := 1 else Start := 0;
  SetLength(D, AModel.JointCount - Start + 1);
  D[0] := Default(TAIRobotJointDef);
  D[0].Name := MA_TRACK_JOINT;
  D[0].Kind := jkPrismatic;
  D[0].Axis := Vec3(0, 1, 0);
  D[0].Offset := Vec3(0, -ALength / 2, 0);   // curso centrado na bancada
  D[0].MinValue := 0;
  D[0].MaxValue := ALength;
  D[0].HomeValue := ALength / 2;
  D[0].MaxVelocity := TRACK_SPEED;
  for I := Start to AModel.JointCount - 1 do D[I - Start + 1] := AModel.Joints[I];
  SetJointList(AModel, D);
end;

function CapabilitiesText(ACaps: TAIRobotCapabilities): string;
const
  TITLES: array[TAIRobotCapability] of string = ('juntas', 'cartesiano', 'garra', 'E/S digital',
    'posicao medida', 'velocidade', 'pausa', 'parada', 'telemetria', 'ensino');
var C: TAIRobotCapability;
begin
  Result := '';
  for C := Low(TAIRobotCapability) to High(TAIRobotCapability) do
    if C in ACaps then
    begin
      if Result <> '' then Result := Result + ', ';
      Result := Result + TITLES[C];
    end;
  if Result = '' then Result := 'nenhuma';
end;

end.
