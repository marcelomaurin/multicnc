unit multiphysics_study;

{ Estudo da flexao a partir do resultado do FEM: esforco cortante, momento
  fletor, flecha e tensao ao longo da peca, e o esforco em cada apoio.

  Cortante e momento saem do equilibrio das forcas de um lado de cada secao
  (cargas nos nos + reacoes), e nao de formula de viga: valem para qualquer
  numero de apoios. Forcas e apoios em ponto ou linha entram na posicao
  exata; carga espalhada (pressao, peso) e distribuida pela largura de um
  elemento.

  Convencao: forcas positivas no sentido do eixo global D; momento positivo
  quando a peca abre do lado negativo de D (viga carregada para baixo entre
  dois apoios). }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Math, multiphysics_vector, multiphysics_mesh, multiphysics_sparse, multiphysics_fem;

type
  { esforco de um apoio na peca = F0 + fator * F1; momento em volta de At }
  TSupportEffort = record
    Name: string;
    At: TVector3;
    F0, F1, M0, M1: TVector3;
  end;
  TSupportEfforts = array of TSupportEffort;

  TStudyPlace = record
    X: Double;             { posicao na peca (m), a partir da ponta de menor coordenada }
    Name: string;
    Support: Boolean;
  end;

  TBendingStudy = record
    HasForce: Boolean;     { ha carga transversal ou axial para mostrar esforcos }
    Beam: Boolean;         { os graficos ao longo da peca valem }
    Reason: string;        { por que nao valem }
    Short: Boolean;        { comprimento < 5 x altura: teoria de viga e aproximada }
    Skew: Boolean;         { ha carga importante fora do plano mostrado }
    L, D: Integer;         { eixo do comprimento e da flexao (0..2) }
    Load: Integer;         { eixo da maior carga: as reacoes sao mostradas nele }
    Sense: Double;         { sentido da carga em Load: -1 ou 1 }
    Len, Height: Double;
    X, V, M: TDoubleArray;          { m, N, N m }
    DX, Defl: TDoubleArray;         { m, m (deslocamento em D) }
    SX, Stress: TDoubleArray;       { m, Pa (maior von Mises da secao) }
    Places: array of TStudyPlace;
  end;

{ esforcos dos apoios em ponto ou linha (os de face inteira entram por quem
  conhece as condicoes: ver AddFaceSupport) }
procedure RegionSupports(const Regions: array of TFEMRegion; var S: TSupportEfforts);
procedure AddFaceSupport(M: TFEMMesh; const R: TStaticResult; const Tags: TIntArray; const AName: string;
  var Used: TBoolArrayHelper; var S: TSupportEfforts);
{ H = tamanho do elemento (m) }
function BendingStudy(M: TFEMMesh; const R: TStaticResult; const Regions: array of TFEMRegion;
  const S: TSupportEfforts; H: Double): TBendingStudy;
function Axis(const V: TVector3; K: Integer): Double;
{ parte do momento M do apoio que flete a peca no plano L-D, em modulo }
function SupportMoment(const St: TBendingStudy; const E: TSupportEffort; Factor: Double): Double;
{ forca com que a peca empurra o apoio; negativo = a peca puxa o apoio }
function SupportForce(const St: TBendingStudy; const E: TSupportEffort; Factor: Double): Double;

implementation

function Axis(const V: TVector3; K: Integer): Double;
begin
  case K of 0: Result := V.X; 1: Result := V.Y; else Result := V.Z; end;
end;

function NodeVec(const A: TDoubleArray; I: Integer): TVector3;
begin
  if Length(A) < 3 * I + 3 then Result := V3(0, 0, 0)
  else Result := V3(A[3 * I], A[3 * I + 1], A[3 * I + 2]);
end;

procedure RegionSupports(const Regions: array of TFEMRegion; var S: TSupportEfforts);
var
  I, J, N: Integer;
  F0: TVector3;
begin
  for I := 0 to High(Regions) do
  begin
    if (Regions[I].Kind = flForce) or (Length(Regions[I].Pts) = 0) then Continue;
    N := Length(S);
    SetLength(S, N + 1);
    S[N] := Default(TSupportEffort);
    S[N].Name := Regions[I].Name;
    for J := 0 to High(Regions[I].Pts) do
      S[N].At := VAdd(S[N].At, VScale(Regions[I].Pts[J].Pos, Regions[I].Pts[J].Share));
    for J := 0 to High(Regions[I].PtForce) do
    begin
      F0 := VSub(Regions[I].PtForce[J], Regions[I].PtForce1[J]);
      S[N].F0 := VAdd(S[N].F0, F0);
      S[N].F1 := VAdd(S[N].F1, Regions[I].PtForce1[J]);
      S[N].M0 := VAdd(S[N].M0, VCross(VSub(Regions[I].Pts[J].Pos, S[N].At), F0));
      S[N].M1 := VAdd(S[N].M1, VCross(VSub(Regions[I].Pts[J].Pos, S[N].At), Regions[I].PtForce1[J]));
    end;
  end;
end;

procedure AddFaceSupport(M: TFEMMesh; const R: TStaticResult; const Tags: TIntArray; const AName: string;
  var Used: TBoolArrayHelper; var S: TSupportEfforts);
var
  I, J, N, Cnt: Integer;
  Ids, All: TIntArray;
  F0, F1: TVector3;
begin
  if Length(Used) <> M.NodeCount then
  begin
    SetLength(Used, M.NodeCount);
    for I := 0 to High(Used) do Used[I] := False;
  end;
  N := Length(S);
  SetLength(S, N + 1);
  S[N] := Default(TSupportEffort);
  S[N].Name := AName;
  All := nil; Cnt := 0;
  for I := 0 to High(Tags) do
  begin
    Ids := M.NodesOfTag(Tags[I]);
    for J := 0 to High(Ids) do
      { no na aresta de duas faces presas conta uma vez }
      if not Used[Ids[J]] then
      begin
        Used[Ids[J]] := True;
        SetLength(All, Cnt + 1); All[Cnt] := Ids[J]; Inc(Cnt);
        S[N].At := VAdd(S[N].At, M.Nodes[Ids[J]]);
      end;
  end;
  if Cnt = 0 then begin SetLength(S, N); Exit; end;
  S[N].At := VScale(S[N].At, 1 / Cnt);
  for I := 0 to High(All) do
  begin
    F1 := NodeVec(R.NodeReaction1, All[I]);
    F0 := VSub(NodeVec(R.NodeReaction, All[I]), F1);
    S[N].F0 := VAdd(S[N].F0, F0);
    S[N].F1 := VAdd(S[N].F1, F1);
    S[N].M0 := VAdd(S[N].M0, VCross(VSub(M.Nodes[All[I]], S[N].At), F0));
    S[N].M1 := VAdd(S[N].M1, VCross(VSub(M.Nodes[All[I]], S[N].At), F1));
  end;
end;

function SupportMoment(const St: TBendingStudy; const E: TSupportEffort; Factor: Double): Double;
begin
  Result := Abs(Axis(VAdd(E.M0, VScale(E.M1, Factor)), 3 - St.L - St.D));
end;

function SupportForce(const St: TBendingStudy; const E: TSupportEffort; Factor: Double): Double;
begin
  Result := -St.Sense * Axis(VAdd(E.F0, VScale(E.F1, Factor)), St.Load);
end;

function BendingStudy(M: TFEMMesh; const R: TStaticResult; const Regions: array of TFEMRegion;
  const S: TSupportEfforts; H: Double): TBendingStudy;
type
  TAction = record
    X, Z, FD, FL, W: Double;    { W = largura em que a forca se espalha; 0 = concentrada }
  end;
var
  Act: array of TAction;
  NA, I, J, K, NB, Part, Cr: Integer;
  Lo, Hi, Size, Cen, P, F, Sum, Tot: TVector3;
  Vol, V, Eps, XX, Wd: Double;
  Pt: array of Double;
  Cnt: array of Integer;
  Bv: TDoubleArray;

  procedure Add(const APos, AF: TVector3; AW: Double);
  begin
    if Abs(AF.X) + Abs(AF.Y) + Abs(AF.Z) = 0 then Exit;
    if NA >= Length(Act) then SetLength(Act, 2 * NA + 64);
    Act[NA].X := Axis(APos, Result.L) - Axis(Lo, Result.L);
    Act[NA].Z := Axis(APos, Result.D) - Axis(Cen, Result.D);
    Act[NA].FD := Axis(AF, Result.D);
    Act[NA].FL := Axis(AF, Result.L);
    { junto das pontas nao espalha: a carga sairia da peca }
    if (Act[NA].X < AW) or (Act[NA].X > Result.Len - AW) then AW := 0;
    Act[NA].W := AW;
    Inc(NA);
  end;

  procedure At(AX: Double);
  var
    Q, N: Integer;
    U, SV, SM: Double;
  begin
    SV := 0; SM := 0;
    for Q := 0 to NA - 1 do
      with Act[Q] do
      begin
        if W > 0 then
        begin
          U := EnsureRange((AX - (X - W / 2)) / W, 0, 1);
          if U = 0 then Continue;
          SV := SV + U * FD;
          if U < 1 then SM := SM + FD * U * U * W / 2 else SM := SM + FD * (AX - X);
          SM := SM + U * Z * FL;
        end
        else if AX > X then
        begin
          SV := SV + FD;
          SM := SM + (AX - X) * FD + Z * FL;
        end;
      end;
    N := Length(Result.X);
    SetLength(Result.X, N + 1); SetLength(Result.V, N + 1); SetLength(Result.M, N + 1);
    Result.X[N] := AX; Result.V[N] := SV; Result.M[N] := SM;
  end;

  procedure Mark(AX: Double);
  begin
    if (AX >= 0) and (AX <= Result.Len) then begin SetLength(Pt, Length(Pt) + 1); Pt[High(Pt)] := AX; end;
  end;

  procedure Place(const AP: TVector3; const AName: string; ASupport: Boolean);
  begin
    SetLength(Result.Places, Length(Result.Places) + 1);
    with Result.Places[High(Result.Places)] do
    begin
      X := Axis(AP, Result.L) - Axis(Lo, Result.L);
      Name := AName;
      Support := ASupport;
    end;
  end;

  { media ou maximo por secao }
  procedure Bins(AW: Double; Stress: Boolean; out OX, OV: TDoubleArray);
  var
    Q, B, C: Integer;
    Y: Double;
  begin
    NB := EnsureRange(Round(Result.Len / AW), 4, 400);
    Bv := nil; Cnt := nil;
    SetLength(Bv, NB + 1); SetLength(Cnt, NB + 1);
    for B := 0 to NB do begin Bv[B] := 0; Cnt[B] := 0; end;
    for Q := 0 to M.NodeCount - 1 do
    begin
      if Stress and (Length(R.SkipNode) = M.NodeCount) and R.SkipNode[Q] then Continue;
      Y := Axis(M.Nodes[Q], Result.L) - Axis(Lo, Result.L);
      B := EnsureRange(Round(Y / Result.Len * NB), 0, NB);
      if Stress then Bv[B] := Max(Bv[B], R.VonMises[Q])
      else Bv[B] := Bv[B] + R.U[3 * Q + Result.D];
      Inc(Cnt[B]);
    end;
    OX := nil; OV := nil; C := 0;
    SetLength(OX, NB + 1); SetLength(OV, NB + 1);
    for B := 0 to NB do
      if Cnt[B] > 0 then
      begin
        OX[C] := Result.Len * B / NB;
        if Stress then OV[C] := Bv[B] else OV[C] := Bv[B] / Cnt[B];
        Inc(C);
      end;
    SetLength(OX, C); SetLength(OV, C);
  end;

begin
  Result := Default(TBendingStudy);
  Result.Sense := -1;
  Result.Load := 2; Result.D := 2;
  if (M.NodeCount = 0) or not R.Ok then Exit;
  { maior carga aplicada; sem forca (so deslocamento imposto), a maior reacao }
  Tot := V3(0, 0, 0); Sum := V3(0, 0, 0);
  for I := 0 to M.NodeCount - 1 do
  begin
    F := NodeVec(R.NodeLoad, I);
    Tot := VAdd(Tot, V3(Abs(F.X), Abs(F.Y), Abs(F.Z))); Sum := VAdd(Sum, F);
  end;
  for I := 0 to High(Regions) do
    if Regions[I].Kind = flForce then
    begin
      F := Regions[I].Vec;
      Tot := VAdd(Tot, V3(Abs(F.X), Abs(F.Y), Abs(F.Z))); Sum := VAdd(Sum, F);
    end;
  if Tot.X + Tot.Y + Tot.Z = 0 then
    for I := 0 to High(S) do
    begin
      F := VAdd(S[I].F0, S[I].F1);
      Tot := VAdd(Tot, V3(Abs(F.X), Abs(F.Y), Abs(F.Z))); Sum := VSub(Sum, F);
    end;
  if Tot.X + Tot.Y + Tot.Z = 0 then begin Result.Reason := 'sem carga'; Exit; end;
  Result.HasForce := True;
  Result.Load := 0;
  for K := 1 to 2 do if Axis(Tot, K) > Axis(Tot, Result.Load) * (1 + 1e-9) then Result.Load := K;
  if Axis(Sum, Result.Load) > 0 then Result.Sense := 1;

  Lo := M.Nodes[0]; Hi := Lo;
  for I := 1 to M.NodeCount - 1 do
  begin
    P := M.Nodes[I];
    Lo := V3(Min(Lo.X, P.X), Min(Lo.Y, P.Y), Min(Lo.Z, P.Z));
    Hi := V3(Max(Hi.X, P.X), Max(Hi.Y, P.Y), Max(Hi.Z, P.Z));
  end;
  Size := VSub(Hi, Lo);
  Result.L := 0;
  for K := 1 to 2 do if Axis(Size, K) > Axis(Size, Result.L) * (1 + 1e-9) then Result.L := K;
  Result.Len := Axis(Size, Result.L);
  Result.D := (Result.L + 1) mod 3;
  Cr := (Result.L + 2) mod 3;
  if Axis(Tot, Cr) > Axis(Tot, Result.D) then begin K := Result.D; Result.D := Cr; Cr := K; end;
  Result.Height := Axis(Size, Result.D);

  Part := -1;
  for I := 0 to M.ElemCount - 1 do
    if Part < 0 then Part := M.Elems[I].Part
    else if M.Elems[I].Part <> Part then
    begin
      Result.Reason := 'Os gráficos ao longo da peça valem para uma peça só.';
      Exit;
    end;
  if Axis(Tot, Result.D) < 0.05 * (Tot.X + Tot.Y + Tot.Z) then
  begin
    Result.Reason := 'A força está no sentido do comprimento: a peça é puxada ou comprimida, sem flexão.';
    Exit;
  end;
  if Result.Len < 2 * Max(Axis(Size, Result.D), Axis(Size, Cr)) then
  begin
    Result.Reason := 'A peça não tem forma de viga (comprimento menor que o dobro da altura ou da largura).';
    Exit;
  end;
  Result.Beam := True;
  Result.Short := Result.Len < 5 * Result.Height;
  Result.Skew := Axis(Tot, Cr) > 0.1 * Axis(Tot, Result.D);

  { centro da secao, para o momento das forcas ao longo da peca }
  Cen := V3(0, 0, 0); Vol := 0;
  for I := 0 to M.ElemCount - 1 do
  begin
    V := M.ElemVolume(I);
    P := V3(0, 0, 0);
    for J := 0 to 3 do P := VAdd(P, VScale(M.Nodes[M.Elems[I].N[J]], 0.25));
    Cen := VAdd(Cen, VScale(P, V)); Vol := Vol + V;
  end;
  Cen := VScale(Cen, 1 / Max(Vol, 1e-300));

  NA := 0; Act := nil; Pt := nil;
  Wd := Min(H, Result.Len / 10);
  for I := 0 to M.NodeCount - 1 do
  begin
    Add(M.Nodes[I], NodeVec(R.NodeLoad, I), Wd);
    Add(M.Nodes[I], NodeVec(R.NodeReaction, I), 0);
  end;
  for I := 0 to High(Regions) do
    for J := 0 to High(Regions[I].Pts) do
    begin
      if Regions[I].Kind = flForce then Add(Regions[I].Pts[J].Pos, VScale(Regions[I].Vec, Regions[I].Pts[J].Share), 0)
      else Add(Regions[I].Pts[J].Pos, Regions[I].PtForce[J], 0);
      Mark(Axis(Regions[I].Pts[J].Pos, Result.L) - Axis(Lo, Result.L));
    end;
  for I := 0 to High(S) do Place(S[I].At, S[I].Name, True);
  for I := 0 to High(Regions) do
    if Regions[I].Kind = flForce then
    begin
      P := V3(0, 0, 0);
      for J := 0 to High(Regions[I].Pts) do P := VAdd(P, VScale(Regions[I].Pts[J].Pos, Regions[I].Pts[J].Share));
      Place(P, Regions[I].Name, False);
    end;

  { dos dois lados de cada forca concentrada: o cortante da o degrau }
  Eps := 1e-7 * Result.Len;
  K := Length(Pt);
  for I := 0 to K - 1 do begin XX := Pt[I]; Mark(XX - Eps); Mark(XX + Eps); end;
  for I := 0 to 200 do Mark(Result.Len * I / 200);
  Mark(Eps); Mark(Result.Len - Eps);
  for I := 1 to High(Pt) do
  begin
    XX := Pt[I]; J := I - 1;
    while (J >= 0) and (Pt[J] > XX) do begin Pt[J + 1] := Pt[J]; Dec(J); end;
    Pt[J + 1] := XX;
  end;
  for I := 0 to High(Pt) do
    if (I = 0) or (Pt[I] > Pt[I - 1]) then At(Pt[I]);
  { elemento quadratico tem nos no meio da aresta }
  Bins(H / M.Order, False, Result.DX, Result.Defl);
  Bins(H, True, Result.SX, Result.Stress);
end;

end.
