unit multiarm_program;

{ MultiArm - sequencia ensinada (R04).

  Uma sequencia e uma lista de passos tipados: mover as juntas, acionar a garra
  ou esperar. Ela guarda o perfil do robo para onde foi ensinada, de modo que o
  arquivo abre em outra maquina sem depender do catalogo.

  Arquivo .marm (JSON), objeto raiz com:
    format = "MultiArm.Program", schema_version = 1,
    units = length mm, angle deg, time ms,
    name, description, robot_id (ex.: doctor.robo01),
    profile = objeto CHATGPT.RobotProfile,
    steps = lista de objetos com kind e name:
      move (joints: lista de valores, speed: 0..1),
      gripper (value: curso) ou wait (ms: milissegundos).

  Carregar valida o formato inteiro antes de trocar o conteudo: um arquivo
  invalido nao deixa a sequencia pela metade. A validacao de limites usa a
  mesma regra do driver (TAIRobotSafety), antes de qualquer transmissao. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, fpjson, jsonparser, airobot_model, airobot_safety;

const
  MA_PROGRAM_FORMAT = 'MultiArm.Program';
  MA_PROGRAM_VERSION = 1;
  MA_MAX_WAIT_MS = 600000;

type
  TMAStepKind = (mskMove, mskGripper, mskWait);

  TMAStep = record
    Kind: TMAStepKind;
    Name: string;
    Joints: TAIRobotJointValues;
    Speed: Double;       // fracao da velocidade maxima, 0 < v <= 1
    Gripper: Double;     // curso da garra (mm ou graus)
    WaitMs: Integer;
  end;
  TMASteps = array of TMAStep;

  TMAProgram = class
  private
    FSteps: TMASteps;
    FProfile: TAIRobotModel;
    FModified: Boolean;
    function GetStep(I: Integer): TMAStep;
    procedure SetStep(I: Integer; const AValue: TMAStep);
    procedure CheckIndex(I: Integer);
  public
    Name: string;
    Description: string;
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    function Count: Integer;
    function Add(const AStep: TMAStep): Integer;
    procedure Insert(AIndex: Integer; const AStep: TMAStep);
    procedure Delete(AIndex: Integer);
    procedure Move(AFrom, ATo: Integer);
    { troca o robo; os passos ficam (a validacao aponta os incompativeis) }
    procedure SetProfile(AModel: TAIRobotModel);
    function RobotId: string;
    { eixo acrescentado ou retirado do robo (ex.: esteira): ajusta os passos de
      movimento que tinham AOldCount juntas; devolve quantos mudaram }
    function InsertJointValue(AIndex, AOldCount: Integer; AValue: Double): Integer;
    function RemoveJointValue(AIndex, AOldCount: Integer): Integer;
    { erros por passo (lista vazia = pode executar no perfil) }
    function Validate(AModel: TAIRobotModel; AErrors: TStrings): Boolean;
    function ToJSON: string;
    function LoadFromJSON(const AJSON: string; out AError: string): Boolean;
    procedure SaveToFile(const AFileName: string);
    function LoadFromFile(const AFileName: string; out AError: string): Boolean;
    { previa do roteiro em Pascal (o executor de scripts e a tarefa L07) }
    function ToPascalPreview: string;
    property Steps[I: Integer]: TMAStep read GetStep write SetStep; default;
    property Profile: TAIRobotModel read FProfile;
    property Modified: Boolean read FModified write FModified;
  end;

function MoveStep(const AName: string; const AJoints: TAIRobotJointValues; ASpeed: Double): TMAStep;
function GripperStep(const AName: string; AValue: Double): TMAStep;
function WaitStep(const AName: string; AMs: Integer): TMAStep;
function StepSummary(const S: TMAStep): string;
function FmtNum(V: Double): string;

const
  MA_STEP_KIND_IDS: array[TMAStepKind] of string = ('move', 'gripper', 'wait');
  MA_STEP_KIND_TITLES: array[TMAStepKind] of string = ('Mover', 'Garra', 'Esperar');

implementation

var
  FS: TFormatSettings;

function FmtNum(V: Double): string;
begin
  Result := FormatFloat('0.##', V, FS);
end;

function MoveStep(const AName: string; const AJoints: TAIRobotJointValues; ASpeed: Double): TMAStep;
begin
  Result := Default(TMAStep);
  Result.Kind := mskMove; Result.Name := AName;
  Result.Joints := Copy(AJoints); Result.Speed := ASpeed;
end;

function GripperStep(const AName: string; AValue: Double): TMAStep;
begin
  Result := Default(TMAStep);
  Result.Kind := mskGripper; Result.Name := AName; Result.Gripper := AValue; Result.Speed := 1;
end;

function WaitStep(const AName: string; AMs: Integer): TMAStep;
begin
  Result := Default(TMAStep);
  Result.Kind := mskWait; Result.Name := AName; Result.WaitMs := AMs; Result.Speed := 1;
end;

function StepSummary(const S: TMAStep): string;
var I: Integer;
begin
  case S.Kind of
    mskMove:
      begin
        Result := '';
        for I := 0 to High(S.Joints) do
        begin
          if I > 0 then Result := Result + ' ';
          Result := Result + FmtNum(S.Joints[I]);
        end;
        Result := '[' + Result + '] ' + FmtNum(S.Speed * 100) + '%';
      end;
    mskGripper: Result := 'garra ' + FmtNum(S.Gripper);
    mskWait: Result := IntToStr(S.WaitMs) + ' ms';
  end;
end;

{ TMAProgram }

constructor TMAProgram.Create;
begin
  inherited Create;
  FProfile := TAIRobotModel.Create;
  Name := 'Nova sequencia';
end;

destructor TMAProgram.Destroy;
begin
  FProfile.Free;
  inherited Destroy;
end;

procedure TMAProgram.Clear;
begin
  SetLength(FSteps, 0);
  Name := 'Nova sequencia';
  Description := '';
  FModified := False;
end;

procedure TMAProgram.CheckIndex(I: Integer);
begin
  if (I < 0) or (I >= Length(FSteps)) then
    raise Exception.CreateFmt('Passo %d fora da sequencia', [I + 1]);
end;

function TMAProgram.GetStep(I: Integer): TMAStep;
begin
  CheckIndex(I);
  Result := FSteps[I];
  Result.Joints := Copy(FSteps[I].Joints);
end;

procedure TMAProgram.SetStep(I: Integer; const AValue: TMAStep);
begin
  CheckIndex(I);
  FSteps[I] := AValue;
  FSteps[I].Joints := Copy(AValue.Joints);
  FModified := True;
end;

function TMAProgram.Count: Integer;
begin
  Result := Length(FSteps);
end;

function TMAProgram.Add(const AStep: TMAStep): Integer;
begin
  Result := Length(FSteps);
  Insert(Result, AStep);
end;

procedure TMAProgram.Insert(AIndex: Integer; const AStep: TMAStep);
var I: Integer;
begin
  AIndex := EnsureRange(AIndex, 0, Length(FSteps));
  SetLength(FSteps, Length(FSteps) + 1);
  for I := High(FSteps) downto AIndex + 1 do FSteps[I] := FSteps[I - 1];
  FSteps[AIndex] := AStep;
  FSteps[AIndex].Joints := Copy(AStep.Joints);
  FModified := True;
end;

procedure TMAProgram.Delete(AIndex: Integer);
var I: Integer;
begin
  CheckIndex(AIndex);
  for I := AIndex to High(FSteps) - 1 do FSteps[I] := FSteps[I + 1];
  SetLength(FSteps, Length(FSteps) - 1);
  FModified := True;
end;

procedure TMAProgram.Move(AFrom, ATo: Integer);
var S: TMAStep;
begin
  CheckIndex(AFrom);
  ATo := EnsureRange(ATo, 0, High(FSteps));
  if AFrom = ATo then Exit;
  S := FSteps[AFrom];
  Delete(AFrom);
  Insert(ATo, S);
end;

procedure TMAProgram.SetProfile(AModel: TAIRobotModel);
begin
  FProfile.Assign(AModel);
  FModified := True;
end;

function TMAProgram.RobotId: string;
begin
  Result := FProfile.Id;
end;

function TMAProgram.InsertJointValue(AIndex, AOldCount: Integer; AValue: Double): Integer;
var I, K: Integer; J: TAIRobotJointValues;
begin
  Result := 0;
  for I := 0 to High(FSteps) do
    if (FSteps[I].Kind = mskMove) and (Length(FSteps[I].Joints) = AOldCount) then
    begin
      J := FSteps[I].Joints;
      SetLength(FSteps[I].Joints, AOldCount + 1);
      for K := 0 to AOldCount do
        if K < AIndex then FSteps[I].Joints[K] := J[K]
        else if K = AIndex then FSteps[I].Joints[K] := AValue
        else FSteps[I].Joints[K] := J[K - 1];
      Inc(Result);
    end;
  if Result > 0 then FModified := True;
end;

function TMAProgram.RemoveJointValue(AIndex, AOldCount: Integer): Integer;
var I, K: Integer; J: TAIRobotJointValues;
begin
  Result := 0;
  if (AIndex < 0) or (AIndex >= AOldCount) then Exit;
  for I := 0 to High(FSteps) do
    if (FSteps[I].Kind = mskMove) and (Length(FSteps[I].Joints) = AOldCount) then
    begin
      J := FSteps[I].Joints;
      SetLength(FSteps[I].Joints, AOldCount - 1);
      for K := 0 to AOldCount - 2 do
        if K < AIndex then FSteps[I].Joints[K] := J[K] else FSteps[I].Joints[K] := J[K + 1];
      Inc(Result);
    end;
  if Result > 0 then FModified := True;
end;

function TMAProgram.Validate(AModel: TAIRobotModel; AErrors: TStrings): Boolean;
var I: Integer; Msg, Prefix: string; L: TStringList;
begin
  AErrors.Clear;
  if AModel = nil then AModel := FProfile;
  L := TStringList.Create;
  try
    if not AModel.Validate(L) then
      for I := 0 to L.Count - 1 do AErrors.Add('Perfil: ' + L[I]);
  finally L.Free; end;
  for I := 0 to High(FSteps) do
  begin
    Prefix := Format('Passo %d (%s): ', [I + 1, FSteps[I].Name]);
    case FSteps[I].Kind of
      mskMove:
        if Length(FSteps[I].Joints) <> AModel.JointCount then
          AErrors.Add(Prefix + Format('%d juntas gravadas; o robo tem %d', [Length(FSteps[I].Joints), AModel.JointCount]))
        else if not TAIRobotSafety.CheckMoveJoints(AModel, FSteps[I].Joints, FSteps[I].Speed, Msg) then
          AErrors.Add(Prefix + Msg);
      mskGripper:
        if not (rcGripper in AModel.Capabilities) then
          AErrors.Add(Prefix + 'o robo nao tem garra')
        else if not TAIRobotSafety.CheckGripper(AModel, FSteps[I].Gripper, Msg) then
          AErrors.Add(Prefix + Msg);
      mskWait:
        if (FSteps[I].WaitMs < 0) or (FSteps[I].WaitMs > MA_MAX_WAIT_MS) then
          AErrors.Add(Prefix + Format('espera deve ficar entre 0 e %d ms', [MA_MAX_WAIT_MS]));
    end;
  end;
  Result := AErrors.Count = 0;
end;

function TMAProgram.ToJSON: string;
var Root, O: TJSONObject; Arr, J: TJSONArray; I, K: Integer; Prof: TJSONData;
begin
  Root := TJSONObject.Create;
  try
    Root.Add('format', MA_PROGRAM_FORMAT);
    Root.Add('schema_version', MA_PROGRAM_VERSION);
    Root.Add('units', TJSONObject.Create(['length', 'mm', 'angle', 'deg', 'time', 'ms']));
    Root.Add('name', Name);
    Root.Add('description', Description);
    Root.Add('robot_id', FProfile.Id);
    Prof := GetJSON(FProfile.ToJSON);
    Root.Add('profile', Prof);
    Arr := TJSONArray.Create;
    Root.Add('steps', Arr);
    for I := 0 to High(FSteps) do
    begin
      O := TJSONObject.Create;
      O.Add('kind', MA_STEP_KIND_IDS[FSteps[I].Kind]);
      O.Add('name', FSteps[I].Name);
      case FSteps[I].Kind of
        mskMove:
          begin
            J := TJSONArray.Create;
            for K := 0 to High(FSteps[I].Joints) do J.Add(FSteps[I].Joints[K]);
            O.Add('joints', J);
            O.Add('speed', FSteps[I].Speed);
          end;
        mskGripper: O.Add('value', FSteps[I].Gripper);
        mskWait: O.Add('ms', FSteps[I].WaitMs);
      end;
      Arr.Add(O);
    end;
    Result := Root.FormatJSON;
  finally Root.Free; end;
end;

function TMAProgram.LoadFromJSON(const AJSON: string; out AError: string): Boolean;
var
  D, P: TJSONData; Root, O: TJSONObject; Arr, J: TJSONArray;
  NewSteps: TMASteps; NewProfile: TAIRobotModel; I, K: Integer; KindId, Err: string;
  Kind: TMAStepKind; Found: Boolean;
begin
  Result := False; AError := '';
  NewSteps := nil;
  try
    D := GetJSON(AJSON);
  except on E: Exception do begin AError := 'JSON invalido: ' + E.Message; Exit; end; end;
  NewProfile := TAIRobotModel.Create;
  try
    try
      if not (D is TJSONObject) then begin AError := 'O arquivo nao e uma sequencia do MultiArm'; Exit; end;
      Root := TJSONObject(D);
      if Root.Get('format', '') <> MA_PROGRAM_FORMAT then
      begin AError := 'Formato desconhecido (esperado ' + MA_PROGRAM_FORMAT + ')'; Exit; end;
      if Root.Get('schema_version', 0) <> MA_PROGRAM_VERSION then
      begin
        AError := Format('Versao %d do arquivo nao suportada (esta versao le a %d)',
          [Root.Get('schema_version', 0), MA_PROGRAM_VERSION]);
        Exit;
      end;
      P := Root.Find('profile');
      if not (P is TJSONObject) then begin AError := 'Sequencia sem perfil do robo'; Exit; end;
      if not NewProfile.LoadFromJSON(P.AsJSON, Err) then begin AError := 'Perfil do robo: ' + Err; Exit; end;
      Arr := Root.Get('steps', TJSONArray(nil));
      if Arr = nil then begin AError := 'Sequencia sem lista de passos'; Exit; end;
      SetLength(NewSteps, Arr.Count);
      for I := 0 to Arr.Count - 1 do
      begin
        if not (Arr.Items[I] is TJSONObject) then begin AError := Format('Passo %d invalido', [I + 1]); Exit; end;
        O := TJSONObject(Arr.Items[I]);
        KindId := O.Get('kind', '');
        Found := False;
        for Kind := Low(TMAStepKind) to High(TMAStepKind) do
          if MA_STEP_KIND_IDS[Kind] = KindId then begin Found := True; Break; end;
        if not Found then begin AError := Format('Passo %d: tipo "%s" desconhecido', [I + 1, KindId]); Exit; end;
        NewSteps[I] := Default(TMAStep);
        NewSteps[I].Kind := Kind;
        NewSteps[I].Name := O.Get('name', '');
        NewSteps[I].Speed := 1;
        case Kind of
          mskMove:
            begin
              J := O.Get('joints', TJSONArray(nil));
              if J = nil then begin AError := Format('Passo %d: sem juntas', [I + 1]); Exit; end;
              SetLength(NewSteps[I].Joints, J.Count);
              for K := 0 to J.Count - 1 do
              begin
                if not (J.Items[K].JSONType = jtNumber) then
                begin AError := Format('Passo %d: junta %d nao numerica', [I + 1, K + 1]); Exit; end;
                NewSteps[I].Joints[K] := J.Items[K].AsFloat;
              end;
              NewSteps[I].Speed := O.Get('speed', 0.5);
            end;
          mskGripper: NewSteps[I].Gripper := O.Get('value', 0.0);
          mskWait: NewSteps[I].WaitMs := O.Get('ms', 0);
        end;
      end;
      { tudo valido: publica }
      FProfile.Assign(NewProfile);
      FSteps := NewSteps;
      Name := Root.Get('name', 'Sequencia');
      Description := Root.Get('description', '');
      FModified := False;
      Result := True;
    except on E: Exception do AError := 'Arquivo invalido: ' + E.Message; end;
  finally
    NewProfile.Free;
    D.Free;
  end;
end;

procedure TMAProgram.SaveToFile(const AFileName: string);
var S: TStringList;
begin
  S := TStringList.Create;
  try
    S.Text := ToJSON;
    S.SaveToFile(AFileName);
  finally S.Free; end;
  FModified := False;
end;

function TMAProgram.LoadFromFile(const AFileName: string; out AError: string): Boolean;
var S: TStringList;
begin
  Result := False;
  if not FileExists(AFileName) then begin AError := 'Arquivo nao encontrado: ' + AFileName; Exit; end;
  S := TStringList.Create;
  try
    try
      S.LoadFromFile(AFileName);
    except on E: Exception do begin AError := E.Message; Exit; end; end;
    Result := LoadFromJSON(S.Text, AError);
  finally S.Free; end;
end;

function TMAProgram.ToPascalPreview: string;
var L: TStringList; I, K: Integer; S, V: string;
begin
  L := TStringList.Create;
  try
    L.Add('{ Previa gerada pelo MultiArm a partir da sequencia ensinada.');
    L.Add('  Somente leitura: o executor de scripts Pascal e a tarefa L07. }');
    L.Add('program ' + StringReplace(Trim(Name), ' ', '_', [rfReplaceAll]) + ';');
    L.Add('{ robo: ' + FProfile.Id + ' }');
    L.Add('begin');
    for I := 0 to High(FSteps) do
    begin
      case FSteps[I].Kind of
        mskMove:
          begin
            V := '';
            for K := 0 to High(FSteps[I].Joints) do
            begin
              if K > 0 then V := V + ', ';
              V := V + FmtNum(FSteps[I].Joints[K]);
            end;
            S := Format('  MoveJoints([%s], %s);', [V, FormatFloat('0.00', FSteps[I].Speed, FS)]);
          end;
        mskGripper: S := Format('  SetGripper(%s);', [FmtNum(FSteps[I].Gripper)]);
        mskWait: S := Format('  Wait(%d);', [FSteps[I].WaitMs]);
      end;
      if FSteps[I].Name <> '' then S := S + ' // ' + FSteps[I].Name;
      L.Add(S);
    end;
    L.Add('end.');
    Result := L.Text;
  finally L.Free; end;
end;

initialization
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
end.
