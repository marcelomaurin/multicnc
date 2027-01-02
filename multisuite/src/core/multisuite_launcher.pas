unit multisuite_launcher;
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Process, multisuite_types, multisuite_paths;
type TSuiteLauncher = class
public
  class function Launch(const Tool: TSuiteToolInfo; const SuiteRoot, ProjectRoot: string; out Err: string): Boolean; static;
  class function LaunchNew(const Tool: TSuiteToolInfo; const SuiteRoot, ProjectRoot, ArtifactFile, TaskFile: string; out Err: string): Boolean; static;
  class function BuildArguments(const ProjectRoot, ArtifactFile, TaskFile: string; IsNew: Boolean): TStringList; static;
  class function LaunchArtifact(const Tool: TSuiteToolInfo; const SuiteRoot, ProjectRoot, ArtifactFile: string; out Err: string; const TaskFile: string = ''): Boolean; static;
end;
implementation
uses {$IFDEF UNIX}BaseUnix,{$ENDIF} multisuite_limits;

{$IFDEF UNIX}
var
  GLaunchedPids: array of TPid = nil;

procedure ReapLaunchedChildren;
var I, W: Integer; Status: cInt; R: TPid;
begin
  W := 0;
  for I := 0 to High(GLaunchedPids) do
  begin
    R := fpWaitPid(GLaunchedPids[I], @Status, WNOHANG);
    if R = 0 then
    begin
      GLaunchedPids[W] := GLaunchedPids[I];
      Inc(W);
    end;
  end;
  SetLength(GLaunchedPids, W);
end;

procedure TrackLaunchedPid(Pid: TPid);
var N: Integer;
begin
  if Pid <= 0 then Exit;
  ReapLaunchedChildren;
  N := Length(GLaunchedPids);
  SetLength(GLaunchedPids, N + 1);
  GLaunchedPids[N] := Pid;
end;
{$ENDIF}

function ExactFileSize(const FileName: string): Int64;
var FS: TFileStream;
begin
  Result := -1;
  if not FileExists(FileName) then Exit;
  try
    FS := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
    try Result := FS.Size; finally FS.Free; end;
  except
    Result := -1;
  end;
end;

{ o MultiCNC recusa G-code acima do limite: avisar aqui, antes de abri-lo.
  Pacote de resina (.zip) nao passa por esse limite. }
function TooBigForMultiCNC(const Tool: TSuiteToolInfo; const FileName: string; out Err: string): Boolean;
var Size: Int64;
begin
  Result := False;
  if (Tool.Id <> stiMultiCNC) or SameText(ExtractFileExt(FileName), '.zip') then Exit;
  Size := ExactFileSize(FileName);
  Result := Size > MULTICNC_MAX_PROGRAM_BYTES;
  if Result then
    Err := Format('O G-code tem %d MB e o MultiCNC aceita ate %d MB. O arquivo ficou salvo em: %s',
      [Size div (1024 * 1024), MULTICNC_MAX_PROGRAM_BYTES div (1024 * 1024), FileName]);
end;
class function TSuiteLauncher.BuildArguments(const ProjectRoot, ArtifactFile, TaskFile: string; IsNew: Boolean): TStringList;
begin
  Result := TStringList.Create;
  if ProjectRoot <> '' then begin Result.Add('--project'); Result.Add(ProjectRoot); end;
  if ArtifactFile <> '' then
  begin
    if IsNew then Result.Add('--new') else Result.Add('--file');
    Result.Add(ArtifactFile);
  end;
  if TaskFile <> '' then begin Result.Add('--task'); Result.Add(TaskFile); end;
end;
{ so estas ferramentas importam uma pasta de fabricacao (Gerber + Excellon) }
function AcceptsFolder(const Tool: TSuiteToolInfo): Boolean;
begin Result := Tool.Id in [stiLaserPCB, stiRouterPCB]; end;
function RunTool(const Tool: TSuiteToolInfo; const SuiteRoot, ProjectRoot, ArtifactFile, TaskFile: string; IsNew: Boolean; out Err: string): Boolean;
var P: TProcess; Exe, AF: string; Args: TStringList;
begin
  Result := False; Err := '';
  {$IFDEF UNIX}ReapLaunchedChildren;{$ENDIF}
  Exe := ToolExecutable(Tool, SuiteRoot, ExtractFilePath(ParamStr(0)));
  if not FileExists(Exe) then begin Err := 'Executavel nao encontrado: ' + Exe; Exit; end;
  AF := ArtifactFile;
  if AF <> '' then begin
    if (ProjectRoot <> '') and (ExtractFileDrive(AF) = '') and not (AF[1] in ['/', '\']) then
      AF := ExpandFileName(IncludeTrailingPathDelimiter(ProjectRoot) + AF);
    if not IsNew and DirectoryExists(AF) then begin
      if not AcceptsFolder(Tool) then begin Err := 'Esta ferramenta abre um arquivo, nao uma pasta: ' + AF; Exit; end;
      { barra no fim escaparia as aspas da linha de comando }
      AF := ExcludeTrailingPathDelimiter(AF);
    end
    else if not IsNew and not FileExists(AF) then begin Err := 'Arquivo nao encontrado: ' + AF; Exit; end;
    if IsNew and FileExists(AF) then begin Err := 'Arquivo ja existe: ' + AF; Exit; end;
    if not IsNew and TooBigForMultiCNC(Tool, AF, Err) then Exit;
  end;
  P := TProcess.Create(nil);
  try
    try
      P.Executable := Exe;
      { MNote2 distribui temas, DLLs e outros recursos ao lado do editor. }
      if Tool.ID = stiMNote2 then
        P.CurrentDirectory := ExtractFileDir(ExpandFileName(Exe));
      Args := TSuiteLauncher.BuildArguments(ProjectRoot, AF, TaskFile, IsNew);
      try P.Parameters.Assign(Args); finally Args.Free; end;
      P.Options := []; P.Execute;
      {$IFDEF UNIX}TrackLaunchedPid(P.ProcessID);{$ENDIF}
      Result := True;
    except on E: Exception do Err := E.Message; end;
  finally P.Free; end;
end;
class function TSuiteLauncher.LaunchNew(const Tool: TSuiteToolInfo; const SuiteRoot, ProjectRoot, ArtifactFile, TaskFile: string; out Err: string): Boolean;
begin
  if (ArtifactFile = '') or (TaskFile = '') or not FileExists(TaskFile) then
  begin Err := 'Informe o artefato novo e o contexto da tarefa existente'; Exit(False); end;
  Result := RunTool(Tool, SuiteRoot, ProjectRoot, ArtifactFile, TaskFile, True, Err);
end;
class function TSuiteLauncher.Launch(const Tool: TSuiteToolInfo; const SuiteRoot, ProjectRoot: string; out Err: string): Boolean;
begin Result := RunTool(Tool, SuiteRoot, ProjectRoot, '', '', False, Err); end;
class function TSuiteLauncher.LaunchArtifact(const Tool: TSuiteToolInfo; const SuiteRoot, ProjectRoot, ArtifactFile: string; out Err: string; const TaskFile: string): Boolean;
begin Result := RunTool(Tool, SuiteRoot, ProjectRoot, ArtifactFile, TaskFile, False, Err); end;
{$IFDEF UNIX}
finalization
  ReapLaunchedChildren;
{$ENDIF}
end.
