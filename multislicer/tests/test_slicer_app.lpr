program test_slicer_app;
{$mode objfpc}{$H+}
uses {$IFDEF UNIX}cthreads,{$ENDIF} Interfaces, Forms, Graphics, Classes, SysUtils, Math, Spin, StdCtrls, multislicer_main,
  multisuite_gcode_writer, multislicer_mesh, multislicer_pipeline, multislicer_stl, multislicer_types,
  multislicer_userdata, multislicer_materials, multislicer_printers, multislicer_scene, multicad_camera, multislicer_quality,
  multicnc_types, multicnc_equipment, ExtCtrls, Controls, ComCtrls, multislicer_meshcheck, fpjson, jsonparser, multisuite_controls,
  multislicer_resin_page, zipper, multisuite_i18n;
var Header:TSuiteGCodeHeader; PrintBounds:TSuiteBounds;
  MaterialPreview: TBitmap; MaterialsForLimitTest: TMaterialDefs;
  SavedProject, ModelPath: TJSONData; RelativeModelPath: string;
  F: TMultiSlicerForm; Mesh: TMesh; G: TStringList; A, B: TVec3; Bx: TBox3; Pt: TPoint; T0: QWord;
  FN2, FNBig: string; I, J: Integer; Tri: TTriangle; LFino, LNormal, LRasc: Integer; TFino, TNormal, TRasc: Double;
  QD: TQualityDef; PX, PY, PZ, PD, PX0: Double; NSup: Integer; Blk: TSceneBlocker;
  FN, Output, BadOutput, ProfileDir: string; Mat: TMaterialDef; Raised: Boolean; Before: string;
  EqFile: string; EqStore: TEquipmentStore; Eq: TEquipmentProfile; EqBox, PBrand, PModel, FKind, FBrand, FModel: TComboBox; InfEd: TSpinEdit; InfTr: TTrackBar; IFS: TFormatSettings; PDir, PFile: string; St0: TTransformState; Canc: TObject; Tm: TTimer;
  ObjList: TListBox; DelPartBtn: TSuiteButton;
procedure Check(OK: Boolean; const Msg: string);
begin if not OK then raise Exception.Create(Msg); end;
{ em emulacao (ARM via qemu) o limite de tempo dos testes e maior; os limites de
  desempenho crescem na mesma proporcao }
function SlowFactor: Integer;
begin
  Result := Max(1, StrToIntDef(GetEnvironmentVariable('MULTICNC_TEST_TIMEOUT'), 30) div 30);
end;
type
  { cancela o fatiamento pelo relogio, como o usuario clicando em Cancelar }
  TCanceller = class
    WasSlicing: Boolean;
    procedure Fire(Sender: TObject);
  end;
procedure TCanceller.Fire(Sender: TObject);
begin
  TTimer(Sender).Enabled := False;
  WasSlicing := F.Slicing;
  F.CancelSlicing;
end;
begin
  try
  Application.Initialize;
  { perfis do usuario numa pasta temporaria, para nao tocar na configuracao real }
  ProfileDir := IncludeTrailingPathDelimiter(GetTempDir) + 'ms_profiles_' + IntToStr(GetProcessID);
  SlicerDataDirOverride := ProfileDir;
  { cadastro de equipamentos do MultiCNC de mentira: 2 impressoras e 1 router }
  EqFile := IncludeTrailingPathDelimiter(GetTempDir) + 'ms_equip_' + IntToStr(GetProcessID) + '.json';
  EquipmentFileOverride := EqFile;
  EqStore := TEquipmentStore.Create(EqFile);
  try
    Eq := DefaultEquipmentProfile;
    Eq.Name := 'Router da oficina'; Eq.SerialPort := 'COM3'; Eq.WorkX := 300; Eq.WorkY := 180; Eq.WorkZ := 45;
    EqStore.Put(Eq);
    Eq := DefaultEquipmentProfile;
    Eq.Name := 'Minha S1'; Eq.MachineType := mtPrinter3D; Eq.SerialPort := 'COM7';
    Eq.Brand := 'Creality'; Eq.Model := 'Ender 3 S1';
    EqStore.Put(Eq);
    Eq.Name := 'Caseira'; Eq.Brand := 'Maurinsoft'; Eq.Model := 'Prototipo';
    Eq.SerialPort := 'COM9'; Eq.WorkX := 200; Eq.WorkY := 190; Eq.WorkZ := 180;
    EqStore.Put(Eq);
    Eq := DefaultEquipmentProfile;
    Eq.Name := 'Minha HALOT'; Eq.MachineType := mtResin3D;
    Eq.Brand := 'Creality'; Eq.Model := 'HALOT-R6';
    EqStore.Put(Eq);
  finally
    EqStore.Free;
  end;
  F := TMultiSlicerForm.Create(nil);
  Mesh := TMesh.Create; G := TStringList.Create;
  FN := GetTempFileName(GetTempDir, 'stl'); Output := FN + '.gcode'; BadOutput := FN + '.bad';
  try
    { peca fora da mesa e acima de Z = 0: ao abrir, centraliza e assenta (como o Cura) }
    AddBox(Mesh, 300, 400, 7, 320, 420, 9); TSTLImporter.SaveBinary(Mesh, FN);
    F.OpenFile(FN); Check(not F.ProgramReady, 'new STL requires slicing');
    MeshBounds(F.Mesh, A, B);
    Check(SameValue(A.X, 100, 1e-6) and SameValue(B.Y, 120, 1e-6) and SameValue(A.Z, 0, 1e-6),
      'opened model is centered on the 220 x 220 bed and dropped to Z = 0');
    Check(F.ValidateJob, 'centered model fits the Ender-3 volume');
    Check(SameValue(TFloatSpinEdit(F.FindComponent('RetractLength')).Value, 5, 1e-6),
      'default printer is the Ender-3 preset (Bowden retraction)');
    TFloatSpinEdit(F.FindComponent('BedX')).Value := 50;
    Check(not F.ValidateJob, 'model outside a smaller bed fails validation');
    TFloatSpinEdit(F.FindComponent('BedX')).Value := 220;
    Check(F.ValidateJob, 'restored bed validates again');
    F.GenerateProgram; Check(F.ProgramReady and (F.SliceReport.Layers = 10), 'modern pipeline creates the preview layers');
    F.ExportProgram(Output); G.LoadFromFile(Output); Before := G.Text;
    Check(Pos('M73', G.Text) > 0, 'modern output contains progress');
    Check((Pos(';FLAVOR:Marlin', G.Text) > 0) and (F.ExportedFile <> ''), 'export records the file for MultiCNC dispatch');
    Check(Pos('G1 X100', G.Text) + Pos('X100.', G.Text) + Pos('X101', G.Text) > 0, 'toolpaths use bed coordinates of the centered model');
    TFloatSpinEdit(F.FindComponent('LayerHeight')).Value := 0.1;
    Check(not F.ProgramReady, 'changed settings invalidate the previous preview and program');
    TSpinEdit(F.FindComponent('HotendTemperature')).Value := 207;
    F.ExportProgram(Output); G.LoadFromFile(Output);
    { 1a camada continua 0,2 mm (perfil Normal): 0,2 + 18 x 0,1 = 2 mm }
    Check((F.SliceReport.Layers = 19) and (G.Text <> Before) and (Pos('M104 S207', G.Text) > 0),
      'export regenerates from the current layer and temperature settings');
    G.Text := 'invalid STL'; G.SaveToFile(FN); Raised := False;
    try F.OpenFile(FN); except on E: Exception do Raised := True; end;
    Check(Raised and F.ProgramReady, 'invalid STL preserves the active model and program');
    F.Show; Application.ProcessMessages;
    TFloatSpinEdit(F.FindComponent('LayerHeight')).Value := 0.8; Raised := False;
    try F.ExportProgram(BadOutput); except on E: Exception do Raised := True; end;
    Check(Raised and not FileExists(BadOutput), 'invalid layer height cannot export a stale program');
    { Etapa 2: perfis de impressora e material }
    TFloatSpinEdit(F.FindComponent('LayerHeight')).Value := 0.2;
    F.SelectPrinter('Creality Ender-3'); F.SelectMaterial('PLA');
    F.ExportProgram(Output); G.LoadFromFile(Output);
    Check((Pos('G1 X0.1 Y200 Z0.3', G.Text) > 0) and (Pos('G1 X0 Y220 F3000', G.Text) > 0),
      'Ender-3 start/end G-code with purge line and {bed_y} expanded');
    Check((Pos('M104 S205', G.Text) > 0) and (Pos('M104 S200', G.Text) > 0) and (Pos('G1 E-5 F2700', G.Text) > 0),
      'PLA first-layer/other temperatures and Bowden retraction');
    { A printer constrains both layer temperatures without changing the catalog. }
    TSpinEdit(F.FindComponent('MaxBedTemp')).Value := 100;
    F.SelectMaterial('Voolt3D ABS Natural');
    Check((F.CurrentMaterial.BedFirst = 100) and (F.CurrentMaterial.Bed = 100), 'ABS bed adapted to printer limit');
    F.ExportProgram(Output); G.LoadFromFile(Output);
    Check(G.IndexOf('M190 S100') >= 0, 'export waits for reachable bed temperature');
    Check((Pos('M190 S110', G.Text) = 0) and (Pos('M140 S110', G.Text) = 0), 'export never requests 110 C on a 100 C bed');
    MaterialsForLimitTest := LoadMaterials;
    Check(MaterialsForLimitTest[FindMaterial(MaterialsForLimitTest, 'Voolt3D ABS Natural')].Bed = 110, 'catalog remains unchanged by adaptation');
    Check(FindMaterial(LoadMaterials, 'Voolt3D ABS Natural') >= 0, 'commercial source remains available');
    F.SelectPrinter('Creality Ender-3');
    F.SelectMaterial('Voolt3D ABS Natural');
    Check(F.CurrentMaterial.Bed = 110, 'material defaults restored on reselect for capable printer');
    TSpinEdit(F.FindComponent('MaxBedTemp')).Value := 100;
    Check((F.CurrentMaterial.BedFirst = 100) and (F.CurrentMaterial.Bed = 100), 'lowering printer limit adapts current material');
    F.SelectPrinter('Creality Ender-3');
    F.SelectMaterial('PETG');
    F.ExportProgram(Output); G.LoadFromFile(Output);
    Check((Pos('M109 S240', G.Text) > 0) and (Pos('M104 S235', G.Text) > 0) and (Pos('M190 S80', G.Text) > 0) and
      (Pos('M140 S75', G.Text) > 0) and (Pos('M106 S102', G.Text) > 0) and (Pos('G1 E-5.5 F2400', G.Text) > 0) and
      (Pos('; filament_type = PETG', G.Text) > 0),
      'PETG changes hotend/bed temperatures, 40% fan and retraction');
    F.SelectPrinter('Generic Marlin');
    Check(SameValue(TFloatSpinEdit(F.FindComponent('RetractLength')).Value, 1.0, 1e-6),
      'direct-drive printer uses the material direct retraction');
    F.ExportProgram(Output); G.LoadFromFile(Output);
    Check((Pos('G28', G.Text) > 0) and (Pos('G1 X0.1 Y200', G.Text) = 0), 'generic printer uses the default start block');
    { perfil salvo pelo usuario sobrevive a reabrir e a ultima escolha e lembrada }
    Mat := F.CurrentMaterial; Mat.Name := 'PLA Teste'; Mat.Hotend := 212; SaveMaterial(Mat);
    F.Free; F := nil;
    F := TMultiSlicerForm.Create(nil);
    Check(SameText(F.CurrentPrinter.Name, 'Generic Marlin') and SameText(F.CurrentMaterial.Name, 'PETG'),
      'last printer and material are remembered');
    F.SelectMaterial('PLA Teste');
    Check(TSpinEdit(F.FindComponent('HotendTemperature')).Value = 212, 'user material loaded from JSON');
    Check(DeleteMaterial('PLA Teste'), 'user material can be deleted');
    { Etapa 3: cena com varias pecas e vista 3D }
    FN2 := FN + '_b.stl';
    Mesh.Clear; AddBox(Mesh, 0, 0, 0, 30, 10, 15); TSTLImporter.SaveBinary(Mesh, FN2);
    Mesh.Clear; AddBox(Mesh, 0, 0, 0, 20, 20, 2); TSTLImporter.SaveBinary(Mesh, FN);
    F.Show; Application.ProcessMessages;
    F.OpenFile(FN); F.OpenFile(FN2);
    Check((F.Scene.Count = 2) and not F.Scene.Overlaps(0, 1) and F.ValidateJob,
      'two models on the Ender-3 bed without overlap');
    Check(F.Mesh.Count = 24, 'slicing mesh joins both parts');
    F.ViewControl3D.RenderNow;
    for I := 0 to 1 do
    begin
      Bx := F.Scene[I].WorldBox;
      A.X := (Bx.Min.X + Bx.Max.X) / 2; A.Y := (Bx.Min.Y + Bx.Max.Y) / 2; A.Z := Bx.Max.Z;
      Pt := F.ViewControl3D.ScreenOf(A);
      Check(F.ViewControl3D.PickObject(Pt.X, Pt.Y) = I, Format('3D pick hits part %d at its top center', [I]));
      Check(F.ViewControl3D.ObjectPixels(I) > 20, Format('part %d is visible in 3D', [I]));
    end;
    F.ViewControl3D.StdView(svTop); F.ViewControl3D.RenderNow;
    Bx := F.Scene[1].WorldBox;
    A.X := (Bx.Min.X + Bx.Max.X) / 2; A.Y := (Bx.Min.Y + Bx.Max.Y) / 2; A.Z := Bx.Max.Z;
    Pt := F.ViewControl3D.ScreenOf(A);
    Check(F.ViewControl3D.PickObject(Pt.X, Pt.Y) = 1, 'pick still works from the top view');
    F.GenerateProgram;
    Check(F.SliceReport.Layers = 75, 'slices the scene up to the tallest part (15 mm)');
    F.Scene.SelectOnly(0); F.RemoveSelected;
    Check((F.Scene.Count = 1) and not F.ProgramReady, 'removing a part invalidates the program');
    { desempenho: esfera com ~200 mil triangulos }
    FNBig := FN + '_big.stl';
    Mesh.Clear;
    for I := 0 to 315 do
      for J := 0 to 315 do
      begin
        Tri.A.X := 40 * Sin(Pi * I / 316) * Cos(2 * Pi * J / 316); Tri.A.Y := 40 * Sin(Pi * I / 316) * Sin(2 * Pi * J / 316); Tri.A.Z := 40 * Cos(Pi * I / 316);
        Tri.B.X := 40 * Sin(Pi * (I + 1) / 316) * Cos(2 * Pi * J / 316); Tri.B.Y := 40 * Sin(Pi * (I + 1) / 316) * Sin(2 * Pi * J / 316); Tri.B.Z := 40 * Cos(Pi * (I + 1) / 316);
        Tri.C.X := 40 * Sin(Pi * (I + 1) / 316) * Cos(2 * Pi * (J + 1) / 316); Tri.C.Y := 40 * Sin(Pi * (I + 1) / 316) * Sin(2 * Pi * (J + 1) / 316); Tri.C.Z := 40 * Cos(Pi * (I + 1) / 316);
        Mesh.Add(Tri);
        Tri.B := Tri.C;
        Tri.C.X := 40 * Sin(Pi * I / 316) * Cos(2 * Pi * (J + 1) / 316); Tri.C.Y := 40 * Sin(Pi * I / 316) * Sin(2 * Pi * (J + 1) / 316); Tri.C.Z := 40 * Cos(Pi * I / 316);
        Mesh.Add(Tri);
      end;
    TSTLImporter.SaveBinary(Mesh, FNBig);
    T0 := GetTickCount64;
    F.OpenFile(FNBig);
    F.ViewControl3D.RenderNow;
    Writeln(Format('  malha de %d triangulos: abrir + primeiro quadro %d ms', [Mesh.Count, GetTickCount64 - T0]));
    F.ViewControl3D.Orbit(30, 0);
    F.ViewControl3D.RenderNow;
    Writeln(Format('  quadro completo: %d ms', [F.ViewControl3D.LastRenderMS]));
    Check(F.ViewControl3D.LastRenderMS < 1500 * SlowFactor, 'large mesh frame renders in reasonable time');
    F.ViewControl3D.Interactive := True;
    F.ViewControl3D.Orbit(30, 0);
    F.ViewControl3D.RenderNow;
    Writeln(Format('  1o quadro ao girar (monta a malha reduzida): %d ms', [F.ViewControl3D.LastRenderMS]));
    F.ViewControl3D.Orbit(30, 0);
    F.ViewControl3D.RenderNow;
    Writeln(Format('  quadros seguintes ao girar: %d ms', [F.ViewControl3D.LastRenderMS]));
    Check(F.ViewControl3D.LastRenderMS < 150 * SlowFactor, 'orbiting a 200k-triangle part stays interactive');
    F.ViewControl3D.Interactive := False;
    { fatiamento em thread: a tela segue viva e Cancelar para logo }
    Canc := TCanceller.Create; Tm := TTimer.Create(nil);
    try
      Tm.Interval := 300; Tm.OnTimer := @TCanceller(Canc).Fire; Tm.Enabled := True;
      T0 := GetTickCount64; Raised := False;
      try F.GenerateProgram; except on E: EAbort do Raised := True; end;
      Writeln(Format('  cancelar o fatiamento: %d ms', [GetTickCount64 - T0]));
      Check(TCanceller(Canc).WasSlicing, 'UI events run while slicing (thread)');
      Check(Raised and not F.Slicing and not F.ProgramReady, 'cancel stops slicing without a program');
      Check(GetTickCount64 - T0 < 5000 * SlowFactor, 'cancel answers quickly');
      Check(TControl(F.FindComponent('CancelSlice')).Visible = False, 'cancel button hidden after slicing');
    finally
      Tm.Free; Canc.Free;
    end;
    { Etapa 4: ferramentas de posicionamento pela tela }
    F.Scene.Clear;
    F.OpenFile(FN2);                         { caixa 30 x 10 x 15 }
    F.Scene.SelectOnly(0);
    TFloatSpinEdit(F.FindComponent('RotX')).Value := 90;
    Check(Abs(F.Scene[0].Size.Z - 10) < 1e-6, 'rotate X 90 from the panel: part stands 10 mm tall');
    F.GenerateProgram;
    Check(F.SliceReport.Layers = 50, 'slicing follows the new orientation (10 mm / 0.2)');
    F.DoUndo;
    Check(Abs(F.Scene[0].Size.Z - 15) < 1e-6, 'undo restores the original orientation');
    F.DoRedo;
    { leva a peca para o canto: caixa 30 x 15 com canto em (5, 5) }
    TFloatSpinEdit(F.FindComponent('PosX')).Value := 20;
    TFloatSpinEdit(F.FindComponent('PosY')).Value := 12.5;
    Bx := F.Scene[0].WorldBox;
    Check((Abs(Bx.Min.X - 5) < 1e-6) and (Abs(Bx.Min.Y - 5) < 1e-6), 'X/Y fields move the part to the corner');
    F.ExportProgram(Output); G.LoadFromFile(Output);
    Check(SuiteParseHeader(G,Header,PrintBounds) and PrintBounds.Valid, 'bounds in contract');
    Check((PrintBounds.X0>=0) and (PrintBounds.Y0>=0) and
      (PrintBounds.X0<5) and (PrintBounds.Y0<5) and
      (PrintBounds.X1>35) and (PrintBounds.Y1>20), 'envelope includes skirt around corner position');
    TFloatSpinEdit(F.FindComponent('PosX')).Value := -10;
    Check(not F.ValidateJob, 'part moved off the bed fails validation');
    TFloatSpinEdit(F.FindComponent('PosX')).Value := 60;
    { escala uniforme por % e por mm }
    TFloatSpinEdit(F.FindComponent('ScaleXP')).Value := 50;
    Check(Abs(F.Scene[0].Size.X - 15) < 1e-6, 'uniform 50% scale');
    TFloatSpinEdit(F.FindComponent('SizeX')).Value := 60;
    Check((Abs(F.Scene[0].Size.X - 60) < 1e-6) and (Abs(F.Scene[0].Size.Z - 20) < 1e-6), 'size in mm keeps proportion');
    { duas pecas: um rotulo por peca }
    TFloatSpinEdit(F.FindComponent('PosX')).Value := 110;
    TFloatSpinEdit(F.FindComponent('PosY')).Value := 110;
    F.OpenFile(FN);
    Check(F.ValidateJob, 'second part placed without overlap');
    F.ExportProgram(Output); G.LoadFromFile(Output);
    Check((Pos('M486 T2', G.Text) > 0) and (Pos('M486 S1', G.Text) > 0), 'each part gets its own cancel label');
    { Etapa 5: qualidade - Fino/Normal/Rascunho mudam camadas e tempo }
    F.Scene.Clear;
    F.OpenFile(FN2);                         { caixa 30 x 10 x 15 }
    F.SelectQuality('Fino'); F.GenerateProgram;
    LFino := F.SliceReport.Layers; TFino := F.SliceReport.EstimatedSeconds;
    F.SelectQuality('Normal'); F.GenerateProgram;
    LNormal := F.SliceReport.Layers; TNormal := F.SliceReport.EstimatedSeconds;
    F.SelectQuality('Rascunho'); F.GenerateProgram;
    LRasc := F.SliceReport.Layers; TRasc := F.SliceReport.EstimatedSeconds;
    Writeln(Format('  Fino %d camadas %.0f s | Normal %d camadas %.0f s | Rascunho %d camadas %.0f s',
      [LFino, TFino, LNormal, TNormal, LRasc, TRasc]));
    Check((LFino = 149) and (LNormal = 75) and (LRasc = 50), 'layer counts follow Fino/Normal/Rascunho');
    Check((TFino > TNormal) and (TNormal > TRasc), 'estimated time follows the quality');
    { modo personalizado: velocidade e largura de linha chegam ao G-code }
    TFloatSpinEdit(F.FindComponent('OuterWallSpeed')).Value := 22;
    F.ExportProgram(Output); G.LoadFromFile(Output);
    Check(Pos('F1320', G.Text) > 0, 'outer wall speed 22 mm/s reaches the G-code (F1320)');
    { validacoes }
    TFloatSpinEdit(F.FindComponent('FirstLayerHeight')).Value := 0.5;
    Check(not F.ValidateJob, 'first layer above 80% of the nozzle is rejected');
    TFloatSpinEdit(F.FindComponent('FirstLayerHeight')).Value := 0.3;
    TFloatSpinEdit(F.FindComponent('LineWidthPercent')).Value := 70;
    Check(not F.ValidateJob, 'line width below 80% of the nozzle is rejected');
    TFloatSpinEdit(F.FindComponent('LineWidthPercent')).Value := 112.5;
    Check(F.ValidateJob, 'valid quality passes again');
    { perfil de qualidade do usuario }
    QD := F.CurrentQuality; QD.Name := 'Meu rapido'; SaveQuality(QD);
    Check(FindQuality(LoadQualities, 'Meu rapido') >= 0, 'user quality saved to JSON');
    Check(DeleteQuality('Meu rapido'), 'user quality deleted');
    { Etapa 6: suportes e aderencia pela tela - T com bracos salientes }
    F.Scene.Clear;
    Mesh.Clear;
    AddBox(Mesh, 15, 0, 0, 25, 10, 20);       { coluna }
    AddBox(Mesh, 0, 0, 20, 40, 10, 25);       { braco de 40 mm em cima }
    TSTLImporter.SaveBinary(Mesh, FN2);
    F.OpenFile(FN2);
    F.GenerateProgram;
    Check(F.SliceReport.SupportPaths = 0, 'support off by default');
    TCheckBox(F.FindComponent('SupportAuto')).Checked := True;     { modo recomendado }
    Check(TComboBox(F.FindComponent('SupportMode')).ItemIndex = 1, 'recommended checkbox turns automatic support on');
    Check(F.ViewControl3D.ShowOverhangs, 'overhangs highlighted in the 3D view');
    F.GenerateProgram;
    NSup := F.SliceReport.SupportPaths;
    Check(NSup > 50, Format('automatic support under the arms (%d paths)', [NSup]));
    F.ExportProgram(Output); G.LoadFromFile(Output);
    Check(Pos(';TYPE:Support material', G.Text) > 0, 'support in the exported G-code');
    { bloqueador sobre a peca inteira: sem suporte automatico }
    Bx := F.Scene[0].WorldBox;
    Blk.CX := (Bx.Min.X + Bx.Max.X) / 2; Blk.CY := (Bx.Min.Y + Bx.Max.Y) / 2; Blk.W := 60; Blk.D := 30; Blk.H := 40;
    F.Scene.AddBlocker(Blk);
    F.GenerateProgram;
    Check(F.SliceReport.SupportPaths = 0, 'blocker over the part removes the automatic support');
    F.Scene.DeleteBlocker(0);
    { haste manual presa a peca }
    TComboBox(F.FindComponent('SupportMode')).ItemIndex := 2;
    F.Scene.AddPillar(F.Scene[0], Bx.Min.X + 4, (Bx.Min.Y + Bx.Max.Y) / 2, 20, 3);
    F.GenerateProgram;
    Check((F.SliceReport.SupportPaths > 0) and (F.SliceReport.SupportPaths < NSup), 'manual pillar only');
    F.Scene.PillarAbs(0, PX0, PY, PZ, PD);
    F.Scene[0].MoveBy(10, 0);
    Check(F.Scene.PillarAbs(0, PX, PY, PZ, PD) and (Abs(PX - PX0 - 10) < 1e-6), 'pillar follows the part when dragged');
    TFloatSpinEdit(F.FindComponent('RotZ')).Value := 90;
    Check(F.Scene.PillarCount = 0, 'pillar dropped when the part is rotated');
    TFloatSpinEdit(F.FindComponent('RotZ')).Value := 0;
    TComboBox(F.FindComponent('SupportMode')).ItemIndex := 0;
    { aderencia: aba e jangada }
    TComboBox(F.FindComponent('AdhesionType')).ItemIndex := 2;
    F.GenerateProgram;
    Check(F.SliceReport.BrimPaths > 5, 'brim from the adhesion type');
    TComboBox(F.FindComponent('AdhesionType')).ItemIndex := 3;
    F.GenerateProgram;
    Check(F.SliceReport.RaftLayers = 4, 'raft from the adhesion type');
    F.ExportProgram(Output); G.LoadFromFile(Output);
    Check(Pos(';TYPE:Raft', G.Text) > 0, 'raft in the exported G-code');
    TComboBox(F.FindComponent('AdhesionType')).ItemIndex := 1;
    { previa 3D das camadas: mesma camada do ;LAYER_CHANGE }
    IFS := DefaultFormatSettings; IFS.DecimalSeparator := '.';
    TComboBox(F.FindComponent('SupportMode')).ItemIndex := 1;
    F.GenerateProgram; Check(F.SliceReport.SupportPaths > 0, 'support in the preview job');
    F.ExportProgram(Output); G.LoadFromFile(Output);
    F.ShowStep(5); Application.ProcessMessages;
    Check(F.ViewControl3D.Visible and F.ViewControl3D.PreviewMode, '3D preview is the default layer view');
    Check(F.ViewControl3D.Toolpaths <> nil, 'toolpaths handed to the 3D view');
    J := 0;
    for I := 0 to G.Count - 1 do
      if G[I] = ';LAYER_CHANGE' then
      begin
        Check(SameValue(StrToFloat(Copy(G[I + 2], 4, 20), IFS), F.ViewControl3D.Toolpaths.LayerZ(J), 1e-3),
          'preview layer Z matches the G-code layer ' + IntToStr(J + 1));
        Inc(J);
      end;
    Check((J > 0) and (J = F.ViewControl3D.Toolpaths.LayerCount), 'one preview layer per ;LAYER_CHANGE');
    Check(F.ViewControl3D.ShowLayer = J - 1, 'preview opens on the last layer (whole part)');
    Check(F.ViewControl3D.Toolpaths.LayerTris(0) = 6 * F.ViewControl3D.Toolpaths.SegmentCount(0), 'six triangles per extrusion segment');
    T0 := GetTickCount64; F.ViewControl3D.RenderNow;
    Writeln('  previa 3D: ', J, ' camadas, quadro completo ', GetTickCount64 - T0, ' ms');
    F.ViewControl3D.Interactive := True; T0 := GetTickCount64; F.ViewControl3D.RenderNow;
    Writeln('  previa 3D girando: ', GetTickCount64 - T0, ' ms');
    F.ViewControl3D.Interactive := False;
    F.ViewControl3D.StdView(svIso); F.ViewControl3D.ZoomBy(5);
    F.ViewControl3D.SaveSnapshot(IncludeTrailingPathDelimiter(GetTempDir) + 'ms_preview3d.png');
    F.ViewControl3D.ShowLayer := F.ViewControl3D.Toolpaths.LayerCount div 2;
    F.ViewControl3D.SaveSnapshot(IncludeTrailingPathDelimiter(GetTempDir) + 'ms_preview3d_half.png');
    TCheckBox(F.FindComponent('ShowTravels')).Checked := True;
    TCheckBox(F.FindComponent('OnlyLayer')).Checked := True;
    F.ViewControl3D.ShowLayer := 3;
    F.ViewControl3D.SaveSnapshot(IncludeTrailingPathDelimiter(GetTempDir) + 'ms_preview3d_layer.png');
    TCheckBox(F.FindComponent('OnlyLayer')).Checked := False;
    TCheckBox(F.FindComponent('ShowTravels')).Checked := False;
    TCheckBox(F.FindComponent('Preview2D')).Checked := True;
    Check(not F.ViewControl3D.Visible, '2D layer view still available');
    TCheckBox(F.FindComponent('Preview2D')).Checked := False;
    Check(F.ViewControl3D.Visible, 'back to the 3D preview');
    TFloatSpinEdit(F.FindComponent('LayerHeight')).Value := 0.25;
    Check(F.ViewControl3D.Toolpaths = nil, 'changed settings clear the 3D preview');
    TFloatSpinEdit(F.FindComponent('LayerHeight')).Value := 0.2;
    F.ShowStep(1);
    Check(not F.ViewControl3D.PreviewMode, 'model step shows the parts again');
    TComboBox(F.FindComponent('SupportMode')).ItemIndex := 0;
    { projeto .mslice: salvar, limpar, abrir de novo (Etapa 8.5) }
    F.AskSave := False;
    PDir := IncludeTrailingPathDelimiter(GetTempDir) + 'ms_proj_' + IntToStr(GetProcessID);
    ForceDirectories(PDir + PathDelim + 'modelos');
    Mesh.Clear; AddBox(Mesh, 0, 0, 0, 30, 10, 15); TSTLImporter.SaveBinary(Mesh, PDir + PathDelim + 'modelos' + PathDelim + 'barra.stl');
    Mesh.Clear; AddBox(Mesh, 0, 0, 0, 12, 12, 6); TSTLImporter.SaveBinary(Mesh, PDir + PathDelim + 'modelos' + PathDelim + 'cubo.stl');
    F.NewProject;
    Check((F.Scene.Count = 0) and not F.ProjectDirty, 'new project clears the bed');
    F.OpenFile(PDir + PathDelim + 'modelos' + PathDelim + 'barra.stl');
    F.OpenFile(PDir + PathDelim + 'modelos' + PathDelim + 'cubo.stl');
    Check(F.ProjectDirty, 'opening a model marks the project changed');
    F.Scene[1].RotZ := 30; F.Scene[1].MoveBy(-20, 15); F.Scene[1].Locked := True;
    F.Scene.AddPillar(F.Scene[0], F.Scene[0].X, F.Scene[0].Y, 12, 4);
    Blk.CX := 20; Blk.CY := 30; Blk.W := 10; Blk.D := 8; Blk.H := 5; F.Scene.AddBlocker(Blk);
    St0 := F.Scene[1].GetState;
    TComboBox(F.FindComponent('SupportMode')).ItemIndex := 2;
    TComboBox(F.FindComponent('AdhesionType')).ItemIndex := 2;
    TFloatSpinEdit(F.FindComponent('BrimWidth')).Value := 6;
    TSpinEdit(F.FindComponent('HotendTemperature')).Value := 212;
    TFloatSpinEdit(F.FindComponent('LayerHeight')).Value := 0.16;
    TFloatSpinEdit(F.FindComponent('MaxVolumetricFlow')).Value := 4.5;
    TFloatSpinEdit(F.FindComponent('MaxZSpeed')).Value := 3;
    TSpinEdit(F.FindComponent('MaxHotendTemp')).Value := 245;
    PFile := PDir + PathDelim + 'suporte_teste.mslice';
    F.SaveProjectAs(PFile);
    Check(FileExists(PFile) and not F.ProjectDirty and (F.ProjectFile = ExpandFileName(PFile)), 'project saved');
    Check(Pos('suporte_teste', F.Caption) > 0, 'project name in the caption');
    G.LoadFromFile(PFile);
    { JSON escapes Windows backslashes: validate the decoded relative path. }
    SavedProject := GetJSON(G.Text);
    try
      Check(TJSONObject(SavedProject).Get('format', '') = 'mslice', 'project JSON format');
      ModelPath := SavedProject.FindPath('scene.objects[0].file');
      Check(Assigned(ModelPath), 'project JSON has a model path');
      RelativeModelPath := ModelPath.AsString;
      Check((RelativeModelPath = 'modelos' + PathDelim + 'barra.stl') or
        (RelativeModelPath = 'modelos/barra.stl'), 'project JSON with relative model path');
    finally
      SavedProject.Free;
    end;
    F.NewProject;
    TSpinEdit(F.FindComponent('HotendTemperature')).Value := 200;
    TComboBox(F.FindComponent('AdhesionType')).ItemIndex := 1;
    F.OpenProject(PFile);
    Check(F.Scene.Count = 2, 'both parts back');
    Check(SameValue(TFloatSpinEdit(F.FindComponent('MaxVolumetricFlow')).Value,4.5,1e-6), 'project restores hotend flow limit');
    Check(SameValue(TFloatSpinEdit(F.FindComponent('MaxZSpeed')).Value,3,1e-6), 'project restores Z speed limit');
    Check(TSpinEdit(F.FindComponent('MaxHotendTemp')).Value=245, 'project restores thermal limit');
    Check(SameValue(F.Scene[1].X, St0.X, 1e-6) and SameValue(F.Scene[1].Y, St0.Y, 1e-6) and
      SameValue(F.Scene[1].RotZ, 30, 1e-6) and F.Scene[1].Locked, 'transform and lock restored');
    Check((F.Scene.PillarCount = 1) and F.Scene.PillarAbs(0, PX, PY, PZ, PD) and SameValue(PZ, 12, 1e-6) and SameValue(PD, 4, 1e-6),
      'pillar restored on its part');
    Check((F.Scene.BlockerCount = 1) and SameValue(F.Scene.Blocker(0).W, 10, 1e-6), 'blocker restored');
    Check((TComboBox(F.FindComponent('SupportMode')).ItemIndex = 2) and
      (TComboBox(F.FindComponent('AdhesionType')).ItemIndex = 2) and
      SameValue(TFloatSpinEdit(F.FindComponent('BrimWidth')).Value, 6, 1e-6), 'support and adhesion restored');
    Check(TSpinEdit(F.FindComponent('HotendTemperature')).Value = 212, 'material temperature restored');
    Check(SameValue(TFloatSpinEdit(F.FindComponent('LayerHeight')).Value, 0.16, 1e-6), 'quality restored');
    Check(not F.ProjectDirty, 'freshly opened project is clean');
    { pasta do projeto movida inteira: acha os modelos pelo caminho relativo }
    RenameFile(PDir, PDir + '_movido');
    F.NewProject;
    F.OpenProject(PDir + '_movido' + PathDelim + 'suporte_teste.mslice');
    Check(F.Scene.Count = 2, 'moved project folder still finds the models');
    F.ExportProgram(Output); G.LoadFromFile(Output);
    Check(G[0] = '; MultiSlicer -> MultiCNC (Impressora 3D)', 'G-code carries the suite contract');
    TComboBox(F.FindComponent('SupportMode')).ItemIndex := 0;
    TComboBox(F.FindComponent('AdhesionType')).ItemIndex := 1;
    TSpinEdit(F.FindComponent('HotendTemperature')).Value := 200;
    TFloatSpinEdit(F.FindComponent('LayerHeight')).Value := 0.2;
    Check(F.ProjectDirty, 'changes after opening mark the project dirty');
    DeleteFile(PDir + '_movido' + PathDelim + 'suporte_teste.mslice');
    DeleteFile(PDir + '_movido' + PathDelim + 'modelos' + PathDelim + 'barra.stl');
    DeleteFile(PDir + '_movido' + PathDelim + 'modelos' + PathDelim + 'cubo.stl');
    RemoveDir(PDir + '_movido' + PathDelim + 'modelos'); RemoveDir(PDir + '_movido');
    { conferencia da malha ao abrir e arrastar arquivos (Etapa 9) }
    F.NewProject;
    Mesh.Clear; AddBox(Mesh, 0, 0, 0, 1, 0.5, 0.25);
    for I := 0 to Mesh.Count - 1 do begin Tri := Mesh.Triangle(I); Bx.Min := Tri.B; Tri.B := Tri.C; Tri.C := Bx.Min; Mesh.SetTriangle(I, Tri); end;
    TSTLImporter.SaveBinary(Mesh, FN + '_pol.stl');
    F.DropFiles([FN + '_pol.stl', FN]);
    DeleteFile(FN + '_pol.stl');
    Check(F.Scene.Count = 1, 'dropped STL lands on the bed, other files ignored');
    Check(F.LastMeshReport.Units = muTiny, 'tiny part flagged as inches');
    Check(F.LastMeshReport.Volume < 0, 'inverted normals detected');
    Check(F.Scene[0].Source.Triangle(0).B.X = Mesh.Triangle(0).C.X, 'inverted normals fixed on load');
    Check(Pos('polegadas', TMemo(F.FindComponent('SliceOutput')).Text) > 0, 'inch warning in the log');
    Check(Pos('Normais invertidas', TMemo(F.FindComponent('SliceOutput')).Text) > 0, 'normals fix in the log');
    F.ConvertInches;
    Check(SameValue(F.Scene[0].Size.X, 25.4, 1e-6) and SameValue(F.Scene[0].Size.Z, 6.35, 1e-6), 'inches to mm');
    Check(F.ValidateJob, 'converted part validates');
    { equipamento do MultiCNC no topo: marca/modelo completam o perfil }
    EqBox := F.Equipment;
    Check((EqBox.Items.Count = 4) and (EqBox.Items[0] = 'Ajuste manual') and (EqBox.Items.IndexOf('Router da oficina') < 0) and
      (EqBox.Items.IndexOf('Minha HALOT') = 3), 'equipment combo lists the 3D printers (FDM, then resin) plus manual');
    Check(EqBox.Parent.ClassName = 'TSuiteHeader', 'equipment combo sits on the header like the other programs');
    EqBox.ItemIndex := EqBox.Items.IndexOf('Minha S1'); EqBox.OnChange(EqBox);
    Check(F.HasMachine and (F.Machine.Model = 'Ender-3 S1'), 'brand/model found in the catalog');
    Check(SameValue(TFloatSpinEdit(F.FindComponent('BedZ')).Value, 270, 1e-6) and
      SameValue(TFloatSpinEdit(F.FindComponent('BedX')).Value, 220, 1e-6), 'S1 volume from the catalog');
    Check(TComboBox(F.FindComponent('Extruder')).ItemIndex = 1, 'S1 has a direct extruder');
    Check(SameValue(TFloatSpinEdit(F.FindComponent('RetractLength')).Value, 0.8, 1e-6), 'S1 retraction from Cura');
    Check(Pos('M420 S1', TMemo(F.FindComponent('StartGCode')).Text) > 0, 'S1 start G-code restores the bed mesh');
    Check(Pos('COM7', TLabel(F.FindComponent('EquipmentNote')).Caption) > 0, 'port shown as used by MultiCNC');
    F.ExportProgram(Output); G.LoadFromFile(Output);
    Check(Pos('M420 S1', G.Text) > 0, 'machine start G-code in the export');
    TSpinEdit(F.FindComponent('HotendTemperature')).Value := 280;
    Check(not F.ValidateJob, 'hotend above the machine limit fails validation');
    F.SelectMaterial('PLA');
    Check(F.ValidateJob, 'PLA within the S1 limits');
    EqBox.ItemIndex := EqBox.Items.IndexOf('Caseira'); EqBox.OnChange(EqBox);
    Check(not F.HasMachine and SameValue(TFloatSpinEdit(F.FindComponent('BedX')).Value, 200, 1e-6) and
      SameValue(TFloatSpinEdit(F.FindComponent('BedY')).Value, 190, 1e-6), 'unknown model keeps the MultiCNC work area');
    EqBox.ItemIndex := 0; EqBox.OnChange(EqBox);
    Check(not F.HasMachine and (F.CurrentPrinter.Name = ReadLastChoice('printer')) and
      (ReadLastChoice('printer') <> 'Minha S1'), 'manual returns to the last printer profile chosen by hand');
    F.SelectPrinter('Creality Ender-3 V2 Neo');
    F.SelectMaterial('Voolt3D ABS Natural');
    Check((F.CurrentPrinter.MaxBedTemp=100) and (F.CurrentMaterial.BedFirst=100) and (F.CurrentMaterial.Bed=100),'Neo applies printer bed limit to ABS');
    Check(F.CurrentPrinter.VendorWorkflow='', 'Neo retains native Marlin export');
    F.SelectPrinter('UltiMaker S7');
    Check((F.CurrentPrinter.FilamentDiameter=2.85) and (F.CurrentPrinter.Extruder=ekBowden),'UltiMaker preset preserves filament and Bowden extruder');
    F.SelectMaterial('PLA');
    F.SelectPrinter('Creality K2');
    Check((F.CurrentPrinter.BedX=260) and (F.CurrentPrinter.VendorWorkflow='Creality Print'),'K2 selected from slicer list');
    Before:=G.Text;Raised:=False;
    try F.ExportProgram(Output);except Raised:=True;end;
    Check(Raised,'dimensional K2 profile cannot export generic Marlin');
    G.LoadFromFile(Output);Check(G.Text=Before,'blocked export preserves existing file');
    F.SaveProjectAs(ProfileDir+PathDelim+'k2.mslice');
    F.SelectPrinter('Generic Marlin');F.OpenProject(ProfileDir+PathDelim+'k2.mslice');
    Check(F.CurrentPrinter.VendorWorkflow='Creality Print','project keeps vendor workflow');
    DeleteFile(ProfileDir+PathDelim+'k2.mslice');
    F.SelectPrinter('Generic Marlin');
    { Commercial filaments: actual combo events, thermal targets and project persistence. }
    F.OpenFile(FN2);
    F.SelectMaterial('eSUN PLA+');
    Check(TComboBox(F.FindComponent('MaterialKind')).Text='PLA','commercial choice selects PLA kind');
    EqBox := TComboBox(F.FindComponent('CommercialFilament'));
    Check((EqBox.Items.Count=8) and (Pos('Customizado',EqBox.Items[0])=1),'PLA options plus custom');
    for I := 0 to EqBox.Items.Count-1 do Check(Pos('ABS',EqBox.Items[I])=0,'PLA hides ABS products');
    Check((F.CurrentMaterial.HotendFirst=220) and (F.CurrentMaterial.Hotend=220) and
      (F.CurrentMaterial.BedFirst=60) and (F.CurrentMaterial.Bed=60),'commercial applies all four temperatures');
    F.ExportProgram(Output); G.LoadFromFile(Output);
    Check((Pos('M109 S220',G.Text)>0) and (Pos('M190 S60',G.Text)>0),'commercial temperatures reach G-code');
    EqBox := TComboBox(F.FindComponent('MaterialKind'));
    EqBox.ItemIndex := EqBox.Items.IndexOf('ABS'); EqBox.OnChange(EqBox);
    Check((F.CurrentMaterial.Name='ABS') and (F.CurrentMaterial.Hotend=240) and
      (F.CurrentMaterial.HotendFirst=245) and (F.CurrentMaterial.BedFirst=105) and (F.CurrentMaterial.Bed=100),
      'switching kind resets to ABS custom defaults');
    EqBox := TComboBox(F.FindComponent('CommercialFilament'));
    Check(EqBox.Items.Count=6,'ABS options plus custom');
    for I := 0 to EqBox.Items.Count-1 do Check(Pos('PLA',EqBox.Items[I])=0,'ABS hides PLA products');
    EqBox.ItemIndex := EqBox.Items.IndexOf('3D Lab ABS Premium'); EqBox.OnChange(EqBox);
    Check((F.CurrentMaterial.Hotend=235) and (F.CurrentMaterial.Bed=110),'UI brand selection applies ABS recommendations');
    TSpinEdit(F.FindComponent('HotendTemperature')).Value := 238;
    F.SaveProjectAs(ProfileDir+PathDelim+'commercial.mslice');
    F.SelectMaterial('PLA'); F.OpenProject(ProfileDir+PathDelim+'commercial.mslice');
    Check((F.CurrentMaterial.Brand='3D Lab') and (F.CurrentMaterial.Kind='ABS') and (F.CurrentMaterial.Hotend=238) and
      (TComboBox(F.FindComponent('MaterialKind')).Text='ABS'),'project preserves brand, filter and manual override');
    F.ExportProgram(Output); G.LoadFromFile(Output);
    Check((Pos('M109 S235',G.Text)>0) and (Pos('M104 S238',G.Text)>0) and (Pos('M190 S110',G.Text)>0),
      'first and later-layer targets preserved in G-code');
    TSpinEdit(F.FindComponent('MaxBedTemp')).Value := 100;
    Check(not F.ValidateJob,'commercial profile cannot bypass printer bed limit');
    Raised := False;
    try F.ExportProgram(BadOutput); except Raised := True; end;
    Check(Raised and not FileExists(BadOutput),'over-limit commercial profile cannot export');
    TSpinEdit(F.FindComponent('MaxBedTemp')).Value := 110;
    EqBox := TComboBox(F.FindComponent('CommercialFilament')); EqBox.ItemIndex := 0; EqBox.OnChange(EqBox);
    Check((F.CurrentMaterial.Brand='') and (F.CurrentMaterial.Hotend=240),'custom clears commercial metadata and restores ABS');
    F.SelectMaterial('PLA');
    Check((F.CurrentMaterial.HotendFirst=205) and (F.CurrentMaterial.Hotend=200) and (F.CurrentMaterial.Bed=60),
      'custom PLA retains old defaults');
    DeleteFile(ProfileDir+PathDelim+'commercial.mslice');
    if GetEnvironmentVariable('MULTISLICER_QA_IMAGE') <> '' then
    begin
      F.SelectMaterial('eSUN PLA+'); F.ShowStep(2); F.Show; Application.ProcessMessages;
      MaterialPreview := F.GetFormImage;
      try MaterialPreview.SaveToFile(GetEnvironmentVariable('MULTISLICER_QA_IMAGE'));
      finally MaterialPreview.Free; end;
    end;
    DeleteFile(FN2); DeleteFile(FNBig);
    { Teste Etapa 1: Marca e modelo de impressora }
    PBrand := TComboBox(F.FindComponent('PrinterBrandBox'));
    PModel := TComboBox(F.FindComponent('PrinterModelBox'));
    Check((PBrand <> nil) and (PModel <> nil), 'printer brand and model combos exist');
    Check(PBrand.Items.IndexOf('Creality') >= 0, 'Creality in printer brands');
    PBrand.ItemIndex := PBrand.Items.IndexOf('Creality');
    PBrand.OnChange(PBrand);
    Check(PModel.Items.IndexOf('Ender-3 S1') >= 0, 'Ender-3 S1 in Creality models');
    PModel.ItemIndex := PModel.Items.IndexOf('Ender-3 S1');
    PModel.OnChange(PModel);
    Check(SameValue(TFloatSpinEdit(F.FindComponent('BedZ')).Value, 270, 1e-6), 'Ender-3 S1 has 270 mm Z');
    Check(ReadLastChoice('printer_brand') = 'Creality', 'saved printer brand choice');
    Check(ReadLastChoice('printer_model') = 'Ender-3 S1', 'saved printer model choice');

    { Teste Etapa 3: Tipo, marca e modelo de filamento com temperaturas de bico e mesa }
    FKind := TComboBox(F.FindComponent('FilamentKindBox'));
    FBrand := TComboBox(F.FindComponent('FilamentBrandBox'));
    FModel := TComboBox(F.FindComponent('FilamentModelBox'));
    Check((FKind <> nil) and (FBrand <> nil) and (FModel <> nil), 'filament combos exist');
    Check(FKind.Items.IndexOf('PLA') >= 0, 'PLA in filament kinds');
    FKind.ItemIndex := FKind.Items.IndexOf('PLA');
    FKind.OnChange(FKind);
    Check(FBrand.Items.IndexOf('Voolt3D') >= 0, 'Voolt3D in PLA brands');
    FBrand.ItemIndex := FBrand.Items.IndexOf('Voolt3D');
    FBrand.OnChange(FBrand);
    Check(FModel.Items.IndexOf('PLA High Speed') >= 0, 'PLA High Speed in Voolt3D models');
    FModel.ItemIndex := FModel.Items.IndexOf('PLA High Speed');
    FModel.OnChange(FModel);
    Check(TSpinEdit(F.FindComponent('HotendFirstLayer')).Value = 215, 'Voolt3D PLA High Speed first layer hotend 215');
    Check(TSpinEdit(F.FindComponent('HotendTemperature')).Value = 210, 'Voolt3D PLA High Speed hotend 210');
    Check(TSpinEdit(F.FindComponent('BedFirstLayer')).Value = 60, 'Voolt3D PLA High Speed bed 60');
    Check(ReadLastChoice('filament_kind') = 'PLA', 'saved filament kind');
    Check(ReadLastChoice('filament_brand') = 'Voolt3D', 'saved filament brand');
    Check(ReadLastChoice('filament_model') = 'PLA High Speed', 'saved filament model');

    { Teste com ABS e 3D Fila }
    FKind.ItemIndex := FKind.Items.IndexOf('ABS');
    FKind.OnChange(FKind);
    Check(FBrand.Items.IndexOf('3D Fila') >= 0, '3D Fila in ABS brands');
    FBrand.ItemIndex := FBrand.Items.IndexOf('3D Fila');
    FBrand.OnChange(FBrand);
    Check(FModel.Items.IndexOf('ABS Alta Fluidez') >= 0, 'ABS Alta Fluidez in 3D Fila');
    FModel.ItemIndex := FModel.Items.IndexOf('ABS Alta Fluidez');
    FModel.OnChange(FModel);
    Check(TSpinEdit(F.FindComponent('HotendFirstLayer')).Value = 245, '3D Fila ABS Alta Fluidez hotend 245');
    Check(TSpinEdit(F.FindComponent('BedFirstLayer')).Value = 100, '3D Fila ABS bed adapted to S1 limit');

    { Teste Etapa 4: Preenchimento salvo e modificado }
    InfEd := TSpinEdit(F.FindComponent('InfillDensity'));
    Check(InfEd <> nil, 'infill spin edit exists');
    InfEd.Value := 35;
    InfEd.OnChange(InfEd);
    Check(ReadLastChoice('infill_percent') = '35', 'infill saved to multislicer.json');

    { Teste: Perfil antes de Marca e Modelo & Pre-preenchimento automatico }
    F.SelectPrinter('Creality Ender-3');
    Check(PBrand.Text = 'Creality', 'PrinterBrandBox auto-filled Creality on profile selection');
    Check(PModel.Text = 'Ender-3', 'PrinterModelBox auto-filled Ender-3 on profile selection');

    F.SelectMaterial('3D Lab PLA');
    Check(FKind.Text = 'PLA', 'FilamentKindBox auto-filled PLA on material profile selection');
    Check(FBrand.Text = '3D Lab', 'FilamentBrandBox auto-filled 3D Lab on material profile selection');
    Check(FModel.Text = 'PLA', 'FilamentModelBox auto-filled PLA on material profile selection');

    { Teste: Excluir peca selecionada na lista de pecas na mesa }
    ObjList := TListBox(F.FindComponent('ObjectList'));
    Check(ObjList <> nil, 'ObjectList exists');
    DelPartBtn := TSuiteButton(F.FindComponent('DeletePartBtn'));
    Check(DelPartBtn <> nil, 'DeletePartBtn exists');

    Mesh.Clear; AddBox(Mesh, 0, 0, 0, 10, 10, 10); TSTLImporter.SaveBinary(Mesh, FN);
    F.OpenFile(FN);
    Check(ObjList.Items.Count > 0, 'ObjectList has loaded piece');
    I := F.Scene.Count;
    ObjList.ItemIndex := 0;
    ObjList.OnClick(ObjList);
    Check(F.Scene.SelectedCount > 0, 'Scene object selected from ObjectList');
    DelPartBtn.Click;
    Check(F.Scene.Count = I - 1, 'Scene count decreased after deleting piece');
    Check(ObjList.Items.Count = I - 1, 'ObjectList count decreased after deleting piece');

    { impressora de resina: etapa 8, tela LCD como mesa, previa e ZIP }
    EqBox := F.Equipment;
    EqBox.ItemIndex := EqBox.Items.IndexOf('Minha HALOT'); EqBox.OnChange(EqBox);
    Check(F.ResinMode and (F.ResinPage.CurrentModel.Model = 'HALOT-R6'), 'resin equipment opens the resin step');
    Check(SameValue(F.Scene.BedX, 130.56, 1e-6) and SameValue(F.Scene.BedY, 82.62, 1e-6) and
      SameValue(F.Scene.BedZ, 160, 1e-6), 'resin step uses the HALOT-R6 LCD as the bed');
    Mesh.Clear; AddBox(Mesh, 0, 0, 0, 20, 15, 4); TSTLImporter.SaveBinary(Mesh, FN);
    F.OpenFile(FN);
    while F.Scene.Count > 1 do
    begin
      for I := 0 to F.Scene.Count - 1 do F.Scene[I].Selected := I = 0;
      F.RemoveSelected;
    end;
    F.Scene[0].Selected := True;
    F.CenterModel;
    F.ResinPage.UpdatePreview;
    Check(F.ResinPage.Settings.ResX = 2560, 'resin settings from the catalog');
    F.ResinPage.ExportTo(Output + '.zip', True);
    Check(F.ResinPage.Ready and FileExists(Output + '.zip') and (F.ResinPage.Report.Layers > 150) and
      (F.ResinPage.Report.Pillars > 5), 'resin ZIP exported with supports');
    Check(F.ExportedFile = Output + '.zip', 'resin ZIP is the file sent to MultiCNC');
    DeleteFile(Output + '.zip');
    { etapa 1: a tecnologia continua resina; marca e modelo vem do catalogo de resina }
    F.ShowStep(0);
    Check(F.ResinMode and (TComboBox(F.FindComponent('TechBox')).ItemIndex = 1), 'printer step keeps the resin technology');
    Check(TComboBox(F.FindComponent('PrinterModelBox')).Text = 'HALOT-R6', 'printer step lists the resin model');
    Check(not TComboBox(F.FindComponent('Extruder')).Visible, 'FDM-only fields hidden for resin');
    TComboBox(F.FindComponent('PrinterModelBox')).ItemIndex :=
      TComboBox(F.FindComponent('PrinterModelBox')).Items.IndexOf('HALOT-ONE');
    TComboBox(F.FindComponent('PrinterModelBox')).OnChange(nil);
    Check(F.ResinPage.CurrentModel.Model = 'HALOT-ONE', 'resin model chosen in the printer step');
    Check(SameValue(F.Scene.BedX, 128, 1e-6), 'resin model sets the LCD bed');
    { volta para filamento pela escolha de tecnologia }
    TComboBox(F.FindComponent('TechBox')).ItemIndex := 0;
    TComboBox(F.FindComponent('TechBox')).OnChange(nil);
    Check(not F.ResinMode and SameValue(F.Scene.BedX, TFloatSpinEdit(F.FindComponent('BedX')).Value, 1e-6),
      'choosing filament restores the FDM bed');
    Check(TComboBox(F.FindComponent('Extruder')).Visible, 'FDM fields visible again');

    { G-code pronto: abre na previa de camadas, sem fatiar }
    G.Clear;
    G.Add(';TYPE:External perimeter'); G.Add('G90'); G.Add('M82'); G.Add('G1 Z0.2 F600');
    G.Add('G0 X50 Y50'); G.Add('G1 X70 Y50 E1'); G.Add('G1 X70 Y70 E2'); G.Add('G1 Z0.4');
    G.Add('G1 X50 Y70 E3'); G.Add('G1 X50 Y50 E4');
    G.SaveToFile(Output + '.gcode');
    F.OpenFile(Output + '.gcode');
    Check(F.ProgramReady and (F.SliceReport.Layers = 2) and not F.ResinMode, 'G-code file opens in the layer preview');
    Check(F.ExportedFile = Output + '.gcode', 'opened G-code is the file sent to MultiCNC');
    DeleteFile(Output + '.gcode');

    { traducao: ingles e de volta ao portugues }
    SuiteSetLang(slEnUS, False);
    SuiteTranslateForm(F);
    Check(TSuiteButton(F.FindComponent('ResinStepBtn')).Caption = 'Set up resin...', 'MultiSlicer translated to English');
    SuiteSetLang(slPtBR, False);
    SuiteTranslateForm(F);
    Check(TSuiteButton(F.FindComponent('ResinStepBtn')).Caption = 'Configurar resina...', 'MultiSlicer back to Portuguese');

    Writeln('MultiSlicer GUI: OK (suite UI, centering, validation, profiles, start/end G-code, persistence, 3D scene, picking, transform panel, undo, labels, quality profiles, supports, pillars, blockers, brim, raft, layers, export, 3D preview, threaded slicing, project, mesh check, drag and drop, equipment)');
  finally F.Free; Mesh.Free; DeleteFile(ProfileDir + PathDelim + 'multislicer.json'); RemoveDir(ProfileDir + PathDelim + 'materials'); RemoveDir(ProfileDir + PathDelim + 'quality'); RemoveDir(ProfileDir); G.Free; DeleteFile(FN); DeleteFile(Output); DeleteFile(BadOutput); DeleteFile(EqFile); DeleteFile(EqFile + '.bak'); end;
  except on E: Exception do begin Writeln('FAIL: ', E.Message); Halt(1); end; end;
end.
