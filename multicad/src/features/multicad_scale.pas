unit multicad_scale;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, SysUtils, Math, fpjson, multicad_types, multicad_feature;

type
  TCadScaleMode = (csmAxes, csmProportional);

  TCadScale = class(TCadFeature)
  public
    TargetBody: string;
    Mode: TCadScaleMode;
    ScaleX, ScaleY, ScaleZ: Double;
    constructor Create; override;
    function IsUniform: Boolean;
    function SetNumParam(const AKey: string; AValue: Double): Boolean; override;
    procedure SaveParams(O: TJSONObject); override;
    procedure LoadParams(O: TJSONObject); override;
    function Validate: string; override;
  end;

implementation

const
  ScaleModeCodes: array[TCadScaleMode] of string = ('axes', 'proportional');

constructor TCadScale.Create;
begin
  inherited Create;
  SetKind(cfScale);
  Mode := csmAxes;
  ScaleX := 1.0;
  ScaleY := 1.0;
  ScaleZ := 1.0;
end;

function TCadScale.IsUniform: Boolean;
begin
  Result := SameValue(ScaleX, ScaleY, 1e-6) and SameValue(ScaleY, ScaleZ, 1e-6);
end;

function TCadScale.SetNumParam(const AKey: string; AValue: Double): Boolean;
begin
  if SameText(AKey, 'scalex') then
  begin
    ScaleX := AValue;
    Exit(True);
  end;
  if SameText(AKey, 'scaley') then
  begin
    ScaleY := AValue;
    Exit(True);
  end;
  if SameText(AKey, 'scalez') then
  begin
    ScaleZ := AValue;
    Exit(True);
  end;
  if SameText(AKey, 'percent') then
  begin
    ScaleX := AValue / 100.0;
    ScaleY := ScaleX;
    ScaleZ := ScaleX;
    Exit(True);
  end;
  Result := False;
end;

procedure TCadScale.SaveParams(O: TJSONObject);
begin
  if TargetBody <> '' then
    O.Add('target_body', TargetBody);
  O.Add('mode', ScaleModeCodes[Mode]);
  O.Add('scale_x', ScaleX);
  O.Add('scale_y', ScaleY);
  O.Add('scale_z', ScaleZ);
end;

procedure TCadScale.LoadParams(O: TJSONObject);
var
  ModeStr: string;
begin
  TargetBody := JStr(O, 'target_body', '');
  ModeStr := JStr(O, 'mode', 'axes');
  if SameText(ModeStr, 'proportional') then
    Mode := csmProportional
  else
    Mode := csmAxes;
  ScaleX := JNum(O, 'scale_x', 1.0);
  ScaleY := JNum(O, 'scale_y', 1.0);
  ScaleZ := JNum(O, 'scale_z', 1.0);
end;

function TCadScale.Validate: string;
begin
  if (ScaleX <= 0.001) or (ScaleY <= 0.001) or (ScaleZ <= 0.001) then
    Exit('Os fatores de escala devem ser maiores que 0,001.');
  if (ScaleX > 1000.0) or (ScaleY > 1000.0) or (ScaleZ > 1000.0) then
    Exit('Fator de escala acima do limite (1000x).');
  Result := '';
end;

initialization
  RegisterCadFeature(cfScale, TCadScale);

end.
