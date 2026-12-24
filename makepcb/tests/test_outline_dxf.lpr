program test_outline_dxf;
{ O contorno e os furos exportados para o MakeRouter, lidos pelo proprio
  importador do MakeRouter. }
{$mode objfpc}{$H+}
uses SysUtils, Math, makepcb_model, makepcb_library, makepcb_bom, makepcb_outlinedxf, laserpcb_geom, makerouter_import;
var D: TMPDocument; R: TMRImportResult; I, J, Holes, Checks: Integer; H: TMPDxfHoles; O: TMPOutlines;
  X0, Y0, X1, Y1: Double; P: TMPPoint; Found: Boolean; K, M: Integer;

procedure Check(Ok: Boolean; const S: string);
begin
  Inc(Checks);
  if not Ok then begin WriteLn('FALHA: ', S); Halt(1); end;
end;

procedure Box(N: Integer);
var Q: Integer;
begin
  X0 := 1e9; Y0 := 1e9; X1 := -1e9; Y1 := -1e9;
  for Q := 0 to High(R.Paths[N]) do
  begin
    X0 := Min(X0, R.Paths[N][Q].X); X1 := Max(X1, R.Paths[N][Q].X);
    Y0 := Min(Y0, R.Paths[N][Q].Y); Y1 := Max(Y1, R.Paths[N][Q].Y);
  end;
end;

begin
  D := TMPDocument.Create;
  try
    MPAstableExample(D, MakePCBLibrary);
    R := MRImportDXFText(MPDocumentDXF(D));
    Holes := 0;
    for I := 0 to D.ComponentCount - 1 do for J := 0 to D.Component(I).PadCount - 1 do
      if D.Component(I).Footprint.Pads[J].Drill > 0 then Inc(Holes);
    Check(Length(R.Paths) = Holes + 1, Format('%d formas para %d furos e o contorno', [Length(R.Paths), Holes]));
    Check(R.Warnings = '', 'sem aviso do importador: ' + R.Warnings);
    for I := 0 to High(R.Closed) do Check(R.Closed[I], 'forma fechada');
    Box(0);
    Check((Abs(X0) < 1e-6) and (Abs(Y0) < 1e-6) and (Abs(X1 - 50.8) < 1e-6) and (Abs(Y1 - 38.1) < 1e-6), 'contorno 50,8 x 38,1 mm');
    { cada furo no lugar e no diametro certos }
    for I := 0 to D.ComponentCount - 1 do for J := 0 to D.Component(I).PadCount - 1 do
    begin
      if D.Component(I).Footprint.Pads[J].Drill <= 0 then Continue;
      P := D.Component(I).PadPos(J); Found := False;
      for K := 1 to High(R.Paths) do
      begin
        Box(K);
        if (Abs((X0 + X1) / 2 - P.X) < 0.02) and (Abs((Y0 + Y1) / 2 - P.Y) < 0.02) and
          (Abs(X1 - X0 - D.Component(I).Footprint.Pads[J].Drill) < 0.03) then Found := True;
      end;
      Check(Found, 'furo de ' + D.Component(I).Ref);
    end;
    { rasgo inclinado }
    SetLength(H, 1); H[0].X := 10; H[0].Y := 10; H[0].X2 := 13; H[0].Y2 := 14; H[0].Diameter := 2;
    SetLength(O, 1); O[0] := MPRectOutline(30, 20);
    R := MRImportDXFText(MPOutlineDXF(O, H));
    Check((Length(R.Paths) = 2) and R.Closed[1], 'rasgo fechado'); Box(1);
    Check((Abs(X0 - 9) < 0.02) and (Abs(X1 - 14) < 0.02) and (Abs(Y0 - 9) < 0.02) and (Abs(Y1 - 15) < 0.02), 'tamanho do rasgo');
    for M := 0 to High(R.Paths[1]) do
      Check(Abs(MPSegDist(MPPoint(R.Paths[1][M].X, R.Paths[1][M].Y), MPPoint(10, 10), MPPoint(13, 14)) - 1) < 0.02, 'raio do rasgo');
  finally D.Free; end;
  WriteLn('PASS: ', Checks, ' verificacoes (contorno em DXF lido pelo MakeRouter)');
end.
