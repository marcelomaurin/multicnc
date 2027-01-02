unit multicnc_arcbounds;

{ Limites exatos de um arco G2/G3 no plano: inicio, fim e cada quadrante que o
  arco realmente atravessa. Usado pelos limites do programa e pelo zero do bloco. }

{$mode objfpc}{$H+}

interface

type
  TArcBounds = record
    Valid: Boolean;              { False: arco impossivel (so os extremos contam) }
    MinA, MaxA, MinB, MaxB: Double;
  end;

{ A/B = os dois eixos do plano (X/Y no G17). Com raio, AI/AJ sao ignorados e o
  raio negativo pede o arco maior que 180 graus, como no RS-274. }
function ArcBounds(A0, B0, A1, B1, AI, AJ, Radius: Double;
  HasCenter, HasRadius, Clockwise: Boolean): TArcBounds;

implementation

uses Math;

function ArcBounds(A0, B0, A1, B1, AI, AJ, Radius: Double;
  HasCenter, HasRadius, Clockwise: Boolean): TArcBounds;
var CA, CB, R, D, H, Ang0, Sweep, Q: Double; K: Integer;

  procedure Include(A, B: Double);
  begin
    Result.MinA := Min(Result.MinA, A); Result.MaxA := Max(Result.MaxA, A);
    Result.MinB := Min(Result.MinB, B); Result.MaxB := Max(Result.MaxB, B);
  end;

begin
  Result.Valid := False;
  Result.MinA := Min(A0, A1); Result.MaxA := Max(A0, A1);
  Result.MinB := Min(B0, B1); Result.MaxB := Max(B0, B1);
  if HasRadius then
  begin
    D := Hypot(A1 - A0, B1 - B0);
    if (D < 1e-9) or (Abs(Radius) * 2 < D - 1e-6) then Exit;
    H := Sqrt(Max(0.0, Sqr(Radius) - Sqr(D / 2)));
    if Clockwise xor (Radius < 0) then H := -H;
    CA := (A0 + A1) / 2 - H * (B1 - B0) / D;
    CB := (B0 + B1) / 2 + H * (A1 - A0) / D;
  end
  else if HasCenter then begin CA := A0 + AI; CB := B0 + AJ; end
  else Exit;
  R := Hypot(A0 - CA, B0 - CB);
  if R < 1e-9 then Exit;
  Result.Valid := True;
  Ang0 := ArcTan2(B0 - CB, A0 - CA);
  Sweep := ArcTan2(B1 - CB, A1 - CA) - Ang0;
  if Clockwise then begin if Sweep >= -1e-9 then Sweep := Sweep - 2 * Pi; end
  else if Sweep <= 1e-9 then Sweep := Sweep + 2 * Pi;
  for K := -6 to 6 do
  begin
    Q := K * Pi / 2;
    if (Q >= Min(Ang0, Ang0 + Sweep)) and (Q <= Max(Ang0, Ang0 + Sweep)) then
      Include(CA + R * Cos(Q), CB + R * Sin(Q));
  end;
end;

end.
