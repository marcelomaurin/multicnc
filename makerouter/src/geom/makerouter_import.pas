unit makerouter_import;

{ Importacao de vetores DXF e SVG para o MakeRouter (sem LCL: roda nos testes
  de nucleo).

  DXF (texto ASCII, secao ENTITIES):
    LINE, LWPOLYLINE (com bulge = arco), POLYLINE/VERTEX/SEQEND, CIRCLE, ARC,
    ELLIPSE, SPLINE (B-spline/NURBS por de Boor; so pontos de ajuste vira
    polilinha) e POINT ignorado. Unidade pelo $INSUNITS do cabecalho
    (1 pol, 4 mm, 5 cm, 6 m; ausente = mm). Extrusao (0,0,-1) espelha X.
    INSERT (blocos), TEXT/MTEXT, HATCH e DIMENSION sao ignorados com aviso.
  SVG:
    path (M L H V C S Q T A Z, absolutos e relativos), rect (rx/ry), circle,
    ellipse, line, polyline, polygon; transform (matrix, translate, scale,
    rotate, skewX, skewY) acumulado pelos grupos; width/height com unidade
    (mm, cm, in, pt, pc, px a 96 dpi) e viewBox (xMidYMid meet). Y do SVG
    cresce para baixo: convertido para Y para cima. text, image e use sao
    ignorados com aviso (converta texto em curvas antes).

  Trechos abertos cujas pontas coincidem (0,01 mm) sao emendados; o que fecha
  vira contorno fechado. Assim um contorno desenhado com LINE/ARC soltos no CAD
  vira uma forma fechada usavel em perfil, bolsao e V-Carve. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, laserpcb_geom, makerouter_types, makerouter_project;

const
  MR_IMPORT_TOL = 0.01;      { erro de corda das curvas e emenda das pontas (mm) }

type
  TMRIdArray = array of Integer;
  TDoubleArrayMR = array of Double;

  TMRImportResult = record
    Paths: TLPPaths;          { mm, Y para cima; fechados repetem o 1o ponto }
    Closed: array of Boolean;
    Warnings: string;         { linhas separadas por LineEnding }
    Units: string;
  end;

function MRImportDXFText(const S: string): TMRImportResult;
function MRImportSVGText(const S: string): TMRImportResult;
{ escolhe pelo sufixo (.dxf / .svg) }
function MRImportFile(const FileName: string): TMRImportResult;
{ emenda trechos abertos com pontas coincidentes (Tol em mm) }
procedure MRJoinOpenPaths(var R: TMRImportResult; Tol: Double);
{ cria uma polilinha por caminho. Se o desenho cabe no material fica onde
  esta; senao e centralizado. Devolve os Ids criados e um resumo em Msg. }
function MRAddImportToProject(P: TMRProject; const R: TMRImportResult;
  const BaseName: string; out Msg: string): TMRIdArray;

implementation

uses DOM, XMLRead;

var
  InvFS: TFormatSettings;

procedure AddWarn(var R: TMRImportResult; const W: string);
begin
  if Pos(W, R.Warnings) > 0 then Exit;
  if R.Warnings <> '' then R.Warnings := R.Warnings + LineEnding;
  R.Warnings := R.Warnings + W;
end;

procedure AddResultPath(var R: TMRImportResult; const P: TLPPath; IsClosed: Boolean);
var Q: TLPPath; I: Integer;
begin
  Q := nil;
  { tira pontos repetidos seguidos }
  for I := 0 to High(P) do
    if (Length(Q) = 0) or (LPDist(Q[High(Q)], P[I]) > 1e-7) then LPAddPoint(Q, P[I].X, P[I].Y);
  if Length(Q) < 2 then Exit;
  if IsClosed then
  begin
    if Length(Q) < 3 then IsClosed := False
    else if LPDist(Q[0], Q[High(Q)]) > 1e-7 then LPAddPoint(Q, Q[0].X, Q[0].Y);
  end;
  LPAddPath(R.Paths, Q);
  SetLength(R.Closed, Length(R.Paths));
  R.Closed[High(R.Closed)] := IsClosed;
end;

function NumOf(const S: string; Def: Double): Double;
var V: Double;
begin
  if TryStrToFloat(Trim(S), V, InvFS) and MRFinite(V) then Result := V else Result := Def;
end;

procedure ArcPoints(var P: TLPPath; CX, CY, R, A0, Sweep: Double; SkipFirst: Boolean);
var N, J, J0: Integer; T: Double;
begin
  N := Max(2, LPArcSegments(Abs(R), Abs(Sweep), MR_IMPORT_TOL));
  if SkipFirst then J0 := 1 else J0 := 0;
  for J := J0 to N do
  begin
    T := A0 + Sweep * J / N;
    LPAddPoint(P, CX + R * Cos(T), CY + R * Sin(T));
  end;
end;

{ arco entre A e B com bulge (tan de 1/4 do angulo, positivo = anti-horario) }
procedure BulgeTo(var P: TLPPath; const A, B: TLPPoint; Bulge: Double);
var C, D, H, Theta, CX, CY, R, A0: Double;
begin
  C := LPDist(A, B);
  if (Abs(Bulge) < 1e-9) or (C < 1e-9) then
  begin
    LPAddPoint(P, B.X, B.Y);
    Exit;
  end;
  Theta := 4 * ArcTan(Bulge);
  { distancia do meio da corda ao centro, a esquerda de A->B }
  H := C * (1 - Bulge * Bulge) / (4 * Bulge);
  D := C;
  CX := (A.X + B.X) / 2 - (B.Y - A.Y) / D * H;
  CY := (A.Y + B.Y) / 2 + (B.X - A.X) / D * H;
  R := Hypot(A.X - CX, A.Y - CY);
  A0 := ArcTan2(A.Y - CY, A.X - CX);
  ArcPoints(P, CX, CY, R, A0, Theta, True);
  P[High(P)] := B;
end;

{ ---------------- emenda ---------------- }

procedure MRJoinOpenPaths(var R: TMRImportResult; Tol: Double);
var Open: TLPPaths; Used: array of Boolean; I, J, K: Integer; Cur, Q: TLPPath;
  Grew: Boolean; OutR: TMRImportResult;
  procedure Append(var Dst: TLPPath; const Src: TLPPath; Rev: Boolean);
  var M: Integer;
  begin
    if Rev then
      for M := High(Src) - 1 downto 0 do LPAddPoint(Dst, Src[M].X, Src[M].Y)
    else
      for M := 1 to High(Src) do LPAddPoint(Dst, Src[M].X, Src[M].Y);
  end;
begin
  OutR := Default(TMRImportResult);
  OutR.Warnings := R.Warnings;
  OutR.Units := R.Units;
  Open := nil;
  for I := 0 to High(R.Paths) do
    if R.Closed[I] then AddResultPath(OutR, R.Paths[I], True)
    else LPAddPath(Open, R.Paths[I]);
  SetLength(Used, Length(Open));
  for I := 0 to High(Open) do
  begin
    if Used[I] then Continue;
    Used[I] := True;
    Cur := Copy(Open[I]);
    repeat
      Grew := False;
      for J := 0 to High(Open) do
      begin
        if Used[J] then Continue;
        Q := Open[J];
        K := High(Cur);
        if LPDist(Cur[K], Q[0]) <= Tol then Append(Cur, Q, False)
        else if LPDist(Cur[K], Q[High(Q)]) <= Tol then Append(Cur, Q, True)
        else if LPDist(Cur[0], Q[High(Q)]) <= Tol then
        begin
          Q := Copy(Q); Append(Q, Cur, False); Cur := Q;
        end
        else if LPDist(Cur[0], Q[0]) <= Tol then
        begin
          Q := LPReversed(Q); Append(Q, Cur, False); Cur := Q;
        end
        else Continue;
        Used[J] := True;
        Grew := True;
        if (Length(Cur) > 3) and (LPDist(Cur[0], Cur[High(Cur)]) <= Tol) then Break;
      end;
    until not Grew or ((Length(Cur) > 3) and (LPDist(Cur[0], Cur[High(Cur)]) <= Tol));
    if (Length(Cur) > 3) and (LPDist(Cur[0], Cur[High(Cur)]) <= Tol) then
    begin
      Cur[High(Cur)] := Cur[0];
      AddResultPath(OutR, Cur, True);
    end
    else AddResultPath(OutR, Cur, False);
  end;
  R := OutR;
end;

{ ---------------- DXF ---------------- }

type
  TDXFReader = class
  public
    Codes: array of Integer;
    Values: array of string;
    Pos: Integer;
    procedure Load(const S: string);
    function Eof: Boolean;
  end;

procedure TDXFReader.Load(const S: string);
var L: TStringList; I, N, C: Integer;
begin
  L := TStringList.Create;
  try
    L.Text := S;
    N := 0;
    SetLength(Codes, L.Count div 2 + 1);
    SetLength(Values, L.Count div 2 + 1);
    I := 0;
    while I + 1 < L.Count do
    begin
      if TryStrToInt(Trim(L[I]), C) then
      begin
        Codes[N] := C;
        Values[N] := Trim(L[I + 1]);
        Inc(N);
        Inc(I, 2);
      end
      else Inc(I);   { linha solta: tenta ressincronizar }
    end;
    SetLength(Codes, N);
    SetLength(Values, N);
  finally
    L.Free;
  end;
  Pos := 0;
end;

function TDXFReader.Eof: Boolean;
begin
  Result := Pos >= Length(Codes);
end;

type
  { grupos de uma entidade (codigo -> valores na ordem) }
  TEntity = record
    Kind: string;
    Codes: array of Integer;
    Values: array of string;
  end;

function EntNum(const E: TEntity; Code: Integer; Def: Double): Double;
var I: Integer;
begin
  for I := 0 to High(E.Codes) do
    if E.Codes[I] = Code then Exit(NumOf(E.Values[I], Def));
  Result := Def;
end;

function EntInt(const E: TEntity; Code, Def: Integer): Integer;
var I: Integer;
begin
  for I := 0 to High(E.Codes) do
    if E.Codes[I] = Code then Exit(StrToIntDef(E.Values[I], Def));
  Result := Def;
end;

function EntAll(const E: TEntity; Code: Integer): TDoubleArrayMR;
var I, N: Integer;
begin
  Result := nil;
  N := 0;
  for I := 0 to High(E.Codes) do
    if E.Codes[I] = Code then
    begin
      SetLength(Result, N + 1);
      Result[N] := NumOf(E.Values[I], 0);
      Inc(N);
    end;
end;

{ bulge (42) pertence ao vertice (10) que o precede na ordem dos grupos }
function BulgesByOrder(const E: TEntity; Count: Integer): TDoubleArrayMR;
var I, N: Integer;
begin
  Result := nil;
  SetLength(Result, Count);
  N := -1;
  for I := 0 to High(E.Codes) do
    if E.Codes[I] = 10 then Inc(N)
    else if (E.Codes[I] = 42) and (N >= 0) and (N < Count) then Result[N] := NumOf(E.Values[I], 0);
end;

function BSplinePoints(Degree: Integer; const Knots, CX, CY, W: TDoubleArrayMR;
  Samples: Integer): TLPPath;
var N, I, K, S, R, J: Integer; U, U0, U1, A, Den: Double;
  DX, DY, DW: array of Double;
begin
  Result := nil;
  N := Length(CX);
  if (N < Degree + 1) or (Length(Knots) <> N + Degree + 1) then Exit;
  U0 := Knots[Degree]; U1 := Knots[N];
  if U1 <= U0 then Exit;
  SetLength(DX, Degree + 1); SetLength(DY, Degree + 1); SetLength(DW, Degree + 1);
  for S := 0 to Samples do
  begin
    U := U0 + (U1 - U0) * S / Samples;
    { vao K com Knots[K] <= U < Knots[K+1] }
    K := Degree;
    while (K < N - 1) and (U >= Knots[K + 1]) do Inc(K);
    for J := 0 to Degree do
    begin
      I := K - Degree + J;
      DW[J] := W[I];
      DX[J] := CX[I] * W[I];
      DY[J] := CY[I] * W[I];
    end;
    for R := 1 to Degree do
      for J := Degree downto R do
      begin
        I := K - Degree + J;
        Den := Knots[I + Degree - R + 1] - Knots[I];
        if Abs(Den) < 1e-12 then A := 0 else A := (U - Knots[I]) / Den;
        DX[J] := (1 - A) * DX[J - 1] + A * DX[J];
        DY[J] := (1 - A) * DY[J - 1] + A * DY[J];
        DW[J] := (1 - A) * DW[J - 1] + A * DW[J];
      end;
    if Abs(DW[Degree]) < 1e-12 then Continue;
    LPAddPoint(Result, DX[Degree] / DW[Degree], DY[Degree] / DW[Degree]);
  end;
end;

procedure MirrorX(var P: TLPPath);
var I: Integer;
begin
  for I := 0 to High(P) do P[I].X := -P[I].X;
end;

procedure DXFEntity(var R: TMRImportResult; const E: TEntity; Scale: Double);
var P: TLPPath; X, Y, Rad, A0, A1, Sweep, MX, MY, Ratio, T0, T1, T: Double;
  Xs, Ys, Bs, Knots, W, FX, FY: TDoubleArrayMR; I, N, Flags, Deg: Integer;
  IsClosed: Boolean;
begin
  P := nil;
  IsClosed := False;
  if E.Kind = 'LINE' then
  begin
    LPAddPoint(P, EntNum(E, 10, 0), EntNum(E, 20, 0));
    LPAddPoint(P, EntNum(E, 11, 0), EntNum(E, 21, 0));
  end
  else if E.Kind = 'CIRCLE' then
  begin
    Rad := EntNum(E, 40, 0);
    if Rad <= 0 then Exit;
    P := LPCircle(EntNum(E, 10, 0), EntNum(E, 20, 0), Rad, MR_IMPORT_TOL / Scale);
    IsClosed := True;
  end
  else if E.Kind = 'ARC' then
  begin
    Rad := EntNum(E, 40, 0);
    if Rad <= 0 then Exit;
    A0 := DegToRad(EntNum(E, 50, 0)); A1 := DegToRad(EntNum(E, 51, 360));
    Sweep := A1 - A0;
    while Sweep <= 0 do Sweep := Sweep + 2 * Pi;
    ArcPoints(P, EntNum(E, 10, 0), EntNum(E, 20, 0), Rad, A0, Sweep, False);
  end
  else if E.Kind = 'ELLIPSE' then
  begin
    X := EntNum(E, 10, 0); Y := EntNum(E, 20, 0);
    MX := EntNum(E, 11, 1); MY := EntNum(E, 21, 0);
    Ratio := EntNum(E, 40, 1);
    T0 := EntNum(E, 41, 0); T1 := EntNum(E, 42, 2 * Pi);
    Sweep := T1 - T0;
    while Sweep <= 0 do Sweep := Sweep + 2 * Pi;
    IsClosed := Abs(Sweep - 2 * Pi) < 1e-6;
    N := Max(8, LPArcSegments(Hypot(MX, MY), Sweep, MR_IMPORT_TOL / Scale));
    for I := 0 to N do
    begin
      T := T0 + Sweep * I / N;
      LPAddPoint(P, X + MX * Cos(T) - Ratio * MY * Sin(T), Y + MY * Cos(T) + Ratio * MX * Sin(T));
    end;
  end
  else if E.Kind = 'LWPOLYLINE' then
  begin
    Flags := EntInt(E, 70, 0);
    IsClosed := (Flags and 1) <> 0;
    Xs := EntAll(E, 10); Ys := EntAll(E, 20);
    Bs := BulgesByOrder(E, Length(Xs));
    N := Min(Length(Xs), Length(Ys));
    if N < 2 then Exit;
    LPAddPoint(P, Xs[0], Ys[0]);
    for I := 1 to N - 1 do BulgeTo(P, LPPoint(Xs[I - 1], Ys[I - 1]), LPPoint(Xs[I], Ys[I]), Bs[I - 1]);
    if IsClosed then BulgeTo(P, LPPoint(Xs[N - 1], Ys[N - 1]), LPPoint(Xs[0], Ys[0]), Bs[N - 1]);
  end
  else if E.Kind = 'POLYLINE' then
  begin
    { montado pelo leitor: 10/20/42 dos VERTEX em ordem, 70 do cabecalho }
    Flags := EntInt(E, 70, 0);
    if (Flags and (16 or 64)) <> 0 then
    begin
      AddWarn(R, 'DXF: malha/face POLYLINE 3D ignorada');
      Exit;
    end;
    IsClosed := (Flags and 1) <> 0;
    Xs := EntAll(E, 10); Ys := EntAll(E, 20);
    Bs := BulgesByOrder(E, Length(Xs));
    N := Min(Length(Xs), Length(Ys));
    if N < 2 then Exit;
    LPAddPoint(P, Xs[0], Ys[0]);
    for I := 1 to N - 1 do BulgeTo(P, LPPoint(Xs[I - 1], Ys[I - 1]), LPPoint(Xs[I], Ys[I]), Bs[I - 1]);
    if IsClosed then BulgeTo(P, LPPoint(Xs[N - 1], Ys[N - 1]), LPPoint(Xs[0], Ys[0]), Bs[N - 1]);
  end
  else if E.Kind = 'SPLINE' then
  begin
    Flags := EntInt(E, 70, 0);
    Deg := EntInt(E, 71, 3);
    Knots := EntAll(E, 40); Xs := EntAll(E, 10); Ys := EntAll(E, 20); W := EntAll(E, 41);
    if Length(W) <> Length(Xs) then
    begin
      SetLength(W, Length(Xs));
      for I := 0 to High(W) do W[I] := 1;
    end;
    if (Deg >= 1) and (Length(Xs) = Length(Ys)) and (Length(Xs) > Deg) then
      P := BSplinePoints(Deg, Knots, Xs, Ys, W, EnsureRange(Length(Xs) * 12, 24, 4000));
    if Length(P) < 2 then
    begin
      FX := EntAll(E, 11); FY := EntAll(E, 21);
      N := Min(Length(FX), Length(FY));
      for I := 0 to N - 1 do LPAddPoint(P, FX[I], FY[I]);
      if N >= 2 then AddWarn(R, 'DXF: SPLINE so com pontos de ajuste virou polilinha');
    end;
    IsClosed := ((Flags and 1) <> 0) or ((Length(P) > 3) and (LPDist(P[0], P[High(P)]) < 1e-6));
  end
  else if (E.Kind = 'INSERT') then
  begin
    AddWarn(R, 'DXF: blocos (INSERT) ignorados; explodir os blocos no CAD');
    Exit;
  end
  else if (E.Kind = 'TEXT') or (E.Kind = 'MTEXT') then
  begin
    AddWarn(R, 'DXF: texto ignorado; converta o texto em curvas no CAD');
    Exit;
  end
  else if (E.Kind = 'HATCH') or (E.Kind = 'DIMENSION') or (E.Kind = 'SOLID') or
    (E.Kind = '3DFACE') or (E.Kind = 'IMAGE') then
  begin
    AddWarn(R, 'DXF: ' + E.Kind + ' ignorado');
    Exit;
  end
  else Exit;   { POINT, VIEWPORT, etc. }
  if Length(P) < 2 then Exit;
  if EntNum(E, 230, 1) < 0 then MirrorX(P);
  for I := 0 to High(P) do
  begin
    P[I].X := P[I].X * Scale;
    P[I].Y := P[I].Y * Scale;
  end;
  AddResultPath(R, P, IsClosed);
end;

function MRImportDXFText(const S: string): TMRImportResult;
var Rd: TDXFReader; Section: string; Scale: Double; E: TEntity; InEnt, InPoly, SeenVertex: Boolean;
  Units: Integer; C: Integer; V: string;
  procedure AddGroup(Code: Integer; const Val: string);
  var N: Integer;
  begin
    N := Length(E.Codes);
    SetLength(E.Codes, N + 1); SetLength(E.Values, N + 1);
    E.Codes[N] := Code; E.Values[N] := Val;
  end;
  procedure Flush;
  begin
    if InEnt and (E.Kind <> '') then DXFEntity(Result, E, Scale);
    E := Default(TEntity);
    InEnt := False;
  end;
begin
  Result := Default(TMRImportResult);
  Rd := TDXFReader.Create;
  try
    Rd.Load(S);
    if Length(Rd.Codes) = 0 then raise Exception.Create('DXF vazio ou binario (salve como DXF ASCII)');
    { unidade: $INSUNITS no HEADER }
    Units := 0;
    for C := 0 to High(Rd.Codes) - 1 do
      if (Rd.Codes[C] = 9) and (Rd.Values[C] = '$INSUNITS') and (Rd.Codes[C + 1] = 70) then
        Units := StrToIntDef(Rd.Values[C + 1], 0);
    case Units of
      1: begin Scale := 25.4; Result.Units := 'polegadas'; end;
      2: begin Scale := 304.8; Result.Units := 'pes'; end;
      5: begin Scale := 10; Result.Units := 'cm'; end;
      6: begin Scale := 1000; Result.Units := 'm'; end;
    else
      begin Scale := 1; Result.Units := 'mm'; end;
    end;
    Section := '';
    InEnt := False; InPoly := False; SeenVertex := False;
    E := Default(TEntity);
    while not Rd.Eof do
    begin
      C := Rd.Codes[Rd.Pos]; V := Rd.Values[Rd.Pos];
      Inc(Rd.Pos);
      if C = 0 then
      begin
        V := UpperCase(V);
        if V = 'SECTION' then
        begin
          Flush; InPoly := False;
          if (not Rd.Eof) and (Rd.Codes[Rd.Pos] = 2) then
          begin
            Section := UpperCase(Rd.Values[Rd.Pos]);
            Inc(Rd.Pos);
          end;
          Continue;
        end;
        if V = 'ENDSEC' then begin Flush; InPoly := False; Section := ''; Continue; end;
        if Section <> 'ENTITIES' then Continue;
        if InPoly then
        begin
          if V = 'VERTEX' then begin SeenVertex := True; Continue; end;  { soma ao POLYLINE }
          if V = 'SEQEND' then begin Flush; InPoly := False; Continue; end;
          Flush; InPoly := False;
        end
        else Flush;
        E.Kind := V;
        InEnt := True;
        InPoly := V = 'POLYLINE';
        SeenVertex := False;
        Continue;
      end;
      if not InEnt then Continue;
      if InPoly then
      begin
        { o cabecalho do POLYLINE tem um ponto ficticio (elevacao); os VERTEX
          trazem os pontos e flags proprias }
        if (not SeenVertex) and (C in [10, 20, 30, 42]) then Continue;
        if SeenVertex and ((C = 70) or (C = 8) or (C = 62) or (C = 6) or (C = 5) or (C = 100) or (C = 330)) then Continue;
      end;
      AddGroup(C, V);
    end;
    Flush;
  finally
    Rd.Free;
  end;
  MRJoinOpenPaths(Result, MR_IMPORT_TOL);
  if Length(Result.Paths) = 0 then AddWarn(Result, 'DXF sem geometria 2D reconhecida');
end;

{ ---------------- SVG ---------------- }

type
  TScan = record
    S: string;
    I: Integer;
  end;

procedure SkipSep(var T: TScan);
begin
  while (T.I <= Length(T.S)) and (T.S[T.I] in [' ', #9, #10, #13, ',']) do Inc(T.I);
end;

function HasNumber(var T: TScan): Boolean;
begin
  SkipSep(T);
  Result := (T.I <= Length(T.S)) and (T.S[T.I] in ['0'..'9', '-', '+', '.']);
end;

function ReadNum(var T: TScan; out V: Double): Boolean;
var St: Integer; Dot, Ex: Boolean;
begin
  SkipSep(T);
  St := T.I;
  if (T.I <= Length(T.S)) and (T.S[T.I] in ['-', '+']) then Inc(T.I);
  Dot := False; Ex := False;
  while T.I <= Length(T.S) do
  begin
    case T.S[T.I] of
      '0'..'9': ;
      '.': begin if Dot or Ex then Break; Dot := True; end;
      'e', 'E':
        begin
          if Ex then Break;
          Ex := True;
          if (T.I < Length(T.S)) and (T.S[T.I + 1] in ['-', '+']) then Inc(T.I);
        end;
    else
      Break;
    end;
    Inc(T.I);
  end;
  Result := TryStrToFloat(Copy(T.S, St, T.I - St), V, InvFS) and MRFinite(V);
  if not Result then T.I := Length(T.S) + 1;
end;

function ReadFlag(var T: TScan; out B: Boolean): Boolean;
begin
  SkipSep(T);
  Result := (T.I <= Length(T.S)) and (T.S[T.I] in ['0', '1']);
  if Result then begin B := T.S[T.I] = '1'; Inc(T.I); end;
end;

function Scan(const S: string): TScan;
begin
  Result.S := S;
  Result.I := 1;
end;

{ comprimento SVG -> mm; Ok = False se vazio ou em % }
function SvgLength(const S: string; out MM: Double): Boolean;
var T: string; U: string; V: Double; K: Integer;
begin
  T := LowerCase(Trim(S));
  Result := False;
  MM := 0;
  if (T = '') or (Pos('%', T) > 0) then Exit;
  K := Length(T);
  while (K > 0) and (T[K] in ['a'..'z']) do Dec(K);
  U := Copy(T, K + 1, MaxInt);
  if not TryStrToFloat(Copy(T, 1, K), V, InvFS) then Exit;
  if (U = '') or (U = 'px') then MM := V * 25.4 / 96
  else if U = 'mm' then MM := V
  else if U = 'cm' then MM := V * 10
  else if U = 'in' then MM := V * 25.4
  else if U = 'pt' then MM := V * 25.4 / 72
  else if U = 'pc' then MM := V * 25.4 / 6
  else Exit;
  Result := MRFinite(MM);
end;

function ParseTransform(const S: string): TLPMatrix;
var T: TScan; Name: string; Args: array[0..5] of Double; N: Integer; M: TLPMatrix;
  V, Tn: Double;
begin
  Result := LPIdentity;
  T := Scan(S);
  while T.I <= Length(T.S) do
  begin
    SkipSep(T);
    Name := '';
    while (T.I <= Length(T.S)) and (T.S[T.I] in ['a'..'z', 'A'..'Z']) do
    begin
      Name := Name + T.S[T.I]; Inc(T.I);
    end;
    if Name = '' then Break;
    SkipSep(T);
    if (T.I > Length(T.S)) or (T.S[T.I] <> '(') then Break;
    Inc(T.I);
    N := 0;
    while (N < 6) and HasNumber(T) and ReadNum(T, V) do begin Args[N] := V; Inc(N); end;
    SkipSep(T);
    if (T.I <= Length(T.S)) and (T.S[T.I] = ')') then Inc(T.I);
    Name := LowerCase(Name);
    M := LPIdentity;
    if (Name = 'matrix') and (N = 6) then
    begin
      M.A := Args[0]; M.D := Args[1]; M.B := Args[2]; M.E := Args[3]; M.C := Args[4]; M.F := Args[5];
    end
    else if (Name = 'translate') and (N >= 1) then
    begin
      if N = 1 then Args[1] := 0;
      M := LPTranslate(Args[0], Args[1]);
    end
    else if (Name = 'scale') and (N >= 1) then
    begin
      if N = 1 then Args[1] := Args[0];
      M := LPScale(Args[0], Args[1]);
    end
    else if (Name = 'rotate') and (N >= 1) then
    begin
      M := LPRotate(Args[0]);
      if N >= 3 then
        M := LPMul(LPMul(LPTranslate(-Args[1], -Args[2]), M), LPTranslate(Args[1], Args[2]));
    end
    else if (Name = 'skewx') and (N >= 1) then
    begin
      Tn := Tan(DegToRad(Args[0])); M.B := Tn;
    end
    else if (Name = 'skewy') and (N >= 1) then
    begin
      Tn := Tan(DegToRad(Args[0])); M.D := Tn;
    end;
    { lista t1 t2 ...: o ultimo se aplica primeiro }
    Result := LPMul(M, Result);
  end;
end;

type
  TSvgCtx = record
    M: TLPMatrix;
    Scale: Double;   { escala media do CTM (mm por unidade) }
  end;

procedure EmitSvg(var R: TMRImportResult; const Ctx: TSvgCtx; const P: TLPPath; IsClosed: Boolean);
var Q: TLPPath; I: Integer;
begin
  if Length(P) < 2 then Exit;
  SetLength(Q, Length(P));
  for I := 0 to High(P) do Q[I] := LPApply(Ctx.M, P[I]);
  AddResultPath(R, Q, IsClosed);
end;

function SegCount(LenUser, Scale: Double): Integer;
begin
  Result := EnsureRange(Ceil(LenUser * Scale / 0.25), 4, 400);
end;

procedure CubicTo(var P: TLPPath; const Ctx: TSvgCtx; X0, Y0, X1, Y1, X2, Y2, X3, Y3: Double);
var N, J: Integer; T, U: Double;
begin
  N := SegCount(Hypot(X1 - X0, Y1 - Y0) + Hypot(X2 - X1, Y2 - Y1) + Hypot(X3 - X2, Y3 - Y2), Ctx.Scale);
  for J := 1 to N do
  begin
    T := J / N; U := 1 - T;
    LPAddPoint(P, U * U * U * X0 + 3 * U * U * T * X1 + 3 * U * T * T * X2 + T * T * T * X3,
      U * U * U * Y0 + 3 * U * U * T * Y1 + 3 * U * T * T * Y2 + T * T * T * Y3);
  end;
end;

procedure QuadTo(var P: TLPPath; const Ctx: TSvgCtx; X0, Y0, X1, Y1, X2, Y2: Double);
var N, J: Integer; T, U: Double;
begin
  N := SegCount(Hypot(X1 - X0, Y1 - Y0) + Hypot(X2 - X1, Y2 - Y1), Ctx.Scale);
  for J := 1 to N do
  begin
    T := J / N; U := 1 - T;
    LPAddPoint(P, U * U * X0 + 2 * U * T * X1 + T * T * X2, U * U * Y0 + 2 * U * T * Y1 + T * T * Y2);
  end;
end;

{ arco eliptico do SVG (parametrizacao por pontas, SVG 1.1 apendice F.6) }
procedure SvgArcTo(var P: TLPPath; const Ctx: TSvgCtx; X1, Y1, RX, RY, PhiDeg: Double;
  Large, Sweep: Boolean; X2, Y2: Double);
var Phi, CP, SP, DX, DY, X1p, Y1p, L, Sq, Num, Den, Cxp, Cyp, CX, CY, T1, DT,
  UX, UY, VX, VY, T: Double; N, J: Integer;
  function Ang(AX, AY, BX, BY: Double): Double;
  begin
    Result := ArcTan2(AX * BY - AY * BX, AX * BX + AY * BY);
  end;
begin
  if (Abs(X1 - X2) < 1e-12) and (Abs(Y1 - Y2) < 1e-12) then Exit;
  RX := Abs(RX); RY := Abs(RY);
  if (RX < 1e-12) or (RY < 1e-12) then begin LPAddPoint(P, X2, Y2); Exit; end;
  Phi := DegToRad(PhiDeg); CP := Cos(Phi); SP := Sin(Phi);
  DX := (X1 - X2) / 2; DY := (Y1 - Y2) / 2;
  X1p := CP * DX + SP * DY; Y1p := -SP * DX + CP * DY;
  L := Sqr(X1p) / Sqr(RX) + Sqr(Y1p) / Sqr(RY);
  if L > 1 then begin RX := RX * Sqrt(L); RY := RY * Sqrt(L); end;
  Num := Sqr(RX) * Sqr(RY) - Sqr(RX) * Sqr(Y1p) - Sqr(RY) * Sqr(X1p);
  Den := Sqr(RX) * Sqr(Y1p) + Sqr(RY) * Sqr(X1p);
  if (Den < 1e-18) or (Num < 0) then Sq := 0 else Sq := Sqrt(Num / Den);
  if Large = Sweep then Sq := -Sq;
  Cxp := Sq * RX * Y1p / RY; Cyp := -Sq * RY * X1p / RX;
  CX := CP * Cxp - SP * Cyp + (X1 + X2) / 2;
  CY := SP * Cxp + CP * Cyp + (Y1 + Y2) / 2;
  UX := (X1p - Cxp) / RX; UY := (Y1p - Cyp) / RY;
  VX := (-X1p - Cxp) / RX; VY := (-Y1p - Cyp) / RY;
  T1 := Ang(1, 0, UX, UY);
  DT := Ang(UX, UY, VX, VY);
  if (not Sweep) and (DT > 0) then DT := DT - 2 * Pi
  else if Sweep and (DT < 0) then DT := DT + 2 * Pi;
  N := Max(4, LPArcSegments(Max(RX, RY) * Ctx.Scale, Abs(DT), MR_IMPORT_TOL));
  for J := 1 to N do
  begin
    T := T1 + DT * J / N;
    LPAddPoint(P, CX + RX * Cos(T) * CP - RY * Sin(T) * SP, CY + RX * Cos(T) * SP + RY * Sin(T) * CP);
  end;
  P[High(P)] := LPPoint(X2, Y2);
end;

procedure SvgPath(var R: TMRImportResult; const Ctx: TSvgCtx; const D: string);
var T: TScan; Cmd, Prev: Char; Rel: Boolean; CX, CY, SX, SY, LCX, LCY, X, Y, X1, Y1, X2, Y2,
  RX, RY, Rot: Double; LA, SW: Boolean; P: TLPPath;
  procedure Finish(Close: Boolean);
  begin
    if Length(P) >= 2 then EmitSvg(R, Ctx, P, Close);
    P := nil;
  end;
  procedure Start(AX, AY: Double);
  begin
    Finish(False);
    LPAddPoint(P, AX, AY);
  end;
  procedure Ensure;
  begin
    if Length(P) = 0 then LPAddPoint(P, CX, CY);
  end;
begin
  T := Scan(D);
  CX := 0; CY := 0; SX := 0; SY := 0; LCX := 0; LCY := 0;
  P := nil; Prev := ' '; Cmd := ' ';
  while True do
  begin
    SkipSep(T);
    if T.I > Length(T.S) then Break;
    if T.S[T.I] in ['A'..'Z', 'a'..'z'] then
    begin
      Cmd := T.S[T.I];
      Inc(T.I);
    end
    else
    begin
      if Cmd = ' ' then Break;
      { M seguido de numeros vira L }
      if Cmd = 'M' then Cmd := 'L' else if Cmd = 'm' then Cmd := 'l';
    end;
    Rel := Cmd in ['a'..'z'];
    case UpCase(Cmd) of
      'Z':
        begin
          if Length(P) >= 2 then Finish(True) else P := nil;
          CX := SX; CY := SY;
          Prev := 'Z';
          Continue;
        end;
      'M':
        begin
          if not (ReadNum(T, X) and ReadNum(T, Y)) then Break;
          if Rel then begin X := X + CX; Y := Y + CY; end;
          Start(X, Y);
          CX := X; CY := Y; SX := X; SY := Y;
        end;
      'L':
        begin
          if not (ReadNum(T, X) and ReadNum(T, Y)) then Break;
          if Rel then begin X := X + CX; Y := Y + CY; end;
          Ensure; LPAddPoint(P, X, Y); CX := X; CY := Y;
        end;
      'H':
        begin
          if not ReadNum(T, X) then Break;
          if Rel then X := X + CX;
          Ensure; LPAddPoint(P, X, CY); CX := X;
        end;
      'V':
        begin
          if not ReadNum(T, Y) then Break;
          if Rel then Y := Y + CY;
          Ensure; LPAddPoint(P, CX, Y); CY := Y;
        end;
      'C', 'S':
        begin
          if UpCase(Cmd) = 'C' then
          begin
            if not (ReadNum(T, X1) and ReadNum(T, Y1)) then Break;
            if Rel then begin X1 := X1 + CX; Y1 := Y1 + CY; end;
          end
          else if UpCase(Prev) in ['C', 'S'] then
          begin
            X1 := 2 * CX - LCX; Y1 := 2 * CY - LCY;
          end
          else begin X1 := CX; Y1 := CY; end;
          if not (ReadNum(T, X2) and ReadNum(T, Y2) and ReadNum(T, X) and ReadNum(T, Y)) then Break;
          if Rel then begin X2 := X2 + CX; Y2 := Y2 + CY; X := X + CX; Y := Y + CY; end;
          Ensure; CubicTo(P, Ctx, CX, CY, X1, Y1, X2, Y2, X, Y);
          LCX := X2; LCY := Y2; CX := X; CY := Y;
        end;
      'Q', 'T':
        begin
          if UpCase(Cmd) = 'Q' then
          begin
            if not (ReadNum(T, X1) and ReadNum(T, Y1)) then Break;
            if Rel then begin X1 := X1 + CX; Y1 := Y1 + CY; end;
          end
          else if UpCase(Prev) in ['Q', 'T'] then
          begin
            X1 := 2 * CX - LCX; Y1 := 2 * CY - LCY;
          end
          else begin X1 := CX; Y1 := CY; end;
          if not (ReadNum(T, X) and ReadNum(T, Y)) then Break;
          if Rel then begin X := X + CX; Y := Y + CY; end;
          Ensure; QuadTo(P, Ctx, CX, CY, X1, Y1, X, Y);
          LCX := X1; LCY := Y1; CX := X; CY := Y;
        end;
      'A':
        begin
          if not (ReadNum(T, RX) and ReadNum(T, RY) and ReadNum(T, Rot) and ReadFlag(T, LA) and
            ReadFlag(T, SW) and ReadNum(T, X) and ReadNum(T, Y)) then Break;
          if Rel then begin X := X + CX; Y := Y + CY; end;
          Ensure; SvgArcTo(P, Ctx, CX, CY, RX, RY, Rot, LA, SW, X, Y);
          CX := X; CY := Y;
        end;
    else
      Break;
    end;
    Prev := Cmd;
  end;
  Finish(False);
end;

function Attr(E: TDOMElement; const N: string): string;
begin
  Result := UTF8Encode(E.GetAttribute(UnicodeString(N)));
end;

function AttrNum(E: TDOMElement; const N: string; Def: Double): Double;
var V: Double; T: string;
begin
  T := Trim(Attr(E, N));
  if TryStrToFloat(T, V, InvFS) and MRFinite(V) then Exit(V);
  { com unidade: volta para unidades do usuario (px a 96 dpi) }
  if SvgLength(T, V) then Result := V * 96 / 25.4 else Result := Def;
end;

function StyleValue(E: TDOMElement; const Key: string): string;
var S, Part: string; L: TStringList; I, K: Integer;
begin
  Result := LowerCase(Trim(Attr(E, Key)));
  S := Attr(E, 'style');
  if S = '' then Exit;
  L := TStringList.Create;
  try
    L.StrictDelimiter := True;
    L.Delimiter := ';';
    L.DelimitedText := S;
    for I := 0 to L.Count - 1 do
    begin
      Part := L[I];
      K := Pos(':', Part);
      if (K > 0) and (LowerCase(Trim(Copy(Part, 1, K - 1))) = Key) then
        Result := LowerCase(Trim(Copy(Part, K + 1, MaxInt)));
    end;
  finally
    L.Free;
  end;
end;

procedure SvgPoints(var R: TMRImportResult; const Ctx: TSvgCtx; const S: string; IsClosed: Boolean);
var T: TScan; X, Y: Double; P: TLPPath;
begin
  T := Scan(S);
  P := nil;
  while HasNumber(T) and ReadNum(T, X) and ReadNum(T, Y) do LPAddPoint(P, X, Y);
  EmitSvg(R, Ctx, P, IsClosed);
end;

procedure SvgNode(var R: TMRImportResult; Node: TDOMNode; const Parent: TSvgCtx);
var E: TDOMElement; Tag, Tr: string; Ctx: TSvgCtx; Child: TDOMNode; X, Y, W, H, RX, RY: Double;
  P: TLPPath; Det: Double;
begin
  if not (Node is TDOMElement) then Exit;
  E := TDOMElement(Node);
  Tag := LowerCase(UTF8Encode(E.TagName));
  if Pos(':', Tag) > 0 then Delete(Tag, 1, Pos(':', Tag));
  if (Tag = 'defs') or (Tag = 'clippath') or (Tag = 'mask') or (Tag = 'symbol') or
    (Tag = 'metadata') or (Tag = 'title') or (Tag = 'desc') or (Tag = 'style') or
    (Tag = 'pattern') or (Tag = 'marker') or (Tag = 'lineargradient') or (Tag = 'radialgradient') then Exit;
  if (StyleValue(E, 'display') = 'none') or (StyleValue(E, 'visibility') = 'hidden') then Exit;
  Ctx := Parent;
  Tr := Attr(E, 'transform');
  if Tr <> '' then
  begin
    Ctx.M := LPMul(ParseTransform(Tr), Parent.M);
    Det := Abs(Ctx.M.A * Ctx.M.E - Ctx.M.B * Ctx.M.D);
    Ctx.Scale := Max(1e-9, Sqrt(Det));
  end;
  if (Tag = 'g') or (Tag = 'a') or (Tag = 'switch') then
  begin
    Child := E.FirstChild;
    while Child <> nil do
    begin
      SvgNode(R, Child, Ctx);
      Child := Child.NextSibling;
    end;
  end
  else if Tag = 'path' then SvgPath(R, Ctx, Attr(E, 'd'))
  else if Tag = 'rect' then
  begin
    X := AttrNum(E, 'x', 0); Y := AttrNum(E, 'y', 0);
    W := AttrNum(E, 'width', 0); H := AttrNum(E, 'height', 0);
    if (W <= 0) or (H <= 0) then Exit;
    RX := AttrNum(E, 'rx', -1); RY := AttrNum(E, 'ry', -1);
    if (RX < 0) and (RY >= 0) then RX := RY;
    if (RY < 0) and (RX >= 0) then RY := RX;
    RX := EnsureRange(Max(0, RX), 0, W / 2); RY := EnsureRange(Max(0, RY), 0, H / 2);
    P := nil;
    if (RX > 0) and (RY > 0) then
    begin
      LPAddPoint(P, X + RX, Y);
      LPAddPoint(P, X + W - RX, Y);
      SvgArcTo(P, Ctx, X + W - RX, Y, RX, RY, 0, False, True, X + W, Y + RY);
      LPAddPoint(P, X + W, Y + H - RY);
      SvgArcTo(P, Ctx, X + W, Y + H - RY, RX, RY, 0, False, True, X + W - RX, Y + H);
      LPAddPoint(P, X + RX, Y + H);
      SvgArcTo(P, Ctx, X + RX, Y + H, RX, RY, 0, False, True, X, Y + H - RY);
      LPAddPoint(P, X, Y + RY);
      SvgArcTo(P, Ctx, X, Y + RY, RX, RY, 0, False, True, X + RX, Y);
    end
    else
    begin
      LPAddPoint(P, X, Y); LPAddPoint(P, X + W, Y);
      LPAddPoint(P, X + W, Y + H); LPAddPoint(P, X, Y + H);
    end;
    EmitSvg(R, Ctx, P, True);
  end
  else if (Tag = 'circle') or (Tag = 'ellipse') then
  begin
    X := AttrNum(E, 'cx', 0); Y := AttrNum(E, 'cy', 0);
    if Tag = 'circle' then begin RX := AttrNum(E, 'r', 0); RY := RX; end
    else begin RX := AttrNum(E, 'rx', 0); RY := AttrNum(E, 'ry', 0); end;
    if (RX <= 0) or (RY <= 0) then Exit;
    P := nil;
    LPAddPoint(P, X + RX, Y);
    SvgArcTo(P, Ctx, X + RX, Y, RX, RY, 0, False, True, X - RX, Y);
    SvgArcTo(P, Ctx, X - RX, Y, RX, RY, 0, False, True, X + RX, Y);
    EmitSvg(R, Ctx, P, True);
  end
  else if Tag = 'line' then
  begin
    P := nil;
    LPAddPoint(P, AttrNum(E, 'x1', 0), AttrNum(E, 'y1', 0));
    LPAddPoint(P, AttrNum(E, 'x2', 0), AttrNum(E, 'y2', 0));
    EmitSvg(R, Ctx, P, False);
  end
  else if Tag = 'polyline' then SvgPoints(R, Ctx, Attr(E, 'points'), False)
  else if Tag = 'polygon' then SvgPoints(R, Ctx, Attr(E, 'points'), True)
  else if (Tag = 'text') or (Tag = 'tspan') then
    AddWarn(R, 'SVG: texto ignorado; converta o texto em curvas (Inkscape: Caminho > Objeto para caminho)')
  else if Tag = 'image' then AddWarn(R, 'SVG: imagem ignorada')
  else if Tag = 'use' then AddWarn(R, 'SVG: <use> ignorado; desagrupe os clones antes de exportar');
end;

function MRImportSVGText(const S: string): TMRImportResult;
var Doc: TXMLDocument; St: TStringStream; Root: TDOMElement; Ctx: TSvgCtx;
  W, H, VX, VY, VW, VH, SX, SY, Sc: Double; HasW, HasH, HasVB: Boolean; T: TScan;
  Child: TDOMNode; M: TLPMatrix; B: TLPRect; I, J: Integer;
begin
  Result := Default(TMRImportResult);
  Result.Units := 'mm';
  St := TStringStream.Create(S);
  Doc := nil;
  try
    try
      ReadXMLFile(Doc, St);
    except
      on E: Exception do raise Exception.Create('SVG invalido: ' + E.Message);
    end;
    Root := Doc.DocumentElement;
    if (Root = nil) or (LowerCase(UTF8Encode(Root.TagName)) <> 'svg') and
      (Pos(':svg', LowerCase(UTF8Encode(Root.TagName))) = 0) then
      raise Exception.Create('Arquivo nao e SVG');
    HasW := SvgLength(Attr(Root, 'width'), W);
    HasH := SvgLength(Attr(Root, 'height'), H);
    T := Scan(Attr(Root, 'viewBox'));
    HasVB := ReadNum(T, VX) and ReadNum(T, VY) and ReadNum(T, VW) and ReadNum(T, VH) and
      (VW > 0) and (VH > 0);
    { escala usuario -> mm }
    if HasVB then
    begin
      if HasW and not HasH then H := W * VH / VW;
      if HasH and not HasW then W := H * VW / VH;
      if not (HasW or HasH) then
      begin
        W := VW * 25.4 / 96; H := VH * 25.4 / 96;
        AddWarn(Result, 'SVG sem tamanho fisico (width/height): considerado 96 dpi; confira as medidas');
      end;
      SX := W / VW; SY := H / VH;
      Sc := Min(SX, SY);
      M := LPTranslate(-VX, -VY);
      M := LPMul(M, LPScale(Sc, Sc));
      { xMidYMid meet: centraliza a sobra }
      M := LPMul(M, LPTranslate((W - VW * Sc) / 2, (H - VH * Sc) / 2));
    end
    else
    begin
      Sc := 25.4 / 96;
      M := LPScale(Sc, Sc);
      if not HasH then H := 0;
    end;
    { Y para cima }
    M := LPMul(M, LPScale(1, -1));
    M := LPMul(M, LPTranslate(0, H));
    Ctx.M := M;
    Ctx.Scale := Sc;
    Child := Root.FirstChild;
    while Child <> nil do
    begin
      SvgNode(Result, Child, Ctx);
      Child := Child.NextSibling;
    end;
    { sem altura conhecida: apoia a base do desenho em Y = 0 }
    if (H <= 0) and (Length(Result.Paths) > 0) then
    begin
      B := LPPathsBounds(Result.Paths);
      for I := 0 to High(Result.Paths) do
        for J := 0 to High(Result.Paths[I]) do
          Result.Paths[I][J].Y := Result.Paths[I][J].Y - B.MinY;
    end;
  finally
    Doc.Free;
    St.Free;
  end;
  MRJoinOpenPaths(Result, MR_IMPORT_TOL);
  if Length(Result.Paths) = 0 then AddWarn(Result, 'SVG sem geometria reconhecida');
end;

function MRImportFile(const FileName: string): TMRImportResult;
var L: TStringList; Ext: string;
begin
  if not FileExists(FileName) then raise Exception.Create('Arquivo nao encontrado: ' + FileName);
  Ext := LowerCase(ExtractFileExt(FileName));
  L := TStringList.Create;
  try
    L.LoadFromFile(FileName);
    if Ext = '.dxf' then Result := MRImportDXFText(L.Text)
    else if Ext = '.svg' then Result := MRImportSVGText(L.Text)
    else raise Exception.Create('Formato nao suportado (use .dxf ou .svg): ' + Ext);
  finally
    L.Free;
  end;
end;

function MRAddImportToProject(P: TMRProject; const R: TMRImportResult;
  const BaseName: string; out Msg: string): TMRIdArray;
var B: TLPRect; DX, DY: Double; I, J, NC: Integer; S: TMRShape; Q: TLPPath; Moved: Boolean;
begin
  Result := nil;
  Msg := '';
  if Length(R.Paths) = 0 then
  begin
    Msg := 'Nada importado.';
    if R.Warnings <> '' then Msg := Msg + ' ' + StringReplace(R.Warnings, LineEnding, ' ', [rfReplaceAll]);
    Exit;
  end;
  B := LPPathsBounds(R.Paths);
  DX := 0; DY := 0;
  Moved := (B.MinX < -1e-6) or (B.MinY < -1e-6) or (B.MaxX > P.Material.Width + 1e-6) or
    (B.MaxY > P.Material.Height + 1e-6);
  if Moved then
  begin
    DX := P.Material.Width / 2 - (B.MinX + B.MaxX) / 2;
    DY := P.Material.Height / 2 - (B.MinY + B.MaxY) / 2;
  end;
  NC := 0;
  SetLength(Result, Length(R.Paths));
  for I := 0 to High(R.Paths) do
  begin
    S := TMRShape.Create(skPolyline);
    Q := Copy(R.Paths[I]);
    if R.Closed[I] and (Length(Q) > 1) and (LPDist(Q[0], Q[High(Q)]) < 1e-7) then SetLength(Q, Length(Q) - 1);
    for J := 0 to High(Q) do
    begin
      Q[J].X := Q[J].X + DX;
      Q[J].Y := Q[J].Y + DY;
    end;
    S.Points := Q;
    S.Closed := R.Closed[I];
    if S.Closed then Inc(NC);
    S.Name := Format('%s %d', [BaseName, I + 1]);
    S.X := (B.MinX + B.MaxX) / 2 + DX;
    S.Y := (B.MinY + B.MaxY) / 2 + DY;
    P.AddShape(S);
    Result[I] := S.Id;
  end;
  Msg := Format('%d caminho(s) importado(s) (%d fechado(s), %d aberto(s)), %s x %s mm',
    [Length(R.Paths), NC, Length(R.Paths) - NC,
     FormatFloat('0.#', B.MaxX - B.MinX, InvFS), FormatFloat('0.#', B.MaxY - B.MinY, InvFS)]);
  if Moved then Msg := Msg + ', centralizado no material';
  if (B.MaxX - B.MinX > P.Material.Width) or (B.MaxY - B.MinY > P.Material.Height) then
    Msg := Msg + '. ATENCAO: maior que o material';
  if R.Warnings <> '' then Msg := Msg + '. ' + StringReplace(R.Warnings, LineEnding, '; ', [rfReplaceAll]);
end;

initialization
  InvFS := DefaultFormatSettings;
  InvFS.DecimalSeparator := '.';
  InvFS.ThousandSeparator := #0;
end.
