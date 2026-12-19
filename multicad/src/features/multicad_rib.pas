unit multicad_rib;

{ MultiCAD - Nervura, como no SolidWorks: um esboco ABERTO (linhas e arcos)
  vira uma parede de espessura dada, simetrica ao plano do esboco, que cresce
  no proprio plano, perpendicular a linha, ate encontrar o corpo.

  Como e feita (CadRibPolygon):
  - o corpo e cortado pelo plano do esboco (secao em segmentos 2D);
  - a linha do esboco e amostrada; de cada ponto sai um raio no sentido da
    nervura ate a secao do corpo (entra 0,05 mm no material para a uniao);
  - o contorno "linha + pontos de chegada" e extrudado com a espessura
    (metade para cada lado do plano) e unido ao corpo.
  O sentido e o lado em que os raios encontram o corpo; Flip inverte.

  Parametros no .mcad:
    "sketch"     Id do esboco aberto
    "thickness"  espessura (mm)
    "flip"       inverte o sentido }

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses Classes, SysUtils, Math, fpjson, multicad_types, multicad_feature, multicad_mesh,
  multicad_sketch, multicad_triangulate;

type
  TCadRib = class(TCadFeature)
  public
    SketchId: Integer;
    Thickness: Double;
    Flip: Boolean;
    constructor Create; override;
    procedure SaveParams(O: TJSONObject); override;
    procedure LoadParams(O: TJSONObject); override;
    function Validate: string; override;
    function Dependencies: TCadIdArray; override;
    function SetNumParam(const AKey: string; AValue: Double): Boolean; override;
  end;

{ Linha aberta do esboco (linhas e arcos, sem construcao), em ordem. }
function CadRibChain(S: TCadSketch; out Pts: TCadPoly2; out AError: string): Boolean;
{ Contorno da nervura no plano Fr: Chain ate a secao do corpo M. }
function CadRibPolygon(M: TCadMesh; const Fr: TCadFrame; const Chain: TCadPoly2; Flip: Boolean;
  out Poly: TCadPoly2; out AError: string): Boolean;

implementation

const
  RIB_INTO = 0.05;   { mm que a nervura entra no corpo }

constructor TCadRib.Create;
begin
  inherited Create;
  SetKind(cfRib);
  Thickness := 2;
end;

procedure TCadRib.SaveParams(O: TJSONObject);
begin
  O.Add('sketch', SketchId);
  O.Add('thickness', Thickness);
  if Flip then O.Add('flip', True);
end;

procedure TCadRib.LoadParams(O: TJSONObject);
begin
  SketchId := Round(JNum(O, 'sketch', 0));
  Thickness := JNum(O, 'thickness', 2);
  Flip := JBool(O, 'flip', False);
end;

function TCadRib.Validate: string;
begin
  Result := '';
  if SketchId <= 0 then Result := 'Escolha o esboço aberto da nervura'
  else if Thickness <= 0 then Result := 'A espessura deve ser maior que zero';
end;

function TCadRib.Dependencies: TCadIdArray;
begin
  Result := nil;
  SetLength(Result, 1);
  Result[0] := SketchId;
end;

function TCadRib.SetNumParam(const AKey: string; AValue: Double): Boolean;
begin
  Result := True;
  if AKey = 'thickness' then Thickness := AValue
  else Result := inherited SetNumParam(AKey, AValue);
end;

{ ---------------- geometria ---------------- }

type
  TSeg2 = record A, B: TCadVec2; end;

function Same2(const A, B: TCadVec2): Boolean;
begin
  Result := Hypot(A.X - B.X, A.Y - B.Y) < 1e-6;
end;

function CadRibChain(S: TCadSketch; out Pts: TCadPoly2; out AError: string): Boolean;
var
  Segs: array of TCadPoly2;  { cada entidade como polilinha }
  Used: array of Boolean;
  I, K, N, J: Integer; E: TSketchEntity; P: TCadPoly2; A0, A1, Sweep: Double; Grew: Boolean;
  Head, Tail: TCadVec2;

  procedure Append(const Q: TCadPoly2; AtEnd, Reverse: Boolean);
  var M, L: Integer; R: TCadPoly2;
  begin
    R := nil;
    SetLength(R, Length(Q));
    for M := 0 to High(Q) do
      if Reverse then R[M] := Q[High(Q) - M] else R[M] := Q[M];
    if AtEnd then
    begin
      L := Length(Pts);
      SetLength(Pts, L + Length(R) - 1);
      for M := 1 to High(R) do Pts[L + M - 1] := R[M];
    end
    else
    begin
      SetLength(R, Length(R) - 1);   { tira o ponto comum }
      Pts := Concat(R, Pts);
    end;
  end;

begin
  Result := False;
  Pts := nil;
  Segs := nil;
  for I := 0 to S.EntityCount - 1 do
  begin
    E := S.Entity(I);
    if E.Construction or E.Centerline then Continue;
    P := nil;
    case E.Kind of
      seLine, seEllipse, seSpline:
        if E.Kind = seLine then
        begin
          SetLength(P, 2); P[0] := E.P1; P[1] := E.P2;
        end;
      seArc:
        begin
          A0 := ArcTan2(E.P2.Y - E.P1.Y, E.P2.X - E.P1.X);
          A1 := ArcTan2(E.P3.Y - E.P1.Y, E.P3.X - E.P1.X);
          Sweep := A1 - A0;
          while Sweep <= 0 do Sweep := Sweep + 2 * Pi;
          N := Max(4, Ceil(Sweep / (2 * Pi) * 72));
          SetLength(P, N + 1);
          for K := 0 to N do
            P[K] := V2(E.P1.X + E.Radius * Cos(A0 + Sweep * K / N), E.P1.Y + E.Radius * Sin(A0 + Sweep * K / N));
        end;
      seCircle:
        begin
          AError := 'A nervura usa um esboço aberto (linhas e arcos), sem círculos';
          Exit;
        end;
    end;
    if Length(P) >= 2 then
    begin
      SetLength(Segs, Length(Segs) + 1);
      Segs[High(Segs)] := P;
    end;
  end;
  if Length(Segs) = 0 then
  begin
    AError := 'O esboço da nervura não tem linhas';
    Exit;
  end;
  SetLength(Used, Length(Segs));
  for I := 0 to High(Used) do Used[I] := False;
  Pts := Copy(Segs[0]);
  Used[0] := True;
  repeat
    Grew := False;
    Head := Pts[0]; Tail := Pts[High(Pts)];
    for J := 0 to High(Segs) do
    begin
      if Used[J] then Continue;
      P := Segs[J];
      if Same2(P[0], Tail) then begin Append(P, True, False); Used[J] := True; Grew := True; end
      else if Same2(P[High(P)], Tail) then begin Append(P, True, True); Used[J] := True; Grew := True; end
      else if Same2(P[High(P)], Head) then begin Append(P, False, False); Used[J] := True; Grew := True; end
      else if Same2(P[0], Head) then begin Append(P, False, True); Used[J] := True; Grew := True; end;
      if Grew then Break;
    end;
  until not Grew;
  for I := 0 to High(Used) do
    if not Used[I] then
    begin
      AError := 'O esboço da nervura deve ser uma única linha contínua';
      Exit;
    end;
  if Same2(Pts[0], Pts[High(Pts)]) then
  begin
    AError := 'O esboço da nervura deve ser aberto (para contorno fechado use Ressalto)';
    Exit;
  end;
  Result := True;
end;

{ secao da malha pelo plano do esboco, em coordenadas do esboco }
function SectionSegments(M: TCadMesh; const Fr: TCadFrame): specialize TArray<TSeg2>;
var
  I, K, N, Cnt: Integer; T: TCadTri; P: array[0..2] of TCadVec3; D: array[0..2] of Double;
  Q: array[0..1] of TCadVec3; Sg: TSeg2;

  function To2(const W: TCadVec3): TCadVec2;
  var R: TCadVec3;
  begin
    R := VSub(W, Fr.Origin);
    Result := V2(VDot(R, Fr.XDir), VDot(R, Fr.YDir));
  end;

begin
  Result := nil;
  N := 0;
  for I := 0 to M.TriCount - 1 do
  begin
    T := M.Tris[I];
    P[0] := M.Verts[T.A]; P[1] := M.Verts[T.B]; P[2] := M.Verts[T.C];
    for K := 0 to 2 do D[K] := VDot(VSub(P[K], Fr.Origin), Fr.Normal);
    Cnt := 0;
    for K := 0 to 2 do
      if ((D[K] > 0) <> (D[(K + 1) mod 3] > 0)) and (Cnt < 2) then
      begin
        Q[Cnt] := VAdd(P[K], VScale(VSub(P[(K + 1) mod 3], P[K]), D[K] / (D[K] - D[(K + 1) mod 3])));
        Inc(Cnt);
      end;
    if Cnt = 2 then
    begin
      Sg.A := To2(Q[0]); Sg.B := To2(Q[1]);
      if N >= Length(Result) then SetLength(Result, Max(64, N * 2));
      Result[N] := Sg;
      Inc(N);
    end;
  end;
  SetLength(Result, N);
end;

{ menor distancia ao longo do raio O + t*Dir (t >= 0; ponto ja na borda = 0) ate os segmentos; -1 = nenhum }
function RayHit(const Segs: specialize TArray<TSeg2>; const O, Dir: TCadVec2): Double;
var I: Integer; Ex, Ey, Den, T, U, Wx, Wy: Double;
begin
  Result := -1;
  for I := 0 to High(Segs) do
  begin
    Ex := Segs[I].B.X - Segs[I].A.X; Ey := Segs[I].B.Y - Segs[I].A.Y;
    Den := Dir.X * Ey - Dir.Y * Ex;
    if Abs(Den) < 1e-12 then Continue;
    Wx := Segs[I].A.X - O.X; Wy := Segs[I].A.Y - O.Y;
    T := (Wx * Ey - Wy * Ex) / Den;
    U := (Wx * Dir.Y - Wy * Dir.X) / Den;
    if (T >= -1e-7) and (U >= -1e-9) and (U <= 1 + 1e-9) then
      if (Result < 0) or (Max(0, T) < Result) then Result := Max(0, T);
  end;
end;

function CadRibPolygon(M: TCadMesh; const Fr: TCadFrame; const Chain: TCadPoly2; Flip: Boolean;
  out Poly: TCadPoly2; out AError: string): Boolean;
var
  Segs: specialize TArray<TSeg2>; Samples: TCadPoly2; I, K, N, Hits, Side: Integer; L, Total, Step, H: Double;
  Dir, A, B: TCadVec2; Hit: array of Double; Tx, Ty, Len: Double;
begin
  Result := False;
  Poly := nil;
  Segs := SectionSegments(M, Fr);
  if Length(Segs) = 0 then
  begin
    AError := 'O plano do esboço não corta o corpo: a nervura não tem onde se apoiar';
    Exit;
  end;
  { direcao: perpendicular a reta que liga as pontas da linha }
  Tx := Chain[High(Chain)].X - Chain[0].X; Ty := Chain[High(Chain)].Y - Chain[0].Y;
  Len := Hypot(Tx, Ty);
  if Len < 1e-9 then begin AError := 'A linha da nervura é curta demais'; Exit; end;
  Total := 0;
  for I := 1 to High(Chain) do Total := Total + Hypot(Chain[I].X - Chain[I - 1].X, Chain[I].Y - Chain[I - 1].Y);
  Step := Max(Total / 400, Min(0.5, Total / 20));
  { amostras ao longo da linha (inclui todos os vertices) }
  Samples := nil;
  for I := 1 to High(Chain) do
  begin
    A := Chain[I - 1]; B := Chain[I];
    L := Hypot(B.X - A.X, B.Y - A.Y);
    N := Max(1, Ceil(L / Step));
    for K := 0 to N - 1 do
    begin
      SetLength(Samples, Length(Samples) + 1);
      Samples[High(Samples)] := V2(A.X + (B.X - A.X) * K / N, A.Y + (B.Y - A.Y) * K / N);
    end;
  end;
  SetLength(Samples, Length(Samples) + 1);
  Samples[High(Samples)] := Chain[High(Chain)];
  { lado: o que tem mais raios encontrando o corpo (Flip inverte) }
  Side := 1;
  Hits := 0;
  for I := 0 to High(Samples) do
    if RayHit(Segs, Samples[I], V2(-Ty / Len, Tx / Len)) > 0 then Inc(Hits) else Dec(Hits);
  if Hits < 0 then Side := -1;
  if Flip then Side := -Side;
  Dir := V2(-Ty / Len * Side, Tx / Len * Side);
  SetLength(Hit, Length(Samples));
  for I := 0 to High(Samples) do
  begin
    H := RayHit(Segs, Samples[I], Dir);
    if H < 0 then   { raio que nao acha o corpo }
    begin
      AError := 'A nervura não encontra o corpo nesse sentido (use "Inverter sentido" ou ajuste a linha)';
      Exit;
    end;
    Hit[I] := H + RIB_INTO;
  end;
  SetLength(Poly, 2 * Length(Samples));
  for I := 0 to High(Samples) do
  begin
    Poly[I] := Samples[I];
    Poly[High(Poly) - I] := V2(Samples[I].X + Dir.X * Hit[I], Samples[I].Y + Dir.Y * Hit[I]);
  end;
  { anti-horario }
  L := 0;
  for I := 0 to High(Poly) do
    L := L + Poly[I].X * Poly[(I + 1) mod Length(Poly)].Y - Poly[(I + 1) mod Length(Poly)].X * Poly[I].Y;
  if L < 0 then
    for I := 0 to Length(Poly) div 2 - 1 do
    begin
      A := Poly[I]; Poly[I] := Poly[High(Poly) - I]; Poly[High(Poly) - I] := A;
    end;
  Result := True;
end;

initialization
  RegisterCadFeature(cfRib, TCadRib);

end.
