program test_resin;
{ Impressoras de resina (MSLA): catalogo, rasterizacao das camadas,
  suportes, estimativas e pacote ZIP (PNG + run.gcode). }
{$mode objfpc}{$H+}
uses Classes, SysUtils, Math, zipper, multislicer_types, multislicer_mesh, multislicer_pipeline,
  multislicer_png, multislicer_resin, multisuite_resin_catalog;

var
  Fails: Integer = 0;

procedure Check(OK: Boolean; const Msg: string);
begin
  if OK then WriteLn('ok   ', Msg)
  else begin WriteLn('FAIL ', Msg); Inc(Fails); end;
end;

function Lit(const Img: TBytes; Full: Boolean): Double;
var I: Integer;
begin
  Result := 0;
  for I := 0 to High(Img) do
    if Full then begin if Img[I] > 0 then Result := Result + 1; end
    else Result := Result + Img[I] / 255;
end;

function SmallPrinter: TResinSettings;
begin
  Result := DefaultResinSettings;
  Result.ResX := 640; Result.ResY := 400;
  Result.BedX := 64; Result.BedY := 40; Result.BedZ := 100;   { pixel de 0,1 mm }
  Result.Supports := False;
  Result.AntiAlias := 1;
  Result.LayerHeight := 0.05;
end;

procedure TestCatalog;
var I, K: Integer; M: TResinModel; L: TStringList;
begin
  K := FindResinModel('Creality', 'HALOT-R6');
  Check(K >= 0, 'HALOT-R6 no catalogo');
  M := RESIN_MODELS[K];
  Check((M.ResX = 2560) and (M.ResY = 1620), 'HALOT-R6 2560 x 1620');
  Check(SameValue(ResinPixelX(M), 0.051, 1e-6) and SameValue(ResinPixelY(M), 0.051, 1e-4), 'HALOT-R6 pixel 51 um');
  Check(SameValue(M.Z, 160) and (M.NativeFormat = 'cxdlp'), 'HALOT-R6 Z 160 e .cxdlp');
  Check(FindResinModel('creality', 'halot r6') = K, 'busca sem hifen/maiusculas');
  Check(FindResinModel('', 'CL-60') = FindResinModel('Creality', 'HALOT-ONE'), 'codigo interno acha o modelo');
  Check(FindResinModel('Creality', 'Ender-3') < 0, 'FDM nao e resina');
  for I := 0 to RESIN_MODEL_COUNT - 1 do
  begin
    M := RESIN_MODELS[I];
    Check((ResinPixelX(M) > 0.015) and (ResinPixelX(M) < 0.06) and (ResinPixelY(M) > 0.015) and
      (ResinPixelY(M) < 0.06) and (M.Z > 100) and (M.ResX > M.ResY) and (M.SourceURL <> ''),
      'coerente: ' + M.Brand + ' ' + M.Model);
    ValidateResinSettings(ResinSettingsFor(M, RESIN_MATERIALS[0]));
  end;
  L := TStringList.Create;
  try
    GetResinBrands(L);
    Check((L.IndexOf('Creality') >= 0) and (L.IndexOf('Elegoo') >= 0) and (L.IndexOf('Anycubic') >= 0) and
      (L.IndexOf('Phrozen') >= 0), 'marcas principais');
    GetResinModels('Creality', L);
    Check(L.IndexOf('HALOT-R6') >= 0, 'modelos da Creality incluem HALOT-R6');
  finally
    L.Free;
  end;
end;

procedure TestRaster;
var
  Mesh: TMesh; S: TResinSettings; R: TResinSlicer; Img: TBytes; A: Double;
begin
  Mesh := TMesh.Create; R := TResinSlicer.Create;
  try
    AddBox(Mesh, 20, 10, 0, 30, 20, 5);   { 10 x 10 x 5 mm }
    S := SmallPrinter;
    R.Prepare(Mesh, S);
    Check(R.LayerCount = 100, 'caixa de 5 mm = 100 camadas de 0,05');
    R.RenderLayer(0, Img);
    A := Lit(Img, True);
    Check(Abs(A - 10000) <= 200, Format('area da camada = 100 mm2 (%.0f px)', [A]));
    { posicao: X 20..30 -> colunas 200..299; Y 10..20 -> linhas 200..299 (linha 0 = Y 40) }
    Check((Img[250 * S.ResX + 250] = 255) and (Img[250 * S.ResX + 195] = 0) and (Img[150 * S.ResX + 250] = 0),
      'posicao e orientacao da imagem');
    R.RenderLayer(99, Img);
    Check(Lit(Img, True) > 9000, 'ultima camada cheia');
    { suavizacao: soma da cobertura igual a area }
    S.AntiAlias := 4;
    Mesh.Clear;
    AddBox(Mesh, 20.05, 10.05, 0, 30.05, 20.05, 5);
    R.Prepare(Mesh, S);
    R.RenderLayer(10, Img);
    A := Lit(Img, False);
    Check(Abs(A - 10000) <= 150, Format('cobertura suavizada = area (%.0f)', [A]));
    { duas caixas sobrepostas: uniao (enrolamento diferente de zero) }
    S.AntiAlias := 1;
    Mesh.Clear;
    AddBox(Mesh, 10, 10, 0, 20, 20, 2);
    AddBox(Mesh, 15, 10, 0, 25, 20, 2);
    R.Prepare(Mesh, S);
    R.RenderLayer(5, Img);
    A := Lit(Img, True);
    Check(Abs(A - 15000) <= 300, Format('uniao das pecas sobrepostas (%.0f px)', [A]));
  finally
    R.Free; Mesh.Free;
  end;
end;

procedure TestSupports;
var Mesh: TMesh; S: TResinSettings; R: TResinSlicer; Img: TBytes; I, OnBed: Integer;
begin
  Mesh := TMesh.Create; R := TResinSlicer.Create;
  try
    AddBox(Mesh, 20, 10, 0, 40, 25, 3);
    S := SmallPrinter;
    S.Supports := True;
    S.ModelLift := 5; S.SupportSpacing := 3;
    R.Prepare(Mesh, S);
    Check(Length(R.Pillars) >= 20, Format('hastes sob a face de baixo (%d)', [Length(R.Pillars)]));
    OnBed := 0;
    for I := 0 to High(R.Pillars) do if not R.Pillars[I].OnModel then Inc(OnBed);
    Check(OnBed = Length(R.Pillars), 'todas nascem na jangada');
    Check(R.LayerCount = 160, 'peca elevada 5 mm: 8 mm = 160 camadas');
    R.RenderLayer(0, Img);
    Check(Lit(Img, True) > 20000, 'jangada na primeira camada');
    R.RenderLayer(60, Img);   { z 3 mm: so hastes }
    Check((Lit(Img, True) > 100) and (Lit(Img, True) < 4000), 'camada intermediaria so com hastes');
    R.RenderLayer(120, Img);  { z 6 mm: peca }
    Check(Abs(Lit(Img, True) - 30000) < 800, 'peca acima das hastes');
    S.ModelLift := 0.5;
    try
      ValidateResinSettings(S);
      Check(False, 'elevacao menor que jangada + ponta e recusada');
    except
      on E: Exception do Check(Pos('elevacao', LowerCase(E.Message)) > 0, 'elevacao menor que jangada + ponta e recusada');
    end;
  finally
    R.Free; Mesh.Free;
  end;
end;

procedure TestZip;
var
  Mesh: TMesh; S: TResinSettings; R: TResinSlicer; Rep: TResinReport;
  FN, Dir: string; U: TUnZipper; G: TStringList; FS: TFileStream;
  W, H: Integer; CT, BD: Byte; Px: TBytes; Expected: Double;
begin
  Mesh := TMesh.Create; R := TResinSlicer.Create;
  FN := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'test_resin_job.zip';
  Dir := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'test_resin_unzip';
  try
    AddBox(Mesh, 10, 10, 0, 20, 20, 1);
    S := SmallPrinter;
    S.JobName := 'caixa';
    S.Exposure := 2.5; S.BottomExposure := 30; S.BottomLayers := 4; S.LightOffDelay := 1;
    S.BottomLightOffDelay := 1;
    S.LiftHeight := 6; S.BottomLiftHeight := 6; S.LiftSpeed := 60; S.BottomLiftSpeed := 60; S.RetractSpeed := 150;
    Rep := R.SliceToZip(Mesh, S, FN);
    Check(Rep.Layers = 20, 'relatorio: 20 camadas');
    Check(Abs(Rep.VolumeML - 0.1) < 0.005, Format('volume 100 mm3 = 0,1 ml (%.4f)', [Rep.VolumeML]));
    Expected := 4 * (30 + 1 + 60 * (6 / 60 + 6 / 150)) + 16 * (2.5 + 1 + 60 * (6 / 60 + 6 / 150));
    Check(SameValue(Rep.Seconds, Expected, 0.01), Format('tempo estimado (%.1f s)', [Rep.Seconds]));
    ForceDirectories(Dir);
    U := TUnZipper.Create;
    try
      U.FileName := FN; U.OutputPath := Dir; U.UnZipAllFiles;
    finally
      U.Free;
    end;
    Dir := IncludeTrailingPathDelimiter(Dir);
    Check(FileExists(Dir + 'run.gcode') and FileExists(Dir + 'preview.png') and FileExists(Dir + '1.png') and
      FileExists(Dir + '20.png') and not FileExists(Dir + '21.png'), 'pacote: run.gcode, preview e 20 PNG');
    G := TStringList.Create;
    try
      G.LoadFromFile(Dir + 'run.gcode');
      Check(G.IndexOf(';totalLayer:20') >= 0, 'run.gcode: totalLayer');
      Check(G.IndexOf(';resolutionX:640') >= 0, 'run.gcode: resolucao');
      Check(G.IndexOf('M6054 "20.png";show Image') >= 0, 'run.gcode: imagem da ultima camada');
      Check(G.IndexOf('G4 P30000;') >= 0, 'run.gcode: exposicao de base em ms');
      Check(G.IndexOf('G4 P2500;') >= 0, 'run.gcode: exposicao normal em ms');
      Check(G.IndexOf('G0 Z6.05 F60;') >= 0, 'run.gcode: elevacao da primeira camada');
    finally
      G.Free;
    end;
    FS := TFileStream.Create(Dir + '1.png', fmOpenRead);
    try
      Check(ReadPNGHeader(FS, W, H, CT, BD) and (W = 640) and (H = 400) and (CT = 0) and (BD = 8),
        'PNG cinza 8 bits do tamanho da tela');
      FS.Position := 0;
      Check(ReadGrayPNG(FS, Px, W, H) and (Abs(Lit(Px, True) - 10000) < 300), 'PNG decodifica a camada');
    finally
      FS.Free;
    end;
  finally
    R.Free; Mesh.Free;
    DeleteFile(FN);
  end;
end;

begin
  try
    TestCatalog;
    TestRaster;
    TestSupports;
    TestZip;
  except
    on E: Exception do begin WriteLn('ERRO ', E.ClassName, ': ', E.Message); Inc(Fails); end;
  end;
  if Fails > 0 then begin WriteLn(Fails, ' falha(s)'); Halt(1); end;
  WriteLn('test_resin: todos os testes passaram');
end.
