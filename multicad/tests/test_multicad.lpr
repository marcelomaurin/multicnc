program test_multicad;

{ MultiCAD - testes do nucleo (sem LCL). Fase 0: tipos e planos, unidades e
  expressoes, materiais, Ids persistentes, JSON .mcad, validacao das
  operacoes, malha rotulada (solda, malha fechada, volume) e ICadKernel. }

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}cthreads,cwstring,{$ENDIF}
  SysUtils, Classes, Math, fpjson, multicad_types, multicad_units, multicad_materials,
  multicad_feature, multicad_refgeom, multicad_sketch, multicad_extrude,
  multicad_document, multicad_mesh, multicad_kernel, multicad_solver,
  multicad_profile, multicad_triangulate, multicad_sweep, multicad_bridge, multicad_csg, multicad_revolve, multicad_rebuild,
  multicad_camera, multicad_depthdrag, multicad_softrender, multicad_sketchtools, multicad_export,
  multicad_measure, multicad_textures, multicad_undo, multicad_threads, multicad_hole,
  multicad_pattern, multicad_blend, multicad_blendgeom, multicad_occt, multicad_import, multislicer_types, multislicer_mesh, multislicer_stl,
  multicad_threadgeom, multicad_threadop, multicad_gears, multicad_gear, multicad_generatedmesh, multicad_sweepop,
  multicad_text3d, multicad_dxfimport, multicad_aireview;

var
  Passed, Failed: Integer;

procedure Check(Cond: Boolean; const What: string);
begin
  if Cond then
    Inc(Passed)
  else
  begin
    Inc(Failed);
    Writeln('FALHOU: ', What);
  end;
end;

function Near(A, B: Double; Tol: Double = 1E-9): Boolean;
begin
  Result := Abs(A - B) <= Tol;
end;

function NearV(const A, B: TCadVec3; Tol: Double = 1E-9): Boolean;
begin
  Result := VDist(A, B) <= Tol;
end;

{ ---------- tipos e planos ---------- }

procedure TestFrames;
var
  F: TCadFrame;
  P: TCadVec3;
  L: TCadVec2;
  M, MI: TCadMat4;
begin
  F := StdFrame(spFrontal);
  Check(NearV(F.Normal, V3(0, 0, 1)) and NearV(F.XDir, V3(1, 0, 0)) and NearV(F.YDir, V3(0, 1, 0)),
    'Plano Frontal: normal +Z, x +X, y +Y');
  F := StdFrame(spSuperior);
  Check(NearV(F.Normal, V3(0, 1, 0)) and NearV(F.XDir, V3(1, 0, 0)) and NearV(F.YDir, V3(0, 0, -1)),
    'Plano Superior: normal +Y, x +X, y -Z');
  F := StdFrame(spLateral);
  Check(NearV(F.Normal, V3(1, 0, 0)) and NearV(F.XDir, V3(0, 0, -1)) and NearV(F.YDir, V3(0, 1, 0)),
    'Plano Lateral: normal +X, x -Z, y +Y');
  Check(FrameValid(StdFrame(spFrontal)) and FrameValid(StdFrame(spSuperior)) and
    FrameValid(StdFrame(spLateral)), 'planos padrao ortonormais e destros');

  F := StdFrame(spSuperior);
  P := FrameToWorld(F, V2(10, 20));
  Check(NearV(P, V3(10, 0, -20)), 'ponto (10,20) no Superior vai para (10,0,-20)');
  L := FrameToLocal(F, P);
  Check(Near(L.X, 10) and Near(L.Y, 20), 'ida e volta no referencial');
  Check(Near(FrameDistance(FrameOffset(F, 15), V3(0, 0, 0)), -15), 'plano deslocado 15 mm');

  F := FrameFromNormal(V3(1, 2, 3), V3(0, 0, -1));
  Check(FrameValid(F), 'referencial de face com normal -Z valido');
  Check(NearV(F.XDir, V3(1, 0, 0)), 'face: x = projecao do X global');
  F := FrameFromNormal(V3(0, 0, 0), V3(1, 0, 0));
  Check(FrameValid(F) and NearV(F.XDir, V3(0, 0, 1)), 'face com normal X usa o Z global como x');

  M := MatMul(MatTranslate(5, 6, 7), MatRotate(V3(0, 0, 1), 90));
  P := MatPoint(M, V3(1, 0, 0));
  Check(NearV(P, V3(5, 7, 7), 1E-12), 'rotacao de 90 graus em Z e translacao');
  MI := MatRigidInverse(M);
  Check(NearV(MatPoint(MI, P), V3(1, 0, 0), 1E-12), 'inversa rigida');
end;

{ ---------- unidades e expressoes ---------- }

type
  TVars = class
    function Resolve(const AName: string; out AValue: Double): Boolean;
  end;

function TVars.Resolve(const AName: string; out AValue: Double): Boolean;
begin
  Result := SameText(AName, 'D1@Esboço1') or SameText(AName, 'Largura');
  if SameText(AName, 'Largura') then
    AValue := 80
  else
    AValue := 50;
end;

procedure TestUnits;
var
  V: Double;
  E: string;
  R: TVars;
begin
  Check(Near(CadEval('80/2'), 40), '80/2 = 40');
  Check(Near(CadEval('1in'), 25.4), '1in = 25,4 mm');
  Check(Near(CadEval('2"'), 50.8), '2" = 50,8 mm');
  Check(Near(CadEval('12,5'), 12.5), 'virgula decimal');
  Check(Near(CadEval('1.5cm + 3mm'), 18), 'cm + mm');
  Check(Near(CadEval('0.1 m'), 100), 'metro');
  Check(Near(CadEval('-(2+3)*4'), -20), 'parenteses e menos unario');
  Check(Near(CadEval('2^3'), 8), 'potencia');
  Check(Near(CadEval('sqrt(16) + abs(-1)'), 5), 'sqrt e abs');
  Check(Near(CadEval('30', vkAngle), 30), 'angulo em graus');
  Check(Near(CadEval('pi rad', vkAngle), 180, 1E-9), 'pi rad = 180 graus');
  Check(Near(CadEval('cos(60)', vkNumber), 0.5, 1E-12), 'cos em graus');
  Check(Near(CadEval('1e-3'), 0.001), 'notacao cientifica');
  Check(not CadTryEval('2+', V, E), 'expressao incompleta recusada');
  Check(E <> '', 'mensagem de erro preenchida');
  Check(not CadTryEval('abc', V, E), 'variavel desconhecida recusada');
  Check(not CadTryEval('10/0', V, E), 'divisao por zero recusada');
  Check(not CadTryEval('5 kg', V, E), 'unidade desconhecida recusada');
  Check(not CadTryEval('5 deg', V, E, vkLength), 'angulo em comprimento recusado');
  Check(not CadTryEval('', V, E), 'expressao vazia recusada');
  R := TVars.Create;
  try
    Check(Near(CadEval('D1@Esboço1 + 5', vkLength, @R.Resolve), 55), 'variavel D1@Esboço1');
    Check(Near(CadEval('Largura/2', vkLength, @R.Resolve), 40), 'variavel global');
  finally
    R.Free;
  end;
  Check(CadFmt(40) = '40', 'formato sem zeros');
  Check(CadFmt(12.345, 2) = '12.35', 'formato 2 casas com ponto');
  Check(CadFmt(-0.0001, 2) = '0', 'sem -0');
  Check(CadFmtLength(25.4) = '25.4 mm', 'formato mm');
end;

{ ---------- materiais ---------- }

procedure TestMaterials;
var
  M: TCadMaterial;
  Fn, E: string;
  SL: TStringList;
  N: Integer;
begin
  Check(CadMaterialCount >= 12, 'biblioteca com 12 materiais');
  Check(CadFindMaterial('Aço 1020', M) and Near(M.Density, 7870), 'aço 1020: 7870 kg/m3');
  Check(CadFindMaterial('alumínio 6061-T6', M), 'busca sem diferenciar maiusculas');
  Check(Near(CadMassKg(M, 1E6), 2.7, 1E-12), '1000 cm3 de aluminio = 2,7 kg');
  Check(not CadFindMaterial('Unobtainium', M), 'material inexistente');

  N := CadMaterialCount;
  Fn := GetTempDir + 'mcad_materials_test.json';
  SL := TStringList.Create;
  try
    SL.Text := '[{"name":"Bronze TM23","density":8800,"e_gpa":100,"poisson":0.34},' +
      '{"name":"Aço 1020","density":7900,"e_gpa":200,"poisson":0.29}]';
    SL.SaveToFile(Fn);
    Check(CadLoadMaterials(Fn, E), 'carrega materiais do arquivo: ' + E);
    Check(CadMaterialCount = N + 1, 'acrescenta so o novo material');
    Check(CadFindMaterial('Aço 1020', M) and Near(M.Density, 7900), 'substitui pelo nome');
    SL.Text := '[{"name":"Sem densidade"}]';
    SL.SaveToFile(Fn);
    Check(not CadLoadMaterials(Fn, E) and (CadMaterialCount = N + 1),
      'arquivo invalido recusado sem alterar a biblioteca');
  finally
    SL.Free;
    DeleteFile(Fn);
  end;
end;

{ ---------- documento, Ids e JSON ---------- }

procedure TestDocument;
var
  D, D2: TCadDocument;
  S: TCadSketch;
  X, C: TCadExtrude;
  J1, J2, E, Fn: string;
  V: Double;
  I: Integer;
  Ids: array of Integer;
begin
  D := TCadDocument.Create;
  D2 := TCadDocument.Create;
  try
    Check(D.Count = 4, 'documento novo: 3 planos + origem');
    Check((D.StdPlane(spFrontal).Id = MCAD_ID_FRONTAL) and
      (D.StdPlane(spSuperior).Id = MCAD_ID_SUPERIOR) and
      (D.StdPlane(spLateral).Id = MCAD_ID_LATERAL), 'Ids fixos dos planos padrao');
    Check(D.FindById(MCAD_ID_ORIGIN).Kind = cfOrigin, 'origem com Id 4');
    Check(D.StdPlane(spFrontal).Name = 'Plano Frontal', 'nome do plano em portugues');

    S := D.AddSketch('plane:1');
    Check(S.Name = 'Esboço1', 'nome automatico Esboço1');
    I := S.AddRectangle(0, 0, 80, 50);
    Check((S.EntityCount = 4) and (S.EntityIndex(I + 3) = 3), 'retangulo com 4 linhas de Ids seguidos');
    Check(S.ConstraintCount = 8, 'retangulo com 4 coincidentes, 2 horizontais e 2 verticais');
    S.AddDimension(ckHorizontalDistance, I, 1, I, 2, 80);
    S.AddDimension(ckVerticalDistance, I + 1, 1, I + 1, 2, 50);
    S.AddCircle(20, 25, 4);
    X := D.AddExtrude(S.Id, 10);
    Check(X.Name = 'Ressalto-Extrusão1', 'nome automatico do ressalto');
    Check(X.Validate = '', 'ressalto cego valido');
    C := D.AddExtrude(S.Id, 5, True);
    Check((C.Kind = cfCut) and (C.Name = 'Corte-Extrusão1'), 'corte com nome automatico');
    C.Dir1.EndCond := ecThroughAll;
    Check(C.Validate = '', 'corte passante valido');
    X.Dir1.EndCond := ecThroughAll;
    Check(X.Validate <> '', 'ressalto passante recusado (so existe no corte)');
    X.Dir1.EndCond := ecMidPlane;
    X.UseDir2 := True;
    Check(X.Validate <> '', 'Direcao 2 recusada com plano medio');
    X.UseDir2 := False;
    X.Dir1.EndCond := ecUpToSurface;
    Check(X.Validate <> '', 'ate a superficie sem referencia recusado');
    X.Dir1.Target := 'face:Ressalto-Extrusão1/fim';
    Check(X.Validate = '', 'ate a superficie com referencia valido');
    X.Dir1.EndCond := ecBlind;
    X.Dir1.Depth := 0;
    Check(X.Validate <> '', 'profundidade zero recusada');
    X.Dir1.Depth := 10;
    X.Dir1.Draft := 95;
    Check(X.Validate <> '', 'inclinacao de 95 graus recusada');
    X.Dir1.Draft := 5;
    X.Thin := True;
    X.ThinT1 := 0;
    Check(X.Validate <> '', 'recurso fino sem espessura recusado');
    X.ThinT1 := 2;
    X.Thin := False;
    X.Contours := ['region:1'];
    Check(X.Validate = '', 'ressalto com inclinacao e contorno valido');

    Check(D.Eval('D1@Esboço1 / 2', V, E) and Near(V, 40), 'expressao com cota do documento');
    Check(not D.Eval('D9@Esboço1', V, E), 'cota inexistente recusada');

    Check(D.ValidateAll = 0, 'documento sem erros');
    Check((Length(D.Dependents(S.Id)) = 2), 'ressalto e corte dependem do esboço');
    Check(not D.DeleteFeature(S.Id, E) and (E <> ''), 'nao exclui esboço usado');
    Check(not D.DeleteFeature(MCAD_ID_FRONTAL, E), 'nao exclui plano padrao');
    Check(Length(D.Dependents(MCAD_ID_FRONTAL)) = 3, 'dependencia indireta (plano -> esboço -> operacoes)');

    { JSON ida e volta }
    J1 := D.ToJSON;
    Check(D2.LoadFromJSON(J1, E), 'le o proprio JSON: ' + E);
    J2 := D2.ToJSON;
    Check(J1 = J2, 'JSON identico depois de ida e volta (Ids estaveis)');
    Check(D2.Count = D.Count, 'mesmo numero de operacoes');
    SetLength(Ids, D.Count);
    for I := 0 to D.Count - 1 do
      Ids[I] := D[I].Id;
    for I := 0 to D2.Count - 1 do
      Check(D2[I].Id = Ids[I], 'Id preservado: ' + D2[I].Name);
    Check(TCadExtrude(D2.FindByName('Ressalto-Extrusão1')).Dir1.Draft = 5, 'inclinacao preservada');
    Check(TCadExtrude(D2.FindByName('Corte-Extrusão1')).Dir1.EndCond = ecThroughAll, 'condicao preservada');
    Check(TCadSketch(D2.FindById(S.Id)).ConstraintCount = 10, 'restricoes e cotas preservadas');
    Check(D2.NextId = D.NextId, 'contador de Ids preservado');
    Check(D2.AddSketch().Id = D.NextId, 'novo Id continua do contador (nao reaproveita)');

    { arquivos invalidos nao alteram o documento aberto }
    I := D2.Count;
    Check(not D2.LoadFromJSON('{ isto nao e json', E) and (D2.Count = I), 'JSON quebrado recusado sem alterar');
    Check(not D2.LoadFromJSON('{"format":"outro","version":1,"features":[]}', E), 'formato errado recusado');
    Check(not D2.LoadFromJSON('{"format":"multicad","version":99,"features":[]}', E) and (Pos('99', E) > 0),
      'versao futura recusada com mensagem');
    Check(not D2.LoadFromJSON('{"format":"multicad","version":1,"features":[' +
      '{"id":1,"kind":"plane","params":{"type":"standard","std":"frontal"}},' +
      '{"id":1,"kind":"origin"}]}', E), 'Id repetido recusado');
    Check(not D2.LoadFromJSON('{"format":"multicad","version":1,"features":[' +
      '{"id":1,"kind":"teletransporte"}]}', E), 'tipo desconhecido recusado');
    Check(not D2.LoadFromJSON('{"format":"multicad","version":1,"features":[' +
      '{"id":5,"kind":"extrude","name":"X","params":{"sketch":2,"dir1":{"end":"voar"}}}]}', E) and
      (Pos('X', E) > 0), 'condicao final desconhecida recusada com o nome da operacao');
    Check(D2.Count = I, 'documento intacto depois das recusas');

    { referencia perdida vira erro na arvore, sem quebrar o arquivo }
    Check(D2.LoadFromJSON('{"format":"multicad","version":1,"next_id":3,"features":[' +
      '{"id":1,"kind":"plane","name":"Plano Frontal","params":{"type":"standard","std":"frontal"}},' +
      '{"id":2,"kind":"extrude","name":"Ressalto-Extrusão1","params":{"sketch":9,"dir1":{"end":"blind","depth":10}}}]}', E),
      'arquivo com referencia perdida abre: ' + E);
    Check((D2.ValidateAll = 1) and (D2.FindById(2).State = fsError), 'operacao com referencia perdida marcada com erro');

    { gravar e ler arquivo }
    Fn := GetTempDir + 'mcad_test_doc' + MCAD_EXT;
    Check(D.SaveToFile(Fn, E), 'grava .mcad: ' + E);
    Check(D.SaveToFile(Fn, E), 'regrava por cima');
    Check(not FileExists(Fn + '.tmp') and not FileExists(Fn + '.bak'), 'sem arquivos temporarios');
    Check(D2.LoadFromFile(Fn, E) and (D2.ToJSON = J1), 'le o arquivo gravado');
    Check(not D2.LoadFromFile(Fn + '.naoexiste', E), 'arquivo inexistente recusado');
    DeleteFile(Fn);

    { barra de retrocesso: operacao nova entra antes da barra }
    D.RollbackIndex := 5;
    S := D.AddSketch('plane:2');
    Check(D.IndexOfId(S.Id) = 5, 'operacao nova entra na barra de retrocesso');
    Check(D.RollbackIndex = 6, 'barra anda depois da insercao');
  finally
    D.Free;
    D2.Free;
  end;
end;

procedure TestPlanes;
var
  P: TCadPlane;
begin
  P := TCadPlane.Create;
  try
    P.PlaneType := ptOffset;
    Check(P.Validate <> '', 'plano deslocado sem referencia recusado');
    P.Refs := ['plane:1'];
    P.Distance := 0;
    Check(P.Validate <> '', 'deslocamento zero recusado');
    P.Distance := 25;
    Check(P.Validate = '', 'plano deslocado valido');
    Check((Length(P.Dependencies) = 1) and (P.Dependencies[0] = 1), 'plano depende do Plano Frontal');
    P.PlaneType := ptThreePoints;
    Check(P.Validate <> '', 'tres pontos com uma referencia recusado');
    Check(CadRefFeatureId('sketch:7/3') = 7, 'referencia sketch:7/3 aponta para a operacao 7');
    Check(CadRefFeatureId('face:Extrude2/topo') = 0, 'face nao aponta Id direto');
  finally
    P.Free;
  end;
end;

{ ---------- malha e nucleo ---------- }

procedure TestMesh;
var
  M, Cyl, M2: TCadMesh;
  E: string;
  MP: TCadMassProps;
  I, N: Integer;
  Exact: Double;
  K: ICadKernel;
  B: TCadBox3;
begin
  M := CadMakeBox(V3(0, 0, 0), V3(80, 50, 10), 'Base');
  try
    Check(M.VertCount = 8, 'bloco com 8 vertices soldados');
    Check(M.TriCount = 12, 'bloco com 12 triangulos');
    Check(M.FaceCount = 6, 'bloco com 6 faces rotuladas');
    Check(M.CheckClosed(E), 'bloco fechado: ' + E);
    Check(Near(M.Volume, 40000, 1E-6), 'volume do bloco 80x50x10');
    Check(Near(M.Area, 2 * (80 * 50 + 80 * 10 + 50 * 10), 1E-6), 'area do bloco');
    MP := M.MassProps;
    Check(NearV(MP.Centroid, V3(40, 25, 5), 1E-9), 'centro de massa do bloco');
    Check(Near(M.FaceArea(M.FaceIndex('Base/zmax')), 4000, 1E-9), 'area da face Base/zmax');
    Check(M.Faces[M.FaceIndex('Base/zmax')].Surf = skPlane, 'face plana rotulada');
    N := M.FaceIndex('Base/xmax');
    for I := 0 to M.TriCount - 1 do
      if M.Tris[I].Face = N then
        Check(NearV(M.TriNormal(I), V3(1, 0, 0)), 'normal para fora na face xmax');
    Check(Near(CadMassKg(CadMaterial(CadMaterialIndex('Aço 1045')), MP.Volume), 0.314, 1E-12),
      'massa do bloco de aço 1045 = 0,314 kg');

    { solda: vertice a menos de 0,001 mm e o mesmo }
    N := M.VertCount;
    Check(M.AddVertex(V3(80.0004, 50, 10)) < N, 'solda a menos da tolerancia');
    Check(M.AddVertex(V3(80.002, 50, 10)) = N, 'vertice novo fora da tolerancia');

    { malha aberta detectada }
    M2 := TCadMesh.Create;
    try
      I := M2.AddPlaneFace('A/f', V3(0, 0, 0), V3(0, 0, 1));
      M2.AddTriP(V3(0, 0, 0), V3(1, 0, 0), V3(0, 1, 0), I);
      Check(not M2.CheckClosed(E) and (Pos('aberta', E) > 0), 'malha aberta detectada');
      Check(not M2.AddTriP(V3(0, 0, 0), V3(0.0001, 0, 0), V3(0, 1, 0), I), 'triangulo degenerado ignorado');
    finally
      M2.Free;
    end;

    { transformacao mantem volume e nomes }
    M.Transform(MatMul(MatTranslate(10, 0, 0), MatRotate(V3(0, 1, 0), 30)));
    Check(Near(M.Volume, 40000, 1E-6) and M.IsClosed, 'transformacao rigida mantem volume');
    Check(M.FaceIndex('Base/zmax') >= 0, 'nomes mantidos');
    M.Flip;
    Check(Near(M.Volume, -40000, 1E-6), 'inverter orientacao troca o sinal do volume');
  finally
    M.Free;
  end;

  Cyl := CadMakeCylinder(V3(0, 0, 0), V3(0, 1, 0), 10, 30, 'Rev1');
  try
    Check(Cyl.CheckClosed(E), 'cilindro fechado: ' + E);
    Exact := Pi * 100 * 30;
    Check(Abs(Cyl.Volume - Exact) / Exact < 0.005, Format('volume do cilindro dentro de 0,5%% (%.1f x %.1f)', [Cyl.Volume, Exact]));
    Check(Cyl.Faces[Cyl.FaceIndex('Rev1/cil')].Surf = skCylinder, 'face cilindrica rotulada');
    Check(Near(Cyl.Faces[Cyl.FaceIndex('Rev1/cil')].Radius, 10), 'raio guardado na face');
    B := Cyl.Bounds;
    Check(Near(B.Max.Y, 30, 1E-9) and Near(B.Min.Y, 0, 1E-9), 'cilindro ao longo de Y');
    MP := Cyl.MassProps;
    Check(NearV(MP.Centroid, V3(0, 15, 0), 1E-6), 'centro de massa do cilindro');
  finally
    Cyl.Free;
  end;
  Check(CadCircleSegments(10) mod 4 = 0, 'segmentos do circulo multiplos de 4');
  Check(CadCircleSegments(100) > CadCircleSegments(1), 'mais segmentos em raio maior');

  K := CadKernel;
  Check(kcPrimitives in K.Capabilities, 'nucleo Pascal com primitivas');
  Check(not (kcStep in K.Capabilities), 'STEP so com OpenCascade');
  M := K.MakeBox(V3(0, 0, 0), V3(10, 10, 10), 'B');
  try
    Check(K.CheckSolid(M, E), 'nucleo aceita o bloco');
    M.Flip;
    Check(not K.CheckSolid(M, E), 'nucleo recusa solido invertido');
  finally
    M.Free;
  end;
end;


{ ---------- fase 1: solver ---------- }

function Ent(S: TCadSketch; AId: Integer): TSketchEntity;
begin
  Result := S.Entity(S.EntityIndex(AId));
end;

function LenOf(const E: TSketchEntity): Double;
begin
  Result := Sqrt(Sqr(E.P2.X - E.P1.X) + Sqr(E.P2.Y - E.P1.Y));
end;

function NearP(const A, B: TCadVec2; Tol: Double = 1E-6): Boolean;
begin
  Result := (Abs(A.X - B.X) <= Tol) and (Abs(A.Y - B.Y) <= Tol);
end;

{ Retangulo 80 x 50 com canto na origem, desenhado torto de proposito. }
function MakeBracketSketch(out L1: Integer): TCadSketch;
var
  S: TCadSketch;
begin
  S := TCadSketch.Create;
  S.Name := 'Esboço1';
  L1 := S.AddRectangle(0.3, -0.2, 71, 44);
  S.AddConstraint(ckCoincident, L1, 1, CAD_SKETCH_ORIGIN, 1);
  S.AddDimension(ckHorizontalDistance, L1, 0, 0, 0, 80);   { D1 }
  S.AddDimension(ckVerticalDistance, L1 + 1, 0, 0, 0, 50); { D2 }
  Result := S;
end;

procedure TestSolver;
var
  S: TCadSketch;
  R: TSketchSolveResult;
  L1, C, Ln, A, P, I, Dm: Integer;
  E, E0: TSketchEntity;
  V: Double;
  D: TCadDocument;
  Fn, Err: string;
  T0: QWord;
begin
  { retangulo totalmente definido }
  S := MakeBracketSketch(L1);
  try
    R := CadAnalyzeSketch(S);
    Check(not R.Converged, 'desenho torto ainda nao atende as cotas');
    R := CadSolveSketch(S);
    Check(R.Converged, 'retangulo converge: ' + R.Message);
    Check(R.Status = ssFullyDefined, 'retangulo com canto na origem e duas cotas: totalmente definido (' +
      CAD_SKETCH_STATUS_NAMES[R.Status] + ')');
    Check(R.DOF = 0, 'zero graus de liberdade');
    Check(NearP(Ent(S, L1).P1, V2(0, 0)) and NearP(Ent(S, L1).P2, V2(80, 0)) and
      NearP(Ent(S, L1 + 2).P1, V2(80, 50)), 'cantos em (0,0), (80,0), (80,50)');
    for I := 0 to S.EntityCount - 1 do
      Check(R.EntityState[I] = esDefined, 'linha preta (definida) ' + IntToStr(I));
    Check(R.Message = 'Totalmente definido', 'mensagem de totalmente definido');

    { mudar a cota: so o lado direito anda }
    E0 := Ent(S, L1 + 3);
    Check(S.SetDimension('D1', 100), 'muda D1 para 100');
    R := CadSolveSketch(S);
    Check(R.Converged and NearP(Ent(S, L1).P2, V2(100, 0)) and NearP(Ent(S, L1 + 2).P1, V2(100, 50)),
      'base passa para 100 mm');
    Check(NearP(Ent(S, L1 + 3).P1, E0.P1) and NearP(Ent(S, L1 + 3).P2, E0.P2), 'lado esquerdo nao se mexe');
    Check(Near(LenOf(Ent(S, L1 + 1)), 50, 1E-6), 'altura continua 50');

    { cota redundante: superdefinido }
    S.AddDimension(ckHorizontalDistance, L1 + 2, 0, 0, 0, 100);
    R := CadSolveSketch(S);
    Check(R.Status = ssOverDefined, 'cota repetida deixa superdefinido');
    Check(R.ConstraintState[S.ConstraintCount - 1] = csRedundant, 'a cota repetida aparece como redundante');
    { tornar a cota dirigida resolve e mede }
    S.SetConstraintDriving(S.ConstraintCount - 1, False);
    R := CadSolveSketch(S);
    Check(R.Status = ssFullyDefined, 'cota dirigida tira o superdefinido');
    Check(Near(S.Constraint(S.ConstraintCount - 1).Value, 100, 1E-6), 'cota dirigida mostra o valor medido');

    { conflito: altura 50 de um lado e 60 do outro }
    E0 := Ent(S, L1 + 1);
    S.AddDimension(ckVerticalDistance, L1 + 3, 0, 0, 0, 60);
    R := CadSolveSketch(S);
    Check(R.Status = ssConflict, 'cotas incompatíveis = conflito');
    Check(not R.Converged and (R.Message <> ''), 'mensagem de conflito');
    Check(NearP(Ent(S, L1 + 1).P1, E0.P1) and NearP(Ent(S, L1 + 1).P2, E0.P2), 'conflito nao deforma o esboço');
    Check(R.ConstraintState[S.ConstraintCount - 1] = csConflict, 'cota em conflito marcada');
    Check(R.EntityState[S.EntityIndex(L1 + 3)] = esProblem, 'linha da cota em conflito em vermelho');
  finally
    S.Free;
  end;

  { sem ancorar na origem: so translacao livre }
  S := TCadSketch.Create;
  try
    L1 := S.AddRectangle(5, 5, 45, 25);
    S.AddDimension(ckDistance, L1, 0, 0, 0, 40);
    S.AddDimension(ckDistance, L1 + 1, 0, 0, 0, 20);
    R := CadSolveSketch(S);
    Check((R.Status = ssUnderDefined) and (R.DOF = 2), Format('retangulo cotado e solto: 2 GL (%d)', [R.DOF]));
    Check(R.EntityState[0] = esFree, 'linha azul (livre)');
    Check(Pos('2 grau', R.Message) > 0, 'mensagem com os graus de liberdade');
  finally
    S.Free;
  end;

  { tangencia linha-circulo }
  S := TCadSketch.Create;
  try
    Ln := S.AddLine(0, 0, 60, 0);
    S.AddFixed(Ln, 0);
    C := S.AddCircle(20, 13, 10);
    S.AddConstraint(ckTangent, Ln, 0, C, 0);
    R := CadSolveSketch(S);
    E := Ent(S, C);
    Check(R.Converged and Near(Abs(E.P1.Y), E.Radius, 1E-7), 'circulo tangente a linha (distancia = raio)');
    Check(NearP(Ent(S, Ln).P1, V2(0, 0)) and NearP(Ent(S, Ln).P2, V2(60, 0)), 'linha fixa nao se mexe');
    S.AddDimension(ckDiameter, C, 0, 0, 0, 30);
    R := CadSolveSketch(S);
    E := Ent(S, C);
    Check(R.Converged and Near(E.Radius, 15, 1E-7) and Near(E.P1.Y, 15, 1E-7), 'diametro 30 tangente por cima');
    Check(R.DOF = 1, 'circulo tangente com diametro: 1 GL (desliza na linha)');
  finally
    S.Free;
  end;

  { paralela, perpendicular, igual, angulo, ponto medio, concentrica, simetrica }
  S := TCadSketch.Create;
  try
    L1 := S.AddLine(0, 0, 50, 3);
    Ln := S.AddLine(0, 20, 40, 28);
    S.AddConstraint(ckParallel, L1, 0, Ln, 0);
    S.AddConstraint(ckEqual, L1, 0, Ln, 0);
    R := CadSolveSketch(S);
    E := Ent(S, L1);
    E0 := Ent(S, Ln);
    Check(R.Converged and Near((E.P2.X - E.P1.X) * (E0.P2.Y - E0.P1.Y) - (E.P2.Y - E.P1.Y) * (E0.P2.X - E0.P1.X), 0, 1E-6),
      'linhas paralelas');
    Check(Near(LenOf(E), LenOf(E0), 1E-7), 'linhas iguais');
    A := S.AddLine(60, 0, 70, 30);
    S.AddConstraint(ckPerpendicular, L1, 0, A, 0);
    R := CadSolveSketch(S);
    E := Ent(S, L1);
    E0 := Ent(S, A);
    Check(R.Converged and Near((E.P2.X - E.P1.X) * (E0.P2.X - E0.P1.X) + (E.P2.Y - E.P1.Y) * (E0.P2.Y - E0.P1.Y), 0, 1E-6),
      'linhas perpendiculares');
    Dm := S.AddDimension(ckAngle, L1, 0, Ln, 0, 0);
    S.DeleteConstraint(Dm);
    Ln := S.AddLine(0, 50, 30, 52);
    S.AddConstraint(ckHorizontal, L1, 0, 0, 0);
    S.AddDimension(ckAngle, L1, 0, Ln, 0, 30);
    R := CadSolveSketch(S);
    E := Ent(S, Ln);
    Check(R.Converged and Near(RadToDegC(ArcTan2(E.P2.Y - E.P1.Y, E.P2.X - E.P1.X)), 30, 1E-6),
      'cota angular de 30 graus');
    Check(CadMeasureDimension(S, S.ConstraintCount - 1, V) and Near(V, 30, 1E-6), 'angulo medido 30');
    P := S.AddPoint(3, 7);
    S.AddConstraint(ckMidpoint, P, 0, L1, 0);
    R := CadSolveSketch(S);
    E := Ent(S, L1);
    Check(R.Converged and NearP(Ent(S, P).P1, V2((E.P1.X + E.P2.X) / 2, (E.P1.Y + E.P2.Y) / 2)), 'ponto medio');
  finally
    S.Free;
  end;

  S := TCadSketch.Create;
  try
    C := S.AddCircle(0, 0, 20);
    A := S.AddCircle(3, -2, 8);
    S.AddConstraint(ckConcentric, C, 0, A, 0);
    R := CadSolveSketch(S);
    Check(R.Converged and NearP(Ent(S, C).P1, Ent(S, A).P1), 'circulos concentricos');
    Ln := S.AddCenterline(0, -50, 0, 50);
    S.AddConstraint(ckVertical, Ln, 0, 0, 0);
    S.AddConstraint(ckCoincident, Ln, 1, CAD_SKETCH_ORIGIN, 1);
    P := S.AddPoint(-10, 4);
    I := S.AddPoint(13, 9);
    S.AddSymmetric(P, 0, I, 0, Ln);
    R := CadSolveSketch(S);
    Check(R.Converged and Near(Ent(S, P).P1.X, -Ent(S, I).P1.X, 1E-7) and Near(Ent(S, P).P1.Y, Ent(S, I).P1.Y, 1E-7),
      'pontos simetricos pela linha de centro');
    Check(Ent(S, Ln).Centerline and Ent(S, Ln).Construction, 'linha de centro e construcao');
  finally
    S.Free;
  end;

  { ranhura e poligono }
  S := TCadSketch.Create;
  try
    L1 := S.AddSlot(0, 0, 40, 0, 10);
    R := CadSolveSketch(S);
    Check(R.Converged and (R.Status = ssUnderDefined), 'ranhura consistente: ' + R.Message);
    Check(R.DOF = 5, Format('ranhura livre com 5 GL (%d)', [R.DOF]));
    C := S.AddPolygon(100, 0, 20, 6);
    R := CadSolveSketch(S);
    Check(R.Converged and (R.DOF = 5 + 4), Format('hexagono soma 4 GL (%d)', [R.DOF]));
    Check(Near(LenOf(Ent(S, C + 1)), 20, 1E-6), 'lado do hexagono = raio');
  finally
    S.Free;
  end;

  { arco por tres pontos e tangente linha-arco }
  S := TCadSketch.Create;
  try
    A := S.AddArc3P(10, 0, 0, 10, -10, 0);
    E := Ent(S, A);
    Check((A > 0) and NearP(E.P1, V2(0, 0), 1E-9) and Near(E.Radius, 10, 1E-9), 'arco por tres pontos');
    Check(NearP(E.P2, V2(10, 0), 1E-9), 'arco anti-horario comeca no primeiro ponto');
    Check(S.AddArc3P(0, 0, 1, 1, 2, 2) = 0, 'tres pontos colineares recusados');
  finally
    S.Free;
  end;

  { desempenho: poligono de 40 lados }
  S := TCadSketch.Create;
  try
    S.AddPolygon(0, 0, 50, 40);
    T0 := GetTickCount64;
    R := CadSolveSketch(S);
    Check(R.Converged and (R.DOF = 4), 'poligono de 40 lados resolvido');
    Check(GetTickCount64 - T0 < 5000, Format('poligono de 40 lados em menos de 5 s (%d ms)', [GetTickCount64 - T0]));
  finally
    S.Free;
  end;

  { documento: expressao entre cotas, JSON com os campos novos }
  D := TCadDocument.Create;
  try
    S := D.AddSketch('plane:1');
    L1 := S.AddRectangle(0, 0, 70, 45);
    S.AddConstraint(ckCoincident, L1, 1, CAD_SKETCH_ORIGIN, 1);
    S.AddDimension(ckHorizontalDistance, L1, 0, 0, 0, 80);
    I := S.ConstraintCount;
    S.AddDimension(ckVerticalDistance, L1 + 1, 0, 0, 0, 10);
    S.SetConstraintExpr(I, 'D1@Esboço1 / 2');
    S.AddSymmetric(L1, 1, L1, 2, L1 + 3);
    S.DeleteConstraint(S.Constraint(S.ConstraintCount - 1).Id);
    S.AddFixed(L1 + 2, 2);
    S.DeleteConstraint(S.Constraint(S.ConstraintCount - 1).Id);
    R := D.SolveSketch(S);
    Check(R.Status = ssFullyDefined, 'documento: esboço totalmente definido');
    Check(Near(S.Constraint(I).Value, 40, 1E-12) and Near(LenOf(Ent(S, L1 + 1)), 40, 1E-6),
      'D2 = D1@Esboço1 / 2 = 40');
    S.SetDimension('D1', 120);
    R := D.SolveSketch(S);
    Check(Near(LenOf(Ent(S, L1 + 1)), 60, 1E-6), 'mudar D1 atualiza D2 pela expressao');
    S.SetConstraintExpr(I, 'D7@Esboço1');
    R := D.SolveSketch(S);
    Check((R.Status = ssConflict) and (S.State = fsError) and (Pos('D2', S.Message) > 0),
      'expressao com cota inexistente marca erro no esboço');
    S.SetConstraintExpr(I, '');
    S.AddCenterline(0, 0, 0, 10);
    S.AddSymmetric(L1, 1, L1, 2, S.Entity(S.EntityCount - 1).Id);
    S.AddFixed(L1, 0);
    Fn := D.ToJSON;
    D.LoadFromJSON(Fn, Err);
    Check(D.ToJSON = Fn, 'JSON com linha de centro, simetrica e fixa identico na ida e volta');
    S := TCadSketch(D.FindByName('Esboço1'));
    Check(S.Entity(S.EntityCount - 1).Centerline, 'linha de centro preservada');
    Check(S.Constraint(S.ConstraintCount - 2).EntityC = S.Entity(S.EntityCount - 1).Id, 'terceira referencia preservada');
    Check(Length(S.Constraint(S.ConstraintCount - 1).Fix) = 4, 'valores da fixa preservados');
    Check(D.SolveAllSketches >= 0, 'resolve todos os esboços');
  finally
    D.Free;
  end;
end;

{ ---------- fase 1: perfis ---------- }

procedure TestProfiles;
var
  S: TCadSketch;
  P: TCadProfileResult;
  L1, C, Pt, I, K: Integer;
  Found: Boolean;
begin
  { retangulo com furo }
  S := TCadSketch.Create;
  try
    L1 := S.AddRectangle(0, 0, 80, 50);
    C := S.AddCircle(20, 25, 4);
    P := CadSketchProfiles(S, 0.001);
    Check(P.Ok, 'perfil do retangulo com furo: ' + P.Message);
    Check(Length(P.Regions) = 1, 'uma regiao');
    Check(Length(P.Regions[0].Holes) = 1, 'com uma ilha (furo)');
    Check(Abs(P.Regions[0].Area - (4000 - Pi * 16)) < 0.05, Format('area liquida 4000 - pi 16 (%.4f)', [P.Regions[0].Area]));
    Check(P.Regions[0].Outer.Area > 0, 'externo anti-horario');
    Check(P.Regions[0].Holes[0].Area < 0, 'ilha horaria');
    Check(P.Regions[0].Id = 'region:' + IntToStr(L1), 'Id da regiao pela menor entidade');
    Check(Length(P.Regions[0].Outer.Edges) = 4, 'laco externo com 4 entidades');
    Found := True;
    for I := 0 to High(P.Regions[0].Outer.SegEntity) do
      if (P.Regions[0].Outer.SegEntity[I] < L1) or (P.Regions[0].Outer.SegEntity[I] > L1 + 3) then
        Found := False;
    Check(Found, 'cada segmento sabe de que linha veio (nome da face lateral)');
    Check(P.Regions[0].Holes[0].SegEntity[0] = C, 'segmentos do furo apontam para o circulo');
    Check(CadFindRegion(P, 'region:' + IntToStr(L1)) = 0, 'busca da regiao pelo Id');

    { ilha dentro da ilha vira outra regiao }
    S.AddCircle(20, 25, 2);
    P := CadSketchProfiles(S, 0.001);
    Check(P.Ok and (Length(P.Regions) = 2), 'circulo dentro do furo vira segunda regiao');

    { construcao nao entra }
    S.AddLine(-10, -10, 90, 60, True);
    P := CadSketchProfiles(S);
    Check(P.Ok, 'linha de construcao ignorada');
  finally
    S.Free;
  end;

  { contorno aberto }
  S := TCadSketch.Create;
  try
    S.AddLine(0, 0, 50, 0);
    S.AddLine(50, 0, 50, 30);
    S.AddLine(50, 30, 0, 30);
    P := CadSketchProfiles(S);
    Check(not P.Ok and (Length(P.OpenPoints) = 2), 'contorno aberto: 2 extremidades soltas');
    Check(Pos('abertos', P.Message) > 0, 'mensagem "contornos abertos"');
  finally
    S.Free;
  end;

  { ramificacao }
  S := TCadSketch.Create;
  try
    S.AddRectangle(0, 0, 40, 40);
    S.AddLine(0, 0, 40, 40);
    P := CadSketchProfiles(S);
    Check(not P.Ok and (Length(P.BranchPoints) = 2), 'diagonal no retangulo: 2 pontos de ramificacao');
  finally
    S.Free;
  end;

  { contornos que se cruzam }
  S := TCadSketch.Create;
  try
    S.AddRectangle(0, 0, 40, 40);
    S.AddCircle(40, 20, 5);
    P := CadSketchProfiles(S);
    Check(not P.Ok and (Pos('cruzam', P.Message) > 0), 'circulo cruzando o retangulo recusado');
  finally
    S.Free;
  end;

  { ranhura: linhas + arcos }
  S := TCadSketch.Create;
  try
    L1 := S.AddSlot(0, 0, 40, 0, 10);
    P := CadSketchProfiles(S, 0.0005);
    Check(P.Ok and (Length(P.Regions) = 1), 'ranhura e um contorno fechado: ' + P.Message);
    Check(Abs(P.Regions[0].Area - (40 * 10 + Pi * 25)) < 0.05, Format('area da ranhura (%.4f)', [P.Regions[0].Area]));
    K := 0;
    for I := 0 to High(P.Regions[0].Outer.Edges) do
      if P.Regions[0].Outer.Edges[I].Reversed then
        Inc(K);
    Check(Length(P.Regions[0].Outer.Edges) = 4, 'ranhura com 4 entidades no laco');
  finally
    S.Free;
  end;

  { retangulo desenhado no sentido horario vira anti-horario }
  S := TCadSketch.Create;
  try
    S.AddLine(0, 0, 0, 30);
    S.AddLine(0, 30, 50, 30);
    S.AddLine(50, 30, 50, 0);
    S.AddLine(50, 0, 0, 0);
    Pt := S.AddPoint(10, 10);
    P := CadSketchProfiles(S);
    Check(P.Ok and Near(P.Regions[0].Area, 1500, 1E-9), 'laco horario reorientado, area 1500');
    Check(P.Regions[0].Outer.Edges[0].Reversed, 'arestas marcadas como percorridas ao contrario');
    Check(Pt > 0, 'ponto solto nao atrapalha o perfil');
  finally
    S.Free;
  end;

  S := TCadSketch.Create;
  try
    P := CadSketchProfiles(S);
    Check(not P.Ok and (P.Message <> ''), 'esboço vazio sem perfil');
  finally
    S.Free;
  end;
end;

{ ---------- fase 2A: triangulacao e varredura ---------- }

function SketchRegion(S: TCadSketch; ChordTol: Double = 0.002): TCadSweepRegion;
var
  P: TCadProfileResult;
begin
  P := CadSketchProfiles(S, ChordTol);
  if not P.Ok then
    raise Exception.Create('perfil invalido no teste: ' + P.Message);
  Result := CadRegionToSweep(P.Regions[0]);
end;

function RelNear(A, B, Rel: Double): Boolean;
begin
  Result := Abs(A - B) <= Rel * Abs(B);
end;

procedure TestSweep;
var
  Outer: TCadPoly2;
  Holes: TCadPoly2Array;
  Pts: TCadPoly2;
  Tris: TCadTriIdxArray;
  E: string;
  I, L1, C: Integer;
  A, A1, A2, Dl, Exact: Double;
  S: TCadSketch;
  M: TCadMesh;
  R: TCadSweepRegion;
  B: TCadBox3;
  F: Integer;
  Off: TCadPoly2;
begin
  { triangulacao com furo }
  Outer := [V2(0, 0), V2(10, 0), V2(10, 10), V2(0, 10)];
  SetLength(Holes, 1);
  Holes[0] := [V2(3, 3), V2(3, 7), V2(7, 7), V2(7, 3)];
  Check(CadTriangulate(Outer, Holes, Pts, Tris, E), 'triangula quadrado com furo: ' + E);
  A := 0;
  for I := 0 to High(Tris) do
  begin
    A1 := ((Pts[Tris[I].B].X - Pts[Tris[I].A].X) * (Pts[Tris[I].C].Y - Pts[Tris[I].A].Y) -
      (Pts[Tris[I].B].Y - Pts[Tris[I].A].Y) * (Pts[Tris[I].C].X - Pts[Tris[I].A].X)) / 2;
    Check(A1 > 0, 'triangulo anti-horario');
    A := A + A1;
  end;
  Check(Near(A, 100 - 16, 1E-9), Format('soma das areas = 84 (%.6f)', [A]));
  Check(Length(Tris) = 8, Format('8 triangulos (%d)', [Length(Tris)]));
  Outer := [V2(0, 0), V2(10, 0), V2(10, 4), V2(5, 1), V2(0, 4)];
  Check(CadTriangulate(Outer, nil, Pts, Tris, E) and (Length(Tris) = 3), 'poligono concavo');
  Check(not CadTriangulate([V2(0, 0), V2(1, 1), V2(2, 2)], nil, Pts, Tris, E), 'area nula recusada');

  { offset }
  Check(CadOffsetLoop([V2(0, 0), V2(10, 0), V2(10, 10), V2(0, 10)], 1, Off) and
    NearP(Off[0], V2(1, 1), 1E-12) and NearP(Off[2], V2(9, 9), 1E-12), 'offset para dentro em esquadria');
  Check(not CadOffsetLoop([V2(0, 0), V2(10, 0), V2(10, 10), V2(0, 10)], 6, Off), 'offset maior que a metade recusado');

  { extrusao simples no Plano Frontal }
  S := TCadSketch.Create;
  try
    L1 := S.AddRectangle(0, 0, 80, 50);
    R := SketchRegion(S);
    M := CadSweepExtrude(StdFrame(spFrontal), R, CadSketchSurfaces(S), V3(0, 0, 1), 0, 10, 0, False, 'Ext1', E);
    try
      Check(M <> nil, 'extrusao do retangulo: ' + E);
      Check(M.IsClosed and Near(M.Volume, 40000, 1E-6), 'bloco 80x50x10 fechado com 40000 mm3');
      Check(M.FaceCount = 6, Format('6 faces (%d)', [M.FaceCount]));
      Check((M.FaceIndex('Ext1/inicio') >= 0) and (M.FaceIndex('Ext1/fim') >= 0), 'faces inicio e fim');
      for I := 0 to 3 do
        Check(M.FaceIndex('Ext1/lat:' + IntToStr(L1 + I)) >= 0, 'face lateral da linha ' + IntToStr(L1 + I));
      F := M.FaceIndex('Ext1/lat:' + IntToStr(L1));
      Check(NearV(M.Faces[F].Axis, V3(0, -1, 0), 1E-9), 'lateral da linha inferior com normal -Y');
      Check(NearV(M.Faces[M.FaceIndex('Ext1/fim')].Axis, V3(0, 0, 1), 1E-9), 'tampa do fim com normal +Z');
      B := M.Bounds;
      Check(Near(B.Min.Z, 0, 1E-9) and Near(B.Max.Z, 10, 1E-9), 'Z de 0 a 10');
    finally
      M.Free;
    end;
    { sentido contrario }
    M := CadSweepExtrude(StdFrame(spFrontal), R, nil, V3(0, 0, -1), 0, 10, 0, False, 'Ext1', E);
    try
      B := M.Bounds;
      Check((M <> nil) and M.IsClosed and Near(M.Volume, 40000, 1E-6) and Near(B.Min.Z, -10, 1E-9),
        'extrusao invertida fechada e com volume positivo');
      Check(NearV(M.Faces[M.FaceIndex('Ext1/fim')].Axis, V3(0, 0, -1), 1E-9), 'fim invertido aponta para -Z');
    finally
      M.Free;
    end;
    { deslocamento do inicio }
    M := CadSweepExtrude(StdFrame(spFrontal), R, nil, V3(0, 0, 1), 5, 10, 0, False, 'Ext1', E);
    try
      B := M.Bounds;
      Check(Near(B.Min.Z, 5, 1E-9) and Near(B.Max.Z, 15, 1E-9), 'inicio deslocado 5 mm');
    finally
      M.Free;
    end;
    { plano Superior e Lateral }
    M := CadSweepExtrude(StdFrame(spSuperior), R, nil, StdFrame(spSuperior).Normal, 0, 10, 0, False, 'E', E);
    try
      B := M.Bounds;
      Check(M.IsClosed and Near(B.Max.Y, 10, 1E-9) and Near(B.Min.Z, -50, 1E-9), 'Superior: sobe em Y, desenho em -Z');
    finally
      M.Free;
    end;
    M := CadSweepExtrude(StdFrame(spLateral), R, nil, StdFrame(spLateral).Normal, 0, 10, 0, False, 'E', E);
    try
      B := M.Bounds;
      Check(M.IsClosed and Near(B.Max.X, 10, 1E-9) and Near(B.Min.Z, -80, 1E-9), 'Lateral: sai em X, desenho em -Z');
    finally
      M.Free;
    end;
    { direcao obliqua }
    M := CadSweepExtrude(StdFrame(spFrontal), R, nil, VNorm(V3(1, 0, 1)), 0, 10, 0, False, 'E', E);
    try
      Check(M.IsClosed and RelNear(M.Volume, 4000 * 10 / Sqrt(2), 1E-9), 'extrusao obliqua: area x altura');
    finally
      M.Free;
    end;
    { inclinacao: tronco de piramide }
    M := CadSweepExtrude(StdFrame(spFrontal), R, CadSketchSurfaces(S), V3(0, 0, 1), 0, 10, 5, False, 'E', E);
    try
      Dl := 10 * Tan(5 * Pi / 180);
      { cada lado encolhe 2.Dl linearmente: integral de (80-2Dl.t/h)(50-2Dl.t/h) }
      Exact := 10 * (80 * 50 - Dl * (80 + 50) + 4 / 3 * Dl * Dl);
      Check((M <> nil) and M.IsClosed and RelNear(M.Volume, Exact, 1E-9),
        Format('inclinacao de 5 graus: volume do tronco (%.4f x %.4f)', [M.Volume, Exact]));
    finally
      M.Free;
    end;
    M := CadSweepExtrude(StdFrame(spFrontal), R, nil, V3(0, 0, 1), 0, 10, 5, True, 'E', E);
    try
      Check((M <> nil) and (M.Volume > 40000), 'inclinacao para fora aumenta o volume');
    finally
      M.Free;
    end;
    M := CadSweepExtrude(StdFrame(spFrontal), R, nil, V3(0, 0, 1), 0, 300, 10, False, 'E', E);
    Check((M = nil) and (Pos('inclinação muito grande', E) > 0), 'inclinacao grande demais recusada');
    M := CadSweepExtrude(StdFrame(spFrontal), R, nil, V3(1, 0, 0), 0, 10, 0, False, 'E', E);
    Check(M = nil, 'direcao paralela ao plano recusada');
    { com furo }
    C := S.AddCircle(20, 25, 4);
    R := SketchRegion(S, 0.001);
    M := CadSweepExtrude(StdFrame(spFrontal), R, CadSketchSurfaces(S), V3(0, 0, 1), 0, 10, 0, False, 'Ext1', E);
    try
      Exact := (4000 - Pi * 16) * 10;
      Check((M <> nil) and M.IsClosed and RelNear(M.Volume, Exact, 0.005),
        Format('placa com furo dentro de 0,5%% (%.2f x %.2f)', [M.Volume, Exact]));
      F := M.FaceIndex('Ext1/lat:' + IntToStr(C));
      Check((F >= 0) and (M.Faces[F].Surf = skCylinder) and Near(M.Faces[F].Radius, 4), 'furo vira face cilindrica de raio 4');
    finally
      M.Free;
    end;
  finally
    S.Free;
  end;

  { revolucao: tubo }
  S := TCadSketch.Create;
  try
    S.AddRectangle(10, 0, 20, 30);
    R := SketchRegion(S);
    M := CadSweepRevolve(StdFrame(spFrontal), R, CadSketchSurfaces(S), V2(0, 0), V2(0, 1), 0, 360, 'Rev1', E);
    try
      Exact := Pi * (400 - 100) * 30;
      Check((M <> nil) and M.IsClosed and RelNear(M.Volume, Exact, 0.005),
        Format('tubo revolucionado dentro de 0,5%% (%.1f x %.1f)', [M.Volume, Exact]));
      Check(M.FaceIndex('Rev1/inicio') < 0, '360 graus sem tampas');
      F := M.FaceIndex('Rev1/rev:' + IntToStr(S.Entity(1).Id));
      Check((F >= 0) and (M.Faces[F].Surf = skCylinder) and Near(M.Faces[F].Radius, 20, 1E-9), 'parede externa cilindrica r=20');
      F := M.FaceIndex('Rev1/rev:' + IntToStr(S.Entity(0).Id));
      Check((F >= 0) and (M.Faces[F].Surf = skPlane), 'base plana');
      B := M.Bounds;
      Check(Near(B.Max.Y, 30, 1E-9) and Near(B.Min.Y, 0, 1E-9), 'tubo ao longo de Y');
    finally
      M.Free;
    end;
    M := CadSweepRevolve(StdFrame(spFrontal), R, nil, V2(0, 0), V2(0, 1), 0, 90, 'Rev1', E);
    try
      Check((M <> nil) and M.IsClosed and RelNear(M.Volume, Exact / 4, 0.005), 'um quarto de tubo: ' + E);
      Check((M.FaceIndex('Rev1/inicio') >= 0) and (M.FaceIndex('Rev1/fim') >= 0), '90 graus com tampas');
    finally
      M.Free;
    end;
    M := CadSweepRevolve(StdFrame(spFrontal), R, nil, V2(0, 0), V2(0, -1), 0, 90, 'Rev1', E);
    try
      Check((M <> nil) and M.IsClosed and (M.Volume > 0), 'eixo invertido tambem fecha');
    finally
      M.Free;
    end;
    M := CadSweepRevolve(StdFrame(spFrontal), R, nil, V2(15, 0), V2(15, 1), 0, 360, 'Rev1', E);
    Check((M = nil) and (Pos('cruza o eixo', E) > 0), 'perfil cruzando o eixo recusado');
  finally
    S.Free;
  end;

  { toro }
  S := TCadSketch.Create;
  try
    S.AddCircle(20, 0, 5);
    R := SketchRegion(S, 0.001);
    M := CadSweepRevolve(StdFrame(spSuperior), R, CadSketchSurfaces(S), V2(0, -10), V2(0, 10), 0, 360, 'Toro', E);
    try
      Exact := 2 * Pi * Pi * 20 * 25;
      Check((M <> nil) and M.IsClosed and RelNear(M.Volume, Exact, 0.005),
        Format('toro dentro de 0,5%% (%.1f x %.1f)', [M.Volume, Exact]));
      Check(M.Faces[0].Surf = skTorus, 'face toroidal rotulada');
    finally
      M.Free;
    end;
  finally
    S.Free;
  end;

  { ranhura extrudada }
  S := TCadSketch.Create;
  try
    S.AddSlot(0, 0, 40, 0, 10);
    R := SketchRegion(S, 0.0005);
    M := CadSweepExtrude(StdFrame(spFrontal), R, CadSketchSurfaces(S), V3(0, 0, 1), 0, 6, 0, False, 'Ras', E);
    try
      Check((M <> nil) and M.IsClosed and RelNear(M.Volume, (400 + Pi * 25) * 6, 0.005), 'ranhura extrudada');
      Check(M.FaceCount = 6, 'ranhura: 2 tampas + 2 planas + 2 cilindricas');
    finally
      M.Free;
    end;
  finally
    S.Free;
  end;
end;

{ ---------- fase 2B: booleanas ---------- }

procedure TestCSG;
var
  A, B, R, C, Cyl: TCadMesh;
  E: string;
  Parts: TList;
  I: Integer;
  T0: QWord;
  Exact, V0: Double;
  procedure FreeAll;
  begin
    FreeAndNil(B);
    FreeAndNil(R);
  end;
begin
  B := nil; R := nil;
  A := CadMakeBox(V3(0, 0, 0), V3(80, 50, 10), 'Base');
  try
    { furo passante }
    Cyl := CadMakeCylinder(V3(20, 25, -1), V3(0, 0, 1), 4, 12, 'Furo');
    try
      R := CadBoolean(A, Cyl, boDifference, E);
      Exact := 40000 - Cyl.Volume / 12 * 10;
      Check((R <> nil) and R.IsClosed, 'furo passante: malha fechada ' + E);
      Check(Near(R.Volume, Exact, 1E-6), Format('volume do bloco furado (%.6f x %.6f)', [R.Volume, Exact]));
      Check((R.FaceIndex('Base/zmax') >= 0) and (R.FaceIndex('Furo/cil') >= 0), 'nomes das faces mantidos (Base/zmax, Furo/cil)');
      Check(CadMeshComponents(R) = 1, 'uma peca');
      Check(NearV(R.Faces[R.FaceIndex('Base/zmax')].Axis, V3(0, 0, 1), 1E-9), 'normal da face de cima mantida');
    finally
      Cyl.Free;
      FreeAndNil(R);
    end;
    { bolsao a partir da face de cima (faces coplanares) }
    B := CadMakeBox(V3(10, 10, 6), V3(30, 30, 10), 'Bolsao');
    R := CadBoolean(A, B, boDifference, E);
    Check((R <> nil) and R.IsClosed and Near(R.Volume, 40000 - 20 * 20 * 4, 1E-6),
      'bolsao com topo coplanar: fechado e volume certo ' + E);
    Check(R.FaceIndex('Bolsao/zmin') >= 0, 'fundo do bolsao vem da ferramenta');
    FreeAll;
    { ressalto em cima (encostado) }
    B := CadMakeBox(V3(10, 10, 10), V3(30, 30, 20), 'Ressalto');
    R := CadBoolean(A, B, boUnion, E);
    Check((R <> nil) and R.IsClosed and Near(R.Volume, 40000 + 4000, 1E-6), 'ressalto encostado: uniao fechada ' + E);
    Check(CadMeshComponents(R) = 1, 'ressalto encostado vira uma peca so');
    FreeAll;
    { lado a lado, face inteira em comum }
    B := CadMakeBox(V3(80, 0, 0), V3(120, 50, 10), 'Lado');
    R := CadBoolean(A, B, boUnion, E);
    Check((R <> nil) and R.IsClosed and Near(R.Volume, 60000, 1E-6) and (CadMeshComponents(R) = 1),
      'blocos lado a lado se fundem ' + E);
    FreeAll;
    { separados }
    B := CadMakeBox(V3(200, 0, 0), V3(210, 10, 10), 'Longe');
    R := CadBoolean(A, B, boUnion, E);
    Check((R <> nil) and Near(R.Volume, 41000, 1E-6) and (CadMeshComponents(R) = 2), 'uniao de pecas separadas: 2 componentes');
    Parts := CadSplitComponents(R);
    try
      Check(Parts.Count = 2, 'separa em 2 malhas');
      V0 := 0;
      for I := 0 to Parts.Count - 1 do
      begin
        Check(TCadMesh(Parts[I]).IsClosed, 'parte fechada');
        V0 := V0 + TCadMesh(Parts[I]).Volume;
      end;
      Check(Near(V0, 41000, 1E-6), 'volumes das partes somam o total');
    finally
      for I := 0 to Parts.Count - 1 do
        TCadMesh(Parts[I]).Free;
      Parts.Free;
    end;
    FreeAll;
    { intersecao }
    B := CadMakeBox(V3(70, 40, -5), V3(100, 60, 5), 'X');
    R := CadBoolean(A, B, boIntersection, E);
    Check((R <> nil) and R.IsClosed and Near(R.Volume, 10 * 10 * 5, 1E-6), 'intersecao de blocos ' + E);
    FreeAll;
    { corte que nao toca }
    B := CadMakeBox(V3(200, 0, 0), V3(210, 10, 10), 'Fora');
    R := CadBoolean(A, B, boDifference, E);
    Check((R <> nil) and Near(R.Volume, 40000, 1E-6), 'corte fora da peca nao muda o volume');
    FreeAll;
    { corte que remove tudo }
    B := CadMakeBox(V3(-10, -10, -10), V3(100, 100, 100), 'Tudo');
    R := CadBoolean(A, B, boDifference, E);
    Check((R <> nil) and (R.TriCount = 0), 'corte que remove tudo deixa malha vazia');
    FreeAll;
  finally
    A.Free;
  end;

  { placa com 4 furos sucessivos (desempenho e robustez) }
  A := CadMakeBox(V3(0, 0, 0), V3(100, 60, 8), 'Placa');
  T0 := GetTickCount64;
  try
    for I := 0 to 3 do
    begin
      Cyl := CadMakeCylinder(V3(15 + I * 23, 30, -2), V3(0, 0, 1), 5, 12, 'F' + IntToStr(I));
      try
        R := CadBoolean(A, Cyl, boDifference, E);
        Check(R <> nil, 'furo ' + IntToStr(I) + ': ' + E);
        Exact := Cyl.Volume / 12 * 8;
      finally
        Cyl.Free;
      end;
      if R = nil then
        Exit;
      A.Free;
      A := R;
      R := nil;
    end;
    Check(A.IsClosed and Near(A.Volume, 48000 - 4 * Exact, 1E-5), Format('placa com 4 furos (%.4f)', [A.Volume]));
    Check(GetTickCount64 - T0 < 10000, Format('4 furos em menos de 10 s (%d ms)', [GetTickCount64 - T0]));
    { cilindro cruzando cilindro (furo transversal) }
    Cyl := CadMakeCylinder(V3(-5, 30, 4), V3(1, 0, 0), 2, 110, 'Trans');
    try
      { limite conhecido (TAREFA.md): cilindro cortando cilindro gera lascas
        demais para a malha; a operacao deve falhar com mensagem, sem quebrar
        e sem devolver malha aberta }
      R := CadBoolean(A, Cyl, boDifference, E);
      Check(((R <> nil) and R.IsClosed and (R.Volume < A.Volume)) or ((R = nil) and (E <> '')),
        'furo transversal: fechado ou recusado com mensagem');
    finally
      Cyl.Free;
      FreeAndNil(R);
    end;
  finally
    A.Free;
  end;
end;

{ ---------- fase 2C: reconstrucao e operacoes ---------- }

{ Retangulo totalmente definido no plano dado. }
function RectSketch(D: TCadDocument; const APlane: string; X0, Y0, W, H: Double): TCadSketch;
var
  L: Integer;
begin
  Result := D.AddSketch(APlane);
  L := Result.AddRectangle(X0, Y0, X0 + W, Y0 + H);
  Result.AddFixed(L, 1);
  Result.AddDimension(ckHorizontalDistance, L, 0, 0, 0, W);
  Result.AddDimension(ckVerticalDistance, L + 1, 0, 0, 0, H);
end;

function RegionsArea(S: TCadSketch): Double;
var
  P: TCadProfileResult;
  I: Integer;
begin
  P := CadSketchProfiles(S, 0.01);
  Result := 0;
  for I := 0 to High(P.Regions) do
    Result := Result + P.Regions[I].Area;
end;

procedure TestRebuild;
var
  D, D2: TCadDocument;
  RB, RB2: TCadRebuilder;
  S1, S2, S3, S4: TCadSketch;
  X1, X2, X3, X4: TCadExtrude;
  RV: TCadRevolve;
  P30, PM, PA: TCadPlane;
  E, J: string;
  V, Exact, HolesArea, Dl: Double;
  B: TCadBox3;
  Bd: TCadBody;
  F, I, L: Integer;
begin
  { ----- suporte: base + dois furos num esboco sobre a face de cima ----- }
  D := TCadDocument.Create;
  RB := TCadRebuilder.Create(D);
  try
    S1 := RectSketch(D, 'plane:1', 0, 0, 80, 50);
    X1 := D.AddExtrude(S1.Id, 10);
    Check(RB.Rebuild = 0, 'base reconstruida sem erro: ' + X1.Message);
    Check((RB.BodyCount = 1) and Near(RB.TotalVolume, 40000, 1E-6), 'base 80x50x10 = 40000 mm3');
    Check(S1.State = fsOk, 'esboço da base ok');
    Check(RB.FindFace('Ressalto-Extrusão1/fim', Bd, F), 'face do fim da base com nome estavel');
    S2 := D.AddSketch('face:Ressalto-Extrusão1/fim');
    S2.AddCircle(20, 25, 4);
    S2.AddCircle(60, 25, 4);
    X2 := D.AddExtrude(S2.Id, 0, True);
    X2.Dir1.EndCond := ecThroughAll;
    Check(RB.Rebuild = 0, 'furos passantes sem erro: ' + X2.Message);
    HolesArea := RegionsArea(S2);
    if RB.OcctActive then
      HolesArea := 2 * Pi * 16;   { OpenCascade: circulo exato }
    Check(Near(RB.TotalVolume, 40000 - HolesArea * 10, 1E-4),
      Format('volume com 2 furos (%.4f x %.4f)', [RB.TotalVolume, 40000 - HolesArea * 10]));
    Check(RB.FindFace('Corte-Extrusão1/lat:' + IntToStr(S2.Entity(0).Id), Bd, F) and
      (Bd.Mesh.Faces[F].Surf = skCylinder), 'parede do furo e cilindrica e tem nome estavel');
    Check(Near(RB.MassKg, CadMassKg(D.MaterialData, RB.TotalVolume), 1E-12), 'massa pelo material');
    { cache: nada mudou }
    RB.Rebuild;
    Check(RB.Recomputed = 0, Format('sem mudanca nada e recalculado (%d)', [RB.Recomputed]));
    { mudar a cota da base }
    S1.SetDimension('D1', 100);
    Check(RB.Rebuild = 0, 'reconstroi depois de mudar a cota');
    Check(Near(RB.TotalVolume, 50000 - HolesArea * 10, 1E-4), 'base 100 mm: volume atualizado e furos mantidos');
    Check(RB.Recomputed >= 2, 'recalcula a base e os furos');
    { retrocesso: antes dos furos }
    D.RollbackIndex := D.IndexOfId(X2.Id);
    RB.Rebuild;
    Check(Near(RB.TotalVolume, 50000, 1E-6), 'barra de retrocesso antes dos furos');
    D.RollbackIndex := -1;
    { suprimir os furos }
    X2.Suppressed := True;
    RB.Rebuild;
    Check(Near(RB.TotalVolume, 50000, 1E-6), 'furos suprimidos');
    X2.Suppressed := False;
    RB.Rebuild;
    { JSON ida e volta reconstroi igual }
    J := D.ToJSON;
    D2 := TCadDocument.Create;
    RB2 := TCadRebuilder.Create(D2);
    try
      Check(D2.LoadFromJSON(J, E), 'le o suporte do JSON: ' + E);
      Check((RB2.Rebuild = 0) and Near(RB2.TotalVolume, RB.TotalVolume, 1E-6), 'arquivo reaberto reconstroi o mesmo solido');
    finally
      RB2.Free;
      D2.Free;
    end;
    { referencia perdida: face apagada }
    S2.PlaneRef := 'face:Ressalto-Extrusão1/naoexiste';
    Check(RB.Rebuild >= 1, 'face inexistente gera erro');
    Check((S2.State = fsOk) and (X2.State = fsError) and (Pos('não existe', X2.Message) > 0),
      'operacao com referencia perdida fica com erro na arvore: ' + X2.Message);
    Check(Near(RB.TotalVolume, 50000, 1E-6), 'operacao com erro nao muda o solido');
  finally
    RB.Free;
    D.Free;
  end;

  { ----- condicoes finais ----- }
  D := TCadDocument.Create;
  RB := TCadRebuilder.Create(D);
  try
    S1 := RectSketch(D, 'plane:1', 0, 0, 80, 50);
    X1 := D.AddExtrude(S1.Id, 10);
    X1.Dir1.EndCond := ecMidPlane;
    RB.Rebuild;
    B := RB.Body(0).Mesh.Bounds;
    Check(Near(B.Min.Z, -5, 1E-9) and Near(B.Max.Z, 5, 1E-9), 'plano medio: Z de -5 a 5');
    X1.Dir1.EndCond := ecBlind;
    { plano a 30 mm e plano medio entre Frontal e ele }
    P30 := D.AddPlane(ptOffset, ['plane:1'], 30);
    PM := D.AddPlane(ptMidPlane, ['plane:1', 'plane:' + IntToStr(P30.Id)]);
    RB.Rebuild;
    Check(P30.FrameValid and Near(P30.Frame.Origin.Z, 30, 1E-9), 'plano deslocado a 30 mm');
    Check(PM.FrameValid and Near(PM.Frame.Origin.Z, 15, 1E-9) and NearV(PM.Frame.Normal, V3(0, 0, 1)), 'plano medio a 15 mm');
    { ate a superficie (plano paralelo) }
    S3 := RectSketch(D, 'plane:1', 100, 0, 10, 10);
    X3 := D.AddExtrude(S3.Id, 0);
    X3.Dir1.EndCond := ecUpToSurface;
    X3.Dir1.Target := 'plane:' + IntToStr(P30.Id);
    RB.Rebuild;
    Check((X3.State = fsWarning) and (Pos('corpo separado', X3.Message) > 0), 'ressalto separado avisa multicorpo');
    Check((RB.BodyCount = 2) and Near(RB.TotalVolume, 40000 + 3000, 1E-6), 'ate a superficie: 10x10x30');
    { deslocamento da superficie }
    X3.Dir1.EndCond := ecOffsetFromSurface;
    X3.Dir1.Offset := 5;
    RB.Rebuild;
    Check(Near(RB.TotalVolume, 40000 + 2500, 1E-6), 'deslocamento de 5 mm da superficie: 25 mm');
    { ate o vertice }
    S4 := D.AddSketch('plane:' + IntToStr(P30.Id));
    I := S4.AddPoint(0, 0);
    X3.Dir1.EndCond := ecUpToVertex;
    X3.Dir1.Target := Format('sketch:%d/%d.1', [S4.Id, I]);
    RB.Rebuild;
    Check((X3.State <> fsError) and Near(RB.TotalVolume, 43000, 1E-6), 'ate o vertice a 30 mm: ' + X3.Message);
    X3.Suppressed := True;
    { ate o proximo: placa em z=30..35, ressalto partindo do topo da base }
    S4 := RectSketch(D, 'plane:' + IntToStr(P30.Id), 0, 0, 80, 50);
    X4 := D.AddExtrude(S4.Id, 5);
    S3 := RectSketch(D, 'face:Ressalto-Extrusão1/fim', 10, 10, 10, 10);
    X2 := D.AddExtrude(S3.Id, 0);
    X2.Dir1.EndCond := ecUpToNext;
    RB.Rebuild;
    Check(X2.State = fsOk, 'ate o proximo sem erro: ' + X2.Message);
    Check((RB.BodyCount = 1) and Near(RB.TotalVolume, 40000 + 20000 + 10 * 10 * 20, 1E-5),
      Format('ate o proximo une base, coluna de 20 mm e placa (%d corpos, %.3f)', [RB.BodyCount, RB.TotalVolume]));
    X4.Suppressed := True;
    RB.Rebuild;
    Check((X2.State = fsError) and (Pos('inverta', X2.Message) > 0), 'ate o proximo sem face a frente gera erro');
    X4.Suppressed := False;
    { corte passante nos dois sentidos a partir do plano medio }
    S3 := D.AddSketch('plane:' + IntToStr(PM.Id));
    S3.AddCircle(40, 25, 3);
    X3 := D.AddExtrude(S3.Id, 0, True);
    X3.Dir1.EndCond := ecThroughAllBoth;
    RB.Rebuild;
    V := RegionsArea(S3);
    if RB.OcctActive then
      V := Pi * 9;
    Check((X3.State = fsOk) and Near(RB.TotalVolume, 40000 + 20000 + 2000 - V * 15, 1E-4),
      Format('passante nos dois sentidos fura base e placa (%.4f)', [RB.TotalVolume]));
  finally
    RB.Free;
    D.Free;
  end;

  { ----- ate superficie inclinada ----- }
  D := TCadDocument.Create;
  RB := TCadRebuilder.Create(D);
  try
    S1 := D.AddSketch('plane:1');
    L := S1.AddLine(0, 40, 100, 40, True);
    PA := D.AddPlane(ptAngle, ['plane:2', Format('sketch:%d/%d', [S1.Id, L])], 30);
    S2 := RectSketch(D, 'plane:2', 0, -10, 10, 10);
    X1 := D.AddExtrude(S2.Id, 0);
    X1.Dir1.EndCond := ecUpToSurface;
    X1.Dir1.Target := 'plane:' + IntToStr(PA.Id);
    RB.Rebuild;
    Check(PA.FrameValid, 'plano em angulo: ' + PA.Message);
    Exact := 100 * (40 - 5 * Tan(30 * Pi / 180));
    Check((X1.State <> fsError) and RelNear(RB.TotalVolume, Exact, 1E-6),
      Format('ate superficie inclinada (%.4f x %.4f) %s', [RB.TotalVolume, Exact, X1.Message]));
    Check(RB.FindFace('Ressalto-Extrusão1/fim', Bd, F) and (Bd.Mesh.Faces[F].Surf = skPlane),
      'face inclinada do fim com nome estavel');
  finally
    RB.Free;
    D.Free;
  end;

  { ----- inclinacao, recurso fino, contornos, inverter lado ----- }
  D := TCadDocument.Create;
  RB := TCadRebuilder.Create(D);
  try
    S1 := RectSketch(D, 'plane:1', 0, 0, 80, 50);
    X1 := D.AddExtrude(S1.Id, 10);
    X1.Dir1.Draft := 5;
    RB.Rebuild;
    Dl := 10 * Tan(5 * Pi / 180);
    Check(Near(RB.TotalVolume, 10 * (4000 - Dl * 130 + 4 / 3 * Dl * Dl), 1E-6), 'ressalto com inclinacao de 5 graus');
    X1.Dir1.Draft := 0;
    { inverter lado a cortar: sobra so o quadrado }
    S2 := RectSketch(D, 'plane:1', 10, 10, 20, 20);
    X2 := D.AddExtrude(S2.Id, 0, True);
    X2.Dir1.EndCond := ecThroughAllBoth;
    X2.FlipSide := True;
    RB.Rebuild;
    Check(Near(RB.TotalVolume, 4000, 1E-6), 'inverter lado a cortar deixa so o quadrado');
    X2.FlipSide := False;
    RB.Rebuild;
    Check(Near(RB.TotalVolume, 36000, 1E-6), 'corte normal tira o quadrado');
    { corte cego no mesmo plano da base: a normal aponta para fora do
      material; o corte inverte sozinho e avisa }
    X2.Suppressed := True;
    S3 := RectSketch(D, 'plane:1', 10, 10, 20, 20);
    X3 := D.AddExtrude(S3.Id, 4, True);
    RB.Rebuild;
    Check(Near(RB.TotalVolume, 40000 - 400 * 4, 1E-6) and (X3.State = fsWarning) and
      (Pos('invertida automaticamente', X3.Message) > 0), 'corte do plano da base entra na peca: ' + X3.Message);
    X3.Dir1.Reverse := True;
    RB.Rebuild;
    Check(Near(RB.TotalVolume, 40000 - 400 * 4, 1E-6) and (X3.State = fsOk), 'invertido a mao: sem aviso');
    X3.Suppressed := True;
    X2.Suppressed := False;
    { corte que nao toca }
    S3 := RectSketch(D, 'plane:1', 200, 0, 10, 10);
    X3 := D.AddExtrude(S3.Id, 5, True);
    RB.Rebuild;
    Check((X3.State = fsWarning) and (Pos('não intercepta', X3.Message) > 0), 'corte fora avisa: ' + X3.Message);
    X3.Suppressed := True;
    { contornos selecionados }
    S3 := D.AddSketch('plane:1');
    S3.AddRectangle(100, 0, 110, 10);
    S3.AddRectangle(120, 0, 140, 10);
    X3 := D.AddExtrude(S3.Id, 5);
    X3.Merge := False;
    X3.Contours := ['region:' + IntToStr(S3.Entity(4).Id)];
    RB.Rebuild;
    Check(Near(RB.TotalVolume, 36000 + 1000, 1E-6), 'contornos selecionados: so o segundo retangulo (200x5)');
    X3.Contours := ['region:999'];
    RB.Rebuild;
    Check(X3.State = fsError, 'contorno inexistente gera erro');
  finally
    RB.Free;
    D.Free;
  end;

  { ----- recurso fino ----- }
  D := TCadDocument.Create;
  RB := TCadRebuilder.Create(D);
  try
    S1 := RectSketch(D, 'plane:1', 0, 0, 20, 20);
    X1 := D.AddExtrude(S1.Id, 10);
    X1.Thin := True;
    X1.ThinType := ttOneDirection;
    X1.ThinT1 := 2;
    RB.Rebuild;
    Check(Near(RB.TotalVolume, (24 * 24 - 20 * 20) * 10, 1E-6), 'fino fechado para fora: 1760 ' + X1.Message);
    Check(RB.FindFace(Format('Ressalto-Extrusão1/lat:%d/out', [S1.Entity(0).Id]), Bd, F) and
      RB.FindFace(Format('Ressalto-Extrusão1/lat:%d/in', [S1.Entity(0).Id]), Bd, F), 'faces /out e /in do fino');
    X1.ThinType := ttMidPlane;
    RB.Rebuild;
    Check(Near(RB.TotalVolume, (22 * 22 - 18 * 18) * 10, 1E-6), 'fino plano medio: 1600');
    X1.ThinType := ttOneDirection;
    X1.CapEnds := True;
    X1.CapThickness := 1;
    RB.Rebuild;
    Check(Near(RB.TotalVolume, 24 * 24 * 10 - 20 * 20 * 8, 1E-6),
      Format('tampar extremidades (%.3f) %s', [RB.TotalVolume, X1.Message]));
  finally
    RB.Free;
    D.Free;
  end;
  D := TCadDocument.Create;
  RB := TCadRebuilder.Create(D);
  try
    S1 := D.AddSketch('plane:1');
    S1.AddLine(0, 0, 20, 0);
    S1.AddLine(20, 0, 20, 20);
    X1 := D.AddExtrude(S1.Id, 5);
    RB.Rebuild;
    Check((X1.State = fsError) and (Pos('Recurso fino', X1.Message) > 0), 'perfil aberto sem fino: erro ' + X1.Message);
    X1.Thin := True;
    X1.ThinT1 := 2;
    RB.Rebuild;
    Check((X1.State = fsOk) and Near(RB.TotalVolume, 76 * 5, 1E-6), Format('fino aberto em L (%.4f) %s', [RB.TotalVolume, X1.Message]));
    Check(RB.FindFace('Ressalto-Extrusão1/ponta1', Bd, F) and RB.FindFace('Ressalto-Extrusão1/ponta2', Bd, F), 'pontas do fino aberto');
  finally
    RB.Free;
    D.Free;
  end;

  { ----- revolucao e corte revolucionado ----- }
  D := TCadDocument.Create;
  RB := TCadRebuilder.Create(D);
  try
    S1 := D.AddSketch('plane:1');
    S1.AddRectangle(0, 0, 10, 40);
    S1.AddCenterline(0, -5, 0, 50);
    RV := D.AddRevolve(S1.Id, 360);
    RB.Rebuild;
    Check(RV.State = fsOk, 'revolucao sem erro: ' + RV.Message);
    Check(RelNear(RB.TotalVolume, Pi * 100 * 40, 0.005), Format('eixo revolucionado r10 x 40 (%.2f)', [RB.TotalVolume]));
    S2 := D.AddSketch('plane:1');
    S2.AddRectangle(6, 30, 12, 40);
    S2.AddCenterline(0, 0, 0, 10);
    RV := D.AddRevolve(S2.Id, 360, True);
    RB.Rebuild;
    Check(RV.State = fsOk, 'corte revolucionado sem erro: ' + RV.Message);
    Check(RelNear(RB.TotalVolume, Pi * 100 * 40 - Pi * (100 - 36) * 10, 0.005), 'rebaixo revolucionado na ponta');
    S3 := D.AddSketch('plane:1');
    S3.AddRectangle(20, 0, 30, 10);
    RV := D.AddRevolve(S3.Id, 90);
    RB.Rebuild;
    Check((RV.State = fsError) and (Pos('linha de centro', RV.Message) > 0), 'revolucao sem eixo: erro');
    RV.AxisRef := Format('sketch:%d/%d', [S1.Id, S1.Entity(4).Id]);
    RB.Rebuild;
    Check(RV.State <> fsError, 'eixo de outro esboço no mesmo plano: ' + RV.Message);
  finally
    RB.Free;
    D.Free;
  end;

  { ----- primeira operacao como corte ----- }
  D := TCadDocument.Create;
  RB := TCadRebuilder.Create(D);
  try
    S1 := RectSketch(D, 'plane:1', 0, 0, 10, 10);
    X1 := D.AddExtrude(S1.Id, 5, True);
    Check((RB.Rebuild = 1) and (Pos('Corte sem corpo', X1.Message) > 0), 'corte como primeira operacao: erro');
  finally
    RB.Free;
    D.Free;
  end;
end;

procedure TestCamera;
var
  C: TCadCamera;
  F: TCadFrame;
  P, O, D, Q: TCadVec3;
  S, S2: TCadScreenPt;
  B: TCadBox3;
  I: Integer;
  AllIn: Boolean;
begin
  C := TCadCamera.Create;
  try
    C.SetViewport(800, 600);
    C.StdView(svFront);
    Check(NearV(C.Back, V3(0, 0, 1)) and NearV(C.Up, V3(0, 1, 0)) and NearV(C.Right, V3(1, 0, 0)),
      'vista Frontal: olha de +Z, X a direita, Y para cima');
    C.StdView(svTop);
    Check(NearV(C.Back, V3(0, 1, 0)) and NearV(C.Right, V3(1, 0, 0)) and NearV(C.Up, V3(0, 0, -1)),
      'vista Superior: olha de +Y, X a direita, -Z para cima');
    C.StdView(svRight);
    Check(NearV(C.Right, V3(0, 0, -1)), 'vista Direita: -Z a direita');
    C.StdView(svIso);
    Check(NearV(C.Back, VNorm(V3(1, 1, 1))) and (C.Up.Y > 0), 'isometrica com Y para cima');
    Check(Near(VDot(C.Right, C.Up), 0) and Near(VLen(C.Right), 1), 'base ortonormal');
    F := StdFrame(spSuperior);
    C.NormalTo(F, False);
    Check(NearV(C.Back, F.Normal) and NearV(C.Right, F.XDir) and NearV(C.Up, F.YDir),
      'Normal a: x do plano a direita, y para cima');
    C.NormalTo(F, True);
    Check(NearV(C.Back, VNeg(F.Normal)) and NearV(C.Up, F.YDir), 'Normal a repetido vira o lado');
    { projecao e raio }
    C.StdView(svIso);
    C.Scale := 3;
    P := V3(12, -7, 30);
    S := C.Project(P);
    C.ScreenRay(S.X, S.Y, O, D);
    Q := VSub(P, O);
    Check(VLen(VCross(Q, D)) < 1E-6, 'raio do pixel passa pelo ponto projetado (ortografica)');
    C.Perspective := True;
    S := C.Project(P);
    C.ScreenRay(S.X, S.Y, O, D);
    Check(VLen(VCross(VSub(P, O), D)) < 1E-6 * VLen(VSub(P, O)) + 1E-6,
      'raio do pixel passa pelo ponto projetado (perspectiva)');
    C.Perspective := False;
    { zoom no cursor }
    S := C.Project(P);
    C.ZoomAt(1.7, S.X, S.Y);
    S2 := C.Project(P);
    Check(Near(S.X, S2.X, 1E-6) and Near(S.Y, S2.Y, 1E-6) and Near(C.Scale, 5.1),
      'zoom mantem o ponto sob o cursor');
    { orbita mantem a base }
    C.Orbit(37, -21);
    Check(Near(VDot(C.Right, C.Up), 0) and Near(VDot(C.Back, C.Up), 0) and
      Near(VLen(C.Back), 1) and Near(VDot(VCross(C.Right, C.Up), C.Back), 1), 'orbita mantem a base direita');
    { girar em torno de um ponto: o ponto fica parado na tela }
    Q := V3(30, 10, -5);
    S := C.Project(Q);
    C.OrbitAbout(55, -30, Q);
    S2 := C.Project(Q);
    Check(Near(S.X, S2.X, 1E-6) and Near(S.Y, S2.Y, 1E-6), 'girar em torno do centro escolhido');
    C.Roll(40);
    Check(Near(VDot(C.Right, C.Up), 0) and Near(VLen(C.Up), 1), 'rolar mantem a base');
    S := C.Project(P);
    Q := C.Unproject(S.X, S.Y, S.Depth);
    Check(NearV(Q, P, 1E-6), 'desprojetar o pixel com a profundidade devolve o ponto');
    C.Perspective := True;
    S := C.Project(P);
    Q := C.Unproject(S.X, S.Y, S.Depth);
    Check(NearV(Q, P, 1E-6), 'desprojetar em perspectiva');
    C.Perspective := False;
    { pan }
    S := C.Project(P);
    C.Pan(10, 5);
    S2 := C.Project(P);
    Check(Near(S2.X - S.X, 10, 1E-6) and Near(S2.Y - S.Y, 5, 1E-6), 'pan segue o mouse');
    { enquadrar }
    B := BoxEmpty;
    BoxAdd(B, V3(-50, 0, 0));
    BoxAdd(B, V3(150, 80, 40));
    C.Fit(B);
    AllIn := True;
    for I := 0 to 7 do
    begin
      if (I and 1) = 0 then Q.X := B.Min.X else Q.X := B.Max.X;
      if (I and 2) = 0 then Q.Y := B.Min.Y else Q.Y := B.Max.Y;
      if (I and 4) = 0 then Q.Z := B.Min.Z else Q.Z := B.Max.Z;
      S := C.Project(Q);
      if (S.X < 0) or (S.X > 800) or (S.Y < 0) or (S.Y > 600) then
        AllIn := False;
    end;
    Check(AllIn and (C.Scale > 2), 'enquadrar (F) deixa a caixa toda na tela');
  finally
    C.Free;
  end;
end;

procedure TestRender;
var
  C: TCadCamera;
  R: TCadRaster;
  M: TCadMesh;
  Cache: TCadMeshCache;
  Opt: TCadDrawOptions;
  S: TCadScreenPt;
  Tag, Face, I, NF, Code, Cnt: Integer;
  T: Double;
  O, D: TCadVec3;
  Nm: string;
begin
  C := TCadCamera.Create;
  R := TCadRaster.Create;
  M := CadMakeBox(V3(0, 0, 0), V3(40, 30, 20), 'Caixa');
  Cache := TCadMeshCache.Create(M);
  try
    NF := 0;
    for I := 0 to High(Cache.Edges) do
      if Cache.Edges[I].Feature then
        Inc(NF);
    Check(NF = 12, Format('caixa: 12 arestas de recurso (%d)', [NF]));
    R.SetSize(200, 150);
    C.SetViewport(200, 150);
    C.StdView(svFront);
    C.Fit(M.Bounds);
    R.BeginFrame(C);
    Opt := CadDrawOptions(CAD_PART_COLOR, 3);
    R.DrawMesh(Cache, Opt);
    Code := R.IdAt(100, 75);
    CadPickDecode(Code, Tag, Face);
    Nm := '';
    if Face >= 0 then
      Nm := M.Faces[Face].Name;
    Check((Tag = 3) and (Face >= 0) and (Abs(M.Faces[Face].Axis.Z - 1) < 1E-6),
      'selecao no centro da vista Frontal pega a face +Z (' + Nm + ')');
    Check(R.IdAt(2, 2) = 0, 'canto da tela e fundo');
    Check(R.DepthAt(100, 75) < 1E29, 'profundidade escrita');
    { a borda da peca tem aresta escura }
    S := C.Project(V3(0, 15, 20));
    Check(R.ColorAt(Round(S.X), Round(S.Y)) = CAD_EDGE_COLOR, 'aresta desenhada na borda');
    { raio pelo pixel acha a mesma face }
    C.ScreenRay(100.5, 75.5, O, D);
    I := CadRayMesh(M, O, D, T);
    Check((I >= 0) and (M.Tris[I].Face = Face), 'raio de selecao acha a mesma face');
    { secao: corta metade em X }
    R.SetSection(True, V3(20, 0, 0), V3(1, 0, 0));
    R.BeginFrame(C);
    R.DrawMesh(Cache, Opt);
    S := C.Project(V3(30, 15, 20));
    Check(R.IdAt(Round(S.X), Round(S.Y)) = 0, 'secao remove o lado positivo');
    S := C.Project(V3(10, 15, 20));
    Check(R.IdAt(Round(S.X), Round(S.Y)) <> 0, 'secao mantem o lado negativo');
    R.SetSection(False, V3(0, 0, 0), V3(1, 0, 0));
    { arame nao preenche }
    R.Style := dsWireframe;
    R.BeginFrame(C);
    R.DrawMesh(Cache, Opt);
    Check(R.IdAt(100, 75) = 0, 'arame: centro vazio');
    { linhas ocultas removidas: Id mas cor de fundo }
    R.Style := dsHiddenRemoved;
    R.BeginFrame(C);
    R.DrawMesh(Cache, Opt);
    Check((R.IdAt(100, 75) <> 0) and (R.ColorAt(100, 75) <> CAD_PART_COLOR), 'HLR: superficie sem cor de peca');
    { previa translucida nao escreve profundidade }
    R.Style := dsShadedEdges;
    R.BeginFrame(C);
    Opt.Alpha := 0.5;
    R.DrawMesh(Cache, Opt);
    Check(R.DepthAt(100, 75) > 1E29, 'previa translucida nao ocupa profundidade');
    { cilindro: silhueta e aresta suave }
    Cache.Free;
    M.Free;
    M := CadMakeCylinder(V3(0, 0, 0), V3(0, 1, 0), 10, 30, 'Cil', 32);
    Cache := TCadMeshCache.Create(M);
    Cnt := 0;
    for I := 0 to High(Cache.Edges) do
      if Cache.Edges[I].Feature then
        Inc(Cnt);
    Check(Cnt = 64, Format('cilindro: so os dois circulos sao arestas de recurso (%d)', [Cnt]));
  finally
    Cache.Free;
    M.Free;
    R.Free;
    C.Free;
  end;
end;

procedure TestSketchTools;
var
  D: TCadDocument;
  S: TCadSketch;
  T: TCadSketchSession;
  E: TSketchEntity;
  N0, I, CntH, CntV, CntC: Integer;
  C: TSketchConstraint;
  V: Double;
begin
  D := TCadDocument.Create;
  try
    D.NewPart;
    S := D.AddSketch('plane:1');
    T := TCadSketchSession.Create(D, S);
    try
      T.PickTol := 1.5;
      { linha em cadeia partindo da origem, quase horizontal e depois vertical }
      T.Tool := tkLine;
      T.Click(V2(0.4, -0.3));
      T.Click(V2(50, 1.2));
      T.Click(V2(51, 30));
      T.Click(V2(0.5, 0.2));   { fecha na origem? nao: a origem ja e o inicio }
      Check(S.EntityCount = 3, Format('linha em cadeia: 3 linhas (%d)', [S.EntityCount]));
      E := S.Entity(0);
      Check(Near(E.P1.X, 0) and Near(E.P1.Y, 0), 'inicio capturado na origem');
      Check(Near(E.P2.Y, 0, 1E-6), 'linha quase horizontal travada');
      CntH := 0; CntV := 0; CntC := 0;
      for I := 0 to S.ConstraintCount - 1 do
      begin
        C := S.Constraint(I);
        case C.Kind of
          ckHorizontal: Inc(CntH);
          ckVertical: Inc(CntV);
          ckCoincident: Inc(CntC);
        end;
      end;
      Check((CntH = 1) and (CntV = 1), Format('relacoes automaticas H=%d V=%d', [CntH, CntV]));
      Check(CntC = 4, Format('coincidentes: origem, 2 juncoes e fechamento (%d)', [CntC]));
      Check(T.ClickCount = 0, 'fechar num ponto existente encerra a cadeia');
      Check(T.LastSolve.Status = ssUnderDefined, 'triangulo ainda subdefinido');
      { cota inteligente: comprimento da linha horizontal = 60 }
      N0 := S.ConstraintCount;
      I := T.AddSmartDimension(PickItem(S.Entity(0).Id, 0), PickItem(0, 0), False, '60');
      Check((I > 0) and (S.ConstraintCount = N0 + 1), 'cota de comprimento criada');
      E := S.Entity(0);
      Check(Near(Sqrt(Sqr(E.P2.X - E.P1.X) + Sqr(E.P2.Y - E.P1.Y)), 60, 1E-6), 'cota dirige o comprimento (60)');
      I := T.AddSmartDimension(PickItem(S.Entity(1).Id, 0), PickItem(0, 0), False, '40');
      Check(T.LastSolve.Status = ssFullyDefined, 'triangulo com 2 cotas: totalmente definido (' +
        CAD_SKETCH_STATUS_NAMES[T.LastSolve.Status] + ')');
      { terceira cota superdefine: vira dirigida }
      I := T.AddSmartDimension(PickItem(S.Entity(2).Id, 0), PickItem(0, 0), False, '');
      C := S.Constraint(S.ConstraintIndex(I));
      Check(not C.Driving and Near(C.Value, Sqrt(60 * 60 + 40 * 40), 1E-6), 'cota extra vira dirigida com o valor medido');
      { circulo e cota de diametro }
      T.Tool := tkCircle;
      T.Click(V2(20, 10));
      T.Click(V2(25, 10));
      Check(S.Entity(S.EntityCount - 1).Kind = seCircle, 'circulo pelo centro e raio');
      I := T.AddSmartDimension(PickItem(S.Entity(S.EntityCount - 1).Id, 0), PickItem(0, 0), False, '8');
      Check(Near(S.Entity(S.EntityCount - 1).Radius, 4, 1E-6), 'cota de diametro 8');
      { relacao pela selecao: ponto medio nao cabe em circulo }
      T.Tool := tkSelect;
      T.Click(V2(24, 10));
      Check(Length(T.Selection) = 1, 'selecionar o circulo');
      Check(not T.AddRelation(ckMidpoint), 'relacao que nao cabe e recusada');
      { retangulo }
      T.Tool := tkRectangle;
      N0 := S.EntityCount;
      T.Click(V2(-30, -20));
      T.Click(V2(-10, -5));
      Check(S.EntityCount = N0 + 4, 'retangulo de canto: 4 linhas');
      { arco de 3 pontos ligado ao fim de uma linha }
      T.Tool := tkArc3P;
      N0 := S.EntityCount;
      T.Click(V2(-10, -5));
      T.Click(V2(-10, 15));
      T.Click(V2(0, 5));
      Check(S.EntityCount = N0 + 1, 'arco de 3 pontos');
      E := S.Entity(S.EntityCount - 1);
      Check(Near(E.Radius, 10, 1E-6), 'arco de raio 10');
      { apagar }
      T.Tool := tkSelect;
      T.Click(V2(-10 + 10, 5 + 0.0001));
      N0 := S.EntityCount;
      Check(T.DeleteSelection and (S.EntityCount = N0 - 1), 'apagar a entidade selecionada');
      { angulo entre duas linhas }
      I := T.AddSmartDimension(PickItem(S.Entity(0).Id, 0), PickItem(S.Entity(1).Id, 0), True, '');
      Check((I > 0) and (S.Constraint(S.ConstraintIndex(I)).Kind = ckAngle), 'duas linhas: cota angular');
      Check(CadMeasureDimension(S, S.ConstraintIndex(I), V) and (V > 0), 'angulo medido');
    finally
      T.Free;
    end;
  finally
    D.Free;
  end;
end;

{ Suporte do criterio de pronto (TAREFA): base 80 x 50 x 10, dois furos
  Ø8 passantes, bolso retangular 20 x 7 x 5 e ressalto revolucionado
  Ø20 x 15. Devolve o volume analitico. }
function BuildSupport(D: TCadDocument; out BaseSketch: TCadSketch): Double;
var
  S2, S3, S4: TCadSketch;
  L, C: Integer;
  X: TCadExtrude;
  E1: TCadExtrude;
  R: TCadRevolve;
begin
  D.NewPart;
  D.Name := 'Suporte';
  BaseSketch := D.AddSketch('plane:2');
  L := BaseSketch.AddRectangle(-40, -25, 40, 25);
  BaseSketch.AddFixed(L, 1);
  BaseSketch.AddDimension(ckHorizontalDistance, L, 0, 0, 0, 80);
  BaseSketch.AddDimension(ckVerticalDistance, L + 1, 0, 0, 0, 50);
  E1 := D.AddExtrude(BaseSketch.Id, 10);
  { furos }
  S2 := D.AddSketch('plane:2');
  C := S2.AddCircle(-30, 0, 4);
  S2.AddDimension(ckDiameter, C, 0, 0, 0, 8);
  C := S2.AddCircle(30, 0, 4);
  S2.AddDimension(ckDiameter, C, 0, 0, 0, 8);
  X := D.AddExtrude(S2.Id, 10, True);
  X.Dir1.EndCond := ecThroughAll;
  X.Dir1.Reverse := True;
  { bolso na face de cima }
  S3 := D.AddSketch('face:' + E1.Name + '/fim');
  S3.AddRectangle(-10, 15, 10, 22);
  D.AddExtrude(S3.Id, 5, True);
  { ressalto revolucionado no plano Frontal }
  S4 := D.AddSketch('plane:1');
  S4.AddCenterline(0, 10, 0, 30);
  S4.AddRectangle(0, 10, 10, 25);
  R := D.AddRevolve(S4.Id, 360);
  if R = nil then;
  Result := 80 * 50 * 10 - 2 * Pi * 16 * 10 - 20 * 7 * 5 + Pi * 100 * 15;
end;

{ Varredura: tubo em cotovelo (linha + arco tangente + linha) no plano Frontal. }
procedure TestSweepAlongPath;
var
  D: TCadDocument;
  RB: TCadRebuilder;
  P, Pr: TCadSketch;
  W, W2: TCadSweep;
  Len, V0, V: Double;
  O: TJSONObject;
  Err: string;
begin
  D := TCadDocument.Create;
  RB := TCadRebuilder.Create(D);
  try
    D.NewPart;
    P := D.AddSketch('plane:1');
    P.AddLine(0, 0, 0, 50);
    P.AddArc(30, 50, 30, 80, 0, 50);
    P.AddLine(30, 80, 80, 80);
    Len := 50 + Pi * 30 / 2 + 50;
    { perfil circular, tubo 10 x 8 }
    W := TCadSweep.Create;
    W.PathSketchId := P.Id;
    W.Circular := True;
    W.Diameter := 10;
    W.InnerDiameter := 8;
    D.AddFeature(W);
    Check(RB.Rebuild = 0, 'varredura: reconstrucao sem erros (' + W.Message + ')');
    Check(RB.BodyCount = 1, 'varredura: um corpo');
    V0 := Pi * (25 - 16) * Len;
    V := RB.TotalVolume;
    Check(Abs(V - V0) / V0 < 0.005, Format('varredura tubo: volume %.1f x analitico %.1f', [V, V0]));
    Check(RB.Body(0).Mesh.CheckClosed(Err), 'varredura: malha fechada ' + Err);
    { gravar e ler mantem os parametros }
    O := TJSONObject.Create;
    try
      W.SaveAll(O);
      W2 := TCadSweep.Create;
      try
        W2.LoadAll(O);
        Check(W2.Circular and (W2.PathSketchId = P.Id) and SameValue(W2.InnerDiameter, 8),
          'varredura: parametros gravados');
      finally
        W2.Free;
      end;
    finally
      O.Free;
    end;
    { perfil grande demais para o raio da curva }
    W.Diameter := 70;
    W.InnerDiameter := 0;
    RB.Rebuild;
    Check(W.State = fsError, 'varredura: perfil maior que o raio da curva da erro');
    { perfil de esboco: dois circulos concentricos no plano Superior (normal ao caminho) }
    D.DeleteFeature(W.Id, Err);
    Pr := D.AddSketch('plane:2');
    Pr.AddCircle(0, 0, 5);
    Pr.AddCircle(0, 0, 4);
    W := TCadSweep.Create;
    W.PathSketchId := P.Id;
    W.SketchId := Pr.Id;
    D.AddFeature(W);
    Check(RB.Rebuild = 0, 'varredura com esboco de perfil: sem erros (' + W.Message + ')');
    V := RB.TotalVolume;
    Check(Abs(V - V0) / V0 < 0.005, Format('varredura esboco: volume %.1f x analitico %.1f', [V, V0]));
  finally
    RB.Free;
    D.Free;
  end;
end;

procedure TestExport;
var
  D: TCadDocument;
  RB: TCadRebuilder;
  Base: TCadSketch;
  V0, V, Vs, Z0, Z1: Double;
  Fn, Err, J1, Txt: string;
  Ms: TMesh;
  I, Loops, F: Integer;
  T: TTriangle;
  Meshes: array of TCadMesh;
  B: TCadBody;
  L: TStringList;
  MR: TCadMeasureResult;
  Refs: TStringList;
  D2: TCadDocument;
begin
  D := TCadDocument.Create;
  RB := TCadRebuilder.Create(D);
  Refs := TStringList.Create;
  try
    V0 := BuildSupport(D, Base);
    Check(RB.Rebuild = 0, 'suporte: reconstrucao sem erros');
    for I := 0 to D.Count - 1 do
      if D.Feature(I).State = fsError then
        Writeln('  ', D.Feature(I).Name, ': ', D.Feature(I).Message);
    Check(RB.BodyCount = 1, 'suporte: um corpo');
    V := RB.TotalVolume;
    Check(Abs(V - V0) / V0 < 0.005, Format('suporte: volume %.1f x analitico %.1f (0,5%%)', [V, V0]));
    { STL binario em pe, lido pelo importador do MultiSlicer }
    SetLength(Meshes, 1);
    Meshes[0] := RB.Body(0).Mesh;
    Fn := GetTempDir + 'mcad_teste.stl';
    Check(CadExportSTL(Meshes, Fn, True, soYToZ, V3(0, 0, 0), 'Suporte', Err), 'STL binario gravado ' + Err);
    Ms := TMesh.Create;
    try
      Check(TSTLImporter.Load(Fn, Ms) and (Ms.Count = Meshes[0].TriCount), 'MultiSlicer le o STL binario');
      Vs := 0;
      for I := 0 to Ms.Count - 1 do
      begin
        T := Ms.Triangle(I);
        Vs := Vs + (T.A.X * (T.B.Y * T.C.Z - T.B.Z * T.C.Y) - T.A.Y * (T.B.X * T.C.Z - T.B.Z * T.C.X) +
          T.A.Z * (T.B.X * T.C.Y - T.B.Y * T.C.X)) / 6;
      end;
      Check(Abs(Vs - V0) / V0 < 0.005, Format('STL: volume %.1f dentro de 0,5%%', [Vs]));
      Z0 := Ms.MinZ;
      Z1 := Ms.MaxZ;
      Check((Abs(Z0) < 1E-4) and (Abs(Z1 - 25) < 1E-3), Format('STL em pe: Z de %.3f a %.3f (altura 25)', [Z0, Z1]));
    finally
      Ms.Free;
    end;
    { STL texto }
    Check(CadExportSTL(Meshes, Fn, False, soYToZ, V3(0, 0, 0), 'Suporte', Err), 'STL texto gravado');
    Ms := TMesh.Create;
    try
      Check(TSTLImporter.Load(Fn, Ms) and (Ms.Count = Meshes[0].TriCount), 'MultiSlicer le o STL texto');
    finally
      Ms.Free;
    end;
    { face de cima apoiada na mesa: altura vira 25 tambem, mas de cabeca para baixo }
    Check(CadExportSTL(Meshes, Fn, True, soFaceDown, V3(0, 1, 0), 'Suporte', Err), 'STL face na mesa');
    Ms := TMesh.Create;
    try
      TSTLImporter.Load(Fn, Ms);
      Check((Abs(Ms.MinZ) < 1E-4) and (Abs(Ms.MaxZ - 25) < 1E-3), 'face na mesa: apoiada em Z = 0');
    finally
      Ms.Free;
    end;
    DeleteFile(Fn);
    { DXF do esboco da base e da face de baixo }
    Fn := GetTempDir + 'mcad_teste.dxf';
    Check(CadExportSketchDXF(Base, Fn, Err), 'DXF do esboco ' + Err);
    L := TStringList.Create;
    try
      L.LoadFromFile(Fn);
      Txt := L.Text;
      Check((Pos('AC1009', Txt) > 0) and (Pos('LINE', Txt) > 0) and (L[L.Count - 1] = 'EOF'), 'DXF R12 com linhas');
      Check(Pos(',', Txt) = 0, 'DXF com ponto decimal');
    finally
      L.Free;
    end;
    Check(RB.FindFace('Ressalto-Extrusão1/inicio', B, F), 'face de baixo existe');
    Loops := 0;
    Check(CadExportFaceDXF(B.Mesh, F, Fn, Loops, Err), 'DXF da face de baixo ' + Err);
    Check(Loops = 3, Format('DXF da face de baixo: contorno + 2 furos (%d lacos)', [Loops]));
    DeleteFile(Fn);
    { medir }
    Refs.Clear;
    Refs.Add('face:Ressalto-Extrusão1/inicio');
    Refs.Add('face:Ressalto-Extrusão1/fim');
    MR := CadMeasure(RB, Refs);
    Check(Abs(MR.Distance - 10) < 1E-6, 'medir: distancia entre as faces de baixo e de cima = 10');
    MR.Lines.Free;
    Refs.Clear;
    Refs.Add('face:Revolução1/rev:2');
    MR := CadMeasure(RB, Refs);
    Txt := MR.Lines.Text;
    MR.Lines.Free;
    Refs.Clear;
    for F := 0 to RB.Body(0).Mesh.FaceCount - 1 do
      if (RB.Body(0).Mesh.Faces[F].Surf = skCylinder) and (Abs(RB.Body(0).Mesh.Faces[F].Radius - 4) < 1E-6) then
        Refs.Add('face:' + RB.Body(0).Mesh.Faces[F].Name);
    Check(Refs.Count = 2, Format('dois furos cilindricos de raio 4 (%d)', [Refs.Count]));
    if Refs.Count = 2 then
    begin
      MR := CadMeasure(RB, Refs);
      Check(Abs(MR.Distance - 60) < 1E-6, Format('medir: entre eixos dos furos = 60 (%.4f)', [MR.Distance]));
      MR.Lines.Free;
    end;
    { criterio 2: base de 80 para 100 }
    Check(Base.SetDimension('D1', 100), 'mudar a cota D1 da base');
    Check(RB.Rebuild = 0, 'base 100: reconstrucao sem erros');
    V := RB.TotalVolume;
    Check(Abs(V - (V0 + 20 * 50 * 10)) / V0 < 0.005, Format('base 100: volume %.1f', [V]));
    { criterio 4: salvar e abrir }
    Fn := GetTempDir + 'mcad_teste.mcad';
    Check(D.SaveToFile(Fn, Err), 'salvar suporte');
    J1 := D.ToJSON;
    D2 := TCadDocument.Create;
    try
      Check(D2.LoadFromFile(Fn, Err), 'abrir suporte');
      Check(D2.ToJSON = J1, 'mesma arvore e mesmos Ids depois de abrir');
      RB.Free;
      RB := TCadRebuilder.Create(D2);
      Check((RB.Rebuild = 0) and (Abs(RB.TotalVolume - V) < 1E-6), 'mesmo solido depois de abrir');
    finally
      RB.Free;
      RB := nil;
      D2.Free;
    end;
    DeleteFile(Fn);
    DeleteFile(Fn + '.bak');
  finally
    Refs.Free;
    RB.Free;
    D.Free;
  end;
end;

procedure TestSketchTools2;
var
  D: TCadDocument;
  S: TCadSketch;
  T: TCadSketchSession;
  E: TSketchEntity;
  G: TCadDimGeom;
  I, N0, NArc, NLine: Integer;
  C: TSketchConstraint;
  Sn: TCadSnap;
  Len: Double;
begin
  D := TCadDocument.Create;
  try
    D.NewPart;
    S := D.AddSketch('plane:1');
    T := TCadSketchSession.Create(D, S);
    try
      T.PickTol := 1.5;
      { digitar o comprimento: 80 na horizontal a partir da origem }
      T.Tool := tkLine;
      T.Click(V2(0.2, 0.1));
      T.MouseMove(V2(30, 0.5));
      Check(T.CanType, 'linha com 1 clique aceita medida digitada');
      Check(T.ApplyTyped('80'), 'digitar 80 cria a linha ' + T.LastMessage);
      E := S.Entity(0);
      Check(Near(E.P2.X, 80, 1E-6) and Near(E.P2.Y, 0, 1E-6), 'linha de 80 mm na horizontal');
      C := S.Constraint(S.ConstraintCount - 1);
      Check((C.Kind = ckDistance) and Near(C.Value, 80), 'cota de 80 criada junto');
      Check(CadDimText(C) = '80 mm', 'texto da cota com mm: ' + CadDimText(C));
      { a cadeia continua: 50 para cima com angulo }
      T.MouseMove(V2(80.3, 20));
      Check(T.ApplyTyped('50<90'), 'digitar 50<90');
      E := S.Entity(1);
      Check(Near(E.P2.X, 80, 1E-6) and Near(E.P2.Y, 50, 1E-6), 'segunda linha vai para (80, 50)');
      T.Cancel;
      { geometria da cota: linha de cota paralela, texto afastado }
      Check(T.DimGeometry(S.ConstraintCount - 1, G) and (G.Kind = dgLinear), 'geometria de cota linear');
      Check(Near(Abs(G.DA.X - G.A.X), 3.3, 1E-6) or (Abs(G.DA.X - G.A.X) > 0.1), 'linha de cota afastada da medida');
      T.MoveDimText(S.ConstraintCount - 1, V2(100, 25));
      T.DimGeometry(S.ConstraintCount - 1, G);
      Check(Near(G.T.X, 100, 1E-9) and Near(G.T.Y, 25, 1E-9) and Near(G.DA.X, 100, 1E-9),
        'arrastar o texto da cota leva a linha de cota junto');
      { retangulo digitado }
      T.Tool := tkRectangle;
      T.Click(V2(-60, -40));
      T.MouseMove(V2(-50, -30));
      Check(T.ApplyTyped('40 x 30'), 'retangulo 40 x 30 ' + T.LastMessage);
      E := S.Entity(S.EntityCount - 4);
      Check(Near(Abs(S.Entity(S.EntityCount - 4).P2.X - S.Entity(S.EntityCount - 4).P1.X), 40, 1E-6), 'largura 40');
      { circulo digitado: diametro }
      T.Tool := tkCircle;
      T.Click(V2(-40, -25));
      Check(T.ApplyTyped('12'), 'circulo de diametro 12');
      Check(Near(S.Entity(S.EntityCount - 1).Radius, 6, 1E-6), 'raio 6');
      Check(CadDimText(S.Constraint(S.ConstraintCount - 1)) = 'Ø12 mm', 'texto Ø12 mm');
      { filete no canto do retangulo (-60,-40) }
      N0 := S.EntityCount;
      Check(T.FilletCorner(V2(-60, -40), 5), 'filete no canto ' + T.LastMessage);
      Check(S.EntityCount = N0 + 2, 'filete acrescenta o arco e o canto virtual');
      E := S.Entity(S.EntityCount - 1);
      Check((E.Kind = seArc) and Near(E.Radius, 5, 1E-6) and NearV(V3(E.P1.X, E.P1.Y, 0), V3(-55, -35, 0), 1E-6),
        Format('arco R5 com centro em (-55, -35): R=%.4f c=(%.4f, %.4f)', [E.Radius, E.P1.X, E.P1.Y]));
      Check(T.LastSolve.Status <> ssConflict, 'filete sem conflito');
      { chanfro no canto oposto (-20,-10) }
      N0 := S.EntityCount;
      Check(T.ChamferCorner(V2(-20, -10), 3, 3), 'chanfro no canto ' + T.LastMessage);
      E := S.Entity(S.EntityCount - 1);
      Len := Sqrt(Sqr(E.P2.X - E.P1.X) + Sqr(E.P2.Y - E.P1.Y));
      Check((S.EntityCount = N0 + 2) and Near(Len, 3 * Sqrt(2), 1E-6), 'chanfro 3 x 3 (linha de 4,24)');
      Len := S.Entity(S.EntityIndex(4)).P1.X - S.Entity(S.EntityIndex(6)).P1.X;
      Check(Near(Len, 40, 1E-6), Format('largura 40 mantida pelo canto virtual (%.4f)', [Len]));
      Check(not T.ChamferCorner(V2(500, 500), 1, 1), 'chanfro longe de canto e recusado');
      { o perfil continua fechado: retangulo com filete e chanfro vira regiao }
      NArc := 0; NLine := 0;
      for I := 0 to S.EntityCount - 1 do
        if S.Entity(I).Kind = seArc then Inc(NArc) else if S.Entity(I).Kind = seLine then Inc(NLine);
      Check((NArc = 1) and (NLine = 2 + 4 + 1), Format('entidades: %d arcos, %d linhas', [NArc, NLine]));
      { arco tangente saindo do fim da linha de 80 (para cima a partir de (80,50)) }
      T.Tool := tkArcTangent;
      T.Click(V2(80, 50));
      T.Click(V2(60, 70));
      E := S.Entity(S.EntityCount - 1);
      Check((E.Kind = seArc) and Near(E.Radius, 20, 1E-6) and Near(E.P1.X, 60, 1E-6) and Near(E.P1.Y, 50, 1E-6),
        Format('arco tangente R20 com centro (60,50): R=%.3f', [E.Radius]));
      { arco pelo centro }
      T.Tool := tkArcCenter;
      N0 := S.EntityCount;
      T.Click(V2(150, 0));
      T.Click(V2(160, 0));
      T.Click(V2(150, 10));
      Check((S.EntityCount = N0 + 1) and Near(S.Entity(N0).Radius, 10, 1E-6), 'arco pelo centro R10');
      { inferencia: alinhado na vertical com (80, 50) }
      T.Tool := tkLine;
      Sn := T.Snap(V2(80.7, 120));
      Check(Sn.GuideX and Near(Sn.P.X, 80, 1E-9), 'linha de inferencia alinha com o ponto existente');
      { ponto medio da linha de 80 }
      Sn := T.Snap(V2(40.3, 0.2));
      Check((Sn.Pt = -1) and Near(Sn.P.X, 40, 1E-9), 'captura do ponto medio');
      { grade }
      T.GridStep := 5;
      T.GridSnap := True;
      Sn := T.Snap(V2(212.2, 208.9));
      Check(Sn.OnGrid and Near(Sn.P.X, 210) and Near(Sn.P.Y, 210), 'captura na grade de 5 mm');
      { construcao }
      T.Tool := tkSelect;
      T.Click(V2(40, -0.1));
      Check(T.ToggleConstruction and S.Entity(0).Construction, 'linha vira construcao');
    finally
      T.Free;
    end;
  finally
    D.Free;
  end;
end;

type
  TDimAsk = class
    Text: string;
    Ref: Boolean;
    function Ask(Sender: TObject; const ACaption: string; var AText: string;
      var RefOnly: Boolean): Boolean;
  end;

function TDimAsk.Ask(Sender: TObject; const ACaption: string; var AText: string;
  var RefOnly: Boolean): Boolean;
begin
  AText := Text;
  RefOnly := Ref;
  Result := True;
end;

procedure TestSketchTools3;
var
  D: TCadDocument;
  S: TCadSketch;
  T: TCadSketchSession;
  A: TDimAsk;
  E: TSketchEntity;
  C: TSketchConstraint;
  N0: Integer;
  G: TCadDimGeom;
begin
  D := TCadDocument.Create;
  A := TDimAsk.Create;
  try
    D.NewPart;
    S := D.AddSketch('plane:1');
    T := TCadSketchSession.Create(D, S);
    try
      T.PickTol := 1.5;
      T.OnAskDim := @A.Ask;
      S.AddLine(0, 0, 50, 0);
      { cota pela ferramenta: clicar na linha, a cota segue o mouse, clicar fora coloca }
      T.Tool := tkDimension;
      N0 := S.ConstraintCount;
      T.Click(V2(25, 0.2));
      Check(T.PlacingDim <> 0, 'cota segue o mouse depois de escolher a linha');
      T.MouseMove(V2(25, 12));
      T.DimGeometry(S.ConstraintIndex(T.PlacingDim), G);
      Check(Near(G.T.Y, 12, 1E-9), 'texto da cota acompanha o cursor');
      A.Text := '60';
      A.Ref := False;
      T.Click(V2(25, 12));
      Check((T.PlacingDim = 0) and (S.ConstraintCount = N0 + 1), 'clique fora coloca a cota');
      E := S.Entity(0);
      Check(Near(Abs(E.P2.X - E.P1.X), 60, 1E-6), 'valor digitado muda a linha para 60');
      { so marcar: cota de referencia nao muda o desenho }
      S.AddLine(0, 20, 30, 20);
      T.Click(V2(15, 20.1));
      A.Text := '99';
      A.Ref := True;
      T.Click(V2(15, 30));
      C := S.Constraint(S.ConstraintCount - 1);
      E := S.Entity(1);
      Check(not C.Driving and Near(Abs(E.P2.X - E.P1.X), 30, 1E-6) and (CadDimText(C) = '(30 mm)'),
        'so marcar a medida: cota de referencia (30 mm) sem mudar a linha');
      { duas linhas: distancia entre paralelas, terceiro clique coloca }
      T.Click(V2(10, 0.1));
      T.Click(V2(10, 20.1));
      Check(T.PlacingDim <> 0, 'duas linhas escolhidas, cota segue o mouse');
      A.Ref := True;
      T.Click(V2(-10, 10));
      C := S.Constraint(S.ConstraintCount - 1);
      Check(Near(Abs(C.Value), 20, 1E-6), 'distancia entre as linhas paralelas = 20');
      { Esc durante a colocacao apaga a cota }
      N0 := S.ConstraintCount;
      T.Click(V2(10, 0.1));
      T.Cancel;
      Check(S.ConstraintCount = N0, 'Esc desiste da cota em colocacao');
      { linha de apoio }
      T.Tool := tkLine;
      T.ConstructionMode := True;
      T.Click(V2(0, 50));
      T.Click(V2(40, 70));
      Check(S.Entity(S.EntityCount - 1).Construction, 'modo linha de apoio desenha tracejada');
      T.ConstructionMode := False;
      T.Cancel;
      T.Tool := tkSelect;
      T.Click(V2(20, 60));
      Check(T.SelectionConstructionState = 2, 'selecionada: linha de apoio');
      Check(Pos('Linha de apoio', T.SelectionText) = 1, 'descricao: ' + T.SelectionText);
      Check(T.SetSelectionConstruction(False) and not S.Entity(S.EntityCount - 1).Construction,
        'voltar para linha normal');
      Check(T.SelectionConstructionState = 1, 'selecionada: linha normal');
    finally
      T.Free;
    end;
  finally
    A.Free;
    D.Free;
  end;
end;

procedure TestMaterialAppearance;
var
  D, D2: TCadDocument;
  M: TCadMaterial;
  Err: string;
  I, W, Mn, Mx: Integer;
  F, FMin, FMax: Double;
  Cam: TCadCamera;
  R: TCadRaster;
  Mesh: TCadMesh;
  Cache: TCadMeshCache;
  Opt: TCadDrawOptions;
  C: LongWord;
begin
  Check(CadFindMaterial('PLA', M) and M.ColorChoice and (M.Category = 'Plásticos'), 'PLA: plastico com escolha de cor');
  Check(CadFindMaterial('ABS', M) and M.ColorChoice, 'ABS com escolha de cor');
  Check(CadFindMaterial('Madeira (pinus)', M) and (M.Texture = 'wood') and not M.ColorChoice, 'madeira com textura de veios');
  Check(CadFindMaterial('Aço 1020', M) and (M.Category = 'Metais'), 'aco nos metais');
  Check(CadTextureIndex('wood') > 0, 'textura de madeira embutida');
  { cor do PLA gravada no .mcad }
  D := TCadDocument.Create;
  D2 := TCadDocument.Create;
  try
    D.NewPart;
    D.Material := 'PLA';
    D.MaterialColor := $2A64C8;
    Check(D.AppearanceColor = $2A64C8, 'PLA azul');
    Check(D2.LoadFromJSON(D.ToJSON, Err) and (D2.Material = 'PLA') and (D2.MaterialColor = $2A64C8),
      'material e cor salvos no .mcad ' + Err);
    D.Material := 'Aço 1020';
    Check(D.AppearanceColor = $A8AEB4, 'aco ignora cor escolhida (sem escolha de cor)');
  finally
    D.Free;
    D2.Free;
  end;
  { textura varia a cor da madeira }
  FMin := 9; FMax := 0;
  for I := 0 to 199 do
  begin
    F := CadTexFactor(CadTextureIndex('wood'), V3(I * 0.37, 5, I * 0.21), V3(0, 1, 0));
    FMin := Min(FMin, F);
    FMax := Max(FMax, F);
  end;
  Check((FMin < 0.85) and (FMax > 1.0), Format('veios da madeira variam a cor (%.2f a %.2f)', [FMin, FMax]));
  { render com textura }
  Cam := TCadCamera.Create;
  R := TCadRaster.Create;
  Mesh := CadMakeBox(V3(0, 0, 0), V3(60, 40, 20), 'Caixa');
  Cache := TCadMeshCache.Create(Mesh);
  try
    R.SetSize(160, 120);
    Cam.SetViewport(160, 120);
    Cam.StdView(svFront);
    Cam.Fit(Mesh.Bounds);
    R.Style := dsShaded;
    R.BeginFrame(Cam);
    Opt := CadDrawOptions($D9B47C, 1);
    Opt.Texture := CadTextureIndex('wood');
    R.DrawMesh(Cache, Opt);
    Mn := 999; Mx := -1;
    for W := 40 to 120 do
    begin
      C := R.ColorAt(W, 60);
      Mn := Min(Mn, Integer((C shr 16) and $FF));
      Mx := Max(Mx, Integer((C shr 16) and $FF));
    end;
    Check(Mx - Mn > 12, Format('face com textura tem tons diferentes (%d a %d)', [Mn, Mx]));
  finally
    Cache.Free;
    Mesh.Free;
    R.Free;
    Cam.Free;
  end;
end;

procedure TestExtrudeHandles;
var D:TCadDocument;RB:TCadRebuilder;S:TCadSketch;X,Cut:TCadExtrude;
  Cam:TCadCamera;A,Axis:TCadVec3;Factor,Depth,Value,Vol:Double;H:TCadDepthHandle;P:TCadScreenPt;I:Integer;
begin
  D:=TCadDocument.Create;RB:=TCadRebuilder.Create(D);Cam:=TCadCamera.Create;
  try
    D.NewPart;S:=D.AddSketch('plane:1');S.AddRectangle(-20,-15,20,15);X:=D.AddExtrude(S.Id,20);
    Check(RB.Rebuild=0,'alca: ressalto valido');
    Check(RB.ExtrudeHandle(X,1,A,Axis,Factor) and NearV(A,V3(0,0,0)) and NearV(Axis,V3(0,0,1)),
      'alca: centro e normal do ressalto');
    S:=D.AddSketch('face:'+X.Name+'/fim');S.AddCircle(0,0,3);Cut:=D.AddExtrude(S.Id,5,True);
    Check(RB.Rebuild=0,'alca: corte cego valido');
    Check(RB.ExtrudeHandle(Cut,1,A,Axis,Factor) and Near(A.Z,20) and NearV(Axis,V3(0,0,-1)),
      'alca: corte entra pela face');
    Vol:=RB.TotalVolume;Cut.Dir1.Depth:=8;Check(RB.Rebuild=0,'alca: reconstruir corte mais profundo');
    Check(Abs((Vol-RB.TotalVolume)-Pi*9*3)<2,'alca: volume corresponde a profundidade do furo');
    Check(RB.Body(0).Mesh.IsClosed,'alca: corte preserva malha fechada');
    Cut.Dir1.EndCond:=ecThroughAll;Check(not RB.ExtrudeHandle(Cut,1,A,Axis,Factor),'alca: passante nao oferece profundidade arbitraria');
    Cut.Dir1.EndCond:=ecBlind;Cut.Dir1.Reverse:=True;
    Check(RB.ExtrudeHandle(Cut,1,A,Axis,Factor) and NearV(Axis,V3(0,0,1)),'alca: inverter direcao');
    X.Dir1.EndCond:=ecMidPlane;
    Check(RB.ExtrudeHandle(X,1,A,Axis,Factor) and Near(Factor,0.5),'alca: plano medio usa metade na geometria e total no campo');
    X.Dir1.EndCond:=ecBlind;X.UseDir2:=True;X.StartKind:=esOffset;X.StartOffset:=3;
    Check(RB.ExtrudeHandle(X,2,A,Axis,Factor) and NearV(Axis,V3(0,0,-1)) and Near(A.Z,-3),'alca: direcao 2 e inicio deslocado');
    for I:=0 to 2 do
    begin
      Cam.SetViewport(800,600);Cam.Scale:=8;Cam.Target:=V3(0,0,5);Cam.Distance:=100;
      Cam.Perspective:=I=1;Cam.StdView(svIso);if I=2 then Cam.StdView(svFront);
      A:=V3(0,0,20);Axis:=V3(0,0,-1);
      Check(CadDepthHandle(Cam,A,Axis,1,5,1,H),'alca: projecao valida');
      Depth:=12;
      if H.Fallback then
        Value:=CadDepthAtMouse(Cam,H,H.Base.X+H.ScreenDir.X*Depth*H.PixelsPerMM+H.Offset.X,
          H.Base.Y+H.ScreenDir.Y*Depth*H.PixelsPerMM+H.Offset.Y)
      else
      begin
        P:=Cam.Project(VAdd(A,VScale(Axis,Depth)));
        Value:=CadDepthAtMouse(Cam,H,P.X+H.Offset.X,P.Y+H.Offset.Y);
      end;
      Check(Near(Value,Depth,1E-7),'alca: pixels para mm em ortografica, perspectiva e vista normal');
      Check(H.Fallback=(I=2),'alca: alternativa legivel quando o eixo aponta para a camera');
    end;
  finally Cam.Free;RB.Free;D.Free;end;
end;


procedure TestReferenceCacheRestoration;
var D:TCadDocument;RB:TCadRebuilder;S:TCadSketch;X:TCadExtrude;
  P,Q:TCadPlane;A:TCadAxis;O:TJSONObject;Fr:TCadFrame;E:string;Depth:Double;
begin
  D:=TCadDocument.Create;RB:=TCadRebuilder.Create(D);O:=TJSONObject.Create;
  try
    S:=D.AddSketch('plane:1');S.AddRectangle(-10,-10,10,10);X:=D.AddExtrude(S.Id,10);
    P:=D.AddPlane(ptCoincident,['face:'+X.Name+'/fim']);
    Q:=D.AddPlane(ptOffset,['plane:'+IntToStr(P.Id)],3);
    A:=TCadAxis.Create;A.AxisType:=atTwoPlanes;SetLength(A.Refs,2);
    A.Refs[0]:='plane:'+IntToStr(P.Id);A.Refs[1]:='plane:3';D.AddFeature(A);
    Check(RB.Rebuild=0,'referencias: peca inicial valida');Depth:=RB.TotalVolume;
    Check((RB.Rebuild=0) and (RB.Recomputed=0),'referencias: cache sem mudancas preservado');
    P.SaveParams(O);P.LoadParams(O);
    Check(not P.FrameValid,'referencias: restaurar parametros invalida o referencial derivado');
    Check(RB.Rebuild=0,'referencias: reconstruir depois de restaurar plano');
    Check(P.FrameValid and (P.State=fsOk),'referencias: cache nao pula plano com referencial invalidado');
    Check(RB.ResolvePlane('plane:'+IntToStr(P.Id),Fr,E) and Near(Fr.Origin.Z,10),
      'referencias: plano pode receber esboco depois de cancelar edicao');
    Check(Q.FrameValid and Near(Q.Frame.Origin.Z,13),'referencias: plano dependente continua correto');
    O.Clear;A.SaveParams(O);A.LoadParams(O);Check(not A.Valid,'referencias: restaurar eixo invalida geometria');
    Check(RB.Rebuild=0,'referencias: reconstruir depois de restaurar eixo');
    Check(A.Valid and (A.State=fsOk),'referencias: cache nao pula eixo invalidado');
    Check(Near(RB.TotalVolume,Depth),'referencias: restauracao nao altera solido');
    Check((RB.Rebuild=0) and (RB.Recomputed=0),'referencias: cache volta a ser reutilizado');
  finally O.Free;RB.Free;D.Free;end;
end;

procedure TestUndo;
var
  U: TCadUndoStack;
begin
  U := TCadUndoStack.Create(3);
  try
    U.Reset('a');
    Check(not U.CanUndo and not U.CanRedo, 'historia nova');
    Check(U.Push('b') and not U.Push('b'), 'estado igual nao entra');
    U.Push('c');
    Check(U.Undo = 'b', 'desfazer volta ao anterior');
    Check(U.Undo = 'a', 'desfazer de novo');
    Check(not U.CanUndo and (U.Redo = 'b'), 'refazer');
    U.Push('x');
    Check(not U.CanRedo and (U.Current = 'x'), 'alteracao nova descarta o refazer');
    U.Push('y');
    U.Push('z');
    Check((U.Count = 3) and (U.Undo = 'y'), 'limite de estados');
  finally
    U.Free;
  end;
end;

function PlateDoc(D: TCadDocument; out Top: string): TCadExtrude;
var
  S: TCadSketch;
begin
  D.NewPart;
  S := D.AddSketch('plane:2');
  S.AddRectangle(-40, -25, 40, 25);
  Result := D.AddExtrude(S.Id, 10);
  Top := 'face:' + Result.Name + '/fim';
end;

procedure TestHoles;
var
  D: TCadDocument;
  RB: TCadRebuilder;
  Th: TCadThread;
  H: TCadHole;
  S: TCadSketch;
  Top: string;
  V0, V, R, Tip: Double;
  L: TCadLinearPattern;
  C: TCadCircularPattern;
  Mi: TCadMirror;
  E1: TCadExtrude;
  SB: TCadSketch;
  Marks: TCadThreadMarks;
  Err: string;
  B: TCadBody;
  F: Integer;
begin
  Check(CadFindThread('M8', Th) and Near(CadTapDrill(Th, False), 6.75, 1E-9) or
    Near(CadTapDrill(Th, False), 6.8, 0.06), 'M8: broca 6,75 ~ 6,8');
  Check(Near(Th.Clear[hfNormal], 9.0) and Near(Th.CboreD, 15) and Near(Th.CboreDepth, 8.6),
    'M8: passagem normal 9,0 e rebaixo 15 x 8,6');
  Check(Near(CadTapDrill(Th, True), 7.0), 'M8 fino (x1): broca 7,0');
  D := TCadDocument.Create;
  RB := TCadRebuilder.Create(D);
  try
    { furo de passagem M8 normal passante no centro da placa }
    PlateDoc(D, Top);
    S := D.AddSketch(Top);
    S.AddPoint(0, 0);
    H := TCadHole.Create;
    H.SketchId := S.Id;
    H.HoleType := htClearance;
    H.Size := 'M8';
    D.AddFeature(H);
    Check(RB.Rebuild = 0, 'furo de passagem sem erro ' + H.Message);
    V0 := 80 * 50 * 10;
    R := 4.5;
    V := RB.TotalVolume;
    Check(Abs((V0 - V) - Pi * R * R * 10) / (Pi * R * R * 10) < 0.01,
      Format('furo Ø9 passante tira %.1f mm3 (esperado %.1f)', [V0 - V, Pi * R * R * 10]));
    Check(RB.FindFace(H.Name + '/1/parede', B, F) and (B.Mesh.Faces[F].Surf = skCylinder) and
      Near(B.Mesh.Faces[F].Radius, 4.5, 1E-9), 'parede cilindrica Ø9 com nome estavel');
    { padrao linear: 3 furos a cada 15 mm em X }
    L := TCadLinearPattern.Create;
    L.Seeds := [H.Id];
    L.Dir1 := 'x';
    L.Spacing1 := 15;
    L.Count1 := 3;
    D.AddFeature(L);
    Check(RB.Rebuild = 0, 'padrao linear sem erro ' + L.Message);
    V := RB.TotalVolume;
    Check(Abs((V0 - V) - 3 * Pi * R * R * 10) / (3 * Pi * R * R * 10) < 0.01, Format('padrao linear: 3 furos (%.1f x %.1f) %s %d', [V0 - V, 3 * Pi * R * R * 10, L.Message, RB.BodyCount]));
    { roscado cego M6 com ponta: broca 5 }
    H.HoleType := htTapped;
    H.Size := 'M6';
    H.EndCond := heBlind;
    H.Depth := 6;
    H.DrillTip := True;
    D.Feature(D.Count - 1).Suppressed := True;
    Check(RB.Rebuild = 0, 'furo roscado cego sem erro ' + H.Message);
    R := 2.5;
    Tip := R / Tan(DegToRad(59));
    V := RB.TotalVolume;
    Check(Abs((V0 - V) - (Pi * R * R * 6 + Pi * R * R * Tip / 3)) < 0.02 * Pi * R * R * 6,
      'roscado M6 cego 6 mm com ponta 118 graus');
    Marks := RB.ThreadMarks;
    Check((Length(Marks) = 1) and Near(Marks[0].Radius, 3) and Near(Marks[0].Length, 6), 'rosca cosmetica M6');
    { rebaixado M8 passante }
    H.HoleType := htCounterbore;
    H.Size := 'M8';
    H.EndCond := heThroughAll;
    Check(RB.Rebuild = 0, 'rebaixado sem erro ' + H.Message);
    V := RB.TotalVolume;
    Check(Abs((V0 - V) - (Pi * 7.5 * 7.5 * 8.6 + Pi * 4.5 * 4.5 * 1.4)) < 0.02 * (V0 - V),
      'rebaixado M8: Ø15 x 8,6 + passagem Ø9');
    { escareado M6 }
    H.HoleType := htCountersink;
    H.Size := 'M6';
    Check(RB.Rebuild = 0, 'escareado sem erro ' + H.Message);
    Check(RB.FindFace(H.Name + '/1/escareado', B, F) and (B.Mesh.Faces[F].Surf = skCone), 'face conica do escareado');
    { circular: 4 furos em volta do eixo Y, a 20 mm do centro }
    PlateDoc(D, Top);
    S := D.AddSketch(Top);
    S.AddPoint(20, 0);
    H := TCadHole.Create;
    H.SketchId := S.Id;
    H.HoleType := htSimple;
    H.Diameter := 6;
    D.AddFeature(H);
    C := TCadCircularPattern.Create;
    C.Seeds := [H.Id];
    C.AxisRef := 'y';
    C.Count := 4;
    D.AddFeature(C);
    RB.Invalidate;
    Check(RB.Rebuild = 0, 'padrao circular sem erro ' + C.Message);
    for F := 0 to D.Count - 1 do
      if D.Feature(F).State = fsError then
        Writeln('  erro em ', D.Feature(F).Name, ': ', D.Feature(F).Message);
    V := RB.TotalVolume;
    Check(Abs((V0 - V) - 4 * Pi * 9 * 10) < 0.02 * 4 * Pi * 9 * 10, 'padrao circular: 4 furos');
    { espelho de um ressalto pelo plano Lateral (x = 0) }
    D.NewPart;
    SB := D.AddSketch('plane:1');
    SB.AddRectangle(10, 0, 30, 20);
    E1 := D.AddExtrude(SB.Id, 5);
    Mi := TCadMirror.Create;
    Mi.Seeds := [E1.Id];
    Mi.PlaneRef := 'plane:3';
    D.AddFeature(Mi);
    RB.Invalidate;
    Check(RB.Rebuild = 0, 'espelho sem erro ' + Mi.Message);
    Check((RB.BodyCount = 2) and Near(RB.TotalVolume, 2 * 20 * 20 * 5, 1E-3), 'espelho: dois blocos iguais');
    Check(RB.Body(1).Mesh.CheckClosed(Err), 'corpo espelhado fechado ' + Err);
    { .mcad guarda furo e padroes }
    PlateDoc(D, Top);
    D.AddFeature(TCadHole.Create);
    TCadHole(D.Feature(D.Count - 1)).SketchId := 99;
    Check(D.LoadFromJSON(D.ToJSON, Err), 'furo no .mcad ' + Err);
  finally
    RB.Free;
    D.Free;
  end;
end;

procedure TestFilletSelection;
var
  D: TCadDocument;
  S: TCadSketch;
  T: TCadSketchSession;
  P: TCadVec2;
  A: TSketchEntity;
  L: Integer;
begin
  D := TCadDocument.Create;
  try
    D.NewPart;
    S := D.AddSketch('plane:1');
    T := TCadSketchSession.Create(D, S);
    try
      T.PickTol := 1.5;
      L := S.AddRectangle(0, 0, 40, 30);
      { selecionar as duas linhas do canto (0,0) e aplicar o filete }
      T.Selection := [PickItem(L, 0), PickItem(L + 3, 0)];
      Check(T.CornerFromSelection(P) and Near(P.X, 0) and Near(P.Y, 0), 'canto pela selecao de duas linhas');
      Check(T.FilletPreview(P, 4, A) and Near(A.P1.X, 4, 1E-9) and Near(A.P1.Y, 4, 1E-9), 'previa do filete R4');
      Check(S.EntityCount = 4, 'a previa nao muda o esboco');
      Check(T.FilletCorner(P, 4), 'filete pela selecao');
      T.Selection := [PickItem(L + 1, 2)];
      Check(T.CornerFromSelection(P) and Near(P.X, 40) and Near(P.Y, 30), 'canto pelo ponto selecionado');
    finally
      T.Free;
    end;
  finally
    D.Free;
  end;
end;

procedure TestBlend3D;
var
  D: TCadDocument;
  RB: TCadRebuilder;
  Top, Lat, Err: string;
  X: TCadExtrude;
  Fi: TCadFillet3D;
  Ch: TCadChamfer3D;
  Sh: TCadShell;
  S, S2: TCadSketch;
  B: TCadBody;
  F, I, NEdges: Integer;
  V0, V, Exp, R: Double;
  Ed: TCadEdgeInfos;
  H: TCadHole;
  X2: TCadExtrude;
begin

  D := TCadDocument.Create;
  RB := TCadRebuilder.Create(D);
  try
    X := PlateDoc(D, Top);
    Check(RB.Rebuild = 0, 'placa para filete');
    B := RB.Body(0);
    Ed := CadAllEdges(B.Mesh);
    Check(Length(Ed) = 12, Format('placa: 12 arestas (%d)', [Length(Ed)]));
    for I := 0 to B.Mesh.FaceCount - 1 do
      if (B.Mesh.Faces[I].Surf = skPlane) and Near(Abs(B.Mesh.Faces[I].Axis.X), 1, 1E-6) then
        Lat := B.Mesh.Faces[I].Name;
    V0 := 80 * 50 * 10;
    { filete R3 na aresta de cima de um lado de 50 mm }
    Fi := TCadFillet3D.Create;
    Fi.Radius := 3;
    Fi.Edges := [CadEdgeRef(Copy(Top, 6, MaxInt), Lat)];
    D.AddFeature(Fi);
    Check(RB.Rebuild = 0, 'filete sem erro: ' + Fi.Message);
    Exp := V0 - 3 * 3 * (1 - Pi / 4) * 50;
    V := RB.TotalVolume;
    Check(Abs(V - Exp) / (3 * 3 * (1 - Pi / 4) * 50) < 0.005,
      Format('filete R3: volume %.3f (analitico %.3f)', [V, Exp]));
    Check(RB.FindFace(Fi.Name + '/1', B, F) and (B.Mesh.Faces[F].Surf = skCylinder),
      'face do filete cilindrica com nome estavel');
    Check(RB.Body(0).Mesh.IsClosed, 'solido do filete fechado');
    { chanfro 2 x 2 na face de cima inteira (4 arestas) }
    Fi.Suppressed := True;
    Ch := TCadChamfer3D.Create;
    Ch.Distance := 2;
    Ch.Edges := [Top];
    D.AddFeature(Ch);
    Check(RB.Rebuild = 0, 'chanfro sem erro: ' + Ch.Message);
    { 4 prismas triangulares (2x2/2) nos lados; nos cantos as pontas se sobrepoem }
    V := RB.TotalVolume;
    Exp := V0 - 2 * (80 + 50) * 2 + 4 * (2 * 2 * 2 / 3);
    Check(Abs(V - Exp) < 0.5, Format('chanfro 2 na face de cima: %.2f (esperado %.2f)', [V, Exp]));
    { casca de 2 mm abrindo a face de cima }
    Ch.Suppressed := True;
    Sh := TCadShell.Create;
    Sh.Thickness := 2;
    Sh.Faces := [Top];
    D.AddFeature(Sh);
    Check(RB.Rebuild = 0, 'casca sem erro: ' + Sh.Message);
    V := RB.TotalVolume;
    Exp := V0 - 76 * 46 * 8;
    Check(Abs(V - Exp) < 0.01 * Exp, Format('casca 2 mm: %.1f (esperado %.1f)', [V, Exp]));
    Sh.Outward := True;
    Check(RB.Rebuild = 0, 'casca para fora sem erro: ' + Sh.Message);
    V := RB.TotalVolume;
    Exp := 84 * 54 * 12 - V0;
    Check(Abs(V - Exp) < 0.01 * Exp, Format('casca para fora: %.1f (esperado %.1f)', [V, Exp]));
    Sh.Thickness := 30;
    Sh.Outward := False;
    Check((RB.Rebuild = 1) and (Sh.State = fsError), 'casca grossa demais da erro');
    Check(Near(RB.TotalVolume, V0, 0.01), 'casca impossivel preserva volume anterior');
    Sh.Thickness := 10;
    Check((RB.Rebuild = 1) and (Sh.State = fsError), 'casca nao pode consumir toda altura');
    Sh.Thickness := 2;
    Check(RB.Rebuild = 0, 'casca volta a funcionar apos corrigir espessura');
    Check(Abs(RB.TotalVolume - (V0 - 76 * 46 * 8)) < 0.01 * V0,
      'casca corrigida recupera cavidade esperada');
    Sh.Suppressed := True;
    { ressalto cilindrico R10 x 10 em cima: filete concavo na base e convexo no topo }
    S2 := D.AddSketch(Top);
    S2.AddCircle(0, 0, 10);
    X2 := D.AddExtrude(S2.Id, 10);
    Check(RB.Rebuild = 0, 'ressalto cilindrico');
    V0 := RB.TotalVolume;
    B := RB.Body(0);
    Lat := '';
    for I := 0 to B.Mesh.FaceCount - 1 do
      if (B.Mesh.Faces[I].Surf = skCylinder) and (Pos(X2.Name, B.Mesh.Faces[I].Name) = 1) then
        Lat := B.Mesh.Faces[I].Name;
    Check(Lat <> '', 'face cilindrica do ressalto');
    Fi := TCadFillet3D.Create;
    Fi.Radius := 2;
    Fi.Edges := [CadEdgeRef(Copy(Top, 6, MaxInt), Lat), CadEdgeRef(X2.Name + '/fim', Lat)];
    D.AddFeature(Fi);
    Check(RB.Rebuild = 0, 'filete circular sem erro: ' + Fi.Message);
    for I := 0 to D.Count - 1 do
      if D.Feature(I).State = fsError then
        Writeln('  erro em ', D.Feature(I).Name, ': ', D.Feature(I).Message);
    V := RB.TotalVolume;
    R := 2;
    { Pappus: area do canto r2(1-pi/4); centroide a r(10-4r/(3(4-pi))) no topo e
      10+r... na base }
    Exp := V0 - 2 * Pi * (10 - R * (10 - 3 * Pi) / (12 - 3 * Pi)) * R * R * (1 - Pi / 4)
      + 2 * Pi * (10 + R * (10 - 3 * Pi) / (12 - 3 * Pi)) * R * R * (1 - Pi / 4);
    Check(Abs(V - Exp) < 0.01 * R * R * 2 * Pi * 10, Format('filete circular: %.2f (esperado %.2f)', [V, Exp]));
    Check(RB.Body(0).Mesh.IsClosed, 'filete circular fechado');
    { furo com filete na borda (aresta convexa circular) }
    Fi.Suppressed := True;
    X2.Suppressed := True;
    S := D.AddSketch(Top);
    S.AddPoint(20, 0);
    H := TCadHole.Create;
    H.SketchId := S.Id;
    H.HoleType := htSimple;
    H.Diameter := 8;
    H.EndCond := heThroughAll;
    D.AddFeature(H);
    Check(RB.Rebuild = 0, 'furo para filete');
    V0 := RB.TotalVolume;
    Ch := TCadChamfer3D.Create;
    Ch.Distance := 1;
    Ch.Edges := [CadEdgeRef(Copy(Top, 6, MaxInt), H.Name + '/1/parede')];
    D.AddFeature(Ch);
    Check(RB.Rebuild = 0, 'chanfro na borda do furo: ' + Ch.Message);
    for I := 0 to D.Count - 1 do
      if D.Feature(I).State = fsError then
        Writeln('  erro em ', D.Feature(I).Name, ': ', D.Feature(I).Message);
    V := RB.TotalVolume;
    Exp := V0 - 2 * Pi * (4 + 1 / 3) * 0.5;
    Check(Abs(V - Exp) < 0.05 * 2 * Pi * 4.33 * 0.5, Format('chanfro do furo: %.2f (esperado %.2f)', [V, Exp]));
    Err := '';
    NEdges := 0;
    if NEdges = 0 then;
    if Err = '' then;
  finally
    RB.Free;
    D.Free;
  end;
end;

{ ----- rosca em helice, engrenagens e eixo da revolucao ----- }

function RodDoc(D: TCadDocument; R, H: Double; out FaceRef: string): TCadExtrude;
var
  S: TCadSketch;
  C: Integer;
begin
  S := D.AddSketch('plane:1');
  C := S.AddCircle(0, 0, R);
  Result := D.AddExtrude(S.Id, H);
  FaceRef := 'face:' + Result.Name + '/lat:' + IntToStr(C);
end;

procedure TestThreadsGears;
var
  D: TCadDocument;
  RB: TCadRebuilder;
  T: TCadModelThread;
  T2: TCadModelThread;
  G: TCadGear;
  H: TCadHole;
  S, S2: TCadSketch;
  X: TCadExtrude;
  RV: TCadRevolve;
  Spec: TCadThreadSpec;
  GS: TCadGearSpec;
  Gm: TCadMesh;
  Face, Top, E: string;
  V0, V, Exp: Double;
  B: TCadBody;
  F, L: Integer;
  Bx: TCadBox3;
  O: TJSONObject;
  Fr: TCadFrame;
  P1, P2: TCadVec2;
  T0: QWord;
  Th: TCadThread;
  Fine: Boolean;
begin
  { tabela: medida pelo diametro e pela broca }
  Check(CadThreadForDiameter(8, False, Th, Fine) and (Th.Size = 'M8') and not Fine, 'rosca externa Ø8 -> M8');
  Check(CadThreadForDiameter(6.75, True, Th, Fine) and (Th.Size = 'M8') and not Fine, 'broca 6,75 -> M8 normal');
  Check(CadThreadForDiameter(7.0, True, Th, Fine) and (Th.Size = 'M8') and Fine, 'broca 7,0 -> M8 fino');
  Check(Near(CadThreadMinorD(8, 1.25, False), 6.466, 1E-3) and Near(CadThreadMinorD(8, 1.25, True), 6.647, 1E-3),
    'diametros menores ISO: d3 6,466 e D1 6,647');
  { ferramenta isolada: fechada nas quatro combinacoes }
  Spec.MajorD := 8; Spec.Pitch := 1.25; Spec.Length := 12; Spec.Clearance := 0.15;
  Spec.ChordTol := 0.01;
  for F := 0 to 3 do
  begin
    Spec.Internal := F >= 2;
    Spec.LeftHand := Odd(F);
    if Spec.Internal then Spec.FaceRadius := 3.375 else Spec.FaceRadius := 4;
    Gm := CadMakeThreadTool(Spec, 'R', E);
    Check((Gm <> nil) and Gm.IsClosed and (Gm.Volume > 0), 'ferramenta de rosca fechada ' + IntToStr(F) + ' ' + E);
    Gm.Free;
  end;

  { rosca externa M8 x 12 num pino Ø8 x 20 }
  D := TCadDocument.Create;
  RB := TCadRebuilder.Create(D);
  try
    X := RodDoc(D, 4, 20, Face);
    Check(RB.Rebuild = 0, 'pino Ø8');
    V0 := RB.TotalVolume;
    T := TCadModelThread.Create;
    T.FaceRef := Face;
    T.Length := 12;
    D.AddFeature(T);
    T0 := GetTickCount64;
    RB.Rebuild;
    Check(T.State = fsOk, 'rosca externa sem erro: ' + T.Message);
    Check(Pos('M8 × 1.25 externa', StringReplace(T.Summary, ',', '.', [rfReplaceAll])) = 1,
      'rosca automatica pelo diametro: ' + T.Summary);
    Check((RB.BodyCount = 1) and RB.Body(0).Mesh.IsClosed, 'pino roscado: um corpo fechado');
    Check(RB.FindFace(T.Name + '/rosca', B, F), 'face helicoidal com nome estavel');
    Spec.Internal := False; Spec.LeftHand := False; Spec.Clearance := 0;
    Spec.FaceRadius := 4; Spec.Length := 12;
    Exp := CadThreadRemovedVolume(Spec);
    V := V0 - RB.TotalVolume;
    Writeln(Format('  rosca externa M8 x 12: %d ms', [GetTickCount64 - T0]));
    Check(Abs(V - Exp) / Exp < 0.03, Format('rosca externa tira %.2f mm3 (analitico %.2f) em %d ms',
      [V, Exp, GetTickCount64 - T0]));
    Bx := RB.Body(0).Mesh.Bounds;
    Check(Near(Bx.Max.Z, 20, 1E-6) and Near(Bx.Min.Z, 0, 1E-6), 'rosca nao muda o comprimento do pino');
    { esquerda: mesmo volume }
    T.LeftHand := True;
    RB.Rebuild;
    Check((T.State = fsOk) and (Abs((V0 - RB.TotalVolume) - Exp) / Exp < 0.03), 'rosca esquerda: mesmo volume ' + T.Message);
    { folga de impressao tira mais }
    T.LeftHand := False;
    T.Clearance := 0.2;
    RB.Rebuild;
    Check((T.State = fsOk) and (V0 - RB.TotalVolume > V + 1), 'folga 0,2 mm tira mais material ' + T.Message);
    { pino roscado ate a ponta com inicio deslocado }
    T.Clearance := 0;
    T.Length := 0;
    T.Offset := 2;
    T.FlipStart := True;
    RB.Rebuild;
    Spec.Length := 18;
    Exp := CadThreadRemovedVolume(Spec);
    if RB.OcctActive then
      Check((T.State = fsOk) and (Abs((V0 - RB.TotalVolume) - Exp) / Exp < 0.03),
        Format('comprimento 0 = face inteira menos o deslocamento (%.1f x %.1f) %s', [V0 - RB.TotalVolume, Exp, T.Message]))
    else
      { nucleo Pascal: a booleana BSP pode recusar roscas longas; o erro tem
        de ser claro e o modelo anterior continua valido }
      Check(((T.State = fsOk) and (Abs((V0 - RB.TotalVolume) - Exp) / Exp < 0.03)) or
        ((T.State = fsError) and (Pos('Falha no corte', T.Message) = 1) and Near(RB.TotalVolume, V0, 1E-6 * V0)),
        'comprimento 0 (Pascal): certo ou erro claro sem estragar o modelo ' + T.Message);
    { erros }
    T.FaceRef := 'face:' + X.Name + '/fim';
    RB.Rebuild;
    Check((T.State = fsError) and (Pos('cilíndrica', T.Message) > 0), 'rosca em face plana: erro');
    T.FaceRef := Face;
    T.Offset := 30;
    RB.Rebuild;
    Check((T.State = fsError) and (Pos('deslocamento', LowerCase(T.Message)) > 0), 'deslocamento maior que a face: erro');
    T.Offset := 0;
    T.Size := 'M5';
    RB.Rebuild;
    Check((T.State = fsError) and (Pos('maior que a rosca', T.Message) > 0), 'M5 num pino de Ø8: erro ' + T.Message);
    T.Size := CAD_THREAD_CUSTOM;
    T.Diameter := 8;
    T.Pitch := 2;
    RB.Rebuild;
    Check((T.State = fsOk) and (Pos('× 2 externa', T.Summary) > 0), 'rosca personalizada Ø8 x 2: ' + T.Summary + T.Message);
    { ida e volta no JSON }
    O := TJSONObject.Create;
    try
      T.SaveParams(O);
      T2 := TCadModelThread.Create;
      T2.LoadParams(O);
      Check((T2.FaceRef = T.FaceRef) and (T2.Size = CAD_THREAD_CUSTOM) and Near(T2.Pitch, 2) and
        (T2.FlipStart = T.FlipStart), 'rosca: parametros no .mcad');
      T2.Free;
    finally
      O.Free;
    end;
  finally
    RB.Free;
    D.Free;
  end;

  { rosca interna automatica num furo de broca M8 (6,75) passante }
  D := TCadDocument.Create;
  RB := TCadRebuilder.Create(D);
  try
    PlateDoc(D, Top);
    S := D.AddSketch(Top);
    S.AddPoint(0, 0);
    H := TCadHole.Create;
    H.SketchId := S.Id;
    H.HoleType := htSimple;
    H.Diameter := 6.75;
    D.AddFeature(H);
    Check(RB.Rebuild = 0, 'furo Ø6,75 ' + H.Message);
    V0 := RB.TotalVolume;
    T := TCadModelThread.Create;
    T.FaceRef := 'face:' + H.Name + '/1/parede';
    D.AddFeature(T);
    T0 := GetTickCount64;
    RB.Rebuild;
    Check(T.State = fsOk, 'rosca interna sem erro: ' + T.Message);
    Check(Pos('M8', T.Summary) = 1, 'rosca interna automatica pela broca: ' + T.Summary);
    Check(Pos('interna', T.Summary) > 0, 'face de furo -> rosca interna');
    Spec.Internal := True; Spec.LeftHand := False; Spec.Clearance := 0;
    Spec.FaceRadius := 6.75 / 2; Spec.Length := 10;
    Exp := CadThreadRemovedVolume(Spec);
    V := V0 - RB.TotalVolume;
    Writeln(Format('  rosca interna M8 x 10: %d ms', [GetTickCount64 - T0]));
    Check(Abs(V - Exp) / Exp < 0.04, Format('rosca interna tira %.2f mm3 (analitico %.2f) em %d ms',
      [V, Exp, GetTickCount64 - T0]));
    Check((RB.BodyCount = 1) and RB.Body(0).Mesh.IsClosed, 'placa com rosca interna fechada');
    { furo grande demais para a tabela }
    H.Diameter := 30;
    RB.Rebuild;
    Check(T.State = fsError, 'furo Ø30 sem rosca na tabela: erro ' + T.Message);
  finally
    RB.Free;
    D.Free;
  end;

  { ----- engrenagens ----- }
  Check(Near(CadGearCenterDistance(1, 20, 30, False), 25) and Near(CadGearCenterDistance(1, 20, 60, True), 20),
    'distancia entre centros: externa m(z1+z2)/2, interna m(z2-z1)/2');
  GS := CadGearDefaults;
  Check(Near(CadGearInfo(GS).PitchD, 20) and Near(CadGearInfo(GS).TipD, 22) and Near(CadGearInfo(GS).RootD, 17.5),
    'engrenagem m1 z20: d 20, da 22, df 17,5');
  GS.Count := 10;
  Check(CadGearInfo(GS).Undercut, 'z10 sem correcao: rebaixo');
  GS.Shift := 0.5;
  Check(not CadGearInfo(GS).Undercut, 'z10 com x=0,5: sem rebaixo');
  D := TCadDocument.Create;
  RB := TCadRebuilder.Create(D);
  try
    S := D.AddSketch('plane:1');
    L := S.AddPoint(30, 5);
    G := TCadGear.Create;
    D.AddFeature(G);
    Check(RB.Rebuild = 0, 'engrenagem reta sem erro: ' + G.Message);
    Gm := CadMakeGear(G.Spec, 'x', E);
    Check((RB.BodyCount = 1) and Near(RB.TotalVolume, Gm.Volume, 1E-6 * Gm.Volume),
      Format('engrenagem: corpo com o volume da malha (%.2f)', [RB.TotalVolume]));
    Gm.Free;
    Check(RB.FindFace(G.Name + '/dentes', B, F) and RB.FindFace(G.Name + '/furo', B, F) and
      ((B.Mesh.Faces[F].Surf = skCylinder) or RB.OcctActive), 'faces dentes e furo (cilindro no núcleo Pascal)');
    Bx := RB.Body(0).Mesh.Bounds;
    Check(Near(Bx.Min.Z, 0, 1E-6) and Near(Bx.Max.Z, 10, 1E-6) and Near(Bx.Max.X, 11, 0.01),
      'engrenagem no Plano Frontal: largura em Z, raio externo 11');
    V0 := RB.TotalVolume;
    { espessura do dente no primitivo: area da coroa entre df e da ~ metade dentes }
    G.Reverse := True;
    G.Offset := 5;
    RB.Rebuild;
    Bx := RB.Body(0).Mesh.Bounds;
    Check(Near(Bx.Min.Z, -15, 1E-6) and Near(Bx.Max.Z, -5, 1E-6), 'inverter e deslocar do plano');
    { centro num ponto de esboco, outro plano }
    G.Reverse := False;
    G.Offset := 0;
    G.CenterRef := Format('sketch:%d/%d.1', [S.Id, L]);
    RB.Rebuild;
    Bx := RB.Body(0).Mesh.Bounds;
    Check((G.State = fsOk) and Near((Bx.Min.X + Bx.Max.X) / 2, 30, 0.05) and Near((Bx.Min.Y + Bx.Max.Y) / 2, 5, 0.05),
      'centro no ponto do esboco ' + G.Message);
    G.CenterRef := '';
    G.PlaneRef := 'plane:2';
    RB.Rebuild;
    Bx := RB.Body(0).Mesh.Bounds;
    Check(Near(BoxSize(Bx).Y, 10, 1E-6), 'engrenagem no Plano Superior: largura em Y');
    G.PlaneRef := 'plane:1';
    { helicoidal e espinha de peixe: mesmo volume da reta com o modulo transversal }
    G.Spec.Teeth := gtHelical;
    G.Spec.Helix := 20;
    RB.Rebuild;
    Check((G.State = fsOk) and RB.Body(0).Mesh.IsClosed, 'helicoidal 20° sem erro ' + G.Message);
    Check(Near(CadGearInfo(G.Spec).TwistDeg, RadToDeg(10 * Tan(DegToRad(20)) / (20 / Cos(DegToRad(20)) / 2)), 1E-9),
      'giro da helicoidal = L.tan(b)/rp');
    V := RB.TotalVolume;
    G.Spec.Teeth := gtHerringbone;
    RB.Rebuild;
    Check((G.State = fsOk) and Near(RB.TotalVolume, V, 0.002 * V), 'espinha de peixe: mesmo volume da helicoidal');
    { interna e cremalheira }
    G.Spec.Teeth := gtStraight;
    G.Spec.Kind := gkInternal;
    G.Spec.Count := 40;
    RB.Rebuild;
    Bx := RB.Body(0).Mesh.Bounds;
    Exp := CadGearInfo(G.Spec).RootD + 2 * 2.5;   { externo automatico }
    Check((G.State = fsOk) and Near(BoxSize(Bx).X, Exp, 0.01) and RB.FindFace(G.Name + '/ext', B, F),
      Format('interna z40: anel Ø%.2f', [BoxSize(Bx).X]));
    G.Spec.Kind := gkRack;
    G.Spec.Count := 10;
    G.Spec.Teeth := gtHelical;
    RB.Rebuild;
    Bx := RB.Body(0).Mesh.Bounds;
    Check((G.State = fsOk) and RB.FindFace(G.Name + '/costas', B, F) and
      Near(Bx.Max.Y, 1, 1E-6), 'cremalheira helicoidal: dentes ate +1 m acima da linha primitiva ' + G.Message);
    G.Spec.Kind := gkExternal;
    G.Spec.Count := 3;
    RB.Rebuild;
    Check((G.State = fsError) and (Pos('5 dentes', G.Message) > 0), 'externa com 3 dentes: erro');
    G.Spec.Count := 20;
    G.Spec.Bore := 19;
    RB.Rebuild;
    Check((G.State = fsError) and (Pos('pé dos dentes', G.Message) > 0), 'furo maior que a raiz: erro');
    G.Spec.Bore := 6;
    G.Spec.KeyWidth := 2;
    G.Spec.KeyDepth := 1;
    G.Spec.Teeth := gtHelical;
    RB.Rebuild;
    Check((G.State = fsOk) and RB.FindFace(G.Name + '/chaveta2', B, F) and (B.Mesh.Faces[F].Surf = skPlane),
      'chaveta no furo (nao gira com a helice) ' + G.Message);
    O := TJSONObject.Create;
    try
      G.SaveParams(O);
      G.Spec := CadGearDefaults;
      G.LoadParams(O);
      Check((G.Spec.Teeth = gtHelical) and Near(G.Spec.KeyWidth, 2) and (G.Spec.Count = 20),
        'engrenagem: parametros no .mcad');
    finally
      O.Free;
    end;
  finally
    RB.Free;
    D.Free;
  end;
  { engrenagem sem furo num eixo: une ao corpo }
  D := TCadDocument.Create;
  RB := TCadRebuilder.Create(D);
  try
    RodDoc(D, 3, 30, Face);
    G := TCadGear.Create;
    G.Spec.Bore := 0;
    G.Offset := 10;
    D.AddFeature(G);
    RB.Rebuild;
    Check((G.State = fsOk) and (RB.BodyCount = 2), 'engrenagem nova: corpo separado ' + G.Message);
    G.Merge := True;
    RB.Rebuild;
    Check((G.State = fsOk) and (RB.BodyCount = 1), 'engrenagem mesclada ao eixo ' + G.Message);
  finally
    RB.Free;
    D.Free;
  end;

  { ----- eixo da revolucao: linha de construcao, face cilindrica, aresta reta ----- }
  D := TCadDocument.Create;
  RB := TCadRebuilder.Create(D);
  try
    S := D.AddSketch('plane:1');
    S.AddRectangle(0, 0, 10, 40);
    S.AddLine(0, -5, 0, 50, True);
    RV := D.AddRevolve(S.Id, 360);
    RB.Rebuild;
    Check((RV.State = fsOk) and RelNear(RB.TotalVolume, Pi * 100 * 40, 0.005),
      'revolucao: linha de construcao unica serve de eixo ' + RV.Message);
  finally
    RB.Free;
    D.Free;
  end;
  D := TCadDocument.Create;
  RB := TCadRebuilder.Create(D);
  try
    X := RodDoc(D, 4, 20, Face);
    Fr := StdFrame(spSuperior);
    S := D.AddSketch('plane:2');
    P1 := FrameToLocal(Fr, V3(6, 0, 2));
    P2 := FrameToLocal(Fr, V3(9, 0, 6));
    S.AddRectangle(Min(P1.X, P2.X), Min(P1.Y, P2.Y), Max(P1.X, P2.X), Max(P1.Y, P2.Y));
    RV := D.AddRevolve(S.Id, 360);
    RV.AxisRef := Face;
    RB.Rebuild;
    Check(RV.State <> fsError, 'eixo pela face cilindrica do pino: ' + RV.Message);
    Check(RelNear(RB.TotalVolume, Pi * 16 * 20 + Pi * (81 - 36) * 4, 0.005),
      Format('anel em torno do eixo da face (%.1f)', [RB.TotalVolume]));
  finally
    RB.Free;
    D.Free;
  end;
  D := TCadDocument.Create;
  RB := TCadRebuilder.Create(D);
  try
    S := D.AddSketch('plane:1');
    L := S.AddRectangle(0, 0, 10, 10);
    X := D.AddExtrude(S.Id, 10);
    RB.Rebuild;
    Fr := StdFrame(spSuperior);
    S2 := D.AddSketch('plane:2');
    P1 := FrameToLocal(Fr, V3(-20, 0, 0));
    P2 := FrameToLocal(Fr, V3(-17, 0, 10));
    S2.AddRectangle(Min(P1.X, P2.X), Min(P1.Y, P2.Y), Max(P1.X, P2.X), Max(P1.Y, P2.Y));
    RV := D.AddRevolve(S2.Id, 360);
    RV.AxisRef := CadEdgeRef(X.Name + '/lat:' + IntToStr(L), X.Name + '/lat:' + IntToStr(L + 3));
    RB.Rebuild;
    Check(RV.State <> fsError, 'eixo pela aresta reta do bloco: ' + RV.Message);
    Check(RelNear(RB.TotalVolume, 1000 + Pi * (400 - 289) * 10, 0.005),
      Format('anel em torno da aresta (%.1f)', [RB.TotalVolume]));
    RV.AxisRef := CadEdgeRef(X.Name + '/lat:' + IntToStr(L + 1), X.Name + '/fim');
    RB.Rebuild;
    Check((RV.State = fsError) and (Pos('plano do esboço', RV.Message) > 0),
      'aresta fora do plano do esboco: erro ' + RV.Message);
  finally
    RB.Free;
    D.Free;
  end;
end;

{ ----- medidas com calculo e variaveis nomeadas ----- }

procedure TestNamedDims;
var
  G: TCadGear;
  O: TJSONObject;
  D: TCadDocument;
  RB: TCadRebuilder;
  S, S2: TCadSketch;
  X, X2: TCadExtrude;
  I, I2, C: Integer;
  Err: string;
  V: Double;
begin
  Check(Near(CadEval('35-10mm'), 25) and Near(CadEval('35mm - 10'), 25) and Near(CadEval('(35-10)mm'), 25),
    '35-10mm = 25');
  D := TCadDocument.Create;
  RB := TCadRebuilder.Create(D);
  try
    S := RectSketch(D, 'plane:1', 0, 0, 30, 20);
    X := D.AddExtrude(S.Id, 5);
    I := S.DimensionIndex('D1');
    Check(I >= 0, 'cota D1 da largura');
    Check(S.SetConstraintText(I, 'aresta = 35-10mm', Err), 'nome proprio na cota: ' + Err);
    Check((S.Constraint(I).DimName = 'aresta') and (S.Constraint(I).Expr = '35-10mm'),
      'cota passa a se chamar aresta com a expressao');
    Check(S.HasCustomDimName(I) and not S.HasCustomDimName(S.DimensionIndex('D2')), 'nome proprio x automatico');
    Check(S.ConstraintEditText(I) = 'aresta=35-10mm', 'texto para editar: ' + S.ConstraintEditText(I));
    Check(not S.SetConstraintText(S.DimensionIndex('D2'), 'aresta=5', Err) and (Pos('Já existe', Err) = 1),
      'nome repetido no esboco: erro');
    Check(not S.SetConstraintText(S.DimensionIndex('D2'), 'minha cota=5', Err), 'nome com espaco: erro');
    Check(not S.SetConstraintText(S.DimensionIndex('D2'), '2a=5', Err), 'nome comecando com numero: erro');
    Check(not S.SetConstraintText(S.DimensionIndex('D2'), 'mm=5', Err), 'nome reservado: erro');
    Check(not S.SetConstraintText(S.DimensionIndex('D2'), 'altura=', Err), 'nome sem valor: erro');
    Check(RB.Rebuild = 0, 'reconstrucao com a cota nomeada');
    Check(Near(RB.TotalVolume, 25 * 20 * 5, 1E-6), Format('35-10mm vale 25 na peca (%.2f)', [RB.TotalVolume]));
    { referencias: Esboço1.aresta, [Ressalto-Extrusão1].aresta, Cubo.aresta, aresta }
    Check(D.Eval(S.Name + '.aresta', V, Err) and Near(V, 25), 'Esboço1.aresta = 25 ' + Err);
    Check(D.Eval('[' + X.Name + '].aresta * 2', V, Err) and Near(V, 50), '[Ressalto-Extrusão1].aresta ' + Err);
    X.Name := 'Cubo';
    Check(D.Eval('Cubo.aresta + 1', V, Err) and Near(V, 26), 'Cubo.aresta pela operacao que usa o esboco ' + Err);
    Check(D.Eval('aresta', V, Err) and Near(V, 25), 'nome unico na peca vale sozinho ' + Err);
    Check(not D.Eval('Cubo.nada', V, Err), 'medida inexistente: erro');
    { outro esboco e a profundidade usam a variavel }
    S2 := D.AddSketch('plane:1');
    C := S2.AddCircle(60, 0, 3);
    S2.AddFixed(C, 1);
    I2 := S2.ConstraintIndex(S2.AddDimension(ckDiameter, C, 0, 0, 0, 6));
    S2.SetConstraintExpr(I2, 'Cubo.aresta / 5');
    X2 := D.AddExtrude(S2.Id, 1);
    X2.Dir1.DepthExpr := 'Cubo.aresta';
    Check(RB.Rebuild = 0, 'esboco e profundidade com Cubo.aresta: ' + X2.Message + S2.Message);
    Check(RelNear(RB.TotalVolume, 25 * 20 * 5 + Pi * 2.5 * 2.5 * 25, 0.005),
      Format('Ø = aresta/5 e profundidade = aresta (%.1f)', [RB.TotalVolume]));
    { mudar a medida recalcula todos que usam a variavel }
    Check(S.SetConstraintText(I, 'aresta=40', Err), 'nova medida');
    Check(RB.Rebuild = 0, 'reconstrucao depois da mudanca');
    Check(RelNear(RB.TotalVolume, 40 * 20 * 5 + Pi * 4 * 4 * 40, 0.005),
      Format('mudanca propaga para o outro esboco e a profundidade (%.1f)', [RB.TotalVolume]));
    { ambiguo: dois esbocos com "aresta" }
    S2.SetConstraintText(I2, 'aresta=Cubo.aresta / 5', Err);
    Check(not D.Eval('aresta', V, Err), 'nome repetido em dois esbocos: precisa do objeto');
    Check(D.Eval(S2.Name + '.aresta', V, Err) and Near(V, 8), 'o segundo pelo esboco ' + Err);
    { campos das operacoes ligados a variavel: largura da engrenagem }
    G := TCadGear.Create;
    G.Spec.Bore := 0;
    G.Offset := 50;
    G.SetExpr('width', 'Cubo.aresta / 4');
    G.SetExpr('module', '0,5*2');
    D.AddFeature(G);
    Check(RB.Rebuild = 0, 'engrenagem com campos por expressao ' + G.Message);
    Check(Near(G.Spec.Width, 10) and Near(G.Spec.Module, 1), Format('largura = aresta/4 = 10 (%.3f)', [G.Spec.Width]));
    S.SetConstraintText(I, 'aresta=60', Err);
    Check(RB.Rebuild = 0, 'mudanca da variavel');
    Check(Near(G.Spec.Width, 15), Format('largura acompanha a variavel: 15 (%.3f)', [G.Spec.Width]));
    O := TJSONObject.Create;
    try
      G.SaveAll(O);
      Check((O.Find('exprs') <> nil) and (TJSONObject(O.Find('exprs')).Get('width', '') = 'Cubo.aresta / 4'),
        'expressoes gravadas no .mcad');
      G.Exprs.Clear;
      G.LoadAll(O);
      Check(G.ExprOf('width') = 'Cubo.aresta / 4', 'expressoes lidas do .mcad');
    finally
      O.Free;
    end;
    G.SetExpr('width', 'Cubo.inexistente');
    RB.Rebuild;
    Check((G.State = fsWarning) and (Pos('Expressão', G.Message) = 1) and Near(G.Spec.Width, 15),
      'expressao invalida: aviso e fica o valor anterior ' + G.Message);
  finally
    RB.Free;
    D.Free;
  end;
end;

procedure TestOcct;
var
  D, D2: TCadDocument;
  RB, RB2: TCadRebuilder;
  S, S2: TCadSketch;
  X, C1, C2: TCadExtrude;
  Fi: TCadFillet3D;
  Imp: TCadImportStep;
  V, V2, Exp: Double;
  Err, Fn, Lat: string;
  B: TCadBody;
  F, I: Integer;
begin
  if not OcctAvailable then
  begin
    Writeln('  (OpenCascade indisponivel: ', OcctLoadError, ' - testes do nucleo OCCT pulados)');
    Exit;
  end;
  Writeln('  OpenCascade ', OcctVersion);
  D := TCadDocument.Create;
  RB := TCadRebuilder.Create(D);
  try
    X := PlateDoc(D, Lat);
    Check(RB.Rebuild = 0, 'OCCT: placa');
    Check(RB.OcctActive and (RB.BodyShape(0) <> nil), 'OCCT: corpo com solido exato');
    Check(Near(RB.TotalVolume, 40000, 1E-6), 'OCCT: volume exato da placa');
    { furos que se cruzam: Ø8 vertical e Ø6 horizontal (o nucleo Pascal recusa) }
    S := D.AddSketch(Lat);
    S.AddCircle(0, 0, 4);
    C1 := D.AddExtrude(S.Id, 0, True);
    C1.Dir1.EndCond := ecThroughAll;
    S2 := D.AddSketch('plane:3');
    S2.AddCircle(0, 5, 3);
    C2 := D.AddExtrude(S2.Id, 0, True);
    C2.Dir1.EndCond := ecThroughAllBoth;
    Check(RB.Rebuild = 0, 'OCCT: furos que se cruzam sem erro: ' + C1.Message + ' ' + C2.Message);
    { volume: placa - cilindro vertical - cilindro horizontal + intersecao
      (Steinmetz de raios 4 e 3: calculado pelo proprio OCCT em separado) }
    V := RB.TotalVolume;
    Check((V < 40000 - Pi * 16 * 10) and (V > 40000 - Pi * 16 * 10 - Pi * 9 * 80), Format('OCCT: volume com furos cruzados (%.2f)', [V]));
    Check(RB.Body(0).Mesh.IsClosed, 'OCCT: malha da vista fechada');
    Check(RB.FindFace(C2.Name + '/lat:' + IntToStr(S2.Entity(0).Id), B, F) and
      (B.Mesh.Faces[F].Surf = skCylinder) and Near(B.Mesh.Faces[F].Radius, 3, 1E-6),
      'OCCT: furo horizontal cilindrico R3 com nome estavel');
    { filete entre os dois cilindros (aresta curva x curva) }
    Fi := TCadFillet3D.Create;
    Fi.Radius := 0.5;
    Fi.Edges := [CadEdgeRef(C1.Name + '/lat:' + IntToStr(S.Entity(0).Id), C2.Name + '/lat:' + IntToStr(S2.Entity(0).Id))];
    D.AddFeature(Fi);
    Check(RB.Rebuild = 0, 'OCCT: filete entre dois cilindros: ' + Fi.Message);
    Check(RB.TotalVolume < V, 'OCCT: o filete tira material na aresta curva');
    { STEP: grava e importa num documento novo }
    Fn := GetTempDir + 'multicad_teste_occt.step';
    DeleteFile(Fn);
    Check(OcctStepWrite([RB.BodyShape(0)], Fn, Err) and FileExists(Fn), 'OCCT: STEP gravado ' + Err);
    V2 := RB.TotalVolume;
    D2 := TCadDocument.Create;
    RB2 := TCadRebuilder.Create(D2);
    try
      D2.NewPart;
      Imp := TCadImportStep.Create;
      Imp.FileName := Fn;
      D2.AddFeature(Imp);
      Check(RB2.Rebuild = 0, 'OCCT: importar STEP sem erro: ' + Imp.Message);
      Check((RB2.BodyCount = 1) and Near(RB2.TotalVolume, V2, 1E-3 * V2),
        Format('OCCT: STEP importado com o mesmo volume (%.2f x %.2f)', [RB2.TotalVolume, V2]));
      Check(RB2.FindFace(Imp.Name + '/f1', B, F), 'OCCT: faces do importado com nome');
      Exp := RB2.TotalVolume;
      { o importado aceita operacoes: corte de um bloco }
      S := D2.AddSketch('face:' + Imp.Name + '/f1');
      Check(S <> nil, 'OCCT: esboco na face importada');
    finally
      RB2.Free;
      D2.Free;
    end;
    DeleteFile(Fn);
    { filete vertical depois dos filetes de cima (mesmo raio): o OCCT sozinho
      falha; a reconstrucao refaz com a ferramenta de secao exata }
    D2 := TCadDocument.Create;
    RB2 := TCadRebuilder.Create(D2);
    try
      D2.NewPart;
      S := D2.AddSketch('plane:2');
      S.AddLine(0, 0, 0, 50); S.AddLine(0, 50, 20, 50); S.AddLine(20, 50, 20, 0); S.AddLine(20, 0, 0, 0);
      X := D2.AddExtrude(S.Id, 10);
      Fi := TCadFillet3D.Create;
      Fi.Radius := 2;
      Fi.Edges := [CadEdgeRef(X.Name + '/fim', X.Name + '/lat:1'), CadEdgeRef(X.Name + '/fim', X.Name + '/lat:2'),
        CadEdgeRef(X.Name + '/fim', X.Name + '/lat:3'), CadEdgeRef(X.Name + '/fim', X.Name + '/lat:4')];
      D2.AddFeature(Fi);
      Check(RB2.Rebuild = 0, 'OCCT: filetes de cima ' + Fi.Message);
      V := RB2.TotalVolume;
      Fi := TCadFillet3D.Create;
      Fi.Radius := 2;
      Fi.Edges := [CadEdgeRef(X.Name + '/lat:1', X.Name + '/lat:2')];
      D2.AddFeature(Fi);
      Check(RB2.Rebuild = 0, 'OCCT: filete vertical depois dos de cima (mesmo raio): ' + Fi.Message);
      Check((RB2.TotalVolume < V) and (RB2.TotalVolume > V - 4 * (1 - Pi / 4) * 10) and
        RB2.Body(0).Mesh.IsClosed and OcctValid(RB2.BodyShape(0)),
        Format('OCCT: filete vertical valido (%.3f -> %.3f)', [V, RB2.TotalVolume]));
    finally
      RB2.Free;
      D2.Free;
    end;
    { com o OCCT desligado o mesmo documento volta ao nucleo Pascal }
    RB.UseOcct := False;
    RB.Rebuild;
    Check(not RB.OcctActive and (RB.BodyShape(0) = nil), 'OCCT desligado: nucleo Pascal');
    RB.UseOcct := True;
    Check(RB.Rebuild = 0, 'OCCT religado');
    if Exp = 0 then;
    if I = 0 then;
  finally
    RB.Free;
    D.Free;
  end;
end;

procedure TestCadExchange;
var
  Original, Imported: TCadMesh;
  Doc, Reloaded: TCadDocument;
  F: TCadImportedSTL;
  S, DXF: TCadSketch;
  B: TCadBox3;
  Err, Temp: string;
  Binary: Boolean;
  Solid, Back: TOcctShape;
begin
  Temp := GetTempFileName(GetTempDir(False), 'mxc');
  Original := CadMakeBox(V3(0,0,0), V3(20,10,30), 'Exchange');
  Doc := TCadDocument.Create;
  Reloaded := TCadDocument.Create;
  try
    for Binary := False to True do
    begin
      if not CadExportSTL([Original], Temp, Binary, soYToZ, V3(0,0,0), 'exchange', Err) then
      begin
        Check(False, 'exportar STL para reimportar: ' + Err);
        Continue;
      end;
      F := TCadImportedSTL.Create;
      try
        F.ReadFile(Temp);
        Imported := F.BuildMesh;
        try
          B := Imported.Bounds;
          Check(NearV(VSub(B.Max,B.Min),V3(20,10,30)) and
            Imported.IsClosed and (Imported.TriCount = 12), 'STL preserva medidas e topologia');
        finally
          Imported.Free;
        end;
        Doc.AddFeature(F);
        F := nil;
      finally
        F.Free;
      end;
    end;
    DeleteFile(Temp);
    Check(Reloaded.LoadFromJSON(Doc.ToJSON, Err), 'STL incorporado reabre sem arquivo externo: ' + Err);

    S := TCadSketch.Create;
    try
      S.AddLine(10,20,40,60);
      S.AddCircle(4,5,2);
      S.AddArc(2,3,5,3,2,6);
      if CadExportSketchDXF(S, Temp, Err) then
      begin
        DXF := TCadSketch.Create;
        try
          CadImportDXF(Temp, DXF);
          Check((DXF.EntityCount = 3), 'DXF reimporta linha, círculo e arco');
          if DXF.EntityCount = 3 then
            Check((DXF.Entity(0).Kind = seLine) and (DXF.Entity(1).Kind = seCircle) and
              Near(DXF.Entity(1).Radius,2) and (DXF.Entity(2).Kind = seArc),
              'DXF mantém entidades nativas editáveis');
        finally
          DXF.Free;
        end;
      end
      else Check(False, 'exportar DXF para reimportar: ' + Err);
    finally
      S.Free;
    end;

    if OcctHasIGES then
    begin
      Solid := OcctFromMesh(Original, Err);
      try
        if Solid = nil then Check(False, 'criar fixture sólida IGES: ' + Err)
        else if OcctIGESWrite([Solid], Temp, Err) then
        begin
          Back := OcctCadRead(Temp, 'IGES', 'iges', Err);
          try
            Check(Back <> nil, 'reimportar IGES: ' + Err);
            if Back <> nil then
              Check((OcctComponents(Back) = 1) and Near(OcctVolume(Back),6000,0.1),
                'IGES mantém corpo sólido e volume');
          finally
            OcctFree(Back);
          end;
        end
        else Check(False, 'exportar IGES: ' + Err);
      finally
        OcctFree(Solid);
      end;
    end;
  finally
    DeleteFile(Temp);
    Reloaded.Free;
    Doc.Free;
    Original.Free;
  end;
end;

procedure TestGeneratedMesh;
var
  Source: TCadMesh;
  Doc, Reloaded: TCadDocument;
  Rebuild: TCadRebuilder;
  Feature: TCadGeneratedMesh;
  Stream: TFileStream;
  Data: RawByteString;
  Temp, ErrorMessage: string;
  Bounds: TCadBox3;
  Rejected: Boolean;
begin
  Temp := GetTempFileName(GetTempDir(False), 'm3d');
  Source := CadMakeBox(V3(0,0,0), V3(2,1,3), 'Fixture');
  Doc := TCadDocument.Create;
  Reloaded := TCadDocument.Create;
  Rebuild := TCadRebuilder.Create(Reloaded);
  try
    if not CadExportSTL([Source], Temp, True, soYToZ, V3(0,0,0), 'fixture', ErrorMessage) then
    begin
      Check(False, 'malha IA: criar STL de teste ' + ErrorMessage);
      Exit;
    end;
    Stream := TFileStream.Create(Temp, fmOpenRead);
    try
      SetLength(Data, Stream.Size);
      Stream.ReadBuffer(Data[1], Length(Data));
    finally
      Stream.Free;
    end;

    Feature := TCadGeneratedMesh.Create;
    Doc.AddFeature(Feature);
    Rejected := False;
    try
      Feature.SetSTL(Copy(Data, 1, Length(Data)-1));
    except
      on E: Exception do Rejected := True;
    end;
    Check(Rejected, 'malha IA: arquivo truncado rejeitado');
    Feature.SetSTL(Data);
    Feature.Prompt := 'Suporte de teste';
    Feature.Model := 'meshy-7.1';
    Feature.SizeMM := 60;
    if not Reloaded.LoadFromJSON(Doc.ToJSON, ErrorMessage) then
    begin
      Check(False, 'malha IA: arquivo .mcad reaberto ' + ErrorMessage);
      Exit;
    end;
    DeleteFile(Temp);
    Feature := TCadGeneratedMesh(Reloaded.FindByName(Feature.Name));
    Check((Feature <> nil) and (Feature.Prompt = 'Suporte de teste') and
      (Feature.Model = 'meshy-7.1'), 'malha IA: receita preservada');
    Check((Rebuild.Rebuild = 0) and (Rebuild.BodyCount = 1), 'malha IA: reconstrução sem arquivo externo');
    if Rebuild.BodyCount <> 1 then Exit;
    Bounds := Rebuild.Body(0).Mesh.Bounds;
    Check(NearV(Bounds.Min, V3(-20,0,-30)) and NearV(Bounds.Max, V3(20,20,30)),
      'malha IA: escala em mm, centralização e orientação');
    Check(Rebuild.Body(0).Mesh.IsClosed and (Rebuild.Body(0).Mesh.TriCount = 12),
      'malha IA: malha reconstruída fechada');
  finally
    Rebuild.Free;
    Reloaded.Free;
    Doc.Free;
    Source.Free;
    DeleteFile(Temp);
  end;
end;


type
  { Transport substitute: exercises the complete job without credentials,
    network access or paid requests. Any unexpected request fails the test. }
  TMockCadAIJob = class(TCadText3DJob)
  public
    Fixture: RawByteString;
    MockProvider: TCadAIProvider;
    Calls: Integer;
    CancelOnDownload: Boolean;
  protected
    function Request(const URL: string; const Payload: RawByteString;
      Download: Boolean; const ContentType: string = 'application/json'): RawByteString; override;
  end;

function TMockCadAIJob.Request(const URL: string; const Payload: RawByteString;
  Download: Boolean; const ContentType: string): RawByteString;
begin
  Inc(Calls);
  Result := '';
  if Download then
  begin
    if (URL <> 'https://example.invalid/model.stl') or (Payload <> '') or
       ((MockProvider = capMeshy) and (Calls <> 3)) or
       ((MockProvider = capTripo) and (Calls <> 5)) then
      raise Exception.Create('Unexpected mock download');
    if CancelOnDownload then Cancel;
    Exit(Fixture);
  end;
  if MockProvider = capMeshy then
  begin
    case Calls of
      1: if (Pos('/text-to-3d', URL) > 0) and (Pos('preview', Payload) > 0) and
          (Pos('stl', Payload) > 0) and (Pos('triangle', Payload) > 0) then
           Exit('{"result":"mock-meshy"}');
      2: if (Pos('/mock-meshy', URL) > 0) and (Payload = '') then
           Exit('{"status":"SUCCEEDED","model_urls":{"stl":"https://example.invalid/model.stl"}}');
    end;
  end
  else
  begin
    case Calls of
      1: if (Pos('/generation/text-to-model', URL) > 0) and (Pos('prompt', Payload) > 0) then
           Exit('{"code":0,"data":{"task_id":"mock-tripo"}}');
      2: if (Pos('/tasks/mock-tripo', URL) > 0) and (Payload = '') then
           Exit('{"code":0,"data":{"status":"success"}}');
      3: if (Pos('/models/convert', URL) > 0) and (Pos('mock-tripo', Payload) > 0) and
           (Pos('STL', Payload) > 0) then
           Exit('{"code":0,"data":{"task_id":"mock-convert"}}');
      4: if (Pos('/tasks/mock-convert', URL) > 0) and (Payload = '') then
           Exit('{"code":0,"data":{"status":"success","output":{"model_url":"https://example.invalid/model.stl"}}}');
    end;
  end;
  raise Exception.Create('Unexpected mock AI request');
end;

procedure TestAIJobPipeline;
var
  Source, Mesh: TCadMesh;
  Feature: TCadGeneratedMesh;
  Job: TMockCadAIJob;
  Stream: TFileStream;
  Temp, Err: string;
  Data, OpenData: RawByteString;
  Provider: TCadAIProvider;

  procedure RunJob(AProvider: TCadAIProvider; const AData: RawByteString;
    ASize: Double; ACancel, ExpectSuccess: Boolean; ExpectedCalls: Integer);
  begin
    Job := TMockCadAIJob.Create('fixture', 'test-key', CadAIDefaultModels[AProvider], ASize, AProvider);
    try
      Job.Fixture := AData;
      Job.MockProvider := AProvider;
      Job.CancelOnDownload := ACancel;
      Job.Start;
      Job.WaitFor;
      Check(Job.Calls = ExpectedCalls, 'AI pipeline: expected transport call count');
      Feature := Job.TakeFeature;
      try
        Check((Feature <> nil) = ExpectSuccess, 'AI pipeline: expected feature result');
        if ExpectSuccess then
        begin
          Check(Job.ErrorMessage = '', 'AI pipeline: no errors on success');
          if Feature <> nil then
          begin
            Mesh := Feature.BuildMesh;
            try
              Check(Mesh.IsClosed and (Mesh.Volume > 0), 'AI pipeline: valid solid');
              Check(Feature.Provider = CadAIProviderNames[AProvider], 'AI pipeline: provider preserved');
            finally
              Mesh.Free;
            end;
          end;
        end
        else if not ACancel then
          Check(Job.ErrorMessage <> '', 'AI pipeline: invalid input diagnosed');
      finally
        Feature.Free;
      end;
    finally
      Job.Free;
    end;
  end;

begin
  Temp := GetTempFileName(GetTempDir(False), 'ai3');
  Source := CadMakeBox(V3(0,0,0), V3(2,1,3), 'AI fixture');
  try
    if not CadExportSTL([Source], Temp, True, soYToZ, V3(0,0,0), 'fixture', Err) then
    begin
      Check(False, 'AI pipeline: create test STL ' + Err);
      Exit;
    end;
    Stream := TFileStream.Create(Temp, fmOpenRead);
    try
      SetLength(Data, Stream.Size);
      Stream.ReadBuffer(Data[1], Length(Data));
    finally
      Stream.Free;
    end;
    for Provider := Low(TCadAIProvider) to High(TCadAIProvider) do
      if Provider = capMeshy then
        RunJob(Provider, Data, 60, False, True, 3)
      else
        RunJob(Provider, Data, 60, False, True, 5);
    OpenData := Copy(Data, 1, Length(Data)-50);
    { Binary STL count: 12 triangles in box, remove one leaving an open edge. }
    OpenData[81] := #11;
    RunJob(capMeshy, OpenData, 60, False, False, 3);
    RunJob(capMeshy, Copy(Data, 1, Length(Data)-1), 60, False, False, 3);
    RunJob(capMeshy, Data, 0, False, False, 0);
    RunJob(capMeshy, Data, 60, True, False, 3);
  finally
    Source.Free;
    DeleteFile(Temp);
  end;
end;

procedure TestAICompatibility;
var
  Job: TCadText3DJob;
  I: Integer;
begin
  for I := 0 to CadAIModelCount(capMeshy) - 1 do
  begin
    Check(CadAIModelCompatible(capMeshy, CadAIModelAt(capMeshy, I)),
      'IA: modelo Meshy compatível com Meshy');
    Check(not CadAIModelCompatible(capTripo, CadAIModelAt(capMeshy, I)),
      'IA: modelo Meshy incompatível com Tripo');
  end;
  for I := 0 to CadAIModelCount(capTripo) - 1 do
  begin
    Check(CadAIModelCompatible(capTripo, CadAIModelAt(capTripo, I)),
      'IA: modelo Tripo compatível com Tripo');
    Check(not CadAIModelCompatible(capMeshy, CadAIModelAt(capTripo, I)),
      'IA: modelo Tripo incompatível com Meshy');
  end;
  Check(not CadAIModelCompatible(capMeshy, ''), 'IA: modelo vazio rejeitado para Meshy');
  Check(not CadAIModelCompatible(capTripo, 'desconhecido'), 'IA: modelo desconhecido rejeitado para Tripo');
  Check(CadAINormalizeModel(capMeshy, 'v3.1-20260211') = CadAIDefaultModels[capMeshy],
    'IA: normalização corrige modelo incompatível da Meshy');
  Check(CadAINormalizeModel(capTripo, 'meshy-7.1') = CadAIDefaultModels[capTripo],
    'IA: normalização corrige modelo incompatível da Tripo');
  Check(CadAINormalizeModel(capTripo, 'p2-20260801') = 'P2-20260801',
    'IA: normalização preserva modelo compatível');

  Job := TCadText3DJob.Create('suporte', 'chave-teste', 'v3.1-20260211', 50, capMeshy);
  try
    Job.Start;
    Job.WaitFor;
    Check((Job.ErrorMessage <> '') and (Job.TakeFeature = nil),
      'IA: job Meshy recusa modelo da Tripo sem chamar API');
  finally
    Job.Free;
  end;

  Job := TCadText3DJob.Create('suporte', 'chave-teste', 'meshy-7.1', 50, capTripo);
  try
    Job.Start;
    Job.WaitFor;
    Check((Job.ErrorMessage <> '') and (Job.TakeFeature = nil),
      'IA: job Tripo recusa modelo da Meshy sem chamar API');
  finally
    Job.Free;
  end;
end;

procedure TestAIReview;
var D, Preview: TCadDocument; S: TCadSketch; X: TCadExtrude;
    P: TCadAIProposal; Snapshot, Candidate, Summary, Err, JSON: string;
begin
  D := TCadDocument.Create; Preview := TCadDocument.Create;
  try
    S := D.AddSketch('plane:2'); S.AddRectangle(0,0,10,20);
    X := D.AddExtrude(S.Id,5);
    Snapshot := D.ToJSON;
    Check(Pos('feature_id='+IntToStr(X.Id)+' parameter=depth',CadAIEditableParameters(D))>0,
      'AI: depth listed for editable extrusion');
    JSON := '{"analysis":"increase depth","action":{"feature_id":'+IntToStr(X.Id)+
      ',"parameter":"depth","value":8}}';
    Check(CadAIParseProposal(JSON,P,Err),'AI: parse numeric proposal '+Err);
    Check(CadAIPreview(Snapshot,P,False,0.05,Candidate,Summary,Err),'AI: isolated geometry preview '+Err);
    if Candidate <> '' then
      if Preview.LoadFromJSON(Candidate,Err) then
        Check(Near(TCadExtrude(Preview.FindById(X.Id)).Dir1.Depth,8),'AI: candidate uses approved value')
      else Check(False,'AI: candidate reload '+Err);
    Check(D.ToJSON=Snapshot,'AI: preview does not modify original');
    P.Value := 0;
    Check(not CadAIPreview(Snapshot,P,False,0.05,Candidate,Summary,Err),'AI: reject zero depth');
    Check(Candidate='','AI: no candidate after failed validation');
    Check(not CadAIParseProposal('{"analysis":"bad","action":{"feature_id":1,"parameter":"delete","value":1}}',P,Err),
      'AI: reject unauthorized action');
    Check(not CadAIParseProposal('{"analysis":"bad","action":{"feature_id":1.5,"parameter":"depth","value":1}}',P,Err),
      'AI: reject fractional feature id');
    Check(CadAIParseProposal('{"analysis":"manual review","action":null}',P,Err) and (P.FeatureId=0),
      'AI: read-only analysis');
    X.Dir1.DepthExpr := '5';
    Check(Pos('feature_id='+IntToStr(X.Id)+' parameter=depth',CadAIEditableParameters(D))=0,
      'AI: preserve expression-driven dimensions');
  finally Preview.Free; D.Free; end;
end;

procedure TestAIExtendedReview;
var D: TCadDocument; S: TCadSketch; X: TCadExtrude; Sh: TCadShell;
    H: TCadHole; L: TCadLinearPattern; G: TCadGear; Fi: TCadFillet3D;
    Ch: TCadChamfer3D; T: TCadModelThread; P: TCadAIProposal;
    Keys, Snapshot, Candidate, Summary, Err: string;
  function Listed(F: TCadFeature; const Key: string): Boolean;
  begin Result := Pos('feature_id='+IntToStr(F.Id)+' parameter='+Key+' value=',Keys)>0; end;
begin
  D := TCadDocument.Create;
  try
    S := D.AddSketch('plane:2'); S.AddRectangle(0,0,20,20);
    X := D.AddExtrude(S.Id,10);
    Sh := TCadShell.Create; Sh.Faces := ['face:'+X.Name+'/fim']; D.AddFeature(Sh);
    Snapshot := D.ToJSON;
    P := Default(TCadAIProposal); P.FeatureId := Sh.Id; P.Parameter := 'thickness'; P.Value := 2;
    Check(CadAIPreview(Snapshot,P,False,0.05,Candidate,Summary,Err),'AI: valid shell preview '+Err);
    P.Value := 10;
    Check(not CadAIPreview(Snapshot,P,False,0.05,Candidate,Summary,Err) and (Candidate=''),
      'AI: reject impossible shell and discard candidate');
    Check(D.ToJSON=Snapshot,'AI: shell preview preserves source');
    H := TCadHole.Create; H.HoleType := htTapped; H.EndCond := heBlind; H.Depth := 5;
    H.SketchId := S.Id; D.AddFeature(H);
    H.ThreadDepth := 6; Check(H.Validate<>'','hole: reject thread longer than blind hole');
    H.ThreadDepth := -1; Check(H.Validate<>'','hole: reject negative thread length');
    H.ThreadDepth := 0; Check(H.Validate='','hole: zero thread length means automatic');
    L := TCadLinearPattern.Create; L.Seeds := [X.Id]; D.AddFeature(L);
    G := TCadGear.Create; D.AddFeature(G);
    Fi := TCadFillet3D.Create; D.AddFeature(Fi);
    Ch := TCadChamfer3D.Create; D.AddFeature(Ch);
    T := TCadModelThread.Create; D.AddFeature(T);
    Keys := CadAIEditableParameters(D);
    Check(Listed(Sh,'thickness') and Listed(Fi,'radius') and Listed(Ch,'distance'),
      'AI: shell, fillet and chamfer dimensions');
    Check(Listed(H,'depth') and Listed(H,'thread_depth') and not Listed(H,'diameter'),
      'AI: respect standard tapped hole dimensions');
    Check(Listed(L,'count1') and not Listed(L,'count2') and Listed(G,'module'),
      'AI: active pattern and gear dimensions');
    Check(Listed(T,'length') and not Listed(T,'pitch') and not Listed(T,'diameter'),
      'AI: standard thread does not expose custom dimensions');
    Check(not Listed(Ch,'angle') and not Listed(Ch,'distance2'),'AI: chamfer respects current mode');
    Check(not CadAIParseProposal('{"analysis":"bad","action":{"feature_id":1,"parameter":"count","value":3.5}}',P,Err),
      'AI: reject fractional instance count');
    Check(not CadAIParseProposal('{"analysis":"bad","action":{"feature_id":1,"parameter":"count","value":501}}',P,Err),
      'AI: reject excessive instance count');
  finally D.Free; end;
end;

begin
  Passed := 0;
  Failed := 0;
  TestFrames;
  TestUnits;
  TestMaterials;
  TestDocument;
  TestPlanes;
  TestMesh;
  TestSolver;
  TestProfiles;
  TestSweep;
  TestCSG;
  TestRebuild;
  TestReferenceCacheRestoration;
  TestCamera;
  TestExtrudeHandles;
  TestRender;
  TestSketchTools;
  TestSketchTools2;
  TestSketchTools3;
  TestMaterialAppearance;
  TestUndo;
  TestHoles;
  TestFilletSelection;
  TestBlend3D;
  TestThreadsGears;
  TestNamedDims;
  TestOcct;
  TestExport;
  TestSweepAlongPath;
  TestGeneratedMesh;
  TestAICompatibility;
  TestAIJobPipeline;
  TestCadExchange;
  TestAIReview;
  TestAIExtendedReview;
  Writeln(Format('MultiCAD: %d checks, %d falhas', [Passed + Failed, Failed]));
  if Failed > 0 then
    Halt(1);
  Writeln('MultiCAD: OK');
end.
