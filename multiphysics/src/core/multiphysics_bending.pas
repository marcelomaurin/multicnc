unit multiphysics_bending;

{ Monta o ensaio de flexao de uma peca: apoios embaixo, forca em cima, nas
  posicoes pedidas. O comprimento e o maior lado da caixa que envolve a peca.

  - Um apoio: a peca fica engastada numa ponta (um apoio simples sozinho nao
    segura nada);
  - Biapoiada: um apoio fixo e um rolete, que deixa a peca deslizar. Dois
    apoios fixos na face de baixo prenderiam a peca e a deixariam mais rigida;
  - Multiapoiada: um apoio fixo e roletes igualmente espacados. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Math, multiphysics_types, multiphysics_vector, multiphysics_mesh,
  multiphysics_project, multiphysics_region;

type
  TBendingKind = (bnCantilever, bnTwoSupports, bnManySupports);

  TBendingSetup = record
    Kind: TBendingKind;
    Supports: Integer;      { so em bnManySupports: 3 ou mais }
    Margin: Double;         { m, da ponta ate o primeiro e o ultimo apoio }
    Force: Double;          { N }
    ForcePos: Double;       { m a partir da ponta; < 0 = onde a flexao e maior }
    Down: TVector3;         { sentido da forca; zero = para baixo }
    Ramp: Boolean;
    RampFrom: Double;       { N }
    RampSteps: Integer;
    { nomes das condicoes, no idioma da tela }
    NmClamp, NmSupport, NmSpin, NmForce: string;
  end;

function BendingSetup(Kind: TBendingKind): TBendingSetup;

{ troca as fixacoes, forcas, pressoes e deslocamentos da peca pelos do ensaio;
  M e a malha atual (com as pecas do projeto). Err: codigo do problema }
function BuildBendingTest(P: TPhysicsProject; M: TFEMMesh; PartIndex: Integer;
  const S: TBendingSetup; out Err: string): Boolean;

type
  TPlacedKind = (plFixed, plRoller, plForce);

{ apoio ou forca no ponto clicado P (m) da face Tag. Rolete segura so na
  direcao que sai da face; a forca empurra para dentro dela. AsLine: de lado a
  lado da peca, atravessado ao comprimento }
function PlacedCondition(M: TFEMMesh; PartIndex, Tag: Integer; const P: TVector3; Kind: TPlacedKind;
  AsLine: Boolean; ForceN: Double; const AName: string): TBoundaryCondition;

{ eixo do comprimento (0..2) e caixa da peca }
function BendingAxis(M: TFEMMesh; PartIndex: Integer; out Lo, Hi: TVector3): Integer;

implementation

function BendingSetup(Kind: TBendingKind): TBendingSetup;
begin
  Result := Default(TBendingSetup);
  Result.Kind := Kind;
  Result.Supports := 3;
  Result.Force := 100;
  Result.ForcePos := -1;
  Result.RampSteps := 20;
  Result.NmClamp := 'Engaste'; Result.NmSupport := 'Apoio';
  Result.NmSpin := 'Trava de giro'; Result.NmForce := 'Força';
end;

function Get(const V: TVector3; I: Integer): Double;
begin
  case I of
    0: Result := V.X;
    1: Result := V.Y;
    else Result := V.Z;
  end;
end;

procedure Put(var V: TVector3; I: Integer; X: Double);
begin
  case I of
    0: V.X := X;
    1: V.Y := X;
    else V.Z := X;
  end;
end;

function BendingAxis(M: TFEMMesh; PartIndex: Integer; out Lo, Hi: TVector3): Integer;
var
  I, K: Integer;
  Q: TVector3;
begin
  Lo := V3(MaxDouble, MaxDouble, MaxDouble); Hi := V3(-MaxDouble, -MaxDouble, -MaxDouble);
  Result := -1;
  for I := 0 to M.ElemCount - 1 do
    if M.Elems[I].Part = PartIndex then
    begin
      for K := 0 to M.NodesPerElement - 1 do
      begin
        Q := M.Nodes[M.Elems[I].N[K]];
        Lo := V3(Min(Lo.X, Q.X), Min(Lo.Y, Q.Y), Min(Lo.Z, Q.Z));
        Hi := V3(Max(Hi.X, Q.X), Max(Hi.Y, Q.Y), Max(Hi.Z, Q.Z));
      end;
      Result := 0;
    end;
  if Result < 0 then Exit;
  for K := 1 to 2 do
    if Get(Hi, K) - Get(Lo, K) > (Get(Hi, Result) - Get(Lo, Result)) * 1.000001 then Result := K;
end;

function PlacedCondition(M: TFEMMesh; PartIndex, Tag: Integer; const P: TVector3; Kind: TPlacedKind;
  AsLine: Boolean; ForceN: Double; const AName: string): TBoundaryCondition;
var
  Tags: TIntArray;
  Info: TRegionInfo;
  Lo, Hi: TVector3;
  L, D, C, K: Integer;
begin
  SetLength(Tags, 1); Tags[0] := Tag;
  RegionPoints(M, Tags, rgPoint, P, Info);
  D := 0;
  for K := 1 to 2 do if Abs(Get(Info.Normal, K)) > Abs(Get(Info.Normal, D)) + 1e-9 then D := K;
  if Kind = plForce then Result := NewBC(AName, M.PartNames[PartIndex], M.FaceNames[Tag], bkForce)
  else Result := NewBC(AName, M.PartNames[PartIndex], M.FaceNames[Tag], bkFixed);
  Result.Region := rgPoint;
  Result.PX := Info.At.X; Result.PY := Info.At.Y; Result.PZ := Info.At.Z;
  if AsLine then
  begin
    L := BendingAxis(M, PartIndex, Lo, Hi);
    if L = D then
    begin
      { face da ponta: atravessa pelo lado menor }
      C := (D + 1) mod 3;
      if Get(Hi, (D + 2) mod 3) - Get(Lo, (D + 2) mod 3) < Get(Hi, C) - Get(Lo, C) then C := (D + 2) mod 3;
    end
    else C := 3 - L - D;
    RegionPoints(M, Tags, rgLineX + C, Info.At, Info);
    if not Info.AsPoint then Result.Region := rgLineX + C;
  end;
  case Kind of
    plRoller: Result.DofMask := 1 shl D;
    plForce:
      begin
        Lo := V3(0, 0, 0); Put(Lo, D, -Sign(Get(Info.Normal, D)) * ForceN);
        Result.X := Lo.X; Result.Y := Lo.Y; Result.Z := Lo.Z;
      end;
  end;
end;

function BuildBendingTest(P: TPhysicsProject; M: TFEMMesh; PartIndex: Integer;
  const S: TBendingSetup; out Err: string): Boolean;
var
  Lo, Hi, Mid, Pt, Dir: TVector3;
  L, D, C, I, N, Mask: Integer;
  Len, X, Sg: Double;
  B: TBoundaryCondition;
  Tags: TIntArray;
  Info: TRegionInfo;
  ID: string;
  Round_: Boolean;

  function Near(const Q: TVector3; Region: Integer): string;
  begin
    RegionPoints(M, Tags, Region, Q, Info);
    if Info.Tag >= 0 then Result := M.FaceNames[Info.Tag] else Result := '';
  end;

  { ponto na posicao X do comprimento, na face de baixo (Side -1) ou de cima (+1) }
  function At(AX, Side: Double): TVector3;
  begin
    Result := Mid;
    Put(Result, L, AX);
    if Side * Sg > 0 then Put(Result, D, Get(Hi, D)) else Put(Result, D, Get(Lo, D));
  end;

  procedure Region(const Q: TVector3; AsPoint: Boolean);
  begin
    if AsPoint then B.Region := rgPoint else B.Region := rgLineX + C;
    B.PX := Q.X; B.PY := Q.Y; B.PZ := Q.Z;
    B.TargetFace := Near(Q, B.Region);
  end;

begin
  Result := False;
  Err := '';
  if (PartIndex < 0) or (PartIndex >= P.PartCount) then begin Err := 'nopart'; Exit; end;
  L := BendingAxis(M, PartIndex, Lo, Hi);
  if L < 0 then begin Err := 'nomesh'; Exit; end;
  ID := P.Part(PartIndex).ID;
  Tags := nil;
  for I := 0 to M.FaceNames.Count - 1 do
    if SameText(Copy(M.FaceNames[I], 1, Length(ID) + 1), ID + '/') then
    begin
      SetLength(Tags, Length(Tags) + 1);
      Tags[High(Tags)] := I;
    end;
  Mid := VScale(VAdd(Lo, Hi), 0.5);
  Len := Get(Hi, L) - Get(Lo, L);
  { sentido da forca }
  Dir := S.Down;
  D := 2;
  if VLength(Dir) = 0 then
  begin
    if L = 2 then begin D := 1; Dir := V3(0, -1, 0); end else Dir := V3(0, 0, -1);
  end
  else if Abs(Dir.X) > Max(Abs(Dir.Y), Abs(Dir.Z)) then D := 0
  else if Abs(Dir.Y) > Abs(Dir.Z) then D := 1;
  if D = L then begin Err := 'along'; Exit; end;
  Sg := Sign(Get(Dir, D));       { -1 = para baixo no eixo D }
  Dir := V3(0, 0, 0); Put(Dir, D, Sg);
  C := 3 - L - D;
  if S.Force <= 0 then begin Err := 'force'; Exit; end;
  if (S.Kind <> bnCantilever) and ((S.Margin < 0) or (S.Margin > 0.45 * Len)) then begin Err := 'margin'; Exit; end;
  if S.ForcePos > Len * (1 + 1e-9) then begin Err := 'pos'; Exit; end;
  if (S.Kind = bnManySupports) and ((S.Supports < 3) or (S.Supports > 20)) then begin Err := 'count'; Exit; end;
  if S.Ramp and ((S.RampFrom < 0) or (S.RampFrom >= S.Force)) then begin Err := 'ramp'; Exit; end;
  case S.Kind of
    bnCantilever: begin N := 1; X := Len; end;
    bnTwoSupports: begin N := 2; X := Len / 2; end;
    { no meio do primeiro vao: no centro cairia em cima de um apoio }
    else begin N := S.Supports; X := S.Margin + (Len - 2 * S.Margin) / (2 * (N - 1)); end;
  end;
  if S.ForcePos >= 0 then X := S.ForcePos;
  if S.Kind = bnCantilever then
  begin
    if X < 0.02 * Len then begin Err := 'onsupport'; Exit; end;
  end
  else
    for I := 0 to N - 1 do
      if Abs(X - (S.Margin + (Len - 2 * S.Margin) * I / (N - 1))) < 0.005 * Len then begin Err := 'onsupport'; Exit; end;
  for I := P.BCCount - 1 downto 0 do
    if SameText(P.BC(I).TargetID, ID) and (P.BC(I).Kind in [bkFixed, bkForce, bkPressure, bkDisplacement]) then P.DeleteBC(I);
  if S.Kind = bnCantilever then
  begin
    Pt := Mid; Put(Pt, L, Get(Lo, L));
    B := NewBC(S.NmClamp, ID, '', bkFixed);
    B.TargetFace := Near(Pt, rgPoint);
    P.AddBC(B);
  end
  else
    for I := 0 to N - 1 do
    begin
      B := NewBC(S.NmSupport + ' ' + IntToStr(I + 1), ID, '', bkFixed);
      Pt := At(Get(Lo, L) + S.Margin + (Len - 2 * S.Margin) * I / (N - 1), 1);
      Near(Pt, rgLineX + C);
      Round_ := Info.AsPoint;
      Region(Pt, Round_);
      { barra redonda toca o apoio num ponto: os roletes tambem seguram de lado }
      if I = 0 then Mask := 0
      else
      begin
        Mask := 1 shl D;
        if Round_ then Mask := Mask or (1 shl C);
      end;
      B.DofMask := Mask;
      P.AddBC(B);
      if (I = 0) and Round_ then
      begin
        { e nada impediria a barra de rolar }
        B := NewBC(S.NmSpin, ID, '', bkFixed);
        Region(At(Get(Lo, L) + S.Margin, -1), True);
        B.DofMask := 1 shl C;
        P.AddBC(B);
      end;
    end;
  B := NewBC(S.NmForce, ID, '', bkForce);
  Pt := At(Get(Lo, L) + X, -1);
  Near(Pt, rgLineX + C);
  Region(Pt, Info.AsPoint);
  Dir := VScale(Dir, S.Force);
  B.X := Dir.X; B.Y := Dir.Y; B.Z := Dir.Z;
  B.Ramp := S.Ramp;
  if S.Ramp then begin B.Value := S.RampFrom; B.Value2 := EnsureRange(S.RampSteps, 1, 200); end;
  P.AddBC(B);
  Result := True;
end;

end.
