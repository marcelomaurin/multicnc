program test_makepcb_ui;

{ Teste da interface do MakePCB: monta o exemplo do 555, roteia, roda o
  DRC e passa por todas as etapas e vistas. Com --shots <pasta> salva
  capturas de tela (usa o "import" do ImageMagick, so no Linux/X11). }

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Classes, SysUtils, Forms, Process, makepcb_main, makepcb_render,
  makepcb_route, makepcb_model, makepcb_select, makepcb_library, makepcb_fpeditor, makepcb_schematic, makepcb_print,
  multisuite_types, makepcb_bom, makepcb_editor, Graphics, multicad_camera, makepcb_board3d, makepcb_view3d;

var
  F: TMakePCBForm;
  Shots: string;
  Checks: Integer = 0;
  M: TMPViewMode;
  I: Integer;
  Files: TStringList;
  Outp: string;
  N: Integer;
  C, C2: TMPComponent;
  Ed: TMPFootprintEditor;
  PF: TMPPrintForm;
  V3F: TMPBoard3DForm;
  Scn: TMPBoard3DScene;
  Bmp: TBitmap;
  Dc: TMPDocument;
  Fin: TMPBoardFinish;
  X, Y, Lit: Integer;
  F2: TMakePCBForm;
  Zoom: Double;

procedure Check(Ok: Boolean; const Msg: string);
begin
  Inc(Checks);
  if not Ok then
  begin
    Writeln('FAIL: ', Msg);
    Halt(1);
  end;
end;

{ a placa cabe na tela e ocupa mais da metade de um dos lados }
function Fits(E: TMPEditor): Boolean;
var
  W, H: Double;
begin
  W := E.Doc.BoardW * E.Viewport.Scale;
  H := E.Doc.BoardH * E.Viewport.Scale;
  Result := (W <= E.ClientWidth) and (H <= E.ClientHeight) and
    ((W > E.ClientWidth / 2) or (H > E.ClientHeight / 2));
end;

procedure Pump;
var
  K: Integer;
begin
  for K := 1 to 30 do
  begin
    Application.ProcessMessages;
    Sleep(10);
  end;
end;

procedure Shot(const Name: string);
begin
  if Shots = '' then Exit;
  Pump;
  RunCommand('import', ['-window', 'root', IncludeTrailingPathDelimiter(Shots) + Name + '.png'], Outp);
end;

begin
  Shots := '';
  for I := 1 to ParamCount - 1 do
    if ParamStr(I) = '--shots' then Shots := ParamStr(I + 1);
  RequireDerivedFormResource := False;
  Application.Initialize;
  F := TMakePCBForm.Create(Application);
  F.Left := 0; F.Top := 0;
  F.Show;
  Pump;
  Shot('01-vazio');
  { LaserPCB recebe o projeto salvo, sem exportar Gerber }
  Dc := TMPDocument.Create;
  try
    MPAstableExample(Dc, MakePCBLibrary);
    Dc.SaveToFile(GetTempDir + 'makepcb_ui_laser.mpcb');
  finally
    Dc.Free;
  end;
  F.OpenFile(GetTempDir + 'makepcb_ui_laser.mpcb');
  Check(SameText(F.ArtifactFor(stiLaserPCB), ExpandFileName(GetTempDir + 'makepcb_ui_laser.mpcb')),
    'LaserPCB recebe o projeto .mpcb');
  Check(F.ExportDir = '', 'abrir no LaserPCB nao exporta Gerber');
  DeleteFile(GetTempDir + 'makepcb_ui_laser.mpcb');
  F.LoadExample;
  Pump;
  Check(F.Document.ComponentCount = 11, 'exemplo com 11 componentes');
  Check(Length(MPPendingConnections(F.Document)) = 15, 'exemplo com 15 ligacoes pendentes');
  { esquema do exemplo: mesmas redes da placa }
  F.ShowStep(1);
  Check(F.Schematic.PartCount = 8, 'exemplo traz o esquema');
  Check(Length(MPSchNets(F.Schematic)) = 7, 'esquema com 7 redes');
  F.SchematicEditor.ZoomToFit;
  Shot('02-esquema');
  F.ConvertSchematic;
  Pump;
  Check(F.Document.ComponentCount = 11, 'converter nao duplica componentes');
  Check(Length(MPPendingConnections(F.Document)) = 15, 'converter refaz as 15 ligacoes');
  F.AutoRoute;
  Pump;
  Check(Length(MPPendingConnections(F.Document)) = 0, 'roteamento completo do exemplo');
  F.RunDRC;
  Pump;
  Shot('03-roteado');
  for M := Low(TMPViewMode) to High(TMPViewMode) do
  begin
    F.ShowView(M);
    Pump;
    Shot('04-vista-' + IntToStr(Ord(M)));
  end;
  F.ShowView(vmNormal);
  F.ShowStep(2);
  Shot('05-galeria');
  F.ShowStep(4);
  Shot('06-fabricar');
  F.ShowStep(0);
  Shot('07-placa');
  Files := TStringList.Create;
  try
    F.ExportTo(GetTempDir + 'makepcb_ui_test', Files);
    Check(Files.Count >= 5, 'exportacao com pelo menos 5 arquivos');
    for I := 0 to Files.Count - 1 do Check(FileExists(Files[I]), 'arquivo ' + Files[I]);
    Check(F.ExportDir = GetTempDir + 'makepcb_ui_test', 'exportacao vale para a placa atual');
    Check(F.ArtifactFor(stiRouterPCB) = F.ExportDir, 'RouterPCB recebe a pasta Gerber');
  finally
    Files.Free;
  end;
  { selecao multipla, copiar/colar e desfazer }
  F.ShowStep(2);
  N := F.Document.ComponentCount;
  F.EditorControl.SelectAll;
  Pump;
  Check(F.EditorControl.Selection.Count > N, 'selecionar tudo');
  Shot('08-selecao');
  F.EditorControl.CopySelection;
  F.EditorControl.PasteClipboard;
  Pump;
  Check(F.Document.ComponentCount = 2 * N, 'colar duplica os componentes');
  Check(F.ExportDir = '', 'editar a placa invalida a exportacao anterior');
  Check(F.EditorControl.Selection.CountOf(ikComponent) = N, 'selecao = colados');
  F.EditorControl.Undo;
  Pump;
  Check(F.Document.ComponentCount = N, 'desfazer a colagem');
  F.EditorControl.Undo;
  Pump;
  F.EditorControl.Modified := False;
  { SMD numa placa de face simples: vai embaixo, roteia e aparece na arte }
  F.Document.BoardH := 50.8;
  C := F.Document.AddComponent(MakePCBLibrary.Find('SOIC-8'), 20.32, 44.45);
  C.Flipped := True;
  C2 := F.Document.AddComponent(MakePCBLibrary.Find('0805'), 33.02, 44.45);
  C2.Flipped := True;
  F.Document.AddWire(F.Document.IndexOfComponent(C), 4, F.Document.IndexOfComponent(C2), 0);
  F.EditorControl.Changed;
  F.EditorControl.ZoomToBoard;
  F.AutoRoute;
  Pump;
  Check(Length(MPPendingConnections(F.Document)) = 0, 'roteia o SMD: ' +
    IntToStr(Length(MPPendingConnections(F.Document))));
  F.ShowStep(3);
  Shot('09-smd');
  F.ShowView(vmArtwork);
  Shot('10-smd-arte');
  F.ShowView(vmNormal);
  { editor de componentes a partir do SOIC-8 }
  Ed := TMPFootprintEditor.CreateFor(nil, MakePCBLibrary.Find('SOIC-8'));
  try
    Ed.Show;
    Pump;
    Check(Length(Ed.Footprint.Pads) = 8, 'editor carrega os pads do modelo');
    Check(Ed.Footprint.UserDefined, 'copia vira componente do usuario');
    Check(Pos('(meu)', Ed.Footprint.Name) > 0, 'nome da copia');
    Shot('11-editor-componente');
    Ed.Close;
  finally
    Ed.Free;
  end;
  { dialogo de impressao (sem imprimir) }
  PF := TMPPrintForm.CreateFor(nil, F.Document, mlBottomCopper, False);
  try
    PF.Show;
    Pump;
    Shot('12-imprimir');
    PF.Close;
  finally
    PF.Free;
  end;
  { vista 3D: o exemplo do 555 com trilhas e componentes }
  V3F := TMPBoard3DForm.CreateFor(nil, F.Document, 'teste', bfGreen);
  try
    V3F.Show;
    Pump;
    Check(V3F.View.Scene.PartCount >= 4, '3D: placa, cobre, pads e corpos');
    Check(V3F.View.Scene.Bounds.Max.Y > MP_BOARD_THICKNESS + 2, '3D: corpos acima da placa');
    Check(Length(V3F.View.Scene.Lines) > 0, '3D: serigrafia');
    Bmp := TBitmap.Create;
    try
      V3F.View.RenderTo(Bmp);
      Check((Bmp.Width = V3F.View.ClientWidth) and (Bmp.Height = V3F.View.ClientHeight), '3D: imagem no tamanho da vista');
      { a placa verde ocupa uma parte boa do quadro }
      Lit := 0;
      for Y := 0 to Bmp.Height div 8 - 1 do
        for X := 0 to Bmp.Width div 8 - 1 do
          if Green(Bmp.Canvas.Pixels[X * 8, Y * 8]) > Red(Bmp.Canvas.Pixels[X * 8, Y * 8]) + 30 then Inc(Lit);
      Check(Lit > (Bmp.Width div 8) * (Bmp.Height div 8) div 10, '3D: placa visivel');
    finally
      Bmp.Free;
    end;
    V3F.View.Camera.Orbit(40, -20);
    V3F.View.StdView(svTop);
    V3F.View.ZoomBy(1.5);
    V3F.View.FitView;
    V3F.View.Perspective := True;
    Pump;
    Shot('13-vista-3d');
    V3F.Close;
  finally
    V3F.Free;
  end;
  { cena 3D com todos os componentes da biblioteca, em cima e embaixo, e
    em dois acabamentos: nenhum tipo de corpo pode falhar }
  Dc := TMPDocument.Create;
  Scn := TMPBoard3DScene.Create;
  try
    Dc.BoardW := 400; Dc.BoardH := 400;
    for I := 0 to MakePCBLibrary.Count - 1 do
    begin
      C := Dc.AddComponent(MakePCBLibrary.Item(I), 20 + (I mod 18) * 20, 20 + (I div 18) * 14);
      C.Rotation := (I mod 4) * 90;
      C.Flipped := I mod 5 = 0;
    end;
    for Fin in [bfGreen, bfBareCopper] do
    begin
      Scn.Build(Dc, Fin);
      Check(Scn.PartCount > 5, '3D: biblioteca inteira, acabamento ' + MP_FINISH_NAMES[Fin]);
    end;
    Check(Scn.Bounds.Min.Y < 0, '3D: componentes virados embaixo da placa');
  finally
    Scn.Free;
    Dc.Free;
  end;
  { menu }
  Outp := '';
  for I := 0 to F.Menu.Items.Count - 1 do Outp := Outp + F.Menu.Items[I].Caption + '|';
  Check(Outp = 'Arquivo|Exportar|Sobre|Sair|', 'barra de menu: ' + Outp);
  Outp := '';
  for I := 0 to F.Menu.Items[0].Count - 1 do Outp := Outp + F.Menu.Items[0].Items[I].Caption + '|';
  Check(Outp = 'Novo|Abrir...|Salvar|Salvar como...|', 'menu Arquivo: ' + Outp);
  Outp := '';
  for I := 0 to F.Menu.Items[1].Count - 1 do Outp := Outp + F.Menu.Items[1].Items[I].Caption + '|';
  Check(Outp = 'MultiPhysics|MakeRouter|MNote2|', 'menu Exportar: ' + Outp);
  Check(F.Menu.Items[1].Items[0].Enabled and Assigned(F.Menu.Items[1].Items[0].OnClick) and not F.Menu.Items[1].Items[2].Enabled, 'MultiPhysics ligado, MNote2 desligado');
  { aberto com --file (antes de mostrar a janela) a placa aparece enquadrada }
  F2 := TMakePCBForm.Create(Application);
  try
    F2.OpenFile('models/makepcb/pisca_555_roteado.mpcb');
    F2.Show;
    Pump;
    Check(Fits(F2.EditorControl), 'placa enquadrada ao abrir com --file');
    F2.EditorControl.ZoomBy(1.25);
    Zoom := F2.EditorControl.Viewport.Scale;
    F2.Width := F2.Width - 60;
    Pump;
    Check(Abs(F2.EditorControl.Viewport.Scale - Zoom) < 1e-9, 'zoom do usuario fica ao mudar o tamanho');
  finally
    F2.Free;
  end;
  Writeln('PASS: ', Checks, ' checks (MakePCB UI)');
  F.Free;
end.
