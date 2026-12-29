unit multicad_sketchpen;

{ MultiCAD - a caneta do esboco: um traco a mao livre vira poucas figuras que
  aceitam cota (linha, arco, circulo), e nao uma curva com centenas de pontos.

  1. traco que termina perto do comeco fecha (as sobras das pontas saem);
  2. separa nos cantos;
  3. cada pedaco: reta, senao arco, senao a menor sequencia dos dois. }

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  SysUtils, Math, multicad_types;

type
  TCadPenKind = (pkLine, pkArc, pkCircle);
  TCadPenShape = record
    Kind: TCadPenKind;
    A, B: TCadVec2;      { comeco e fim, no sentido do traco }
    C: TCadVec2;         { centro }
    R: Double;
    CCW: Boolean;
    Smooth: Boolean;     { segue a anterior sem canto }
  end;
  TCadPenShapes = array of TCadPenShape;
  TCadPenPoints = array of TCadVec2;

{ ATol: o que a mao erra (mm). Falso: traco curto demais }
function CadPenShapes(const ARaw: array of TCadVec2; ATol: Double; out AShapes: TCadPenShapes; out AClosed: Boolean): Boolean;
{ o traco fecha sozinho? }
function CadPenCloses(const ARaw: array of TCadVec2; ATol: Double): Boolean;

implementation

const
  STEPS = 60;           { amostras na diagonal do desenho }
  ARM = 3;              { amostras de cada lado para medir o canto }
  CORNER = 38;          { graus }
  LINE_ERR = 0.045;     { desvio aceito numa reta, sobre o comprimento }
  ARC_ERR = 0.045;
  ROUND_ERR = 0.10;     { desvio maximo do raio num circulo }

function Sub(const A, B: TCadVec2): TCadVec2; inline;
begin Result := V2(A.X - B.X, A.Y - B.Y); end;
function Dot(const A, B: TCadVec2): Double; inline;
begin Result := A.X * B.X + A.Y * B.Y; end;
function Cross(const A, B: TCadVec2): Double; inline;
begin Result := A.X * B.Y - A.Y * B.X; end;
function Len(const A: TCadVec2): Double; inline;
begin Result := Sqrt(A.X * A.X + A.Y * A.Y); end;
function Dist(const A, B: TCadVec2): Double; inline;
begin Result := Len(Sub(A, B)); end;
function Lerp(const A, B: TCadVec2; T: Double): TCadVec2; inline;
begin Result := V2(A.X + (B.X - A.X) * T, A.Y + (B.Y - A.Y) * T); end;
function Unit_(const A: TCadVec2): TCadVec2;
var L: Double;
begin L := Len(A); if L < 1E-12 then Result := V2(1, 0) else Result := V2(A.X / L, A.Y / L); end;

function PathLen(const P: TCadPenPoints): Double;
var I: Integer;
begin Result := 0; for I := 1 to High(P) do Result := Result + Dist(P[I - 1], P[I]); end;

function Diag(const P: TCadPenPoints): Double;
var I: Integer; X0, X1, Y0, Y1: Double;
begin
  if Length(P) = 0 then Exit(0);
  X0 := P[0].X; X1 := X0; Y0 := P[0].Y; Y1 := Y0;
  for I := 1 to High(P) do begin X0 := Min(X0, P[I].X); X1 := Max(X1, P[I].X); Y0 := Min(Y0, P[I].Y); Y1 := Max(Y1, P[I].Y); end;
  Result := Sqrt(Sqr(X1 - X0) + Sqr(Y1 - Y0));
end;

{ N trechos iguais ao longo do traco }
function Resample(const P: TCadPenPoints; N: Integer): TCadPenPoints;
var L, D, Acc, Want: Double; I, K: Integer;
begin
  Result := nil; SetLength(Result, N + 1); L := PathLen(P); Result[0] := P[0]; Acc := 0; I := 1;
  for K := 1 to N - 1 do
  begin
    Want := L * K / N;
    while (I < High(P)) and (Acc + Dist(P[I - 1], P[I]) < Want) do begin Acc := Acc + Dist(P[I - 1], P[I]); Inc(I); end;
    D := Dist(P[I - 1], P[I]); if D < 1E-12 then Result[K] := P[I] else Result[K] := Lerp(P[I - 1], P[I], EnsureRange((Want - Acc) / D, 0, 1));
  end;
  Result[N] := P[High(P)];
end;

{ tira o tremor da mao }
function Smoothed(const P: TCadPenPoints; ACyclic: Boolean): TCadPenPoints;
var I, N: Integer; A, B: TCadVec2;
begin
  Result := Copy(P); N := High(P);
  for I := 0 to N do
  begin
    if ACyclic then begin A := P[(I + N - 1) mod N]; B := P[(I + 1) mod N]; end
    else if (I = 0) or (I = N) then Continue
    else begin A := P[I - 1]; B := P[I + 1]; end;
    Result[I] := V2((A.X + 2 * P[I].X + B.X) / 4, (A.Y + 2 * P[I].Y + B.Y) / 4);
  end;
end;

{ onde o traco fecha: o par de pontos mais perto, um no comeco e outro no fim }
function Closing(const P: TCadPenPoints; ATol: Double; out AFrom, ATo: Integer): Boolean;
var I, J, N: Integer; Best, V, L, Near_: Double;
begin
  Result := False; AFrom := 0; ATo := High(P); N := High(P); if N < 8 then Exit;
  L := PathLen(P); Near_ := Max(2.5 * ATol, 0.07 * L); if L < 8 * ATol then Exit;
  Best := 1E300;
  for I := 0 to N div 6 do for J := N - N div 6 to N do
  begin
    { cortar pouco vale mais que chegar um nada mais perto }
    V := Dist(P[I], P[J]) + 0.25 * L / N * (I + N - J);
    if V < Best then begin Best := V; AFrom := I; ATo := J; end;
  end;
  Result := Dist(P[AFrom], P[ATo]) <= Near_;
end;

function Clean(const ARaw: array of TCadVec2): TCadPenPoints;
var I, N: Integer;
begin
  Result := nil; SetLength(Result, Length(ARaw)); N := 0;
  for I := 0 to High(ARaw) do if (N = 0) or (Dist(ARaw[I], Result[N - 1]) > 1E-9) then begin Result[N] := ARaw[I]; Inc(N); end;
  SetLength(Result, N);
end;

function CadPenCloses(const ARaw: array of TCadVec2; ATol: Double): Boolean;
var P: TCadPenPoints; A, B: Integer;
begin
  P := Clean(ARaw); Result := False; if (Length(P) < 3) or (PathLen(P) < 8 * ATol) then Exit;
  Result := Closing(Resample(P, 2 * STEPS), ATol, A, B);
end;

{ quanto o traco vira em P[I], em graus }
function Turn(const P: TCadPenPoints; I: Integer; ACyclic: Boolean): Double;
var N, A, B: Integer; U, V: TCadVec2;
begin
  N := High(P);
  if ACyclic then begin A := (I + N - ARM) mod N; B := (I + ARM) mod N; end
  else begin A := I - ARM; B := I + ARM; if (A < 0) or (B > N) then Exit(0); end;
  U := Sub(P[I], P[A]); V := Sub(P[B], P[I]); Result := Abs(RadToDeg(ArcTan2(Cross(U, V), Dot(U, V))));
end;

{ circulo por minimos quadrados }
function FitCircle(const P: TCadPenPoints; I0, I1: Integer; out C: TCadVec2; out R: Double): Boolean;
var I, N: Integer; MX, MY, SU, SV, Suu, Suv, Svv, Suz, Svz, D, Z, SR: Double;
begin
  Result := False; N := I1 - I0 + 1; if N < 3 then Exit;
  MX := 0; MY := 0; for I := I0 to I1 do begin MX := MX + P[I].X / N; MY := MY + P[I].Y / N; end;
  Suu := 0; Suv := 0; Svv := 0; Suz := 0; Svz := 0;
  for I := I0 to I1 do
  begin
    SU := P[I].X - MX; SV := P[I].Y - MY; Z := SU * SU + SV * SV;
    Suu := Suu + SU * SU; Suv := Suv + SU * SV; Svv := Svv + SV * SV; Suz := Suz + SU * Z; Svz := Svz + SV * Z;
  end;
  D := Suu * Svv - Suv * Suv; if Abs(D) < 1E-9 * Sqr(Suu + Svv) then Exit;
  C := V2(MX + (Suz * Svv - Svz * Suv) / (2 * D), MY + (Svz * Suu - Suz * Suv) / (2 * D));
  SR := 0; for I := I0 to I1 do SR := SR + Dist(P[I], C) / N; R := SR; Result := R > 1E-9;
end;

function LineOf(const A, B: TCadVec2): TCadPenShape;
begin
  Result := Default(TCadPenShape); Result.Kind := pkLine; Result.A := A; Result.B := B;
end;

function ArcOf(const A, B, C: TCadVec2; ACCW: Boolean): TCadPenShape;
begin
  Result := Default(TCadPenShape); Result.Kind := pkArc; Result.A := A; Result.B := B; Result.C := C; Result.R := Dist(A, C); Result.CCW := ACCW;
end;

{ graus percorridos, 0 a 360 }
function Sweep(const S: TCadPenShape): Double;
var A: Double;
begin
  A := ArcTan2(S.B.Y - S.C.Y, S.B.X - S.C.X) - ArcTan2(S.A.Y - S.C.Y, S.A.X - S.C.X); if not S.CCW then A := -A;
  while A < 0 do A := A + 2 * Pi; Result := RadToDeg(A);
end;

{ distancia de um ponto a figura }
function Off(const S: TCadPenShape; const P: TCadVec2): Double;
var L: Double; U: TCadVec2;
begin
  if S.Kind = pkLine then
  begin
    U := Sub(S.B, S.A); L := Len(U); if L < 1E-9 then Exit(Dist(P, S.A));
    Result := Abs(Cross(U, Sub(P, S.A))) / L;
  end
  else Result := Abs(Dist(P, S.C) - S.R);
end;

function Worst(const S: TCadPenShape; const P: TCadPenPoints; I0, I1: Integer; out AAt: Integer): Double;
var I: Integer; D: Double;
begin
  Result := 0; AAt := (I0 + I1) div 2;
  for I := I0 + 1 to I1 - 1 do begin D := Off(S, P[I]); if D > Result then begin Result := D; AAt := I; end; end;
end;

{ o traco vai de uma ponta a outra em linha reta, sem voltar }
function Straight(const P: TCadPenPoints; I0, I1: Integer; ATol, ABack: Double): Boolean;
var I: Integer; U: TCadVec2; T, Top: Double;
begin
  Result := Worst(LineOf(P[I0], P[I1]), P, I0, I1, I) <= ATol; if not Result then Exit;
  U := Unit_(Sub(P[I1], P[I0])); Top := 0;
  for I := I0 to I1 do begin T := Dot(U, Sub(P[I], P[I0])); if T < Top - ABack then Exit(False); Top := Max(Top, T); end;
  Result := Top <= Dist(P[I0], P[I1]) + ABack;
end;

{ arco pelas duas pontas, com o centro mais perto do que os pontos pedem }
function FitArc(const P: TCadPenPoints; I0, I1: Integer; out S: TCadPenShape): Boolean;
var C, M, N: TCadVec2; R, T, Area: Double; I: Integer;
begin
  Result := False; if (Dist(P[I0], P[I1]) < 1E-6) or not FitCircle(P, I0, I1, C, R) then Exit;
  M := Lerp(P[I0], P[I1], 0.5); N := Unit_(V2(P[I0].Y - P[I1].Y, P[I1].X - P[I0].X)); T := Dot(Sub(C, M), N);
  { virando para a esquerda, a area varrida a partir do centro e positiva }
  C := V2(M.X + N.X * T, M.Y + N.Y * T); Area := 0;
  for I := I0 + 1 to I1 do Area := Area + Cross(Sub(P[I - 1], C), Sub(P[I], C));
  S := ArcOf(P[I0], P[I1], C, Area > 0); Result := S.R > 1E-6;
end;

procedure Push(var L: TCadPenShapes; const S: TCadPenShape; ASmooth: Boolean);
begin
  SetLength(L, Length(L) + 1); L[High(L)] := S; L[High(L)].Smooth := ASmooth;
end;

{ curva livre: a menor sequencia de retas e arcos que acompanha o traco. As
  juncoes sao marcadas como lisas, e o esboco acerta a tangencia }
procedure Curve(const P: TCadPenPoints; I0, I1: Integer; ATol: Double; ASmooth: Boolean; var L: TCadPenShapes; out AFirst: Integer);
const MANY = 90;
var
  At_, From: array of Integer; Cost: array of Double; Pick: TCadPenShapes; Order: array of Integer; I, J, N, W: Integer; S: TCadPenShape; E, V: Double;
begin
  AFirst := I0; N := Min(MANY, I1 - I0); if N < 1 then Exit;
  At_ := nil; From := nil; Cost := nil; Pick := nil; Order := nil;
  SetLength(At_, N + 1); SetLength(From, N + 1); SetLength(Cost, N + 1); SetLength(Pick, N + 1);
  for I := 0 to N do At_[I] := I0 + (I1 - I0) * I div N;
  Cost[0] := 0;
  for J := 1 to N do
  begin
    Cost[J] := 1E300;
    for I := J - 1 downto 0 do
    begin
      S := LineOf(P[At_[I]], P[At_[J]]); E := Worst(S, P, At_[I], At_[J], W);
      if (E <= 0.7 * ATol) or (I = J - 1) then
      begin V := Cost[I] + 1 + 0.4 * E / ATol; if V < Cost[J] then begin Cost[J] := V; From[J] := I; Pick[J] := S; end; end;
      if (J - I > 3) and FitArc(P, At_[I], At_[J], S) and (Sweep(S) < 330) then
      begin
        E := Worst(S, P, At_[I], At_[J], W); V := Cost[I] + 1 + 0.4 * E / ATol;
        if (E <= ATol) and (V < Cost[J]) then begin Cost[J] := V; From[J] := I; Pick[J] := S; end;
      end;
    end;
  end;
  J := N; while J > 0 do begin SetLength(Order, Length(Order) + 1); Order[High(Order)] := J; J := From[J]; end;
  AFirst := At_[Order[High(Order)]];
  for I := High(Order) downto 0 do Push(L, Pick[Order[I]], ASmooth or (I < High(Order)));
end;

{ um pedaco entre dois cantos }
procedure Piece(const P: TCadPenPoints; I0, I1: Integer; ATol: Double; var L: TCadPenShapes);
var S: TCadPenShape; Path: Double; I, K: Integer;
begin
  if I1 <= I0 then Exit;
  Path := 0; for I := I0 + 1 to I1 do Path := Path + Dist(P[I - 1], P[I]);
  S := LineOf(P[I0], P[I1]);
  if Straight(P, I0, I1, Max(0.8 * ATol, LINE_ERR * Path), ATol) then begin Push(L, S, False); Exit; end;
  if FitArc(P, I0, I1, S) and (Worst(S, P, I0, I1, K) <= Max(0.6 * ATol, ARC_ERR * Path)) and
    (Abs(S.R * DegToRad(Sweep(S)) - Path) < 0.2 * Path) then begin Push(L, S, False); Exit; end;
  Curve(P, I0, I1, Max(0.6 * ATol, 0.007 * Path), False, L, K);
end;

{ a reta do meio de um pedaco: as pontas dele arredondam na mao }
function Middle(const P: TCadPenPoints; I0, I1: Integer; out M, D: TCadVec2): Boolean;
var I, N, A, B: Integer; Sxx, Sxy, Syy, T, W: Double; U: TCadVec2;
begin
  Result := False; N := Max(1, (I1 - I0) div 6); A := I0 + N; B := I1 - N; if B - A < 3 then Exit;
  M := V2(0, 0); for I := A to B do M := V2(M.X + P[I].X / (B - A + 1), M.Y + P[I].Y / (B - A + 1));
  Sxx := 0; Sxy := 0; Syy := 0;
  for I := A to B do begin U := Sub(P[I], M); Sxx := Sxx + U.X * U.X; Sxy := Sxy + U.X * U.Y; Syy := Syy + U.Y * U.Y; end;
  T := 0.5 * ArcTan2(2 * Sxy, Sxx - Syy); D := V2(Cos(T), Sin(T)); W := 0;
  for I := A to B do W := Max(W, Abs(Cross(D, Sub(P[I], M))));
  Result := W < 0.05 * Dist(P[A], P[B]);
end;

{ poe os cantos onde as retas vizinhas se cruzam }
procedure Sharpen(var P: TCadPenPoints; const ACut: array of Integer; AClosed: Boolean);
var I, B, N: Integer; M0, M1, D0, D1, Q: TCadVec2; X, S: Double; New: TCadPenPoints;
begin
  N := High(ACut); New := nil; SetLength(New, N + 1); for I := 0 to N do New[I] := P[ACut[I]];
  for I := 0 to N - 1 do
  begin
    if I > 0 then B := I - 1 else if AClosed then B := N - 1 else Continue;
    if not Middle(P, ACut[B], ACut[B + 1], M0, D0) or not Middle(P, ACut[I], ACut[I + 1], M1, D1) then Continue;
    X := Cross(D0, D1); if Abs(X) < 0.3 then Continue;
    S := Cross(Sub(M1, M0), D1) / X; Q := V2(M0.X + D0.X * S, M0.Y + D0.Y * S);
    if Dist(Q, P[ACut[I]]) < 0.08 * Diag(P) then New[I] := Q;
  end;
  if AClosed then New[N] := New[0];
  for I := 0 to N do P[ACut[I]] := New[I];
end;

function CadPenShapes(const ARaw: array of TCadVec2; ATol: Double; out AShapes: TCadPenShapes; out AClosed: Boolean): Boolean;
var
  P, Q: TCadPenPoints; Cut: array of Integer; T: array of Double; I, J, K, N, A, B, Bad: Integer; S: TCadPenShape; C: TCadVec2; R, E: Double; Top: Boolean;
begin
  AShapes := nil; AClosed := False; Result := False;
  P := Clean(ARaw); if (Length(P) < 2) or (PathLen(P) < 2 * ATol) or (Diag(P) < 1E-6) then Exit;
  Q := Resample(P, 2 * STEPS);
  if (Length(P) > 2) and Closing(Q, ATol, A, B) then
  begin
    AClosed := True; P := Copy(Q, A, B - A + 1); SetLength(P, Length(P) + 1); P[High(P)] := P[0]; P := Clean(P);
  end;
  N := EnsureRange(Round(PathLen(P) / Max(Diag(P) / STEPS, 0.4 * ATol)), 16, 900); P := Smoothed(Smoothed(Resample(P, N), AClosed), AClosed);
  { cantos }
  T := nil; SetLength(T, N + 1); for I := 0 to N do T[I] := Turn(P, I, AClosed);
  Cut := nil;
  for I := 0 to N - 1 do
  begin
    if T[I] < CORNER then Continue;
    Top := True;
    for J := -ARM to ARM do
    begin
      K := I + J; if AClosed then K := (K + N) mod N else if (K < 0) or (K > N) then Continue;
      if (T[K] > T[I]) or ((T[K] = T[I]) and (J < 0)) then Top := False;
    end;
    if Top then begin SetLength(Cut, Length(Cut) + 1); Cut[High(Cut)] := I; end;
  end;
  if AClosed then
  begin
    if Length(Cut) < 2 then
    begin
      if (Length(Cut) = 0) and FitCircle(P, 0, N - 1, C, R) then
      begin
        E := 0; for I := 0 to N - 1 do E := Max(E, Abs(Dist(P[I], C) - R));
        if E <= Max(ATol, ROUND_ERR * R) then
        begin S := Default(TCadPenShape); S.Kind := pkCircle; S.C := C; S.R := R; Push(AShapes, S, False); Exit(True); end;
      end;
      { curva fechada sem canto, ou com um so: gota. Sem canto, comeca onde uma
        figura termina, para nao partir uma em duas }
      E := Max(0.6 * ATol, 0.005 * PathLen(P)); B := 0; if Length(Cut) = 1 then B := Cut[0] else begin Curve(P, 0, N, E, True, AShapes, B); AShapes := nil; end;
      Q := Copy(P); for I := 0 to N do P[I] := Q[(B + I) mod N]; P[N] := P[0];
      Curve(P, 0, N, E, Length(Cut) = 0, AShapes, K);
      Exit(Length(AShapes) > 0);
    end;
    { comeca num canto }
    Q := Copy(P); A := Cut[0]; for I := 0 to N do P[I] := Q[(A + I) mod N]; P[N] := P[0];
    for I := 0 to High(Cut) do Cut[I] := Cut[I] - A;
    SetLength(Cut, Length(Cut) + 1); Cut[High(Cut)] := N;
  end
  else
  begin
    SetLength(Cut, Length(Cut) + 2); for I := High(Cut) - 1 downto 1 do Cut[I] := Cut[I - 1]; Cut[0] := 0; Cut[High(Cut)] := N;
  end;
  { canto que era tremor: tirando ele, os dois lados sao uma reta }
  repeat
    Bad := -1;
    for I := 1 to High(Cut) - 1 do
    begin
      if AClosed and (Length(Cut) <= 4) then Break;
      E := Dist(P[Cut[I - 1]], P[Cut[I + 1]]);
      if (E > 0) and Straight(P, Cut[I - 1], Cut[I + 1], Max(0.8 * ATol, 0.03 * E), ATol) then begin Bad := I; Break; end;
    end;
    if Bad > 0 then begin for I := Bad to High(Cut) - 1 do Cut[I] := Cut[I + 1]; SetLength(Cut, Length(Cut) - 1); end;
  until Bad < 0;
  Sharpen(P, Cut, AClosed);
  for I := 1 to High(Cut) do Piece(P, Cut[I - 1], Cut[I], ATol, AShapes);
  Result := Length(AShapes) > 0;
end;

end.
