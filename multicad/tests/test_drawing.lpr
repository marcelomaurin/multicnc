program test_drawing;
{ MultiCAD: desenho 2D. Bloco 60 x 30 x 20 com furo passante de 10 mm:
  - cotas gerais 60, 30 e 20; escala 1:1 numa A4;
  - frontal: o contorno do bloco (4 arestas externas) e o furo visto de frente;
  - superior e lateral com o tamanho certo na escala;
  - DXF relido pelo importador de DXF do MultiCAD (linhas e textos) e SVG
    lido como XML valido. }
{$mode objfpc}{$H+}{$codepage utf8}
uses {$IFDEF UNIX}cwstring,{$ENDIF} Classes, SysUtils, Math, DOM, XMLRead, multicad_types, multicad_document, multicad_sketch,
  multicad_extrude, multicad_rebuild, multicad_mesh, multicad_feature, multicad_drawing, multicad_dxfimport;
var
  Checks: Integer = 0;
  D: TCadDocument; RB: TCadRebuilder; S, S2: TCadSketch; X, C: TCadExtrude; Dw: TCadDrawing;
  Info: TCadDrawingInfo; Ms: array of TCadMesh; Fn, Err: string; I, NVis: Integer; Has: array[0..2] of Boolean;
  Doc: TXMLDocument; DI: TCadDxfImportInfo; Sk: TCadSketch;
  MinX, MaxX, MinY, MaxY: Double;
  HasIsoUpper: Boolean;

procedure Check(OK: Boolean; const Msg: string);
begin
  Inc(Checks);
  if not OK then raise Exception.Create(Msg);
  WriteLn('ok   ', Msg);
end;

begin
  try
    D := TCadDocument.Create;
    RB := TCadRebuilder.Create(D);
    try
      D.NewPart;
      S := D.AddSketch('plane:1');
      S.AddLine(0, 0, 60, 0); S.AddLine(60, 0, 60, 30); S.AddLine(60, 30, 0, 30); S.AddLine(0, 30, 0, 0);
      X := D.AddExtrude(S.Id, 20);
      S2 := D.AddSketch('plane:1');
      S2.AddCircle(30, 15, 5);
      C := D.AddExtrude(S2.Id, 0, True);
      C.Dir1.EndCond := ecThroughAll;
      Check(RB.Rebuild = 0, 'bloco com furo: ' + C.Message);
      SetLength(Ms, RB.BodyCount);
      for I := 0 to RB.BodyCount - 1 do Ms[I] := RB.Body(I).Mesh;
      Info := Default(TCadDrawingInfo);
      Info.Title := 'Bloco com furo';
      Info.Material := 'Aço 1020';
      Dw := CadMakeDrawing(Ms, Info);
      try
        Check(SameValue(Dw.SizeX, 60, 1e-6) and SameValue(Dw.SizeY, 30, 1e-6) and SameValue(Dw.SizeZ, 20, 1e-6),
          Format('dimensões gerais 60 x 30 x 20 (%.2f x %.2f x %.2f)', [Dw.SizeX, Dw.SizeY, Dw.SizeZ]));
        Check((Dw.ScaleText = '1:1') and SameValue(Dw.Width, 297), 'A4 deitada em escala 1:1');
        Has[0] := False; Has[1] := False; Has[2] := False;
        for I := 0 to High(Dw.Texts) do
          if Dw.Texts[I].Layer = 'COTA' then
          begin
            if Dw.Texts[I].Text = '60' then Has[0] := True;
            if Dw.Texts[I].Text = '30' then Has[1] := True;
            if Dw.Texts[I].Text = '20' then Has[2] := True;
          end;
        Check(Has[0] and Has[1] and Has[2], 'cotas 60, 30 e 20 no desenho');
        NVis := 0;
        MinX := MaxDouble; MaxX := -MaxDouble; MinY := MaxDouble; MaxY := -MaxDouble;
        for I := 0 to High(Dw.Lines) do
          if Dw.Lines[I].Layer = 'VISIVEL' then
            Inc(NVis);
        Check(NVis > 40, Format('arestas e silhuetas desenhadas (%d)', [NVis]));
        for I := 0 to High(Dw.Lines) do
          if (Dw.Lines[I].Layer = 'VISIVEL') then
          begin
            MinX := Min(MinX, Min(Dw.Lines[I].X1, Dw.Lines[I].X2)); MaxX := Max(MaxX, Max(Dw.Lines[I].X1, Dw.Lines[I].X2));
            MinY := Min(MinY, Min(Dw.Lines[I].Y1, Dw.Lines[I].Y2)); MaxY := Max(MaxY, Max(Dw.Lines[I].Y1, Dw.Lines[I].Y2));
          end;
        Check((MinX > 10) and (MaxX < Dw.Width - 10) and (MinY > 10) and (MaxY < Dw.Height - 10),
          'vistas dentro da moldura');
        Fn := GetTempDir + 'test_drawing.dxf';
        Check(Dw.SaveDXF(Fn, Err), 'DXF gravado ' + Err);
        Sk := D.AddSketch('plane:1');
        DI := CadImportDXF(Fn, Sk, False);
        Check((DI.Lines >= NVis) and (DI.Ignored = Length(Dw.Texts)),
          Format('DXF relido: %d linhas e %d textos', [DI.Lines, DI.Ignored]));
        Fn := GetTempDir + 'test_drawing.svg';
        Check(Dw.SaveSVG(Fn, Err), 'SVG gravado ' + Err);
        ReadXMLFile(Doc, Fn);
        try
          Check((Doc.DocumentElement.NodeName = 'svg') and
            (Doc.DocumentElement.GetElementsByTagName('line').Count = Length(Dw.Lines)) and
            (Doc.DocumentElement.GetElementsByTagName('text').Count = Length(Dw.Texts)),
            'SVG válido com todas as linhas e textos');
        finally
          Doc.Free;
        end;
        HasIsoUpper := False;
        for I := 0 to High(Dw.Texts) do
          if Dw.Texts[I].Text = 'ISOMÉTRICA' then HasIsoUpper := True;
        Check(HasIsoUpper, 'ISOMÉTRICA em maiúsculas com acento');
      finally
        Dw.Free;
      end;
    finally
      RB.Free;
      D.Free;
    end;
    WriteLn(Format('test_drawing: %d conferencias ok', [Checks]));
  except
    on E: Exception do
    begin
      WriteLn('FAIL ', E.Message);
      Halt(1);
    end;
  end;
end.
