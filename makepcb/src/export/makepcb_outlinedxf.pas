unit makepcb_outlinedxf;

{ Contorno e furos da placa em DXF ASCII 2D (mm, vista de cima, Y para cima),
  para o MakeRouter. Camadas: CONTORNO e FUROS. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, makepcb_model;

type
  TMPDxfHole = record
    X, Y, X2, Y2, Diameter: Double;   { X2/Y2 = fim do rasgo; igual a X/Y em furo }
  end;
  TMPDxfHoles = array of TMPDxfHole;
  TMPOutlines = array of TMPPoints;

function MPOutlineDXF(const Outlines: TMPOutlines; const Holes: TMPDxfHoles): string;
{ retangulo de W x H com o canto em 0,0 }
function MPRectOutline(W, H: Double): TMPPoints;
{ placa do MakePCB: contorno e todos os furos dos componentes e vias }
function MPDocumentDXF(Doc: TMPDocument): string;

implementation

function MPRectOutline(W, H: Double): TMPPoints;
begin
  SetLength(Result, 5);
  Result[0] := MPPoint(0, 0);
  Result[1] := MPPoint(W, 0);
  Result[2] := MPPoint(W, H);
  Result[3] := MPPoint(0, H);
  Result[4] := MPPoint(0, 0);
end;

function MPOutlineDXF(const Outlines: TMPOutlines; const Holes: TMPDxfHoles): string;
var
  S: TStringList;
  FS: TFormatSettings;
  I, K: Integer;
  P: TMPPoints;
  A: Double;

  procedure G(Code: Integer; const V: string);
  begin
    S.Add(IntToStr(Code));
    S.Add(V);
  end;

  procedure N(Code: Integer; V: Double);
  begin
    G(Code, FormatFloat('0.0#####', V, FS));
  end;

  procedure Poly(const Pts: TMPPoints; const Layer: string);
  var
    J, Count: Integer;
    Closed: Boolean;
  begin
    Count := Length(Pts);
    if Count < 2 then Exit;
    Closed := (Count > 3) and (MPDist(Pts[0], Pts[Count - 1]) < 1e-6);
    if Closed then Dec(Count);
    G(0, 'POLYLINE'); G(8, Layer); G(66, '1'); G(70, IntToStr(Ord(Closed)));
    for J := 0 to Count - 1 do
    begin
      G(0, 'VERTEX'); G(8, Layer); N(10, Pts[J].X); N(20, Pts[J].Y);
    end;
    G(0, 'SEQEND');
  end;

begin
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  S := TStringList.Create;
  try
    G(0, 'SECTION'); G(2, 'HEADER'); G(9, '$INSUNITS'); G(70, '4'); G(0, 'ENDSEC');
    G(0, 'SECTION'); G(2, 'ENTITIES');
    for I := 0 to High(Outlines) do Poly(Outlines[I], 'CONTORNO');
    for I := 0 to High(Holes) do
      with Holes[I] do
      begin
        if Diameter <= 0 then Continue;
        if Hypot(X2 - X, Y2 - Y) < 1e-6 then
        begin
          G(0, 'CIRCLE'); G(8, 'FUROS'); N(10, X); N(20, Y); N(40, Diameter / 2);
          Continue;
        end;
        { rasgo: duas meias-voltas }
        A := ArcTan2(Y2 - Y, X2 - X);
        SetLength(P, 35);
        for K := 0 to 16 do
        begin
          P[K] := MPPoint(X + Diameter / 2 * Cos(A + Pi / 2 + Pi * K / 16), Y + Diameter / 2 * Sin(A + Pi / 2 + Pi * K / 16));
          P[17 + K] := MPPoint(X2 + Diameter / 2 * Cos(A - Pi / 2 + Pi * K / 16), Y2 + Diameter / 2 * Sin(A - Pi / 2 + Pi * K / 16));
        end;
        P[34] := P[0];
        Poly(P, 'FUROS');
      end;
    G(0, 'ENDSEC'); G(0, 'EOF');
    Result := S.Text;
  finally
    S.Free;
  end;
end;

function MPDocumentDXF(Doc: TMPDocument): string;
var
  O: TMPOutlines;
  H: TMPDxfHoles;
  I, J, N: Integer;
  P: TMPPoint;
begin
  SetLength(O, 1);
  O[0] := MPRectOutline(Doc.BoardW, Doc.BoardH);
  H := nil;
  for I := 0 to Doc.ComponentCount - 1 do
    for J := 0 to Doc.Component(I).PadCount - 1 do
      if Doc.Component(I).Footprint.Pads[J].Drill > 0 then
      begin
        P := Doc.Component(I).PadPos(J);
        N := Length(H);
        SetLength(H, N + 1);
        H[N].X := P.X; H[N].Y := P.Y; H[N].X2 := P.X; H[N].Y2 := P.Y;
        H[N].Diameter := Doc.Component(I).Footprint.Pads[J].Drill;
      end;
  Result := MPOutlineDXF(O, H);
end;

end.
