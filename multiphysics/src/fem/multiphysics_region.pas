unit multiphysics_region;

{ Apoio e forca num ponto ou numa linha da superficie, sem depender dos nos
  da malha. O ponto pedido e levado para a face mais proxima; a linha corta
  os triangulos por onde passa. Em cada pedaco ficam pontos de integracao com
  as funcoes de forma da propria face, entao a posicao e exata e mudar a
  malha nao muda o ponto de apoio nem o de carga. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Math, multiphysics_vector, multiphysics_geometry, multiphysics_mesh, multiphysics_contact;

const
  rgFace = 0;    { a face inteira }
  rgPoint = 1;
  rgLineX = 2;
  rgLineY = 3;
  rgLineZ = 4;

type
  TRegionPoint = record
    NN: Integer;
    N: array[0..5] of Integer;
    W: array[0..5] of Double;
    Share: Double;               { fracao do total; a soma de todos e 1 }
    Pos, Normal: TVector3;
  end;
  TRegionPoints = array of TRegionPoint;

  TRegionInfo = record
    Moved: Double;               { distancia do ponto pedido ate a face (m) }
    Length: Double;              { comprimento da linha dentro da face (m) }
    AsPoint: Boolean;            { linha pedida, mas so toca num ponto (barra redonda) }
    At, Normal: TVector3;        { ponto levado para a face }
    Tag: Integer;
  end;

function RegionPoints(M: TFEMMesh; const Tags: TIntArray; Region: Integer; const P: TVector3;
  out Info: TRegionInfo): TRegionPoints;

implementation

type
  TSeg = record
    T0, T1: Double;
    Face: Integer;
  end;

function HasTag(const Tags: TIntArray; T: Integer): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(Tags) do if Tags[I] = T then Exit(True);
  Result := False;
end;

function MakePoint(M: TFEMMesh; Face: Integer; L0, L1, L2, Share: Double): TRegionPoint;
var
  L: array[0..2] of Double;
  K: Integer;
begin
  L[0] := L0; L[1] := L1; L[2] := L2;
  Result.Pos := V3(0, 0, 0);
  for K := 0 to 2 do Result.Pos := VAdd(Result.Pos, VScale(M.Nodes[M.Faces[Face].N[K]], L[K]));
  Result.Normal := M.FaceNormal(Face);
  Result.Share := Share;
  for K := 0 to 5 do begin Result.N[K] := M.Faces[Face].N[K]; Result.W[K] := 0; end;
  if M.Order = 2 then
  begin
    Result.NN := 6;
    for K := 0 to 2 do
    begin
      Result.W[K] := L[K] * (2 * L[K] - 1);
      Result.W[3 + K] := 4 * L[K] * L[(K + 1) mod 3];
    end;
  end
  else
  begin
    Result.NN := 3;
    for K := 0 to 2 do Result.W[K] := L[K];
  end;
end;

procedure Bary(M: TFEMMesh; Face: Integer; const P: TVector3; out L: array of Double);
var
  A, B, C, N: TVector3;
  D: Double;
begin
  A := M.Nodes[M.Faces[Face].N[0]]; B := M.Nodes[M.Faces[Face].N[1]]; C := M.Nodes[M.Faces[Face].N[2]];
  N := VCross(VSub(B, A), VSub(C, A));
  D := Max(VDot(N, N), 1e-300);
  L[1] := VDot(VCross(VSub(P, A), VSub(C, A)), N) / D;
  L[2] := VDot(VCross(VSub(B, A), VSub(P, A)), N) / D;
  L[0] := 1 - L[1] - L[2];
end;

function RegionPoints(M: TFEMMesh; const Tags: TIntArray; Region: Integer; const P: TVector3;
  out Info: TRegionInfo): TRegionPoints;
var
  F, K, I, J, NS, Best: Integer;
  L0, L1, L2, B0, B1, B2, D, DBest, T0, T1, Tol, Size, Total, Cur, G: Double;
  Q, Dir, N: TVector3;
  LA, LB: array[0..2] of Double;
  Seg: array of TSeg;
  Tmp: TSeg;
  Lo, Hi: TVector3;
  Hit: Boolean;
begin
  Result := nil;
  Info := Default(TRegionInfo);
  Info.Tag := -1;
  Best := -1; DBest := MaxDouble;
  B0 := 0; B1 := 0; B2 := 0;
  Lo := V3(MaxDouble, MaxDouble, MaxDouble); Hi := V3(-MaxDouble, -MaxDouble, -MaxDouble);
  for F := 0 to M.FaceCount - 1 do
  begin
    if not HasTag(Tags, M.Faces[F].Tag) then Continue;
    for K := 0 to 2 do
    begin
      Q := M.Nodes[M.Faces[F].N[K]];
      Lo := V3(Min(Lo.X, Q.X), Min(Lo.Y, Q.Y), Min(Lo.Z, Q.Z));
      Hi := V3(Max(Hi.X, Q.X), Max(Hi.Y, Q.Y), Max(Hi.Z, Q.Z));
    end;
    ClosestOnTriangle(P, M.Nodes[M.Faces[F].N[0]], M.Nodes[M.Faces[F].N[1]], M.Nodes[M.Faces[F].N[2]], L0, L1, L2);
    Q := VAdd(VAdd(VScale(M.Nodes[M.Faces[F].N[0]], L0), VScale(M.Nodes[M.Faces[F].N[1]], L1)),
      VScale(M.Nodes[M.Faces[F].N[2]], L2));
    D := VLength(VSub(Q, P));
    if D < DBest - 1e-12 then
    begin
      DBest := D; Best := F; B0 := L0; B1 := L1; B2 := L2; Info.At := Q;
    end;
  end;
  if Best < 0 then Exit;
  Info.Moved := DBest;
  Info.Normal := M.FaceNormal(Best);
  Info.Tag := M.Faces[Best].Tag;
  if Region in [rgLineX, rgLineY, rgLineZ] then
  begin
    case Region of
      rgLineX: Dir := V3(1, 0, 0);
      rgLineY: Dir := V3(0, 1, 0);
      else Dir := V3(0, 0, 1);
    end;
    Size := Max(VLength(VSub(Hi, Lo)), 1e-12);
    Tol := 1e-7 * Size;
    NS := 0;
    Seg := nil;
    for F := 0 to M.FaceCount - 1 do
    begin
      if not HasTag(Tags, M.Faces[F].Tag) then Continue;
      N := M.FaceNormal(F);
      if Abs(VDot(N, Dir)) > 1e-6 then Continue;
      if Abs(VDot(N, VSub(Info.At, M.Nodes[M.Faces[F].N[0]]))) > Tol then Continue;
      Bary(M, F, Info.At, LA);
      Bary(M, F, VAdd(Info.At, Dir), LB);
      T0 := -MaxDouble; T1 := MaxDouble; Hit := True;
      for K := 0 to 2 do
      begin
        G := LB[K] - LA[K];              { variacao por metro ao longo da linha }
        if Abs(G) * Size < 1e-9 then
        begin
          if LA[K] < -1e-7 then Hit := False;
        end
        else if G > 0 then T0 := Max(T0, -LA[K] / G)
        else T1 := Min(T1, -LA[K] / G);
      end;
      if not Hit or (T1 - T0 < 1e-6 * Size) then Continue;
      SetLength(Seg, NS + 1);
      Seg[NS].T0 := T0; Seg[NS].T1 := T1; Seg[NS].Face := F;
      Inc(NS);
    end;
    for I := 1 to NS - 1 do
    begin
      Tmp := Seg[I]; J := I - 1;
      while (J >= 0) and (Seg[J].T0 > Tmp.T0) do begin Seg[J + 1] := Seg[J]; Dec(J); end;
      Seg[J + 1] := Tmp;
    end;
    { linha em cima de uma aresta: os dois triangulos vizinhos a contem; vale
      so o trecho ainda nao coberto }
    Cur := -MaxDouble; Total := 0; J := 0;
    for I := 0 to NS - 1 do
    begin
      Tmp := Seg[I];
      Tmp.T0 := Max(Tmp.T0, Cur);
      if Tmp.T1 - Tmp.T0 < 1e-6 * Size then Continue;
      Cur := Tmp.T1;
      Total := Total + Tmp.T1 - Tmp.T0;
      Seg[J] := Tmp; Inc(J);
    end;
    NS := J;
    if NS > 0 then
    begin
      SetLength(Result, 2 * NS);
      for I := 0 to NS - 1 do
        for K := 0 to 1 do
        begin
          { Gauss de 2 pontos: exato para a carga uniforme em funcoes quadraticas }
          G := 0.5 + (K - 0.5) / Sqrt(3);
          Q := VAdd(Info.At, VScale(Dir, Seg[I].T0 + G * (Seg[I].T1 - Seg[I].T0)));
          Bary(M, Seg[I].Face, Q, LA);
          Result[2 * I + K] := MakePoint(M, Seg[I].Face, LA[0], LA[1], LA[2],
            0.5 * (Seg[I].T1 - Seg[I].T0) / Total);
        end;
      Info.Length := Total;
      Exit;
    end;
    Info.AsPoint := True;
  end;
  SetLength(Result, 1);
  Result[0] := MakePoint(M, Best, B0, B1, B2, 1);
end;

end.
