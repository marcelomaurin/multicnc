program test_simucnc_view;
{$mode objfpc}{$H+}
uses Interfaces, Forms, Graphics, SysUtils, aimarlinsimulator, multicnc_print3d_view;
type TRenderView=class(TPrint3DView)
  procedure Render(Bitmap:TBitmap);
end;
procedure TRenderView.Render(Bitmap:TBitmap);
begin RenderScene(Bitmap.Canvas);end;
var F:TForm; V:TRenderView; M:TAIMarlinSimulator; B:TBitmap; I:Integer; A,C:TAIMarlinPosition; Seg:TPrintSegment;
procedure Save(const Name:string);
begin
  B.SetSize(V.Width,V.Height); V.Render(B); B.SaveToFile(Name);
end;
begin
  Application.Initialize;
  F:=TForm.CreateNew(nil);B:=TBitmap.Create;
  try
    F.SetBounds(0,0,850,600);V:=TRenderView.Create(F);V.Parent:=F;V.SetBounds(0,0,850,600);
    F.HandleNeeded;V.HandleNeeded;
    M:=TAIMarlinSimulator.Create(F);M.OnMotion:=@V.AddMotion;
    Save('tests/lib/view_empty.bmp');
    M.Receive('G1 X100 Y100 Z10 F600'+#10);
    M.Advance(1);
    if (V.CurrentPosition.X<=0) or (V.CurrentPosition.X>=100) then raise Exception.Create('No intermediate movement');
    Save('tests/lib/view_moving.bmp');
    if V.SegmentCount<>0 then raise Exception.Create('Travel deposited material');
    for I:=1 to 20 do M.Advance(1);
    if Abs(V.CurrentPosition.X-100)>0.01 then raise Exception.Create('Wrong final nozzle position');
    M.Receive('M104 S200'+#10);
    for I:=1 to 120 do M.Advance(1);
    M.Receive('G90'+#10+'G1 X60 Y60 Z0.2 F6000'+#10);M.Advance(2);
    for I:=1 to 15 do begin
      M.Receive(Format('G1 X160 Y60 E%d F3000',[I*4-3])+#10+
        Format('G1 X160 Y160 E%d',[I*4-2])+#10+
        Format('G1 X60 Y160 E%d',[I*4-1])+#10+
        Format('G1 X60 Y60 E%d',[I*4])+#10+
        'G91'+#10+'G1 Z1'+#10+'G90'+#10);
      M.Advance(10);
    end;
    if V.SegmentCount=0 then raise Exception.Create('Extrusion invisible');
    Save('tests/lib/view_print.bmp');
    V.TopView;Save('tests/lib/view_top.bmp');
    V.ResetView;V.ShowFrame:=True;Save('tests/lib/view_frame.bmp');
    V.ClearPrint;
    if V.SegmentCount<>0 then raise Exception.Create('Clear failed');
    Writeln('PASS: intermediate movement, final nozzle position and five rendered views');

    V.MachineKind:=smkRouter; V.SetBuildVolume(300,180,45); V.StockTop:=20;
    FillChar(A,SizeOf(A),0); A.X:=40; A.Y:=40; A.Z:=15;
    C:=A; C.X:=80;
    V.AddCutMotion(A,C,300,False);
    if Abs(V.StockHeightAt(60,40)-15)>0.01 then raise Exception.Create('Router stock height not carved');
    if Abs(V.StockHeightAt(60,80)-20)>0.01 then raise Exception.Create('Router changed untouched area');
    V.AddCutMotion(A,C,0,False);
    if V.CrashCount<>0 then raise Exception.Create('False collision in already cleared channel');
    V.StockTop:=12;
    if Abs(V.StockTop-20)>0.01 then raise Exception.Create('Work zero rebuilt physical stock');
    if Abs(V.StockHeightAt(60,40)-15)>0.01 then raise Exception.Create('Work zero erased the cut');
    A.X:=100; A.Y:=90; A.Z:=25; C:=A; C.Z:=10;
    V.AddCutMotion(A,C,0,False);
    if V.CrashCount<>1 then raise Exception.Create('Missed vertical entry with spindle off');
    V.AddCutMotion(C,A,0,False);
    if V.CrashCount<>1 then raise Exception.Create('Vertical withdrawal counted as collision');
    A.X:=120; A.Y:=100; A.Z:=24; C:=A; C.X:=150; C.Z:=16;
    V.AddCutMotion(A,C,0,True);
    if V.CrashCount<>2 then raise Exception.Create('Missed diagonal entry with spindle off');
    Save('tests/lib/view_router_stock.bmp');
    V.SetBuildVolume(250,160,40);
    if (V.SegmentCount<>0) or (V.CrashCount<>0) then raise Exception.Create('Volume change retained stale stock');
    if Abs(V.StockHeightAt(60,40)-V.StockTop)>0.01 then raise Exception.Create('New stock not initialized');
    Writeln('PASS: router stock removal, preserved work zero, true/false collision and new volume');

    V.MachineKind:=smkLaser; FillChar(A,SizeOf(A),0); C:=A; C.X:=20;
    V.AddLaserMotion(A,C,0);
    if V.SegmentCount<>0 then raise Exception.Create('Laser marked without power');
    V.AddLaserMotion(A,C,400);
    if V.SegmentCount<>1 then raise Exception.Create('Laser did not mark with power');
    Seg:=V.Segment(0);
    if Seg.Kind<>sgLaser then raise Exception.Create('Wrong laser segment kind');
    Save('tests/lib/view_laser.bmp');
    Writeln('PASS: laser material mark only with power');
  finally B.Free;F.Free;end;
end.
