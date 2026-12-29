unit aikinect360;
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Dynlibs, airgbdscan;
type
  TKinectSyncGet = function(out Data:Pointer; out Stamp:LongWord; Index, Format:LongInt):LongInt; cdecl;
  TKinectSyncStop = procedure; cdecl;

  {$ifdef windows}
  TNuiLockedRect = record
    Pitch: Integer;
    Size: Integer;
    pBits: Pointer;
  end;
  TNuiSurfaceDesc = record
    Width: DWord;
    Height: DWord;
  end;
  PNuiFrameTexture = ^TNuiFrameTexture;
  PNuiFrameTextureVtbl = ^TNuiFrameTextureVtbl;
  TNuiFrameTextureVtbl = record
    QueryInterface: function(This: PNuiFrameTexture; const iid: TGUID; out obj): HRESULT; stdcall;
    AddRef: function(This: PNuiFrameTexture): Integer; stdcall;
    Release: function(This: PNuiFrameTexture): Integer; stdcall;
    BufferLen: function(This: PNuiFrameTexture): Integer; stdcall;
    Pitch: function(This: PNuiFrameTexture): Integer; stdcall;
    LockRect: function(This: PNuiFrameTexture; Level: DWord; var pLockedRect: TNuiLockedRect; pRect: Pointer; flags: DWord): HRESULT; stdcall;
    GetLevelDesc: function(This: PNuiFrameTexture; Level: DWord; var pDesc: TNuiSurfaceDesc): HRESULT; stdcall;
    UnlockRect: function(This: PNuiFrameTexture; Level: DWord): HRESULT; stdcall;
  end;
  TNuiFrameTexture = record
    lpVtbl: PNuiFrameTextureVtbl;
  end;
  TNuiImageViewArea = record
    eDigitalZoom: Integer;
    lCenterX: Integer;
    lCenterY: Integer;
  end;
  PNuiImageFrame = ^TNuiImageFrame;
  TNuiImageFrame = record
    liTimeStamp: Int64;
    dwFrameNumber: DWord;
    eImageType: Integer;
    eResolution: Integer;
    pFrameTexture: Pointer;
    dwFrameFlags: DWord;
    ViewArea: TNuiImageViewArea;
  end;
  TNuiGetSensorCount = function(out pCount: Integer): HRESULT; stdcall;
  TNuiInitialize = function(dwFlags: DWord): HRESULT; stdcall;
  TNuiShutdown = procedure; stdcall;
  TNuiImageStreamOpen = function(eImageType, eResolution: Integer; dwImageFrameFlags, dwFrameLimit: DWord; hNextFrameEvent: THandle; out phStream: THandle): HRESULT; stdcall;
  TNuiImageStreamGetNextFrame = function(hStream: THandle; dwMillisecondsToWait: DWord; out pImageFrame: PNuiImageFrame): HRESULT; stdcall;
  TNuiImageStreamReleaseFrame = function(hStream: THandle; pImageFrame: PNuiImageFrame): HRESULT; stdcall;
  TNuiImageGetColorPixelCoordinatesFromDepthPixelAtResolution = function(eColorResolution, eDepthResolution: Integer; pcViewArea: Pointer; lDepthX, lDepthY: LongInt; usDepthValue: Word; out plColorX, plColorY: LongInt): HRESULT; stdcall;
  {$endif}

  TAIKinect360=class(TComponent)
  private
    FHandle:TLibHandle;
    FDepth,FVideo:TKinectSyncGet;
    FStop:TKinectSyncStop;
    FOpened:Boolean;
    {$ifdef windows}
    FSDKHandle: TLibHandle;
    FSDKOpened: Boolean;
    FColorStream, FDepthStream: THandle;
    FNuiInitialize: TNuiInitialize;
    FNuiShutdown: TNuiShutdown;
    FNuiStreamOpen: TNuiImageStreamOpen;
    FNuiGetNextFrame: TNuiImageStreamGetNextFrame;
    FNuiReleaseFrame: TNuiImageStreamReleaseFrame;
    FNuiMapDepthToColor: TNuiImageGetColorPixelCoordinatesFromDepthPixelAtResolution;
    function TryEnsureSDK10: Boolean;
    function CaptureSDK10(Index: Integer): TScanFrame;
    {$endif}
    procedure EnsureLibrary;
  public
    destructor Destroy; override;
    class function DeviceCount:Integer; static;
    function Capture(Index:Integer):TScanFrame;
    procedure Close;
  end;

implementation

{$ifdef windows}
const
  NUI_IMAGE_TYPE_COLOR            = 1;
  NUI_IMAGE_TYPE_DEPTH            = 4;
  NUI_IMAGE_RESOLUTION_640x480    = 2;
  NUI_INITIALIZE_FLAG_USES_COLOR  = $00000002;
  NUI_INITIALIZE_FLAG_USES_DEPTH  = $00000020;

function LoadKinect10Library: TLibHandle;
var
  WinDir, SDKPath: string;
begin
  Result := SafeLoadLibrary('Kinect10.dll');
  if Result = NilHandle then
  begin
    WinDir := GetEnvironmentVariable('WINDIR');
    if WinDir <> '' then
    begin
      SDKPath := IncludeTrailingPathDelimiter(WinDir) + 'System32\Kinect10.dll';
      if FileExists(SDKPath) then
        Result := SafeLoadLibrary(SDKPath);
    end;
  end;
end;
{$endif}

class function TAIKinect360.DeviceCount:Integer;
type TInit=function(out Ctx:Pointer; USB:Pointer):LongInt; cdecl;
  TNum=function(Ctx:Pointer):LongInt; cdecl;
  TShutdown=function(Ctx:Pointer):LongInt; cdecl;
var H:TLibHandle; FN:string; Init:TInit; Num:TNum; Shut:TShutdown; Ctx:Pointer;
  {$ifdef windows}
  SDKLib: TLibHandle;
  GetCount: TNuiGetSensorCount;
  SDKCount: Integer;
  {$endif}
begin
  {$ifdef windows}
  if GetEnvironmentVariable('MULTISCAN3D_FREENECT_LIB') = '' then
  begin
    SDKLib := LoadKinect10Library;
    if SDKLib <> NilHandle then
    begin
      try
        Pointer(GetCount) := GetProcedureAddress(SDKLib, 'NuiGetSensorCount');
        if Assigned(GetCount) then
        begin
          SDKCount := 0;
          if GetCount(SDKCount) = 0 then
            Exit(SDKCount);
        end;
      finally
        UnloadLibrary(SDKLib);
      end;
    end;
  end;
  {$endif}
  FN:=GetEnvironmentVariable('MULTISCAN3D_FREENECT_LIB');
  if FN='' then begin {$ifdef windows}FN:='freenect.dll';{$else}{$ifdef darwin}FN:='libfreenect.dylib';{$else}FN:='libfreenect.so.0.5';{$endif}{$endif} end;
  H:=LoadLibrary(FN);
  if (H=0) and (GetEnvironmentVariable('MULTISCAN3D_FREENECT_LIB')='') then
  begin {$ifdef windows}H:=LoadLibrary('libfreenect.dll');{$else}H:=LoadLibrary('libfreenect.so');{$endif} end;
  if H=0 then raise Exception.Create('Biblioteca Kinect10.dll (Kinect SDK 1.8) ou freenect nao encontrada.');
  try
    Pointer(Init):=GetProcedureAddress(H,'freenect_init'); Pointer(Num):=GetProcedureAddress(H,'freenect_num_devices'); Pointer(Shut):=GetProcedureAddress(H,'freenect_shutdown');
    if not Assigned(Init) or not Assigned(Num) or not Assigned(Shut) then raise Exception.Create('API freenect incompativel');
    Ctx:=nil; if Init(Ctx,nil)<>0 then raise Exception.Create('Falha na inicializacao USB');
    try Result:=Num(Ctx); if Result<0 then raise Exception.Create('Falha ao enumerar Kinect'); finally Shut(Ctx); end;
  finally UnloadLibrary(H); end;
end;

{$ifdef windows}
function TAIKinect360.TryEnsureSDK10: Boolean;
var
  HR: HRESULT;
begin
  if FSDKOpened then Exit(True);
  if GetEnvironmentVariable('MULTISCAN3D_FREENECT_LIB') <> '' then Exit(False);
  if GetEnvironmentVariable('MULTISCAN3D_FREENECT_SYNC_LIB') <> '' then Exit(False);

  if FSDKHandle = NilHandle then
    FSDKHandle := LoadKinect10Library;
  if FSDKHandle = NilHandle then Exit(False);

  Pointer(FNuiInitialize) := GetProcedureAddress(FSDKHandle, 'NuiInitialize');
  Pointer(FNuiShutdown) := GetProcedureAddress(FSDKHandle, 'NuiShutdown');
  Pointer(FNuiStreamOpen) := GetProcedureAddress(FSDKHandle, 'NuiImageStreamOpen');
  Pointer(FNuiGetNextFrame) := GetProcedureAddress(FSDKHandle, 'NuiImageStreamGetNextFrame');
  Pointer(FNuiReleaseFrame) := GetProcedureAddress(FSDKHandle, 'NuiImageStreamReleaseFrame');
  Pointer(FNuiMapDepthToColor) := GetProcedureAddress(FSDKHandle, 'NuiImageGetColorPixelCoordinatesFromDepthPixelAtResolution');

  if not Assigned(FNuiInitialize) or not Assigned(FNuiShutdown) or
     not Assigned(FNuiStreamOpen) or not Assigned(FNuiGetNextFrame) or
     not Assigned(FNuiReleaseFrame) or not Assigned(FNuiMapDepthToColor) then
  begin
    UnloadLibrary(FSDKHandle);
    FSDKHandle := NilHandle;
    Exit(False);
  end;

  HR := FNuiInitialize(NUI_INITIALIZE_FLAG_USES_DEPTH or NUI_INITIALIZE_FLAG_USES_COLOR);
  if HR < 0 then
    raise Exception.Create(Format('Falha ao abrir Kinect SDK 1.8 (NuiInitialize=0x%.8x). Verifique se o Kinect esta conectado e livre.', [DWord(HR)]));

  FSDKOpened := True;
  HR := FNuiStreamOpen(NUI_IMAGE_TYPE_COLOR, NUI_IMAGE_RESOLUTION_640x480, 0, 2, 0, FColorStream);
  if HR < 0 then
  begin
    Close;
    raise Exception.Create(Format('Falha ao abrir stream RGB do Kinect SDK 1.8 (HRESULT=0x%.8x).', [DWord(HR)]));
  end;
  HR := FNuiStreamOpen(NUI_IMAGE_TYPE_DEPTH, NUI_IMAGE_RESOLUTION_640x480, 0, 2, 0, FDepthStream);
  if HR < 0 then
  begin
    Close;
    raise Exception.Create(Format('Falha ao abrir stream de profundidade do Kinect SDK 1.8 (HRESULT=0x%.8x).', [DWord(HR)]));
  end;
  Result := True;
end;

function TAIKinect360.CaptureSDK10(Index: Integer): TScanFrame;
var
  ColorFrame, DepthFrame: PNuiImageFrame;
  Tex: PNuiFrameTexture;
  Rect: TNuiLockedRect;
  HR: HRESULT;
  Locked: Boolean;
  X, Y, I, CX, CY: LongInt;
  SrcBGRA: PByte;
  PBuf: PWord;
  Dmm: Word;
begin
  if Index <> 0 then
    raise Exception.Create('Kinect SDK 1.8 suporta apenas o sensor #0.');

  Result := TScanFrame.Create(640, 480);
  try
    { Captura RGB 640x480 (BGRA32 -> RGB24) }
    ColorFrame := nil;
    HR := FNuiGetNextFrame(FColorStream, 1000, ColorFrame);
    if (HR < 0) or (ColorFrame = nil) then
      raise Exception.Create(Format('Falha ao capturar frame RGB do Kinect SDK 1.8 (HRESULT=0x%.8x).', [DWord(HR)]));
    Locked := False;
    Tex := PNuiFrameTexture(ColorFrame^.pFrameTexture);
    try
      if Tex = nil then raise Exception.Create('Textura RGB nula no Kinect SDK 1.8.');
      FillChar(Rect, SizeOf(Rect), 0);
      HR := Tex^.lpVtbl^.LockRect(Tex, 0, Rect, nil, 0);
      if (HR < 0) or (Rect.pBits = nil) then
        raise Exception.Create(Format('Falha ao travar buffer RGB do Kinect SDK 1.8 (HRESULT=0x%.8x).', [DWord(HR)]));
      Locked := True;
      SrcBGRA := PByte(Rect.pBits);
      for I := 0 to (640 * 480) - 1 do
      begin
        Result.Color[I].R := SrcBGRA[I * 4 + 2];
        Result.Color[I].G := SrcBGRA[I * 4 + 1];
        Result.Color[I].B := SrcBGRA[I * 4 + 0];
      end;
      Result.ColorStamp := DWord(ColorFrame^.liTimeStamp and $FFFFFFFF);
    finally
      if Locked and (Tex <> nil) then Tex^.lpVtbl^.UnlockRect(Tex, 0);
      FNuiReleaseFrame(FColorStream, ColorFrame);
    end;

    { Captura Depth 640x480 e alinha ao RGB quando disponivel }
    DepthFrame := nil;
    HR := FNuiGetNextFrame(FDepthStream, 1000, DepthFrame);
    if (HR < 0) or (DepthFrame = nil) then
      raise Exception.Create(Format('Falha ao capturar profundidade do Kinect SDK 1.8 (HRESULT=0x%.8x).', [DWord(HR)]));
    Locked := False;
    Tex := PNuiFrameTexture(DepthFrame^.pFrameTexture);
    try
      if Tex = nil then raise Exception.Create('Textura de profundidade nula no Kinect SDK 1.8.');
      FillChar(Rect, SizeOf(Rect), 0);
      HR := Tex^.lpVtbl^.LockRect(Tex, 0, Rect, nil, 0);
      if (HR < 0) or (Rect.pBits = nil) then
        raise Exception.Create(Format('Falha ao travar buffer de profundidade do Kinect SDK 1.8 (HRESULT=0x%.8x).', [DWord(HR)]));
      Locked := True;
      PBuf := PWord(Rect.pBits);
      if Assigned(FNuiMapDepthToColor) then
      begin
        FillChar(Result.Depth[0], Length(Result.Depth) * SizeOf(Word), 0);
        for Y := 0 to 479 do
          for X := 0 to 639 do
          begin
            I := Y * 640 + X;
            Dmm := PBuf[I] shr 3;
            if Dmm > 0 then
            begin
              CX := 0; CY := 0;
              if FNuiMapDepthToColor(NUI_IMAGE_RESOLUTION_640x480, NUI_IMAGE_RESOLUTION_640x480, nil, X, Y, PBuf[I], CX, CY) >= 0 then
              begin
                if (CX >= 0) and (CX < 640) and (CY >= 0) and (CY < 480) then
                begin
                  if (Result.Depth[CY * 640 + CX] = 0) or (Dmm < Result.Depth[CY * 640 + CX]) then
                    Result.Depth[CY * 640 + CX] := Dmm;
                end;
              end;
            end;
          end;
      end
      else
      begin
        for I := 0 to (640 * 480) - 1 do
          Result.Depth[I] := PBuf[I] shr 3;
      end;
      Result.DepthStamp := DWord(DepthFrame^.liTimeStamp and $FFFFFFFF);
      Result.StampMS := GetTickCount64;
    finally
      if Locked and (Tex <> nil) then Tex^.lpVtbl^.UnlockRect(Tex, 0);
      FNuiReleaseFrame(FDepthStream, DepthFrame);
    end;
  except
    Result.Free;
    raise;
  end;
end;
{$endif}

procedure TAIKinect360.EnsureLibrary;
var FN:string;
begin
  if FHandle<>0 then Exit;
  FN:=GetEnvironmentVariable('MULTISCAN3D_FREENECT_SYNC_LIB');
  if FN='' then
  begin
    {$ifdef windows}FN:='freenect_sync.dll';{$else}{$ifdef darwin}FN:='libfreenect_sync.dylib';{$else}FN:='libfreenect_sync.so.0.5';{$endif}{$endif}
  end;
  FHandle:=LoadLibrary(FN);
  if FHandle=0 then
  begin
    if GetEnvironmentVariable('MULTISCAN3D_FREENECT_SYNC_LIB')='' then
    begin
      {$ifdef windows}FHandle:=LoadLibrary('libfreenect_sync.dll');{$else}FHandle:=LoadLibrary('libfreenect_sync.so');{$endif}
    end;
    if FHandle=0 then raise Exception.Create('Kinect10.dll (Kinect SDK 1.8) e libfreenect_sync nao encontrados. Instale o Kinect SDK 1.8 ou configure MULTISCAN3D_FREENECT_SYNC_LIB.');
  end;
  Pointer(FDepth):=GetProcedureAddress(FHandle,'freenect_sync_get_depth');
  Pointer(FVideo):=GetProcedureAddress(FHandle,'freenect_sync_get_video');
  Pointer(FStop):=GetProcedureAddress(FHandle,'freenect_sync_stop');
  if not Assigned(FDepth) or not Assigned(FVideo) or not Assigned(FStop) then
  begin UnloadLibrary(FHandle); FHandle:=0; raise Exception.Create('API libfreenect_sync incompativel'); end;
end;

function TAIKinect360.Capture(Index:Integer):TScanFrame;
var P:Pointer; D,V:LongWord; I:Integer;
begin
  if (Index<0) or (Index>15) then raise Exception.Create('Indice Kinect invalido');
  {$ifdef windows}
  if TryEnsureSDK10 then
  begin
    Result := CaptureSDK10(Index);
    Exit;
  end;
  {$endif}
  EnsureLibrary; FOpened:=True; Result:=TScanFrame.Create(640,480);
  try
    for I:=0 to 4 do begin
      P:=nil; if (FDepth(P,D,Index,4)<>0) or (P=nil) then raise Exception.Create('Falha na profundidade registrada do Kinect');
      Move(P^,Result.Depth[0],640*480*2);
      P:=nil; if (FVideo(P,V,Index,0)<>0) or (P=nil) then raise Exception.Create('Falha na cor RGB do Kinect');
      Move(P^,Result.Color[0],640*480*3);
      if Abs(Int64(LongInt(D-V)))<=75 then begin
        Result.DepthStamp:=D; Result.ColorStamp:=V; Result.StampMS:=GetTickCount64; Exit;
      end;
    end;
    raise Exception.Create('RGB e profundidade nao sincronizados');
  except Result.Free; raise; end;
end;

procedure TAIKinect360.Close;
begin
  {$ifdef windows}
  if FSDKOpened and Assigned(FNuiShutdown) then
  begin
    try FNuiShutdown(); except end;
  end;
  FSDKOpened := False;
  FColorStream := 0;
  FDepthStream := 0;
  if FSDKHandle <> NilHandle then
  begin
    UnloadLibrary(FSDKHandle);
    FSDKHandle := NilHandle;
  end;
  FNuiInitialize := nil;
  FNuiShutdown := nil;
  FNuiStreamOpen := nil;
  FNuiGetNextFrame := nil;
  FNuiReleaseFrame := nil;
  FNuiMapDepthToColor := nil;
  {$endif}
  if FOpened and Assigned(FStop) then FStop(); FOpened:=False;
  if FHandle<>0 then UnloadLibrary(FHandle); FHandle:=0; FDepth:=nil; FVideo:=nil; FStop:=nil;
end;

destructor TAIKinect360.Destroy;
begin Close; inherited Destroy; end;
end.
