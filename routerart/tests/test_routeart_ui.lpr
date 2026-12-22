program test_routeart_ui;

{$mode objfpc}{$H+}

uses
  Interfaces, Forms, Classes, SysUtils, Math, Controls, Graphics, StdCtrls, ExtCtrls, Spin,
  multisuite_controls, multisuite_i18n, multisuite_gcode_writer,
  laserart_model, laserart_geom, laserart_imaging,
  makerouter_types,
  routeart_main;

var
  Checks: Integer = 0;
  Fails: Integer = 0;
  F: TRouterArtForm;

procedure Check(Cond: Boolean; const Msg: string);
begin
  Inc(Checks);
  if not Cond then
  begin
    Inc(Fails);
    WriteLn('  FALHA: ', Msg);
  end;
end;

function FindBtn(Root: TWinControl; const ACaption: string): TSuiteButton;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to Root.ControlCount - 1 do
  begin
    if (Root.Controls[I] is TSuiteButton) and (TSuiteButton(Root.Controls[I]).Caption = ACaption) then
      Exit(TSuiteButton(Root.Controls[I]));
    if Root.Controls[I] is TWinControl then
    begin
      Result := FindBtn(TWinControl(Root.Controls[I]), ACaption);
      if Result <> nil then Exit;
    end;
  end;
end;

procedure ClickBtn(const ACaption: string);
var
  B: TSuiteButton;
begin
  B := FindBtn(F, ACaption);
  Check((B <> nil) and Assigned(B.OnClick), 'botao encontrado: ' + ACaption);
  if (B <> nil) and Assigned(B.OnClick) then
  begin
    B.OnClick(B);
    Application.ProcessMessages;
  end;
end;

procedure Shot(const Name: string);
var
  Bmp: TBitmap;
  Png: TPortableNetworkGraphic;
begin
  if ParamCount = 0 then Exit;
  ForceDirectories(ParamStr(1));
  Bmp := TBitmap.Create;
  Png := TPortableNetworkGraphic.Create;
  try
    Bmp.SetSize(F.ClientWidth, F.ClientHeight);
    F.PaintTo(Bmp.Canvas, 0, 0);
    Png.Assign(Bmp);
    Png.SaveToFile(IncludeTrailingPathDelimiter(ParamStr(1)) + Name + '.png');
  finally
    Png.Free;
    Bmp.Free;
  end;
end;

var
  TmpDir, ImgFN, OutDir: string;
  Bmp: TBitmap;
  X, Y, V, PrevCount, I: Integer;
  Files, Lines, Errs: TStringList;
  Sh, Txt: TLAShape;
  Raised: Boolean;
  BEn: TSuiteButton;
  WP: TLAPaths;
  MinY, MaxY, ErrO: Double;
  J: Integer;
begin
  Application.Initialize;
  TmpDir := IncludeTrailingPathDelimiter(GetTempDir) + 'routeart_ui_' + IntToStr(GetTickCount64);
  OutDir := IncludeTrailingPathDelimiter(TmpDir) + 'gcode';
  ForceDirectories(TmpDir);
  ImgFN := IncludeTrailingPathDelimiter(TmpDir) + 'relevo.bmp';

  Bmp := TBitmap.Create;
  try
    Bmp.SetSize(64, 64);
    for Y := 0 to 63 do
      for X := 0 to 63 do
      begin
        V := Round(255.0 * (1.0 - Hypot(X - 32, Y - 32) / 46.0));
        V := EnsureRange(V, 0, 255);
        Bmp.Canvas.Pixels[X, Y] := RGBToColor(V, V, V);
      end;
    Bmp.SaveToFile(ImgFN);
  finally
    Bmp.Free;
  end;

  F := TRouterArtForm.Create(nil);
  try
    F.SetBounds(0, 0, 1280, 820);
    F.Show;
    Application.ProcessMessages;

    { 1. Material }
    ClickBtn('1. Material');
    Shot('etapa_1_material');

    { 2. Desenho + importar imagem + desfazer }
    ClickBtn('2. Desenho');
    F.ImportFile(ImgFN);
    Application.ProcessMessages;
    Check(F.Project.Drawing.Count = 1, 'imagem importada no desenho');
    PrevCount := F.Project.Drawing.Count;

    Sh := TLAShape.Create(laserart_model.skRect);
    Sh.X := 10; Sh.Y := 10; Sh.W := 30; Sh.H := 20;
    F.DrawEditor.OnBeforeChange(F.DrawEditor);
    F.Project.Drawing.Add(Sh);
    F.DrawEditor.OnChange(F.DrawEditor);
    Check(F.Project.Drawing.Count = PrevCount + 1, 'objeto adicionado antes do desfazer');
    ClickBtn('Desfazer');
    Check(F.Project.Drawing.Count = PrevCount, 'desfazer volta o desenho exato');
    Shot('etapa_2_desenho');

    { 3. Relevo }
    ClickBtn('3. Relevo');
    ClickBtn('Transformar em relevo');
    Check((F.HeightMap.Cols > 0) and (F.HeightMap.Rows > 0), 'relevo gerado a partir da imagem');
    Check(F.Project.Cam.ToolpathCount >= 2, 'percursos de desbaste e acabamento criados');
    Shot('etapa_3_relevo');

    { 4. Percursos }
    ClickBtn('4. Percursos');
    ClickBtn('Calcular percursos');
    Check((not F.Project.Cam.Toolpaths[0].Dirty) and (Length(F.Project.Cam.Toolpaths[0].Moves) > 0),
      'desbaste calculado pelos controles da tela');
    Check((not F.Project.Cam.Toolpaths[1].Dirty) and (Length(F.Project.Cam.Toolpaths[1].Moves) > 0),
      'acabamento calculado pelos controles da tela');
    Shot('etapa_4_percursos');

    { 5. Simular }
    ClickBtn('5. Simular');
    ClickBtn('Simular desgaste');
    Check(F.Stock.RemovedVolume > 0, 'simulacao calcula volume removido na madeira');
    Shot('etapa_5_simular');

    { 6. Saida }
    ClickBtn('6. Saida');
    ClickBtn('Validar');
    Files := F.SaveGCodeToFolder(OutDir);
    try
      Check(Files.Count >= 1, 'arquivos .nc gerados na saida');
      for I := 0 to Files.Count - 1 do
      begin
        Check(SameText(ExtractFileExt(Files[I]), '.nc'), 'extensao .nc');
        Lines := TStringList.Create;
        Errs := TStringList.Create;
        try
          Lines.LoadFromFile(Files[I]);
          Check(SuiteCheckGCode(Lines, Errs), 'G-code aprovado por SuiteCheckGCode: ' + Files[I]);
        finally
          Errs.Free;
          Lines.Free;
        end;
      end;
    finally
      Files.Free;
    end;
    Shot('etapa_6_saida');

    { Mudar material marca percursos como desatualizados e impede salvar velho }
    ClickBtn('1. Material');
    ClickBtn('Aplicar material');
    Check(F.Project.Cam.Toolpaths[0].Dirty and F.Project.Cam.Toolpaths[1].Dirty,
      'mudar material marca percursos como desatualizados');
    Raised := False;
    try
      Files := F.SaveGCodeToFolder(OutDir);
      Files.Free;
    except
      Raised := True;
    end;
    Check(Raised, 'impede salvar G-code com percursos desatualizados');

    { Troca para ingles nao deixa texto em portugues nos controles principais }
    SuiteSetLang(slEnUS, False);
    F.RefreshLanguage;
    Application.ProcessMessages;
    BEn := FindBtn(F, '1. Material');
    Check(BEn <> nil, '1. Material mantem etiqueta em ingles');
    Check(FindBtn(F, '2. Design') <> nil, '2. Desenho traduzido para ingles');
    Check(FindBtn(F, '3. Relief') <> nil, '3. Relevo traduzido para ingles');
    Check(FindBtn(F, '4. Toolpaths') <> nil, '4. Percursos traduzido para ingles');
    Check(FindBtn(F, '5. Simulate') <> nil, '5. Simular traduzido para ingles');
    Check(FindBtn(F, '6. Output') <> nil, '6. Saida traduzido para ingles');
    Check(FindBtn(F, 'Convert to relief') <> nil, 'botao de relevo traduzido para ingles');
    Check(FindBtn(F, 'Transformar em relevo') = nil, 'nenhum texto em portugues no botao de relevo');
    SuiteSetLang(slPtBR, False);
    F.RefreshLanguage;

    { R5: mede contorno do texto "O" de 60 mm gerado por RebuildTextShape }
    Txt := TLAShape.Create(laserart_model.skText);
    try
      Txt.Text := 'O';
      Txt.H := 60.0;
      RebuildTextShape(Txt);
      WP := ShapeWorldPaths(Txt);
      MinY := 1e9; MaxY := -1e9;
      for I := 0 to High(WP) do
        for J := 0 to High(WP[I].Pts) do
        begin
          MinY := Min(MinY, WP[I].Pts[J].Y);
          MaxY := Max(MaxY, WP[I].Pts[J].Y);
        end;
      ErrO := Abs((MaxY - MinY) - 60.0);
      WriteLn(Format('R5 UI info: TextToPaths "O" 60 mm -> altura=%.4f mm (erro=%.4f mm, contornos=%d)',
        [MaxY - MinY, ErrO, Length(WP)]));
      Check(Length(WP) >= 2, 'R5: "O" gera contorno externo e interno');
    finally
      Txt.Free;
    end;
  finally
    F.Free;
    DeleteFile(ImgFN);
  end;

  if Fails = 0 then
    WriteLn(Format('RouterArt UI: OK (%d verificacoes)', [Checks]))
  else
  begin
    WriteLn(Format('RouterArt UI: %d FALHA(S) em %d verificacoes', [Fails, Checks]));
    Halt(1);
  end;
end.
