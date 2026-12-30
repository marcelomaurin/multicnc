program multiscan3d;
{$mode objfpc}{$H+}
uses {$ifdef unix}cthreads,{$endif} Interfaces,Forms,SysUtils,multiscan3d_i18n,multiscan3d_job,multiscan3d_main,multisuite_context;
{$R *.res}
var F:TMultiScanForm; ExitCode:Integer; C:TSuiteContext;
begin
  if RunScanCommand(ExitCode) then Halt(ExitCode);
  Application.Title:='MultiScan3D';
  Application.Initialize;
  Application.CreateForm(TMultiScanForm,F);
  if (ParamCount>=2) and (ParamStr(1)='--capture-ui') then begin F.CaptureUI(ParamStr(2)); Halt(0); end;
  C:=ReadSuiteContext; if (C.FileName<>'') and SameText(ExtractFileExt(C.FileName),'.mscan') then F.OpenExisting(ExtractFileDir(C.FileName));
  Application.Run;
end.