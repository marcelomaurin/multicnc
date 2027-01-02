unit aikinect_sdk10;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Graphics, dynlibs, Math, aikinect_backend, aikinect_types;

type
  IUnknown = interface
    ['{00000000-0000-0000-C000-000000000046}']
    function QueryInterface(const iid: TGUID; out obj): HRESULT; stdcall;
    function _AddRef: Integer; stdcall;
    function _Release: Integer; stdcall;
  end;

  { objeto do sensor: a API plana nao tem a leitura estendida nem o mapa cor/profundidade }
  PNuiComVtbl = ^TNuiComVtbl;
  TNuiComVtbl = array[0..33] of Pointer;
  PNuiCom = ^TNuiCom;
  TNuiCom = record
    lpVtbl: PNuiComVtbl;
  end;

  NUI_LOCKED_RECT = record
    Pitch: Integer;
    size: Integer;
    pBits: Pointer;
  end;

  NUI_SURFACE_DESC = record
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
    LockRect: function(This: PNuiFrameTexture; Level: DWord; var pLockedRect: NUI_LOCKED_RECT; pRect: Pointer; flags: DWord): HRESULT; stdcall;
    GetLevelDesc: function(This: PNuiFrameTexture; Level: DWord; var pDesc: NUI_SURFACE_DESC): HRESULT; stdcall;
    UnlockRect: function(This: PNuiFrameTexture; Level: DWord): HRESULT; stdcall;
  end;

  TNuiFrameTexture = record
    lpVtbl: PNuiFrameTextureVtbl;
  end;

  INuiFrameTexture = interface(IUnknown)
    ['{13EA17C5-30AD-4387-97B9-F7B4E9CAE740}']
    function BufferLen: Integer; stdcall;
    function Pitch: Integer; stdcall;
    function LockRect(Level: DWord; out pLockedRect: NUI_LOCKED_RECT; pRect: Pointer; flags: DWord): HRESULT; stdcall;
    function GetLevelDesc(Level: DWord; out pDesc: NUI_SURFACE_DESC): HRESULT; stdcall;
    function UnlockRect(Level: DWord): HRESULT; stdcall;
  end;

  NUI_IMAGE_VIEW_AREA = record
    eDigitalZoom: Integer;
    lCenterX: Integer;
    lCenterY: Integer;
  end;

  PNUI_IMAGE_FRAME = ^NUI_IMAGE_FRAME;
  NUI_IMAGE_FRAME = record
    liTimeStamp: Int64;
    dwFrameNumber: DWord;
    eImageType: Integer;
    eResolution: Integer;
    pFrameTexture: Pointer; // INuiFrameTexture
    dwFrameFlags: DWord;
    ViewArea: NUI_IMAGE_VIEW_AREA;
  end;

  TNuiGetSensorCount = function(out pCount: Integer): HRESULT; stdcall;
  TNuiInitialize = function(dwFlags: DWord): HRESULT; stdcall;
  TNuiShutdown = procedure; stdcall;
  TNuiImageStreamOpen = function(eImageType: Integer; eResolution: Integer;
    dwImageFrameFlags: DWord; dwFrameLimit: DWord; hNextFrameEvent: THandle;
    out phStream: THandle): HRESULT; stdcall;
  TNuiImageStreamGetNextFrame = function(hStream: THandle; dwMillisecondsToWait: DWord; out pImageFrame: PNUI_IMAGE_FRAME): HRESULT; stdcall;
  TNuiImageStreamReleaseFrame = function(hStream: THandle; pImageFrame: PNUI_IMAGE_FRAME): HRESULT; stdcall;
  TNuiCameraElevationSetAngle = function(lAngleDegrees: LongInt): HRESULT; stdcall;
  TNuiLedSetColor = function(dwColor: DWord): HRESULT; stdcall;
  TNuiCreateSensorByIndex = function(AIndex: Integer; out ASensor: PNuiCom): HRESULT; stdcall;
  TNuiComRelease = function(This: PNuiCom): Integer; stdcall;
  TNuiSensorId = function(This: PNuiCom): PWideChar; stdcall;
  TNuiSensorSetFlags = function(This: PNuiCom; hStream: THandle; dwFlags: DWord): HRESULT; stdcall;
  TNuiSensorGetMapper = function(This: PNuiCom; out AMapper: PNuiCom): HRESULT; stdcall;
  TNuiSensorDepthPixels = function(This: PNuiCom; hStream: THandle; pImageFrame: Pointer;
    pNearMode: PLongBool; out ATexture: PNuiFrameTexture): HRESULT; stdcall;
  TNuiMapDepthToColor = function(This: PNuiCom; eDepthResolution: Integer; cDepthPixels: DWord;
    pDepthPixels: Pointer; eColorType, eColorResolution: Integer; cColorPoints: DWord;
    pColorPoints: Pointer): HRESULT; stdcall;

  TNuiVector4 = record
    x, y, z, w: Single;
  end;

  NUI_SKELETON_DATA = record
    eTrackingState: Integer;
    dwTrackingID: DWord;
    dwEnrollmentIndex: DWord;
    dwUserIndex: DWord;
    Position: TNuiVector4;
    SkeletonPositions: array[0..19] of TNuiVector4;
    eSkeletonPositionTrackingState: array[0..19] of Integer;
    dwQualityFlags: DWord;
    _pad: array[0..2] of DWord;
  end;

  NUI_SKELETON_FRAME = record
    liTimeStamp: Int64;
    dwFrameNumber: DWord;
    dwFlags: DWord;
    vFloorClipPlane: TNuiVector4;
    vNormalToGravity: TNuiVector4;
    SkeletonData: array[0..5] of NUI_SKELETON_DATA;
  end;

  NUI_TRANSFORM_SMOOTH_PARAMETERS = record
    fSmoothing: Single;
    fCorrection: Single;
    fPrediction: Single;
    fJitterRadius: Single;
    fMaxDeviationRadius: Single;
  end;

  TNuiSkeletonTrackingEnable = function(hNextFrameEvent: THandle; dwFlags: DWord): HRESULT; stdcall;
  TNuiSkeletonTrackingDisable = function: HRESULT; stdcall;
  TNuiSkeletonGetNextFrame = function(dwMillisecondsToWait: DWord; out pSkeletonFrame: NUI_SKELETON_FRAME): HRESULT; stdcall;
  TNuiTransformSmooth = function(var pSkeletonFrame: NUI_SKELETON_FRAME; pSmoothingParams: Pointer): HRESULT; stdcall;
  TNuiAccelerometerGetCurrentReading = function(out pReading: TNuiVector4): HRESULT; stdcall;

const
  NUI_IMAGE_TYPE_DEPTH_AND_PLAYER_INDEX = 0;
  NUI_IMAGE_TYPE_COLOR                  = 1;
  NUI_IMAGE_TYPE_DEPTH                  = 4;
  NUI_IMAGE_RESOLUTION_640x480          = 2;
  NUI_IMAGE_STREAM_FLAG_ENABLE_NEAR_MODE = $00020000;
  { posicoes na tabela do INuiSensor e do INuiCoordinateMapper (NuiSensor.h, SDK 1.6 ou mais novo) }
  VT_RELEASE = 2;
  VT_SENSOR_SET_FLAGS = 7;
  VT_SENSOR_UNIQUE_ID = 24;
  VT_SENSOR_MAPPER = 28;
  VT_SENSOR_DEPTH_PIXELS = 29;
  VT_MAPPER_DEPTH_TO_COLOR = 7;
  NUI_INITIALIZE_FLAG_USES_COLOR        = $00000002;
  NUI_INITIALIZE_FLAG_USES_DEPTH        = $00000020;
  NUI_INITIALIZE_FLAG_USES_SKELETON     = $00000008;
  NUI_SKELETON_TRACKING_FLAG_ENABLE_SEATED_SUPPORT = $00000008;
  NUI_SKELETON_COUNT                    = 6;
  NUI_SKELETON_POSITION_COUNT           = 20;

type
  TAIKinectSDK10Backend = class(TAIKinectNativeBackend)
  private
    FLibHandle: TLibHandle;
    FColorStreamHandle: THandle;
    FDepthStreamHandle: THandle;
    FTimer: TThread;

    FLockColor: TRTLCriticalSection;
    FLockDepth: TRTLCriticalSection;
    FLockState: TRTLCriticalSection;
    FLockLog: TRTLCriticalSection;
    FDebugLogging: Boolean;
    FLastColorBits: PByte;
    FLastColorInfo: TAIKinectFrameInfo;
    FLastDepthMM: array of Word;
    FLastDepthInfo: TAIKinectFrameInfo;
    FLastSkeletonInfo: TAIKinectFrameInfo;

    NuiGetSensorCount: TNuiGetSensorCount;
    NuiInitialize: TNuiInitialize;
    NuiShutdown: TNuiShutdown;
    NuiImageStreamOpen: TNuiImageStreamOpen;
    NuiImageStreamGetNextFrame: TNuiImageStreamGetNextFrame;
    NuiImageStreamReleaseFrame: TNuiImageStreamReleaseFrame;
    NuiCameraElevationSetAngle: TNuiCameraElevationSetAngle;
    NuiLedSetColor: TNuiLedSetColor;
    NuiSkeletonTrackingEnable: TNuiSkeletonTrackingEnable;
    NuiSkeletonTrackingDisable: TNuiSkeletonTrackingDisable;
    NuiSkeletonGetNextFrame: TNuiSkeletonGetNextFrame;
    NuiTransformSmooth: TNuiTransformSmooth;
    NuiAccelerometerGetCurrentReading: TNuiAccelerometerGetCurrentReading;
    FSkeletonSeated: Boolean;
    FSkeletonSmooth: Single;
    FSkeletonUnavailable: Boolean;
    FSensor, FMapper: PNuiCom;
    FDepthPixels: array of LongWord;   // mm nos 16 bits altos
    FHasDepthPixels: Boolean;
    FSensorName: string;

    procedure OpenSensorObject;
    procedure CloseSensorObject;
    procedure ReadDepthPixels(AStream: THandle; AFrame: Pointer);
    function LoadFunctions: Boolean;
    procedure ClearFunctions;
    procedure SetLastErrorSafe(const AMsg: string);
    procedure LogSDK(const AMsg: string);
    procedure SaveRawBGRA32PitchToBMP(Buffer: Pointer; APitch: Integer; const AFileName: string);
    procedure SaveRawDepth16PitchToBMP(Buffer: Pointer; APitch: Integer; const AFileName: string);
  protected
    function GetLastError: string; override;
  public
    constructor Create(ADeviceIndex: Integer; AModel: TAIKinectModel); override;
    destructor Destroy; override;

    class function DetectDeviceCount: Integer;

    function SupportsColor: Boolean; override;
    function SupportsDepth: Boolean; override;
    function SupportsSkeleton: Boolean; override;
    function SupportsAudio: Boolean; override;
    function SupportsTilt: Boolean; override;
    function BackendName: string; override;

    function Open: Boolean; override;
    procedure Close; override;

    function SetTiltAngle(AAngle: Integer): Boolean; override;
    function SetLedColor(AColor: TAIKinectLed): Boolean; override;
    function ReadAccelerometer(out AX, AY, AZ: Double): Boolean; override;

    function StartColorStream: Boolean; override;
    procedure StopColorStream; override;
    function CopyLastColorFrame(ABitmap: Graphics.TBitmap): Boolean; override;
    function GetLastColorFrameInfo(out AInfo: TAIKinectFrameInfo): Boolean; override;

    function StartDepthStream: Boolean; override;
    procedure StopDepthStream; override;
    function GetDepthAt(AX, AY: Integer): Word; override;
    function CopyDepthMap(out AMap: array of Word): Boolean; override;
    function CopyDepthOnColor(out AMap: array of Word): Boolean; override;
    function SensorName: string; override;
    function SetNearMode(AEnabled: Boolean): Boolean; override;
    function GetDepthPointCloud(out ACloud: TAIKinectPointCloud; AColored: Boolean = False; AStep: Integer = 4): Boolean; override;
    function GetLastDepthFrameInfo(out AInfo: TAIKinectFrameInfo): Boolean; override;

    procedure ConfigureSkeleton(ASeated: Boolean; ASmooth: Double); override;
    function StartSkeletonStream: Boolean; override;
    procedure StopSkeletonStream; override;
    function GetLastSkeletonFrameInfo(out AInfo: TAIKinectFrameInfo): Boolean; override;

    function StartAudioStream: Boolean; override;
    procedure StopAudioStream; override;

    procedure SaveRawBGRA32ToBMP(Buffer: Pointer; const AFileName: string);
    procedure SaveRawDepth16ToBMP(Buffer: Pointer; const AFileName: string);

    property ColorStreamHandle: THandle read FColorStreamHandle;
    property DepthStreamHandle: THandle read FDepthStreamHandle;
    property DebugLogging: Boolean read FDebugLogging write FDebugLogging;
  end;

  TSDK10FrameThread = class(TThread)
  private
    FBackend: TAIKinectSDK10Backend;
    FColorActive: Boolean;
    FDepthActive: Boolean;
    FPendingColorFile: string;
    FPendingDepthFile: string;
    FSkeletonActive: Boolean;
    FSkeletonPollCount: Integer;
    FSkeletonFailCount: Integer;
    FPendingBodies: TAIKinectBodies;
    procedure FireColorEvent;
    procedure FireDepthEvent;
    procedure FireSkeletonEvent;
    procedure ProcessColor;
    procedure ProcessDepth;
    procedure ProcessSkeleton;
  protected
    procedure Execute; override;
  public
    constructor Create(ABackend: TAIKinectSDK10Backend);
    property ColorActive: Boolean read FColorActive write FColorActive;
    property DepthActive: Boolean read FDepthActive write FDepthActive;
    property SkeletonActive: Boolean read FSkeletonActive write FSkeletonActive;
  end;

implementation

{ TSDK10FrameThread }

constructor TSDK10FrameThread.Create(ABackend: TAIKinectSDK10Backend);
begin
  inherited Create(True);
  FBackend := ABackend;
  FColorActive := False;
  FDepthActive := False;
  FSkeletonActive := False;
  FSkeletonPollCount := 0;
  FSkeletonFailCount := 0;
  FreeOnTerminate := False;
end;

procedure TSDK10FrameThread.FireColorEvent;
var
  Info: TAIKinectFrameInfo;
begin
  EnterCriticalSection(FBackend.FLockColor);
  try
    Info := FBackend.FLastColorInfo;
  finally
    LeaveCriticalSection(FBackend.FLockColor);
  end;
  if Assigned(FBackend.OnColorFrame) then
    FBackend.OnColorFrame(FBackend, FPendingColorFile);
  if Assigned(FBackend.OnColorFrameWithInfo) then
    FBackend.OnColorFrameWithInfo(FBackend, FPendingColorFile, Info);
end;

procedure TSDK10FrameThread.FireDepthEvent;
var
  Info: TAIKinectFrameInfo;
begin
  EnterCriticalSection(FBackend.FLockDepth);
  try
    Info := FBackend.FLastDepthInfo;
  finally
    LeaveCriticalSection(FBackend.FLockDepth);
  end;
  if Assigned(FBackend.OnDepthFrame) then
    FBackend.OnDepthFrame(FBackend, FPendingDepthFile, 400, 4000);
  if Assigned(FBackend.OnDepthFrameWithInfo) then
    FBackend.OnDepthFrameWithInfo(FBackend, FPendingDepthFile, 400, 4000, Info);
end;

procedure TSDK10FrameThread.FireSkeletonEvent;
var
  Info: TAIKinectFrameInfo;
begin
  EnterCriticalSection(FBackend.FLockState);
  try
    Info := FBackend.FLastSkeletonInfo;
  finally
    LeaveCriticalSection(FBackend.FLockState);
  end;
  if Assigned(FBackend.OnSkeletonFrame) then
    FBackend.OnSkeletonFrame(FBackend, FPendingBodies);
  if Assigned(FBackend.OnSkeletonFrameWithInfo) then
    FBackend.OnSkeletonFrameWithInfo(FBackend, FPendingBodies, Info);
end;

procedure TSDK10FrameThread.ProcessColor;
var
  FramePtr: PNUI_IMAGE_FRAME;
  Tex: PNuiFrameTexture;
  Rect: NUI_LOCKED_RECT;
  TempFile, ErrMsg: string;
  StreamHandle: THandle;
  HR: HRESULT;
  Locked, ValidRect: Boolean;
  Row: Integer;
begin
  if FBackend = nil then Exit;
  StreamHandle := FBackend.ColorStreamHandle;
  if StreamHandle = 0 then Exit;
  if not Assigned(FBackend.NuiImageStreamGetNextFrame) or
     not Assigned(FBackend.NuiImageStreamReleaseFrame) then Exit;

  FramePtr := nil;
  HR := FBackend.NuiImageStreamGetNextFrame(StreamHandle, 100, FramePtr);
  if HR < 0 then
  begin
    FBackend.LogSDK(Format('NuiImageStreamGetNextFrame(color) failed, HRESULT=0x%.8x', [DWord(HR)]));
    Exit;
  end;
  if FramePtr = nil then
  begin
    FBackend.LogSDK('NuiImageStreamGetNextFrame(color) returned nil frame pointer.');
    Exit;
  end;

  Locked := False;
  Tex := PNuiFrameTexture(FramePtr^.pFrameTexture);
  try
    if Tex = nil then
      FBackend.LogSDK('Color frame has nil texture pointer.')
    else
    begin
      FillChar(Rect, SizeOf(Rect), 0);
      HR := Tex^.lpVtbl^.LockRect(Tex, 0, Rect, nil, 0);
      if HR < 0 then
        FBackend.LogSDK(Format('LockRect(color) failed, HRESULT=0x%.8x', [DWord(HR)]))
      else
      begin
        Locked := True;
        FBackend.LogSDK(Format('LockRect(color) OK, Pitch=%d, Size=%d, Bits=0x%x', [Rect.Pitch, Rect.size, PtrUInt(Rect.pBits)]));

        ValidRect := (Rect.pBits <> nil) and (Rect.Pitch >= 640 * 4) and
                     (Rect.size >= 640 * 480 * 4) and (Int64(Rect.size) >= Int64(Rect.Pitch) * 480);
        if not ValidRect then
          FBackend.LogSDK(Format('LockRect(color) invalid bounds: Pitch=%d Size=%d', [Rect.Pitch, Rect.size]))
        else
        begin
          EnterCriticalSection(FBackend.FLockColor);
          try
            if FBackend.FLastColorBits <> nil then
              for Row := 0 to 479 do
                Move((PByte(Rect.pBits) + NativeUInt(Row) * NativeUInt(Rect.Pitch))^,
                     (FBackend.FLastColorBits + NativeUInt(Row) * (640 * 4))^,
                     640 * 4);
            FBackend.FLastColorInfo := AINewKinectFrameInfo(kfsColor, FramePtr^.dwFrameNumber, FramePtr^.liTimeStamp, 640, 480);
          finally
            LeaveCriticalSection(FBackend.FLockColor);
          end;

          if Assigned(FBackend.OnColorFrame) or Assigned(FBackend.OnColorFrameWithInfo) then
          begin
            TempFile := IncludeTrailingPathDelimiter(GetTempDir) + 'kinect_sdk_rgb.bmp';
            FBackend.SaveRawBGRA32PitchToBMP(Rect.pBits, Rect.Pitch, TempFile);
            FBackend.LogSDK('Color frame saved to ' + TempFile);
            FPendingColorFile := TempFile;
            Synchronize(@FireColorEvent);
          end;
        end;
      end;
    end;
  finally
    if Locked and (Tex <> nil) then
      Tex^.lpVtbl^.UnlockRect(Tex, 0);
    Tex := nil;
    HR := FBackend.NuiImageStreamReleaseFrame(StreamHandle, FramePtr);
    if HR < 0 then
    begin
      ErrMsg := Format('NuiImageStreamReleaseFrame(color) failed, HRESULT=0x%.8x', [DWord(HR)]);
      FBackend.SetLastErrorSafe(ErrMsg);
      FBackend.LogSDK(ErrMsg);
    end;
  end;
end;

procedure TSDK10FrameThread.ProcessDepth;
var
  FramePtr: PNUI_IMAGE_FRAME;
  Tex: PNuiFrameTexture;
  Rect: NUI_LOCKED_RECT;
  TempFile, ErrMsg: string;
  StreamHandle: THandle;
  HR: HRESULT;
  Locked, ValidRect: Boolean;
  PBuf: PWord;
  Row, Col: Integer;
begin
  if FBackend = nil then Exit;
  StreamHandle := FBackend.DepthStreamHandle;
  if StreamHandle = 0 then Exit;
  if not Assigned(FBackend.NuiImageStreamGetNextFrame) or
     not Assigned(FBackend.NuiImageStreamReleaseFrame) then Exit;

  FramePtr := nil;
  HR := FBackend.NuiImageStreamGetNextFrame(StreamHandle, 100, FramePtr);
  if HR < 0 then
  begin
    FBackend.LogSDK(Format('NuiImageStreamGetNextFrame(depth) failed, HRESULT=0x%.8x', [DWord(HR)]));
    Exit;
  end;
  if FramePtr = nil then
  begin
    FBackend.LogSDK('NuiImageStreamGetNextFrame(depth) returned nil frame pointer.');
    Exit;
  end;

  Locked := False;
  Tex := PNuiFrameTexture(FramePtr^.pFrameTexture);
  try
    FBackend.ReadDepthPixels(StreamHandle, FramePtr);
    if Tex = nil then
      FBackend.LogSDK('Depth frame has nil texture pointer.')
    else
    begin
      FillChar(Rect, SizeOf(Rect), 0);
      HR := Tex^.lpVtbl^.LockRect(Tex, 0, Rect, nil, 0);
      if HR < 0 then
        FBackend.LogSDK(Format('LockRect(depth) failed, HRESULT=0x%.8x', [DWord(HR)]))
      else
      begin
        Locked := True;
        FBackend.LogSDK(Format('LockRect(depth) OK, Pitch=%d, Size=%d, Bits=0x%x', [Rect.Pitch, Rect.size, PtrUInt(Rect.pBits)]));

        ValidRect := (Rect.pBits <> nil) and (Rect.Pitch >= 640 * 2) and
                     (Rect.size >= 640 * 480 * 2) and (Int64(Rect.size) >= Int64(Rect.Pitch) * 480);
        if not ValidRect then
          FBackend.LogSDK(Format('LockRect(depth) invalid bounds: Pitch=%d Size=%d', [Rect.Pitch, Rect.size]))
        else
        begin
          EnterCriticalSection(FBackend.FLockDepth);
          try
            if Length(FBackend.FLastDepthMM) = 640 * 480 then
              for Row := 0 to 479 do
              begin
                PBuf := PWord(PByte(Rect.pBits) + NativeUInt(Row) * NativeUInt(Rect.Pitch));
                for Col := 0 to 639 do
                  FBackend.FLastDepthMM[Row * 640 + Col] := PBuf[Col] shr 3;
              end;
            FBackend.FLastDepthInfo := AINewKinectFrameInfo(kfsDepth, FramePtr^.dwFrameNumber, FramePtr^.liTimeStamp, 640, 480);
          finally
            LeaveCriticalSection(FBackend.FLockDepth);
          end;

          if Assigned(FBackend.OnDepthFrame) or Assigned(FBackend.OnDepthFrameWithInfo) then
          begin
            TempFile := IncludeTrailingPathDelimiter(GetTempDir) + 'kinect_sdk_depth.bmp';
            FBackend.SaveRawDepth16PitchToBMP(Rect.pBits, Rect.Pitch, TempFile);
            FBackend.LogSDK('Depth frame saved to ' + TempFile);
            FPendingDepthFile := TempFile;
            Synchronize(@FireDepthEvent);
          end;
        end;
      end;
    end;
  finally
    if Locked and (Tex <> nil) then
      Tex^.lpVtbl^.UnlockRect(Tex, 0);
    Tex := nil;
    HR := FBackend.NuiImageStreamReleaseFrame(StreamHandle, FramePtr);
    if HR < 0 then
    begin
      ErrMsg := Format('NuiImageStreamReleaseFrame(depth) failed, HRESULT=0x%.8x', [DWord(HR)]);
      FBackend.SetLastErrorSafe(ErrMsg);
      FBackend.LogSDK(ErrMsg);
    end;
  end;
end;

procedure TSDK10FrameThread.ProcessSkeleton;
const
  FOCAL_640 = 571.26;
var
  Frame: NUI_SKELETON_FRAME;
  Smooth: NUI_TRANSFORM_SMOOTH_PARAMETERS;
  Bodies: TAIKinectBodies;
  I, J, N: Integer;
  HR: HRESULT;
  TrackedCount: Integer;
  PositionOnlyCount: Integer;
  StateList: string;
  V: TNuiVector4;
  JT: TAIKinectJointType;
begin
  if FBackend = nil then Exit;
  if not Assigned(FBackend.OnSkeletonFrame) then Exit;
  if not Assigned(FBackend.NuiSkeletonGetNextFrame) then Exit;

  FillChar(Frame, SizeOf(Frame), 0);
  HR := FBackend.NuiSkeletonGetNextFrame(100, Frame);
  Inc(FSkeletonPollCount);
  if HR < 0 then
  begin
    Inc(FSkeletonFailCount);
    if (FSkeletonFailCount mod 30) = 1 then
      FBackend.LogSDK(Format('NuiSkeletonGetNextFrame failed, HRESULT=0x%.8x', [DWord(HR)]));
    Exit;
  end;
  FSkeletonFailCount := 0;

  if Assigned(FBackend.NuiTransformSmooth) then
  begin
    Smooth.fSmoothing := FBackend.FSkeletonSmooth;
    Smooth.fCorrection := 0.5;
    Smooth.fPrediction := 0.5;
    Smooth.fJitterRadius := 0.05;
    Smooth.fMaxDeviationRadius := 0.04;
    FBackend.NuiTransformSmooth(Frame, @Smooth);
  end;

  SetLength(Bodies, 0);
  TrackedCount := 0;
  PositionOnlyCount := 0;
  StateList := '';
  for I := 0 to NUI_SKELETON_COUNT - 1 do
  begin
    if StateList <> '' then
      StateList := StateList + ',';
    StateList := StateList + IntToStr(Frame.SkeletonData[I].eTrackingState);

    case Frame.SkeletonData[I].eTrackingState of
      1: Inc(PositionOnlyCount);
      2: Inc(TrackedCount);
    end;

    if Frame.SkeletonData[I].eTrackingState in [1, 2] then
    begin
      N := Length(Bodies);
      SetLength(Bodies, N + 1);
      Bodies[N].TrackingId := Integer(Frame.SkeletonData[I].dwTrackingID);
      Bodies[N].Tracked := Frame.SkeletonData[I].eTrackingState = 2;
      for J := 0 to NUI_SKELETON_POSITION_COUNT - 1 do
      begin
        JT := TAIKinectJointType(J);
        Bodies[N].Joints[JT].JointType := JT;
        Bodies[N].Joints[JT].X := 0;
        Bodies[N].Joints[JT].Y := 0;
        Bodies[N].Joints[JT].Z := 0;
        Bodies[N].Joints[JT].ScreenX := -1;
        Bodies[N].Joints[JT].ScreenY := -1;
        Bodies[N].Joints[JT].State := ktNotTracked;
      end;

      if not Bodies[N].Tracked then
      begin
        V := Frame.SkeletonData[I].Position;
        Bodies[N].Joints[kjHipCenter].X := V.x;
        Bodies[N].Joints[kjHipCenter].Y := V.y;
        Bodies[N].Joints[kjHipCenter].Z := V.z;
        if V.z > 0.1 then
        begin
          Bodies[N].Joints[kjHipCenter].ScreenX := Round(320 + (V.x / V.z) * FOCAL_640);
          Bodies[N].Joints[kjHipCenter].ScreenY := Round(240 - (V.y / V.z) * FOCAL_640);
        end;
      end
      else
        for J := 0 to NUI_SKELETON_POSITION_COUNT - 1 do
        begin
        JT := TAIKinectJointType(J);
        V := Frame.SkeletonData[I].SkeletonPositions[J];
        Bodies[N].Joints[JT].JointType := JT;
        Bodies[N].Joints[JT].X := V.x;
        Bodies[N].Joints[JT].Y := V.y;
        Bodies[N].Joints[JT].Z := V.z;
        if V.z > 0.1 then
        begin
          Bodies[N].Joints[JT].ScreenX := Round(320 + (V.x / V.z) * FOCAL_640);
          Bodies[N].Joints[JT].ScreenY := Round(240 - (V.y / V.z) * FOCAL_640);
        end
        else
        begin
          Bodies[N].Joints[JT].ScreenX := -1;
          Bodies[N].Joints[JT].ScreenY := -1;
        end;
        case Frame.SkeletonData[I].eSkeletonPositionTrackingState[J] of
          2: Bodies[N].Joints[JT].State := ktTracked;
          1: Bodies[N].Joints[JT].State := ktInferred;
          else Bodies[N].Joints[JT].State := ktNotTracked;
        end;
      end;
    end;
  end;

  if ((FSkeletonPollCount mod 30) = 1) or (TrackedCount > 0) or (PositionOnlyCount > 0) then
    FBackend.LogSDK(Format('Skeleton frame=%d states=[%s] tracked=%d positionOnly=%d bodies=%d flags=0x%.8x seated=%s smooth=%.2f',
      [Frame.dwFrameNumber, StateList, TrackedCount, PositionOnlyCount, Length(Bodies),
       Frame.dwFlags, BoolToStr(FBackend.FSkeletonSeated, True), FBackend.FSkeletonSmooth]));

  EnterCriticalSection(FBackend.FLockState);
  try
    FBackend.FLastSkeletonInfo := AINewKinectFrameInfo(kfsSkeleton, Frame.dwFrameNumber, Frame.liTimeStamp, 640, 480);
  finally
    LeaveCriticalSection(FBackend.FLockState);
  end;
  FPendingBodies := Bodies;
  Synchronize(@FireSkeletonEvent);
end;
procedure TSDK10FrameThread.Execute;
var
  SavedMask: TFPUExceptionMask;
begin
  SavedMask := GetExceptionMask;
  SetExceptionMask(SavedMask + [exZeroDivide, exInvalidOp, exOverflow, exUnderflow]);
  try
    while not Terminated do
    begin
      if FBackend.Connected then
      begin
        if FColorActive then ProcessColor;
        if FDepthActive then ProcessDepth;
        if FSkeletonActive then ProcessSkeleton;
      end;
      Sleep(10); // Decreased sleep for higher frame responsiveness
    end;
  finally
    SetExceptionMask(SavedMask);
  end;
end;

{ TAIKinectSDK10Backend }

type
  PNuiShutdownState = ^TNuiShutdownState;
  TNuiShutdownState = record
    Proc: TNuiShutdown;
    DoneFlag: LongInt;
    RefCount: LongInt;
  end;

  TNuiShutdownThread = class(TThread)
  private
    FState: PNuiShutdownState;
  protected
    procedure Execute; override;
  public
    constructor Create(AState: PNuiShutdownState);
  end;

constructor TNuiShutdownThread.Create(AState: PNuiShutdownState);
begin
  inherited Create(True);
  FState := AState;
  FreeOnTerminate := True;
end;

procedure TNuiShutdownThread.Execute;
var
  SavedMask: TFPUExceptionMask;
begin
  SavedMask := GetExceptionMask;
  SetExceptionMask(SavedMask + [exZeroDivide, exInvalidOp, exOverflow, exUnderflow]);
  try
    try
      if (FState <> nil) and Assigned(FState^.Proc) then
        FState^.Proc();
    except
    end;
  finally
    SetExceptionMask(SavedMask);
    if FState <> nil then
    begin
      InterlockedExchange(FState^.DoneFlag, 1);
      if InterlockedDecrement(FState^.RefCount) = 0 then
        Dispose(FState);
    end;
  end;
end;

procedure TAIKinectSDK10Backend.LogSDK(const AMsg: string);
const
  MAX_LOG_BYTES = 1024 * 1024; // 1 MB cap
var
  F: TextFile;
  LogFile: string;
  SR: TSearchRec;
  NeedTruncate: Boolean;
begin
  if not FDebugLogging then Exit;
  LogFile := IncludeTrailingPathDelimiter(GetTempDir) + 'aikinect_sdk10_backend.log';
  EnterCriticalSection(FLockLog);
  try
    try
      NeedTruncate := False;
      if FindFirst(LogFile, faAnyFile, SR) = 0 then
      begin
        try
          NeedTruncate := SR.Size >= MAX_LOG_BYTES;
        finally
          FindClose(SR);
        end;
      end;
      AssignFile(F, LogFile);
      if FileExists(LogFile) and (not NeedTruncate) then
        Append(F)
      else
        Rewrite(F);
      try
        WriteLn(F, FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', Now) + ' ' + AMsg);
        Flush(F);
      finally
        CloseFile(F);
      end;
    except
    end;
  finally
    LeaveCriticalSection(FLockLog);
  end;
end;

function TAIKinectSDK10Backend.GetLastError: string;
begin
  EnterCriticalSection(FLockState);
  try
    Result := FLastError;
  finally
    LeaveCriticalSection(FLockState);
  end;
end;

procedure TAIKinectSDK10Backend.SetLastErrorSafe(const AMsg: string);
begin
  EnterCriticalSection(FLockState);
  try
    FLastError := AMsg;
  finally
    LeaveCriticalSection(FLockState);
  end;
end;

procedure TAIKinectSDK10Backend.ClearFunctions;
begin
  NuiGetSensorCount := nil;
  NuiInitialize := nil;
  NuiShutdown := nil;
  NuiImageStreamOpen := nil;
  NuiImageStreamGetNextFrame := nil;
  NuiImageStreamReleaseFrame := nil;
  NuiCameraElevationSetAngle := nil;
  NuiLedSetColor := nil;
  NuiSkeletonTrackingEnable := nil;
  NuiSkeletonTrackingDisable := nil;
  NuiSkeletonGetNextFrame := nil;
  NuiTransformSmooth := nil;
  NuiAccelerometerGetCurrentReading := nil;
end;
class function TAIKinectSDK10Backend.DetectDeviceCount: Integer;
var
  Lib: TLibHandle;
  GetCountFunc: TNuiGetSensorCount;
  Count: Integer;
begin
  Result := 0;
  Lib := SafeLoadLibrary('Kinect10.dll');
  if Lib = NilHandle then Exit(0);
  try
    GetCountFunc := TNuiGetSensorCount(GetProcAddress(Lib, 'NuiGetSensorCount'));
    if Assigned(GetCountFunc) then
    begin
      Count := 0;
      if GetCountFunc(Count) = 0 then
        Result := Count;
    end;
  finally
    FreeLibrary(Lib);
  end;
end;

function TAIKinectSDK10Backend.SupportsColor: Boolean;
begin
  Result := True;
end;

function TAIKinectSDK10Backend.SupportsDepth: Boolean;
begin
  Result := True;
end;

function TAIKinectSDK10Backend.SupportsSkeleton: Boolean;
begin
  Result := True;
end;

function TAIKinectSDK10Backend.SupportsAudio: Boolean;
begin
  Result := False; // SDK audio stream requires separate DMO beamforming implementation
end;

function TAIKinectSDK10Backend.SupportsTilt: Boolean;
begin
  Result := True;
end;

function TAIKinectSDK10Backend.BackendName: string;
begin
  Result := 'Microsoft Kinect SDK 1.8 (Kinect10.dll)';
end;

constructor TAIKinectSDK10Backend.Create(ADeviceIndex: Integer; AModel: TAIKinectModel);
begin
  inherited Create(ADeviceIndex, AModel);
  FLibHandle := NilHandle;
  FColorStreamHandle := 0;
  FDepthStreamHandle := 0;
  FSkeletonSeated := True;
  FSkeletonSmooth := 0.5;
  FSkeletonUnavailable := False;
  FDebugLogging := False;

  InitCriticalSection(FLockColor);
  InitCriticalSection(FLockDepth);
  InitCriticalSection(FLockState);
  InitCriticalSection(FLockLog);
  GetMem(FLastColorBits, 640 * 480 * 4);
  FillChar(FLastColorBits^, 640 * 480 * 4, 0);
  SetLength(FLastDepthMM, 640 * 480);
  FillChar(FLastDepthMM[0], 640 * 480 * SizeOf(Word), 0);
  FillChar(FLastColorInfo, SizeOf(FLastColorInfo), 0);
  FillChar(FLastDepthInfo, SizeOf(FLastDepthInfo), 0);
  FillChar(FLastSkeletonInfo, SizeOf(FLastSkeletonInfo), 0);
end;

destructor TAIKinectSDK10Backend.Destroy;
begin
  Close;
  DoneCriticalSection(FLockLog);
  DoneCriticalSection(FLockState);
  DoneCriticalSection(FLockColor);
  DoneCriticalSection(FLockDepth);
  if FLastColorBits <> nil then
  begin
    FreeMem(FLastColorBits);
    FLastColorBits := nil;
  end;
  SetLength(FLastDepthMM, 0);
  inherited Destroy;
end;

function TAIKinectSDK10Backend.CopyLastColorFrame(ABitmap: Graphics.TBitmap): Boolean;
var
  MS: TMemoryStream;
  DataSize: DWord;
  BmpHeader: array[0..53] of Byte;

  procedure WriteWordAt(Offset: Integer; V: Word);
  begin
    Move(V, BmpHeader[Offset], 2);
  end;

  procedure WriteDWordAt(Offset: Integer; V: DWord);
  begin
    Move(V, BmpHeader[Offset], 4);
  end;

  procedure WriteLongIntAt(Offset: Integer; V: LongInt);
  begin
    Move(V, BmpHeader[Offset], 4);
  end;

begin
  Result := False;
  if ABitmap = nil then Exit;
  DataSize := 640 * 480 * 4;

  FillChar(BmpHeader[0], 54, 0);
  WriteWordAt(0, $4D42);                      // 'BM'
  WriteDWordAt(2, 54 + DataSize);             // Total size
  WriteDWordAt(10, 54);                       // Offset to bits
  WriteDWordAt(14, 40);                       // BITMAPINFOHEADER size
  WriteLongIntAt(18, 640);                    // Width
  WriteLongIntAt(22, -480);                   // Height top-down
  WriteWordAt(26, 1);                         // Planes
  WriteWordAt(28, 32);                        // 32-bit BGRA
  WriteDWordAt(30, 0);                        // BI_RGB
  WriteDWordAt(34, DataSize);                 // Image size
  WriteLongIntAt(38, 2835);
  WriteLongIntAt(42, 2835);

  MS := TMemoryStream.Create;
  try
    MS.WriteBuffer(BmpHeader[0], 54);
    EnterCriticalSection(FLockColor);
    try
      if FLastColorBits <> nil then
        MS.WriteBuffer(FLastColorBits^, DataSize)
      else
        Exit(False);
    finally
      LeaveCriticalSection(FLockColor);
    end;
    MS.Position := 0;
    ABitmap.LoadFromStream(MS);
    Result := True;
  finally
    MS.Free;
  end;
end;

function TAIKinectSDK10Backend.GetLastColorFrameInfo(out AInfo: TAIKinectFrameInfo): Boolean;
begin
  EnterCriticalSection(FLockColor);
  try
    AInfo := FLastColorInfo;
    Result := FLastColorInfo.FrameNumber > 0;
  finally
    LeaveCriticalSection(FLockColor);
  end;
end;

function TAIKinectSDK10Backend.GetDepthAt(AX, AY: Integer): Word;
begin
  Result := 0;
  if (AX < 0) or (AX >= 640) or (AY < 0) or (AY >= 480) then Exit;
  EnterCriticalSection(FLockDepth);
  try
    if Length(FLastDepthMM) = 640 * 480 then
      Result := FLastDepthMM[AY * 640 + AX];
  finally
    LeaveCriticalSection(FLockDepth);
  end;
end;

procedure TAIKinectSDK10Backend.OpenSensorObject;
var Make: TNuiCreateSensorByIndex; Id: PWideChar; S: string;
begin
  FSensor := nil; FMapper := nil;
  FHasDepthPixels := False;
  FSensorName := '';
  Make := TNuiCreateSensorByIndex(GetProcAddress(FLibHandle, 'NuiCreateSensorByIndex'));
  { antes do SDK 1.6 a tabela do sensor e menor: sem o mapa, fica so a API plana }
  if not Assigned(Make) or not Assigned(GetProcAddress(FLibHandle, 'NuiCreateCoordinateMapperFromParameters')) then Exit;
  if (Make(FDeviceIndex, FSensor) < 0) or (FSensor = nil) then begin FSensor := nil; Exit; end;
  Id := TNuiSensorId(FSensor^.lpVtbl^[VT_SENSOR_UNIQUE_ID])(FSensor);
  S := '';
  if Id <> nil then S := UpperCase(string(WideString(Id)));
  if Pos('PID_02AE', S) > 0 then FSensorName := 'Kinect 360'
  else if Pos('PID_02BF', S) > 0 then FSensorName := 'Kinect for Windows';
  if TNuiSensorGetMapper(FSensor^.lpVtbl^[VT_SENSOR_MAPPER])(FSensor, FMapper) < 0 then FMapper := nil;
end;

procedure TAIKinectSDK10Backend.CloseSensorObject;
begin
  if FMapper <> nil then TNuiComRelease(FMapper^.lpVtbl^[VT_RELEASE])(FMapper);
  if FSensor <> nil then TNuiComRelease(FSensor^.lpVtbl^[VT_RELEASE])(FSensor);
  FMapper := nil; FSensor := nil;
  FHasDepthPixels := False;
end;

{ chamado pela linha de leitura, com o quadro ainda aberto }
procedure TAIKinectSDK10Backend.ReadDepthPixels(AStream: THandle; AFrame: Pointer);
var Tex: PNuiFrameTexture; Near: LongBool; R: NUI_LOCKED_RECT; Row: Integer;
begin
  if (FSensor = nil) or (FMapper = nil) then Exit;
  Tex := nil; Near := False;
  if (TNuiSensorDepthPixels(FSensor^.lpVtbl^[VT_SENSOR_DEPTH_PIXELS])(FSensor, AStream, AFrame, @Near, Tex) < 0) or
    (Tex = nil) then Exit;
  FillChar(R, SizeOf(R), 0);
  if Tex^.lpVtbl^.LockRect(Tex, 0, R, nil, 0) >= 0 then
  begin
    if (R.pBits <> nil) and (R.Pitch >= 640 * 4) and
       (R.size >= 640 * 480 * 4) and (Int64(R.size) >= Int64(R.Pitch) * 480) then
    begin
      EnterCriticalSection(FLockDepth);
      try
        SetLength(FDepthPixels, 640 * 480);
        for Row := 0 to 479 do
          Move((PByte(R.pBits) + NativeUInt(Row) * NativeUInt(R.Pitch))^,
               FDepthPixels[Row * 640], 640 * 4);
        FHasDepthPixels := True;
      finally LeaveCriticalSection(FLockDepth); end;
    end;
    Tex^.lpVtbl^.UnlockRect(Tex, 0);
  end;
  Tex^.lpVtbl^.Release(Tex);
end;

function TAIKinectSDK10Backend.SensorName: string;
begin
  Result := FSensorName;
end;

function TAIKinectSDK10Backend.SetNearMode(AEnabled: Boolean): Boolean;
var F: DWord;
begin
  Result := False;
  if (FSensor = nil) or (FDepthStreamHandle = 0) then Exit;
  if AEnabled then F := NUI_IMAGE_STREAM_FLAG_ENABLE_NEAR_MODE else F := 0;
  Result := TNuiSensorSetFlags(FSensor^.lpVtbl^[VT_SENSOR_SET_FLAGS])(FSensor, FDepthStreamHandle, F) >= 0;
  { modelo com outro codigo USB: o proprio aparelho diz se tem o modo proximo }
  if AEnabled and (FSensorName = '') then
    if Result then FSensorName := 'Kinect for Windows' else FSensorName := 'Kinect 360';
end;

function TAIKinectSDK10Backend.CopyDepthOnColor(out AMap: array of Word): Boolean;
var Px: array of LongWord; Pts: array of LongInt; I, X, Y: Integer; D: Word; SavedMask: TFPUExceptionMask;
begin
  Result := False;
  if Length(AMap) < 640 * 480 then Exit;
  FillChar(AMap[0], Length(AMap) * SizeOf(Word), 0);
  if FMapper = nil then Exit;
  Px := nil; Pts := nil;
  EnterCriticalSection(FLockDepth);
  try
    if not FHasDepthPixels then Exit;
    Px := Copy(FDepthPixels);
  finally LeaveCriticalSection(FLockDepth); end;
  SetLength(Pts, 640 * 480 * 2);
  SavedMask := GetExceptionMask;
  SetExceptionMask(SavedMask + [exZeroDivide, exInvalidOp, exOverflow, exUnderflow]);
  try
    if TNuiMapDepthToColor(FMapper^.lpVtbl^[VT_MAPPER_DEPTH_TO_COLOR])(FMapper, NUI_IMAGE_RESOLUTION_640x480,
      640 * 480, @Px[0], NUI_IMAGE_TYPE_COLOR, NUI_IMAGE_RESOLUTION_640x480, 640 * 480, @Pts[0]) < 0 then Exit;
  finally SetExceptionMask(SavedMask); end;
  for I := 0 to 640 * 480 - 1 do
  begin
    D := Px[I] shr 16;
    if D = 0 then Continue;
    X := Pts[I * 2]; Y := Pts[I * 2 + 1];
    if (X < 0) or (Y < 0) or (X > 639) or (Y > 479) then Continue;
    { dois pontos no mesmo lugar: vale o que esta na frente }
    if (AMap[Y * 640 + X] = 0) or (AMap[Y * 640 + X] > D) then AMap[Y * 640 + X] := D;
  end;
  Result := True;
end;

function TAIKinectSDK10Backend.CopyDepthMap(out AMap: array of Word): Boolean;
var
  Len: Integer;
begin
  Result := False;
  Len := Length(AMap);
  if Len < 640 * 480 then Exit;
  EnterCriticalSection(FLockDepth);
  try
    if Length(FLastDepthMM) = 640 * 480 then
    begin
      Move(FLastDepthMM[0], AMap[0], 640 * 480 * SizeOf(Word));
      Result := True;
    end;
  finally
    LeaveCriticalSection(FLockDepth);
  end;
end;

function TAIKinectSDK10Backend.GetDepthPointCloud(out ACloud: TAIKinectPointCloud; AColored: Boolean; AStep: Integer): Boolean;
const
  FOCAL_640 = 571.26;
var
  X, Y, Count, Capacity: Integer;
  DepthVal: Word;
  ZMeters, XMeters, YMeters: Single;
  ColorIdx: Integer;
begin
  Result := False;
  if AStep < 1 then AStep := 4;
  Capacity := ((640 div AStep) + 1) * ((480 div AStep) + 1);
  SetLength(ACloud, Capacity);
  Count := 0;

  EnterCriticalSection(FLockDepth);
  try
    if Length(FLastDepthMM) < 640 * 480 then Exit;
    if AColored then EnterCriticalSection(FLockColor);
    try
      Y := 0;
      while Y < 480 do
      begin
        X := 0;
        while X < 640 do
        begin
          DepthVal := FLastDepthMM[Y * 640 + X];
          if (DepthVal >= 400) and (DepthVal <= 4000) then
          begin
            ZMeters := DepthVal / 1000.0;
            XMeters := (X - 320) * ZMeters * (1.0 / FOCAL_640);
            YMeters := (240 - Y) * ZMeters * (1.0 / FOCAL_640);

            ACloud[Count].X := XMeters;
            ACloud[Count].Y := YMeters;
            ACloud[Count].Z := ZMeters;
            if AColored and (FLastColorBits <> nil) then
            begin
              ColorIdx := (Y * 640 + X) * 4;
              ACloud[Count].B := FLastColorBits[ColorIdx];
              ACloud[Count].G := FLastColorBits[ColorIdx + 1];
              ACloud[Count].R := FLastColorBits[ColorIdx + 2];
            end
            else
            begin
              ACloud[Count].R := 200;
              ACloud[Count].G := 200;
              ACloud[Count].B := 200;
            end;
            Inc(Count);
          end;
          Inc(X, AStep);
        end;
        Inc(Y, AStep);
      end;
      SetLength(ACloud, Count);
      Result := Count > 0;
    finally
      if AColored then LeaveCriticalSection(FLockColor);
    end;
  finally
    LeaveCriticalSection(FLockDepth);
  end;
end;

function TAIKinectSDK10Backend.GetLastDepthFrameInfo(out AInfo: TAIKinectFrameInfo): Boolean;
begin
  EnterCriticalSection(FLockDepth);
  try
    AInfo := FLastDepthInfo;
    Result := FLastDepthInfo.FrameNumber > 0;
  finally
    LeaveCriticalSection(FLockDepth);
  end;
end;

function TAIKinectSDK10Backend.GetLastSkeletonFrameInfo(out AInfo: TAIKinectFrameInfo): Boolean;
begin
  EnterCriticalSection(FLockState);
  try
    AInfo := FLastSkeletonInfo;
    Result := FLastSkeletonInfo.FrameNumber > 0;
  finally
    LeaveCriticalSection(FLockState);
  end;
end;

function TAIKinectSDK10Backend.LoadFunctions: Boolean;
begin
  NuiGetSensorCount := TNuiGetSensorCount(GetProcAddress(FLibHandle, 'NuiGetSensorCount'));
  NuiInitialize := TNuiInitialize(GetProcAddress(FLibHandle, 'NuiInitialize'));
  NuiShutdown := TNuiShutdown(GetProcAddress(FLibHandle, 'NuiShutdown'));
  NuiImageStreamOpen := TNuiImageStreamOpen(GetProcAddress(FLibHandle, 'NuiImageStreamOpen'));
  NuiImageStreamGetNextFrame := TNuiImageStreamGetNextFrame(GetProcAddress(FLibHandle, 'NuiImageStreamGetNextFrame'));
  NuiImageStreamReleaseFrame := TNuiImageStreamReleaseFrame(GetProcAddress(FLibHandle, 'NuiImageStreamReleaseFrame'));
  NuiCameraElevationSetAngle := TNuiCameraElevationSetAngle(GetProcAddress(FLibHandle, 'NuiCameraElevationSetAngle'));
  NuiLedSetColor := TNuiLedSetColor(GetProcAddress(FLibHandle, 'NuiLedSetColor'));
  NuiSkeletonTrackingEnable := TNuiSkeletonTrackingEnable(GetProcAddress(FLibHandle, 'NuiSkeletonTrackingEnable'));
  NuiSkeletonTrackingDisable := TNuiSkeletonTrackingDisable(GetProcAddress(FLibHandle, 'NuiSkeletonTrackingDisable'));
  NuiSkeletonGetNextFrame := TNuiSkeletonGetNextFrame(GetProcAddress(FLibHandle, 'NuiSkeletonGetNextFrame'));
  NuiTransformSmooth := TNuiTransformSmooth(GetProcAddress(FLibHandle, 'NuiTransformSmooth'));
  NuiAccelerometerGetCurrentReading := TNuiAccelerometerGetCurrentReading(GetProcAddress(FLibHandle, 'NuiAccelerometerGetCurrentReading'));

  Result := Assigned(NuiInitialize) and Assigned(NuiShutdown) and
            Assigned(NuiImageStreamOpen) and Assigned(NuiImageStreamGetNextFrame) and
            Assigned(NuiImageStreamReleaseFrame);
end;

function TAIKinectSDK10Backend.Open: Boolean;
var
  SDKPath, ErrMsg: string;
  SavedMask: TFPUExceptionMask;
  HR: HRESULT;
begin
  Result := False;
  if FDeviceIndex <> 0 then
  begin
    SetLastErrorSafe('SDK10 backend supports only device index 0 (NuiInitialize opens the default sensor).');
    Exit;
  end;
  SavedMask := GetExceptionMask;
  SetExceptionMask(SavedMask + [exZeroDivide, exInvalidOp, exOverflow, exUnderflow]);
  try
    try
      FLibHandle := SafeLoadLibrary('Kinect10.dll');
      if FLibHandle = NilHandle then
      begin
        SDKPath := GetEnvironmentVariable('WINDIR');
        if SDKPath <> '' then
        begin
          SDKPath := IncludeTrailingPathDelimiter(SDKPath) + 'System32\Kinect10.dll';
          if FileExists(SDKPath) then
            FLibHandle := SafeLoadLibrary(SDKPath);
        end;
      end;

      if FLibHandle = NilHandle then
      begin
        SetLastErrorSafe(Format(
          'Kinect10.dll not found (application is %d-bit). ' +
          'Install the Kinect for Windows SDK 1.8 (or Runtime 1.8). ' +
          'The DLL bitness must match the application bitness.',
          [SizeOf(Pointer) * 8]));
        Exit;
      end;
      
      if not LoadFunctions then
      begin
        SetLastErrorSafe('Failed to load function pointers from Kinect10.dll.');
        Exit;
      end;

      FSkeletonUnavailable := False;
      LogSDK('Calling NuiInitialize with color, depth and skeleton.');
      HR := NuiInitialize(NUI_INITIALIZE_FLAG_USES_DEPTH or NUI_INITIALIZE_FLAG_USES_COLOR or NUI_INITIALIZE_FLAG_USES_SKELETON);
      if HR < 0 then
      begin
        LogSDK(Format('NuiInitialize with skeleton failed, HRESULT=0x%.8x. Retrying color/depth only.', [DWord(HR)]));
        FSkeletonUnavailable := True;
        HR := NuiInitialize(NUI_INITIALIZE_FLAG_USES_DEPTH or NUI_INITIALIZE_FLAG_USES_COLOR);
      end;
      if HR < 0 then
      begin
        SetLastErrorSafe(Format('Failed to initialize Kinect SDK NuiInitialize, HRESULT=0x%.8x (Kinect device disconnected or busy).', [DWord(HR)]));
        Exit;
      end;

      FConnected := True;
      OpenSensorObject;
      FTimer := TSDK10FrameThread.Create(Self);
      FTimer.Start;
      Result := True;
    except
      on E: Exception do
      begin
        ErrMsg := 'Exception in TAIKinectSDK10Backend.Open: ' + E.ClassName + ': ' + E.Message;
        SetLastErrorSafe(ErrMsg);
        LogSDK(ErrMsg);
      end;
    end;
  finally
    if not Result then
    begin
      FConnected := False;
      CloseSensorObject;
      ClearFunctions;
      if FLibHandle <> NilHandle then
      begin
        UnloadLibrary(FLibHandle);
        FLibHandle := NilHandle;
      end;
    end;
    SetExceptionMask(SavedMask);
  end;
end;

procedure TAIKinectSDK10Backend.Close;
const
  SHUTDOWN_TIMEOUT_MS = 3000;
var
  SavedMask: TFPUExceptionMask;
  ShutdownProc: TNuiShutdown;
  ShutdownState: PNuiShutdownState;
  ShutdownThread: TNuiShutdownThread;
  ShutdownCompleted: Boolean;
  StartTick: QWord;
  ErrMsg: string;
begin
  SavedMask := GetExceptionMask;
  SetExceptionMask(SavedMask + [exZeroDivide, exInvalidOp, exOverflow, exUnderflow]);
  try
    FConnected := False;

    if Assigned(FTimer) then
    begin
      TSDK10FrameThread(FTimer).ColorActive := False;
      TSDK10FrameThread(FTimer).DepthActive := False;
      TSDK10FrameThread(FTimer).SkeletonActive := False;
      FTimer.Terminate;
      FTimer.WaitFor;
      FreeAndNil(FTimer);
    end;
    if Assigned(NuiSkeletonTrackingDisable) then
    begin
      try
        NuiSkeletonTrackingDisable();
      except
        on E: Exception do
        begin
          ErrMsg := 'Exception in NuiSkeletonTrackingDisable: ' + E.ClassName + ': ' + E.Message;
          SetLastErrorSafe(ErrMsg);
          LogSDK(ErrMsg);
        end;
      end;
    end;

    FColorStreamHandle := 0;
    FDepthStreamHandle := 0;

    CloseSensorObject;
    ShutdownCompleted := True;
    ShutdownProc := NuiShutdown;
    NuiShutdown := nil;
    if Assigned(ShutdownProc) then
    begin
      LogSDK('Calling NuiShutdown on helper thread with bounded timeout.');
      New(ShutdownState);
      ShutdownState^.Proc := ShutdownProc;
      ShutdownState^.DoneFlag := 0;
      ShutdownState^.RefCount := 2;
      try
        ShutdownThread := TNuiShutdownThread.Create(ShutdownState);
        ShutdownThread.Start;
        StartTick := GetTickCount64;
        while (InterlockedCompareExchange(ShutdownState^.DoneFlag, 0, 0) = 0) and
              (GetTickCount64 - StartTick < SHUTDOWN_TIMEOUT_MS) do
          Sleep(20);
        ShutdownCompleted := InterlockedCompareExchange(ShutdownState^.DoneFlag, 0, 0) <> 0;
        if ShutdownCompleted then
          LogSDK('NuiShutdown returned.')
        else
        begin
          ErrMsg := 'Timed out waiting for Kinect SDK NuiShutdown; leaving DLL loaded to prevent crash.';
          SetLastErrorSafe(ErrMsg);
          LogSDK(ErrMsg);
        end;
      finally
        if InterlockedDecrement(ShutdownState^.RefCount) = 0 then
          Dispose(ShutdownState);
      end;
    end;

    ClearFunctions;

    if (FLibHandle <> NilHandle) and ShutdownCompleted then
    begin
      UnloadLibrary(FLibHandle);
      FLibHandle := NilHandle;
    end;
  finally
    SetExceptionMask(SavedMask);
  end;
end;
function TAIKinectSDK10Backend.SetTiltAngle(AAngle: Integer): Boolean;
var
  SavedMask: TFPUExceptionMask;
begin
  Result := False;
  if not FConnected or not Assigned(NuiCameraElevationSetAngle) then Exit;
  
  SavedMask := GetExceptionMask;
  SetExceptionMask(SavedMask + [exZeroDivide, exInvalidOp, exOverflow, exUnderflow]);
  try
    Result := NuiCameraElevationSetAngle(AAngle) >= 0;
  finally
    SetExceptionMask(SavedMask);
  end;
end;

function TAIKinectSDK10Backend.SetLedColor(AColor: TAIKinectLed): Boolean;
var
  SavedMask: TFPUExceptionMask;
  ColorVal: DWord;
begin
  Result := False;
  if not FConnected or not Assigned(NuiLedSetColor) then Exit;
  
  case AColor of
    klOff: ColorVal := 0;
    klGreen: ColorVal := 1;
    klRed: ColorVal := 2;
    klYellow: ColorVal := 3;
    klBlinkGreen: ColorVal := 4;
    klBlinkRedYellow: ColorVal := 5;
    else ColorVal := 1;
  end;
  
  SavedMask := GetExceptionMask;
  SetExceptionMask(SavedMask + [exZeroDivide, exInvalidOp, exOverflow, exUnderflow]);
  try
    Result := NuiLedSetColor(ColorVal) >= 0;
  finally
    SetExceptionMask(SavedMask);
  end;
end;

function TAIKinectSDK10Backend.ReadAccelerometer(out AX, AY, AZ: Double): Boolean;
var
  SavedMask: TFPUExceptionMask;
  Reading: TNuiVector4;
begin
  AX := 0.0;
  AY := 0.0;
  AZ := 0.0;
  Result := False;
  if not FConnected or not Assigned(NuiAccelerometerGetCurrentReading) then
  begin
    SetLastErrorSafe('Accelerometer reading unavailable (not connected or NuiAccelerometerGetCurrentReading not exported).');
    Exit;
  end;

  SavedMask := GetExceptionMask;
  SetExceptionMask(SavedMask + [exZeroDivide, exInvalidOp, exOverflow, exUnderflow]);
  try
    FillChar(Reading, SizeOf(Reading), 0);
    if NuiAccelerometerGetCurrentReading(Reading) >= 0 then
    begin
      AX := Reading.x;
      AY := Reading.y;
      AZ := Reading.z;
      Result := True;
    end;
  finally
    SetExceptionMask(SavedMask);
  end;
end;

function TAIKinectSDK10Backend.StartColorStream: Boolean;
var
  SavedMask: TFPUExceptionMask;
  HR: HRESULT;
  ErrMsg: string;
begin
  Result := False;
  if not FConnected then
  begin
    SetLastErrorSafe('Kinect SDK10 backend is not connected.');
    Exit;
  end;
  if not Assigned(NuiImageStreamOpen) then
  begin
    SetLastErrorSafe('NuiImageStreamOpen function is not loaded.');
    Exit;
  end;

  SavedMask := GetExceptionMask;
  SetExceptionMask(SavedMask + [exZeroDivide, exInvalidOp, exOverflow, exUnderflow]);
  try
    try
      HR := NuiImageStreamOpen(NUI_IMAGE_TYPE_COLOR, NUI_IMAGE_RESOLUTION_640x480,
              0, 2, 0, FColorStreamHandle);
      if HR >= 0 then
      begin
        if Assigned(FTimer) then
          TSDK10FrameThread(FTimer).ColorActive := True;
        Result := True;
      end
      else
      begin
        ErrMsg := Format('NuiImageStreamOpen(color) failed, HRESULT=0x%.8x', [DWord(HR)]);
        SetLastErrorSafe(ErrMsg);
        LogSDK(ErrMsg);
      end;
    except
      on E: Exception do
      begin
        SetLastErrorSafe('Exception in TAIKinectSDK10Backend.StartColorStream: ' + E.ClassName + ': ' + E.Message);
      end;
    end;
  finally
    SetExceptionMask(SavedMask);
  end;
end;

procedure TAIKinectSDK10Backend.StopColorStream;
begin
  if Assigned(FTimer) then
    TSDK10FrameThread(FTimer).ColorActive := False;
  FColorStreamHandle := 0;
end;

function TAIKinectSDK10Backend.StartDepthStream: Boolean;
var
  SavedMask: TFPUExceptionMask;
  HR: HRESULT;
begin
  Result := False;
  if not FConnected then
  begin
    SetLastErrorSafe('Kinect SDK10 backend is not connected.');
    Exit;
  end;
  if not Assigned(NuiImageStreamOpen) then
  begin
    SetLastErrorSafe('NuiImageStreamOpen function is not loaded.');
    Exit;
  end;

  SavedMask := GetExceptionMask;
  SetExceptionMask(SavedMask + [exZeroDivide, exInvalidOp, exOverflow, exUnderflow]);
  try
    try
      HR := NuiImageStreamOpen(NUI_IMAGE_TYPE_DEPTH, NUI_IMAGE_RESOLUTION_640x480,
              0, 2, 0, FDepthStreamHandle);
      if HR >= 0 then
      begin
        if Assigned(FTimer) then
          TSDK10FrameThread(FTimer).DepthActive := True;
        Result := True;
      end
      else
        SetLastErrorSafe(Format('NuiImageStreamOpen(depth) failed, HRESULT=0x%.8x', [DWord(HR)]));
    except
      on E: Exception do
      begin
        SetLastErrorSafe('Exception in TAIKinectSDK10Backend.StartDepthStream: ' + E.ClassName + ': ' + E.Message);
      end;
    end;
  finally
    SetExceptionMask(SavedMask);
  end;
end;

procedure TAIKinectSDK10Backend.StopDepthStream;
begin
  if Assigned(FTimer) then
    TSDK10FrameThread(FTimer).DepthActive := False;
  FDepthStreamHandle := 0;
end;

procedure TAIKinectSDK10Backend.ConfigureSkeleton(ASeated: Boolean; ASmooth: Double);
begin
  FSkeletonSeated := ASeated;
  if ASmooth < 0 then
    FSkeletonSmooth := 0
  else if ASmooth > 1 then
    FSkeletonSmooth := 1
  else
    FSkeletonSmooth := ASmooth;
end;

function TAIKinectSDK10Backend.StartSkeletonStream: Boolean;
var
  SavedMask: TFPUExceptionMask;
  Flags: DWord;
  HR: HRESULT;
  ErrMsg: string;
begin
  Result := False;
  if not FConnected then
  begin
    SetLastErrorSafe('Kinect SDK10 backend is not connected.');
    Exit;
  end;
  if FSkeletonUnavailable then
  begin
    SetLastErrorSafe('Skeleton tracking is unavailable because NuiInitialize failed with the skeleton flag.');
    Exit;
  end;
  if not Assigned(NuiSkeletonTrackingEnable) then
  begin
    SetLastErrorSafe('Skeleton tracking functions not available in Kinect10.dll.');
    Exit;
  end;

  SavedMask := GetExceptionMask;
  SetExceptionMask(SavedMask + [exZeroDivide, exInvalidOp, exOverflow, exUnderflow]);
  try
    Flags := 0;
    if FSkeletonSeated then
      Flags := NUI_SKELETON_TRACKING_FLAG_ENABLE_SEATED_SUPPORT;
    HR := NuiSkeletonTrackingEnable(0, Flags);
    if HR >= 0 then
    begin
      if Assigned(FTimer) then
        TSDK10FrameThread(FTimer).SkeletonActive := True;
      LogSDK(Format('NuiSkeletonTrackingEnable OK, seated=%s', [BoolToStr(FSkeletonSeated, True)]));
      Result := True;
    end
    else
    begin
      ErrMsg := Format('NuiSkeletonTrackingEnable failed, HRESULT=0x%.8x', [DWord(HR)]);
      SetLastErrorSafe(ErrMsg);
      LogSDK(ErrMsg);
    end;
  finally
    SetExceptionMask(SavedMask);
  end;
end;

procedure TAIKinectSDK10Backend.StopSkeletonStream;
begin
  if Assigned(FTimer) then
    TSDK10FrameThread(FTimer).SkeletonActive := False;
  if FConnected and Assigned(NuiSkeletonTrackingDisable) then
    NuiSkeletonTrackingDisable();
end;

function TAIKinectSDK10Backend.StartAudioStream: Boolean;
begin
  Result := False;
end;

procedure TAIKinectSDK10Backend.StopAudioStream;
begin
end;

procedure TAIKinectSDK10Backend.SaveRawBGRA32ToBMP(Buffer: Pointer; const AFileName: string);
begin
  SaveRawBGRA32PitchToBMP(Buffer, 640 * 4, AFileName);
end;

procedure TAIKinectSDK10Backend.SaveRawBGRA32PitchToBMP(Buffer: Pointer; APitch: Integer; const AFileName: string);
var
  FS: TFileStream;
  TmpFile: string;
  DataSize: DWord;
  Row: Integer;

  procedure WriteWordLE(AValue: Word);
  begin
    FS.WriteBuffer(AValue, SizeOf(AValue));
  end;

  procedure WriteDWordLE(AValue: DWord);
  begin
    FS.WriteBuffer(AValue, SizeOf(AValue));
  end;

  procedure WriteLongIntLE(AValue: LongInt);
  begin
    FS.WriteBuffer(AValue, SizeOf(AValue));
  end;

begin
  if (Buffer = nil) or (APitch < 640 * 4) or (AFileName = '') then Exit;
  TmpFile := AFileName + '.tmp';
  DataSize := 640 * 480 * 4;
  FS := TFileStream.Create(TmpFile, fmCreate);
  try
    WriteWordLE($4D42);              // BM
    WriteDWordLE(14 + 40 + DataSize);
    WriteWordLE(0);
    WriteWordLE(0);
    WriteDWordLE(14 + 40);

    WriteDWordLE(40);                // BITMAPINFOHEADER
    WriteLongIntLE(640);
    WriteLongIntLE(-480);            // top-down bitmap
    WriteWordLE(1);
    WriteWordLE(32);
    WriteDWordLE(0);                 // BI_RGB
    WriteDWordLE(DataSize);
    WriteLongIntLE(2835);
    WriteLongIntLE(2835);
    WriteDWordLE(0);
    WriteDWordLE(0);

    for Row := 0 to 479 do
      FS.WriteBuffer((PByte(Buffer) + NativeUInt(Row) * NativeUInt(APitch))^, 640 * 4);
  finally
    FS.Free;
  end;

  if FileExists(AFileName) then
    DeleteFile(AFileName);
  RenameFile(TmpFile, AFileName);
end;

procedure TAIKinectSDK10Backend.SaveRawDepth16ToBMP(Buffer: Pointer; const AFileName: string);
begin
  SaveRawDepth16PitchToBMP(Buffer, 640 * 2, AFileName);
end;

procedure TAIKinectSDK10Backend.SaveRawDepth16PitchToBMP(Buffer: Pointer; APitch: Integer; const AFileName: string);
var
  FS: TFileStream;
  TmpFile: string;
  X, Y: Integer;
  PBuf: PWord;
  Val: Word;
  Dist: Word;
  Norm: Byte;
  Row: array of Byte;
  RowSize: DWord;
  DataSize: DWord;

  procedure WriteWordLE(AValue: Word);
  begin
    FS.WriteBuffer(AValue, SizeOf(AValue));
  end;

  procedure WriteDWordLE(AValue: DWord);
  begin
    FS.WriteBuffer(AValue, SizeOf(AValue));
  end;

  procedure WriteLongIntLE(AValue: LongInt);
  begin
    FS.WriteBuffer(AValue, SizeOf(AValue));
  end;

begin
  if (Buffer = nil) or (APitch < 640 * 2) or (AFileName = '') then Exit;
  TmpFile := AFileName + '.tmp';
  RowSize := ((640 * 3 + 3) div 4) * 4;
  DataSize := RowSize * 480;
  SetLength(Row, RowSize);

  FS := TFileStream.Create(TmpFile, fmCreate);
  try
    WriteWordLE($4D42);              // BM
    WriteDWordLE(14 + 40 + DataSize);
    WriteWordLE(0);
    WriteWordLE(0);
    WriteDWordLE(14 + 40);

    WriteDWordLE(40);                // BITMAPINFOHEADER
    WriteLongIntLE(640);
    WriteLongIntLE(-480);            // top-down bitmap
    WriteWordLE(1);
    WriteWordLE(24);
    WriteDWordLE(0);                 // BI_RGB
    WriteDWordLE(DataSize);
    WriteLongIntLE(2835);
    WriteLongIntLE(2835);
    WriteDWordLE(0);
    WriteDWordLE(0);

    for Y := 0 to 479 do
    begin
      FillChar(Row[0], RowSize, 0);
      PBuf := PWord(PByte(Buffer) + NativeUInt(Y) * NativeUInt(APitch));
      for X := 0 to 639 do
      begin
        Val := PBuf[X];
        Dist := Val shr 3;
        if Dist < 400 then Dist := 400;
        if Dist > 4000 then Dist := 4000;
        Norm := ((Dist - 400) * 255) div 3600;
        Row[X * 3] := 255 - Norm;
        Row[X * 3 + 1] := Norm;
        Row[X * 3 + 2] := Norm;
      end;
      FS.WriteBuffer(Row[0], RowSize);
    end;
  finally
    FS.Free;
  end;

  if FileExists(AFileName) then
    DeleteFile(AFileName);
  RenameFile(TmpFile, AFileName);
end;
initialization
  Assert(SizeOf(NUI_SKELETON_DATA) = 448, 'NUI_SKELETON_DATA layout mismatch');
  Assert(SizeOf(NUI_SKELETON_FRAME) = 48 + 6*448, 'NUI_SKELETON_FRAME layout mismatch');

end.
