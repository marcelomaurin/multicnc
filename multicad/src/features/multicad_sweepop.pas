unit multicad_sweepop;

{ MultiCAD - Ressalto/Base varrido e Corte varrido (como no SolidWorks).

  Um perfil fechado percorre um caminho aberto (linhas e arcos de outro
  esboco). O perfil pode vir de um esboco (regioes, com ilhas = tubo) ou ser
  "Perfil circular": so o diametro (e o diametro interno para um tubo),
  posto no inicio do caminho, perpendicular a ele.

  Parametros no .mcad:
    "sketch"   esboco do perfil (0 com perfil circular)
    "path"     esboco do caminho
    "circular" true = perfil circular; "diameter", "inner_diameter"
    "contours" regioes do perfil (vazio = todas)
    "merge" (ressalto) / "flip_side" (corte) }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpjson, multicad_types, multicad_feature, multicad_refgeom;

type
  TCadSweep = class(TCadFeature)
  public
    SketchId: Integer;       { perfil }
    PathSketchId: Integer;   { caminho }
    Circular: Boolean;
    Diameter: Double;
    InnerDiameter: Double;   { 0 = macico }
    Contours: TCadStrArray;
    Merge: Boolean;
    FlipSide: Boolean;
    constructor Create; override;
    function IsCut: Boolean;
    procedure SaveParams(O: TJSONObject); override;
    procedure LoadParams(O: TJSONObject); override;
    function Validate: string; override;
    function Dependencies: TCadIdArray; override;
    function SetNumParam(const AKey: string; AValue: Double): Boolean; override;
  end;

  TCadSweepCut = class(TCadSweep)
  public
    constructor Create; override;
  end;

implementation

constructor TCadSweep.Create;
begin
  inherited Create;
  SetKind(cfSweep);
  Diameter := 10;
  InnerDiameter := 0;
  Merge := True;
end;

function TCadSweep.IsCut: Boolean;
begin
  Result := Kind = cfSweepCut;
end;

procedure TCadSweep.SaveParams(O: TJSONObject);
begin
  O.Add('sketch', SketchId);
  O.Add('path', PathSketchId);
  O.Add('circular', Circular);
  if Circular then
  begin
    O.Add('diameter', Diameter);
    O.Add('inner_diameter', InnerDiameter);
  end;
  if Length(Contours) > 0 then
    SaveStrArray(O, 'contours', Contours);
  if IsCut then
    O.Add('flip_side', FlipSide)
  else
    O.Add('merge', Merge);
end;

procedure TCadSweep.LoadParams(O: TJSONObject);
begin
  SketchId := JInt(O, 'sketch', 0);
  PathSketchId := JInt(O, 'path', 0);
  Circular := JBool(O, 'circular', False);
  Diameter := JNum(O, 'diameter', 10);
  InnerDiameter := JNum(O, 'inner_diameter', 0);
  Contours := LoadStrArray(O, 'contours');
  Merge := JBool(O, 'merge', True);
  FlipSide := JBool(O, 'flip_side', False);
end;

function TCadSweep.Validate: string;
begin
  Result := '';
  if PathSketchId <= 0 then
    Exit('Escolha o caminho da varredura (um esboço com linhas e arcos)');
  if Circular then
  begin
    if Diameter <= CAD_TOL then
      Exit('O diâmetro do perfil deve ser maior que zero');
    if InnerDiameter < 0 then
      Exit('O diâmetro interno não pode ser negativo');
    if InnerDiameter >= Diameter - CAD_TOL then
      Exit('O diâmetro interno deve ser menor que o diâmetro');
  end
  else
  begin
    if SketchId <= 0 then
      Exit('Escolha o perfil da varredura (um esboço fechado) ou use "Perfil circular"');
    if SketchId = PathSketchId then
      Exit('O perfil e o caminho precisam estar em esboços diferentes');
  end;
end;

function TCadSweep.Dependencies: TCadIdArray;
begin
  Result := nil;
  if (SketchId > 0) and not Circular then
  begin
    SetLength(Result, 1);
    Result[0] := SketchId;
  end;
  if PathSketchId > 0 then
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := PathSketchId;
  end;
end;

function TCadSweep.SetNumParam(const AKey: string; AValue: Double): Boolean;
begin
  Result := True;
  if AKey = 'diameter' then
    Diameter := AValue
  else if AKey = 'inner_diameter' then
    InnerDiameter := AValue
  else
    Result := inherited SetNumParam(AKey, AValue);
end;

constructor TCadSweepCut.Create;
begin
  inherited Create;
  SetKind(cfSweepCut);
end;

initialization
  RegisterCadFeature(cfSweep, TCadSweep);
  RegisterCadFeature(cfSweepCut, TCadSweepCut);

end.
