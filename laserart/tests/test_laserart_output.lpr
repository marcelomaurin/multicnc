program test_laserart_output;

{ Testes do LaserArt: documento, SVG, texto, imagem e geracao de G-code. }

{$mode objfpc}{$H+}

uses
  {$IFDEF WINDOWS}Windows,{$ENDIF} Interfaces, Forms, Classes, SysUtils, Math, Graphics, StrUtils,
  laserart_model, laserart_geom, laserart_imaging, laserart_svgimport,
  laserart_output;

var
  Fails, Checks: Integer;

procedure Check(Cond: Boolean; const Msg: string);
begin
  Inc(Checks);
  if Cond then
    Writeln('  ok   ', Msg)
  else
  begin
    Inc(Fails);
    Writeln('  FALHA ', Msg);
  end;
end;

{ conta linhas de comando (ignora comentarios) que contem Needle }
function CountMatches(G: TStrings; const Needle: string): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to G.Count - 1 do
    if (Copy(G[I], 1, 1) <> ';') and (Pos(Needle, G[I]) > 0) then Inc(Result);
end;

{ conta qualquer linha (inclusive comentarios) que contem Needle }
function CountAll(G: TStrings; const Needle: string): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to G.Count - 1 do
    if Pos(Needle, G[I]) > 0 then Inc(Result);
end;

function NewDoc: TLADocument;
begin
  Result := TLADocument.Create;
  Result.BedW := 400; Result.BedH := 400; Result.SMax := 1000;
end;

function AddRect(D: TLADocument; X, Y, W, H: Double; Layer: Integer): TLAShape;
begin
  Result := TLAShape.Create(skRect);
  Result.X := X; Result.Y := Y; Result.W := W; Result.H := H; Result.Layer := Layer;
  D.Add(Result);
end;

procedure TestCalibrationGuard;
var
  D: TLADocument;
  J: TLAJob;
begin
  Writeln('Camada sem calibracao');
  D := NewDoc;
  try
    AddRect(D, 10, 10, 20, 10, 2);
    J := BuildJob(D);
    try
      Check(not J.Ok, 'camada sem velocidade/potencia bloqueia o trabalho');
      Check((J.Errors.Count > 0) and (Pos('C02', J.Errors[0]) > 0), 'mensagem cita a camada C02');
    finally
      J.Free;
    end;
  finally
    D.Free;
  end;
end;

procedure TestLine;
var
  D: TLADocument;
  J: TLAJob;
  G: TStringList;
begin
  Writeln('Modo linha');
  D := NewDoc;
  try
    AddRect(D, 10, 10, 20, 10, 2);
    D.Layers[2].Speed := 1000; D.Layers[2].PowerMax := 50;
    J := BuildJob(D);
    G := nil;
    try
      Check(J.Ok, 'trabalho gerado');
      Check(J.Count = 5, Format('retangulo = 1 deslocamento + 4 cortes (%d movimentos)', [J.Count]));
      Check(SameValue(J.CutLength, 60, 0.01), Format('comprimento de corte 60 mm (%.2f)', [J.CutLength]));
      G := JobToGCode(D, J);
      Check(CountMatches(G, 'S500') = 1, 'S500 (50% de 1000) emitido uma vez');
      Check(CountMatches(G, 'F1000') = 1, 'F1000 emitido uma vez');
      Check(CountMatches(G, 'M4 S0') = 1, 'laser em M4 dinamico');
      Check(G.IndexOf('M5') > 0, 'M5 no inicio e no fim');
      Check(CountMatches(G, ',') = 0, 'sem virgula decimal nos comandos');
      Check(SameValue(J.EstSeconds, 60 / 1000 * 60 + J.TravelLength / D.RapidSpeed * 60, 0.01),
        Format('tempo estimado %s', [FormatDuration(J.EstSeconds)]));
    finally
      G.Free;
      J.Free;
    end;
  finally
    D.Free;
  end;
end;

procedure TestFillAndPasses;
var
  D: TLADocument;
  J: TLAJob;
  G: TStringList;
  I, Cuts: Integer;
  OldMask: TFPUExceptionMask;
begin
  Writeln('Preenchimento e passadas');
  D := NewDoc;
  try
    AddRect(D, 10, 10, 10, 5, 0);
    with D.Layers[0] do
    begin
      Mode := lmFill; Speed := 3000; PowerMax := 30; Interval := 0.5; Passes := 2; AirAssist := True;
    end;
    OldMask := GetExceptionMask;
    SetExceptionMask(OldMask - [exOverflow, exInvalidOp]);
    try
      J := BuildJob(D);
    finally
      SetExceptionMask(OldMask);
    end;
    G := nil;
    try
      Check(J.Ok, 'preenchimento gerado com overflow/invalid habilitados');
      Check((J.Count > 0) and (J.Move(0).Kind = mkRapid) and (J.Move(0).S = 0),
        'primeiro segmento aproxima com G0 e laser desligado');
      Cuts := 0;
      for I := 0 to J.Count - 1 do
        if J.Move(I).Kind = mkCut then Inc(Cuts);
      Check(Cuts = 20, Format('10 linhas de varredura x 2 passadas = 20 cortes (%d)', [Cuts]));
      G := JobToGCode(D, J);
      Check(CountAll(G, 'passada 1/2') = 1, 'passada 1/2 marcada');
      Check(CountAll(G, 'passada 2/2') = 1, 'passada 2/2 marcada');
      Check((CountMatches(G, 'M8') = 1) and (CountMatches(G, 'M9') = 1), 'ar comprimido liga e desliga');
    finally
      G.Free;
      J.Free;
    end;
  finally
    D.Free;
  end;
end;

procedure TestWorkZero;
var
  D: TLADocument;
  J: TLAJob;
begin
  Writeln('Origem: zero da peca');
  D := NewDoc;
  try
    AddRect(D, 100, 50, 40, 20, 1);
    D.Layers[1].Speed := 800; D.Layers[1].PowerMax := 80;
    D.StartFrom := sfWorkZero;
    D.JobOrigin := 6; { inferior esquerdo }
    J := BuildJob(D);
    try
      Check(J.Ok and SameValue(J.Box.X1, 0, 1e-6) and SameValue(J.Box.Y1, 0, 1e-6),
        Format('canto inferior esquerdo vira (0,0): X1=%.3f Y1=%.3f', [J.Box.X1, J.Box.Y1]));
    finally
      J.Free;
    end;
    D.JobOrigin := 4; { centro }
    J := BuildJob(D);
    try
      Check(SameValue(J.Box.X1, -20, 1e-6) and SameValue(J.Box.Y2, 10, 1e-6), 'origem no centro');
    finally
      J.Free;
    end;
    D.StartFrom := sfAbsolute;
    D.Shape(0).X := 380;
    J := BuildJob(D);
    try
      Check(not J.Ok, 'trabalho fora da mesa bloqueado em coordenadas absolutas');
    finally
      J.Free;
    end;
  finally
    D.Free;
  end;
end;

procedure TestImage;
var
  D: TLADocument;
  J: TLAJob;
  B: TBitmap;
  S: TLAShape;
  FN: string;
  X, Y, I: Integer;
  Vals: TStringList;
begin
  Writeln('Imagem em tons de cinza');
  FN := GetTempDir + 'laserart_grad.bmp';
  B := TBitmap.Create;
  try
    B.SetSize(40, 10);
    for Y := 0 to 9 do
      for X := 0 to 39 do
        B.Canvas.Pixels[X, Y] := RGBToColor(X * 6, X * 6, X * 6);
    B.SaveToFile(FN);
  finally
    B.Free;
  end;
  D := NewDoc;
  Vals := TStringList.Create;
  Vals.Sorted := True;
  Vals.Duplicates := dupIgnore;
  try
    S := TLAShape.Create(skImage);
    S.ImageFile := FN; S.X := 10; S.Y := 10; S.W := 20; S.H := 5; S.Layer := 5;
    S.Dither := ldGrayscale;
    D.Add(S);
    with D.Layers[5] do
    begin
      Mode := lmImage; Speed := 2000; PowerMax := 60; PowerMin := 10; Interval := 0.5;
    end;
    J := BuildJob(D);
    try
      for I := 0 to J.Count - 1 do
        if J.Move(I).Kind = mkCut then Vals.Add(FloatToStr(J.Move(I).S));
      Check(J.Ok, 'imagem gerou movimentos');
      Check(Vals.Count > 5, Format('potencia varia com o cinza (%d niveis)', [Vals.Count]));
      Check(SameValue(J.Box.X1, 10, 0.6) and SameValue(J.Box.Y2, 15, 0.6), 'imagem na posicao do objeto');
    finally
      J.Free;
    end;
    S.Dither := ldFloyd;
    J := BuildJob(D);
    Vals.Clear;
    try
      for I := 0 to J.Count - 1 do
        if J.Move(I).Kind = mkCut then Vals.Add(FloatToStr(J.Move(I).S));
      Check((Vals.Count = 1) and (Vals[0] = '600'), 'dithering: potencia unica S600');
    finally
      J.Free;
    end;
  finally
    Vals.Free;
    D.Free;
    DeleteFile(FN);
  end;
end;

procedure TestFilters;
{ faixas de cinza conhecido: o pontilhado tem de guardar o tom medio }
const
  N = 120;
  Tone: array[TLADither] of Boolean = (False, True, True, True, True, True, False, True, False, False);
var
  G, B, B2: TLAGray;
  D: TLADither;
  Seen: set of TLADither;
  I, V, X, Y, W, H: Integer;
  Dark, Mean: Double;
  Both: Boolean;
  Doc, Doc2: TLADocument;
  S: TLAShape;
  Bmp: TBitmap;
  Png: TPortableNetworkGraphic;
  FN, FO: string;

  function Coverage(const A: TLAGray): Double;
  var K: Integer;
  begin
    Result := 0;
    for K := 0 to High(A.Data) do Result := Result + A.Data[K] / 255;
    Result := Result / Length(A.Data);
  end;

begin
  Writeln('Filtros da imagem');
  Seen := [];
  for D in LA_DITHER_ORDER do Include(Seen, D);
  Check(Seen = [Low(TLADither)..High(TLADither)], 'todos os filtros aparecem na lista');
  Both := True;
  for D := Low(TLADither) to High(TLADither) do
    Both := Both and (LA_DITHER_ORDER[DitherOrderIndex(D)] = D) and (DitherName(D) <> '') and (DitherHint(D) <> '');
  Check(Both, 'nome, uso e posicao de cada filtro');
  Check((Ord(ldThreshold) = 0) and (Ord(ldFloyd) = 1) and (Ord(ldJarvis) = 2) and (Ord(ldGrayscale) = 3) and
    (Ord(ldHalftone) = 4) and (Ord(ldLines) = 5) and (Ord(ldSketch) = 6), 'numeros dos .lart antigos nao mudaram');
  for D := Low(TLADither) to High(TLADither) do
  begin
    { branco nao queima, em nenhum filtro }
    B := DitherBurnEx(NewGray(N, N, 255), D, 8, 45);
    Check(Coverage(B) = 0, DitherName(D) + ': branco nao queima');
    if D <> ldGrayscale then
    begin
      Both := True;
      B := DitherBurnEx(NewGray(N, N, 100), D, 8, 45);
      for I := 0 to High(B.Data) do Both := Both and (B.Data[I] in [0, 255]);
      Check(Both, DitherName(D) + ': so liga ou desliga');
    end;
    if Tone[D] then
      for V := 1 to 3 do
      begin
        Dark := V / 4;
        Mean := Coverage(DitherBurnEx(NewGray(N, N, Round(255 * (1 - Dark))), D, 12, 45));
        { Atkinson aumenta o contraste de proposito }
        if D = ldAtkinson then
          Check(Abs(Mean - Dark) < 0.15, Format('%s: tom %.0f%% -> %.0f%%', [DitherName(D), Dark * 100, Mean * 100]))
        else
          Check(Abs(Mean - Dark) < 0.04, Format('%s: tom %.0f%% -> %.0f%%', [DitherName(D), Dark * 100, Mean * 100]));
      end;
  end;
  { nucleos diferentes dao padroes diferentes }
  G := NewGray(N, N, 90);
  B := DitherBurnEx(G, ldJarvis, 8, 45);
  B2 := DitherBurnEx(G, ldStucki, 8, 45);
  Check(CompareByte(B.Data[0], B2.Data[0], Length(B.Data)) <> 0, 'Stucki difere do Jarvis');
  B2 := DitherBurnEx(G, ldAtkinson, 8, 45);
  Check(CompareByte(B.Data[0], B2.Data[0], Length(B.Data)) <> 0, 'Atkinson difere do Jarvis');
  Check(Coverage(DitherBurnEx(NewGray(N, N, 235), ldAtkinson, 8, 45)) <
    Coverage(DitherBurnEx(NewGray(N, N, 235), ldJarvis, 8, 45)), 'Atkinson clareia as luzes');
  { hachura: meio escuro = um sentido, bem escuro = cruzada }
  Check(Coverage(DitherBurnEx(NewGray(N, N, 200), ldSketchHatch, 8, 45)) = 0, 'hachura: area clara fica limpa');
  Dark := Coverage(DitherBurnEx(NewGray(N, N, 100), ldSketchHatch, 8, 45));
  Mean := Coverage(DitherBurnEx(NewGray(N, N, 20), ldSketchHatch, 8, 45));
  Check((Dark > 0.05) and (Mean > Dark * 1.5) and (Mean < 0.5), 'hachura: cruza no mais escuro');

  { gravar e reler: projeto e imagem filtrada }
  FN := GetTempDir + 'laserart_filtro.bmp';
  FO := GetTempDir + 'laserart_filtro_saida';
  Bmp := TBitmap.Create;
  Doc := NewDoc; Doc2 := NewDoc;
  try
    Bmp.SetSize(80, 40);
    for Y := 0 to 39 do
      for X := 0 to 79 do Bmp.Canvas.Pixels[X, Y] := RGBToColor(X * 3, X * 3, X * 3);
    Bmp.SaveToFile(FN);
    S := TLAShape.Create(skImage);
    S.ImageFile := FN; S.W := 20; S.H := 10;
    Doc.Add(S);
    Both := True;
    for D := Low(TLADither) to High(TLADither) do
    begin
      S.Dither := D;
      Doc2.FromJSON(Doc.ToJSON);
      Both := Both and (Doc2.Shape(0).Dither = D);
    end;
    Check(Both, '.lart guarda cada filtro');
    S.Dither := ldStucki;
    Check(SaveFilteredImage(S, 0.1, FO + '.png', W, H) and (W = 200) and (H = 100), 'imagem filtrada: 200 x 100 px');
    B := ImageBurnGrid(S, 0.1);
    Png := TPortableNetworkGraphic.Create;
    try
      Png.LoadFromFile(FO + '.png');
      Check((Png.Width = 200) and (Png.Height = 100), 'PNG com o tamanho da gravacao');
    finally
      Png.Free;
    end;
    B2 := LoadGray(FO + '.png');
    Both := Length(B2.Data) = Length(B.Data);
    if Both then
      for I := 0 to High(B.Data) do Both := Both and (B2.Data[I] = 255 - B.Data[I]);
    Check(Both, 'PNG igual ao que o laser grava');
    Check(SaveFilteredImage(S, 0.1, FO + '.bmp', W, H) and (LoadGray(FO + '.bmp').W = 200), 'BMP tambem');
    S.ImageFile := FN + '.nao_existe';
    Check(not SaveFilteredImage(S, 0.1, FO + '2.png', W, H) and not FileExists(FO + '2.png'), 'sem original nao grava nada');
  finally
    Bmp.Free; Doc.Free; Doc2.Free;
    DeleteFile(FN); DeleteFile(FO + '.png'); DeleteFile(FO + '.bmp');
  end;
end;

{$IFDEF WINDOWS}
{ contorno verdadeiro, pedido ao Windows em outra resolucao }
function TrueOutline(const Txt, FontName: string): TLAPaths;
const EM = 6000;
var DC: HDC; F, Old: HFONT; N, I, C: Integer; P: array of Windows.TPoint; T: array of Byte; U: UnicodeString;
begin
  Result := nil;
  DC := CreateCompatibleDC(0);
  F := CreateFontW(-EM, 0, 0, 0, FW_NORMAL, 0, 0, 0, DEFAULT_CHARSET, OUT_TT_ONLY_PRECIS,
    CLIP_DEFAULT_PRECIS, ANTIALIASED_QUALITY, DEFAULT_PITCH, PWideChar(UnicodeString(FontName)));
  Old := SelectObject(DC, F);
  SetBkMode(DC, TRANSPARENT);
  U := UnicodeString(Txt);
  BeginPath(DC); TextOutW(DC, 0, 0, PWideChar(U), Length(U)); EndPath(DC); FlattenPath(DC);
  N := GetPath(DC, nil, nil, 0);
  P := nil; T := nil;
  SetLength(P, N); SetLength(T, N);
  if N > 0 then GetPath(DC, P[0], T[0], N);
  C := -1;
  for I := 0 to N - 1 do
  begin
    if (T[I] and PT_MOVETO) = PT_MOVETO then
    begin Inc(C); SetLength(Result, C + 1); Result[C].Closed := True; Result[C].Pts := nil; end;
    SetLength(Result[C].Pts, Length(Result[C].Pts) + 1);
    Result[C].Pts[High(Result[C].Pts)] := LAPoint(P[I].X, -P[I].Y);
  end;
  SelectObject(DC, Old); DeleteObject(F); DeleteDC(DC);
end;

{ mesma caixa: canto em 0,0 e altura H mm }
procedure Fit(var P: TLAPaths; H: Double);
var X0, Y0, Y1, K: Double; I, J: Integer;
begin
  X0 := 1e9; Y0 := 1e9; Y1 := -1e9;
  for I := 0 to High(P) do for J := 0 to High(P[I].Pts) do
  begin X0 := Min(X0, P[I].Pts[J].X); Y0 := Min(Y0, P[I].Pts[J].Y); Y1 := Max(Y1, P[I].Pts[J].Y); end;
  K := H / (Y1 - Y0);
  for I := 0 to High(P) do for J := 0 to High(P[I].Pts) do
  begin P[I].Pts[J].X := (P[I].Pts[J].X - X0) * K; P[I].Pts[J].Y := (P[I].Pts[J].Y - Y0) * K; end;
end;

function SegD(X, Y: Double; const A, B: TLAPoint): Double;
var T, L: Double;
begin
  L := Sqr(B.X - A.X) + Sqr(B.Y - A.Y); T := 0;
  if L > 0 then T := EnsureRange(((X - A.X) * (B.X - A.X) + (Y - A.Y) * (B.Y - A.Y)) / L, 0, 1);
  Result := Hypot(X - A.X - T * (B.X - A.X), Y - A.Y - T * (B.Y - A.Y));
end;

procedure Dist(const A, R: TLAPaths; out Mx, Avg: Double);
var I, J, K, M, Q, N: Integer; P1, P2: TLAPoint; X, Y, D: Double;
begin
  Mx := 0; Avg := 0; N := 0;
  for I := 0 to High(A) do for J := 0 to High(A[I].Pts) do
  begin
    P1 := A[I].Pts[J]; P2 := A[I].Pts[(J + 1) mod Length(A[I].Pts)];
    for Q := 0 to 7 do
    begin
      X := P1.X + (P2.X - P1.X) * Q / 8; Y := P1.Y + (P2.Y - P1.Y) * Q / 8; D := 1e9;
      for K := 0 to High(R) do for M := 0 to High(R[K].Pts) do
        D := Min(D, SegD(X, Y, R[K].Pts[M], R[K].Pts[(M + 1) mod Length(R[K].Pts)]));
      Mx := Max(Mx, D); Avg := Avg + D; Inc(N);
    end;
  end;
  if N > 0 then Avg := Avg / N;
end;

procedure TestFontOutline;
const
  Fonts: array[0..2] of string = ('Arial', 'Times New Roman', 'Segoe UI');
  Txts: array[0..2] of string = ('O', 'S', 'M');
var
  I, J: Integer;
  A, R: TLAPaths;
  W, H, M1, M2, Av: Double;
begin
  for I := 0 to High(Fonts) do
    for J := 0 to High(Txts) do
    begin
      A := TextToPaths(Txts[J], Fonts[I], False, False, W, H);
      R := TrueOutline(Txts[J], Fonts[I]);
      Check((Length(A) > 0) and (Length(A) = Length(R)), 'texto: mesmos contornos da fonte ' + Fonts[I]);
      if (Length(A) = 0) or (Length(R) = 0) then Continue;
      Fit(A, 60); Fit(R, 60);
      Dist(A, R, M1, Av); Dist(R, A, M2, Av);
      Check(Max(M1, M2) <= 0.05, Format('texto: "%s" %s de 60 mm com erro de %.3f mm', [Txts[J], Fonts[I], Max(M1, M2)]));
    end;
  A := TextToPaths('Ab' + LineEnding + 'Cd', 'Arial', False, False, W, H);
  Check((Length(A) = 7) and (H > 250), 'texto: duas linhas');
end;
{$ENDIF}

procedure TestTextAndSvg;
var
  D, D2: TLADocument;
  P: TLAPaths;
  W, H: Double;
  R: TLASvgResult;
const
  SVG = '<svg xmlns="http://www.w3.org/2000/svg" width="100mm" height="50mm" viewBox="0 0 100 50">' +
    '<rect x="10" y="5" width="40" height="20" stroke="#ff0000" fill="none"/>' +
    '<path d="M60 10 C70 0 90 0 95 20 S80 45 60 40 Z" style="stroke:#0000ff;fill:none"/></svg>';
begin
  Writeln('Texto, SVG e arquivo .lart');
  {$IFDEF WINDOWS}TestFontOutline;{$ENDIF}
  P := TextToPaths('LA', 'Arial', True, False, W, H);
  Check((Length(P) >= 2) and (W > 0) and (H > 0), Format('texto vira contornos (%d)', [Length(P)]));
  D := NewDoc;
  D2 := NewDoc;
  try
    R := ImportSVGString(D, SVG, 'teste', 0);
    Check(R.Shapes = 2, 'SVG: um objeto por cor');
    Check((D.Shape(0).Layer = 1) and (D.Shape(1).Layer = 2), 'azul -> C01, vermelho -> C02');
    Check(SameValue(D.Shape(1).W, 40, 0.01) and SameValue(D.Shape(1).Y, 25, 0.01),
      'retangulo 40 mm, Y invertido (25 mm)');
    D2.FromJSON(D.ToJSON);
    Check((D2.Count = 2) and (Length(D2.Shape(0).Local) = 1) and
      (Length(D2.Shape(0).Local[0].Pts) = Length(D.Shape(0).Local[0].Pts)), '.lart preserva os vetores');
  finally
    D.Free;
    D2.Free;
  end;
end;

begin
  Application.Initialize;
  Fails := 0; Checks := 0;
  TestCalibrationGuard;
  TestLine;
  TestFillAndPasses;
  TestWorkZero;
  TestImage;
  TestFilters;
  TestTextAndSvg;
  Writeln;
  if Fails = 0 then
    Writeln(Format('LaserArt: OK (%d verificacoes)', [Checks]))
  else
  begin
    Writeln(Format('LaserArt: %d FALHA(S) em %d verificacoes', [Fails, Checks]));
    Halt(1);
  end;
end.
