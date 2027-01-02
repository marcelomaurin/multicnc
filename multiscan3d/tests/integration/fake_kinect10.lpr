library fake_kinect10;
{ Kinect10.dll simulada, com o que foi medido num Kinect 360 real em 02/01/2027:
  - a profundidade so comeca 1,5 s depois da cor;
  - NuiShutdown nao volta: o sensor so e solto quando o processo termina;
  - com o sensor preso por outro processo, NuiInitialize devolve E_NUI_DEVICE_IN_USE. }
{$mode objfpc}{$H+}
uses Windows,SysUtils,aikinect360;
const W=640; H=480; IN_USE=HRESULT($83010009); NO_DATA=HRESULT($83010001); NOT_SUPPORTED=HRESULT($8301000F);
var
  SensorVtbl:TNuiSensorVtbl; Sensor:TNuiSensor; TexVtbl:TNuiFrameTextureVtbl; Tex:array[1..2] of TNuiFrameTexture;
  Color:array[0..W*H-1] of LongWord; Depth:array[0..W*H-1] of Word; Start:QWord; Owner:THandle=0;
function AddRefS(This:PNuiSensor):DWord; stdcall; begin Result:=1; end;
function Initialize(This:PNuiSensor; Flags:DWord):HRESULT; stdcall;
begin
  Owner:=CreateMutex(nil,False,'MultiScan3D-fake-kinect10');
  if (Owner<>0) and (GetLastError=ERROR_ALREADY_EXISTS) then begin CloseHandle(Owner); Owner:=0; Exit(IN_USE); end;
  Start:=GetTickCount64; Result:=0;
end;
procedure Shutdown(This:PNuiSensor); stdcall; begin Sleep(INFINITE); end;
function Open(This:PNuiSensor; ImageType,Resolution:Integer; Flags,Limit:DWord; Event:THandle; out Stream:THandle):HRESULT; stdcall;
begin if ImageType=1 then Stream:=1 else Stream:=2; Result:=0; end;
function SetFlags(This:PNuiSensor; Stream:THandle; Flags:DWord):HRESULT; stdcall; begin Result:=NOT_SUPPORTED; end;
function NextFrame(This:PNuiSensor; Stream:THandle; Wait:DWord; F:PNuiImageFrame):HRESULT; stdcall;
var I:Integer; Ready:QWord;
begin
  Ready:=Start; if Stream=2 then Ready:=Start+1500;
  if GetTickCount64<Ready then begin Sleep(Wait); if GetTickCount64<Ready then Exit(NO_DATA); end;
  Sleep(15);
  if Stream=1 then for I:=0 to High(Color) do Color[I]:=$FF404040 else for I:=0 to High(Depth) do Depth[I]:=1500 shl 3;
  F^.liTimeStamp:=GetTickCount64-Start; F^.pFrameTexture:=@Tex[Stream]; Result:=0;
end;
function ReleaseFrame(This:PNuiSensor; Stream:THandle; F:PNuiImageFrame):HRESULT; stdcall; begin Result:=0; end;
function Coords(This:PNuiSensor; CR,DR:Integer; ND:DWord; D:PWord; NC:DWord; C:PLongInt):HRESULT; stdcall;
var I:Integer; begin for I:=0 to W*H-1 do begin C[I*2]:=I mod W; C[I*2+1]:=I div W; end; Result:=0; end;
function Lock(This:PNuiFrameTexture; Level:DWord; var R:TNuiLockedRect; Rect:Pointer; Flags:DWord):HRESULT; stdcall;
begin
  if This=@Tex[1] then begin R.Pitch:=W*4; R.Size:=W*H*4; R.pBits:=@Color[0]; end else begin R.Pitch:=W*2; R.Size:=W*H*2; R.pBits:=@Depth[0]; end;
  Result:=0;
end;
function Unlock(This:PNuiFrameTexture; Level:DWord):HRESULT; stdcall; begin Result:=0; end;
function NuiGetSensorCount(out N:Integer):HRESULT; stdcall; begin N:=1; Result:=0; end;
function NuiCreateSensorByIndex(Index:LongInt; out S:PNuiSensor):HRESULT; stdcall; begin S:=@Sensor; Result:=0; end;
exports NuiGetSensorCount,NuiCreateSensorByIndex;
begin
  FillChar(SensorVtbl,SizeOf(SensorVtbl),0); FillChar(TexVtbl,SizeOf(TexVtbl),0);
  with SensorVtbl do begin AddRef:=@AddRefS; Release:=@AddRefS; NuiInitialize:=@Initialize; NuiShutdown:=@Shutdown; NuiImageStreamOpen:=@Open;
    NuiImageStreamSetImageFrameFlags:=@SetFlags; NuiImageStreamGetNextFrame:=@NextFrame; NuiImageStreamReleaseFrame:=@ReleaseFrame;
    NuiImageGetColorPixelCoordinateFrameFromDepthPixelFrameAtResolution:=@Coords; end;
  TexVtbl.LockRect:=@Lock; TexVtbl.UnlockRect:=@Unlock; Sensor.lpVtbl:=@SensorVtbl; Tex[1].lpVtbl:=@TexVtbl; Tex[2].lpVtbl:=@TexVtbl;
end.
