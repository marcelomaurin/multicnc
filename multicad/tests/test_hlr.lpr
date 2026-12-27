program test_hlr;

{ CAD2: testes de remocao de linhas ocultas, linhas de centro, corte com
  hachura a 45 graus, cilindro sem linhas de faceta e desempenho (<3s para 50k tri). }

{$mode objfpc}{$H+}{$codepage utf8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  Classes, SysUtils, Math,
  multicad_types, multicad_document, multicad_sketch, multicad_extrude,
  multicad_hole, multicad_rebuild, multicad_mesh, multicad_sheet,
  multicad_hlr, multicad_drawing;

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

function MakeCylinderMesh(R, H: Double; Segs: Integer): TCadMesh;
var
  I, B0, T0, BC, TC, N2, F1, F2, F3: Integer;
  A1: Double;
begin
  Result := TCadMesh.Create;
  F1 := Result.AddPlaneFace('Bot', V3(0, 0, 0), V3(0, -1, 0));
  F2 := Result.AddPlaneFace('Top', V3(0, H, 0), V3(0, 1, 0));
  F3 := Result.AddPlaneFace('Side', V3(R, 0, 0), V3(1, 0, 0));
  BC := Result.AddVertex(V3(0, 0, 0));
  TC := Result.AddVertex(V3(0, H, 0));
  for I := 0 to Segs - 1 do
  begin
    A1 := I * 2 * Pi / Segs;
    Result.AddVertex(V3(R * Cos(A1), 0, R * Sin(A1)));
    Result.AddVertex(V3(R * Cos(A1), H, R * Sin(A1)));
  end;
  for I := 0 to Segs - 1 do
  begin
    B0 := 2 + I * 2;
    T0 := B0 + 1;
    N2 := ((I + 1) mod Segs) * 2;
    Result.AddTri(BC, 2 + N2, B0, F1);
    Result.AddTri(TC, T0, 3 + N2, F2);
    Result.AddTri(B0, 2 + N2, 3 + N2, F3);
    Result.AddTri(B0, 3 + N2, T0, F3);
  end;
end;

var
  D: TCadDocument;
  S, Sk2: TCadSketch;
  E, Ex2: TCadExtrude;
  RB: TCadRebuilder;
  Ms: array of TCadMesh;
  Segs: THlrSegs;
  MinX, MinY, MaxX, MaxY, HArea, Dist: Double;
  I, NVis, NHid, NCen, NHat, BigN: Integer;
  Cyl, BigM: TCadMesh;
  T0: QWord;
  Elapsed: QWord;
  Sh: TCadSheet;
  Dw: TCadDrawing;
  DxfFn, Err: string;
  SL: TStringList;
  HasOculta, HasCentro, HasCorte, HasHachura: Boolean;
  SvgFn: string;
  DxfLineCnt, SvgLineCnt, K2: Integer;
  H1, H2: Double;
begin
  { 1. Cubo de frente: 4 linhas visiveis, nenhuma oculta }
  D := TCadDocument.Create;
  RB := TCadRebuilder.Create(D);
  try
    S := D.AddSketch('plane:1', 'Cubo');
    S.AddLine(0, 0, 20, 0); S.AddLine(20, 0, 20, 20);
    S.AddLine(20, 20, 0, 20); S.AddLine(0, 20, 0, 0);
    E := D.AddExtrude(S.Id, 20, False);
    RB.Rebuild;
    SetLength(Ms, 1);
    Ms[0] := RB.Body(0).Mesh;
    CadComputeViewHLR(Ms, dvkFront, True, Segs, MinX, MinY, MaxX, MaxY);
    NVis := 0; NHid := 0;
    for I := 0 to High(Segs) do
      if Segs[I].Layer = 'VISIVEL' then Inc(NVis)
      else if Segs[I].Layer = 'OCULTA' then Inc(NHid);
    Check((NVis = 4) and (NHid = 0),
      Format('cubo de frente: 4 visiveis (%d), 0 ocultas (%d)', [NVis, NHid]));
  finally
    RB.Free;
    D.Free;
  end;

  { 2. Bloco 60 x 30 x 20 com furo de 10 pelo Z }
  D := TCadDocument.Create;
  RB := TCadRebuilder.Create(D);
  try
    S := D.AddSketch('plane:1', 'Bloco');
    S.AddLine(0, 0, 60, 0); S.AddLine(60, 0, 60, 30);
    S.AddLine(60, 30, 0, 30); S.AddLine(0, 30, 0, 0);
    S.AddCircle(30, 15, 5);
    E := D.AddExtrude(S.Id, 20, False);
    RB.Rebuild;
    SetLength(Ms, 1);
    Ms[0] := RB.Body(0).Mesh;

    { Frontal: circulo visivel e 2 linhas de centro exatas }
    CadComputeViewHLR(Ms, dvkFront, True, Segs, MinX, MinY, MaxX, MaxY);
    NVis := 0; NHid := 0; NCen := 0;
    for I := 0 to High(Segs) do
      if Segs[I].Layer = 'VISIVEL' then Inc(NVis)
      else if Segs[I].Layer = 'OCULTA' then Inc(NHid)
      else if Segs[I].Layer = 'CENTRO' then Inc(NCen);
    Check((NVis > 10) and (NCen = 2),
      Format('bloco com furo frontal: visiveis=%d centro=%d (esperado 2)', [NVis, NCen]));

    { Superior: exatas 2 ocultas a 10 mm e 1 linha de centro }
    CadComputeViewHLR(Ms, dvkTop, True, Segs, MinX, MinY, MaxX, MaxY);
    NHid := 0; NCen := 0; H1 := 0; H2 := 0;
    for I := 0 to High(Segs) do
      if Segs[I].Layer = 'OCULTA' then
      begin
        Inc(NHid);
        if NHid = 1 then H1 := Segs[I].X1
        else if NHid = 2 then H2 := Segs[I].X1;
      end
      else if Segs[I].Layer = 'CENTRO' then Inc(NCen);
    Dist := Abs(H2 - H1);
    Check((NHid = 2) and (Abs(Dist - 10.0) < 0.02) and (NCen = 1),
      Format('superior: ocultas=%d (dist=%.3f mm) centro=%d', [NHid, Dist, NCen]));

    { Lateral: exatas 2 ocultas a 10 mm e 1 linha de centro }
    CadComputeViewHLR(Ms, dvkLeft, True, Segs, MinX, MinY, MaxX, MaxY);
    NHid := 0; NCen := 0; H1 := 0; H2 := 0;
    for I := 0 to High(Segs) do
      if Segs[I].Layer = 'OCULTA' then
      begin
        Inc(NHid);
        if NHid = 1 then H1 := Segs[I].Y1
        else if NHid = 2 then H2 := Segs[I].Y1;
      end
      else if Segs[I].Layer = 'CENTRO' then Inc(NCen);
    Dist := Abs(H2 - H1);
    Check((NHid = 2) and (Abs(Dist - 10.0) < 0.02) and (NCen = 1),
      Format('lateral: ocultas=%d (dist=%.3f mm) centro=%d', [NHid, Dist, NCen]));

    { Isometrica: 0 linhas de centro }
    CadComputeViewHLR(Ms, dvkIso, False, Segs, MinX, MinY, MaxX, MaxY);
    NCen := 0;
    for I := 0 to High(Segs) do
      if Segs[I].Layer = 'CENTRO' then Inc(NCen);
    Check(NCen = 0, Format('isometrica: 0 centro (%d)', [NCen]));

    { 3. Corte horizontal pelo centro do furo: (60 - 10) x 20 = 1000 mm2 }
    CadComputeSectionCut(Ms, dvkFront, 0, 15, 60, 15, False, False,
      Segs, HArea, MinX, MinY, MaxX, MaxY);
    NHat := 0;
    NVis := 0;
    HasOculta := False;
    for I := 0 to High(Segs) do
    begin
      if Segs[I].Layer = 'HACHURA' then Inc(NHat)
      else if Segs[I].Layer = 'VISIVEL' then
      begin
        Inc(NVis);
        if (Abs(Segs[I].X2 - Segs[I].X1) > 0.5) and (Abs(Segs[I].Y2 - Segs[I].Y1) > 0.5) then
          HasOculta := True;
      end;
    end;
    Check((NHat > 0) and (Abs(HArea - 1000.0) < 40.0),
      Format('corte horizontal soma ~1000 mm2 (obtido %.1f mm2, hachuras=%d)', [HArea, NHat]));
    Check((NVis <= 90) and not HasOculta,
      Format('corte sem diagonais internas (visiveis=%d)', [NVis]));

    { 4. Camadas no DXF }
    Sh := D.AddSheet('Folha 1');
    CadInitDefaultSheet(Ms, Sh, 'Bloco', D.MaterialData.Name);
    Sh.AddSection(Sh.View(0).Id, 'A', 0, 15, 60, 15, 220, 140);
    Dw := CadMakeDrawing(Ms, Sh);
    try
      DxfFn := GetTempDir + 'test_cad2_layers.dxf';
      Check(Dw.SaveDXF(DxfFn, Err) and FileExists(DxfFn), 'DXF CAD2 gravado: ' + Err);
      SL := TStringList.Create;
      try
        SL.LoadFromFile(DxfFn);
        HasOculta := Pos('OCULTA', SL.Text) > 0;
        HasCentro := Pos('CENTRO', SL.Text) > 0;
        HasCorte := Pos('CORTE', SL.Text) > 0;
        HasHachura := Pos('HACHURA', SL.Text) > 0;
        Check(HasOculta and HasCentro and HasCorte and HasHachura,
          'DXF contem camadas OCULTA, CENTRO, CORTE e HACHURA');
      finally
        SL.Free;
      end;
      DeleteFile(DxfFn);
      SvgFn := GetTempDir + 'test_cad2_layers.svg';
      Check(Dw.SaveSVG(SvgFn, Err) and FileExists(SvgFn), 'SVG CAD2 gravado: ' + Err);
      SL := TStringList.Create;
      try
        SL.LoadFromFile(SvgFn);
        SvgLineCnt := 0;
        for K2 := 0 to SL.Count - 1 do
          if Pos('<line ', SL[K2]) > 0 then Inc(SvgLineCnt);
        Check(SvgLineCnt = Length(Dw.Lines),
          Format('SVG tem exatamente as %d linhas da tela (obtido %d)', [Length(Dw.Lines), SvgLineCnt]));
      finally
        SL.Free;
      end;
      DeleteFile(SvgFn);
    finally
      Dw.Free;
    end;
  finally
    RB.Free;
    D.Free;
  end;

  { 4b. Placa com 4 furos de 8 mm e 1 furo de 2,4 mm -> exatas 10 linhas de centro }
  D := TCadDocument.Create;
  RB := TCadRebuilder.Create(D);
  try
    S := D.AddSketch('plane:1', 'Placa5Furos');
    S.AddLine(0, 0, 100, 0); S.AddLine(100, 0, 100, 60);
    S.AddLine(100, 60, 0, 60); S.AddLine(0, 60, 0, 0);
    S.AddCircle(15, 15, 4.0); S.AddCircle(85, 15, 4.0);
    S.AddCircle(85, 45, 4.0); S.AddCircle(15, 45, 4.0);
    S.AddCircle(50, 30, 1.2);
    E := D.AddExtrude(S.Id, 10, False);
    RB.Rebuild;
    SetLength(Ms, 1);
    Ms[0] := RB.Body(0).Mesh;
    CadComputeViewHLR(Ms, dvkFront, True, Segs, MinX, MinY, MaxX, MaxY);
    NCen := 0;
    for I := 0 to High(Segs) do
      if Segs[I].Layer = 'CENTRO' then Inc(NCen);
    Check(NCen = 10, Format('placa com 5 furos: exatas 10 linhas de centro (%d)', [NCen]));
  finally
    RB.Free;
    D.Free;
  end;

  { 5. Cilindro mostra contorno sem linhas de faceta }
  Cyl := MakeCylinderMesh(15, 40, 36);
  try
    SetLength(Ms, 1);
    Ms[0] := Cyl;
    CadComputeViewHLR(Ms, dvkFront, False, Segs, MinX, MinY, MaxX, MaxY);
    NVis := 0; NCen := 0;
    for I := 0 to High(Segs) do
      if Segs[I].Layer = 'VISIVEL' then Inc(NVis)
      else if Segs[I].Layer = 'CENTRO' then Inc(NCen);
    Check((NVis < 80) and (NCen = 1),
      Format('cilindro de lado: sem facetas (vis=%d) e 1 eixo de centro (%d)', [NVis, NCen]));
    CadComputeViewHLR(Ms, dvkTop, False, Segs, MinX, MinY, MaxX, MaxY);
    NCen := 0;
    for I := 0 to High(Segs) do
      if Segs[I].Layer = 'CENTRO' then Inc(NCen);
    Check(NCen = 2, Format('cilindro de topo: 2 linhas de centro (%d)', [NCen]));
  finally
    Cyl.Free;
  end;

  { 6. Virar setas do corte em peca assimetrica mostra o que esta do outro lado }
  D := TCadDocument.Create;
  try
    S := D.AddSketch('plane:1', 'Base');
    S.AddLine(0, 0, 40, 0); S.AddLine(40, 0, 40, 20);
    S.AddLine(40, 20, 0, 20); S.AddLine(0, 20, 0, 0);
    E := D.AddExtrude(S.Id, 20, False);
    Sk2 := D.AddSketch('plane:1', 'Ressalto');
    Sk2.AddLine(25, 4, 35, 4); Sk2.AddLine(35, 4, 35, 16);
    Sk2.AddLine(35, 16, 25, 16); Sk2.AddLine(25, 16, 25, 4);
    Ex2 := D.AddExtrude(Sk2.Id, 30, False);
    RB := TCadRebuilder.Create(D);
    try
      RB.Rebuild;
      SetLength(Ms, RB.BodyCount);
      for I := 0 to RB.BodyCount - 1 do Ms[I] := RB.Body(I).Mesh;
      CadComputeSectionCut(Ms, dvkFront, 20, -5, 20, 25, False, True,
        Segs, HArea, MinX, MinY, MaxX, MaxY);
      NHat := 0;
      for I := 0 to High(Segs) do if Segs[I].Layer = 'VISIVEL' then Inc(NHat);
      CadComputeSectionCut(Ms, dvkFront, 20, -5, 20, 25, True, True,
        Segs, HArea, MinX, MinY, MaxX, MaxY);
      NVis := 0;
      for I := 0 to High(Segs) do if Segs[I].Layer = 'VISIVEL' then Inc(NVis);
      Check(NHat <> NVis,
        Format('virar setas em peca assimetrica muda a vista (%d vs %d)', [NHat, NVis]));
    finally
      RB.Free;
    end;
  finally
    D.Free;
  end;

  { 7. 50 mil triangulos em menos de 3 s }
  BigM := MakeCylinderMesh(20, 50, 12500);
  try
    BigN := BigM.TriCount;
    SetLength(Ms, 1);
    Ms[0] := BigM;
    T0 := GetTickCount64;
    CadComputeViewHLR(Ms, dvkFront, True, Segs, MinX, MinY, MaxX, MaxY);
    Elapsed := GetTickCount64 - T0;
    Check((BigN >= 50000) and (Elapsed < 3000),
      Format('%d triangulos em %d ms (< 3000 ms)', [BigN, Elapsed]));
  finally
    BigM.Free;
  end;

  WriteLn(Format('test_hlr: %d passaram, %d falharam', [Passed, Failed]));
  if Failed > 0 then Halt(1);
end.
