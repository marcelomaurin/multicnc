program makerouter;

{ MakeRouter - projeto e usinagem de madeira na CNC Router (desenho, percursos,
  simulacao e G-code com zero virtual para o MultiCNC).

  Uso: makerouter [--file <projeto.mrouter>] | makerouter <projeto.mrouter> }

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Classes, Dialogs, SysUtils, Forms, makerouter_main, multisuite_context, multisuite_taskpanel, multisuite_taskrefs;

{$R *.res}

var
  F: TMakeRouterForm;
  C: TSuiteContext;
  FN: string;
  Inputs: TStringList;
  I: Integer;
begin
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
