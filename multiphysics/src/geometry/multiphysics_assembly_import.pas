unit multiphysics_assembly_import;

{ Importa a montagem do MultiAssembly para o projeto do MultiPhysics (MP-2.1).

  Usa o nucleo do MultiAssembly (leitura do projeto JSON e geometria das
  pecas, sem interface). Para cada componente:
  - geometria = primitivas box/cyl/prism (decalques 'disk' ficam de fora),
    a mesma usada na vista do MultiAssembly (ComponentGeometry);
  - transformacao igual a da vista: geometria escalada para o tamanho da
    peca, girada (Z*Y*X) em torno do centro da caixa e deslocada;
  - material sugerido pelo texto do material/tipo (editavel depois);
  - componente fixo vira fixacao em todas as faces;
  - pecas cujas superficies se tocam viram contatos colados. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, multiphysics_types, multiphysics_vector,
  multiphysics_geometry, multiphysics_materials, multiphysics_project,
  multiassembly_types, multiassembly_geometry, multiassembly_project,
  multiassembly_library;

{ substitui o conteudo de P pela montagem; Tol = folga para contato (m) }
function ImportAssembly(AP: TAssemblyProject; P: TPhysicsProject; Log: TStrings;
  Tol: Double = 0.0002): Boolean;
function ImportAssemblyFile(const FN: string; P: TPhysicsProject; Log: TStrings): Boolean;
{ material da biblioteca pelo texto do componente }
function GuessMaterial(const MaterialText, KindText: string): TMaterial;
{ caixas envolventes das pecas (m) e pares que se tocam -> contatos }
procedure DetectContacts(P: TPhysicsProject; Tol: Double; Log: TStrings);

implementation

function GuessMaterial(const MaterialText, KindText: string): TMaterial;
var
  S, Name: string;
begin
  S := LowerCase(MaterialText + ' ' + KindText);
  { eletronica primeiro: 'placa' contem 'pla' }
  if (Pos('fr4', S) > 0) or (Pos('fr-4', S) > 0) or (Pos('pcb', S) > 0) or (Pos('placa', S) > 0) or
    (Pos('controller', S) > 0) or (Pos('driver', S) > 0) then Name := 'FR-4 PCB'
  else if (Pos('inox', S) > 0) or (Pos('304', S) > 0) then Name := 'Aco inox 304'
  else if Pos('alum', S) > 0 then Name := 'Aluminio'
  else if Pos('latao', S) > 0 then Name := 'Latao'
  else if Pos('bronze', S) > 0 then Name := 'Bronze'
  else if Pos('cobre', S) > 0 then Name := 'Cobre'
  else if Pos('titan', S) > 0 then Name := 'Titanio'
  else if Pos('petg', S) > 0 then Name := 'PETG'
  else if Pos('pla', S) > 0 then Name := 'PLA'
  else if Pos('abs', S) > 0 then Name := 'ABS'
  else if Pos('nylon', S) > 0 then Name := 'Nylon PA'
  else if Pos('ptfe', S) > 0 then Name := 'PTFE / Teflon'
  else if Pos('pvc', S) > 0 then Name := 'PVC rigido'
  else if Pos('acril', S) > 0 then Name := 'Acrilico PMMA'
  else if (Pos('borracha', S) > 0) or (Pos('silicone', S) > 0) then Name := 'Borracha de silicone'
  else if Pos('vidro', S) > 0 then Name := 'Vidro soda-cal generico'
  else if Pos('madeira', S) > 0 then Name := 'Madeira generica'
  else if (Pos('aco', S) > 0) or (Pos('steel', S) > 0) then Name := 'Aco carbono'
  else Name := 'Aco carbono';
  if FindMaterial(Name) < 0 then
  begin
    { nome exato pode variar na biblioteca: procura por trecho }
    Result := MaterialByIndex(FindMaterial('Aco carbono'));
    Exit;
  end;
  Result := MaterialByIndex(FindMaterial(Name));
end;

function MM(V: Double): Double; inline;
begin
  Result := V / 1000;
end;

function ImportAssembly(AP: TAssemblyProject; P: TPhysicsProject; Log: TStrings; Tol: Double): Boolean;
var
  I, J, K2, NP, Skipped: Integer;
  C: TAssemblyComponent;
  G: TAssemblyGeometry;
  Msh: TAssemblyMesh;
  Part: TPhysicsPart;
  Prim: TGeoPrimitive;
  At: TVector3;
  GX, GY, GZ: Double;
  Poly: array of TVector2;
  B: TBoundaryCondition;
  Fixed: Integer;
begin
  P.Clear;
  P.Name := AP.Name;
  Fixed := 0; Skipped := 0;
  for I := 0 to AP.ComponentCount - 1 do
  begin
    C := AP.Component(I);
    G := ComponentGeometry(C);
    BuildMesh(G, Msh);
    Part := TPhysicsPart.Create;
    Part.ID := StringReplace(C.ID, '/', '_', [rfReplaceAll]);
    Part.Name := C.Name;
    Part.Kind := ComponentKindToStr(C.Kind);
    Part.GeometryFile := C.SourceRef;
    Part.Material := GuessMaterial(C.Material, Part.Kind + ' ' + C.Category + ' ' + C.Name);
    NP := 0;
    for J := 0 to High(G) do
    begin
      if G[J].Kind = agpDisk then Continue;
      { geometria com o canto minimo da envolvente em 0 }
      At := V3(MM(G[J].At.X - Msh.BoundsMin.X), MM(G[J].At.Y - Msh.BoundsMin.Y), MM(G[J].At.Z - Msh.BoundsMin.Z));
      case G[J].Kind of
        agpBox: Prim := BoxPrim('p' + IntToStr(NP), At, V3(MM(G[J].Size.X), MM(G[J].Size.Y), MM(G[J].Size.Z)));
        agpCylinder:
          begin
            if G[J].R2 < 0 then
              Prim := CylPrim('p' + IntToStr(NP), G[J].Axis, At, MM(G[J].R), MM(G[J].H), MM(G[J].Ri))
            else
              Prim := CylPrim('p' + IntToStr(NP), G[J].Axis, At, MM(G[J].R), MM(G[J].H), MM(G[J].Ri), MM(G[J].R2));
            Prim.Rot := G[J].RotDeg;
            if G[J].HasArc then begin Prim.Arc0 := G[J].ArcStart; Prim.Arc1 := G[J].ArcEnd; end;
            if (Prim.R <= Prim.RI) or (Prim.H <= 0) then Continue;
          end;
        else
        begin
          SetLength(Poly, Length(G[J].Poly));
          for K2 := 0 to High(Poly) do Poly[K2] := V2(MM(G[J].Poly[K2].U), MM(G[J].Poly[K2].V));
          Prim := PrismPrim('p' + IntToStr(NP), G[J].Axis, At, MM(G[J].H), Poly);
          if (Length(Poly) < 3) or (Prim.H <= 0) then Continue;
        end;
      end;
      Part.AddPrimitive(Prim);
      NP := Length(Part.Primitives);
    end;
    if Length(Part.Primitives) = 0 then
    begin
      Inc(Skipped);
      Log.Add(Format('Componente %s sem geometria sólida: ignorado.', [C.ID]));
      Part.Free;
      Continue;
    end;
    GX := Msh.BoundsMax.X - Msh.BoundsMin.X;
    GY := Msh.BoundsMax.Y - Msh.BoundsMin.Y;
    GZ := Msh.BoundsMax.Z - Msh.BoundsMin.Z;
    Part.Scale := V3(IfThen(GX > 1e-6, C.Size.X / GX, 1), IfThen(GY > 1e-6, C.Size.Y / GY, 1), IfThen(GZ > 1e-6, C.Size.Z / GZ, 1));
    Part.Pivot := V3(MM(C.Size.X / 2), MM(C.Size.Y / 2), MM(C.Size.Z / 2));
    Part.Position := V3(MM(C.Position.X), MM(C.Position.Y), MM(C.Position.Z));
    Part.RotX := C.Rotation.X; Part.RotY := C.Rotation.Y; Part.RotZ := C.Rotation.Z;
    P.AddPart(Part);
    if C.Fixed then
    begin
      P.AddBC(NewBC('Fixo ' + Part.ID, Part.ID, '', bkFixed));
      Inc(Fixed);
    end;
  end;
  B := NewBC('Gravidade', '', '', bkGravity);
  B.Z := -9.80665;
  P.AddBC(B);
  DetectContacts(P, Tol, Log);
  Log.Add(Format('Montagem "%s": %d peças importadas, %d sem geometria, %d fixas, %d contatos.',
    [AP.Name, P.PartCount, Skipped, Fixed, P.ContactCount]));
  if Fixed = 0 then Log.Add('Nenhum componente fixo na montagem: defina a fixação na etapa Cargas.');
  P.Modified := True;
  Result := P.PartCount > 0;
end;

function ImportAssemblyFile(const FN: string; P: TPhysicsProject; Log: TStrings): Boolean;
var
  AP: TAssemblyProject;
begin
  AP := TAssemblyProject.Create;
  try
    AP.LoadFromFile(FN);
    Result := ImportAssembly(AP, P, Log);
    P.AssemblyFile := FN;
  finally
    AP.Free;
  end;
end;

{ envolvente da peca no mundo: cantos da caixa da geometria transformados }
procedure WorldBox(Part: TPhysicsPart; out Lo, Hi: TVector3);
var
  I, K: Integer;
  T: TGeoTransform;
  Mn, Mx, Q: TVector3;
  First: Boolean;
  Pr: TGeoPrimitive;
  Pts: array[0..1] of TVector3;
begin
  T := Part.Transform;
  First := True;
  Lo := V3(0, 0, 0); Hi := Lo;
  for K := 0 to High(Part.Primitives) do
  begin
    Pr := Part.Primitives[K];
    case Pr.Kind of
      gpBox: begin Mn := Pr.At; Mx := VAdd(Pr.At, Pr.Size); end;
      gpCyl:
        begin
          Mn := PrimLocalToPart(Pr, -Max(Pr.R, Pr.R2), -Max(Pr.R, Pr.R2), 0);
          Mx := PrimLocalToPart(Pr, Max(Pr.R, Pr.R2), Max(Pr.R, Pr.R2), Pr.H);
        end;
      else
      begin
        Mn := PrimLocalToPart(Pr, 1e30, 1e30, 0); Mx := PrimLocalToPart(Pr, -1e30, -1e30, Pr.H);
        for I := 0 to High(Pr.Poly) do
        begin
          Q := PrimLocalToPart(Pr, Pr.Poly[I].U, Pr.Poly[I].V, 0);
          Mn := V3(Min(Mn.X, Q.X), Min(Mn.Y, Q.Y), Min(Mn.Z, Q.Z));
          Q := PrimLocalToPart(Pr, Pr.Poly[I].U, Pr.Poly[I].V, Pr.H);
          Mx := V3(Max(Mx.X, Q.X), Max(Mx.Y, Q.Y), Max(Mx.Z, Q.Z));
        end;
      end;
    end;
    Pts[0] := V3(Min(Mn.X, Mx.X), Min(Mn.Y, Mx.Y), Min(Mn.Z, Mx.Z));
    Pts[1] := V3(Max(Mn.X, Mx.X), Max(Mn.Y, Mx.Y), Max(Mn.Z, Mx.Z));
    for I := 0 to 7 do
    begin
      Q := ApplyTransform(T, V3(Pts[I and 1].X, Pts[(I shr 1) and 1].Y, Pts[(I shr 2) and 1].Z));
      if First then begin Lo := Q; Hi := Q; First := False; end
      else
      begin
        Lo := V3(Min(Lo.X, Q.X), Min(Lo.Y, Q.Y), Min(Lo.Z, Q.Z));
        Hi := V3(Max(Hi.X, Q.X), Max(Hi.Y, Q.Y), Max(Hi.Z, Q.Z));
      end;
    end;
  end;
end;

{ ---- contato pela superficie das pecas, e nao so pela caixa ---- }

type
  TTri = array[0..2] of TVector3;
  TTriList = array of TTri;

{ triangulos da peca no mundo. Err = quanto a corda fica dentro da curva do cilindro }
procedure PartTriangles(Part: TPhysicsPart; out Tris: TTriList; out Err: Double);
const SEG = 48;
var
  T: TGeoTransform;
  N, I, K, M: Integer;
  A0, A1, C0, S0, C1, S1, RI, MaxScale: Double;
  Pr: TGeoPrimitive;

  procedure Add(const A, B, C: TVector3);
  begin
    if N >= Length(Tris) then SetLength(Tris, Max(64, 2 * Length(Tris)));
    Tris[N][0] := ApplyTransform(T, A); Tris[N][1] := ApplyTransform(T, B); Tris[N][2] := ApplyTransform(T, C);
    Inc(N);
  end;

  procedure Quad(const A, B, C, D: TVector3);
  begin
    Add(A, B, C); Add(A, C, D);
  end;

  function L(U, V, W: Double): TVector3;
  begin
    Result := PrimLocalToPart(Pr, U, V, W);
  end;

begin
  Tris := nil; N := 0; Err := 0;
  T := Part.Transform;
  MaxScale := Max(Abs(Part.Scale.X), Max(Abs(Part.Scale.Y), Abs(Part.Scale.Z)));
  if MaxScale <= 0 then MaxScale := 1;
  if Part.Shape <> nil then
  begin
    for I := 0 to High(Part.Shape.Tris) do
      with Part.Shape do Add(Verts[Tris[I].A], Verts[Tris[I].B], Verts[Tris[I].C]);
    SetLength(Tris, N);
    Exit;
  end;
  for K := 0 to High(Part.Primitives) do
  begin
    Pr := Part.Primitives[K];
    case Pr.Kind of
      gpBox:
        with Pr.Size do
        begin
          Quad(L(0, 0, 0), L(0, Y, 0), L(X, Y, 0), L(X, 0, 0));
          Quad(L(0, 0, Z), L(X, 0, Z), L(X, Y, Z), L(0, Y, Z));
          Quad(L(0, 0, 0), L(X, 0, 0), L(X, 0, Z), L(0, 0, Z));
          Quad(L(0, Y, 0), L(0, Y, Z), L(X, Y, Z), L(X, Y, 0));
          Quad(L(0, 0, 0), L(0, 0, Z), L(0, Y, Z), L(0, Y, 0));
          Quad(L(X, 0, 0), L(X, Y, 0), L(X, Y, Z), L(X, 0, Z));
        end;
      gpCyl:
        begin
          Err := Max(Err, Max(Pr.R, Pr.R2) * (1 - Cos(Pi / SEG)) * MaxScale);
          A0 := DegToRad(Pr.Arc0 + Pr.Rot); A1 := DegToRad(Pr.Arc1 + Pr.Rot);
          if IsFullCircle(Pr) then A1 := A0 + 2 * Pi;
          RI := Max(0, Pr.RI);
          for I := 0 to SEG - 1 do
          begin
            SinCos(A0 + (A1 - A0) * I / SEG, S0, C0);
            SinCos(A0 + (A1 - A0) * (I + 1) / SEG, S1, C1);
            Quad(L(Pr.R * C0, Pr.R * S0, 0), L(Pr.R * C1, Pr.R * S1, 0), L(Pr.R2 * C1, Pr.R2 * S1, Pr.H), L(Pr.R2 * C0, Pr.R2 * S0, Pr.H));
            Quad(L(RI * C0, RI * S0, 0), L(RI * C1, RI * S1, 0), L(Pr.R * C1, Pr.R * S1, 0), L(Pr.R * C0, Pr.R * S0, 0));
            Quad(L(RI * C0, RI * S0, Pr.H), L(Pr.R2 * C0, Pr.R2 * S0, Pr.H), L(Pr.R2 * C1, Pr.R2 * S1, Pr.H), L(RI * C1, RI * S1, Pr.H));
            if RI > 0 then
              Quad(L(RI * C0, RI * S0, 0), L(RI * C0, RI * S0, Pr.H), L(RI * C1, RI * S1, Pr.H), L(RI * C1, RI * S1, 0));
          end;
          if not IsFullCircle(Pr) then
          begin
            SinCos(A0, S0, C0); SinCos(A1, S1, C1);
            Quad(L(RI * C0, RI * S0, 0), L(Pr.R * C0, Pr.R * S0, 0), L(Pr.R2 * C0, Pr.R2 * S0, Pr.H), L(RI * C0, RI * S0, Pr.H));
            Quad(L(RI * C1, RI * S1, 0), L(RI * C1, RI * S1, Pr.H), L(Pr.R2 * C1, Pr.R2 * S1, Pr.H), L(Pr.R * C1, Pr.R * S1, 0));
          end;
        end;
      gpPrism:
        begin
          M := Length(Pr.Poly);
          for I := 0 to M - 1 do
            Quad(L(Pr.Poly[I].U, Pr.Poly[I].V, 0), L(Pr.Poly[(I + 1) mod M].U, Pr.Poly[(I + 1) mod M].V, 0),
              L(Pr.Poly[(I + 1) mod M].U, Pr.Poly[(I + 1) mod M].V, Pr.H), L(Pr.Poly[I].U, Pr.Poly[I].V, Pr.H));
          { poligono concavo: o leque cobre um pouco a mais, e so erra para o lado do contato }
          for I := 1 to M - 2 do
          begin
            Add(L(Pr.Poly[0].U, Pr.Poly[0].V, 0), L(Pr.Poly[I + 1].U, Pr.Poly[I + 1].V, 0), L(Pr.Poly[I].U, Pr.Poly[I].V, 0));
            Add(L(Pr.Poly[0].U, Pr.Poly[0].V, Pr.H), L(Pr.Poly[I].U, Pr.Poly[I].V, Pr.H), L(Pr.Poly[I + 1].U, Pr.Poly[I + 1].V, Pr.H));
          end;
        end;
    end;
  end;
  SetLength(Tris, N);
end;

{ distancia ao quadrado entre dois segmentos }
function SegSeg2(const P1, Q1, P2, Q2: TVector3): Double;
var D1, D2, R: TVector3; A, E, F, B, C, Den, S, T: Double;
begin
  D1 := VSub(Q1, P1); D2 := VSub(Q2, P2); R := VSub(P1, P2);
  A := VDot(D1, D1); E := VDot(D2, D2); F := VDot(D2, R);
  S := 0; T := 0;
  if (A > 1e-30) or (E > 1e-30) then
    if A <= 1e-30 then T := EnsureRange(F / E, 0, 1)
    else
    begin
      C := VDot(D1, R);
      if E <= 1e-30 then S := EnsureRange(-C / A, 0, 1)
      else
      begin
        B := VDot(D1, D2); Den := A * E - B * B;
        if Den > 1e-30 * A * E then S := EnsureRange((B * F - C * E) / Den, 0, 1);
        T := (B * S + F) / E;
        if T < 0 then begin T := 0; S := EnsureRange(-C / A, 0, 1); end
        else if T > 1 then begin T := 1; S := EnsureRange((B - C) / A, 0, 1); end;
      end;
    end;
  R := VSub(VAdd(P1, VScale(D1, S)), VAdd(P2, VScale(D2, T)));
  Result := VDot(R, R);
end;

{ distancia do ponto ao plano, quando cai dentro do triangulo; senao, infinito
  (as arestas cobrem o resto). Serve tambem para a aresta que atravessa a face }
function PointFace2(const P: TVector3; const T: TTri): Double;
var N, D: TVector3; L: Double; I: Integer;
begin
  Result := MaxDouble;
  N := VCross(VSub(T[1], T[0]), VSub(T[2], T[0]));
  L := VDot(N, N);
  if L < 1e-40 then Exit;
  D := VSub(P, T[0]);
  for I := 0 to 2 do
    if VDot(N, VCross(VSub(T[(I + 1) mod 3], T[I]), VSub(P, T[I]))) < 0 then Exit;
  Result := Sqr(VDot(N, D)) / L;
end;

function TriTri2(const A, B: TTri): Double;
var I, J: Integer;

  procedure Cross(const P, Q: TVector3; const T: TTri);
  var N: TVector3; D0, D1: Double;
  begin
    N := VCross(VSub(T[1], T[0]), VSub(T[2], T[0]));
    D0 := VDot(N, VSub(P, T[0])); D1 := VDot(N, VSub(Q, T[0]));
    if ((D0 > 0) and (D1 > 0)) or ((D0 < 0) and (D1 < 0)) or (D0 = D1) then Exit;
    if PointFace2(VAdd(P, VScale(VSub(Q, P), D0 / (D0 - D1))), T) < MaxDouble then Result := 0;
  end;

begin
  Result := MaxDouble;
  for I := 0 to 2 do
  begin
    Result := Min(Result, Min(PointFace2(A[I], B), PointFace2(B[I], A)));
    for J := 0 to 2 do Result := Min(Result, SegSeg2(A[I], A[(I + 1) mod 3], B[J], B[(J + 1) mod 3]));
    Cross(A[I], A[(I + 1) mod 3], B);
    Cross(B[I], B[(I + 1) mod 3], A);
  end;
end;

{ ponto dentro da superficie fechada: soma dos angulos solidos }
function Inside(const P: TVector3; const Tris: TTriList): Boolean;
var I: Integer; A, B, C: TVector3; LA, LB, LC, W: Double;
begin
  W := 0;
  for I := 0 to High(Tris) do
  begin
    A := VSub(Tris[I][0], P); B := VSub(Tris[I][1], P); C := VSub(Tris[I][2], P);
    LA := VLength(A); LB := VLength(B); LC := VLength(C);
    W := W + 2 * ArcTan2(VDot(A, VCross(B, C)), LA * LB * LC + VDot(A, B) * LC + VDot(B, C) * LA + VDot(C, A) * LB);
  end;
  Result := Abs(W) > 2 * Pi;
end;

procedure TriBox(const T: TTri; out Lo, Hi: TVector3);
begin
  Lo := V3(Min(T[0].X, Min(T[1].X, T[2].X)), Min(T[0].Y, Min(T[1].Y, T[2].Y)), Min(T[0].Z, Min(T[1].Z, T[2].Z)));
  Hi := V3(Max(T[0].X, Max(T[1].X, T[2].X)), Max(T[0].Y, Max(T[1].Y, T[2].Y)), Max(T[0].Z, Max(T[1].Z, T[2].Z)));
end;

function BoxesApart(const LoA, HiA, LoB, HiB: TVector3; Tol: Double): Boolean;
begin
  Result := (LoA.X > HiB.X + Tol) or (LoB.X > HiA.X + Tol) or (LoA.Y > HiB.Y + Tol) or
    (LoB.Y > HiA.Y + Tol) or (LoA.Z > HiB.Z + Tol) or (LoB.Z > HiA.Z + Tol);
end;

function PartsTouch(const A, B: TTriList; const LoA, HiA, LoB, HiB: TVector3; Tol: Double): Boolean;
var
  IA, IB: array of Integer;
  BLo, BHi: array of TVector3;
  I, J, NA, NB: Integer;
  L, H: TVector3;
begin
  Result := True;
  { peca sem superficie conhecida: fica a resposta da caixa }
  if (Length(A) = 0) or (Length(B) = 0) then Exit;
  SetLength(IA, Length(A)); SetLength(IB, Length(B));
  SetLength(BLo, Length(B)); SetLength(BHi, Length(B));
  NA := 0; NB := 0;
  for I := 0 to High(A) do
  begin
    TriBox(A[I], L, H);
    if not BoxesApart(L, H, LoB, HiB, Tol) then begin IA[NA] := I; Inc(NA); end;
  end;
  for I := 0 to High(B) do
  begin
    TriBox(B[I], L, H);
    if not BoxesApart(L, H, LoA, HiA, Tol) then begin IB[NB] := I; BLo[NB] := L; BHi[NB] := H; Inc(NB); end;
  end;
  for I := 0 to NA - 1 do
  begin
    TriBox(A[IA[I]], L, H);
    for J := 0 to NB - 1 do
      if not BoxesApart(L, H, BLo[J], BHi[J], Tol) and (TriTri2(A[IA[I]], B[IB[J]]) <= Tol * Tol) then Exit;
  end;
  { uma dentro da outra, sem encostar na superficie }
  Result := Inside(A[0][0], B) or Inside(B[0][0], A);
end;

procedure DetectContacts(P: TPhysicsProject; Tol: Double; Log: TStrings);
var
  Lo, Hi: array of TVector3;
  I, J, K, N: Integer;
  C: TContact;
  Exists: Boolean;
  Tris: array of TTriList;
  Err: array of Double;
begin
  N := P.PartCount;
  SetLength(Tris, N); SetLength(Err, N);
  SetLength(Lo, N); SetLength(Hi, N);
  for I := 0 to N - 1 do
  begin
    WorldBox(P.Part(I), Lo[I], Hi[I]);
    PartTriangles(P.Part(I), Tris[I], Err[I]);
  end;
  for I := 0 to N - 1 do
    for J := I + 1 to N - 1 do
    begin
      if (Lo[I].X > Hi[J].X + Tol) or (Lo[J].X > Hi[I].X + Tol) or
         (Lo[I].Y > Hi[J].Y + Tol) or (Lo[J].Y > Hi[I].Y + Tol) or
         (Lo[I].Z > Hi[J].Z + Tol) or (Lo[J].Z > Hi[I].Z + Tol) then Continue;
      Exists := False;
      for K := 0 to P.ContactCount - 1 do
        if (SameText(P.Contact(K).PartA, P.Part(I).ID) and SameText(P.Contact(K).PartB, P.Part(J).ID)) or
           (SameText(P.Contact(K).PartA, P.Part(J).ID) and SameText(P.Contact(K).PartB, P.Part(I).ID)) then Exists := True;
      if Exists then Continue;
      if not PartsTouch(Tris[I], Tris[J], Lo[I], Hi[I], Lo[J], Hi[J], Tol + Err[I] + Err[J]) then Continue;
      C.Name := P.Part(I).ID + '-' + P.Part(J).ID;
      C.PartA := P.Part(I).ID; C.PartB := P.Part(J).ID;
      C.FrictionCoefficient := 0; C.StaticFrictionCoefficient := 0;
      C.RollingFrictionCoefficient := 0; C.ThermalConductance := 0;
      P.AddContact(C);
    end;
  if Log <> nil then Log.Add(Format('Contatos detectados pela superfície das peças: %d', [P.ContactCount]));
end;

end.
