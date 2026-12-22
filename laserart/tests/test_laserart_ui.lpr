program test_laserart_ui;

{ Tela do LaserArt: importar uma foto, trocar o filtro e ver o resultado.
  Com um parametro, grava imagens da tela nessa pasta. }

{$mode objfpc}{$H+}

uses
  Interfaces, Forms, Classes, SysUtils, Math, Controls, Graphics, StdCtrls, ComCtrls, Spin, LCLType,
  laserart_model, laserart_geom, laserart_output, laserart_stroke, laserart_editor, laserart_main;

var
  Fails, Checks: Integer;
  F: TLaserArtForm;

procedure Check(Cond: Boolean; const Msg: string);
begin
  Inc(Checks);
  if not Cond then
  begin
    Inc(Fails);
    Writeln('  FALHA: ', Msg);
  end;
end;

function FindCombo(P: TWinControl; const Item: string): TComboBox;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to P.ControlCount - 1 do
  begin
    if (P.Controls[I] is TComboBox) and (TComboBox(P.Controls[I]).Items.IndexOf(Item) >= 0) then
      Exit(TComboBox(P.Controls[I]));
    if P.Controls[I] is TWinControl then Result := FindCombo(TWinControl(P.Controls[I]), Item);
    if Result <> nil then Exit;
  end;
end;

function FindComboPrefix(P: TWinControl; const Prefix: string): TComboBox;
var
  I, J: Integer;
begin
  Result := nil;
  for I := 0 to P.ControlCount - 1 do
  begin
    if P.Controls[I] is TComboBox then
      for J := 0 to TComboBox(P.Controls[I]).Items.Count - 1 do
        if Copy(TComboBox(P.Controls[I]).Items[J], 1, Length(Prefix)) = Prefix then
          Exit(TComboBox(P.Controls[I]));
    if P.Controls[I] is TWinControl then Result := FindComboPrefix(TWinControl(P.Controls[I]), Prefix);
    if Result <> nil then Exit;
  end;
end;

function FindCaption(P: TWinControl; const Text: string): TControl;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to P.ControlCount - 1 do
  begin
    if P.Controls[I].Caption = Text then Exit(P.Controls[I]);
    if P.Controls[I] is TWinControl then Result := FindCaption(TWinControl(P.Controls[I]), Text);
    if Result <> nil then Exit;
  end;
end;

function FindEditor(P: TWinControl): TLAEditor;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to P.ControlCount - 1 do
  begin
    if P.Controls[I] is TLAEditor then Exit(TLAEditor(P.Controls[I]));
    if P.Controls[I] is TWinControl then Result := FindEditor(TWinControl(P.Controls[I]));
    if Result <> nil then Exit;
  end;
end;

{ quantas linhas do preenchimento da camada 0 cobrem o ponto X, perto de Y }
function FillHits(D: TLADocument; X, Y: Double): Integer;
var J: TLAJob; I: Integer; A, B: TLAMove;
begin
  Result := 0;
  J := BuildJob(D);
  try
    Check(J.Ok, 'preenchimento do traco sem erros');
    for I := 1 to J.Count - 1 do
    begin
      A := J.Move(I - 1); B := J.Move(I);
      if (B.Kind = mkCut) and (Abs(B.Y + J.OffsetY - Y) < 0.5) and
        (Min(A.X, B.X) + J.OffsetX < X) and (Max(A.X, B.X) + J.OffsetX > X) then Inc(Result);
    end;
  finally
    J.Free;
  end;
end;

procedure TestStrokes;
var Host: TForm; E: TLAEditor; D: TLADocument; S: TLAShape; P: TLAPaths;
  procedure Pen(const XY: array of Double);
  var K: Integer;
  begin
    E.BeginPenStroke(LAPoint(XY[0], XY[1]), 1);
    for K := 1 to Length(XY) div 2 - 1 do E.AddPenPoint(LAPoint(XY[2 * K], XY[2 * K + 1]), 1);
    E.EndPenStroke;
  end;
begin
  Host := TForm.CreateNew(nil);
  D := TLADocument.Create;
  try
    Host.SetBounds(0, 0, 600, 500);
    E := TLAEditor.Create(Host); E.Parent := Host; E.Align := alClient; E.Document := D;
    D.Layers[0].Mode := lmFill; D.Layers[0].Speed := 1000; D.Layers[0].PowerMax := 50;
    D.Layers[0].Interval := 0.2;
    E.Tool := ltPen; E.PenWidth := 4; E.PenSensitivity := False;
    Pen([30, 50, 70, 50, 70, 70, 50, 70, 50, 30]);
    Check(FillHits(D, 40, 50.1) >= 4, 'risco da caneta preenchido');
    Check(FillHits(D, 50, 50.1) >= 4, 'risco que cruza a si mesmo grava o cruzamento');
    D.Clear; E.DocumentReplaced;
    D.Layers[0].Mode := lmFill; D.Layers[0].Speed := 1000; D.Layers[0].PowerMax := 50;
    D.Layers[0].Interval := 0.2;
    E.Tool := ltPen;
    Pen([30, 50, 70, 50]); Pen([50, 30, 50, 70]);
    Check(D.Count = 2, 'dois riscos');
    Check(FillHits(D, 50, 50.1) >= 4, 'dois riscos que se cruzam gravam o cruzamento');
    { contorno }
    S := TLAShape.Create(skRect);
    try
      S.X := 50; S.Y := 50; S.W := 200; S.H := 200; S.StrokeWidth := 20;
      P := StrokeRegion(S);
      Check(PointInPaths(P, 41, 100) and PointInPaths(P, 59, 100) and not PointInPaths(P, 61, 100) and
        not PointInPaths(P, 39, 100), 'contorno de 20 mm: 10 mm para cada lado');
      P := ShapeStrokePaths(S, 0.1);
      Check(20 / (Length(P) - 1) <= 0.1 + 1e-9, 'contorno largo sem vaos entre passadas');
      S.W := 4; S.H := 4; S.StrokeWidth := 6;
      Check(PointInPaths(StrokeRegion(S), 52, 52), 'contorno maior que a forma fecha o centro');
      S.Kind := skImage;
      Check(not HasStroke(S), 'imagem nao tem contorno');
    finally
      S.Free;
    end;
  finally
    E.Document := nil;
    Host.Free;
    D.Free;
  end;
end;

procedure Shot(const Name: string);
var
  B: TBitmap;
  P: TPortableNetworkGraphic;
begin
  if ParamCount = 0 then Exit;
  B := TBitmap.Create;
  P := TPortableNetworkGraphic.Create;
  try
    B.SetSize(F.ClientWidth, F.ClientHeight);
    F.PaintTo(B.Canvas, 0, 0);
    P.Assign(B);
    P.SaveToFile(IncludeTrailingPathDelimiter(ParamStr(1)) + Name + '.png');
  finally
    P.Free;
    B.Free;
  end;
end;

var
  FN: string;
  B: TBitmap;
  X, Y, I, V: Integer;
  R: Double;
  Cb, CbLayer: TComboBox;
  Panel, Page: TWinControl;
  Size: TFloatSpinEdit;
  D: TLADither;
  Btn: TControl;
  Ed: TLAEditor;
  Sh1, Sh2, PenSh: TLAShape;
  InitLayer: Integer;
  EdStroke: TFloatSpinEdit;
  Rib: TLAPaths;
  Job: TLAJob;
  Doc2: TLADocument;
  J: Integer;
begin
  Application.Initialize;
  TestStrokes;
  FN := GetTempDir + 'laserart_ui_foto.bmp';
  B := TBitmap.Create;
  try
    { esfera com sombra: luz, meio-tom e contorno na mesma imagem }
    B.SetSize(400, 300);
    for Y := 0 to 299 do
      for X := 0 to 399 do
      begin
        R := Hypot(X - 200, Y - 150);
        if R < 120 then V := Round(EnsureRange(250 - Hypot(X - 155, Y - 105) * 1.35, 10, 255))
        else V := 245;
        B.Canvas.Pixels[X, Y] := RGBToColor(V, V, V);
      end;
    B.SaveToFile(FN);
  finally
    B.Free;
  end;
  F := TLaserArtForm.Create(nil);
  try
    F.SetBounds(0, 0, 1280, 900);
    F.Show;
    Application.ProcessMessages;
    F.ImportFile(FN);
    Application.ProcessMessages;
    Cb := FindCombo(F, DitherName(ldStucki));
    Check(Cb <> nil, 'lista de filtros na tela');
    if Cb <> nil then
    begin
      Panel := Cb.Parent;
      Check(Panel.Visible, 'painel da imagem aparece ao importar');
      Page := Panel.Parent;
      while (Page <> nil) and not (Page is TTabSheet) do Page := Page.Parent;
      Check((Page <> nil) and (TTabSheet(Page).PageControl.ActivePage = Page), 'a aba do filtro abre ao importar');
      Check((Panel.Parent is TScrollBox) and Panel.Parent.HandleAllocated, 'aba com rolagem');
      Check(Cb.Items.Count = Ord(High(TLADither)) + 1, 'todos os filtros na lista');
      Check(Cb.Text = DitherName(ldFloyd), 'a lista mostra o filtro da imagem');
      Size := nil;
      for I := 0 to Panel.ControlCount - 1 do
      begin
        Check((Panel.Controls[I].Top + Panel.Controls[I].Height <= Panel.ClientHeight) and
          (Panel.Controls[I].Left + Panel.Controls[I].Width <= Panel.ClientWidth),
          'cabe no painel: ' + Panel.Controls[I].Caption);
        if (Size = nil) and (Panel.Controls[I] is TFloatSpinEdit) then Size := TFloatSpinEdit(Panel.Controls[I]);
      end;
      for I := 0 to Cb.Items.Count - 1 do
      begin
        D := LA_DITHER_ORDER[I];
        Cb.ItemIndex := I;
        Cb.OnChange(Cb);
        Application.ProcessMessages;
        Check(FindCaption(Panel, DitherHint(D)) <> nil, 'explica o filtro ' + DitherName(D));
        Check(Size.Enabled = (D in LA_CELL_DITHERS), 'tamanho so quando vale: ' + DitherName(D));
        Shot(Format('filtro_%d', [I]));
      end;
      Btn := FindCaption(Panel, 'Salvar imagem com filtro...');
      Check((Btn <> nil) and Assigned(TButton(Btn).OnClick), 'botao de salvar a imagem');
    end;
    { trocar a camada do objeto pela aba Objeto }
    Ed := FindEditor(F);
    CbLayer := FindComboPrefix(F, 'C00 - ');
    Check((Ed <> nil) and (CbLayer <> nil), 'lista de camadas na aba Objeto');
    if (Ed <> nil) and (CbLayer <> nil) then
    begin
      InitLayer := TLAShape(Ed.Selection[0]).Layer;
      Check(CbLayer.Parent.Visible, 'painel da camada visivel com objeto selecionado');
      Check(CbLayer.Items.Count = LA_LAYER_COUNT, 'todas as 30 camadas disponiveis na lista');
      Check(CbLayer.ItemIndex = InitLayer, 'camada inicial do objeto selecionada');
      CbLayer.ItemIndex := 2;
      CbLayer.OnChange(CbLayer);
      Application.ProcessMessages;
      Check((Ed.Selection.Count = 1) and (TLAShape(Ed.Selection[0]).Layer = 2),
        'objeto muda para a camada escolhida na aba Objeto');
      Check(Ed.Document.LayerUsed(2), 'nova camada entra em uso no documento');
      Check(Ed.CurrentLayer = 2, 'camada atual acompanha a escolha');
      { selecao multipla em camadas diferentes }
      Sh1 := TLAShape(Ed.Selection[0]);
      Sh2 := TLAShape.Create(skRect);
      Sh2.X := 10; Sh2.Y := 10; Sh2.W := 20; Sh2.H := 20; Sh2.Layer := 5;
      Ed.Document.Add(Sh2);
      Ed.SelectShape(Sh2, True);
      Application.ProcessMessages;
      Check(CbLayer.Parent.Visible, 'painel da camada visivel com selecao multipla');
      Check(CbLayer.ItemIndex = -1, 'camada mista fica sem item selecionado');
      CbLayer.ItemIndex := 4;
      CbLayer.OnChange(CbLayer);
      Application.ProcessMessages;
      Check((Sh1.Layer = 4) and (Sh2.Layer = 4), 'selecao multipla muda todos os objetos para a camada escolhida');
      { sem selecao: esconde painel de camada }
      Ed.ClearSelection;
      Application.ProcessMessages;
      Check(not CbLayer.Parent.Visible, 'painel da camada oculto sem selecao');

      { espessura do contorno em figura geometrica }
      Ed.SelectShape(Sh2);
      Application.ProcessMessages;
      EdStroke := nil;
      for J := 0 to F.ComponentCount - 1 do
        if (F.Components[J] is TFloatSpinEdit) and
           (Pos('contorno com espessura', TFloatSpinEdit(F.Components[J]).Hint) > 0) then
          EdStroke := TFloatSpinEdit(F.Components[J]);
      Check(EdStroke <> nil, 'campo de espessura do contorno na aba Objeto');
      if EdStroke <> nil then
      begin
        EdStroke.Value := 2.0;
        EdStroke.OnChange(EdStroke);
        Application.ProcessMessages;
        Check(Abs(Sh2.StrokeWidth - 2.0) < 1e-6, 'retangulo recebe espessura de contorno 2 mm');
        Rib := ShapeStrokePaths(Sh2, 0);
        Check(Length(Rib) = 2, 'contorno fechado espesso gera anel externo e interno');
        Rib := ShapeStrokePaths(Sh2, 0.5);
        Check(Length(Rib) >= 4, 'contorno espesso em modo Linha gera multiplas passadas');
      end;

      { L2: opcoes da caneta disponiveis antes do primeiro risco (sem selecao) }
      Ed.Tool := ltPen;
      Ed.SelectShape(Sh2);
      Ed.ClearSelection;
      Application.ProcessMessages;
      Check(EdStroke.Parent.Visible and EdStroke.Enabled,
        'L2: espessura visivel e habilitada com Caneta ativa e sem selecao');
      EdStroke.Value := 2.4;
      EdStroke.OnChange(EdStroke);
      Application.ProcessMessages;
      Check(Abs(Ed.PenWidth - 2.4) < 1e-6, 'L2: alterar espessura sem selecao atualiza PenWidth');
      Ed.PenSensitivity := True;
      Ed.BeginPenStroke(LAPoint(20, 20), 0.1);
      Ed.AddPenPoint(LAPoint(35, 25), 0.9);
      Ed.AddPenPoint(LAPoint(50, 20), 0.2);
      Ed.EndPenStroke;
      Application.ProcessMessages;
      Check((Ed.Selection.Count = 1) and (TLAShape(Ed.Selection[0]).Kind = skPen),
        'caneta cria objeto skPen ao finalizar traco');
      Check((Ed.Selection.Count = 1) and (Abs(TLAShape(Ed.Selection[0]).StrokeWidth - 2.4) < 1e-6),
        'L2: objeto criado pela caneta herda espessura escolhida antes do risco');
      if (Ed.Selection.Count = 1) and (TLAShape(Ed.Selection[0]).Kind = skPen) then
      begin
        PenSh := TLAShape(Ed.Selection[0]);
        Check((Length(PenSh.LocalWidths) = 1) and (Length(PenSh.LocalWidths[0]) = 3),
          'caneta guarda espessura por ponto');
        Check((PenSh.LocalWidths[0][1] > PenSh.LocalWidths[0][0]) and
              (PenSh.LocalWidths[0][1] > PenSh.LocalWidths[0][2]),
          'sensibilidade ajusta espessura conforme pressao');
        Rib := ShapeStrokePaths(PenSh, 0);
        Check((Length(Rib) = 1) and Rib[0].Closed, 'traco da caneta expande em fita fechada');
        Shot('caneta');
        { serializacao JSON preserva espessura e larguras da caneta }
        Doc2 := TLADocument.Create;
        try
          Doc2.FromJSON(Ed.Document.ToJSON);
          Check((Doc2.Count = Ed.Document.Count) and
                (Doc2.Shape(Doc2.Count - 1).Kind = skPen) and
                (Length(Doc2.Shape(Doc2.Count - 1).LocalWidths) = 1) and
                (Abs(Doc2.Shape(Doc2.Count - 1).LocalWidths[0][1] - PenSh.LocalWidths[0][1]) < 1e-4),
            'JSON preserva espessuras da caneta');
        finally
          Doc2.Free;
        end;
        { geracao de trabalho para caneta e contorno espesso }
        Ed.Document.Layers[4].Mode := lmLine;
        Ed.Document.Layers[4].Speed := 1000;
        Ed.Document.Layers[4].PowerMax := 50;
        Ed.Document.Layers[4].Interval := 0.2;
        Job := BuildJob(Ed.Document);
        try
          Check(Job.Ok and (Job.Count > 0), 'BuildJob gera percurso para contorno espesso e caneta');
        finally
          Job.Free;
        end;
      end;
    end;
  finally
    F.Free;
    DeleteFile(FN);
  end;
  if Fails = 0 then
    Writeln(Format('LaserArt UI: OK (%d verificacoes)', [Checks]))
  else
  begin
    Writeln(Format('LaserArt UI: %d FALHA(S) em %d verificacoes', [Fails, Checks]));
    Halt(1);
  end;
end.
