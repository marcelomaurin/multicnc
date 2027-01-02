unit multisuite_taskpanel;
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Forms, Controls, StdCtrls, fpjson, jsonparser;
procedure ShowSuiteTaskPanel(Owner: TForm; const FileName: string);
implementation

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

procedure ShowSuiteTaskPanel(Owner: TForm; const FileName: string);
var M: TMemo; L: TStringList; J: TJSONData; O, Spec, R: TJSONObject; A: TJSONArray; I: Integer;
    FN, TaskDir, AllowedRoot: string; IsRel: Boolean;
begin
  if FileName = '' then Exit;
  M := TMemo.Create(Owner); M.Parent := Owner; M.Align := alBottom; M.Height := 135;
  M.ReadOnly := True; M.ScrollBars := ssVertical;
  M.Lines.Add('Especificacao da tarefa'); L := TStringList.Create; J := nil;
  try
    try
      L.LoadFromFile(FileName); J := GetJSON(L.Text);
      if not (J is TJSONObject) then raise Exception.Create('Contexto deve ser objeto JSON');
      O := TJSONObject(J);
      if (O.Get('format', '') <> 'MultiProject.Task') or (O.Get('schema_version', 0) <> 1) then
        raise Exception.Create('Formato de contexto nao suportado');
      TaskDir := IncludeTrailingPathDelimiter(ExtractFilePath(ExpandFileName(FileName)));
      AllowedRoot := ResolveTaskAllowedRoot(TaskDir, O.Get('project', ''));
      M.Lines.Add(O.Get('task', '') + ' - ' + O.Get('name', ''));
      M.Lines.Add(O.Get('short', '')); M.Lines.Add(O.Get('long', ''));
      Spec := O.Get('tech_spec', TJSONObject(nil));
      if Spec <> nil then
      begin
        M.Lines.Add(Spec.Get('text', '')); A := Spec.Get('items', TJSONArray(nil));
        if A <> nil then for I := 0 to A.Count-1 do
          if A.Items[I] is TJSONObject then
            M.Lines.Add(A.Objects[I].Get('key', '') + ': ' + A.Objects[I].Get('value', '') + ' ' + A.Objects[I].Get('unit', ''));
      end;
      A := O.Get('func_spec', TJSONArray(nil));
      if A <> nil then for I := 0 to A.Count-1 do
        if A.Items[I] is TJSONObject then
          M.Lines.Add('Aceite: ' + A.Objects[I].Get('text', ''));
      M.Lines.Add('Anotacoes: ' + O.Get('notes', ''));
      A := O.Get('references', TJSONArray(nil));
      if A <> nil then
        for I := 0 to A.Count-1 do
        begin
          if not (A.Items[I] is TJSONObject) then Continue;
          R := A.Objects[I]; FN := R.Get('path', '');
          if (FN <> '') and not R.Get('uri', False) then
          begin
            IsRel := (ExtractFileDrive(FN) = '') and not (FN[1] in ['/', '\']);
            if IsRel then
            begin
              FN := ExpandFileName(TaskDir + FN);
              if not IsPathUnderRoot(FN, AllowedRoot) then
                FN := R.Get('path', '') + ' [caminho fora do projeto]'
              else if not (FileExists(FN) or DirectoryExists(FN)) then
                FN := FN + ' [indisponivel]';
            end
            else if not (FileExists(FN) or DirectoryExists(FN)) then
              FN := FN + ' [indisponivel]';
          end;
          M.Lines.Add(R.Get('role', 'document') + ' ' + R.Get('source_task', '') + ': ' + FN);
        end
      else
      begin
        A := O.Get('inputs', TJSONArray(nil));
        if A <> nil then for I := 0 to A.Count-1 do
          if A.Items[I].JSONType = jtString then
            M.Lines.Add('Entrada: ' + A.Strings[I]);
      end;
    except on E: Exception do M.Lines.Add('Nao foi possivel ler a tarefa: ' + E.Message); end;
  finally J.Free; L.Free; end;
end;
end.
