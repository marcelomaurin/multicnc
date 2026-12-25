unit multicad_mesh;

{ MultiCAD - malha de triangulos com faces rotuladas (decisoes D1/D2).

  Cada triangulo aponta para uma face (TCadFaceInfo) com o nome estavel
  ("Extrude2/inicio", "Extrude2/lat:7") e o tipo de superficie com os
  parametros (plano, cilindro, cone...). Selecionar "a face" = todos os
  triangulos com o mesmo indice de face.

  Regras:
  - vertices soldados com a tolerancia do modelo (CAD_TOL = 0,001 mm);
  - triangulos em sentido anti-horario vistos de fora (normal para fora);
  - um solido valido e fechado: cada aresta orientada (a,b) aparece uma
    vez e a aresta (b,a) aparece uma vez (CheckClosed). }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Generics.Collections, multicad_types;

type
  TCadSurfKind = (skPlane, skCylinder, skCone, skSphere, skTorus, skOther);

  TCadFaceInfo = record
    Name: string;
    Surf: TCadSurfKind;
    Origin: TCadVec3;   { plano: ponto; cilindro/cone: ponto do eixo }
    Axis: TCadVec3;     { plano: normal; cilindro/cone: direcao do eixo }
    Radius: Double;     { cilindro, esfera, toro (maior), cone (na origem) }
    Radius2: Double;    { toro (menor); cone: meio angulo em graus }
  end;

  TCadTri = record
    A, B, C: Integer;
    Face: Integer;
  end;

  TCadMat3x3 = array[0..2, 0..2] of Double;

  TCadVertexWeights = record
    Joints: array[0..3] of Integer;
    Weights: array[0..3] of Double;
    HasBindPoints: Boolean;
    BindPoints: array[0..3] of TCadVec3;
  end;
  TCadVertexWeightArray = array of TCadVertexWeights;

  TCadMassProps = record
    Volume: Double;     { mm3 }
    Area: Double;       { mm2 }
    Centroid: TCadVec3; { centro de massa (densidade uniforme) }
    { tensor de inercia no centro de massa, por unidade de densidade (mm5):
      Inertia[i][i] = Ixx/Iyy/Izz, fora da diagonal = -produtos de inercia.
      Multiplicar pela densidade (g/mm3) da g.mm2. }
    Inertia: array[0..2, 0..2] of Double;
  end;

{ Tensor de varios corpos somados, no centro de massa comum C
  (teorema dos eixos paralelos). }
procedure CadCombineInertia(const Parts: array of TCadMassProps; const C: TCadVec3;
  out I3: TCadMat3x3);
{ Momentos principais (autovalores, crescentes) e eixos (colunas) do tensor. }
procedure CadPrincipalMoments(const I3: TCadMat3x3; out M: TCadVec3; out Axes: TCadMat3x3);

type

  TCadMesh = class
  private
    FVerts: array of TCadVec3;
    FVertCount: Integer;
    FTris: array of TCadTri;
    FTriCount: Integer;
    FFaces: array of TCadFaceInfo;
    FTol: Double;
    FGrid: specialize TDictionary<Int64, Integer>;
    FNext: array of Integer;
    function CellKey(IX, IY, IZ: Int64): Int64;
    procedure GridInsert(AIndex: Integer);
    function GetVert(I: Integer): TCadVec3;
    function GetTri(I: Integer): TCadTri;
    function GetFace(I: Integer): TCadFaceInfo;
  public
    SkinJoints: TCadStrArray;
    SkinVertices: TCadVertexWeightArray;
    procedure SetVertexSkin(Index: Integer; const Binding: TCadVertexWeights);
    constructor Create(ATolerance: Double = CAD_TOL);
    destructor Destroy; override;
    procedure Clear;
    function Clone: TCadMesh;
    { Devolve o indice do vertice; reaproveita um existente a menos de Tol. }
    function AddVertex(const P: TCadVec3): Integer;
    { Acrescenta sem procurar vertice proximo (o chamador garante). }
    function AddVertexRaw(const P: TCadVec3): Integer;
    { Move um vertice (reparo de malha). A busca de solda nao e refeita:
      usar so em ajustes menores que a tolerancia. }
    procedure SetVert(I: Integer; const P: TCadVec3);
    function AddFace(const AInfo: TCadFaceInfo): Integer;
    function AddPlaneFace(const AName: string; const AOrigin, ANormal: TCadVec3): Integer;
    { Ignora triangulos degenerados (vertices repetidos). Devolve False se ignorou. }
    function AddTri(A, B, C, AFace: Integer): Boolean;
    function AddTriP(const PA, PB, PC: TCadVec3; AFace: Integer): Boolean;
    { Quadrilatero A-B-C-D (anti-horario) em dois triangulos. }
    procedure AddQuadP(const PA, PB, PC, PD: TCadVec3; AFace: Integer);
    { Junta outra malha (faces com os mesmos nomes viram a mesma face). }
    procedure Append(Other: TCadMesh);
    procedure Transform(const M: TCadMat4);
    procedure Flip;
    { Renomeia uma face (padroes: "PadrãoL1/2/Corte-Extrusão1/fim"). }
    procedure SetFaceName(I: Integer; const AName: string);
    { Recalcula normal (e ponto) das faces planas pelos triangulos. }
    procedure RefreshPlaneNormals;

    function VertCount: Integer;
    function TriCount: Integer;
    function FaceCount: Integer;
    property Verts[I: Integer]: TCadVec3 read GetVert;
    property Tris[I: Integer]: TCadTri read GetTri;
    property Faces[I: Integer]: TCadFaceInfo read GetFace;
    function FaceIndex(const AName: string): Integer;
    function FaceTriCount(AFace: Integer): Integer;
    function FaceArea(AFace: Integer): Double;
    function TriNormal(I: Integer): TCadVec3;
    function TriArea(I: Integer): Double;

    function Volume: Double;
    function Area: Double;
    function Bounds: TCadBox3;
    function MassProps: TCadMassProps;
    { Malha fechada e orientada (2-variedade). AError explica o primeiro problema. }
    function CheckClosed(out AError: string): Boolean;
    function IsClosed: Boolean;
    property Tolerance: Double read FTol;
  end;

function CadFaceInfo(const AName: string; ASurf: TCadSurfKind; const AOrigin,
  AAxis: TCadVec3; ARadius: Double = 0; ARadius2: Double = 0): TCadFaceInfo;
{ Numero de segmentos para um circulo de raio R com erro de corda ChordTol. }
function CadCircleSegments(R: Double; ChordTol: Double = 0.01): Integer;
{ Bloco alinhado aos eixos. Faces: <prefixo>/xmin, xmax, ymin, ymax, zmin, zmax. }
function CadMakeBox(const AMin, AMax: TCadVec3; const APrefix: string): TCadMesh;
{ Cilindro de base em ABase, eixo AAxis (unitario apos normalizar), altura AH.
  Faces: <prefixo>/base, <prefixo>/topo, <prefixo>/cil. }
function CadMakeCylinder(const ABase, AAxis: TCadVec3; AR, AH: Double;
  const APrefix: string; ASegments: Integer = 0): TCadMesh;

implementation

function Co(const V: TCadVec3; I: Integer): Double; forward;


function CadFaceInfo(const AName: string; ASurf: TCadSurfKind; const AOrigin,
  AAxis: TCadVec3; ARadius: Double; ARadius2: Double): TCadFaceInfo;
begin
  Result.Name := AName;
  Result.Surf := ASurf;
  Result.Origin := AOrigin;
  Result.Axis := AAxis;
  Result.Radius := ARadius;
  Result.Radius2 := ARadius2;
end;

function CadCircleSegments(R: Double; ChordTol: Double): Integer;
var
  C: Double;
begin
  if (R <= 0) or (ChordTol <= 0) then
    Exit(24);
  C := 1 - ChordTol / R;
  if C <= -1 then
    Exit(24);
  if C >= 1 then
    Exit(720);
  Result := Ceil(Pi / ArcCos(C));
  Result := EnsureRange(Result, 24, 720);
  { multiplo de 4: quadrantes ficam com vertice exato }
  Result := ((Result + 3) div 4) * 4;
end;

{ TCadMesh }

constructor TCadMesh.Create(ATolerance: Double);
begin
  inherited Create;
  FTol := ATolerance;
  if FTol <= 0 then
    FTol := CAD_TOL;
  FGrid := specialize TDictionary<Int64, Integer>.Create;
end;

destructor TCadMesh.Destroy;
begin
  FGrid.Free;
  inherited;
end;

procedure TCadMesh.Clear;
begin
  SetLength(FVerts, 0);
  SetLength(FTris, 0);
  SetLength(FFaces, 0);
  SetLength(FNext, 0);
  FVertCount := 0;
  FTriCount := 0;
  FGrid.Clear;
  SkinJoints:=nil;SkinVertices:=nil;
end;

procedure TCadMesh.SetVertexSkin(Index: Integer; const Binding: TCadVertexWeights);
var I: Integer; Sum: Double;
begin
  if (Index<0) or (Index>=FVertCount) then raise Exception.Create('Vértice inexistente.');
  Sum:=0;
  for I:=0 to 3 do begin
    if IsNan(Binding.Weights[I]) or IsInfinite(Binding.Weights[I]) or (Binding.Weights[I]<0) or
       ((Binding.Weights[I]>0) and ((Binding.Joints[I]<0) or (Binding.Joints[I]>=Length(SkinJoints)))) then raise Exception.Create('Peso de vértice inválido.');
    Sum:=Sum+Binding.Weights[I];
  end;
  if Sum<=CAD_EPS then raise Exception.Create('Vértice sem influência do esqueleto.');
  if Length(SkinVertices)<Length(FVerts) then SetLength(SkinVertices,Length(FVerts));
  SkinVertices[Index]:=Binding;
  for I:=0 to 3 do SkinVertices[Index].Weights[I]:=Binding.Weights[I]/Sum;
end;

function TCadMesh.Clone: TCadMesh;
var I: Integer;
begin
  Result:=TCadMesh.Create(FTol);
  if Length(SkinJoints)=0 then begin Result.Append(Self);Exit;end;
  Result.FVerts:=Copy(FVerts,0,FVertCount);Result.FVertCount:=FVertCount;
  Result.FTris:=Copy(FTris,0,FTriCount);Result.FTriCount:=FTriCount;Result.FFaces:=Copy(FFaces);
  SetLength(Result.FNext,FVertCount);for I:=0 to FVertCount-1 do Result.GridInsert(I);
  Result.SkinJoints:=Copy(SkinJoints);Result.SkinVertices:=Copy(SkinVertices,0,FVertCount);
end;

function TCadMesh.CellKey(IX, IY, IZ: Int64): Int64;
begin
  { mistura simples; colisao so custa comparar a distancia }
  Result := (IX * 73856093) xor (IY * 19349663) xor (IZ * 83492791);
end;

procedure TCadMesh.GridInsert(AIndex: Integer);
var
  P: TCadVec3;
  K: Int64;
  Head: Integer;
begin
  P := FVerts[AIndex];
  K := CellKey(Floor(P.X / FTol), Floor(P.Y / FTol), Floor(P.Z / FTol));
  if FGrid.TryGetValue(K, Head) then
    FNext[AIndex] := Head
  else
    FNext[AIndex] := -1;
  FGrid.AddOrSetValue(K, AIndex);
end;

function TCadMesh.AddVertex(const P: TCadVec3): Integer;
var
  IX, IY, IZ: Int64;
  DX, DY, DZ, I: Integer;
begin
  if IsNan(P.X) or IsInfinite(P.X) or IsNan(P.Y) or IsInfinite(P.Y) or IsNan(P.Z) or IsInfinite(P.Z) or (Abs(P.X)>1e9) or (Abs(P.Y)>1e9) or (Abs(P.Z)>1e9) then raise Exception.Create('Coordenada de vértice inválida.');
  IX := Floor(P.X / FTol);
  IY := Floor(P.Y / FTol);
  IZ := Floor(P.Z / FTol);
  for DX := -1 to 1 do
    for DY := -1 to 1 do
      for DZ := -1 to 1 do
        if FGrid.TryGetValue(CellKey(IX + DX, IY + DY, IZ + DZ), I) then
          while I >= 0 do
          begin
            if VDist(FVerts[I], P) <= FTol then
              Exit(I);
            I := FNext[I];
          end;
  if FVertCount >= Length(FVerts) then
  begin
    SetLength(FVerts, Max(64, Length(FVerts) * 2));
    SetLength(FNext, Length(FVerts));
  end;
  FVerts[FVertCount] := P;
  Result := FVertCount;
  Inc(FVertCount);
  GridInsert(Result);
end;

function TCadMesh.AddVertexRaw(const P: TCadVec3): Integer;
begin
  if IsNan(P.X) or IsInfinite(P.X) or IsNan(P.Y) or IsInfinite(P.Y) or IsNan(P.Z) or IsInfinite(P.Z) or (Abs(P.X)>1e9) or (Abs(P.Y)>1e9) or (Abs(P.Z)>1e9) then raise Exception.Create('Coordenada de vértice inválida.');

  if FVertCount >= Length(FVerts) then
  begin
    SetLength(FVerts, Max(64, Length(FVerts) * 2));
    SetLength(FNext, Length(FVerts));
  end;
  FVerts[FVertCount] := P;
  Result := FVertCount;
  Inc(FVertCount);
  GridInsert(Result);
end;

procedure TCadMesh.SetVert(I: Integer; const P: TCadVec3);
begin
  FVerts[I] := P;
end;

function TCadMesh.AddFace(const AInfo: TCadFaceInfo): Integer;
begin
  Result := FaceIndex(AInfo.Name);
  if Result >= 0 then
    Exit;
  Result := Length(FFaces);
  SetLength(FFaces, Result + 1);
  FFaces[Result] := AInfo;
end;

function TCadMesh.AddPlaneFace(const AName: string; const AOrigin,
  ANormal: TCadVec3): Integer;
begin
  Result := AddFace(CadFaceInfo(AName, skPlane, AOrigin, VNorm(ANormal)));
end;

function TCadMesh.AddTri(A, B, C, AFace: Integer): Boolean;
begin
  Result := (A <> B) and (B <> C) and (A <> C);
  if not Result then
    Exit;
  if (AFace < 0) or (AFace > High(FFaces)) then
    raise Exception.CreateFmt('Face %d inexistente', [AFace]);
  if FTriCount >= Length(FTris) then
    SetLength(FTris, Max(64, Length(FTris) * 2));
  FTris[FTriCount].A := A;
  FTris[FTriCount].B := B;
  FTris[FTriCount].C := C;
  FTris[FTriCount].Face := AFace;
  Inc(FTriCount);
end;

function TCadMesh.AddTriP(const PA, PB, PC: TCadVec3; AFace: Integer): Boolean;
begin
  Result := AddTri(AddVertex(PA), AddVertex(PB), AddVertex(PC), AFace);
end;

procedure TCadMesh.AddQuadP(const PA, PB, PC, PD: TCadVec3; AFace: Integer);
begin
  AddTriP(PA, PB, PC, AFace);
  AddTriP(PA, PC, PD, AFace);
end;

procedure TCadMesh.Append(Other: TCadMesh);
var Map,FMap,JMap: array of Integer; I,J,N: Integer; T: TCadTri; W: TCadVertexWeights;
begin
  SetLength(JMap,Length(Other.SkinJoints));
  for I:=0 to High(JMap) do begin
    N:=-1;for J:=0 to High(SkinJoints) do if SkinJoints[J]=Other.SkinJoints[I] then begin N:=J;Break;end;
    if N<0 then begin N:=Length(SkinJoints);SetLength(SkinJoints,N+1);SkinJoints[N]:=Other.SkinJoints[I];end;
    JMap[I]:=N;
  end;
  SetLength(Map,Other.VertCount);
  for I:=0 to Other.VertCount-1 do begin
    if Length(Other.SkinJoints)>0 then Map[I]:=AddVertexRaw(Other.Verts[I]) else Map[I]:=AddVertex(Other.Verts[I]);
    if I<Length(Other.SkinVertices) then begin
      W:=Other.SkinVertices[I];for J:=0 to 3 do if W.Weights[J]>0 then W.Joints[J]:=JMap[W.Joints[J]];
      SetVertexSkin(Map[I],W);
    end;
  end;
  SetLength(FMap,Other.FaceCount);for I:=0 to Other.FaceCount-1 do FMap[I]:=AddFace(Other.Faces[I]);
  for I:=0 to Other.TriCount-1 do begin T:=Other.Tris[I];AddTri(Map[T.A],Map[T.B],Map[T.C],FMap[T.Face]);end;
end;

procedure TCadMesh.Transform(const M: TCadMat4);
var
  I: Integer;
begin
  for I := 0 to FVertCount - 1 do
    FVerts[I] := MatPoint(M, FVerts[I]);
  for I := 0 to High(FFaces) do
  begin
    FFaces[I].Origin := MatPoint(M, FFaces[I].Origin);
    FFaces[I].Axis := VNorm(MatDir(M, FFaces[I].Axis));
  end;
  FGrid.Clear;
  for I := 0 to FVertCount - 1 do
    GridInsert(I);
end;

procedure TCadMesh.SetFaceName(I: Integer; const AName: string);
begin
  FFaces[I].Name := AName;
end;

procedure TCadMesh.Flip;
var
  I, T: Integer;
begin
  for I := 0 to FTriCount - 1 do
  begin
    T := FTris[I].B;
    FTris[I].B := FTris[I].C;
    FTris[I].C := T;
  end;
  for I := 0 to High(FFaces) do
    if FFaces[I].Surf = skPlane then
      FFaces[I].Axis := VNeg(FFaces[I].Axis);
end;

procedure TCadMesh.RefreshPlaneNormals;
var
  Sum: array of TCadVec3;
  First: array of Integer;
  I: Integer;
  T: TCadTri;
  C: TCadVec3;
begin
  SetLength(Sum, Length(FFaces));
  SetLength(First, Length(FFaces));
  for I := 0 to High(FFaces) do
  begin
    Sum[I] := V3(0, 0, 0);
    First[I] := -1;
  end;
  for I := 0 to FTriCount - 1 do
  begin
    T := FTris[I];
    C := VCross(VSub(FVerts[T.B], FVerts[T.A]), VSub(FVerts[T.C], FVerts[T.A]));
    Sum[T.Face] := VAdd(Sum[T.Face], C);
    if First[T.Face] < 0 then
      First[T.Face] := T.A;
  end;
  for I := 0 to High(FFaces) do
    if (FFaces[I].Surf = skPlane) and (VLen(Sum[I]) > 1E-14) then
    begin
      FFaces[I].Axis := VNorm(Sum[I]);
      FFaces[I].Origin := FVerts[First[I]];
    end;
end;

function TCadMesh.VertCount: Integer;
begin
  Result := FVertCount;
end;

function TCadMesh.TriCount: Integer;
begin
  Result := FTriCount;
end;

function TCadMesh.FaceCount: Integer;
begin
  Result := Length(FFaces);
end;

function TCadMesh.GetVert(I: Integer): TCadVec3;
begin
  Result := FVerts[I];
end;

function TCadMesh.GetTri(I: Integer): TCadTri;
begin
  Result := FTris[I];
end;

function TCadMesh.GetFace(I: Integer): TCadFaceInfo;
begin
  Result := FFaces[I];
end;

function TCadMesh.FaceIndex(const AName: string): Integer;
var
  I: Integer;
begin
  for I := 0 to High(FFaces) do
    if FFaces[I].Name = AName then
      Exit(I);
  Result := -1;
end;

function TCadMesh.FaceTriCount(AFace: Integer): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to FTriCount - 1 do
    if FTris[I].Face = AFace then
      Inc(Result);
end;

function TCadMesh.TriNormal(I: Integer): TCadVec3;
var
  T: TCadTri;
begin
  T := FTris[I];
  Result := VNorm(VCross(VSub(FVerts[T.B], FVerts[T.A]), VSub(FVerts[T.C], FVerts[T.A])));
end;

function TCadMesh.TriArea(I: Integer): Double;
var
  T: TCadTri;
begin
  T := FTris[I];
  Result := 0.5 * VLen(VCross(VSub(FVerts[T.B], FVerts[T.A]), VSub(FVerts[T.C], FVerts[T.A])));
end;

function TCadMesh.FaceArea(AFace: Integer): Double;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to FTriCount - 1 do
    if FTris[I].Face = AFace then
      Result := Result + TriArea(I);
end;

function TCadMesh.Volume: Double;
var
  I: Integer;
  T: TCadTri;
begin
  Result := 0;
  for I := 0 to FTriCount - 1 do
  begin
    T := FTris[I];
    Result := Result + VDot(FVerts[T.A], VCross(FVerts[T.B], FVerts[T.C]));
  end;
  Result := Result / 6;
end;

function TCadMesh.Area: Double;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to FTriCount - 1 do
    Result := Result + TriArea(I);
end;

function TCadMesh.Bounds: TCadBox3;
var
  I: Integer;
begin
  Result := BoxEmpty;
  for I := 0 to FVertCount - 1 do
    BoxAdd(Result, FVerts[I]);
end;

function TCadMesh.MassProps: TCadMassProps;
var
  I: Integer;
  T: TCadTri;
  V6: Double;
  C: TCadVec3;
  Ref: TCadVec3;
  A, B, D, G: TCadVec3;
  S2: TCadMat3x3;
  P, Q: Integer;
  Tr: Double;
begin
  Result := Default(TCadMassProps);
  FillChar(S2, SizeOf(S2), 0);
  Result.Volume := 0;
  Result.Area := Area;
  C := V3(0, 0, 0);
  { referencia no centro da caixa para reduzir erro de arredondamento }
  if FVertCount > 0 then
    Ref := VScale(VAdd(Bounds.Min, Bounds.Max), 0.5)
  else
    Ref := V3(0, 0, 0);
  for I := 0 to FTriCount - 1 do
  begin
    T := FTris[I];
    A := VSub(FVerts[T.A], Ref);
    B := VSub(FVerts[T.B], Ref);
    D := VSub(FVerts[T.C], Ref);
    V6 := VDot(A, VCross(B, D));
    Result.Volume := Result.Volume + V6;
    C := VAdd(C, VScale(VAdd(VAdd(A, B), D), V6));
    { segundos momentos do tetraedro (Ref, A, B, D) }
    for P := 0 to 2 do
      for Q := P to 2 do
        S2[P, Q] := S2[P, Q] + V6 / 120 *
          (2 * (Co(A, P) * Co(A, Q) + Co(B, P) * Co(B, Q) + Co(D, P) * Co(D, Q)) +
           Co(A, P) * Co(B, Q) + Co(A, Q) * Co(B, P) + Co(A, P) * Co(D, Q) + Co(A, Q) * Co(D, P) +
           Co(B, P) * Co(D, Q) + Co(B, Q) * Co(D, P));
  end;
  if Abs(Result.Volume) > CAD_EPS then
    Result.Centroid := VAdd(Ref, VScale(C, 1 / (4 * Result.Volume)))
  else
    Result.Centroid := Ref;
  Result.Volume := Result.Volume / 6;
  { S2 = integral de x_p x_q em torno de Ref; passa para o centro de massa }
  G := VSub(Result.Centroid, Ref);
  for P := 0 to 2 do
    for Q := P to 2 do
    begin
      S2[P, Q] := S2[P, Q] - Result.Volume * Co(G, P) * Co(G, Q);
      S2[Q, P] := S2[P, Q];
    end;
  Tr := S2[0, 0] + S2[1, 1] + S2[2, 2];
  for P := 0 to 2 do
    for Q := 0 to 2 do
      if P = Q then Result.Inertia[P, Q] := Tr - S2[P, P]
      else Result.Inertia[P, Q] := -S2[P, Q];
end;

function Co(const V: TCadVec3; I: Integer): Double;
begin
  case I of
    0: Result := V.X;
    1: Result := V.Y;
  else
    Result := V.Z;
  end;
end;

procedure CadCombineInertia(const Parts: array of TCadMassProps; const C: TCadVec3;
  out I3: TCadMat3x3);
var K, P, Q: Integer; D: TCadVec3; D2: Double;
begin
  FillChar(I3, SizeOf(I3), 0);
  for K := 0 to High(Parts) do
  begin
    D := VSub(Parts[K].Centroid, C);
    D2 := VDot(D, D);
    for P := 0 to 2 do
      for Q := 0 to 2 do
      begin
        I3[P, Q] := I3[P, Q] + Parts[K].Inertia[P, Q] - Parts[K].Volume * Co(D, P) * Co(D, Q);
        if P = Q then I3[P, Q] := I3[P, Q] + Parts[K].Volume * D2;
      end;
  end;
end;

procedure CadPrincipalMoments(const I3: TCadMat3x3; out M: TCadVec3; out Axes: TCadMat3x3);
var
  A, V: TCadMat3x3; Sweep, P, Q, K: Integer; Th, T, Cs, Sn, Tau, App, Aqq, Apq, X: Double;
  E: array[0..2] of Double; Idx: array[0..2] of Integer;
begin
  { Jacobi classico para matriz simetrica 3x3 }
  A := I3;
  FillChar(V, SizeOf(V), 0);
  for P := 0 to 2 do V[P, P] := 1;
  for Sweep := 1 to 50 do
  begin
    if Abs(A[0, 1]) + Abs(A[0, 2]) + Abs(A[1, 2]) < 1E-12 * (Abs(A[0, 0]) + Abs(A[1, 1]) + Abs(A[2, 2]) + 1E-30) then
      Break;
    for P := 0 to 1 do
      for Q := P + 1 to 2 do
      begin
        if Abs(A[P, Q]) < 1E-300 then Continue;
        App := A[P, P]; Aqq := A[Q, Q]; Apq := A[P, Q];
        Th := (Aqq - App) / (2 * Apq);
        T := Sign(Th) / (Abs(Th) + Sqrt(Th * Th + 1));
        if Th = 0 then T := 1;
        Cs := 1 / Sqrt(T * T + 1); Sn := T * Cs; Tau := Sn / (1 + Cs);
        A[P, P] := App - T * Apq;
        A[Q, Q] := Aqq + T * Apq;
        A[P, Q] := 0; A[Q, P] := 0;
        for K := 0 to 2 do
          if (K <> P) and (K <> Q) then
          begin
            X := A[K, P];
            A[K, P] := X - Sn * (A[K, Q] + Tau * X);
            A[K, Q] := A[K, Q] + Sn * (X - Tau * A[K, Q]);
            A[P, K] := A[K, P]; A[Q, K] := A[K, Q];
          end;
        for K := 0 to 2 do
        begin
          X := V[K, P];
          V[K, P] := X - Sn * (V[K, Q] + Tau * X);
          V[K, Q] := V[K, Q] + Sn * (X - Tau * V[K, Q]);
        end;
      end;
  end;
  for K := 0 to 2 do begin E[K] := A[K, K]; Idx[K] := K; end;
  { ordem crescente }
  for P := 0 to 1 do
    for Q := P + 1 to 2 do
      if E[Idx[Q]] < E[Idx[P]] then begin K := Idx[P]; Idx[P] := Idx[Q]; Idx[Q] := K; end;
  M := V3(E[Idx[0]], E[Idx[1]], E[Idx[2]]);
  for P := 0 to 2 do
    for Q := 0 to 2 do
      Axes[P, Q] := V[P, Idx[Q]];
end;

function TCadMesh.CheckClosed(out AError: string): Boolean;
var
  Edges: specialize TDictionary<Int64, Integer>;
  I, J, N, A, B: Integer;
  T: TCadTri;
  Idx: array[0..2] of Integer;
  K: Int64;
  Pair: specialize TPair<Int64, Integer>;
begin
  AError := '';
  if FTriCount = 0 then
  begin
    AError := 'Malha vazia';
    Exit(False);
  end;
  Edges := specialize TDictionary<Int64, Integer>.Create;
  try
    N := FVertCount;
    for I := 0 to FTriCount - 1 do
    begin
      T := FTris[I];
      Idx[0] := T.A;
      Idx[1] := T.B;
      Idx[2] := T.C;
      for J := 0 to 2 do
      begin
        A := Idx[J];
        B := Idx[(J + 1) mod 3];
        K := Int64(A) * N + B;
        if Edges.ContainsKey(K) then
        begin
          AError := Format('Aresta %d-%d repetida no mesmo sentido (malha não orientada ou não-variedade)', [A, B]);
          Exit(False);
        end;
        Edges.Add(K, I);
      end;
    end;
    for Pair in Edges do
    begin
      A := Pair.Key div N;
      B := Pair.Key mod N;
      if not Edges.ContainsKey(Int64(B) * N + A) then
      begin
        AError := Format('Aresta aberta %d-%d (malha não fechada)', [A, B]);
        Exit(False);
      end;
    end;
    Result := True;
  finally
    Edges.Free;
  end;
end;

function TCadMesh.IsClosed: Boolean;
var
  E: string;
begin
  Result := CheckClosed(E);
end;

{ Primitivas }

function CadMakeBox(const AMin, AMax: TCadVec3; const APrefix: string): TCadMesh;
var
  P: array[0..7] of TCadVec3;
  F: Integer;
  X0, Y0, Z0, X1, Y1, Z1: Double;
begin
  X0 := Min(AMin.X, AMax.X); X1 := Max(AMin.X, AMax.X);
  Y0 := Min(AMin.Y, AMax.Y); Y1 := Max(AMin.Y, AMax.Y);
  Z0 := Min(AMin.Z, AMax.Z); Z1 := Max(AMin.Z, AMax.Z);
  if (X1 - X0 <= CAD_TOL) or (Y1 - Y0 <= CAD_TOL) or (Z1 - Z0 <= CAD_TOL) then
    raise Exception.Create('Bloco com dimensão nula');
  P[0] := V3(X0, Y0, Z0); P[1] := V3(X1, Y0, Z0);
  P[2] := V3(X1, Y1, Z0); P[3] := V3(X0, Y1, Z0);
  P[4] := V3(X0, Y0, Z1); P[5] := V3(X1, Y0, Z1);
  P[6] := V3(X1, Y1, Z1); P[7] := V3(X0, Y1, Z1);
  Result := TCadMesh.Create;
  F := Result.AddPlaneFace(APrefix + '/zmin', P[0], V3(0, 0, -1));
  Result.AddQuadP(P[0], P[3], P[2], P[1], F);
  F := Result.AddPlaneFace(APrefix + '/zmax', P[4], V3(0, 0, 1));
  Result.AddQuadP(P[4], P[5], P[6], P[7], F);
  F := Result.AddPlaneFace(APrefix + '/ymin', P[0], V3(0, -1, 0));
  Result.AddQuadP(P[0], P[1], P[5], P[4], F);
  F := Result.AddPlaneFace(APrefix + '/ymax', P[3], V3(0, 1, 0));
  Result.AddQuadP(P[3], P[7], P[6], P[2], F);
  F := Result.AddPlaneFace(APrefix + '/xmin', P[0], V3(-1, 0, 0));
  Result.AddQuadP(P[0], P[4], P[7], P[3], F);
  F := Result.AddPlaneFace(APrefix + '/xmax', P[1], V3(1, 0, 0));
  Result.AddQuadP(P[1], P[2], P[6], P[5], F);
end;

function CadMakeCylinder(const ABase, AAxis: TCadVec3; AR, AH: Double;
  const APrefix: string; ASegments: Integer): TCadMesh;
var
  Fr: TCadFrame;
  N, I: Integer;
  A0, A1: Double;
  B0, B1, T0, T1, CB, CT: TCadVec3;
  FB, FT, FC: Integer;
begin
  if (AR <= CAD_TOL) or (AH <= CAD_TOL) then
    raise Exception.Create('Cilindro com raio ou altura nulos');
  Fr := FrameFromNormal(ABase, AAxis);
  N := ASegments;
  if N < 3 then
    N := CadCircleSegments(AR);
  CB := ABase;
  CT := VAdd(ABase, VScale(Fr.Normal, AH));
  Result := TCadMesh.Create;
  FB := Result.AddPlaneFace(APrefix + '/base', CB, VNeg(Fr.Normal));
  FT := Result.AddPlaneFace(APrefix + '/topo', CT, Fr.Normal);
  FC := Result.AddFace(CadFaceInfo(APrefix + '/cil', skCylinder, CB, Fr.Normal, AR));
  for I := 0 to N - 1 do
  begin
    A0 := 2 * Pi * I / N;
    A1 := 2 * Pi * (I + 1) / N;
    B0 := FrameToWorld(Fr, V2(AR * Cos(A0), AR * Sin(A0)));
    B1 := FrameToWorld(Fr, V2(AR * Cos(A1), AR * Sin(A1)));
    T0 := VAdd(B0, VScale(Fr.Normal, AH));
    T1 := VAdd(B1, VScale(Fr.Normal, AH));
    Result.AddTriP(CB, B1, B0, FB);
    Result.AddTriP(CT, T0, T1, FT);
    Result.AddQuadP(B0, B1, T1, T0, FC);
  end;
end;

end.
