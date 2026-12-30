program test_multiscan3d;
{$mode objfpc}{$H+}
uses Classes,SysUtils,Math,airgbdscan,aikinect360;
var S:TAIRGBDScan; Cal:TScanCalibration; F,B,L:TScanFrame; M:TScanMesh; Dir:string; I,Checks:Integer; P:TVec3; Done:Boolean; G:TGUID;
procedure Check(Condition:Boolean; const Msg:string);
begin Inc(Checks); if not Condition then begin Writeln('FAIL ',Msg); Halt(1); end; Writeln('OK ',Msg); end;
function SphereFrame(Angle:Double; Timestamp:QWord):TScanFrame;
var X,Y,J:Integer; RX,RY,A,B,C,Disc,Z,LocalX,LocalZ:Double;
begin Result:=TScanFrame.Create(80,60); Result.StampMS:=Timestamp;
  for Y:=0 to 59 do for X:=0 to 79 do begin J:=Y*80+X; RX:=(X-Cal.CX)/Cal.FX; RY:=(Cal.CY-Y)/Cal.FY;
    A:=1+Sqr(RX)+Sqr(RY); B:=-2*Cal.AxisZ; C:=Sqr(Cal.AxisZ)-Sqr(75); Disc:=B*B-4*A*C;
    Result.Depth[J]:=1500; if Disc<0 then Continue;
    Z:=(-B-Sqrt(Disc))/(2*A); Result.Depth[J]:=Round(Z);
    LocalX:=Cos(Angle)*RX*Z-Sin(Angle)*(Z-Cal.AxisZ);
    LocalZ:=Sin(Angle)*RX*Z+Cos(Angle)*(Z-Cal.AxisZ);
    Result.Color[J].R:=Round(127+120*LocalZ/75); Result.Color[J].B:=Round(127+120*LocalX/75); Result.Color[J].G:=70;
  end;
end;
function Background:TScanFrame;
var J:Integer;
begin Result:=TScanFrame.Create(80,60); for J:=0 to High(Result.Depth) do Result.Depth[J]:=1500; end;
begin
  Cal:=Default(TScanCalibration); Cal.FX:=180; Cal.FY:=180; Cal.CX:=39.5; Cal.CY:=29.5; Cal.AxisZ:=900; Cal.MinMM:=800; Cal.MaxMM:=1000; Cal.DeltaMM:=20;
  S:=TAIRGBDScan.Create(nil);
  CreateGUID(G); Dir:=IncludeTrailingPathDelimiter(GetTempDir)+'multiscan-test-'+GUIDToString(G); ForceDirectories(Dir);
  try
    S.Configure(Cal,1); S.SetBackground(Background);
    F:=SphereFrame(0,100); S.Segment(F);
    Check((F.DistanceMM>=800) and (F.DistanceMM<=1000),'distancia e segmentacao');
    Check((F.Profile[0]>0) and (F.Profile[1]>0) and (F.Profile[2]>0),'tres perfis');
    F.SaveRaw(Dir+PathDelim+'frame.rgbd'); L:=TScanFrame.LoadRaw(Dir+PathDelim+'frame.rgbd');
    Check((L.StampMS=F.StampMS) and (L.Depth[2400]=F.Depth[2400]) and (L.Mask[2400]=F.Mask[2400]),'roundtrip RGB-D'); L.Free; F.Free;
    F:=Background; S.Segment(F); Check(F.DistanceMM=0,'fundo nao e peca'); F.Free;
    F:=SphereFrame(0,100); for I:=0 to High(F.Depth) do F.Depth[I]:=700; S.Segment(F); Check(F.DistanceMM=0,'bloqueia fora da faixa'); F.Free;
    P:=ProjectPoint(Cal,40,30,900); Check((Abs(P.X-2.5)<1e-6) and (Abs(P.Y+2.5)<1e-6),'projecao metrificada');
    Done:=False;
    for I:=0 to 60 do begin F:=SphereFrame(2*Pi*I/40,I*200+100); Done:=S.AddFrame(F); if Done then Break; end;
    Writeln('periodo=',S.PeriodSeconds:0:3,' s; RPM=',S.RPM:0:3,'; frames=',S.FrameCount);
    Check(Done and (Abs(S.PeriodSeconds-8)<=0.1),'periodo de rotacao'); Check(Abs(S.RPM-7.5)<0.1,'RPM');
    M:=S.BuildMesh(8);
    try
      Writeln('volume=',M.VolumeMM3:0:1,' mm3; faces=',M.Count,'; sem cor=',M.UnknownFaces);
      Check((M.Count>0) and (M.VolumeMM3>1000000) and (M.VolumeMM3<3000000),'volume plausivel esfera');
      Check(M.UnknownFaces<M.Count,'cor observada');
      M.ExportAll(Dir); S.ExportPoints(Dir+PathDelim+'pontos.ply');
      Check(FileExists(Dir+PathDelim+'modelo.stl') and FileExists(Dir+PathDelim+'modelo.obj') and FileExists(Dir+PathDelim+'modelo.mtl') and FileExists(Dir+PathDelim+'textura.bmp') and FileExists(Dir+PathDelim+'modelo.ply') and FileExists(Dir+PathDelim+'pontos.ply'),'seis formatos exportados');
    finally M.Free; end;
  finally S.Free; end;
  S:=TAIRGBDScan.Create(nil);
  try S.Configure(Cal,1); S.SetBackground(Background);
    for I:=0 to 20 do S.AddFrame(SphereFrame(0,I*200+100));
    Check(S.PeriodSeconds=0,'objeto parado nao retorna volta');
  finally S.Free; end;
  Writeln('PASS MultiScan3D (',Checks,' verificacoes); arquivos: ',Dir);
end.