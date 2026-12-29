program test_solidshape;

{ Calculo com a forma real da peca do CAD: malha com furos, curvas e paredes
  inclinadas, comparada com a area e o volume do desenho e, na resistencia, com
  formulas conhecidas (barra, tubo, eixo redondo e chapa furada). }

{$mode objfpc}{$H+}

uses
  Classes, SysUtils, Math, multiphysics_types, multiphysics_materials, multiphysics_vector,
  multiphysics_geometry, multiphysics_solid, multiphysics_mesh, multiphysics_solidmesh,
  multiphysics_project, multiphysics_region, multiphysics_bending, multiphysics_analysis,
  multiphysics_mcad_import, multicad_types, multicad_mesh, multicad_csg, multiphysics_check;

const
  EY = 200e9;

function CV(X, Y, Z: Double): TCadVec3;
begin
  Result.X := X; Result.Y := Y; Result.Z := Z;
end;

procedure CheckRel(Got, Expected, Tol: Double; const Msg: string);
begin
  Check(Abs(Got - Expected) <= Tol * Abs(Expected), Format('%s (%.6g, esperado %.6g, diferenca %.2f%%)',
    [Msg, Got, Expected, 100 * (Got / Expected - 1)]));
end;

{ A menos B; libera os dois }
function Cut(A, B: TCadMesh): TCadMesh;
var
  Err: string;
begin
  Result := CadBoolean(A, B, boDifference, Err);
  A.Free; B.Free;
  if Result = nil then raise Exception.Create('booleana: ' + Err);
end;

{ mm }
function PlateWithHole(L, W, T, D: Double): TCadMesh;
begin
  Result := Cut(CadMakeBox(CV(0, 0, 0), CV(L, W, T), 'chapa'), CadMakeCylinder(CV(L / 2, W / 2, -1), CV(0, 0, 1), D / 2, T + 2, 'furo', 96));
end;

function Tube(L, B, H, Wall: Double): TCadMesh;
begin
  Result := Cut(CadMakeBox(CV(0, 0, 0), CV(L, B, H), 'tubo'), CadMakeBox(CV(-1, Wall, Wall), CV(L + 1, B - Wall, H - Wall), 'vao'));
end;

procedure RotateMesh(M: TCadMesh; Deg: Double);
var
  I: Integer;
  V: TCadVec3;
  C, S, C2, S2: Double;
begin
  C := Cos(DegToRad(Deg)); S := Sin(DegToRad(Deg));
  C2 := Cos(DegToRad(Deg / 3)); S2 := Sin(DegToRad(Deg / 3));
  for I := 0 to M.VertCount - 1 do
  begin
    V := M.Verts[I];
    V := CV(C * V.X - S * V.Y, S * V.X + C * V.Y, V.Z);
    M.SetVert(I, CV(V.X, C2 * V.Y - S2 * V.Z, S2 * V.Y + C2 * V.Z));
  end;
end;

{ libera M }
function Project(M: TCadMesh; H: Double): TPhysicsProject;
var
  Part: TPhysicsPart;
  Lo, Hi: TVector3;
begin
  Result := TPhysicsProject.Create;
  Part := TPhysicsPart.Create;
  Part.ID := 'PECA'; Part.Name := 'Peca';
  Part.Material := MaterialByIndex(FindMaterial('Aco carbono'));
  Part.Material.YoungModulus := EY;
  Part.Material.Poisson := 0.3;
  Part.Shape := SolidFromCad(M);
  M.Free;
  Part.Shape.Bounds(Lo, Hi);
  Part.AddPrimitive(BoxPrim('p0', Lo, multiphysics_vector.VSub(Hi, Lo)));
  Result.AddPart(Part);
  Result.Settings.MeshSize := H / 1000;
  Result.Settings.CheckConvergence := False;
end;

procedure MeshCase(const Name: string; M: TCadMesh; H, VolTol, AreaTol: Double);
var
  S: TSolidShape;
  FM: TFEMMesh;
  Info: TSolidMeshInfo;
  Q: TMeshQuality;
  I, T, NoTag, BadFace: Integer;
  AF, A: Double;
  FaceArea: array of Double;
begin
  Section('Malha: ' + Name);
  S := SolidFromCad(M);
  M.Free;
  FM := TFEMMesh.Create;
  try
    Check(S <> nil, 'superficie fechada');
    FM.AddPart('P');
    Check(MeshSolid(FM, 0, 'P', S, IdentityTransform, H / 1000, Info), 'malha feita: ' + Info.Message);
    FM.Finalize;
    Q := FM.Quality;
    Check(Q.Inverted = 0, 'nenhum tetraedro invertido');
    Check(Q.Poor * 500 <= Q.Elements, Format('no maximo 0,2%% de elementos achatados (%d de %d, pior %.3f)', [Q.Poor, Q.Elements, Q.MinShape]));
    CheckRel(FM.Volume, S.Volume, VolTol, 'volume igual ao do desenho');
    CheckRel(FM.Volume, Info.MeshVolume, 1e-9, 'volume informado');
    Check(Info.Pieces = 1, 'um pedaco so');
    NoTag := 0;
    for I := 0 to FM.FaceCount - 1 do if FM.Faces[I].Tag < 0 then Inc(NoTag);
    Check(NoTag = 0, 'todo triangulo do contorno tem o nome de uma face');
    SetLength(FaceArea, S.FaceNames.Count);
    for I := 0 to High(FaceArea) do FaceArea[I] := 0;
    for I := 0 to High(S.Tris) do
      FaceArea[S.Tris[I].Face] := FaceArea[S.Tris[I].Face] + 0.5 * multiphysics_vector.VLength(multiphysics_vector.VCross(
        multiphysics_vector.VSub(S.Verts[S.Tris[I].B], S.Verts[S.Tris[I].A]), multiphysics_vector.VSub(S.Verts[S.Tris[I].C], S.Verts[S.Tris[I].A])));
    BadFace := 0; A := 0;
    for I := 0 to High(FaceArea) do
    begin
      T := FM.FindTag('P/' + S.FaceNames[I]);
      if T < 0 then begin Inc(BadFace); Continue; end;
      AF := FM.TagArea(T);
      if Abs(AF / FaceArea[I] - 1) > AreaTol then
      begin
        Inc(BadFace);
        WriteLn(Format('    %s: %.4g x %.4g mm2', [S.FaceNames[I], AF * 1e6, FaceArea[I] * 1e6]));
      end;
      A := A + AF;
    end;
    Check(BadFace = 0, 'cada face com a area do desenho');
  finally
    FM.Free; S.Free;
  end;
end;

procedure TestMeshes;
var
  M, W: TCadMesh;
  Err: string;
begin
  MeshCase('bloco', CadMakeBox(CV(0, 0, 0), CV(100, 10, 20), 'b'), 5, 1e-9, 1e-9);
  MeshCase('chapa com furo', PlateWithHole(80, 40, 8, 12), 4, 0.005, 0.02);
  MeshCase('tubo quadrado', Tube(100, 20, 30, 2), 6, 1e-9, 1e-9);
  MeshCase('eixo redondo', CadMakeCylinder(CV(0, 0, 0), CV(1, 0, 0), 6, 100, 'eixo', 96), 4, 0.01, 0.02);
  M := PlateWithHole(80, 40, 8, 12);
  RotateMesh(M, 30);
  M.RefreshPlaneNormals;
  MeshCase('chapa com furo desenhada inclinada', M, 4, 0.005, 0.02);
  { furos cruzados }
  M := Cut(CadMakeBox(CV(0, 0, 0), CV(40, 40, 40), 'c'), CadMakeCylinder(CV(20, 20, -1), CV(0, 0, 1), 6, 42, 'f1', 64));
  M := Cut(M, CadMakeCylinder(CV(-1, 20, 20), CV(1, 0, 0), 5, 42, 'f2', 64));
  MeshCase('cubo com furos cruzados', M, 5, 0.01, 0.06);
  { dois corpos num so desenho }
  M := CadMakeBox(CV(0, 0, 0), CV(10, 10, 10), 'a');
  W := CadMakeBox(CV(20, 0, 0), CV(30, 10, 10), 'z');
  M.Append(W);
  W.Free;
  Err := '';
  Check(M.CheckClosed(Err), 'dois blocos separados: ' + Err);
  M.Free;
end;

procedure TestOpen;
var
  S: TSolidShape;
  M: TCadMesh;
  FM: TFEMMesh;
  Info: TSolidMeshInfo;
begin
  Section('Superficie aberta');
  M := CadMakeBox(CV(0, 0, 0), CV(10, 10, 10), 'a');
  S := SolidFromCad(M);
  M.Free;
  FM := TFEMMesh.Create;
  try
    FM.AddPart('P');
    SetLength(S.Tris, Length(S.Tris) - 1);
    Check(not S.IsClosed, 'sem um triangulo, nao e fechada');
    Check(not MeshSolid(FM, 0, 'P', S, IdentityTransform, 0.002, Info) and (Info.Message <> ''), 'recusada com o motivo');
    Check(FM.ElemCount = 0, 'nada entrou na malha');
  finally
    FM.Free; S.Free;
  end;
end;

{ presa numa ponta, forca na outra; devolve a flecha da ponta }
function Cantilever(P: TPhysicsProject; const F0, F1: string; const F: TVector3; out R: TAnalysisRun): Double;
var
  B: TBoundaryCondition;
  Tag, I: Integer;
  Nd: TIntArray;
begin
  P.AddBC(NewBC('Preso', 'PECA', 'PECA/cad/' + F0, bkFixed));
  B := NewBC('Forca', 'PECA', 'PECA/cad/' + F1, bkForce);
  B.X := F.X; B.Y := F.Y; B.Z := F.Z;
  P.AddBC(B);
  R := TAnalysisRun.Create(P);
  Check(R.Run(akStatic), 'resolvido: ' + R.Message);
  Tag := R.Mesh.FindTag('PECA/cad/' + F1);
  Nd := R.Mesh.NodesOfTag(Tag);
  Result := 0;
  for I := 0 to High(Nd) do
    Result := Result + R.StaticRes.U[3 * Nd[I]] * F.X + R.StaticRes.U[3 * Nd[I] + 1] * F.Y + R.StaticRes.U[3 * Nd[I] + 2] * F.Z;
  Result := Result / Length(Nd) / multiphysics_vector.VLength(F);
end;

procedure TestBeams;
var
  P: TPhysicsProject;
  R: TAnalysisRun;
  D, L, I_, G, Aw, F, S: Double;
begin
  G := EY / 2.6;
  F := 500;
  Section('Barra 200 x 10 x 20 mm presa numa ponta');
  P := Project(CadMakeBox(CV(0, 0, 0), CV(200, 10, 20), 'v'), 5);
  R := nil;
  try
    L := 0.2; I_ := 0.01 * Power(0.02, 3) / 12;
    D := Cantilever(P, 'v/xmin', 'v/xmax', multiphysics_vector.V3(0, 0, -F), R);
    CheckRel(D, F * L * L * L / (3 * EY * I_) + F * L / (5 / 6 * G * 0.01 * 0.02), 0.01, 'flecha da ponta');
    Check(R.Notes.Count = 0, 'sem aviso de bloco macico');
  finally
    R.Free; P.Free;
  end;
  Section('Tubo 300 x 20 x 30 mm, parede de 2 mm: o bloco macico erraria muito');
  P := Project(Tube(300, 20, 30, 2), 6);
  R := nil;
  try
    L := 0.3; I_ := (0.02 * Power(0.03, 3) - 0.016 * Power(0.026, 3)) / 12;
    Aw := 2 * 0.002 * 0.03;
    D := Cantilever(P, 'tubo/xmin', 'tubo/xmax', multiphysics_vector.V3(0, 0, -F), R);
    CheckRel(D, F * L * L * L / (3 * EY * I_) + F * L / (G * Aw), 0.02, 'flecha da ponta');
    CheckRel(P.Part(0).Volume, 0.3 * (0.02 * 0.03 - 0.016 * 0.026), 1e-9, 'massa sai da forma real');
  finally
    R.Free; P.Free;
  end;
  Section('Eixo redondo de 12 mm x 150 mm');
  P := Project(CadMakeCylinder(CV(0, 0, 0), CV(1, 0, 0), 6, 150, 'eixo', 96), 4);
  R := nil;
  try
    L := 0.15; I_ := Pi * Power(0.006, 4) / 4;
    D := Cantilever(P, 'eixo/base', 'eixo/topo', multiphysics_vector.V3(0, 0, -F), R);
    CheckRel(D, F * L * L * L / (3 * EY * I_) + F * L / (0.9 * G * Pi * Sqr(0.006)), 0.02, 'flecha da ponta');
  finally
    R.Free; P.Free;
  end;
  Section('Chapa furada puxada: concentracao de tensao no furo (Howland, d/W = 0,2: 3,14)');
  P := Project(PlateWithHole(150, 50, 5, 10), 3);
  R := nil;
  try
    F := 10000;
    Cantilever(P, 'chapa/xmin', 'chapa/xmax', multiphysics_vector.V3(F, 0, 0), R);
    S := F / (0.05 * 0.005);
    CheckRel(R.StaticRes.MaxVonMises / S, 3.14, 0.08, 'tensao maxima / tensao longe do furo');
    with R.Mesh.Nodes[R.StaticRes.MaxVonMisesNode] do
      Check((Abs(X - 0.075) < 0.0015) and (Abs(Abs(Y - 0.025) - 0.005) < 0.0006), 'fica na borda do furo, ao lado da linha da forca');
  finally
    R.Free; P.Free;
  end;
end;

procedure TestBendingShape;
var
  P, Q: TPhysicsProject;
  R: TAnalysisRun;
  S: TBendingSetup;
  Err: string;
  MQ: TMeshQuality;
  L, D, V0: Double;
begin
  Section('Ensaio biapoiado e arquivo com a forma real');
  P := Project(Tube(300, 20, 30, 3), 5);
  Q := TPhysicsProject.Create;
  R := nil;
  try
    V0 := P.Part(0).Volume;
    Q.FromJSON(P.ToJSON);
    Check((Q.Part(0).Shape <> nil) and Q.Part(0).Shape.IsClosed, 'a forma volta do arquivo');
    CheckRel(Q.Part(0).Volume, V0, 1e-9, 'com o mesmo volume');
    Check(Q.Part(0).Shape.FaceNames.Text = P.Part(0).Shape.FaceNames.Text, 'e as mesmas faces');
    Check(Q.ToJSON = P.ToJSON, 'gravar de novo da o mesmo arquivo');
    R := TAnalysisRun.Create(Q);
    Q.Settings.CheckConvergence := True;
    Check(R.MeshOnly(MQ), 'malha');
    S := BendingSetup(bnTwoSupports);
    S.Force := 1000; S.Margin := 0.01;
    Check(BuildBendingTest(Q, R.Mesh, 0, S, Err), 'ensaio montado: ' + Err);
    Check(R.Run(akStatic), 'resolvido: ' + R.Message);
    L := 0.28;
    D := 1000 * L * L * L / (48 * EY * (0.02 * Power(0.03, 3) - 0.014 * Power(0.024, 3)) / 12) + 1000 * L / (4 * (EY / 2.6) * 2 * 0.003 * 0.03);
    { apoio e forca apertam a parede do tubo: cede um pouco mais que a formula }
    Check((R.StaticRes.MaxDisp > 0.98 * D) and (R.StaticRes.MaxDisp < 1.25 * D), Format('flecha %.4g mm, formula %.4g mm', [R.StaticRes.MaxDisp * 1000, D * 1000]));
    CheckRel(R.Regions[0].Reaction.Z + R.Regions[1].Reaction.Z, 1000, 0.005, 'reacoes equilibram a forca');
    Check(R.Convergence >= 0, 'comparada com outra malha');
    Q.Settings.MeshSize := 0;
    Check(not R.Run(akStatic), 'tamanho zero e recusado');
  finally
    R.Free; Q.Free; P.Free;
  end;
end;

procedure TestImport;
var
  P: TPhysicsProject;
  M: TFEMMesh;
  L: TStringList;
  Info: TMCADImportResult;
  R: TAnalysisRun;
  Q: TMeshQuality;
  Dir, F: string;
  I, Miss: Integer;
begin
  Section('Pecas .mcad de exemplo');
  Dir := ExtractFilePath(ParamStr(0));
  while (Length(Dir) > 4) and not DirectoryExists(Dir + 'models' + PathDelim + 'multicad') do
    Dir := ExtractFilePath(ExcludeTrailingPathDelimiter(Dir));
  if not DirectoryExists(Dir + 'models' + PathDelim + 'multicad') then
  begin
    Dir := ExpandFileName('..' + PathDelim + '..' + PathDelim);
    if not DirectoryExists(Dir + 'models') then Dir := IncludeTrailingPathDelimiter(GetCurrentDir);
  end;
  for F in TStringArray.Create('placa_furos', 'cantoneira_L') do
  begin
    P := TPhysicsProject.Create; M := TFEMMesh.Create; L := TStringList.Create;
    R := TAnalysisRun.Create(P);
    try
      Check(ImportMCADFile(Dir + 'models' + PathDelim + 'multicad' + PathDelim + F + '.mcad', P, M, L, Info), F + ' importada');
      Check((P.PartCount = 1) and (P.Part(0).Shape <> nil) and (P.Part(0).ShapeFill = 0), 'com a forma real, sem virar bloco');
      Check(R.MeshOnly(Q), 'malha com o tamanho sugerido');
      Check((Q.Elements > 2000) and (Q.Elements < 60000), Format('%d elementos com %.3g mm', [Q.Elements, P.Settings.MeshSize * 1000]));
      CheckRel(R.Mesh.Volume, P.Part(0).Volume, 0.01, 'volume');
      Miss := 0;
      for I := 0 to M.FaceNames.Count - 1 do if R.Mesh.FindTag(M.FaceNames[I]) < 0 then Inc(Miss);
      Check((M.FaceNames.Count > 3) and (Miss = 0), 'as faces clicadas na peca importada existem na malha do calculo');
    finally
      R.Free; L.Free; M.Free; P.Free;
    end;
  end;
end;

begin
  TestMeshes;
  TestOpen;
  TestBeams;
  TestBendingShape;
  TestImport;
  Finish('forma real da peca');
end.
