program test_simucnc_jog;
{$mode objfpc}{$H+}
uses Interfaces, Forms, SysUtils, StdCtrls, simuform, multicnc_print3d_view,
  multicnc_session, multicnc_types;

type
  TTestErrors = class
    procedure OnException(Sender: TObject; E: Exception);
  end;

var F:simuform.TMainForm; S:TSimulationSession; V:TPrint3DView; C:TListBox;
    Errors:TTestErrors; Stage:string;

procedure TTestErrors.OnException(Sender:TObject; E:Exception);
begin
  Writeln(StdErr,'FAIL test_simucnc_jog [',Stage,']: ',E.ClassName,': ',E.Message);
  Halt(1); { A modal LCL exception dialog must never stall CI. }
end;

procedure Mark(const AStage:string);
begin
  Stage:=AStage;
  Writeln('STEP: ',Stage); Flush(Output);
end;

procedure PumpOnce;
begin
  Application.ProcessMessages;
  if Assigned(S) and S.Connected then begin S.Poll; S.Tick; end;
  Sleep(5);
end;

procedure Check(Condition:Boolean; const Msg:string);
begin
  if not Condition then raise Exception.Create(Msg);
end;

procedure WaitReady;
var Deadline:QWord;
begin
  Deadline:=GetTickCount64+8000;
  repeat
    PumpOnce;
    Check(S.Connected,'Disconnected during boot: '+S.LastError);
    if S.ControllerReady then Exit;
  until GetTickCount64>=Deadline;
  raise Exception.Create('Controller did not become ready: '+S.LastError);
end;

procedure WaitAxis(Axis:TAxis; Target:Double; NeedIntermediate:Boolean);
var Deadline:QWord; Value:Double; Intermediate:Boolean;
begin
  Deadline:=GetTickCount64+8000;
  Intermediate:=False;
  repeat
    PumpOnce;
    Check(S.Connected,'Disconnected during jog: '+S.LastError);
    case Axis of
      axX: Value:=V.CurrentPosition.X;
      axY: Value:=V.CurrentPosition.Y;
      axZ: Value:=V.CurrentPosition.Z;
    else
      raise Exception.Create('Unexpected axis');
    end;
    if (Target>0) and (Value>0.01) and (Value<Target-0.01) then Intermediate:=True;
    if (Abs(Value-Target)<=0.01) and not S.WaitingForReply then
    begin
      Check(not NeedIntermediate or Intermediate,'No intermediate nozzle movement');
      Exit;
    end;
  until GetTickCount64>=Deadline;
  raise Exception.CreateFmt('Jog timeout: position %.3f, expected %.3f; %s',
    [Value,Target,S.LastError]);
end;

procedure Run;
var Deadline:QWord;
begin
  Mark('create simulator and controller');
  Check(FindCmdLineSwitch('tcp'),'Run this test with -tcp (loopback only)');
  DefaultFormatSettings.DecimalSeparator:=',';
  F:=simuform.TMainForm.Create(nil);
  try
    S:=TSimulationSession.Create;
    try
      F.Show;
      V:=TPrint3DView(F.FindComponent('PrinterView'));
      C:=TListBox(F.FindComponent('ReceivedGCode'));
      Check(Assigned(V) and Assigned(C),'Simulator controls missing');
      Mark('connect local Marlin');
      Check(S.Connect(mtPrinter3D,pkMarlin,'127.0.0.1:9000',115200),'Connect failed: '+S.LastError);
      Mark('wait for controller boot');
      WaitReady;
      Mark('jog X');
      Check(S.Jog(axX,10.5,600),'Jog X failed: '+S.LastError);
      WaitAxis(axX,10.5,True);
      Mark('jog Y');
      Check(S.Jog(axY,12.5,600),'Jog Y failed: '+S.LastError);
      WaitAxis(axY,12.5,False);
      Mark('jog Z');
      Check(S.Jog(axZ,5.5,600),'Jog Z failed: '+S.LastError);
      WaitAxis(axZ,5.5,False);
      Check((Abs(V.CurrentPosition.X-10.5)<=0.01) and (Abs(V.CurrentPosition.Y-12.5)<=0.01),
        'Jog did not preserve the other axes');
      Check(C.Items.IndexOf('G0 X10.500 F600')>=0,'G-code panel missing jog');
      Mark('home all axes');
      Check(S.Home,'Home failed: '+S.LastError);
      Deadline:=GetTickCount64+8000;
      repeat
        PumpOnce;
        Check(S.Connected,'Disconnected during home: '+S.LastError);
        if (Abs(V.CurrentPosition.X)<=0.01) and (Abs(V.CurrentPosition.Y)<=0.01) and
           (Abs(V.CurrentPosition.Z)<=0.01) and not S.WaitingForReply then Break;
      until GetTickCount64>=Deadline;
      Check((Abs(V.CurrentPosition.X)<=0.01) and (Abs(V.CurrentPosition.Y)<=0.01) and
        (Abs(V.CurrentPosition.Z)<=0.01) and not S.WaitingForReply,'Home visual not synchronized');
      Writeln('PASS: actual SimuCNC form + MultiCNC jog XYZ, comma locale, intermediate nozzle movement, G-code panel, home');
    finally FreeAndNil(S); end;
  finally FreeAndNil(F); end;
end;

begin
  RequireDerivedFormResource:=False;
  Errors:=TTestErrors.Create;
  Application.OnException:=@Errors.OnException;
  Stage:='initialize';
  try
    try
      Application.Initialize;
      Run;
    except on E:Exception do Errors.OnException(nil,E); end;
  finally
    Application.OnException:=nil;
    Errors.Free;
  end;
end.
