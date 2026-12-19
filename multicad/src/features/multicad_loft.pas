unit multicad_loft;

{ MultiCAD - Ressalto/Base por loft (como no SolidWorks): um solido que passa
  por dois ou mais perfis fechados, cada um num esboco (normalmente em planos
  paralelos deslocados). As secoes sao ligadas por superficies regradas, na
  ordem da lista.

  Cada secao usa o contorno externo do esboco (uma regiao, sem ilhas). Os
  contornos sao reamostrados com o mesmo numero de pontos, no mesmo sentido,
  e o ponto inicial de cada um e o que menos torce em relacao a secao
  anterior.

  Parametros no .mcad:
    "sections"  Ids dos esbocos, na ordem
    "merge"     mesclar com o corpo existente }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, fpjson, multicad_types, multicad_feature, multicad_mesh,
  multicad_triangulate;

type
  TCadLoft = class(TCadFeature)
  public
    Sections: array of Integer;
    Merge: Boolean;
    constructor Create; override;
    procedure SaveParams(O: TJSONObject); override;
    procedure LoadParams(O: TJSONObject); override;
    function Validate: string; override;
    function Dependencies: TCadIdArray; override;
  end;

  { Uma secao: contorno fechado (anti-horario no plano do esboco) e o plano. }
  TCadLoftSection = record
    Poly: TCadPoly2;
    Frame: TCadFrame;
  end;

{ Malha fechada do loft. Samples = pontos por secao (0 = automatico). }
function CadLoftMesh(const Secs: array of TCadLoftSection; Samples: Integer;
  const Prefix: string; out AError: string): TCadMesh;

implementation

constructor TCadLoft.Create;
begin
  inherited Create;
  SetKind(cfLoft);
  Merge := True;
end;

procedure TCadLoft.SaveParams(O: TJSONObject);
var A: TJSONArray; I: Integer;
begin
  A := TJSONArray.Create;
  for I := 0 to High(Sections) do A.Add(Sections[I]);
  O.Add('sections', A);
  O.Add('merge', Merge);
end;

procedure TCadLoft.LoadParams(O: TJSONObject);
var D: TJSONData; I: Integer;
begin
  Sections := nil;
  D := O.Find('sections');
  if D is TJSONArray then
  begin
    SetLength(Sections, TJSONArray(D).Count);
    for I := 0 to High(Sections) do Sections[I] := TJSONArray(D).Integers[I];
  end;
  Merge := O.Get('merge', True);
end;

function TCadLoft.Validate: string;
var I, J: Integer;
begin
  Result := '';
  if Length(Sections) < 2 then Exit('Escolha pelo menos dois esboços (perfis)');
  for I := 0 to High(Sections) do
    for J := I + 1 to High(Sections) do
      if Sections[I] = Sections[J] then Exit('O mesmo esboço aparece duas vezes no loft');
end;

function TCadLoft.Dependencies: TCadIdArray;
var I: Integer;
begin
  Result := nil;
  SetLength(Result, Length(Sections));
  for I := 0 to High(Sections) do Result[I] := Sections[I];
end;

{ ---------------- malha ---------------- }

function PolyArea2(const P: TCadPoly2): Double;
var I, J: Integer;
begin
  Result := 0;
  for I := 0 to High(P) do
  begin
    J := (I + 1) mod Length(P);
    Result := Result + P[I].X * P[J].Y - P[J].X * P[I].Y;
  end;
  Result := Result / 2;
end;

{ N pontos igualmente espacados pelo perimetro, a partir do ponto 0 }
function Resample(const P: TCadPoly2; N: Integer): TCadPoly2;
var
  Len, Step, Acc, Seg, T: Double; I, K, J: Integer; A, B: TCadVec2;
begin
  Result := nil;
  SetLength(Result, N);
  Len := 0;
  for I := 0 to High(P) do
  begin
    J := (I + 1) mod Length(P);
    Len := Len + Hypot(P[J].X - P[I].X, P[J].Y - P[I].Y);
  end;
  Step := Len / N;
  K := 0; Acc := 0;
  I := 0;
  A := P[0];
  J := 1 mod Length(P);
  B := P[J];
  Seg := Hypot(B.X - A.X, B.Y - A.Y);
  while K < N do
  begin
    if Acc + Seg >= K * Step - 1E-12 then
    begin
      if Seg > 1E-15 then T := (K * Step - Acc) / Seg else T := 0;
      T := EnsureRange(T, 0, 1);
      Result[K] := V2(A.X + (B.X - A.X) * T, A.Y + (B.Y - A.Y) * T);
      Inc(K);
    end
    else
    begin
      Acc := Acc + Seg;
      Inc(I);
      if I > High(P) then
      begin
        { erro de arredondamento no fim: completa com o ultimo ponto }
        while K < N do begin Result[K] := P[0]; Inc(K); end;
        Break;
      end;
      A := P[I];
      B := P[(I + 1) mod Length(P)];
      Seg := Hypot(B.X - A.X, B.Y - A.Y);
    end;
  end;
end;

function CadLoftMesh(const Secs: array of TCadLoftSection; Samples: Integer;
  const Prefix: string; out AError: string): TCadMesh;
var
  N, S, I, J, K, Best, F, FSide: Integer;
  W: array of array of TCadVec3;
  P2: array of TCadPoly2;
  N0, Ni, Dir: TCadVec3;
  Cost, BestCost: Double;
  Tmp: array of TCadVec3;
  Pts: TCadPoly2;
  Tris: TCadTriIdxArray;
  Flip: Boolean;
  M: TCadMesh;
  C0, C1: TCadVec3;

  function Centroid(const A: array of TCadVec3): TCadVec3;
  var Q: Integer;
  begin
    Result := V3(0, 0, 0);
    for Q := 0 to High(A) do Result := VAdd(Result, A[Q]);
    Result := VScale(Result, 1 / Max(1, Length(A)));
  end;

  procedure Cap(SecIdx: Integer; const Name: string; Outward: TCadVec3);
  var Q: Integer; A, B, C: TCadVec3; Nrm: TCadVec3; Fc: Integer;
  begin
    Fc := M.AddPlaneFace(Name, W[SecIdx][0], VNorm(Outward));
    if not CadTriangulate(P2[SecIdx], nil, Pts, Tris, AError) then Exit;
    for Q := 0 to High(Tris) do
    begin
      A := FrameToWorld(Secs[SecIdx].Frame, Pts[Tris[Q].A]);
      B := FrameToWorld(Secs[SecIdx].Frame, Pts[Tris[Q].B]);
      C := FrameToWorld(Secs[SecIdx].Frame, Pts[Tris[Q].C]);
      Nrm := VCross(VSub(B, A), VSub(C, A));
      if VDot(Nrm, Outward) < 0 then M.AddTriP(A, C, B, Fc) else M.AddTriP(A, B, C, Fc);
    end;
  end;

begin
  Result := nil;
  AError := '';
  if Length(Secs) < 2 then begin AError := 'O loft precisa de pelo menos duas seções'; Exit; end;
  N := Samples;
  if N <= 0 then
  begin
    N := 64;
    for S := 0 to High(Secs) do N := Max(N, Length(Secs[S].Poly));
    N := Min(N, 720);
  end;
  SetLength(P2, Length(Secs));
  SetLength(W, Length(Secs), N);
  { mesmo sentido em todas as secoes (visto pela normal da primeira) }
  N0 := Secs[0].Frame.Normal;
  for S := 0 to High(Secs) do
  begin
    if Length(Secs[S].Poly) < 3 then begin AError := Format('Seção %d sem contorno', [S + 1]); Exit; end;
    P2[S] := Copy(Secs[S].Poly);
    Ni := Secs[S].Frame.Normal;
    Flip := (PolyArea2(P2[S]) > 0) <> (VDot(Ni, N0) > 0);
    if Flip then
    begin
      Pts := Copy(P2[S]);
      for I := 0 to High(Pts) do P2[S][I] := Pts[High(Pts) - I];
    end;
    P2[S] := Resample(P2[S], N);
    for I := 0 to N - 1 do W[S][I] := FrameToWorld(Secs[S].Frame, P2[S][I]);
  end;
  { ponto inicial que menos torce em relacao a secao anterior }
  SetLength(Tmp, N);
  for S := 1 to High(Secs) do
  begin
    C0 := Centroid(W[S - 1]); C1 := Centroid(W[S]);
    Best := 0; BestCost := MaxDouble;
    for K := 0 to N - 1 do
    begin
      Cost := 0;
      for I := 0 to N - 1 do
        Cost := Cost + VDist(VSub(W[S][(I + K) mod N], C1), VSub(W[S - 1][I], C0));
      if Cost < BestCost then begin BestCost := Cost; Best := K; end;
    end;
    if Best <> 0 then
    begin
      for I := 0 to N - 1 do Tmp[I] := W[S][(I + Best) mod N];
      for I := 0 to N - 1 do W[S][I] := Tmp[I];
      Pts := Copy(P2[S]);
      for I := 0 to N - 1 do P2[S][I] := Pts[(I + Best) mod N];
    end;
  end;
  Dir := VSub(Centroid(W[High(W)]), Centroid(W[0]));
  if VLen(Dir) < CAD_TOL then begin AError := 'As seções do loft estão no mesmo lugar'; Exit; end;
  M := TCadMesh.Create;
  Cap(0, Prefix + '/inicio', VNeg(Dir));
  if AError <> '' then begin M.Free; Exit; end;
  Cap(High(Secs), Prefix + '/fim', Dir);
  if AError <> '' then begin M.Free; Exit; end;
  FSide := -1;
  for S := 0 to High(Secs) - 1 do
  begin
    F := M.FaceIndex(Prefix + '/lat' + IntToStr(S + 1));
    if F < 0 then
      F := M.AddFace(CadFaceInfo(Prefix + '/lat' + IntToStr(S + 1), skOther, W[S][0], Dir));
    FSide := F;
    for I := 0 to N - 1 do
    begin
      J := (I + 1) mod N;
      { lacos anti-horarios pela normal N0: a lateral olha para fora quando o
        loft anda no sentido de N0; senao inverte }
      if VDot(Dir, N0) >= 0 then
        M.AddQuadP(W[S][I], W[S][J], W[S + 1][J], W[S + 1][I], FSide)
      else
        M.AddQuadP(W[S][I], W[S + 1][I], W[S + 1][J], W[S][J], FSide);
    end;
  end;
  if M.Volume < 0 then M.Flip;
  if not M.CheckClosed(AError) then
  begin
    AError := 'Sólido inválido: ' + AError;
    M.Free;
    Exit;
  end;
  if M.Volume <= 1E-9 then
  begin
    AError := 'Sólido com volume nulo';
    M.Free;
    Exit;
  end;
  Result := M;
end;

initialization
  RegisterCadFeature(cfLoft, TCadLoft);
end.
