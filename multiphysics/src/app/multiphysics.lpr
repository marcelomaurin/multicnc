program multiphysics;
{$mode objfpc}{$H+}
uses Interfaces, Forms, multiphysics_main, multisuite_context, multisuite_taskpanel;
var
  F: TMultiPhysicsForm;
  C: TSuiteContext;
begin
  Application.Initialize;
  C := ReadSuiteContext;
  Application.CreateForm(TMultiPhysicsForm, F);
  F.Caption := ContextCaption(F.Caption, C);
  ShowSuiteTaskPanel(F, C.TaskFile); F.Show;
  Application.Run;
end.
