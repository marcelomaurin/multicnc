unit aikinect360;
{$mode objfpc}{$H+}
interface
uses {$ifdef windows}Windows,{$endif} Classes, SysUtils, Dynlibs, Math, airgbdscan;

const
  KINECT_ONE_INDEX = 15;

type
  TKinectSyncGet = function(out Data:Pointer; out Stamp:LongWord; Index, Format:LongInt):LongInt; cdecl;
  TKinectSyncStop = procedure; cdecl;

  {$ifdef windows}
  { --- Kinect v1 (Xbox 360 / Kinect for Windows v1 - Kinect10.dll) --- }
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

  PNuiSensor = ^TNuiSensor;
  PNuiSensorVtbl = ^TNuiSensorVtbl;
  TNuiSensorVtbl = record
    QueryInterface: function(This: PNuiSensor; const iid: TGUID; out obj): HRESULT; stdcall;
    AddRef: function(This: PNuiSensor): DWord; stdcall;
    Release: function(This: PNuiSensor): DWord; stdcall;
    NuiInitialize: function(This: PNuiSensor; dwFlags: DWord): HRESULT; stdcall;
    NuiShutdown: procedure(This: PNuiSensor); stdcall;
    NuiSetFrameEndEvent: function(This: PNuiSensor; hEvent: THandle; dwFrameEventFlag: DWord): HRESULT; stdcall;
    NuiImageStreamOpen: function(This: PNuiSensor; eImageType, eResolution: Integer; dwImageFrameFlags, dwFrameLimit: DWord; hNextFrameEvent: THandle; out phStreamHandle: THandle): HRESULT; stdcall;
    NuiImageStreamSetImageFrameFlags: function(This: PNuiSensor; hStream: THandle; dwImageFrameFlags: DWord): HRESULT; stdcall;
    NuiImageStreamGetImageFrameFlags: function(This: PNuiSensor; hStream: THandle; out pdwImageFrameFlags: DWord): HRESULT; stdcall;
    NuiImageStreamGetNextFrame: function(This: PNuiSensor; hStream: THandle; dwMillisecondsToWait: DWord; pImageFrame: PNuiImageFrame): HRESULT; stdcall;
    NuiImageStreamReleaseFrame: function(This: PNuiSensor; hStream: THandle; pImageFrame: PNuiImageFrame): HRESULT; stdcall;
    NuiImageGetColorPixelCoordinatesFromDepthPixel: function(This: PNuiSensor; eColorResolution: Integer; pcViewArea: Pointer; lDepthX, lDepthY: LongInt; usDepthValue: Word; out plColorX, plColorY: LongInt): HRESULT; stdcall;
    NuiImageGetColorPixelCoordinatesFromDepthPixelAtResolution: function(This: PNuiSensor; eColorResolution, eDepthResolution: Integer; pcViewArea: Pointer; lDepthX, lDepthY: LongInt; usDepthValue: Word; out plColorX, plColorY: LongInt): HRESULT; stdcall;
    NuiImageGetColorPixelCoordinateFrameFromDepthPixelFrameAtResolution: function(This: PNuiSensor; eColorResolution, eDepthResolution: Integer; cDepthValues: DWord; pDepthValues: PWord; cColorCoordinates: DWord; pColorCoordinates: PLongInt): HRESULT; stdcall;
  end;
  TNuiSensor = record
    lpVtbl: PNuiSensorVtbl;
  end;

  TNuiGetSensorCount = function(out pCount: Integer): HRESULT; stdcall;
  TNuiCreateSensorByIndex = function(index: LongInt; out ppNuiSensor: PNuiSensor): HRESULT; stdcall;

  { --- Kinect v2 (Kinect One - Kinect20.dll) --- }
  TColorSpacePoint2 = record
    X, Y: Single;
  end;
  PColorSpacePoint2 = ^TColorSpacePoint2;

  PK2ColorFrame = ^TK2ColorFrame;
  PK2ColorFrameVtbl = ^TK2ColorFrameVtbl;
  TK2ColorFrameVtbl = record
    QueryInterface: function(This: PK2ColorFrame; const iid: TGUID; out obj): HRESULT; stdcall;
    AddRef: function(This: PK2ColorFrame): DWord; stdcall;
    Release: function(This: PK2ColorFrame): DWord; stdcall;
    get_RawColorImageFormat: function(This: PK2ColorFrame; out fmt: Integer): HRESULT; stdcall;
    get_FrameDescription: function(This: PK2ColorFrame; out desc: Pointer): HRESULT; stdcall;
    CopyRawFrameDataToArray: function(This: PK2ColorFrame; capacity: DWord; frameData: PByte): HRESULT; stdcall;
    AccessRawUnderlyingBuffer: function(This: PK2ColorFrame; out capacity: DWord; out buffer: PByte): HRESULT; stdcall;
    CopyConvertedFrameDataToArray: function(This: PK2ColorFrame; capacity: DWord; frameData: PByte; colorFormat: Integer): HRESULT; stdcall;
    CreateFrameDescription: function(This: PK2ColorFrame; format: Integer; out desc: Pointer): HRESULT; stdcall;
    get_ColorCameraSettings: function(This: PK2ColorFrame; out settings: Pointer): HRESULT; stdcall;
    get_RelativeTime: function(This: PK2ColorFrame; out relativeTime: Int64): HRESULT; stdcall;
  end;
  TK2ColorFrame = record lpVtbl: PK2ColorFrameVtbl; end;

  PK2ColorFrameReader = ^TK2ColorFrameReader;
  PK2ColorFrameReaderVtbl = ^TK2ColorFrameReaderVtbl;
  TK2ColorFrameReaderVtbl = record
    QueryInterface: function(This: PK2ColorFrameReader; const iid: TGUID; out obj): HRESULT; stdcall;
    AddRef: function(This: PK2ColorFrameReader): DWord; stdcall;
    Release: function(This: PK2ColorFrameReader): DWord; stdcall;
    SubscribeFrameArrived: function(This: PK2ColorFrameReader; out h: PtrInt): HRESULT; stdcall;
    UnsubscribeFrameArrived: function(This: PK2ColorFrameReader; h: PtrInt): HRESULT; stdcall;
    GetFrameArrivedEventData: function(This: PK2ColorFrameReader; h: PtrInt; out data: Pointer): HRESULT; stdcall;
    AcquireLatestFrame: function(This: PK2ColorFrameReader; out colorFrame: PK2ColorFrame): HRESULT; stdcall;
  end;
  TK2ColorFrameReader = record lpVtbl: PK2ColorFrameReaderVtbl; end;

  PK2ColorFrameSource = ^TK2ColorFrameSource;
  PK2ColorFrameSourceVtbl = ^TK2ColorFrameSourceVtbl;
  TK2ColorFrameSourceVtbl = record
    QueryInterface: function(This: PK2ColorFrameSource; const iid: TGUID; out obj): HRESULT; stdcall;
    AddRef: function(This: PK2ColorFrameSource): DWord; stdcall;
    Release: function(This: PK2ColorFrameSource): DWord; stdcall;
    SubscribeFrameCaptured: function(This: PK2ColorFrameSource; out h: PtrInt): HRESULT; stdcall;
    UnsubscribeFrameCaptured: function(This: PK2ColorFrameSource; h: PtrInt): HRESULT; stdcall;
    GetFrameCapturedEventData: function(This: PK2ColorFrameSource; h: PtrInt; out data: Pointer): HRESULT; stdcall;
    get_IsActive: function(This: PK2ColorFrameSource; out isActive: ByteBool): HRESULT; stdcall;
    OpenReader: function(This: PK2ColorFrameSource; out reader: PK2ColorFrameReader): HRESULT; stdcall;
  end;
  TK2ColorFrameSource = record lpVtbl: PK2ColorFrameSourceVtbl; end;

  PK2DepthFrame = ^TK2DepthFrame;
  PK2DepthFrameVtbl = ^TK2DepthFrameVtbl;
  TK2DepthFrameVtbl = record
    QueryInterface: function(This: PK2DepthFrame; const iid: TGUID; out obj): HRESULT; stdcall;
    AddRef: function(This: PK2DepthFrame): DWord; stdcall;
    Release: function(This: PK2DepthFrame): DWord; stdcall;
    CopyFrameDataToArray: function(This: PK2DepthFrame; capacity: DWord; frameData: PWord): HRESULT; stdcall;
    AccessUnderlyingBuffer: function(This: PK2DepthFrame; out capacity: DWord; out buffer: PWord): HRESULT; stdcall;
    get_FrameDescription: function(This: PK2DepthFrame; out desc: Pointer): HRESULT; stdcall;
    get_RelativeTime: function(This: PK2DepthFrame; out relativeTime: Int64): HRESULT; stdcall;
  end;
  TK2DepthFrame = record lpVtbl: PK2DepthFrameVtbl; end;

  PK2DepthFrameReader = ^TK2DepthFrameReader;
  PK2DepthFrameReaderVtbl = ^TK2DepthFrameReaderVtbl;
  TK2DepthFrameReaderVtbl = record
    QueryInterface: function(This: PK2DepthFrameReader; const iid: TGUID; out obj): HRESULT; stdcall;
    AddRef: function(This: PK2DepthFrameReader): DWord; stdcall;
    Release: function(This: PK2DepthFrameReader): DWord; stdcall;
    SubscribeFrameArrived: function(This: PK2DepthFrameReader; out h: PtrInt): HRESULT; stdcall;
    UnsubscribeFrameArrived: function(This: PK2DepthFrameReader; h: PtrInt): HRESULT; stdcall;
    GetFrameArrivedEventData: function(This: PK2DepthFrameReader; h: PtrInt; out data: Pointer): HRESULT; stdcall;
    AcquireLatestFrame: function(This: PK2DepthFrameReader; out depthFrame: PK2DepthFrame): HRESULT; stdcall;
  end;
  TK2DepthFrameReader = record lpVtbl: PK2DepthFrameReaderVtbl; end;

  PK2DepthFrameSource = ^TK2DepthFrameSource;
  PK2DepthFrameSourceVtbl = ^TK2DepthFrameSourceVtbl;
  TK2DepthFrameSourceVtbl = record
    QueryInterface: function(This: PK2DepthFrameSource; const iid: TGUID; out obj): HRESULT; stdcall;
    AddRef: function(This: PK2DepthFrameSource): DWord; stdcall;
    Release: function(This: PK2DepthFrameSource): DWord; stdcall;
    SubscribeFrameCaptured: function(This: PK2DepthFrameSource; out h: PtrInt): HRESULT; stdcall;
    UnsubscribeFrameCaptured: function(This: PK2DepthFrameSource; h: PtrInt): HRESULT; stdcall;
    GetFrameCapturedEventData: function(This: PK2DepthFrameSource; h: PtrInt; out data: Pointer): HRESULT; stdcall;
    get_IsActive: function(This: PK2DepthFrameSource; out isActive: ByteBool): HRESULT; stdcall;
    OpenReader: function(This: PK2DepthFrameSource; out reader: PK2DepthFrameReader): HRESULT; stdcall;
  end;
  TK2DepthFrameSource = record lpVtbl: PK2DepthFrameSourceVtbl; end;

  { ordem e campos como em Kinect.h, SDK 2.0 }
  TK2Intrinsics = record FocalX, FocalY, CenterX, CenterY, Radial2, Radial4, Radial6: Single; end;
  PK2Intrinsics = ^TK2Intrinsics;
  PK2CoordinateMapper = ^TK2CoordinateMapper;
  PK2CoordinateMapperVtbl = ^TK2CoordinateMapperVtbl;
  TK2CoordinateMapperVtbl = record
    QueryInterface: function(This: PK2CoordinateMapper; const iid: TGUID; out obj): HRESULT; stdcall;
    AddRef: function(This: PK2CoordinateMapper): DWord; stdcall;
    Release: function(This: PK2CoordinateMapper): DWord; stdcall;
    SubscribeCoordinateMappingChanged: Pointer;
    UnsubscribeCoordinateMappingChanged: Pointer;
    GetCoordinateMappingChangedEventData: Pointer;
    MapCameraPointToDepthSpace: Pointer;
    MapCameraPointToColorSpace: Pointer;
    MapDepthPointToCameraSpace: Pointer;
    MapDepthPointToColorSpace: Pointer;
    MapCameraPointsToDepthSpace: Pointer;
    MapCameraPointsToColorSpace: Pointer;
    MapDepthPointsToCameraSpace: Pointer;
    MapDepthPointsToColorSpace: Pointer;
    MapDepthFrameToCameraSpace: Pointer;
    MapDepthFrameToColorSpace: function(This: PK2CoordinateMapper; depthPointCount: DWord; depthFrameData: PWord; colorPointCount: DWord; colorSpacePoints: PColorSpacePoint2): HRESULT; stdcall;
    MapColorFrameToDepthSpace: Pointer;
    MapColorFrameToCameraSpace: Pointer;
    GetDepthFrameToCameraSpaceTable: Pointer;
    GetDepthCameraIntrinsics: function(This: PK2CoordinateMapper; intrinsics: PK2Intrinsics): HRESULT; stdcall;
  end;
  TK2CoordinateMapper = record lpVtbl: PK2CoordinateMapperVtbl; end;

  PK2Sensor = ^TK2Sensor;
  PK2SensorVtbl = ^TK2SensorVtbl;
  TK2SensorVtbl = record
    QueryInterface: function(This: PK2Sensor; const iid: TGUID; out obj): HRESULT; stdcall;
    AddRef: function(This: PK2Sensor): DWord; stdcall;
    Release: function(This: PK2Sensor): DWord; stdcall;
    SubscribeIsAvailableChanged: Pointer;
    UnsubscribeIsAvailableChanged: Pointer;
    GetIsAvailableChangedEventData: Pointer;
    Open: function(This: PK2Sensor): HRESULT; stdcall;
    Close: function(This: PK2Sensor): HRESULT; stdcall;
    get_IsOpen: function(This: PK2Sensor; out isOpen: ByteBool): HRESULT; stdcall;
    get_IsAvailable: function(This: PK2Sensor; out isAvailable: ByteBool): HRESULT; stdcall;
    get_ColorFrameSource: function(This: PK2Sensor; out colorFrameSource: PK2ColorFrameSource): HRESULT; stdcall;
    get_DepthFrameSource: function(This: PK2Sensor; out depthFrameSource: PK2DepthFrameSource): HRESULT; stdcall;
    get_BodyFrameSource: Pointer;
    get_BodyIndexFrameSource: Pointer;
    get_InfraredFrameSource: Pointer;
    get_LongExposureInfraredFrameSource: Pointer;
    get_AudioSource: Pointer;
    OpenMultiSourceFrameReader: Pointer;
    get_CoordinateMapper: function(This: PK2Sensor; out mapper: PK2CoordinateMapper): HRESULT; stdcall;
  end;
  TK2Sensor = record lpVtbl: PK2SensorVtbl; end;

  TGetDefaultKinectSensor = function(out sensor: PK2Sensor): HRESULT; stdcall;
  {$endif}

  TAIKinect360=class(TComponent)
  private
    FHandle:TLibHandle;
    FDepth,FVideo:TKinectSyncGet;
    FStop:TKinectSyncStop;
    FOpened:Boolean;
    {$ifdef windows}
    { Kinect v1 (Kinect10.dll) }
    FSDKHandle: TLibHandle;
    FSensor: PNuiSensor;
    FSDKOpened: Boolean;
    FSDKIndex: Integer;
    FGotColor, FGotDepth: Boolean;
    FColorStream, FDepthStream: THandle;
    FColorCoords: array of LongInt;
    FNuiCreateSensorByIndex: TNuiCreateSensorByIndex;
    { Kinect v2 / One (Kinect20.dll) }
    FK2Handle: TLibHandle;
    FK2Sensor: PK2Sensor;
    FK2ColorReader: PK2ColorFrameReader;
    FK2DepthReader: PK2DepthFrameReader;
    FK2Mapper: PK2CoordinateMapper;
    FK2Opened: Boolean;
    FK2ColorBGRA: array of Byte;
    FK2ColorSpace: array of TColorSpacePoint2;
    function TryEnsureSDK10(Index: Integer): Boolean;
    function CaptureSDK10: TScanFrame;
    procedure OpenSDK10(Index: Integer);
    function NextFrameSDK10(Stream: THandle; var Got: Boolean; out Frame: TNuiImageFrame): HRESULT;
    function TryEnsureKinectOne: Boolean;
    function CaptureKinectOne: TScanFrame;
    {$endif}
  private { relogio do sensor }
    FTicksPerMS,FClock: Double;
    FClockBase,FLastMS: QWord;
    FLastStamp: LongWord;
    FHasClock: Boolean;
    procedure EnsureLibrary;
    function CaptureOnce(Index:Integer):TScanFrame;
    procedure FindTicks(Index:Integer);
    procedure StampFrame(F:TScanFrame);
  public
    destructor Destroy; override;
    class function DeviceCount:Integer; static;
    class function HasKinectOne:Boolean; static;
    class function ListDevices(AList:TStrings):Integer; static;
    function Capture(Index:Integer):TScanFrame;
    { medidas da lente lidas do aparelho; so o Kinect One informa, e depois do primeiro quadro }
    function DepthLens(out FX,FY,CX,CY:Double):Boolean;
    procedure Close;
  end;

{ ultima chamada de um processo de captura. Se o SDK nao devolveu o sensor, so o
  fim do processo o solta: nesse caso termina aqui mesmo, sem esperar a DLL }
procedure EndCaptureProcess(ExitCode:Integer);

implementation

{$ifdef windows}
const
  NUI_IMAGE_TYPE_COLOR            = 1;
  NUI_IMAGE_TYPE_DEPTH            = 4;
  NUI_IMAGE_RESOLUTION_640x480    = 2;
  NUI_INITIALIZE_FLAG_USES_COLOR  = $00000002;
  NUI_INITIALIZE_FLAG_USES_DEPTH  = $00000020;
  NUI_IMAGE_STREAM_FLAG_ENABLE_NEAR_MODE = $00020000;
  E_NUI_DEVICE_IN_USE             = $83010009;
  E_NUI_NOTPOWERED                = $8301027F;
  { medidos num Kinect 360 com a Kinect10.dll 1.7: a profundidade chega ate 1,5 s
    depois da cor, e NuiShutdown pode nao voltar mais depois de uns 15 s de uso }
  FIRST_FRAME_MS = 8000;
  NEXT_FRAME_MS  = 1000;
  IN_USE_MS      = 20000;  { outra captura ainda esta fechando }
  INIT_RETRY_MS  = 4000;
  SHUTDOWN_MS    = 3000;
  K2_DEPTH_W = 512;
  K2_DEPTH_H = 424;
  K2_COLOR_W = 1920;
  K2_COLOR_H = 1080;
  K2_COLOR_FORMAT_BGRA = 3;

var
  GShutdownPending: Boolean = False; { ha um NuiShutdown que nao voltou neste processo }

function LoadSystemDll(const DllName: string): TLibHandle;
var
  WinDir, SDKPath: string;
begin
  Result := SafeLoadLibrary(DllName);
  if Result = NilHandle then
  begin
    WinDir := GetEnvironmentVariable('WINDIR');
    if WinDir <> '' then
    begin
      SDKPath := IncludeTrailingPathDelimiter(WinDir) + 'System32\' + DllName;
      if FileExists(SDKPath) then
        Result := SafeLoadLibrary(SDKPath);
    end;
  end;
end;

procedure PumpMessages;
var
  Msg: TMsg;
begin
  while PeekMessage(Msg, 0, 0, 0, PM_REMOVE) do
  begin
    TranslateMessage(Msg);
    DispatchMessage(Msg);
  end;
end;
{$endif}

class function TAIKinect360.HasKinectOne: Boolean;
{$ifdef windows}
var
  Lib: TLibHandle;
  GetDef: TGetDefaultKinectSensor;
  S: PK2Sensor;
  Avail: ByteBool;
  T0: QWord;
  SavedMask: TFPUExceptionMask;
{$endif}
begin
  Result := False;
  {$ifdef windows}
  if GetEnvironmentVariable('MULTISCAN3D_FREENECT_LIB') <> '' then Exit;
  SavedMask := GetExceptionMask;
  SetExceptionMask(SavedMask + [exZeroDivide, exInvalidOp, exOverflow, exUnderflow]);
  try
    Lib := LoadSystemDll('Kinect20.dll');
    if Lib = NilHandle then Exit;
    try
      Pointer(GetDef) := GetProcedureAddress(Lib, 'GetDefaultKinectSensor');
      if not Assigned(GetDef) then Exit;
      S := nil;
      if (GetDef(S) < 0) or (S = nil) then Exit;
      try
        if S^.lpVtbl^.Open(S) >= 0 then
        begin
          Avail := False;
          T0 := GetTickCount64;
          while (not Avail) and (GetTickCount64 - T0 < 500) do
          begin
            PumpMessages;
            S^.lpVtbl^.get_IsAvailable(S, Avail);
            if not Avail then Sleep(30);
          end;
          Result := Avail;
          S^.lpVtbl^.Close(S);
        end;
      finally
        S^.lpVtbl^.Release(S);
      end;
    finally
      UnloadLibrary(Lib);
    end;
  finally
    SetExceptionMask(SavedMask);
  end;
  {$endif}
end;

class function TAIKinect360.ListDevices(AList: TStrings): Integer;
var
  N1, I: Integer;
  HasOne: Boolean;
  Err1: string;
begin
  if AList <> nil then AList.Clear;
  Result := 0;
  HasOne := HasKinectOne;
  if HasOne then
  begin
    if AList <> nil then
      AList.AddObject('Kinect One (v2)', TObject(PtrInt(KINECT_ONE_INDEX)));
    Inc(Result);
  end;
  N1 := 0;
  Err1 := '';
  try
    N1 := DeviceCount;
  except
    on E: Exception do
    begin
      Err1 := E.Message;
      N1 := 0;
    end;
  end;
  for I := 0 to Min(N1, KINECT_ONE_INDEX) - 1 do
  begin
    if AList <> nil then
      AList.AddObject('Kinect Xbox 360 #' + IntToStr(I), TObject(PtrInt(I)));
    Inc(Result);
  end;
  if (Result = 0) and (Err1 <> '') then
    raise Exception.Create(Err1);
end;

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
    SDKLib := LoadSystemDll('Kinect10.dll');
    if SDKLib <> NilHandle then
    begin
      { a Kinect10.dll fica carregada: descarregar com threads dela vivas fecha o programa }
      Pointer(GetCount) := GetProcedureAddress(SDKLib, 'NuiGetSensorCount');
      if Assigned(GetCount) then
      begin
        SDKCount := 0;
        if GetCount(SDKCount) = 0 then
          Exit(SDKCount);
      end;
    end;
  end;
  {$endif}
  FN:=GetEnvironmentVariable('MULTISCAN3D_FREENECT_LIB');
  if FN='' then begin {$ifdef windows}FN:='freenect.dll';{$else}{$ifdef darwin}FN:='libfreenect.dylib';{$else}FN:='libfreenect.so.0.5';{$endif}{$endif} end;
  H:=LoadLibrary(FN);
  if (H=0) and (GetEnvironmentVariable('MULTISCAN3D_FREENECT_LIB')='') then
  begin {$ifdef windows}H:=LoadLibrary('libfreenect.dll');{$else}H:=LoadLibrary('libfreenect.so');{$endif} end;
  if H=0 then raise Exception.Create('Biblioteca Kinect10.dll (Kinect 360), Kinect20.dll (Kinect One) ou freenect não encontrada.');
  try
    Pointer(Init):=GetProcedureAddress(H,'freenect_init'); Pointer(Num):=GetProcedureAddress(H,'freenect_num_devices'); Pointer(Shut):=GetProcedureAddress(H,'freenect_shutdown');
    if not Assigned(Init) or not Assigned(Num) or not Assigned(Shut) then raise Exception.Create('API freenect incompativel');
    Ctx:=nil; if Init(Ctx,nil)<>0 then raise Exception.Create('Falha na inicializacao USB');
    try Result:=Num(Ctx); if Result<0 then raise Exception.Create('Falha ao enumerar Kinect'); finally Shut(Ctx); end;
  finally UnloadLibrary(H); end;
end;

{$ifdef windows}
function TAIKinect360.TryEnsureKinectOne: Boolean;
var
  GetDef: TGetDefaultKinectSensor;
  ColorSrc: PK2ColorFrameSource;
  DepthSrc: PK2DepthFrameSource;
  HR: HRESULT;
  Avail: ByteBool;
  T0: QWord;
  SavedMask: TFPUExceptionMask;
begin
  if FK2Opened and (FK2Sensor <> nil) then Exit(True);
  if FSDKOpened then Close;

  SavedMask := GetExceptionMask;
  SetExceptionMask(SavedMask + [exZeroDivide, exInvalidOp, exOverflow, exUnderflow]);
  try
    if FK2Handle = NilHandle then
      FK2Handle := LoadSystemDll('Kinect20.dll');
    if FK2Handle = NilHandle then
      raise Exception.Create('Kinect20.dll não encontrada. Instale o Kinect for Windows SDK 2.0.');

    Pointer(GetDef) := GetProcedureAddress(FK2Handle, 'GetDefaultKinectSensor');
    if not Assigned(GetDef) then
      raise Exception.Create('API Kinect20.dll incompativel (GetDefaultKinectSensor ausente).');

    FK2Sensor := nil;
    HR := GetDef(FK2Sensor);
    if (HR < 0) or (FK2Sensor = nil) then
      raise Exception.Create(Format('Falha ao obter Kinect One (HRESULT=0x%.8x).', [DWord(HR)]));

    HR := FK2Sensor^.lpVtbl^.Open(FK2Sensor);
    if HR < 0 then
    begin
      Close;
      raise Exception.Create(Format('Falha ao abrir Kinect One (HRESULT=0x%.8x).', [DWord(HR)]));
    end;
    FK2Opened := True;

    Avail := False;
    T0 := GetTickCount64;
    while (not Avail) and (GetTickCount64 - T0 < 2000) do
    begin
      PumpMessages;
      FK2Sensor^.lpVtbl^.get_IsAvailable(FK2Sensor, Avail);
      if not Avail then Sleep(30);
    end;
    if not Avail then
    begin
      Close;
      raise Exception.Create('Kinect One não disponível. Verifique conexão USB 3.0 e fonte de alimentação.');
    end;

    ColorSrc := nil;
    HR := FK2Sensor^.lpVtbl^.get_ColorFrameSource(FK2Sensor, ColorSrc);
    if (HR < 0) or (ColorSrc = nil) then
    begin
      Close;
      raise Exception.Create(Format('Falha ao obter fonte RGB do Kinect One (HRESULT=0x%.8x).', [DWord(HR)]));
    end;
    try
      HR := ColorSrc^.lpVtbl^.OpenReader(ColorSrc, FK2ColorReader);
      if (HR < 0) or (FK2ColorReader = nil) then
      begin
        Close;
        raise Exception.Create(Format('Falha ao abrir leitor RGB do Kinect One (HRESULT=0x%.8x).', [DWord(HR)]));
      end;
    finally
      ColorSrc^.lpVtbl^.Release(ColorSrc);
    end;

    DepthSrc := nil;
    HR := FK2Sensor^.lpVtbl^.get_DepthFrameSource(FK2Sensor, DepthSrc);
    if (HR < 0) or (DepthSrc = nil) then
    begin
      Close;
      raise Exception.Create(Format('Falha ao obter fonte de profundidade do Kinect One (HRESULT=0x%.8x).', [DWord(HR)]));
    end;
    try
      HR := DepthSrc^.lpVtbl^.OpenReader(DepthSrc, FK2DepthReader);
      if (HR < 0) or (FK2DepthReader = nil) then
      begin
        Close;
        raise Exception.Create(Format('Falha ao abrir leitor de profundidade do Kinect One (HRESULT=0x%.8x).', [DWord(HR)]));
      end;
    finally
      DepthSrc^.lpVtbl^.Release(DepthSrc);
    end;

    FK2Mapper := nil;
    FK2Sensor^.lpVtbl^.get_CoordinateMapper(FK2Sensor, FK2Mapper);

    SetLength(FK2ColorBGRA, K2_COLOR_W * K2_COLOR_H * 4);
    SetLength(FK2ColorSpace, K2_DEPTH_W * K2_DEPTH_H);
    Result := True;
  finally
    SetExceptionMask(SavedMask);
  end;
end;

function TAIKinect360.CaptureKinectOne: TScanFrame;
var
  CFrame: PK2ColorFrame;
  DFrame: PK2DepthFrame;
  HR: HRESULT;
  T0: QWord;
  CTime, DTime: Int64;
  I, X, Y, CX, CY, CIdx: Integer;
  Mapped: Boolean;
  SavedMask: TFPUExceptionMask;
begin
  PumpMessages;
  Result := TScanFrame.Create(K2_DEPTH_W, K2_DEPTH_H);
  SavedMask := GetExceptionMask;
  SetExceptionMask(SavedMask + [exZeroDivide, exInvalidOp, exOverflow, exUnderflow]);
  try
    try
      { Aguarda frame de profundidade 512x424 (em mm) }
      DFrame := nil;
      T0 := GetTickCount64;
      while (DFrame = nil) and (GetTickCount64 - T0 < 2000) do
      begin
        PumpMessages;
        HR := FK2DepthReader^.lpVtbl^.AcquireLatestFrame(FK2DepthReader, DFrame);
        if (HR < 0) or (DFrame = nil) then begin DFrame := nil; Sleep(15); end;
      end;
      if DFrame = nil then
        raise Exception.Create('Tempo esgotado aguardando profundidade do Kinect One.');
      try
        HR := DFrame^.lpVtbl^.CopyFrameDataToArray(DFrame, K2_DEPTH_W * K2_DEPTH_H, @Result.Depth[0]);
        if HR < 0 then
          raise Exception.Create(Format('Falha ao copiar profundidade do Kinect One (HRESULT=0x%.8x).', [DWord(HR)]));
        DTime := 0;
        DFrame^.lpVtbl^.get_RelativeTime(DFrame, DTime);
        Result.DepthStamp := DWord((DTime div 10000) and $FFFFFFFF);
      finally
        DFrame^.lpVtbl^.Release(DFrame);
      end;

      { Aguarda frame RGB 1920x1080 BGRA }
      CFrame := nil;
      T0 := GetTickCount64;
      while (CFrame = nil) and (GetTickCount64 - T0 < 2000) do
      begin
        PumpMessages;
        HR := FK2ColorReader^.lpVtbl^.AcquireLatestFrame(FK2ColorReader, CFrame);
        if (HR < 0) or (CFrame = nil) then begin CFrame := nil; Sleep(15); end;
      end;
      if CFrame = nil then
        raise Exception.Create('Tempo esgotado aguardando cor RGB do Kinect One.');
      try
        HR := CFrame^.lpVtbl^.CopyConvertedFrameDataToArray(CFrame, K2_COLOR_W * K2_COLOR_H * 4, @FK2ColorBGRA[0], K2_COLOR_FORMAT_BGRA);
        if HR < 0 then
          raise Exception.Create(Format('Falha ao converter RGB do Kinect One (HRESULT=0x%.8x).', [DWord(HR)]));
        CTime := 0;
        CFrame^.lpVtbl^.get_RelativeTime(CFrame, CTime);
        Result.ColorStamp := DWord((CTime div 10000) and $FFFFFFFF);
      finally
        CFrame^.lpVtbl^.Release(CFrame);
      end;

      { Mapeia cada pixel de profundidade 512x424 para sua cor 1920x1080 }
      Mapped := (FK2Mapper <> nil) and
        Assigned(FK2Mapper^.lpVtbl^.MapDepthFrameToColorSpace) and
        (FK2Mapper^.lpVtbl^.MapDepthFrameToColorSpace(FK2Mapper, K2_DEPTH_W * K2_DEPTH_H, @Result.Depth[0], K2_DEPTH_W * K2_DEPTH_H, @FK2ColorSpace[0]) >= 0);

      for Y := 0 to K2_DEPTH_H - 1 do
        for X := 0 to K2_DEPTH_W - 1 do
        begin
          I := Y * K2_DEPTH_W + X;
          CX := -1; CY := -1;
          if Mapped and (not IsNan(FK2ColorSpace[I].X)) and (not IsInfinite(FK2ColorSpace[I].X)) and
             (not IsNan(FK2ColorSpace[I].Y)) and (not IsInfinite(FK2ColorSpace[I].Y)) then
          begin
            CX := Round(FK2ColorSpace[I].X);
            CY := Round(FK2ColorSpace[I].Y);
          end;
          if (CX < 0) or (CX >= K2_COLOR_W) or (CY < 0) or (CY >= K2_COLOR_H) then
          begin
            Result.Color[I] := UnknownColor;
            Continue;
          end;
          CIdx := (CY * K2_COLOR_W + CX) * 4;
          Result.Color[I].R := FK2ColorBGRA[CIdx + 2];
          Result.Color[I].G := FK2ColorBGRA[CIdx + 1];
          Result.Color[I].B := FK2ColorBGRA[CIdx + 0];
          if IsUnknownColor(Result.Color[I]) then Result.Color[I].B := 1; { preto de verdade }
        end;

      Result.StampMS := GetTickCount64;
    except
      Result.Free;
      raise;
    end;
  finally
    SetExceptionMask(SavedMask);
  end;
end;

{ cria e inicializa o sensor. Logo depois de outra captura ele ainda pode estar
  ocupado, entao tenta de novo por um tempo }
procedure TAIKinect360.OpenSDK10(Index: Integer);
var
  HR: HRESULT;
  T0, Limit: QWord;
begin
  T0 := GetTickCount64;
  repeat
    FSensor := nil;
    HR := FNuiCreateSensorByIndex(Index, FSensor);
    if (HR >= 0) and (FSensor <> nil) then
    begin
      HR := FSensor^.lpVtbl^.NuiInitialize(FSensor, NUI_INITIALIZE_FLAG_USES_DEPTH or NUI_INITIALIZE_FLAG_USES_COLOR);
      if HR >= 0 then Exit;
      FSensor^.lpVtbl^.Release(FSensor);
      FSensor := nil;
    end
    else if HR >= 0 then HR := HRESULT($80004005);
    if DWord(HR) = E_NUI_NOTPOWERED then
      raise Exception.Create(Format('Kinect #%d sem alimentacao eletrica (E_NUI_NOTPOWERED). Conecte a fonte de energia do sensor.', [Index]));
    if DWord(HR) = E_NUI_DEVICE_IN_USE then Limit := IN_USE_MS else Limit := INIT_RETRY_MS;
    if GetTickCount64 - T0 >= Limit then Break;
    PumpMessages;
    Sleep(400);
  until False;
  if DWord(HR) = E_NUI_DEVICE_IN_USE then
    raise Exception.Create(Format('O Kinect #%d está em uso por outro programa. Feche o outro programa e tente de novo.', [Index]));
  raise Exception.Create(Format('Falha ao inicializar Kinect #%d (NuiInitialize=0x%.8x). Verifique energia/USB e se o sensor está livre.', [Index, DWord(HR)]));
end;

{ o primeiro quadro de cada canal demora: o projetor infravermelho ainda esta ligando }
function TAIKinect360.NextFrameSDK10(Stream: THandle; var Got: Boolean; out Frame: TNuiImageFrame): HRESULT;
var
  T0, Limit: QWord;
begin
  T0 := GetTickCount64;
  if Got then Limit := NEXT_FRAME_MS else Limit := FIRST_FRAME_MS;
  repeat
    PumpMessages;
    FillChar(Frame, SizeOf(Frame), 0);
    Result := FSensor^.lpVtbl^.NuiImageStreamGetNextFrame(FSensor, Stream, 100, @Frame);
    if Result >= 0 then begin Got := True; Exit; end;
    { erro que volta na hora, sem esperar os 100 ms }
    Sleep(5);
  until GetTickCount64 - T0 >= Limit;
end;

function TAIKinect360.TryEnsureSDK10(Index: Integer): Boolean;
var
  HR: HRESULT;
  SavedMask: TFPUExceptionMask;
begin
  if FSDKOpened and (FSDKIndex = Index) and (FSensor <> nil) then Exit(True);
  if FSDKOpened or FK2Opened then Close;

  if GetEnvironmentVariable('MULTISCAN3D_FREENECT_LIB') <> '' then Exit(False);
  if GetEnvironmentVariable('MULTISCAN3D_FREENECT_SYNC_LIB') <> '' then Exit(False);

  if GShutdownPending then
    raise Exception.Create('O Kinect não foi liberado pela captura anterior deste processo.');

  SavedMask := GetExceptionMask;
  SetExceptionMask(SavedMask + [exZeroDivide, exInvalidOp, exOverflow, exUnderflow]);
  try
    if FSDKHandle = NilHandle then
      FSDKHandle := LoadSystemDll('Kinect10.dll');
    if FSDKHandle = NilHandle then Exit(False);

    Pointer(FNuiCreateSensorByIndex) := GetProcedureAddress(FSDKHandle, 'NuiCreateSensorByIndex');
    if not Assigned(FNuiCreateSensorByIndex) then
    begin
      UnloadLibrary(FSDKHandle);
      FSDKHandle := NilHandle;
      Exit(False);
    end;

    OpenSDK10(Index);
    FGotColor := False;
    FGotDepth := False;
    FSDKOpened := True;
    FSDKIndex := Index;
    HR := FSensor^.lpVtbl^.NuiImageStreamOpen(FSensor, NUI_IMAGE_TYPE_COLOR, NUI_IMAGE_RESOLUTION_640x480, 0, 2, 0, FColorStream);
    if HR < 0 then
    begin
      Close;
      raise Exception.Create(Format('Falha ao abrir stream RGB do Kinect #%d (HRESULT=0x%.8x).', [Index, DWord(HR)]));
    end;
    HR := FSensor^.lpVtbl^.NuiImageStreamOpen(FSensor, NUI_IMAGE_TYPE_DEPTH, NUI_IMAGE_RESOLUTION_640x480, 0, 2, 0, FDepthStream);
    if HR < 0 then
    begin
      Close;
      raise Exception.Create(Format('Falha ao abrir stream de profundidade do Kinect #%d (HRESULT=0x%.8x).', [Index, DWord(HR)]));
    end;
    { Tenta ativar Near Mode (Kinect for Windows v1 ~40 cm); ignora se for Xbox 360 }
    if Assigned(FSensor^.lpVtbl^.NuiImageStreamSetImageFrameFlags) then
      FSensor^.lpVtbl^.NuiImageStreamSetImageFrameFlags(FSensor, FDepthStream, NUI_IMAGE_STREAM_FLAG_ENABLE_NEAR_MODE);
    SetLength(FColorCoords, 640 * 480 * 2);
    Result := True;
  finally
    SetExceptionMask(SavedMask);
  end;
end;

function TAIKinect360.CaptureSDK10: TScanFrame;
var
  ColorFrame, DepthFrame: TNuiImageFrame;
  Tex: PNuiFrameTexture;
  Rect: TNuiLockedRect;
  HR: HRESULT;
  Locked: Boolean;
  I, CX, CY: LongInt;
  SrcBGRA: PByte;
  PBuf: PWord;
  Dmm: Word;
  SavedMask: TFPUExceptionMask;
begin
  PumpMessages;
  Result := TScanFrame.Create(640, 480);
  SavedMask := GetExceptionMask;
  SetExceptionMask(SavedMask + [exZeroDivide, exInvalidOp, exOverflow, exUnderflow]);
  try
    try
      { Captura RGB 640x480 (BGRA32 -> RGB24) }
      HR := NextFrameSDK10(FColorStream, FGotColor, ColorFrame);
      if HR < 0 then
        raise Exception.Create(Format('Falha ao capturar frame RGB do Kinect #%d (HRESULT=0x%.8x).', [FSDKIndex, DWord(HR)]));
      Locked := False;
      Tex := PNuiFrameTexture(ColorFrame.pFrameTexture);
      try
        if Tex = nil then raise Exception.Create('Textura RGB nula no Kinect SDK.');
        FillChar(Rect, SizeOf(Rect), 0);
        HR := Tex^.lpVtbl^.LockRect(Tex, 0, Rect, nil, 0);
        if (HR < 0) or (Rect.pBits = nil) then
          raise Exception.Create(Format('Falha ao travar buffer RGB do Kinect #%d (HRESULT=0x%.8x).', [FSDKIndex, DWord(HR)]));
        Locked := True;
        if (Rect.Pitch <> 640 * 4) or (Rect.Size < 640 * 480 * 4) then
          raise Exception.Create(Format('Quadro RGB do Kinect em formato inesperado (%d bytes, linha de %d).', [Rect.Size, Rect.Pitch]));
        SrcBGRA := PByte(Rect.pBits);
        for I := 0 to (640 * 480) - 1 do
        begin
          Result.Color[I].R := SrcBGRA[I * 4 + 2];
          Result.Color[I].G := SrcBGRA[I * 4 + 1];
          Result.Color[I].B := SrcBGRA[I * 4 + 0];
        end;
        Result.ColorStamp := DWord(ColorFrame.liTimeStamp and $FFFFFFFF);
      finally
        if Locked and (Tex <> nil) then Tex^.lpVtbl^.UnlockRect(Tex, 0);
        FSensor^.lpVtbl^.NuiImageStreamReleaseFrame(FSensor, FColorStream, @ColorFrame);
      end;

      { Captura Depth 640x480 e alinha ao RGB em lote }
      HR := NextFrameSDK10(FDepthStream, FGotDepth, DepthFrame);
      if HR < 0 then
        raise Exception.Create(Format('Falha ao capturar profundidade do Kinect #%d (HRESULT=0x%.8x).', [FSDKIndex, DWord(HR)]));
      Locked := False;
      Tex := PNuiFrameTexture(DepthFrame.pFrameTexture);
      try
        if Tex = nil then raise Exception.Create('Textura de profundidade nula no Kinect SDK.');
        FillChar(Rect, SizeOf(Rect), 0);
        HR := Tex^.lpVtbl^.LockRect(Tex, 0, Rect, nil, 0);
        if (HR < 0) or (Rect.pBits = nil) then
          raise Exception.Create(Format('Falha ao travar buffer de profundidade do Kinect #%d (HRESULT=0x%.8x).', [FSDKIndex, DWord(HR)]));
        Locked := True;
        if (Rect.Pitch <> 640 * 2) or (Rect.Size < 640 * 480 * 2) then
          raise Exception.Create(Format('Quadro de profundidade do Kinect em formato inesperado (%d bytes, linha de %d).', [Rect.Size, Rect.Pitch]));
        PBuf := PWord(Rect.pBits);
        if (Length(FColorCoords) = 640 * 480 * 2) and
           Assigned(FSensor^.lpVtbl^.NuiImageGetColorPixelCoordinateFrameFromDepthPixelFrameAtResolution) and
           (FSensor^.lpVtbl^.NuiImageGetColorPixelCoordinateFrameFromDepthPixelFrameAtResolution(
              FSensor, NUI_IMAGE_RESOLUTION_640x480, NUI_IMAGE_RESOLUTION_640x480,
              640 * 480, PBuf, 640 * 480 * 2, @FColorCoords[0]) >= 0) then
        begin
          FillChar(Result.Depth[0], Length(Result.Depth) * SizeOf(Word), 0);
          for I := 0 to (640 * 480) - 1 do
          begin
            Dmm := PBuf[I] shr 3;
            if Dmm > 0 then
            begin
              CX := FColorCoords[I * 2];
              CY := FColorCoords[I * 2 + 1];
              if (CX >= 0) and (CX < 640) and (CY >= 0) and (CY < 480) then
              begin
                if (Result.Depth[CY * 640 + CX] = 0) or (Dmm < Result.Depth[CY * 640 + CX]) then
                  Result.Depth[CY * 640 + CX] := Dmm;
              end;
            end;
          end;
        end
        else
        begin
          for I := 0 to (640 * 480) - 1 do
            Result.Depth[I] := PBuf[I] shr 3;
        end;
        Result.DepthStamp := DWord(DepthFrame.liTimeStamp and $FFFFFFFF);
        Result.StampMS := GetTickCount64;
      finally
        if Locked and (Tex <> nil) then Tex^.lpVtbl^.UnlockRect(Tex, 0);
        FSensor^.lpVtbl^.NuiImageStreamReleaseFrame(FSensor, FDepthStream, @DepthFrame);
      end;
    except
      Result.Free;
      raise;
    end;
  finally
    SetExceptionMask(SavedMask);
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
    if FHandle=0 then raise Exception.Create('Kinect10.dll (Kinect 360), Kinect20.dll (Kinect One) e libfreenect_sync não encontrados.');
  end;
  Pointer(FDepth):=GetProcedureAddress(FHandle,'freenect_sync_get_depth');
  Pointer(FVideo):=GetProcedureAddress(FHandle,'freenect_sync_get_video');
  Pointer(FStop):=GetProcedureAddress(FHandle,'freenect_sync_stop');
  if not Assigned(FDepth) or not Assigned(FVideo) or not Assigned(FStop) then
  begin UnloadLibrary(FHandle); FHandle:=0; raise Exception.Create('API libfreenect_sync incompativel'); end;
end;

{ O libfreenect entrega a imagem sem espelhar (X para a direita do sensor); os
  SDKs da Microsoft, espelhada (X para a esquerda). Com Y para cima e Z para a
  frente, so a segunda forma um sistema direto: sem inverter as linhas, o STL
  sairia como a imagem da peca no espelho. }
procedure MirrorRows(F:TScanFrame);
var X,Y,A,B:Integer; D:Word; C:TRGB;
begin
  for Y:=0 to F.Height-1 do for X:=0 to F.Width div 2-1 do begin
    A:=Y*F.Width+X; B:=Y*F.Width+F.Width-1-X;
    D:=F.Depth[A]; F.Depth[A]:=F.Depth[B]; F.Depth[B]:=D;
    C:=F.Color[A]; F.Color[A]:=F.Color[B]; F.Color[B]:=C;
  end;
end;

function TAIKinect360.DepthLens(out FX,FY,CX,CY:Double):Boolean;
{$ifdef windows}var L:TK2Intrinsics;{$endif}
begin
  Result:=False; FX:=0; FY:=0; CX:=0; CY:=0;
  {$ifdef windows}
  if (FK2Mapper=nil) or not Assigned(FK2Mapper^.lpVtbl^.GetDepthCameraIntrinsics) then Exit;
  L:=Default(TK2Intrinsics);
  if FK2Mapper^.lpVtbl^.GetDepthCameraIntrinsics(FK2Mapper,@L)<0 then Exit;
  { sem quadro ainda, o SDK devolve zeros }
  if (L.FocalX<200) or (L.FocalX>600) or (L.FocalY<200) or (L.FocalY>600) or
     (L.CenterX<150) or (L.CenterX>360) or (L.CenterY<120) or (L.CenterY>300) then Exit;
  FX:=L.FocalX; FY:=L.FocalY; CX:=L.CenterX; CY:=L.CenterY; Result:=True;
  {$endif}
end;

{ O SDK da Microsoft marca o tempo em ms; o libfreenect, no relogio do sensor
  (60 MHz). Mede em vez de supor. }
procedure TAIKinect360.FindTicks(Index:Integer);
var F:TScanFrame; S0:LongWord; T0,T:QWord; I:Integer;
begin
  F:=CaptureOnce(Index); S0:=F.DepthStamp; F.Free; T0:=GetTickCount64; FTicksPerMS:=1;
  {$ifdef windows}if FSDKOpened or FK2Opened then Exit;{$endif}
  for I:=1 to 30 do begin
    F:=CaptureOnce(Index); T:=GetTickCount64-T0;
    try if T>=100 then begin if LongWord((Int64(F.DepthStamp)-S0) and $FFFFFFFF)/T>1000 then FTicksPerMS:=60000; Break; end; finally F.Free; end;
    Sleep(5);
  end;
end;
{ StampMS passa a ser a hora em que o sensor viu o quadro, e nao a hora em que
  ele chegou ao programa, que varia com a carga do computador. }
procedure TAIKinect360.StampFrame(F:TScanFrame);
var Now64:QWord; Step:Double;
begin
  Now64:=GetTickCount64;
  F.SyncMS:=Round(Abs(Int64(LongInt(F.DepthStamp-F.ColorStamp)))/FTicksPerMS);
  if not FHasClock then begin FHasClock:=True; FClockBase:=Now64; FClock:=0; FLastMS:=0; end
  else begin
    Step:=F.DepthStamp-FLastStamp; if Step<0 then Step:=Step+4294967296.0;
    FClock:=FClock+Step/FTicksPerMS;
    { sem relogio do sensor, ou relogio que voltou a zero: usa o do computador }
    if (Step=0) or (Abs(FClock-(Now64-FClockBase))>500) then FClock:=Now64-FClockBase;
  end;
  FLastStamp:=F.DepthStamp; F.StampMS:=FClockBase+Round(Max(0,FClock));
  if F.StampMS<=FLastMS then F.StampMS:=FLastMS+1; FLastMS:=F.StampMS;
end;
function TAIKinect360.Capture(Index:Integer):TScanFrame;
var I:Integer;
begin
  if FTicksPerMS=0 then FindTicks(Index);
  for I:=1 to 5 do begin
    Result:=CaptureOnce(Index);
    { cor e profundidade tem de ser do mesmo instante }
    if (Abs(Int64(LongInt(Result.DepthStamp-Result.ColorStamp)))<=75*FTicksPerMS) or (I=5) then Break;
    FreeAndNil(Result);
  end;
  StampFrame(Result);
end;

function TAIKinect360.CaptureOnce(Index:Integer):TScanFrame;
var P:Pointer; D,V:LongWord;
begin
  if (Index<0) or (Index>15) then raise Exception.Create('Índice Kinect inválido');
  {$ifdef windows}
  if Index = KINECT_ONE_INDEX then
  begin
    if TryEnsureKinectOne then
    begin
      Result := CaptureKinectOne;
      Exit;
    end;
  end;
  if TryEnsureSDK10(Index) then
  begin
    try
      Result := CaptureSDK10;
    except
      { aberto, mas um dos canais nunca deu imagem: abre de novo, uma vez }
      if FGotColor and FGotDepth then raise;
      Close;
      if GShutdownPending or not TryEnsureSDK10(Index) then raise;
      Result := CaptureSDK10;
    end;
    Exit;
  end;
  {$endif}
  EnsureLibrary; FOpened:=True; Result:=TScanFrame.Create(640,480);
  try
    P:=nil; if (FDepth(P,D,Index,4)<>0) or (P=nil) then raise Exception.Create('Falha na profundidade registrada do Kinect');
    Move(P^,Result.Depth[0],640*480*2);
    P:=nil; if (FVideo(P,V,Index,0)<>0) or (P=nil) then raise Exception.Create('Falha na cor RGB do Kinect');
    Move(P^,Result.Color[0],640*480*3);
    Result.DepthStamp:=D; Result.ColorStamp:=V; Result.StampMS:=GetTickCount64; MirrorRows(Result);
  except Result.Free; raise; end;
end;

{$ifdef windows}
type
  TSDKShutdownThread = class(TThread)
  private
    FSensor: PNuiSensor;
    FShutdown: Boolean;
  protected
    procedure Execute; override;
  public
    constructor Create(ASensor: PNuiSensor; AShutdown: Boolean);
  end;

constructor TSDKShutdownThread.Create(ASensor: PNuiSensor; AShutdown: Boolean);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FSensor := ASensor;
  FShutdown := AShutdown;
  Start;
end;

procedure TSDKShutdownThread.Execute;
var
  SavedMask: TFPUExceptionMask;
begin
  SavedMask := GetExceptionMask;
  SetExceptionMask(SavedMask + [exZeroDivide, exInvalidOp, exOverflow, exUnderflow]);
  try
    if FSensor <> nil then
    begin
      if FShutdown then
        try FSensor^.lpVtbl^.NuiShutdown(FSensor); except end;
      try FSensor^.lpVtbl^.Release(FSensor); except end;
    end;
  finally
    SetExceptionMask(SavedMask);
  end;
end;
{$endif}

procedure TAIKinect360.Close;
{$ifdef windows}
var
  ShutThread: TSDKShutdownThread;
  SavedMask: TFPUExceptionMask;
  T0: QWord;
{$endif}
begin
  {$ifdef windows}
  { Encerra Kinect One (v2) }
  if (FK2Sensor <> nil) or (FK2ColorReader <> nil) or (FK2DepthReader <> nil) or (FK2Mapper <> nil) then
  begin
    SavedMask := GetExceptionMask;
    SetExceptionMask(SavedMask + [exZeroDivide, exInvalidOp, exOverflow, exUnderflow]);
    try
      if FK2DepthReader <> nil then begin try FK2DepthReader^.lpVtbl^.Release(FK2DepthReader); except end; FK2DepthReader := nil; end;
      if FK2ColorReader <> nil then begin try FK2ColorReader^.lpVtbl^.Release(FK2ColorReader); except end; FK2ColorReader := nil; end;
      if FK2Mapper <> nil then begin try FK2Mapper^.lpVtbl^.Release(FK2Mapper); except end; FK2Mapper := nil; end;
      if FK2Sensor <> nil then
      begin
        if FK2Opened then try FK2Sensor^.lpVtbl^.Close(FK2Sensor); except end;
        try FK2Sensor^.lpVtbl^.Release(FK2Sensor); except end;
        FK2Sensor := nil;
      end;
    finally
      SetExceptionMask(SavedMask);
    end;
  end;
  FK2Opened := False;
  FK2ColorBGRA := nil;
  FK2ColorSpace := nil;
  if FK2Handle <> NilHandle then
  begin
    UnloadLibrary(FK2Handle);
    FK2Handle := NilHandle;
  end;

  { Encerra Kinect 360 (v1) sem deadlock }
  if FSensor <> nil then
  begin
    ShutThread := TSDKShutdownThread.Create(FSensor, FSDKOpened);
    FSensor := nil;
    { NuiShutdown pode nao voltar nunca. Passado o prazo, a thread e deixada e o
      sensor so fica livre quando o processo termina (EndCaptureProcess). }
    T0 := GetTickCount64;
    repeat
      PumpMessages;
      if WaitForSingleObject(ShutThread.Handle, 20) = WAIT_OBJECT_0 then
      begin
        FreeAndNil(ShutThread);
        Break;
      end;
    until GetTickCount64 - T0 >= SHUTDOWN_MS;
    if ShutThread <> nil then GShutdownPending := True;
  end;
  FSDKOpened := False;
  FSDKIndex := -1;
  FColorStream := 0;
  FDepthStream := 0;
  FColorCoords := nil;
  FSDKHandle := NilHandle; { a Kinect10.dll fica carregada ate o fim do processo }
  FNuiCreateSensorByIndex := nil;
  {$endif}
  if FOpened and Assigned(FStop) then FStop(); FOpened:=False;
  if FHandle<>0 then UnloadLibrary(FHandle); FHandle:=0; FDepth:=nil; FVideo:=nil; FStop:=nil;
end;

procedure EndCaptureProcess(ExitCode:Integer);
begin
  {$ifdef windows}
  if GShutdownPending then TerminateProcess(GetCurrentProcess,DWord(ExitCode));
  {$endif}
end;

destructor TAIKinect360.Destroy;
begin Close; inherited Destroy; end;
end.
