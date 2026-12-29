unit multiphysics_solidmesh;

{ Malha de tetraedros com a forma real de uma peca do CAD.

  1. Escolhe eixos alinhados com as maiores faces planas da peca.
  2. Monta uma grade que passa exatamente pelas faces planas alinhadas, com
     espacamento menor perto de furos e curvas; cada celula vira 6 tetraedros.
  3. Encosta na superficie os nos que ja estao quase nela e corta os
     tetraedros que a atravessam: so o lado de dentro fica.
  4. Joga fora pedaco solto e da a cada triangulo do contorno o nome da face
     do desenho mais proxima.

  Detalhe menor que o elemento e simplificado: Info.MeshVolume comparado com
  Info.ShapeVolume mostra quanto. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, multiphysics_vector, multiphysics_geometry, multiphysics_solid,
  multiphysics_mesh, multiphysics_contact;

type
  TSolidMeshInfo = record
    Ok: Boolean;
    Message: string;
    ShapeVolume, MeshVolume: Double;   { m3, nas coordenadas da peca }
    H: Double;                         { tamanho usado }
    Coarsened: Boolean;
    Pieces: Integer;                   { pedacos ligados por face que ficaram }
    DroppedVolume: Double;             { pedacos soltos jogados fora }
  end;

const
  SOLIDMESH_MAXTETS = 300000;

{ H em metros; diminui sozinho enquanto o volume da malha diferir do desenho mais
  que VolTol, e cresce se passar de MaxTets elementos. Acrescenta a peca Part em M, ja com a transformacao T; chamar
  M.Finalize depois. PartName vira o comeco do nome das faces. }
function MeshSolid(M: TFEMMesh; Part: Integer; const PartName: string; S: TSolidShape;
  const T: TGeoTransform; H: Double; out Info: TSolidMeshInfo;
  VolTol: Double = 0.01; MaxTets: Integer = SOLIDMESH_MAXTETS): Boolean;

implementation

type
  TIntList = record
    It: array of Integer;
    Cnt: Integer;
  end;
  TV3 = array[0..2] of Double;
  TDbl = array of Double;
  TTet4 = array[0..3] of Integer;

  { corpo fechado com busca por caixas }
  TSolidQuery = class
  public
    V: array of TV3;
    Tri: array of TSolidTri;
    Nrm: array of TV3;          { unitaria }
    FlatAxis: array of Integer; { por triangulo: 0..2 = plano perpendicular a esse eixo; -1 = outro }
    Lo, Hi: TV3;
    Size, Tol: Double;
    BN: array[0..2] of Integer;
    BS: TV3;
    Bins: array of TIntList;
    CN: array[0..1] of Integer;
    CS: array[0..1] of Double;
    Cols: array of TIntList;    { por coluna em z }
    procedure Build;
    { bit 0..2: em face plana perpendicular ao eixo; bit 3: em outra face }
    function SurfaceMask(const P: TV3): Integer;
    function InsideParity(const P: TV3): Boolean;
    function InClosure(const P: TV3): Boolean;
    { A dentro: parte do segmento A-B, a partir de A, que fica no corpo }
    function CutParam(const A, B: TV3): Double;
    { triangulo do desenho mais perto de P, de preferencia virado para N }
    function NearestTri(const P, N: TV3): Integer;
  private
    function BinOf(const P: TV3; K: Integer): Integer;
  end;

function Sub(const A, B: TV3): TV3; inline;
begin
  Result[0] := A[0] - B[0]; Result[1] := A[1] - B[1]; Result[2] := A[2] - B[2];
end;

function Dot(const A, B: TV3): Double; inline;
begin
  Result := A[0] * B[0] + A[1] * B[1] + A[2] * B[2];
end;

function Cross(const A, B: TV3): TV3; inline;
begin
  Result[0] := A[1] * B[2] - A[2] * B[1];
  Result[1] := A[2] * B[0] - A[0] * B[2];
  Result[2] := A[0] * B[1] - A[1] * B[0];
end;

function Lerp(const A, B: TV3; T: Double): TV3; inline;
var
  K: Integer;
begin
  for K := 0 to 2 do Result[K] := A[K] + T * (B[K] - A[K]);
end;

function ToV(const A: TV3): TVector3; inline;
begin
  Result := V3(A[0], A[1], A[2]);
end;

function TetVol(const A, B, C, D: TV3): Double;
begin
  Result := Dot(Sub(B, A), Cross(Sub(C, A), Sub(D, A))) / 6;
end;

procedure Push(var L: TIntList; X: Integer);
begin
  if L.Cnt >= Length(L.It) then SetLength(L.It, Max(4, 2 * L.Cnt));
  L.It[L.Cnt] := X;
  Inc(L.Cnt);
end;

procedure SortD(var A: TDbl; N: Integer);
var
  Gap, I, J: Integer;
  T: Double;
begin
  Gap := N div 2;
  while Gap > 0 do
  begin
    for I := Gap to N - 1 do
    begin
      T := A[I]; J := I;
      while (J >= Gap) and (A[J - Gap] > T) do begin A[J] := A[J - Gap]; Dec(J, Gap); end;
      A[J] := T;
    end;
    Gap := Gap div 2;
  end;
end;

{ ---------------- TSolidQuery ---------------- }

function TSolidQuery.BinOf(const P: TV3; K: Integer): Integer;
begin
  Result := EnsureRange(Floor((P[K] - Lo[K]) / BS[K]), 0, BN[K] - 1);
end;

procedure TSolidQuery.Build;
var
  I, K, X, Y, Z, NB: Integer;
  A, B: TV3;
  I0, I1: array[0..2] of Integer;
  N: TV3;
  L, S: Double;
begin
  Lo := V[0]; Hi := V[0];
  for I := 1 to High(V) do
    for K := 0 to 2 do
    begin
      Lo[K] := Min(Lo[K], V[I][K]); Hi[K] := Max(Hi[K], V[I][K]);
    end;
  Size := Max(Hi[0] - Lo[0], Max(Hi[1] - Lo[1], Hi[2] - Lo[2]));
  Tol := 1e-8 * Size;
  NB := EnsureRange(Round(1.5 * Power(Length(Tri), 1 / 2)), 8, 64);
  S := Size / NB;
  for K := 0 to 2 do
  begin
    BN[K] := EnsureRange(Ceil((Hi[K] - Lo[K]) / S), 1, NB);
    BS[K] := Max((Hi[K] - Lo[K]) / BN[K], 1e-300) * (1 + 1e-9);
  end;
  Bins := nil; Cols := nil;
  SetLength(Bins, BN[0] * BN[1] * BN[2]);
  for K := 0 to 1 do
  begin
    CN[K] := EnsureRange(4 * BN[K], 1, 256);
    CS[K] := Max((Hi[K] - Lo[K]) / CN[K], 1e-300) * (1 + 1e-9);
  end;
  SetLength(Cols, CN[0] * CN[1]);
  SetLength(Nrm, Length(Tri));
  for I := 0 to High(Tri) do
  begin
    N := Cross(Sub(V[Tri[I].B], V[Tri[I].A]), Sub(V[Tri[I].C], V[Tri[I].A]));
    L := Sqrt(Dot(N, N));
    for K := 0 to 2 do if L > 0 then Nrm[I][K] := N[K] / L else Nrm[I][K] := 0;
    for K := 0 to 2 do
    begin
      A[K] := Min(V[Tri[I].A][K], Min(V[Tri[I].B][K], V[Tri[I].C][K])) - 4 * Tol;
      B[K] := Max(V[Tri[I].A][K], Max(V[Tri[I].B][K], V[Tri[I].C][K])) + 4 * Tol;
    end;
    for K := 0 to 2 do begin I0[K] := BinOf(A, K); I1[K] := BinOf(B, K); end;
    for Z := I0[2] to I1[2] do
      for Y := I0[1] to I1[1] do
        for X := I0[0] to I1[0] do
          Push(Bins[X + BN[0] * (Y + BN[1] * Z)], I);
    if Abs(Nrm[I][2]) > 1e-12 then
      for Y := EnsureRange(Floor((A[1] - Lo[1]) / CS[1]), 0, CN[1] - 1) to EnsureRange(Floor((B[1] - Lo[1]) / CS[1]), 0, CN[1] - 1) do
        for X := EnsureRange(Floor((A[0] - Lo[0]) / CS[0]), 0, CN[0] - 1) to EnsureRange(Floor((B[0] - Lo[0]) / CS[0]), 0, CN[0] - 1) do
          Push(Cols[X + CN[0] * Y], I);
  end;
end;

function TSolidQuery.SurfaceMask(const P: TV3): Integer;
var
  K, I, J: Integer;
  L0, L1, L2, D: Double;
  Q: TV3;
begin
  Result := 0;
  for K := 0 to 2 do if (P[K] < Lo[K] - Tol) or (P[K] > Hi[K] + Tol) then Exit;
  J := BinOf(P, 0) + BN[0] * (BinOf(P, 1) + BN[1] * BinOf(P, 2));
  for I := 0 to Bins[J].Cnt - 1 do
    with Tri[Bins[J].It[I]] do
    begin
      if Abs(Dot(Nrm[Bins[J].It[I]], Sub(P, V[A]))) > Tol then Continue;
      ClosestOnTriangle(ToV(P), ToV(V[A]), ToV(V[B]), ToV(V[C]), L0, L1, L2);
      D := 0;
      for K := 0 to 2 do begin Q[K] := L0 * V[A][K] + L1 * V[B][K] + L2 * V[C][K]; D := D + Sqr(Q[K] - P[K]); end;
      if D > Tol * Tol then Continue;
      if FlatAxis[Bins[J].It[I]] >= 0 then Result := Result or (1 shl FlatAxis[Bins[J].It[I]])
      else Result := Result or 8;
    end;
end;

{ conta quantas vezes a reta que sobe do ponto cruza a superficie. A reta e
  deslocada um nada, para nao passar por cima de aresta nem de parede }
function TSolidQuery.InsideParity(const P: TV3): Boolean;
var
  X, Y, U0, V0, U1, V1, U2, V2, D, W0, W1, W2, Z: Double;
  I, J, T: Integer;
begin
  Result := False;
  X := P[0] + 0.0173205 * Tol; Y := P[1] + 0.0271828 * Tol;
  if (X < Lo[0]) or (X > Hi[0]) or (Y < Lo[1]) or (Y > Hi[1]) or (P[2] > Hi[2]) or (P[2] < Lo[2]) then Exit;
  J := EnsureRange(Floor((X - Lo[0]) / CS[0]), 0, CN[0] - 1) + CN[0] * EnsureRange(Floor((Y - Lo[1]) / CS[1]), 0, CN[1] - 1);
  for I := 0 to Cols[J].Cnt - 1 do
  begin
    T := Cols[J].It[I];
    with Tri[T] do
    begin
      U0 := V[A][0] - X; V0 := V[A][1] - Y;
      U1 := V[B][0] - X; V1 := V[B][1] - Y;
      U2 := V[C][0] - X; V2 := V[C][1] - Y;
      W0 := U1 * V2 - U2 * V1; W1 := U2 * V0 - U0 * V2; W2 := U0 * V1 - U1 * V0;
      if ((W0 < 0) or (W1 < 0) or (W2 < 0)) and ((W0 > 0) or (W1 > 0) or (W2 > 0)) then Continue;
      D := W0 + W1 + W2;
      if D = 0 then Continue;
      Z := (W0 * V[A][2] + W1 * V[B][2] + W2 * V[C][2]) / D;
      if Z > P[2] then Result := not Result;
    end;
  end;
end;

function TSolidQuery.InClosure(const P: TV3): Boolean;
begin
  Result := (SurfaceMask(P) <> 0) or InsideParity(P);
end;

function TSolidQuery.CutParam(const A, B: TV3): Double;
var
  I0, I1: array[0..2] of Integer;
  X, Y, Z, I, J, K, T, Num: Integer;
  Ts: TDbl;
  D, P0, P1, W, E0, E1: TV3;
  DN, U, L, D00, D01, D11, D20, D21, Den, B1, B2, Eps: Double;
begin
  D := Sub(B, A);
  L := Sqrt(Dot(D, D));
  if L <= Tol then Exit(1);
  for K := 0 to 2 do begin P0[K] := Min(A[K], B[K]) - Tol; P1[K] := Max(A[K], B[K]) + Tol; end;
  for K := 0 to 2 do begin I0[K] := BinOf(P0, K); I1[K] := BinOf(P1, K); end;
  Ts := nil;
  SetLength(Ts, 16);
  Ts[0] := 0; Ts[1] := 1; Num := 2;
  for Z := I0[2] to I1[2] do
    for Y := I0[1] to I1[1] do
      for X := I0[0] to I1[0] do
      begin
        J := X + BN[0] * (Y + BN[1] * Z);
        for I := 0 to Bins[J].Cnt - 1 do
        begin
          T := Bins[J].It[I];
          DN := Dot(Nrm[T], D);
          if Abs(DN) < 1e-9 * L then Continue;     { paralelo: quem corta e a face vizinha }
          U := Dot(Nrm[T], Sub(V[Tri[T].A], A)) / DN;
          if (U < -Tol / L) or (U > 1 + Tol / L) then Continue;
          { dentro do triangulo, com folga: o corte pode cair na aresta }
          W := Sub(Lerp(A, B, U), V[Tri[T].A]);
          E0 := Sub(V[Tri[T].B], V[Tri[T].A]); E1 := Sub(V[Tri[T].C], V[Tri[T].A]);
          D00 := Dot(E0, E0); D01 := Dot(E0, E1); D11 := Dot(E1, E1);
          D20 := Dot(W, E0); D21 := Dot(W, E1);
          Den := D00 * D11 - D01 * D01;
          if Den <= 0 then Continue;
          B1 := (D11 * D20 - D01 * D21) / Den;
          B2 := (D00 * D21 - D01 * D20) / Den;
          Eps := 2 * Tol * Sqrt(Max(D00, D11) / Den);
          if (B1 < -Eps) or (B2 < -Eps) or (B1 + B2 > 1 + Eps) then Continue;
          if Num >= Length(Ts) then SetLength(Ts, 2 * Num);
          Ts[Num] := EnsureRange(U, 0, 1);
          Inc(Num);
        end;
      end;
  SortD(Ts, Num);
  for I := 0 to Num - 2 do
  begin
    if (Ts[I + 1] - Ts[I]) * L < 10 * Tol then Continue;
    if not InClosure(Lerp(A, B, 0.5 * (Ts[I] + Ts[I + 1]))) then Exit(Ts[I]);
  end;
  Result := 1;
end;

function TSolidQuery.NearestTri(const P, N: TV3): Integer;
var
  I0, I1: array[0..2] of Integer;
  X, Y, Z, I, J, K, T, Pass: Integer;
  R, Best, D, Sc, L0, L1, L2: Double;
  Q: TV3;
begin
  Result := -1;
  R := Min(BS[0], Min(BS[1], BS[2]));
  for Pass := 0 to 12 do
  begin
    Best := MaxDouble;
    for K := 0 to 2 do
    begin
      Q := P; Q[K] := P[K] - R; I0[K] := BinOf(Q, K);
      Q[K] := P[K] + R; I1[K] := BinOf(Q, K);
    end;
    for Z := I0[2] to I1[2] do
      for Y := I0[1] to I1[1] do
        for X := I0[0] to I1[0] do
        begin
          J := X + BN[0] * (Y + BN[1] * Z);
          for I := 0 to Bins[J].Cnt - 1 do
          begin
            T := Bins[J].It[I];
            ClosestOnTriangle(ToV(P), ToV(V[Tri[T].A]), ToV(V[Tri[T].B]), ToV(V[Tri[T].C]), L0, L1, L2);
            D := 0;
            for K := 0 to 2 do D := D + Sqr(L0 * V[Tri[T].A][K] + L1 * V[Tri[T].B][K] + L2 * V[Tri[T].C][K] - P[K]);
            D := Sqrt(D);
            if D > R then Continue;
            Sc := D + 0.5 * R * (1 - Dot(Nrm[T], N));
            if Sc < Best then begin Best := Sc; Result := T; end;
          end;
        end;
    if Result >= 0 then Exit;
    R := 2 * R;
  end;
end;

{ ---------------- grade ---------------- }

type
  TLines = array of record
    X: Double;
    Rank: Integer;       { 0 = face plana (sempre fica); 1 = canto do desenho; 2 = extremo de curva }
  end;
  TZones = array of record
    X0, X1, H: Double;
  end;

procedure AddLine(var L: TLines; X: Double; Rank: Integer);
begin
  SetLength(L, Length(L) + 1);
  L[High(L)].X := X; L[High(L)].Rank := Rank;
end;

{ divide [Lo, Hi]: passa por todas as linhas de face plana e, onde couber, pelas
  outras; o passo cresce aos poucos a partir das zonas finas }
function BuildAxis(const L: TLines; const Z: TZones; Lo, Hi, H, Tol: Double; out Hard: TIntArray): TDbl;
var
  P: TDbl;
  R: array of Integer;
  I, J, N, K, Rk, M, NS: Integer;
  X, D, S, Acc, Step: Double;
  Cum: TDbl;

  function SizeAt(AX: Double): Double;
  var
    Q: Integer;
    Dist: Double;
  begin
    Result := H;
    for Q := 0 to High(Z) do
    begin
      Dist := Max(0, Max(Z[Q].X0 - AX, AX - Z[Q].X1));
      Result := Min(Result, Z[Q].H + 0.4 * Dist);
    end;
  end;

begin
  P := nil; R := nil; N := 0;
  for Rk := 0 to 2 do
    for I := 0 to High(L) do
    begin
      if L[I].Rank <> Rk then Continue;
      X := L[I].X;
      if (X < Lo - Tol) or (X > Hi + Tol) then Continue;
      D := MaxDouble;
      for J := 0 to N - 1 do D := Min(D, Abs(P[J] - X));
      if (Rk = 0) and (D < 20 * Tol) then Continue;
      if (Rk > 0) and (D < 0.35 * SizeAt(X)) then Continue;
      if N >= Length(P) then begin SetLength(P, Max(16, 2 * N)); SetLength(R, Length(P)); end;
      P[N] := X; R[N] := Rk; Inc(N);
    end;
  { ordena }
  for I := 1 to N - 1 do
  begin
    X := P[I]; Rk := R[I]; J := I - 1;
    while (J >= 0) and (P[J] > X) do begin P[J + 1] := P[J]; R[J + 1] := R[J]; Dec(J); end;
    P[J + 1] := X; R[J + 1] := Rk;
  end;
  Result := nil; Hard := nil; M := 0;
  for I := 0 to N - 1 do
  begin
    SetLength(Result, M + 1); SetLength(Hard, M + 1);
    Result[M] := P[I]; Hard[M] := Ord(R[I] = 0); Inc(M);
    if I = N - 1 then Break;
    { quantos passos cabem: integral de dx / tamanho }
    D := P[I + 1] - P[I];
    NS := EnsureRange(Ceil(D / H * 20), 40, 4000);
    SetLength(Cum, NS + 1);
    Cum[0] := 0;
    for J := 1 to NS do Cum[J] := Cum[J - 1] + D / NS / SizeAt(P[I] + D * (J - 0.5) / NS);
    K := Max(1, Ceil(Cum[NS] - 0.15));
    Step := Cum[NS] / K;
    J := 0;
    for Rk := 1 to K - 1 do
    begin
      Acc := Rk * Step;
      while Cum[J + 1] < Acc do Inc(J);
      S := (J + (Acc - Cum[J]) / (Cum[J + 1] - Cum[J])) / NS;
      SetLength(Result, M + 1); SetLength(Hard, M + 1);
      Result[M] := P[I] + S * D; Hard[M] := 0; Inc(M);
    end;
  end;
end;

{ ---------------- malha ---------------- }

type
  TEdgeRec = record
    Key: Int64;
    Node: Integer;
  end;
  TFaceRec = record
    Key: Int64;
    Hi, Tet, Opp: Integer;
  end;
  TSolidMesher = class
  public
    Q: TSolidQuery;
    S: TSolidShape;
    { base dos eixos da grade, nas coordenadas da peca }
    Ax: array[0..2] of TV3;
    G: array[0..2] of TDbl;
    GH: array[0..2] of TIntArray;
    P: array of TV3;            { nos }
    PN: Integer;
    Tet: array of TTet4;
    TetN: Integer;
    constructor Create(AShape: TSolidShape);
    destructor Destroy; override;
    procedure PickAxes;
    procedure Prepare;
    { Curve < 1: mais elementos so em volta das curvas }
    procedure BuildGrid(H, Curve: Double);
    function Fill(MaxTets: Integer): Boolean;   { False: passou do limite }
    procedure KeepPieces(out Pieces: Integer; out Dropped: Double);
    { mexe nos nos de dentro que tocam elemento achatado }
    procedure Improve;
    procedure Emit(M: TFEMMesh; Part: Integer; const PartName: string; const T: TGeoTransform);
  private
    function AddP(const X: TV3): Integer;
    procedure AddT(A, B, C, D: Integer);
    function BoundaryRecs: Integer;
  private
    FRecs: array of TFaceRec;
  end;

constructor TSolidMesher.Create(AShape: TSolidShape);
begin
  inherited Create;
  S := AShape;
  Q := TSolidQuery.Create;
end;

destructor TSolidMesher.Destroy;
begin
  Q.Free;
  inherited Destroy;
end;

function TSolidMesher.AddP(const X: TV3): Integer;
begin
  if PN >= Length(P) then SetLength(P, Max(1024, 2 * PN));
  P[PN] := X;
  Result := PN;
  Inc(PN);
end;

procedure TSolidMesher.AddT(A, B, C, D: Integer);
var
  M: TV3;
  K: Integer;
  T: Integer;
begin
  if (A = B) or (A = C) or (A = D) or (B = C) or (B = D) or (C = D) then Exit;
  for K := 0 to 2 do M[K] := 0.25 * (P[A][K] + P[B][K] + P[C][K] + P[D][K]);
  if not Q.InClosure(M) then Exit;
  if TetVol(P[A], P[B], P[C], P[D]) < 0 then begin T := A; A := B; B := T; end;
  if TetN >= Length(Tet) then SetLength(Tet, Max(1024, 2 * TetN));
  Tet[TetN][0] := A; Tet[TetN][1] := B; Tet[TetN][2] := C; Tet[TetN][3] := D;
  Inc(TetN);
end;

{ direcoes das faces planas com mais area; empate fica com os eixos da peca }
procedure TSolidMesher.PickAxes;
var
  Dir: array of TV3;
  Area: array of Double;
  I, J, K, N, B1, B2: Integer;
  V, U: TV3;
  A, L, Best: Double;

  function Find(const X: TV3): Integer;
  var
    M: Integer;
  begin
    for M := 0 to N - 1 do if Abs(Dot(Dir[M], X)) > 1 - 1e-9 then Exit(M);
    Result := -1;
  end;

begin
  SetLength(Dir, 3); SetLength(Area, 3); N := 3;
  for I := 0 to 2 do for K := 0 to 2 do Dir[I][K] := Ord(I = K);
  for I := 0 to 2 do Area[I] := 0;
  for I := 0 to High(S.Tris) do
  begin
    V := Cross(Sub(Q.V[S.Tris[I].B], Q.V[S.Tris[I].A]), Sub(Q.V[S.Tris[I].C], Q.V[S.Tris[I].A]));
    L := Sqrt(Dot(V, V));
    if L <= 0 then Continue;
    A := 0.5 * L;
    for K := 0 to 2 do V[K] := V[K] / L;
    J := Find(V);
    if J < 0 then
    begin
      if N >= 400 then Continue;       { muita curva: as faces planas grandes ja entraram }
      SetLength(Dir, N + 1); SetLength(Area, N + 1);
      J := N; Dir[J] := V; Area[J] := 0; Inc(N);
    end;
    Area[J] := Area[J] + A;
  end;
  for I := 0 to 2 do Area[I] := 1.2 * Area[I] + 1e-30;
  B1 := 0;
  for I := 1 to N - 1 do if Area[I] > Area[B1] * (1 + 1e-9) then B1 := I;
  B2 := -1; Best := 0;
  for I := 0 to N - 1 do
    if (Abs(Dot(Dir[I], Dir[B1])) < 1e-7) and (Area[I] > Best * (1 + 1e-9)) then begin Best := Area[I]; B2 := I; end;
  if B2 >= 0 then U := Dir[B2]
  else
  begin
    J := 0;
    for K := 1 to 2 do if Abs(Dir[B1][K]) < Abs(Dir[B1][J]) then J := K;
    U := Cross(Dir[B1], Dir[J]);
    L := Sqrt(Dot(U, U));
    for K := 0 to 2 do U[K] := U[K] / L;
  end;
  Ax[2] := Dir[B1]; Ax[0] := U; Ax[1] := Cross(Ax[2], Ax[0]);
  { peca alinhada: mantem x, y, z na ordem }
  if (B1 < 3) and (B2 >= 0) and (B2 < 3) then
    for I := 0 to 2 do for K := 0 to 2 do Ax[I][K] := Ord(I = K);
end;

{ passa a peca para os eixos escolhidos }
procedure TSolidMesher.Prepare;
var
  I, K, F: Integer;
  X: TV3;
  First: array of Integer;
  Flat: array of Boolean;
begin
  SetLength(Q.V, Length(S.Verts));
  for I := 0 to High(S.Verts) do
  begin
    Q.V[I][0] := S.Verts[I].X; Q.V[I][1] := S.Verts[I].Y; Q.V[I][2] := S.Verts[I].Z;
  end;
  PickAxes;
  for I := 0 to High(Q.V) do
  begin
    X := Q.V[I];
    for K := 0 to 2 do Q.V[I][K] := Dot(X, Ax[K]);
  end;
  SetLength(Q.Tri, Length(S.Tris));
  for I := 0 to High(S.Tris) do Q.Tri[I] := S.Tris[I];
  SetLength(Q.FlatAxis, Length(S.Tris));
  Q.Build;
  { face plana = todos os triangulos dela com a mesma normal: uma faceta de
    cilindro que por acaso fica alinhada nao conta }
  SetLength(First, S.FaceNames.Count + 1); SetLength(Flat, Length(First));
  for I := 0 to High(First) do begin First[I] := -1; Flat[I] := True; end;
  for I := 0 to High(Q.Tri) do
  begin
    F := EnsureRange(Q.Tri[I].Face, 0, High(First));
    if Dot(Q.Nrm[I], Q.Nrm[I]) < 0.5 then Continue;
    if First[F] < 0 then First[F] := I
    else if Abs(Dot(Q.Nrm[I], Q.Nrm[First[F]])) < 1 - 1e-7 then Flat[F] := False;
  end;
  for I := 0 to High(Q.Tri) do
  begin
    Q.FlatAxis[I] := -1;
    if not Flat[EnsureRange(Q.Tri[I].Face, 0, High(First))] then Continue;
    for K := 0 to 2 do if Abs(Q.Nrm[I][K]) > 1 - 1e-10 then Q.FlatAxis[I] := K;
  end;
end;

procedure TSolidMesher.BuildGrid(H, Curve: Double);
var
  Pass: Integer;
  Cov, CovN: array of Double;
  CovX, CovM: array of TV3;
  L: array[0..2] of TLines;
  Z: array[0..2] of TZones;
  I, J, K, F, NF, U, V: Integer;
  FLo, FHi, NLo, NHi: array of TV3;
  Used, Plane: array of Boolean;
  R, X, D: Double;
  Edges: array of record Key: Int64; Tri: Integer; end;
  NE: Integer;
  Dir: TV3;

  procedure SortE(A, B: Integer);
  var
    M, N: Integer;
    PK: Int64;
    PT, T: Integer;
    TK: Int64;
  begin
    while A < B do
    begin
      PK := Edges[(A + B) shr 1].Key; PT := Edges[(A + B) shr 1].Tri; M := A; N := B;
      repeat
        while (Edges[M].Key < PK) or ((Edges[M].Key = PK) and (Edges[M].Tri < PT)) do Inc(M);
        while (PK < Edges[N].Key) or ((PK = Edges[N].Key) and (PT < Edges[N].Tri)) do Dec(N);
        if M <= N then
        begin
          TK := Edges[M].Key; Edges[M].Key := Edges[N].Key; Edges[N].Key := TK;
          T := Edges[M].Tri; Edges[M].Tri := Edges[N].Tri; Edges[N].Tri := T;
          Inc(M); Dec(N);
        end;
      until M > N;
      if N - A < B - M then begin SortE(A, N); A := M; end
      else begin SortE(M, B); B := N; end;
    end;
  end;

begin
  for K := 0 to 2 do
  begin
    L[K] := nil; Z[K] := nil;
    AddLine(L[K], Q.Lo[K], 0);
    AddLine(L[K], Q.Hi[K], 0);
  end;
  NF := S.FaceNames.Count + 1;
  SetLength(FLo, NF); SetLength(FHi, NF); SetLength(NLo, NF); SetLength(NHi, NF);
  SetLength(Used, NF); SetLength(Plane, NF);
  for F := 0 to NF - 1 do begin Used[F] := False; Plane[F] := False; end;
  for I := 0 to High(Q.Tri) do
  begin
    F := EnsureRange(Q.Tri[I].Face, 0, NF - 1);
    if Q.FlatAxis[I] >= 0 then
    begin
      { uma face plana pode ter varios trechos em alturas diferentes }
      K := Q.FlatAxis[I];
      if not Plane[F] or (Abs(FLo[F][K] - Q.V[Q.Tri[I].A][K]) > Q.Tol) then
      begin
        AddLine(L[K], Q.V[Q.Tri[I].A][K], 0);
        FLo[F] := Q.V[Q.Tri[I].A];
      end;
      Plane[F] := True;
      Continue;
    end;
    for J := 0 to 2 do
    begin
      case J of 0: U := Q.Tri[I].A; 1: U := Q.Tri[I].B; else U := Q.Tri[I].C; end;
      if not Used[F] then
      begin
        Used[F] := True;
        FLo[F] := Q.V[U]; FHi[F] := Q.V[U]; NLo[F] := Q.Nrm[I]; NHi[F] := Q.Nrm[I];
      end;
      for K := 0 to 2 do
      begin
        FLo[F][K] := Min(FLo[F][K], Q.V[U][K]); FHi[F][K] := Max(FHi[F][K], Q.V[U][K]);
        NLo[F][K] := Min(NLo[F][K], Q.Nrm[I][K]); NHi[F][K] := Max(NHi[F][K], Q.Nrm[I][K]);
      end;
    end;
  end;
  { normal que diminui quando a posicao cresce = superficie concava }
  SetLength(Cov, NF); SetLength(CovN, NF); SetLength(CovX, NF); SetLength(CovM, NF);
  for F := 0 to NF - 1 do begin Cov[F] := 0; CovN[F] := 0; for K := 0 to 2 do begin CovX[F][K] := 0; CovM[F][K] := 0; end; end;
  for Pass := 0 to 1 do
    for I := 0 to High(Q.Tri) do
    begin
      F := EnsureRange(Q.Tri[I].Face, 0, NF - 1);
      if not Used[F] or Plane[F] then Continue;
      if Pass = 0 then CovN[F] := CovN[F] + 1;
      for K := 0 to 2 do
      begin
        X := (Q.V[Q.Tri[I].A][K] + Q.V[Q.Tri[I].B][K] + Q.V[Q.Tri[I].C][K]) / 3;
        if Pass = 0 then begin CovX[F][K] := CovX[F][K] + X; CovM[F][K] := CovM[F][K] + Q.Nrm[I][K]; end
        else Cov[F] := Cov[F] + (X - CovX[F][K] / CovN[F]) * (Q.Nrm[I][K] - CovM[F][K] / CovN[F]);
      end;
    end;
  { curva: raio = extensao / variacao da normal (cilindro inteiro: 2R / 2) }
  for F := 0 to NF - 1 do
    if Used[F] and not Plane[F] then
      for K := 0 to 2 do
        if NHi[F][K] - NLo[F][K] > 0.2 then
        begin
          R := (FHi[F][K] - FLo[F][K]) / (NHi[F][K] - NLo[F][K]);
          D := 0.6 * Sqrt(H * R);
          { furo ou canto interno: a tensao se concentra ali, entao umas 8
            divisoes por quarto de volta }
          if Cov[F] < 0 then D := Min(D, 0.2 * R);
          D := Curve * EnsureRange(D, 0.2 * H, H);
          SetLength(Z[K], Length(Z[K]) + 1);
          Z[K][High(Z[K])].X0 := FLo[F][K]; Z[K][High(Z[K])].X1 := FHi[F][K]; Z[K][High(Z[K])].H := D;
          if R > 0.15 * H then
          begin
            AddLine(L[K], FLo[F][K], 2);
            AddLine(L[K], FHi[F][K], 2);
            if NHi[F][K] - NLo[F][K] > 1.7 then AddLine(L[K], 0.5 * (FLo[F][K] + FHi[F][K]), 2);
          end;
        end;
  { quinas paralelas a um eixo (perfil extrudado): uma linha da grade em cada }
  SetLength(Edges, 3 * Length(Q.Tri));
  NE := 0;
  for I := 0 to High(Q.Tri) do
    for J := 0 to 2 do
    begin
      case J of
        0: begin U := Q.Tri[I].A; V := Q.Tri[I].B; end;
        1: begin U := Q.Tri[I].B; V := Q.Tri[I].C; end;
        else begin U := Q.Tri[I].C; V := Q.Tri[I].A; end;
      end;
      if U > V then begin K := U; U := V; V := K; end;
      Edges[NE].Key := Int64(U) shl 32 or V; Edges[NE].Tri := I;
      Inc(NE);
    end;
  if NE > 1 then SortE(0, NE - 1);
  I := 0;
  while I < NE - 1 do
  begin
    if Edges[I].Key <> Edges[I + 1].Key then begin Inc(I); Continue; end;
    if Dot(Q.Nrm[Edges[I].Tri], Q.Nrm[Edges[I + 1].Tri]) < 0.87 then
    begin
      U := Edges[I].Key shr 32; V := Edges[I].Key and $FFFFFFFF;
      Dir := Sub(Q.V[V], Q.V[U]);
      X := Sqrt(Dot(Dir, Dir));
      for K := 0 to 2 do
        if Abs(Dir[K]) > (1 - 1e-9) * X then
          for J := 0 to 2 do if J <> K then AddLine(L[J], Q.V[U][J], 1);
    end;
    Inc(I, 2);
  end;
  for K := 0 to 2 do G[K] := BuildAxis(L[K], Z[K], Q.Lo[K], Q.Hi[K], H, Q.Tol, GH[K]);
end;

function TSolidMesher.Fill(MaxTets: Integer): Boolean;
const
  { 6 tetraedros em volta da diagonal 0-7 (bit 0 = x, 1 = y, 2 = z) }
  KUHN: array[0..5, 0..3] of Integer = ((0, 1, 3, 7), (0, 1, 5, 7), (0, 2, 3, 7), (0, 2, 6, 7), (0, 4, 5, 7), (0, 4, 6, 7));
  EDG: array[0..5, 0..1] of Integer = ((0, 1), (0, 2), (0, 3), (1, 2), (1, 3), (2, 3));
  ROT: array[0..5, 0..5] of Integer = ((0, 1, 2, 3, 4, 5), (1, 2, 0, 4, 5, 3), (2, 0, 1, 5, 3, 4),
    (3, 5, 4, 0, 2, 1), (4, 3, 5, 1, 0, 2), (5, 4, 3, 2, 1, 0));
  SNAP = 0.35;
var
  NX, NY, NZ, NG, I, J, K, A, B, C, E, N, NIn, T, W, Pass: Integer;
  Mask: array of Byte;           { SurfaceMask do no }
  Ins: array of Boolean;
  X: TV3;
  Raw: array of TTet4;           { tetraedros da grade que tocam a peca }
  RawN: Integer;
  Cor: array[0..7] of Integer;
  InsN: Integer;
  { vizinhanca dos nos perto do contorno }
  Start, Adj: TIntArray;
  Con: Byte;
  Best, U, L2, VNew, VOld: Double;
  BestP, OldP, D: TV3;
  Ok: Boolean;
  Tried: array of Integer;
  EC: array of TEdgeRec;         { cortes: tabela de espalhamento }
  ECMask: Integer;
  Vtx: array[0..5] of Integer;
  R: array[0..5] of Integer;
  II, OO: array[0..3] of Integer;

  function Id(IX, IY, IZ: Integer): Integer;
  begin
    Result := IX + NX * (IY + NY * IZ);
  end;

  function OnPlaneAxis(Node, Axis: Integer): Integer;
  begin
    case Axis of
      0: Result := Node mod NX;
      1: Result := (Node div NX) mod NY;
      else Result := Node div (NX * NY);
    end;
  end;

  function CutNode(NA, NB: Integer): Integer;     { NA dentro, NB fora }
  var
    Key: Int64;
    H: Integer;
    TT: Double;
    I2: Integer;
    Old: array of TEdgeRec;
  begin
    Key := Int64(NA) shl 32 or NB;
    H := Integer((UInt64(Key) * UInt64($9E3779B97F4A7C15)) shr 40) and ECMask;
    while EC[H].Node >= 0 do
    begin
      if EC[H].Key = Key then Exit(EC[H].Node);
      H := (H + 1) and ECMask;
    end;
    TT := Q.CutParam(P[NA], P[NB]);
    if TT < 1e-6 then Result := NA
    else Result := AddP(Lerp(P[NA], P[NB], TT));
    EC[H].Key := Key; EC[H].Node := Result;
  end;

  procedure Prism;
  var
    M, Q2: Integer;
  begin
    M := 0;
    for Q2 := 1 to 5 do if Vtx[Q2] < Vtx[M] then M := Q2;
    for Q2 := 0 to 5 do R[Q2] := Vtx[ROT[M][Q2]];
    if Min(R[1], R[5]) < Min(R[2], R[4]) then
    begin
      AddT(R[0], R[1], R[2], R[5]); AddT(R[0], R[1], R[5], R[4]);
    end
    else
    begin
      AddT(R[0], R[1], R[2], R[4]); AddT(R[0], R[4], R[2], R[5]);
    end;
    AddT(R[0], R[4], R[5], R[3]);
  end;

begin
  Result := False;
  PN := 0; TetN := 0;
  NX := Length(G[0]); NY := Length(G[1]); NZ := Length(G[2]);
  if Int64(NX) * NY * NZ > 3000000 then Exit;
  NG := NX * NY * NZ;
  SetLength(Mask, NG); SetLength(Ins, NG); SetLength(P, NG + 1024);
  InsN := 0;
  for K := 0 to NZ - 1 do
    for J := 0 to NY - 1 do
      for I := 0 to NX - 1 do
      begin
        X[0] := G[0][I]; X[1] := G[1][J]; X[2] := G[2][K];
        N := AddP(X);
        Mask[N] := Q.SurfaceMask(X);
        Ins[N] := (Mask[N] <> 0) or Q.InsideParity(X);
        if Ins[N] then Inc(InsN);
      end;
  if Int64(InsN) * 5 > Int64(MaxTets) * 2 then Exit;
  { celulas com algum no dentro }
  RawN := 0;
  SetLength(Raw, 1024);
  for K := 0 to NZ - 2 do
    for J := 0 to NY - 2 do
      for I := 0 to NX - 2 do
      begin
        { espelhada nas celulas impares: vizinhas concordam na diagonal e a malha fica simetrica }
        Ok := False;
        for C := 0 to 7 do
        begin
          A := (C and 1) xor (I and 1); B := ((C shr 1) and 1) xor (J and 1); W := ((C shr 2) and 1) xor (K and 1);
          Cor[C] := Id(I + A, J + B, K + W);
          Ok := Ok or Ins[Cor[C]];
        end;
        if not Ok then Continue;
        for T := 0 to 5 do
        begin
          if RawN >= Length(Raw) then SetLength(Raw, 2 * RawN);
          for C := 0 to 3 do Raw[RawN][C] := Cor[KUHN[T][C]];
          Inc(RawN);
        end;
      end;
  { tetraedros de cada no }
  SetLength(Start, NG + 1);
  for I := 0 to NG do Start[I] := 0;
  for T := 0 to RawN - 1 do for C := 0 to 3 do Inc(Start[Raw[T][C] + 1]);
  for I := 1 to NG do Start[I] := Start[I] + Start[I - 1];
  SetLength(Adj, 4 * RawN);
  SetLength(Tried, NG);
  for I := 0 to NG - 1 do Tried[I] := Start[I];
  for T := 0 to RawN - 1 do for C := 0 to 3 do begin Adj[Tried[Raw[T][C]]] := T; Inc(Tried[Raw[T][C]]); end;
  { encosta na superficie os nos quase nela, sem sair das faces planas }
  for I := 0 to NG - 1 do Tried[I] := -1;
  for Pass := 1 to 2 do for N := 0 to NG - 1 do
  begin
    if Start[N + 1] = Start[N] then Continue;
    if (Mask[N] and 8) <> 0 then Continue;       { ja esta numa curva ou plano inclinado }
    Con := Mask[N] and 7;
    Best := MaxDouble;
    for E := Start[N] to Start[N + 1] - 1 do
      for C := 0 to 3 do
      begin
        B := Raw[Adj[E]][C];
        if B = N then Continue;
        for K := 0 to 2 do
          if ((Mask[B] and (1 shl K)) <> 0) and (GH[K][OnPlaneAxis(N, K)] = 1) and (OnPlaneAxis(B, K) = OnPlaneAxis(N, K)) then
            Con := Con or (1 shl K);
      end;
    if Con = 7 then Continue;
    for E := Start[N] to Start[N + 1] - 1 do
      for C := 0 to 3 do
      begin
        B := Raw[Adj[E]][C];
        if (B = N) or (Tried[B] = N + Pass * NG) then Continue;
        Tried[B] := N + Pass * NG;
        if Ins[B] = Ins[N] then Continue;
        D := Sub(P[B], P[N]);
        Ok := True;
        for K := 0 to 2 do if ((Con and (1 shl K)) <> 0) and (Abs(D[K]) > Q.Tol) then Ok := False;
        if not Ok then Continue;
        if Ins[N] then U := Q.CutParam(P[N], P[B]) else U := 1 - Q.CutParam(P[B], P[N]);
        L2 := U * Sqrt(Dot(D, D));
        if (U > SNAP) or (U < 1e-6) then Continue;
        if L2 < Best then begin Best := L2; BestP := Lerp(P[N], P[B], U); end;
      end;
    if Best = MaxDouble then Continue;
    { so se nenhum tetraedro em volta ficar achatado }
    OldP := P[N];
    Ok := True;
    for E := Start[N] to Start[N + 1] - 1 do
    begin
      T := Adj[E];
      P[N] := OldP;
      VOld := TetVol(P[Raw[T][0]], P[Raw[T][1]], P[Raw[T][2]], P[Raw[T][3]]);
      P[N] := BestP;
      VNew := TetVol(P[Raw[T][0]], P[Raw[T][1]], P[Raw[T][2]], P[Raw[T][3]]);
      if VNew / VOld < 0.25 then begin Ok := False; Break; end;
    end;
    if Ok then
    begin
      P[N] := BestP; Ins[N] := True;
      Mask[N] := Q.SurfaceMask(BestP);
    end
    else P[N] := OldP;
  end;
  { recorta }
  ECMask := 1023;
  while ECMask < 6 * RawN do ECMask := 2 * ECMask + 1;
  SetLength(EC, ECMask + 1);
  for I := 0 to ECMask do EC[I].Node := -1;
  for T := 0 to RawN - 1 do
  begin
    NIn := 0; N := 0;
    for C := 0 to 3 do
      if Ins[Raw[T][C]] then begin II[NIn] := Raw[T][C]; Inc(NIn); end
      else begin OO[N] := Raw[T][C]; Inc(N); end;
    case NIn of
      1: AddT(II[0], CutNode(II[0], OO[0]), CutNode(II[0], OO[1]), CutNode(II[0], OO[2]));
      2:
        begin
          Vtx[0] := II[0]; Vtx[1] := CutNode(II[0], OO[0]); Vtx[2] := CutNode(II[0], OO[1]);
          Vtx[3] := II[1]; Vtx[4] := CutNode(II[1], OO[0]); Vtx[5] := CutNode(II[1], OO[1]);
          Prism;
        end;
      3:
        begin
          for C := 0 to 2 do begin Vtx[C] := II[C]; Vtx[C + 3] := CutNode(II[C], OO[0]); end;
          Prism;
        end;
      4: AddT(II[0], II[1], II[2], II[3]);
    end;
    if TetN > MaxTets then Exit;
  end;
  Result := True;
end;

{ triangulos que aparecem uma vez so, em FRecs[0..Result-1] }
function TSolidMesher.BoundaryRecs: Integer;
const
  LOC: array[0..3, 0..2] of Integer = ((1, 2, 3), (0, 2, 3), (0, 1, 3), (0, 1, 2));
var
  N, T, K, A, B, C, X: Integer;

  function Less(const U, V: TFaceRec): Boolean; inline;
  begin
    Result := (U.Key < V.Key) or ((U.Key = V.Key) and (U.Hi < V.Hi));
  end;

  procedure SortR(L, R: Integer);
  var
    I, J: Integer;
    Pv, S1: TFaceRec;
  begin
    while L < R do
    begin
      Pv := FRecs[(L + R) shr 1]; I := L; J := R;
      repeat
        while Less(FRecs[I], Pv) do Inc(I);
        while Less(Pv, FRecs[J]) do Dec(J);
        if I <= J then
        begin
          S1 := FRecs[I]; FRecs[I] := FRecs[J]; FRecs[J] := S1;
          Inc(I); Dec(J);
        end;
      until I > J;
      if J - L < R - I then begin SortR(L, J); L := I; end
      else begin SortR(I, R); R := J; end;
    end;
  end;

begin
  SetLength(FRecs, 4 * TetN);
  N := 0;
  for T := 0 to TetN - 1 do
    for K := 0 to 3 do
    begin
      A := Tet[T][LOC[K][0]]; B := Tet[T][LOC[K][1]]; C := Tet[T][LOC[K][2]];
      if A > B then begin X := A; A := B; B := X; end;
      if B > C then begin X := B; B := C; C := X; end;
      if A > B then begin X := A; A := B; B := X; end;
      FRecs[N].Key := Int64(A) shl 32 or B; FRecs[N].Hi := C; FRecs[N].Tet := T; FRecs[N].Opp := K;
      Inc(N);
    end;
  if N > 1 then SortR(0, N - 1);
  Result := N;
end;

{ um pedaco preso so por um ponto ou uma aresta, ou solto, deixa o calculo sem
  solucao: fica o que esta ligado por face e tem volume que conte }
procedure TSolidMesher.KeepPieces(out Pieces: Integer; out Dropped: Double);
var
  N, I, A, B, M: Integer;
  Up: TIntArray;
  Vol: TDbl;
  Total, V, Big: Double;

  function Root(X: Integer): Integer;
  begin
    while Up[X] <> X do begin Up[X] := Up[Up[X]]; X := Up[X]; end;
    Result := X;
  end;

begin
  Pieces := 0; Dropped := 0;
  if TetN = 0 then Exit;
  N := BoundaryRecs;
  SetLength(Up, TetN); SetLength(Vol, TetN);
  for I := 0 to TetN - 1 do begin Up[I] := I; Vol[I] := 0; end;
  for I := 0 to N - 2 do
    if (FRecs[I].Key = FRecs[I + 1].Key) and (FRecs[I].Hi = FRecs[I + 1].Hi) then
    begin
      A := Root(FRecs[I].Tet); B := Root(FRecs[I + 1].Tet);
      if A <> B then Up[A] := B;
    end;
  Total := 0;
  for I := 0 to TetN - 1 do
  begin
    V := TetVol(P[Tet[I][0]], P[Tet[I][1]], P[Tet[I][2]], P[Tet[I][3]]);
    A := Root(I);
    Vol[A] := Vol[A] + V;
    Total := Total + V;
  end;
  Big := 0;
  for I := 0 to TetN - 1 do Big := Max(Big, Vol[I]);
  for I := 0 to TetN - 1 do
    if (Up[I] = I) and (Vol[I] >= 0.02 * Big) then Inc(Pieces);
  M := 0;
  for I := 0 to TetN - 1 do
    if Vol[Root(I)] >= 0.02 * Big then
    begin
      Tet[M] := Tet[I];
      Inc(M);
    end
    else Dropped := Dropped + TetVol(P[Tet[I][0]], P[Tet[I][1]], P[Tet[I][2]], P[Tet[I][3]]);
  TetN := M;
end;

function TetShape(const A, B, C, D: TV3): Double;
var
  V, L: Double;

  function L2(const X, Y: TV3): Double; inline;
  begin
    Result := Sqr(X[0] - Y[0]) + Sqr(X[1] - Y[1]) + Sqr(X[2] - Y[2]);
  end;

begin
  V := TetVol(A, B, C, D);
  L := L2(A, B) + L2(A, C) + L2(A, D) + L2(B, C) + L2(B, D) + L2(C, D);
  if (V <= 0) or (L <= 0) then Result := V else Result := 12 * Power(3 * V, 2 / 3) / L;
end;

procedure TSolidMesher.Improve;
const
  BAD = 0.25;
var
  Start, Adj, Pos_: TIntArray;
  Surf: array of Boolean;
  I, J, N, E, T, K, Pass, Tr: Integer;
  Old, Best, C, X: TV3;
  Q0, Q1, Qt, Step: Double;
  Cnt: Integer;

  function StarShape(Nd: Integer): Double;
  var
    M: Integer;
  begin
    Result := 1;
    for M := Start[Nd] to Start[Nd + 1] - 1 do
      Result := Min(Result, TetShape(P[Tet[Adj[M]][0]], P[Tet[Adj[M]][1]], P[Tet[Adj[M]][2]], P[Tet[Adj[M]][3]]));
  end;

begin
  if TetN = 0 then Exit;
  SetLength(Surf, PN);
  for I := 0 to PN - 1 do Surf[I] := False;
  N := BoundaryRecs;
  I := 0;
  while I < N do
  begin
    J := I + 1;
    while (J < N) and (FRecs[J].Key = FRecs[I].Key) and (FRecs[J].Hi = FRecs[I].Hi) do Inc(J);
    if J = I + 1 then
      for K := 0 to 3 do if K <> FRecs[I].Opp then Surf[Tet[FRecs[I].Tet][K]] := True;
    I := J;
  end;
  SetLength(Start, PN + 1);
  for I := 0 to PN do Start[I] := 0;
  for T := 0 to TetN - 1 do for K := 0 to 3 do Inc(Start[Tet[T][K] + 1]);
  for I := 1 to PN do Start[I] := Start[I] + Start[I - 1];
  SetLength(Adj, 4 * TetN);
  Pos_ := Copy(Start);
  for T := 0 to TetN - 1 do for K := 0 to 3 do begin Adj[Pos_[Tet[T][K]]] := T; Inc(Pos_[Tet[T][K]]); end;
  for Pass := 1 to 4 do
    for I := 0 to PN - 1 do
    begin
      if (Surf[I] and (Pass < 3)) or (Start[I + 1] = Start[I]) then Continue;
      Q0 := StarShape(I);
      if Q0 >= BAD then Continue;
      if Surf[I] then
      begin
        { no do contorno so sai do lugar, e o minimo, para desfazer um
          tetraedro virado ou chato deixado pelo encaixe na superficie }
        if Q0 > 0.03 then Continue;
        Old := P[I]; Best := Old; Q1 := Q0;
        Step := 0;
        for J := 0 to 2 do Step := Step + Abs(P[Tet[Adj[Start[I]]][0]][J] - P[Tet[Adj[Start[I]]][1]][J]);
        Step := 0.01 * Step;
        for Tr := 1 to 5 do
        begin
          for J := 0 to 26 do
          begin
            P[I] := Old;
            P[I][0] := Old[0] + (J mod 3 - 1) * Step;
            P[I][1] := Old[1] + (J div 3 mod 3 - 1) * Step;
            P[I][2] := Old[2] + (J div 9 - 1) * Step;
            Qt := StarShape(I);
            if Qt > Q1 then begin Q1 := Qt; Best := P[I]; end;
          end;
          if Q1 > 0.03 then Break;
          Step := 2 * Step;
        end;
        P[I] := Best;
        Continue;
      end;
      Old := P[I]; Best := Old; Q1 := Q0;
      { meio dos vizinhos, e depois passos menores em cada direcao }
      C[0] := 0; C[1] := 0; C[2] := 0; Cnt := 0;
      for E := Start[I] to Start[I + 1] - 1 do
        for K := 0 to 3 do
          if Tet[Adj[E]][K] <> I then
          begin
            for J := 0 to 2 do C[J] := C[J] + P[Tet[Adj[E]][K]][J];
            Inc(Cnt);
          end;
      for J := 0 to 2 do C[J] := C[J] / Cnt;
      Step := 0;
      for J := 0 to 2 do Step := Step + Abs(P[Tet[Adj[Start[I]]][0]][J] - P[Tet[Adj[Start[I]]][1]][J]);
      for Tr := 1 to 3 do
      begin
        P[I] := Lerp(Old, C, Tr / 3);
        Qt := StarShape(I);
        if Qt > Q1 then begin Q1 := Qt; Best := P[I]; end;
      end;
      Step := 0.25 * Step;
      for Tr := 1 to 5 do
      begin
        X := Best;
        for J := 0 to 5 do
        begin
          P[I] := X;
          P[I][J shr 1] := X[J shr 1] + (2 * (J and 1) - 1) * Step;
          Qt := StarShape(I);
          if Qt > Q1 then begin Q1 := Qt; Best := P[I]; end;
        end;
        Step := 0.5 * Step;
      end;
      P[I] := Best;
    end;
end;

procedure TSolidMesher.Emit(M: TFEMMesh; Part: Integer; const PartName: string; const T: TGeoTransform);
const
  LOC: array[0..3, 0..2] of Integer = ((1, 2, 3), (0, 2, 3), (0, 1, 3), (0, 1, 2));
var
  Map, FaceTag: TIntArray;
  I, J, K, N, A, B, C, F: Integer;
  X, Nr, Mid: TV3;
  L: Double;
begin
  SetLength(Map, PN);
  for I := 0 to PN - 1 do Map[I] := -1;
  M.BeginBody(Part);
  for I := 0 to TetN - 1 do
  begin
    for J := 0 to 3 do
      if Map[Tet[I][J]] < 0 then
      begin
        X[0] := 0; X[1] := 0; X[2] := 0;
        for K := 0 to 2 do
          for A := 0 to 2 do X[A] := X[A] + P[Tet[I][J]][K] * Ax[K][A];
        Map[Tet[I][J]] := M.AddNode(ApplyTransform(T, ToV(X)));
      end;
    M.AddTet(Map[Tet[I][0]], Map[Tet[I][1]], Map[Tet[I][2]], Map[Tet[I][3]], Part);
  end;
  { todas as faces do desenho entram na lista, na ordem dele }
  SetLength(FaceTag, S.FaceNames.Count);
  for I := 0 to High(FaceTag) do FaceTag[I] := M.FaceTagId(PartName + '/' + S.FaceNames[I]);
  N := BoundaryRecs;
  I := 0;
  while I < N do
  begin
    J := I + 1;
    while (J < N) and (FRecs[J].Key = FRecs[I].Key) and (FRecs[J].Hi = FRecs[I].Hi) do Inc(J);
    if J = I + 1 then
    begin
      K := FRecs[I].Tet;
      A := Tet[K][LOC[FRecs[I].Opp][0]]; B := Tet[K][LOC[FRecs[I].Opp][1]]; C := Tet[K][LOC[FRecs[I].Opp][2]];
      Nr := Cross(Sub(P[B], P[A]), Sub(P[C], P[A]));
      L := Sqrt(Dot(Nr, Nr));
      if L > 0 then for F := 0 to 2 do Nr[F] := Nr[F] / L;
      if Dot(Nr, Sub(P[Tet[K][FRecs[I].Opp]], P[A])) > 0 then for F := 0 to 2 do Nr[F] := -Nr[F];
      for F := 0 to 2 do Mid[F] := (P[A][F] + P[B][F] + P[C][F]) / 3;
      F := Q.NearestTri(Mid, Nr);
      if F >= 0 then
        M.TagTri(Map[A], Map[B], Map[C], FaceTag[EnsureRange(Q.Tri[F].Face, 0, High(FaceTag))]);
    end;
    I := J;
  end;
end;

function MeshSolid(M: TFEMMesh; Part: Integer; const PartName: string; S: TSolidShape;
  const T: TGeoTransform; H: Double; out Info: TSolidMeshInfo; VolTol: Double; MaxTets: Integer): Boolean;
var
  W, Best: TSolidMesher;
  I, Tries: Integer;
  V, Err, Prev, BestErr, Curve: Double;
  Cur: TSolidMeshInfo;
  TooBig: Boolean;
begin
  Result := False;
  Info := Default(TSolidMeshInfo);
  Info.H := H;
  if (S = nil) or not (H > 0) or (S.FaceNames.Count = 0) or not S.IsClosed then
  begin
    Info.Message := 'superfície aberta';
    Exit;
  end;
  Cur := Info;
  Cur.ShapeVolume := Abs(S.Volume);
  Info := Cur;
  Best := nil; BestErr := MaxDouble;
  Err := MaxDouble; Curve := 1;
  TooBig := False;
  try
    for Tries := 0 to 40 do
    begin
      W := TSolidMesher.Create(S);
      try
        W.Prepare;
        W.BuildGrid(Cur.H, Curve);
        if not W.Fill(MaxTets) then
        begin
          { grande demais: cresce, a nao ser que ja haja uma que serve }
          if Best <> nil then Break;
          TooBig := True;
          Cur.H := 1.2 * Cur.H;
          Continue;
        end;
        W.KeepPieces(Cur.Pieces, Cur.DroppedVolume);
        V := 0;
        for I := 0 to W.TetN - 1 do
          V := V + TetVol(W.P[W.Tet[I][0]], W.P[W.Tet[I][1]], W.P[W.Tet[I][2]], W.P[W.Tet[I][3]]);
        Prev := Err;
        Err := Abs(V / Max(Cur.ShapeVolume, 1e-300) - 1);
        if (W.TetN > 0) and (Err < BestErr) then
        begin
          BestErr := Err;
          Cur.MeshVolume := V;
          Info := Cur;
          FreeAndNil(Best);
          Best := W; W := nil;
        end;
        { curva mal acompanhada: refina so ela; se nao resolve (parede fina e
          inclinada), diminui todos os elementos }
        if (BestErr <= VolTol) or TooBig or (Cur.H < 0.12 * H) then Break;
        if (Curve > 0.5) and ((Curve = 1) or (Err < 0.8 * Prev)) then Curve := 0.7 * Curve
        else Cur.H := 0.75 * Cur.H;
      finally
        W.Free;
      end;
    end;
    if Best = nil then
    begin
      Info.Message := 'peça fina demais para o tamanho dos elementos';
      Exit;
    end;
    Info.Coarsened := Info.H > H * 1.0001;
    Best.Improve;
    Info.MeshVolume := 0;
    for I := 0 to Best.TetN - 1 do
      Info.MeshVolume := Info.MeshVolume + TetVol(Best.P[Best.Tet[I][0]], Best.P[Best.Tet[I][1]], Best.P[Best.Tet[I][2]], Best.P[Best.Tet[I][3]]);
    Best.Emit(M, Part, PartName, T);
    Info.Ok := True;
    Result := True;
  finally
    Best.Free;
  end;
end;

end.
