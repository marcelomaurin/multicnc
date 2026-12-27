program test_sheet;

{ CAD1: testes do modelo TCadSheet, persistencia no .mcad, alinhamento de
  vistas, reconstrucao automatica ao mudar a peca e exportacao da tela. }

{$mode objfpc}{$H+}{$codepage utf8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  Classes, SysUtils, Math,
  multicad_types, multicad_document, multicad_sketch, multicad_extrude,
  multicad_rebuild, multicad_mesh, multicad_sheet, multicad_hlr, multicad_drawing, multicad_undo;

var
  Passed, Failed: Integer;

procedure Check(Cond: Boolean; const Msg: string);
begin
  if Cond then
  begin
    Inc(Passed);
    WriteLn('  ok   ', Msg);
  end
  else
  begin
    Inc(Failed);
    WriteLn('FALHA ', Msg);
  end;
end;

var
  D, D2: TCadDocument;
  S: TCadSketch;
  E: TCadExtrude;
  RB: TCadRebuilder;
  Sh: TCadSheet;
  Dw1, Dw2: TCadDrawing;
  VF, VT, VL: TCadSheetView;
  Ms: array of TCadMesh;
  B1, B2: TCadViewBounds;
  Json, Err, SvgFn, DxfFn: string;
  OldX, OldY, OldLX, OldTY: Double;
  Undo: TCadUndoStack;
  Sec: TCadSheetSection;
  EmptySegs: THlrSegs;
  HArea, M1, M2, M3, M4: Double;
begin
  D := TCadDocument.Create;
  D2 := TCadDocument.Create;
  RB := TCadRebuilder.Create(D);
  try
    { 1. Peca 80 x 50 x 20 }
    S := D.AddSketch('plane:1', 'Base');
    S.AddLine(0, 0, 80, 0); S.AddLine(80, 0, 80, 50);
    S.AddLine(80, 50, 0, 50); S.AddLine(0, 50, 0, 0);
    E := D.AddExtrude(S.Id, 20, False);
    RB.Rebuild;
    Check(RB.BodyCount = 1, 'peca base gera 1 corpo');

    SetLength(Ms, 1);
    Ms[0] := RB.Body(0).Mesh;

    { 2. Primeira folha automatica na maior escala ISO }
    Sh := D.AddSheet('Folha 1');
    Check(CadInitDefaultSheet(Ms, Sh, 'Suporte', D.MaterialData.Name), 'CadInitDefaultSheet retorna True');
    Check(Sh.ViewCount = 4, 'folha inicial tem 4 vistas');
    Check(Abs(Sh.Scale - 1.0) < 1e-6, 'suporte 80x50x20 cabe em A4 na escala 1:1');

    Dw1 := CadMakeDrawing(Ms, Sh);
    try
      Check(Dw1.FitsSheet, 'desenho cabe na folha A4 1:1');
      Check(Length(Dw1.Lines) > 20, 'desenho tem linhas visiveis e carimbo');
    finally
      Dw1.Free;
    end;

    { 3. Arrastar Frontal leva alinhadas; arrastar Lateral so anda na horizontal }
    VF := Sh.View(0);
    VT := Sh.View(1);
    VL := Sh.View(2);
    OldX := VF.X; OldY := VF.Y;
    OldTY := VT.Y; OldLX := VL.X;
    Sh.MoveViewWithAlignment(VF.Id, OldX + 10, OldY - 5);
    Check((Abs(VT.X - (OldX + 10)) < 1e-6) and (Abs(VT.Y - (OldTY - 5)) < 1e-6),
      'arrastar frontal move superior junto');
    Check((Abs(VL.X - (OldLX + 10)) < 1e-6) and (Abs(VL.Y - (OldY - 5)) < 1e-6),
      'arrastar frontal move lateral junto');

    Sh.MoveViewWithAlignment(VL.Id, VL.X + 12, VL.Y + 40);
    Check((Abs(VL.X - (OldLX + 22)) < 1e-6) and (Abs(VL.Y - VF.Y) < 1e-6),
      'arrastar lateral so anda na horizontal');

    Sh.MoveViewWithAlignment(VT.Id, VT.X + 35, VT.Y - 8);
    Check((Abs(VT.X - VF.X) < 1e-6) and (Abs(VT.Y - (OldTY - 13)) < 1e-6),
      'arrastar superior so anda na vertical');

    { 4. Salvar e reabrir .mcad preserva folha, posicoes e escala }
    Sh.Size := ssA3;
    Sh.Scale := 0.5;
    Json := D.ToJSON;
    Check(D2.LoadFromJSON(Json, Err), 'reabre .mcad com folha: ' + Err);
    Check((D2.SheetCount = 1) and (D2.Sheet(0).Size = ssA3) and (Abs(D2.Sheet(0).Scale - 0.5) < 1e-6),
      'tamanho e escala preservados no .mcad');
    Check((D2.Sheet(0).ViewCount = 4) and (Abs(D2.Sheet(0).View(0).X - VF.X) < 1e-6),
      'posicoes das vistas preservadas no .mcad');

    { 5. Mudar 80 para 100 mm na peca muda a folha sozinha }
    Sh.Size := ssA4;
    Sh.Scale := 1.0;
    Dw1 := CadMakeDrawing(Ms, Sh);
    try
      Check(Dw1.FindViewBounds(VF.Id, B1), 'acha limites da frontal 80 mm');
    finally
      Dw1.Free;
    end;

    S.Clear;
    S.AddLine(0, 0, 100, 0); S.AddLine(100, 0, 100, 50);
    S.AddLine(100, 50, 0, 50); S.AddLine(0, 50, 0, 0);
    RB.Rebuild;
    Ms[0] := RB.Body(0).Mesh;
    Dw2 := CadMakeDrawing(Ms, Sh);
    try
      Check(Dw2.FindViewBounds(VF.Id, B2), 'acha limites da frontal 100 mm');
      Check((B2.MaxX - B2.MinX) > (B1.MaxX - B1.MinX) + 15,
        'mudar 80 para 100 mm amplia a vista na folha');
      SvgFn := GetTempDir + 'test_cad1_sheet.svg';
      DxfFn := GetTempDir + 'test_cad1_sheet.dxf';
      Check(Dw2.SaveSVG(SvgFn, Err) and FileExists(SvgFn), 'exporta SVG da tela');
      Check(Dw2.SaveDXF(DxfFn, Err) and FileExists(DxfFn), 'exporta DXF da tela');
      DeleteFile(SvgFn);
      DeleteFile(DxfFn);
    finally
      Dw2.Free;
    end;

    { 6. Escala fora da norma e detectada }
    Check(not CadIsStandardScale(1.0 / 3.0) and CadIsStandardScale(0.5),
      'detecta escala fora da norma');

    { 7. Um Ctrl+Z desfaz todo o arraste em 1 passo }
    Undo := TCadUndoStack.Create;
    try
      Undo.Reset(D.ToJSON);
      OldX := VF.X;
      Sh.MoveViewWithAlignment(VF.Id, OldX + 3, VF.Y);
      Sh.MoveViewWithAlignment(VF.Id, OldX + 8, VF.Y);
      Sh.MoveViewWithAlignment(VF.Id, OldX + 15, VF.Y);
      Undo.Push(D.ToJSON);
      Check(D2.LoadFromJSON(Undo.Undo, Err) and (Abs(D2.Sheet(0).View(0).X - OldX) < 1e-6),
        'um Ctrl+Z desfaz todo o arraste em 1 passo');
    finally
      Undo.Free;
    end;

    { 8. Corte vazio nao gera segmentos; corte selecionado e movido }
    CadComputeSectionCut(Ms, dvkFront, 0, -30, 100, -30, False, False, EmptySegs, HArea, M1, M2, M3, M4);
    Check(Length(EmptySegs) = 0, 'corte fora da peca retorna vazio');
    Sec := Sh.AddSection(VF.Id, 'A', 0, 25, 100, 25, 220, 140);
    Sh.MoveViewWithAlignment(Sec.Id, 240, 150);
    Check((Abs(Sec.TargetX - 240) < 1e-6) and (Abs(Sec.TargetY - 150) < 1e-6),
      'corte selecionado e movido');
  finally
    RB.Free;
    D2.Free;
    D.Free;
  end;

  WriteLn(Format('test_sheet: %d passaram, %d falharam', [Passed, Failed]));
  if Failed > 0 then Halt(1);
end.
