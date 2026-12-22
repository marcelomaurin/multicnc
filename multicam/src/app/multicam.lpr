program multicam;
{$mode objfpc}{$H+}
uses Interfaces,Forms,multicam_main,multisuite_context, multisuite_taskpanel;
{$R *.res}
var F:TMultiCAMForm;C:TSuiteContext;
begin Application.Initialize;C:=ReadSuiteContext;Application.CreateForm(TMultiCAMForm, F);F.Caption:=ContextCaption(F.Caption,C);F.Hint:='Projeto: '+C.ProjectRoot+' | Arquivo: '+C.FileName;F.ShowHint:=True;F.ApplyTask(C);ShowSuiteTaskPanel(F, C.TaskFile); F.Show;Application.Run;end.
