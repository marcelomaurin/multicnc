program multislicer;
{$mode objfpc}{$H+}
{ MultiSlicer. Linha de comando:
    multislicer [--project <pasta>] [--file <modelo>] [modelo.stl ...]
  --file vem do contexto da suite; arquivos .stl/.obj/.3mf soltos entram todos na mesa; um .mslice abre o projeto;
  .gcode abre na previa de camadas e .ctb/.cbddlp na etapa de resina
  (abrir varios pelo Explorer ou arrastar para o executavel). }
uses {$IFDEF UNIX}cthreads,{$ENDIF} Interfaces,Forms,Classes,SysUtils,Dialogs,multislicer_main,multisuite_context, multisuite_taskpanel, multisuite_taskrefs;
{$R *.res}   { icone e versao (VersionInfo do .lpi) }
var F:TMultiSlicerForm;C:TSuiteContext;I:Integer;P,Ext:string; Inputs:TStringList;
procedure TryOpen(const FN:string);
begin try if SameText(ExtractFileExt(FN),'.mslice') then F.OpenProject(FN) else F.OpenFile(FN);except on E:Exception do ShowMessage(E.Message);end;end;
begin
  Application.Initialize;C:=ReadSuiteContext;
  Application.CreateForm(TMultiSlicerForm, F);
  F.Caption:=ContextCaption(F.Caption,C);
  F.Hint:='Projeto: '+C.ProjectRoot+' | Arquivo: '+C.FileName;F.ShowHint:=True;
  if C.FileName<>'' then TryOpen(C.FileName)
  else if C.NewFileName<>'' then
  begin
    Inputs:=TStringList.Create;
    try
      try
        SuiteTaskInputs(C.TaskFile,['.stl','.obj','.3mf'],Inputs,True);
        for I:=0 to Inputs.Count-1 do TryOpen(Inputs[I]);
      except on E:Exception do ShowMessage(E.Message); end;
      F.SetTaskTarget(C.NewFileName);
    finally Inputs.Free; end;
  end;
  I:=1;
  while I<=ParamCount do begin
    P:=ParamStr(I);
    if SameText(P,'--file')or SameText(P,'--project')or SameText(P,'--new')or SameText(P,'--task')then Inc(I)
    else begin Ext:=LowerCase(ExtractFileExt(P));if((Ext='.mslice')or(SlicerFileKind(P)>0))and FileExists(P)then TryOpen(ExpandFileName(P));end;
    Inc(I);
  end;
  ShowSuiteTaskPanel(F, C.TaskFile); F.Show;Application.Run;
end.
