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

uses Classes, SysUtils, Math, multicad_types, multicad_mesh;

type
  TCadDrawLine = record
    X1, Y1, X2, Y2: Double;     { mm na folha }
    Layer: string;              { VISIVEL, COTA, FOLHA }
  end;

  TCadDrawText = record
    X, Y, H, Angle: Double;     { mm; Angle em graus }
    Text, Layer: string;
  end;

  TCadDrawingInfo = record
    Title, Material, Author: string;
    SheetA3: Boolean;
  end;

  TCadDrawing = class
  public
    Lines: array of TCadDrawLine;
    Texts: array of TCadDrawText;
    Width, Height: Double;      { folha em mm }
    Scale: Double;              { 1 = 1:1; 0,5 = 1:2 }
    ScaleText: string;
    SizeX, SizeY, SizeZ: Double;{ dimensoes gerais da peca (mm) }
    procedure AddLine(X1, Y1, X2, Y2: Double; const ALayer: string);
    procedure AddText(X, Y, H: Double; const S, ALayer: string; AAngle: Double = 0);
    function SaveDXF(const AFileName: string; out AError: string): Boolean;
    function SaveSVG(const AFileName: string; out AError: string): Boolean;
  end;

{ Monta o desenho das malhas (corpos) da peca. }
function CadMakeDrawing(const Meshes: array of TCadMesh; const Info: TCadDrawingInfo): TCadDrawing;

implementation

type
  TView = (vFront, vTop, vLeft, vIso);
  TSeg = record A, B: TCadVec2; end;
  TSegs = array of TSeg;

const
  FEATURE_ANGLE = 20;   { graus entre triangulos de faces diferentes para virar aresta }

function Proj(V: TView; const P: TCadVec3): TCadVec2;
const
  C30 = 0.8660254037844386;
begin
  case V of
    vFront: Result := V2(P.X, P.Y);
    vTop: Result := V2(P.X, -P.Z);
    vLeft: Result := V2(P.Z, P.Y);
  else
    { isometrica: x para a direita-baixo, z para a esquerda-baixo, y para cima }
    Result := V2((P.X - P.Z) * C30, P.Y + (P.X + P.Z) * 0.5);
  end;
end;

function ViewDir(V: TView): TCadVec3;
begin
  case V of
    vFront: Result := V3(0, 0, 1);
    vTop: Result := V3(0, 1, 0);
    vLeft: Result := V3(-1, 0, 0);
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

{ ---------------- TCadDrawing ---------------- }

procedure TCadDrawing.AddLine(X1, Y1, X2, Y2: Double; const ALayer: string);
begin
  SetLength(Lines, Length(Lines) + 1);
  Lines[High(Lines)].X1 := X1; Lines[High(Lines)].Y1 := Y1;
  Lines[High(Lines)].X2 := X2; Lines[High(Lines)].Y2 := Y2;
  Lines[High(Lines)].Layer := ALayer;
end;

procedure TCadDrawing.AddText(X, Y, H: Double; const S, ALayer: string; AAngle: Double);
begin
  SetLength(Texts, Length(Texts) + 1);
  Texts[High(Texts)].X := X; Texts[High(Texts)].Y := Y; Texts[High(Texts)].H := H;
  Texts[High(Texts)].Text := S; Texts[High(Texts)].Layer := ALayer; Texts[High(Texts)].Angle := AAngle;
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
      if Lines[I].Layer = 'VISIVEL' then W := 'stroke="black" stroke-width="0.35"'
      else if Lines[I].Layer = 'COTA' then W := 'stroke="#1f4fa0" stroke-width="0.18"'
      else W := 'stroke="black" stroke-width="0.5"';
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
  for V := Low(TView) to High(TView) do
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
  for V := Low(TView) to High(TView) do DrawView(V);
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

end.
