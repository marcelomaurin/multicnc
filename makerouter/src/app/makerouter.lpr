program makerouter;

{ MakeRouter - projeto e usinagem de madeira na CNC Router (desenho, percursos,
  simulacao e G-code com zero virtual para o MultiCNC).

  Uso: makerouter [--file <projeto.mrouter>] | makerouter <projeto.mrouter> }

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Classes, Dialogs, SysUtils, Forms, makerouter_main,
  makerouter_project, makerouter_gcode, multisuite_context, multisuite_taskpanel, multisuite_taskrefs;

{$R *.res}

function TryHeadlessExport: Boolean;
var
  I: Integer;
  OutDir, InFile, BaseName: string;
  Proj: TMRProject;
  Progs: TMRPrograms;
  Files: TStringList;
begin
  Result := False;
  OutDir := '';
  InFile := '';
  I := 1;
  while I <= ParamCount do
  begin
    if (ParamStr(I) = '--export') and (I < ParamCount) then
    begin
      Inc(I);
      OutDir := ExpandFileName(ParamStr(I));
    end
    else if Copy(ParamStr(I), 1, 2) <> '--' then
      InFile := ExpandFileName(ParamStr(I));
    Inc(I);
  end;
  if OutDir = '' then Exit;
  Result := True;
  if (InFile = '') or not FileExists(InFile) then
  begin
    if IsConsole then WriteLn(StdErr, 'Uso: makerouter --export <pasta> <arquivo.mrouter>');
    Halt(1);
  end;
  Proj := TMRProject.Create;
  try
    Proj.LoadFromFile(InFile);
    Progs := MRBuildPrograms(Proj, False, 'MakeRouter');
    try
      BaseName := ChangeFileExt(ExtractFileName(InFile), '');
      Files := MRSavePrograms(Progs, OutDir, BaseName);
      try
        if IsConsole then
          for I := 0 to Files.Count - 1 do
            WriteLn(Files[I]);
      finally
        Files.Free;
      end;
    finally
      Progs.Free;
    end;
  finally
    Proj.Free;
  end;
end;

var
  F: TMakeRouterForm;
  C: TSuiteContext;
  FN: string;
  Inputs: TStringList;
  I: Integer;
begin
  if TryHeadlessExport then Exit;
  RequireDerivedFormResource := False;
  Application.Title := 'MakeRouter';
  Application.Initialize;
  C := ReadSuiteContext;
  FN := C.FileName;
  if (FN = '') and (ParamCount >= 1) and (Copy(ParamStr(1), 1, 2) <> '--') then
    FN := ExpandFileName(ParamStr(1));
  Application.CreateForm(TMakeRouterForm, F);
  F.Caption := ContextCaption(F.Caption, C);
  if (FN <> '') and FileExists(FN) then F.OpenFile(FN)
  else if C.NewFileName<>'' then
  begin
    Inputs:=TStringList.Create;
    try
      try
        SuiteTaskInputs(C.TaskFile,['.dxf','.svg','.rart'],Inputs,True);
        for I:=0 to Inputs.Count-1 do F.ImportVectors(Inputs[I]);
      except on E:Exception do ShowMessage(E.Message); end;
      F.SetTaskTarget(C.NewFileName);
    finally Inputs.Free; end;
  end;
  ShowSuiteTaskPanel(F, C.TaskFile); F.Show;
  Application.Run;
end.
