program test_routeart_ui;

{$mode objfpc}{$H+}

uses
  Interfaces, Forms, Classes, SysUtils, Math, Controls, Graphics, StdCtrls, ExtCtrls, Spin,
  multisuite_controls, multisuite_i18n, multisuite_gcode_writer,
  laserart_model, laserart_geom, laserart_imaging,
  makerouter_types, makerouter_project, routeart_project, routeart_relief,
  routeart_main;

var
  Checks: Integer = 0;
  Fails: Integer = 0;
  F: TRouterArtForm;
  LastStep: string = 'inicio';

type
  { uma janela de mensagem aberta prenderia o teste para sempre }
  TWatchdog = class(TThread)
    procedure Execute; override;
  end;

procedure TWatchdog.Execute;
var I: Integer;
begin
  for I := 1 to 900 do
  begin
    Sleep(100);
    if Terminated then Exit;
  end;
  WriteLn(StdErr, 'TRAVADO depois de: ', LastStep);
  Flush(StdErr);
  Halt(2);
end;

procedure Check(Cond: Boolean; const Msg: string);
begin
  Inc(Checks);
  LastStep := Msg;
  if not Cond then
  begin
    Inc(Fails);
    WriteLn('  FALHA: ', Msg);
    Flush(Output);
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

{ faixa em X dos cortes abaixo do topo }
procedure CutRangeX(T: TMRToolpath; out X1, X2: Double);
var I: Integer;
begin
  X1 := 1e9; X2 := -1e9;
  for I := 0 to High(T.Moves) do
    if not T.Moves[I].Rapid and (T.Moves[I].Z < -0.5) then
    begin
      X1 := Min(X1, T.Moves[I].X); X2 := Max(X2, T.Moves[I].X);
    end;
end;

type
  TCanceller = class
    Ticks: Integer;
    OthersOff: Boolean;
    StillOn: string;   { o que ficou ligado, para a mensagem }
    procedure Tick(Sender: TObject);
  end;

{ dispara no meio do calculo, como o clique do usuario }
procedure TCanceller.Tick(Sender: TObject);
var B: TSuiteButton;
begin
  B := FindBtn(F, 'Cancelar');
  if not B.Enabled then Exit;
  Inc(Ticks);
  OthersOff := not FindBtn(F, 'Calcular percursos').Enabled and not FindBtn(F, '2. Desenho').Parent.Enabled
    and not F.DrawEditor.Parent.Enabled;
  if FindBtn(F, 'Calcular percursos').Enabled then StillOn := StillOn + ' Calcular';
  if FindBtn(F, '2. Desenho').Parent.Enabled then StillOn := StillOn + ' etapas:' + FindBtn(F, '2. Desenho').Parent.ClassName;
  if F.DrawEditor.Parent.Enabled then StillOn := StillOn + ' desenho';
  B.OnClick(B);
end;

{ textos de todos os controles, na mesma ordem }
procedure CollectTexts(C: TControl; L: TStrings);
var I: Integer;
begin
  if C is TSuiteHeader then Exit;   { lista de idiomas: cada um no proprio nome }
  if (C is TSuiteButton) or (C is TLabel) or (C is TCheckBox) or (C is TSuiteSectionTitle) then
    L.Add(C.Caption)
  else L.Add('');
  L.Add(C.Hint);
  if (C is TComboBox) and (TComboBox(C).Items.Count < 12) then
    for I := 0 to TComboBox(C).Items.Count - 1 do L.Add(TComboBox(C).Items[I]);
  if C is TWinControl then
    for I := 0 to TWinControl(C).ControlCount - 1 do CollectTexts(TWinControl(C).Controls[I], L);
end;

procedure TestLanguageComplete;
var Pt, En: TStringList; I: Integer;
begin
  Pt := TStringList.Create; En := TStringList.Create;
  try
    SuiteSetLang(slPtBR, False); F.RefreshLanguage; CollectTexts(F, Pt);
    SuiteSetLang(slEnUS, False); F.RefreshLanguage; CollectTexts(F, En);
    Check(Pt.Count = En.Count, 'mesmos controles nos dois idiomas');
    for I := 0 to Min(Pt.Count, En.Count) - 1 do
      if (Length(Pt[I]) > 3) and (Pt[I] = En[I]) and (Pos('  Y ', Pt[I]) = 0 { coordenadas do mouse }) and
         (Pos('|' + Pt[I] + '|', '|1. Material|V-Carve|X (mm)|Y (mm)|Maple|') = 0) then
        Check(False, 'sem traducao para ingles: ' + Pt[I]);
  finally
    SuiteSetLang(slPtBR, False); F.RefreshLanguage;
    Pt.Free; En.Free;
  end;
end;

{ o relevo acompanha imagem, ajustes, desfazer e arquivo }
procedure TestReliefState(const Dir, ImgFN: string);
var
  Sh, S2: TLAShape;
  X1, X2, W: Double;
  DXF: TStringList;
  FN, Other: string;
  Rough, Fin: TMRToolpath;
  Tm: TTimer;
  K: TCanceller;
  T0: QWord;
  N: Integer;
  G2: TRouterArtForm;

  procedure Fresh;
  begin
    F.Project.Clear;
    F.OpenFile(Other);
  end;

  function NewBox(X, Y: Double): TLAShape;
  begin
    Result := TLAShape.Create(laserart_model.skRect);
    Result.X := X; Result.Y := Y; Result.W := 30; Result.H := 30;
  end;

  function HasLabel(const Prefix: string): Boolean;

    function Look(C: TWinControl): Boolean;
    var Q: Integer;
    begin
      Result := False;
      for Q := 0 to C.ControlCount - 1 do
      begin
        if (C.Controls[Q] is TLabel) and (Pos(Prefix, TLabel(C.Controls[Q]).Caption) = 1) then Exit(True);
        if (C.Controls[Q] is TWinControl) and Look(TWinControl(C.Controls[Q])) then Exit(True);
      end;
    end;

  begin
    Result := Look(F);
  end;

  function MapAt(X, Y: Double): Double;
  var H: TRAHeightMap;
  begin
    H := F.HeightMap;
    Result := H.HeightAt(EnsureRange(Trunc((X - H.OriginX) / H.CellSize), 0, H.Cols - 1),
      EnsureRange(Trunc((Y - H.OriginY) / H.CellSize), 0, H.Rows - 1));
  end;

  function Finish: TMRToolpath;
  begin
    Result := F.Project.Cam.ToolpathById(F.Project.Relief.FinishId);
  end;

begin
  Other := Dir + 'vazio.rart';
  FN := Dir + 'relevo.rart';
  F.Project.Clear;
  F.Project.SaveToFile(Other);
  Fresh;
  Check(F.HeightMap.Cols = 0, 'abrir outro projeto nao guarda o relevo anterior');

  F.ImportFile(ImgFN);
  ClickBtn('Transformar em relevo');
  ClickBtn('Calcular percursos');
  Sh := F.Project.Drawing.Shape(0);
  CutRangeX(Finish, X1, X2);
  Check((X1 >= Sh.X) and (X2 <= Sh.X + Sh.W), 'corte dentro da imagem');

  { mover a imagem: o calculo seguinte tem de ir junto }
  F.DrawEditor.SelectShape(Sh);
  F.DrawEditor.MoveSelection(5 - Sh.X, 0);
  Check(Finish.Dirty, 'mover a imagem deixa o acabamento desatualizado');
  ClickBtn('Calcular percursos');
  CutRangeX(Finish, X1, X2);
  Check(not Finish.Dirty and (X1 >= 5) and (X2 <= 5 + Sh.W), 'relevo recalculado na posicao nova da imagem');

  { mexer em outro objeto nao invalida o relevo }
  S2 := TLAShape.Create(laserart_model.skRect);
  S2.X := 100; S2.Y := 10; S2.W := 20; S2.H := 20;
  F.Project.Drawing.Add(S2);
  F.DrawEditor.SelectShape(S2);
  F.DrawEditor.MoveSelection(3, 0);
  Check(not Finish.Dirty, 'mover outro objeto mantem o relevo');

  { ajuste mudado sem clicar em Transformar }
  F.ReliefDepthEdit.Value := 2;
  Check(Finish.Dirty, 'mudar a profundidade desatualiza o percurso');
  ClickBtn('Calcular percursos');
  Check(Abs(F.HeightMap.DepthMm - 2) < 0.01, 'calculo usa a profundidade nova');

  { alinhar na borda direita }
  F.DrawEditor.SelectShape(Sh);
  ClickBtn('Direita');
  Check(Abs(Sh.X + Sh.W - F.Project.Cam.Material.Width) < 0.01, 'alinhar na borda direita');
  ClickBtn('Desfazer');
  Check(Abs(F.Project.Drawing.Shape(0).X - 5) < 0.01, 'um clique desfaz o alinhamento');
  ClickBtn('Refazer');
  ClickBtn('Desfazer');
  Check(Abs(F.Project.Drawing.Shape(0).X - 5) < 0.01, 'refazer e desfazer voltam ao mesmo lugar');

  { um clique desfaz uma mudanca de medida }
  W := F.Project.Drawing.Shape(0).W;
  F.DrawEditor.SelectShape(F.Project.Drawing.Shape(0));
  F.ObjWidthEdit.Value := W / 2;
  Check(Abs(F.Project.Drawing.Shape(0).W - W / 2) < 0.02, 'largura mudada pelo campo');
  ClickBtn('Desfazer');
  Check(Abs(F.Project.Drawing.Shape(0).W - W) < 0.02, 'um clique desfaz a largura');

  { programa salvo deixa de poder ser aberto depois de uma mudanca }
  ClickBtn('Calcular percursos');
  F.SaveGCodeToFolder(Dir + 'gc').Free;
  Check(FindBtn(F, 'Abrir no MultiCNC').Enabled, 'programa salvo pode ser aberto');
  F.DrawEditor.SelectShape(F.Project.Drawing.Shape(0));
  F.DrawEditor.MoveSelection(1, 0);
  Check(not FindBtn(F, 'Abrir no MultiCNC').Enabled, 'programa velho nao abre no MultiCNC');

  { reabrir em outra janela: mesmos ajustes, sem percurso repetido }
  F.Project.SaveToFile(FN);
  N := F.Project.Cam.ToolpathCount;
  G2 := F;
  F := TRouterArtForm.Create(nil);
  try
    F.OpenFile(FN);
    Check(F.Project.Relief.Active and (Abs(F.ReliefDepthEdit.Value - 2) < 0.01), 'reabrir devolve os ajustes do relevo');
    ClickBtn('Calcular percursos');
    Check(F.Project.Cam.ToolpathCount = N, 'reabrir e calcular nao repete percursos');
    Check((Finish <> nil) and not Finish.Dirty, 'reabrir e calcular direto funciona');
    F.SaveGCodeToFolder(Dir + 'gc2').Free;
    ClickBtn('Transformar em relevo');
    Check(F.Project.Cam.ToolpathCount = N, 'transformar de novo nao repete percursos');
  finally
    F.Free;
    F := G2;
  end;

  { arquivo gravado antes de o projeto guardar os ajustes do relevo }
  DXF := TStringList.Create;
  try
    DXF.LoadFromFile(FN);
    DXF.Text := StringReplace(DXF.Text, '"relief" :', '"antigo" :', []);
    Check(Pos('"antigo" :', DXF.Text) > 0, 'arquivo antigo simulado');
    DXF.SaveToFile(Dir + 'antigo.rart');
    F.OpenFile(Dir + 'antigo.rart');
    ClickBtn('Transformar em relevo');
    ClickBtn('Calcular percursos');
    Check((F.Project.Cam.ToolpathCount = N) and not Finish.Dirty, 'arquivo antigo reaproveita os percursos');
  finally
    DXF.Free;
  end;

  { operacao so no objeto selecionado, criada pelos controles }
  Fresh;
  F.Project.Drawing.Add(NewBox(20, 20));
  F.Project.Drawing.Add(NewBox(150, 20));
  F.DrawEditor.Selection.Clear;
  F.DrawEditor.Selection.Add(F.Project.Drawing.Shape(1));
  ClickBtn('Adicionar operacao');
  ClickBtn('Calcular percursos');
  Check((F.Project.Cam.ToolpathCount = 1) and not F.Project.Cam.Toolpaths[0].Dirty, 'operacao da selecao calculada');
  CutRangeX(F.Project.Cam.Toolpaths[0], X1, X2);
  Check((X1 > 140) and (X2 < 200), Format('so o objeto selecionado e cortado (%.1f..%.1f)', [X1, X2]));
  Check(HasLabel('Tempo estimado:') and not HasLabel('Tempo estimado: 0:00'), 'tempo conta tambem os desenhos');

  { texto em relevo sobre a foto, pelos controles }
  Fresh;
  F.ImportFile(ImgFN);
  Sh := F.Project.Drawing.Shape(0);
  S2 := TLAShape.Create(laserart_model.skText);
  S2.Text := 'I'; S2.FontName := 'Arial'; S2.Bold := True; S2.H := 10;
  RebuildTextShape(S2);
  S2.X := Sh.X + 3; S2.Y := Sh.Y + 5;
  F.Project.Drawing.Add(S2);
  ClickBtn('Transformar em relevo');
  W := F.HeightMap.DepthMm;
  F.DrawEditor.Selection.Clear;
  F.DrawEditor.Selection.Add(S2);
  ClickBtn('Adicionar ao relevo');
  Check((Length(F.Project.ReliefComps) = 1) and (Length(F.Project.ReliefComps[0].Paths) >= 1), 'texto entra como componente');
  ClickBtn('Calcular percursos');
  { a letra soma 2 mm em cima da foto: mesma celula, com e sem ela }
  X1 := MapAt(S2.X + S2.W / 2, S2.Y + 5) - MapAt(S2.X + S2.W + 3, S2.Y + 5);
  F.Project.SaveToFile(FN);
  F.DrawEditor.SelectShape(S2);
  F.DrawEditor.MoveSelection(6, 0);
  Check(Finish.Dirty, 'mover o texto deixa o relevo desatualizado');
  ClickBtn('Calcular percursos');
  X2 := MapAt(S2.X + S2.W / 2 - 6, S2.Y + 5) - MapAt(S2.X + S2.W + 3 - 6, S2.Y + 5);
  { antes: letra a esquerda; depois: fora da letra nos dois pontos, menos a borda }
  Check(X1 - X2 > 1.9, Format('letra soma 2 mm e acompanha o texto (%.2f; %.2f)', [X1, X2]));
  F.OpenFile(FN);
  Check((Length(F.Project.ReliefComps) = 1) and (F.Project.ReliefComps[0].Uid = F.Project.Drawing.Shape(1).Uid) and
    (F.Project.ReliefComps[0].Uid > 0), 'reabrir mantem o componente ligado ao texto');
  ClickBtn('Transformar em relevo');
  S2 := F.Project.Drawing.Shape(1);
  Check(Abs(MapAt(S2.X + S2.W / 2, S2.Y + 5) - MapAt(S2.X + S2.W + 3, S2.Y + 5) - X1) < 0.01, 'reabrir refaz o mesmo relevo');
  if W < 0 then Check(False, 'profundidade');

  { o exemplo que acompanha o programa abre com a imagem e calcula inteiro }
  F.OpenFile(ExtractFilePath(ParamStr(0)) + '..' + PathDelim + 'samples' + PathDelim + 'placa_brasao.rart');
  Check((F.Project.ReliefImage <> nil) and FileExists(F.Project.ReliefImage.ImageFile), 'exemplo acha a imagem ao lado dele');
  ClickBtn('Calcular percursos');
  Check(F.Project.Cam.ToolpathCount = 4, 'exemplo: relevo, gravacao e recorte');
  for N := 0 to F.Project.Cam.ToolpathCount - 1 do
    Check(not F.Project.Cam.Toolpaths[N].Dirty and (Length(F.Project.Cam.Toolpaths[N].Moves) > 10),
      'exemplo calculado: ' + F.Project.Cam.Toolpaths[N].Name);
  Check(F.Project.Cam.Toolpaths[3].Kind = tpProfile, 'exemplo: recorte por ultimo');
  Shot('exemplo_percursos');
  F.GoToStep(4);
  ClickBtn('Simular desgaste');
  Shot('exemplo_simulado');

  { DXF mantem as posicoes entre os tracos }
  Fresh;
  DXF := TStringList.Create;
  try
    DXF.Text := StringReplace('0,SECTION,2,ENTITIES,0,LINE,8,0,10,20,20,20,11,60,21,20,' +
      '0,LINE,8,0,10,100,20,80,11,140,21,80,0,ENDSEC,0,EOF', ',', LineEnding, [rfReplaceAll]);
    DXF.SaveToFile(Dir + 't.dxf');
  finally
    DXF.Free;
  end;
  F.ImportFile(Dir + 't.dxf');
  Check(F.Project.Drawing.Count = 2, 'DXF com dois tracos');
  if F.Project.Drawing.Count = 2 then
    Check((Abs(F.Project.Drawing.Shape(0).X - 20) < 0.01) and (Abs(F.Project.Drawing.Shape(1).X - 100) < 0.01)
      and (Abs(F.Project.Drawing.Shape(1).Y - 80) < 0.01), 'DXF mantem a posicao de cada traco');

  { cancelar no meio: responde logo, nada fica valido e a tela volta }
  Fresh;
  F.Project.Cam.Material.Width := 300; F.Project.Cam.Material.Height := 300;
  F.ImportFile(ImgFN);
  Sh := F.Project.Drawing.Shape(0);
  Sh.X := 0; Sh.Y := 0; Sh.W := 300; Sh.H := 300;
  ClickBtn('Transformar em relevo');
  Rough := F.Project.Cam.ToolpathById(F.Project.Relief.RoughId);
  Fin := Finish;
  K := TCanceller.Create;
  Tm := TTimer.Create(nil);
  try
    Tm.Interval := 300; Tm.OnTimer := @K.Tick; Tm.Enabled := True;
    T0 := GetTickCount64;
    ClickBtn('Calcular percursos');
    Tm.Enabled := False;
    Check(K.Ticks >= 1, 'a tela responde durante o calculo');
    Check(K.OthersOff, 'so o Cancelar fica ligado durante o calculo; ligado:' + K.StillOn);
    Check(GetTickCount64 - T0 < 2000, 'cancelar para logo (' + IntToStr(GetTickCount64 - T0) + ' ms)');
    Check(Rough.Dirty and Fin.Dirty, 'calculo cancelado nao deixa percurso valido');
    Check(FindBtn(F, 'Calcular percursos').Enabled and F.DrawEditor.Parent.Enabled and
      not FindBtn(F, 'Cancelar').Enabled, 'a tela volta depois de cancelar');
  finally
    Tm.Free;
    K.Free;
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
  TWatchdog.Create(False);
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

  SuiteSetLang(slPtBR, False);
  F := TRouterArtForm.Create(nil);
  try
    F.SetBounds(0, 0, 1280, 820);
    F.Show;
    Application.ProcessMessages;
    Check(F.ActiveControl = F.DrawEditor, 'foco comeca no desenho, nao no idioma');
    for I := 5 downto 0 do
    begin
      F.GoToStep(I);
      Application.ProcessMessages;
      Check((F.ActiveControl = nil) or not (F.ActiveControl.Parent is TSuiteHeader),
        'foco fora da lista de idiomas na etapa ' + IntToStr(I + 1));
    end;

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
    with F.ReliefImageView do
      Check((Left + Width <= Parent.ClientWidth) and (Width > 200), 'previa do relevo cabe no painel');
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
    { madeira e mais vermelha que azul; a vista inteira cabe no painel }
    with F.SimImage do
    begin
      Check(Red(ColorToRGB(Picture.Bitmap.Canvas.Pixels[20, 20])) >
        Blue(ColorToRGB(Picture.Bitmap.Canvas.Pixels[20, 20])), 'simulacao com cor de madeira');
      Check((Left >= 0) and (Top >= 0) and (Left + Width <= Parent.ClientWidth) and
        (Top + Height <= Parent.ClientHeight), 'simulacao cabe no painel');
    end;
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

    TestLanguageComplete;
    TestReliefState(IncludeTrailingPathDelimiter(TmpDir), ImgFN);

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
      Check(ErrO < 0.001, 'texto de 60 mm tem 60 mm de altura');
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
