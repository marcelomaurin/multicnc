program laserpcb;
{$mode objfpc}{$H+}
uses Interfaces, Classes, Dialogs, SysUtils, Forms, laserpcb_main, multisuite_context, multisuite_taskpanel, multisuite_taskrefs;

{$R *.res}

var
  F: TLaserPCBForm;
  C: TSuiteContext;
  Inputs: TStringList;
begin
  RequireDerivedFormResource := False;
  Application.Title := 'LaserPCB';
  Application.Initialize;
  C := ReadSuiteContext;
  Application.CreateForm(TLaserPCBForm, F);
  F.Caption := ContextCaption(F.Caption, C);
  F.Hint := 'Projeto: ' + C.ProjectRoot + ' | Arquivo: ' + C.FileName;
  F.ShowHint := True; F.ConfirmUnsaved := True;
  if C.FileName <> '' then F.OpenFile(C.FileName)
  else if (C.NewFileName<>'') and (C.TaskFile<>'') then
  begin
    Inputs:=TStringList.Create;
    try
      try
        SuiteTaskInputs(C.TaskFile,[':gerber'],Inputs);
        if Inputs.Count=1 then F.OpenFile(Inputs[0])
        else if Inputs.Count>1 then ShowMessage('Mais de uma pasta Gerber; selecione a correta manualmente.');
      except on E:Exception do ShowMessage(E.Message); end;
    finally Inputs.Free; end;
  end;
  ShowSuiteTaskPanel(F, C.TaskFile); F.Show;
  Application.Run;
end.
