unit laserart_stroke;

{ Area coberta por contornos com espessura e pelos riscos da caneta, para o
  modo Preencher. O preenchimento do LaserArt e par-impar: sem unir antes, o
  ponto onde um risco cruza a si mesmo (ou outro risco) ficaria sem gravar. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, laserart_model, laserart_geom;

{ o objeto e desenhado com espessura (caneta ou contorno > 0)? }
function HasStroke(S: TLAShape): Boolean;
{ regiao do traco de um objeto: contornos fechados, sem sobreposicao }
function StrokeRegion(S: TLAShape): TLAPaths;
{ uniao das regioes de varios objetos }
function UnionRegions(const P: TLAPaths): TLAPaths;

implementation

uses
  Clipper;

const
  STROKE_DECIMALS = 4;    { 0,0001 mm }
  STROKE_MITER = 2.5;     { limite dos cantos vivos, igual ao da tela }

function HasStroke(S: TLAShape): Boolean;
begin
  Result := (S.Kind = skPen) or ((S.Kind <> skImage) and (S.StrokeWidth > 0));
end;

procedure AddTo(var Dest: TLAPaths; const Src: TLAPaths);
var I, N: Integer;
begin
  N := Length(Dest);
  SetLength(Dest, N + Length(Src));
  for I := 0 to High(Src) do Dest[N + I] := Src[I];
end;

function ToClip(const P: TLAPaths): TPathsD;
var I, J: Integer;
begin
  Result := nil;
  SetLength(Result, Length(P));
  for I := 0 to High(P) do
  begin
    SetLength(Result[I], Length(P[I].Pts));
    for J := 0 to High(P[I].Pts) do
    begin
      Result[I][J].X := P[I].Pts[J].X;
      Result[I][J].Y := P[I].Pts[J].Y;
    end;
  end;
end;

function FromClip(const P: TPathsD): TLAPaths;
var I, J: Integer;
begin
  Result := nil;
  SetLength(Result, Length(P));
  for I := 0 to High(P) do
  begin
    Result[I].Closed := True;
    SetLength(Result[I].Pts, Length(P[I]));
    for J := 0 to High(P[I]) do Result[I].Pts[J] := LAPoint(P[I][J].X, P[I][J].Y);
  end;
end;

function UnionRegions(const P: TLAPaths): TLAPaths;
begin
  if Length(P) = 0 then Exit(nil);
  Result := FromClip(Union(ToClip(P), frNonZero, STROKE_DECIMALS));
end;

function StrokeRegion(S: TLAShape): TLAPaths;
var
  WP, ClosedP, OpenP, One: TLAPaths;
  I: Integer;
begin
  Result := nil;
  if not HasStroke(S) then Exit;
  if S.Kind = skPen then
    Exit(UnionRegions(ShapeStrokePaths(S, 0)));
  WP := ShapeWorldPaths(S);
  ClosedP := nil; OpenP := nil;
  SetLength(One, 1);
  for I := 0 to High(WP) do
  begin
    if Length(WP[I].Pts) < 2 then Continue;
    One[0] := WP[I];
    if WP[I].Closed and (Length(WP[I].Pts) >= 3) then AddTo(ClosedP, One) else AddTo(OpenP, One);
  end;
  if Length(ClosedP) > 0 then
    AddTo(Result, FromClip(InflatePaths(ToClip(ClosedP), S.StrokeWidth / 2, jtMiter, etJoined,
      STROKE_MITER, STROKE_DECIMALS)));
  if Length(OpenP) > 0 then
    AddTo(Result, FromClip(InflatePaths(ToClip(OpenP), S.StrokeWidth / 2, jtMiter, etButt,
      STROKE_MITER, STROKE_DECIMALS)));
  if (Length(ClosedP) > 0) and (Length(OpenP) > 0) then Result := UnionRegions(Result);
end;

end.
