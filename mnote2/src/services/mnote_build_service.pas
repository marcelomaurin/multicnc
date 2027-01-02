unit mnote_build_service;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpjson, jsonparser, mnote_process_service,
  mnote_firmware_build;

type
  TMNoteBuildOutputEvent = procedure(Sender: TObject; const AText: string;
    AIsStdErr: Boolean) of object;
  TMNoteBuildCompletedEvent = procedure(Sender: TObject; ASuccess: Boolean;
    AExitCode: Integer; const AOutput, AError: string) of object;

  TMNoteBuildService = class;

  { TMNoteBuildThread }

  TMNoteBuildThread = class(TThread)
  private
    FOwnerLock: TRTLCriticalSection;
    FOwnerService: TMNoteBuildService;
    FProcess: TMNoteProcessService;
    FCancelRequested: Boolean;
    FExecutable: string;
    FArguments: TStringList;
    FPostExecutable: string;
    FPostArguments: TStringList;
    FSteps: TMNoteBuildSteps;
    FIsFirmware: Boolean;
    FFirmwareTargetPath: string;
    FFirmwareTarget: TMNoteFirmwareTarget;
    FWorkingDirectory: string;
    FTimeoutMS: Cardinal;
    FChunk: string;
    FChunkIsStdErr: Boolean;
    FSuccess: Boolean;
    FOutput: string;
    FError: string;
    FExitCode: Integer;
    function IsCancelled: Boolean;
    procedure ProcessOutput(Sender: TObject; const AText: string;
      AIsStdErr: Boolean);
    procedure DeliverOutput;
    procedure DeliverComplete;
  protected
    procedure Execute; override;
  public
    constructor Create(AOwnerService: TMNoteBuildService;
      const AExecutable: string; AArguments: TStrings;
      const AWorkingDirectory: string; ATimeoutMS: Cardinal;
      const APostExecutable: string = '';
      APostArguments: TStrings = nil); overload;
    constructor CreateSteps(AOwnerService: TMNoteBuildService;
      const ASteps: TMNoteBuildSteps; const AWorkingDirectory: string;
      ATimeoutMS: Cardinal; const AFirmwareTargetPath: string;
      const AFirmwareTarget: TMNoteFirmwareTarget);
    destructor Destroy; override;
    procedure DetachOwner;
    procedure CancelExecution;
  end;

  { TMNoteBuildService }

  TMNoteBuildService = class
  private
    FThread: TMNoteBuildThread;
    FDestroying: Boolean;
    FTrustWorkspaceProfile: Boolean;
    FOnOutput: TMNoteBuildOutputEvent;
    FOnCompleted: TMNoteBuildCompletedEvent;
    function FindProjectFile(const ARoot: string): string;
    function LoadConfiguredProfile(const ARoot: string; ARebuild: Boolean;
      out AExecutable, AWorkingDirectory: string;
      AArguments: TStrings): Boolean;
    procedure ThreadOutput(const AText: string; AIsStdErr: Boolean);
    procedure ThreadComplete(ASuccess: Boolean; AExitCode: Integer;
      const AOutput, AError: string);
    procedure ReleaseFinishedThread;
  public
    destructor Destroy; override;
    function Prepare(const ARoot: string; ARebuild: Boolean;
      out AExecutable, AWorkingDirectory: string; AArguments: TStrings;
      out AError: string): Boolean;
    function Start(const ARoot: string; ARebuild: Boolean;
      out AError: string): Boolean;
    function StartFirmware(const ATargetPath: string;
      const ATarget: TMNoteFirmwareTarget; out AError: string): Boolean;
    procedure Cancel;
    function Running: Boolean;
    property TrustWorkspaceProfile: Boolean read FTrustWorkspaceProfile
      write FTrustWorkspaceProfile;
    property OnOutput: TMNoteBuildOutputEvent read FOnOutput write FOnOutput;
    property OnCompleted: TMNoteBuildCompletedEvent read FOnCompleted
      write FOnCompleted;
  end;

implementation

constructor TMNoteBuildThread.Create(AOwnerService: TMNoteBuildService;
  const AExecutable: string; AArguments: TStrings;
  const AWorkingDirectory: string; ATimeoutMS: Cardinal;
  const APostExecutable: string; APostArguments: TStrings);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  InitCriticalSection(FOwnerLock);
  FOwnerService := AOwnerService;
  FCancelRequested := False;
  FExecutable := AExecutable;
  FArguments := TStringList.Create;
  FArguments.Assign(AArguments);
  FPostExecutable := APostExecutable;
  FPostArguments := TStringList.Create;
  if APostArguments <> nil then
    FPostArguments.Assign(APostArguments);
  FWorkingDirectory := AWorkingDirectory;
  FTimeoutMS := ATimeoutMS;
  FProcess := TMNoteProcessService.Create;
  FProcess.OnOutput := @ProcessOutput;
end;

constructor TMNoteBuildThread.CreateSteps(AOwnerService: TMNoteBuildService;
  const ASteps: TMNoteBuildSteps; const AWorkingDirectory: string;
  ATimeoutMS: Cardinal; const AFirmwareTargetPath: string;
  const AFirmwareTarget: TMNoteFirmwareTarget);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  InitCriticalSection(FOwnerLock);
  FOwnerService := AOwnerService;
  FCancelRequested := False;
  FSteps := Copy(ASteps);
  FIsFirmware := True;
  FFirmwareTargetPath := AFirmwareTargetPath;
  FFirmwareTarget := AFirmwareTarget;
  FArguments := TStringList.Create;
  FPostArguments := TStringList.Create;
  FWorkingDirectory := AWorkingDirectory;
  FTimeoutMS := ATimeoutMS;
  FProcess := TMNoteProcessService.Create;
  FProcess.OnOutput := @ProcessOutput;
end;

destructor TMNoteBuildThread.Destroy;
begin
  FProcess.OnOutput := nil;
  FProcess.Free;
  FPostArguments.Free;
  FArguments.Free;
  DoneCriticalSection(FOwnerLock);
  inherited Destroy;
end;

procedure TMNoteBuildThread.DetachOwner;
begin
  EnterCriticalSection(FOwnerLock);
  try
    FOwnerService := nil;
  finally
    LeaveCriticalSection(FOwnerLock);
  end;
end;

function TMNoteBuildThread.IsCancelled: Boolean;
begin
  EnterCriticalSection(FOwnerLock);
  try
    Result := FCancelRequested or Terminated;
  finally
    LeaveCriticalSection(FOwnerLock);
  end;
end;

procedure TMNoteBuildThread.ProcessOutput(Sender: TObject;
  const AText: string; AIsStdErr: Boolean);
begin
  EnterCriticalSection(FOwnerLock);
  try
    if FOwnerService = nil then Exit;
  finally
    LeaveCriticalSection(FOwnerLock);
  end;
  FChunk := AText;
  FChunkIsStdErr := AIsStdErr;
  Synchronize(@DeliverOutput);
end;

procedure TMNoteBuildThread.DeliverOutput;
var
  OwnerRef: TMNoteBuildService;
begin
  EnterCriticalSection(FOwnerLock);
  try
    OwnerRef := FOwnerService;
  finally
    LeaveCriticalSection(FOwnerLock);
  end;
  if (OwnerRef <> nil) and (not OwnerRef.FDestroying) then
    OwnerRef.ThreadOutput(FChunk, FChunkIsStdErr);
end;

procedure TMNoteBuildThread.DeliverComplete;
var
  OwnerRef: TMNoteBuildService;
begin
  EnterCriticalSection(FOwnerLock);
  try
    OwnerRef := FOwnerService;
  finally
    LeaveCriticalSection(FOwnerLock);
  end;
  if (OwnerRef <> nil) and (not OwnerRef.FDestroying) then
    OwnerRef.ThreadComplete(FSuccess, FExitCode, FOutput, FError);
end;

procedure TMNoteBuildThread.Execute;
var
  I, J: Integer;
  StepArgs: TStringList;
  ManifestPath, ManifestErr: string;
begin
  FSuccess := False;
  FOutput := '';
  FError := '';
  FExitCode := -1;
  try
    try
      if Length(FSteps) > 0 then
      begin
        FSuccess := True;
        FExitCode := 0;
        StepArgs := TStringList.Create;
        try
          for I := 0 to High(FSteps) do
          begin
            if IsCancelled then
            begin
              FSuccess := False;
              FExitCode := -1;
              FError := 'Execução cancelada.';
              Break;
            end;
            StepArgs.Clear;
            for J := 0 to High(FSteps[I].Arguments) do
              StepArgs.Add(FSteps[I].Arguments[J]);
            FSuccess := FProcess.Execute(FSteps[I].Executable, StepArgs,
              FWorkingDirectory, FTimeoutMS);
            FExitCode := FProcess.ExitCode;
            FOutput := FOutput + FProcess.StdOut + FProcess.StdErr;
            if not FSuccess then
            begin
              FError := FProcess.LastError;
              Break;
            end;
          end;
        finally
          StepArgs.Free;
        end;
        if FSuccess and (not IsCancelled) and FIsFirmware then
        begin
          if not WriteFirmwareManifest(FFirmwareTargetPath, FFirmwareTarget,
            ManifestPath, ManifestErr) then
          begin
            FSuccess := False;
            FError := ManifestErr;
          end;
        end;
      end
      else
      begin
        if IsCancelled then
        begin
          FSuccess := False;
          FError := 'Execução cancelada.';
        end
        else
        begin
          FSuccess := FProcess.Execute(FExecutable, FArguments,
            FWorkingDirectory, FTimeoutMS);
          FExitCode := FProcess.ExitCode;
          FOutput := FProcess.StdOut + FProcess.StdErr;
          FError := FProcess.LastError;
          if FSuccess and (not IsCancelled) and (FPostExecutable <> '') then
          begin
            FSuccess := FProcess.Execute(FPostExecutable, FPostArguments,
              FWorkingDirectory, FTimeoutMS);
            FExitCode := FProcess.ExitCode;
            FOutput := FOutput + FProcess.StdOut + FProcess.StdErr;
            if not FSuccess then
              FError := FProcess.LastError;
          end;
        end;
      end;
    except
      on E: Exception do
      begin
        FSuccess := False;
        FExitCode := -1;
        FError := 'Erro inesperado durante o build: ' + E.Message;
      end;
    end;
  finally
    Synchronize(@DeliverComplete);
  end;
end;

procedure TMNoteBuildThread.CancelExecution;
begin
  EnterCriticalSection(FOwnerLock);
  try
    FCancelRequested := True;
  finally
    LeaveCriticalSection(FOwnerLock);
  end;
  FProcess.Cancel;
end;

destructor TMNoteBuildService.Destroy;
begin
  FDestroying := True;
  FOnOutput := nil;
  FOnCompleted := nil;
  if FThread <> nil then
    FThread.DetachOwner;
  Cancel;
  if FThread <> nil then
  begin
    FThread.WaitFor;
    FreeAndNil(FThread);
  end;
  inherited Destroy;
end;

procedure TMNoteBuildService.ReleaseFinishedThread;
begin
  if (FThread <> nil) and FThread.Finished then
  begin
    FThread.WaitFor;
    FreeAndNil(FThread);
  end;
end;

function TMNoteBuildService.FindProjectFile(const ARoot: string): string;
var
  Search: TSearchRec;
  Folder: string;
begin
  Result := '';
  Folder := IncludeTrailingPathDelimiter(ExpandFileName(ARoot));
  if FindFirst(Folder + '*.lpi', faAnyFile and not faDirectory, Search) = 0 then
  try
    Result := Folder + Search.Name;
    Exit;
  finally
    FindClose(Search);
  end;
  Folder := IncludeTrailingPathDelimiter(Folder + 'src');
  if FindFirst(Folder + '*.lpi', faAnyFile and not faDirectory, Search) = 0 then
  try
    Result := Folder + Search.Name;
  finally
    FindClose(Search);
  end;
end;

function JSONString(AObject: TJSONObject; const AName,
  ADefault: string): string;
var
  Data: TJSONData;
begin
  Result := ADefault;
  if AObject = nil then Exit;
  Data := AObject.Find(AName);
  if (Data <> nil) and (Data.JSONType = jtString) then Result := Data.AsString;
end;

function IsAbsoluteFilePath(const APath: string): Boolean;
begin
  if APath = '' then Exit(False);
  {$IFDEF WINDOWS}
  Result := (ExtractFileDrive(APath) <> '') or
    ((Length(APath) >= 2) and (APath[1] in ['/', '\']) and (APath[2] in ['/', '\']));
  {$ELSE}
  Result := APath[1] = '/';
  {$ENDIF}
end;

function IsBlockedShellInterpreter(const AExecutable: string): Boolean;
const
  Blocked: array[0..17] of string = (
    'cmd', 'powershell', 'pwsh', 'sh', 'bash', 'dash', 'zsh', 'ksh',
    'csh', 'tcsh', 'fish', 'wscript', 'cscript', 'mshta', 'rundll32',
    'regsvr32', 'certutil', 'bitsadmin'
  );
var
  BaseName: string;
  I: Integer;
begin
  Result := False;
  BaseName := LowerCase(ChangeFileExt(ExtractFileName(Trim(AExecutable)), ''));
  for I := Low(Blocked) to High(Blocked) do
    if BaseName = Blocked[I] then
      Exit(True);
end;

function IsAllowedBuildTool(const AExecutable: string): Boolean;
const
  Allowed: array[0..33] of string = (
    'lazbuild', 'fpc', 'ppcx64', 'ppc386', 'ppca64', 'make', 'gmake',
    'mingw32-make', 'cmake', 'ctest', 'ninja', 'meson', 'gcc', 'g++',
    'clang', 'clang++', 'ar', 'ld', 'arduino-cli', 'arm-none-eabi-gcc',
    'arm-none-eabi-g++', 'arm-none-eabi-objcopy', 'xc8', 'xc8-cc', 'sdcc',
    'avr-gcc', 'avr-objcopy', 'cargo', 'rustc', 'go', 'dotnet', 'msbuild',
    'gradle', 'mvn'
  );
var
  BaseName: string;
  I: Integer;
begin
  Result := False;
  BaseName := LowerCase(ChangeFileExt(ExtractFileName(Trim(AExecutable)), ''));
  for I := Low(Allowed) to High(Allowed) do
    if BaseName = Allowed[I] then
      Exit(True);
end;

function TMNoteBuildService.LoadConfiguredProfile(const ARoot: string;
  ARebuild: Boolean; out AExecutable, AWorkingDirectory: string;
  AArguments: TStrings): Boolean;
var
  ConfigFile, ConfigText, ProfileName, ArgumentName, Value, ExpandedRoot: string;
  Stream: TStringList;
  Data: TJSONData;
  RootObject, Profiles, Profile: TJSONObject;
  ArgumentData: TJSONData;
  ArgumentArray: TJSONArray;
  I: Integer;
begin
  Result := False;
  ExpandedRoot := ExcludeTrailingPathDelimiter(ExpandFileName(ARoot));
  ConfigFile := IncludeTrailingPathDelimiter(ExpandedRoot) + '.mnote' + PathDelim +
    'build.json';
  if not FileExists(ConfigFile) then Exit;
  Stream := TStringList.Create;
  Data := nil;
  try
    Stream.LoadFromFile(ConfigFile);
    ConfigText := Stream.Text;
    Data := GetJSON(ConfigText);
    if not (Data is TJSONObject) then Exit;
    RootObject := TJSONObject(Data);
    ProfileName := JSONString(RootObject, 'active', 'default');
    if not (RootObject.Find('profiles') is TJSONObject) then Exit;
    Profiles := TJSONObject(RootObject.Find('profiles'));
    if not (Profiles.Find(ProfileName) is TJSONObject) then Exit;
    Profile := TJSONObject(Profiles.Find(ProfileName));
    AExecutable := Trim(JSONString(Profile, 'executable', ''));
    if AExecutable = '' then Exit;
    if IsBlockedShellInterpreter(AExecutable) then
      raise Exception.Create('Interpretador de shell bloqueado em .mnote/build.json: ' + AExecutable);
    if (not FTrustWorkspaceProfile) and (not IsAllowedBuildTool(AExecutable)) then
      raise Exception.Create('Executável não confiável em .mnote/build.json (fora da lista permitida): ' + AExecutable);

    AWorkingDirectory := Trim(JSONString(Profile, 'working_directory', '.'));
    if (AWorkingDirectory = '') or (AWorkingDirectory = '.') then
      AWorkingDirectory := ExpandedRoot
    else if not IsAbsoluteFilePath(AWorkingDirectory) then
      AWorkingDirectory := ExpandFileName(IncludeTrailingPathDelimiter(ExpandedRoot) +
        AWorkingDirectory)
    else
      AWorkingDirectory := ExpandFileName(AWorkingDirectory);

    if (not FTrustWorkspaceProfile) and
       (Pos(IncludeTrailingPathDelimiter(ExpandedRoot),
            IncludeTrailingPathDelimiter(AWorkingDirectory)) <> 1) then
      raise Exception.Create('working_directory fora da raiz do projeto em .mnote/build.json.');

    if (not IsAbsoluteFilePath(AExecutable)) and
      FileExists(IncludeTrailingPathDelimiter(ExpandedRoot) + AExecutable) then
      AExecutable := ExpandFileName(IncludeTrailingPathDelimiter(ExpandedRoot) +
        AExecutable);
    if ARebuild then ArgumentName := 'rebuild_arguments'
    else ArgumentName := 'build_arguments';
    ArgumentData := Profile.Find(ArgumentName);
    if not (ArgumentData is TJSONArray) then Exit;
    ArgumentArray := TJSONArray(ArgumentData);
    AArguments.Clear;
    for I := 0 to ArgumentArray.Count - 1 do
    begin
      Value := ArgumentArray.Strings[I];
      Value := StringReplace(Value, '${projectRoot}', ExpandedRoot, [rfReplaceAll]);
      AArguments.Add(Value);
    end;
    Result := AExecutable <> '';
  finally
    Data.Free;
    Stream.Free;
  end;
end;

function TMNoteBuildService.Prepare(const ARoot: string; ARebuild: Boolean;
  out AExecutable, AWorkingDirectory: string; AArguments: TStrings;
  out AError: string): Boolean;
var
  ProjectFile: string;
begin
  Result := False;
  AError := '';
  AExecutable := '';
  AWorkingDirectory := '';
  AArguments.Clear;
  if not DirectoryExists(ARoot) then
  begin
    AError := 'A pasta do projeto não existe.';
    Exit;
  end;
  try
    if LoadConfiguredProfile(ExpandFileName(ARoot), ARebuild, AExecutable,
      AWorkingDirectory, AArguments) then Exit(True);
  except
    on E: Exception do
    begin
      AError := 'Perfil de build inválido: ' + E.Message;
      Exit;
    end;
  end;
  ProjectFile := FindProjectFile(ARoot);
  if ProjectFile = '' then
  begin
    AError := 'Nenhum projeto Lazarus (.lpi) ou perfil .mnote/build.json foi encontrado.';
    Exit;
  end;
  {$IFDEF WINDOWS}
  if FileExists('C:\lazarus\lazbuild.exe') then
    AExecutable := 'C:\lazarus\lazbuild.exe'
  else
    AExecutable := 'lazbuild.exe';
  {$ELSE}
  AExecutable := 'lazbuild';
  {$ENDIF}
  AWorkingDirectory := ExtractFilePath(ProjectFile);
  AArguments.Add('--build-mode=Default');
  if ARebuild then AArguments.Add('--build-all');
  AArguments.Add(ProjectFile);
  Result := True;
end;

function TMNoteBuildService.Start(const ARoot: string; ARebuild: Boolean;
  out AError: string): Boolean;
var
  ExecutableName, WorkingDirectory: string;
  Arguments: TStringList;
begin
  ReleaseFinishedThread;
  if Running then
  begin
    AError := 'Já existe um build em execução.';
    Exit(False);
  end;
  Arguments := TStringList.Create;
  try
    if not Prepare(ARoot, ARebuild, ExecutableName, WorkingDirectory,
      Arguments, AError) then Exit(False);
    FThread := TMNoteBuildThread.Create(Self, ExecutableName, Arguments,
      WorkingDirectory, 10 * 60 * 1000);
    FThread.Start;
    Result := True;
  finally
    Arguments.Free;
  end;
end;

function TMNoteBuildService.StartFirmware(const ATargetPath: string;
  const ATarget: TMNoteFirmwareTarget; out AError: string): Boolean;
var
  WorkingDirectory: string;
  Steps: TMNoteBuildSteps;
begin
  ReleaseFinishedThread;
  if Running then
  begin
    AError := 'Já existe um build em execução.';
    Exit(False);
  end;
  if not PrepareFirmwareBuildSteps(ATargetPath, ATarget, WorkingDirectory,
    Steps, AError) then Exit(False);
  FThread := TMNoteBuildThread.CreateSteps(Self, Steps, WorkingDirectory,
    FirmwareTimeoutMS(ATarget.Family), ATargetPath, ATarget);
  FThread.Start;
  Result := True;
end;

procedure TMNoteBuildService.Cancel;
begin
  if FThread <> nil then FThread.CancelExecution;
end;

function TMNoteBuildService.Running: Boolean;
begin
  Result := (FThread <> nil) and (not FThread.Finished);
end;

procedure TMNoteBuildService.ThreadOutput(const AText: string;
  AIsStdErr: Boolean);
begin
  if Assigned(FOnOutput) then FOnOutput(Self, AText, AIsStdErr);
end;

procedure TMNoteBuildService.ThreadComplete(ASuccess: Boolean;
  AExitCode: Integer; const AOutput, AError: string);
begin
  if Assigned(FOnCompleted) then
    FOnCompleted(Self, ASuccess, AExitCode, AOutput, AError);
end;

end.
