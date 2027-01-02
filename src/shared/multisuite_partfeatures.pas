unit multisuite_partfeatures;
{$mode objfpc}{$H+}
{ Leitura de uma peca em malha (STL ou OBJ) para usinagem de 2,5 eixos.

  A peca e cortada em planos horizontais logo acima da base e de cada fundo
  plano. Do corte da base saem o contorno externo e os vazados que atravessam
  a peca (furos redondos ou recortes de qualquer forma). Do corte acima de cada
  fundo plano intermediario saem os bolsoes: regioes vazias naquela altura que
  logo abaixo ainda sao material.

  Coordenadas devolvidas: X/Y a partir do canto inferior esquerdo da caixa da
  peca; profundidades positivas, medidas a partir do topo da peca.

  Limites (avisados em Warnings): paredes inclinadas ou superficies curvas em
  3D nao viram percurso; degraus no contorno externo sao apenas avisados. }
interface
uses Classes, SysUtils, Math, multisuite_geometry;

type
  TPartFeatureKind = (pfOutline, pfThroughHole, pfThroughCut, pfPocket);

  TPartFeature = record
    Kind: TPartFeatureKind;
    Shape: TPolygon2D;       // contorno no plano, anti-horario
    Depth: Double;           // mm a partir do topo
    IsCircle: Boolean;
    CenterX, CenterY, Diameter: Double;
    SizeX, SizeY: Double;    // caixa do contorno
  end;
  TPartFeatures = array of TPartFeature;

  TPartAnalysis = record
    Ok: Boolean;
    Error: string;
    SizeX, SizeY, Height: Double;
    Features: TPartFeatures;
    Warnings: array of string;
    Triangles: Integer;
  end;

  TPartTriangle = array[0..2] of record X, Y, Z: Double; end;
  TPartTriangles = array of TPartTriangle;

function LoadPartTriangles(const FileName: string; out Tris: TPartTriangles; out Err: string): Boolean;
function AnalyzePartTriangles(const Tris: TPartTriangles): TPartAnalysis;
function AnalyzePartFile(const FileName: string): TPartAnalysis;
function PartFeatureText(const F: TPartFeature): string;

implementation

uses multisuite_numfmt;

{ ---------- leitura ---------- }

function IsFinite3(const A: array of Double): Boolean; inline;
begin
  Result := not (IsNan(A[0]) or IsInfinite(A[0]) or
                 IsNan(A[1]) or IsInfinite(A[1]) or
                 IsNan(A[2]) or IsInfinite(A[2]));
end;

procedure AddTri(var Tris: TPartTriangles; var N: Integer; const A, B, C: array of Double);
begin
  if not (IsFinite3(A) and IsFinite3(B) and IsFinite3(C)) then Exit;
  if N >= Length(Tris) then SetLength(Tris, Max(1024, N * 2));
  Tris[N][0].X := A[0]; Tris[N][0].Y := A[1]; Tris[N][0].Z := A[2];
  Tris[N][1].X := B[0]; Tris[N][1].Y := B[1]; Tris[N][1].Z := B[2];
  Tris[N][2].X := C[0]; Tris[N][2].Y := C[1]; Tris[N][2].Z := C[2];
  Inc(N);
end;

function SplitWords(const S: string): TStringArray;
begin
  Result := S.Split([' ', #9], TStringSplitOptions.ExcludeEmpty);
end;

function DotFloat(const S: string; out V: Double): Boolean;
var FS: TFormatSettings;
begin
  FS := DefaultFormatSettings; FS.DecimalSeparator := '.'; FS.ThousandSeparator := #0;
  Result := TryStrToFloat(S, V, FS) and not IsNan(V) and not IsInfinite(V);
end;

function LoadBinaryStl(const FileName: string; var Tris: TPartTriangles; var N: Integer): Boolean;
var S: TFileStream; Count, I: LongWord; V: array[0..11] of Single; Attr: Word;
begin
  Result := False;
  S := TFileStream.Create(FileName, fmOpenRead or fmShareDenyWrite);
  try
    if S.Size < 84 then Exit;
    S.Position := 80; Count := 0; S.ReadBuffer(Count, 4); Count := LEtoN(Count);
    if Int64(84) + Int64(Count) * 50 <> S.Size then Exit;
    SetLength(Tris, Count);
    for I := 1 to Count do
    begin
      S.ReadBuffer(V, SizeOf(V)); S.ReadBuffer(Attr, 2);
      AddTri(Tris, N, [V[3], V[4], V[5]], [V[6], V[7], V[8]], [V[9], V[10], V[11]]);
    end;
    Result := True;
  finally S.Free; end;
end;

function LoadTextMesh(const FileName: string; IsObj: Boolean; var Tris: TPartTriangles; var N: Integer): Boolean;
var F: TextFile; S: string; W, Idx: TStringArray; P: array of array[0..2] of Double;
  NP, K, I0, I1, I2: Integer; Q: array[0..2] of array[0..2] of Double; NQ: Integer; X, Y, Z: Double;

  function ObjIndex(const T: string): Integer;
  begin
    Idx := T.Split(['/']);
    Result := StrToIntDef(Idx[0], 0);
    if Result < 0 then Result := NP + Result else Dec(Result);
  end;

begin
  NP := 0; NQ := 0; SetLength(P, 0);
  AssignFile(F, FileName); Reset(F);
  try
    while not Eof(F) do
    begin
      ReadLn(F, S); W := SplitWords(Trim(S));
      if Length(W) = 0 then Continue;
      if IsObj then
      begin
        if (W[0] = 'v') and (Length(W) >= 4) then
        begin
          if NP >= Length(P) then SetLength(P, Max(1024, NP * 2));
          if DotFloat(W[1], X) and DotFloat(W[2], Y) and DotFloat(W[3], Z) then
          begin P[NP][0] := X; P[NP][1] := Y; P[NP][2] := Z; end
          else
          begin P[NP][0] := NaN; P[NP][1] := NaN; P[NP][2] := NaN; end;
          Inc(NP);
        end
        else if (W[0] = 'f') and (Length(W) >= 4) then
        begin
          I0 := ObjIndex(W[1]);
          for K := 2 to High(W) - 1 do
          begin
            I1 := ObjIndex(W[K]); I2 := ObjIndex(W[K + 1]);
            if (I0 >= 0) and (I1 >= 0) and (I2 >= 0) and (I0 < NP) and (I1 < NP) and (I2 < NP) then
              AddTri(Tris, N, P[I0], P[I1], P[I2]);
          end;
        end;
      end
      else if (LowerCase(W[0]) = 'vertex') and (Length(W) >= 4) and DotFloat(W[1], X) and DotFloat(W[2], Y) and DotFloat(W[3], Z) then
      begin
        Q[NQ][0] := X; Q[NQ][1] := Y; Q[NQ][2] := Z; Inc(NQ);
        if NQ = 3 then begin AddTri(Tris, N, Q[0], Q[1], Q[2]); NQ := 0; end;
      end
      else if LowerCase(W[0]) = 'endloop' then NQ := 0;
    end;
  finally CloseFile(F); end;
  Result := N > 0;
end;

function LoadPartTriangles(const FileName: string; out Tris: TPartTriangles; out Err: string): Boolean;
var Ext: string; N: Integer;
begin
  Tris := nil; Err := ''; N := 0; Result := False;
  if not FileExists(FileName) then begin Err := 'Arquivo nao encontrado: ' + FileName; Exit; end;
  Ext := LowerCase(ExtractFileExt(FileName));
  try
    if Ext = '.stl' then
    begin
      if not LoadBinaryStl(FileName, Tris, N) then begin N := 0; Tris := nil; LoadTextMesh(FileName, False, Tris, N); end;
    end
    else if Ext = '.obj' then LoadTextMesh(FileName, True, Tris, N)
    else begin Err := 'Formato de peca nao suportado: ' + Ext + ' (use STL ou OBJ)'; Exit; end;
  except on E: Exception do begin Err := E.Message; Exit; end; end;
  SetLength(Tris, N);
  Result := N > 0;
  if not Result then Err := 'Nenhum triangulo encontrado em ' + ExtractFileName(FileName);
end;

{ ---------- analise ---------- }

function SliceAt(const Tris: TPartTriangles; Z, Tol: Double): TPolygons2D;
var Segs: TSegments2D; NS, I, K, Cnt: Integer; P: array[0..1] of TPoint2D;
  A, B: Integer; Za, Zb, T: Double; Loops: TPolygons2D; L: TPolygon2D;
begin
  SetLength(Segs, 0); NS := 0;
  for I := 0 to High(Tris) do
  begin
    Cnt := 0;
    for K := 0 to 2 do
    begin
      A := K; B := (K + 1) mod 3;
      Za := Tris[I][A].Z; Zb := Tris[I][B].Z;
      if IsNan(Za) or IsInfinite(Za) or IsNan(Zb) or IsInfinite(Zb) then Continue;
      { Teste semiaberto: evita perder ou duplicar arestas quando um vertice cai exatamente em Z. }
      if (Za < Z) <> (Zb < Z) then
      begin
        T := (Z - Za) / (Zb - Za);
        if Cnt < 2 then
          P[Cnt] := Pt(Tris[I][A].X + T * (Tris[I][B].X - Tris[I][A].X),
                       Tris[I][A].Y + T * (Tris[I][B].Y - Tris[I][A].Y));
        Inc(Cnt);
      end;
    end;
    if Cnt = 2 then
    begin
      if NS >= Length(Segs) then SetLength(Segs, Max(256, NS * 2));
      Segs[NS].A := P[0]; Segs[NS].B := P[1]; Inc(NS);
    end;
  end;
  SetLength(Segs, NS);
  Loops := ChainSegments(Segs, Tol);
  SetLength(Result, 0);
  for I := 0 to High(Loops) do
  begin
    L := SimplifyCollinear(RemoveDuplicatePoints(Loops[I], Tol * 0.1), Tol * 0.05);
    if (Length(L) >= 3) and (Abs(PolygonArea(L)) > Tol * Tol * 10) then
    begin
      if not PolygonIsCCW(L) then L := ReversePolygon(L);
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := L;
    end;
  end;
end;

{ ponto e material no corte: dentro de um numero impar de lacos }
function InMaterial(const Q: TPoint2D; const Loops: TPolygons2D): Boolean;
var I, Hits: Integer;
begin
  Hits := 0;
  for I := 0 to High(Loops) do if PointInPolygon(Q, Loops[I]) then Inc(Hits);
  Result := Odd(Hits);
end;

{ pontos garantidamente dentro do laco (vertices de um recuo pequeno) }
function InsidePoints(const L: TPolygon2D; Tol: Double): TPolygon2D;
var R: TPolygon2D; I, Stepi, N: Integer; MinX, MinY, MaxX, MaxY, D: Double;
begin
  PolygonBounds(L, MinX, MinY, MaxX, MaxY);
  D := Min(Tol * 20, Min(MaxX - MinX, MaxY - MinY) * 0.1);
  R := OffsetPolygon(L, -D, jtRound, 2, 0.01);
  SetLength(Result, 0);
  if Length(R) = 0 then begin SetLength(Result, 1); Result[0] := Pt((MinX + MaxX) / 2, (MinY + MaxY) / 2); Exit; end;
  Stepi := Max(1, Length(R) div 8); N := 0;
  I := 0;
  while I < Length(R) do begin SetLength(Result, N + 1); Result[N] := R[I]; Inc(N); Inc(I, Stepi); end;
end;

function CircleFit(const L: TPolygon2D; out CX, CY, D: Double): Boolean;
var I: Integer; R, RMin, RMax, Sum: Double;
begin
  Result := False; CX := 0; CY := 0; D := 0;
  if Length(L) < 8 then Exit;
  for I := 0 to High(L) do begin CX := CX + L[I].X; CY := CY + L[I].Y; end;
  CX := CX / Length(L); CY := CY / Length(L);
  RMin := MaxDouble; RMax := 0; Sum := 0;
  for I := 0 to High(L) do
  begin
    R := Hypot(L[I].X - CX, L[I].Y - CY);
    RMin := Min(RMin, R); RMax := Max(RMax, R); Sum := Sum + R;
  end;
  D := 2 * Sum / Length(L);
  Result := (RMax > 0) and (RMax - RMin <= Max(0.03 * RMax, 0.02));
end;

function MakeFeature(Kind: TPartFeatureKind; const L: TPolygon2D; Depth, OX, OY: Double): TPartFeature;
var I: Integer; MinX, MinY, MaxX, MaxY: Double;
begin
  Result := Default(TPartFeature);
  Result.Kind := Kind; Result.Depth := Depth;
  SetLength(Result.Shape, Length(L));
  for I := 0 to High(L) do Result.Shape[I] := Pt(L[I].X - OX, L[I].Y - OY);
  PolygonBounds(Result.Shape, MinX, MinY, MaxX, MaxY);
  Result.SizeX := MaxX - MinX; Result.SizeY := MaxY - MinY;
  if Kind <> pfOutline then
    Result.IsCircle := CircleFit(Result.Shape, Result.CenterX, Result.CenterY, Result.Diameter);
  if (Kind = pfThroughCut) and Result.IsCircle then Result.Kind := pfThroughHole;
  if (Kind = pfThroughHole) and not Result.IsCircle then Result.Kind := pfThroughCut;
end;

procedure AddWarning(var A: TPartAnalysis; const S: string);
var I: Integer;
begin
  for I := 0 to High(A.Warnings) do if A.Warnings[I] = S then Exit;
  SetLength(A.Warnings, Length(A.Warnings) + 1);
  A.Warnings[High(A.Warnings)] := S;
end;

procedure AddFeature(var A: TPartAnalysis; const F: TPartFeature);
begin
  SetLength(A.Features, Length(A.Features) + 1);
  A.Features[High(A.Features)] := F;
end;

function AnalyzePartTriangles(const Tris: TPartTriangles): TPartAnalysis;
var I, J, K, OuterIdx: Integer; MinX, MinY, MinZ, MaxX, MaxY, MaxZ, Size, Tol, NX, NY, NZ, Len,
  ZAvg, Delta, Gap, BestArea, OuterArea: Double;
  Floors: array of Double; Found, AnyMaterial, IsOuter, HasFinite: Boolean; Bottom, Cut, Below: TPolygons2D;
  Pts: TPolygon2D; F: Integer; Ux, Uy, Uz, Vx, Vy, Vz: Double;
begin
  Result := Default(TPartAnalysis);
  Result.Triangles := Length(Tris);
  if Length(Tris) = 0 then begin Result.Error := 'Peca vazia'; Exit; end;
  MinX := MaxDouble; MinY := MaxDouble; MinZ := MaxDouble;
  MaxX := -MaxDouble; MaxY := -MaxDouble; MaxZ := -MaxDouble;
  HasFinite := False;
  for I := 0 to High(Tris) do
    for K := 0 to 2 do
    begin
      if IsNan(Tris[I][K].X) or IsInfinite(Tris[I][K].X) or
         IsNan(Tris[I][K].Y) or IsInfinite(Tris[I][K].Y) or
         IsNan(Tris[I][K].Z) or IsInfinite(Tris[I][K].Z) then Continue;
      HasFinite := True;
      MinX := Min(MinX, Tris[I][K].X); MaxX := Max(MaxX, Tris[I][K].X);
      MinY := Min(MinY, Tris[I][K].Y); MaxY := Max(MaxY, Tris[I][K].Y);
      MinZ := Min(MinZ, Tris[I][K].Z); MaxZ := Max(MaxZ, Tris[I][K].Z);
    end;
  if not HasFinite then begin Result.Error := 'Peca sem vertices validos'; Exit; end;
  Result.SizeX := MaxX - MinX; Result.SizeY := MaxY - MinY; Result.Height := MaxZ - MinZ;
  if Result.Height <= 0 then begin Result.Error := 'Peca sem altura (malha plana)'; Exit; end;
  Size := Max(Result.SizeX, Max(Result.SizeY, Result.Height));
  Tol := Max(1e-4, Size * 1e-5);

  { fundos planos voltados para cima; paredes inclinadas sao avisadas }
  SetLength(Floors, 0);
  for I := 0 to High(Tris) do
  begin
    Ux := Tris[I][1].X - Tris[I][0].X; Uy := Tris[I][1].Y - Tris[I][0].Y; Uz := Tris[I][1].Z - Tris[I][0].Z;
    Vx := Tris[I][2].X - Tris[I][0].X; Vy := Tris[I][2].Y - Tris[I][0].Y; Vz := Tris[I][2].Z - Tris[I][0].Z;
    NX := Uy * Vz - Uz * Vy; NY := Uz * Vx - Ux * Vz; NZ := Ux * Vy - Uy * Vx;
    Len := Sqrt(NX * NX + NY * NY + NZ * NZ);
    if Len <= 1e-12 then Continue;
    NZ := NZ / Len;
    if NZ > 0.999 then
    begin
      ZAvg := (Tris[I][0].Z + Tris[I][1].Z + Tris[I][2].Z) / 3;
      if (ZAvg > MinZ + Tol * 10) and (ZAvg < MaxZ - Tol * 10) then
      begin
        Found := False;
        for K := 0 to High(Floors) do if Abs(Floors[K] - ZAvg) <= Tol * 10 then Found := True;
        if not Found then begin SetLength(Floors, Length(Floors) + 1); Floors[High(Floors)] := ZAvg; end;
      end;
    end
    else if (Abs(NZ) > 0.02) and (Abs(NZ) < 0.999) then
    begin
      if NZ > 0 then
        AddWarning(Result, 'Ha superficies inclinadas ou curvas voltadas para cima: a usinagem de 2,5 eixos usa so fundos planos e paredes verticais.')
      else
        AddWarning(Result, 'Ha faces inclinadas voltadas para baixo (rebaixo por baixo): exigem virar a peca e nao sao usinadas.');
    end;
  end;

  { distancia do plano de corte acima de cada nivel: menor que o menor degrau }
  Delta := Min(Result.Height * 0.25, Max(Tol * 50, 0.01));
  for I := 0 to High(Floors) do
  begin
    Gap := Min(Floors[I] - MinZ, MaxZ - Floors[I]);
    for K := 0 to High(Floors) do if K <> I then Gap := Min(Gap, Abs(Floors[K] - Floors[I]));
    Delta := Min(Delta, Gap / 4);
  end;

  Bottom := SliceAt(Tris, MinZ + Delta, Tol);
  if Length(Bottom) = 0 then begin Result.Error := 'O corte da base nao fechou contornos (malha aberta?)'; Exit; end;
  OuterIdx := -1; BestArea := 0;
  for I := 0 to High(Bottom) do
    if Abs(PolygonArea(Bottom[I])) > BestArea then begin BestArea := Abs(PolygonArea(Bottom[I])); OuterIdx := I; end;
  OuterArea := BestArea;
  AddFeature(Result, MakeFeature(pfOutline, Bottom[OuterIdx], Result.Height, MinX, MinY));
  for I := 0 to High(Bottom) do
    if I <> OuterIdx then
    begin
      if PointInPolygon(Bottom[I][0], Bottom[OuterIdx]) then
        AddFeature(Result, MakeFeature(pfThroughCut, Bottom[I], Result.Height, MinX, MinY))
      else
        AddWarning(Result, 'A peca tem mais de uma parte separada na base: so a maior foi considerada.');
    end;

  { bolsoes: vazio acima do fundo que ainda e material logo abaixo }
  for F := 0 to High(Floors) do
  begin
    Cut := SliceAt(Tris, Floors[F] + Delta, Tol);
    Below := SliceAt(Tris, Floors[F] - Delta, Tol);
    BestArea := 0;
    for I := 0 to High(Cut) do BestArea := Max(BestArea, Abs(PolygonArea(Cut[I])));
    if BestArea < OuterArea * 0.99 then
      AddWarning(Result, Format('O contorno externo tem degrau a %.2f mm do topo: o degrau externo nao e usinado.',
        [MaxZ - Floors[F]], InvariantFS));
    for I := 0 to High(Cut) do
    begin
      { Identifica contorno externo por contencao (nao contido em nenhum outro laco),
        evitando descartar bolsoes/ilhas de mesma area. }
      IsOuter := True;
      for J := 0 to High(Cut) do
        if (J <> I) and PointInPolygon(Cut[I][0], Cut[J]) then begin IsOuter := False; Break; end;
      if IsOuter then Continue;
      Pts := InsidePoints(Cut[I], Tol);
      if InMaterial(Pts[0], Cut) then Continue;                         // ilha de material
      AnyMaterial := False;
      for K := 0 to High(Pts) do
        if InMaterial(Pts[K], Below) then begin AnyMaterial := True; Break; end;
      if AnyMaterial then
        AddFeature(Result, MakeFeature(pfPocket, Cut[I], MaxZ - Floors[F], MinX, MinY));
    end;
  end;
  Result.Ok := True;
end;

function AnalyzePartFile(const FileName: string): TPartAnalysis;
var Tris: TPartTriangles; Err: string;
begin
  if not LoadPartTriangles(FileName, Tris, Err) then
  begin
    Result := Default(TPartAnalysis); Result.Error := Err; Exit;
  end;
  Result := AnalyzePartTriangles(Tris);
end;

function PartFeatureText(const F: TPartFeature): string;
var FS: TFormatSettings;
  function N(V: Double): string; begin Result := FormatFloat('0.##', V, FS); end;
begin
  FS := DefaultFormatSettings; FS.DecimalSeparator := ',';
  case F.Kind of
    pfOutline: Result := Format('Contorno externo %s x %s mm, profundidade %s mm', [N(F.SizeX), N(F.SizeY), N(F.Depth)]);
    pfThroughHole: Result := Format('Furo passante diametro %s mm em X %s Y %s', [N(F.Diameter), N(F.CenterX), N(F.CenterY)]);
    pfThroughCut: Result := Format('Recorte passante %s x %s mm', [N(F.SizeX), N(F.SizeY)]);
    pfPocket:
      if F.IsCircle then
        Result := Format('Bolsao redondo diametro %s mm em X %s Y %s, profundidade %s mm', [N(F.Diameter), N(F.CenterX), N(F.CenterY), N(F.Depth)])
      else
        Result := Format('Bolsao %s x %s mm, profundidade %s mm', [N(F.SizeX), N(F.SizeY), N(F.Depth)]);
  end;
end;

end.
