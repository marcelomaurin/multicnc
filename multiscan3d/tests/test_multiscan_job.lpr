program test_multiscan_job;
{$mode objfpc}{$H+}
uses SysUtils,Classes,multiscan3d_job;
var S,T:TScanSettings; G:TGUID; D:string; Failed:Boolean; I:Integer;
procedure Check(B:Boolean; const Msg:string);
begin Inc(I); if not B then begin Writeln('FAIL ',Msg); Halt(1); end; Writeln('OK ',Msg); end;
begin
  CreateGUID(G); D:=IncludeTrailingPathDelimiter(GetTempDir)+'multiscan-job-'+GUIDToString(G);
  S:=Default(TScanSettings); S.DeviceIndex:=0; S.Direction:=1; S.VoxelMM:=8; S.MarkerConfirmed:=True;
  S.Cal.FX:=525; S.Cal.FY:=525; S.Cal.CX:=319.5; S.Cal.CY:=239.5; S.Cal.AxisZ:=900; S.Cal.MinMM:=800; S.Cal.MaxMM:=1000; S.Cal.DeltaMM:=20;
  SaveSettings(D,S); T:=LoadSettings(D); Check((T.Cal.MinMM=800) and (T.Cal.MaxMM=1000) and (T.Cal.AxisZ=900) and T.MarkerConfirmed,'configuracao persistente');
  Failed:=False; try SaveSettings(D,S); except Failed:=True; end; Check(Failed,'nao sobrescreve projeto existente');
  S.Cal.MinMM:=100; Failed:=False; try SaveSettings(D+'-bad',S); except Failed:=True; end;
  Check(Failed and not DirectoryExists(D+'-bad'),'recusa faixa invalida');
  S.Cal.MinMM:=800; S.MarkerConfirmed:=False; Failed:=False; try SaveSettings(D+'-marker',S); except Failed:=True; end;
  Check(Failed and not DirectoryExists(D+'-marker'),'exige referencia unica');
  S:=Default(TScanSettings); S.Automatic:=True; S.DeviceIndex:=0; S.Cal.MinMM:=800; S.Cal.MaxMM:=1000; S.Cal.DeltaMM:=20;
  SaveSettings(D+'-auto',S); T:=LoadSettings(D+'-auto');
  Check(T.Automatic and (T.Cal.FX=0) and (T.Direction=0) and (T.VoxelMM=0),'modo automatico sem parametros manuais');
  JobLog(D,'teste'); Check(FileExists(D+PathDelim+'scan.log'),'log persistente');
  Writeln('PASS MultiScan3D Job (',I,' verificacoes)');
end.