unit multiproject_taskctx;
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, fpjson, multiproject_document, multiproject_lang;
function PJTaskContext(P: TPJProject; T: TPJTask; const ProjectFile, ArtifactFile: string): TJSONObject;
procedure PJWriteTaskContext(P: TPJProject; T: TPJTask; const ProjectFile, ArtifactFile: string);
procedure PJAddTaskDocument(P: TPJProject; T: TPJTask; const ProjectFile, DocumentFile: string);
implementation
uses multiproject_artifacts, multiproject_types, multiproject_kinds, jsonparser, aitasksheet, multiproject_sheet;
procedure PJAddTaskDocument(P: TPJProject; T: TPJTask; const ProjectFile, DocumentFile: string);
var A: TJSONArray; I: Integer; S: string; J: TJSONData;
begin
  if (Trim(ProjectFile) = '') or not FileExists(DocumentFile) then
    raise Exception.Create(PJT('Salve o projeto e selecione um documento existente'));
  S := ExtractRelativePath(ExtractFilePath(ExpandFileName(ProjectFile)), ExpandFileName(DocumentFile));
  if T.Raw <> nil then
  begin
    J := T.Raw.Find('attachments');
    if (J <> nil) and not (J is TJSONArray) then raise Exception.Create(PJT('Lista de anexos inválida'));
    A := TJSONArray(J);
    if A <> nil then for I := 0 to A.Count-1 do
      if (A.Items[I].JSONType = jtString) and SameText(A.Strings[I], S) then Exit;
  end;
  P.BeginChange('Vincular documento a tarefa');
  try
    if T.Raw = nil then T.Raw := TJSONObject.Create;
    A := T.Raw.Get('attachments', TJSONArray(nil));
    if A = nil then begin A := TJSONArray.Create; T.Raw.Add('attachments', A); end;
    A.Add(S);
  finally P.EndChange; end;
end;

{ MA09: a ficha inteira e o que e o produto, junto dos campos de sempre. As
  ferramentas que leem a versao 1 ignoram estes dois campos }
procedure AddSheet(P: TPJProject; T: TPJTask; O: TJSONObject);
const STATES: array[TPJSheetState] of string = ('none', 'missing', 'unread', 'ready', 'released', 'outdated');
var A: TJSONArray; S: TJSONObject; I: Integer; X: TAISheetItem; Cited: Boolean;
begin
  if T.Sheet.WrittenAt = 0 then Exit;
  A := TJSONArray.Create;
  O.Add('product', TJSONObject.Create(['name', P.Name, 'short', P.ObjectiveShort, 'long', P.ObjectiveLong, 'requirements', A]));
  { so os requisitos que ela cita: o executor confere o resultado com eles }
  for I := 0 to P.Survey.RequirementCount - 1 do
  begin
    Cited := False;
    for X in T.Sheet.Parts[aspRequirements].Items do Cited := Cited or (X.Ref = P.Survey.Requirements[I].Id);
    if Cited and P.Survey.InForce(I) then
      A.Add(TJSONObject.Create(['id', P.Survey.Requirements[I].Id, 'text', P.Survey.Requirements[I].Text, 'check', P.Survey.Requirements[I].Check]));
  end;
  S := TJSONObject.Create(['state', STATES[PJSheetState(P, T)], 'sha256', PJSheetPrint(T), 'written_by', T.Sheet.WrittenBy, 'read_by', T.Sheet.ReadBy]);
  O.Add('sheet', S);
  if PJSheetState(P, T) = shReleased then S.Add('released_by', T.Sheet.ReleasedBy);
  S.Add('parts', AISheetPartsToJSON(PJSheetParts(T)));
end;

function PJTaskContext(P: TPJProject; T: TPJTask; const ProjectFile, ArtifactFile: string): TJSONObject;
var A, Inputs, Criteria, Refs, Outputs: TJSONArray; Spec, O: TJSONObject; I: Integer; Pred: TPJTask; Base, ProjectBase: string;
  procedure AddReference(const Value, SourceId, Role, Hash: string);
  var FN, Relative: string; R: TJSONObject;
  begin
    if Trim(Value) = '' then Exit;
    if (Pos('https://', LowerCase(Value)) = 1) or (Pos('http://', LowerCase(Value)) = 1) then
      R := TJSONObject.Create(['path', Value, 'source_task', SourceId, 'role', Role, 'uri', True])
    else
    begin
      FN := Value;
      if (ExtractFileDrive(FN) = '') and not (FN[1] in ['/', '\']) then FN := ProjectBase + FN;
      FN := ExpandFileName(FN); Relative := ExtractRelativePath(Base, FN);
      R := TJSONObject.Create(['path', Relative, 'source_task', SourceId, 'role', Role,
        'uri', False, 'available', FileExists(FN) or DirectoryExists(FN)]);
    end;
    if Hash <> '' then R.Add('hash', Hash);
    Refs.Add(R);
  end;
  procedure AddPartExports(Pred: TPJTask);
  var FN, Ext: string; K: Integer;
  const Exts: array[0..3] of string = ('.stl', '.obj', '.step', '.3mf');
  begin
    { malha exportada do MultiCAD ao lado do .mcad: a fabricacao le as medidas }
    FN := PJArtifactFile(Pred, ProjectFile);
    if not SameText(ExtractFileExt(FN), '.mcad') then Exit;
    for K := Low(Exts) to High(Exts) do
    begin
      Ext := Exts[K];
      if FileExists(ChangeFileExt(FN, Ext)) then AddReference(ChangeFileExt(FN, Ext), Pred.Id, 'input', '');
    end;
  end;
  procedure AddPCBExports(Pred: TPJTask);
  var FN, Folder, PCBName: string; L: TStringList; J: TJSONData; K: Integer;
  begin
    FN:=PJArtifactFile(Pred,ProjectFile);
    if not SameText(ExtractFileExt(FN),'.mpcb') or not FileExists(FN) then Exit;
    L:=TStringList.Create; J:=nil;
    try
      try
        L.LoadFromFile(FN); J:=GetJSON(L.Text);
        if not (J is TJSONObject) then Exit;
        PCBName:=Trim(TJSONObject(J).Get('name',''));
        for K:=1 to Length(PCBName) do
          if not (PCBName[K] in ['A'..'Z','a'..'z','0'..'9','-','_']) then PCBName[K]:='_';
        if PCBName='' then PCBName:='placa';
        Folder:=ExtractFilePath(FN)+PCBName+'_gerber';
        if DirectoryExists(Folder) then AddReference(Folder,Pred.Id,'input','');
      except on E: Exception do begin end; end;
    finally J.Free; L.Free; end;
  end;
  procedure AddDocuments(Raw: TJSONObject; const SourceId: string);
  var D: TJSONArray; N: Integer; Value: string;
  begin
    if Raw = nil then Exit;
    D := Raw.Get('attachments', TJSONArray(nil));
    if D = nil then Exit;
    for N := 0 to D.Count-1 do
    begin
      Value := '';
      if D.Items[N].JSONType = jtString then Value := D.Strings[N]
      else if D.Items[N] is TJSONObject then
        Value := D.Objects[N].Get('path', D.Objects[N].Get('url', ''));
      AddReference(Value, SourceId, 'document', '');
    end;
  end;
begin
  Base := ExtractFilePath(ExpandFileName(ArtifactFile));
  ProjectBase := ExtractFilePath(ExpandFileName(ProjectFile));
  Result := TJSONObject.Create;
  Refs := TJSONArray.Create; Result.Add('references', Refs);
  Result.Add('notes', T.Notes);
  Result.Add('target', ExtractRelativePath(Base, ExpandFileName(ArtifactFile)));
  Result.Add('tool', PJKindInfo(T.Kind).ToolName);
  Outputs:=TJSONArray.Create;
  Outputs.Add(TJSONObject.Create(['role','primary','path',ExtractRelativePath(Base,ExpandFileName(ArtifactFile))]));
  if PJKindInfo(T.Kind).Fabrication and not PJIsGCode(ArtifactFile) then
    Outputs.Add(TJSONObject.Create(['role','gcode','path',ExtractRelativePath(Base,ChangeFileExt(ExpandFileName(ArtifactFile),'.gcode'))]));
  Result.Add('expected_outputs',Outputs);
  AddDocuments(P.Raw, '');
  AddDocuments(T.Raw, T.Id);
  Result.Add('format', 'MultiProject.Task'); Result.Add('schema_version', 1);
  Result.Add('project', ExtractRelativePath(Base, ExpandFileName(ProjectFile)));
  Result.Add('task', T.Id); Result.Add('name', T.Name);
  Result.Add('short', T.ShortDesc); Result.Add('long', T.LongDesc);
  Spec := TJSONObject.Create; A := TJSONArray.Create;
  for I := 0 to High(T.TechItems) do
    A.Add(TJSONObject.Create(['key', T.TechItems[I].Key, 'value', T.TechItems[I].Value, 'unit', T.TechItems[I].UnitName]));
  Spec.Add('items', A); Spec.Add('text', T.TechText); Result.Add('tech_spec', Spec);
  Criteria := TJSONArray.Create;
  for I := 0 to High(T.FuncSpec) do
  begin
    O := TJSONObject.Create(['id', T.FuncSpec[I].Id, 'text', T.FuncSpec[I].Text,
      'state', CriterionStateName(T.FuncSpec[I].State), 'evidence', T.FuncSpec[I].Evidence]);
    Criteria.Add(O);
  end;
  Result.Add('func_spec', Criteria); Inputs := TJSONArray.Create;
  for I := 0 to P.LinkCount-1 do
    if P.Links[I].Artifact and (P.Links[I].ToId = T.Id) then
    begin
      Pred := P.FindTask(P.Links[I].FromId);
      if Pred <> nil then
      begin
        if Pred.Artifact.Path <> '' then
        begin
          Inputs.Add(ExtractRelativePath(Base, PJArtifactFile(Pred, ProjectFile)));
          AddReference(Pred.Artifact.Path, Pred.Id, 'input', Pred.Artifact.Hash);
          if (T.Kind=tkPCBFab) and (Pred.Kind=tkElectronics) then AddPCBExports(Pred);
          if Pred.Kind=tkPart then AddPartExports(Pred);
        end;
        AddDocuments(Pred.Raw, Pred.Id);
      end;
    end;
  Result.Add('inputs', Inputs);
  AddSheet(P, T, Result);
end;
procedure PJWriteTaskContext(P: TPJProject; T: TPJTask; const ProjectFile, ArtifactFile: string);
var O: TJSONObject; L: TStringList;
begin
  O := PJTaskContext(P, T, ProjectFile, ArtifactFile); L := TStringList.Create;
  try L.Text := O.FormatJSON([], 2); L.SaveToFile(ArtifactFile + '.task.json');
  finally L.Free; O.Free; end;
end;
end.
