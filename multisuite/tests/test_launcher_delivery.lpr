program test_launcher_delivery;
{$mode objfpc}{$H+}
uses Classes, SysUtils, {$IFDEF UNIX}BaseUnix,{$ENDIF}
  multisuite_types, multisuite_registry, multisuite_paths, multisuite_limits, multisuite_launcher;
var Big: TFileStream; R: TSuiteRegistry; T: TSuiteToolInfo; S: TStringList; Base, Repo, Installed, Project,
  Exe, Artifact, ErrorText, PcbExe: string; PcbTool: TSuiteToolID; Start: QWord; I: Integer;
procedure Check(OK: Boolean; const Msg: string);
begin if not OK then raise Exception.Create(Msg); end;
procedure CopySelf(const Target: string);
var Input, Output: TFileStream;
begin
  ForceDirectories(ExtractFileDir(Target));
  Input := TFileStream.Create(ParamStr(0), fmOpenRead or fmShareDenyNone);
  try
    Output := TFileStream.Create(Target, fmCreate);
    try Output.CopyFrom(Input, 0); finally Output.Free; end;
  finally Input.Free; end;
  {$IFDEF UNIX}fpchmod(Target, &755);{$ENDIF}
end;
begin
  if (ParamCount > 0) and (ParamStr(1) = '--project') then begin
    S := TStringList.Create;
    try
      for I := 1 to ParamCount do S.Add(ParamStr(I));
      S.SaveToFile(IncludeTrailingPathDelimiter(ParamStr(2)) + 'args.tmp');
      RenameFile(IncludeTrailingPathDelimiter(ParamStr(2)) + 'args.tmp',
        IncludeTrailingPathDelimiter(ParamStr(2)) + 'args.txt');
    finally S.Free; end;
    Halt(0);
  end;
  Base := GetTempFileName(GetTempDir, 'msu'); DeleteFile(Base); ForceDirectories(Base);
  Repo := Base + '/repo'; Installed := Base + '/installed'; Project := Base + '/projeto com espacos';
  ForceDirectories(Repo + '/multisuite/src/core'); ForceDirectories(Installed); ForceDirectories(Project);
  S := TStringList.Create; R := TSuiteRegistry.Create;
  try
    S.Text := 'root marker'; S.SaveToFile(Repo + '/multisuite/src/core/multisuite_registry.pas');
    T := R.Tool(R.Find(stiMultiCNC)); Exe := Repo + '/src/app/multicnc';
    {$IFDEF WINDOWS}Exe := Exe + '.exe';{$ENDIF}
    CopySelf(Exe);
    Check(ExpandFileName(ToolExecutable(T, Repo, Installed)) = ExpandFileName(Exe), 'development executable uses project directory');
    Check(SuiteRootForExecutable(Exe) = ExpandFileName(Repo), 'development root is detected by source marker');
    CopySelf(Installed + '/multicnc' + ExtractFileExt(Exe));
    Check(ExpandFileName(ToolExecutable(T, Repo, Installed)) = ExpandFileName(Installed + '/multicnc' + ExtractFileExt(Exe)), 'installed binary has priority');
    T := R.Tool(R.Find(stiMNote2));
    CopySelf(Repo + '/mnote2/src/MNote2' + ExtractFileExt(Exe));
    Check(ExpandFileName(ToolExecutable(T, Repo, Installed)) =
      ExpandFileName(Repo + '/mnote2/src/MNote2' + ExtractFileExt(Exe)), 'MNote2 dependency path');
    CopySelf(Installed + '/MNote2' + ExtractFileExt(Exe));
    Check(ExpandFileName(ToolExecutable(T, Repo, Installed)) =
      ExpandFileName(Installed + '/MNote2' + ExtractFileExt(Exe)), 'installed MNote2 takes priority');
    DeleteFile(Installed + '/MNote2' + ExtractFileExt(Exe));
    S.Text := 'begin end.'; S.SaveToFile(Project + '/codigo com espacos.pas');
    Check(TSuiteLauncher.LaunchArtifact(T, Repo, Project, 'codigo com espacos.pas', ErrorText), 'MNote2 receives source file: ' + ErrorText);
    Start := GetTickCount64;
    while not FileExists(Project + '/args.txt') and (GetTickCount64 - Start < 5000) do Sleep(10);
    Check(FileExists(Project + '/args.txt'), 'MNote2 child receives programming file');
    S.LoadFromFile(Project + '/args.txt');
    Check((S.Count = 4) and (S[2] = '--file') and
      (S[3] = ExpandFileName(Project + '/codigo com espacos.pas')), 'source path survives launch');
    Sleep(200); DeleteFile(Project + '/args.txt'); DeleteFile(Project + '/codigo com espacos.pas');
    DeleteFile(Repo + '/mnote2/src/MNote2' + ExtractFileExt(Exe));
    RemoveDir(Repo + '/mnote2/src'); RemoveDir(Repo + '/mnote2');
    T := R.Tool(R.Find(stiMultiCNC));
    Artifact := Project + '/arquivo com espacos.nc'; S.Text := 'G0 X10'; S.SaveToFile(Artifact);
    Check(TSuiteLauncher.LaunchArtifact(T, Repo, Project, 'arquivo com espacos.nc', ErrorText), 'launcher accepts real artifact: ' + ErrorText);
    Start := GetTickCount64;
    while not FileExists(Project + '/args.txt') and (GetTickCount64 - Start < 5000) do Sleep(10);
    Check(FileExists(Project + '/args.txt'), 'child receives context');
    S.LoadFromFile(Project + '/args.txt');
    Check((S.Count = 4) and (S[0] = '--project') and (S[1] = Project) and
      (S[2] = '--file') and (S[3] = ExpandFileName(Artifact)), 'spaces and absolute file context survive launch');
    Check(not TSuiteLauncher.LaunchArtifact(T, Repo, Project, 'missing.nc', ErrorText), 'missing artifact is rejected');
    Check(Pos('Arquivo nao encontrado', ErrorText) > 0, 'specific missing-file feedback');
    { G-code grande demais: avisa antes de abrir o MultiCNC }
    DeleteFile(Project + '/args.txt');
    Big := TFileStream.Create(Project + '/grande.nc', fmCreate);
    try Big.Size := Int64(MULTICNC_MAX_PROGRAM_BYTES) + 1; finally Big.Free; end;
    Check(not TSuiteLauncher.LaunchArtifact(T, Repo, Project, 'grande.nc', ErrorText) and
      (Pos('200 MB', ErrorText) > 0), 'oversized G-code is reported: ' + ErrorText);
    Sleep(200); Check(not FileExists(Project + '/args.txt'), 'MultiCNC is not opened for an oversized file');
    DeleteFile(Project + '/grande.nc');
    { MakePCB -> LaserPCB/RouterPCB: o artefato e a pasta Gerber/Excellon }
    ForceDirectories(Project + '/placa um_gerber');
    Check(not TSuiteLauncher.LaunchArtifact(T, Repo, Project, 'placa um_gerber', ErrorText) and
      (Pos('nao uma pasta', ErrorText) > 0), 'folder is rejected by file-only tools: ' + ErrorText);
    for PcbTool in [stiLaserPCB, stiRouterPCB] do
    begin
      T := R.Tool(R.Find(PcbTool));
      PcbExe := Repo + '/bin/' + ExtractFileName(ToolExecutable(T, Repo, Installed));
      CopySelf(PcbExe);
      Check(TSuiteLauncher.LaunchArtifact(T, Repo, Project, 'placa um_gerber' + PathDelim, ErrorText),
        'fabrication folder is accepted: ' + ErrorText);
      Start := GetTickCount64;
      while not FileExists(Project + '/args.txt') and (GetTickCount64 - Start < 5000) do Sleep(10);
      Check(FileExists(Project + '/args.txt'), 'pcb tool receives the folder');
      S.LoadFromFile(Project + '/args.txt');
      Check((S.Count = 4) and (S[2] = '--file') and (S[3] = ExpandFileName(Project + '/placa um_gerber')),
        'folder path survives launch: ' + S.Text);
      Check(not TSuiteLauncher.LaunchArtifact(T, Repo, Project, 'sem_pasta', ErrorText), 'missing folder is rejected');
      Sleep(200); DeleteFile(Project + '/args.txt'); DeleteFile(PcbExe);
    end;
    RemoveDir(Project + '/placa um_gerber');
    S.Text := '{"format":"MultiProject.Task"}'; S.SaveToFile(Project + '/new.mcad.task.json');
    T := R.Tool(R.Find(stiMultiCAD));
    CopySelf(Repo + '/bin/multicad' + ExtractFileExt(Exe));
    Check(TSuiteLauncher.LaunchNew(T, Repo, Project, 'new.mcad', Project + '/new.mcad.task.json', ErrorText), 'launch new: ' + ErrorText);
    Start := GetTickCount64;
    while not FileExists(Project + '/args.txt') and (GetTickCount64 - Start < 5000) do Sleep(10);
    Check(FileExists(Project + '/args.txt'), 'new child receives context');
    S.LoadFromFile(Project + '/args.txt');
    Check((S.Count = 6) and (S[2] = '--new') and (S[3] = ExpandFileName(Project + '/new.mcad')) and
      (S[4] = '--task') and (S[5] = Project + '/new.mcad.task.json'), 'new and task delivered without shell quoting');
    DeleteFile(Project + '/new.mcad.task.json');
    DeleteFile(Repo + '/bin/multicad' + ExtractFileExt(Exe)); RemoveDir(Repo + '/bin');
    Writeln('Launcher delivery: OK (installed/development paths, project, file, spaces, missing artifact)');
  finally
    R.Free; S.Free; DeleteFile(Artifact); DeleteFile(Project + '/args.txt'); RemoveDir(Project);
    DeleteFile(Exe); RemoveDir(Repo + '/src/app'); RemoveDir(Repo + '/src');
    DeleteFile(Repo + '/multisuite/src/core/multisuite_registry.pas'); RemoveDir(Repo + '/multisuite/src/core');
    RemoveDir(Repo + '/multisuite/src'); RemoveDir(Repo + '/multisuite'); RemoveDir(Repo);
    DeleteFile(Installed + '/multicnc' + ExtractFileExt(Exe)); RemoveDir(Installed); RemoveDir(Base);
  end;
end.
