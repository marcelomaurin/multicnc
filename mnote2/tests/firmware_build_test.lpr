program firmware_build_test;

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Forms, Controls, ComCtrls, SysUtils, Classes, FileUtil,
  fpjson, jsonparser,
  mnote_firmware_build, mnote_process_service, mnote_build_service,
  mnote_diagnostics, mnote_problems_panel;

type
  TNavCapture = class
  public
    FileName: string;
    Line: Integer;
    Called: Boolean;
    procedure OnNavigate(const AFileName: string;
      ALine, AColumn, ALength: Integer);
  end;

procedure TNavCapture.OnNavigate(const AFileName: string;
  ALine, AColumn, ALength: Integer);
begin
  Called := True;
  FileName := AFileName;
  Line := ALine;
end;

var
  TotalChecks: Integer = 0;
  FailedChecks: Integer = 0;

procedure Check(ACondition: Boolean; const AName: string);
begin
  Inc(TotalChecks);
  if ACondition then
    WriteLn('PASS: ', AName)
  else
  begin
    Inc(FailedChecks);
    WriteLn('FAIL: ', AName);
  end;
end;

function MakeTempDir(const APrefix: string): string;
begin
  Result := IncludeTrailingPathDelimiter(GetTempDir) + APrefix + '_' +
    IntToStr(GetTickCount64) + '_' + IntToStr(Random(10000));
  ForceDirectories(Result);
end;

procedure WriteDummyFile(const AFileName, AContent: string);
var
  SL: TStringList;
begin
  SL := TStringList.Create;
  try
    SL.Text := AContent;
    SL.SaveToFile(AFileName);
  finally
    SL.Free;
  end;
end;

function LastNonEmptyLine(const AFileName: string): string;
var
  Lines: TStringList;
  I: Integer;
begin
  Result := '';
  if not FileExists(AFileName) then Exit;
  Lines := TStringList.Create;
  try
    Lines.LoadFromFile(AFileName);
    for I := Lines.Count - 1 downto 0 do
      if Trim(Lines[I]) <> '' then
        Exit(Trim(Lines[I]));
  finally
    Lines.Free;
  end;
end;

function FindSampleSketch: string;
var
  C1, C2: string;
begin
  C1 := ExpandFileName(ExtractFilePath(ParamStr(0)) +
    '..\..\..\multiphysics\tests\data\placa_teste\placa_teste.ino');
  if FileExists(C1) then Exit(C1);
  C2 := ExpandFileName(IncludeTrailingPathDelimiter(GetCurrentDir) +
    'multiphysics\tests\data\placa_teste\placa_teste.ino');
  if FileExists(C2) then Exit(C2);
  Result := '';
end;

procedure TestAvrRealCompile;
var
  SrcSample, TempRoot, SketchDir, OutDir, TmpDir: string;
  ExePath, WorkDir, ErrText, HexFile, LastLine: string;
  Args: TStringList;
  Target: TMNoteFirmwareTarget;
  Proc: TMNoteProcessService;
  Ok: Boolean;
begin
  SrcSample := FindSampleSketch;
  Check(FileExists(SrcSample), 'AVR sample placa_teste.ino resolved relatively');

  TempRoot := MakeTempDir('mnote_avr_ok');
  SketchDir := IncludeTrailingPathDelimiter(TempRoot) + 'placa_teste';
  OutDir := IncludeTrailingPathDelimiter(TempRoot) + 'out';
  TmpDir := IncludeTrailingPathDelimiter(TempRoot) + 'tmp';
  ForceDirectories(SketchDir);
  if SrcSample <> '' then
    CopyFile(SrcSample, IncludeTrailingPathDelimiter(SketchDir) + 'placa_teste.ino');

  FillChar(Target, SizeOf(Target), 0);
  Target.Family := ffAvr;
  Target.Board := 'arduino:avr:uno';
  Target.OutputDir := OutDir;
  Target.BuildDir := TmpDir;

  Args := TStringList.Create;
  Proc := TMNoteProcessService.Create;
  try
    Ok := PrepareFirmwareBuild(SketchDir, Target, ExePath, WorkDir, Args, ErrText);
    Check(Ok and (ErrText = ''), 'PrepareFirmwareBuild AVR returns True');
    Check(FileExists(ExePath), 'arduino-cli executable found');

    Ok := Proc.Execute(ExePath, Args, WorkDir, 180000);
    Check(Ok and (Proc.ExitCode = 0), 'AVR compile succeeds (exit=' + IntToStr(Proc.ExitCode) + ') ' +
      Proc.LastError + ' ' + Copy(Proc.StdErr, 1, 400));

    HexFile := IncludeTrailingPathDelimiter(OutDir) + 'placa_teste.ino.hex';
    Check(FileExists(HexFile), 'AVR .hex output file exists');
    LastLine := LastNonEmptyLine(HexFile);
    Check(LastLine = ':00000001FF',
      'AVR .hex ends with :00000001FF (got: ' + LastLine + ')');
  finally
    Proc.Free;
    Args.Free;
    DeleteDirectory(TempRoot, False);
  end;
end;

procedure TestIntentionalCompileErrorAndClick;
var
  TempRoot, SketchDir, SketchFile, OutDir, TmpDir: string;
  ExePath, WorkDir, ErrText, CombinedOut: string;
  Args, SketchLines: TStringList;
  Target: TMNoteFirmwareTarget;
  Proc: TMNoteProcessService;
  Form: TForm;
  ListView: TListView;
  Panel: TMNoteProblemsPanel;
  Nav: TNavCapture;
begin
  TempRoot := MakeTempDir('mnote_avr_err');
  SketchDir := IncludeTrailingPathDelimiter(TempRoot) + 'erro_sketch';
  OutDir := IncludeTrailingPathDelimiter(TempRoot) + 'out';
  TmpDir := IncludeTrailingPathDelimiter(TempRoot) + 'tmp';
  ForceDirectories(SketchDir);
  SketchFile := IncludeTrailingPathDelimiter(SketchDir) + 'erro_sketch.ino';

  SketchLines := TStringList.Create;
  try
    SketchLines.Add('void setup() {');
    SketchLines.Add('  int ok = 1;');
    SketchLines.Add('  identificador_inexistente = 42;');
    SketchLines.Add('}');
    SketchLines.Add('void loop() {}');
    SketchLines.SaveToFile(SketchFile);
  finally
    SketchLines.Free;
  end;

  FillChar(Target, SizeOf(Target), 0);
  Target.Family := ffAvr;
  Target.Board := 'arduino:avr:uno';
  Target.OutputDir := OutDir;
  Target.BuildDir := TmpDir;

  Args := TStringList.Create;
  Proc := TMNoteProcessService.Create;
  Form := TForm.CreateNew(nil);
  ListView := TListView.Create(Form);
  Panel := TMNoteProblemsPanel.Create(Form);
  Nav := TNavCapture.Create;
  try
    ListView.Parent := Form;
    ListView.ViewStyle := vsReport;
    Panel.OnNavigate := @Nav.OnNavigate;
    Panel.Initialize(Form, ListView);

    Check(PrepareFirmwareBuild(SketchDir, Target, ExePath, WorkDir, Args, ErrText),
      'PrepareFirmwareBuild for error sketch returns True');
    Check((not Proc.Execute(ExePath, Args, WorkDir, 180000)) and
      (Proc.ExitCode <> 0), 'Intentional error sketch fails compilation');

    CombinedOut := Proc.StdOut + LineEnding + Proc.StdErr;
    Panel.ParseBuildOutput(CombinedOut, 'Build');
    Check(ListView.Items.Count > 0, 'Problems panel lists error item');
    if ListView.Items.Count > 0 then
    begin
      Form.Show;
      Application.ProcessMessages;
      ListView.Selected := ListView.Items[0];
      Application.ProcessMessages;
      if Assigned(ListView.OnClick) then
        ListView.OnClick(ListView);
    end;
    Check(Nav.Called and (Nav.Line = 3) and
      (Pos('erro_sketch.ino', Nav.FileName) > 0),
      'Clicking error navigates to erro_sketch.ino line 3 (got line=' +
      IntToStr(Nav.Line) + ' file=' + Nav.FileName + ')');
  finally
    Nav.Free;
    Form.Free;
    Proc.Free;
    Args.Free;
    DeleteDirectory(TempRoot, False);
  end;
end;

procedure TestUserCompilerPath;
var
  TempRoot, FakeCli, IniPath, ExePath, WorkDir, ErrText: string;
  Args: TStringList;
  Target: TMNoteFirmwareTarget;
  Ok: Boolean;
begin
  TempRoot := MakeTempDir('mnote_custom_cli');
  FakeCli := IncludeTrailingPathDelimiter(TempRoot) + 'meu_compilador.exe';
  IniPath := IncludeTrailingPathDelimiter(TempRoot) + 'compilers.ini';
  WriteDummyFile(FakeCli, 'dummy');
  SaveFirmwareCompilerPath(ffAvr, FakeCli, IniPath);
  Check(LoadFirmwareCompilerPath(ffAvr, IniPath) = FakeCli,
    'Custom compiler path persisted and loaded per family');

  Args := TStringList.Create;
  try
    FillChar(Target, SizeOf(Target), 0);
    Target.Family := ffAvr;
    Target.Board := 'arduino:avr:uno';
    Target.CustomCompilerPath := FakeCli;
    Ok := PrepareFirmwareBuild(TempRoot, Target, ExePath, WorkDir, Args, ErrText);
    Check(Ok and (ExePath = ExpandFileName(FakeCli)),
      'Existing user compiler path is used before auto-detection');

    Target.CustomCompilerPath := IncludeTrailingPathDelimiter(TempRoot) +
      'nao_existe.exe';
    Ok := PrepareFirmwareBuild(TempRoot, Target, ExePath, WorkDir, Args, ErrText);
    Check((not Ok) and
      (Pos('Compilador configurado não encontrado', ErrText) > 0),
      'Non-existent user compiler path fails without silent fallback');
  finally
    Args.Free;
    DeleteDirectory(TempRoot, False);
  end;
end;

procedure TestArmCommandsAndValidation;
var
  TempRoot, EmptyDir, NoLdDir, ArmDir, FakeBinDir, FakeGcc, FakeObjcopy: string;
  ExePath, WorkDir, ErrText: string;
  ObjcopyExe: string;
  Args, ObjArgs: TStringList;
  Target: TMNoteFirmwareTarget;
  Ok: Boolean;
  Boards: array[0..3] of string = (
    'stm32f103c8', 'stm32f401cc', 'rp2040', 'samd21'
  );
  ExpectedCpus: array[0..3] of string = (
    '-mcpu=cortex-m3', '-mcpu=cortex-m4',
    '-mcpu=cortex-m0plus', '-mcpu=cortex-m0plus'
  );
  I: Integer;
begin
  TempRoot := MakeTempDir('mnote_arm');
  EmptyDir := IncludeTrailingPathDelimiter(TempRoot) + 'empty';
  NoLdDir := IncludeTrailingPathDelimiter(TempRoot) + 'nold';
  ArmDir := IncludeTrailingPathDelimiter(TempRoot) + 'arm_proj';
  FakeBinDir := IncludeTrailingPathDelimiter(TempRoot) + 'arm_bin';
  ForceDirectories(EmptyDir);
  ForceDirectories(NoLdDir);
  ForceDirectories(ArmDir);
  ForceDirectories(FakeBinDir);

  WriteDummyFile(IncludeTrailingPathDelimiter(NoLdDir) + 'main.c', 'int main(){return 0;}');
  WriteDummyFile(IncludeTrailingPathDelimiter(ArmDir) + 'a_startup.c', 'void Reset_Handler(){}');
  WriteDummyFile(IncludeTrailingPathDelimiter(ArmDir) + 'b_main.c', 'int main(){return 0;}');
  WriteDummyFile(IncludeTrailingPathDelimiter(ArmDir) + 'linker.ld', 'MEMORY{}');
  {$IFDEF WINDOWS}
  FakeGcc := IncludeTrailingPathDelimiter(FakeBinDir) + 'arm-none-eabi-gcc.exe';
  FakeObjcopy := IncludeTrailingPathDelimiter(FakeBinDir) + 'arm-none-eabi-objcopy.exe';
  {$ELSE}
  FakeGcc := IncludeTrailingPathDelimiter(FakeBinDir) + 'arm-none-eabi-gcc';
  FakeObjcopy := IncludeTrailingPathDelimiter(FakeBinDir) + 'arm-none-eabi-objcopy';
  {$ENDIF}
  WriteDummyFile(FakeGcc, 'dummy');
  WriteDummyFile(FakeObjcopy, 'dummy');

  Args := TStringList.Create;
  ObjArgs := TStringList.Create;
  try
    { Empty project }
    FillChar(Target, SizeOf(Target), 0);
    Target.Family := ffArm;
    Target.Board := 'stm32f103c8';
    Target.SkipCompilerLookup := True;
    Ok := PrepareFirmwareBuild(EmptyDir, Target, ExePath, WorkDir, Args, ErrText);
    Check((not Ok) and (Pos('Nenhum arquivo .c encontrado', ErrText) > 0),
      'ARM empty project refuses without inventing main.c');

    { Missing linker script }
    Ok := PrepareFirmwareBuild(NoLdDir, Target, ExePath, WorkDir, Args, ErrText);
    Check((not Ok) and (Pos('Script de ligação (.ld) não encontrado', ErrText) > 0),
      'ARM without .ld script refuses with clear message');

    { Unknown board }
    Target.Board := 'placa_desconhecida';
    Ok := PrepareFirmwareBuild(ArmDir, Target, ExePath, WorkDir, Args, ErrText);
    Check((not Ok) and (Pos('Placa ARM desconhecida', ErrText) > 0),
      'Unknown ARM board is rejected');

    { Each supported ARM board + two sources + .elf + objcopy .hex }
    for I := Low(Boards) to High(Boards) do
    begin
      Target.Board := Boards[I];
      Ok := PrepareFirmwareBuild(ArmDir, Target, ExePath, WorkDir, Args, ErrText);
      Check((not Ok) and (Pos('arm-none-eabi-gcc', ErrText) > 0) and
        (Args.IndexOf(ExpectedCpus[I]) >= 0) and
        (Args.IndexOf('-c') < 0) and
        (Pos('a_startup.c', Args.Text) > 0) and
        (Pos('b_main.c', Args.Text) > 0) and
        (Pos('linker.ld', Args.Text) > 0) and
        (Pos('.elf', Args.Text) > 0),
        'ARM ' + Boards[I] + ' uses ' + ExpectedCpus[I] +
        ', all sources, .ld and .elf');
    end;

    Check(PrepareArmObjcopyCommand(FakeGcc,
      'out.elf', 'out.hex', ObjcopyExe, ObjArgs) and
      (ObjcopyExe = FakeObjcopy) and
      (ObjArgs.IndexOf('-O') >= 0) and (ObjArgs.IndexOf('ihex') >= 0),
      'ARM objcopy command finds existing objcopy and produces ihex .hex from .elf');
    if FindDefaultExecutablePath({$IFDEF WINDOWS}'arm-none-eabi-objcopy.exe'{$ELSE}'arm-none-eabi-objcopy'{$ENDIF}) = '' then
      Check(not PrepareArmObjcopyCommand(IncludeTrailingPathDelimiter(TempRoot) + 'missing' + PathDelim + 'arm-none-eabi-gcc.exe',
        'out.elf', 'out.hex', ObjcopyExe, ObjArgs),
        'ARM objcopy returns False when objcopy does not exist');
  finally
    ObjArgs.Free;
    Args.Free;
    DeleteDirectory(TempRoot, False);
  end;
end;

procedure TestPicCommandsAndValidation;
var
  TempRoot, EmptyDir, PicDir, ExePath, WorkDir, ErrText: string;
  Args: TStringList;
  Target: TMNoteFirmwareTarget;
  Ok: Boolean;
begin
  TempRoot := MakeTempDir('mnote_pic');
  EmptyDir := IncludeTrailingPathDelimiter(TempRoot) + 'empty';
  PicDir := IncludeTrailingPathDelimiter(TempRoot) + 'pic_proj';
  ForceDirectories(EmptyDir);
  ForceDirectories(PicDir);

  WriteDummyFile(IncludeTrailingPathDelimiter(PicDir) + 'main.c', 'void main(){}');
  WriteDummyFile(IncludeTrailingPathDelimiter(PicDir) + 'utils.c', 'int helper(){return 1;}');

  Args := TStringList.Create;
  try
    { Empty project }
    FillChar(Target, SizeOf(Target), 0);
    Target.Family := ffPic;
    Target.Board := '16F877A';
    Target.SkipCompilerLookup := True;
    Ok := PrepareFirmwareBuild(EmptyDir, Target, ExePath, WorkDir, Args, ErrText);
    Check((not Ok) and (Pos('Nenhum arquivo .c encontrado', ErrText) > 0),
      'PIC empty project refuses without inventing main.c');

    { XC8 command with two sources }
    Target.SimulatedCompilerName := 'xc8-cc';
    Ok := PrepareFirmwareBuild(PicDir, Target, ExePath, WorkDir, Args, ErrText);
    Check((not Ok) and (Pos('xc8', ErrText) > 0) and
      (Args.IndexOf('-mcpu=16F877A') >= 0) and
      (Args.IndexOf('-mpic14') < 0) and
      (Pos('main.c', Args.Text) > 0) and
      (Pos('utils.c', Args.Text) > 0),
      'PIC XC8 command includes -mcpu=16F877A and all .c sources');

    { SDCC 16F877A }
    Target.SimulatedCompilerName := 'sdcc';
    Target.Board := '16F877A';
    Ok := PrepareFirmwareBuild(PicDir, Target, ExePath, WorkDir, Args, ErrText);
    Check((not Ok) and (Args.IndexOf('-mpic14') >= 0) and
      (Args.IndexOf('-p16f877a') >= 0) and
      (Args.IndexOf('-mcpu=16F877A') < 0) and
      (Pos('main.c', Args.Text) > 0) and
      (Pos('utils.c', Args.Text) > 0),
      'PIC SDCC 16F877A uses -mpic14 -p16f877a and all .c sources');

    { SDCC 18F4550 }
    Target.Board := '18F4550';
    Ok := PrepareFirmwareBuild(PicDir, Target, ExePath, WorkDir, Args, ErrText);
    Check((not Ok) and (Args.IndexOf('-mpic16') >= 0) and
      (Args.IndexOf('-p18f4550') >= 0),
      'PIC SDCC 18F4550 uses -mpic16 -p18f4550');
  finally
    Args.Free;
    DeleteDirectory(TempRoot, False);
  end;
end;

procedure TestCancelBuild;
var
  SrcSample, TempRoot, SketchDir, OutDir, TmpDir, ErrText: string;
  Target: TMNoteFirmwareTarget;
  Svc: TMNoteBuildService;
  Started: Boolean;
  Waited: Integer;
begin
  SrcSample := FindSampleSketch;
  TempRoot := MakeTempDir('mnote_cancel');
  SketchDir := IncludeTrailingPathDelimiter(TempRoot) + 'placa_teste';
  OutDir := IncludeTrailingPathDelimiter(TempRoot) + 'out';
  TmpDir := IncludeTrailingPathDelimiter(TempRoot) + 'tmp';
  ForceDirectories(SketchDir);
  if SrcSample <> '' then
    CopyFile(SrcSample, IncludeTrailingPathDelimiter(SketchDir) + 'placa_teste.ino');

  FillChar(Target, SizeOf(Target), 0);
  Target.Family := ffAvr;
  Target.Board := 'arduino:avr:uno';
  Target.OutputDir := OutDir;
  Target.BuildDir := TmpDir;

  Svc := TMNoteBuildService.Create;
  try
    Started := Svc.StartFirmware(SketchDir, Target, ErrText);
    Check(Started, 'StartFirmware starts async build for cancel test');
    if Started then
    begin
      Sleep(150);
      Svc.Cancel;
      Waited := 0;
      while Svc.Running and (Waited < 5000) do
      begin
        CheckSynchronize(50);
        Inc(Waited, 50);
      end;
      Check(not Svc.Running, 'Cancelled firmware build stops promptly');
    end;
  finally
    Svc.Free;
    DeleteDirectory(TempRoot, False);
  end;
end;

procedure TestM3SdccMultiSourceAndManifest;
var
  TempRoot, PicDir, SketchDir, OutDir, TmpDir, WorkDir, ErrText, SrcSample: string;
  ManifestPath, Mcu, FullImg, RelImg: string;
  ClockHz: Int64;
  Target: TMNoteFirmwareTarget;
  Steps: TMNoteBuildSteps;
  Ok, HasCompileC1, HasCompileC2, HasLink: Boolean;
  I: Integer;
  Svc: TMNoteBuildService;
  SL: TStringList;
  Data: TJSONData;
  Obj: TJSONObject;
  Waited: Integer;
begin
  { 1. SDCC com dois fontes: 2 passos com -c + 1 passo de link }
  TempRoot := MakeTempDir('mnote_m3');
  PicDir := IncludeTrailingPathDelimiter(TempRoot) + 'pic_multi';
  ForceDirectories(PicDir);
  WriteDummyFile(IncludeTrailingPathDelimiter(PicDir) + 'a.c', 'void f(){}');
  WriteDummyFile(IncludeTrailingPathDelimiter(PicDir) + 'b.c', 'void main(){}');
  FillChar(Target, SizeOf(Target), 0);
  Target.Family := ffPic;
  Target.Board := '16F877A';
  Target.SkipCompilerLookup := True;
  Target.SimulatedCompilerName := 'sdcc';
  PrepareFirmwareBuildSteps(PicDir, Target, WorkDir, Steps, ErrText);
  HasCompileC1 := (Length(Steps) = 3) and (Length(Steps[0].Arguments) > 0) and
    (Steps[0].Arguments[0] = '-c') and (Pos('.c', Steps[0].Arguments[4]) > 0);
  HasCompileC2 := (Length(Steps) = 3) and (Length(Steps[1].Arguments) > 0) and
    (Steps[1].Arguments[0] = '-c') and (Pos('.c', Steps[1].Arguments[4]) > 0);
  HasLink := (Length(Steps) = 3) and (Length(Steps[2].Arguments) >= 6) and
    (Pos('.rel', Steps[2].Arguments[3]) > 0) and (Pos('.rel', Steps[2].Arguments[4]) > 0) and
    (Pos('.hex', Steps[2].Arguments[6]) > 0);
  Check(HasCompileC1 and HasCompileC2 and HasLink,
    'M3 SDCC com dois fontes gera 2 passos -c e 1 passo de link');

  { 2. Mapeamento mcu / clock_hz }
  GetBoardMcuAndClock(ffAvr, 'arduino:avr:uno', Mcu, ClockHz);
  Check((Mcu = 'atmega328p') and (ClockHz = 16000000), 'M3 uno -> atmega328p 16 MHz');
  GetBoardMcuAndClock(ffAvr, 'arduino:avr:nano', Mcu, ClockHz);
  Check((Mcu = 'atmega328p') and (ClockHz = 16000000), 'M3 nano -> atmega328p 16 MHz');
  GetBoardMcuAndClock(ffAvr, 'arduino:avr:mega', Mcu, ClockHz);
  Check(Mcu = 'atmega2560', 'M3 mega -> atmega2560');
  GetBoardMcuAndClock(ffAvr, 'arduino:avr:leonardo', Mcu, ClockHz);
  Check(Mcu = 'atmega32u4', 'M3 leonardo -> atmega32u4');
  GetBoardMcuAndClock(ffAvr, 'arduino:avr:desconhecida', Mcu, ClockHz);
  Check(Mcu = '', 'M3 placa fora da lista deixa mcu vazio');
  GetBoardMcuAndClock(ffEsp32, 'esp32:esp32:esp32', Mcu, ClockHz);
  Check((Mcu = 'esp32') and (ClockHz = 240000000), 'M3 esp32 -> esp32 240 MHz');
  GetBoardMcuAndClock(ffArm, 'stm32f103c8', Mcu, ClockHz);
  Check((Mcu = 'stm32f103c8') and (ClockHz = 72000000), 'M3 stm32f103c8 -> 72 MHz');
  GetBoardMcuAndClock(ffPic, '16F877A', Mcu, ClockHz);
  Check((Mcu = 'pic16f877a') and (ClockHz = 20000000), 'M3 16F877A -> pic16f877a 20 MHz');

  { 2b. Board flag/shell injection rejected }
  FillChar(Target, SizeOf(Target), 0);
  Target.Family := ffAvr;
  Target.Board := '-flag-injection;whoami';
  Target.SkipCompilerLookup := True;
  Check((not PrepareFirmwareBuild(PicDir, Target, FullImg, WorkDir, nil, ErrText)) and
        (Pos('Nome de placa inválido', ErrText) > 0),
        'Board com flag/metacaracteres rejeitada');

  { 2c. WriteFirmwareManifest preserva chaves customizadas }
  OutDir := IncludeTrailingPathDelimiter(PicDir) + 'build';
  ForceDirectories(OutDir);
  WriteDummyFile(IncludeTrailingPathDelimiter(OutDir) + 'pic_multi.hex', ':00000001FF');
  ManifestPath := IncludeTrailingPathDelimiter(PicDir) + 'firmware.msfw.json';
  WriteDummyFile(ManifestPath, '{"board":"b.mpcb","ref":"U1","custom_tag":"keep_me","custom_num":42}');
  FillChar(Target, SizeOf(Target), 0);
  Target.Family := ffPic;
  Target.Board := '16F877A';
  Target.OutputDir := OutDir;
  Check(WriteFirmwareManifest(PicDir, Target, ManifestPath, ErrText),
    'WriteFirmwareManifest PIC com chaves customizadas: ' + ErrText);
  SL := TStringList.Create;
  Data := nil;
  try
    SL.LoadFromFile(ManifestPath, TEncoding.UTF8);
    Data := GetJSON(SL.Text);
    Obj := TJSONObject(Data);
    Check((Obj.Get('mcu', '') = 'pic16f877a') and
          (Obj.Get('clock_hz', 0) = 20000000) and
          (Obj.Get('board', '') = 'b.mpcb') and
          (Obj.Get('ref', '') = 'U1') and
          (Obj.Get('custom_tag', '') = 'keep_me') and
          (Obj.Get('custom_num', 0) = 42),
          'WriteFirmwareManifest preservou chaves customizadas e preencheu mcu/clock_hz');
  finally
    Data.Free;
    SL.Free;
  end;

  { 3. Compilar Uno em caminho com espaco e acento + preservar board/ref }
  SrcSample := FindSampleSketch;
  if (SrcSample <> '') and (FindArduinoCli('') <> '') then
  begin
    SketchDir := IncludeTrailingPathDelimiter(TempRoot) + 'Projeto Ação';
    OutDir := IncludeTrailingPathDelimiter(SketchDir) + 'build';
    TmpDir := IncludeTrailingPathDelimiter(TempRoot) + 'tmp';
    ForceDirectories(SketchDir);
    CopyFile(SrcSample, IncludeTrailingPathDelimiter(SketchDir) + 'Projeto Ação.ino');
    ManifestPath := IncludeTrailingPathDelimiter(SketchDir) + 'firmware.msfw.json';
    WriteDummyFile(ManifestPath,
      '{"format":"multisuite-firmware","version":1,"family":"avr","mcu":"atmega328p",' +
      '"clock_hz":16000000,"image":"antigo.hex","board":"minha_placa.mpcb","ref":"IC2"}');

    FillChar(Target, SizeOf(Target), 0);
    Target.Family := ffAvr;
    Target.Board := 'arduino:avr:uno';
    Target.OutputDir := OutDir;
    Target.BuildDir := TmpDir;

    Svc := TMNoteBuildService.Create;
    try
      Ok := Svc.StartFirmware(SketchDir, Target, ErrText);
      Check(Ok, 'M3 StartFirmware Uno com espaco e acento inicia: ' + ErrText);
      if Ok then
      begin
        Waited := 0;
        while Svc.Running and (Waited < 120000) do
        begin
          CheckSynchronize(50);
          Inc(Waited, 50);
        end;
        Check(not Svc.Running, 'M3 build Uno terminou');
      end;
    finally
      Svc.Free;
    end;

    Check(FileExists(ManifestPath), 'M3 gravou firmware.msfw.json');
    SL := TStringList.Create;
    Data := nil;
    try
      SL.LoadFromFile(ManifestPath, TEncoding.UTF8);
      Data := GetJSON(SL.Text);
      Obj := TJSONObject(Data);
      RelImg := Obj.Get('image', '');
      FullImg := IncludeTrailingPathDelimiter(SketchDir) +
        StringReplace(RelImg, '/', DirectorySeparator, [rfReplaceAll]);
      Check((Obj.Get('format', '') = 'multisuite-firmware') and
        (Obj.Get('version', 0) = 1) and
        (Obj.Get('family', '') = 'avr') and
        (Obj.Get('mcu', '') = 'atmega328p') and
        (Obj.Get('clock_hz', 0) = 16000000) and
        (Pos('\', RelImg) = 0) and
        (Pos('with_bootloader', RelImg) = 0) and
        (Obj.Get('board', '') = 'minha_placa.mpcb') and
        (Obj.Get('ref', '') = 'IC2') and
        FileExists(FullImg),
        'M3 JSON valido, image relativa com /, sem bootloader, board/ref preservados e arquivo existe');
    finally
      Data.Free;
      SL.Free;
    end;

    { 4. Compilar com erro nao atualiza o firmware.msfw.json }
    WriteDummyFile(IncludeTrailingPathDelimiter(SketchDir) + 'Projeto Ação.ino',
      'void setup() { erro_proposital } void loop() {}');
    WriteDummyFile(ManifestPath, '{"image":"marcador_anterior.hex"}');
    Svc := TMNoteBuildService.Create;
    try
      Ok := Svc.StartFirmware(SketchDir, Target, ErrText);
      if Ok then
      begin
        Waited := 0;
        while Svc.Running and (Waited < 120000) do
        begin
          CheckSynchronize(50);
          Inc(Waited, 50);
        end;
      end;
    finally
      Svc.Free;
    end;
    SL := TStringList.Create;
    try
      SL.LoadFromFile(ManifestPath, TEncoding.UTF8);
      Check(Pos('marcador_anterior.hex', SL.Text) > 0,
        'M3 falha na compilacao nao atualiza firmware.msfw.json');
    finally
      SL.Free;
    end;
  end;
  DeleteDirectory(TempRoot, False);
end;

begin
  Randomize;
  Application.Initialize;
  TestAvrRealCompile;
  TestIntentionalCompileErrorAndClick;
  TestUserCompilerPath;
  TestArmCommandsAndValidation;
  TestPicCommandsAndValidation;
  TestCancelBuild;
  TestM3SdccMultiSourceAndManifest;

  WriteLn(Format('Firmware Build Tests: checks=%d falhas=%d',
    [TotalChecks, FailedChecks]));
  if FailedChecks > 0 then
    Halt(1);
end.
