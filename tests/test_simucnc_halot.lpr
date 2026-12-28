program test_simucnc_halot;
{$mode objfpc}{$H+}
uses Classes, SysUtils, Math, fpjson, jsonparser, multisuite_cxdlp, multisuite_resin_catalog,
  multicnc_resin_net, simucnc_halot, simucnc_halot_server,
  multicnc_resin_job, multicnc_resin_export, multislicer_mesh, multislicer_pipeline, multislicer_resin;
procedure Check(OK:Boolean; const Msg:string);
begin if not OK then raise Exception.Create(Msg); end;
function Fixture(const Model:string; Large:Boolean=False):TBytes;
var F:TCxdlpFile; Gray:TBytes; I:Integer;
begin
  F:=Default(TCxdlpFile); F.Printer:=Model;
  if Large then begin F.ResX:=1024; F.ResY:=1024; end
  else begin F.ResX:=10; F.ResY:=10; end;
  F.BedX:=120; F.BedY:=60; F.BedZ:=160; F.LayerHeight:=0.05; F.BottomLayers:=1;
  F.Params.BottomExposure:=20; F.Params.Exposure:=2; F.Params.BottomLightOff:=1; F.Params.LightOff:=1;
  F.Params.BottomLiftHeight:=5; F.Params.LiftHeight:=5; F.Params.BottomLiftSpeed:=60;
  F.Params.LiftSpeed:=60; F.Params.RetractSpeed:=120;
  F.LightPWM:=255; F.BottomLightPWM:=255; F.PrintTime:=50;
  F.PreviewSmall.Width:=2; F.PreviewSmall.Height:=2; SetLength(F.PreviewSmall.Pixels,12);
  F.PreviewLarge:=F.PreviewSmall;
  SetLength(Gray,F.ResX*F.ResY);
  for I:=0 to High(Gray) do if Odd(I) then Gray[I]:=255;
  SetLength(F.Layers,3);
  for I:=0 to 2 do F.Layers[I]:=CxdlpEncodeRle7(@Gray[0],Length(Gray));
  Result:=CxdlpBytes(F);
end;
procedure TestLocal;
var J:THalotSimJob; S:THalotSimSession; D,B:TBytes; R:string; Failed:Boolean; L:THalotSimLayer;
begin
  D:=Fixture('HALOT-R6'); J:=THalotSimJob.Create; S:=THalotSimSession.Create;
  try
    J.Load(D);
    Check(J.Count=3,'layers');
    Check((J.ResX=10) and (J.ResY=10),'resolution');
    L:=J.Layer(0); Check(L.LitPixels=50,'lit pixels');
    B:=J.Pixels(0); Check(Length(B)=100,'decoded count');
    Check(Abs(J.Seconds-(20+1+7.5+2*(2+1+7.5)))<0.01,'estimated timing');
    Check(Abs(J.Seconds-J.SecondsHeader)/J.SecondsHeader<=0.02,'synthetic file timing tolerance');
    B:=Copy(D); B[High(B)]:=B[High(B)] xor 1;
    Failed:=False; try J.Load(B); except Failed:=True; end; Check(Failed,'bad CRC accepted');
    B:=Fixture('OTHER-R6'); Failed:=False; try J.Load(B); except Failed:=True; end; Check(Failed,'other model accepted');
    S.Connected;
    R:=S.Command('{"cmd":"GET_PRINT_STATUS","token":"wrong"}'); Check(Pos('TOKEN_ERROR',R)>0,'wrong token accepted');
    R:=S.Command('{"cmd":"GET_PRINT_STATUS","token":"'+HalotToken(HALOT_SIM_PASSWORD,True)+'"}');
    Check(Pos('PRINT_GENERAL',R)>0,'valid token rejected');
    R:=S.Command('{"cmd":"START_FILE","filename":"part.cxdlpv4","key":"'+HalotUploadKey(D)+
      '","offset":"0","size":"'+IntToStr(Length(D))+'"}');
    Check(S.State=hsReceiving,'not receiving after START_FILE');
    R:=S.Binary(QtCompress(D,0,Length(D)));
    Check((S.State=hsReady) and (S.Job.Count=3),'file not ready');
    R:=S.Command('{"cmd":"START_PRINT","filename":"part.cxdlpv4","token":"'+HalotToken(HALOT_SIM_PASSWORD,True)+'"}');
    Check(S.State=hsPrinting,'not printing');
    S.Speed:=100; S.TogglePause; S.Advance(1); Check(S.Elapsed=0,'paused clock advanced');
    S.TogglePause; S.Advance(1); Check(S.State=hsFinished,'100x clock');
    S.Fault:=hfNoSpace; R:=S.Command('{"cmd":"START_FILE","filename":"part.cxdlpv4","size":"1000","offset":"0"}');
    Check(S.State=hsRejected,'no-space accepted');
    Writeln('PASS HALOT-R6 job CRC/model/layers, local protocol, pause, rate, disk fault');
  finally S.Free; J.Free; end;
end;
{ CN4: use the real MultiSlicer slicing and MultiCNC native export pipeline.
  Compare the simulator to the original slicer report, not a hand-set header. }
procedure TestSlicerTiming;
var Mesh:TMesh; Sl:TResinSlicer; Settings:TResinSettings; Rep:TResinReport;
    Job:TResinJob; M:TResinModel; K:Integer; Base,ZipFN,NativeFN,Err,Msg:string;
    FS:TFileStream; D:TBytes; J:THalotSimJob; Difference:Double;
begin
  Base:=GetTempFileName(GetTempDir(False),'halot');
  ZipFN:=Base+'.zip'; NativeFN:=Base+'.cxdlpv4';
  Mesh:=TMesh.Create; Sl:=TResinSlicer.Create; J:=THalotSimJob.Create;
  try
    K:=FindResinModel('Creality','HALOT-R6');
    Check(K>=0,'HALOT-R6 missing in catalog');
    M:=RESIN_MODELS[K];
    Settings:=ResinSettingsFor(M,RESIN_MATERIALS[0]);
    Settings.Supports:=False; Settings.JobName:='simucnc-timing';
    Settings.LayerHeight:=0.05; Settings.BottomLayers:=2;
    Settings.AntiAlias:=1;
    AddBox(Mesh,40,30,0,42,32,0.30);
    Rep:=Sl.SliceToZip(Mesh,Settings,ZipFN);
    Check((Rep.Layers>Settings.BottomLayers) and (Rep.Seconds>0),
      'slicer report must include bottom and normal layers');
    Check(LoadResinJob(ZipFN,Job,Err),'load slicer ZIP: '+Err);
    Check(ResinCanExport(M),'native HALOT export unavailable');
    Msg:=ExportResinJob(Job,M,NativeFN,nil); Writeln(Msg);
    FS:=TFileStream.Create(NativeFN,fmOpenRead);
    try
      Check(FS.Size>0,'native file empty');
      SetLength(D,FS.Size); FS.ReadBuffer(D[0],Length(D));
    finally FS.Free; end;
    J.Load(D);
    Check((J.Count=Rep.Layers) and (J.ResX=M.ResX) and (J.ResY=M.ResY),
      'native layer count or resolution differs from slicer');
    Difference:=100*Abs(J.Seconds-Rep.Seconds)/Rep.Seconds;
    Writeln(Format('MultiSlicer %.3f s; native header %d s; SimuCNC %.3f s; difference %.3f%%; layers %d',
      [Rep.Seconds,J.SecondsHeader,J.Seconds,Difference,J.Count]));
    Check(Difference<=2.0,'simulator timing differs more than 2% from MultiSlicer');
    Check(Abs(J.SecondsHeader-Rep.Seconds)<=Max(0.5,Rep.Seconds*0.02),
      'native header timing differs from MultiSlicer');
    Writeln('PASS CN4 real MultiSlicer ZIP/native HALOT-R6 timing <= 2%');
  finally
    J.Free; Sl.Free; Mesh.Free;
    DeleteFile(NativeFN); DeleteFile(ZipFN); DeleteFile(Base);
  end;
end;
procedure Serve;
var S:THalotSimServer; StartAt,Last:QWord;
begin
  S:=THalotSimServer.Create;
  try
    if FindCmdLineSwitch('drop') then S.Session.Fault:=hfDropHalf;
    if FindCmdLineSwitch('slow') then S.Session.Fault:=hfSlow;
    if FindCmdLineSwitch('busy') then S.Session.Fault:=hfBusy;
    Check(S.Start(18188),'listen: '+S.LastError);
    Writeln('READY 127.0.0.1:18188'); Flush(Output);
    StartAt:=GetTickCount64; Last:=StartAt;
    repeat
      S.Poll; S.Session.Advance((GetTickCount64-Last)/1000); Last:=GetTickCount64;
      if S.Session.State=hsPrinting then
      begin Writeln('PRINTING ',S.Session.FileName); Flush(Output); S.Session.Speed:=100; end;
      if S.Session.State=hsDropped then
      begin Writeln('DROPPED ',S.Session.Received,'/',S.Session.Expected); Flush(Output); end;
      if S.Session.State=hsFinished then
      begin Writeln('FINISHED'); Flush(Output); Break; end;
      Sleep(2);
    until GetTickCount64-StartAt>90000;
  finally S.Free; end;
end;
procedure Client;
var D:TBytes; F:TFileStream; Settings:TResinNetSettings; Msg:string; Failed,Drop:Boolean;
begin
  Drop:=FindCmdLineSwitch('drop'); D:=Fixture('HALOT-R6',Drop);
  F:=TFileStream.Create('halot-test.cxdlpv4',fmCreate);
  try F.WriteBuffer(D[0],Length(D)); finally F.Free; end;
  try
    Settings:=DefaultResinNetSettings; Settings.Link:=rlHalot;
    Settings.Host:='127.0.0.1:18188'; Settings.Password:=HALOT_SIM_PASSWORD;
    Settings.StartPrint:=True; Settings.TimeoutMs:=2000; Failed:=False;
    try Msg:=ResinSendFile(Settings,'halot-test.cxdlpv4'); Writeln(Msg); except
      on E:Exception do begin Failed:=True; Writeln('Transfer error: ',E.Message); end;
    end;
    Check(Failed=Drop,'MultiCNC transfer result incorrect');
    Writeln('PASS real MultiCNC HALOT client (drop=',Drop,')');
  finally DeleteFile('halot-test.cxdlpv4'); end;
end;
begin
  if FindCmdLineSwitch('server') then Serve
  else if FindCmdLineSwitch('client') then Client
  else if FindCmdLineSwitch('slicer') then TestSlicerTiming
  else TestLocal;
end.
