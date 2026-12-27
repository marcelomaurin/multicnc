program test_cad_import;
{ MultiCAD: importacao de arquivos de outros CADs.
  - malhas STL (binario e texto), OBJ, PLY (texto e binario), OFF e 3MF: um
    cubo de 10 mm em cada formato volta com 12 triangulos, 6 faces planas,
    volume 1000 mm3 e o giro de Z para cima;
  - DXF em esboco: retangulo arredondado (polilinha com arcos), circulo, arco,
    bloco inserido com escala e rotacao, polegadas -> mm; o perfil fecha;
  - com o OpenCascade: IGES e BREP de uma caixa com furo (volume exato), STL
    que vira solido, e o aviso para malha aberta. }
{$mode objfpc}{$H+}{$codepage utf8}
uses {$IFDEF UNIX}cwstring,{$ENDIF} Classes, SysUtils, Math, zipper, multicad_types, multicad_document, multicad_sketch, multicad_profile,
  multicad_rebuild, multicad_mesh, multicad_feature, multicad_import, multicad_meshimport, multicad_dxfimport,
  multicad_occt;

var
  Checks: Integer = 0;
  Dir: string;

procedure Check(OK: Boolean; const Msg: string);
begin
  Inc(Checks);
  if not OK then raise Exception.Create(Msg);
  WriteLn('ok   ', Msg);
end;

procedure Near(A, B, Tol: Double; const Msg: string);
begin
  Check(Abs(A - B) < Tol, Msg + Format(' (%.4f / %.4f)', [A, B]));
end;

{ cubo 0..10 (Z para cima), triangulos com normal para fora }
const
  CV: array[0..7, 0..2] of Integer = ((0,0,0),(10,0,0),(10,10,0),(0,10,0),(0,0,10),(10,0,10),(10,10,10),(0,10,10));
  CQ: array[0..5, 0..3] of Integer = ((0,3,2,1),(4,5,6,7),(0,1,5,4),(2,3,7,6),(1,2,6,5),(0,4,7,3));

procedure SaveText(const FN, S: string);
var L: TStringList;
begin
  L := TStringList.Create;
  try
    L.Text := S;
    L.SaveToFile(FN);
  finally
    L.Free;
  end;
end;

procedure WriteFiles;
var
  S: string; F: TFileStream; I, K: Integer; N: LongWord; Sg: Single; W: Word; Z: TZipper; M: TStringStream;
  B: Byte;
  procedure Tri(A, B2, C: Integer);
  var P, J: Integer;
  begin
    Sg := 0;
    for J := 1 to 3 do F.WriteBuffer(Sg, 4);
    for P := 0 to 2 do
      for J := 0 to 2 do
      begin
        case P of 0: Sg := CV[A, J]; 1: Sg := CV[B2, J]; else Sg := CV[C, J]; end;
        F.WriteBuffer(Sg, 4);
      end;
    W := 0; F.WriteBuffer(W, 2);
  end;
begin
  { STL binario }
  F := TFileStream.Create(Dir + 'cubo_bin.stl', fmCreate);
  try
    S := StringOfChar(' ', 80); F.WriteBuffer(S[1], 80);
    N := 12; F.WriteBuffer(N, 4);
    for I := 0 to 5 do begin Tri(CQ[I, 0], CQ[I, 1], CQ[I, 2]); Tri(CQ[I, 0], CQ[I, 2], CQ[I, 3]); end;
  finally
    F.Free;
  end;
  { STL texto }
  S := 'solid cubo' + LineEnding;
  for I := 0 to 5 do
    for K := 0 to 1 do
    begin
      S := S + ' facet normal 0 0 0' + LineEnding + '  outer loop' + LineEnding;
      S := S + Format('   vertex %d %d %d', [CV[CQ[I, 0], 0], CV[CQ[I, 0], 1], CV[CQ[I, 0], 2]]) + LineEnding;
      S := S + Format('   vertex %d %d %d', [CV[CQ[I, 1 + K], 0], CV[CQ[I, 1 + K], 1], CV[CQ[I, 1 + K], 2]]) + LineEnding;
      S := S + Format('   vertex %d %d %d', [CV[CQ[I, 2 + K], 0], CV[CQ[I, 2 + K], 1], CV[CQ[I, 2 + K], 2]]) + LineEnding;
      S := S + '  endloop' + LineEnding + ' endfacet' + LineEnding;
    end;
  SaveText(Dir + 'cubo_txt.stl', S + 'endsolid cubo');
  { OBJ com quadrilateros, texturas/normais na face e indice negativo }
  S := '# cubo' + LineEnding + 'o cubo' + LineEnding;
  for I := 0 to 7 do S := S + Format('v %d.0 %d.0 %d.0', [CV[I, 0], CV[I, 1], CV[I, 2]]) + LineEnding;
  S := S + 'vt 0 0' + LineEnding;
  for I := 0 to 4 do
    S := S + Format('f %d/1 %d/1 %d/1 %d/1', [CQ[I, 0] + 1, CQ[I, 1] + 1, CQ[I, 2] + 1, CQ[I, 3] + 1]) + LineEnding;
  S := S + Format('f %d %d %d %d', [CQ[5, 0] - 8, CQ[5, 1] - 8, CQ[5, 2] - 8, CQ[5, 3] - 8]) + LineEnding;
  SaveText(Dir + 'cubo.obj', S);
  { OFF }
  S := 'OFF' + LineEnding + '8 6 0' + LineEnding;
  for I := 0 to 7 do S := S + Format('%d %d %d', [CV[I, 0], CV[I, 1], CV[I, 2]]) + LineEnding;
  for I := 0 to 5 do S := S + Format('4 %d %d %d %d', [CQ[I, 0], CQ[I, 1], CQ[I, 2], CQ[I, 3]]) + LineEnding;
  SaveText(Dir + 'cubo.off', S);
  { PLY texto }
  S := 'ply' + LineEnding + 'format ascii 1.0' + LineEnding + 'comment teste' + LineEnding +
    'element vertex 8' + LineEnding + 'property float x' + LineEnding + 'property float y' + LineEnding +
    'property float z' + LineEnding + 'element face 6' + LineEnding + 'property list uchar int vertex_indices' +
    LineEnding + 'end_header' + LineEnding;
  for I := 0 to 7 do S := S + Format('%d %d %d', [CV[I, 0], CV[I, 1], CV[I, 2]]) + LineEnding;
  for I := 0 to 5 do S := S + Format('4 %d %d %d %d', [CQ[I, 0], CQ[I, 1], CQ[I, 2], CQ[I, 3]]) + LineEnding;
  SaveText(Dir + 'cubo_txt.ply', S);
  { PLY binario little-endian, com uma propriedade extra no vertice }
  F := TFileStream.Create(Dir + 'cubo_bin.ply', fmCreate);
  try
    S := 'ply'#10'format binary_little_endian 1.0'#10'element vertex 8'#10'property float x'#10 +
      'property float y'#10'property float z'#10'property uchar red'#10'element face 6'#10 +
      'property list uchar int vertex_indices'#10'end_header'#10;
    F.WriteBuffer(S[1], Length(S));
    for I := 0 to 7 do
    begin
      for K := 0 to 2 do begin Sg := CV[I, K]; F.WriteBuffer(Sg, 4); end;
      B := 200; F.WriteBuffer(B, 1);
    end;
    for I := 0 to 5 do
    begin
      B := 4; F.WriteBuffer(B, 1);
      for K := 0 to 3 do begin N := CQ[I, K]; F.WriteBuffer(N, 4); end;
    end;
  finally
    F.Free;
  end;
  { 3MF em centimetros (cubo de 1 cm = 10 mm) }
  S := '<?xml version="1.0" encoding="UTF-8"?>' + LineEnding +
    '<model unit="centimeter" xmlns="http://schemas.microsoft.com/3dmanufacturing/core/2015/02"><resources>' +
    '<object id="1" type="model"><mesh><vertices>';
  for I := 0 to 7 do S := S + Format('<vertex x="%d" y="%d" z="%d"/>', [CV[I, 0] div 10, CV[I, 1] div 10, CV[I, 2] div 10]);
  S := S + '</vertices><triangles>';
  for I := 0 to 5 do
    S := S + Format('<triangle v1="%d" v2="%d" v3="%d"/><triangle v1="%d" v2="%d" v3="%d"/>',
      [CQ[I, 0], CQ[I, 1], CQ[I, 2], CQ[I, 0], CQ[I, 2], CQ[I, 3]]);
  S := S + '</triangles></mesh></object></resources><build><item objectid="1"/></build></model>';
  Z := TZipper.Create;
  M := TStringStream.Create(S);
  try
    Z.FileName := Dir + 'cubo.3mf';
    Z.Entries.AddFileEntry(M, '3D/3dmodel.model');
    Z.ZipAllFiles;
  finally
    Z.Free;
    M.Free;
  end;
end;

procedure TestMeshes;
const
  Files: array[0..6] of string = ('cubo_bin.stl', 'cubo_txt.stl', 'cubo.obj', 'cubo.off', 'cubo_txt.ply',
    'cubo_bin.ply', 'cubo.3mf');
var I: Integer; M: TCadMesh; B: TCadBox3;
begin
  for I := 0 to High(Files) do
  begin
    Check(CadIsMeshFile(Files[I]), Files[I] + ': reconhecido como malha');
    M := CadReadMeshFile(Dir + Files[I], 'Imp', True);
    try
      Check(M.TriCount = 12, Files[I] + Format(': 12 triangulos (%d)', [M.TriCount]));
      Check(M.FaceCount = 6, Files[I] + Format(': 6 faces planas (%d)', [M.FaceCount]));
      Check(M.IsClosed, Files[I] + ': malha fechada');
      Near(Abs(M.Volume), 1000, 1e-6, Files[I] + ': volume 1000 mm3');
      Check(M.Volume > 0, Files[I] + ': normais para fora (volume positivo)');
      B := M.Bounds;
      Near(B.Max.Y - B.Min.Y, 10, 1e-6, Files[I] + ': altura em Y');
      Check(SameValue(B.Min.Z, -10, 1e-6) and SameValue(B.Max.Z, 0, 1e-6), Files[I] + ': Z para cima virou Y para cima');
    finally
      M.Free;
    end;
  end;
  M := CadReadMeshFile(Dir + 'cubo_bin.stl', 'Imp', False);
  try
    Check(SameValue(M.Bounds.Max.Z, 10, 1e-6), 'sem giro: coordenadas como no arquivo');
  finally
    M.Free;
  end;
  try
    SaveText(Dir + 'ruim.obj', 'v 0 0 0' + LineEnding + 'f 1 2 3');
    CadReadMeshFile(Dir + 'ruim.obj', 'Imp', True).Free;
    Check(False, 'OBJ com vertice inexistente e recusado');
  except
    on E: Exception do Check(Pos('inexistente', E.Message) > 0, 'OBJ com vertice inexistente e recusado');
  end;
end;

procedure TestDXF;
var D: TCadDocument; S: TCadSketch; Info: TCadDxfImportInfo; P: TCadProfileResult; Txt: string;
  procedure Ent(const Kind: string; const Codes: array of string);
  var I: Integer;
  begin
    Txt := Txt + '0' + LineEnding + Kind + LineEnding;
    I := 0;
    while I < High(Codes) do
    begin
      Txt := Txt + Codes[I] + LineEnding + Codes[I + 1] + LineEnding;
      Inc(I, 2);
    end;
  end;
begin
  { polegadas: retangulo 4 x 2 com cantos arredondados de 0,5 (polilinha com bulge),
    furo de 0,5 de diametro, e um bloco "QUADRADO" (1 x 1) inserido com escala 2 e giro de 90 graus }
  Txt := '';
  Ent('SECTION', ['2', 'HEADER', '9', '$INSUNITS', '70', '1']);
  Ent('ENDSEC', []);
  Ent('SECTION', ['2', 'BLOCKS']);
  Ent('BLOCK', ['2', 'QUADRADO', '10', '0', '20', '0']);
  Ent('LWPOLYLINE', ['90', '4', '70', '1', '10', '0', '20', '0', '10', '1', '20', '0', '10', '1', '20', '1', '10', '0', '20', '1']);
  Ent('ENDBLK', []);
  Ent('ENDSEC', []);
  Ent('SECTION', ['2', 'ENTITIES']);
  Ent('LWPOLYLINE', ['90', '8', '70', '1',
    '10', '0.5', '20', '0', '10', '3.5', '20', '0', '42', '0.414213562373095',
    '10', '4', '20', '0.5', '10', '4', '20', '1.5', '42', '0.414213562373095',
    '10', '3.5', '20', '2', '10', '0.5', '20', '2', '42', '0.414213562373095',
    '10', '0', '20', '1.5', '10', '0', '20', '0.5', '42', '0.414213562373095']);
  Ent('CIRCLE', ['10', '2', '20', '1', '40', '0.25']);
  Ent('INSERT', ['2', 'QUADRADO', '10', '10', '20', '0', '41', '2', '42', '2', '50', '90']);
  Ent('TEXT', ['10', '0', '20', '0', '1', 'peca']);
  Ent('ENDSEC', []);
  Txt := Txt + '0' + LineEnding + 'EOF' + LineEnding;
  SaveText(Dir + 'placa.dxf', Txt);
  D := TCadDocument.Create;
  try
    S := D.AddSketch('plane:1');
    Info := CadImportDXF(Dir + 'placa.dxf', S, False);
    Near(Info.Scale, 25.4, 1e-9, 'DXF em polegadas -> mm');
    Check(Info.Arcs = 4, Format('DXF: 4 cantos arredondados viram arcos (%d)', [Info.Arcs]));
    Check(Info.Circles = 1, 'DXF: circulo');
    Check(Info.Blocks = 1, 'DXF: bloco inserido');
    Check(Info.Lines = 8, Format('DXF: 4 retas da placa + 4 do bloco (%d)', [Info.Lines]));
    Check(Info.Ignored = 1, 'DXF: texto ignorado e contado');
    Near(Info.MaxX - Info.MinX, (10 - 0) * 25.4, 1e-6, 'DXF: largura total com o bloco girado');
    Near(Info.MinX, 0, 1e-6, 'DXF: placa comeca em X = 0');
    Near(Info.MaxY - Info.MinY, 2 * 25.4, 1e-6, 'DXF: bloco girado 90 graus cabe na altura da placa');
    P := CadSketchProfiles(S);
    Check(P.Ok and (Length(P.OpenPoints) = 0), 'DXF: perfis fechados, sem pontas soltas: ' + P.Message);
    Check(Length(P.Loops) = 3, Format('DXF: 3 lacos (placa, furo, quadrado) (%d)', [Length(P.Loops)]));
  finally
    D.Free;
  end;
end;

procedure TestOcct;
var D: TCadDocument; RB: TCadRebuilder; Imp: TCadImportStep; Expected: Double;
  procedure One(const FN: string; Vol: Double; const What: string);
  begin
    D := TCadDocument.Create;
    RB := TCadRebuilder.Create(D);
    try
      Imp := TCadImportStep.Create;
      Imp.FileName := FN;
      D.AddFeature(Imp);
      Check(RB.Rebuild = 0, What + ': importado sem erro: ' + Imp.Message);
      Check((RB.BodyCount = 1) and (RB.BodyShape(0) <> nil), What + ': corpo solido do OpenCascade');
      Near(RB.TotalVolume, Vol, Vol * 1e-3, What + ': volume');
    finally
      RB.Free;
      D.Free;
    end;
  end;
begin
  if not OcctAvailable then
  begin
    WriteLn('     (sem a ponte do OpenCascade: testes IGES/BREP/STL->solido pulados)');
    Exit;
  end;
  if not OcctCadReadAvailable then
  begin
    WriteLn('     (ponte do OpenCascade antiga: IGES/BREP pulados)');
  end
  else
  begin
    Expected := 20 * 10 * 5 - Pi * 2 * 2 * 5;
    One(ExpandFileName('fixtures/caixa_furo.igs'), Expected, 'IGES');
    One(ExpandFileName('fixtures/caixa_furo.brep'), Expected, 'BREP');
  end;
  One(Dir + 'cubo_bin.stl', 1000, 'STL vira solido');
  One(Dir + 'cubo.3mf', 1000, '3MF vira solido');
end;

begin
  Dir := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'test_cad_import' + PathDelim;
  ForceDirectories(Dir);
  try
    WriteFiles;
    TestMeshes;
    TestDXF;
    TestOcct;
    WriteLn(Format('test_cad_import: %d conferencias ok', [Checks]));
  except
    on E: Exception do
    begin
      WriteLn('FAIL ', E.Message);
      Halt(1);
    end;
  end;
end.
