program laserart;

{ LaserArt - editor de arte para laser da suite MultiSuite.
  Parametros: --project <pasta> --file <arquivo> (contrato MultiSuite) ou
  apenas o caminho de um .lart/.svg/.png/.jpg/.bmp. }

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Forms, Classes, Dialogs, SysUtils, laserart_main, multisuite_context, multisuite_taskpanel, multisuite_taskrefs;

{$R *.res}

var
  F: TLaserArtForm;
  C: TSuiteContext;
  Inputs: TStringList;
  I: Integer;
begin
  RequireDerivedFormResource := False;
  Application.Title := 'LaserArt';
  Application.Initialize;
  C := ReadSuiteContext;
  Application.CreateForm(TLaserArtForm, F);
  F.ProjectRoot := C.ProjectRoot;
  if (C.FileName <> '') and FileExists(C.FileName) then
    F.OpenFile(C.FileName)
  else if (ParamCount > 0) and (Copy(ParamStr(1), 1, 2) <> '--') and FileExists(ParamStr(1)) then
    F.OpenFile(ParamStr(1))
  else if C.NewFileName<>'' then
  begin
    Inputs:=TStringList.Create;
    try
      try
        SuiteTaskInputs(C.TaskFile,['.svg'],Inputs,True);
        for I:=0 to Inputs.Count-1 do F.ImportFile(Inputs[I]);
      except on E:Exception do ShowMessage(E.Message); end;
    finally Inputs.Free; end;
  end;
  ShowSuiteTaskPanel(F, C.TaskFile);
  Application.Run;
end.
