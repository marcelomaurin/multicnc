unit makepcb_export3d;

{ Exportacao do modelo 3D da placa (MakePCB e LaserPCB).

  O modelo e uma lista de solidos (contorno com furos extrudado) montada a
  partir do documento: placa com os furos de verdade, cobre unido por face,
  pads e os corpos dos componentes. Dele saem:

    .stl        malha binaria, sem cor
    .dxf        AutoCAD: DXF R12, malhas 3D (polyface) em camadas
    .step       SolidWorks e outros CADs: STEP AP214 (ISO 10303), solidos exatos
                com nome e cor
    .glb        glTF 2.0 binario (ISO/IEC 12113): cor, material e textura das
                duas faces (trilhas e serigrafia) dentro do arquivo
    .mcad       MultiCAD: peca que importa o STEP gravado ao lado dela
    .massembly  MultiAssembly: montagem, a placa e cada componente em separado
    .json       MultiAssembly: a placa montada como uma peca de biblioteca

  Eixos: X e Y da placa, Z para cima, mm (face de baixo da placa em Z = 0).
  glTF usa metros e Y para cima; o MultiCAD tambem usa Y para cima.
  Sem LCL. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Contnrs, fpjson, multicad_types, multicad_triangulate,
  makepcb_model, makepcb_board3d;

type
  TMP3DFormat = (m3STL, m3DXF, m3STEP, m3GLB, m3MultiCAD, m3Assembly, m3AssemblyPart);

  TMP3DLayer = (xlBoard, xlTopCopper, xlBottomCopper, xlPads, xlComponents);

  TMP3DLoop = record
    Circle: Boolean;
    CX, CY, R: Double;
    P: TCadPoly2;         { externo anti-horario, furos horarios }
  end;

  TMP3DTri = record
    P, N: array[0..2] of TCadVec3;
    Side: Integer;        { 0 lateral, 1 tampa de cima (Z2), 2 tampa de baixo (Z1) }
  end;
  TMP3DTris = array of TMP3DTri;

  { contorno (Loops[0]) com furos, extrudado de Z1 a Z2 no sistema O, AX, AY, AZ }
  TMP3DSolid = class
  private
    FCapPts: TCadPoly2;       { triangulacao da tampa, igual para todos os formatos }
    FCapTris: TCadTriIdxArray;
  public
    Name: string;
    Layer: TMP3DLayer;
    Comp: Integer;        { -1: placa, cobre e pads }
    Color: LongWord;
    Alpha: Double;
    O, AX, AY, AZ: TCadVec3;
    Z1, Z2: Double;
    Loops: array of TMP3DLoop;
    constructor Create;
    function World(X, Y, Z: Double): TCadVec3;
    function Triangles: TMP3DTris;
    function Volume: Double;
  end;

  TMP3DModel = class
  private
    FSolids: TObjectList;
    FDoc: TMPDocument;
    FScene: TMPBoard3DScene;
    function CompName(I: Integer): string;
    function NewSolid(const AName: string; ALayer: TMP3DLayer; AComp: Integer;
      AColor: LongWord; AAlpha, AZ1, AZ2: Double): TMP3DSolid;
    procedure BuildBoard;
    procedure BuildCopper(Bottom: Boolean);
    procedure BuildPads;
    procedure BuildBodies;
    function FaceTexture(Bottom: Boolean): TBytes;
    function StepText(YUp: Boolean): string;
    function DXFText: string;
    function AssemblyJSON: TJSONObject;
    function PartJSON: TJSONObject;
    function GeometryJSON(AComp: Integer; const Org: TCadVec3): TJSONArray;
    function CompBounds(AComp: Integer; All: Boolean): TCadBox3;
    procedure WriteSTL(S: TStream);
    procedure WriteGLB(S: TStream);
  public
    Title: string;
    constructor Create(Doc: TMPDocument; Finish: TMPBoardFinish);
    destructor Destroy; override;
    function Count: Integer;
    function Solid(I: Integer): TMP3DSolid;
    { grava pelo formato; o .mcad grava junto o STEP que ele importa }
    procedure SaveTo(const FileName: string; Fmt: TMP3DFormat);
  end;

const
  MP_3D_EXT: array[TMP3DFormat] of string =
    ('.stl', '.dxf', '.step', '.glb', '.mcad', '.massembly', '.json');
  MP_3D_NAMES: array[TMP3DFormat] of string = (
    'STL, impressao 3D (*.stl)',
    'AutoCAD, DXF 3D (*.dxf)',
    'SolidWorks e outros CADs, STEP AP214 (*.step)',
    '3D com textura e cor, glTF 2.0 (*.glb)',
    'MultiCAD, peca (*.mcad)',
    'MultiAssembly, montagem (*.massembly)',
    'MultiAssembly, peca da biblioteca (*.json)');

{ nome do STEP que acompanha um .mcad }
function MP3DSideStep(const McadFile: string): string;

implementation

uses
  Clipper.Core, Clipper.Engine, Clipper, FPImage, FPWritePNG, makepcb_sweep;

const
  SCALE = 10000;           { Clipper em inteiros: 0,1 micrometro }
  COPPER_H = 0.035;
  COL_HOLE = $141414;
  SILK_W = 0.15;
  LAYER_NAMES: array[TMP3DLayer] of string =
    ('PLACA', 'COBRE_SUPERIOR', 'COBRE_INFERIOR', 'PADS', 'COMPONENTES');
  { TAssemblyComponentKind (multiassembly_types) }
  ACK_PCB = 'ackPCB';

var
  FS: TFormatSettings;

function MP3DSideStep(const McadFile: string): string;
begin
  Result := ChangeFileExt(McadFile, '') + '_3d.step';
end;

function Num(V: Double): string;
begin
  if Abs(V) < 5e-9 then V := 0;
  Result := FormatFloat('0.0#######', V, FS);
end;

function CircleSeg(R: Double): Integer;
begin
  if R > 3 then Result := 48 else if R > 1 then Result := 32 else Result := 20;
end;

function CirclePts(CX, CY, R: Double; Hole: Boolean): TCadPoly2;
var
  I, N: Integer;
  A: Double;
begin
  Result := nil;
  N := CircleSeg(R);
  SetLength(Result, N);
  for I := 0 to N - 1 do
  begin
    A := 2 * Pi * I / N;
    if Hole then A := -A;
    Result[I].X := CX + R * Cos(A);
    Result[I].Y := CY + R * Sin(A);
  end;
end;

function CircleLoop(CX, CY, R: Double; Hole: Boolean): TMP3DLoop;
begin
  Result := Default(TMP3DLoop);
  Result.Circle := True;
  Result.CX := CX;
  Result.CY := CY;
  Result.R := R;
  Result.P := CirclePts(CX, CY, R, Hole);
end;

function PolyLoop(const P: TCadPoly2): TMP3DLoop;
begin
  Result := Default(TMP3DLoop);
  Result.P := P;
end;

function RectPts(X1, Y1, X2, Y2: Double): TCadPoly2;
begin
  Result := nil;
  SetLength(Result, 4);
  Result[0].X := X1; Result[0].Y := Y1;
  Result[1].X := X2; Result[1].Y := Y1;
  Result[2].X := X2; Result[2].Y := Y2;
  Result[3].X := X1; Result[3].Y := Y2;
end;

{ oblongo com pontas redondas }
function SlotPts(CX, CY, W, H: Double): TCadPoly2;
var
  I, N, K: Integer;
  R, DX, DY, A, A0: Double;
begin
  Result := nil;
  R := Min(W, H) / 2;
  DX := W / 2 - R;
  DY := H / 2 - R;
  N := CircleSeg(R) div 2;
  if W >= H then A0 := -Pi / 2 else A0 := 0;
  SetLength(Result, 2 * (N + 1));
  for K := 0 to 1 do
    for I := 0 to N do
    begin
      A := A0 + K * Pi + Pi * I / N;
      Result[K * (N + 1) + I].X := CX + IfThen(K = 0, DX, -DX) + R * Cos(A);
      Result[K * (N + 1) + I].Y := CY + IfThen(K = 0, DY, -DY) + R * Sin(A);
    end;
end;

procedure AddClip(var Paths: TPaths64; const P: TCadPoly2);
var
  I, N: Integer;
  Rev: Boolean;
begin
  if Length(P) < 3 then Exit;
  Rev := CadPoly2Area(P) < 0;
  N := Length(Paths);
  SetLength(Paths, N + 1);
  SetLength(Paths[N], Length(P));
  for I := 0 to High(P) do
    if Rev then Paths[N][High(P) - I] := Point64(Round(P[I].X * SCALE), Round(P[I].Y * SCALE))
    else Paths[N][I] := Point64(Round(P[I].X * SCALE), Round(P[I].Y * SCALE));
end;

{ volta do Clipper: tira pontos repetidos e quase alinhados }
function FromClip(const P: TPath64; Hole: Boolean): TCadPoly2;
var
  I, J, N: Integer;
  A, B, C: TCadVec2;
  L: Double;
  Again: Boolean;
  T: TCadVec2;
begin
  Result := nil;
  SetLength(Result, Length(P));
  N := 0;
  for I := 0 to High(P) do
  begin
    A.X := P[I].X / SCALE;
    A.Y := P[I].Y / SCALE;
    if (N > 0) and (Hypot(A.X - Result[N - 1].X, A.Y - Result[N - 1].Y) < 2e-3) then Continue;
    Result[N] := A;
    Inc(N);
  end;
  while (N > 1) and (Hypot(Result[0].X - Result[N - 1].X, Result[0].Y - Result[N - 1].Y) < 2e-3) do Dec(N);
  repeat
    Again := False;
    I := 0;
    while (I < N) and (N > 3) do
    begin
      A := Result[(I + N - 1) mod N];
      B := Result[I];
      C := Result[(I + 1) mod N];
      L := Hypot(C.X - A.X, C.Y - A.Y);
      if (L < 1e-9) or (Abs((B.X - A.X) * (C.Y - A.Y) - (B.Y - A.Y) * (C.X - A.X)) / L < 2e-4) then
      begin
        for J := I to N - 2 do Result[J] := Result[J + 1];
        Dec(N);
        Again := True;
      end
      else Inc(I);
    end;
  until not Again;
  if N < 3 then N := 0;
  SetLength(Result, N);
  if (N > 0) and ((CadPoly2Area(Result) < 0) <> Hole) then
    for I := 0 to N div 2 - 1 do
    begin
      T := Result[I];
      Result[I] := Result[N - 1 - I];
      Result[N - 1 - I] := T;
    end;
end;

{ ---------------- solido ---------------- }

constructor TMP3DSolid.Create;
begin
  inherited Create;
  Comp := -1;
  Alpha := 1;
  O := V3(0, 0, 0);
  AX := V3(1, 0, 0);
  AY := V3(0, 1, 0);
  AZ := V3(0, 0, 1);
end;

function TMP3DSolid.World(X, Y, Z: Double): TCadVec3;
begin
  Result := V3(O.X + AX.X * X + AY.X * Y + AZ.X * Z,
    O.Y + AX.Y * X + AY.Y * Y + AZ.Y * Z,
    O.Z + AX.Z * X + AY.Z * Y + AZ.Z * Z);
end;

procedure CapTriangles(S: TMP3DSolid; out Pts: TCadPoly2; out Tris: TCadTriIdxArray);
var
  Holes: TCadPoly2Array;
  I: Integer;
  Err: string;
  A: Double;
begin
  Pts := S.FCapPts;
  Tris := S.FCapTris;
  if Length(Tris) > 0 then Exit;
  Holes := nil;
  SetLength(Holes, Length(S.Loops) - 1);
  A := CadPoly2Area(S.Loops[0].P);
  for I := 0 to High(Holes) do
  begin
    Holes[I] := S.Loops[I + 1].P;
    A := A + CadPoly2Area(Holes[I]);
  end;
  if not MPSweepTriangulate(S.Loops[0].P, Holes, Pts, Tris) and
    not CadTriangulate(S.Loops[0].P, Holes, Pts, Tris, Err) then
  begin
    { aproximado, mas so serve se cobre a mesma area }
    for I := 0 to High(Tris) do
      A := A - ((Pts[Tris[I].B].X - Pts[Tris[I].A].X) * (Pts[Tris[I].C].Y - Pts[Tris[I].A].Y) -
        (Pts[Tris[I].B].Y - Pts[Tris[I].A].Y) * (Pts[Tris[I].C].X - Pts[Tris[I].A].X)) / 2;
    if (Length(Tris) = 0) or (Abs(A) > 0.01) then
      raise Exception.Create('Contorno invalido no modelo 3D (' + S.Name + '): ' + Err);
  end;
  S.FCapPts := Pts;
  S.FCapTris := Tris;
end;

function TMP3DSolid.Triangles: TMP3DTris;
var
  Pts: TCadPoly2;
  Tris: TCadTriIdxArray;
  N, I, J, L, NP: Integer;
  A, B, C, D, NA, NB: TCadVec3;
  P, Q: TCadVec2;
  Len, Sg: Double;

  function Dir(X, Y, Z: Double): TCadVec3;
  begin
    Result := V3(AX.X * X + AY.X * Y + AZ.X * Z, AX.Y * X + AY.Y * Y + AZ.Y * Z,
      AX.Z * X + AY.Z * Y + AZ.Z * Z);
  end;

  procedure Put(const P0, P1, P2, N0, N1, N2: TCadVec3; ASide: Integer);
  begin
    Result[N].P[0] := P0; Result[N].P[1] := P1; Result[N].P[2] := P2;
    Result[N].N[0] := N0; Result[N].N[1] := N1; Result[N].N[2] := N2;
    Result[N].Side := ASide;
    Inc(N);
  end;

begin
  Result := nil;
  CapTriangles(Self, Pts, Tris);
  NP := 0;
  for L := 0 to High(Loops) do Inc(NP, Length(Loops[L].P));
  SetLength(Result, 2 * Length(Tris) + 2 * NP);
  N := 0;
  A := Dir(0, 0, 1);
  B := Dir(0, 0, -1);
  for I := 0 to High(Tris) do
  begin
    Put(World(Pts[Tris[I].A].X, Pts[Tris[I].A].Y, Z2), World(Pts[Tris[I].B].X, Pts[Tris[I].B].Y, Z2),
      World(Pts[Tris[I].C].X, Pts[Tris[I].C].Y, Z2), A, A, A, 1);
    Put(World(Pts[Tris[I].B].X, Pts[Tris[I].B].Y, Z1), World(Pts[Tris[I].A].X, Pts[Tris[I].A].Y, Z1),
      World(Pts[Tris[I].C].X, Pts[Tris[I].C].Y, Z1), B, B, B, 2);
  end;
  for L := 0 to High(Loops) do
    for I := 0 to High(Loops[L].P) do
    begin
      J := (I + 1) mod Length(Loops[L].P);
      P := Loops[L].P[I];
      Q := Loops[L].P[J];
      A := World(P.X, P.Y, Z1);
      B := World(Q.X, Q.Y, Z1);
      C := World(Q.X, Q.Y, Z2);
      D := World(P.X, P.Y, Z2);
      if Loops[L].Circle then
      begin
        { normais do cilindro: sombreado liso }
        Sg := IfThen(L = 0, 1, -1) / Loops[L].R;
        NA := Dir((P.X - Loops[L].CX) * Sg, (P.Y - Loops[L].CY) * Sg, 0);
        NB := Dir((Q.X - Loops[L].CX) * Sg, (Q.Y - Loops[L].CY) * Sg, 0);
      end
      else
      begin
        Len := Hypot(Q.X - P.X, Q.Y - P.Y);
        NA := Dir((Q.Y - P.Y) / Len, -(Q.X - P.X) / Len, 0);
        NB := NA;
      end;
      Put(A, B, C, NA, NB, NB, 0);
      Put(A, C, D, NA, NB, NA, 0);
    end;
  SetLength(Result, N);
end;

function TMP3DSolid.Volume: Double;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to High(Loops) do
    if Loops[I].Circle then Result := Result + IfThen(I = 0, 1, -1) * Pi * Sqr(Loops[I].R)
    else Result := Result + CadPoly2Area(Loops[I].P);
  Result := Result * (Z2 - Z1);
end;

{ ---------------- modelo ---------------- }

constructor TMP3DModel.Create(Doc: TMPDocument; Finish: TMPBoardFinish);
begin
  inherited Create;
  FSolids := TObjectList.Create(True);
  FScene := TMPBoard3DScene.Create;
  FDoc := Doc;
  if (Doc.BoardW <= 0) or (Doc.BoardH <= 0) then
    raise Exception.Create('Defina o tamanho da placa antes de exportar o modelo 3D.');
  Title := ChangeFileExt(ExtractFileName(Doc.Name), '');
  if Title = '' then Title := 'Placa';
  FScene.Build(Doc, Finish);
  BuildBoard;
  BuildCopper(False);
  BuildCopper(True);
  BuildPads;
  BuildBodies;
end;

destructor TMP3DModel.Destroy;
begin
  FScene.Free;
  FSolids.Free;
  inherited Destroy;
end;

function TMP3DModel.Count: Integer;
begin
  Result := FSolids.Count;
end;

function TMP3DModel.Solid(I: Integer): TMP3DSolid;
begin
  Result := TMP3DSolid(FSolids[I]);
end;

function TMP3DModel.CompName(I: Integer): string;
begin
  Result := Trim(FDoc.Component(I).Ref);
  if Result = '' then Result := 'COMP' + IntToStr(I + 1);
end;

function TMP3DModel.NewSolid(const AName: string; ALayer: TMP3DLayer; AComp: Integer;
  AColor: LongWord; AAlpha, AZ1, AZ2: Double): TMP3DSolid;
begin
  Result := TMP3DSolid.Create;
  FSolids.Add(Result);
  Result.Name := AName;
  Result.Layer := ALayer;
  Result.Comp := AComp;
  Result.Color := AColor;
  Result.Alpha := AAlpha;
  Result.Z1 := AZ1;
  Result.Z2 := AZ2;
end;

{ solidos de uma arvore do Clipper: cada contorno externo com os seus furos }
procedure CollectTree(Node: TPolyPath64; Model: TMP3DModel; const AName: string; ALayer: TMP3DLayer;
  AColor: LongWord; AZ1, AZ2: Double);
var
  I, J: Integer;
  Ext: TPolyPath64;
  P: TCadPoly2;
  S: TMP3DSolid;
begin
  for I := 0 to Node.Count - 1 do
  begin
    Ext := Node.Child[I];
    P := FromClip(Ext.Polygon, False);
    if (Length(P) >= 3) and (Abs(CadPoly2Area(P)) > 1e-4) then
    begin
      S := Model.NewSolid(AName, ALayer, -1, AColor, 1, AZ1, AZ2);
      SetLength(S.Loops, 1);
      S.Loops[0] := PolyLoop(P);
      for J := 0 to Ext.Count - 1 do
      begin
        P := FromClip(Ext.Child[J].Polygon, True);
        if (Length(P) < 3) or (Abs(CadPoly2Area(P)) < 1e-4) then Continue;
        SetLength(S.Loops, Length(S.Loops) + 1);
        S.Loops[High(S.Loops)] := PolyLoop(P);
      end;
    end;
    { ilhas dentro dos furos }
    for J := 0 to Ext.Count - 1 do
      CollectTree(Ext.Child[J], Model, AName, ALayer, AColor, AZ1, AZ2);
  end;
end;

procedure TMP3DModel.BuildBoard;
var
  S: TMP3DSolid;
  I, J, K, N: Integer;
  C: TMPComponent;
  Pt: TMPPoint;
  R, D: Double;
  H: array of TMP3DLoop;
  Clean, Dup: Boolean;
  Sub, Cut: TPaths64;
  Tree: TPolyTree64;
begin
  H := nil;
  N := 0;
  Clean := True;
  for I := 0 to FDoc.ComponentCount - 1 do
  begin
    C := FDoc.Component(I);
    if C.Footprint = nil then Continue;
    for J := 0 to C.PadCount - 1 do
    begin
      R := C.Footprint.Pads[J].Drill / 2;
      if R < 0.01 then Continue;
      Pt := C.PadPos(J);
      Dup := False;
      for K := 0 to N - 1 do
      begin
        D := Hypot(H[K].CX - Pt.X, H[K].CY - Pt.Y);
        if D < 1e-3 then
        begin
          Dup := True;
          if R > H[K].R then H[K] := CircleLoop(H[K].CX, H[K].CY, R, True);
        end
        else if D < H[K].R + R + 0.01 then Clean := False;
      end;
      if Dup then Continue;
      if (Pt.X - R < 0.01) or (Pt.Y - R < 0.01) or (Pt.X + R > FDoc.BoardW - 0.01) or
        (Pt.Y + R > FDoc.BoardH - 0.01) then Clean := False;
      SetLength(H, N + 1);
      H[N] := CircleLoop(Pt.X, Pt.Y, R, True);
      Inc(N);
    end;
  end;
  if Clean then
  begin
    S := NewSolid('Placa', xlBoard, -1, FScene.MaskColor, 1, 0, MP_BOARD_THICKNESS);
    SetLength(S.Loops, N + 1);
    S.Loops[0] := PolyLoop(RectPts(0, 0, FDoc.BoardW, FDoc.BoardH));
    for I := 0 to N - 1 do S.Loops[I + 1] := H[I];
    Exit;
  end;
  { furos que se tocam ou cortam a borda: contorno recortado }
  Sub := nil;
  Cut := nil;
  AddClip(Sub, RectPts(0, 0, FDoc.BoardW, FDoc.BoardH));
  for I := 0 to N - 1 do AddClip(Cut, H[I].P);
  Tree := TPolyTree64.Create;
  try
    BooleanOp(ctDifference, Sub, Cut, frNonZero, Tree);
    CollectTree(Tree, Self, 'Placa', xlBoard, FScene.MaskColor, 0, MP_BOARD_THICKNESS);
  finally
    Tree.Free;
  end;
end;

{ o pad tem cobre nesta face? }
function PadHere(C: TMPComponent; J: Integer; Bottom: Boolean): Boolean;
begin
  if C.Footprint.Pads[J].Drill > 0 then Result := C.Footprint.Pads[J].Plated
  else Result := (C.SMDLayer = mlBottomCopper) = Bottom;
end;

function PadLoop(C: TMPComponent; J: Integer): TMP3DLoop;
var
  W, H: Double;
  Pt: TMPPoint;
begin
  Pt := C.PadPos(J);
  C.PadSize(J, W, H);
  case C.Footprint.Pads[J].Shape of
    psRound: Result := CircleLoop(Pt.X, Pt.Y, Min(W, H) / 2, False);
    psSquare: Result := PolyLoop(RectPts(Pt.X - W / 2, Pt.Y - H / 2, Pt.X + W / 2, Pt.Y + H / 2));
  else
    if Abs(W - H) < 1e-3 then Result := CircleLoop(Pt.X, Pt.Y, W / 2, False)
    else Result := PolyLoop(SlotPts(Pt.X, Pt.Y, W, H));
  end;
end;

procedure TMP3DModel.BuildCopper(Bottom: Boolean);
var
  Sub, Cut: TPaths64;
  Tree: TPolyTree64;
  I, J: Integer;
  T: TMPTrack;
  C: TMPComponent;
  P: TCadPoly2;
  L: TMPLayer;
  DX, DY, Len, HW: Double;
  Pt: TMPPoint;
begin
  Sub := nil;
  Cut := nil;
  if Bottom then L := mlBottomCopper else L := mlTopCopper;
  for I := 0 to FDoc.AreaCount - 1 do
    if FDoc.Area(I).Layer = L then
    begin
      P := nil;
      SetLength(P, Length(FDoc.Area(I).Points));
      for J := 0 to High(P) do
      begin
        P[J].X := FDoc.Area(I).Points[J].X;
        P[J].Y := FDoc.Area(I).Points[J].Y;
      end;
      AddClip(Sub, P);
    end;
  for I := 0 to FDoc.TrackCount - 1 do
  begin
    T := FDoc.Track(I);
    if T.Layer <> L then Continue;
    HW := T.Width / 2;
    if HW < 0.005 then Continue;
    for J := 0 to High(T.Points) do
    begin
      AddClip(Sub, CirclePts(T.Points[J].X, T.Points[J].Y, HW, False));
      if J = 0 then Continue;
      DX := T.Points[J].X - T.Points[J - 1].X;
      DY := T.Points[J].Y - T.Points[J - 1].Y;
      Len := Hypot(DX, DY);
      if Len < 1e-6 then Continue;
      DX := DX / Len * HW;
      DY := DY / Len * HW;
      P := nil;
      SetLength(P, 4);
      P[0].X := T.Points[J - 1].X + DY; P[0].Y := T.Points[J - 1].Y - DX;
      P[1].X := T.Points[J].X + DY; P[1].Y := T.Points[J].Y - DX;
      P[2].X := T.Points[J].X - DY; P[2].Y := T.Points[J].Y + DX;
      P[3].X := T.Points[J - 1].X - DY; P[3].Y := T.Points[J - 1].Y + DX;
      AddClip(Sub, P);
    end;
  end;
  if Length(Sub) = 0 then Exit;
  { os pads sao solidos proprios e os furos atravessam o cobre }
  for I := 0 to FDoc.ComponentCount - 1 do
  begin
    C := FDoc.Component(I);
    if C.Footprint = nil then Continue;
    for J := 0 to C.PadCount - 1 do
    begin
      if PadHere(C, J, Bottom) then AddClip(Cut, PadLoop(C, J).P);
      if C.Footprint.Pads[J].Drill > 0 then
      begin
        Pt := C.PadPos(J);
        AddClip(Cut, CirclePts(Pt.X, Pt.Y, C.Footprint.Pads[J].Drill / 2, False));
      end;
    end;
  end;
  Tree := TPolyTree64.Create;
  try
    BooleanOp(ctDifference, Sub, Cut, frNonZero, Tree);
    if Bottom then
      CollectTree(Tree, Self, 'Cobre inferior', xlBottomCopper, FScene.TrackColor, -COPPER_H, 0)
    else
      CollectTree(Tree, Self, 'Cobre superior', xlTopCopper, FScene.TrackColor, MP_BOARD_THICKNESS,
        MP_BOARD_THICKNESS + COPPER_H);
  finally
    Tree.Free;
  end;
end;

procedure TMP3DModel.BuildPads;
var
  I, J, K: Integer;
  C: TMPComponent;
  S: TMP3DSolid;
  W, H, R: Double;
  Pt: TMPPoint;
  Nm: string;
begin
  for I := 0 to FDoc.ComponentCount - 1 do
  begin
    C := FDoc.Component(I);
    if C.Footprint = nil then Continue;
    for J := 0 to C.PadCount - 1 do
      for K := 0 to 1 do
      begin
        if not PadHere(C, J, K = 1) then Continue;
        C.PadSize(J, W, H);
        R := C.Footprint.Pads[J].Drill / 2;
        if Min(W, H) / 2 < R + 0.01 then Continue;   { furo maior que o pad }
        Nm := 'Pad ' + CompName(I) + '.' + C.Footprint.Pads[J].Name;
        if K = 1 then S := NewSolid(Nm, xlPads, -1, FScene.PadColor, 1, -COPPER_H, 0)
        else S := NewSolid(Nm, xlPads, -1, FScene.PadColor, 1, MP_BOARD_THICKNESS, MP_BOARD_THICKNESS + COPPER_H);
        SetLength(S.Loops, 1);
        S.Loops[0] := PadLoop(C, J);
        if R >= 0.01 then
        begin
          Pt := C.PadPos(J);
          SetLength(S.Loops, 2);
          S.Loops[1] := CircleLoop(Pt.X, Pt.Y, R, True);
        end;
      end;
  end;
end;

procedure TMP3DModel.BuildBodies;
var
  I: Integer;
  P: TMPBoard3DPrim;
  S: TMP3DSolid;
  L: Double;
begin
  for I := 0 to FScene.PrimCount - 1 do
  begin
    P := FScene.Prims[I];
    S := NewSolid(CompName(P.Comp), xlComponents, P.Comp, P.Color, P.Alpha, P.Z1, P.Z2);
    SetLength(S.Loops, 1);
    case P.Kind of
      bpBox: S.Loops[0] := PolyLoop(RectPts(P.X1, P.Y1, P.X2, P.Y2));
      bpCylinder: S.Loops[0] := CircleLoop(P.X1, P.Y1, P.R, False);
      bpHCylinder:
        begin
          L := Hypot(P.X2 - P.X1, P.Y2 - P.Y1);
          S.O := V3(P.X1, P.Y1, P.Z1);
          S.AZ := V3((P.X2 - P.X1) / L, (P.Y2 - P.Y1) / L, 0);
          S.AX := V3(0, 0, 1);
          { AY = AZ x AX }
          S.AY := V3(S.AZ.Y * S.AX.Z - S.AZ.Z * S.AX.Y, S.AZ.Z * S.AX.X - S.AZ.X * S.AX.Z,
            S.AZ.X * S.AX.Y - S.AZ.Y * S.AX.X);
          S.Z1 := 0;
          S.Z2 := L;
          S.Loops[0] := CircleLoop(0, 0, P.R, False);
        end;
    end;
  end;
end;

{ ---------------- STL ---------------- }

procedure TMP3DModel.WriteSTL(S: TStream);
var
  Head: array[0..79] of Char;
  I, J, K: Integer;
  N: LongWord;
  T: TMP3DTris;
  F: array[0..11] of Single;
  U, V, Nn: TCadVec3;
  L: Double;
  W: Word;
  Txt: string;
  At: Int64;
begin
  FillChar(Head, SizeOf(Head), ' ');
  Txt := 'MultiSuite - modelo 3D da placa (mm)';
  Move(Txt[1], Head[0], Length(Txt));
  S.WriteBuffer(Head, 80);
  At := S.Position;
  N := 0;
  S.WriteBuffer(N, 4);
  W := 0;
  for I := 0 to Count - 1 do
  begin
    T := Solid(I).Triangles;
    for J := 0 to High(T) do
    begin
      U := V3(T[J].P[1].X - T[J].P[0].X, T[J].P[1].Y - T[J].P[0].Y, T[J].P[1].Z - T[J].P[0].Z);
      V := V3(T[J].P[2].X - T[J].P[0].X, T[J].P[2].Y - T[J].P[0].Y, T[J].P[2].Z - T[J].P[0].Z);
      Nn := V3(U.Y * V.Z - U.Z * V.Y, U.Z * V.X - U.X * V.Z, U.X * V.Y - U.Y * V.X);
      L := Sqrt(Sqr(Nn.X) + Sqr(Nn.Y) + Sqr(Nn.Z));
      if L < 1e-30 then L := 1;
      F[0] := Nn.X / L; F[1] := Nn.Y / L; F[2] := Nn.Z / L;
      for K := 0 to 2 do
      begin
        F[3 + K * 3] := T[J].P[K].X;
        F[4 + K * 3] := T[J].P[K].Y;
        F[5 + K * 3] := T[J].P[K].Z;
      end;
      S.WriteBuffer(F, 48);
      S.WriteBuffer(W, 2);
      Inc(N);
    end;
  end;
  S.Position := At;
  S.WriteBuffer(N, 4);
  S.Position := S.Size;
end;

{ ---------------- DXF ---------------- }

{ cor mais proxima da paleta do AutoCAD (10..249 por matiz, 250..255 cinzas) }
function NearestACI(C: LongWord): Integer;
const
  VAL: array[0..4] of Double = (255, 165, 127, 76, 38);
  GRAY: array[0..5] of Double = (51, 91, 132, 173, 214, 255);
var
  I, H, Best: Integer;
  R, G, B, Lo, V, F, BestD, D: Double;

  procedure Test(Idx: Integer; TR, TG, TB: Double);
  begin
    D := Sqr(TR - ((C shr 16) and $FF)) + Sqr(TG - ((C shr 8) and $FF)) + Sqr(TB - (C and $FF));
    if D < BestD then begin BestD := D; Best := Idx; end;
  end;

begin
  Best := 7;
  BestD := 1e18;
  for I := 10 to 249 do
  begin
    H := I div 10 - 1;                   { matiz em passos de 15 graus }
    V := VAL[(I mod 10) div 2];
    if Odd(I) then Lo := V / 2 else Lo := 0;
    F := Lo + (V - Lo) * (H mod 4) / 4;  { subida }
    D := V - (V - Lo) * (H mod 4) / 4;   { descida }
    case H div 4 of
      0: begin R := V; G := F; B := Lo; end;
      1: begin R := D; G := V; B := Lo; end;
      2: begin R := Lo; G := V; B := F; end;
      3: begin R := Lo; G := D; B := V; end;
      4: begin R := F; G := Lo; B := V; end;
    else begin R := V; G := Lo; B := D; end;
    end;
    Test(I, R, G, B);
  end;
  for I := 0 to 5 do Test(250 + I, GRAY[I], GRAY[I], GRAY[I]);
  Result := Best;
end;

function TMP3DModel.DXFText: string;
const
  LAYER_ACI: array[TMP3DLayer] of Integer = (94, 30, 32, 42, 253);
var
  SL: TStringList;
  I, J, K, L, NV, NF, Col: Integer;
  S: TMP3DSolid;
  Pts: TCadPoly2;
  Tris: TCadTriIdxArray;
  Start: array of Integer;
  La: TMP3DLayer;
  Bx: TCadBox3;
  V: array[0..2] of Integer;
  Big: Boolean;

  procedure G(Code: Integer; const Val: string);
  begin
    SL.Add(IntToStr(Code));
    SL.Add(Val);
  end;

  procedure GP(const P: TCadVec3);
  begin
    G(10, Num(P.X)); G(20, Num(P.Y)); G(30, Num(P.Z));
  end;

  procedure Vert(const P: TCadVec3);
  begin
    G(0, 'VERTEX'); G(8, LAYER_NAMES[S.Layer]); G(62, IntToStr(Col));
    GP(P); G(70, '192');
  end;

  { indice negativo: aresta que sai dele fica invisivel }
  procedure Face(A, B, C, D: Integer);
  var
    Ix: array[0..3] of Integer;
    Q, Hidden: Integer;
    W: TCadVec3;
  begin
    if Big then
    begin
      Ix[0] := A; Ix[1] := B; Ix[2] := C; Ix[3] := D;
      if D = 0 then Ix[3] := C;
      Hidden := 0;
      G(0, '3DFACE'); G(8, LAYER_NAMES[S.Layer]); G(62, IntToStr(Col));
      for Q := 0 to 3 do
      begin
        if Ix[Q] < 0 then Hidden := Hidden or (1 shl Q);
        K := Abs(Ix[Q]) - 1;
        if K < NV then W := S.World(Pts[K].X, Pts[K].Y, S.Z1)
        else W := S.World(Pts[K - NV].X, Pts[K - NV].Y, S.Z2);
        G(10 + Q, Num(W.X)); G(20 + Q, Num(W.Y)); G(30 + Q, Num(W.Z));
      end;
      if Hidden <> 0 then G(70, IntToStr(Hidden));
      Exit;
    end;
    G(0, 'VERTEX'); G(8, LAYER_NAMES[S.Layer]); G(62, IntToStr(Col));
    GP(V3(0, 0, 0)); G(70, '128');
    G(71, IntToStr(A)); G(72, IntToStr(B)); G(73, IntToStr(C));
    if D <> 0 then G(74, IntToStr(D));
  end;

  { a aresta A-B e do contorno? }
  function Edge(A, B: Integer): Boolean;
  var
    Q: Integer;
  begin
    for Q := High(Start) downto 0 do
      if A >= Start[Q] then
        Exit((B >= Start[Q]) and (B < Start[Q] + Length(S.Loops[Q].P)) and
          ((Abs(A - B) = 1) or (Abs(A - B) = Length(S.Loops[Q].P) - 1)));
    Result := False;
  end;

  function Sgn(Vis: Boolean; Idx: Integer): Integer;
  begin
    if Vis then Result := Idx else Result := -Idx;
  end;

begin
  SL := TStringList.Create;
  try
    SL.LineBreak := #13#10;
    Bx := CompBounds(-1, True);
    G(999, 'MultiSuite - modelo 3D da placa. Unidade: 1 = 1 mm');
    G(0, 'SECTION'); G(2, 'HEADER');
    G(9, '$ACADVER'); G(1, 'AC1009');
    G(9, '$EXTMIN'); GP(Bx.Min);
    G(9, '$EXTMAX'); GP(Bx.Max);
    G(0, 'ENDSEC');
    G(0, 'SECTION'); G(2, 'TABLES');
    G(0, 'TABLE'); G(2, 'LTYPE'); G(70, '1');
    G(0, 'LTYPE'); G(2, 'CONTINUOUS'); G(70, '0'); G(3, 'Solid line'); G(72, '65'); G(73, '0'); G(40, '0.0');
    G(0, 'ENDTAB');
    G(0, 'TABLE'); G(2, 'LAYER'); G(70, '6');
    G(0, 'LAYER'); G(2, '0'); G(70, '0'); G(62, '7'); G(6, 'CONTINUOUS');
    for La := Low(La) to High(La) do
    begin
      G(0, 'LAYER'); G(2, LAYER_NAMES[La]); G(70, '0'); G(62, IntToStr(LAYER_ACI[La])); G(6, 'CONTINUOUS');
    end;
    G(0, 'ENDTAB'); G(0, 'ENDSEC');
    G(0, 'SECTION'); G(2, 'ENTITIES');
    for I := 0 to Count - 1 do
    begin
      S := Solid(I);
      Col := NearestACI(S.Color);
      CapTriangles(S, Pts, Tris);
      NV := Length(Pts);
      Start := nil;
      SetLength(Start, Length(S.Loops));
      K := 0;
      for L := 0 to High(S.Loops) do
      begin
        Start[L] := K;
        Inc(K, Length(S.Loops[L].P));
      end;
      NF := 2 * Length(Tris) + NV;
      { a polyface conta vertices e faces em 16 bits; acima disso, faces soltas }
      Big := (2 * NV > 32000) or (NF > 32000);
      if not Big then
      begin
        G(0, 'POLYLINE'); G(8, LAYER_NAMES[S.Layer]); G(62, IntToStr(Col)); G(66, '1');
        GP(V3(0, 0, 0)); G(70, '64'); G(71, IntToStr(2 * NV)); G(72, IntToStr(NF));
        for J := 0 to NV - 1 do Vert(S.World(Pts[J].X, Pts[J].Y, S.Z1));
        for J := 0 to NV - 1 do Vert(S.World(Pts[J].X, Pts[J].Y, S.Z2));
      end;
      for J := 0 to High(Tris) do
      begin
        V[0] := Tris[J].A; V[1] := Tris[J].B; V[2] := Tris[J].C;
        Face(Sgn(Edge(V[0], V[1]), NV + V[0] + 1), Sgn(Edge(V[1], V[2]), NV + V[1] + 1),
          Sgn(Edge(V[2], V[0]), NV + V[2] + 1), 0);
        Face(Sgn(Edge(V[1], V[0]), V[1] + 1), Sgn(Edge(V[0], V[2]), V[0] + 1),
          Sgn(Edge(V[2], V[1]), V[2] + 1), 0);
      end;
      for L := 0 to High(S.Loops) do
        for J := 0 to High(S.Loops[L].P) do
        begin
          K := Start[L] + (J + 1) mod Length(S.Loops[L].P);
          Face(Start[L] + J + 1, Sgn(not S.Loops[L].Circle, K + 1), NV + K + 1,
            Sgn(not S.Loops[L].Circle, NV + Start[L] + J + 1));
        end;
      if not Big then begin G(0, 'SEQEND'); G(8, LAYER_NAMES[S.Layer]); end;
    end;
    G(0, 'ENDSEC');
    G(0, 'EOF');
    Result := SL.Text;
  finally
    SL.Free;
  end;
end;

{ ---------------- STEP ---------------- }

{ texto STEP: ASCII; o resto vai como \X2\hhhh\X0\ }
function StepStr(const S: string): string;
var
  U: UnicodeString;
  I: Integer;
begin
  Result := '';
  U := UTF8Decode(S);
  for I := 1 to Length(U) do
    case Ord(U[I]) of
      39: Result := Result + '''''';
      92: Result := Result + '\\';
      32..38, 40..91, 93..126: Result := Result + Chr(Ord(U[I]));
    else
      if Ord(U[I]) >= 128 then Result := Result + '\X2\' + IntToHex(Ord(U[I]), 4) + '\X0\';
    end;
  Result := '''' + Result + '''';
end;

function TMP3DModel.StepText(YUp: Boolean): string;
var
  SL: TStringList;
  Id, Ctx, Orig, AbsRep, I, PD: Integer;
  Solids, Styles: string;
  LayerItems: array[TMP3DLayer] of string;
  StyleColor: array of LongWord;
  StyleId: array of Integer;
  La: TMP3DLayer;

  function E(const Txt: string): Integer;
  begin
    Inc(Id);
    SL.Add('#' + IntToStr(Id) + '=' + Txt + ';');
    Result := Id;
  end;

  function R(N: Integer): string;
  begin
    Result := '#' + IntToStr(N);
  end;

  { eixos do arquivo: a placa e Z para cima; o MultiCAD, Y para cima }
  function M(const V: TCadVec3): TCadVec3;
  begin
    if YUp then Result := V3(V.X, V.Z, -V.Y) else Result := V;
  end;

  function Tup(const V: TCadVec3): string;
  begin
    Result := '(' + Num(V.X) + ',' + Num(V.Y) + ',' + Num(V.Z) + ')';
  end;

  function Pnt(const V: TCadVec3): Integer;
  begin
    Result := E('CARTESIAN_POINT('''',' + Tup(M(V)) + ')');
  end;

  function Dir(const V: TCadVec3): Integer;
  begin
    Result := E('DIRECTION('''',' + Tup(M(V)) + ')');
  end;

  function Axis(P, Z, X: Integer): Integer;
  begin
    Result := E('AXIS2_PLACEMENT_3D('''',' + R(P) + ',' + R(Z) + ',' + R(X) + ')');
  end;

  function Style(C: LongWord): Integer;
  var
    Q: Integer;
  begin
    for Q := 0 to High(StyleColor) do
      if StyleColor[Q] = C then Exit(StyleId[Q]);
    Result := E('COLOUR_RGB('''',' + Num(((C shr 16) and $FF) / 255) + ',' +
      Num(((C shr 8) and $FF) / 255) + ',' + Num((C and $FF) / 255) + ')');
    Result := E('FILL_AREA_STYLE_COLOUR('''',' + R(Result) + ')');
    Result := E('FILL_AREA_STYLE('''',(' + R(Result) + '))');
    Result := E('SURFACE_STYLE_FILL_AREA(' + R(Result) + ')');
    Result := E('SURFACE_SIDE_STYLE('''',(' + R(Result) + '))');
    Result := E('SURFACE_STYLE_USAGE(.BOTH.,' + R(Result) + ')');
    Result := E('PRESENTATION_STYLE_ASSIGNMENT((' + R(Result) + '))');
    Q := Length(StyleColor);
    SetLength(StyleColor, Q + 1);
    SetLength(StyleId, Q + 1);
    StyleColor[Q] := C;
    StyleId[Q] := Result;
  end;

  procedure Add(var List: string; const Item: string);
  begin
    if List <> '' then List := List + ',';
    List := List + Item;
  end;

  function Brep(S: TMP3DSolid): Integer;
  var
    DZ, DZN, DX, L, J, K, N, A, B, Fc: Integer;
    Faces, TopB, BotB, TopL, BotL, Bnd: string;
    VB, VT, EB, ET, EV, PB, PT: array of Integer;
    Pts: TCadPoly2;
    W, Nr: TCadVec3;
    Len, UX, UY, Sx: Double;

    function LDir(X, Y, Z: Double): TCadVec3;
    begin
      Result := V3(S.AX.X * X + S.AY.X * Y + S.AZ.X * Z, S.AX.Y * X + S.AY.Y * Y + S.AZ.Y * Z,
        S.AX.Z * X + S.AY.Z * Y + S.AZ.Z * Z);
    end;

    function Vtx(P: Integer): Integer;
    begin
      Result := E('VERTEX_POINT('''',' + R(P) + ')');
    end;

    function LineEdge(V1, V2, P1, D: Integer; ALen: Double): Integer;
    begin
      Result := E('VECTOR('''',' + R(D) + ',' + Num(ALen) + ')');
      Result := E('LINE('''',' + R(P1) + ',' + R(Result) + ')');
      Result := E('EDGE_CURVE('''',' + R(V1) + ',' + R(V2) + ',' + R(Result) + ',.T.)');
    end;

    function Ori(Edge: Integer; Fwd: Boolean): string;
    const
      TF: array[Boolean] of string = ('.F.', '.T.');
    begin
      Result := R(E('ORIENTED_EDGE('''',*,*,' + R(Edge) + ',' + TF[Fwd] + ')'));
    end;

    function Bound(const Edges: string; Outer: Boolean): string;
    var
      Q: Integer;
    begin
      Q := E('EDGE_LOOP('''',(' + Edges + '))');
      if Outer then Q := E('FACE_OUTER_BOUND('''',' + R(Q) + ',.T.)')
      else Q := E('FACE_BOUND('''',' + R(Q) + ',.T.)');
      Result := R(Q);
    end;

    function CircleEdge(V, P: Integer; Rad: Double): Integer;
    begin
      Result := E('CIRCLE('''',' + R(Axis(P, DZ, DX)) + ',' + Num(Rad) + ')');
      Result := E('EDGE_CURVE('''',' + R(V) + ',' + R(V) + ',' + R(Result) + ',.T.)');
    end;

  begin
    Faces := '';
    TopB := '';
    BotB := '';
    DZ := Dir(S.AZ);
    DZN := Dir(LDir(0, 0, -1));
    DX := Dir(S.AX);
    for L := 0 to High(S.Loops) do
    begin
      if S.Loops[L].Circle then
      begin
        { cilindro: um vertice por circulo e a costura vertical }
        N := 1;
        SetLength(PB, 1); SetLength(PT, 1); SetLength(VB, 1); SetLength(VT, 1);
        PB[0] := Pnt(S.World(S.Loops[L].CX + S.Loops[L].R, S.Loops[L].CY, S.Z1));
        PT[0] := Pnt(S.World(S.Loops[L].CX + S.Loops[L].R, S.Loops[L].CY, S.Z2));
        VB[0] := Vtx(PB[0]);
        VT[0] := Vtx(PT[0]);
        A := Pnt(S.World(S.Loops[L].CX, S.Loops[L].CY, S.Z1));
        B := CircleEdge(VB[0], A, S.Loops[L].R);
        K := CircleEdge(VT[0], Pnt(S.World(S.Loops[L].CX, S.Loops[L].CY, S.Z2)), S.Loops[L].R);
        J := LineEdge(VB[0], VT[0], PB[0], DZ, S.Z2 - S.Z1);
        Bnd := Ori(B, L = 0);
        Add(Bnd, Ori(J, True));
        Add(Bnd, Ori(K, L <> 0));
        Add(Bnd, Ori(J, False));
        Bnd := Bound(Bnd, True);
        Fc := E('CYLINDRICAL_SURFACE('''',' + R(Axis(A, DZ, DX)) + ',' + Num(S.Loops[L].R) + ')');
        if L = 0 then Fc := E('ADVANCED_FACE('''',(' + Bnd + '),' + R(Fc) + ',.T.)')
        else Fc := E('ADVANCED_FACE('''',(' + Bnd + '),' + R(Fc) + ',.F.)');
        Add(Faces, R(Fc));
        Add(TopB, Bound(Ori(K, L = 0), L = 0));
        Add(BotB, Bound(Ori(B, L <> 0), L = 0));
        Continue;
      end;
      Pts := S.Loops[L].P;
      N := Length(Pts);
      SetLength(PB, N); SetLength(PT, N); SetLength(VB, N); SetLength(VT, N);
      SetLength(EB, N); SetLength(ET, N); SetLength(EV, N);
      for J := 0 to N - 1 do
      begin
        PB[J] := Pnt(S.World(Pts[J].X, Pts[J].Y, S.Z1));
        PT[J] := Pnt(S.World(Pts[J].X, Pts[J].Y, S.Z2));
        VB[J] := Vtx(PB[J]);
        VT[J] := Vtx(PT[J]);
        EV[J] := LineEdge(VB[J], VT[J], PB[J], DZ, S.Z2 - S.Z1);
      end;
      TopL := '';
      BotL := '';
      for J := 0 to N - 1 do
      begin
        K := (J + 1) mod N;
        Len := Hypot(Pts[K].X - Pts[J].X, Pts[K].Y - Pts[J].Y);
        UX := (Pts[K].X - Pts[J].X) / Len;
        UY := (Pts[K].Y - Pts[J].Y) / Len;
        W := LDir(UX, UY, 0);
        A := Dir(W);
        EB[J] := LineEdge(VB[J], VB[K], PB[J], A, Len);
        ET[J] := LineEdge(VT[J], VT[K], PT[J], A, Len);
        Nr := LDir(UY, -UX, 0);
        B := E('PLANE('''',' + R(Axis(PB[J], Dir(Nr), A)) + ')');
        Bnd := Ori(EB[J], True);
        Add(Bnd, Ori(EV[K], True));
        Add(Bnd, Ori(ET[J], False));
        Add(Bnd, Ori(EV[J], False));
        Add(Faces, R(E('ADVANCED_FACE('''',(' + Bound(Bnd, True) + '),' + R(B) + ',.T.)')));
        Add(TopL, Ori(ET[J], True));
      end;
      for J := N - 1 downto 0 do Add(BotL, Ori(EB[J], False));
      Add(TopB, Bound(TopL, L = 0));
      Add(BotB, Bound(BotL, L = 0));
    end;
    Sx := S.Loops[0].P[0].X;
    A := Pnt(S.World(Sx, S.Loops[0].P[0].Y, S.Z2));
    B := E('PLANE('''',' + R(Axis(A, DZ, DX)) + ')');
    Add(Faces, R(E('ADVANCED_FACE('''',(' + TopB + '),' + R(B) + ',.T.)')));
    A := Pnt(S.World(Sx, S.Loops[0].P[0].Y, S.Z1));
    B := E('PLANE('''',' + R(Axis(A, DZN, DX)) + ')');
    Add(Faces, R(E('ADVANCED_FACE('''',(' + BotB + '),' + R(B) + ',.T.)')));
    Result := E('CLOSED_SHELL('''',(' + Faces + '))');
    Result := E('MANIFOLD_SOLID_BREP(' + StepStr(S.Name) + ',' + R(Result) + ')');
  end;

var
  B, Q: Integer;
begin
  Id := 0;
  StyleColor := nil;
  StyleId := nil;
  Solids := '';
  Styles := '';
  for La := Low(La) to High(La) do LayerItems[La] := '';
  SL := TStringList.Create;
  try
    SL.LineBreak := #10;
    SL.Add('ISO-10303-21;');
    SL.Add('HEADER;');
    SL.Add('FILE_DESCRIPTION((''Modelo 3D da placa''),''2;1'');');
    SL.Add('FILE_NAME(' + StepStr(Title + '.step') + ',''' + FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', Now) +
      ''',(''''),(''''),''MultiSuite'',''MultiSuite'','''');');
    SL.Add('FILE_SCHEMA((''AUTOMOTIVE_DESIGN { 1 0 10303 214 1 1 1 1 }''));');
    SL.Add('ENDSEC;');
    SL.Add('DATA;');
    I := E('APPLICATION_CONTEXT(''core data for automotive mechanical design processes'')');
    E('APPLICATION_PROTOCOL_DEFINITION(''international standard'',''automotive_design'',2000,' + R(I) + ')');
    Q := E('PRODUCT_CONTEXT('''',' + R(I) + ',''mechanical'')');
    PD := E('PRODUCT(' + StepStr(Title) + ',' + StepStr(Title) + ','''',(' + R(Q) + '))');
    E('PRODUCT_RELATED_PRODUCT_CATEGORY(''part'',$,(' + R(PD) + '))');
    PD := E('PRODUCT_DEFINITION_FORMATION('''','''',' + R(PD) + ')');
    Q := E('PRODUCT_DEFINITION_CONTEXT(''part definition'',' + R(I) + ',''design'')');
    PD := E('PRODUCT_DEFINITION(''design'','''',' + R(PD) + ',' + R(Q) + ')');
    PD := E('PRODUCT_DEFINITION_SHAPE('''','''',' + R(PD) + ')');
    I := E('(LENGTH_UNIT()NAMED_UNIT(*)SI_UNIT(.MILLI.,.METRE.))');
    Q := E('(NAMED_UNIT(*)PLANE_ANGLE_UNIT()SI_UNIT($,.RADIAN.))');
    B := E('(NAMED_UNIT(*)SI_UNIT($,.STERADIAN.)SOLID_ANGLE_UNIT())');
    Ctx := E('UNCERTAINTY_MEASURE_WITH_UNIT(LENGTH_MEASURE(1.E-05),' + R(I) +
      ',''distance_accuracy_value'',''confusion accuracy'')');
    Ctx := E('(GEOMETRIC_REPRESENTATION_CONTEXT(3)GLOBAL_UNCERTAINTY_ASSIGNED_CONTEXT((' + R(Ctx) +
      '))GLOBAL_UNIT_ASSIGNED_CONTEXT((' + R(I) + ',' + R(Q) + ',' + R(B) +
      '))REPRESENTATION_CONTEXT(''Context #1'',''3D Context with UNIT and UNCERTAINTY''))');
    I := E('CARTESIAN_POINT('''',(0.0,0.0,0.0))');
    Q := E('DIRECTION('''',(0.0,0.0,1.0))');
    B := E('DIRECTION('''',(1.0,0.0,0.0))');
    Orig := Axis(I, Q, B);
    for I := 0 to Count - 1 do
    begin
      B := Brep(Solid(I));
      Add(Solids, R(B));
      Q := Style(Solid(I).Color);
      Add(Styles, R(E('STYLED_ITEM(''color'',(' + R(Q) + '),' + R(B) + ')')));
      Add(LayerItems[Solid(I).Layer], R(B));
    end;
    AbsRep := E('ADVANCED_BREP_SHAPE_REPRESENTATION(' + StepStr(Title) + ',(' + R(Orig) + ',' + Solids +
      '),' + R(Ctx) + ')');
    E('SHAPE_DEFINITION_REPRESENTATION(' + R(PD) + ',' + R(AbsRep) + ')');
    E('MECHANICAL_DESIGN_GEOMETRIC_PRESENTATION_REPRESENTATION('''',(' + Styles + '),' + R(Ctx) + ')');
    for La := Low(La) to High(La) do
      if LayerItems[La] <> '' then
        E('PRESENTATION_LAYER_ASSIGNMENT(' + StepStr(LAYER_NAMES[La]) + ','''',(' + LayerItems[La] + '))');
    SL.Add('ENDSEC;');
    SL.Add('END-ISO-10303-21;');
    Result := SL.Text;
  finally
    SL.Free;
  end;
end;

{ ---------------- glTF ---------------- }

{ imagem da face (mascara, cobre, pads e serigrafia), PNG }
function TMP3DModel.FaceTexture(Bottom: Boolean): TBytes;
const
  SS = 2;
var
  W, H, I, J, X, Y, K, L: Integer;
  Px: Double;
  Buf: array of LongWord;
  XS: array of Double;
  Img: TFPMemoryImage;
  Wr: TFPWriterPNG;
  Ms: TMemoryStream;
  C: TFPColor;
  R, G, B: LongWord;
  Loops: array of TCadPoly2;
  Q: TCadPoly2;
  La: TMP3DLayer;
  A, D: TCadVec3;
  DX, DY, Len: Double;

  { varredura par-impar de um conjunto de contornos }
  procedure Fill(const Ps: array of TCadPoly2; Col: LongWord);
  var
    Yy, N, U, V, Xa, Xb, Y0, Y1, Xx: Integer;
    Cy, T, Lo, Hi: Double;
    P1, P2: TCadVec2;
  begin
    Lo := 1e18;
    Hi := -1e18;
    for U := 0 to High(Ps) do
      for V := 0 to High(Ps[U]) do
      begin
        Lo := Min(Lo, Ps[U][V].Y);
        Hi := Max(Hi, Ps[U][V].Y);
      end;
    if Hi < Lo then Exit;
    Y0 := Max(0, Floor((FDoc.BoardH - Hi) * Px) - 1);
    Y1 := Min(H - 1, Ceil((FDoc.BoardH - Lo) * Px) + 1);
    for Yy := Y0 to Y1 do
    begin
      Cy := FDoc.BoardH - (Yy + 0.5) / Px;
      N := 0;
      for U := 0 to High(Ps) do
        for V := 0 to High(Ps[U]) do
        begin
          P1 := Ps[U][V];
          P2 := Ps[U][(V + 1) mod Length(Ps[U])];
          if (P1.Y > Cy) = (P2.Y > Cy) then Continue;
          T := (P1.X + (P2.X - P1.X) * (Cy - P1.Y) / (P2.Y - P1.Y)) * Px;
          if N = Length(XS) then SetLength(XS, Max(32, N * 2));
          { insercao ordenada }
          Xx := N;
          while (Xx > 0) and (XS[Xx - 1] > T) do
          begin
            XS[Xx] := XS[Xx - 1];
            Dec(Xx);
          end;
          XS[Xx] := T;
          Inc(N);
        end;
      U := 0;
      while U + 1 < N do
      begin
        Xa := Max(0, Ceil(EnsureRange(XS[U], -1, W + 1) - 0.5));
        Xb := Min(W - 1, Ceil(EnsureRange(XS[U + 1], -1, W + 1) - 0.5) - 1);
        for Xx := Xa to Xb do Buf[Yy * W + Xx] := Col;
        Inc(U, 2);
      end;
    end;
  end;

begin
  Result := nil;
  XS := nil;
  { ate 20 pontos por mm e 2048 pontos no lado maior, desenhado no dobro }
  Px := Min(20, 2048 / Max(FDoc.BoardW, FDoc.BoardH));
  W := Max(8, Round(FDoc.BoardW * Px)) * SS;
  H := Max(8, Round(FDoc.BoardH * Px)) * SS;
  Px := Px * SS;
  Buf := nil;
  SetLength(Buf, W * H);
  for I := 0 to High(Buf) do Buf[I] := FScene.MaskColor;
  if Bottom then La := xlBottomCopper else La := xlTopCopper;
  for I := 0 to Count - 1 do
    if (Solid(I).Layer = La) or ((Solid(I).Layer = xlPads) and ((Solid(I).Z1 < 0) = Bottom)) then
    begin
      Loops := nil;
      SetLength(Loops, Length(Solid(I).Loops));
      for J := 0 to High(Loops) do Loops[J] := Solid(I).Loops[J].P;
      Fill(Loops, Solid(I).Color);
    end;
  for I := 0 to High(FScene.Lines) do
  begin
    A := FScene.Lines[I].A;
    D := FScene.Lines[I].B;
    if (A.Y < 0) <> Bottom then Continue;
    DX := D.X - A.X;
    DY := -D.Z + A.Z;
    Len := Hypot(DX, DY);
    if Len < 1e-9 then Continue;
    DX := DX / Len * SILK_W / 2;
    DY := DY / Len * SILK_W / 2;
    Q := nil;
    SetLength(Q, 4);
    Q[0].X := A.X - DX + DY; Q[0].Y := -A.Z - DY - DX;
    Q[1].X := D.X + DX + DY; Q[1].Y := -D.Z + DY - DX;
    Q[2].X := D.X + DX - DY; Q[2].Y := -D.Z + DY + DX;
    Q[3].X := A.X - DX - DY; Q[3].Y := -A.Z - DY + DX;
    Fill([Q], FScene.Lines[I].Color);
  end;
  Img := TFPMemoryImage.Create(W div SS, H div SS);
  Wr := TFPWriterPNG.Create;
  Ms := TMemoryStream.Create;
  try
    for Y := 0 to H div SS - 1 do
      for X := 0 to W div SS - 1 do
      begin
        R := 0; G := 0; B := 0;
        for K := 0 to SS - 1 do
          for L := 0 to SS - 1 do
          begin
            I := (Y * SS + K) * W + X * SS + L;
            Inc(R, (Buf[I] shr 16) and $FF);
            Inc(G, (Buf[I] shr 8) and $FF);
            Inc(B, Buf[I] and $FF);
          end;
        C.Red := (R div (SS * SS)) * 257;
        C.Green := (G div (SS * SS)) * 257;
        C.Blue := (B div (SS * SS)) * 257;
        C.Alpha := $FFFF;
        Img.Colors[X, Y] := C;
      end;
    Wr.Indexed := False;
    Wr.WordSized := False;
    Wr.UseAlpha := False;
    Wr.GrayScale := False;
    Img.SaveToStream(Ms, Wr);
    SetLength(Result, Ms.Size);
    Move(Ms.Memory^, Result[0], Ms.Size);
  finally
    Ms.Free;
    Wr.Free;
    Img.Free;
  end;
end;

procedure TMP3DModel.WriteGLB(S: TStream);
type
  TGroup = record
    Node, Mat: Integer;
    N: Integer;
    Pos, Nor, UV: array of Single;
    HasUV: Boolean;
  end;
var
  Root, O, Pb: TJSONObject;
  Views, Accs, Mats, Meshes, Nodes, Scn, Prims, Arr: TJSONArray;
  Bin: TMemoryStream;
  Groups: array of TGroup;
  MatKey: array of string;
  NodeName: array of string;
  CompNode: array of Integer;
  I, J, K, G, MatId, NodeId, NBoard, NPads: Integer;
  Sd: TMP3DSolid;
  T: TMP3DTris;
  Js: string;
  H: array[0..4] of LongWord;
  Png: TBytes;
  P0, P1: array[0..2] of Double;

  function Lin(C: Integer): Double;     { sRGB -> linear }
  begin
    Result := C / 255;
    if Result <= 0.04045 then Result := Result / 12.92
    else Result := Power((Result + 0.055) / 1.055, 2.4);
    Result := RoundTo(Result, -6);
  end;

  function Nums(const V: array of Double): TJSONArray;
  var
    Q: Integer;
  begin
    Result := TJSONArray.Create;
    for Q := 0 to High(V) do Result.Add(V[Q]);
  end;

  { Tex: -1 sem textura, 0 cima, 1 baixo }
  function Material(Col: LongWord; Al: Double; Tex: Integer): Integer;
  var
    Key: string;
    Q: Integer;
    M, Pbr: TJSONObject;
    Metal: Boolean;
  begin
    Key := IntToHex(Col, 6) + '/' + Num(Al) + '/' + IntToStr(Tex);
    for Q := 0 to High(MatKey) do
      if MatKey[Q] = Key then Exit(Q);
    Result := Length(MatKey);
    SetLength(MatKey, Result + 1);
    MatKey[Result] := Key;
    M := TJSONObject.Create;
    Pbr := TJSONObject.Create;
    if Tex >= 0 then
    begin
      if Tex = 0 then M.Add('name', 'Face superior') else M.Add('name', 'Face inferior');
      Pbr.Add('baseColorTexture', TJSONObject.Create(['index', Tex]));
      Pbr.Add('metallicFactor', 0.0);
      Pbr.Add('roughnessFactor', 0.55);
    end
    else
    begin
      M.Add('name', '#' + IntToHex(Col, 6));
      Pbr.Add('baseColorFactor', Nums([Lin((Col shr 16) and $FF), Lin((Col shr 8) and $FF), Lin(Col and $FF), Al]));
      Metal := (Col = $C87533) or (Col = $D9B44A) or (Col = $C8CCD0) or (Col = $C0C4C8);
      Pbr.Add('metallicFactor', IfThen(Metal, 0.6, 0.0));
      Pbr.Add('roughnessFactor', IfThen(Metal, 0.35, 0.6));
      if Al < 0.999 then M.Add('alphaMode', 'BLEND');
    end;
    M.Add('pbrMetallicRoughness', Pbr);
    Mats.Add(M);
  end;

  function NewNode(const Nm: string): Integer;
  begin
    Result := Length(NodeName);
    SetLength(NodeName, Result + 1);
    NodeName[Result] := Nm;
  end;

  function Group(ANode, AMat: Integer; UV: Boolean): Integer;
  var
    Q: Integer;
  begin
    for Q := High(Groups) downto 0 do
      if (Groups[Q].Node = ANode) and (Groups[Q].Mat = AMat) then Exit(Q);
    Result := Length(Groups);
    SetLength(Groups, Result + 1);
    Groups[Result] := Default(TGroup);
    Groups[Result].Node := ANode;
    Groups[Result].Mat := AMat;
    Groups[Result].HasUV := UV;
  end;

  function View(const Data; Size, Target: Integer): Integer;
  var
    V: TJSONObject;
    Z: Byte;
  begin
    Z := 0;
    while Bin.Size mod 4 <> 0 do Bin.WriteBuffer(Z, 1);
    V := TJSONObject.Create(['buffer', 0, 'byteOffset', Integer(Bin.Size), 'byteLength', Size]);
    if Target > 0 then V.Add('target', Target);
    Bin.WriteBuffer(Data, Size);
    Result := Views.Add(V);
  end;

  procedure PutVertex(var Gr: TGroup; const P, N: TCadVec3);
  begin
    if (Gr.N + 1) * 3 > Length(Gr.Pos) then
    begin
      SetLength(Gr.Pos, Max(384, Length(Gr.Pos) * 2));
      SetLength(Gr.Nor, Length(Gr.Pos));
      if Gr.HasUV then SetLength(Gr.UV, Length(Gr.Pos));
    end;
    { metros, Y para cima }
    Gr.Pos[Gr.N * 3] := P.X / 1000;
    Gr.Pos[Gr.N * 3 + 1] := P.Z / 1000;
    Gr.Pos[Gr.N * 3 + 2] := -P.Y / 1000;
    Gr.Nor[Gr.N * 3] := N.X;
    Gr.Nor[Gr.N * 3 + 1] := N.Z;
    Gr.Nor[Gr.N * 3 + 2] := -N.Y;
    if Gr.HasUV then
    begin
      Gr.UV[Gr.N * 2] := P.X / FDoc.BoardW;
      Gr.UV[Gr.N * 2 + 1] := 1 - P.Y / FDoc.BoardH;
    end;
    Inc(Gr.N);
  end;

  procedure PadTo4(var Z: string);
  begin
    while Length(Z) mod 4 <> 0 do Z := Z + ' ';
  end;

begin
  Groups := nil;
  MatKey := nil;
  NodeName := nil;
  Root := TJSONObject.Create;
  Bin := TMemoryStream.Create;
  try
    Root.Add('asset', TJSONObject.Create(['version', '2.0', 'generator', 'MultiSuite']));
    Views := TJSONArray.Create; Accs := TJSONArray.Create; Mats := TJSONArray.Create;
    Meshes := TJSONArray.Create; Nodes := TJSONArray.Create; Scn := TJSONArray.Create;
    Root.Add('scene', 0);
    Root.Add('scenes', TJSONArray.Create([TJSONObject.Create(['name', Title, 'nodes', Scn])]));
    Root.Add('nodes', Nodes);
    Root.Add('meshes', Meshes);
    Root.Add('materials', Mats);
    Root.Add('accessors', Accs);
    Root.Add('bufferViews', Views);
    NBoard := NewNode('Placa');
    NPads := -1;
    CompNode := nil;
    SetLength(CompNode, FDoc.ComponentCount);
    for I := 0 to High(CompNode) do CompNode[I] := -1;
    for I := 0 to Count - 1 do
    begin
      Sd := Solid(I);
      { as trilhas estao na textura da face, junto com a serigrafia }
      if Sd.Layer in [xlTopCopper, xlBottomCopper] then Continue;
      if Sd.Comp >= 0 then
      begin
        if CompNode[Sd.Comp] < 0 then CompNode[Sd.Comp] := NewNode(Sd.Name);
        NodeId := CompNode[Sd.Comp];
      end
      else if Sd.Layer = xlPads then
      begin
        if NPads < 0 then NPads := NewNode('Pads');
        NodeId := NPads;
      end
      else NodeId := NBoard;
      T := Sd.Triangles;
      for J := 0 to High(T) do
      begin
        if (Sd.Layer = xlBoard) and (T[J].Side > 0) then
          MatId := Material(Sd.Color, 1, T[J].Side - 1)
        else MatId := Material(Sd.Color, Sd.Alpha, -1);
        G := Group(NodeId, MatId, (Sd.Layer = xlBoard) and (T[J].Side > 0));
        for K := 0 to 2 do PutVertex(Groups[G], T[J].P[K], T[J].N[K]);
      end;
    end;
    for I := 0 to High(NodeName) do
    begin
      Prims := TJSONArray.Create;
      for G := 0 to High(Groups) do
      begin
        if Groups[G].Node <> I then Continue;
        for K := 0 to 2 do
        begin
          P0[K] := Groups[G].Pos[K];
          P1[K] := P0[K];
        end;
        for J := 0 to Groups[G].N - 1 do
          for K := 0 to 2 do
          begin
            P0[K] := Min(P0[K], Groups[G].Pos[J * 3 + K]);
            P1[K] := Max(P1[K], Groups[G].Pos[J * 3 + K]);
          end;
        O := TJSONObject.Create;
        J := View(Groups[G].Pos[0], Groups[G].N * 12, 34962);
        O.Add('POSITION', Accs.Add(TJSONObject.Create(['bufferView', J, 'componentType', 5126,
          'count', Groups[G].N, 'type', 'VEC3', 'min', Nums(P0), 'max', Nums(P1)])));
        J := View(Groups[G].Nor[0], Groups[G].N * 12, 34962);
        O.Add('NORMAL', Accs.Add(TJSONObject.Create(['bufferView', J, 'componentType', 5126,
          'count', Groups[G].N, 'type', 'VEC3'])));
        if Groups[G].HasUV then
        begin
          J := View(Groups[G].UV[0], Groups[G].N * 8, 34962);
          O.Add('TEXCOORD_0', Accs.Add(TJSONObject.Create(['bufferView', J, 'componentType', 5126,
            'count', Groups[G].N, 'type', 'VEC2'])));
        end;
        Pb := TJSONObject.Create(['material', Groups[G].Mat]);
        Pb.Add('attributes', O);
        Prims.Add(Pb);
      end;
      Meshes.Add(TJSONObject.Create(['name', NodeName[I], 'primitives', Prims]));
      Nodes.Add(TJSONObject.Create(['name', NodeName[I], 'mesh', I]));
      Scn.Add(I);
    end;
    Arr := TJSONArray.Create;
    Root.Add('images', Arr);
    for I := 0 to 1 do
    begin
      Png := FaceTexture(I = 1);
      Arr.Add(TJSONObject.Create(['mimeType', 'image/png', 'bufferView', View(Png[0], Length(Png), 0)]));
    end;
    Root.Add('samplers', TJSONArray.Create([TJSONObject.Create(['magFilter', 9729, 'minFilter', 9987,
      'wrapS', 33071, 'wrapT', 33071])]));
    Root.Add('textures', TJSONArray.Create([TJSONObject.Create(['sampler', 0, 'source', 0]),
      TJSONObject.Create(['sampler', 0, 'source', 1])]));
    K := 0;
    while Bin.Size mod 4 <> 0 do Bin.WriteBuffer(K, 1);
    Root.Add('buffers', TJSONArray.Create([TJSONObject.Create(['byteLength', Integer(Bin.Size)])]));
    Js := Root.AsJSON;
    PadTo4(Js);
    H[0] := $46546C67;                       { 'glTF' }
    H[1] := 2;
    H[2] := 12 + 8 + Length(Js) + 8 + Bin.Size;
    H[3] := Length(Js);
    H[4] := $4E4F534A;                       { 'JSON' }
    S.WriteBuffer(H, 20);
    S.WriteBuffer(Js[1], Length(Js));
    H[0] := Bin.Size;
    H[1] := $004E4942;                       { 'BIN' }
    S.WriteBuffer(H, 8);
    S.WriteBuffer(Bin.Memory^, Bin.Size);
  finally
    Bin.Free;
    Root.Free;
  end;
end;

{ ---------------- MultiAssembly ---------------- }

function TMP3DModel.CompBounds(AComp: Integer; All: Boolean): TCadBox3;
var
  I, L, K: Integer;
  S: TMP3DSolid;
begin
  Result := BoxEmpty;
  for I := 0 to Count - 1 do
  begin
    S := Solid(I);
    if not All and (S.Comp <> AComp) then Continue;
    for L := 0 to High(S.Loops) do
      for K := 0 to High(S.Loops[L].P) do
      begin
        BoxAdd(Result, S.World(S.Loops[L].P[K].X, S.Loops[L].P[K].Y, S.Z1));
        BoxAdd(Result, S.World(S.Loops[L].P[K].X, S.Loops[L].P[K].Y, S.Z2));
      end;
  end;
end;

{ primitivas do MultiAssembly com o canto Org em 0,0,0; AComp = -2: tudo }
function TMP3DModel.GeometryJSON(AComp: Integer; const Org: TCadVec3): TJSONArray;
var
  I, J: Integer;
  S: TMP3DSolid;
  O: TJSONObject;
  Poly: TCadPoly2;
  PA: TJSONArray;
  A: TCadVec3;
  Hex: string;

  function RV(V: Double): Double;
  begin
    Result := RoundTo(V, -4);
  end;

  function Vec(X, Y, Z: Double): TJSONArray;
  begin
    Result := TJSONArray.Create([RV(X), RV(Y), RV(Z)]);
  end;

  { furos ligados ao contorno por um corte de largura zero }
  function Slit(Sd: TMP3DSolid): TCadPoly2;
  var
    L, U, V, BU, BV, N, W: Integer;
    D, Best: Double;
    H, R: TCadPoly2;
  begin
    Result := Copy(Sd.Loops[0].P);
    for L := 1 to High(Sd.Loops) do
    begin
      H := Sd.Loops[L].P;
      Best := 1e18; BU := 0; BV := 0;
      for U := 0 to High(Result) do
        for V := 0 to High(H) do
        begin
          D := Sqr(Result[U].X - H[V].X) + Sqr(Result[U].Y - H[V].Y);
          if D < Best then begin Best := D; BU := U; BV := V; end;
        end;
      R := nil;
      SetLength(R, Length(Result) + Length(H) + 2);
      N := 0;
      for U := 0 to BU do begin R[N] := Result[U]; Inc(N); end;
      for W := 0 to Length(H) do begin R[N] := H[(BV + W) mod Length(H)]; Inc(N); end;
      for U := BU to High(Result) do begin R[N] := Result[U]; Inc(N); end;
      Result := R;
    end;
  end;

  function IsRect(const P: TCadPoly2): Boolean;
  begin
    Result := (Length(P) = 4) and SameValue(P[0].Y, P[1].Y, 1e-6) and SameValue(P[1].X, P[2].X, 1e-6) and
      SameValue(P[2].Y, P[3].Y, 1e-6) and SameValue(P[3].X, P[0].X, 1e-6) and (P[1].X > P[0].X);
  end;

begin
  Result := TJSONArray.Create;
  for I := 0 to Count - 1 do
  begin
    S := Solid(I);
    if (AComp <> -2) and (S.Comp <> AComp) then Continue;
    Hex := '#' + IntToHex(S.Color, 6);
    A := S.World(S.Loops[0].CX, S.Loops[0].CY, S.Z1);
    O := TJSONObject.Create;
    if S.Loops[0].Circle and ((Length(S.Loops) = 1) or ((Length(S.Loops) = 2) and S.Loops[1].Circle)) then
    begin
      O.Add('type', 'cyl');
      if Abs(S.AZ.Z) > 0.5 then O.Add('axis', 'z')
      else if Abs(S.AZ.X) > 0.5 then
      begin
        O.Add('axis', 'x');
        if S.AZ.X < 0 then A.X := A.X - (S.Z2 - S.Z1);
      end
      else
      begin
        O.Add('axis', 'y');
        if S.AZ.Y < 0 then A.Y := A.Y - (S.Z2 - S.Z1);
      end;
      O.Add('at', Vec(A.X - Org.X, A.Y - Org.Y, A.Z - Org.Z));
      O.Add('r', RV(S.Loops[0].R));
      if Length(S.Loops) = 2 then O.Add('ri', RV(S.Loops[1].R));
      O.Add('h', RV(S.Z2 - S.Z1));
      O.Add('seg', IfThen(S.Loops[0].R > 2, 24, 12));
    end
    else if IsRect(S.Loops[0].P) and ((Length(S.Loops) = 1) or (S.Layer = xlBoard)) then
    begin
      Poly := S.Loops[0].P;
      O.Add('type', 'box');
      O.Add('at', Vec(Poly[0].X - Org.X, Poly[0].Y - Org.Y, S.Z1 - Org.Z));
      O.Add('size', Vec(Poly[2].X - Poly[0].X, Poly[2].Y - Poly[0].Y, S.Z2 - S.Z1));
    end
    else
    begin
      Poly := Slit(S);
      O.Add('type', 'prism');
      O.Add('axis', 'z');
      O.Add('at', Vec(-Org.X, -Org.Y, S.Z1 - Org.Z));
      O.Add('h', RV(S.Z2 - S.Z1));
      PA := TJSONArray.Create;
      for J := 0 to High(Poly) do PA.Add(TJSONArray.Create([RV(Poly[J].X), RV(Poly[J].Y)]));
      O.Add('poly', PA);
    end;
    O.Add('color', Hex);
    Result.Add(O);
    { furos da placa: decalque escuro nas duas faces, como nas pecas da biblioteca }
    if S.Layer = xlBoard then
      for J := 1 to High(S.Loops) do
        if S.Loops[J].Circle then
        begin
          Result.Add(TJSONObject.Create(['type', 'disk', 'axis', 'z', 'at', Vec(S.Loops[J].CX - Org.X,
            S.Loops[J].CY - Org.Y, S.Z2 - Org.Z + 0.01), 'r', RV(S.Loops[J].R), 'color', '#' + IntToHex(COL_HOLE, 6)]));
          Result.Add(TJSONObject.Create(['type', 'disk', 'axis', 'z', 'at', Vec(S.Loops[J].CX - Org.X,
            S.Loops[J].CY - Org.Y, S.Z1 - Org.Z - 0.01), 'r', RV(S.Loops[J].R), 'color', '#' + IntToHex(COL_HOLE, 6)]));
        end;
  end;
end;

function XYZ(X, Y, Z: Double): TJSONObject;
begin
  Result := TJSONObject.Create(['x', RoundTo(X, -4), 'y', RoundTo(Y, -4), 'z', RoundTo(Z, -4)]);
end;

{ cor no formato do MultiAssembly (TColor, BGR) }
function BGR(C: LongWord): Integer;
begin
  Result := Integer(((C and $FF) shl 16) or (C and $FF00) or ((C shr 16) and $FF));
end;

function TMP3DModel.AssemblyJSON: TJSONObject;
const
  { posicoes em TAssemblyComponentKind (o arquivo de montagem grava o numero) }
  KIND_PCB = 17;
  KIND_OTHER = 23;
var
  Comps: TJSONArray;
  I: Integer;
  Used: TStringList;

  procedure Item(AComp: Integer; const AId, ANome, AModel: string; AKind: Integer; Col: LongWord);
  var
    O: TJSONObject;
    B: TCadBox3;
    Geo: TJSONArray;
    Ident: string;
    K: Integer;
  begin
    B := CompBounds(AComp, False);
    Geo := GeometryJSON(AComp, B.Min);
    if Geo.Count = 0 then                 { sem corpo: furo de fixacao, ponto de solda }
    begin
      Geo.Free;
      Exit;
    end;
    Ident := AId;
    K := 2;
    while Used.IndexOf(Ident) >= 0 do
    begin
      Ident := AId + '_' + IntToStr(K);
      Inc(K);
    end;
    Used.Add(Ident);
    O := TJSONObject.Create(['id', Ident, 'name', ANome, 'model', AModel, 'source_ref', '',
      'category', 'eletronica', 'material', '', 'kind', AKind, 'fixed', True, 'color', BGR(Col)]);
    O.Add('position', XYZ(B.Min.X, B.Min.Y, B.Min.Z));
    O.Add('rotation', XYZ(0, 0, 0));
    O.Add('size', XYZ(B.Max.X - B.Min.X, B.Max.Y - B.Min.Y, B.Max.Z - B.Min.Z));
    O.Add('ports', TJSONArray.Create);
    O.Add('geometry', Geo);
    Comps.Add(O);
  end;

begin
  Result := TJSONObject.Create(['name', Title, 'version', '1.0', 'author', 'MultiSuite', 'units', 'mm']);
  Comps := TJSONArray.Create;
  Result.Add('components', Comps);
  Result.Add('wires', TJSONArray.Create);
  Result.Add('relations', TJSONArray.Create);
  Result.Add('steps', TJSONArray.Create);
  Used := TStringList.Create;
  try
    Item(-1, 'PLACA', Title, Format('Placa %.1f x %.1f mm', [FDoc.BoardW, FDoc.BoardH], FS), KIND_PCB,
      FScene.MaskColor);
    for I := 0 to FDoc.ComponentCount - 1 do
      if FDoc.Component(I).Footprint <> nil then
        Item(I, CompName(I), Trim(CompName(I) + ' ' + FDoc.Component(I).Value),
          FDoc.Component(I).Footprint.Name, KIND_OTHER, FDoc.Component(I).Footprint.BodyColor);
  finally
    Used.Free;
  end;
end;

function TMP3DModel.PartJSON: TJSONObject;
var
  B: TCadBox3;
begin
  B := CompBounds(-1, True);
  Result := TJSONObject.Create(['name', Title,
    'model', Format('Placa %.1f x %.1f mm', [FDoc.BoardW, FDoc.BoardH], FS),
    'category', 'eletronica', 'kind', ACK_PCB, 'material', 'FR4', 'color', BGR(FScene.MaskColor)]);
  Result.Add('size', XYZ(B.Max.X - B.Min.X, B.Max.Y - B.Min.Y, B.Max.Z - B.Min.Z));
  Result.Add('ports', TJSONArray.Create);
  Result.Add('description', 'Placa montada, exportada do MakePCB / LaserPCB');
  Result.Add('geometry', GeometryJSON(-2, B.Min));
end;

{ ---------------- gravacao ---------------- }

function McadText(const ATitle, StepFile: string): string;
const
  STD: array[0..2] of string = ('frontal', 'superior', 'lateral');
  NOMES: array[0..2] of string = ('Plano Frontal', 'Plano Superior', 'Plano Lateral');
var
  Root: TJSONObject;
  F: TJSONArray;
  I: Integer;

  procedure Feat(Id: Integer; const Kind, Nm: string; P: TJSONObject);
  var
    O: TJSONObject;
  begin
    O := TJSONObject.Create(['id', Id, 'kind', Kind, 'name', Nm, 'suppressed', False]);
    O.Add('params', P);
    F.Add(O);
  end;

begin
  Root := TJSONObject.Create(['format', 'multicad', 'version', 1, 'name', ATitle, 'units', 'mm',
    'next_id', 6, 'rollback', -1]);
  try
    F := TJSONArray.Create;
    Root.Add('features', F);
    for I := 0 to 2 do
      Feat(I + 1, 'plane', NOMES[I], TJSONObject.Create(['type', 'standard', 'std', STD[I]]));
    Feat(4, 'origin', 'Origem', TJSONObject.Create);
    Feat(5, 'import', 'Placa', TJSONObject.Create(['file', StepFile]));
    Result := Root.FormatJSON([], 2);
  finally
    Root.Free;
  end;
end;

procedure TMP3DModel.SaveTo(const FileName: string; Fmt: TMP3DFormat);

  { grava ao lado e so entao troca: uma falha nao estraga o arquivo que existia }
  procedure Commit(M: TMemoryStream; const Target: string);
  var
    Tmp: string;
  begin
    Tmp := Target + '.tmp';
    try
      M.SaveToFile(Tmp);
      if FileExists(Target) and not DeleteFile(Target) then
        raise Exception.Create('Nao foi possivel substituir ' + Target + '. Feche o programa que esta com ele aberto.');
      if not RenameFile(Tmp, Target) then raise Exception.Create('Nao foi possivel gravar ' + Target);
    except
      DeleteFile(Tmp);
      raise;
    end;
  end;

  procedure CommitText(const Txt, Target: string);
  var
    M: TMemoryStream;
  begin
    M := TMemoryStream.Create;
    try
      M.WriteBuffer(Txt[1], Length(Txt));
      Commit(M, Target);
    finally
      M.Free;
    end;
  end;

  procedure CommitJSON(O: TJSONObject);
  begin
    try
      CommitText(O.FormatJSON([foSingleLineArray], 2), FileName);
    finally
      O.Free;
    end;
  end;

var
  M: TMemoryStream;
begin
  case Fmt of
    m3STL, m3GLB:
      begin
        M := TMemoryStream.Create;
        try
          if Fmt = m3STL then WriteSTL(M) else WriteGLB(M);
          Commit(M, FileName);
        finally
          M.Free;
        end;
      end;
    m3DXF: CommitText(DXFText, FileName);
    m3STEP: CommitText(StepText(False), FileName);
    m3MultiCAD:
      begin
        CommitText(StepText(True), MP3DSideStep(FileName));
        CommitText(McadText(Title, ExtractFileName(MP3DSideStep(FileName))), FileName);
      end;
    m3Assembly: CommitJSON(AssemblyJSON);
    m3AssemblyPart: CommitJSON(PartJSON);
  end;
end;

initialization
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  FS.ThousandSeparator := #0;

end.
