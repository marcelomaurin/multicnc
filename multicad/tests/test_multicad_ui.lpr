program test_multicad_ui;

{ MultiCAD - teste da interface (fase 3D). Monta uma peca pela API,
  abre na janela principal, percorre estilos, vistas, edicao de esboco e
  PropertyManager, e grava capturas PNG da janela.
  Uso: test_multicad_ui [pasta_das_capturas [exemplo.mcad]] }

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Forms, Controls, Graphics, SysUtils, ComCtrls, multicad_types, multicad_document, multicad_feature,
  multicad_sketchtools, multicad_materialdlg, multicad_hole, multicad_pattern, multicad_blend,
  multicad_sketch, multicad_extrude, multicad_rebuild, multicad_camera,
  multicad_softrender, multicad_view3d, multicad_main,
  multicad_sheet, multicad_sheetview, multicad_drawing, multicad_i18n;

var
  Passed, Failed: Integer;
  OutDir: string;

procedure Check(Cond: Boolean; const What: string);
begin
  if Cond then
    Inc(Passed)
  else
  begin
    Inc(Failed);
    Writeln('FALHA: ', What);
  end;
end;

procedure Pump;
var
  I: Integer;
begin
  for I := 1 to 20 do
  begin
    Application.ProcessMessages;
    Sleep(10);
  end;
end;

procedure Shot(F: TForm; const AName: string);
var
  B: TBitmap;
  P: TPortableNetworkGraphic;
begin
  if OutDir = '' then
    Exit;
  Pump;
  B := F.GetFormImage;
  P := TPortableNetworkGraphic.Create;
  try
    P.Assign(B);
    P.SaveToFile(IncludeTrailingPathDelimiter(OutDir) + AName + '.png');
  finally
    P.Free;
    B.Free;
  end;
end;

function MakePart(const AFile: string): Boolean;
var
  D: TCadDocument;
  S1, S2, S3: TCadSketch;
  L: Integer;
  X: TCadExtrude;
  Err: string;
begin
  D := TCadDocument.Create;
  try
    D.NewPart;
    D.Name := 'Suporte';
    S1 := D.AddSketch('plane:2');
    L := S1.AddRectangle(-40, -25, 40, 25);
    S1.AddDimension(ckHorizontalDistance, L, 0, 0, 0, 80);
    S1.AddDimension(ckVerticalDistance, L + 1, 0, 0, 0, 50);
    D.AddExtrude(S1.Id, 10);
    S2 := D.AddSketch('face:' + D.Feature(D.Count - 1).Name + '/fim');
    S2.AddCircle(0, 0, 12);
    D.AddExtrude(S2.Id, 15);
    S3 := D.AddSketch('plane:2');
    S3.AddCircle(0, 0, 6);
    S3.AddCircle(-28, 0, 3);
    S3.AddCircle(28, 0, 3);
    X := D.AddExtrude(S3.Id, 10, True);
    X.Dir1.EndCond := ecThroughAll;
    X.Dir1.Reverse := True;
    Result := D.SaveToFile(AFile, Err);
    if not Result then
      Writeln('erro ao salvar: ', Err);
  finally
    D.Free;
  end;
end;

var
  F: TMainForm;
  S: TCadSketch;
  Ses: TCadSketchSession;
  Dlg: TForm;
  Hole: TCadHole;
  Circ: TCadCircularPattern;
  N0: Integer;
  EdRef: string;
  V0: Double;
  Fn: string;
  St: TCadDisplayStyle;
  I, Errs: Integer;
  Sh: TCadSheet;
  V: TCadSheetView;
  VB: TCadViewBounds;
  Sec: TCadSheetSection;
  OrigX, OrigY, Sx0, Sy0: Double;
  PX0, PY0, KIdx, DimBefore, DimIdx: Integer;
  DimL: TCadDrawLine; DimExpected:Double;
  L: TCadLang;
const
  DRAW_KEYS: array[0..28] of string = (
    'VISTAS', 'Nenhuma vista selecionada', 'Escala da vista', 'Folha', 'Estilo',
    'Linhas', 'Mostrar linhas ocultas', 'Inverter setas do corte',
    'Mover linha do corte...', 'Remover vista',
    'Erro na peça (%s): mantendo última folha válida.',
    'Esta peça importada não é fechada; o corte pode sair incompleto.',
    'Não cabe em %s na escala %s.', 'Usar', 'Escala %s fora da lista da norma.',
    'face perdida', 'alinhada', 'Corte', 'Detalhe', 'Sem hachura',
    'Remover corte', 'Remover detalhe', 'Mover linha do corte',
    'Deslocamento perpendicular (mm):', 'A linha não passa pela peça.',
    'Adicionar vista', 'Tamanho e escala', 'Carimbo', 'Voltar à peça'
  );
begin
  Passed := 0;
  Failed := 0;
  OutDir := '';
  if ParamCount >= 1 then
  begin
    OutDir := ParamStr(1);
    ForceDirectories(OutDir);
  end;
  Fn := GetTempDir + 'multicad_ui_teste.mcad';
  if ParamCount >= 2 then
    Fn := ParamStr(2);   { grava o exemplo neste caminho e mantem o arquivo }
  Check(MakePart(Fn), 'peca de exemplo gravada');
  RequireDerivedFormResource := False;
  Application.Initialize;
  F := TMainForm.Create(Application);
  try
    F.Show;
    Pump;
    Check(F.OpenFile(Fn), 'abrir .mcad');
    Pump;
    Errs := 0;
    for I := 0 to F.Document.Count - 1 do
      if F.Document.Feature(I).State = fsError then
      begin
        Inc(Errs);
        Writeln('  erro: ', F.Document.Feature(I).Name, ': ', F.Document.Feature(I).Message);
      end;
    Check(Errs = 0, 'reconstrucao sem erros');
    EdRef := F.Document.ToJSON;
    Check(Pos('TCadExtrude', F.BuildAIDiagnostic) > 0, 'diagnostico lista operacoes');
    Check(Pos('deps=[', F.BuildAIDiagnostic) > 0, 'diagnostico lista dependencias');
    Check(F.Document.ToJSON = EdRef, 'diagnostico nao modifica documento');
    Check(F.Rebuilder.BodyCount = 1, 'um corpo');
    Check(F.FeatureTree.Items.Count >= 8, 'arvore preenchida');
    Check(F.View3D.Raster.CountId(0) < F.View3D.Raster.Width * F.View3D.Raster.Height,
      'a peca aparece na vista');
    Writeln('vista: ', F.View3D.ClientWidth, 'x', F.View3D.ClientHeight, ' camera ', F.View3D.Camera.Width, 'x', F.View3D.Camera.Height, ' escala ', F.View3D.Camera.Scale:0:3);
    Shot(F, '01_isometrica');
    for St := Low(TCadDisplayStyle) to High(TCadDisplayStyle) do
    begin
      F.View3D.Style := St;
      Pump;
      Shot(F, '02_estilo_' + IntToStr(Ord(St)));
    end;
    F.View3D.Style := dsShadedEdges;
    { materiais com aparencia }
    F.ApplyMaterial('PLA', $2A64C8);
    Pump;
    Check(Pos('PLA', F.FeatureTree.Items[1].Text) > 0, 'arvore mostra o material PLA');
    Shot(F, '07_pla_azul');
    Dlg := CadMaterialDialog(F, 'PLA', $2A64C8);
    Dlg.Show;
    Pump;
    Shot(Dlg, '07b_dialogo_material');
    Dlg.Free;
    F.ApplyMaterial('Madeira (pinus)', -1);
    Pump;
    Shot(F, '08_madeira');
    F.ApplyMaterial('Alumínio 6061-T6', -1);
    Pump;
    Shot(F, '09_aluminio');
    { furo roscado e padrao circular na placa, desfazer e refazer }
    S := F.Document.AddSketch('face:' + F.Document.Feature(5).Name + '/fim');
    S.AddPoint(20, 10);
    Hole := TCadHole.Create;
    Hole.SketchId := S.Id;
    Hole.HoleType := htTapped;
    Hole.Size := 'M5';
    F.Document.AddFeature(Hole);
    Circ := TCadCircularPattern.Create;
    Circ.Seeds := [Hole.Id];
    Circ.AxisRef := 'y';
    Circ.Count := 4;
    F.Document.AddFeature(Circ);
    F.RefreshModel;
    F.MarkModified;
    Pump;
    Errs := 0;
    for I := 0 to F.Document.Count - 1 do
      if F.Document.Feature(I).State = fsError then
      begin
        Inc(Errs);
        Writeln('  erro: ', F.Document.Feature(I).Name, ': ', F.Document.Feature(I).Message);
      end;
    Check(Errs = 0, 'furo M5 e padrao circular sem erro');
    Check(Length(F.Rebuilder.ThreadMarks) = 1, 'rosca cosmetica do furo');
    Shot(F, '10_furos_padrao');
    N0 := F.Document.Count;
    F.DoUndo;
    Pump;
    Check(F.Document.Count = N0 - 3, Format('desfazer tira o furo e o padrao (%d -> %d)', [N0, F.Document.Count]));
    F.DoRedo;
    Pump;
    Check(F.Document.Count = N0, 'refazer devolve');
    { filete 3D: aresta escolhida com o mouse, previa e OK }
    F.View3D.SetView(svIso);
    Pump;
    EdRef := '';
    for I := 0 to 400 do
    begin
      EdRef := F.View3D.RefAt(F.View3D.ClientWidth div 2 + (I mod 20) * 12 - 120,
        F.View3D.ClientHeight div 2 + (I div 20) * 12 - 120);
      if Pos('edge:', EdRef) = 1 then
        Break;
    end;
    Check(Pos('edge:', EdRef) = 1, 'aresta escolhida perto da borda da face: ' + EdRef);
    V0 := F.Rebuilder.TotalVolume;
    F.View3D.Selected.Clear;
    F.View3D.Selected.Add(EdRef);
    F.StartBlend(0);
    Pump;
    Check(F.PropManager.Visible and (F.PropManager.Feature is TCadFillet3D), 'PropertyManager do filete');
    Check(Length(F.PropManager.ItemRefs) = 1, 'aresta selecionada entrou na lista');
    TCadFillet3D(F.PropManager.Feature).Radius := 2;
    F.PreviewChanged;
    Pump;
    Shot(F, '11_filete_previa');
    F.AcceptEdit;
    Pump;
    Check(not F.PropManager.Visible, 'filete aceito');
    Check(F.Rebuilder.TotalVolume < V0 - 1, Format('filete tira material (%.1f -> %.1f)', [V0, F.Rebuilder.TotalVolume]));
    Shot(F, '12_filete');
    F.View3D.SetView(svFront);
    Pump;
    Shot(F, '03_frontal');
    F.View3D.SetView(svIso);
    F.View3D.SetSection(True, StdFrame(spFrontal));
    Pump;
    Shot(F, '04_secao');
    F.View3D.SetSection(False, StdFrame(spFrontal));
    { esboco da base: cotas em mm, filete e chanfro, grade }
    F.EditSketchById(F.Document.Feature(4).Id);
    Pump;
    Check(Assigned(F.SketchEditor), 'editando o esboco da base');
    if Assigned(F.SketchEditor) then
    begin
      S := F.SketchEditor.Sketch;
      Ses := F.SketchEditor.Session;
      Ses.AddSmartDimension(PickItem(S.Entity(0).Id, 0), PickItem(0, 0), False, '');
      Check(Ses.FilletCorner(V2(-40, -25), 6), 'filete R6 no canto ' + Ses.LastMessage);
      Check(Ses.ChamferCorner(V2(40, 25), 5, 5), 'chanfro 5 x 5 no canto ' + Ses.LastMessage);
      { linha de apoio selecionada: painel mostra "Linha de apoio" }
      Ses.Tool := tkLine;
      Ses.ConstructionMode := True;
      Ses.Click(V2(-40, 0));
      Ses.Click(V2(40, 0));
      Ses.Cancel;
      Ses.ConstructionMode := False;
      Ses.Tool := tkSelect;
      Ses.Click(V2(10, 0));
      Check(Ses.SelectionConstructionState = 2, 'linha de apoio desenhada e selecionada');
      F.SketchEditor.View3DChanged;
      F.SketchEditor.SetGrid(True, True);
      F.View3D.Invalidate;
      Pump;
      Shot(F, '05a_esboco_cotas_filete');
      F.ExitSketchMode;
      Pump;
      { regressao: ao sair do esboco ele deve permanecer como selecao da
        proxima operacao (ressalto/corte), sem exigir clicar no contorno. }
      Check(F.View3D.Selected.IndexOf('sketch:' + IntToStr(S.Id)) >= 0,
        'ultimo esboco fica selecionado para a proxima operacao');
      Errs := 0;
      for I := 0 to F.Document.Count - 1 do
        if F.Document.Feature(I).State = fsError then
        begin
          Inc(Errs);
          Writeln('  erro: ', F.Document.Feature(I).Name, ': ', F.Document.Feature(I).Message);
        end;
      Check(Errs = 0, 'peca reconstruida com filete e chanfro na base');
      Shot(F, '05b_peca_filete_chanfro');
    end;
    { editar esboco do furo }
    F.EditSketchById(F.Document.Feature(F.Document.Count - 2).Id);
    Pump;
    Shot(F, '05_esboco');
    F.ExitSketchMode;
    Pump;
    { PropertyManager do corte }
    F.EditFeatureById(F.Document.Feature(F.Document.Count - 1).Id);
    Pump;
    Shot(F, '06_propertymanager');
    F.CancelEdit;
    Pump;
    Check(F.Rebuilder.BodyCount = 1, 'cancelar mantem a peca');

    { Desenho 2D na janela: arraste com um Ctrl+Z, corte vazio, corte selecionado/movido e traduções }
    F.OpenDrawingMode;
    Pump;
    Check((F.Document.SheetCount = 1) and (F.Drawing <> nil) and (F.Document.Sheet(0).ViewCount >= 1),
      'modo desenho 2D aberto na janela');
    if (F.Document.SheetCount = 1) and (F.Drawing <> nil) and (F.Document.Sheet(0).ViewCount >= 1) then
    begin
      Sh := F.Document.Sheet(0);
      V := Sh.View(0);
      { CAD3: executa o gesto real em uma aresta visivel da vista.
        A dimensao nominal decorre da escala, nao do tamanho da folha. }
      DimIdx:=-1; DimExpected:=0;
      for KIdx:=0 to High(F.Drawing.Lines) do begin
        DimL:=F.Drawing.Lines[KIdx];
        if (DimL.ViewId=V.Id) and (DimL.Layer='VISIVEL') and
           (Abs(DimL.Y2-DimL.Y1)<0.001) and
           (Abs(DimL.X2-DimL.X1)>DimExpected) then begin
          DimIdx:=KIdx; DimExpected:=Abs(DimL.X2-DimL.X1);
        end;
      end;
      Check(DimIdx>=0,'CAD3: aresta horizontal real para cota');
      if DimIdx>=0 then begin
        DimL:=F.Drawing.Lines[DimIdx]; DimBefore:=Sh.DimCount;
        DimExpected:=DimExpected/Sh.EffectiveViewScale(V);
        F.SheetCanvas.BeginDimTool;
        F.SheetCanvas.SheetToScreen(DimL.X1,DimL.Y1,PX0,PY0);
        F.SheetCanvas.TestMouseDown(mbLeft,PX0,PY0);
        F.SheetCanvas.SheetToScreen(DimL.X2,DimL.Y2,PX0,PY0);
        F.SheetCanvas.TestMouseDown(mbLeft,PX0,PY0);
        Check(F.SheetCanvas.ToolMode=stmDimOffset,'CAD3: dois pontos capturados');
        F.SheetCanvas.SheetToScreen((DimL.X1+DimL.X2)/2,DimL.Y1+12,PX0,PY0);
        F.SheetCanvas.TestMouseDown(mbLeft,PX0,PY0); Pump;
        Check((Sh.DimCount=DimBefore+1) and
          (Abs(Sh.Dim(Sh.DimCount-1).Value-DimExpected)<0.001),
          'CAD3: cota medida em mm de peca, nao mm da folha');
        Shot(F,'07a_cota_cad3');
        if Sh.DimCount=DimBefore+1 then begin F.DoUndo; Pump; end;
        Sh:=F.Document.Sheet(0); V:=Sh.View(0);
        Check(Sh.DimCount=DimBefore,'CAD3: desfazer remove apenas nova cota');
      end;
      OrigX := V.X;
      OrigY := V.Y;
      if F.Drawing.FindViewBounds(V.Id, VB) then
      begin
        F.SheetCanvas.SheetToScreen(VB.CenterX, VB.CenterY, PX0, PY0);
        F.SheetCanvas.TestMouseDown(mbLeft, PX0, PY0);
        for KIdx := 1 to 5 do
          F.SheetCanvas.TestMouseMove(PX0 + KIdx * 6, PY0 + KIdx * 4);
        F.SheetCanvas.TestMouseUp(mbLeft, PX0 + 30, PY0 + 20);
        Pump;
        Check((Abs(V.X - OrigX) > 1.0) or (Abs(V.Y - OrigY) > 1.0),
          'arrastar vista na janela move a vista');
        F.DoUndo;
        Pump;
        V := F.Document.Sheet(0).View(0);
        Check((Abs(V.X - OrigX) < 0.1) and (Abs(V.Y - OrigY) < 0.1),
          'um unico Ctrl+Z desfaz todo o arraste da vista');
      end;

      { corte vazio nao cria }
      F.TestSectionCreate(V.Id, -100, -100, -90, -90, 200, 100);
      Pump;
      Check(F.Document.Sheet(0).SectionCount = 0, 'corte fora da peca nao cria');

      { corte criado e selecionado e movido }
      if F.Drawing.FindViewBounds(V.Id, VB) then
      begin
        F.TestSectionCreate(V.Id, VB.MinX, VB.CenterY, VB.MaxX, VB.CenterY, 220, 140);
        Pump;
        Check(F.Document.Sheet(0).SectionCount = 1, 'corte valido criado na janela');
        if F.Document.Sheet(0).SectionCount = 1 then
        begin
          Sec := F.Document.Sheet(0).Section(0);
          Check(F.SheetCanvas.SelectedViewId = Sec.Id, 'corte criado fica selecionado');
          Sx0 := Sec.TargetX;
          Sy0 := Sec.TargetY;
          F.SheetCanvas.SheetToScreen(Sx0, Sy0, PX0, PY0);
          F.SheetCanvas.TestMouseDown(mbLeft, PX0, PY0);
          F.SheetCanvas.TestMouseMove(PX0 + 18, PY0 - 12);
          F.SheetCanvas.TestMouseUp(mbLeft, PX0 + 18, PY0 - 12);
          Pump;
          Check((Abs(Sec.TargetX - Sx0) > 1.0) or (Abs(Sec.TargetY - Sy0) > 1.0),
            'corte selecionado pode ser arrastado na janela');
        end;
      end;

      { previa do corte em stmSectionPlace }
      if F.Drawing.FindViewBounds(V.Id, VB) then
      begin
        F.SheetCanvas.BeginSectionTool;
        F.SheetCanvas.SheetToScreen(VB.MinX, VB.CenterY, PX0, PY0);
        F.SheetCanvas.TestMouseDown(mbLeft, PX0, PY0);
        F.SheetCanvas.SheetToScreen(VB.MaxX, VB.CenterY, PX0, PY0);
        F.SheetCanvas.TestMouseDown(mbLeft, PX0, PY0);
        Check(F.SheetCanvas.ToolMode = stmSectionPlace, 'ferramenta entra em stmSectionPlace');
        F.SheetCanvas.TestMouseMove(PX0 + 25, PY0 + 15);
        Check(F.SheetCanvas.ToolMode = stmSectionPlace, 'stmSectionPlace acompanha o mouse');
        F.SheetCanvas.CancelPlaceView;
      end;

      for L := Low(TCadLang) to High(TCadLang) do
        for KIdx := 0 to High(DRAW_KEYS) do
          Check(CadHasTranslation(DRAW_KEYS[KIdx], L),
            Format('traducao %s em %s', [DRAW_KEYS[KIdx], CAD_LANG_CODES[L]]));
    end;
    F.CloseDrawingMode;
    Pump;

    F.Document.Modified := False;
  finally
    F.Close;
    Application.ProcessMessages;
  end;
  if ParamCount < 2 then
    DeleteFile(Fn);
  Writeln(Format('MultiCAD UI: %d checks, %d falhas', [Passed + Failed, Failed]));
  if Failed > 0 then
    Halt(1);
  Writeln('MultiCAD UI: OK');
end.
