program test_part_features;
{ Leitura de peca em malha para usinagem de 2,5 eixos (multisuite_partfeatures). }
{$mode objfpc}{$H+}
uses SysUtils, Math, multisuite_partfeatures, multisuite_geometry;
var Passed: Integer; Dir: string;
procedure Check(B: Boolean; const Msg: string);
begin if not B then raise Exception.Create(Msg); Inc(Passed); end;
function Near(A, B, Tol: Double): Boolean; begin Result := Abs(A - B) <= Tol; end;
function CountKind(const A: TPartAnalysis; K: TPartFeatureKind): Integer;
var I: Integer;
begin Result := 0; for I := 0 to High(A.Features) do if A.Features[I].Kind = K then Inc(Result); end;
function FindHole(const A: TPartAnalysis; X, Y: Double): Integer;
var I: Integer;
begin
  Result := -1;
  for I := 0 to High(A.Features) do
    if (A.Features[I].Kind = pfThroughHole) and Near(A.Features[I].CenterX, X, 0.05) and Near(A.Features[I].CenterY, Y, 0.05) then Exit(I);
end;
procedure Dump(const A: TPartAnalysis);
var I: Integer;
begin
  for I := 0 to High(A.Features) do Writeln('  ', PartFeatureText(A.Features[I]));
  for I := 0 to High(A.Warnings) do Writeln('  aviso: ', A.Warnings[I]);
end;
procedure TestTampa;
var A: TPartAnalysis; I, H: Integer; P1, P2: Integer;
begin
  A := AnalyzePartFile(Dir + 'tampa.stl');
  Check(A.Ok, 'tampa: ' + A.Error);
  Dump(A);
  Check(Near(A.SizeX, 80, 1e-3) and Near(A.SizeY, 40, 1e-3) and Near(A.Height, 12, 1e-3), 'tampa: medidas');
  Check(CountKind(A, pfOutline) = 1, 'tampa: um contorno externo');
  Check(A.Features[0].Kind = pfOutline, 'tampa: contorno primeiro');
  Check(Near(A.Features[0].SizeX, 80, 1e-3) and Near(A.Features[0].Depth, 12, 1e-3), 'tampa: contorno 80 mm e profundidade total');
  Check(CountKind(A, pfThroughHole) = 3, 'tampa: tres furos redondos, achou ' + IntToStr(CountKind(A, pfThroughHole)));
  H := FindHole(A, 10, 10); Check((H >= 0) and Near(A.Features[H].Diameter, 6, 0.1), 'tampa: furo 6 mm em 10,10 (coordenada a partir do canto)');
  H := FindHole(A, 70, 10); Check(H >= 0, 'tampa: furo em 70,10');
  H := FindHole(A, 40, 10); Check((H >= 0) and Near(A.Features[H].Diameter, 14, 0.15), 'tampa: furo 14 mm');
  Check(CountKind(A, pfThroughCut) = 1, 'tampa: um recorte passante');
  for I := 0 to High(A.Features) do
    if A.Features[I].Kind = pfThroughCut then
      Check(Near(A.Features[I].SizeX, 12, 1e-3) and Near(A.Features[I].SizeY, 10, 1e-3), 'tampa: recorte 12 x 10');
  Check(CountKind(A, pfPocket) = 2, 'tampa: dois bolsoes (com degrau), achou ' + IntToStr(CountKind(A, pfPocket)));
  P1 := -1; P2 := -1;
  for I := 0 to High(A.Features) do
    if A.Features[I].Kind = pfPocket then
      if Near(A.Features[I].Depth, 3, 1e-3) then P1 := I else if Near(A.Features[I].Depth, 6, 1e-3) then P2 := I;
  Check((P1 >= 0) and Near(A.Features[P1].SizeX, 24, 1e-3) and Near(A.Features[P1].SizeY, 14, 1e-3), 'tampa: bolsao 24 x 14 com 3 mm');
  Check((P2 >= 0) and Near(A.Features[P2].SizeX, 8, 1e-3) and Near(A.Features[P2].SizeY, 6, 1e-3), 'tampa: bolsao 8 x 6 com 6 mm');
  Check(Length(A.Warnings) = 0, 'tampa: sem avisos');
end;
procedure TestL;
var A: TPartAnalysis;
begin
  A := AnalyzePartFile(Dir + 'suporte_l.stl');
  Check(A.Ok, 'L: ' + A.Error);
  Dump(A);
  Check(Near(Abs(PolygonArea(A.Features[0].Shape)), 50 * 15 + 15 * 25, 0.5), 'L: area do contorno real (nao a caixa)');
  Check((CountKind(A, pfThroughHole) = 1) and (CountKind(A, pfPocket) = 0), 'L: um furo e nenhum bolsao');
end;
procedure TestChanfro;
var A: TPartAnalysis;
begin
  A := AnalyzePartFile(Dir + 'bloco_chanfro.stl');
  Check(A.Ok, 'chanfro: ' + A.Error);
  Dump(A);
  Check(Length(A.Warnings) >= 1, 'chanfro: avisa superficie inclinada');
end;
procedure TestErros;
var A: TPartAnalysis;
begin
  A := AnalyzePartFile(Dir + 'nao_existe.stl');
  Check((not A.Ok) and (A.Error <> ''), 'arquivo ausente');
  A := AnalyzePartFile(Dir + 'gerar_pecas.py');
  Check((not A.Ok) and (Pos('nao suportado', A.Error) > 0), 'formato nao suportado');
end;
begin
  Dir := ExtractFilePath(ParamStr(0)) + 'fixtures' + PathDelim;
  try
    TestTampa; TestL; TestChanfro; TestErros;
    Writeln('PASS: ', Passed, ' leitura de peca');
  except on E: Exception do begin Writeln('FAIL: ', E.Message); Halt(1); end; end;
end.
