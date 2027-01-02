unit aicamera_v4l2;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, aicamera_backend, Graphics{$IFDEF LINUX}, GraphType{$ENDIF};

type
  {$IFDEF LINUX}
  { TAICameraV4L2Backend }

  TAICameraV4L2Backend = class(TAICameraNativeBackend)
  private
    FDeviceFD: Integer;
    FWidth: Integer;
    FHeight: Integer;
    FPixelFormat: Cardinal;
    FBytesPerLine: Cardinal;
    
    type
      TMapBuffer = record
        Start: Pointer;
        Length: NativeUInt;
      end;
    var
      FMapBuffers: array of TMapBuffer;
      
    function InitBuffers: Boolean;
    procedure FreeBuffers;
    procedure YUYVToRGB(const ASource: Pointer; ADest: Pointer; AWidth, AHeight: Integer; AStride: Cardinal = 0);
    function CopyBGR24ToBitmap(const ABGRData: Pointer; AWidth, AHeight: Integer; ABmp: Graphics.TBitmap): Boolean;
    function DecodeMJPEGToBitmap(const AData: Pointer; ASize: NativeUInt; out ABmp: Graphics.TBitmap): Boolean;
    function SaveBGRToBMP(const AFileName: string; ABGRData: Pointer; AWidth, AHeight: Integer): Boolean;
  public
    constructor Create;
    destructor Destroy; override;
    
    function OpenCamera(const ADevice: string; AIndex, AWidth, AHeight, AFPS: Integer; APreviewHandle: THandle; APreviewEnabled: Boolean): Boolean; override;
    procedure CloseCamera; override;
    function CaptureToFile(const AFileName: string): Boolean; override;
    function CaptureToBitmap(out ABmp: Graphics.TBitmap): Boolean; override;
    function ListCameras(AMaxScan: Integer): TStringList; override;
  end;
  {$ELSE}
  { TAICameraV4L2Backend stub }

  TAICameraV4L2Backend = class(TAICameraNativeBackend)
  public
    function OpenCamera(const ADevice: string; AIndex, AWidth, AHeight, AFPS: Integer; APreviewHandle: THandle; APreviewEnabled: Boolean): Boolean; override;
    procedure CloseCamera; override;
    function CaptureToFile(const AFileName: string): Boolean; override;
    function CaptureToBitmap(out ABmp: Graphics.TBitmap): Boolean; override;
    function ListCameras(AMaxScan: Integer): TStringList; override;
  end;
  {$ENDIF}

implementation

{$IFNDEF LINUX}
{ Stub Implementation for Non-Linux Platforms }

function TAICameraV4L2Backend.OpenCamera(const ADevice: string; AIndex, AWidth, AHeight, AFPS: Integer; APreviewHandle: THandle; APreviewEnabled: Boolean): Boolean;
begin
  LastError := 'V4L2 backend is only supported on Linux.';
  Result := False;
end;

procedure TAICameraV4L2Backend.CloseCamera;
begin
end;

function TAICameraV4L2Backend.CaptureToFile(const AFileName: string): Boolean;
begin
  LastError := 'V4L2 backend is only supported on Linux.';
  Result := False;
end;

function TAICameraV4L2Backend.CaptureToBitmap(out ABmp: Graphics.TBitmap): Boolean;
begin
  LastError := 'V4L2 backend is only supported on Linux.';
  ABmp := nil;
  Result := False;
end;

function TAICameraV4L2Backend.ListCameras(AMaxScan: Integer): TStringList;
begin
  Result := TStringList.Create;
end;

{$ELSE}
{ Full Linux V4L2 Implementation }

const
  O_RDWR = 2;
  PROT_READ = 1;
  PROT_WRITE = 2;
  MAP_SHARED = 1;

  V4L2_CAP_VIDEO_CAPTURE = $00000001;
  V4L2_CAP_DEVICE_CAPS   = $80000000;
  V4L2_PIX_FMT_YUYV      = $56595559; // 'YUYV'
  V4L2_PIX_FMT_MJPEG     = $4745504A; // 'MJPG'

  // Linux ioctl constants derived for x86_64 / arm64 V4L2 headers
  VIDIOC_QUERYCAP   = $80685600;
  VIDIOC_S_FMT      = $C0D05605;
  VIDIOC_REQBUFS    = $C0145608;
  VIDIOC_QUERYBUF   = $C0585609;
  VIDIOC_QBUF       = $C058560F;
  VIDIOC_DQBUF      = $C0585611;
  VIDIOC_STREAMON   = $40045612;
  VIDIOC_STREAMOFF  = $40045613;

type
  // Estruturas com o alinhamento natural de C, como no kernel Linux
  // (v4l2_buffer = 88 bytes e v4l2_format = 208 bytes em 64 bits, conforme
  // os tamanhos codificados em VIDIOC_QUERYBUF e VIDIOC_S_FMT).
  {$PACKRECORDS C}
  v4l2_capability = record
    driver: array[0..15] of Char;
    card: array[0..31] of Char;
    bus_info: array[0..31] of Char;
    version: Cardinal;
    capabilities: Cardinal;
    device_caps: Cardinal;
    reserved: array[0..2] of Cardinal;
  end;

  v4l2_pix_format = record
    width: Cardinal;
    height: Cardinal;
    pixelformat: Cardinal;
    field: Cardinal;
    bytesperline: Cardinal;
    sizeimage: Cardinal;
    colorspace: Cardinal;
    priv: Cardinal;
    flags: Cardinal;
    ycbcr_enc: Cardinal;
    hsv_enc: Cardinal;
    quantization: Cardinal;
    xfer_func: Cardinal;
  end;

  v4l2_format = record
    fmt_type: Cardinal; // 1 = V4L2_BUF_TYPE_VIDEO_CAPTURE
    case Integer of
      0: (pix: v4l2_pix_format);
      1: (raw_data: array[0..199] of Byte);
      2: (align_ptr: Pointer); // a uniao do kernel contem ponteiros
  end;

  v4l2_requestbuffers = record
    count: Cardinal;
    fmt_type: Cardinal; // 1 = V4L2_BUF_TYPE_VIDEO_CAPTURE
    memory: Cardinal;   // 1 = V4L2_MEMORY_MMAP
    reserved: array[0..1] of Cardinal;
  end;

  v4l2_timecode = record
    type_: Cardinal;
    flags: Cardinal;
    frames: Byte;
    seconds: Byte;
    minutes: Byte;
    hours: Byte;
    userbits: array[0..3] of Byte;
  end;

  // union m de struct v4l2_buffer
  v4l2_buffer_m = record
    case Integer of
      0: (offset: Cardinal);
      1: (userptr: Pointer);
      2: (planes: Pointer);
      3: (fd: Integer);
  end;

  v4l2_buffer = record
    index: Cardinal;
    fmt_type: Cardinal;
    bytesused: Cardinal;
    flags: Cardinal;
    field: Cardinal;
    timestamp_sec: Int64;
    timestamp_usec: Int64;
    timecode: v4l2_timecode;
    sequence: Cardinal;
    memory: Cardinal;
    m: v4l2_buffer_m; // parte variante precisa ser a ultima em Pascal
    length: Cardinal;
    reserved2: Cardinal;
    request_fd: Integer;
  end;

  {$PACKRECORDS DEFAULT}

  // BMP File Structure Headers
  TBitmapFileHeader = packed record
    bfType: Word;      // 'BM' ($4D42)
    bfSize: DWord;
    bfReserved1: Word;
    bfReserved2: Word;
    bfOffBits: DWord;
  end;

  TBitmapInfoHeader = packed record
    biSize: DWord;
    biWidth: LongInt;
    biHeight: LongInt;
    biPlanes: Word;
    biBitCount: Word;
    biCompression: DWord;
    biSizeImage: DWord;
    biXPelsPerMeter: LongInt;
    biYPelsPerMeter: LongInt;
    biClrUsed: DWord;
    biClrImportant: DWord;
  end;

// C POSIX APIs imported directly from libc
function open(pathname: PChar; flags: Integer): Integer; cdecl; external 'c' name 'open';
function close(fd: Integer): Integer; cdecl; external 'c' name 'close';
function ioctl(fd: Integer; request: PtrUInt; arg: Pointer): Integer; cdecl; external 'c' name 'ioctl';
function mmap(addr: Pointer; length: NativeUInt; prot: Integer; flags: Integer; fd: Integer; offset: Int64): Pointer; cdecl; external 'c' name 'mmap';
function munmap(addr: Pointer; length: NativeUInt): Integer; cdecl; external 'c' name 'munmap';

constructor TAICameraV4L2Backend.Create;
begin
  inherited Create;
  FDeviceFD := -1;
  FWidth := 640;
  FHeight := 480;
  FPixelFormat := 0;
  FBytesPerLine := 0;
end;

destructor TAICameraV4L2Backend.Destroy;
begin
  CloseCamera;
  inherited Destroy;
end;

function TAICameraV4L2Backend.OpenCamera(const ADevice: string; AIndex, AWidth, AHeight, AFPS: Integer; APreviewHandle: THandle; APreviewEnabled: Boolean): Boolean;
var
  LTargetDevice: string;
  cap: v4l2_capability;
  fmt: v4l2_format;
  LType: Cardinal;
  LCaps: Cardinal;
begin
  Result := False;
  LastError := '';

  if FDeviceFD >= 0 then
  begin
    Result := True;
    Exit;
  end;

  if ADevice <> '' then
    LTargetDevice := ADevice
  else
    LTargetDevice := '/dev/video' + IntToStr(AIndex);

  FDeviceFD := open(PChar(LTargetDevice), O_RDWR);
  if FDeviceFD < 0 then
  begin
    LastError := 'Cannot open device: ' + LTargetDevice;
    Exit;
  end;

  // Verify capabilities
  FillChar(cap, SizeOf(cap), 0);
  if ioctl(FDeviceFD, VIDIOC_QUERYCAP, @cap) < 0 then
  begin
    LastError := 'Failed to query capabilities on device: ' + LTargetDevice;
    CloseCamera;
    Exit;
  end;

  if (cap.capabilities and V4L2_CAP_DEVICE_CAPS) <> 0 then
    LCaps := cap.device_caps
  else
    LCaps := cap.capabilities;

  if (LCaps and V4L2_CAP_VIDEO_CAPTURE) = 0 then
  begin
    LastError := 'Device does not support Video Capture: ' + LTargetDevice;
    CloseCamera;
    Exit;
  end;

  // Set format: Try YUYV ('YUYV') or fallback to MJPEG ('MJPG')
  FillChar(fmt, SizeOf(fmt), 0);
  fmt.fmt_type := 1; // V4L2_BUF_TYPE_VIDEO_CAPTURE
  fmt.pix.width := AWidth;
  fmt.pix.height := AHeight;
  fmt.pix.pixelformat := V4L2_PIX_FMT_YUYV;
  fmt.pix.field := 1; // V4L2_FIELD_NONE

  if (ioctl(FDeviceFD, VIDIOC_S_FMT, @fmt) < 0) or
     ((fmt.pix.pixelformat <> V4L2_PIX_FMT_YUYV) and (fmt.pix.pixelformat <> V4L2_PIX_FMT_MJPEG)) then
  begin
    // Fallback to MJPEG
    FillChar(fmt, SizeOf(fmt), 0);
    fmt.fmt_type := 1;
    fmt.pix.width := AWidth;
    fmt.pix.height := AHeight;
    fmt.pix.pixelformat := V4L2_PIX_FMT_MJPEG;
    fmt.pix.field := 1;
    if ioctl(FDeviceFD, VIDIOC_S_FMT, @fmt) < 0 then
    begin
      LastError := 'Failed to set format on device: ' + LTargetDevice;
      CloseCamera;
      Exit;
    end;
  end;

  FPixelFormat := fmt.pix.pixelformat;
  FWidth := Integer(fmt.pix.width);
  FHeight := Integer(fmt.pix.height);
  FBytesPerLine := fmt.pix.bytesperline;

  if (FWidth <= 0) or (FHeight <= 0) then
  begin
    LastError := Format('Invalid negotiated frame dimensions (%dx%d) on device: %s',
      [FWidth, FHeight, LTargetDevice]);
    CloseCamera;
    Exit;
  end;

  if (FPixelFormat <> V4L2_PIX_FMT_YUYV) and (FPixelFormat <> V4L2_PIX_FMT_MJPEG) then
  begin
    LastError := Format('Unsupported V4L2 pixel format 0x%.8x on device: %s',
      [FPixelFormat, LTargetDevice]);
    CloseCamera;
    Exit;
  end;

  if (FPixelFormat = V4L2_PIX_FMT_YUYV) and (FBytesPerLine < Cardinal(FWidth * 2)) then
    FBytesPerLine := Cardinal(FWidth * 2);

  // Initialize MMAP buffers
  if not InitBuffers then
  begin
    CloseCamera;
    Exit;
  end;

  // Stream ON
  LType := 1; // V4L2_BUF_TYPE_VIDEO_CAPTURE
  if ioctl(FDeviceFD, VIDIOC_STREAMON, @LType) < 0 then
  begin
    LastError := 'Failed to start streaming (STREAMON)';
    CloseCamera;
    Exit;
  end;

  Result := True;
end;

procedure TAICameraV4L2Backend.CloseCamera;
var
  LType: Cardinal;
begin
  if FDeviceFD >= 0 then
  begin
    LType := 1;
    ioctl(FDeviceFD, VIDIOC_STREAMOFF, @LType);
    FreeBuffers;
    close(FDeviceFD);
    FDeviceFD := -1;
  end;
  FPixelFormat := 0;
  FBytesPerLine := 0;
end;

function TAICameraV4L2Backend.InitBuffers: Boolean;
var
  req: v4l2_requestbuffers;
  buf: v4l2_buffer;
  idx: Integer;
begin
  Result := False;

  FillChar(req, SizeOf(req), 0);
  req.count := 2; // double buffer
  req.fmt_type := 1; // V4L2_BUF_TYPE_VIDEO_CAPTURE
  req.memory := 1; // V4L2_MEMORY_MMAP

  if ioctl(FDeviceFD, VIDIOC_REQBUFS, @req) < 0 then
  begin
    LastError := 'Failed to request buffers (REQBUFS)';
    Exit;
  end;

  if req.count = 0 then
  begin
    LastError := 'Driver allocated zero MMAP buffers (REQBUFS)';
    Exit;
  end;

  SetLength(FMapBuffers, req.count);
  FillChar(FMapBuffers[0], Length(FMapBuffers) * SizeOf(TMapBuffer), 0);
  for idx := 0 to Integer(req.count) - 1 do
  begin
    FillChar(buf, SizeOf(buf), 0);
    buf.index := idx;
    buf.fmt_type := 1;
    buf.memory := 1;

    if ioctl(FDeviceFD, VIDIOC_QUERYBUF, @buf) < 0 then
    begin
      LastError := 'Failed to query buffer index ' + IntToStr(idx);
      Exit;
    end;

    FMapBuffers[idx].Length := buf.length;
    FMapBuffers[idx].Start := mmap(nil, buf.length, PROT_READ or PROT_WRITE, MAP_SHARED, FDeviceFD, buf.m.offset);
    if FMapBuffers[idx].Start = Pointer(-1) then
    begin
      FMapBuffers[idx].Start := nil;
      LastError := 'Failed to map buffer index ' + IntToStr(idx);
      Exit;
    end;
  end;

  // Queue them to start
  for idx := 0 to Integer(req.count) - 1 do
  begin
    FillChar(buf, SizeOf(buf), 0);
    buf.index := idx;
    buf.fmt_type := 1;
    buf.memory := 1;
    if ioctl(FDeviceFD, VIDIOC_QBUF, @buf) < 0 then
    begin
      LastError := 'Failed to initial queue buffer index ' + IntToStr(idx);
      Exit;
    end;
  end;

  Result := True;
end;

procedure TAICameraV4L2Backend.FreeBuffers;
var
  idx: Integer;
begin
  for idx := 0 to Length(FMapBuffers) - 1 do
  begin
    if Assigned(FMapBuffers[idx].Start) and (FMapBuffers[idx].Start <> Pointer(-1)) then
    begin
      munmap(FMapBuffers[idx].Start, FMapBuffers[idx].Length);
    end;
  end;
  SetLength(FMapBuffers, 0);
end;

function TAICameraV4L2Backend.DecodeMJPEGToBitmap(const AData: Pointer; ASize: NativeUInt; out ABmp: Graphics.TBitmap): Boolean;
var
  LStream: TMemoryStream;
  LJpg: TJPEGImage;
begin
  Result := False;
  ABmp := nil;
  if (AData = nil) or (ASize = 0) then
  begin
    LastError := 'Empty MJPEG frame buffer.';
    Exit;
  end;
  LStream := TMemoryStream.Create;
  LJpg := TJPEGImage.Create;
  try
    try
      LStream.WriteBuffer(AData^, ASize);
      LStream.Position := 0;
      LJpg.LoadFromStream(LStream);
      ABmp := Graphics.TBitmap.Create;
      ABmp.Assign(LJpg);
      Result := True;
    except
      on E: Exception do
      begin
        LastError := 'Failed to decode MJPEG frame: ' + E.Message;
        FreeAndNil(ABmp);
      end;
    end;
  finally
    LJpg.Free;
    LStream.Free;
  end;
end;

function TAICameraV4L2Backend.CopyBGR24ToBitmap(const ABGRData: Pointer; AWidth, AHeight: Integer; ABmp: Graphics.TBitmap): Boolean;
var
  LRow, LX, LBytesPP, LROff, LGOff, LBOff, LAOff: Integer;
  LSrc, LDst: PByte;
  LDesc: TRawImageDescription;
  LMS: TMemoryStream;
  LFileHeader: TBitmapFileHeader;
  LInfoHeader: TBitmapInfoHeader;
  LPaddedWidth, LPaddingBytes: Integer;
  LZero: DWord;
begin
  Result := False;
  if (ABGRData = nil) or (ABmp = nil) or (AWidth <= 0) or (AHeight <= 0) then
    Exit;

  LDesc := ABmp.RawImage.Description;
  if ((LDesc.BitsPerPixel = 24) or (LDesc.BitsPerPixel = 32)) and
     (LDesc.RedPrec = 8) and (LDesc.GreenPrec = 8) and (LDesc.BluePrec = 8) then
  begin
    LBytesPP := LDesc.BitsPerPixel div 8;
    if LDesc.ByteOrder = riboMSBFirst then
    begin
      LROff := LBytesPP - 1 - (LDesc.RedShift div 8);
      LGOff := LBytesPP - 1 - (LDesc.GreenShift div 8);
      LBOff := LBytesPP - 1 - (LDesc.BlueShift div 8);
      LAOff := LBytesPP - 1 - (LDesc.AlphaShift div 8);
    end
    else
    begin
      LROff := LDesc.RedShift div 8;
      LGOff := LDesc.GreenShift div 8;
      LBOff := LDesc.BlueShift div 8;
      LAOff := LDesc.AlphaShift div 8;
    end;

    if (LROff >= 0) and (LROff < LBytesPP) and
       (LGOff >= 0) and (LGOff < LBytesPP) and
       (LBOff >= 0) and (LBOff < LBytesPP) and
       (LDesc.BytesPerLine >= Cardinal(AWidth * LBytesPP)) then
    begin
      ABmp.BeginUpdate;
      try
        for LRow := 0 to AHeight - 1 do
        begin
          LSrc := PByte(ABGRData) + NativeUInt(LRow) * NativeUInt(AWidth) * 3;
          LDst := ABmp.RawImage.GetLineStart(LRow);
          if LDst = nil then
            Exit(False);
          for LX := 0 to AWidth - 1 do
          begin
            LDst[LBOff] := LSrc[0];
            LDst[LGOff] := LSrc[1];
            LDst[LROff] := LSrc[2];
            if LBytesPP = 4 then
            begin
              if (LDesc.AlphaPrec > 0) and (LAOff >= 0) and (LAOff < 4) then
                LDst[LAOff] := $FF
              else
              begin
                { Fill unused 4th byte cleanly }
                LAOff := 6 - LROff - LGOff - LBOff;
                if (LAOff >= 0) and (LAOff < 4) then
                  LDst[LAOff] := $FF;
              end;
            end;
            Inc(LSrc, 3);
            Inc(LDst, LBytesPP);
          end;
        end;
      finally
        ABmp.EndUpdate;
      end;
      Result := True;
      Exit;
    end;
  end;

  { Fallback for non-24/32bpp or exotic RawImage formats: load via in-memory BMP }
  LPaddedWidth := (AWidth * 3 + 3) and not 3;
  LPaddingBytes := LPaddedWidth - (AWidth * 3);
  LZero := 0;
  FillChar(LFileHeader, SizeOf(LFileHeader), 0);
  LFileHeader.bfType := $4D42;
  LFileHeader.bfSize := SizeOf(TBitmapFileHeader) + SizeOf(TBitmapInfoHeader) + DWord(LPaddedWidth * AHeight);
  LFileHeader.bfOffBits := SizeOf(TBitmapFileHeader) + SizeOf(TBitmapInfoHeader);
  FillChar(LInfoHeader, SizeOf(LInfoHeader), 0);
  LInfoHeader.biSize := SizeOf(TBitmapInfoHeader);
  LInfoHeader.biWidth := AWidth;
  LInfoHeader.biHeight := -AHeight;
  LInfoHeader.biPlanes := 1;
  LInfoHeader.biBitCount := 24;
  LInfoHeader.biSizeImage := DWord(LPaddedWidth * AHeight);

  LMS := TMemoryStream.Create;
  try
    LMS.WriteBuffer(LFileHeader, SizeOf(LFileHeader));
    LMS.WriteBuffer(LInfoHeader, SizeOf(LInfoHeader));
    LSrc := PByte(ABGRData);
    for LRow := 0 to AHeight - 1 do
    begin
      LMS.WriteBuffer(LSrc^, AWidth * 3);
      if LPaddingBytes > 0 then
        LMS.WriteBuffer(LZero, LPaddingBytes);
      Inc(LSrc, AWidth * 3);
    end;
    LMS.Position := 0;
    ABmp.LoadFromStream(LMS);
    Result := True;
  finally
    LMS.Free;
  end;
end;

function TAICameraV4L2Backend.CaptureToFile(const AFileName: string): Boolean;
var
  buf: v4l2_buffer;
  LTargetRGB: Pointer;
  LSaveSuccess: Boolean;
  LStride: Cardinal;
  LRequiredBytes: NativeUInt;
  LBmp: Graphics.TBitmap;
begin
  Result := False;
  LastError := '';

  if FDeviceFD < 0 then
  begin
    LastError := 'Camera is not open.';
    Exit;
  end;

  // Dequeue a ready buffer
  FillChar(buf, SizeOf(buf), 0);
  buf.fmt_type := 1;
  buf.memory := 1;

  if ioctl(FDeviceFD, VIDIOC_DQBUF, @buf) < 0 then
  begin
    LastError := 'Failed to dequeue frame buffer (DQBUF)';
    Exit;
  end;

  try
    if (buf.index >= Cardinal(Length(FMapBuffers))) or
       (FMapBuffers[buf.index].Start = nil) or
       (FMapBuffers[buf.index].Start = Pointer(-1)) then
    begin
      LastError := Format('Invalid V4L2 buffer index %d (allocated=%d).',
        [buf.index, Length(FMapBuffers)]);
      Exit;
    end;

    if buf.bytesused > FMapBuffers[buf.index].Length then
    begin
      LastError := Format('V4L2 frame bytesused (%d) exceeds mapped buffer length (%d).',
        [buf.bytesused, FMapBuffers[buf.index].Length]);
      Exit;
    end;

    if FPixelFormat = V4L2_PIX_FMT_MJPEG then
    begin
      if DecodeMJPEGToBitmap(FMapBuffers[buf.index].Start, buf.bytesused, LBmp) then
      begin
        try
          try
            LBmp.SaveToFile(AFileName);
            Result := True;
          except
            on E: Exception do
              LastError := 'Failed to save decoded MJPEG frame: ' + E.Message;
          end;
        finally
          LBmp.Free;
        end;
      end;
      Exit;
    end;

    if FPixelFormat <> V4L2_PIX_FMT_YUYV then
    begin
      LastError := Format('Unsupported negotiated V4L2 pixel format: 0x%.8x', [FPixelFormat]);
      Exit;
    end;

    LStride := FBytesPerLine;
    if LStride < Cardinal(FWidth * 2) then
      LStride := Cardinal(FWidth * 2);
    LRequiredBytes := NativeUInt(FHeight - 1) * NativeUInt(LStride) + NativeUInt(FWidth * 2);
    if (buf.bytesused < LRequiredBytes) or (FMapBuffers[buf.index].Length < LRequiredBytes) then
    begin
      LastError := Format('Truncated YUYV frame: got %d bytes, need at least %d bytes.',
        [buf.bytesused, LRequiredBytes]);
      Exit;
    end;

    GetMem(LTargetRGB, NativeUInt(FWidth) * NativeUInt(FHeight) * 3);
    try
      YUYVToRGB(FMapBuffers[buf.index].Start, LTargetRGB, FWidth, FHeight, LStride);
      LSaveSuccess := SaveBGRToBMP(AFileName, LTargetRGB, FWidth, FHeight);
      if LSaveSuccess then
        Result := True
      else
        LastError := 'Failed to save converted BMP file.';
    finally
      FreeMem(LTargetRGB);
    end;
  finally
    // Re-queue the buffer
    ioctl(FDeviceFD, VIDIOC_QBUF, @buf);
  end;
end;

function TAICameraV4L2Backend.CaptureToBitmap(out ABmp: Graphics.TBitmap): Boolean;
var
  buf: v4l2_buffer;
  LTargetRGB: Pointer;
  LStride: Cardinal;
  LRequiredBytes: NativeUInt;
begin
  Result := False;
  ABmp := nil;
  LastError := '';

  if FDeviceFD < 0 then
  begin
    LastError := 'Camera is not open.';
    Exit;
  end;

  FillChar(buf, SizeOf(buf), 0);
  buf.fmt_type := 1;
  buf.memory := 1;

  if ioctl(FDeviceFD, VIDIOC_DQBUF, @buf) < 0 then
  begin
    LastError := 'Failed to dequeue frame buffer (DQBUF)';
    Exit;
  end;

  try
    if (buf.index >= Cardinal(Length(FMapBuffers))) or
       (FMapBuffers[buf.index].Start = nil) or
       (FMapBuffers[buf.index].Start = Pointer(-1)) then
    begin
      LastError := Format('Invalid V4L2 buffer index %d (allocated=%d).',
        [buf.index, Length(FMapBuffers)]);
      Exit;
    end;

    if buf.bytesused > FMapBuffers[buf.index].Length then
    begin
      LastError := Format('V4L2 frame bytesused (%d) exceeds mapped buffer length (%d).',
        [buf.bytesused, FMapBuffers[buf.index].Length]);
      Exit;
    end;

    if FPixelFormat = V4L2_PIX_FMT_MJPEG then
    begin
      Result := DecodeMJPEGToBitmap(FMapBuffers[buf.index].Start, buf.bytesused, ABmp);
      Exit;
    end;

    if FPixelFormat <> V4L2_PIX_FMT_YUYV then
    begin
      LastError := Format('Unsupported negotiated V4L2 pixel format: 0x%.8x', [FPixelFormat]);
      Exit;
    end;

    LStride := FBytesPerLine;
    if LStride < Cardinal(FWidth * 2) then
      LStride := Cardinal(FWidth * 2);
    LRequiredBytes := NativeUInt(FHeight - 1) * NativeUInt(LStride) + NativeUInt(FWidth * 2);
    if (buf.bytesused < LRequiredBytes) or (FMapBuffers[buf.index].Length < LRequiredBytes) then
    begin
      LastError := Format('Truncated YUYV frame: got %d bytes, need at least %d bytes.',
        [buf.bytesused, LRequiredBytes]);
      Exit;
    end;

    GetMem(LTargetRGB, NativeUInt(FWidth) * NativeUInt(FHeight) * 3);
    try
      try
        YUYVToRGB(FMapBuffers[buf.index].Start, LTargetRGB, FWidth, FHeight, LStride);

        ABmp := TBitmap.Create;
        ABmp.PixelFormat := pf24bit;
        ABmp.SetSize(FWidth, FHeight);

        if not CopyBGR24ToBitmap(LTargetRGB, FWidth, FHeight, ABmp) then
        begin
          LastError := 'Failed to copy V4L2 BGR frame into TBitmap.';
          FreeAndNil(ABmp);
          Exit;
        end;

        Result := True;
      except
        on E: Exception do
        begin
          LastError := 'Failed to convert V4L2 frame to TBitmap: ' + E.Message;
          FreeAndNil(ABmp);
        end;
      end;
    finally
      FreeMem(LTargetRGB);
    end;
  finally
    ioctl(FDeviceFD, VIDIOC_QBUF, @buf);
  end;
end;

procedure TAICameraV4L2Backend.YUYVToRGB(const ASource: Pointer; ADest: Pointer; AWidth, AHeight: Integer; AStride: Cardinal);
var
  LRow, LX, LPairs: Integer;
  LStride: Cardinal;
  Src: PByte;
  Dst: PByte;
  y0, u, y1, v: Byte;
  r, g, b: Integer;
  c, d, e: Integer;
begin
  LStride := AStride;
  if LStride < Cardinal(AWidth * 2) then
    LStride := Cardinal(AWidth * 2);
  LPairs := AWidth div 2;
  for LRow := 0 to AHeight - 1 do
  begin
    Src := PByte(ASource) + NativeUInt(LRow) * NativeUInt(LStride);
    Dst := PByte(ADest) + NativeUInt(LRow) * NativeUInt(AWidth) * 3;
    for LX := 0 to LPairs - 1 do
    begin
      y0 := Src^; Inc(Src);
      u  := Src^; Inc(Src);
      y1 := Src^; Inc(Src);
      v  := Src^; Inc(Src);

      // Pixel 1
      c := y0 - 16;
      d := u - 128;
      e := v - 128;

      r := (298 * c           + 409 * e + 128) div 256;
      g := (298 * c - 100 * d - 208 * e + 128) div 256;
      b := (298 * c + 516 * d           + 128) div 256;

      if r < 0 then r := 0 else if r > 255 then r := 255;
      if g < 0 then g := 0 else if g > 255 then g := 255;
      if b < 0 then b := 0 else if b > 255 then b := 255;

      Dst^ := b; Inc(Dst); // B
      Dst^ := g; Inc(Dst); // G
      Dst^ := r; Inc(Dst); // R

      // Pixel 2
      c := y1 - 16;
      r := (298 * c           + 409 * e + 128) div 256;
      g := (298 * c - 100 * d - 208 * e + 128) div 256;
      b := (298 * c + 516 * d           + 128) div 256;

      if r < 0 then r := 0 else if r > 255 then r := 255;
      if g < 0 then g := 0 else if g > 255 then g := 255;
      if b < 0 then b := 0 else if b > 255 then b := 255;

      Dst^ := b; Inc(Dst);
      Dst^ := g; Inc(Dst);
      Dst^ := r; Inc(Dst);
    end;
    if (AWidth and 1) <> 0 then
    begin
      y0 := Src^;
      c := y0 - 16;
      r := (298 * c + 128) div 256;
      if r < 0 then r := 0 else if r > 255 then r := 255;
      Dst^ := r; Inc(Dst);
      Dst^ := r; Inc(Dst);
      Dst^ := r; Inc(Dst);
    end;
  end;
end;

function TAICameraV4L2Backend.SaveBGRToBMP(const AFileName: string; ABGRData: Pointer; AWidth, AHeight: Integer): Boolean;
var
  LStream: TFileStream;
  LFileHeader: TBitmapFileHeader;
  LInfoHeader: TBitmapInfoHeader;
  LPaddedWidth: Integer;
  LPaddingBytes: Integer;
  LRow: Integer;
  LPendingRow: PByte;
  LZero: DWord;
begin
  Result := False;
  LPaddedWidth := (AWidth * 3 + 3) and not 3;
  LPaddingBytes := LPaddedWidth - (AWidth * 3);
  LZero := 0;

  FillChar(LFileHeader, SizeOf(LFileHeader), 0);
  LFileHeader.bfType := $4D42; // 'BM'
  LFileHeader.bfSize := SizeOf(TBitmapFileHeader) + SizeOf(TBitmapInfoHeader) + LPaddedWidth * AHeight;
  LFileHeader.bfOffBits := SizeOf(TBitmapFileHeader) + SizeOf(TBitmapInfoHeader);

  FillChar(LInfoHeader, SizeOf(LInfoHeader), 0);
  LInfoHeader.biSize := SizeOf(TBitmapInfoHeader);
  LInfoHeader.biWidth := AWidth;
  LInfoHeader.biHeight := -AHeight; // top-down BMP
  LInfoHeader.biPlanes := 1;
  LInfoHeader.biBitCount := 24;
  LInfoHeader.biSizeImage := LPaddedWidth * AHeight;

  try
    LStream := TFileStream.Create(AFileName, fmCreate);
    try
      LStream.WriteBuffer(LFileHeader, SizeOf(LFileHeader));
      LStream.WriteBuffer(LInfoHeader, SizeOf(LInfoHeader));
      
      LPendingRow := PByte(ABGRData);
      for LRow := 0 to AHeight - 1 do
      begin
        LStream.WriteBuffer(LPendingRow^, AWidth * 3);
        if LPaddingBytes > 0 then
          LStream.Write(LZero, LPaddingBytes);
        Inc(LPendingRow, AWidth * 3);
      end;
      Result := True;
    finally
      LStream.Free;
    end;
  except
    // ignore stream exceptions
  end;
end;

function TAICameraV4L2Backend.ListCameras(AMaxScan: Integer): TStringList;
var
  idx: Integer;
  LDevice: string;
  LFD: Integer;
  cap: v4l2_capability;
  LName: string;
begin
  Result := TStringList.Create;
  for idx := 0 to AMaxScan - 1 do
  begin
    LDevice := '/dev/video' + IntToStr(idx);
    if FileExists(LDevice) then
    begin
      LFD := open(PChar(LDevice), O_RDWR);
      if LFD >= 0 then
      begin
        LName := 'Camera ' + IntToStr(idx);
        if ioctl(LFD, VIDIOC_QUERYCAP, @cap) >= 0 then
        begin
          LName := LName + ' - ' + StrPas(cap.card);
        end;
        close(LFD);
        Result.Add(IntToStr(idx) + ' - ' + LName);
      end;
    end;
  end;
end;

{$ENDIF}

end.
