unit multiphysics_sparse;

{ Algebra esparsa do FEM.

  TCSRMatrix: matriz simetrica guardada inteira em CSR (linhas com colunas
  ordenadas), padrao montado pela conectividade da malha com BlockSize graus
  de liberdade por no (3 = elastico, 1 = termico).

  Solvers:
  - SolvePCG: gradiente conjugado com precondicionador Jacobi;
  - TSparseCholesky: direto multifrontal, o mais usado (ver a classe);
  - TSkylineCholesky: Cholesky em perfil (envelope) apos reordenacao RCM dos
    nos; fatora uma vez e resolve muitas vezes (modal). Usado quando o
    envelope cabe na memoria (EnvelopeSize). }

{$mode objfpc}{$H+}
{ laços numericos pesados: otimiza mesmo quando o projeto compila com -O1 }
{$OPTIMIZATION LEVEL3}

interface

uses
  SysUtils, Math, multiphysics_vector, multiphysics_mesh;

type
  TDoubleArray = array of Double;
  TIntGroups = array of TIntArray;

  TCSRMatrix = class
  public
    N: Integer;
    RowPtr: array of Integer;
    Col: array of Integer;
    Val: TDoubleArray;
    { padrao pela malha: nos que dividem um elemento ficam acoplados }
    { Groups: conjuntos extras de nos totalmente acoplados (amarracoes) }
    procedure BuildFromMesh(M: TFEMMesh; BlockSize: Integer); overload;
    procedure BuildFromMesh(M: TFEMMesh; BlockSize: Integer; const Groups: TIntGroups); overload;
    procedure CopyPatternFrom(Src: TCSRMatrix);
    procedure Zero;
    function Find(I, J: Integer): Integer;   { -1 se fora do padrao }
    procedure Add(I, J: Integer; V: Double); inline;
    function Get(I, J: Integer): Double;
    procedure MulVec(const X: TDoubleArray; var Y: TDoubleArray);
    function Diagonal: TDoubleArray;
    { Dirichlet simetrico: linha e coluna zeradas, diagonal 1, RHS ajustado.
      Fixed[i] = True fixa o grau i no valor Values[i]. }
    procedure ApplyDirichlet(const Fixed: array of Boolean; const Values: TDoubleArray;
      var RHS: TDoubleArray);
    { zera linha e coluna dos graus fixos (usada na massa do modal) }
    procedure ZeroFixed(const Fixed: array of Boolean);
    function NonZeros: Integer;
  end;

  TSolveInfo = record
    Iterations: Integer;
    Residual: Double;
    Converged: Boolean;
    Method: string;
  end;

  { Cholesky esparso com ordenacao por disseccao aninhada geometrica dos nos
    (bissecao pela mediana do eixo mais longo; separadores por ultimo): muito
    menos preenchimento que o perfil em pecas 3D compactas.
    A parte numerica e multifrontal: colunas com o mesmo padrao formam um
    supernode, e a conta e feita em blocos densos que cabem no cache. }
  TSparseCholesky = class
  private
    FN: Integer;
    FPerm, FInv: TIntArray;          { FPerm[novo] = antigo }
    { supernode S: colunas FSn[S] .. FSn[S+1]-1; as linhas (as proprias colunas
      primeiro) em FRows a partir de FRowPtr[S]; valores por linha em FLx }
    FSn: TIntArray;
    FRows: TIntArray;
    FRowPtr, FValPtr: array of Int64;
    FLx: TDoubleArray;
    FError: string;
    FNnzL: Int64;
    FTooBig: Boolean;
    FBlock: Integer;
    FFlops: Double;
    FCp, FCi, FParent, FCnt: TIntArray;
    FCx: TDoubleArray;
    procedure BuildUpper(A: TCSRMatrix);
    function PostOrder: Boolean;
    procedure Supernodes;
  public
    MaxNonZeros: Int64;              { limite de memoria do fator (0 = sem limite) }
    { simbolico: ordem, arvore e contagem por coluna; Flops estima o custo }
    function Analyze(A: TCSRMatrix; BlockSize: Integer; const Coords: array of TVector3): Boolean;
    function Numeric: Boolean;
    { Coords: coordenadas dos nos (BlockSize graus por no) }
    function Factor(A: TCSRMatrix; BlockSize: Integer; const Coords: array of TVector3): Boolean;
    property Flops: Double read FFlops;
    procedure Solve(const B: TDoubleArray; var X: TDoubleArray);
    property LastError: string read FError;
    property NonZerosL: Int64 read FNnzL;
    property TooBig: Boolean read FTooBig;
  end;

  TSkylineCholesky = class
  private
    FN: Integer;
    FPerm, FInv: array of Integer;   { FPerm[novo] = antigo }
    FFirst: array of Integer;        { primeira coluna da linha (permutada) }
    FStart: array of Int64;          { inicio da linha no vetor FL }
    FL: TDoubleArray;
    FError: string;
  public
    { tamanho do envelope (numero de valores) para a matriz reordenada }
    class function EnvelopeSize(A: TCSRMatrix; BlockSize: Integer): Int64;
    { custo estimado da fatoracao (soma dos quadrados das linhas do perfil) }
    class function ProfileFlops(A: TCSRMatrix; BlockSize: Integer): Double;
    function Factor(A: TCSRMatrix; BlockSize: Integer): Boolean;
    procedure Solve(const B: TDoubleArray; var X: TDoubleArray);
    property LastError: string read FError;
  end;

type
  { Cholesky direto: escolhe a ordem de menor custo (perfil com RCM ou
    esparso com disseccao aninhada) pelo calculo simbolico das duas }
  TDirectCholesky = class
  private
    FSky: TSkylineCholesky;
    FSp: TSparseCholesky;
    FUseSparse, FTooBig: Boolean;
    FError, FMethod: string;
  public
    MaxNonZeros: Int64;
    MaxFlops: Double;         { acima disso o direto nao compensa (0 = sem limite) }
    Flops: Double;            { custo estimado da ordem escolhida }
    destructor Destroy; override;
    function Factor(A: TCSRMatrix; BlockSize: Integer; const Coords: array of TVector3): Boolean;
    procedure Solve(const B: TDoubleArray; var X: TDoubleArray);
    property LastError: string read FError;
    property TooBig: Boolean read FTooBig;
    property Method: string read FMethod;
  end;

function SolvePCG(A: TCSRMatrix; const B: TDoubleArray; var X: TDoubleArray;
  Tol: Double; MaxIter: Integer): TSolveInfo;
{ cancelamento cooperativo (resolucao em segundo plano): os laços longos
  chamam CheckCancel, que levanta EAbort quando FEMCancelRequested = True }
procedure CheckCancel;
function Dot(const A, B: TDoubleArray): Double;
{ ordem RCM dos nos (Cuthill-McKee reverso) pelo padrao em blocos }
function RCMOrder(A: TCSRMatrix; BlockSize: Integer): TIntArray;
{ ordem dos nos por disseccao aninhada geometrica }
function NestedDissectionOrder(A: TCSRMatrix; BlockSize: Integer; const Coords: array of TVector3): TIntArray;

var
  FEMCancelRequested: Boolean = False;

implementation

{$IFDEF CPUX86_64}
uses
  cpu;
{$ENDIF}

procedure CheckCancel;
begin
  if FEMCancelRequested then raise EAbort.Create('Cálculo cancelado pelo usuário');
end;

function Dot(const A, B: TDoubleArray): Double;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to High(A) do Result := Result + A[I] * B[I];
end;

procedure SortInt64(var K: array of Int64; L, R: Integer);
var
  P, Q: Integer;
  Pv, T: Int64;
begin
  while L < R do
  begin
    Pv := K[(L + R) shr 1]; P := L; Q := R;
    repeat
      while K[P] < Pv do Inc(P);
      while Pv < K[Q] do Dec(Q);
      if P <= Q then
      begin
        T := K[P]; K[P] := K[Q]; K[Q] := T;
        Inc(P); Dec(Q);
      end;
    until P > Q;
    if Q - L < R - P then begin SortInt64(K, L, Q); L := P; end
    else begin SortInt64(K, P, R); R := Q; end;
  end;
end;

{ ---------------- TCSRMatrix ---------------- }

procedure TCSRMatrix.BuildFromMesh(M: TFEMMesh; BlockSize: Integer);
begin
  BuildFromMesh(M, BlockSize, nil);
end;

procedure TCSRMatrix.BuildFromMesh(M: TFEMMesh; BlockSize: Integer; const Groups: TIntGroups);
var
  G, GA, GB, Extra: Integer;
  Keys: array of Int64;
  NPE, E, A, B, NK, U, I, NN, Row, Cnt, Node, Nb, D, D2: Integer;
  NodeStart, NodeAdj: array of Integer;
  Key: Int64;
begin
  NPE := M.NodesPerElement;
  NN := M.NodeCount;
  Extra := 0;
  for G := 0 to High(Groups) do Extra := Extra + Sqr(Length(Groups[G]));
  SetLength(Keys, Int64(M.ElemCount) * NPE * NPE + Extra);
  NK := 0;
  for G := 0 to High(Groups) do
    for GA := 0 to High(Groups[G]) do
      for GB := 0 to High(Groups[G]) do
      begin
        Keys[NK] := Int64(Groups[G][GA]) * NN + Groups[G][GB];
        Inc(NK);
      end;
  for E := 0 to M.ElemCount - 1 do
    for A := 0 to NPE - 1 do
      for B := 0 to NPE - 1 do
      begin
        Keys[NK] := Int64(M.Elems[E].N[A]) * NN + M.Elems[E].N[B];
        Inc(NK);
      end;
  { nos soltos (sem elemento) ainda ganham a diagonal }
  SetLength(Keys, NK + NN);
  for I := 0 to NN - 1 do
  begin
    Keys[NK] := Int64(I) * NN + I;
    Inc(NK);
  end;
  if NK > 1 then SortInt64(Keys, 0, NK - 1);
  U := 0;
  for I := 0 to NK - 1 do
    if (U = 0) or (Keys[I] <> Keys[U - 1]) then
    begin
      Keys[U] := Keys[I];
      Inc(U);
    end;
  { adjacencia por no }
  SetLength(NodeStart, NN + 1);
  SetLength(NodeAdj, U);
  for I := 0 to U - 1 do
  begin
    Key := Keys[I];
    NodeAdj[I] := Key mod NN;
    Inc(NodeStart[Key div NN + 1]);
  end;
  for I := 0 to NN - 1 do NodeStart[I + 1] := NodeStart[I + 1] + NodeStart[I];
  Keys := nil;
  { expande em blocos }
  N := NN * BlockSize;
  SetLength(RowPtr, N + 1);
  SetLength(Col, Int64(U) * BlockSize * BlockSize);
  Cnt := 0;
  for Node := 0 to NN - 1 do
    for D := 0 to BlockSize - 1 do
    begin
      Row := Node * BlockSize + D;
      RowPtr[Row] := Cnt;
      for I := NodeStart[Node] to NodeStart[Node + 1] - 1 do
      begin
        Nb := NodeAdj[I];
        for D2 := 0 to BlockSize - 1 do
        begin
          Col[Cnt] := Nb * BlockSize + D2;
          Inc(Cnt);
        end;
      end;
    end;
  RowPtr[N] := Cnt;
  SetLength(Val, Cnt);
end;

procedure TCSRMatrix.CopyPatternFrom(Src: TCSRMatrix);
begin
  N := Src.N;
  RowPtr := Copy(Src.RowPtr);
  Col := Copy(Src.Col);
  SetLength(Val, Length(Col));
  Zero;
end;

procedure TCSRMatrix.Zero;
var
  I: Integer;
begin
  for I := 0 to High(Val) do Val[I] := 0;
end;

function TCSRMatrix.Find(I, J: Integer): Integer;
var
  Lo, Hi, M: Integer;
begin
  Lo := RowPtr[I]; Hi := RowPtr[I + 1] - 1;
  while Lo <= Hi do
  begin
    M := (Lo + Hi) shr 1;
    if Col[M] < J then Lo := M + 1
    else if Col[M] > J then Hi := M - 1
    else Exit(M);
  end;
  Result := -1;
end;

procedure TCSRMatrix.Add(I, J: Integer; V: Double);
var
  P: Integer;
begin
  P := Find(I, J);
  if P >= 0 then Val[P] := Val[P] + V;
end;

function TCSRMatrix.Get(I, J: Integer): Double;
var
  P: Integer;
begin
  P := Find(I, J);
  if P >= 0 then Result := Val[P] else Result := 0;
end;

procedure TCSRMatrix.MulVec(const X: TDoubleArray; var Y: TDoubleArray);
var
  I, P: Integer;
  S: Double;
begin
  if Length(Y) <> N then SetLength(Y, N);
  for I := 0 to N - 1 do
  begin
    S := 0;
    for P := RowPtr[I] to RowPtr[I + 1] - 1 do S := S + Val[P] * X[Col[P]];
    Y[I] := S;
  end;
end;

function TCSRMatrix.Diagonal: TDoubleArray;
var
  I: Integer;
begin
  Result := nil;
  SetLength(Result, N);
  for I := 0 to N - 1 do Result[I] := Get(I, I);
end;

{ a linha fixa mantem a propria rigidez na diagonal (em vez de 1): o pivo
  fica na escala da matriz, o que importa com penalidades grandes }
procedure TCSRMatrix.ApplyDirichlet(const Fixed: array of Boolean; const Values: TDoubleArray;
  var RHS: TDoubleArray);
var
  I, P, J: Integer;
  Dg: TDoubleArray;
begin
  Dg := Diagonal;
  for I := 0 to N - 1 do
    if Dg[I] <= 0 then Dg[I] := 1;
  for I := 0 to N - 1 do
    for P := RowPtr[I] to RowPtr[I + 1] - 1 do
    begin
      J := Col[P];
      if Fixed[I] then
      begin
        if J = I then Val[P] := Dg[I] else Val[P] := 0;
      end
      else if Fixed[J] then
      begin
        RHS[I] := RHS[I] - Val[P] * Values[J];
        Val[P] := 0;
      end;
    end;
  for I := 0 to N - 1 do
    if Fixed[I] then RHS[I] := Dg[I] * Values[I];
end;

procedure TCSRMatrix.ZeroFixed(const Fixed: array of Boolean);
var
  I, P: Integer;
begin
  for I := 0 to N - 1 do
    for P := RowPtr[I] to RowPtr[I + 1] - 1 do
      if Fixed[I] or Fixed[Col[P]] then Val[P] := 0;
end;

function TCSRMatrix.NonZeros: Integer;
begin
  Result := Length(Val);
end;

{ ---------------- PCG ---------------- }

function SolvePCG(A: TCSRMatrix; const B: TDoubleArray; var X: TDoubleArray;
  Tol: Double; MaxIter: Integer): TSolveInfo;
var
  N, I, K: Integer;
  R, Z, P, Q, Dg: TDoubleArray;
  Rz, RzOld, Alpha, Beta, BNorm, RNorm: Double;
begin
  N := A.N;
  Result.Method := 'PCG/Jacobi';
  Result.Iterations := 0; Result.Converged := False; Result.Residual := 0;
  if Length(X) <> N then
  begin
    SetLength(X, N);
    for I := 0 to N - 1 do X[I] := 0;
  end;
  Dg := A.Diagonal;
  for I := 0 to N - 1 do
    if Dg[I] <> 0 then Dg[I] := 1 / Dg[I] else Dg[I] := 1;
  SetLength(R, N); SetLength(Z, N); SetLength(P, N); SetLength(Q, N);
  A.MulVec(X, Q);
  for I := 0 to N - 1 do R[I] := B[I] - Q[I];
  BNorm := Sqrt(Dot(B, B));
  if BNorm = 0 then
  begin
    for I := 0 to N - 1 do X[I] := 0;
    Result.Converged := True;
    Exit;
  end;
  for I := 0 to N - 1 do Z[I] := Dg[I] * R[I];
  P := Copy(Z);
  Rz := Dot(R, Z);
  for K := 1 to MaxIter do
  begin
    if K and 63 = 0 then CheckCancel;
    A.MulVec(P, Q);
    Alpha := Dot(P, Q);
    if Alpha <= 0 then Break;     { matriz nao positiva definida }
    Alpha := Rz / Alpha;
    for I := 0 to N - 1 do
    begin
      X[I] := X[I] + Alpha * P[I];
      R[I] := R[I] - Alpha * Q[I];
    end;
    RNorm := Sqrt(Dot(R, R));
    Result.Iterations := K;
    Result.Residual := RNorm / BNorm;
    if Result.Residual < Tol then
    begin
      Result.Converged := True;
      Exit;
    end;
    for I := 0 to N - 1 do Z[I] := Dg[I] * R[I];
    RzOld := Rz;
    Rz := Dot(R, Z);
    Beta := Rz / RzOld;
    for I := 0 to N - 1 do P[I] := Z[I] + Beta * P[I];
  end;
end;

{ ---------------- RCM ---------------- }

function RCMOrder(A: TCSRMatrix; BlockSize: Integer): TIntArray;
var
  NN, I, P, Head, Tail, Node, Nb, Start, Best, J, K, T, Pass, Stamp, Last, Q0: Integer;
  Deg, Seen: array of Integer;
  Visited: array of Boolean;
  Queue, Tmp: array of Integer;
  Nbrs: array of Integer;

  { BFS a partir de S (sem marcar Visited); devolve o no de menor grau do
    ultimo nivel: o candidato a no pseudo-periferico }
  function Farthest(S: Integer): Integer;
  var
    H, Tl, U, V, PP, LevelStart, Lvl: Integer;
  begin
    Inc(Stamp);
    H := 0; Tl := 0;
    Tmp[Tl] := S; Inc(Tl); Seen[S] := Stamp;
    LevelStart := 0; Lvl := Tl;
    while H < Tl do
    begin
      if H = Lvl then begin LevelStart := H; Lvl := Tl; end;
      U := Tmp[H]; Inc(H);
      PP := A.RowPtr[U * BlockSize];
      while PP < A.RowPtr[U * BlockSize + 1] do
      begin
        V := A.Col[PP] div BlockSize;
        if (Seen[V] <> Stamp) and not Visited[V] then
        begin
          Seen[V] := Stamp;
          Tmp[Tl] := V; Inc(Tl);
        end;
        Inc(PP, BlockSize);
      end;
    end;
    Result := Tmp[LevelStart];
    for U := LevelStart to Tl - 1 do
      if Deg[Tmp[U]] < Deg[Result] then Result := Tmp[U];
  end;

begin
  NN := A.N div BlockSize;
  Result := nil;
  SetLength(Deg, NN);
  for I := 0 to NN - 1 do
    Deg[I] := (A.RowPtr[I * BlockSize + 1] - A.RowPtr[I * BlockSize]) div BlockSize;
  SetLength(Visited, NN);
  SetLength(Seen, NN);
  SetLength(Queue, NN);
  SetLength(Tmp, NN);
  Stamp := 0;
  Tail := 0;
  Q0 := 0;
  while Tail < NN do
  begin
    { novo componente: comeca no no livre de menor grau e anda para a periferia }
    Start := -1; Best := MaxInt;
    while (Q0 < NN) and Visited[Q0] do Inc(Q0);
    for I := Q0 to NN - 1 do
      if not Visited[I] and (Deg[I] < Best) then begin Best := Deg[I]; Start := I; end;
    for Pass := 1 to 2 do
    begin
      Last := Farthest(Start);
      if Last = Start then Break;
      Start := Last;
    end;
    Head := Tail;
    Queue[Tail] := Start; Inc(Tail); Visited[Start] := True;
    while Head < Tail do
    begin
      Node := Queue[Head]; Inc(Head);
      { vizinhos ainda livres em ordem crescente de grau }
      Nbrs := nil;
      P := A.RowPtr[Node * BlockSize];
      while P < A.RowPtr[Node * BlockSize + 1] do
      begin
        Nb := A.Col[P] div BlockSize;
        if not Visited[Nb] then
        begin
          Visited[Nb] := True;
          SetLength(Nbrs, Length(Nbrs) + 1);
          Nbrs[High(Nbrs)] := Nb;
        end;
        Inc(P, BlockSize);
      end;
      for J := 1 to High(Nbrs) do
      begin
        T := Nbrs[J]; K := J - 1;
        while (K >= 0) and ((Deg[Nbrs[K]] > Deg[T]) or ((Deg[Nbrs[K]] = Deg[T]) and (Nbrs[K] > T))) do
        begin
          Nbrs[K + 1] := Nbrs[K];
          Dec(K);
        end;
        Nbrs[K + 1] := T;
      end;
      for J := 0 to High(Nbrs) do
      begin
        Queue[Tail] := Nbrs[J];
        Inc(Tail);
      end;
    end;
  end;
  SetLength(Result, NN);
  for I := 0 to NN - 1 do Result[I] := Queue[NN - 1 - I];
end;

{ ---------------- disseccao aninhada ---------------- }

function NestedDissectionOrder(A: TCSRMatrix; BlockSize: Integer; const Coords: array of TVector3): TIntArray;
var
  NN, Outp: Integer;
  Side: array of ShortInt;     { 0 = livre, 1 = esquerda, 2 = direita }
  Work, Rank: TIntArray;
  Res: TIntArray;

  function Comp(const V: TVector3; Ax: Integer): Double; inline;
  begin
    case Ax of
      0: Result := V.X;
      1: Result := V.Y;
      else Result := V.Z;
    end;
  end;

  { ordena Arr[L..R] pela coordenada }
  procedure SortBy(var Arr: TIntArray; L, R, Ax: Integer);
  var
    I, J, T: Integer;
    Pv: Double;
  begin
    while L < R do
    begin
      Pv := Comp(Coords[Arr[(L + R) shr 1]], Ax);
      I := L; J := R;
      repeat
        while Comp(Coords[Arr[I]], Ax) < Pv do Inc(I);
        while Pv < Comp(Coords[Arr[J]], Ax) do Dec(J);
        if I <= J then
        begin
          T := Arr[I]; Arr[I] := Arr[J]; Arr[J] := T;
          Inc(I); Dec(J);
        end;
      until I > J;
      if J - L < R - I then begin SortBy(Arr, L, J, Ax); L := I; end
      else begin SortBy(Arr, I, R, Ax); R := J; end;
    end;
  end;

  { melhor corte do pedaco perpendicular a Ax. Cortando depois da posicao C da
    ordem, o separador sao os nos ate C com vizinho depois de C; uma passada da
    o tamanho dele em todos os cortes. Coordenadas iguais ficam do mesmo lado:
    na malha em grade o corte cai num plano de nos, o menor separador que ha }
  procedure BestCut(var Ord_: TIntArray; Ax: Integer; Tol: Double; var Score: Double; var CutAx, CutPos: Integer);
  var
    N, I, J, P, Nb, G, GN, S, L, R: Integer;
    Grp, Delta: TIntArray;
    Sc: Double;
  begin
    N := Length(Ord_);
    SetLength(Grp, N); SetLength(Delta, N + 1);
    G := 0;
    for I := 0 to N - 1 do
    begin
      if (I > 0) and (Comp(Coords[Ord_[I]], Ax) > Comp(Coords[Ord_[I - 1]], Ax) + Tol) then Inc(G);
      Grp[I] := G; Rank[Ord_[I]] := G; Delta[I] := 0;
    end;
    Delta[N] := 0;
    for I := 0 to N - 1 do
    begin
      GN := Grp[I];
      P := A.RowPtr[Ord_[I] * BlockSize];
      while P < A.RowPtr[Ord_[I] * BlockSize + 1] do
      begin
        Nb := A.Col[P] div BlockSize;
        if (Side[Nb] <> 0) and (Rank[Nb] > GN) then GN := Rank[Nb];
        Inc(P, BlockSize);
      end;
      Inc(Delta[Grp[I]]); Dec(Delta[GN]);
    end;
    S := 0; I := 0;
    while I < N do
    begin
      J := I;
      while (J + 1 < N) and (Grp[J + 1] = Grp[I]) do Inc(J);
      S := S + Delta[Grp[I]];
      L := J + 1 - S; R := N - J - 1;
      if (L > 0) and (R > 0) then
      begin
        Sc := S * (1 + 2 * Sqr((L - R) / N));
        if Min(L, R) < 0.2 * N then Sc := Sc * 4;
        if Sc < Score then begin Score := Sc; CutAx := Ax; CutPos := J; end;
      end;
      I := J + 1;
    end;
  end;

  procedure Emit(const Nodes: TIntArray);
  var
    I: Integer;
  begin
    for I := 0 to High(Nodes) do
    begin
      Res[Outp] := Nodes[I];
      Inc(Outp);
    end;
  end;

  procedure Dissect(Nodes: TIntArray);
  var
    N, I, P, Ax, Cut, NL, NR, NS, Nb: Integer;
    Lo, Hi: TVector3;
    Tol, Score: Double;
    Lft, Rgt, Sep: TIntArray;
    HasRight: Boolean;
  begin
    N := Length(Nodes);
    if N = 0 then Exit;
    if N <= 24 then
    begin
      Emit(Nodes);
      Exit;
    end;
    Lo := Coords[Nodes[0]]; Hi := Lo;
    for I := 1 to N - 1 do
    begin
      Lo := V3(Min(Lo.X, Coords[Nodes[I]].X), Min(Lo.Y, Coords[Nodes[I]].Y), Min(Lo.Z, Coords[Nodes[I]].Z));
      Hi := V3(Max(Hi.X, Coords[Nodes[I]].X), Max(Hi.Y, Coords[Nodes[I]].Y), Max(Hi.Z, Coords[Nodes[I]].Z));
    end;
    Tol := 1e-9 * VLength(VSub(Hi, Lo));
    for I := 0 to N - 1 do Side[Nodes[I]] := 1;
    Score := 1e300; Cut := -1; Ax := 0;
    for I := 0 to 2 do
      if Comp(Hi, I) - Comp(Lo, I) > Tol then
      begin
        SortBy(Nodes, 0, N - 1, I);
        BestCut(Nodes, I, Tol, Score, Ax, Cut);
      end;
    if Cut < 0 then
    begin
      for I := 0 to N - 1 do Side[Nodes[I]] := 0;
      Emit(Nodes);    { particao degenerada: ordena como esta }
      Exit;
    end;
    SortBy(Nodes, 0, N - 1, Ax);
    for I := Cut + 1 to N - 1 do Side[Nodes[I]] := 2;
    { separador: nos da esquerda com vizinho na direita }
    SetLength(Lft, N); SetLength(Rgt, N); SetLength(Sep, N);
    NL := 0; NR := 0; NS := 0;
    for I := 0 to N - 1 do
      if Side[Nodes[I]] = 1 then
      begin
        HasRight := False;
        P := A.RowPtr[Nodes[I] * BlockSize];
        while P < A.RowPtr[Nodes[I] * BlockSize + 1] do
        begin
          Nb := A.Col[P] div BlockSize;
          if Side[Nb] = 2 then begin HasRight := True; Break; end;
          Inc(P, BlockSize);
        end;
        if HasRight then begin Sep[NS] := Nodes[I]; Inc(NS); end
        else begin Lft[NL] := Nodes[I]; Inc(NL); end;
      end
      else
      begin
        Rgt[NR] := Nodes[I];
        Inc(NR);
      end;
    for I := 0 to N - 1 do Side[Nodes[I]] := 0;
    SetLength(Lft, NL); SetLength(Rgt, NR); SetLength(Sep, NS);
    Nodes := nil;
    Dissect(Lft);
    Dissect(Rgt);
    Emit(Sep);
  end;

var
  I: Integer;
begin
  NN := A.N div BlockSize;
  Res := nil;
  SetLength(Res, NN);
  SetLength(Side, NN); SetLength(Rank, NN);
  SetLength(Work, NN);
  for I := 0 to NN - 1 do Work[I] := I;
  Outp := 0;
  Dissect(Work);
  Result := Res;
end;

{ ---------------- Cholesky esparso ---------------- }

procedure TSparseCholesky.BuildUpper(A: TCSRMatrix);
var
  N, R, P, J, I, C: Integer;
  Nxt: TIntArray;
begin
  { parte superior de C = P A P^T, por colunas }
  N := FN;
  FCp := nil;
  SetLength(FCp, N + 1);
  for R := 0 to N - 1 do
    for P := A.RowPtr[R] to A.RowPtr[R + 1] - 1 do
      if FInv[R] <= FInv[A.Col[P]] then Inc(FCp[FInv[A.Col[P]] + 1]);
  for J := 0 to N - 1 do FCp[J + 1] := FCp[J + 1] + FCp[J];
  SetLength(FCi, FCp[N]); SetLength(FCx, FCp[N]);
  SetLength(Nxt, N);
  for J := 0 to N - 1 do Nxt[J] := FCp[J];
  for R := 0 to N - 1 do
    for P := A.RowPtr[R] to A.RowPtr[R + 1] - 1 do
    begin
      I := FInv[R]; C := FInv[A.Col[P]];
      if I <= C then
      begin
        FCi[Nxt[C]] := I;
        FCx[Nxt[C]] := A.Val[P];
        Inc(Nxt[C]);
      end;
    end;
end;

{ renumera a arvore em pos-ordem; False se ja estava }
function TSparseCholesky.PostOrder: Boolean;
var
  Head, Next, Stack, Post, Inv, NP: TIntArray;
  N, I, J, K, Top: Integer;
begin
  Result := False;
  N := FN;
  SetLength(Head, N); SetLength(Next, N); SetLength(Stack, N + 1); SetLength(Post, N);
  for I := 0 to N - 1 do Head[I] := -1;
  for I := N - 1 downto 0 do
    if FParent[I] >= 0 then begin Next[I] := Head[FParent[I]]; Head[FParent[I]] := I; end;
  K := 0;
  for I := 0 to N - 1 do
  begin
    if FParent[I] >= 0 then Continue;
    Top := 0; Stack[0] := I;
    while Top >= 0 do
    begin
      J := Head[Stack[Top]];
      if J >= 0 then
      begin
        Head[Stack[Top]] := Next[J];
        Inc(Top); Stack[Top] := J;
      end
      else
      begin
        Post[K] := Stack[Top];
        if Post[K] <> K then Result := True;
        Inc(K); Dec(Top);
      end;
    end;
  end;
  if not Result then Exit;
  SetLength(Inv, N); SetLength(NP, N);
  for I := 0 to N - 1 do Inv[Post[I]] := I;
  for I := 0 to N - 1 do
  begin
    Stack[I] := FPerm[Post[I]];
    if FParent[Post[I]] >= 0 then NP[I] := Inv[FParent[Post[I]]] else NP[I] := -1;
  end;
  for I := 0 to N - 1 do
  begin
    FPerm[I] := Stack[I];
    FInv[FPerm[I]] := I;
  end;
  FParent := NP;
end;

function TSparseCholesky.Analyze(A: TCSRMatrix; BlockSize: Integer; const Coords: array of TVector3): Boolean;
var
  NodeOrd: TIntArray;
  N, NN, I, D, K, P, J: Integer;
  Ancestor, Flag: TIntArray;
begin
  FError := '';
  FBlock := BlockSize;
  N := A.N;
  FN := N;
  NN := N div BlockSize;
  if Length(Coords) >= NN then NodeOrd := NestedDissectionOrder(A, BlockSize, Coords)
  else NodeOrd := RCMOrder(A, BlockSize);
  SetLength(FPerm, N); SetLength(FInv, N);
  for I := 0 to NN - 1 do
    for D := 0 to BlockSize - 1 do
    begin
      FPerm[I * BlockSize + D] := NodeOrd[I] * BlockSize + D;
      FInv[NodeOrd[I] * BlockSize + D] := I * BlockSize + D;
    end;
  BuildUpper(A);
  { arvore de eliminacao (com compressao de caminho) }
  SetLength(FParent, N); SetLength(Ancestor, N);
  for K := 0 to N - 1 do
  begin
    FParent[K] := -1; Ancestor[K] := -1;
    for P := FCp[K] to FCp[K + 1] - 1 do
    begin
      I := FCi[P];
      while (I <> -1) and (I < K) do
      begin
        J := Ancestor[I];
        Ancestor[I] := K;
        if J = -1 then begin FParent[I] := K; Break; end;
        I := J;
      end;
    end;
  end;
  { ordem em que cada filho vem logo antes do pai: mesmo preenchimento, e as
    colunas parecidas ficam vizinhas }
  if PostOrder then BuildUpper(A);
  { cada linha k de L alcanca, pela arvore, as colunas do seu padrao }
  SetLength(Flag, N);
  FCnt := nil;
  SetLength(FCnt, N);
  for K := 0 to N - 1 do Flag[K] := -1;
  for K := 0 to N - 1 do
  begin
    Flag[K] := K;
    Inc(FCnt[K]);
    for P := FCp[K] to FCp[K + 1] - 1 do
    begin
      I := FCi[P];
      while (I < K) and (Flag[I] <> K) do
      begin
        Inc(FCnt[I]);
        Flag[I] := K;
        I := FParent[I];
      end;
    end;
  end;
  FNnzL := 0;
  FFlops := 0;
  for K := 0 to N - 1 do
  begin
    FNnzL := FNnzL + FCnt[K];
    FFlops := FFlops + Sqr(Double(FCnt[K]));
  end;
  FTooBig := (MaxNonZeros > 0) and (FNnzL > MaxNonZeros);
  if FTooBig then FError := Format('Fator com %d valores passa do limite de memória', [FNnzL]);
  Result := not FTooBig;
end;

{ junta colunas vizinhas de mesmo padrao, e tambem as quase iguais: alguns
  zeros a mais no fator custam menos que muitos blocos pequenos }
procedure TSparseCholesky.Supernodes;
var
  First, Rows: TIntArray;       { pilha: primeira coluna e numero de linhas }
  Zeros: array of Double;
  Last, J, N, M, NT: Integer;
  Z, E: Double;
begin
  SetLength(First, FN + 1); SetLength(Rows, FN + 1); SetLength(Zeros, FN + 1);
  N := 0;
  J := 0;
  while J < FN do
  begin
    Last := J;
    while (Last + 1 < FN) and (FParent[Last] = Last + 1) and (FCnt[Last + 1] = FCnt[Last] - 1) do Inc(Last);
    First[N] := J; Rows[N] := FCnt[J]; Zeros[N] := 0;
    { o ultimo filho esta logo antes na pilha }
    while (N > 0) and (FParent[First[N] - 1] >= First[N]) and (FParent[First[N] - 1] <= Last) do
    begin
      NT := First[N] - First[N - 1];
      M := NT + Rows[N];
      Z := Zeros[N - 1] + Zeros[N] + Double(NT) * (M - Rows[N - 1]);
      E := Double(Last - First[N - 1] + 1) * M;
      if not ((Z < 0.12 * E) or ((NT <= 12) and (Z < 0.3 * E))) then Break;
      Dec(N);
      Rows[N] := M; Zeros[N] := Z;
    end;
    Inc(N);
    J := Last + 1;
  end;
  SetLength(FSn, N + 1);
  for J := 0 to N - 1 do FSn[J] := First[J];
  FSn[N] := FN;
end;

{ R[3 I + J] = linha I de A x linha J de B, tres linhas de cada, afastadas de
  Stride bytes. Bytes multiplo de 32 e enderecos alinhados em 32 }
type
  TDot33 = procedure(A, B: PDouble; Stride, Bytes: SizeInt; R: PDouble);

procedure Dot33Pas(A, B: PDouble; Stride, Bytes: SizeInt; R: PDouble);
var
  I, J, K: SizeInt;
  S: Double;
begin
  Stride := Stride div SizeOf(Double);
  for I := 0 to 2 do
    for J := 0 to 2 do
    begin
      S := 0;
      for K := 0 to Bytes div SizeOf(Double) - 1 do S := S + A[I * Stride + K] * B[J * Stride + K];
      R[3 * I + J] := S;
    end;
end;

{$IFDEF CPUX86_64}
{$ASMMODE ATT}
procedure Dot33SSE(A, B: PDouble; Stride, Bytes: SizeInt; R: PDouble);
var
  Keep: array[0..19] of Double;
begin
  asm
    movq A, %rax
    movq B, %rdx
    movq Stride, %rcx
    movq Bytes, %r9
    movq R, %r10
    leaq Keep, %r8
    movups %xmm6, 0(%r8)
    movups %xmm7, 16(%r8)
    movups %xmm8, 32(%r8)
    movups %xmm9, 48(%r8)
    movups %xmm10, 64(%r8)
    movups %xmm11, 80(%r8)
    movups %xmm12, 96(%r8)
    movups %xmm13, 112(%r8)
    movups %xmm14, 128(%r8)
    movups %xmm15, 144(%r8)
    leaq (%rax,%rcx), %rsi
    leaq (%rax,%rcx,2), %rdi
    leaq (%rdx,%rcx), %r8
    leaq (%rdx,%rcx,2), %rcx
    xorpd %xmm0, %xmm0
    xorpd %xmm1, %xmm1
    xorpd %xmm2, %xmm2
    xorpd %xmm3, %xmm3
    xorpd %xmm4, %xmm4
    xorpd %xmm5, %xmm5
    xorpd %xmm6, %xmm6
    xorpd %xmm7, %xmm7
    xorpd %xmm8, %xmm8
    xorq %r11, %r11
    .LLoop:
    movapd (%rdx,%r11), %xmm15
    movapd (%rax,%r11), %xmm9
    mulpd %xmm15, %xmm9
    addpd %xmm9, %xmm0
    movapd (%rsi,%r11), %xmm10
    mulpd %xmm15, %xmm10
    addpd %xmm10, %xmm3
    movapd (%rdi,%r11), %xmm11
    mulpd %xmm15, %xmm11
    addpd %xmm11, %xmm6
    movapd (%r8,%r11), %xmm15
    movapd (%rax,%r11), %xmm9
    mulpd %xmm15, %xmm9
    addpd %xmm9, %xmm1
    movapd (%rsi,%r11), %xmm10
    mulpd %xmm15, %xmm10
    addpd %xmm10, %xmm4
    movapd (%rdi,%r11), %xmm11
    mulpd %xmm15, %xmm11
    addpd %xmm11, %xmm7
    movapd (%rcx,%r11), %xmm15
    movapd (%rax,%r11), %xmm9
    mulpd %xmm15, %xmm9
    addpd %xmm9, %xmm2
    movapd (%rsi,%r11), %xmm10
    mulpd %xmm15, %xmm10
    addpd %xmm10, %xmm5
    movapd (%rdi,%r11), %xmm11
    mulpd %xmm15, %xmm11
    addpd %xmm11, %xmm8
    addq $16, %r11
    cmpq %r9, %r11
    jb .LLoop
    movapd %xmm0, %xmm9
    unpckhpd %xmm9, %xmm9
    addsd %xmm9, %xmm0
    movsd %xmm0, 0(%r10)
    movapd %xmm1, %xmm9
    unpckhpd %xmm9, %xmm9
    addsd %xmm9, %xmm1
    movsd %xmm1, 8(%r10)
    movapd %xmm2, %xmm9
    unpckhpd %xmm9, %xmm9
    addsd %xmm9, %xmm2
    movsd %xmm2, 16(%r10)
    movapd %xmm3, %xmm9
    unpckhpd %xmm9, %xmm9
    addsd %xmm9, %xmm3
    movsd %xmm3, 24(%r10)
    movapd %xmm4, %xmm9
    unpckhpd %xmm9, %xmm9
    addsd %xmm9, %xmm4
    movsd %xmm4, 32(%r10)
    movapd %xmm5, %xmm9
    unpckhpd %xmm9, %xmm9
    addsd %xmm9, %xmm5
    movsd %xmm5, 40(%r10)
    movapd %xmm6, %xmm9
    unpckhpd %xmm9, %xmm9
    addsd %xmm9, %xmm6
    movsd %xmm6, 48(%r10)
    movapd %xmm7, %xmm9
    unpckhpd %xmm9, %xmm9
    addsd %xmm9, %xmm7
    movsd %xmm7, 56(%r10)
    movapd %xmm8, %xmm9
    unpckhpd %xmm9, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm8, 64(%r10)
    leaq Keep, %r8
    movups 0(%r8), %xmm6
    movups 16(%r8), %xmm7
    movups 32(%r8), %xmm8
    movups 48(%r8), %xmm9
    movups 64(%r8), %xmm10
    movups 80(%r8), %xmm11
    movups 96(%r8), %xmm12
    movups 112(%r8), %xmm13
    movups 128(%r8), %xmm14
    movups 144(%r8), %xmm15
  end ['rax', 'rcx', 'rdx', 'rsi', 'rdi', 'r8', 'r9', 'r10', 'r11', 'xmm0', 'xmm1', 'xmm2', 'xmm3', 'xmm4', 'xmm5'];
end;

procedure Dot33AVX(A, B: PDouble; Stride, Bytes: SizeInt; R: PDouble);
var
  Keep: array[0..19] of Double;
begin
  asm
    movq A, %rax
    movq B, %rdx
    movq Stride, %rcx
    movq Bytes, %r9
    movq R, %r10
    leaq Keep, %r8
    movups %xmm6, 0(%r8)
    movups %xmm7, 16(%r8)
    movups %xmm8, 32(%r8)
    movups %xmm9, 48(%r8)
    movups %xmm10, 64(%r8)
    movups %xmm11, 80(%r8)
    movups %xmm12, 96(%r8)
    movups %xmm13, 112(%r8)
    movups %xmm14, 128(%r8)
    movups %xmm15, 144(%r8)
    leaq (%rax,%rcx), %rsi
    leaq (%rax,%rcx,2), %rdi
    leaq (%rdx,%rcx), %r8
    leaq (%rdx,%rcx,2), %rcx
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    vxorpd %ymm4, %ymm4, %ymm4
    vxorpd %ymm5, %ymm5, %ymm5
    vxorpd %ymm6, %ymm6, %ymm6
    vxorpd %ymm7, %ymm7, %ymm7
    vxorpd %ymm8, %ymm8, %ymm8
    xorq %r11, %r11
    .LLoop:
    vmovapd (%rdx,%r11), %ymm15
    vmulpd (%rax,%r11), %ymm15, %ymm9
    vaddpd %ymm9, %ymm0, %ymm0
    vmulpd (%rsi,%r11), %ymm15, %ymm10
    vaddpd %ymm10, %ymm3, %ymm3
    vmulpd (%rdi,%r11), %ymm15, %ymm11
    vaddpd %ymm11, %ymm6, %ymm6
    vmovapd (%r8,%r11), %ymm15
    vmulpd (%rax,%r11), %ymm15, %ymm9
    vaddpd %ymm9, %ymm1, %ymm1
    vmulpd (%rsi,%r11), %ymm15, %ymm10
    vaddpd %ymm10, %ymm4, %ymm4
    vmulpd (%rdi,%r11), %ymm15, %ymm11
    vaddpd %ymm11, %ymm7, %ymm7
    vmovapd (%rcx,%r11), %ymm15
    vmulpd (%rax,%r11), %ymm15, %ymm9
    vaddpd %ymm9, %ymm2, %ymm2
    vmulpd (%rsi,%r11), %ymm15, %ymm10
    vaddpd %ymm10, %ymm5, %ymm5
    vmulpd (%rdi,%r11), %ymm15, %ymm11
    vaddpd %ymm11, %ymm8, %ymm8
    addq $32, %r11
    cmpq %r9, %r11
    jb .LLoop
    vextractf128 $1, %ymm0, %xmm9
    vaddpd %xmm9, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, 0(%r10)
    vextractf128 $1, %ymm1, %xmm9
    vaddpd %xmm9, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovsd %xmm1, 8(%r10)
    vextractf128 $1, %ymm2, %xmm9
    vaddpd %xmm9, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vmovsd %xmm2, 16(%r10)
    vextractf128 $1, %ymm3, %xmm9
    vaddpd %xmm9, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    vmovsd %xmm3, 24(%r10)
    vextractf128 $1, %ymm4, %xmm9
    vaddpd %xmm9, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vmovsd %xmm4, 32(%r10)
    vextractf128 $1, %ymm5, %xmm9
    vaddpd %xmm9, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    vmovsd %xmm5, 40(%r10)
    vextractf128 $1, %ymm6, %xmm9
    vaddpd %xmm9, %xmm6, %xmm6
    vhaddpd %xmm6, %xmm6, %xmm6
    vmovsd %xmm6, 48(%r10)
    vextractf128 $1, %ymm7, %xmm9
    vaddpd %xmm9, %xmm7, %xmm7
    vhaddpd %xmm7, %xmm7, %xmm7
    vmovsd %xmm7, 56(%r10)
    vextractf128 $1, %ymm8, %xmm9
    vaddpd %xmm9, %xmm8, %xmm8
    vhaddpd %xmm8, %xmm8, %xmm8
    vmovsd %xmm8, 64(%r10)
    vzeroupper
    leaq Keep, %r8
    movups 0(%r8), %xmm6
    movups 16(%r8), %xmm7
    movups 32(%r8), %xmm8
    movups 48(%r8), %xmm9
    movups 64(%r8), %xmm10
    movups 80(%r8), %xmm11
    movups 96(%r8), %xmm12
    movups 112(%r8), %xmm13
    movups 128(%r8), %xmm14
    movups 144(%r8), %xmm15
  end ['rax', 'rcx', 'rdx', 'rsi', 'rdi', 'r8', 'r9', 'r10', 'r11', 'xmm0', 'xmm1', 'xmm2', 'xmm3', 'xmm4', 'xmm5'];
end;
{$ENDIF}

var
  Dot33: TDot33 = @Dot33Pas;

{ Cholesky das NS primeiras colunas da frente F (M x M, por linhas, so a parte
  de baixo) e desconto delas no resto. Diag0: diagonal original, para medir o
  pivo. Devolve -1 ou a coluna do pivo ruim }
function FactorFront(F: PDouble; M, NS: Integer; Diag0: PDouble; var Pack: TDoubleArray): Integer;
const
  NBig = 96;       { painel e, dentro dele, sub-painel }
  NSmall = 16;
  JB = 48;

  { desconta as colunas P..Q-1 das colunas Q..CEnd-1, linhas Q..M-1; o painel
    e copiado antes para um bloco continuo }
  procedure Update(P, Q, CEnd: Integer);
  var
    W, I, J, J0, J1, Rows, Cols, A, B: Integer;
    St: SizeInt;
    Pk, RI: PDouble;
    R: array[0..8] of Double;
  begin
    Rows := M - Q; Cols := CEnd - Q;
    if (Rows <= 0) or (Cols <= 0) then Exit;
    W := (Q - P + 3) and not 3;
    if Length(Pack) < SizeInt(Rows + 2) * W + 4 then SetLength(Pack, SizeInt(Rows + 2) * W + 4);
    Pk := PDouble((PtrUInt(@Pack[0]) + 31) and not PtrUInt(31));
    FillChar(Pk^, SizeInt(Rows + 2) * W * SizeOf(Double), 0);
    for I := 0 to Rows - 1 do Move(F[SizeInt(Q + I) * M + P], Pk[SizeInt(I) * W], (Q - P) * SizeOf(Double));
    St := W * SizeOf(Double);
    J0 := 0;
    while J0 < Cols do
    begin
      J1 := Min(J0 + JB, Cols);
      I := J0;
      while I < Rows do
      begin
        RI := F + SizeInt(Q + I) * M + Q;
        J := J0;
        while (J < J1) and (J <= I) do
        begin
          Dot33(Pk + SizeInt(I) * W, Pk + SizeInt(J) * W, St, St, @R[0]);
          if (I + 3 <= Rows) and (J + 3 <= Cols) then
          begin
            RI[J] := RI[J] - R[0]; RI[J + 1] := RI[J + 1] - R[1]; RI[J + 2] := RI[J + 2] - R[2];
            RI[J + M] := RI[J + M] - R[3]; RI[J + M + 1] := RI[J + M + 1] - R[4]; RI[J + M + 2] := RI[J + M + 2] - R[5];
            RI[J + 2 * M] := RI[J + 2 * M] - R[6]; RI[J + 2 * M + 1] := RI[J + 2 * M + 1] - R[7]; RI[J + 2 * M + 2] := RI[J + 2 * M + 2] - R[8];
          end
          else
            for A := 0 to Min(3, Rows - I) - 1 do
              for B := 0 to Min(3, Cols - J) - 1 do RI[A * M + J + B] := RI[A * M + J + B] - R[3 * A + B];
          Inc(J, 3);
        end;
        Inc(I, 3);
      end;
      J0 := J1;
    end;
  end;

var
  P, Q, P0, Q0, I, J, K: Integer;
  S: Double;
  RI, RJ: PDouble;
begin
  P0 := 0;
  while P0 < NS do
  begin
    CheckCancel;
    Q0 := Min(P0 + NBig, NS);
    P := P0;
    while P < Q0 do
    begin
      Q := Min(P + NSmall, Q0);
      for I := P to M - 1 do
      begin
        RI := F + SizeInt(I) * M;
        for J := P to Min(I, Q) - 1 do
        begin
          RJ := F + SizeInt(J) * M;
          S := RI[J];
          for K := P to J - 1 do S := S - RI[K] * RJ[K];
          RI[J] := S * RJ[J];          { a diagonal guarda 1/L ate o fim do sub-painel }
        end;
        if I < Q then
        begin
          S := RI[I];
          for K := P to I - 1 do S := S - RI[K] * RI[K];
          if (S <= 1e-12 * Abs(Diag0[I])) or (S <= 1e-300) then Exit(I);
          RI[I] := 1 / Sqrt(S);
        end;
      end;
      for I := P to Q - 1 do F[SizeInt(I) * M + I] := 1 / F[SizeInt(I) * M + I];
      Update(P, Q, Q0);
      P := Q;
    end;
    Update(P0, Q0, M);
    P0 := Q0;
  end;
  Result := -1;
end;

function TSparseCholesky.Numeric: Boolean;
var
  NSup, S, C, C0, NS, M, I, J, K, T, Bad, Cnt, MU: Integer;
  Tp, Ti, SupOf, Flag, Loc, Head, Next, Tmp: TIntArray;
  Tx, D0, Front, Pack: TDoubleArray;
  Upd: array of TDoubleArray;       { complemento de cada filho, ate o pai usar }
  P: Integer;
  RP: Int64;
  Src, Dst: PDouble;
  NRows: Int64;

  procedure SortI(L, R: Integer);
  var
    A, B, V, X: Integer;
  begin
    while L < R do
    begin
      V := Tmp[(L + R) shr 1]; A := L; B := R;
      repeat
        while Tmp[A] < V do Inc(A);
        while V < Tmp[B] do Dec(B);
        if A <= B then begin X := Tmp[A]; Tmp[A] := Tmp[B]; Tmp[B] := X; Inc(A); Dec(B); end;
      until A > B;
      if B - L < R - A then begin SortI(L, B); L := A; end
      else begin SortI(A, R); R := B; end;
    end;
  end;

begin
  Supernodes;
  NSup := High(FSn);
  { parte de baixo por colunas (transposta da de cima) }
  Tp := nil;
  SetLength(Tp, FN + 1);
  for P := 0 to FCp[FN] - 1 do Inc(Tp[FCi[P] + 1]);
  for J := 0 to FN - 1 do Tp[J + 1] := Tp[J + 1] + Tp[J];
  SetLength(Ti, FCp[FN]); SetLength(Tx, FCp[FN]); SetLength(D0, FN);
  SetLength(Tmp, FN);
  for J := 0 to FN - 1 do begin Tmp[J] := Tp[J]; D0[J] := 0; end;
  for K := 0 to FN - 1 do
    for P := FCp[K] to FCp[K + 1] - 1 do
    begin
      I := FCi[P];
      Ti[Tmp[I]] := K; Tx[Tmp[I]] := FCx[P];
      Inc(Tmp[I]);
      if I = K then D0[K] := D0[K] + FCx[P];
    end;
  FCx := nil; FCi := nil;
  SetLength(SupOf, FN); SetLength(Flag, FN); SetLength(Loc, FN);
  for S := 0 to NSup - 1 do for J := FSn[S] to FSn[S + 1] - 1 do SupOf[J] := S;
  for J := 0 to FN - 1 do Flag[J] := -1;
  { linhas de cada supernode: as da matriz e as que sobram dos filhos }
  SetLength(FRowPtr, NSup + 1); SetLength(FValPtr, NSup + 1);
  SetLength(Head, NSup); SetLength(Next, NSup);
  for S := 0 to NSup - 1 do begin Head[S] := -1; Next[S] := -1; end;
  FRowPtr[0] := 0; FValPtr[0] := 0; NRows := 0;
  FRows := nil;
  for S := 0 to NSup - 1 do
  begin
    C0 := FSn[S]; NS := FSn[S + 1] - C0;
    Cnt := 0;
    for J := C0 to C0 + NS - 1 do begin Flag[J] := S; Tmp[Cnt] := J; Inc(Cnt); end;
    for J := C0 to C0 + NS - 1 do
      for P := Tp[J] to Tp[J + 1] - 1 do
        if Flag[Ti[P]] <> S then begin Flag[Ti[P]] := S; Tmp[Cnt] := Ti[P]; Inc(Cnt); end;
    C := Head[S];
    while C >= 0 do
    begin
      for RP := FRowPtr[C] + FSn[C + 1] - FSn[C] to FRowPtr[C + 1] - 1 do
        if Flag[FRows[RP]] <> S then begin Flag[FRows[RP]] := S; Tmp[Cnt] := FRows[RP]; Inc(Cnt); end;
      C := Next[C];
    end;
    if Cnt > NS then SortI(NS, Cnt - 1);
    if NRows + Cnt > Length(FRows) then SetLength(FRows, Max(NRows + Cnt, 1024 + 3 * NRows div 2));
    for I := 0 to Cnt - 1 do FRows[NRows + I] := Tmp[I];
    NRows := NRows + Cnt;
    FRowPtr[S + 1] := NRows;
    FValPtr[S + 1] := FValPtr[S] + Int64(Cnt) * NS;
    if Cnt > NS then
    begin
      T := SupOf[Tmp[NS]];
      Next[S] := Head[T]; Head[T] := S;
    end;
  end;
  SetLength(FRows, NRows);
  FNnzL := FValPtr[NSup];
  SetLength(FLx, FNnzL);
  { frentes }
  SetLength(Upd, NSup);
  Front := nil; Pack := nil;
  for S := 0 to NSup - 1 do
  begin
    if S and 31 = 0 then CheckCancel;
    C0 := FSn[S]; NS := FSn[S + 1] - C0; M := FRowPtr[S + 1] - FRowPtr[S];
    if Length(Front) < SizeInt(M) * M + 2 then begin Front := nil; SetLength(Front, SizeInt(M) * M + 2); end;
    FillChar(Front[0], SizeInt(M) * M * SizeOf(Double), 0);
    for I := 0 to M - 1 do Loc[FRows[FRowPtr[S] + I]] := I;
    for J := 0 to NS - 1 do
      for P := Tp[C0 + J] to Tp[C0 + J + 1] - 1 do
        Front[SizeInt(Loc[Ti[P]]) * M + J] := Front[SizeInt(Loc[Ti[P]]) * M + J] + Tx[P];
    C := Head[S];
    while C >= 0 do
    begin
      RP := FRowPtr[C] + FSn[C + 1] - FSn[C];
      MU := FRowPtr[C + 1] - RP;
      for I := 0 to MU - 1 do Tmp[I] := Loc[FRows[RP + I]];
      Src := @Upd[C][0];
      for I := 0 to MU - 1 do
      begin
        Dst := @Front[SizeInt(Tmp[I]) * M];
        for J := 0 to I do Dst[Tmp[J]] := Dst[Tmp[J]] + Src[J];
        Inc(Src, I + 1);
      end;
      Upd[C] := nil;
      C := Next[C];
    end;
    Bad := FactorFront(@Front[0], M, NS, @D0[C0], Pack);
    if Bad >= 0 then
    begin
      K := C0 + Bad;
      FError := Format('Pivo não positivo no grau %d (nó %d): estrutura sem fixação suficiente (movimento livre) ou material inválido',
        [FPerm[K], FPerm[K] div FBlock]);
      Exit(False);
    end;
    for I := 0 to M - 1 do
      Move(Front[SizeInt(I) * M], FLx[FValPtr[S] + Int64(I) * NS], NS * SizeOf(Double));
    if M > NS then
    begin
      SetLength(Upd[S], SizeInt(M - NS) * (M - NS + 1) div 2);
      Dst := @Upd[S][0];
      for I := NS to M - 1 do
      begin
        Move(Front[SizeInt(I) * M + NS], Dst^, (I - NS + 1) * SizeOf(Double));
        Inc(Dst, I - NS + 1);
      end;
    end;
  end;
  Result := True;
end;

function TSparseCholesky.Factor(A: TCSRMatrix; BlockSize: Integer; const Coords: array of TVector3): Boolean;
begin
  Result := Analyze(A, BlockSize, Coords) and Numeric;
end;

procedure TSparseCholesky.Solve(const B: TDoubleArray; var X: TDoubleArray);
var
  Y: TDoubleArray;
  S, I, J, C0, NS, M: Integer;
  V: Double;
  L, YC: PDouble;
  R: PInteger;
begin
  SetLength(Y, FN);
  for J := 0 to FN - 1 do Y[J] := B[FPerm[J]];
  { L y = b }
  for S := 0 to High(FSn) - 1 do
  begin
    C0 := FSn[S]; NS := FSn[S + 1] - C0; M := FRowPtr[S + 1] - FRowPtr[S];
    YC := @Y[C0]; R := @FRows[FRowPtr[S]];
    L := @FLx[FValPtr[S]];
    for I := 0 to M - 1 do
    begin
      V := 0;
      for J := 0 to Min(I, NS) - 1 do V := V + L[J] * YC[J];
      if I < NS then YC[I] := (YC[I] - V) / L[I]
      else Y[R[I]] := Y[R[I]] - V;
      Inc(L, NS);
    end;
  end;
  { L^T x = y }
  for S := High(FSn) - 1 downto 0 do
  begin
    C0 := FSn[S]; NS := FSn[S + 1] - C0; M := FRowPtr[S + 1] - FRowPtr[S];
    YC := @Y[C0]; R := @FRows[FRowPtr[S]];
    for I := M - 1 downto 0 do
    begin
      L := @FLx[FValPtr[S] + Int64(I) * NS];
      if I < NS then YC[I] := YC[I] / L[I];
      V := Y[R[I]];
      for J := 0 to Min(I, NS) - 1 do YC[J] := YC[J] - L[J] * V;
    end;
  end;
  if Length(X) <> FN then SetLength(X, FN);
  for J := 0 to FN - 1 do X[FPerm[J]] := Y[J];
end;

{ ---------------- escolha do direto ---------------- }

destructor TDirectCholesky.Destroy;
begin
  FSky.Free;
  FSp.Free;
  inherited Destroy;
end;

function TDirectCholesky.Factor(A: TCSRMatrix; BlockSize: Integer; const Coords: array of TVector3): Boolean;
var
  SkyFlops: Double;
  Env: Int64;
begin
  FreeAndNil(FSky); FreeAndNil(FSp);
  FError := ''; FTooBig := False;
  Env := TSkylineCholesky.EnvelopeSize(A, BlockSize);
  SkyFlops := TSkylineCholesky.ProfileFlops(A, BlockSize);
  FSp := TSparseCholesky.Create;
  FSp.MaxNonZeros := MaxNonZeros;
  FSp.Analyze(A, BlockSize, Coords);
  { a conta em blocos do esparso rende umas duas vezes a do perfil }
  FUseSparse := (FSp.Flops < 2 * SkyFlops) and not FSp.TooBig;
  if FUseSparse then Flops := FSp.Flops else Flops := SkyFlops;
  { o PCG resolve blocos 3D compactos muito mais rapido que um fator caro }
  if (MaxFlops > 0) and (Flops > MaxFlops) then
  begin
    FreeAndNil(FSp);
    FTooBig := True;
    FError := Format('Fator direto caro demais (%.2g operações)', [Flops]);
    Exit(False);
  end;
  if not FUseSparse then
  begin
    FreeAndNil(FSp);
    if (MaxNonZeros > 0) and (Env > MaxNonZeros) then
    begin
      FTooBig := True;
      FError := 'Fator direto grande demais para a memória';
      Exit(False);
    end;
    FSky := TSkylineCholesky.Create;
    FMethod := 'Cholesky em perfil (RCM)';
    Result := FSky.Factor(A, BlockSize);
    if not Result then FError := FSky.LastError;
  end
  else
  begin
    FMethod := 'Cholesky esparso (disseccao aninhada)';
    Result := FSp.Numeric;
    if not Result then FError := FSp.LastError;
  end;
end;

procedure TDirectCholesky.Solve(const B: TDoubleArray; var X: TDoubleArray);
begin
  if FUseSparse then FSp.Solve(B, X) else FSky.Solve(B, X);
end;

{ ---------------- Skyline Cholesky ---------------- }

procedure BuildProfile(A: TCSRMatrix; BlockSize: Integer; out Perm, Inv, First: TIntArray);
var
  NodeOrd: TIntArray;
  NN, I, D, Row, P, C: Integer;
begin
  NodeOrd := RCMOrder(A, BlockSize);
  NN := Length(NodeOrd);
  Perm := nil; Inv := nil; First := nil;
  SetLength(Perm, A.N); SetLength(Inv, A.N); SetLength(First, A.N);
  for I := 0 to NN - 1 do
    for D := 0 to BlockSize - 1 do
    begin
      Perm[I * BlockSize + D] := NodeOrd[I] * BlockSize + D;
      Inv[NodeOrd[I] * BlockSize + D] := I * BlockSize + D;
    end;
  for I := 0 to A.N - 1 do
  begin
    Row := Perm[I];
    First[I] := I;
    for P := A.RowPtr[Row] to A.RowPtr[Row + 1] - 1 do
    begin
      C := Inv[A.Col[P]];
      if C < First[I] then First[I] := C;
    end;
  end;
end;

class function TSkylineCholesky.EnvelopeSize(A: TCSRMatrix; BlockSize: Integer): Int64;
var
  Perm, Inv, First: TIntArray;
  I: Integer;
begin
  BuildProfile(A, BlockSize, Perm, Inv, First);
  Result := 0;
  for I := 0 to A.N - 1 do Result := Result + (I - First[I] + 1);
end;

class function TSkylineCholesky.ProfileFlops(A: TCSRMatrix; BlockSize: Integer): Double;
var
  Perm, Inv, First: TIntArray;
  I: Integer;
begin
  BuildProfile(A, BlockSize, Perm, Inv, First);
  Result := 0;
  for I := 0 to A.N - 1 do Result := Result + Sqr(Double(I - First[I] + 1));
end;

function TSkylineCholesky.Factor(A: TCSRMatrix; BlockSize: Integer): Boolean;
var
  Perm, Inv, First: TIntArray;
  I, J, K, P, Row, C, K0: Integer;
  Total, RI, RJ: Int64;
  S, Piv, MaxDiag, D0: Double;
  PA, PB: PDouble;
begin
  FError := '';
  FN := A.N;
  BuildProfile(A, BlockSize, Perm, Inv, First);
  FPerm := Perm; FInv := Inv; FFirst := First;
  SetLength(FStart, FN + 1);
  Total := 0;
  for I := 0 to FN - 1 do
  begin
    FStart[I] := Total;
    Total := Total + (I - FFirst[I] + 1);
  end;
  FStart[FN] := Total;
  SetLength(FL, Total);
  for I := 0 to High(FL) do FL[I] := 0;
  { copia a parte inferior da matriz permutada; L[i][j] em FL[FStart[i] + j - FFirst[i]] }
  MaxDiag := 0;
  for I := 0 to FN - 1 do
  begin
    Row := FPerm[I];
    for P := A.RowPtr[Row] to A.RowPtr[Row + 1] - 1 do
    begin
      C := FInv[A.Col[P]];
      if C <= I then FL[FStart[I] + C - FFirst[I]] := FL[FStart[I] + C - FFirst[I]] + A.Val[P];
      if C = I then MaxDiag := Max(MaxDiag, Abs(A.Val[P]));
    end;
  end;
  { Cholesky linha a linha no envelope }
  for I := 0 to FN - 1 do
  begin
    if I and 255 = 0 then CheckCancel;
    RI := FStart[I] - FFirst[I];
    for J := FFirst[I] to I do
    begin
      RJ := FStart[J] - FFirst[J];
      K0 := Max(FFirst[I], FFirst[J]);
      S := FL[RI + J];
      if J = I then D0 := FL[RI + I];   { diagonal original da linha }
      PA := @FL[RI + K0];
      PB := @FL[RJ + K0];
      for K := K0 to J - 1 do
      begin
        S := S - PA^ * PB^;
        Inc(PA); Inc(PB);
      end;
      if J < I then
        FL[RI + J] := S / FL[RJ + J]
      else
      begin
        Piv := S;
        { pivo perto de zero em relacao a propria diagonal = mecanismo livre }
        if (Piv <= 1e-12 * Abs(D0)) or (Piv <= 1e-300) then
        begin
          FError := Format('Pivo não positivo no grau %d (nó %d, pivo %.3e, diagonal max %.3e): estrutura sem fixação suficiente ou material inválido',
            [FPerm[I], FPerm[I] div BlockSize, Piv, MaxDiag]);
          Exit(False);
        end;
        FL[RI + I] := Sqrt(Piv);
      end;
    end;
  end;
  Result := True;
end;

procedure TSkylineCholesky.Solve(const B: TDoubleArray; var X: TDoubleArray);
var
  Y: TDoubleArray;
  I, K: Integer;
  RI: Int64;
  S: Double;
begin
  SetLength(Y, FN);
  for I := 0 to FN - 1 do Y[I] := B[FPerm[I]];
  { L y = b }
  for I := 0 to FN - 1 do
  begin
    RI := FStart[I] - FFirst[I];
    S := Y[I];
    for K := FFirst[I] to I - 1 do S := S - FL[RI + K] * Y[K];
    Y[I] := S / FL[RI + I];
  end;
  { L^T x = y (por colunas) }
  for I := FN - 1 downto 0 do
  begin
    RI := FStart[I] - FFirst[I];
    Y[I] := Y[I] / FL[RI + I];
    for K := FFirst[I] to I - 1 do Y[K] := Y[K] - FL[RI + K] * Y[I];
  end;
  if Length(X) <> FN then SetLength(X, FN);
  for I := 0 to FN - 1 do X[FPerm[I]] := Y[I];
end;

{$IFDEF CPUX86_64}
initialization
  if AVXSupport then Dot33 := @Dot33AVX else Dot33 := @Dot33SSE;
{$ENDIF}
end.
