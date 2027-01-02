unit aikinect_freenect;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Graphics, GraphType, ctypes, dynlibs, Math, aikinect_backend, aikinect_types;

type
  Pfreenect_context = Pointer;
  Pfreenect_device = Pointer;
  Pfreenect_timeval = ^Tfreenect_timeval;
  Tfreenect_timeval = record
    tv_sec: clong;
    tv_usec: clong;
  end;

  freenect_led_options = (
    FREENECT_LED_OFF = 0,
    FREENECT_LED_GREEN = 1,
    FREENECT_LED_RED = 2,
    FREENECT_LED_YELLOW = 3,
    FREENECT_LED_BLINK_GREEN = 4,
    FREENECT_LED_BLINK_RED_YELLOW = 6
  );

  freenect_resolution = (
    FREENECT_RESOLUTION_LOW = 0,
    FREENECT_RESOLUTION_MEDIUM = 1,
    FREENECT_RESOLUTION_HIGH = 2
  );

  freenect_video_format = (
    FREENECT_VIDEO_RGB = 0,
    FREENECT_VIDEO_BAYER = 1,
    FREENECT_VIDEO_IR_8BIT = 2,
    FREENECT_VIDEO_IR_10BIT = 3,
    FREENECT_VIDEO_IR_10BIT_PACKED = 4,
    FREENECT_VIDEO_YUV_RGB = 5,
    FREENECT_VIDEO_YUV_RAW = 6
  );

  freenect_depth_format = (
    FREENECT_DEPTH_11BIT = 0,
    FREENECT_DEPTH_10BIT = 1,
    FREENECT_DEPTH_11BIT_PACKED = 2,
    FREENECT_DEPTH_10BIT_PACKED = 3,
    FREENECT_DEPTH_REGISTERED = 4,
    FREENECT_DEPTH_MM = 5
  );

  freenect_depth_cb = procedure(dev: Pfreenect_device; depth: Pointer; timestamp: DWord); cdecl;
  freenect_video_cb = procedure(dev: Pfreenect_device; video: Pointer; timestamp: DWord); cdecl;

  Tfreenect_init = function(out ctx: Pfreenect_context; usb_ctx: Pointer): Integer; cdecl;
  Tfreenect_shutdown = function(ctx: Pfreenect_context): Integer; cdecl;
  Tfreenect_set_log_level = procedure(ctx: Pfreenect_context; level: Integer); cdecl;
  Tfreenect_num_devices = function(ctx: Pfreenect_context): Integer; cdecl;
  Tfreenect_open_device = function(ctx: Pfreenect_context; out dev: Pfreenect_device; index: Integer): Integer; cdecl;
  Tfreenect_close_device = function(dev: Pfreenect_device): Integer; cdecl;
  Tfreenect_set_led = function(dev: Pfreenect_device; led: freenect_led_options): Integer; cdecl;
  Tfreenect_set_tilt_degs = function(dev: Pfreenect_device; angle: Double): Integer; cdecl;
  Tfreenect_start_depth = function(dev: Pfreenect_device): Integer; cdecl;
  Tfreenect_stop_depth = function(dev: Pfreenect_device): Integer; cdecl;
  Tfreenect_start_video = function(dev: Pfreenect_device): Integer; cdecl;
  Tfreenect_stop_video = function(dev: Pfreenect_device): Integer; cdecl;
  Tfreenect_set_depth_callback = procedure(dev: Pfreenect_device; cb: freenect_depth_cb); cdecl;
  Tfreenect_set_video_callback = procedure(dev: Pfreenect_device; cb: freenect_video_cb); cdecl;
  Tfreenect_process_events = function(ctx: Pfreenect_context): Integer; cdecl;
  Tfreenect_process_events_timeout = function(ctx: Pfreenect_context; timeout: Pfreenect_timeval): Integer; cdecl;

type
  TAIKinectFreenectBackend = class(TAIKinectNativeBackend)
  private
    FLibHandle: TLibHandle;
    FContext: Pfreenect_context;
    FDevice: Pfreenect_device;
    FTimer: TThread;
    FLock: TRTLCriticalSection;
    FLastRGB: array of Byte;
    FLastDepth: array of Word;
    FHasRGB: Boolean;
    FHasDepth: Boolean;
    FClosing: Boolean;
    FRGBTempFile: string;
    FDepthTempFile: string;
    
    freenect_init: Tfreenect_init;
    freenect_shutdown: Tfreenect_shutdown;
    freenect_set_log_level: Tfreenect_set_log_level;
    freenect_num_devices: Tfreenect_num_devices;
    freenect_open_device: Tfreenect_open_device;
    freenect_close_device: Tfreenect_close_device;
    freenect_set_led: Tfreenect_set_led;
    freenect_set_tilt_degs: Tfreenect_set_tilt_degs;
    freenect_start_depth: Tfreenect_start_depth;
    freenect_stop_depth: Tfreenect_stop_depth;
    freenect_start_video: Tfreenect_start_video;
    freenect_stop_video: Tfreenect_stop_video;
    freenect_set_depth_callback: Tfreenect_set_depth_callback;
    freenect_set_video_callback: Tfreenect_set_video_callback;
    freenect_process_events: Tfreenect_process_events;
    freenect_process_events_timeout: Tfreenect_process_events_timeout;

    function LoadFunctions: Boolean;
    procedure ClearFunctions;
    procedure SetLastErrorSafe(const AMsg: string);
    procedure HandleVideoCallback(AVideo: Pointer);
    procedure HandleDepthCallback(ADepth: Pointer);
    procedure DeliverColorOnMainThread;
    procedure DeliverDepthOnMainThread;
  protected
    function GetLastError: string; override;
  public
    constructor Create(ADeviceIndex: Integer; AModel: TAIKinectModel); override;
    destructor Destroy; override;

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

    function StartDepthStream: Boolean; override;
    procedure StopDepthStream; override;
    function GetDepthAt(AX, AY: Integer): Word; override;
    function CopyDepthMap(out AMap: array of Word): Boolean; override;
    
    procedure SaveRawRGBToBMP(Buffer: Pointer; const AFileName: string);
    procedure SaveRawDepthToBMP(Buffer: Pointer; const AFileName: string);
    
    property Context: Pfreenect_context read FContext;
    property Device: Pfreenect_device read FDevice;
  end;

  TFreeNectThread = class(TThread)
  private
    FBackend: TAIKinectFreenectBackend;
    procedure SyncDeliverColor;
    procedure SyncDeliverDepth;
  protected
    procedure Execute; override;
  public
    constructor Create(ABackend: TAIKinectFreenectBackend);
    procedure NotifyColorFrame;
    procedure NotifyDepthFrame;
  end;

var
  ActiveFreenectBackend: TAIKinectFreenectBackend = nil;

implementation

procedure freenect_depth_callback_handler(dev: Pfreenect_device; depth: Pointer; timestamp: DWord); cdecl;
begin
  if Assigned(ActiveFreenectBackend) and (depth <> nil) then
    ActiveFreenectBackend.HandleDepthCallback(depth);
end;

procedure freenect_video_callback_handler(dev: Pfreenect_device; video: Pointer; timestamp: DWord); cdecl;
begin
  if Assigned(ActiveFreenectBackend) and (video <> nil) then
    ActiveFreenectBackend.HandleVideoCallback(video);
end;

{ TFreeNectThread }

constructor TFreeNectThread.Create(ABackend: TAIKinectFreenectBackend);
begin
  inherited Create(True);
  FBackend := ABackend;
  FreeOnTerminate := False;
end;

procedure TFreeNectThread.SyncDeliverColor;
begin
  if Assigned(FBackend) then
    FBackend.DeliverColorOnMainThread;
end;

procedure TFreeNectThread.SyncDeliverDepth;
begin
  if Assigned(FBackend) then
    FBackend.DeliverDepthOnMainThread;
end;

procedure TFreeNectThread.NotifyColorFrame;
begin
  if (not Terminated) and Assigned(FBackend) and (not FBackend.FClosing) then
    Synchronize(@SyncDeliverColor);
end;

procedure TFreeNectThread.NotifyDepthFrame;
begin
  if (not Terminated) and Assigned(FBackend) and (not FBackend.FClosing) then
    Synchronize(@SyncDeliverDepth);
end;

procedure TFreeNectThread.Execute;
var
  SavedMask: TFPUExceptionMask;
  Timeout: Tfreenect_timeval;
begin
  SavedMask := GetExceptionMask;
  SetExceptionMask(SavedMask + [exZeroDivide, exInvalidOp, exOverflow, exUnderflow]);
  try
    while not Terminated do
    begin
      if Assigned(FBackend) and Assigned(FBackend.Context) and (not FBackend.FClosing) then
      begin
        if Assigned(FBackend.freenect_process_events_timeout) then
        begin
          Timeout.tv_sec := 0;
          Timeout.tv_usec := 50000; // 50 ms bounded wait so Close/Terminate exits promptly
          FBackend.freenect_process_events_timeout(FBackend.Context, @Timeout);
        end
        else if Assigned(FBackend.freenect_process_events) then
        begin
          FBackend.freenect_process_events(FBackend.Context);
          Sleep(10);
        end
        else
          Sleep(20);
      end
      else
        Sleep(20);
    end;
  finally
    SetExceptionMask(SavedMask);
  end;
end;

{ TAIKinectFreenectBackend }

constructor TAIKinectFreenectBackend.Create(ADeviceIndex: Integer; AModel: TAIKinectModel);
var
  Tag: string;
begin
  inherited Create(ADeviceIndex, AModel);
  InitCriticalSection(FLock);
  FLibHandle := NilHandle;
  FContext := nil;
  FDevice := nil;
  FHasRGB := False;
  FHasDepth := False;
  FClosing := False;
  SetLength(FLastRGB, 640 * 480 * 3);
  SetLength(FLastDepth, 640 * 480);
  Tag := Format('kinect_freenect_%d_%x', [GetProcessID, PtrUInt(Self)]);
  FRGBTempFile := IncludeTrailingPathDelimiter(GetTempDir) + Tag + '_rgb.bmp';
  FDepthTempFile := IncludeTrailingPathDelimiter(GetTempDir) + Tag + '_depth.bmp';
  ActiveFreenectBackend := Self;
end;

destructor TAIKinectFreenectBackend.Destroy;
begin
  Close;
  if ActiveFreenectBackend = Self then
    ActiveFreenectBackend := nil;
  SetLength(FLastRGB, 0);
  SetLength(FLastDepth, 0);
  DoneCriticalSection(FLock);
  inherited Destroy;
end;

function TAIKinectFreenectBackend.GetLastError: string;
begin
  EnterCriticalSection(FLock);
  try
    Result := FLastError;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

procedure TAIKinectFreenectBackend.SetLastErrorSafe(const AMsg: string);
begin
  EnterCriticalSection(FLock);
  try
    FLastError := AMsg;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

procedure TAIKinectFreenectBackend.ClearFunctions;
begin
  freenect_init := nil;
  freenect_shutdown := nil;
  freenect_set_log_level := nil;
  freenect_num_devices := nil;
  freenect_open_device := nil;
  freenect_close_device := nil;
  freenect_set_led := nil;
  freenect_set_tilt_degs := nil;
  freenect_start_depth := nil;
  freenect_stop_depth := nil;
  freenect_start_video := nil;
  freenect_stop_video := nil;
  freenect_set_depth_callback := nil;
  freenect_set_video_callback := nil;
  freenect_process_events := nil;
  freenect_process_events_timeout := nil;
end;

procedure TAIKinectFreenectBackend.HandleVideoCallback(AVideo: Pointer);
begin
  if (AVideo = nil) or FClosing then Exit;
  EnterCriticalSection(FLock);
  try
    if Length(FLastRGB) = 640 * 480 * 3 then
    begin
      Move(AVideo^, FLastRGB[0], 640 * 480 * 3);
      FHasRGB := True;
    end;
  finally
    LeaveCriticalSection(FLock);
  end;
  if Assigned(FTimer) and Assigned(OnColorFrame) and (not FClosing) then
    TFreeNectThread(FTimer).NotifyColorFrame;
end;

procedure TAIKinectFreenectBackend.HandleDepthCallback(ADepth: Pointer);
begin
  if (ADepth = nil) or FClosing then Exit;
  EnterCriticalSection(FLock);
  try
    if Length(FLastDepth) = 640 * 480 then
    begin
      Move(ADepth^, FLastDepth[0], 640 * 480 * SizeOf(Word));
      FHasDepth := True;
    end;
  finally
    LeaveCriticalSection(FLock);
  end;
  if Assigned(FTimer) and Assigned(OnDepthFrame) and (not FClosing) then
    TFreeNectThread(FTimer).NotifyDepthFrame;
end;

procedure TAIKinectFreenectBackend.DeliverColorOnMainThread;
var
  LocalBuf: array of Byte;
begin
  if FClosing or (not FConnected) or (not Assigned(OnColorFrame)) then Exit;
  LocalBuf := nil;
  EnterCriticalSection(FLock);
  try
    if (not FHasRGB) or (Length(FLastRGB) <> 640 * 480 * 3) then Exit;
    LocalBuf := Copy(FLastRGB);
  finally
    LeaveCriticalSection(FLock);
  end;
  SaveRawRGBToBMP(@LocalBuf[0], FRGBTempFile);
  if Assigned(OnColorFrame) and (not FClosing) then
    OnColorFrame(Self, FRGBTempFile);
end;

procedure TAIKinectFreenectBackend.DeliverDepthOnMainThread;
var
  LocalBuf: array of Word;
begin
  if FClosing or (not FConnected) or (not Assigned(OnDepthFrame)) then Exit;
  LocalBuf := nil;
  EnterCriticalSection(FLock);
  try
    if (not FHasDepth) or (Length(FLastDepth) <> 640 * 480) then Exit;
    LocalBuf := Copy(FLastDepth);
  finally
    LeaveCriticalSection(FLock);
  end;
  SaveRawDepthToBMP(@LocalBuf[0], FDepthTempFile);
  if Assigned(OnDepthFrame) and (not FClosing) then
    OnDepthFrame(Self, FDepthTempFile, 400, 4000);
end;

function TAIKinectFreenectBackend.SupportsColor: Boolean;
begin
  Result := True;
end;

function TAIKinectFreenectBackend.SupportsDepth: Boolean;
begin
  Result := True;
end;

function TAIKinectFreenectBackend.SupportsSkeleton: Boolean;
begin
  Result := False;
end;

function TAIKinectFreenectBackend.SupportsAudio: Boolean;
begin
  Result := False;
end;

function TAIKinectFreenectBackend.SupportsTilt: Boolean;
begin
  Result := True;
end;

function TAIKinectFreenectBackend.BackendName: string;
begin
  Result := 'libfreenect';
end;

function TAIKinectFreenectBackend.LoadFunctions: Boolean;
begin
  freenect_init := Tfreenect_init(GetProcAddress(FLibHandle, 'freenect_init'));
  freenect_shutdown := Tfreenect_shutdown(GetProcAddress(FLibHandle, 'freenect_shutdown'));
  freenect_set_log_level := Tfreenect_set_log_level(GetProcAddress(FLibHandle, 'freenect_set_log_level'));
  freenect_num_devices := Tfreenect_num_devices(GetProcAddress(FLibHandle, 'freenect_num_devices'));
  freenect_open_device := Tfreenect_open_device(GetProcAddress(FLibHandle, 'freenect_open_device'));
  freenect_close_device := Tfreenect_close_device(GetProcAddress(FLibHandle, 'freenect_close_device'));
  freenect_set_led := Tfreenect_set_led(GetProcAddress(FLibHandle, 'freenect_set_led'));
  freenect_set_tilt_degs := Tfreenect_set_tilt_degs(GetProcAddress(FLibHandle, 'freenect_set_tilt_degs'));
  freenect_start_depth := Tfreenect_start_depth(GetProcAddress(FLibHandle, 'freenect_start_depth'));
  freenect_stop_depth := Tfreenect_stop_depth(GetProcAddress(FLibHandle, 'freenect_stop_depth'));
  freenect_start_video := Tfreenect_start_video(GetProcAddress(FLibHandle, 'freenect_start_video'));
  freenect_stop_video := Tfreenect_stop_video(GetProcAddress(FLibHandle, 'freenect_stop_video'));
  freenect_set_depth_callback := Tfreenect_set_depth_callback(GetProcAddress(FLibHandle, 'freenect_set_depth_callback'));
  freenect_set_video_callback := Tfreenect_set_video_callback(GetProcAddress(FLibHandle, 'freenect_set_video_callback'));
  freenect_process_events := Tfreenect_process_events(GetProcAddress(FLibHandle, 'freenect_process_events'));
  freenect_process_events_timeout := Tfreenect_process_events_timeout(GetProcAddress(FLibHandle, 'freenect_process_events_timeout'));

  Result := Assigned(freenect_init) and Assigned(freenect_shutdown) and
            Assigned(freenect_num_devices) and Assigned(freenect_open_device) and
            Assigned(freenect_close_device) and
            (Assigned(freenect_process_events) or Assigned(freenect_process_events_timeout));
end;

function TAIKinectFreenectBackend.Open: Boolean;
const
  {$IFDEF MSWINDOWS}
  LibName = 'freenect.dll';
  {$ELSE}
  LibName = 'libfreenect.so';
  {$ENDIF}
var
  SavedMask: TFPUExceptionMask;
begin
  Result := False;
  FClosing := False;
  SavedMask := GetExceptionMask;
  SetExceptionMask(SavedMask + [exZeroDivide, exInvalidOp, exOverflow, exUnderflow]);
  try
    try
      FLibHandle := SafeLoadLibrary(LibName);
      if FLibHandle = NilHandle then
      begin
        SetLastErrorSafe('libfreenect driver library not found. Please install freenect driver.');
        Exit;
      end;
      
      if not LoadFunctions then
      begin
        SetLastErrorSafe('Failed to load function pointers from libfreenect.');
        Exit;
      end;

      if freenect_init(FContext, nil) < 0 then
      begin
        SetLastErrorSafe('Failed to initialize freenect context.');
        FContext := nil;
        Exit;
      end;
      
      if Assigned(freenect_set_log_level) then
        freenect_set_log_level(FContext, 0);
      if freenect_open_device(FContext, FDevice, FDeviceIndex) < 0 then
      begin
        SetLastErrorSafe('Kinect device not connected or busy.');
        freenect_shutdown(FContext);
        FContext := nil;
        FDevice := nil;
        Exit;
      end;

      FConnected := True;
      FTimer := TFreeNectThread.Create(Self);
      FTimer.Start;
      Result := True;
    except
      on E: Exception do
      begin
        SetLastErrorSafe('Exception in TAIKinectFreenectBackend.Open: ' + E.ClassName + ': ' + E.Message);
      end;
    end;
  finally
    if not Result then
    begin
      if (FDevice <> nil) and Assigned(freenect_close_device) then
      begin
        try freenect_close_device(FDevice); except end;
        FDevice := nil;
      end;
      if (FContext <> nil) and Assigned(freenect_shutdown) then
      begin
        try freenect_shutdown(FContext); except end;
        FContext := nil;
      end;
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

procedure TAIKinectFreenectBackend.Close;
var
  SavedMask: TFPUExceptionMask;
begin
  SavedMask := GetExceptionMask;
  SetExceptionMask(SavedMask + [exZeroDivide, exInvalidOp, exOverflow, exUnderflow]);
  try
    FClosing := True;
    FConnected := False;
    if Assigned(FTimer) then
    begin
      FTimer.Terminate;
      FTimer.WaitFor;
      FreeAndNil(FTimer);
    end;
    if FDevice <> nil then
    begin
      if Assigned(freenect_set_video_callback) then
        freenect_set_video_callback(FDevice, nil);
      if Assigned(freenect_set_depth_callback) then
        freenect_set_depth_callback(FDevice, nil);
      if Assigned(freenect_close_device) then
        freenect_close_device(FDevice);
      FDevice := nil;
    end;
    if FContext <> nil then
    begin
      if Assigned(freenect_shutdown) then
        freenect_shutdown(FContext);
      FContext := nil;
    end;
    ClearFunctions;
    if FLibHandle <> NilHandle then
    begin
      UnloadLibrary(FLibHandle);
      FLibHandle := NilHandle;
    end;
    if (FRGBTempFile <> '') and FileExists(FRGBTempFile) then
      try DeleteFile(FRGBTempFile); except end;
    if (FDepthTempFile <> '') and FileExists(FDepthTempFile) then
      try DeleteFile(FDepthTempFile); except end;
  finally
    SetExceptionMask(SavedMask);
  end;
end;

function TAIKinectFreenectBackend.SetTiltAngle(AAngle: Integer): Boolean;
begin
  if (FDevice <> nil) and Assigned(freenect_set_tilt_degs) then
    Result := freenect_set_tilt_degs(FDevice, AAngle) >= 0
  else
    Result := False;
end;

function TAIKinectFreenectBackend.SetLedColor(AColor: TAIKinectLed): Boolean;
var
  Opt: freenect_led_options;
begin
  case AColor of
    klOff: Opt := FREENECT_LED_OFF;
    klGreen: Opt := FREENECT_LED_GREEN;
    klRed: Opt := FREENECT_LED_RED;
    klYellow: Opt := FREENECT_LED_YELLOW;
    klBlinkGreen: Opt := FREENECT_LED_BLINK_GREEN;
    klBlinkRedYellow: Opt := FREENECT_LED_BLINK_RED_YELLOW;
    else Opt := FREENECT_LED_GREEN;
  end;
  
  if (FDevice <> nil) and Assigned(freenect_set_led) then
    Result := freenect_set_led(FDevice, Opt) >= 0
  else
    Result := False;
end;

function TAIKinectFreenectBackend.ReadAccelerometer(out AX, AY, AZ: Double): Boolean;
begin
  AX := 0.0;
  AY := 0.0;
  AZ := 0.0;
  SetLastErrorSafe('Accelerometer reading is not implemented for libfreenect backend.');
  Result := False;
end;

function TAIKinectFreenectBackend.StartColorStream: Boolean;
begin
  if (FDevice <> nil) and Assigned(freenect_set_video_callback) and Assigned(freenect_start_video) then
  begin
    freenect_set_video_callback(FDevice, @freenect_video_callback_handler);
    Result := freenect_start_video(FDevice) >= 0;
  end
  else
    Result := False;
end;

procedure TAIKinectFreenectBackend.StopColorStream;
begin
  if (FDevice <> nil) and Assigned(freenect_stop_video) then
    freenect_stop_video(FDevice);
end;

function TAIKinectFreenectBackend.CopyLastColorFrame(ABitmap: Graphics.TBitmap): Boolean;
var
  LocalRGB: array of Byte;
  X, Y, BytesPP, ROff, GOff, BOff, AOff: Integer;
  Desc: TRawImageDescription;
  LDst, LSrc: PByte;
  MS: TMemoryStream;
  Header: array[0..53] of Byte;
  DataSize: DWord;
  RowBuf: array[0..640 * 3 - 1] of Byte;
  procedure PutWord(Off: Integer; V: Word); begin Move(V, Header[Off], 2); end;
  procedure PutDWord(Off: Integer; V: DWord); begin Move(V, Header[Off], 4); end;
  procedure PutLongInt(Off: Integer; V: LongInt); begin Move(V, Header[Off], 4); end;
begin
  Result := False;
  if ABitmap = nil then Exit;
  LocalRGB := nil;
  EnterCriticalSection(FLock);
  try
    if (not FHasRGB) or (Length(FLastRGB) <> 640 * 480 * 3) then Exit;
    LocalRGB := Copy(FLastRGB);
  finally
    LeaveCriticalSection(FLock);
  end;

  ABitmap.PixelFormat := pf24bit;
  ABitmap.SetSize(640, 480);
  Desc := ABitmap.RawImage.Description;
  if ((Desc.BitsPerPixel = 24) or (Desc.BitsPerPixel = 32)) and
     (Desc.RedPrec = 8) and (Desc.GreenPrec = 8) and (Desc.BluePrec = 8) then
  begin
    BytesPP := Desc.BitsPerPixel div 8;
    if Desc.ByteOrder = riboMSBFirst then
    begin
      ROff := BytesPP - 1 - (Desc.RedShift div 8);
      GOff := BytesPP - 1 - (Desc.GreenShift div 8);
      BOff := BytesPP - 1 - (Desc.BlueShift div 8);
      AOff := BytesPP - 1 - (Desc.AlphaShift div 8);
    end
    else
    begin
      ROff := Desc.RedShift div 8;
      GOff := Desc.GreenShift div 8;
      BOff := Desc.BlueShift div 8;
      AOff := Desc.AlphaShift div 8;
    end;
    if (ROff >= 0) and (ROff < BytesPP) and
       (GOff >= 0) and (GOff < BytesPP) and
       (BOff >= 0) and (BOff < BytesPP) and
       (Desc.BytesPerLine >= Cardinal(640 * BytesPP)) then
    begin
      ABitmap.BeginUpdate;
      try
        for Y := 0 to 479 do
        begin
          LSrc := @LocalRGB[Y * 640 * 3];
          LDst := ABitmap.RawImage.GetLineStart(Y);
          if LDst = nil then Exit(False);
          for X := 0 to 639 do
          begin
            LDst[ROff] := LSrc[0];
            LDst[GOff] := LSrc[1];
            LDst[BOff] := LSrc[2];
            if BytesPP = 4 then
            begin
              if (Desc.AlphaPrec > 0) and (AOff >= 0) and (AOff < 4) then
                LDst[AOff] := $FF
              else
              begin
                AOff := 6 - ROff - GOff - BOff;
                if (AOff >= 0) and (AOff < 4) then
                  LDst[AOff] := $FF;
              end;
            end;
            Inc(LSrc, 3);
            Inc(LDst, BytesPP);
          end;
        end;
      finally
        ABitmap.EndUpdate;
      end;
      Exit(True);
    end;
  end;

  { Fallback via top-down 24-bit BMP memory stream }
  DataSize := 640 * 480 * 3;
  FillChar(Header[0], SizeOf(Header), 0);
  PutWord(0, $4D42);
  PutDWord(2, 54 + DataSize);
  PutDWord(10, 54);
  PutDWord(14, 40);
  PutLongInt(18, 640);
  PutLongInt(22, -480);
  PutWord(26, 1);
  PutWord(28, 24);
  PutDWord(34, DataSize);
  MS := TMemoryStream.Create;
  try
    MS.WriteBuffer(Header[0], 54);
    for Y := 0 to 479 do
    begin
      for X := 0 to 639 do
      begin
        RowBuf[X * 3] := LocalRGB[(Y * 640 + X) * 3 + 2];
        RowBuf[X * 3 + 1] := LocalRGB[(Y * 640 + X) * 3 + 1];
        RowBuf[X * 3 + 2] := LocalRGB[(Y * 640 + X) * 3];
      end;
      MS.WriteBuffer(RowBuf[0], SizeOf(RowBuf));
    end;
    MS.Position := 0;
    ABitmap.LoadFromStream(MS);
    Result := True;
  finally
    MS.Free;
  end;
end;

function TAIKinectFreenectBackend.StartDepthStream: Boolean;
begin
  if (FDevice <> nil) and Assigned(freenect_set_depth_callback) and Assigned(freenect_start_depth) then
  begin
    freenect_set_depth_callback(FDevice, @freenect_depth_callback_handler);
    Result := freenect_start_depth(FDevice) >= 0;
  end
  else
    Result := False;
end;

procedure TAIKinectFreenectBackend.StopDepthStream;
begin
  if (FDevice <> nil) and Assigned(freenect_stop_depth) then
    freenect_stop_depth(FDevice);
end;

function TAIKinectFreenectBackend.GetDepthAt(AX, AY: Integer): Word;
begin
  Result := 0;
  if (AX < 0) or (AX >= 640) or (AY < 0) or (AY >= 480) then Exit;
  EnterCriticalSection(FLock);
  try
    if FHasDepth and (Length(FLastDepth) = 640 * 480) then
      Result := FLastDepth[AY * 640 + AX];
  finally
    LeaveCriticalSection(FLock);
  end;
end;

function TAIKinectFreenectBackend.CopyDepthMap(out AMap: array of Word): Boolean;
begin
  Result := False;
  if Length(AMap) < 640 * 480 then Exit;
  EnterCriticalSection(FLock);
  try
    if FHasDepth and (Length(FLastDepth) = 640 * 480) then
    begin
      Move(FLastDepth[0], AMap[0], 640 * 480 * SizeOf(Word));
      Result := True;
    end;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

procedure TAIKinectFreenectBackend.SaveRawRGBToBMP(Buffer: Pointer; const AFileName: string);
var
  FS: TFileStream;
  TmpFile: string;
  X, Y, Idx: Integer;
  PBuf: PByte;
  Row: array[0..640 * 3 - 1] of Byte;
  DataSize: DWord;
  procedure WriteWordLE(V: Word); begin FS.WriteBuffer(V, SizeOf(V)); end;
  procedure WriteDWordLE(V: DWord); begin FS.WriteBuffer(V, SizeOf(V)); end;
  procedure WriteLongIntLE(V: LongInt); begin FS.WriteBuffer(V, SizeOf(V)); end;
begin
  if (Buffer = nil) or (AFileName = '') then Exit;
  TmpFile := AFileName + '.tmp';
  DataSize := 640 * 480 * 3;
  PBuf := PByte(Buffer);
  FS := TFileStream.Create(TmpFile, fmCreate);
  try
    WriteWordLE($4D42);
    WriteDWordLE(14 + 40 + DataSize);
    WriteWordLE(0);
    WriteWordLE(0);
    WriteDWordLE(14 + 40);

    WriteDWordLE(40);
    WriteLongIntLE(640);
    WriteLongIntLE(-480);
    WriteWordLE(1);
    WriteWordLE(24);
    WriteDWordLE(0);
    WriteDWordLE(DataSize);
    WriteLongIntLE(2835);
    WriteLongIntLE(2835);
    WriteDWordLE(0);
    WriteDWordLE(0);

    for Y := 0 to 479 do
    begin
      for X := 0 to 639 do
      begin
        Idx := (Y * 640 + X) * 3;
        Row[X * 3] := PBuf[Idx + 2];
        Row[X * 3 + 1] := PBuf[Idx + 1];
        Row[X * 3 + 2] := PBuf[Idx];
      end;
      FS.WriteBuffer(Row[0], SizeOf(Row));
    end;
  finally
    FS.Free;
  end;
  if FileExists(AFileName) then
    DeleteFile(AFileName);
  RenameFile(TmpFile, AFileName);
end;

procedure TAIKinectFreenectBackend.SaveRawDepthToBMP(Buffer: Pointer; const AFileName: string);
var
  FS: TFileStream;
  TmpFile: string;
  X, Y: Integer;
  PBuf: PWord;
  Val: Word;
  Norm: Byte;
  Row: array[0..640 * 3 - 1] of Byte;
  DataSize: DWord;
  procedure WriteWordLE(V: Word); begin FS.WriteBuffer(V, SizeOf(V)); end;
  procedure WriteDWordLE(V: DWord); begin FS.WriteBuffer(V, SizeOf(V)); end;
  procedure WriteLongIntLE(V: LongInt); begin FS.WriteBuffer(V, SizeOf(V)); end;
begin
  if (Buffer = nil) or (AFileName = '') then Exit;
  TmpFile := AFileName + '.tmp';
  DataSize := 640 * 480 * 3;
  PBuf := PWord(Buffer);
  FS := TFileStream.Create(TmpFile, fmCreate);
  try
    WriteWordLE($4D42);
    WriteDWordLE(14 + 40 + DataSize);
    WriteWordLE(0);
    WriteWordLE(0);
    WriteDWordLE(14 + 40);

    WriteDWordLE(40);
    WriteLongIntLE(640);
    WriteLongIntLE(-480);
    WriteWordLE(1);
    WriteWordLE(24);
    WriteDWordLE(0);
    WriteDWordLE(DataSize);
    WriteLongIntLE(2835);
    WriteLongIntLE(2835);
    WriteDWordLE(0);
    WriteDWordLE(0);

    for Y := 0 to 479 do
    begin
      for X := 0 to 639 do
      begin
        Val := PBuf[Y * 640 + X];
        if Val > 2047 then Val := 2047;
        Norm := (Val * 255) div 2047;
        Row[X * 3] := 255 - Norm;
        Row[X * 3 + 1] := Norm;
        Row[X * 3 + 2] := Norm;
      end;
      FS.WriteBuffer(Row[0], SizeOf(Row));
    end;
  finally
    FS.Free;
  end;
  if FileExists(AFileName) then
    DeleteFile(AFileName);
  RenameFile(TmpFile, AFileName);
end;

end.
