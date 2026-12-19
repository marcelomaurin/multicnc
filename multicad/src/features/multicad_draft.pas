unit multicad_draft;

{ MultiCAD - Inclinacao (angulo de saida), como no SolidWorks: as faces
  escolhidas giram em torno da linha onde encontram o plano neutro, com o
  angulo dado, para a peca sair do molde. Precisa do OpenCascade
  (BRepOffsetAPI_DraftAngle, funcao mcad_draft da ponte).

  Parametros no .mcad:
    "angle"    graus (0 < angulo < 45)
    "neutral"  face plana usada como plano neutro ("face:<nome>")
    "faces"    faces inclinadas ("face:<nome>")
    "reverse"  inverte a direcao de saida (normal do plano neutro) }

{$mode objfpc}{$H+}

interface

uses Classes, SysUtils, fpjson, multicad_types, multicad_feature, multicad_refgeom;

type
  TCadDraft = class(TCadFeature)
  public
    Angle: Double;
    Neutral: string;
    Faces: TCadStrArray;
    Reverse: Boolean;
    constructor Create; override;
    procedure SaveParams(O: TJSONObject); override;
    procedure LoadParams(O: TJSONObject); override;
    function Validate: string; override;
    function SetNumParam(const AKey: string; AValue: Double): Boolean; override;
  end;

{ nome da face sem o prefixo "face:" }
function CadFaceRefName(const ARef: string): string;

implementation

function CadFaceRefName(const ARef: string): string;
begin
  Result := ARef;
  if Copy(Result, 1, 5) = 'face:' then
    Result := Copy(Result, 6, MaxInt);
end;

constructor TCadDraft.Create;
begin
  inherited Create;
  SetKind(cfDraft);
  Angle := 3;
end;

procedure TCadDraft.SaveParams(O: TJSONObject);
begin
  O.Add('angle', Angle);
  O.Add('neutral', Neutral);
  SaveStrArray(O, 'faces', Faces);
  if Reverse then
    O.Add('reverse', True);
end;

procedure TCadDraft.LoadParams(O: TJSONObject);
begin
  Angle := JNum(O, 'angle', 3);
  Neutral := JStr(O, 'neutral', '');
  Faces := LoadStrArray(O, 'faces');
  Reverse := JBool(O, 'reverse', False);
end;

function TCadDraft.Validate: string;
begin
  Result := '';
  if (Angle <= 0) or (Angle >= 45) then
    Result := 'O ângulo de saída deve ficar entre 0 e 45 graus'
  else if Trim(Neutral) = '' then
    Result := 'Escolha o plano neutro (uma face plana)'
  else if Length(Faces) = 0 then
    Result := 'Escolha as faces a inclinar';
end;

function TCadDraft.SetNumParam(const AKey: string; AValue: Double): Boolean;
begin
  Result := True;
  if AKey = 'angle' then
    Angle := AValue
  else
    Result := inherited SetNumParam(AKey, AValue);
end;

initialization
  RegisterCadFeature(cfDraft, TCadDraft);

end.
