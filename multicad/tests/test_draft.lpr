program test_draft;
{ MultiCAD: Inclinacao (angulo de saida) pelo OpenCascade.
  Bloco 20 x 20 x 10 com as 4 laterais inclinadas a 5 graus a partir da base
  (plano neutro): vira um tronco de piramide com o volume exato; invertendo a
  direcao, o tronco abre para o outro lado; o .mcad guarda os parametros. }
{$mode objfpc}{$H+}{$codepage utf8}
uses {$IFDEF UNIX}cwstring,{$ENDIF} SysUtils, Math, multicad_types, multicad_document, multicad_sketch, multicad_extrude,
  multicad_rebuild, multicad_feature, multicad_draft, multicad_occt;
var
  Checks: Integer = 0;
  D, D2: TCadDocument; RB: TCadRebuilder; S: TCadSketch; X: TCadExtrude; F: TCadDraft;
  T, A1, A2, VIn, VOut, V: Double; Fn, Err: string; Fi: Integer;

procedure Check(OK: Boolean; const Msg: string);
begin
  Inc(Checks);
  if not OK then raise Exception.Create(Msg);
  WriteLn('ok   ', Msg);
end;

function Frustum(A, B, H: Double): Double;
begin
  Result := H / 3 * (A * A + B * B + A * B);
end;

begin
  try
    if not OcctAvailable or not OcctDraftAvailable then
    begin
      WriteLn('test_draft: sem a ponte do OpenCascade com mcad_draft (pulado)');
      Exit;
    end;
    D := TCadDocument.Create;
    RB := TCadRebuilder.Create(D);
    try
      D.NewPart;
      S := D.AddSketch('plane:2');
      S.AddLine(0, 0, 20, 0); S.AddLine(20, 0, 20, 20); S.AddLine(20, 20, 0, 20); S.AddLine(0, 20, 0, 0);
      X := D.AddExtrude(S.Id, 10);
      Check(RB.Rebuild = 0, 'bloco 20x20x10: ' + X.Message);
      F := TCadDraft.Create;
      F.Angle := 5;
      F.Neutral := 'face:' + X.Name + '/inicio';
      F.Faces := ['face:' + X.Name + '/lat:1', 'face:' + X.Name + '/lat:2', 'face:' + X.Name + '/lat:3',
        'face:' + X.Name + '/lat:4'];
      D.AddFeature(F);
      if RB.Rebuild <> 0 then
        for Fi := 0 to D.Count - 1 do WriteLn('  ', D.Feature(Fi).Name, ' ', Ord(D.Feature(Fi).State), ' ', D.Feature(Fi).Message);
      Check(F.State = fsOk, 'inclinação sem erro: ' + F.Message);
      T := 10 * Tan(DegToRad(5));
      A1 := Frustum(20, 20 - 2 * T, 10);
      A2 := Frustum(20, 20 + 2 * T, 10);
      V := RB.TotalVolume;
      Check(SameValue(V, A1, 1e-3) or SameValue(V, A2, 1e-3),
        Format('volume de tronco de pirâmide (%.4f; esperado %.4f ou %.4f)', [V, A1, A2]));
      Check(RB.Body(0).Mesh.IsClosed and OcctValid(RB.BodyShape(0)), 'sólido válido e fechado');
      VIn := V;
      F.Reverse := True;
      Check(RB.Rebuild = 0, 'inclinação invertida sem erro: ' + F.Message);
      VOut := RB.TotalVolume;
      Check(SameValue(VIn + VOut, A1 + A2, 1e-3), Format('invertida abre para o outro lado (%.4f)', [VOut]));
      Fn := GetTempDir + 'test_draft.mcad';
      Check(D.SaveToFile(Fn, Err), 'gravado: ' + Err);
      D2 := TCadDocument.Create;
      try
        Check(D2.LoadFromFile(Fn, Err), 'relido: ' + Err);
        F := TCadDraft(D2.Feature(D2.Count - 1));
        Check((F is TCadDraft) and SameValue(F.Angle, 5) and F.Reverse and (Length(F.Faces) = 4) and
          (F.Neutral = 'face:' + X.Name + '/inicio'), 'parâmetros relidos do .mcad');
      finally
        D2.Free;
      end;
      F := TCadDraft.Create;
      F.Angle := 50;
      Check(F.Validate <> '', 'ângulo de 50 graus recusado');
      F.Free;
    finally
      RB.Free;
      D.Free;
    end;
    WriteLn(Format('test_draft: %d conferencias ok', [Checks]));
  except
    on E: Exception do
    begin
      WriteLn('FAIL ', E.Message);
      Halt(1);
    end;
  end;
end.
