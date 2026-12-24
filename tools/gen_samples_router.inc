{ Pecas de madeira e acrilico de projects/samples }

function Shp(K: TMRShapeKind; const N: string; X, Y: Double; W: Double = 0; H: Double = 0; Corner: Double = 0): Integer;
var S: TMRShape;
begin
  S := TMRShape.Create(K); S.Name := N; S.X := X; S.Y := Y;
  if K = skCircle then S.Radius := W / 2 else begin S.W := W; S.H := H; S.Corner := Corner; end;
  Result := Pr.AddShape(S).Id;
end;

function Txt(const T: string; CX, Y, HH: Double): Integer;
var S: TMRShape;
begin
  S := TMRShape.Create(skText); S.Name := 'Texto ' + T; S.Text := T; S.TextHeight := HH;
  S.X := CX - MPTextWidth(T, HH) / 2; S.Y := Y; Result := Pr.AddShape(S).Id;
end;

function Path(K: TMRToolpathKind; const N: string; Tool: Integer; Depth: Double; const Ids: array of Integer): TMRToolpath;
var I: Integer;
begin
  Result := TMRToolpath.Create(K); Result.Name := N; Result.Tool := Tool; Result.Depth := Depth;
  SetLength(Result.ShapeIds, Length(Ids)); for I := 0 to High(Ids) do Result.ShapeIds[I] := Ids[I];
  Pr.AddToolpath(Result);
end;

procedure CutOut(Border, Tool: Integer; Tabs: Integer; TabH: Double);
begin
  with Path(tpProfile, 'Recorte com pontes', Tool, Pr.Material.Thickness + 0.3, [Border]) do
  begin Side := psOutside; TabWidth := 8; TabHeight := TabH; Ramp := True; end;
  Pr.Toolpaths[Pr.ToolpathCount - 1].Tabs := Tabs;
end;

procedure Start(const N: string; W, H, T: Double; Wood: Integer);
begin
  Pr.Clear; Pr.Name := N; Pr.Material := MRDefaultMaterial; Pr.Tools := MRDefaultTools;
  Pr.Material.Width := W; Pr.Material.Height := H; Pr.Material.Thickness := T; Pr.Material.Visual := Wood;
end;

procedure FinishRouter(const Sub, FN, MaterialName: string);
var Dir, S: string; E: TStringList; Progs: TMRPrograms; Files: TStringList; St: TMRStock; Px: TMRPixels; B: TBitmap; I, X, Y, BW, BH, Err: Integer; T: TMRTool; Used: array of Boolean;
begin
  Dir := Root + 'projects/samples/' + Sub + '/';
  E := TStringList.Create; St := TMRStock.Create; B := TBitmap.Create; Files := nil; Progs := nil;
  try
    Err := MRGenerateAll(Pr, E);
    if Err > 0 then begin Fail(Sub + ': ' + E.Text); Exit; end;
    for I := 0 to Pr.ToolpathCount - 1 do if Pr.Toolpaths[I].Warnings <> '' then WriteLn('  aviso ', Sub, ' ', Pr.Toolpaths[I].Name, ': ', Trim(Pr.Toolpaths[I].Warnings));
    Pr.SaveToFile(Dir + FN + '.mrouter');
    Progs := MRBuildPrograms(Pr, False);
    Files := MRSavePrograms(Progs, Dir + 'gcode', FN);
    St.Init(Pr.Material, Max(0.1, Sqrt(Pr.Material.Width * Pr.Material.Height / 1.2e6)));
    for I := 0 to Pr.ToolpathCount - 1 do St.Apply(Pr.Toolpaths[I].Moves, Pr.Tools[Pr.Toolpaths[I].Tool]);
    BW := 760; BH := Round(BW * Pr.Material.Height / Pr.Material.Width);
    Px := St.Render(BW, BH, Pr.Material.Visual); B.SetSize(BW, BH);
    for Y := 0 to BH - 1 do for X := 0 to BW - 1 do
      B.Canvas.Pixels[X, Y] := RGBToColor((Px[Y * BW + X] shr 16) and 255, (Px[Y * BW + X] shr 8) and 255, Px[Y * BW + X] and 255);
    SavePNG(B, Dir + 'simulacao.png');
    WriteLn(Sub, ': ', Progs.Count, ' programas, ', MRFormatTime(Progs.TotalSeconds));
    S := Format('![Simulação do corte](simulacao.png)'#10#10'**Material:** %s, %.0f x %.0f x %.1f mm. Zero XY: %s. Z = 0 no topo do material. Altura segura: %.0f mm.'#10#10,
      [MaterialName, Pr.Material.Width, Pr.Material.Height, Pr.Material.Thickness, LowerCase(MR_DATUM_NAMES[Pr.Material.DatumXY]), Pr.Material.SafeZ], Inv);
    S := S + '### Operações'#10#10'| Ordem | Operação | Tipo | Ferramenta | Profundidade |'#10'| ---: | --- | --- | --- | ---: |'#10;
    SetLength(Used, Length(Pr.Tools));
    for I := 0 to Pr.ToolpathCount - 1 do with Pr.Toolpaths[I] do
    begin
      Used[Tool] := True;
      S := S + Format('| %d | %s | %s | %s | %.1f mm |'#10, [I + 1, Name, MR_TOOLPATH_NAMES[Kind], Pr.Tools[Tool].Name, Depth], Inv);
    end;
    S := S + #10'### Ferramentas'#10#10'| Ferramenta | Diâmetro | Rotação | Avanço | Mergulho | Passada |'#10'| --- | ---: | ---: | ---: | ---: | ---: |'#10;
    for I := 0 to High(Used) do if Used[I] then
    begin
      T := Pr.Tools[I];
      S := S + Format('| %s | %.2f mm | %.0f rpm | %.0f mm/min | %.0f mm/min | %.1f mm |'#10, [T.Name, T.Diameter, T.RPM, T.Feed, T.Plunge, T.StepDown], Inv);
    end;
    S := S + #10'### Programas, na ordem de uso'#10#10'| Arquivo | Ferramenta | Tempo estimado |'#10'| --- | --- | ---: |'#10;
    for I := 0 to Progs.Count - 1 do
      S := S + Format('| `gcode/%s` | %s | %s |'#10, [ExtractFileName(Files[I]), Pr.Tools[Progs.Item(I).ToolIndex].Name, MRFormatTime(Progs.Item(I).Seconds)]);
    UpdateReadme(Dir, S + #10);
  finally E.Free; St.Free; B.Free; Files.Free; Progs.Free; end;
end;

procedure AllRouter;
var Border, A, B, C, D, I: Integer; H: array[0..5] of Integer;
begin
  { 1: numero de casa }
  Start('Numero de casa', 220, 140, 15, 3);
  Border := Shp(skRect, 'Contorno', 110, 70, 200, 120, 12);
  A := Shp(skRect, 'Moldura', 110, 70, 184, 104, 8);
  B := Txt('127', 110, 42, 56);
  C := Shp(skCircle, 'Furo esquerdo', 24, 70, 5); D := Shp(skCircle, 'Furo direito', 196, 70, 5);
  Path(tpEngrave, 'Moldura gravada', 3, 1.5, [A]);
  Path(tpEngrave, 'Numero em V', 3, 4, [B]);
  Path(tpDrill, 'Furos dos parafusos', 4, 15.5, [C, D]).PeckDepth := 5;
  CutOut(Border, 0, 4, 3);
  FinishRouter('router/01_numero_de_casa', 'numero_de_casa', 'Imbuia, cedro ou outra madeira macia');
  { 2: bandeja }
  Start('Bandeja organizadora', 260, 160, 18, 0);
  Border := Shp(skRect, 'Contorno', 130, 80, 240, 140, 14);
  A := Shp(skRect, 'Bolso caneta', 130, 122, 212, 36, 10);
  B := Shp(skRect, 'Bolso esquerdo', 75, 56, 102, 72, 10);
  C := Shp(skRect, 'Bolso direito', 185, 56, 102, 72, 10);
  Path(tpPocket, 'Bolsos de 12 mm', 0, 12, [A, B, C]);
  CutOut(Border, 0, 4, 3);
  FinishRouter('router/02_bandeja_organizadora', 'bandeja_organizadora', 'Pinus ou MDF');
  { 3: porta-chaves }
  Start('Porta-chaves', 240, 100, 15, 0);
  Border := Shp(skRect, 'Contorno', 120, 50, 220, 80, 10);
  A := Txt('CHAVES', 120, 58, 20);
  for I := 0 to 4 do H[I] := Shp(skCircle, 'Cavilha ' + IntToStr(I + 1), 40 + I * 40, 30, 8);
  C := Shp(skCircle, 'Parafuso esquerdo', 24, 66, 5); D := Shp(skCircle, 'Parafuso direito', 216, 66, 5);
  Path(tpEngrave, 'Texto', 3, 2, [A]);
  Path(tpDrill, 'Furos dos parafusos', 4, 15.5, [C, D]).PeckDepth := 5;
  Path(tpPocket, 'Furos cegos das cavilhas', 1, 10, [H[0], H[1], H[2], H[3], H[4]]);
  CutOut(Border, 0, 4, 3);
  FinishRouter('router/03_porta_chaves', 'porta_chaves', 'Pinus');
  { 4: painel do dimmer }
  Start('Painel do dimmer', 130, 90, 3, 4);
  Pr.Tools[1].Feed := 700; Pr.Tools[1].Plunge := 150; Pr.Tools[1].StepDown := 1; Pr.Tools[1].RPM := 12000;
  Pr.Tools[5].Feed := 500; Pr.Tools[5].RPM := 12000;
  Border := Shp(skRect, 'Contorno', 65, 45, 110, 70, 5);
  H[0] := Shp(skCircle, 'M3 1', 16, 16, 3.4); H[1] := Shp(skCircle, 'M3 2', 114, 16, 3.4); H[2] := Shp(skCircle, 'M3 3', 16, 74, 3.4); H[3] := Shp(skCircle, 'M3 4', 114, 74, 3.4);
  A := Shp(skCircle, 'Eixo do potenciometro 7 mm', 35, 42, 7.2); B := Shp(skCircle, 'LED 5 mm', 65, 42, 5.2); C := Shp(skCircle, 'Botao 12 mm', 95, 42, 12.2);
  D := Txt('BRILHO', 35, 24, 4); I := Txt('LIGA', 95, 24, 4); H[4] := Txt('DIMMER', 65, 62, 6);
  Path(tpEngrave, 'Textos', 5, 0.6, [D, I, H[4]]);
  Path(tpProfile, 'Furos M3', 1, 3.2, [H[0], H[1], H[2], H[3]]).Side := psInside;
  { bolsao: nao deixa disco solto preso na fresa }
  Path(tpPocket, 'Furos do painel', 1, 3.2, [A, B, C]);
  CutOut(Border, 1, 4, 1);
  FinishRouter('router/04_painel_do_dimmer', 'painel_do_dimmer', 'Acrilico');
end;
