unit multiphysics_cfd;

{ Escoamento externo incompressivel 3D em torno da malha (tunel de vento
  virtual), pelo metodo de Lattice Boltzmann D3Q19 com colisao BGK e
  turbulencia de submalha de Smagorinsky.

  Grade uniforme de celulas cubicas (lado DX, metros) que envolve a malha com
  folgas a montante, a jusante e nas laterais. Celulas cujo centro cai dentro
  de um tetraedro sao solidas (parede com bounce-back a meio caminho). Faces
  da caixa: as de saida (normal para fora alinhada ao escoamento) copiam a
  celula vizinha interna (gradiente nulo); as demais impoem o equilibrio com a
  velocidade do escoamento livre.

  Unidades de rede: velocidade de entrada ULat (0,1), densidade 1, cs2 = 1/3.
  Conversao: dt = ULat DX / U; nu_rede = nu dt / DX2; p = (rho - 1) / 3 *
  rho_fluido (DX/dt)2; F = F_rede rho_fluido DX4 / dt2.

  Fidelidade: sempre ESTIMATIVA. A grade nao resolve a camada limite e o
  tempo de relaxacao tem um piso de estabilidade (TauMin): quando a
  viscosidade fisica e menor que a que a grade aguenta, o Reynolds simulado
  (ReGrid) fica abaixo do fisico (ReFisico) e o relatorio diz isso.
  Resultados medios nos ultimos passos (esteira oscilante). }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, StrUtils, multiphysics_vector, multiphysics_geometry, multiphysics_mesh;

const
  CFD_Q = 19;

type
  TCFDSettings = record
    FlowDir: TVector3;       { direcao do escoamento (normalizada internamente) }
    Speed: Double;           { m/s }
    Density: Double;         { kg/m3 }
    Viscosity: Double;       { viscosidade dinamica, Pa s }
    Resolution: Integer;     { celulas no maior eixo da caixa }
    MaxSteps: Integer;       { 0 = automatico (3 passagens pela caixa) }
    Upstream, Downstream, Side: Double;  { folgas em tamanhos do corpo }
    TauMin: Double;          { piso do tempo de relaxacao (estabilidade) }
    Smagorinsky: Double;     { constante de Smagorinsky (0 = sem modelo) }
  end;

  TDoubleArrayCFD = array of Double;

  TCFDLine = record
    Pts: array of TVector3;
    Speed: array of Double;     { m/s }
    Press: array of Double;     { Pa (manometrica) }
  end;
  TCFDLines = array of TCFDLine;

  { corte plano: celulas da fatia (sem as solidas) }
  TCFDSlice = record
    Axis: Integer;              { 0 = X, 1 = Y, 2 = Z }
    Coord: Double;              { posicao do plano (m) }
    NU, NV: Integer;            { celulas nos dois eixos do plano }
    Corner: array of TVector3;  { 4 cantos por celula }
    Speed, Press: array of Double;
  end;

  TCFDSolver = class
  private
    FF, FG: array of Double;      { populacoes [q * N + c] }
    FOff: array[0..CFD_Q - 1] of Integer;
    FBType: array of Byte;        { 0 = interna, 1 = entrada, 2 = saida, 3 = solida }
    FInner: array of Integer;     { celula interna copiada pela saida }
    FFeqIn: array[0..CFD_Q - 1] of Double;
    FUIn: array[0..2] of Double;
    FTau0: Double;
    FAvgU, FAvgRho: array of Double;   { medias (UX, UY, UZ por celula) }
    FAvgCount: Integer;
    FPrevU: array of Double;
    FForceSum: TVector3;
    FForceCount: Integer;
    FStepForce: TVector3;
    FBoundary: array of Integer;
    FPRef: Double;
    procedure StepRange(C0, C1: Integer; out Force: TVector3; out Bad: Boolean);
    procedure Macro(C: Integer; out R, UX, UY, UZ: Double);
    procedure Accumulate;
    function Residual: Double;
    function CellOf(const P: TVector3; out I, J, K: Integer): Boolean;
  public
    S: TCFDSettings;
    NX, NY, NZ, N: Integer;
    Origin: TVector3;            { canto minimo da caixa (m) }
    DX, DT: Double;              { m, s }
    ULat: Double;
    Solid: array of Boolean;
    SolidCells: Integer;
    BodyLo, BodyHi: TVector3;
    BodySize: Double;            { maior dimensao do corpo (m) }
    FrontalArea: Double;         { area projetada na direcao do escoamento (m2, pela grade) }
    Blockage: Double;            { area frontal / secao da caixa }
    Steps, MaxSteps: Integer;
    Converged: Boolean;
    LastResidual: Double;
    ReFisico, ReGrid: Double;
    TauEff0: Double;
    Drag: TVector3;              { forca media do fluido no corpo (N) }
    DragCoefficient: Double;     { Cd = F.d / (1/2 rho U2 A), medido na caixa }
    { Cd ao ar livre: correcao de bloqueio de tunel de vento (Maskell),
      Cd = Cdm / (1 + 2,5 Cdm A / C), para corpos rombudos }
    FreeDragCoefficient: Double;
    MaxSpeed, MinPress, MaxPress: Double;
    InletFlux, OutletFlux: Double;  { m3/s pelas faces de entrada e de saida }
    Message: string;
    Progress: Double;            { 0..1 }
    CancelRequested: Boolean;
    constructor Create;
    { monta a grade em torno da malha; False com Message se nao der }
    function Setup(Mesh: TFEMMesh; const ASettings: TCFDSettings): Boolean;
    { executa ate convergir ou MaxSteps; False se instavel ou cancelado }
    function Run: Boolean;
    { faz N passos (testes) }
    procedure Advance(Count: Integer);
    function Idx(I, J, K: Integer): Integer; inline;
    function CellCenter(I, J, K: Integer): TVector3;
    function BoxLo: TVector3;
    function BoxHi: TVector3;
    { campos medios em unidades fisicas, interpolados (trilinear, so fluido) }
    function Velocity(const P: TVector3): TVector3;
    function Pressure(const P: TVector3): Double;
    function CellVelocity(C: Integer): TVector3;
    function CellPressure(C: Integer): Double;
    function IsSolidAt(const P: TVector3): Boolean;
    { linhas de corrente (RK2) a partir de uma grade de sementes no plano de
      entrada, em volta da projecao do corpo }
    function Streamlines(SeedsU, SeedsV: Integer; Spread: Double): TCFDLines;
    function Trace(const Seed: TVector3; MaxPts: Integer): TCFDLine;
    function Slice(Axis: Integer; Frac: Double): TCFDSlice;
    { pressao manometrica (Pa) nos nos das faces de contorno da malha, lida
      uma celula para fora da superficie; outros nos = 0 }
    function SurfacePressure(Mesh: TFEMMesh): TDoubleArrayCFD;
    procedure SaveVTK(const FN: string);
    function Summary: string;
    { vazao (m3/s) pelo plano de celulas Index do eixo Axis, no sentido +eixo }
    function PlaneFlux(Axis, Index: Integer): Double;
  end;

function DefaultCFDSettings: TCFDSettings;

const
  CFD_E: array[0..CFD_Q - 1, 0..2] of Integer = (
    (0, 0, 0),
    (1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1),
    (1, 1, 0), (-1, -1, 0), (1, -1, 0), (-1, 1, 0),
    (1, 0, 1), (-1, 0, -1), (1, 0, -1), (-1, 0, 1),
    (0, 1, 1), (0, -1, -1), (0, 1, -1), (0, -1, 1));
  CFD_OPP: array[0..CFD_Q - 1] of Integer = (
    0, 2, 1, 4, 3, 6, 5, 8, 7, 10, 9, 12, 11, 14, 13, 16, 15, 18, 17);
  CFD_EX: array[0..CFD_Q - 1] of Double = (0, 1, -1, 0, 0, 0, 0, 1, -1, 1, -1, 1, -1, 1, -1, 0, 0, 0, 0);
  CFD_EY: array[0..CFD_Q - 1] of Double = (0, 0, 0, 1, -1, 0, 0, 1, -1, -1, 1, 0, 0, 0, 0, 1, -1, 1, -1);
  CFD_EZ: array[0..CFD_Q - 1] of Double = (0, 0, 0, 0, 0, 1, -1, 0, 0, 0, 0, 1, -1, -1, 1, 1, -1, -1, 1);
  CFD_W: array[0..CFD_Q - 1] of Double = (
    1 / 3, 1 / 18, 1 / 18, 1 / 18, 1 / 18, 1 / 18, 1 / 18,
    1 / 36, 1 / 36, 1 / 36, 1 / 36, 1 / 36, 1 / 36, 1 / 36, 1 / 36, 1 / 36, 1 / 36, 1 / 36, 1 / 36);

implementation

function DefaultCFDSettings: TCFDSettings;
begin
  Result.FlowDir := V3(1, 0, 0);
  Result.Speed := 2;
  Result.Density := 1.204;
  Result.Viscosity := 1.81e-5;
  Result.Resolution := 72;
  Result.MaxSteps := 0;
  Result.Upstream := 1.0;
  Result.Downstream := 2.5;
  Result.Side := 0.8;   { bloqueio ~15% num cubo: ver Blockage }
  Result.TauMin := 0.51;
  Result.Smagorinsky := 0.16;
end;

constructor TCFDSolver.Create;
begin
  inherited Create;
  ULat := 0.1;
  S := DefaultCFDSettings;
end;

function TCFDSolver.Idx(I, J, K: Integer): Integer;
begin
  Result := I + NX * (J + NY * K);
end;

function TCFDSolver.CellCenter(I, J, K: Integer): TVector3;
begin
  Result := V3(Origin.X + (I + 0.5) * DX, Origin.Y + (J + 0.5) * DX, Origin.Z + (K + 0.5) * DX);
end;

function TCFDSolver.BoxLo: TVector3;
begin
  Result := Origin;
end;

function TCFDSolver.BoxHi: TVector3;
begin
  Result := V3(Origin.X + NX * DX, Origin.Y + NY * DX, Origin.Z + NZ * DX);
end;

function Comp(const V: TVector3; A: Integer): Double; inline;
begin
  case A of
    0: Result := V.X;
    1: Result := V.Y;
    else Result := V.Z;
  end;
end;

procedure SetComp(var V: TVector3; A: Integer; X: Double); inline;
begin
  case A of
    0: V.X := X;
    1: V.Y := X;
    else V.Z := X;
  end;
end;

function TCFDSolver.Setup(Mesh: TFEMMesh; const ASettings: TCFDSettings): Boolean;
var
  I, J, K, A, E, Q, C, Cnt: Integer;
  Lo, Hi, D, P, Centroid: TVector3;
  Size: array[0..2] of Double;
  Cells: array[0..2] of Integer;
  MLo, MHi: array[0..2] of Double;
  Ext, L, U, Nu, NuLat, Dot: Double;
  T: array[0..3] of TVector3;
  I0, I1, J0, J1, K0, K1: Integer;
  OnOut, OnIn, HasSurface: Boolean;
  Off: array[0..2] of Integer;
  V0, B1, B2, B3, Det: Double;
  E1, E2, E3, R: TVector3;

  function Clamp(X, Hi2: Integer): Integer;
  begin
    Result := EnsureRange(X, 0, Hi2);
  end;

begin
  Result := False;
  S := ASettings;
  Message := '';
  Steps := 0; Converged := False; Progress := 0; CancelRequested := False;
  if (Mesh = nil) or (Mesh.ElemCount = 0) then
  begin
    Message := 'Sem malha: gere a malha da montagem antes do escoamento.';
    Exit;
  end;
  if (S.Speed <= 0) or (S.Density <= 0) or (S.Viscosity <= 0) then
  begin
    Message := 'Escoamento exige fluido com densidade e viscosidade e velocidade > 0 (vácuo não tem escoamento).';
    Exit;
  end;
  D := S.FlowDir;
  if VLength(D) < 1e-12 then D := V3(1, 0, 0);
  S.FlowDir := VNormalize(D);
  D := S.FlowDir;
  S.Resolution := EnsureRange(S.Resolution, 16, 256);
  if S.TauMin < 0.5 + 1e-4 then S.TauMin := 0.5 + 1e-4;
  { caixa do corpo }
  Lo := Mesh.Nodes[0]; Hi := Lo;
  for I := 1 to Mesh.NodeCount - 1 do
  begin
    P := Mesh.Nodes[I];
    Lo := V3(Min(Lo.X, P.X), Min(Lo.Y, P.Y), Min(Lo.Z, P.Z));
    Hi := V3(Max(Hi.X, P.X), Max(Hi.Y, P.Y), Max(Hi.Z, P.Z));
  end;
  BodyLo := Lo; BodyHi := Hi;
  L := Max(Hi.X - Lo.X, Max(Hi.Y - Lo.Y, Hi.Z - Lo.Z));
  BodySize := L;
  if L <= 0 then begin Message := 'Malha degenerada.'; Exit; end;
  { folgas por face: a montante, a jusante ou lateral }
  for A := 0 to 2 do
  begin
    Dot := Comp(D, A);
    if Dot < -0.3 then MLo[A] := S.Downstream * L       { face minima e saida }
    else if Dot > 0.3 then MLo[A] := S.Upstream * L     { face minima e entrada }
    else MLo[A] := S.Side * L;
    if Dot > 0.3 then MHi[A] := S.Downstream * L
    else if Dot < -0.3 then MHi[A] := S.Upstream * L
    else MHi[A] := S.Side * L;
    Size[A] := Comp(Hi, A) - Comp(Lo, A) + MLo[A] + MHi[A];
  end;
  Ext := Max(Size[0], Max(Size[1], Size[2]));
  DX := Ext / S.Resolution;
  for A := 0 to 2 do
    Cells[A] := Max(8, Ceil(Size[A] / DX));
  NX := Cells[0]; NY := Cells[1]; NZ := Cells[2];
  N := NX * NY * NZ;
  if N > 4000000 then
  begin
    Message := Format('Grade grande demais (%d células). Reduza a resolução.', [N]);
    Exit;
  end;
  { centraliza a caixa nas folgas }
  for A := 0 to 2 do
    SetComp(Origin, A, Comp(Lo, A) - MLo[A] - (Cells[A] * DX - Size[A]) / 2);
  { unidades }
  U := S.Speed;
  DT := ULat * DX / U;
  Nu := S.Viscosity / S.Density;
  NuLat := Nu * DT / (DX * DX);
  FTau0 := 3 * NuLat + 0.5;
  TauEff0 := Max(FTau0, S.TauMin);
  ReFisico := U * L / Nu;
  ReGrid := ULat * (L / DX) / ((TauEff0 - 0.5) / 3);
  MaxSteps := S.MaxSteps;
  if MaxSteps <= 0 then MaxSteps := Round(3 * S.Resolution / ULat);
  { celulas solidas: centro dentro de algum tetraedro (cantos 0..3) ou malha de superficie (CAD) }
  SetLength(Solid, N);
  for C := 0 to N - 1 do Solid[C] := False;
  HasSurface := False;   { ha elemento so de superficie (CAD), sem tetraedro }
  for E := 0 to Mesh.ElemCount - 1 do
  begin
    if Mesh.Elems[E].N[0] < 0 then begin HasSurface := True; Continue; end;
    for Q := 0 to 3 do T[Q] := Mesh.Nodes[Mesh.Elems[E].N[Q]];
    Lo := T[0]; Hi := T[0];
    for Q := 1 to 3 do
    begin
      Lo := V3(Min(Lo.X, T[Q].X), Min(Lo.Y, T[Q].Y), Min(Lo.Z, T[Q].Z));
      Hi := V3(Max(Hi.X, T[Q].X), Max(Hi.Y, T[Q].Y), Max(Hi.Z, T[Q].Z));
    end;
    I0 := Clamp(Ceil((Lo.X - Origin.X) / DX - 0.5), NX - 1); I1 := Clamp(Floor((Hi.X - Origin.X) / DX - 0.5), NX - 1);
    J0 := Clamp(Ceil((Lo.Y - Origin.Y) / DX - 0.5), NY - 1); J1 := Clamp(Floor((Hi.Y - Origin.Y) / DX - 0.5), NY - 1);
    K0 := Clamp(Ceil((Lo.Z - Origin.Z) / DX - 0.5), NZ - 1); K1 := Clamp(Floor((Hi.Z - Origin.Z) / DX - 0.5), NZ - 1);
    E1 := VSub(T[1], T[0]); E2 := VSub(T[2], T[0]); E3 := VSub(T[3], T[0]);
    Det := VDot(E1, VCross(E2, E3));
    if Abs(Det) < 1e-30 then Continue;
    for K := K0 to K1 do
      for J := J0 to J1 do
        for I := I0 to I1 do
        begin
          R := VSub(CellCenter(I, J, K), T[0]);
          B1 := VDot(R, VCross(E2, E3)) / Det;
          B2 := VDot(E1, VCross(R, E3)) / Det;
          B3 := VDot(E1, VCross(E2, R)) / Det;
          V0 := 1 - B1 - B2 - B3;
          if (B1 >= -1e-9) and (B2 >= -1e-9) and (B3 >= -1e-9) and (V0 >= -1e-9) then
            Solid[Idx(I, J, K)] := True;
        end;
    { pecas mais finas que a celula: marca a celula do centroide }
    Centroid := VScale(VAdd(VAdd(T[0], T[1]), VAdd(T[2], T[3])), 0.25);
    if CellOf(Centroid, I, J, K) then Solid[Idx(I, J, K)] := True;
  end;
  if HasSurface and (Mesh.FaceCount > 0) then
  begin
    { voxelizacao de malhas fechadas de superficie (ex: .mcad):
      1) marca as celulas tocadas pelos triangulos (garante asas finas);
      2) preenche o interior por ray-casting em Z. }
    for E := 0 to Mesh.FaceCount - 1 do
    begin
      if (Mesh.Faces[E].Elem < 0) or (Mesh.Faces[E].Elem >= Mesh.ElemCount) then Continue;
      if Mesh.Elems[Mesh.Faces[E].Elem].N[0] >= 0 then Continue;
      T[0] := Mesh.Nodes[Mesh.Faces[E].N[0]];
      T[1] := Mesh.Nodes[Mesh.Faces[E].N[1]];
      T[2] := Mesh.Nodes[Mesh.Faces[E].N[2]];
      Centroid := VScale(VAdd(VAdd(T[0], T[1]), T[2]), 1 / 3);
      if CellOf(Centroid, I, J, K) then Solid[Idx(I, J, K)] := True;
      for Q := 0 to 2 do
        if CellOf(T[Q], I, J, K) then Solid[Idx(I, J, K)] := True;
    end;
    { ray-casting em Z para cada coluna (I, J) }
    for J := 0 to NY - 1 do
      for I := 0 to NX - 1 do
      begin
        B1 := Origin.X + (I + 0.5) * DX;
        B2 := Origin.Y + (J + 0.5) * DX;
        I0 := 0; { contador de cruzamentos }
        SetLength(FPrevU, 0);
        for E := 0 to Mesh.FaceCount - 1 do
        begin
          if (Mesh.Faces[E].Elem < 0) or (Mesh.Faces[E].Elem >= Mesh.ElemCount) then Continue;
          if Mesh.Elems[Mesh.Faces[E].Elem].N[0] >= 0 then Continue;
          T[0] := Mesh.Nodes[Mesh.Faces[E].N[0]];
          T[1] := Mesh.Nodes[Mesh.Faces[E].N[1]];
          T[2] := Mesh.Nodes[Mesh.Faces[E].N[2]];
          if (Max(T[0].X, Max(T[1].X, T[2].X)) < B1) or (Min(T[0].X, Min(T[1].X, T[2].X)) > B1) then Continue;
          if (Max(T[0].Y, Max(T[1].Y, T[2].Y)) < B2) or (Min(T[0].Y, Min(T[1].Y, T[2].Y)) > B2) then Continue;
          Det := (T[1].X - T[0].X) * (T[2].Y - T[0].Y) - (T[1].Y - T[0].Y) * (T[2].X - T[0].X);
          if Abs(Det) < 1e-18 then Continue;
          B3 := ((B1 - T[0].X) * (T[2].Y - T[0].Y) - (B2 - T[0].Y) * (T[2].X - T[0].X)) / Det;
          U := ((T[1].X - T[0].X) * (B2 - T[0].Y) - (T[1].Y - T[0].Y) * (B1 - T[0].X)) / Det;
          if (B3 >= -1e-6) and (U >= -1e-6) and (B3 + U <= 1 + 1e-6) then
          begin
            SetLength(FPrevU, I0 + 1);
            FPrevU[I0] := T[0].Z + B3 * (T[1].Z - T[0].Z) + U * (T[2].Z - T[0].Z);
            Inc(I0);
          end;
        end;
        if I0 >= 2 then
        begin
          { ordena cruzamentos em Z }
          for K0 := 0 to I0 - 2 do
            for K1 := K0 + 1 to I0 - 1 do
              if FPrevU[K1] < FPrevU[K0] then
              begin
                Nu := FPrevU[K0]; FPrevU[K0] := FPrevU[K1]; FPrevU[K1] := Nu;
              end;
          K0 := 0;
          while K0 + 1 < I0 do
          begin
            for K := Clamp(Ceil((FPrevU[K0] - Origin.Z) / DX - 0.5), NZ - 1) to
                     Clamp(Floor((FPrevU[K0 + 1] - Origin.Z) / DX - 0.5), NZ - 1) do
              Solid[Idx(I, J, K)] := True;
            Inc(K0, 2);
          end;
        end;
      end;
    FPrevU := nil;
  end;
  SolidCells := 0;
  for C := 0 to N - 1 do
    if Solid[C] then Inc(SolidCells);
  if SolidCells = 0 then
  begin
    Message := 'O corpo não ocupa nenhuma célula: aumente a resolução.';
    Exit;
  end;
  { area frontal pela grade: projecao das celulas solidas no plano normal
    ao eixo dominante do escoamento }
  A := 0;
  if Abs(D.Y) > Abs(Comp(D, A)) then A := 1;
  if Abs(D.Z) > Abs(Comp(D, A)) then A := 2;
  Cnt := 0;
  case A of
    0: for K := 0 to NZ - 1 do for J := 0 to NY - 1 do
         for I := 0 to NX - 1 do if Solid[Idx(I, J, K)] then begin Inc(Cnt); Break; end;
    1: for K := 0 to NZ - 1 do for I := 0 to NX - 1 do
         for J := 0 to NY - 1 do if Solid[Idx(I, J, K)] then begin Inc(Cnt); Break; end;
    else for J := 0 to NY - 1 do for I := 0 to NX - 1 do
         for K := 0 to NZ - 1 do if Solid[Idx(I, J, K)] then begin Inc(Cnt); Break; end;
  end;
  FrontalArea := Cnt * DX * DX;
  case A of
    0: Blockage := Cnt / (NY * NZ);
    1: Blockage := Cnt / (NX * NZ);
    else Blockage := Cnt / (NX * NY);
  end;
  { tipos de contorno }
  SetLength(FBType, N);
  SetLength(FInner, N);
  for K := 0 to NZ - 1 do
    for J := 0 to NY - 1 do
      for I := 0 to NX - 1 do
      begin
        C := Idx(I, J, K);
        FInner[C] := C;
        if Solid[C] then begin FBType[C] := 3; Continue; end;
        if (I > 0) and (I < NX - 1) and (J > 0) and (J < NY - 1) and (K > 0) and (K < NZ - 1) then
        begin
          FBType[C] := 0;
          Continue;
        end;
        { faces em que a celula esta; saida so se todas forem de saida }
        { celula interna vizinha: um passo para dentro em cada face }
        OnIn := False;
        Off[0] := 0; Off[1] := 0; Off[2] := 0;
        if I = 0 then begin Off[0] := 1; if D.X >= -0.3 then OnIn := True; end;
        if I = NX - 1 then begin Off[0] := -1; if D.X <= 0.3 then OnIn := True; end;
        if J = 0 then begin Off[1] := 1; if D.Y >= -0.3 then OnIn := True; end;
        if J = NY - 1 then begin Off[1] := -1; if D.Y <= 0.3 then OnIn := True; end;
        if K = 0 then begin Off[2] := 1; if D.Z >= -0.3 then OnIn := True; end;
        if K = NZ - 1 then begin Off[2] := -1; if D.Z <= 0.3 then OnIn := True; end;
        OnOut := not OnIn;
        FInner[C] := Idx(I + Off[0], J + Off[1], K + Off[2]);
        if OnOut then FBType[C] := 2 else FBType[C] := 1;
        if Solid[FInner[C]] then FInner[C] := C;
      end;
  { deslocamentos de vizinhanca e equilibrio de entrada }
  for Q := 0 to CFD_Q - 1 do
    FOff[Q] := CFD_E[Q, 0] + NX * (CFD_E[Q, 1] + NY * CFD_E[Q, 2]);
  FUIn[0] := ULat * D.X; FUIn[1] := ULat * D.Y; FUIn[2] := ULat * D.Z;
  for Q := 0 to CFD_Q - 1 do
  begin
    V0 := CFD_E[Q, 0] * FUIn[0] + CFD_E[Q, 1] * FUIn[1] + CFD_E[Q, 2] * FUIn[2];
    FFeqIn[Q] := CFD_W[Q] * (1 + 3 * V0 + 4.5 * V0 * V0 - 1.5 * ULat * ULat);
  end;
  SetLength(FF, CFD_Q * N);
  SetLength(FG, CFD_Q * N);
  for C := 0 to N - 1 do
    for Q := 0 to CFD_Q - 1 do
      if Solid[C] then
      begin
        FF[C * CFD_Q + Q] := CFD_W[Q];
        FG[C * CFD_Q + Q] := CFD_W[Q];
      end
      else
      begin
        FF[C * CFD_Q + Q] := FFeqIn[Q];
        FG[C * CFD_Q + Q] := FFeqIn[Q];
      end;
  Cnt := 0;
  for C := 0 to N - 1 do
    if FBType[C] in [1, 2] then Inc(Cnt);
  SetLength(FBoundary, Cnt);
  Cnt := 0;
  for C := 0 to N - 1 do
    if FBType[C] in [1, 2] then
    begin
      FBoundary[Cnt] := C;
      Inc(Cnt);
    end;
  SetLength(FAvgU, 3 * N);
  SetLength(FAvgRho, N);
  SetLength(FPrevU, 3 * N);
  FillChar(FAvgU[0], 3 * N * SizeOf(Double), 0);
  FillChar(FAvgRho[0], N * SizeOf(Double), 0);
  for C := 0 to N - 1 do
  begin
    FPrevU[3 * C] := 0; FPrevU[3 * C + 1] := 0; FPrevU[3 * C + 2] := 0;
  end;
  FAvgCount := 0;
  FForceSum := V3(0, 0, 0); FForceCount := 0;
  Drag := V3(0, 0, 0);
  Result := True;
end;

procedure TCFDSolver.Macro(C: Integer; out R, UX, UY, UZ: Double);
var
  Q: Integer;
  F: Double;
begin
  R := 0; UX := 0; UY := 0; UZ := 0;
  for Q := 0 to CFD_Q - 1 do
  begin
    F := FF[C * CFD_Q + Q];
    R := R + F;
    UX := UX + F * CFD_E[Q, 0];
    UY := UY + F * CFD_E[Q, 1];
    UZ := UZ + F * CFD_E[Q, 2];
  end;
  if R > 0 then
  begin
    UX := UX / R; UY := UY / R; UZ := UZ / R;
  end;
end;

{ colisao (BGK + Smagorinsky) e propagacao por empurrao numa so passada,
  nas celulas [C0, C1). Cada par (destino, direcao) e escrito por uma unica
  origem: faixas diferentes podem rodar em paralelo. }
procedure TCFDSolver.StepRange(C0, C1: Integer; out Force: TVector3; out Bad: Boolean);
var
  C, Q, B, Dst, I, J, K, TB: Integer;
  R, UX, UY, UZ, U2, EU, Feq, Fneq, Tau, Pxx, Pyy, Pzz, Pxy, Pxz, Pyz, QQ, Cs2, Inv, FX, FY, FZ, V: Double;
  Fl: array[0..CFD_Q - 1] of Double;
  Fp: array[0..CFD_Q - 1] of Double;
begin
  Cs2 := S.Smagorinsky * S.Smagorinsky;
  FX := 0; FY := 0; FZ := 0;
  Bad := False;
  for C := C0 to C1 - 1 do
  begin
    TB := FBType[C];
    if TB = 3 then Continue;
    B := C * CFD_Q;
    if TB = 0 then
    begin
      R := 0; UX := 0; UY := 0; UZ := 0;
      for Q := 0 to CFD_Q - 1 do
      begin
        V := FF[B + Q];
        Fl[Q] := V;
        R := R + V;
        UX := UX + V * CFD_EX[Q];
        UY := UY + V * CFD_EY[Q];
        UZ := UZ + V * CFD_EZ[Q];
      end;
      if not (R > 0.05) or not (R < 20) then
      begin
        Bad := True;
        Exit;
      end;
      Inv := 1 / R;
      UX := UX * Inv; UY := UY * Inv; UZ := UZ * Inv;
      U2 := 1.5 * (UX * UX + UY * UY + UZ * UZ);
      Pxx := 0; Pyy := 0; Pzz := 0; Pxy := 0; Pxz := 0; Pyz := 0;
      for Q := 0 to CFD_Q - 1 do
      begin
        EU := CFD_EX[Q] * UX + CFD_EY[Q] * UY + CFD_EZ[Q] * UZ;
        Feq := CFD_W[Q] * R * (1 + 3 * EU + 4.5 * EU * EU - U2);
        Fp[Q] := Feq;
        Fneq := Fl[Q] - Feq;
        Pxx := Pxx + Fneq * CFD_EX[Q] * CFD_EX[Q];
        Pyy := Pyy + Fneq * CFD_EY[Q] * CFD_EY[Q];
        Pzz := Pzz + Fneq * CFD_EZ[Q] * CFD_EZ[Q];
        Pxy := Pxy + Fneq * CFD_EX[Q] * CFD_EY[Q];
        Pxz := Pxz + Fneq * CFD_EX[Q] * CFD_EZ[Q];
        Pyz := Pyz + Fneq * CFD_EY[Q] * CFD_EZ[Q];
      end;
      Tau := TauEff0;
      if Cs2 > 0 then
      begin
        QQ := Sqrt(Pxx * Pxx + Pyy * Pyy + Pzz * Pzz + 2 * (Pxy * Pxy + Pxz * Pxz + Pyz * Pyz));
        Tau := 0.5 * (TauEff0 + Sqrt(TauEff0 * TauEff0 + 25.4558441 * Cs2 * QQ * Inv));
      end;
      Inv := 1 / Tau;
      for Q := 0 to CFD_Q - 1 do
        Fp[Q] := Fl[Q] - (Fl[Q] - Fp[Q]) * Inv;
      for Q := 0 to CFD_Q - 1 do
      begin
        Dst := C + FOff[Q];
        if FBType[Dst] = 3 then
        begin
          { bounce-back; o corpo recebe 2 f e_q }
          FG[B + CFD_OPP[Q]] := Fp[Q];
          FX := FX + 2 * Fp[Q] * CFD_EX[Q];
          FY := FY + 2 * Fp[Q] * CFD_EY[Q];
          FZ := FZ + 2 * Fp[Q] * CFD_EZ[Q];
        end
        else
          FG[Dst * CFD_Q + Q] := Fp[Q];
      end;
    end
    else
    begin
      { contorno da caixa: ja em equilibrio, so propaga para dentro }
      I := C mod NX; J := (C div NX) mod NY; K := C div (NX * NY);
      for Q := 0 to CFD_Q - 1 do
      begin
        if (I + CFD_E[Q, 0] < 0) or (I + CFD_E[Q, 0] >= NX) or (J + CFD_E[Q, 1] < 0) or (J + CFD_E[Q, 1] >= NY) or
           (K + CFD_E[Q, 2] < 0) or (K + CFD_E[Q, 2] >= NZ) then Continue;
        Dst := C + FOff[Q];
        if FBType[Dst] = 3 then
          FG[B + CFD_OPP[Q]] := FF[B + Q]
        else
          FG[Dst * CFD_Q + Q] := FF[B + Q];
      end;
    end;
  end;
  Force := V3(FX, FY, FZ);
end;

type
  TCFDWorker = class(TThread)
  public
    Solver: TCFDSolver;
    C0, C1: Integer;
    Force: TVector3;
    Bad: Boolean;
    procedure Execute; override;
  end;

procedure TCFDWorker.Execute;
begin
  Solver.StepRange(C0, C1, Force, Bad);
end;

procedure TCFDSolver.Advance(Count: Integer);
var
  It, T, NT, C, Q, B, Bi: Integer;
  Workers: array of TCFDWorker;
  Fr: TVector3;
  Bad, AnyBad: Boolean;
  R, UX, UY, UZ, U2, EU, Fv: Double;
  Tmp: array of Double;
begin
  NT := 1;
  if N >= 20000 then NT := EnsureRange(TThread.ProcessorCount, 1, 8);
  for It := 1 to Count do
  begin
    FStepForce := V3(0, 0, 0);
    AnyBad := False;
    if NT = 1 then
    begin
      StepRange(0, N, Fr, Bad);
      FStepForce := Fr;
      AnyBad := Bad;
    end
    else
    begin
      SetLength(Workers, NT);
      for T := 0 to NT - 1 do Workers[T] := nil;
      try
      for T := 0 to NT - 1 do
      begin
        Workers[T] := TCFDWorker.Create(True);
        Workers[T].FreeOnTerminate := False;
        Workers[T].Solver := Self;
        Workers[T].C0 := Int64(N) * T div NT;
        Workers[T].C1 := Int64(N) * (T + 1) div NT;
        Workers[T].Start;
      end;
      { soma na ordem das faixas: resultado deterministico }
      for T := 0 to NT - 1 do
      begin
        Workers[T].WaitFor;
        FStepForce := VAdd(FStepForce, Workers[T].Force);
        if Workers[T].FatalException <> nil then AnyBad := True;
        AnyBad := AnyBad or Workers[T].Bad;
      end;
      finally
        { Free espera a thread: nenhuma fica mexendo na malha depois de um erro }
        for T := 0 to NT - 1 do FreeAndNil(Workers[T]);
      end;
    end;
    if AnyBad then raise Exception.Create('instabilidade numérica');
    { contornos: entrada (e laterais) em equilibrio com a velocidade do
      escoamento livre e a densidade da celula interna (a pressao flutua);
      saida com a pressao de referencia (rho = 1) e a velocidade interna }
    for Bi := 0 to High(FBoundary) do
    begin
      C := FBoundary[Bi];
      B := C * CFD_Q;
      if FBType[C] = 1 then
      begin
        R := 0;
        if FInner[C] <> C then
          for Q := 0 to CFD_Q - 1 do R := R + FG[FInner[C] * CFD_Q + Q];
        if not (R > 0.5) or not (R < 2) then R := 1;
        for Q := 0 to CFD_Q - 1 do FG[B + Q] := R * FFeqIn[Q];
      end
      else
      begin
        R := 0; UX := 0; UY := 0; UZ := 0;
        for Q := 0 to CFD_Q - 1 do
        begin
          Fv := FG[FInner[C] * CFD_Q + Q];
          R := R + Fv;
          UX := UX + Fv * CFD_EX[Q]; UY := UY + Fv * CFD_EY[Q]; UZ := UZ + Fv * CFD_EZ[Q];
        end;
        if R > 0 then begin UX := UX / R; UY := UY / R; UZ := UZ / R; end;
        U2 := 1.5 * (UX * UX + UY * UY + UZ * UZ);
        for Q := 0 to CFD_Q - 1 do
        begin
          EU := CFD_EX[Q] * UX + CFD_EY[Q] * UY + CFD_EZ[Q] * UZ;
          FG[B + Q] := CFD_W[Q] * (1 + 3 * EU + 4.5 * EU * EU - U2);
        end;
      end;
    end;
    Tmp := FF; FF := FG; FG := Tmp;
    Inc(Steps);
  end;
end;

procedure TCFDSolver.Accumulate;
var
  C: Integer;
  R, UX, UY, UZ: Double;
begin
  for C := 0 to N - 1 do
  begin
    if Solid[C] then Continue;
    Macro(C, R, UX, UY, UZ);
    FAvgU[3 * C] := FAvgU[3 * C] + UX;
    FAvgU[3 * C + 1] := FAvgU[3 * C + 1] + UY;
    FAvgU[3 * C + 2] := FAvgU[3 * C + 2] + UZ;
    FAvgRho[C] := FAvgRho[C] + R;
  end;
  Inc(FAvgCount);
  FForceSum := VAdd(FForceSum, FStepForce);
  Inc(FForceCount);
end;

function TCFDSolver.Residual: Double;
var
  C: Integer;
  R, UX, UY, UZ, Num, Den: Double;
begin
  Num := 0; Den := 0;
  for C := 0 to N - 1 do
  begin
    if Solid[C] then Continue;
    Macro(C, R, UX, UY, UZ);
    Num := Num + Abs(UX - FPrevU[3 * C]) + Abs(UY - FPrevU[3 * C + 1]) + Abs(UZ - FPrevU[3 * C + 2]);
    Den := Den + Abs(UX) + Abs(UY) + Abs(UZ);
    FPrevU[3 * C] := UX; FPrevU[3 * C + 1] := UY; FPrevU[3 * C + 2] := UZ;
  end;
  if Den <= 0 then Result := 1 else Result := Num / Den;
end;

function TCFDSolver.Run: Boolean;
var
  AvgFrom, MinSteps, Check, C, Ax, Last, Face, PCnt: Integer;
  Scale, PSum: Double;
begin
  Result := False;
  if N = 0 then begin Message := 'Grade não montada.'; Exit; end;
  Check := 50;
  MinSteps := Round(1.2 * S.Resolution / ULat);
  AvgFrom := MaxSteps * 2 div 3;
  FAvgCount := 0;
  try
    while Steps < MaxSteps do
    begin
      if CancelRequested then
      begin
        Message := 'Escoamento cancelado pelo usuário.';
        Exit;
      end;
      Advance(1);
      if (Steps mod Check = 0) then
      begin
        LastResidual := Residual / Check;
        if (Steps >= MinSteps) and (LastResidual < 2e-5) and not Converged then
        begin
          Converged := True;
          AvgFrom := Steps;
        end;
      end;
      if (Steps >= AvgFrom) and (Steps mod 5 = 0) then Accumulate;
      if Converged and (FAvgCount >= 20) then Break;
      Progress := Steps / MaxSteps;
    end;
  except
    on E: Exception do
    begin
      Message := 'Escoamento instável (' + E.Message + '): aumente a resolução ou reduza a velocidade.';
      Exit;
    end;
  end;
  if FAvgCount = 0 then Accumulate;
  { medias }
  for C := 0 to N - 1 do
  begin
    FAvgU[3 * C] := FAvgU[3 * C] / FAvgCount;
    FAvgU[3 * C + 1] := FAvgU[3 * C + 1] / FAvgCount;
    FAvgU[3 * C + 2] := FAvgU[3 * C + 2] / FAvgCount;
    FAvgRho[C] := FAvgRho[C] / FAvgCount;
    if Solid[C] then
    begin
      FAvgU[3 * C] := 0; FAvgU[3 * C + 1] := 0; FAvgU[3 * C + 2] := 0;
      FAvgRho[C] := 1;
    end;
  end;
  FAvgCount := 1;
  { pressao manometrica em relacao ao escoamento livre: media da face de
    entrada (eixo dominante) }
  Ax := 0;
  if Abs(S.FlowDir.Y) > Abs(Comp(S.FlowDir, Ax)) then Ax := 1;
  if Abs(S.FlowDir.Z) > Abs(Comp(S.FlowDir, Ax)) then Ax := 2;
  case Ax of 0: Last := NX; 1: Last := NY; else Last := NZ; end;
  if Comp(S.FlowDir, Ax) > 0 then Face := 1 else Face := Last - 2;
  FPRef := 0;
  PSum := 0; PCnt := 0;
  for C := 0 to N - 1 do
  begin
    if Solid[C] then Continue;
    case Ax of
      0: if C mod NX <> Face then Continue;
      1: if (C div NX) mod NY <> Face then Continue;
      else if C div (NX * NY) <> Face then Continue;
    end;
    PSum := PSum + CellPressure(C);
    Inc(PCnt);
  end;
  if PCnt > 0 then FPRef := PSum / PCnt;
  Scale := S.Density * Sqr(DX) * Sqr(DX) / (DT * DT);
  Drag := VScale(FForceSum, Scale / Max(FForceCount, 1));
  if FrontalArea > 0 then
    DragCoefficient := VDot(Drag, S.FlowDir) / (0.5 * S.Density * Sqr(S.Speed) * FrontalArea)
  else
    DragCoefficient := 0;
  FreeDragCoefficient := DragCoefficient / (1 + 2.5 * Max(0.0, DragCoefficient) * Blockage);
  FAvgCount := 1;
  { extremos e fluxos }
  MaxSpeed := 0; MinPress := MaxDouble; MaxPress := -MaxDouble;
  for C := 0 to N - 1 do
  begin
    if Solid[C] then Continue;
    MaxSpeed := Max(MaxSpeed, VLength(CellVelocity(C)));
    MinPress := Min(MinPress, CellPressure(C));
    MaxPress := Max(MaxPress, CellPressure(C));
  end;
  { vazao pelos planos logo depois da entrada e logo antes da saida, no
    eixo dominante do escoamento }
  if Comp(S.FlowDir, Ax) > 0 then
  begin
    InletFlux := PlaneFlux(Ax, 1);
    OutletFlux := PlaneFlux(Ax, Last - 2);
  end
  else
  begin
    InletFlux := -PlaneFlux(Ax, Last - 2);
    OutletFlux := -PlaneFlux(Ax, 1);
  end;
  Progress := 1;
  Message := '';
  Result := True;
end;

function TCFDSolver.CellVelocity(C: Integer): TVector3;
var
  K: Double;
begin
  K := DX / DT;
  if FAvgCount > 0 then
    Result := V3(FAvgU[3 * C] * K, FAvgU[3 * C + 1] * K, FAvgU[3 * C + 2] * K)
  else
    Result := V3(0, 0, 0);
end;

function TCFDSolver.CellPressure(C: Integer): Double;
begin
  if FAvgCount > 0 then
    Result := (FAvgRho[C] - 1) / 3 * S.Density * Sqr(DX / DT) - FPRef
  else
    Result := 0;
end;

function TCFDSolver.CellOf(const P: TVector3; out I, J, K: Integer): Boolean;
begin
  I := Floor((P.X - Origin.X) / DX);
  J := Floor((P.Y - Origin.Y) / DX);
  K := Floor((P.Z - Origin.Z) / DX);
  Result := (I >= 0) and (I < NX) and (J >= 0) and (J < NY) and (K >= 0) and (K < NZ);
end;

function TCFDSolver.IsSolidAt(const P: TVector3): Boolean;
var
  I, J, K: Integer;
begin
  Result := CellOf(P, I, J, K) and Solid[Idx(I, J, K)];
end;

{ interpolacao trilinear sobre os centros das celulas, so com celulas de fluido }
function TCFDSolver.Velocity(const P: TVector3): TVector3;
var
  FX, FY, FZ, W, WS: Double;
  I0, J0, K0, A, B, C, I, J, K, Cell: Integer;
  V: TVector3;
begin
  Result := V3(0, 0, 0);
  FX := (P.X - Origin.X) / DX - 0.5; FY := (P.Y - Origin.Y) / DX - 0.5; FZ := (P.Z - Origin.Z) / DX - 0.5;
  I0 := Floor(FX); J0 := Floor(FY); K0 := Floor(FZ);
  FX := FX - I0; FY := FY - J0; FZ := FZ - K0;
  WS := 0;
  for C := 0 to 1 do
    for B := 0 to 1 do
      for A := 0 to 1 do
      begin
        I := EnsureRange(I0 + A, 0, NX - 1); J := EnsureRange(J0 + B, 0, NY - 1); K := EnsureRange(K0 + C, 0, NZ - 1);
        Cell := Idx(I, J, K);
        W := IfThen(A = 1, FX, 1 - FX) * IfThen(B = 1, FY, 1 - FY) * IfThen(C = 1, FZ, 1 - FZ);
        V := CellVelocity(Cell);
        Result := VAdd(Result, VScale(V, W));
        if not Solid[Cell] then WS := WS + W;
      end;
  { celulas solidas entram com velocidade nula (parede) }
  if WS <= 0 then Result := V3(0, 0, 0);
end;

function TCFDSolver.Pressure(const P: TVector3): Double;
var
  FX, FY, FZ, W, WS: Double;
  I0, J0, K0, A, B, C, I, J, K, Cell: Integer;
begin
  Result := 0;
  FX := (P.X - Origin.X) / DX - 0.5; FY := (P.Y - Origin.Y) / DX - 0.5; FZ := (P.Z - Origin.Z) / DX - 0.5;
  I0 := Floor(FX); J0 := Floor(FY); K0 := Floor(FZ);
  FX := FX - I0; FY := FY - J0; FZ := FZ - K0;
  WS := 0;
  for C := 0 to 1 do
    for B := 0 to 1 do
      for A := 0 to 1 do
      begin
        I := EnsureRange(I0 + A, 0, NX - 1); J := EnsureRange(J0 + B, 0, NY - 1); K := EnsureRange(K0 + C, 0, NZ - 1);
        Cell := Idx(I, J, K);
        if Solid[Cell] then Continue;
        W := IfThen(A = 1, FX, 1 - FX) * IfThen(B = 1, FY, 1 - FY) * IfThen(C = 1, FZ, 1 - FZ);
        Result := Result + W * CellPressure(Cell);
        WS := WS + W;
      end;
  if WS > 1e-12 then Result := Result / WS;
end;

function TCFDSolver.Trace(const Seed: TVector3; MaxPts: Integer): TCFDLine;
var
  P, V1, V2, Mid, Lo, Hi: TVector3;
  H, Sp: Double;
  Cnt: Integer;

  function Inside(const X: TVector3): Boolean;
  begin
    Result := (X.X >= Lo.X) and (X.X <= Hi.X) and (X.Y >= Lo.Y) and (X.Y <= Hi.Y) and (X.Z >= Lo.Z) and (X.Z <= Hi.Z);
  end;

  procedure Add(const X: TVector3);
  begin
    if Cnt >= Length(Result.Pts) then
    begin
      SetLength(Result.Pts, Cnt * 2 + 16);
      SetLength(Result.Speed, Cnt * 2 + 16);
      SetLength(Result.Press, Cnt * 2 + 16);
    end;
    Result.Pts[Cnt] := X;
    Result.Speed[Cnt] := VLength(Velocity(X));
    Result.Press[Cnt] := Pressure(X);
    Inc(Cnt);
  end;

begin
  Result.Pts := nil; Result.Speed := nil; Result.Press := nil;
  Cnt := 0;
  Lo := BoxLo; Hi := BoxHi;
  H := 0.5 * DX;
  P := Seed;
  if not Inside(P) or IsSolidAt(P) then Exit;
  Add(P);
  while Cnt < MaxPts do
  begin
    V1 := Velocity(P);
    Sp := VLength(V1);
    if Sp < 0.01 * S.Speed then Break;
    { RK2 no parametro de comprimento de arco }
    Mid := VAdd(P, VScale(V1, 0.5 * H / Sp));
    V2 := Velocity(Mid);
    if VLength(V2) < 1e-12 then Break;
    P := VAdd(P, VScale(V2, H / VLength(V2)));
    if not Inside(P) or IsSolidAt(P) then Break;
    Add(P);
  end;
  SetLength(Result.Pts, Cnt);
  SetLength(Result.Speed, Cnt);
  SetLength(Result.Press, Cnt);
end;

function TCFDSolver.Streamlines(SeedsU, SeedsV: Integer; Spread: Double): TCFDLines;
var
  D, A1, A2, Ctr, P, Half: TVector3;
  I, J, Cnt, Ax: Integer;
  U, V, RU, RV, Back: Double;
  L: TCFDLine;
begin
  Result := nil;
  if (FAvgCount = 0) or (N = 0) then Exit;
  D := S.FlowDir;
  { base ortonormal do plano das sementes }
  if Abs(D.Z) < 0.9 then A1 := VNormalize(VCross(D, V3(0, 0, 1)))
  else A1 := VNormalize(VCross(D, V3(1, 0, 0)));
  A2 := VNormalize(VCross(A1, D));
  Ctr := VScale(VAdd(BodyLo, BodyHi), 0.5);
  Half := VScale(VSub(BodyHi, BodyLo), 0.5);
  RU := Spread * (Abs(A1.X) * Half.X + Abs(A1.Y) * Half.Y + Abs(A1.Z) * Half.Z) + DX;
  RV := Spread * (Abs(A2.X) * Half.X + Abs(A2.Y) * Half.Y + Abs(A2.Z) * Half.Z) + DX;
  { recua do centro ate perto da face de entrada }
  Back := 0;
  for Ax := 0 to 2 do
    if Abs(Comp(D, Ax)) > 0.3 then
      if Comp(D, Ax) > 0 then
        Back := Max(Back, (Comp(Ctr, Ax) - Comp(Origin, Ax) - 1.5 * DX) / Comp(D, Ax))
      else
        Back := Max(Back, (Comp(BoxHi, Ax) - Comp(Ctr, Ax) - 1.5 * DX) / -Comp(D, Ax));
  Cnt := 0;
  SetLength(Result, SeedsU * SeedsV);
  for J := 0 to SeedsV - 1 do
    for I := 0 to SeedsU - 1 do
    begin
      if SeedsU > 1 then U := -1 + 2 * I / (SeedsU - 1) else U := 0;
      if SeedsV > 1 then V := -1 + 2 * J / (SeedsV - 1) else V := 0;
      P := VAdd(VSub(Ctr, VScale(D, Back)), VAdd(VScale(A1, U * RU), VScale(A2, V * RV)));
      L := Trace(P, 6 * (NX + NY + NZ));
      if Length(L.Pts) >= 2 then
      begin
        Result[Cnt] := L;
        Inc(Cnt);
      end;
    end;
  SetLength(Result, Cnt);
end;

function TCFDSolver.Slice(Axis: Integer; Frac: Double): TCFDSlice;
var
  Fixed, A, B, Na, Nb, I, J, Cell, Cnt, CI, CJ, CK: Integer;
  X0, Y0: Double;
  Base: TVector3;

  function P3(U, V: Double): TVector3;
  begin
    Result := Base;
    SetComp(Result, A, Comp(Origin, A) + U * DX);
    SetComp(Result, B, Comp(Origin, B) + V * DX);
  end;

begin
  Result.Axis := EnsureRange(Axis, 0, 2);
  Result.Corner := nil; Result.Speed := nil; Result.Press := nil;
  Result.NU := 0; Result.NV := 0;
  if N = 0 then Exit;
  case Result.Axis of
    0: begin A := 1; B := 2; Na := NY; Nb := NZ; Fixed := EnsureRange(Floor(Frac * NX), 0, NX - 1); end;
    1: begin A := 0; B := 2; Na := NX; Nb := NZ; Fixed := EnsureRange(Floor(Frac * NY), 0, NY - 1); end;
    else begin A := 0; B := 1; Na := NX; Nb := NY; Fixed := EnsureRange(Floor(Frac * NZ), 0, NZ - 1); end;
  end;
  Result.NU := Na; Result.NV := Nb;
  Result.Coord := Comp(Origin, Result.Axis) + (Fixed + 0.5) * DX;
  Base := V3(0, 0, 0);
  SetComp(Base, Result.Axis, Result.Coord);
  SetLength(Result.Corner, 4 * Na * Nb);
  SetLength(Result.Speed, Na * Nb);
  SetLength(Result.Press, Na * Nb);
  Cnt := 0;
  for J := 0 to Nb - 1 do
    for I := 0 to Na - 1 do
    begin
      case Result.Axis of
        0: begin CI := Fixed; CJ := I; CK := J; end;
        1: begin CI := I; CJ := Fixed; CK := J; end;
        else begin CI := I; CJ := J; CK := Fixed; end;
      end;
      Cell := Idx(CI, CJ, CK);
      if Solid[Cell] then Continue;
      X0 := I; Y0 := J;
      Result.Corner[4 * Cnt] := P3(X0, Y0);
      Result.Corner[4 * Cnt + 1] := P3(X0 + 1, Y0);
      Result.Corner[4 * Cnt + 2] := P3(X0 + 1, Y0 + 1);
      Result.Corner[4 * Cnt + 3] := P3(X0, Y0 + 1);
      Result.Speed[Cnt] := VLength(CellVelocity(Cell));
      Result.Press[Cnt] := CellPressure(Cell);
      Inc(Cnt);
    end;
  SetLength(Result.Corner, 4 * Cnt);
  SetLength(Result.Speed, Cnt);
  SetLength(Result.Press, Cnt);
end;

function TCFDSolver.SurfacePressure(Mesh: TFEMMesh): TDoubleArrayCFD;
var
  Nrm: array of TVector3;
  F, K, Nd: Integer;
  FN: TVector3;
begin
  Result := nil;
  if (Mesh = nil) or (FAvgCount = 0) then Exit;
  SetLength(Result, Mesh.NodeCount);
  SetLength(Nrm, Mesh.NodeCount);
  for Nd := 0 to Mesh.NodeCount - 1 do
  begin
    Result[Nd] := 0;
    Nrm[Nd] := V3(0, 0, 0);
  end;
  for F := 0 to Mesh.FaceCount - 1 do
  begin
    FN := Mesh.FaceNormal(F);
    for K := 0 to 5 do
    begin
      Nd := Mesh.Faces[F].N[K];
      if Nd >= 0 then Nrm[Nd] := VAdd(Nrm[Nd], FN);
    end;
  end;
  for Nd := 0 to Mesh.NodeCount - 1 do
    if VLength(Nrm[Nd]) > 1e-12 then
      Result[Nd] := Pressure(VAdd(Mesh.Nodes[Nd], VScale(VNormalize(Nrm[Nd]), 1.0 * DX)));
end;

procedure TCFDSolver.SaveVTK(const FN: string);
var
  L: TStringList;
  C: Integer;
  V: TVector3;

  function F(X: Double): string;
  begin
    Result := FloatToStrF(X, ffGeneral, 7, 0, DefaultFormatSettings);
    Result := StringReplace(Result, ',', '.', []);
  end;

begin
  L := TStringList.Create;
  try
    L.Add('# vtk DataFile Version 3.0');
    L.Add('MultiPhysics - escoamento (Lattice Boltzmann, ESTIMATIVA)');
    L.Add('ASCII');
    L.Add('DATASET STRUCTURED_POINTS');
    L.Add(Format('DIMENSIONS %d %d %d', [NX, NY, NZ]));
    L.Add('ORIGIN ' + F(Origin.X + DX / 2) + ' ' + F(Origin.Y + DX / 2) + ' ' + F(Origin.Z + DX / 2));
    L.Add('SPACING ' + F(DX) + ' ' + F(DX) + ' ' + F(DX));
    L.Add(Format('POINT_DATA %d', [N]));
    L.Add('VECTORS velocidade_m_s double');
    for C := 0 to N - 1 do
    begin
      V := CellVelocity(C);
      L.Add(F(V.X) + ' ' + F(V.Y) + ' ' + F(V.Z));
    end;
    L.Add('SCALARS pressao_pa double 1');
    L.Add('LOOKUP_TABLE default');
    for C := 0 to N - 1 do L.Add(F(CellPressure(C)));
    L.Add('SCALARS solido int 1');
    L.Add('LOOKUP_TABLE default');
    for C := 0 to N - 1 do L.Add(IntToStr(Ord(Solid[C])));
    L.SaveToFile(FN);
  finally
    L.Free;
  end;
end;

function TCFDSolver.PlaneFlux(Axis, Index: Integer): Double;
var
  I, J, K: Integer;
  V: TVector3;
begin
  Result := 0;
  for K := 0 to NZ - 1 do
    for J := 0 to NY - 1 do
      for I := 0 to NX - 1 do
      begin
        case Axis of
          0: if I <> Index then Continue;
          1: if J <> Index then Continue;
          else if K <> Index then Continue;
        end;
        V := CellVelocity(Idx(I, J, K));
        Result := Result + Comp(V, Axis) * DX * DX;
      end;
end;

function TCFDSolver.Summary: string;
begin
  Result := Format('Grade %d x %d x %d (%d células, %d sólidas), célula %.3g mm'#13#10 +
    'Passos: %d de %d (%s)'#13#10 +
    'Reynolds físico %.4g; Reynolds resolvido pela grade %.4g'#13#10 +
    'Força do fluido no corpo: (%.4g, %.4g, %.4g) N'#13#10 +
    'Cd ao ar livre: %.3f (corrigido do bloqueio); medido no túnel: %.3f (área frontal %.4g m2, bloqueio da caixa %.0f%%)'#13#10 +
    'Velocidade máxima %.3g m/s; pressão %.4g a %.4g Pa',
    [NX, NY, NZ, N, SolidCells, DX * 1000, Steps, MaxSteps,
     IfThen(Converged, 'estacionario', 'média dos últimos passos'),
     ReFisico, ReGrid, Drag.X, Drag.Y, Drag.Z, FreeDragCoefficient, DragCoefficient, FrontalArea, 100 * Blockage,
     MaxSpeed, MinPress, MaxPress]);
  if ReGrid < 0.5 * ReFisico then
    Result := Result + #13#10'A grade resolve um Reynolds menor que o físico: o padrão do escoamento ' +
      'é qualitativo e o Cd é indicativo.';
  if Blockage > 0.1 then
    Result := Result + #13#10'Bloqueio acima de 10%: a caixa estreita eleva a pressão e a força lidas; use um túnel mais largo.';
end;

end.
