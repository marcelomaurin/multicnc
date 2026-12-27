unit multicad_sheet;

{ MultiCAD - Modelo de folha de desenho 2D (ISO 5457 / ISO 5455).
  Guardado no .mcad junto com a peca: a geometria nao e salva, sai sempre
  da malha atual da peca ao abrir ou reconstruir. }

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, SysUtils, Math, fpjson;

type
  TCadSheetSize = (ssA4, ssA3, ssA2, ssA1, ssA0);
  TCadSheetOrient = (soLandscape, soPortrait);
  TCadDiedro = (drFirst, drThird);
  TCadDrawViewKind = (dvkFront, dvkTop, dvkLeft, dvkRight, dvkBottom, dvkBack, dvkIso);
  TCadViewStyle = (vsLines, vsShaded);

  TCadSheetView = class
  public
    Id: Integer;
    Kind: TCadDrawViewKind;
    X, Y: Double;               { centro da vista na folha (mm) }
    Scale: Double;              { <= 0 significa usar a escala da folha }
    ShowHidden: Boolean;
    Style: TCadViewStyle;
    AlignToId: Integer;         { > 0: alinhada a vista pai (ex: Frontal) }
    FaceId: Integer;            { > 0 se depender de face especifica }
    FaceLost: Boolean;          { aviso quando a face de origem sumiu }
    constructor Create;
    procedure Assign(ASource: TCadSheetView);
    function ToJSON: TJSONObject;
    procedure LoadJSON(AObj: TJSONObject);
  end;

  TCadTitleBlock = record
    Title: string;
    Material: string;
    Author: string;
    GeneralTol: string;
    ScaleNote: string;
  end;

  TCadSheetSection = class
  public
    Id: Integer;
    ParentViewId: Integer;
    Name: string;               { A, B, ... }
    X1, Y1, X2, Y2: Double;     { em mm no espaco da vista pai (antes da escala) }
    FlipSide: Boolean;
    NoHatch: Boolean;
    TargetX, TargetY: Double;   { centro da vista de corte na folha (mm) }
    Scale: Double;              { <= 0 = mesma escala da folha }
    constructor Create;
    procedure Assign(ASource: TCadSheetSection);
    function ToJSON: TJSONObject;
    procedure LoadJSON(AObj: TJSONObject);
  end;

  TCadSheetDetail = class
  public
    Id: Integer;
    ParentViewId: Integer;
    Name: string;               { B, C, ... }
    CenterX, CenterY: Double;   { em mm no espaco da vista pai }
    Radius: Double;
    Scale: Double;              { ex: 2.0 = 2:1 }
    TargetX, TargetY: Double;   { centro do detalhe na folha (mm) }
    constructor Create;
    procedure Assign(ASource: TCadSheetDetail);
    function ToJSON: TJSONObject;
    procedure LoadJSON(AObj: TJSONObject);
  end;

  TCadTolKind = (tkNone, tkPlusMinus, tkLimits, tkFit);
  TCadGeomTolKind = (gtkNone, gtkFlatness, gtkPerp, gtkParallel, gtkPosition, gtkConcentric);
  TCadSheetDimKind = (sdkLinearH, sdkLinearV, sdkAligned, sdkDiameter, sdkRadius);

  TCadSheetDim = class
  public
    Id: Integer;
    ViewId: Integer;
    DimKind: TCadSheetDimKind;
    X1, Y1, X2, Y2: Double;     { pontos medidos no espaco da vista (mm) }
    OffsetMM: Double;           { afastamento da linha de cota na folha (mm) }
    TextX, TextY: Double;       { deslocamento manual do texto (mm) }
    Value: Double;
    Count: Integer;             { ex: 2 para '2x O6' }
    FeatureId: Integer;         { > 0: veio da peca }
    ParamName: string;          { ex: 'D1@Esboco1' ou 'depth' }
    RefLost: Boolean;
    TolKind: TCadTolKind;
    TolPlus, TolMinus: Double;
    FitCode: string;            { ex: 'H7', 'g6' }
    ShowLimits: Boolean;
    Prefix, Note: string;
    constructor Create;
    procedure Assign(ASource: TCadSheetDim);
    function FormatLabel: string;
    function ToJSON: TJSONObject;
    procedure LoadJSON(AObj: TJSONObject);
  end;

  TCadSheetGeomTol = class
  public
    Id: Integer;
    ViewId: Integer;
    Kind: TCadGeomTolKind;
    Value: Double;
    DatumA, DatumB, DatumC: string;
    X, Y: Double;               { posicao no espaco da vista }
    constructor Create;
    function ToJSON: TJSONObject;
    procedure LoadJSON(AObj: TJSONObject);
  end;

  TCadSheetFinish = class
  public
    Id: Integer;
    ViewId: Integer;
    Ra: Double;
    X, Y: Double;               { posicao no espaco da vista }
    constructor Create;
    function ToJSON: TJSONObject;
    procedure LoadJSON(AObj: TJSONObject);
  end;

  TCadSheet = class
  private
    FViews: TFPList;
    FSections: TFPList;
    FDetails: TFPList;
    FDims: TFPList;
    FGeomTols: TFPList;
    FFinishes: TFPList;
    FNextViewId: Integer;
  public
    Name: string;
    Size: TCadSheetSize;
    Orient: TCadSheetOrient;
    Diedro: TCadDiedro;
    Scale: Double;              { 1 = 1:1; 0.5 = 1:2; 2 = 2:1 }
    AutoScale: Boolean;
    TitleBlock: TCadTitleBlock;
    constructor Create;
    destructor Destroy; override;
    procedure ClearViews;
    procedure Assign(ASource: TCadSheet);
    function ViewCount: Integer;
    function View(AIndex: Integer): TCadSheetView;
    function FindViewById(AId: Integer): TCadSheetView;
    function AddView(AKind: TCadDrawViewKind; AX, AY: Double;
      AAlignToId: Integer = 0): TCadSheetView;
    function RemoveView(AId: Integer): Boolean;
    function SectionCount: Integer;
    function Section(AIndex: Integer): TCadSheetSection;
    function FindSectionById(AId: Integer): TCadSheetSection;
    function AddSection(AParentViewId: Integer; const AName: string;
      AX1, AY1, AX2, AY2, ATargetX, ATargetY: Double): TCadSheetSection;
    function RemoveSection(AId: Integer): Boolean;
    function DetailCount: Integer;
    function Detail(AIndex: Integer): TCadSheetDetail;
    function FindDetailById(AId: Integer): TCadSheetDetail;
    function AddDetail(AParentViewId: Integer; const AName: string;
      ACenterX, ACenterY, ARadius, AScale, ATargetX, ATargetY: Double): TCadSheetDetail;
    function RemoveDetail(AId: Integer): Boolean;
    function DimCount: Integer;
    function Dim(AIndex: Integer): TCadSheetDim;
    function FindDimById(AId: Integer): TCadSheetDim;
    function AddDim(AViewId: Integer; AKind: TCadSheetDimKind;
      AX1, Y1, X2, Y2, AValue: Double; AFeatureId: Integer = 0;
      const AParamName: string = ''): TCadSheetDim;
    function RemoveDim(AId: Integer): Boolean;
    function GeomTolCount: Integer;
    function GeomTol(AIndex: Integer): TCadSheetGeomTol;
    function FindGeomTolById(AId: Integer): TCadSheetGeomTol;
    function AddGeomTol(AViewId: Integer; AKind: TCadGeomTolKind;
      AValue: Double; const ADatumA: string; AX, AY: Double): TCadSheetGeomTol;
    function RemoveGeomTol(AId: Integer): Boolean;
    function FinishCount: Integer;
    function Finish(AIndex: Integer): TCadSheetFinish;
    function FindFinishById(AId: Integer): TCadSheetFinish;
    function AddFinish(AViewId: Integer; ARa, AX, AY: Double): TCadSheetFinish;
    function RemoveFinish(AId: Integer): Boolean;
    procedure PaperSizeMM(out W, H: Double);
    function EffectiveViewScale(V: TCadSheetView): Double;
    procedure MoveViewWithAlignment(AViewId: Integer; NewX, NewY: Double);
    function ToJSON: TJSONObject;
    procedure LoadJSON(AObj: TJSONObject);
  end;

const
  CAD_SHEET_SIZE_NAMES: array[TCadSheetSize] of string = ('A4', 'A3', 'A2', 'A1', 'A0');
  CAD_VIEW_KIND_NAMES: array[TCadDrawViewKind] of string = (
    'Frontal', 'Superior', 'Lateral esquerda', 'Lateral direita',
    'Inferior', 'Posterior', 'Isométrica'
  );
  CAD_STD_SCALES: array[0..8] of Double = (5.0, 2.0, 1.0, 0.5, 0.2, 0.1, 0.05, 0.02, 0.01);

function CadFormatScale(AScale: Double): string;
function CadParseScale(const AText: string; out AScale: Double): Boolean;
function CadIsStandardScale(AScale: Double): Boolean;
function CadSheetSizeFromName(const S: string): TCadSheetSize;
function CadViewKindFromCode(const S: string): TCadDrawViewKind;
function CadViewKindCode(K: TCadDrawViewKind): string;

implementation

function JStr(O: TJSONObject; const Key, Def: string): string;
var
  D: TJSONData;
begin
  D := O.Find(Key);
  if (D <> nil) and not (D is TJSONNull) then Result := D.AsString else Result := Def;
end;

function JNum(O: TJSONObject; const Key: string; Def: Double): Double;
var
  D: TJSONData;
begin
  D := O.Find(Key);
  if (D <> nil) and (D.JSONType in [jtNumber]) then Result := D.AsFloat else Result := Def;
end;

function JInt(O: TJSONObject; const Key: string; Def: Integer): Integer;
var
  D: TJSONData;
begin
  D := O.Find(Key);
  if (D <> nil) and (D.JSONType in [jtNumber]) then Result := D.AsInteger else Result := Def;
end;

function JBool(O: TJSONObject; const Key: string; Def: Boolean): Boolean;
var
  D: TJSONData;
begin
  D := O.Find(Key);
  if (D <> nil) and (D.JSONType = jtBoolean) then Result := D.AsBoolean else Result := Def;
end;

function CadFormatScale(AScale: Double): string;
begin
  if AScale <= 0 then Exit('1:1');
  if Abs(AScale - 1.0) < 1e-6 then Exit('1:1');
  if AScale > 1.0 then
    Exit(Format('%g:1', [AScale]))
  else
    Exit(Format('1:%g', [1.0 / AScale]));
end;

function CadParseScale(const AText: string; out AScale: Double): Boolean;
var
  S, L, R: string;
  P: Integer;
  A, B: Double;
  FS: TFormatSettings;
begin
  Result := False;
  AScale := 1.0;
  S := Trim(StringReplace(AText, ',', '.', [rfReplaceAll]));
  if S = '' then Exit;
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  P := Pos(':', S);
  if P > 0 then
  begin
    L := Trim(Copy(S, 1, P - 1));
    R := Trim(Copy(S, P + 1, Length(S)));
    if TryStrToFloat(L, A, FS) and TryStrToFloat(R, B, FS) and (A > 0) and (B > 0) then
    begin
      AScale := A / B;
      Result := True;
    end;
  end
  else if TryStrToFloat(S, A, FS) and (A > 0) then
  begin
    AScale := A;
    Result := True;
  end;
end;

function CadIsStandardScale(AScale: Double): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(CAD_STD_SCALES) do
    if Abs(AScale - CAD_STD_SCALES[I]) < 1e-6 then
      Exit(True);
  Result := False;
end;

function CadSheetSizeFromName(const S: string): TCadSheetSize;
var
  K: TCadSheetSize;
begin
  for K := Low(TCadSheetSize) to High(TCadSheetSize) do
    if SameText(Trim(S), CAD_SHEET_SIZE_NAMES[K]) then
      Exit(K);
  Result := ssA4;
end;

function CadViewKindCode(K: TCadDrawViewKind): string;
begin
  case K of
    dvkFront: Result := 'front';
    dvkTop: Result := 'top';
    dvkLeft: Result := 'left';
    dvkRight: Result := 'right';
    dvkBottom: Result := 'bottom';
    dvkBack: Result := 'back';
    dvkIso: Result := 'iso';
  end;
end;

function CadViewKindFromCode(const S: string): TCadDrawViewKind;
var
  K: TCadDrawViewKind;
begin
  for K := Low(TCadDrawViewKind) to High(TCadDrawViewKind) do
    if SameText(Trim(S), CadViewKindCode(K)) then
      Exit(K);
  Result := dvkFront;
end;

{ ---------------- TCadSheetView ---------------- }

constructor TCadSheetView.Create;
begin
  inherited Create;
  Id := 0;
  Kind := dvkFront;
  X := 0;
  Y := 0;
  Scale := 0;
  ShowHidden := True;
  Style := vsLines;
  AlignToId := 0;
  FaceId := 0;
  FaceLost := False;
end;

procedure TCadSheetView.Assign(ASource: TCadSheetView);
begin
  if ASource = nil then Exit;
  Id := ASource.Id;
  Kind := ASource.Kind;
  X := ASource.X;
  Y := ASource.Y;
  Scale := ASource.Scale;
  ShowHidden := ASource.ShowHidden;
  Style := ASource.Style;
  AlignToId := ASource.AlignToId;
  FaceId := ASource.FaceId;
  FaceLost := ASource.FaceLost;
end;

function TCadSheetView.ToJSON: TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('id', Id);
  Result.Add('kind', CadViewKindCode(Kind));
  Result.Add('x', X);
  Result.Add('y', Y);
  Result.Add('scale', Scale);
  Result.Add('showHidden', ShowHidden);
  if Style = vsShaded then Result.Add('style', 'shaded')
  else Result.Add('style', 'lines');
  Result.Add('alignToId', AlignToId);
  if FaceId > 0 then Result.Add('faceId', FaceId);
end;

procedure TCadSheetView.LoadJSON(AObj: TJSONObject);
begin
  if AObj = nil then Exit;
  Id := JInt(AObj, 'id', 0);
  Kind := CadViewKindFromCode(JStr(AObj, 'kind', 'front'));
  X := JNum(AObj, 'x', 0);
  Y := JNum(AObj, 'y', 0);
  Scale := JNum(AObj, 'scale', 0);
  ShowHidden := JBool(AObj, 'showHidden', True);
  if SameText(JStr(AObj, 'style', 'lines'), 'shaded') then Style := vsShaded
  else Style := vsLines;
  AlignToId := JInt(AObj, 'alignToId', 0);
  FaceId := JInt(AObj, 'faceId', 0);
  FaceLost := False;
end;

{ ---------------- TCadSheetSection ---------------- }

constructor TCadSheetSection.Create;
begin
  inherited Create;
  Id := 0; ParentViewId := 0; Name := 'A';
  X1 := 0; Y1 := 0; X2 := 0; Y2 := 0;
  FlipSide := False; NoHatch := False;
  TargetX := 0; TargetY := 0; Scale := 0;
end;

procedure TCadSheetSection.Assign(ASource: TCadSheetSection);
begin
  if ASource = nil then Exit;
  Id := ASource.Id; ParentViewId := ASource.ParentViewId; Name := ASource.Name;
  X1 := ASource.X1; Y1 := ASource.Y1; X2 := ASource.X2; Y2 := ASource.Y2;
  FlipSide := ASource.FlipSide; NoHatch := ASource.NoHatch;
  TargetX := ASource.TargetX; TargetY := ASource.TargetY; Scale := ASource.Scale;
end;

function TCadSheetSection.ToJSON: TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('id', Id);
  Result.Add('parentViewId', ParentViewId);
  Result.Add('name', Name);
  Result.Add('x1', X1); Result.Add('y1', Y1);
  Result.Add('x2', X2); Result.Add('y2', Y2);
  Result.Add('flipSide', FlipSide);
  Result.Add('noHatch', NoHatch);
  Result.Add('targetX', TargetX); Result.Add('targetY', TargetY);
  Result.Add('scale', Scale);
end;

procedure TCadSheetSection.LoadJSON(AObj: TJSONObject);
begin
  if AObj = nil then Exit;
  Id := JInt(AObj, 'id', 0);
  ParentViewId := JInt(AObj, 'parentViewId', 0);
  Name := JStr(AObj, 'name', 'A');
  X1 := JNum(AObj, 'x1', 0); Y1 := JNum(AObj, 'y1', 0);
  X2 := JNum(AObj, 'x2', 0); Y2 := JNum(AObj, 'y2', 0);
  FlipSide := JBool(AObj, 'flipSide', False);
  NoHatch := JBool(AObj, 'noHatch', False);
  TargetX := JNum(AObj, 'targetX', 0); TargetY := JNum(AObj, 'targetY', 0);
  Scale := JNum(AObj, 'scale', 0);
end;

{ ---------------- TCadSheetDetail ---------------- }

constructor TCadSheetDetail.Create;
begin
  inherited Create;
  Id := 0; ParentViewId := 0; Name := 'B';
  CenterX := 0; CenterY := 0; Radius := 10;
  Scale := 2.0; TargetX := 0; TargetY := 0;
end;

procedure TCadSheetDetail.Assign(ASource: TCadSheetDetail);
begin
  if ASource = nil then Exit;
  Id := ASource.Id; ParentViewId := ASource.ParentViewId; Name := ASource.Name;
  CenterX := ASource.CenterX; CenterY := ASource.CenterY; Radius := ASource.Radius;
  Scale := ASource.Scale; TargetX := ASource.TargetX; TargetY := ASource.TargetY;
end;

function TCadSheetDetail.ToJSON: TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('id', Id);
  Result.Add('parentViewId', ParentViewId);
  Result.Add('name', Name);
  Result.Add('centerX', CenterX); Result.Add('centerY', CenterY);
  Result.Add('radius', Radius);
  Result.Add('scale', Scale);
  Result.Add('targetX', TargetX); Result.Add('targetY', TargetY);
end;

procedure TCadSheetDetail.LoadJSON(AObj: TJSONObject);
begin
  if AObj = nil then Exit;
  Id := JInt(AObj, 'id', 0);
  ParentViewId := JInt(AObj, 'parentViewId', 0);
  Name := JStr(AObj, 'name', 'B');
  CenterX := JNum(AObj, 'centerX', 0); CenterY := JNum(AObj, 'centerY', 0);
  Radius := JNum(AObj, 'radius', 10);
  Scale := JNum(AObj, 'scale', 2.0);
  TargetX := JNum(AObj, 'targetX', 0); TargetY := JNum(AObj, 'targetY', 0);
end;

{ ---------------- TCadSheetDim / GeomTol / Finish ---------------- }

constructor TCadSheetDim.Create;
begin
  inherited Create;
  Id := 0; ViewId := 0; DimKind := sdkLinearH;
  X1 := 0; Y1 := 0; X2 := 0; Y2 := 0;
  OffsetMM := 10; TextX := 0; TextY := 0;
  Value := 0; Count := 1; FeatureId := 0; ParamName := ''; RefLost := False;
  TolKind := tkNone; TolPlus := 0; TolMinus := 0; FitCode := ''; ShowLimits := False;
  Prefix := ''; Note := '';
end;

procedure TCadSheetDim.Assign(ASource: TCadSheetDim);
begin
  if ASource = nil then Exit;
  Id := ASource.Id; ViewId := ASource.ViewId; DimKind := ASource.DimKind;
  X1 := ASource.X1; Y1 := ASource.Y1; X2 := ASource.X2; Y2 := ASource.Y2;
  OffsetMM := ASource.OffsetMM; TextX := ASource.TextX; TextY := ASource.TextY;
  Value := ASource.Value; Count := ASource.Count; FeatureId := ASource.FeatureId;
  ParamName := ASource.ParamName; RefLost := ASource.RefLost;
  TolKind := ASource.TolKind; TolPlus := ASource.TolPlus; TolMinus := ASource.TolMinus;
  FitCode := ASource.FitCode; ShowLimits := ASource.ShowLimits;
  Prefix := ASource.Prefix; Note := ASource.Note;
end;

function TCadSheetDim.FormatLabel: string;
var
  FS: TFormatSettings;
  VStr: string;
begin
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := ',';
  if Abs(Value - Round(Value)) < 0.005 then VStr := IntToStr(Round(Value))
  else VStr := FormatFloat('0.##', Value, FS);
  Result := '';
  if Count > 1 then Result := IntToStr(Count) + '× ';
  if Prefix <> '' then Result := Result + Prefix + ' ';
  if DimKind = sdkDiameter then Result := Result + 'Ø'
  else if DimKind = sdkRadius then Result := Result + 'R';
  Result := Result + VStr;
  case TolKind of
    tkPlusMinus:
      Result := Result + ' ±' + FormatFloat('0.###', Abs(TolPlus), FS);
    tkLimits:
      Result := Result + Format(' (%s / %s)', [
        FormatFloat('+0.###;-0.###;0', TolPlus, FS),
        FormatFloat('+0.###;-0.###;0', TolMinus, FS)]);
    tkFit:
      if FitCode <> '' then
      begin
        Result := Result + ' ' + FitCode;
        if ShowLimits then
          Result := Result + Format(' (%s / %s)', [
            FormatFloat('+0.###;-0.###;0', TolPlus, FS),
            FormatFloat('+0.###;-0.###;0', TolMinus, FS)]);
      end;
  end;
  if Note <> '' then Result := Result + ' ' + Note;
end;

function TCadSheetDim.ToJSON: TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('id', Id);
  Result.Add('viewId', ViewId);
  Result.Add('kind', Ord(DimKind));
  Result.Add('x1', X1); Result.Add('y1', Y1);
  Result.Add('x2', X2); Result.Add('y2', Y2);
  Result.Add('offset', OffsetMM);
  Result.Add('textX', TextX); Result.Add('textY', TextY);
  Result.Add('value', Value);
  Result.Add('count', Count);
  if FeatureId > 0 then Result.Add('featureId', FeatureId);
  if ParamName <> '' then Result.Add('paramName', ParamName);
  Result.Add('tolKind', Ord(TolKind));
  if TolKind <> tkNone then
  begin
    Result.Add('tolPlus', TolPlus);
    Result.Add('tolMinus', TolMinus);
    if FitCode <> '' then Result.Add('fitCode', FitCode);
    Result.Add('showLimits', ShowLimits);
  end;
  if Prefix <> '' then Result.Add('prefix', Prefix);
  if Note <> '' then Result.Add('note', Note);
end;

procedure TCadSheetDim.LoadJSON(AObj: TJSONObject);
begin
  if AObj = nil then Exit;
  Id := JInt(AObj, 'id', 0);
  ViewId := JInt(AObj, 'viewId', 0);
  DimKind := TCadSheetDimKind(EnsureRange(JInt(AObj, 'kind', 0), 0, Ord(High(TCadSheetDimKind))));
  X1 := JNum(AObj, 'x1', 0); Y1 := JNum(AObj, 'y1', 0);
  X2 := JNum(AObj, 'x2', 0); Y2 := JNum(AObj, 'y2', 0);
  OffsetMM := JNum(AObj, 'offset', 10);
  TextX := JNum(AObj, 'textX', 0); TextY := JNum(AObj, 'textY', 0);
  Value := JNum(AObj, 'value', 0);
  Count := Max(1, JInt(AObj, 'count', 1));
  FeatureId := JInt(AObj, 'featureId', 0);
  ParamName := JStr(AObj, 'paramName', '');
  TolKind := TCadTolKind(EnsureRange(JInt(AObj, 'tolKind', 0), 0, Ord(High(TCadTolKind))));
  TolPlus := JNum(AObj, 'tolPlus', 0);
  TolMinus := JNum(AObj, 'tolMinus', 0);
  FitCode := JStr(AObj, 'fitCode', '');
  ShowLimits := JBool(AObj, 'showLimits', False);
  Prefix := JStr(AObj, 'prefix', '');
  Note := JStr(AObj, 'note', '');
end;

constructor TCadSheetGeomTol.Create;
begin
  inherited Create;
  Id := 0; ViewId := 0; Kind := gtkFlatness; Value := 0.05;
  DatumA := ''; DatumB := ''; DatumC := ''; X := 0; Y := 0;
end;

function TCadSheetGeomTol.ToJSON: TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('id', Id); Result.Add('viewId', ViewId);
  Result.Add('kind', Ord(Kind)); Result.Add('value', Value);
  Result.Add('datumA', DatumA); Result.Add('datumB', DatumB); Result.Add('datumC', DatumC);
  Result.Add('x', X); Result.Add('y', Y);
end;

procedure TCadSheetGeomTol.LoadJSON(AObj: TJSONObject);
begin
  if AObj = nil then Exit;
  Id := JInt(AObj, 'id', 0); ViewId := JInt(AObj, 'viewId', 0);
  Kind := TCadGeomTolKind(EnsureRange(JInt(AObj, 'kind', 0), 0, Ord(High(TCadGeomTolKind))));
  Value := JNum(AObj, 'value', 0.05);
  DatumA := JStr(AObj, 'datumA', ''); DatumB := JStr(AObj, 'datumB', ''); DatumC := JStr(AObj, 'datumC', '');
  X := JNum(AObj, 'x', 0); Y := JNum(AObj, 'y', 0);
end;

constructor TCadSheetFinish.Create;
begin
  inherited Create;
  Id := 0; ViewId := 0; Ra := 1.6; X := 0; Y := 0;
end;

function TCadSheetFinish.ToJSON: TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('id', Id); Result.Add('viewId', ViewId);
  Result.Add('ra', Ra); Result.Add('x', X); Result.Add('y', Y);
end;

procedure TCadSheetFinish.LoadJSON(AObj: TJSONObject);
begin
  if AObj = nil then Exit;
  Id := JInt(AObj, 'id', 0); ViewId := JInt(AObj, 'viewId', 0);
  Ra := JNum(AObj, 'ra', 1.6); X := JNum(AObj, 'x', 0); Y := JNum(AObj, 'y', 0);
end;

{ ---------------- TCadSheet ---------------- }

constructor TCadSheet.Create;
begin
  inherited Create;
  FViews := TFPList.Create;
  FSections := TFPList.Create;
  FDetails := TFPList.Create;
  FDims := TFPList.Create;
  FGeomTols := TFPList.Create;
  FFinishes := TFPList.Create;
  FNextViewId := 1;
  Name := 'Folha 1';
  Size := ssA4;
  Orient := soLandscape;
  Diedro := drFirst;
  Scale := 1.0;
  AutoScale := True;
  TitleBlock.Title := 'Peça';
  TitleBlock.Material := '';
  TitleBlock.Author := '';
  TitleBlock.GeneralTol := 'ISO 2768-m';
  TitleBlock.ScaleNote := '';
end;

destructor TCadSheet.Destroy;
begin
  ClearViews;
  FViews.Free;
  FSections.Free;
  FDetails.Free;
  FDims.Free;
  FGeomTols.Free;
  FFinishes.Free;
  inherited;
end;

procedure TCadSheet.ClearViews;
var
  I: Integer;
begin
  for I := FViews.Count - 1 downto 0 do
    TObject(FViews[I]).Free;
  FViews.Clear;
  for I := FSections.Count - 1 downto 0 do
    TObject(FSections[I]).Free;
  FSections.Clear;
  for I := FDetails.Count - 1 downto 0 do
    TObject(FDetails[I]).Free;
  FDetails.Clear;
  for I := FDims.Count - 1 downto 0 do
    TObject(FDims[I]).Free;
  FDims.Clear;
  for I := FGeomTols.Count - 1 downto 0 do
    TObject(FGeomTols[I]).Free;
  FGeomTols.Clear;
  for I := FFinishes.Count - 1 downto 0 do
    TObject(FFinishes[I]).Free;
  FFinishes.Clear;
  FNextViewId := 1;
end;

procedure TCadSheet.Assign(ASource: TCadSheet);
var
  I: Integer;
  V: TCadSheetView;
begin
  if ASource = nil then Exit;
  ClearViews;
  Name := ASource.Name;
  Size := ASource.Size;
  Orient := ASource.Orient;
  Diedro := ASource.Diedro;
  Scale := ASource.Scale;
  AutoScale := ASource.AutoScale;
  TitleBlock := ASource.TitleBlock;
  FNextViewId := ASource.FNextViewId;
  for I := 0 to ASource.ViewCount - 1 do
  begin
    V := TCadSheetView.Create;
    V.Assign(ASource.View(I));
    FViews.Add(V);
  end;
end;

function TCadSheet.ViewCount: Integer;
begin
  Result := FViews.Count;
end;

function TCadSheet.View(AIndex: Integer): TCadSheetView;
begin
  Result := TCadSheetView(FViews[AIndex]);
end;

function TCadSheet.FindViewById(AId: Integer): TCadSheetView;
var
  I: Integer;
begin
  for I := 0 to FViews.Count - 1 do
    if TCadSheetView(FViews[I]).Id = AId then
      Exit(TCadSheetView(FViews[I]));
  Result := nil;
end;

function TCadSheet.AddView(AKind: TCadDrawViewKind; AX, AY: Double;
  AAlignToId: Integer): TCadSheetView;
begin
  Result := TCadSheetView.Create;
  Result.Id := FNextViewId;
  Inc(FNextViewId);
  Result.Kind := AKind;
  Result.X := AX;
  Result.Y := AY;
  Result.ShowHidden := AKind <> dvkIso;
  Result.AlignToId := AAlignToId;
  FViews.Add(Result);
end;

function TCadSheet.SectionCount: Integer;
begin
  Result := FSections.Count;
end;

function TCadSheet.Section(AIndex: Integer): TCadSheetSection;
begin
  Result := TCadSheetSection(FSections[AIndex]);
end;

function TCadSheet.FindSectionById(AId: Integer): TCadSheetSection;
var I: Integer;
begin
  for I := 0 to FSections.Count - 1 do
    if TCadSheetSection(FSections[I]).Id = AId then
      Exit(TCadSheetSection(FSections[I]));
  Result := nil;
end;

function TCadSheet.AddSection(AParentViewId: Integer; const AName: string;
  AX1, AY1, AX2, AY2, ATargetX, ATargetY: Double): TCadSheetSection;
begin
  Result := TCadSheetSection.Create;
  Result.Id := FNextViewId;
  Inc(FNextViewId);
  Result.ParentViewId := AParentViewId;
  Result.Name := AName;
  Result.X1 := AX1; Result.Y1 := AY1;
  Result.X2 := AX2; Result.Y2 := AY2;
  Result.TargetX := ATargetX; Result.TargetY := ATargetY;
  FSections.Add(Result);
end;

function TCadSheet.RemoveSection(AId: Integer): Boolean;
var I: Integer; S: TCadSheetSection;
begin
  Result := False;
  for I := 0 to FSections.Count - 1 do
    if TCadSheetSection(FSections[I]).Id = AId then
    begin
      S := TCadSheetSection(FSections[I]);
      FSections.Delete(I);
      S.Free;
      Exit(True);
    end;
end;

function TCadSheet.DetailCount: Integer;
begin
  Result := FDetails.Count;
end;

function TCadSheet.Detail(AIndex: Integer): TCadSheetDetail;
begin
  Result := TCadSheetDetail(FDetails[AIndex]);
end;

function TCadSheet.FindDetailById(AId: Integer): TCadSheetDetail;
var I: Integer;
begin
  for I := 0 to FDetails.Count - 1 do
    if TCadSheetDetail(FDetails[I]).Id = AId then
      Exit(TCadSheetDetail(FDetails[I]));
  Result := nil;
end;

function TCadSheet.AddDetail(AParentViewId: Integer; const AName: string;
  ACenterX, ACenterY, ARadius, AScale, ATargetX, ATargetY: Double): TCadSheetDetail;
begin
  Result := TCadSheetDetail.Create;
  Result.Id := FNextViewId;
  Inc(FNextViewId);
  Result.ParentViewId := AParentViewId;
  Result.Name := AName;
  Result.CenterX := ACenterX; Result.CenterY := ACenterY;
  Result.Radius := ARadius; Result.Scale := AScale;
  Result.TargetX := ATargetX; Result.TargetY := ATargetY;
  FDetails.Add(Result);
end;

function TCadSheet.DimCount: Integer;
begin
  Result := FDims.Count;
end;

function TCadSheet.Dim(AIndex: Integer): TCadSheetDim;
begin
  Result := TCadSheetDim(FDims[AIndex]);
end;

function TCadSheet.FindDimById(AId: Integer): TCadSheetDim;
var I: Integer;
begin
  for I := 0 to FDims.Count - 1 do
    if TCadSheetDim(FDims[I]).Id = AId then Exit(TCadSheetDim(FDims[I]));
  Result := nil;
end;

function TCadSheet.AddDim(AViewId: Integer; AKind: TCadSheetDimKind;
  AX1, Y1, X2, Y2, AValue: Double; AFeatureId: Integer;
  const AParamName: string): TCadSheetDim;
begin
  Result := TCadSheetDim.Create;
  Result.Id := FNextViewId;
  Inc(FNextViewId);
  Result.ViewId := AViewId;
  Result.DimKind := AKind;
  Result.X1 := AX1; Result.Y1 := Y1; Result.X2 := X2; Result.Y2 := Y2;
  Result.Value := AValue;
  Result.FeatureId := AFeatureId;
  Result.ParamName := AParamName;
  FDims.Add(Result);
end;

function TCadSheet.RemoveDim(AId: Integer): Boolean;
var I: Integer; Dm: TCadSheetDim;
begin
  Result := False;
  for I := 0 to FDims.Count - 1 do
    if TCadSheetDim(FDims[I]).Id = AId then
    begin
      Dm := TCadSheetDim(FDims[I]);
      FDims.Delete(I);
      Dm.Free;
      Exit(True);
    end;
end;

function TCadSheet.GeomTolCount: Integer;
begin
  Result := FGeomTols.Count;
end;

function TCadSheet.GeomTol(AIndex: Integer): TCadSheetGeomTol;
begin
  Result := TCadSheetGeomTol(FGeomTols[AIndex]);
end;

function TCadSheet.AddGeomTol(AViewId: Integer; AKind: TCadGeomTolKind;
  AValue: Double; const ADatumA: string; AX, AY: Double): TCadSheetGeomTol;
begin
  Result := TCadSheetGeomTol.Create;
  Result.Id := FNextViewId; Inc(FNextViewId);
  Result.ViewId := AViewId; Result.Kind := AKind;
  Result.Value := AValue; Result.DatumA := ADatumA;
  Result.X := AX; Result.Y := AY;
  FGeomTols.Add(Result);
end;

function TCadSheet.FindGeomTolById(AId: Integer): TCadSheetGeomTol;
var I: Integer;
begin
  for I := 0 to FGeomTols.Count - 1 do
    if TCadSheetGeomTol(FGeomTols[I]).Id = AId then Exit(TCadSheetGeomTol(FGeomTols[I]));
  Result := nil;
end;

function TCadSheet.RemoveGeomTol(AId: Integer): Boolean;
var I: Integer; GT: TCadSheetGeomTol;
begin
  Result := False;
  for I := 0 to FGeomTols.Count - 1 do
    if TCadSheetGeomTol(FGeomTols[I]).Id = AId then
    begin
      GT := TCadSheetGeomTol(FGeomTols[I]);
      FGeomTols.Delete(I);
      GT.Free;
      Exit(True);
    end;
end;

function TCadSheet.FinishCount: Integer;
begin
  Result := FFinishes.Count;
end;

function TCadSheet.Finish(AIndex: Integer): TCadSheetFinish;
begin
  Result := TCadSheetFinish(FFinishes[AIndex]);
end;

function TCadSheet.FindFinishById(AId: Integer): TCadSheetFinish;
var I: Integer;
begin
  for I := 0 to FFinishes.Count - 1 do
    if TCadSheetFinish(FFinishes[I]).Id = AId then Exit(TCadSheetFinish(FFinishes[I]));
  Result := nil;
end;

function TCadSheet.AddFinish(AViewId: Integer; ARa, AX, AY: Double): TCadSheetFinish;
begin
  Result := TCadSheetFinish.Create;
  Result.Id := FNextViewId; Inc(FNextViewId);
  Result.ViewId := AViewId; Result.Ra := ARa;
  Result.X := AX; Result.Y := AY;
  FFinishes.Add(Result);
end;

function TCadSheet.RemoveFinish(AId: Integer): Boolean;
var I: Integer; Fn: TCadSheetFinish;
begin
  Result := False;
  for I := 0 to FFinishes.Count - 1 do
    if TCadSheetFinish(FFinishes[I]).Id = AId then
    begin
      Fn := TCadSheetFinish(FFinishes[I]);
      FFinishes.Delete(I);
      Fn.Free;
      Exit(True);
    end;
end;

function TCadSheet.RemoveDetail(AId: Integer): Boolean;
var I: Integer; Dt: TCadSheetDetail;
begin
  Result := False;
  for I := 0 to FDetails.Count - 1 do
    if TCadSheetDetail(FDetails[I]).Id = AId then
    begin
      Dt := TCadSheetDetail(FDetails[I]);
      FDetails.Delete(I);
      Dt.Free;
      Exit(True);
    end;
end;

function TCadSheet.RemoveView(AId: Integer): Boolean;
var
  I: Integer;
  V: TCadSheetView;
begin
  Result := False;
  for I := 0 to FViews.Count - 1 do
  begin
    V := TCadSheetView(FViews[I]);
    if V.Id = AId then
    begin
      FViews.Delete(I);
      V.Free;
      Result := True;
      Break;
    end;
  end;
  if Result then
    for I := 0 to FViews.Count - 1 do
      if TCadSheetView(FViews[I]).AlignToId = AId then
        TCadSheetView(FViews[I]).AlignToId := 0;
end;

procedure TCadSheet.PaperSizeMM(out W, H: Double);
var
  T: Double;
begin
  case Size of
    ssA4: begin W := 297; H := 210; end;
    ssA3: begin W := 420; H := 297; end;
    ssA2: begin W := 594; H := 420; end;
    ssA1: begin W := 841; H := 594; end;
    ssA0: begin W := 1189; H := 841; end;
  end;
  if Orient = soPortrait then
  begin
    T := W; W := H; H := T;
  end;
end;

function TCadSheet.EffectiveViewScale(V: TCadSheetView): Double;
begin
  if (V <> nil) and (V.Scale > 0) then Result := V.Scale
  else if Scale > 0 then Result := Scale
  else Result := 1.0;
end;

procedure TCadSheet.MoveViewWithAlignment(AViewId: Integer; NewX, NewY: Double);
var
  V, ParentV, Child: TCadSheetView;
  Sec: TCadSheetSection;
  Det: TCadSheetDetail;
  Dm: TCadSheetDim;
  GT: TCadSheetGeomTol;
  Fn: TCadSheetFinish;
  DX, DY: Double;
  I: Integer;
begin
  V := FindViewById(AViewId);
  if V = nil then
  begin
    Sec := FindSectionById(AViewId);
    if Sec <> nil then begin Sec.TargetX := NewX; Sec.TargetY := NewY; Exit; end;
    Det := FindDetailById(AViewId);
    if Det <> nil then begin Det.TargetX := NewX; Det.TargetY := NewY; Exit; end;
    Exit;
  end;
  if V.AlignToId > 0 then
  begin
    ParentV := FindViewById(V.AlignToId);
    if ParentV <> nil then
    begin
      case V.Kind of
        dvkTop, dvkBottom:
          begin
            V.X := ParentV.X;
            V.Y := NewY;
          end;
        dvkLeft, dvkRight, dvkBack:
          begin
            V.X := NewX;
            V.Y := ParentV.Y;
          end;
      else
        begin
          V.X := NewX;
          V.Y := NewY;
        end;
      end;
      Exit;
    end;
  end;
  DX := NewX - V.X;
  DY := NewY - V.Y;
  V.X := NewX;
  V.Y := NewY;
  for I := 0 to FViews.Count - 1 do
  begin
    Child := TCadSheetView(FViews[I]);
    if Child.AlignToId = V.Id then
    begin
      Child.X := Child.X + DX;
      Child.Y := Child.Y + DY;
    end;
  end;
end;

function TCadSheet.ToJSON: TJSONObject;
var
  Arr: TJSONArray;
  TB: TJSONObject;
  I: Integer;
begin
  Result := TJSONObject.Create;
  Result.Add('name', Name);
  Result.Add('size', CAD_SHEET_SIZE_NAMES[Size]);
  if Orient = soPortrait then Result.Add('orient', 'portrait')
  else Result.Add('orient', 'landscape');
  if Diedro = drThird then Result.Add('diedro', 3)
  else Result.Add('diedro', 1);
  Result.Add('scale', Scale);
  Result.Add('autoScale', AutoScale);
  TB := TJSONObject.Create;
  TB.Add('title', TitleBlock.Title);
  TB.Add('material', TitleBlock.Material);
  TB.Add('author', TitleBlock.Author);
  TB.Add('generalTol', TitleBlock.GeneralTol);
  TB.Add('scaleNote', TitleBlock.ScaleNote);
  Result.Add('titleBlock', TB);
  Arr := TJSONArray.Create;
  for I := 0 to FViews.Count - 1 do
    Arr.Add(TCadSheetView(FViews[I]).ToJSON);
  Result.Add('views', Arr);
  if FSections.Count > 0 then
  begin
    Arr := TJSONArray.Create;
    for I := 0 to FSections.Count - 1 do
      Arr.Add(TCadSheetSection(FSections[I]).ToJSON);
    Result.Add('sections', Arr);
  end;
  if FDetails.Count > 0 then
  begin
    Arr := TJSONArray.Create;
    for I := 0 to FDetails.Count - 1 do
      Arr.Add(TCadSheetDetail(FDetails[I]).ToJSON);
    Result.Add('details', Arr);
  end;
  if FDims.Count > 0 then
  begin
    Arr := TJSONArray.Create;
    for I := 0 to FDims.Count - 1 do
      Arr.Add(TCadSheetDim(FDims[I]).ToJSON);
    Result.Add('dims', Arr);
  end;
  if FGeomTols.Count > 0 then
  begin
    Arr := TJSONArray.Create;
    for I := 0 to FGeomTols.Count - 1 do
      Arr.Add(TCadSheetGeomTol(FGeomTols[I]).ToJSON);
    Result.Add('geomTols', Arr);
  end;
  if FFinishes.Count > 0 then
  begin
    Arr := TJSONArray.Create;
    for I := 0 to FFinishes.Count - 1 do
      Arr.Add(TCadSheetFinish(FFinishes[I]).ToJSON);
    Result.Add('finishes', Arr);
  end;
end;

procedure TCadSheet.LoadJSON(AObj: TJSONObject);
var
  Arr: TJSONArray;
  TB: TJSONObject;
  D: TJSONData;
  I, MaxId: Integer;
  V: TCadSheetView;
  Sec: TCadSheetSection;
  Det: TCadSheetDetail;
  Dm: TCadSheetDim;
  GT: TCadSheetGeomTol;
  Fn: TCadSheetFinish;
begin
  if AObj = nil then Exit;
  ClearViews;
  Name := JStr(AObj, 'name', 'Folha 1');
  Size := CadSheetSizeFromName(JStr(AObj, 'size', 'A4'));
  if SameText(JStr(AObj, 'orient', 'landscape'), 'portrait') then Orient := soPortrait
  else Orient := soLandscape;
  if JInt(AObj, 'diedro', 1) = 3 then Diedro := drThird else Diedro := drFirst;
  Scale := JNum(AObj, 'scale', 1.0);
  if Scale <= 0 then Scale := 1.0;
  AutoScale := JBool(AObj, 'autoScale', True);
  D := AObj.Find('titleBlock');
  if D is TJSONObject then
  begin
    TB := TJSONObject(D);
    TitleBlock.Title := JStr(TB, 'title', 'Peça');
    TitleBlock.Material := JStr(TB, 'material', '');
    TitleBlock.Author := JStr(TB, 'author', '');
    TitleBlock.GeneralTol := JStr(TB, 'generalTol', 'ISO 2768-m');
    TitleBlock.ScaleNote := JStr(TB, 'scaleNote', '');
  end;
  MaxId := 0;
  D := AObj.Find('views');
  if D is TJSONArray then
  begin
    Arr := TJSONArray(D);
    for I := 0 to Arr.Count - 1 do
      if Arr.Items[I] is TJSONObject then
      begin
        V := TCadSheetView.Create;
        V.LoadJSON(TJSONObject(Arr.Items[I]));
        if V.Id <= 0 then V.Id := MaxId + 1;
        if V.Id > MaxId then MaxId := V.Id;
        FViews.Add(V);
      end;
  end;
  D := AObj.Find('sections');
  if D is TJSONArray then
  begin
    Arr := TJSONArray(D);
    for I := 0 to Arr.Count - 1 do
      if Arr.Items[I] is TJSONObject then
      begin
        Sec := TCadSheetSection.Create;
        Sec.LoadJSON(TJSONObject(Arr.Items[I]));
        if Sec.Id <= 0 then Sec.Id := MaxId + 1;
        if Sec.Id > MaxId then MaxId := Sec.Id;
        FSections.Add(Sec);
      end;
  end;
  D := AObj.Find('details');
  if D is TJSONArray then
  begin
    Arr := TJSONArray(D);
    for I := 0 to Arr.Count - 1 do
      if Arr.Items[I] is TJSONObject then
      begin
        Det := TCadSheetDetail.Create;
        Det.LoadJSON(TJSONObject(Arr.Items[I]));
        if Det.Id <= 0 then Det.Id := MaxId + 1;
        if Det.Id > MaxId then MaxId := Det.Id;
        FDetails.Add(Det);
      end;
  end;
  D := AObj.Find('dims');
  if D is TJSONArray then
  begin
    Arr := TJSONArray(D);
    for I := 0 to Arr.Count - 1 do
      if Arr.Items[I] is TJSONObject then
      begin
        Dm := TCadSheetDim.Create;
        Dm.LoadJSON(TJSONObject(Arr.Items[I]));
        if Dm.Id <= 0 then Dm.Id := MaxId + 1;
        if Dm.Id > MaxId then MaxId := Dm.Id;
        FDims.Add(Dm);
      end;
  end;
  D := AObj.Find('geomTols');
  if D is TJSONArray then
  begin
    Arr := TJSONArray(D);
    for I := 0 to Arr.Count - 1 do
      if Arr.Items[I] is TJSONObject then
      begin
        GT := TCadSheetGeomTol.Create;
        GT.LoadJSON(TJSONObject(Arr.Items[I]));
        if GT.Id <= 0 then GT.Id := MaxId + 1;
        if GT.Id > MaxId then MaxId := GT.Id;
        FGeomTols.Add(GT);
      end;
  end;
  D := AObj.Find('finishes');
  if D is TJSONArray then
  begin
    Arr := TJSONArray(D);
    for I := 0 to Arr.Count - 1 do
      if Arr.Items[I] is TJSONObject then
      begin
        Fn := TCadSheetFinish.Create;
        Fn.LoadJSON(TJSONObject(Arr.Items[I]));
        if Fn.Id <= 0 then Fn.Id := MaxId + 1;
        if Fn.Id > MaxId then MaxId := Fn.Id;
        FFinishes.Add(Fn);
      end;
  end;
  FNextViewId := MaxId + 1;
end;

end.
