program routerpcb;

{ RouterPCB - fresagem de placas de circuito impresso na CNC Router: isolacao,
  furacao, recorte e nivelamento a partir da pasta Gerber + Excellon do
  MakePCB. Gera G-code para o MultiCNC (modo CNC Router).

  Uso: routerpcb [--file <pasta_ou_arquivo>] | routerpcb <pasta_ou_arquivo> }

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Classes, Dialogs, SysUtils, Forms, routerpcb_main, multisuite_context, multisuite_taskpanel, multisuite_taskrefs;

{$R *.res}

var
  F: TRouterPCBForm;
  C: TSuiteContext;
  Inputs: TStringList;
  FN: string;
begin
  RequireDerivedFormResource := False;
  Application.Title := 'RouterPCB';
  Application.Initialize;
  C := ReadSuiteContext;
  FN := C.FileName;
  if (FN = '') and (ParamCount >= 1) and (Copy(ParamStr(1), 1, 2) <> '--') then
    FN := ExpandFileName(ParamStr(1));
  Application.CreateForm(TRouterPCBForm, F);
  F.Caption := ContextCaption(F.Caption, C);
  if (FN <> '') and (FileExists(FN) or DirectoryExists(FN)) then F.OpenFile(FN)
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
