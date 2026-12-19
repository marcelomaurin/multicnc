program test_multicam_task;
{ MultiCAM aberto pelo MultiProject: medidas da peca do MultiCAD, especificacao
  da tarefa e G-code gravado direto no artefato, no contrato da suite. }
{$mode objfpc}{$H+}
uses Interfaces, Classes, SysUtils, Forms, fpjson, multicam_main, multisuite_context,
  multisuite_meshbounds, multisuite_gcode_writer;
var Passed: Integer; Root: string;
procedure Check(B: Boolean; const Msg: string);
begin if not B then raise Exception.Create(Msg); Inc(Passed); end;
procedure WriteText(const FN, S: string);
var L: TStringList;
begin L := TStringList.Create; try L.Text := S; L.SaveToFile(FN); finally L.Free; end; end;
procedure WriteBinaryStl(const FN: string; SX, SY, SZ: Single);
var S: TFileStream; Hdr: array[0..79] of Byte; N: LongWord; V: array[0..11] of Single; A: Word;
  procedure Tri(X1,Y1,Z1,X2,Y2,Z2,X3,Y3,Z3: Single);
  begin
    FillChar(V, SizeOf(V), 0);
    V[3]:=X1; V[4]:=Y1; V[5]:=Z1; V[6]:=X2; V[7]:=Y2; V[8]:=Z2; V[9]:=X3; V[10]:=Y3; V[11]:=Z3;
    S.WriteBuffer(V, SizeOf(V)); A := 0; S.WriteBuffer(A, 2);
  end;
begin
  S := TFileStream.Create(FN, fmCreate);
  try
    FillChar(Hdr, SizeOf(Hdr), 0); S.WriteBuffer(Hdr, 80); N := 2; S.WriteBuffer(N, 4);
    Tri(10,5,0, 10+SX,5,0, 10+SX,5+SY,SZ);
    Tri(10,5,0, 10+SX,5+SY,SZ, 10,5+SY,SZ);
  finally S.Free; end;
end;
procedure TestBounds;
var B: TSuiteMeshBounds; Err: string;
begin
  WriteBinaryStl(Root + 'peca.stl', 80, 40, 12);
  Check(SuiteMeshBounds(Root + 'peca.stl', B, Err), 'stl binario: ' + Err);
  Check((Abs(B.MaxX - B.MinX - 80) < 1e-4) and (Abs(B.MaxY - B.MinY - 40) < 1e-4) and (Abs(B.MaxZ - B.MinZ - 12) < 1e-4), 'stl binario: medidas');
  WriteText(Root + 'peca_txt.stl', 'solid p'#10' facet normal 0 0 1'#10'  outer loop'#10 +
    '   vertex 0 0 0'#10'   vertex 25.5 0 0'#10'   vertex 25.5 10 3'#10'  endloop'#10' endfacet'#10'endsolid p');
  Check(SuiteMeshBounds(Root + 'peca_txt.stl', B, Err) and (Abs(B.MaxX - 25.5) < 1e-6) and (Abs(B.MaxZ - 3) < 1e-6), 'stl texto: ' + Err);
  WriteText(Root + 'peca.obj', 'v 0 0 0'#10'v 7 0 0'#10'v 7 9 2'#10'f 1 2 3');
  Check(SuiteMeshBounds(Root + 'peca.obj', B, Err) and (Abs(B.MaxY - 9) < 1e-6), 'obj: ' + Err);
  Check(not SuiteMeshBounds(Root + 'nada.stl', B, Err) and (Err <> ''), 'arquivo ausente avisa');
end;
procedure TestTask;
var F: TMultiCAMForm; C: TSuiteContext; Task: TJSONObject; Items, Refs: TJSONArray;
  L, Errors: TStringList; H: TSuiteGCodeHeader; B: TSuiteBounds; Target: string;
begin
  Target := Root + 'fabricacao' + PathDelim + 'T-9_Usinar.mrouter';
  Task := TJSONObject.Create(['format', 'MultiProject.Task', 'schema_version', 1, 'task', 'T-9',
    'name', 'Usinar tampa', 'short', 'Tampa de MDF']);
  try
    Items := TJSONArray.Create;
    Items.Add(TJSONObject.Create(['key', 'espessura', 'value', '6', 'unit', 'mm']));
    Items.Add(TJSONObject.Create(['key', 'diametro_ferramenta', 'value', '6.35', 'unit', 'mm']));
    Items.Add(TJSONObject.Create(['key', 'avanco', 'value', '900', 'unit', 'mm/min']));
    Items.Add(TJSONObject.Create(['key', 'mergulho', 'value', '300', 'unit', 'mm/min']));
    Items.Add(TJSONObject.Create(['key', 'rpm', 'value', '18000', 'unit', '']));
    Task.Add('tech_spec', TJSONObject.Create(['items', Items, 'text', '']));
    Refs := TJSONArray.Create;
    Refs.Add(TJSONObject.Create(['path', 'peca.stl', 'source_task', 'T-1', 'role', 'input', 'uri', False]));
    Task.Add('references', Refs);
    WriteText(Root + 'tarefa.task.json', Task.FormatJSON);
  finally Task.Free; end;
  C := Default(TSuiteContext); C.NewFileName := Target; C.TaskFile := Root + 'tarefa.task.json';
  F := TMultiCAMForm.Create(nil);
  F.ApplyTask(C);
  Check(F.TaskTarget = ChangeFileExt(Target, '.gcode'), 'destino vira .gcode: ' + F.TaskTarget);
  try
    F.BuildClick(nil);
    F.ExportClick(nil);
    Check(FileExists(F.TaskTarget), 'gcode gravado no artefato da tarefa');
    L := TStringList.Create; Errors := TStringList.Create;
    try
      L.LoadFromFile(F.TaskTarget);
      Check(SuiteParseHeader(L, H, B), 'cabecalho MS presente');
      Check((H.Machine = 'router') and (H.Origin = 'MultiCAM'), 'maquina router: ' + H.Machine);
      Check((Abs(H.StockW - 80) < 1e-3) and (Abs(H.StockH - 40) < 1e-3), 'material com medidas da peca');
      Check(Abs(H.StockT - 6) < 1e-3, 'espessura da especificacao: ' + FloatToStr(H.StockT));
      Check(Pos('D=6.35', L.Text) > 0, 'diametro da especificacao');
      Check(SuiteCheckGCode(L, Errors), 'contrato do G-code: ' + Errors.Text);
      Check(Pos('M3 S18000', L.Text) > 0, 'rotacao da especificacao');
    finally L.Free; Errors.Free; end;
  finally F.Free; end;
end;
begin
  Root := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'multicam_task_test' + PathDelim;
  ForceDirectories(Root);
  Application.Initialize;
  try
    TestBounds; TestTask;
    Writeln('PASS: ', Passed, ' MultiCAM task checks');
  except on E: Exception do begin Writeln('FAIL: ', E.Message); Halt(1); end; end;
end.
