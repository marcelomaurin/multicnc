program check_multiscan_stl;
{$mode objfpc}{$H+}
uses SysUtils,multiphysics_stl,multiphysics_mesh;
var M:TFEMMesh; R:TSTLInspection;
begin
  M:=TFEMMesh.Create;
  try R:=InspectSTL(ParamStr(1),M); Writeln('triangulos=',R.Triangles,' fechado=',R.Closed,' volume_m3=',R.Volume:0:9,' ',R.Message);
    if not R.Closed or (R.Volume<=0) then Halt(1);
  finally M.Free; end;
end.
