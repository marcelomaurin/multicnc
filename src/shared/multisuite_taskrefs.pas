unit multisuite_taskrefs;
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils;
{ Read only local, existing, explicitly related inputs. Never download URLs.
  AExtensions contains lower-case extensions (e.g. '.stl'); ':gerber' matches
  a directory explicitly handed over as a Gerber/Excellon bundle. }
procedure SuiteTaskInputs(const TaskFile: string; const AExtensions: array of string;
  Dest: TStrings; IncludeDocuments: Boolean = False);
implementation
uses fpjson, jsonparser;

function IsPathUnderRoot(const Candidate, RootDir: string): Boolean;
var C, R: string;
begin
  C := ExcludeTrailingPathDelimiter(ExpandFileName(Candidate));
  R := IncludeTrailingPathDelimiter(ExpandFileName(RootDir));
  {$IFDEF WINDOWS}
  Result := SameText(C, ExcludeTrailingPathDelimiter(R)) or SameText(Copy(C, 1, Length(R)), R);
  {$ELSE}
  Result := (C = ExcludeTrailingPathDelimiter(R)) or (Copy(C, 1, Length(R)) = R);
  {$ENDIF}
end;

function ResolveTaskAllowedRoot(const TaskDir, ProjectRel: string): string;
var Norm, Cand, Dir, Parent: string; Parts: TStringArray; I, UpCount: Integer;
begin
  Result := IncludeTrailingPathDelimiter(ExpandFileName(TaskDir));
  if (Trim(ProjectRel) = '') or (ExtractFileDrive(ProjectRel) <> '') or (ProjectRel[1] in ['/', '\']) then Exit;
  Norm := StringReplace(ProjectRel, '\', '/', [rfReplaceAll]);
  Parts := Norm.Split(['/']);
  if Length(Parts) = 0 then Exit;
  UpCount := 0;
  for I := 0 to High(Parts) - 1 do
  begin
    if Parts[I] = '..' then Inc(UpCount)
    else if (Parts[I] = '.') or (Parts[I] = '') then Continue
    else Exit;
  end;
  if (UpCount > 4) or not SameText(ExtractFileExt(Parts[High(Parts)]), '.mproj') then Exit;
  Cand := ExpandFileName(Result + ProjectRel);
  Dir := ExcludeTrailingPathDelimiter(ExtractFilePath(Cand));
  Parent := ExtractFileDir(Dir);
  if (Dir = '') or (Parent = Dir) then Exit; { nunca raiz do sistema de arquivos }
  if IsPathUnderRoot(Result, Dir) then Result := IncludeTrailingPathDelimiter(Dir);
end;

procedure SuiteTaskInputs(const TaskFile: string; const AExtensions: array of string;
  Dest: TStrings; IncludeDocuments: Boolean);
var L: TStringList; J,D: TJSONData; O,R: TJSONObject; A: TJSONArray; I: Integer;
    Role, TaskDir, AllowedRoot: string;
  procedure AddLocal(const Value: string);
  var FN, Ext: string; K: Integer; Match, IsRel: Boolean;
  begin
    if Trim(Value)='' then Exit;
    if (Pos('://',Value)>0) then Exit;
    FN:=Value;
    IsRel:=(ExtractFileDrive(FN)='') and not (FN[1] in ['/','\']);
    if IsRel then
      FN:=TaskDir+FN;
    FN:=ExpandFileName(FN);
    { Rejeita travessia relativa (..) que escape da raiz da tarefa/projeto. }
    if IsRel and not IsPathUnderRoot(FN, AllowedRoot) then Exit;
    Ext:=LowerCase(ExtractFileExt(FN)); Match:=False;
    for K:=Low(AExtensions) to High(AExtensions) do
      if SameText(AExtensions[K],':gerber') then
      begin
        if DirectoryExists(FN) and
          (Copy(LowerCase(ExcludeTrailingPathDelimiter(FN)),Length(ExcludeTrailingPathDelimiter(FN))-6,7)='_gerber') then Match:=True;
      end
      else if (Ext=LowerCase(AExtensions[K])) and FileExists(FN) then Match:=True;
    if Match and (Dest.IndexOf(FN)<0) then Dest.Add(FN);
  end;
begin
  Dest.Clear;
  if TaskFile='' then Exit;
  TaskDir:=IncludeTrailingPathDelimiter(ExtractFilePath(ExpandFileName(TaskFile)));
  L:=TStringList.Create; J:=nil;
  try
    L.LoadFromFile(TaskFile); J:=GetJSON(L.Text);
    if not (J is TJSONObject) then raise Exception.Create('Contexto de tarefa invalido');
    O:=TJSONObject(J);
    if (O.Get('format','')<>'MultiProject.Task') or (O.Get('schema_version',0)<>1) then
      raise Exception.Create('Versao de contexto de tarefa nao suportada');
    AllowedRoot:=ResolveTaskAllowedRoot(TaskDir, O.Get('project',''));
    D:=O.Find('references');
    if D is TJSONArray then
    begin
      A:=TJSONArray(D);
      for I:=0 to A.Count-1 do
      begin
        if not (A.Items[I] is TJSONObject) then Continue;
        R:=A.Objects[I]; Role:=R.Get('role','');
        if R.Get('uri',False) then Continue;
        if (Role='input') or (IncludeDocuments and (Role='document')) then AddLocal(R.Get('path',''));
      end;
    end
    else
    begin
      D:=O.Find('inputs');
      if D is TJSONArray then
      begin
        A:=TJSONArray(D);
        for I:=0 to A.Count-1 do
          if A.Items[I].JSONType=jtString then AddLocal(A.Strings[I]);
      end;
    end;
  finally J.Free; L.Free; end;
end;
end.
