unit multicad_drawing;

{ MultiCAD - Desenho 2D da peca: folha A4 ou A3 deitada com as vistas
  ortogonais no 1o diedro (ABNT/ISO: frontal, superior abaixo, lateral
  esquerda a direita), a vista isometrica, cotas gerais (largura, altura e
  profundidade) e carimbo. Grava em DXF (R12, entidades LINE e TEXT em
  camadas) e SVG.

  As linhas saem da malha da vista: arestas vivas (entre faces diferentes
  com angulo) e silhuetas de cada direcao (contorno de cilindros e
  superficies curvas). Nao ha remocao de linhas ocultas: arestas de tras
  aparecem como as da frente.

  Eixos do MultiCAD: Y para cima. Frontal: olhando de +Z (x, y). Superior:
  olhando de cima, a frente para baixo (x, -z). Lateral esquerda: olhando de
  -X (z, y). Isometrica: (1, 1, 1). }

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses Classes, SysUtils, Math, multicad_types, multicad_mesh, multicad_sheet, multicad_hlr;

type
  TCadDrawLine = record
    X1, Y1, X2, Y2: Double;     { mm na folha }
    Layer: string;              { VISIVEL, COTA, FOLHA }
    ViewId: Integer;            { 0 = folha/carimbo; >0 = id da vista }
  end;

  TCadDrawText = record
    X, Y, H, Angle: Double;     { mm; Angle em graus }
    Text, Layer: string;
    ViewId: Integer;
  end;

  TCadViewBounds = record
    ViewId: Integer;
    Kind: TCadDrawViewKind;
    MinX, MinY, MaxX, MaxY: Double; { mm na folha }
    OrigMinX, OrigMinY: Double;     { origem em mm no espaco da vista }
    CenterX, CenterY: Double;
    Valid: Boolean;
  end;

  TCadDrawingInfo = record
    Title, Material, Author: string;
    SheetA3: Boolean;
  end;

  TCadDrawingCache = class
  public
    HSegs: array[TCadDrawViewKind, Boolean] of THlrSegs;
    HComputed: array[TCadDrawViewKind, Boolean] of Boolean;
    HMinX, HMinY, HMaxX, HMaxY: array[TCadDrawViewKind, Boolean] of Double;
    SizeX, SizeY, SizeZ: Double;
    HasOpenMesh: Boolean;
    Valid: Boolean;
    procedure Invalidate;
  end;

  TCadDrawing = class
  public
    Lines: array of TCadDrawLine;
    Texts: array of TCadDrawText;
    ViewBounds: array of TCadViewBounds;
    Width, Height: Double;      { folha em mm }
    Scale: Double;              { 1 = 1:1; 0,5 = 1:2 }
    ScaleText: string;
    SizeX, SizeY, SizeZ: Double;{ dimensoes gerais da peca (mm) }
    FitsSheet: Boolean;
    HasOpenMesh: Boolean;
    SuggestedScale: Double;
    SuggestedSize: TCadSheetSize;
    procedure AddLine(X1, Y1, X2, Y2: Double; const ALayer: string; AViewId: Integer = 0);
    procedure AddText(X, Y, H: Double; const S, ALayer: string; AAngle: Double = 0; AViewId: Integer = 0);
    function FindViewBounds(AViewId: Integer; out B: TCadViewBounds): Boolean;
    function HitTestView(SheetX, SheetY: Double): Integer;
    function SaveDXF(const AFileName: string; out AError: string): Boolean;
    function SaveSVG(const AFileName: string; out AError: string): Boolean;
  end;

{ Monta o desenho das malhas (corpos) da peca. }
function CadMakeDrawing(const Meshes: array of TCadMesh; const Info: TCadDrawingInfo): TCadDrawing; overload;
function CadMakeDrawing(const Meshes: array of TCadMesh; Sheet: TCadSheet;
  Cache: TCadDrawingCache = nil): TCadDrawing; overload;
function CadInitDefaultSheet(const Meshes: array of TCadMesh; Sheet: TCadSheet;
  const Title, Material: string): Boolean;
procedure CadAutoDimensionSheet(Sheet: TCadSheet; Dw: TCadDrawing);
procedure CadAuditDrawing(Sheet: TCadSheet; Dw: TCadDrawing; Findings: TStrings);

implementation

type
  TView = TCadDrawViewKind;
  TSeg = record A, B: TCadVec2; end;
  TSegs = array of TSeg;

const
  vFront = dvkFront;
  vTop = dvkTop;
  vLeft = dvkLeft;
  vIso = dvkIso;
  FEATURE_ANGLE = 20;   { graus entre triangulos de faces diferentes para virar aresta }

function Proj(V: TView; const P: TCadVec3): TCadVec2;
const
  C30 = 0.8660254037844386;
begin
  case V of
    dvkFront: Result := V2(P.X, P.Y);
    dvkTop: Result := V2(P.X, -P.Z);
    dvkBottom: Result := V2(P.X, P.Z);
    dvkLeft: Result := V2(P.Z, P.Y);
    dvkRight: Result := V2(-P.Z, P.Y);
    dvkBack: Result := V2(-P.X, P.Y);
  else
    { isometrica: x para a direita-baixo, z para a esquerda-baixo, y para cima }
    Result := V2((P.X - P.Z) * C30, P.Y + (P.X + P.Z) * 0.5);
  end;
end;

function ViewDir(V: TView): TCadVec3;
begin
  case V of
    dvkFront: Result := V3(0, 0, 1);
    dvkTop: Result := V3(0, 1, 0);
    dvkBottom: Result := V3(0, -1, 0);
    dvkLeft: Result := V3(-1, 0, 0);
    dvkRight: Result := V3(1, 0, 0);
    dvkBack: Result := V3(0, 0, -1);
  else
    Result := VNorm(V3(1, 1, 1));
  end;
end;

{$push}{$Q-}{$R-}
{ arestas vivas e silhuetas de uma malha vista na direcao V }
procedure MeshSegments(M: TCadMesh; V: TView; var Out: TSegs; var N: Integer);
type
  TEdgeInfo = record T1, T2: Integer; end;
var
  Edges: specialize TArray<TEdgeInfo>;
  Keys: specialize TArray<Int64>;
  Hash: array of Integer;
  NE, I, K, A, B, T, H, Slot: Integer; Key: Int64; Nrm: array of TCadVec3; D: TCadVec3;
  Tr: TCadTri; Draw: Boolean; F1, F2: Boolean; Cs: Double;

  procedure AddEdge(VA, VB, Tri: Integer);
  begin
    if VA > VB then begin H := VA; VA := VB; VB := H; end;
    Key := Int64(VA) * 1000003 + VB;
    Slot := Integer(QWord(Key * 2654435761) and QWord(High(Hash)));
    while Hash[Slot] >= 0 do
    begin
      if Keys[Hash[Slot]] = Key then
      begin
        if Edges[Hash[Slot]].T2 < 0 then Edges[Hash[Slot]].T2 := Tri;
        Exit;
      end;
      Slot := (Slot + 1) and High(Hash);
    end;
    if NE >= Length(Edges) then
    begin
      SetLength(Edges, Max(256, NE * 2));
      SetLength(Keys, Length(Edges));
    end;
    Edges[NE].T1 := Tri; Edges[NE].T2 := -1;
    Keys[NE] := Key;
    Hash[Slot] := NE;
    Inc(NE);
  end;

  procedure Emit(VA, VB: Integer);
  begin
    if N >= Length(Out) then SetLength(Out, Max(256, N * 2));
    Out[N].A := Proj(V, M.Verts[VA]);
    Out[N].B := Proj(V, M.Verts[VB]);
    if Hypot(Out[N].A.X - Out[N].B.X, Out[N].A.Y - Out[N].B.Y) > 1e-6 then Inc(N);
  end;

begin
  if M.TriCount = 0 then Exit;
  H := 1;
  while H < M.TriCount * 4 do H := H * 2;
  SetLength(Hash, H);
  for I := 0 to High(Hash) do Hash[I] := -1;
  NE := 0;
  SetLength(Nrm, M.TriCount);
  for T := 0 to M.TriCount - 1 do
  begin
    Tr := M.Tris[T];
    Nrm[T] := M.TriNormal(T);
    AddEdge(Tr.A, Tr.B, T); AddEdge(Tr.B, Tr.C, T); AddEdge(Tr.C, Tr.A, T);
  end;
  D := ViewDir(V);
  Cs := Cos(DegToRad(FEATURE_ANGLE));
  for I := 0 to NE - 1 do
  begin
    A := Keys[I] div 1000003;
    B := Keys[I] mod 1000003;
    if Edges[I].T2 < 0 then Draw := True     { borda aberta }
    else
    begin
      Draw := False;
      if (M.Tris[Edges[I].T1].Face <> M.Tris[Edges[I].T2].Face) and
         (VDot(Nrm[Edges[I].T1], Nrm[Edges[I].T2]) < Cs) then Draw := True;
      if not Draw and (M.Tris[Edges[I].T1].Face <> M.Tris[Edges[I].T2].Face) and
         (VDot(Nrm[Edges[I].T1], Nrm[Edges[I].T2]) < 0.9998) then Draw := True;   { quina rasa entre faces }
      if not Draw then
      begin
        F1 := VDot(Nrm[Edges[I].T1], D) > 1e-9;
        F2 := VDot(Nrm[Edges[I].T2], D) > 1e-9;
        Draw := F1 <> F2;                       { silhueta nesta direcao }
      end;
    end;
    if Draw then Emit(A, B);
  end;
  K := 0;
  if K <> 0 then ;
end;
{$pop}

procedure Bounds(const S: TSegs; N: Integer; out MinX, MinY, MaxX, MaxY: Double);
var I: Integer;
begin
  MinX := MaxDouble; MinY := MaxDouble; MaxX := -MaxDouble; MaxY := -MaxDouble;
  for I := 0 to N - 1 do
  begin
    MinX := Min(MinX, Min(S[I].A.X, S[I].B.X)); MaxX := Max(MaxX, Max(S[I].A.X, S[I].B.X));
    MinY := Min(MinY, Min(S[I].A.Y, S[I].B.Y)); MaxY := Max(MaxY, Max(S[I].A.Y, S[I].B.Y));
  end;
  if N = 0 then begin MinX := 0; MinY := 0; MaxX := 0; MaxY := 0; end;
end;

function Num(V: Double): string;
var FS: TFormatSettings;
begin
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := ',';
  if Abs(V - Round(V)) < 0.05 then Result := IntToStr(Round(V))
  else Result := FormatFloat('0.0', V, FS);
end;

procedure TCadDrawingCache.Invalidate;
var
  V: TCadDrawViewKind;
begin
  Valid := False;
  for V := Low(TCadDrawViewKind) to High(TCadDrawViewKind) do
  begin
    HComputed[V, False] := False; HSegs[V, False] := nil;
    HComputed[V, True] := False;  HSegs[V, True] := nil;
  end;
end;

{ ---------------- TCadDrawing ---------------- }

procedure TCadDrawing.AddLine(X1, Y1, X2, Y2: Double; const ALayer: string; AViewId: Integer);
begin
  SetLength(Lines, Length(Lines) + 1);
  Lines[High(Lines)].X1 := X1; Lines[High(Lines)].Y1 := Y1;
  Lines[High(Lines)].X2 := X2; Lines[High(Lines)].Y2 := Y2;
  Lines[High(Lines)].Layer := ALayer;
  Lines[High(Lines)].ViewId := AViewId;
end;

procedure TCadDrawing.AddText(X, Y, H: Double; const S, ALayer: string; AAngle: Double; AViewId: Integer);
begin
  SetLength(Texts, Length(Texts) + 1);
  Texts[High(Texts)].X := X; Texts[High(Texts)].Y := Y; Texts[High(Texts)].H := H;
  Texts[High(Texts)].Text := S; Texts[High(Texts)].Layer := ALayer; Texts[High(Texts)].Angle := AAngle;
  Texts[High(Texts)].ViewId := AViewId;
end;

function TCadDrawing.FindViewBounds(AViewId: Integer; out B: TCadViewBounds): Boolean;
var I: Integer;
begin
  for I := 0 to High(ViewBounds) do
    if ViewBounds[I].ViewId = AViewId then
    begin
      B := ViewBounds[I];
      Exit(True);
    end;
  B := Default(TCadViewBounds);
  Result := False;
end;

function TCadDrawing.HitTestView(SheetX, SheetY: Double): Integer;
var I: Integer;
begin
  for I := High(ViewBounds) downto 0 do
    if ViewBounds[I].Valid and
       (SheetX >= ViewBounds[I].MinX - 4) and (SheetX <= ViewBounds[I].MaxX + 4) and
       (SheetY >= ViewBounds[I].MinY - 8) and (SheetY <= ViewBounds[I].MaxY + 4) then
      Exit(ViewBounds[I].ViewId);
  Result := 0;
end;

function F6(V: Double): string;
var FS: TFormatSettings;
begin
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  Result := FormatFloat('0.######', V, FS);
end;

function TCadDrawing.SaveDXF(const AFileName: string; out AError: string): Boolean;
var L: TStringList; I: Integer;
  procedure P(const Code, Value: string);
  begin
    L.Add(Code); L.Add(Value);
  end;
begin
  AError := '';
  L := TStringList.Create;
  try
    P('0', 'SECTION'); P('2', 'HEADER');
    P('9', '$INSUNITS'); P('70', '4');
    P('0', 'ENDSEC');
    P('0', 'SECTION'); P('2', 'ENTITIES');
    for I := 0 to High(Lines) do
    begin
      P('0', 'LINE'); P('8', Lines[I].Layer);
      P('10', F6(Lines[I].X1)); P('20', F6(Lines[I].Y1)); P('30', '0');
      P('11', F6(Lines[I].X2)); P('21', F6(Lines[I].Y2)); P('31', '0');
    end;
    for I := 0 to High(Texts) do
    begin
      P('0', 'TEXT'); P('8', Texts[I].Layer);
      P('10', F6(Texts[I].X)); P('20', F6(Texts[I].Y)); P('30', '0');
      P('40', F6(Texts[I].H)); P('1', Texts[I].Text);
      if Texts[I].Angle <> 0 then P('50', F6(Texts[I].Angle));
    end;
    P('0', 'ENDSEC'); P('0', 'EOF');
    try
      L.SaveToFile(AFileName);
      Result := True;
    except
      on E: Exception do begin AError := E.Message; Result := False; end;
    end;
  finally
    L.Free;
  end;
end;

function XmlEsc(const S: string): string;
begin
  Result := StringReplace(S, '&', '&amp;', [rfReplaceAll]);
  Result := StringReplace(Result, '<', '&lt;', [rfReplaceAll]);
  Result := StringReplace(Result, '>', '&gt;', [rfReplaceAll]);
end;

function TCadDrawing.SaveSVG(const AFileName: string; out AError: string): Boolean;
var L: TStringList; I: Integer; W: string;
begin
  AError := '';
  L := TStringList.Create;
  try
    L.Add('<?xml version="1.0" encoding="UTF-8"?>');
    L.Add(Format('<svg xmlns="http://www.w3.org/2000/svg" width="%smm" height="%smm" viewBox="0 0 %s %s">',
      [F6(Width), F6(Height), F6(Width), F6(Height)]));
    L.Add('<rect x="0" y="0" width="100%" height="100%" fill="white"/>');
    L.Add('<g fill="none" stroke-linecap="round">');
    for I := 0 to High(Lines) do
    begin
      if Lines[I].Layer = 'VISIVEL' then W := 'stroke="black" stroke-width="0.5"'
      else if Lines[I].Layer = 'OCULTA' then W := 'stroke="black" stroke-width="0.25" stroke-dasharray="3,1.5"'
      else if Lines[I].Layer = 'CENTRO' then W := 'stroke="#b02020" stroke-width="0.25" stroke-dasharray="5,1.2,1,1.2"'
      else if Lines[I].Layer = 'CORTE' then W := 'stroke="#1f4fa0" stroke-width="0.5" stroke-dasharray="6,1.5,1,1.5"'
      else if Lines[I].Layer = 'HACHURA' then W := 'stroke="#404040" stroke-width="0.18"'
      else if Lines[I].Layer = 'COTA' then W := 'stroke="#1f4fa0" stroke-width="0.25"'
      else W := 'stroke="black" stroke-width="0.25"';
      L.Add(Format('<line x1="%s" y1="%s" x2="%s" y2="%s" %s/>',
        [F6(Lines[I].X1), F6(Height - Lines[I].Y1), F6(Lines[I].X2), F6(Height - Lines[I].Y2), W]));
    end;
    L.Add('</g>');
    L.Add('<g font-family="DejaVu Sans, Arial, sans-serif" fill="black">');
    for I := 0 to High(Texts) do
      if Texts[I].Angle <> 0 then
        L.Add(Format('<text x="%s" y="%s" font-size="%s" transform="rotate(%s %s %s)">%s</text>',
          [F6(Texts[I].X), F6(Height - Texts[I].Y), F6(Texts[I].H * 1.4), F6(-Texts[I].Angle),
           F6(Texts[I].X), F6(Height - Texts[I].Y), XmlEsc(Texts[I].Text)]))
      else
        L.Add(Format('<text x="%s" y="%s" font-size="%s">%s</text>',
          [F6(Texts[I].X), F6(Height - Texts[I].Y), F6(Texts[I].H * 1.4), XmlEsc(Texts[I].Text)]));
    L.Add('</g>');
    L.Add('</svg>');
    try
      L.WriteBOM := False;
      L.SaveToFile(AFileName, TEncoding.UTF8);
      Result := True;
    except
      on E: Exception do begin AError := E.Message; Result := False; end;
    end;
  finally
    L.Free;
  end;
end;

{ ---------------- montagem ---------------- }

function CadMakeDrawing(const Meshes: array of TCadMesh; const Info: TCadDrawingInfo): TCadDrawing;
const
  SCALES: array[0..10] of Double = (10, 5, 2, 1, 0.5, 0.2, 0.1, 0.05, 0.02, 0.01, 0.005);
  SCALE_TXT: array[0..10] of string = ('10:1', '5:1', '2:1', '1:1', '1:2', '1:5', '1:10', '1:20', '1:50',
    '1:100', '1:200');
  MARGIN = 10;
  TB_H = 28;      { altura do carimbo }
  GAP = 25;       { espaco entre vistas (cotas) }
var
  S: array[TView] of TSegs; N: array[TView] of Integer; V: TView; I, Si: Integer;
  MinX, MinY, MaxX, MaxY: array[TView] of Double; Box: TCadBox3; Sc, AreaW, AreaH, NeedW, NeedH: Double;
  Ox, Oy: array[TView] of Double; Fx, Fy, Ix, Iy, Tx, Ty, X0, Y0: Double;

  procedure DrawView(Vw: TView);
  var K: Integer;
  begin
    for K := 0 to N[Vw] - 1 do
      Result.AddLine(Ox[Vw] + (S[Vw][K].A.X - MinX[Vw]) * Sc, Oy[Vw] + (S[Vw][K].A.Y - MinY[Vw]) * Sc,
        Ox[Vw] + (S[Vw][K].B.X - MinX[Vw]) * Sc, Oy[Vw] + (S[Vw][K].B.Y - MinY[Vw]) * Sc, 'VISIVEL');
  end;

  { cota horizontal abaixo (Below) ou acima da vista }
  procedure HDim(Vw: TView; Value: Double; Below: Boolean);
  var X1, X2, Y, Yr: Double;
  begin
    X1 := Ox[Vw]; X2 := Ox[Vw] + (MaxX[Vw] - MinX[Vw]) * Sc;
    if Below then begin Yr := Oy[Vw]; Y := Yr - 8; end
    else begin Yr := Oy[Vw] + (MaxY[Vw] - MinY[Vw]) * Sc; Y := Yr + 8; end;
    Result.AddLine(X1, Yr, X1, Y + IfThen(Below, -2, 2), 'COTA');
    Result.AddLine(X2, Yr, X2, Y + IfThen(Below, -2, 2), 'COTA');
    Result.AddLine(X1, Y, X2, Y, 'COTA');
    Result.AddLine(X1, Y, X1 + 2.5, Y + 0.8, 'COTA'); Result.AddLine(X1, Y, X1 + 2.5, Y - 0.8, 'COTA');
    Result.AddLine(X2, Y, X2 - 2.5, Y + 0.8, 'COTA'); Result.AddLine(X2, Y, X2 - 2.5, Y - 0.8, 'COTA');
    Result.AddText((X1 + X2) / 2 - Length(Num(Value)) * 0.9, Y + 1, 2.5, Num(Value), 'COTA');
  end;

  { cota vertical a esquerda da vista }
  procedure VDim(Vw: TView; Value: Double);
  var Y1, Y2, X, Xr: Double;
  begin
    Y1 := Oy[Vw]; Y2 := Oy[Vw] + (MaxY[Vw] - MinY[Vw]) * Sc;
    Xr := Ox[Vw]; X := Xr - 8;
    Result.AddLine(Xr, Y1, X - 2, Y1, 'COTA');
    Result.AddLine(Xr, Y2, X - 2, Y2, 'COTA');
    Result.AddLine(X, Y1, X, Y2, 'COTA');
    Result.AddLine(X, Y1, X - 0.8, Y1 + 2.5, 'COTA'); Result.AddLine(X, Y1, X + 0.8, Y1 + 2.5, 'COTA');
    Result.AddLine(X, Y2, X - 0.8, Y2 - 2.5, 'COTA'); Result.AddLine(X, Y2, X + 0.8, Y2 - 2.5, 'COTA');
    Result.AddText(X - 1, (Y1 + Y2) / 2 - Length(Num(Value)) * 0.9, 2.5, Num(Value), 'COTA', 90);
  end;

begin
  Result := TCadDrawing.Create;
  if Info.SheetA3 then begin Result.Width := 420; Result.Height := 297; end
  else begin Result.Width := 297; Result.Height := 210; end;
  Box := BoxEmpty;
  for V in [vFront, vTop, vLeft, vIso] do
  begin
    S[V] := nil; N[V] := 0;
    for I := 0 to High(Meshes) do
      if Meshes[I] <> nil then MeshSegments(Meshes[I], V, S[V], N[V]);
    Bounds(S[V], N[V], MinX[V], MinY[V], MaxX[V], MaxY[V]);
  end;
  for I := 0 to High(Meshes) do
    if Meshes[I] <> nil then BoxAdd(Box, Meshes[I].Bounds.Min);
  for I := 0 to High(Meshes) do
    if Meshes[I] <> nil then BoxAdd(Box, Meshes[I].Bounds.Max);
  if Box.Empty then raise Exception.Create('A peça não tem corpo para desenhar.');
  Result.SizeX := Box.Max.X - Box.Min.X;
  Result.SizeY := Box.Max.Y - Box.Min.Y;
  Result.SizeZ := Box.Max.Z - Box.Min.Z;
  { escala: frontal + lateral lado a lado, superior abaixo; isometrica no canto }
  AreaW := Result.Width - 2 * MARGIN - 2 * GAP;
  AreaH := Result.Height - 2 * MARGIN - TB_H - 2 * GAP;
  NeedW := (MaxX[vFront] - MinX[vFront]) + (MaxX[vLeft] - MinX[vLeft]) + (MaxX[vIso] - MinX[vIso]);
  NeedH := Max((MaxY[vFront] - MinY[vFront]) + (MaxY[vTop] - MinY[vTop]), MaxY[vIso] - MinY[vIso]);
  Si := High(SCALES);
  for I := 0 to High(SCALES) do
    if (NeedW * SCALES[I] <= AreaW) and (NeedH * SCALES[I] <= AreaH) then
    begin
      Si := I;
      Break;
    end;
  Sc := SCALES[Si];
  Result.Scale := Sc;
  Result.ScaleText := SCALE_TXT[Si];
  Result.FitsSheet := True;
  Result.SuggestedScale := Sc;
  if Info.SheetA3 then Result.SuggestedSize := ssA3 else Result.SuggestedSize := ssA4;
  { posicoes (1o diedro): frontal em cima a esquerda, superior abaixo, lateral esquerda a direita }
  X0 := MARGIN + GAP;
  Y0 := MARGIN + TB_H + GAP;
  Fx := X0;
  Fy := Y0 + (MaxY[vTop] - MinY[vTop]) * Sc + GAP;
  Ox[vFront] := Fx; Oy[vFront] := Fy;
  Ox[vTop] := Fx; Oy[vTop] := Y0;
  Ox[vLeft] := Fx + (MaxX[vFront] - MinX[vFront]) * Sc + GAP; Oy[vLeft] := Fy;
  Ix := Ox[vLeft] + (MaxX[vLeft] - MinX[vLeft]) * Sc + GAP;
  Iy := Y0;
  Ox[vIso] := Ix; Oy[vIso] := Iy;
  for V in [vFront, vTop, vLeft, vIso] do DrawView(V);
  HDim(vFront, Result.SizeX, False);
  VDim(vFront, Result.SizeY);
  VDim(vTop, Result.SizeZ);
  HDim(vLeft, Result.SizeZ, False);
  Result.AddText(Ox[vFront], Oy[vFront] - 6, 2.5, 'FRONTAL', 'FOLHA');
  Result.AddText(Ox[vTop], Oy[vTop] - 6, 2.5, 'SUPERIOR', 'FOLHA');
  Result.AddText(Ox[vLeft], Oy[vLeft] - 6, 2.5, 'LATERAL ESQUERDA', 'FOLHA');
  Result.AddText(Ox[vIso], Oy[vIso] - 6, 2.5, 'ISOMÉTRICA', 'FOLHA');
  { moldura e carimbo }
  Result.AddLine(MARGIN, MARGIN, Result.Width - MARGIN, MARGIN, 'FOLHA');
  Result.AddLine(Result.Width - MARGIN, MARGIN, Result.Width - MARGIN, Result.Height - MARGIN, 'FOLHA');
  Result.AddLine(Result.Width - MARGIN, Result.Height - MARGIN, MARGIN, Result.Height - MARGIN, 'FOLHA');
  Result.AddLine(MARGIN, Result.Height - MARGIN, MARGIN, MARGIN, 'FOLHA');
  Tx := Result.Width - MARGIN - 170;
  Ty := MARGIN;
  Result.AddLine(Tx, Ty, Tx, Ty + TB_H, 'FOLHA');
  Result.AddLine(Tx, Ty + TB_H, Result.Width - MARGIN, Ty + TB_H, 'FOLHA');
  Result.AddLine(Tx, Ty + TB_H / 2, Result.Width - MARGIN, Ty + TB_H / 2, 'FOLHA');
  Result.AddLine(Tx + 110, Ty, Tx + 110, Ty + TB_H, 'FOLHA');
  Result.AddText(Tx + 2, Ty + TB_H - 9, 4, Info.Title, 'FOLHA');
  Result.AddText(Tx + 2, Ty + 4, 2.5, 'Material: ' + Info.Material, 'FOLHA');
  Result.AddText(Tx + 112, Ty + TB_H - 9, 2.5, 'Escala ' + Result.ScaleText + '  mm', 'FOLHA');
  Result.AddText(Tx + 112, Ty + 4, 2.5, FormatDateTime('dd"/"mm"/"yyyy', Now), 'FOLHA');
  Result.AddText(Tx + 135, Ty + 4, 2.5, '1º diedro', 'FOLHA');
  if Info.Author <> '' then
    Result.AddText(Tx + 2, Ty + TB_H / 2 + 2, 2.5, Info.Author, 'FOLHA');
end;

function CadInitDefaultSheet(const Meshes: array of TCadMesh; Sheet: TCadSheet;
  const Title, Material: string): Boolean;
const
  MARGIN = 10;
  TB_H = 28;
  GAP = 25;
var
  S: array[dvkFront..dvkIso] of TSegs;
  N: array[dvkFront..dvkIso] of Integer;
  MinX, MinY, MaxX, MaxY: array[dvkFront..dvkIso] of Double;
  V: TCadDrawViewKind;
  I: Integer;
  Sz: TCadSheetSize;
  W, H, AreaW, AreaH, NeedW, NeedH, Sc: Double;
  FW, FH, TW, TH, LW, LH, IW, IH: Double;
  X0, Y0, Fx, Fy, Lx, Ix, Iy: Double;
  VF: TCadSheetView;
  Found: Boolean;
begin
  Result := False;
  if Sheet = nil then Exit;
  for V := Low(TCadDrawViewKind) to High(TCadDrawViewKind) do
  begin
    S[V] := nil; N[V] := 0;
  end;
  for V in [dvkFront, dvkTop, dvkLeft, dvkIso] do
  begin
    for I := 0 to High(Meshes) do
      if Meshes[I] <> nil then MeshSegments(Meshes[I], V, S[V], N[V]);
    Bounds(S[V], N[V], MinX[V], MinY[V], MaxX[V], MaxY[V]);
  end;
  if (N[dvkFront] = 0) and (N[dvkTop] = 0) and (N[dvkLeft] = 0) and (N[dvkIso] = 0) then Exit;
  FW := MaxX[dvkFront] - MinX[dvkFront]; FH := MaxY[dvkFront] - MinY[dvkFront];
  TW := MaxX[dvkTop] - MinX[dvkTop]; TH := MaxY[dvkTop] - MinY[dvkTop];
  LW := MaxX[dvkLeft] - MinX[dvkLeft]; LH := MaxY[dvkLeft] - MinY[dvkLeft];
  IW := MaxX[dvkIso] - MinX[dvkIso]; IH := MaxY[dvkIso] - MinY[dvkIso];
  NeedW := FW + LW + IW;
  NeedH := Max(FH + TH, IH);
  Sheet.ClearViews;
  Sheet.Size := ssA4;
  Sheet.Orient := soLandscape;
  Sheet.Diedro := drFirst;
  Sheet.AutoScale := True;
  Sheet.Scale := CAD_STD_SCALES[High(CAD_STD_SCALES)];
  Found := False;
  for Sz := ssA4 to ssA0 do
  begin
    Sheet.Size := Sz;
    Sheet.PaperSizeMM(W, H);
    AreaW := W - 2 * MARGIN - 2 * GAP;
    AreaH := H - 2 * MARGIN - TB_H - 2 * GAP;
    for I := 0 to High(CAD_STD_SCALES) do
      if (NeedW * CAD_STD_SCALES[I] <= AreaW) and (NeedH * CAD_STD_SCALES[I] <= AreaH) then
      begin
        Sheet.Scale := CAD_STD_SCALES[I];
        Found := True;
        Break;
      end;
    if Found then Break;
  end;
  Sc := Sheet.Scale;
  Sheet.TitleBlock.Title := Title;
  Sheet.TitleBlock.Material := Material;
  X0 := MARGIN + GAP;
  Y0 := MARGIN + TB_H + GAP;
  Fx := X0 + FW * Sc * 0.5;
  Fy := Y0 + TH * Sc + GAP + FH * Sc * 0.5;
  Lx := X0 + FW * Sc + GAP + LW * Sc * 0.5;
  Ix := Lx + LW * Sc * 0.5 + GAP + IW * Sc * 0.5;
  Iy := Y0 + IH * Sc * 0.5;
  VF := Sheet.AddView(dvkFront, Fx, Fy, 0);
  Sheet.AddView(dvkTop, Fx, Y0 + TH * Sc * 0.5, VF.Id);
  Sheet.AddView(dvkLeft, Lx, Fy, VF.Id);
  Sheet.AddView(dvkIso, Ix, Iy, 0);
  Result := True;
end;

function CadMakeDrawing(const Meshes: array of TCadMesh; Sheet: TCadSheet;
  Cache: TCadDrawingCache): TCadDrawing;
const
  MARGIN = 10;
  TB_H = 28;
var
  LocalCache: TCadDrawingCache;
  UseCache: TCadDrawingCache;
  VKind: TCadDrawViewKind;
  Box: TCadBox3;
  I, K, VI, SI, DI: Integer;
  SV: TCadSheetView;
  VB: TCadViewBounds;
  Sec: TCadSheetSection;
  Det: TCadSheetDetail;
  PSegs: THlrSegs;
  HArea, SMinX, SMinY, SMaxX, SMaxY: Double;
  Sc, VW, VH, Ox, Oy, Tx, Ty: Double;
  SX1, SY1, SX2, SY2, DX, DY, LLen, NX, NY: Double;
  AllFit, Hid: Boolean;
  NeedW, NeedH, AreaW, AreaH: Double;
  Sz: TCadSheetSize;
  DimLayer: string;

  function ViewFits(MinVX, MinVY, MaxVX, MaxVY, DW, DH: Double): Boolean;
  begin
    Result := (MinVX >= MARGIN) and (MaxVX <= DW - MARGIN) and
              (MinVY >= MARGIN + 6) and (MaxVY <= DH - MARGIN);
    if Result and (MaxVX > DW - MARGIN - 170) and (MinVY < MARGIN + TB_H) then
      Result := False;
  end;

begin
  Result := TCadDrawing.Create;
  if Sheet = nil then Exit;
  Sheet.PaperSizeMM(Result.Width, Result.Height);
  Result.Scale := Sheet.Scale;
  Result.ScaleText := CadFormatScale(Sheet.Scale);

  LocalCache := nil;
  if Cache <> nil then UseCache := Cache
  else
  begin
    LocalCache := TCadDrawingCache.Create;
    UseCache := LocalCache;
  end;
  try
  if not UseCache.Valid then
  begin
    Box := BoxEmpty;
    UseCache.HasOpenMesh := False;
    for I := 0 to High(Meshes) do
      if Meshes[I] <> nil then
      begin
        BoxAdd(Box, Meshes[I].Bounds.Min);
        BoxAdd(Box, Meshes[I].Bounds.Max);
        if not Meshes[I].IsClosed then UseCache.HasOpenMesh := True;
      end;
    if Box.Empty then raise Exception.Create('A peça não tem corpo para desenhar.');
    UseCache.SizeX := Box.Max.X - Box.Min.X;
    UseCache.SizeY := Box.Max.Y - Box.Min.Y;
    UseCache.SizeZ := Box.Max.Z - Box.Min.Z;
    UseCache.Valid := True;
  end;
  Result.HasOpenMesh := UseCache.HasOpenMesh;
  Result.SizeX := UseCache.SizeX;
  Result.SizeY := UseCache.SizeY;
  Result.SizeZ := UseCache.SizeZ;

  SetLength(Result.ViewBounds, Sheet.ViewCount);
  AllFit := True;
  NeedW := 0; NeedH := 0;
  for VI := 0 to Sheet.ViewCount - 1 do
  begin
    SV := Sheet.View(VI);
    VKind := SV.Kind;
    Hid := SV.ShowHidden;
    if not UseCache.HComputed[VKind, Hid] then
    begin
      CadComputeViewHLR(Meshes, VKind, Hid, UseCache.HSegs[VKind, Hid],
        UseCache.HMinX[VKind, Hid], UseCache.HMinY[VKind, Hid],
        UseCache.HMaxX[VKind, Hid], UseCache.HMaxY[VKind, Hid]);
      UseCache.HComputed[VKind, Hid] := True;
    end;
    Sc := Sheet.EffectiveViewScale(SV);
    VW := (UseCache.HMaxX[VKind, Hid] - UseCache.HMinX[VKind, Hid]) * Sc;
    VH := (UseCache.HMaxY[VKind, Hid] - UseCache.HMinY[VKind, Hid]) * Sc;
    Ox := SV.X - VW * 0.5;
    Oy := SV.Y - VH * 0.5;
    Result.ViewBounds[VI].ViewId := SV.Id;
    Result.ViewBounds[VI].Kind := VKind;
    Result.ViewBounds[VI].MinX := Ox;
    Result.ViewBounds[VI].MinY := Oy;
    Result.ViewBounds[VI].MaxX := Ox + VW;
    Result.ViewBounds[VI].MaxY := Oy + VH;
    Result.ViewBounds[VI].OrigMinX := UseCache.HMinX[VKind, Hid];
    Result.ViewBounds[VI].OrigMinY := UseCache.HMinY[VKind, Hid];
    Result.ViewBounds[VI].CenterX := SV.X;
    Result.ViewBounds[VI].CenterY := SV.Y;
    Result.ViewBounds[VI].Valid := (Length(UseCache.HSegs[VKind, Hid]) > 0) and not SV.FaceLost;
    if not ViewFits(Ox, Oy, Ox + VW, Oy + VH, Result.Width, Result.Height) then
      AllFit := False;
    NeedW := Max(NeedW, UseCache.HMaxX[VKind, Hid] - UseCache.HMinX[VKind, Hid]);
    NeedH := Max(NeedH, UseCache.HMaxY[VKind, Hid] - UseCache.HMinY[VKind, Hid]);

    for K := 0 to High(UseCache.HSegs[VKind, Hid]) do
      Result.AddLine(
        Ox + (UseCache.HSegs[VKind, Hid][K].X1 - UseCache.HMinX[VKind, Hid]) * Sc,
        Oy + (UseCache.HSegs[VKind, Hid][K].Y1 - UseCache.HMinY[VKind, Hid]) * Sc,
        Ox + (UseCache.HSegs[VKind, Hid][K].X2 - UseCache.HMinX[VKind, Hid]) * Sc,
        Oy + (UseCache.HSegs[VKind, Hid][K].Y2 - UseCache.HMinY[VKind, Hid]) * Sc,
        UseCache.HSegs[VKind, Hid][K].Layer, SV.Id);
    Result.AddText(Ox, Oy - 5.5, 2.5,
      UTF8Encode(WideUpperCase(UTF8Decode(CAD_VIEW_KIND_NAMES[VKind]))), 'FOLHA', 0, SV.Id);
  end;

  { Cortes (A-A) }
  for SI := 0 to Sheet.SectionCount - 1 do
  begin
    Sec := Sheet.Section(SI);
    SV := Sheet.FindViewById(Sec.ParentViewId);
    if SV = nil then Continue;
    VKind := SV.Kind;
    Hid := SV.ShowHidden;
    Sc := Sheet.EffectiveViewScale(SV);
    VW := (UseCache.HMaxX[VKind, Hid] - UseCache.HMinX[VKind, Hid]) * Sc;
    VH := (UseCache.HMaxY[VKind, Hid] - UseCache.HMinY[VKind, Hid]) * Sc;
    Ox := SV.X - VW * 0.5;
    Oy := SV.Y - VH * 0.5;
    SX1 := Ox + (Sec.X1 - UseCache.HMinX[VKind, Hid]) * Sc;
    SY1 := Oy + (Sec.Y1 - UseCache.HMinY[VKind, Hid]) * Sc;
    SX2 := Ox + (Sec.X2 - UseCache.HMinX[VKind, Hid]) * Sc;
    SY2 := Oy + (Sec.Y2 - UseCache.HMinY[VKind, Hid]) * Sc;
    Result.AddLine(SX1, SY1, SX2, SY2, 'CORTE', SV.Id);
    LLen := Hypot(SX2 - SX1, SY2 - SY1);
    if LLen > 1e-3 then
    begin
      DX := (SX2 - SX1) / LLen; DY := (SY2 - SY1) / LLen;
      NX := -DY; NY := DX;
      if Sec.FlipSide then begin NX := -NX; NY := -NY; end;
      Result.AddLine(SX1, SY1, SX1 + NX * 6, SY1 + NY * 6, 'CORTE', SV.Id);
      Result.AddLine(SX2, SY2, SX2 + NX * 6, SY2 + NY * 6, 'CORTE', SV.Id);
      Result.AddText(SX1 + NX * 7 - 1.5, SY1 + NY * 7, 3.0, Sec.Name, 'CORTE', 0, SV.Id);
      Result.AddText(SX2 + NX * 7 - 1.5, SY2 + NY * 7, 3.0, Sec.Name, 'CORTE', 0, SV.Id);
    end;

    CadComputeSectionCut(Meshes, VKind, Sec.X1, Sec.Y1, Sec.X2, Sec.Y2,
      Sec.FlipSide, Sec.NoHatch, PSegs, HArea, SMinX, SMinY, SMaxX, SMaxY);
    if Length(PSegs) > 0 then
    begin
      if Sec.Scale > 0 then Sc := Sec.Scale else Sc := Sheet.Scale;
      VW := (SMaxX - SMinX) * Sc;
      VH := (SMaxY - SMinY) * Sc;
      Ox := Sec.TargetX - VW * 0.5;
      Oy := Sec.TargetY - VH * 0.5;
      for K := 0 to High(PSegs) do
        Result.AddLine(
          Ox + (PSegs[K].X1 - SMinX) * Sc,
          Oy + (PSegs[K].Y1 - SMinY) * Sc,
          Ox + (PSegs[K].X2 - SMinX) * Sc,
          Oy + (PSegs[K].Y2 - SMinY) * Sc,
          PSegs[K].Layer, Sec.Id);
      Result.AddText(Ox, Oy - 5.5, 2.5, Format('CORTE %s-%s', [Sec.Name, Sec.Name]), 'FOLHA', 0, Sec.Id);
      I := Length(Result.ViewBounds);
      SetLength(Result.ViewBounds, I + 1);
      Result.ViewBounds[I].ViewId := Sec.Id;
      Result.ViewBounds[I].Kind := dvkFront;
      Result.ViewBounds[I].MinX := Ox;
      Result.ViewBounds[I].MinY := Oy;
      Result.ViewBounds[I].MaxX := Ox + VW;
      Result.ViewBounds[I].MaxY := Oy + VH;
      Result.ViewBounds[I].CenterX := Sec.TargetX;
      Result.ViewBounds[I].CenterY := Sec.TargetY;
      Result.ViewBounds[I].Valid := True;
    end;
  end;

  { Detalhes }
  for DI := 0 to Sheet.DetailCount - 1 do
  begin
    Det := Sheet.Detail(DI);
    SV := Sheet.FindViewById(Det.ParentViewId);
    if SV = nil then Continue;
    VKind := SV.Kind;
    Hid := SV.ShowHidden;
    Sc := Sheet.EffectiveViewScale(SV);
    VW := (UseCache.HMaxX[VKind, Hid] - UseCache.HMinX[VKind, Hid]) * Sc;
    VH := (UseCache.HMaxY[VKind, Hid] - UseCache.HMinY[VKind, Hid]) * Sc;
    Ox := SV.X - VW * 0.5;
    Oy := SV.Y - VH * 0.5;
    SX1 := Ox + (Det.CenterX - UseCache.HMinX[VKind, Hid]) * Sc;
    SY1 := Oy + (Det.CenterY - UseCache.HMinY[VKind, Hid]) * Sc;
    { circulo de 24 segmentos na vista pai }
    for K := 0 to 23 do
      Result.AddLine(
        SX1 + Det.Radius * Sc * Cos(K * 2 * Pi / 24),
        SY1 + Det.Radius * Sc * Sin(K * 2 * Pi / 24),
        SX1 + Det.Radius * Sc * Cos((K + 1) * 2 * Pi / 24),
        SY1 + Det.Radius * Sc * Sin((K + 1) * 2 * Pi / 24),
        'CORTE', SV.Id);
    Result.AddText(SX1 + Det.Radius * Sc + 1.5, SY1 + Det.Radius * Sc * 0.5, 2.8, Det.Name, 'CORTE', 0, SV.Id);

    { vista ampliada do detalhe: recorta na borda do circulo }
    for K := 0 to High(UseCache.HSegs[VKind, Hid]) do
    begin
      SX1 := UseCache.HSegs[VKind, Hid][K].X1 - Det.CenterX;
      SY1 := UseCache.HSegs[VKind, Hid][K].Y1 - Det.CenterY;
      SX2 := UseCache.HSegs[VKind, Hid][K].X2 - Det.CenterX;
      SY2 := UseCache.HSegs[VKind, Hid][K].Y2 - Det.CenterY;
      DX := SX2 - SX1; DY := SY2 - SY1;
      LLen := DX * DX + DY * DY;
      if LLen < 1e-8 then Continue;
      { intersecao reta-circulo: t1..t2 em [0, 1] }
      NX := 2.0 * (SX1 * DX + SY1 * DY);
      NY := SX1 * SX1 + SY1 * SY1 - Det.Radius * Det.Radius;
      Tx := NX * NX - 4.0 * LLen * NY;
      if Tx < 0 then Continue;
      Tx := Sqrt(Tx);
      VW := Max(0.0, (-NX - Tx) / (2.0 * LLen));
      VH := Min(1.0, (-NX + Tx) / (2.0 * LLen));
      if VH > VW + 1e-4 then
        Result.AddLine(
          Det.TargetX + (SX1 + VW * DX) * Det.Scale,
          Det.TargetY + (SY1 + VW * DY) * Det.Scale,
          Det.TargetX + (SX1 + VH * DX) * Det.Scale,
          Det.TargetY + (SY1 + VH * DY) * Det.Scale,
          UseCache.HSegs[VKind, Hid][K].Layer, Det.Id);
    end;
    { circulo de borda do detalhe ampliado }
    for K := 0 to 23 do
      Result.AddLine(
        Det.TargetX + Det.Radius * Det.Scale * Cos(K * 2 * Pi / 24),
        Det.TargetY + Det.Radius * Det.Scale * Sin(K * 2 * Pi / 24),
        Det.TargetX + Det.Radius * Det.Scale * Cos((K + 1) * 2 * Pi / 24),
        Det.TargetY + Det.Radius * Det.Scale * Sin((K + 1) * 2 * Pi / 24),
        'FOLHA', Det.Id);
    Result.AddText(Det.TargetX - Det.Radius * Det.Scale, Det.TargetY - Det.Radius * Det.Scale - 5.5, 2.5,
      Format('DETALHE %s (%s)', [Det.Name, CadFormatScale(Det.Scale)]), 'FOLHA', 0, Det.Id);
    I := Length(Result.ViewBounds);
    SetLength(Result.ViewBounds, I + 1);
    Result.ViewBounds[I].ViewId := Det.Id;
    Result.ViewBounds[I].Kind := dvkFront;
    Result.ViewBounds[I].MinX := Det.TargetX - Det.Radius * Det.Scale;
    Result.ViewBounds[I].MinY := Det.TargetY - Det.Radius * Det.Scale;
    Result.ViewBounds[I].MaxX := Det.TargetX + Det.Radius * Det.Scale;
    Result.ViewBounds[I].MaxY := Det.TargetY + Det.Radius * Det.Scale;
    Result.ViewBounds[I].CenterX := Det.TargetX;
    Result.ViewBounds[I].CenterY := Det.TargetY;
    Result.ViewBounds[I].Valid := True;
  end;

  { Cotas, tolerancias geometricas e acabamento }
  for DI := 0 to Sheet.DimCount - 1 do
  begin
    if not Result.FindViewBounds(Sheet.Dim(DI).ViewId, VB) then Continue;
    SV := Sheet.FindViewById(Sheet.Dim(DI).ViewId);
    if SV = nil then Continue;
    Sc := Sheet.EffectiveViewScale(SV);
    SX1 := VB.MinX + (Sheet.Dim(DI).X1 - VB.OrigMinX) * Sc;
    SY1 := VB.MinY + (Sheet.Dim(DI).Y1 - VB.OrigMinY) * Sc;
    SX2 := VB.MinX + (Sheet.Dim(DI).X2 - VB.OrigMinX) * Sc;
    SY2 := VB.MinY + (Sheet.Dim(DI).Y2 - VB.OrigMinY) * Sc;
    if Sheet.Dim(DI).RefLost then DimLayer := 'COTA_PERDIDA' else DimLayer := 'COTA';
    case Sheet.Dim(DI).DimKind of
      sdkLinearH:
        begin
          Tx := (SY1+SY2)*0.5+Sheet.Dim(DI).OffsetMM;
          Result.AddLine(SX1, SY1, SX1, Tx + IfThen(Tx >= SY1, 2, -2), DimLayer, Sheet.Dim(DI).Id);
          Result.AddLine(SX2, SY2, SX2, Tx + IfThen(Tx >= SY2, 2, -2), DimLayer, Sheet.Dim(DI).Id);
          Result.AddLine(SX1, Tx, SX2, Tx, DimLayer, Sheet.Dim(DI).Id);
          Result.AddLine(SX1 - 1, Tx - 1, SX1 + 1, Tx + 1, DimLayer, Sheet.Dim(DI).Id);
          Result.AddLine(SX2 - 1, Tx - 1, SX2 + 1, Tx + 1, DimLayer, Sheet.Dim(DI).Id);
          Result.AddText((SX1 + SX2) * 0.5 + Sheet.Dim(DI).TextX - 4,
            Tx + 1.2 + Sheet.Dim(DI).TextY, 2.5, Sheet.Dim(DI).FormatLabel, DimLayer, 0, Sheet.Dim(DI).Id);
        end;
      sdkLinearV:
        begin
          Tx := (SX1+SX2)*0.5+Sheet.Dim(DI).OffsetMM;
          Result.AddLine(SX1, SY1, Tx + IfThen(Tx >= SX1, 2, -2), SY1, DimLayer, Sheet.Dim(DI).Id);
          Result.AddLine(SX2, SY2, Tx + IfThen(Tx >= SX2, 2, -2), SY2, DimLayer, Sheet.Dim(DI).Id);
          Result.AddLine(Tx, SY1, Tx, SY2, DimLayer, Sheet.Dim(DI).Id);
          Result.AddLine(Tx - 1, SY1 - 1, Tx + 1, SY1 + 1, DimLayer, Sheet.Dim(DI).Id);
          Result.AddLine(Tx - 1, SY2 - 1, Tx + 1, SY2 + 1, DimLayer, Sheet.Dim(DI).Id);
          Result.AddText(Tx - 1.2 + Sheet.Dim(DI).TextX,
            (SY1 + SY2) * 0.5 + Sheet.Dim(DI).TextY - 3, 2.5, Sheet.Dim(DI).FormatLabel, DimLayer, 90, Sheet.Dim(DI).Id);
        end;
    else
      begin
        Result.AddLine(SX1, SY1, SX2 + Sheet.Dim(DI).TextX, SY2 + Sheet.Dim(DI).TextY, DimLayer, Sheet.Dim(DI).Id);
        Result.AddText(SX2 + Sheet.Dim(DI).TextX + 1.5, SY2 + Sheet.Dim(DI).TextY + 1.0,
          2.5, Sheet.Dim(DI).FormatLabel, DimLayer, 0, Sheet.Dim(DI).Id);
      end;
    end;
  end;

  for DI := 0 to Sheet.GeomTolCount - 1 do
  begin
    if not Result.FindViewBounds(Sheet.GeomTol(DI).ViewId, VB) then Continue;
    SV := Sheet.FindViewById(Sheet.GeomTol(DI).ViewId);
    if SV = nil then Continue;
    Sc := Sheet.EffectiveViewScale(SV);
    SX1 := VB.MinX + (Sheet.GeomTol(DI).X - VB.OrigMinX) * Sc;
    SY1 := VB.MinY + (Sheet.GeomTol(DI).Y - VB.OrigMinY) * Sc;
    Result.AddLine(SX1, SY1, SX1 + 28, SY1, 'COTA', Sheet.GeomTol(DI).Id);
    Result.AddLine(SX1 + 28, SY1, SX1 + 28, SY1 + 6, 'COTA', Sheet.GeomTol(DI).Id);
    Result.AddLine(SX1 + 28, SY1 + 6, SX1, SY1 + 6, 'COTA', Sheet.GeomTol(DI).Id);
    Result.AddLine(SX1, SY1 + 6, SX1, SY1, 'COTA', Sheet.GeomTol(DI).Id);
    case Sheet.GeomTol(DI).Kind of
      gtkFlatness: DimLayer := '⏥';
      gtkPerp: DimLayer := '⊥';
      gtkParallel: DimLayer := '∥';
      gtkConcentric: DimLayer := '◎';
    else
      DimLayer := '⌖';
    end;
    Result.AddText(SX1 + 1.5, SY1 + 1.5, 2.5,
      Format('%s %.2f %s', [DimLayer, Sheet.GeomTol(DI).Value, Sheet.GeomTol(DI).DatumA]), 'COTA', 0, Sheet.GeomTol(DI).Id);
  end;

  for DI := 0 to Sheet.FinishCount - 1 do
  begin
    if not Result.FindViewBounds(Sheet.Finish(DI).ViewId, VB) then Continue;
    SV := Sheet.FindViewById(Sheet.Finish(DI).ViewId);
    if SV = nil then Continue;
    Sc := Sheet.EffectiveViewScale(SV);
    SX1 := VB.MinX + (Sheet.Finish(DI).X - VB.OrigMinX) * Sc;
    SY1 := VB.MinY + (Sheet.Finish(DI).Y - VB.OrigMinY) * Sc;
    Result.AddLine(SX1 - 2, SY1 + 3, SX1, SY1, 'COTA', Sheet.Finish(DI).Id);
    Result.AddLine(SX1, SY1, SX1 + 4, SY1 + 7, 'COTA', Sheet.Finish(DI).Id);
    Result.AddText(SX1 + 4.5, SY1 + 4.5, 2.3, Format('Ra %.1f', [Sheet.Finish(DI).Ra]), 'COTA', 0, Sheet.Finish(DI).Id);
  end;

  Result.FitsSheet := AllFit;
  Result.SuggestedScale := Sheet.Scale;
  Result.SuggestedSize := Sheet.Size;
  if not AllFit then
  begin
    AreaW := Result.Width - 2 * MARGIN - 40;
    AreaH := Result.Height - 2 * MARGIN - TB_H - 40;
    for I := 0 to High(CAD_STD_SCALES) do
      if (CAD_STD_SCALES[I] < Sheet.Scale - 1e-6) and
         (NeedW * CAD_STD_SCALES[I] <= AreaW) and (NeedH * CAD_STD_SCALES[I] <= AreaH) then
      begin
        Result.SuggestedScale := CAD_STD_SCALES[I];
        Break;
      end;
    for Sz := Sheet.Size to ssA0 do
      if Sz > Sheet.Size then
      begin
        Result.SuggestedSize := Sz;
        Break;
      end;
  end;

  { moldura e carimbo }
  Result.AddLine(MARGIN, MARGIN, Result.Width - MARGIN, MARGIN, 'FOLHA');
  Result.AddLine(Result.Width - MARGIN, MARGIN, Result.Width - MARGIN, Result.Height - MARGIN, 'FOLHA');
  Result.AddLine(Result.Width - MARGIN, Result.Height - MARGIN, MARGIN, Result.Height - MARGIN, 'FOLHA');
  Result.AddLine(MARGIN, Result.Height - MARGIN, MARGIN, MARGIN, 'FOLHA');
  Tx := Result.Width - MARGIN - 170;
  Ty := MARGIN;
  Result.AddLine(Tx, Ty, Tx, Ty + TB_H, 'FOLHA');
  Result.AddLine(Tx, Ty + TB_H, Result.Width - MARGIN, Ty + TB_H, 'FOLHA');
  Result.AddLine(Tx, Ty + TB_H / 2, Result.Width - MARGIN, Ty + TB_H / 2, 'FOLHA');
  Result.AddLine(Tx + 110, Ty, Tx + 110, Ty + TB_H, 'FOLHA');
  Result.AddText(Tx + 2, Ty + TB_H - 9, 4, Sheet.TitleBlock.Title, 'FOLHA');
  if Sheet.TitleBlock.GeneralTol <> '' then
    Result.AddText(Tx + 2, Ty + 4, 2.5, 'Material: ' + Sheet.TitleBlock.Material +
      '  •  ' + Sheet.TitleBlock.GeneralTol, 'FOLHA')
  else
    Result.AddText(Tx + 2, Ty + 4, 2.5, 'Material: ' + Sheet.TitleBlock.Material, 'FOLHA');
  Result.AddText(Tx + 112, Ty + TB_H - 9, 2.5, 'Escala ' + Result.ScaleText + '  mm', 'FOLHA');
  Result.AddText(Tx + 112, Ty + 4, 2.5, FormatDateTime('dd"/"mm"/"yyyy', Now), 'FOLHA');
  if Sheet.Diedro = drThird then
    Result.AddText(Tx + 135, Ty + 4, 2.5, '3º diedro', 'FOLHA')
  else
    Result.AddText(Tx + 135, Ty + 4, 2.5, '1º diedro', 'FOLHA');
  if Sheet.TitleBlock.Author <> '' then
    Result.AddText(Tx + 2, Ty + TB_H / 2 + 2, 2.5, Sheet.TitleBlock.Author, 'FOLHA');
  finally
    LocalCache.Free;
  end;
end;

procedure CadAutoDimensionSheet(Sheet: TCadSheet; Dw: TCadDrawing);
var
  I: Integer;
  V: TCadSheetView;
  VB: TCadViewBounds;
  Dm: TCadSheetDim;
  FrontId, TopId, LeftId: Integer;
begin
  if (Sheet = nil) or (Dw = nil) then Exit;
  if Sheet.DimCount > 0 then Exit;
  FrontId := 0; TopId := 0; LeftId := 0;
  for I := 0 to Sheet.ViewCount - 1 do
  begin
    V := Sheet.View(I);
    if (V.Kind = dvkFront) and (FrontId = 0) then FrontId := V.Id
    else if (V.Kind = dvkTop) and (TopId = 0) then TopId := V.Id
    else if (V.Kind = dvkLeft) and (LeftId = 0) then LeftId := V.Id;
  end;
  if (FrontId > 0) and Dw.FindViewBounds(FrontId, VB) then
  begin
    if Dw.SizeX > 1e-3 then
    begin
      Dm := Sheet.AddDim(FrontId, sdkLinearH, VB.OrigMinX, VB.OrigMinY, VB.OrigMinX + Dw.SizeX, VB.OrigMinY, Dw.SizeX);
      Dm.OffsetMM := -8;
      Dm.ParamName := 'Largura';
    end;
    if Dw.SizeY > 1e-3 then
    begin
      Dm := Sheet.AddDim(FrontId, sdkLinearV, VB.OrigMinX + Dw.SizeX, VB.OrigMinY,
        VB.OrigMinX + Dw.SizeX, VB.OrigMinY + Dw.SizeY, Dw.SizeY);
      Dm.OffsetMM := 8;
      Dm.ParamName := 'Altura';
    end;
  end;
  if (TopId > 0) and Dw.FindViewBounds(TopId, VB) and (Dw.SizeZ > 1e-3) then
  begin
    Dm := Sheet.AddDim(TopId, sdkLinearV, VB.OrigMinX + Dw.SizeX, VB.OrigMinY,
      VB.OrigMinX + Dw.SizeX, VB.OrigMinY + Dw.SizeZ, Dw.SizeZ);
    Dm.OffsetMM := 8;
    Dm.ParamName := 'Profundidade';
  end
  else if (LeftId > 0) and Dw.FindViewBounds(LeftId, VB) and (Dw.SizeZ > 1e-3) then
  begin
    Dm := Sheet.AddDim(LeftId, sdkLinearH, VB.OrigMinX, VB.OrigMinY,
      VB.OrigMinX + Dw.SizeZ, VB.OrigMinY, Dw.SizeZ);
    Dm.OffsetMM := -8;
    Dm.ParamName := 'Profundidade';
  end;
end;

procedure CadAuditDrawing(Sheet: TCadSheet; Dw: TCadDrawing; Findings: TStrings);
var
  I, J: Integer;
  HasLost, Dup: Boolean;
begin
  if (Findings = nil) or (Sheet = nil) then Exit;
  Findings.Clear;
  if Sheet.DimCount = 0 then
    Findings.Add('Nenhuma cota na folha.')
  else
  begin
    HasLost := False;
    for I := 0 to Sheet.DimCount - 1 do
      if Sheet.Dim(I).RefLost then HasLost := True;
    if HasLost then
      Findings.Add('Há cota com referência perdida.');
    for I := 0 to Sheet.DimCount - 2 do
    begin
      Dup := False;
      for J := I + 1 to Sheet.DimCount - 1 do
        if (Sheet.Dim(I).DimKind = Sheet.Dim(J).DimKind) and
           (Abs(Sheet.Dim(I).Value - Sheet.Dim(J).Value) < 1e-3) and
           (Sheet.Dim(I).ParamName <> '') and
           (Sheet.Dim(I).ParamName = Sheet.Dim(J).ParamName) then
        begin
          Dup := True;
          Break;
        end;
      if Dup then
      begin
        Findings.Add('Cota repetida: ' + Sheet.Dim(I).FormatLabel);
        Break;
      end;
    end;
  end;
  if (Dw <> nil) and not Dw.FitsSheet then
    Findings.Add('Vista fora da margem da folha.');
  if Findings.Count = 0 then
    Findings.Add('OK: verificações disponíveis sem problemas.');
  Findings.Add('Cobertura das medidas e sobreposição de textos ainda não verificadas.');
end;

end.
