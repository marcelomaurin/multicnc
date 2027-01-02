unit mnote_firmware_build;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, FileUtil, IniFiles, fpjson, jsonparser;

type
  TMNoteFirmwareFamily = (ffAvr, ffEsp32, ffArm, ffPic);

  TMNoteBuildStep = record
    Executable: string;
    Arguments: array of string;
  end;
  TMNoteBuildSteps = array of TMNoteBuildStep;

  TMNoteFirmwareTarget = record
    Family: TMNoteFirmwareFamily;
    Board: string;
    CustomCompilerPath: string;
    OutputDir: string;
    BuildDir: string;
    SkipCompilerLookup: Boolean;
    SimulatedCompilerName: string;
  end;

function FirmwareFamilyToStr(AFamily: TMNoteFirmwareFamily): string;
function FirmwareFamilyDisplayName(AFamily: TMNoteFirmwareFamily): string;
function TryStrToFirmwareFamily(const AValue: string;
  out AFamily: TMNoteFirmwareFamily): Boolean;
function DefaultBoardForFamily(AFamily: TMNoteFirmwareFamily): string;
procedure BoardsForFamily(AFamily: TMNoteFirmwareFamily; AList: TStrings);
function FirmwareTimeoutMS(AFamily: TMNoteFirmwareFamily): Cardinal;

function TryGetArmMcuFlags(const ABoard: string; out ACpuFlag: string): Boolean;
function TryGetPicSdccFlags(const ABoard: string;
  out AFamilyFlag, APartFlag: string): Boolean;
function IsSdccCompilerPath(const ACompilerPath: string): Boolean;

function DefaultFirmwareConfigPath: string;
function LoadFirmwareCompilerPath(AFamily: TMNoteFirmwareFamily;
  const AConfigPath: string = ''): string;
procedure SaveFirmwareCompilerPath(AFamily: TMNoteFirmwareFamily;
  const ACompilerPath: string; const AConfigPath: string = '');

function FindArduinoCli(const AUserPath: string = ''): string;
function FindArmCompiler(const AUserPath: string = ''): string;
function FindPicCompiler(const AUserPath: string = ''): string;

function PrepareArmObjcopyCommand(const AArmGccPath, AElfFile,
  AHexFile: string; out AObjcopyExe: string; AArguments: TStrings): Boolean;

function PrepareFirmwareBuild(const ATargetPath: string;
  const ATarget: TMNoteFirmwareTarget; out AExecutable,
  AWorkingDirectory: string; AArguments: TStrings; out AError: string): Boolean;

function PrepareFirmwareBuildSteps(const ATargetPath: string;
  const ATarget: TMNoteFirmwareTarget; out AWorkingDirectory: string;
  out ASteps: TMNoteBuildSteps; out AError: string): Boolean;

procedure GetBoardMcuAndClock(AFamily: TMNoteFirmwareFamily;
  const ABoard: string; out AMcu: string; out AClockHz: Int64);

function ResolveFirmwareImagePath(const ATargetPath: string;
  const ATarget: TMNoteFirmwareTarget; out AFullImagePath,
  ARelImagePath: string): Boolean;

function WriteFirmwareManifest(const ATargetPath: string;
  const ATarget: TMNoteFirmwareTarget; out AManifestPath,
  AError: string): Boolean;

implementation

function FirmwareFamilyToStr(AFamily: TMNoteFirmwareFamily): string;
begin
  case AFamily of
    ffAvr: Result := 'avr';
    ffEsp32: Result := 'esp32';
    ffArm: Result := 'arm';
    ffPic: Result := 'pic';
  end;
end;

function FirmwareFamilyDisplayName(AFamily: TMNoteFirmwareFamily): string;
begin
  case AFamily of
    ffAvr: Result := 'AVR (Arduino)';
    ffEsp32: Result := 'ESP32';
    ffArm: Result := 'ARM';
    ffPic: Result := 'PIC';
  end;
end;

function TryStrToFirmwareFamily(const AValue: string;
  out AFamily: TMNoteFirmwareFamily): Boolean;
var
  Normalized: string;
begin
  Result := True;
  Normalized := LowerCase(Trim(AValue));
  if (Normalized = 'avr') or (Normalized = 'arduino') or
    (Normalized = 'avr (arduino)') then
    AFamily := ffAvr
  else if Normalized = 'esp32' then
    AFamily := ffEsp32
  else if Normalized = 'arm' then
    AFamily := ffArm
  else if Normalized = 'pic' then
    AFamily := ffPic
  else
    Result := False;
end;

function DefaultBoardForFamily(AFamily: TMNoteFirmwareFamily): string;
begin
  case AFamily of
    ffAvr: Result := 'arduino:avr:uno';
    ffEsp32: Result := 'esp32:esp32:esp32';
    ffArm: Result := 'stm32f103c8';
    ffPic: Result := '16F877A';
  end;
end;

procedure BoardsForFamily(AFamily: TMNoteFirmwareFamily; AList: TStrings);
begin
  if AList = nil then Exit;
  AList.Clear;
  case AFamily of
    ffAvr:
      begin
        AList.Add('arduino:avr:uno');
        AList.Add('arduino:avr:nano');
        AList.Add('arduino:avr:mega');
        AList.Add('arduino:avr:leonardo');
        AList.Add('arduino:avr:micro');
      end;
    ffEsp32:
      begin
        AList.Add('esp32:esp32:esp32');
        AList.Add('esp32:esp32:esp32s3');
        AList.Add('esp32:esp32:esp32c3');
        AList.Add('esp32:esp32:esp32cam');
      end;
    ffArm:
      begin
        AList.Add('stm32f103c8');
        AList.Add('stm32f401cc');
        AList.Add('rp2040');
        AList.Add('samd21');
      end;
    ffPic:
      begin
        AList.Add('16F877A');
        AList.Add('18F4550');
        AList.Add('16F628A');
      end;
  end;
end;

function FirmwareTimeoutMS(AFamily: TMNoteFirmwareFamily): Cardinal;
begin
  if AFamily = ffEsp32 then
    Result := 20 * 60 * 1000
  else
    Result := 10 * 60 * 1000;
end;

function TryGetArmMcuFlags(const ABoard: string; out ACpuFlag: string): Boolean;
var
  Key: string;
begin
  Result := True;
  Key := LowerCase(Trim(ABoard));
  if Key = 'stm32f103c8' then
    ACpuFlag := '-mcpu=cortex-m3'
  else if Key = 'stm32f401cc' then
    ACpuFlag := '-mcpu=cortex-m4'
  else if (Key = 'rp2040') or (Key = 'samd21') then
    ACpuFlag := '-mcpu=cortex-m0plus'
  else
  begin
    ACpuFlag := '';
    Result := False;
  end;
end;

function TryGetPicSdccFlags(const ABoard: string;
  out AFamilyFlag, APartFlag: string): Boolean;
var
  Key: string;
begin
  Result := False;
  AFamilyFlag := '';
  APartFlag := '';
  Key := LowerCase(Trim(ABoard));
  if Copy(Key, 1, 3) = '16f' then
  begin
    AFamilyFlag := '-mpic14';
    APartFlag := '-p' + Key;
    Result := True;
  end
  else if Copy(Key, 1, 3) = '18f' then
  begin
    AFamilyFlag := '-mpic16';
    APartFlag := '-p' + Key;
    Result := True;
  end;
end;

function IsSdccCompilerPath(const ACompilerPath: string): Boolean;
var
  BaseName: string;
begin
  BaseName := LowerCase(ChangeFileExt(ExtractFileName(Trim(ACompilerPath)), ''));
  Result := BaseName = 'sdcc';
end;

function DefaultFirmwareConfigPath: string;
var
  Dir: string;
begin
  Dir := IncludeTrailingPathDelimiter(GetAppConfigDir(False));
  ForceDirectories(Dir);
  Result := Dir + 'firmware_compilers.ini';
end;

function LoadFirmwareCompilerPath(AFamily: TMNoteFirmwareFamily;
  const AConfigPath: string): string;
var
  Path: string;
  Ini: TIniFile;
begin
  Result := '';
  Path := Trim(AConfigPath);
  if Path = '' then Path := DefaultFirmwareConfigPath;
  if not FileExists(Path) then Exit;
  Ini := TIniFile.Create(Path);
  try
    Result := Trim(Ini.ReadString('compilers', FirmwareFamilyToStr(AFamily), ''));
  finally
    Ini.Free;
  end;
end;

procedure SaveFirmwareCompilerPath(AFamily: TMNoteFirmwareFamily;
  const ACompilerPath: string; const AConfigPath: string);
var
  Path: string;
  Ini: TIniFile;
begin
  Path := Trim(AConfigPath);
  if Path = '' then Path := DefaultFirmwareConfigPath;
  ForceDirectories(ExtractFilePath(Path));
  Ini := TIniFile.Create(Path);
  try
    Ini.WriteString('compilers', FirmwareFamilyToStr(AFamily),
      Trim(ACompilerPath));
  finally
    Ini.Free;
  end;
end;

function FindFirstExistingFile(const ACandidates: array of string): string;
var
  I: Integer;
begin
  Result := '';
  for I := Low(ACandidates) to High(ACandidates) do
    if (ACandidates[I] <> '') and FileExists(ACandidates[I]) then
      Exit(ExpandFileName(ACandidates[I]));
end;

function FindArduinoCli(const AUserPath: string): string;
var
  EnvPath, ProgFiles, ProgFilesX86, LocalAppData, InPath: string;
begin
  Result := '';
  if Trim(AUserPath) <> '' then
  begin
    if FileExists(AUserPath) then
      Result := ExpandFileName(AUserPath);
    Exit;
  end;

  EnvPath := Trim(GetEnvironmentVariable('MNOTE_ARDUINO_CLI'));
  if (EnvPath <> '') and FileExists(EnvPath) then
    Exit(ExpandFileName(EnvPath));

  {$IFDEF WINDOWS}
  ProgFiles := GetEnvironmentVariable('ProgramFiles');
  ProgFilesX86 := GetEnvironmentVariable('ProgramFiles(x86)');
  LocalAppData := GetEnvironmentVariable('LOCALAPPDATA');
  Result := FindFirstExistingFile([
    IncludeTrailingPathDelimiter(ProgFiles) +
      'Arduino IDE\resources\app\lib\backend\resources\arduino-cli.exe',
    IncludeTrailingPathDelimiter(ProgFilesX86) +
      'Arduino IDE\resources\app\lib\backend\resources\arduino-cli.exe',
    IncludeTrailingPathDelimiter(LocalAppData) +
      'Programs\Arduino IDE\resources\app\lib\backend\resources\arduino-cli.exe'
  ]);
  if Result <> '' then Exit;
  InPath := FindDefaultExecutablePath('arduino-cli.exe');
  if InPath <> '' then Exit(InPath);
  {$ELSE}
  Result := FindFirstExistingFile([
    '/usr/local/bin/arduino-cli',
    '/usr/bin/arduino-cli'
  ]);
  if Result <> '' then Exit;
  {$ENDIF}

  InPath := FindDefaultExecutablePath('arduino-cli');
  if InPath <> '' then Result := InPath;
end;

function FindArmCompiler(const AUserPath: string): string;
begin
  Result := '';
  if Trim(AUserPath) <> '' then
  begin
    if FileExists(AUserPath) then
      Result := ExpandFileName(AUserPath);
    Exit;
  end;
  {$IFDEF WINDOWS}
  Result := FindDefaultExecutablePath('arm-none-eabi-gcc.exe');
  if Result <> '' then Exit;
  {$ENDIF}
  Result := FindDefaultExecutablePath('arm-none-eabi-gcc');
end;

function FindPicCompiler(const AUserPath: string): string;
begin
  Result := '';
  if Trim(AUserPath) <> '' then
  begin
    if FileExists(AUserPath) then
      Result := ExpandFileName(AUserPath);
    Exit;
  end;
  {$IFDEF WINDOWS}
  Result := FindDefaultExecutablePath('xc8-cc.exe');
  if Result <> '' then Exit;
  Result := FindDefaultExecutablePath('xc8.exe');
  if Result <> '' then Exit;
  Result := FindDefaultExecutablePath('sdcc.exe');
  if Result <> '' then Exit;
  {$ENDIF}
  Result := FindDefaultExecutablePath('xc8-cc');
  if Result <> '' then Exit;
  Result := FindDefaultExecutablePath('xc8');
  if Result <> '' then Exit;
  Result := FindDefaultExecutablePath('sdcc');
end;

procedure CollectFilesByExt(const ADir: string;
  const AExtensions: array of string; AOutFiles: TStrings);
var
  Search: TSearchRec;
  Ext: string;
  I: Integer;
  TempList: TStringList;
begin
  AOutFiles.Clear;
  TempList := TStringList.Create;
  try
    if FindFirst(IncludeTrailingPathDelimiter(ADir) + '*.*',
      faAnyFile and not faDirectory, Search) = 0 then
    try
      repeat
        Ext := LowerCase(ExtractFileExt(Search.Name));
        for I := Low(AExtensions) to High(AExtensions) do
          if Ext = LowerCase(AExtensions[I]) then
          begin
            TempList.Add(IncludeTrailingPathDelimiter(ADir) + Search.Name);
            Break;
          end;
      until FindNext(Search) <> 0;
    finally
      FindClose(Search);
    end;
    TempList.Sort;
    AOutFiles.AddStrings(TempList);
  finally
    TempList.Free;
  end;
end;

function IsValidFirmwareBoardName(const ABoard: string): Boolean;
var
  I: Integer;
  Ch: Char;
begin
  Result := False;
  if (ABoard = '') or (Length(ABoard) > 128) then Exit;
  if ABoard[1] = '-' then Exit;
  if Pos('..', ABoard) > 0 then Exit;
  for I := 1 to Length(ABoard) do
  begin
    Ch := ABoard[I];
    if not (Ch in ['A'..'Z', 'a'..'z', '0'..'9', ':', '_', '-', '.', '=', ',']) then
      Exit(False);
  end;
  Result := True;
end;

function PrepareArmObjcopyCommand(const AArmGccPath, AElfFile,
  AHexFile: string; out AObjcopyExe: string; AArguments: TStrings): Boolean;
var
  Dir, Candidate: string;
begin
  Result := False;
  AObjcopyExe := '';
  if AArguments <> nil then AArguments.Clear;
  if AArmGccPath = '' then Exit;

  Dir := ExtractFilePath(AArmGccPath);
  {$IFDEF WINDOWS}
  Candidate := Dir + 'arm-none-eabi-objcopy.exe';
  if not FileExists(Candidate) then
    Candidate := FindDefaultExecutablePath('arm-none-eabi-objcopy.exe');
  {$ELSE}
  Candidate := Dir + 'arm-none-eabi-objcopy';
  if not FileExists(Candidate) then
    Candidate := FindDefaultExecutablePath('arm-none-eabi-objcopy');
  {$ENDIF}
  if (Candidate = '') or (not FileExists(Candidate)) then
    Exit;

  AObjcopyExe := Candidate;
  if AArguments <> nil then
  begin
    AArguments.Add('-O');
    AArguments.Add('ihex');
    AArguments.Add(AElfFile);
    AArguments.Add(AHexFile);
  end;
  Result := True;
end;

function PrepareFirmwareBuild(const ATargetPath: string;
  const ATarget: TMNoteFirmwareTarget; out AExecutable,
  AWorkingDirectory: string; AArguments: TStrings; out AError: string): Boolean;
var
  CleanTarget, ProjectDir, OutDir, TmpDir, BoardName, ProjName: string;
  CompilerPath, CpuFlag, SdccFam, SdccPart, ElfFile, HexFile: string;
  Sources, LinkerScripts: TStringList;
  I: Integer;
begin
  Result := False;
  AExecutable := '';
  AWorkingDirectory := '';
  AError := '';
  if AArguments <> nil then AArguments.Clear;

  CleanTarget := Trim(ATargetPath);
  if CleanTarget = '' then
  begin
    AError := 'Informe um arquivo ou pasta de projeto para compilar.';
    Exit;
  end;

  if FileExists(CleanTarget) then
    ProjectDir := ExcludeTrailingPathDelimiter(ExtractFilePath(ExpandFileName(CleanTarget)))
  else if DirectoryExists(CleanTarget) then
    ProjectDir := ExcludeTrailingPathDelimiter(ExpandFileName(CleanTarget))
  else
  begin
    AError := 'Arquivo ou pasta do projeto não encontrado: ' + CleanTarget;
    Exit;
  end;

  BoardName := Trim(ATarget.Board);
  if BoardName = '' then
    BoardName := DefaultBoardForFamily(ATarget.Family);
  if not IsValidFirmwareBoardName(BoardName) then
  begin
    AError := 'Nome de placa inválido (caracteres proibidos ou prefixo "-"): ' + BoardName;
    Exit;
  end;

  ProjName := ExtractFileName(ProjectDir);
  if ProjName = '' then ProjName := 'firmware';

  OutDir := Trim(ATarget.OutputDir);
  if OutDir = '' then
    OutDir := IncludeTrailingPathDelimiter(ProjectDir) + 'build';
  OutDir := ExcludeTrailingPathDelimiter(ExpandFileName(OutDir));

  TmpDir := Trim(ATarget.BuildDir);
  if TmpDir = '' then
    TmpDir := IncludeTrailingPathDelimiter(OutDir) + 'tmp';
  TmpDir := ExcludeTrailingPathDelimiter(ExpandFileName(TmpDir));

  if (Trim(ATarget.CustomCompilerPath) <> '') and
    (not FileExists(ATarget.CustomCompilerPath)) then
  begin
    AError := 'Compilador configurado não encontrado: ' +
      ATarget.CustomCompilerPath;
    Exit;
  end;

  case ATarget.Family of
    ffAvr, ffEsp32:
      begin
        if ATarget.SkipCompilerLookup then
          CompilerPath := ''
        else
          CompilerPath := FindArduinoCli(ATarget.CustomCompilerPath);
        if CompilerPath = '' then
        begin
          AError := 'Compilador ausente: arduino-cli (Arduino CLI) não ' +
            'encontrado no caminho configurado, no Arduino IDE nem no PATH.';
          Exit;
        end;
        if not ForceDirectories(OutDir) then
        begin
          AError := 'Não foi possível criar a pasta de saída: ' + OutDir;
          Exit;
        end;
        if not ForceDirectories(TmpDir) then
        begin
          AError := 'Não foi possível criar a pasta temporária de build: ' +
            TmpDir;
          Exit;
        end;
        AExecutable := CompilerPath;
        AWorkingDirectory := ProjectDir;
        if AArguments <> nil then
        begin
          AArguments.Add('compile');
          AArguments.Add('--fqbn');
          AArguments.Add(BoardName);
          AArguments.Add('--output-dir');
          AArguments.Add(OutDir);
          AArguments.Add('--build-path');
          AArguments.Add(TmpDir);
          AArguments.Add(ProjectDir);
        end;
        Result := True;
      end;

    ffArm:
      begin
        if not TryGetArmMcuFlags(BoardName, CpuFlag) then
        begin
          AError := 'Placa ARM desconhecida: ' + BoardName +
            '. Placas suportadas: stm32f103c8, stm32f401cc, rp2040, samd21.';
          Exit;
        end;

        Sources := TStringList.Create;
        LinkerScripts := TStringList.Create;
        try
          CollectFilesByExt(ProjectDir, ['.c', '.cpp', '.s'], Sources);
          if Sources.Count = 0 then
          begin
            AError := 'Nenhum arquivo .c encontrado em ' + ProjectDir;
            Exit;
          end;

          CollectFilesByExt(ProjectDir, ['.ld'], LinkerScripts);
          if LinkerScripts.Count = 0 then
          begin
            AError := 'Script de ligação (.ld) não encontrado em ' +
              ProjectDir + '. Adicione o arquivo .ld para gerar .elf e .hex.';
            Exit;
          end;

          ElfFile := IncludeTrailingPathDelimiter(OutDir) + ProjName + '.elf';
          if AArguments <> nil then
          begin
            AArguments.Add(CpuFlag);
            AArguments.Add('-mthumb');
            AArguments.Add('-Wall');
            AArguments.Add('-O2');
            for I := 0 to Sources.Count - 1 do
              AArguments.Add(Sources[I]);
            AArguments.Add('-T');
            AArguments.Add(LinkerScripts[0]);
            AArguments.Add('-Wl,-Map=' +
              IncludeTrailingPathDelimiter(OutDir) + ProjName + '.map');
            AArguments.Add('-o');
            AArguments.Add(ElfFile);
          end;

          if ATarget.SkipCompilerLookup then
            CompilerPath := ''
          else
            CompilerPath := FindArmCompiler(ATarget.CustomCompilerPath);

          if CompilerPath = '' then
          begin
            AError := 'Compilador ausente: arm-none-eabi-gcc (GNU Arm ' +
              'Embedded Toolchain) não encontrado no caminho configurado nem ' +
              'no PATH. Instale o compilador antes de compilar para ARM.';
            Exit;
          end;

          ForceDirectories(OutDir);
          AExecutable := CompilerPath;
          AWorkingDirectory := ProjectDir;
          Result := True;
        finally
          LinkerScripts.Free;
          Sources.Free;
        end;
      end;

    ffPic:
      begin
        Sources := TStringList.Create;
        try
          CollectFilesByExt(ProjectDir, ['.c'], Sources);
          if Sources.Count = 0 then
          begin
            AError := 'Nenhum arquivo .c encontrado em ' + ProjectDir;
            Exit;
          end;

          if ATarget.SkipCompilerLookup then
            CompilerPath := ''
          else
            CompilerPath := FindPicCompiler(ATarget.CustomCompilerPath);

          HexFile := IncludeTrailingPathDelimiter(OutDir) + ProjName + '.hex';

          if IsSdccCompilerPath(CompilerPath) or
            ((CompilerPath = '') and
             IsSdccCompilerPath(ATarget.SimulatedCompilerName)) then
          begin
            if not TryGetPicSdccFlags(BoardName, SdccFam, SdccPart) then
            begin
              AError := 'Placa PIC desconhecida para SDCC: ' + BoardName +
                '. Use uma placa 16F ou 18F (ex.: 16F877A, 18F4550).';
              Exit;
            end;
            if AArguments <> nil then
            begin
              AArguments.Add(SdccFam);
              AArguments.Add(SdccPart);
              AArguments.Add('--use-non-free');
              for I := 0 to Sources.Count - 1 do
                AArguments.Add(Sources[I]);
              AArguments.Add('-o');
              AArguments.Add(HexFile);
            end;
          end
          else
          begin
            if AArguments <> nil then
            begin
              AArguments.Add('-mcpu=' + BoardName);
              AArguments.Add('-O2');
              for I := 0 to Sources.Count - 1 do
                AArguments.Add(Sources[I]);
              AArguments.Add('-o');
              AArguments.Add(HexFile);
            end;
          end;

          if CompilerPath = '' then
          begin
            AError := 'Compilador ausente: xc8-cc / xc8 (MPLAB XC8) ou sdcc ' +
              'não encontrado no caminho configurado nem no PATH. Instale o ' +
              'compilador antes de compilar para PIC.';
            Exit;
          end;

          ForceDirectories(OutDir);
          AExecutable := CompilerPath;
          AWorkingDirectory := ProjectDir;
          Result := True;
        finally
          Sources.Free;
        end;
      end;
  end;
end;

procedure ResolveProjectDirs(const ATargetPath: string;
  const ATarget: TMNoteFirmwareTarget; out AProjectDir, AOutDir,
  AProjName: string);
var
  CleanTarget: string;
begin
  CleanTarget := Trim(ATargetPath);
  if DirectoryExists(CleanTarget) then
    AProjectDir := ExcludeTrailingPathDelimiter(ExpandFileName(CleanTarget))
  else
    AProjectDir := ExcludeTrailingPathDelimiter(
      ExtractFilePath(ExpandFileName(CleanTarget)));
  AProjName := ExtractFileName(AProjectDir);
  if AProjName = '' then AProjName := 'firmware';
  if Trim(ATarget.OutputDir) <> '' then
    AOutDir := ExcludeTrailingPathDelimiter(ExpandFileName(ATarget.OutputDir))
  else
    AOutDir := IncludeTrailingPathDelimiter(AProjectDir) + 'build';
end;

function PrepareFirmwareBuildSteps(const ATargetPath: string;
  const ATarget: TMNoteFirmwareTarget; out AWorkingDirectory: string;
  out ASteps: TMNoteBuildSteps; out AError: string): Boolean;
var
  ProjectDir, OutDir, ProjName, CompilerPath, SdccFam, SdccPart: string;
  BoardName, ObjFile, HexFile, ExeName, ElfFile: string;
  Sources: TStringList;
  Args, PostArgs: TStringList;
  I, N: Integer;
  ObjFiles: array of string;
begin
  Result := False;
  ASteps := nil;
  AWorkingDirectory := '';
  AError := '';

  if ATarget.Family = ffPic then
  begin
    ResolveProjectDirs(ATargetPath, ATarget, ProjectDir, OutDir, ProjName);
    if not DirectoryExists(ProjectDir) then
    begin
      AError := 'Pasta do projeto não encontrada: ' + ProjectDir;
      Exit;
    end;
    BoardName := Trim(ATarget.Board);
    if BoardName = '' then BoardName := DefaultBoardForFamily(ffPic);
    if not IsValidFirmwareBoardName(BoardName) then
    begin
      AError := 'Nome de placa inválido (caracteres proibidos ou prefixo "-"): ' + BoardName;
      Exit;
    end;
    if ATarget.SkipCompilerLookup then CompilerPath := ''
    else CompilerPath := FindPicCompiler(ATarget.CustomCompilerPath);

    if IsSdccCompilerPath(CompilerPath) or
      ((CompilerPath = '') and IsSdccCompilerPath(ATarget.SimulatedCompilerName)) then
    begin
      Sources := TStringList.Create;
      try
        CollectFilesByExt(ProjectDir, ['.c'], Sources);
        if Sources.Count = 0 then
        begin
          AError := 'Nenhum arquivo .c encontrado em ' + ProjectDir;
          Exit;
        end;
        if not TryGetPicSdccFlags(BoardName, SdccFam, SdccPart) then
        begin
          AError := 'Placa PIC desconhecida para SDCC: ' + BoardName +
            '. Use uma placa 16F ou 18F (ex.: 16F877A, 18F4550).';
          Exit;
        end;
        if (CompilerPath = '') and not ATarget.SkipCompilerLookup then
        begin
          AError := 'Compilador ausente: sdcc não encontrado.';
          Exit;
        end;
        if CompilerPath = '' then CompilerPath := ATarget.SimulatedCompilerName;
        if not ATarget.SkipCompilerLookup then ForceDirectories(OutDir);
        AWorkingDirectory := ProjectDir;
        HexFile := IncludeTrailingPathDelimiter(OutDir) + ProjName + '.hex';

        SetLength(ObjFiles, Sources.Count);
        SetLength(ASteps, Sources.Count + 1);
        for I := 0 to Sources.Count - 1 do
        begin
          ObjFile := IncludeTrailingPathDelimiter(OutDir) +
            ChangeFileExt(ExtractFileName(Sources[I]), '.rel');
          ObjFiles[I] := ObjFile;
          ASteps[I].Executable := CompilerPath;
          SetLength(ASteps[I].Arguments, 6);
          ASteps[I].Arguments[0] := '-c';
          ASteps[I].Arguments[1] := SdccFam;
          ASteps[I].Arguments[2] := SdccPart;
          ASteps[I].Arguments[3] := '--use-non-free';
          ASteps[I].Arguments[4] := Sources[I];
          ASteps[I].Arguments[5] := '-o';
          SetLength(ASteps[I].Arguments, 7);
          ASteps[I].Arguments[6] := ObjFile;
        end;
        N := Sources.Count;
        ASteps[N].Executable := CompilerPath;
        SetLength(ASteps[N].Arguments, 3 + Sources.Count + 2);
        ASteps[N].Arguments[0] := SdccFam;
        ASteps[N].Arguments[1] := SdccPart;
        ASteps[N].Arguments[2] := '--use-non-free';
        for I := 0 to Sources.Count - 1 do
          ASteps[N].Arguments[3 + I] := ObjFiles[I];
        ASteps[N].Arguments[3 + Sources.Count] := '-o';
        ASteps[N].Arguments[4 + Sources.Count] := HexFile;
        Result := (not ATarget.SkipCompilerLookup) or
          (ATarget.SimulatedCompilerName <> '');
        if ATarget.SkipCompilerLookup then
        begin
          AError := 'Compilador ausente: sdcc (simulação de passos).';
          Result := False;
        end;
        Exit;
      finally
        Sources.Free;
      end;
    end;
  end;

  Args := TStringList.Create;
  PostArgs := TStringList.Create;
  try
    if not PrepareFirmwareBuild(ATargetPath, ATarget, ExeName,
      AWorkingDirectory, Args, AError) then Exit;
    SetLength(ASteps, 1);
    ASteps[0].Executable := ExeName;
    SetLength(ASteps[0].Arguments, Args.Count);
    for I := 0 to Args.Count - 1 do ASteps[0].Arguments[I] := Args[I];

    if ATarget.Family = ffArm then
    begin
      ElfFile := '';
      for I := 0 to Args.Count - 2 do
        if Args[I] = '-o' then ElfFile := Args[I + 1];
      if (ElfFile <> '') and PrepareArmObjcopyCommand(ExeName, ElfFile,
        ChangeFileExt(ElfFile, '.hex'), ExeName, PostArgs) then
      begin
        SetLength(ASteps, 2);
        ASteps[1].Executable := ExeName;
        SetLength(ASteps[1].Arguments, PostArgs.Count);
        for I := 0 to PostArgs.Count - 1 do ASteps[1].Arguments[I] := PostArgs[I];
      end;
    end;
    Result := True;
  finally
    PostArgs.Free;
    Args.Free;
  end;
end;

procedure GetBoardMcuAndClock(AFamily: TMNoteFirmwareFamily;
  const ABoard: string; out AMcu: string; out AClockHz: Int64);
var
  B: string;
begin
  AMcu := '';
  AClockHz := 0;
  B := LowerCase(Trim(ABoard));
  case AFamily of
    ffAvr:
      begin
        if (B = 'arduino:avr:uno') or (B = 'arduino:avr:nano') or (B = 'uno') or (B = 'nano') then
        begin
          AMcu := 'atmega328p';
          AClockHz := 16000000;
        end
        else if (B = 'arduino:avr:mega') or (B = 'mega') then
        begin
          AMcu := 'atmega2560';
          AClockHz := 16000000;
        end
        else if (B = 'arduino:avr:leonardo') or (B = 'arduino:avr:micro') or
                (B = 'leonardo') or (B = 'micro') then
        begin
          AMcu := 'atmega32u4';
          AClockHz := 16000000;
        end;
      end;
    ffEsp32:
      begin
        if (B = 'esp32:esp32:esp32') or (B = 'esp32:esp32:esp32cam') or
           (B = 'esp32') or (B = 'esp32cam') then
        begin
          AMcu := 'esp32';
          AClockHz := 240000000;
        end
        else if (B = 'esp32:esp32:esp32s3') or (B = 'esp32s3') then
        begin
          AMcu := 'esp32s3';
          AClockHz := 240000000;
        end
        else if (B = 'esp32:esp32:esp32s2') or (B = 'esp32s2') then
        begin
          AMcu := 'esp32s2';
          AClockHz := 240000000;
        end
        else if (B = 'esp32:esp32:esp32c3') or (B = 'esp32c3') then
        begin
          AMcu := 'esp32c3';
          AClockHz := 160000000;
        end
        else if (B = 'esp32:esp32:esp32c6') or (B = 'esp32c6') then
        begin
          AMcu := 'esp32c6';
          AClockHz := 160000000;
        end;
      end;
    ffArm:
      begin
        if B = 'stm32f103c8' then
        begin
          AMcu := 'stm32f103c8';
          AClockHz := 72000000;
        end
        else if B = 'stm32f401cc' then
        begin
          AMcu := 'stm32f401cc';
          AClockHz := 84000000;
        end
        else if B = 'rp2040' then
        begin
          AMcu := 'rp2040';
          AClockHz := 125000000;
        end
        else if B = 'samd21' then
        begin
          AMcu := 'samd21g18a';
          AClockHz := 48000000;
        end;
      end;
    ffPic:
      begin
        if (B = '16f877a') or (B = 'pic16f877a') then
        begin
          AMcu := 'pic16f877a';
          AClockHz := 20000000;
        end
        else if (B = '18f4550') or (B = 'pic18f4550') then
        begin
          AMcu := 'pic18f4550';
          AClockHz := 48000000;
        end
        else if (B = '16f628a') or (B = 'pic16f628a') then
        begin
          AMcu := 'pic16f628a';
          AClockHz := 20000000;
        end;
      end;
  end;
end;

function ResolveFirmwareImagePath(const ATargetPath: string;
  const ATarget: TMNoteFirmwareTarget; out AFullImagePath,
  ARelImagePath: string): Boolean;
var
  ProjectDir, OutDir, ProjName, TargetStem, Candidate, Rel: string;
  Candidates: TStringList;
  I: Integer;

  function TryPick(const AFileName: string): Boolean;
  var
    Full: string;
  begin
    Full := IncludeTrailingPathDelimiter(OutDir) + AFileName;
    Result := (AFileName <> '') and FileExists(Full);
    if Result then
      Candidate := Full;
  end;

begin
  Result := False;
  AFullImagePath := '';
  ARelImagePath := '';
  ResolveProjectDirs(ATargetPath, ATarget, ProjectDir, OutDir, ProjName);
  if not DirectoryExists(OutDir) then Exit;

  TargetStem := '';
  if FileExists(Trim(ATargetPath)) then
    TargetStem := ChangeFileExt(ExtractFileName(Trim(ATargetPath)), '');

  Candidate := '';
  case ATarget.Family of
    ffAvr:
      begin
        if not TryPick(ProjName + '.ino.hex') then
          if not TryPick(ProjName + '.hex') then
            if (TargetStem = '') or ((not TryPick(TargetStem + '.ino.hex')) and (not TryPick(TargetStem + '.hex'))) then
            begin
              Candidates := TStringList.Create;
              try
                CollectFilesByExt(OutDir, ['.hex'], Candidates);
                for I := 0 to Candidates.Count - 1 do
                  if Pos('with_bootloader', LowerCase(ExtractFileName(Candidates[I]))) = 0 then
                  begin
                    Candidate := Candidates[I];
                    Break;
                  end;
              finally
                Candidates.Free;
              end;
            end;
      end;
    ffEsp32:
      begin
        if not TryPick(ProjName + '.ino.bin') then
          if not TryPick(ProjName + '.bin') then
            if (TargetStem = '') or ((not TryPick(TargetStem + '.ino.bin')) and (not TryPick(TargetStem + '.bin'))) then
            begin
              Candidates := TStringList.Create;
              try
                CollectFilesByExt(OutDir, ['.bin'], Candidates);
                for I := 0 to Candidates.Count - 1 do
                  if (Pos('bootloader', LowerCase(ExtractFileName(Candidates[I]))) = 0) and
                     (Pos('partitions', LowerCase(ExtractFileName(Candidates[I]))) = 0) then
                  begin
                    Candidate := Candidates[I];
                    Break;
                  end;
              finally
                Candidates.Free;
              end;
            end;
      end;
  else
    begin
      if not TryPick(ProjName + '.hex') then
        if (TargetStem = '') or (not TryPick(TargetStem + '.hex')) then
        begin
          Candidates := TStringList.Create;
          try
            CollectFilesByExt(OutDir, ['.hex'], Candidates);
            if Candidates.Count > 0 then
              Candidate := Candidates[0];
          finally
            Candidates.Free;
          end;
        end;
    end;
  end;

  if (Candidate = '') or (not FileExists(Candidate)) then Exit;
  AFullImagePath := ExpandFileName(Candidate);
  Rel := ExtractRelativePath(IncludeTrailingPathDelimiter(ProjectDir), AFullImagePath);
  ARelImagePath := StringReplace(Rel, '\', '/', [rfReplaceAll]);
  Result := True;
end;

procedure SetOrReplaceString(AObj: TJSONObject; const AKey, AVal: string);
var
  Idx: Integer;
begin
  Idx := AObj.IndexOfName(AKey);
  if Idx >= 0 then
    AObj.Delete(Idx);
  AObj.Add(AKey, AVal);
end;

procedure SetOrReplaceInt64(AObj: TJSONObject; const AKey: string; AVal: Int64);
var
  Idx: Integer;
begin
  Idx := AObj.IndexOfName(AKey);
  if Idx >= 0 then
    AObj.Delete(Idx);
  AObj.Add(AKey, AVal);
end;

function WriteFirmwareManifest(const ATargetPath: string;
  const ATarget: TMNoteFirmwareTarget; out AManifestPath,
  AError: string): Boolean;
var
  ProjectDir, OutDir, ProjName, FullImg, RelImg, BoardName, Mcu: string;
  TmpManifestPath: string;
  ClockHz: Int64;
  SL: TStringList;
  ExistingData: TJSONData;
  Root: TJSONObject;
begin
  Result := False;
  AError := '';
  ResolveProjectDirs(ATargetPath, ATarget, ProjectDir, OutDir, ProjName);
  AManifestPath := IncludeTrailingPathDelimiter(ProjectDir) + 'firmware.msfw.json';

  if not ResolveFirmwareImagePath(ATargetPath, ATarget, FullImg, RelImg) then
  begin
    AError := 'Imagem de firmware não encontrada em ' + OutDir;
    Exit;
  end;

  Root := nil;
  if FileExists(AManifestPath) then
  begin
    SL := TStringList.Create;
    ExistingData := nil;
    try
      try
        SL.LoadFromFile(AManifestPath, TEncoding.UTF8);
        ExistingData := GetJSON(SL.Text);
        if ExistingData is TJSONObject then
        begin
          Root := TJSONObject(ExistingData);
          ExistingData := nil;
        end;
      except
      end;
    finally
      ExistingData.Free;
      SL.Free;
    end;
  end;

  if Root = nil then
    Root := TJSONObject.Create;

  BoardName := Trim(ATarget.Board);
  if BoardName = '' then BoardName := DefaultBoardForFamily(ATarget.Family);
  GetBoardMcuAndClock(ATarget.Family, BoardName, Mcu, ClockHz);

  TmpManifestPath := AManifestPath + '.tmp';
  SL := TStringList.Create;
  try
    try
      SetOrReplaceString(Root, 'format', 'multisuite-firmware');
      SetOrReplaceInt64(Root, 'version', 1);
      SetOrReplaceString(Root, 'family', FirmwareFamilyToStr(ATarget.Family));
      SetOrReplaceString(Root, 'mcu', Mcu);
      SetOrReplaceInt64(Root, 'clock_hz', ClockHz);
      SetOrReplaceString(Root, 'image', RelImg);
      if Root.IndexOfName('board') < 0 then
        Root.Add('board', '');
      if Root.IndexOfName('ref') < 0 then
        Root.Add('ref', '');

      SL.WriteBOM := False;
      SL.Text := Root.AsJSON;
      SL.SaveToFile(TmpManifestPath, TEncoding.UTF8);
      if FileExists(AManifestPath) and (not DeleteFile(AManifestPath)) then
      begin
        AError := 'Não foi possível substituir o manifesto de firmware existente: ' + AManifestPath;
        if FileExists(TmpManifestPath) then DeleteFile(TmpManifestPath);
        Exit;
      end;
      if not RenameFile(TmpManifestPath, AManifestPath) then
      begin
        AError := 'Não foi possível renomear o manifesto temporário para: ' + AManifestPath;
        if FileExists(TmpManifestPath) then DeleteFile(TmpManifestPath);
        Exit;
      end;
      Result := True;
    except
      on E: Exception do
      begin
        AError := 'Falha ao gravar manifesto de firmware: ' + E.Message;
        if FileExists(TmpManifestPath) then
          try DeleteFile(TmpManifestPath); except end;
      end;
    end;
  finally
    SL.Free;
    Root.Free;
  end;
end;

end.
