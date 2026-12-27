program test_scale;

{$mode objfpc}{$H+}{$codepage utf8}

uses
  {$IFDEF UNIX}cthreads,cwstring,{$ENDIF}
  Classes, SysUtils, Math, fpjson,
  multicad_types, multicad_feature, multicad_document, multicad_refgeom,
  multicad_sketch, multicad_extrude, multicad_scale, multicad_rebuild;

var
  Passed, Failed: Integer;

procedure Check(Cond: Boolean; const Msg: string);
begin
  if Cond then
    Inc(Passed)
  else
  begin
    Inc(Failed);
    WriteLn('FAIL: ', Msg);
  end;
end;

function Near(A, B: Double; Eps: Double = 1e-2): Boolean;
begin
  Result := Abs(A - B) <= Eps;
end;

procedure TestScaleFeatureAndRebuild;
var
  Doc, Reloaded: TCadDocument;
  RB: TCadRebuilder;
  Sk: TCadSketch;
  Ex: TCadExtrude;
  Sc: TCadScale;
  OrigB, CurB, B: TCadBox3;
  C: TCadVec3;
  Err: string;
begin
  Doc := TCadDocument.Create;
  Reloaded := TCadDocument.Create;
  RB := TCadRebuilder.Create(Doc);
  try
    RB.UseOcct := False;
    Doc.NewPart;

    Sk := TCadSketch.Create;
    Sk.PlaneRef := 'plane:' + IntToStr(MCAD_ID_SUPERIOR);
    Sk.AddLine(-10, -15, 10, -15);
    Sk.AddLine(10, -15, 10, 15);
    Sk.AddLine(10, 15, -10, 15);
    Sk.AddLine(-10, 15, -10, -15);
    Doc.AddFeature(Sk);

    Ex := TCadExtrude.Create;
    Ex.SketchId := Sk.Id;
    Ex.Dir1.Depth := 10.0;
    Doc.AddFeature(Ex);

    Sc := TCadScale.Create;
    Sc.Mode := csmProportional;
    Sc.ScaleX := 2.0;
    Sc.ScaleY := 2.0;
    Sc.ScaleZ := 2.0;
    Doc.AddFeature(Sc);

    Check(RB.Rebuild = 0, 'Rebuild sem erros na escala uniforme 200%');
    Check(RB.BodyCount = 1, 'Um corpo após escala');
    B := RB.Body(0).Mesh.Bounds;
    Check(Near(B.Max.X - B.Min.X, 40.0) and Near(B.Max.Y - B.Min.Y, 20.0) and Near(B.Max.Z - B.Min.Z, 60.0),
      'Escala uniforme 200% dobra dimensões (40x20x60 mm)');
    Check(Near(RB.TotalVolume, 20.0 * 10.0 * 30.0 * 8.0, 1.0),
      'Volume escala 8x em 200%');

    { Testa escala por eixos independentes (mm) }
    Sc.Mode := csmAxes;
    Sc.ScaleX := 1.5;
    Sc.ScaleY := 0.5;
    Sc.ScaleZ := 2.0;
    Check(RB.Rebuild = 0, 'Rebuild sem erros na escala por eixos');
    B := RB.Body(0).Mesh.Bounds;
    Check(Near(B.Max.X - B.Min.X, 30.0) and Near(B.Max.Y - B.Min.Y, 5.0) and Near(B.Max.Z - B.Min.Z, 60.0),
      'Escala por eixos (30x5x60 mm)');

    { Testa ScaleSourceBounds (caixa original antes do Redimensionar) }
    Check(RB.ScaleSourceBounds(Sc, OrigB, CurB, C), 'ScaleSourceBounds retorna limites');
    Check(Near(OrigB.Max.X - OrigB.Min.X, 20.0) and Near(OrigB.Max.Y - OrigB.Min.Y, 10.0) and
          Near(OrigB.Max.Z - OrigB.Min.Z, 30.0),
      'OrigBox preserva dimensões originais (20x10x30 mm)');
    Check(Near(CurB.Max.X - CurB.Min.X, 30.0) and Near(CurB.Max.Y - CurB.Min.Y, 5.0) and
          Near(CurB.Max.Z - CurB.Min.Z, 60.0),
      'CurBox reflete dimensões escaladas (30x5x60 mm)');

    { Testa persistência JSON (.mcad) }
    Check(Reloaded.LoadFromJSON(Doc.ToJSON, Err), 'Recarregar .mcad com TCadScale: ' + Err);
    Sc := TCadScale(Reloaded.FindById(Sc.Id));
    Check((Sc <> nil) and (Sc.Mode = csmAxes) and Near(Sc.ScaleX, 1.5) and
          Near(Sc.ScaleY, 0.5) and Near(Sc.ScaleZ, 2.0),
      'Parâmetros de TCadScale preservados no JSON');

    { Validação de limites }
    Sc.ScaleX := 0.0;
    Check(Sc.Validate <> '', 'Rejeita escala <= 0.001');
  finally
    RB.Free;
    Reloaded.Free;
    Doc.Free;
  end;
end;

begin
  Passed := 0;
  Failed := 0;
  TestScaleFeatureAndRebuild;
  WriteLn(Format('test_scale: %d passed, %d failed', [Passed, Failed]));
  if Failed > 0 then Halt(1);
end.
