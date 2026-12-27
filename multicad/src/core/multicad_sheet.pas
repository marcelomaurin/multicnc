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

  TCadSheet = class
  private
    FViews: TFPList;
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

{ ---------------- TCadSheet ---------------- }

constructor TCadSheet.Create;
begin
  inherited Create;
  FViews := TFPList.Create;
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
  inherited;
end;

procedure TCadSheet.ClearViews;
var
  I: Integer;
begin
  for I := FViews.Count - 1 downto 0 do
    TObject(FViews[I]).Free;
  FViews.Clear;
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
  Result.AlignToId := AAlignToId;
  FViews.Add(Result);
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
  DX, DY: Double;
  I: Integer;
begin
  V := FindViewById(AViewId);
  if V = nil then Exit;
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
end;

procedure TCadSheet.LoadJSON(AObj: TJSONObject);
var
  Arr: TJSONArray;
  TB: TJSONObject;
  D: TJSONData;
  I, MaxId: Integer;
  V: TCadSheetView;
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
  FNextViewId := MaxId + 1;
end;

end.
