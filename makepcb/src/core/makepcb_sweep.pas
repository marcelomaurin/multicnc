unit makepcb_sweep;

{ Triangulacao por varredura (Hertel-Mehlhorn) para contornos com centenas de
  furos: placa e plano de cobre. Coordenadas inteiras (0,01 micrometro), sem
  tolerancias: furos alinhados, comuns em placas, nao confundem o resultado.

  Externo anti-horario, furos horarios. Usa todos os vertices e so eles, para a
  malha fechar com as laterais. Devolve False quando o contorno se toca ou se
  cruza; quem chama decide o que fazer. }

{$mode objfpc}{$H+}

interface

uses
  Math, multicad_types, multicad_triangulate;

{ Pts: externo seguido dos furos }
function MPSweepTriangulate(const Outer: TCadPoly2; const Holes: TCadPoly2Array;
  out Pts: TCadPoly2; out Tris: TCadTriIdxArray): Boolean;

implementation

const
  GRID = 100000;

type
  { faixa interna entre duas arestas ativas; a aresta e o vertice em que comeca
    no sentido do contorno. Chain: do lado de baixo ao de cima, ja triangulado
    a esquerda; Last = vertice mais recente, visivel de toda a faixa. }
  TBand = record
    Lo, Up, Last: Integer;
    Chain: array of Integer;
  end;

function MPSweepTriangulate(const Outer: TCadPoly2; const Holes: TCadPoly2Array;
  out Pts: TCadPoly2; out Tris: TCadTriIdxArray): Boolean;
var
  X, Y: array of Int64;
  Prv, Nxt, Order: array of Integer;
  Band: array of TBand;
  N, NB, NT, I, V, P, Q, A, B: Integer;
  Bad, PR, QR: Boolean;
  Area: Int64;

  function Cross(A1, B1, C1: Integer): Int64;
  begin
    Result := (X[B1] - X[A1]) * (Y[C1] - Y[A1]) - (Y[B1] - Y[A1]) * (X[C1] - X[A1]);
  end;

  function Before(A1, B1: Integer): Boolean;
  begin
    if X[A1] <> X[B1] then Exit(X[A1] < X[B1]);
    if Y[A1] <> Y[B1] then Exit(Y[A1] < Y[B1]);
    Result := A1 < B1;
  end;

  procedure Sort(L, R: Integer);
  var
    I1, J1, M, T: Integer;
  begin
    if L >= R then Exit;
    I1 := L; J1 := R;
    M := Order[(L + R) div 2];
    repeat
      while Before(Order[I1], M) do Inc(I1);
      while Before(M, Order[J1]) do Dec(J1);
      if I1 <= J1 then
      begin
        T := Order[I1]; Order[I1] := Order[J1]; Order[J1] := T;
        Inc(I1); Dec(J1);
      end;
    until I1 > J1;
    Sort(L, J1);
    Sort(I1, R);
  end;

  procedure AddLoop(const Poly: TCadPoly2);
  var
    K, S, L: Integer;
  begin
    S := N;
    L := Length(Poly);
    for K := 0 to L - 1 do
    begin
      Pts[N] := Poly[K];
      X[N] := Round(Poly[K].X * GRID);
      Y[N] := Round(Poly[K].Y * GRID);
      Prv[N] := S + (K + L - 1) mod L;
      Nxt[N] := S + (K + 1) mod L;
      Order[N] := N;
      Inc(N);
    end;
    for K := S to N - 1 do Area := Area + X[K] * Y[Nxt[K]] - X[Nxt[K]] * Y[K];
  end;

  procedure Emit(A1, B1, C1: Integer);
  begin
    if NT > High(Tris) then begin Bad := True; Exit; end;
    Tris[NT].A := A1; Tris[NT].B := B1; Tris[NT].C := C1;
    Inc(NT);
    Area := Area - Cross(A1, B1, C1);
  end;

  procedure AddLower(var T: TBand; V1: Integer);
  var
    K: Integer;
  begin
    K := 0;
    while (K < High(T.Chain)) and (Cross(T.Chain[K], V1, T.Chain[K + 1]) > 0) do
    begin
      Emit(T.Chain[K], V1, T.Chain[K + 1]);
      Inc(K);
    end;
    { K e o primeiro que fica }
    if K = 0 then Insert([V1], T.Chain, 0)
    else
    begin
      Delete(T.Chain, 0, K - 1);
      T.Chain[0] := V1;
    end;
    T.Last := 0;
  end;

  procedure AddUpper(var T: TBand; V1: Integer);
  var
    K: Integer;
  begin
    K := High(T.Chain);
    while (K > 0) and (Cross(V1, T.Chain[K], T.Chain[K - 1]) > 0) do
    begin
      Emit(V1, T.Chain[K], T.Chain[K - 1]);
      Dec(K);
    end;
    SetLength(T.Chain, K + 2);
    T.Chain[K + 1] := V1;
    T.Last := K + 1;
  end;

  function FindLo(E: Integer): Integer;
  begin
    for Result := 0 to NB - 1 do if Band[Result].Lo = E then Exit;
    Result := -1;
  end;

  function FindUp(E: Integer): Integer;
  begin
    for Result := 0 to NB - 1 do if Band[Result].Up = E then Exit;
    Result := -1;
  end;

  procedure Drop(K: Integer);
  begin
    Dec(NB);
    if K <> NB then Band[K] := Band[NB];
    Band[NB].Chain := nil;
  end;

  function NewBand(ALo, AUp: Integer): Integer;
  begin
    if NB > High(Band) then SetLength(Band, 2 * NB + 8);
    Result := NB;
    Inc(NB);
    Band[Result].Lo := ALo;
    Band[Result].Up := AUp;
    Band[Result].Last := 0;
    Band[Result].Chain := nil;
  end;

  { dentro da faixa: acima da aresta de baixo e abaixo da de cima }
  function FindInside(V1: Integer): Integer;
  begin
    for Result := 0 to NB - 1 do
      if (Cross(Band[Result].Lo, Nxt[Band[Result].Lo], V1) > 0) and
        (Cross(Band[Result].Up, Nxt[Band[Result].Up], V1) > 0) then Exit;
    Result := -1;
  end;

  procedure Close(var T: TBand; V1: Integer);
  var
    K: Integer;
  begin
    AddLower(T, V1);
    for K := High(T.Chain) downto 2 do
    begin
      if Cross(V1, T.Chain[K], T.Chain[K - 1]) < 0 then Bad := True;
      Emit(V1, T.Chain[K], T.Chain[K - 1]);
    end;
  end;

begin
  Result := False;
  Pts := nil;
  Tris := nil;
  N := Length(Outer);
  if N < 3 then Exit;
  for I := 0 to High(Holes) do
  begin
    if Length(Holes[I]) < 3 then Exit;
    Inc(N, Length(Holes[I]));
  end;
  SetLength(Pts, N);
  X := nil; Y := nil; Prv := nil; Nxt := nil; Order := nil; Band := nil;
  SetLength(X, N); SetLength(Y, N);
  SetLength(Prv, N); SetLength(Nxt, N); SetLength(Order, N);
  SetLength(Tris, N + 2 * Length(Holes) - 2);
  N := 0; NB := 0; NT := 0; Area := 0; Bad := False;
  AddLoop(Outer);
  for I := 0 to High(Holes) do AddLoop(Holes[I]);
  Sort(0, N - 1);
  for I := 1 to N - 1 do
    if (X[Order[I]] = X[Order[I - 1]]) and (Y[Order[I]] = Y[Order[I - 1]]) then Exit;

  for I := 0 to N - 1 do
  begin
    V := Order[I];
    P := Prv[V];
    Q := Nxt[V];
    PR := Before(V, P);
    QR := Before(V, Q);
    if PR and QR then
    begin
      if Cross(V, Q, P) > 0 then
      begin
        A := NewBand(V, P);
        SetLength(Band[A].Chain, 1);
        Band[A].Chain[0] := V;
      end
      else
      begin
        A := FindInside(V);
        if A < 0 then Exit;
        B := NewBand(V, Band[A].Up);
        Band[B].Chain := Copy(Band[A].Chain, Band[A].Last, MaxInt);
        SetLength(Band[A].Chain, Band[A].Last + 1);
        Band[A].Up := P;
        AddUpper(Band[A], V);
        AddLower(Band[B], V);
      end;
    end
    else if not PR and not QR then
    begin
      A := FindUp(V);
      B := FindLo(P);
      if (A < 0) or (B < 0) then Exit;
      if A = B then
      begin
        Close(Band[A], V);
        Drop(A);
      end
      else
      begin
        AddUpper(Band[A], V);
        AddLower(Band[B], V);
        Band[A].Chain := Concat(Band[A].Chain, Copy(Band[B].Chain, 1, MaxInt));
        Band[A].Up := Band[B].Up;
        Drop(B);
      end;
    end
    else if QR then
    begin
      A := FindLo(P);
      if A < 0 then Exit;
      AddLower(Band[A], V);
      Band[A].Lo := V;
    end
    else
    begin
      A := FindUp(V);
      if A < 0 then Exit;
      AddUpper(Band[A], V);
      Band[A].Up := P;
    end;
    if Bad then Exit;
  end;
  Result := (NB = 0) and (NT = Length(Tris)) and (Area = 0);
end;

end.
