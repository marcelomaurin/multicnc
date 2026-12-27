unit multiproject_docstore;
{$mode objfpc}{$H+}
interface
uses multiproject_document, multiproject_lang;
{ Documents are managed by the original CHATGPT component. The plan stores
  relative references; editable CAD/CNC artifacts remain in their own files. }
function PJStoreTaskDocument(P: TPJProject; T: TPJTask; const ProjectFile, SourceFile: string): string;
{ o mesmo, num subgrupo que nao e tarefa; devolve o caminho da copia }
function PJStoreDocument(P: TPJProject; const ASub, ProjectFile, SourceFile: string): string;
function PJOrganizeTaskDocuments(P: TPJProject; T: TPJTask; const ProjectFile: string; out Pending: Integer): Integer;
implementation
uses Classes, SysUtils, fpjson, sha1, ai_docfilesmanager;

function GroupName(P: TPJProject): string;
var G: TGUID; S, Prefix: string; I: Integer;
begin
  Result := '';
  if P.Raw <> nil then Result := P.Raw.Get('document_group', '');
  if Result <> '' then Exit;
  if CreateGUID(G) <> 0 then raise Exception.Create(PJT('Não foi possível identificar o grupo do projeto'));
  S := GUIDToString(G); S := Copy(S, 2, Length(S)-2);
  Prefix := 'PROJETO';
  if Trim(P.Name) <> '' then
  begin
    Prefix := Copy(UpperCase(P.Name), 1, 40);
    for I := 1 to Length(Prefix) do
      if not (Prefix[I] in ['A'..'Z','0'..'9','-','_']) then Prefix[I] := '_';
  end;
  Result := Prefix + '-' + S;
  P.BeginChange('Identificar grupo de documentos');
  try
    if P.Raw = nil then P.Raw := TJSONObject.Create;
    P.Raw.Strings['document_group'] := Result;
  finally P.EndChange; end;
end;

function PJStoreTaskDocument(P: TPJProject; T: TPJTask; const ProjectFile, SourceFile: string): string;
begin
  if T = nil then raise Exception.Create(PJT('Projeto, tarefa e documento existente são obrigatórios'));
  Result := PJStoreDocument(P, T.Id, ProjectFile, SourceFile);
end;

function PJStoreDocument(P: TPJProject; const ASub, ProjectFile, SourceFile: string): string;
var M: TAI_DOCFILESMANAGER; Group, Root, Name, OldName, Found, Hash: string;
    N: Integer;
begin
  if (P = nil) or (ASub = '') or (ProjectFile = '') or not FileExists(SourceFile) then
    raise Exception.Create(PJT('Projeto, tarefa e documento existente são obrigatórios'));
  Root := ExtractFilePath(ExpandFileName(ProjectFile));
  Group := GroupName(P);
  M := TAI_DOCFILESMANAGER.Create(nil);
  try
    M.StoragePath := Root + 'documentos';
    M.AutoCreateDirs := True; M.AllowOverwrite := False; M.MaxGroupNameLength := 120;
    if not M.Initialize then raise Exception.Create(M.LastError);
    if not M.GrupoExists(Group) then
      if M.AddGrupo(Group) < 0 then raise Exception.Create(M.LastError);
    if not M.SubGrupoExists(Group, ASub) then
      if M.AddSubGrupo(Group, ASub) < 0 then raise Exception.Create(M.LastError);
    Name := ExtractFileName(SourceFile);
    OldName := Name; N := 1;
    Hash := SHA1Print(SHA1File(SourceFile));
    repeat
      Found := M.GetFullDocument(Group, ASub, Name);
      if Found = '' then Break;
      if SHA1Print(SHA1File(Found)) = Hash then Exit(Found);
      Inc(N);
      Name := ChangeFileExt(OldName, '') + '-' + IntToStr(N) + ExtractFileExt(OldName);
    until False;
    if not M.UploadSubGrupo(Group, ASub, SourceFile, Name) then raise Exception.Create(M.LastError);
    Result := M.GetFullDocument(Group, ASub, Name);
    if Result = '' then raise Exception.Create(M.LastError);
    if SHA1Print(SHA1File(Result)) <> Hash then raise Exception.Create(PJT('Falha de integridade na cópia do documento'));
  finally M.Free; end;
end;

function PJOrganizeTaskDocuments(P: TPJProject; T: TPJTask; const ProjectFile: string; out Pending: Integer): Integer;
var A: TJSONArray; I: Integer; OldPath, FN, NewPath, Base: string; O: TJSONObject;
begin
  Result := 0; Pending := 0;
  if (T = nil) or (T.Raw = nil) or (ProjectFile = '') then Exit;
  A := T.Raw.Get('attachments', TJSONArray(nil));
  if A = nil then Exit;
  Base := ExtractFilePath(ExpandFileName(ProjectFile));
  for I := 0 to A.Count-1 do
  begin
    OldPath := ''; O := nil;
    if A.Items[I].JSONType = jtString then OldPath := A.Strings[I]
    else if A.Items[I] is TJSONObject then
    begin O := A.Objects[I]; OldPath := O.Get('path', ''); end;
    if OldPath = '' then Continue;
    if (Pos('https://', LowerCase(OldPath)) = 1) or (Pos('http://', LowerCase(OldPath)) = 1) then Continue;
    FN := OldPath;
    if (ExtractFileDrive(FN) = '') and not (FN[1] in ['/', '\']) then FN := Base + FN;
    if not FileExists(FN) then begin Inc(Pending); Continue; end;
    NewPath := ExtractRelativePath(Base, PJStoreTaskDocument(P, T, ProjectFile, FN));
    if NewPath <> OldPath then
    begin
      P.BeginChange('Organizar documento da tarefa');
      try
        if O = nil then A.Strings[I] := NewPath
        else O.Strings['path'] := NewPath;
      finally P.EndChange; end;
      Inc(Result);
    end;
  end;
end;
end.
