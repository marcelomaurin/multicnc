program multiphysics;
{$mode objfpc}{$H+}
uses Interfaces, Forms, multiphysics_i18n, multiphysics_main, multisuite_context, multisuite_taskpanel;
{$R *.res}
var
  F: TMultiPhysicsForm;
  C: TSuiteContext;
begin
  Application.Title := 'MultiPhysics';
  Application.Initialize;
  C := ReadSuiteContext;
  Application.CreateForm(TMultiPhysicsForm, F);
  F.Caption := ContextCaption(F.Caption, C);
  ShowSuiteTaskPanel(F, C.TaskFile); F.Show;
  Application.Run;
end.
