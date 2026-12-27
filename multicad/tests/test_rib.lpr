program test_rib;
{ MultiCAD: Nervura. Perfil em L (chapa 40 x 5 e parede 5 x 40, 20 mm de
  profundidade, simetrico ao plano Frontal) e uma linha inclinada x + y = 35
  no plano Frontal: a nervura de 2 mm enche o triangulo de catetos 25 entre a
  linha, a chapa e a parede (312,5 mm2 x 2 mm = 625 mm3). Tambem: sentido
  invertido (nao encontra o corpo), esboco fechado recusado, .mcad relido. }
{$mode objfpc}{$H+}{$codepage utf8}
uses {$IFDEF UNIX}cwstring,{$ENDIF} SysUtils, Math, multicad_types, multicad_document, multicad_sketch, multicad_extrude,
  multicad_rebuild, multicad_feature, multicad_rib, multicad_occt;
var
  Checks: Integer = 0;
  D, D2: TCadDocument; RB: TCadRebuilder; S, R: TCadSketch; X: TCadExtrude; F: TCadRib;
  V0, V: Double; Fn, Err: string; I: Integer;

procedure Check(OK: Boolean; const Msg: string);
begin
  Inc(Checks);
  if not OK then raise Exception.Create(Msg);
  WriteLn('ok   ', Msg);
end;

begin
  try
    WriteLn('núcleo: ', BoolToStr(OcctAvailable and (GetEnvironmentVariable('MULTICAD_KERNEL') <> 'pascal'), 'OpenCascade', 'Pascal'));
    D := TCadDocument.Create;
    RB := TCadRebuilder.Create(D);
    try
      D.NewPart;
      S := D.AddSketch('plane:1');
      S.AddLine(0, 0, 40, 0); S.AddLine(40, 0, 40, 5); S.AddLine(40, 5, 5, 5);
      S.AddLine(5, 5, 5, 40); S.AddLine(5, 40, 0, 40); S.AddLine(0, 40, 0, 0);
      X := D.AddExtrude(S.Id, 20);
      X.Dir1.EndCond := ecMidPlane;
      Check(RB.Rebuild = 0, 'perfil em L: ' + X.Message);
      V0 := RB.TotalVolume;
      Check(SameValue(V0, 375 * 20, 1e-3), Format('volume do L (%.3f)', [V0]));
      R := D.AddSketch('plane:1');
      R.AddLine(5, 30, 30, 5);
      F := TCadRib.Create;
      F.SketchId := R.Id;
      F.Thickness := 2;
      D.AddFeature(F);
      if RB.Rebuild <> 0 then
        for I := 0 to D.Count - 1 do WriteLn('  ', D.Feature(I).Name, ' ', Ord(D.Feature(I).State), ' ', D.Feature(I).Message);
      Check(F.State <> fsError, 'nervura sem erro: ' + F.Message);
      V := RB.TotalVolume;
      Check(Abs(V - V0 - 625) < 1.0, Format('nervura acrescenta 625 mm3 (%.3f)', [V - V0]));
      Check(RB.BodyCount = 1, 'nervura unida ao corpo (um corpo só)');
      Check(RB.Body(0).Mesh.IsClosed, 'malha fechada');
      F.Flip := True;
      RB.Rebuild;
      I := RB.Rebuild;
      Check((F.State = fsError) and (Pos('encontra o corpo', F.Message) > 0),
        'sentido invertido não encontra o corpo: ' + F.Message);
      F.Flip := False;
      F.Thickness := 4;
      Check(RB.Rebuild = 0, 'espessura 4 mm: ' + F.Message);
      Check(Abs(RB.TotalVolume - V0 - 1250) < 2.0, Format('espessura dobra o volume (%.3f)', [RB.TotalVolume - V0]));
      Fn := GetTempDir + 'test_rib.mcad';
      Check(D.SaveToFile(Fn, Err), 'gravado: ' + Err);
      D2 := TCadDocument.Create;
      try
        Check(D2.LoadFromFile(Fn, Err), 'relido: ' + Err);
        F := TCadRib(D2.Feature(D2.Count - 1));
        Check((F is TCadRib) and SameValue(F.Thickness, 4) and (F.SketchId = R.Id), 'parâmetros relidos do .mcad');
      finally
        D2.Free;
      end;
      { esboco fechado: recusado }
      R.AddLine(30, 5, 5, 5); R.AddLine(5, 5, 5, 30);
      Check((RB.Rebuild <> 0) and (Pos('aberto', D.Feature(D.Count - 1).Message) > 0),
        'esboço fechado recusado: ' + D.Feature(D.Count - 1).Message);
    finally
      RB.Free;
      D.Free;
    end;
    WriteLn(Format('test_rib: %d conferencias ok', [Checks]));
  except
    on E: Exception do
    begin
      WriteLn('FAIL ', E.Message);
      Halt(1);
    end;
  end;
end.
