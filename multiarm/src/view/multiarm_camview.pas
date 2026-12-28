unit multiarm_camview;

{ MultiArm - vista da camera e ligacao com a fonte real (webcam / Kinect).

  Mantem airobot_camera (LCL/Graphics) fora de multiarm_pascal e multiarmc:
  so o aplicativo registra AppCameraFactory em MACameraFactory. Nos testes
  automaticos usam-se apenas cameras de arquivo ou fonte falsa. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Controls, Graphics, IntfGraphics, GraphType,
  FPImage, Types, LCLType,
  airobot_camera, airobot_tablecal, airobot_objects,
  multiarm_vision, multisuite_controls, multisuite_i18n;

type
  TMACamToolMode = (ctmView, ctmCalibrate, ctmDrawArea, ctmTeachObject, ctmArmPoints);

  { ponto que o operador marcou no braco }
  TMACamMark = record U, V: Double; Text: string; end;
  TMACamMarks = array of TMACamMark;

  TMACamPointEvent = procedure(Sender: TObject; AU, AV: Double) of object;
  TMACamAreaEvent = procedure(Sender: TObject; const APoly: TAIPolygon2D) of object;
  TMACamObjectEvent = procedure(Sender: TObject; const AObj: TAIDetectedObject) of object;
  TMAListCamDevicesHook = procedure(AKind: TMACameraSourceKind; AList: TStrings);

  { Fonte de camera real (webcam ou Kinect v1) via airobot_camera }
  TMARealCameraSource = class(TMACameraSource)
  private
    FSrc: TAIRobotCameraSource;
  public
    constructor Create(const AName: string; AKind: TMACameraSourceKind; AIndex: Integer);
    destructor Destroy; override;
    function Open: Boolean; override;
    procedure Close; override;
    function Grab: Boolean; override;
    function IsOpen: Boolean; override;
    function IsSimulated: Boolean; override;
    function State: TMACameraSourceState; override;
    function FrameAgeMs: QWord; override;
    function Width: Integer; override;
    function Height: Integer; override;
    function HasDepth: Boolean; override;
    function LastError: string; override;
    function ReadFrame(var AImage: TAIVisionImage;
      out ADepth: TAIDepthMap): Boolean; override;
    function ReadDepthOnColor(out ADepth: TAIDepthMap): Boolean; override;
    function SensorName: string; override;
  end;

  { Painel interativo da imagem da camera, calibracao, areas e deteccao }
  TMACameraView = class(TCustomControl)
  private
    FStore: TMAVisionStore;
    FCameraName: string;
    FImage: TAIVisionImage;
    FDepth: TAIDepthMap;
    FDisplayBmp: Graphics.TBitmap;
    FHasImage: Boolean;
    FMode: TMACamToolMode;
    FDetected: TAIDetectedObjects;
    FStatusText: string;
    FDragging: Boolean;
    FDragStartPx, FDragEndPx: TPoint;
    FTeachHeightMm: Double;
    FGuardZonePx: TAIPolygon2D;
    FGuardZoneActive: Boolean;
    FArmMarks: TMACamMarks;
    FArmHint: string;
    FOnCalibrationClick, FOnArmClick: TMACamPointEvent;
    FOnAreaDrawn: TMACamAreaEvent;
    FOnObjectSelected: TMACamObjectEvent;
    FOnToolError: TGetStrProc;
    function ImageFitRect: TRect;
    function ViewToImage(AX, AY: Integer; out AU, AV: Double): Boolean;
    function ImageToView(AU, AV: Double): TPoint;
    procedure RebuildBitmap;
    procedure SetMode(AMode: TMACamToolMode);
    procedure NotifyError(const AErr: string);
  protected
    procedure Paint; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure ClearImage;
    procedure SetImage(AImg: TAIVisionImage);
    procedure SetImageAndDepth(AImg: TAIVisionImage; const ADepth: TAIDepthMap);
    procedure SetDetected(const AObjs: TAIDetectedObjects);
    procedure SetGuardZone(const APxPoly: TAIPolygon2D; AActive: Boolean);
    procedure ClearDetected;
    function ImageFitRectPublic: TRect;
    function ImageToViewPublic(AU, AV: Double): TPoint;
    function BuildAreaPolygonFromPixels(U1, V1, U2, V2: Double;
      out APoly: TAIPolygon2D; out AError: string): Boolean;
    function ComputeObjectFromRect(U1, V1, U2, V2, AHeightMm: Double;
      out AObj: TAIDetectedObject; out AError: string): Boolean;
    property Store: TMAVisionStore read FStore write FStore;
    property CameraName: string read FCameraName write FCameraName;
    property HasImage: Boolean read FHasImage;
    property Image: TAIVisionImage read FImage;
    property Depth: TAIDepthMap read FDepth;
    property DetectedObjects: TAIDetectedObjects read FDetected;
    property Mode: TMACamToolMode read FMode write SetMode;
    property TeachHeightMm: Double read FTeachHeightMm write FTeachHeightMm;
    property StatusText: string read FStatusText write FStatusText;
    property OnCalibrationClick: TMACamPointEvent read FOnCalibrationClick write FOnCalibrationClick;
    { pontos do braco, da base para a garra, e o que clicar agora }
    property ArmMarks: TMACamMarks read FArmMarks write FArmMarks;
    property ArmHint: string read FArmHint write FArmHint;
    property OnArmClick: TMACamPointEvent read FOnArmClick write FOnArmClick;
    property OnAreaDrawn: TMACamAreaEvent read FOnAreaDrawn write FOnAreaDrawn;
    property OnObjectSelected: TMACamObjectEvent read FOnObjectSelected write FOnObjectSelected;
    property OnToolError: TGetStrProc read FOnToolError write FOnToolError;
  end;

var
  AppListCameraDevicesHook: TMAListCamDevicesHook = nil;

function AppCameraFactory(AEntry: TMACameraEntry; out AError: string): TMACameraSource;
procedure ListAppCameraDevices(AKind: TMACameraSourceKind; AList: TStrings);
function ParseCameraDeviceIndex(const AText: string; ADefault: Integer = 0): Integer;
procedure BitmapToVisionImage(ABmp: Graphics.TBitmap; AOut: TAIVisionImage);
procedure VisionImageToBitmap(AImage: TAIVisionImage; ABmp: Graphics.TBitmap);

implementation

uses
  aicapturesource, aikinectsensor;

procedure VisionImageToBitmap(AImage: TAIVisionImage; ABmp: Graphics.TBitmap);
var X, Y, P, BPP, RO, GO, BO: Integer; L: PByte;
begin
  if (AImage.Width <= 0) or (AImage.Height <= 0) then Exit;
  ABmp.PixelFormat := pf24bit;
  ABmp.SetSize(AImage.Width, AImage.Height);
  ABmp.BeginUpdate;
  try
    BPP := ABmp.RawImage.Description.BitsPerPixel div 8;
    RO := ABmp.RawImage.Description.RedShift div 8;
    GO := ABmp.RawImage.Description.GreenShift div 8;
    BO := ABmp.RawImage.Description.BlueShift div 8;
    P := 0;
    for Y := 0 to AImage.Height - 1 do
    begin
      L := ABmp.ScanLine[Y];
      for X := 0 to AImage.Width - 1 do
      begin
        L[RO] := AImage.Data[P]; L[GO] := AImage.Data[P + 1]; L[BO] := AImage.Data[P + 2];
        Inc(L, BPP); Inc(P, 3);
      end;
    end;
  finally ABmp.EndUpdate; end;
end;

function ParseCameraDeviceIndex(const AText: string; ADefault: Integer = 0): Integer;
var
  S, Num: string;
  I: Integer;
begin
  Result := ADefault;
  S := Trim(AText);
  if S = '' then Exit;
  Num := '';
  for I := 1 to Length(S) do
  begin
    if S[I] in ['0'..'9'] then
      Num := Num + S[I]
    else
      Break;
  end;
  if Num <> '' then
    Result := StrToIntDef(Num, ADefault);
end;

procedure ListAppCameraDevices(AKind: TMACameraSourceKind; AList: TStrings);
var
  Cap: TAICaptureSource;
  Kin: TAIKinectSensor;
  Raw: TStringList;
  I: Integer;
  Item: string;
begin
  if AList = nil then Exit;
  AList.Clear;
  if Assigned(AppListCameraDevicesHook) then
  begin
    AppListCameraDevicesHook(AKind, AList);
    Exit;
  end;
  Raw := nil;
  try
    case AKind of
      mckWebcam:
      begin
        Cap := TAICaptureSource.Create(nil);
        try
          Raw := Cap.ListAvailableCameras;
        finally
          Cap.Free;
        end;
      end;
      mckKinectV1:
      begin
        Kin := TAIKinectSensor.Create(nil);
        try
          Raw := Kin.ListDevices;
        finally
          Kin.Free;
        end;
      end;
    end;
    if Raw <> nil then
    begin
      for I := 0 to Raw.Count - 1 do
      begin
        Item := Trim(Raw[I]);
        if (Item <> '') and (Item[1] in ['0'..'9']) then
          AList.Add(Item);
      end;
    end;
  finally
    Raw.Free;
  end;
end;

procedure BitmapToVisionImage(ABmp: Graphics.TBitmap; AOut: TAIVisionImage);
var
  Intf: TLazIntfImage;
  X, Y, W, H, Step, R, G, B: Integer;
  C: TFPColor;
  D: TRawImageDescription;
  Src, Dst: PByte;
begin
  if (ABmp = nil) or (AOut = nil) then Exit;
  W := ABmp.Width;
  H := ABmp.Height;
  AOut.SetSize(W, H);
  if (W <= 0) or (H <= 0) then Exit;
  Intf := ABmp.CreateIntfImage;
  try
    { a vigia le um quadro a cada 100 ms na linha da tela: nos formatos comuns, de
      8 bits por cor, copia direto; Colors faz varias chamadas por ponto }
    D := Intf.DataDescription;
    if (D.Format = ricfRGBA) and (D.PaletteColorCount = 0) and (D.BitsPerPixel in [24, 32]) and
      (D.RedPrec = 8) and (D.GreenPrec = 8) and (D.BluePrec = 8) and
      ((D.RedShift or D.GreenShift or D.BlueShift) and 7 = 0) then
    begin
      Step := D.BitsPerPixel div 8;
      R := D.RedShift div 8; G := D.GreenShift div 8; B := D.BlueShift div 8;
      if D.ByteOrder = riboMSBFirst then
      begin
        R := Step - 1 - R; G := Step - 1 - G; B := Step - 1 - B;
      end;
      Dst := @AOut.Data[0];
      for Y := 0 to H - 1 do
      begin
        Src := Intf.GetDataLineStart(Y);
        for X := 1 to W do
        begin
          Dst[0] := Src[R]; Dst[1] := Src[G]; Dst[2] := Src[B];
          Inc(Src, Step); Inc(Dst, 3);
        end;
      end;
      Exit;
    end;
    for Y := 0 to H - 1 do
      for X := 0 to W - 1 do
      begin
        C := Intf.Colors[X, Y];
        AOut.SetPixel(X, Y, C.Red shr 8, C.Green shr 8, C.Blue shr 8);
      end;
  finally
    Intf.Free;
  end;
end;

function AppCameraFactory(AEntry: TMACameraEntry; out AError: string): TMACameraSource;
begin
  Result := nil;
  AError := '';
  if AEntry = nil then Exit;
  case AEntry.Kind of
    mckWebcam, mckKinectV1:
      Result := TMARealCameraSource.Create(AEntry.Name, AEntry.Kind, AEntry.CameraIndex);
  else
    Result := nil;
  end;
end;

{ TMARealCameraSource }

constructor TMARealCameraSource.Create(const AName: string;
  AKind: TMACameraSourceKind; AIndex: Integer);
begin
  inherited Create;
  if AKind = mckKinectV1 then
    FSrc := TAIRobotCameraSource.CreateKinectV1(AName, AIndex)
  else
    FSrc := TAIRobotCameraSource.CreateWebcam(AName, AIndex);
end;

destructor TMARealCameraSource.Destroy;
begin
  Close;
  FreeAndNil(FSrc);
  inherited Destroy;
end;

function TMARealCameraSource.Open: Boolean;
begin
  Result := (FSrc <> nil) and FSrc.Open;
end;

procedure TMARealCameraSource.Close;
begin
  if FSrc <> nil then
    FSrc.Close;
end;

function TMARealCameraSource.Grab: Boolean;
begin
  Result := (FSrc <> nil) and FSrc.Grab;
end;

function TMARealCameraSource.IsOpen: Boolean;
begin
  Result := (FSrc <> nil) and FSrc.IsOpen;
end;

function TMARealCameraSource.IsSimulated: Boolean;
begin
  Result := (FSrc <> nil) and FSrc.IsSimulated;
end;

function TMARealCameraSource.State: TMACameraSourceState;
begin
  if FSrc = nil then Exit(mcsNoSignal);
  case FSrc.State of
    rcsLive: Result := mcsLive;
    rcsSimulated: Result := mcsSimulated;
  else
    Result := mcsNoSignal;
  end;
end;

function TMARealCameraSource.FrameAgeMs: QWord;
begin
  if FSrc = nil then Result := High(QWord) else Result := FSrc.FrameAgeMs;
end;

function TMARealCameraSource.Width: Integer;
begin
  if FSrc = nil then Result := 0 else Result := FSrc.Width;
end;

function TMARealCameraSource.Height: Integer;
begin
  if FSrc = nil then Result := 0 else Result := FSrc.Height;
end;

function TMARealCameraSource.HasDepth: Boolean;
begin
  Result := (FSrc <> nil) and FSrc.HasDepth;
end;

function TMARealCameraSource.LastError: string;
begin
  if FSrc = nil then Result := 'Fonte de camera nao inicializada.' else Result := FSrc.LastError;
end;

function TMARealCameraSource.ReadFrame(var AImage: TAIVisionImage;
  out ADepth: TAIDepthMap): Boolean;
var
  Bmp: Graphics.TBitmap;
  W, H, X, Y: Integer;
begin
  Result := False;
  ADepth := nil;
  if FSrc = nil then Exit;
  Bmp := FSrc.ColorBitmap;
  if (Bmp = nil) or (Bmp.Width <= 0) or (Bmp.Height <= 0) then Exit;
  if AImage = nil then AImage := TAIVisionImage.Create(0, 0);
  BitmapToVisionImage(Bmp, AImage);
  if FSrc.HasDepth then
  begin
    W := FSrc.DepthWidth;
    H := FSrc.DepthHeight;
    if (W > 0) and (H > 0) then
    begin
      SetLength(ADepth, W * H);
      for Y := 0 to H - 1 do
        for X := 0 to W - 1 do
          ADepth[Y * W + X] := FSrc.DepthAt(X, Y);
    end;
  end;
  Result := True;
end;

function TMARealCameraSource.ReadDepthOnColor(out ADepth: TAIDepthMap): Boolean;
begin
  ADepth := nil;
  if (FSrc = nil) or (FSrc.Width <> 640) or (FSrc.Height <> 480) then Exit(False);
  SetLength(ADepth, 640 * 480);
  Result := FSrc.CopyDepthOnColor(ADepth);
  if not Result then ADepth := nil;
end;

function TMARealCameraSource.SensorName: string;
begin
  if FSrc = nil then Result := '' else Result := FSrc.SensorName;
end;

{ TMACameraView }

constructor TMACameraView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csOpaque];
  DoubleBuffered := True;
  FImage := TAIVisionImage.Create(0, 0);
  FDisplayBmp := Graphics.TBitmap.Create;
  FTeachHeightMm := 20.0;
  FMode := ctmView;
end;

destructor TMACameraView.Destroy;
begin
  FreeAndNil(FDisplayBmp);
  FreeAndNil(FImage);
  inherited Destroy;
end;

procedure TMACameraView.ClearImage;
begin
  FHasImage := False;
  FImage.SetSize(0, 0);
  SetLength(FDepth, 0);
  SetLength(FDetected, 0);
  Invalidate;
end;

procedure TMACameraView.RebuildBitmap;
var
  Intf: TLazIntfImage;
  Raw: TRawImage;
  X, Y, W, H, Idx: Integer;
  R, G, B: Byte;
  C: TFPColor;
begin
  W := FImage.Width;
  H := FImage.Height;
  if (W <= 0) or (H <= 0) then
  begin
    FHasImage := False;
    Exit;
  end;
  Raw.Init;
  Raw.Description.Init_BPP24_B8G8R8_BIO_TTB(W, H);
  Intf := TLazIntfImage.Create(W, H);
  try
    Intf.DataDescription := Raw.Description;
    Intf.CreateData;
    for Y := 0 to H - 1 do
      for X := 0 to W - 1 do
      begin
        Idx := (Y * W + X) * 3;
        R := FImage.Data[Idx];
        G := FImage.Data[Idx + 1];
        B := FImage.Data[Idx + 2];
        C.Red := R shl 8;
        C.Green := G shl 8;
        C.Blue := B shl 8;
        C.Alpha := $FFFF;
        Intf.Colors[X, Y] := C;
      end;
    FDisplayBmp.LoadFromIntfImage(Intf);
    FHasImage := True;
  finally
    Intf.Free;
  end;
end;

procedure TMACameraView.SetImage(AImg: TAIVisionImage);
begin
  SetImageAndDepth(AImg, nil);
end;

procedure TMACameraView.SetImageAndDepth(AImg: TAIVisionImage; const ADepth: TAIDepthMap);
begin
  if (AImg = nil) or (AImg.Width <= 0) or (AImg.Height <= 0) then
  begin
    ClearImage;
    Exit;
  end;
  FImage.Assign(AImg);
  FDepth := Copy(ADepth);
  RebuildBitmap;
  Invalidate;
end;

function TMACameraView.ImageFitRectPublic: TRect;
begin
  Result := ImageFitRect;
end;

function TMACameraView.ImageToViewPublic(AU, AV: Double): TPoint;
begin
  Result := ImageToView(AU, AV);
end;

procedure TMACameraView.SetDetected(const AObjs: TAIDetectedObjects);
begin
  FDetected := Copy(AObjs);
  Invalidate;
end;

procedure TMACameraView.ClearDetected;
begin
  SetLength(FDetected, 0);
  Invalidate;
end;

procedure TMACameraView.SetMode(AMode: TMACamToolMode);
begin
  FMode := AMode;
  FDragging := False;
  Invalidate;
end;

procedure TMACameraView.NotifyError(const AErr: string);
begin
  if Assigned(FOnToolError) then FOnToolError(AErr);
end;

function TMACameraView.ImageFitRect: TRect;
var
  CW, CH, IW, IH, DW, DH: Integer;
  Scale: Double;
begin
  CW := Max(1, Width - 16);
  CH := Max(1, Height - 16);
  if (not FHasImage) or (FImage.Width <= 0) or (FImage.Height <= 0) then
  begin
    Result := Rect(8, 8, Width - 8, Height - 8);
    Exit;
  end;
  IW := FImage.Width;
  IH := FImage.Height;
  Scale := Min(CW / IW, CH / IH);
  DW := Max(1, Round(IW * Scale));
  DH := Max(1, Round(IH * Scale));
  Result.Left := (Width - DW) div 2;
  Result.Top := (Height - DH) div 2;
  Result.Right := Result.Left + DW;
  Result.Bottom := Result.Top + DH;
end;

procedure TMACameraView.SetGuardZone(const APxPoly: TAIPolygon2D; AActive: Boolean);
var I: Integer;
begin
  FGuardZoneActive := AActive and (Length(APxPoly) >= 3);
  SetLength(FGuardZonePx, Length(APxPoly));
  for I := 0 to High(APxPoly) do FGuardZonePx[I] := APxPoly[I];
  Invalidate;
end;

function TMACameraView.ViewToImage(AX, AY: Integer; out AU, AV: Double): Boolean;
var
  R: TRect;
begin
  Result := False;
  AU := 0; AV := 0;
  if (not FHasImage) or (FImage.Width <= 0) or (FImage.Height <= 0) then Exit;
  R := ImageFitRect;
  if (R.Right <= R.Left) or (R.Bottom <= R.Top) then Exit;
  if (AX < R.Left) or (AX > R.Right) or (AY < R.Top) or (AY > R.Bottom) then Exit;
  AU := (AX - R.Left) * FImage.Width / (R.Right - R.Left);
  AV := (AY - R.Top) * FImage.Height / (R.Bottom - R.Top);
  AU := EnsureRange(AU, 0, FImage.Width - 1);
  AV := EnsureRange(AV, 0, FImage.Height - 1);
  Result := True;
end;

function TMACameraView.ImageToView(AU, AV: Double): TPoint;
var
  R: TRect;
begin
  R := ImageFitRect;
  if (not FHasImage) or (FImage.Width <= 0) or (FImage.Height <= 0) then
  begin
    Result := Point(R.Left, R.Top);
    Exit;
  end;
  Result.X := R.Left + Round(AU * (R.Right - R.Left) / FImage.Width);
  Result.Y := R.Top + Round(AV * (R.Bottom - R.Top) / FImage.Height);
end;

function TMACameraView.BuildAreaPolygonFromPixels(U1, V1, U2, V2: Double;
  out APoly: TAIPolygon2D; out AError: string): Boolean;
var
  Cam: TMACameraEntry;
  MinU, MaxU, MinV, MaxV: Double;
  X1, Y1, X2, Y2, X3, Y3, X4, Y4: Double;
begin
  Result := False;
  SetLength(APoly, 0);
  AError := '';
  if (FStore = nil) then
  begin
    AError := SuiteTr('Cadastro de visao indisponivel.');
    Exit;
  end;
  Cam := FStore.FindCamera(FCameraName);
  if (Cam = nil) or (not Cam.Calibration.Valid) then
  begin
    AError := SuiteTr('Calibre a mesa antes de desenhar areas.');
    Exit;
  end;
  MinU := Min(U1, U2); MaxU := Max(U1, U2);
  MinV := Min(V1, V2); MaxV := Max(V1, V2);
  if (MaxU - MinU < 4) or (MaxV - MinV < 4) then
  begin
    AError := SuiteTr('Selecione um retangulo maior na imagem.');
    Exit;
  end;
  if not (Cam.Calibration.PixelToTable(MinU, MinV, X1, Y1) and
          Cam.Calibration.PixelToTable(MaxU, MinV, X2, Y2) and
          Cam.Calibration.PixelToTable(MaxU, MaxV, X3, Y3) and
          Cam.Calibration.PixelToTable(MinU, MaxV, X4, Y4)) then
  begin
    AError := SuiteTr('Ponto fora da calibracao da mesa.');
    Exit;
  end;
  APoly := Poly2D([X1, Y1, X2, Y2, X3, Y3, X4, Y4]);
  Result := ValidPolygon(APoly, AError);
end;

function TMACameraView.ComputeObjectFromRect(U1, V1, U2, V2, AHeightMm: Double;
  out AObj: TAIDetectedObject; out AError: string): Boolean;
var
  Cam: TMACameraEntry;
  Poly: TAIPolygon2D;
  Objs: TAIDetectedObjects;
begin
  Result := False;
  FillChar(AObj, SizeOf(AObj), 0);
  AError := '';
  if not FHasImage then
  begin
    AError := SuiteTr('Capture uma imagem antes de ensinar.');
    Exit;
  end;
  if FStore = nil then
  begin
    AError := SuiteTr('Cadastro de visao indisponivel.');
    Exit;
  end;
  Cam := FStore.FindCamera(FCameraName);
  if (Cam = nil) or (not Cam.Calibration.Valid) then
  begin
    AError := SuiteTr('Calibre a mesa antes de ensinar um objeto.');
    Exit;
  end;
  if not Cam.HasEmptyTable then
  begin
    AError := SuiteTr('Guarde a foto da mesa vazia antes de ensinar um objeto.');
    Exit;
  end;
  if not BuildAreaPolygonFromPixels(U1, V1, U2, V2, Poly, AError) then Exit;
  FStore.Detector.SetEmptyTable(Cam.EmptyImage, Cam.EmptyDepth);
  if Cam.HasLensPos then
    FStore.Detector.SetCamera(Cam.CamX, Cam.CamY, Cam.CamZ)
  else
    FStore.Detector.ClearCamera;
  if not FStore.Detector.Detect(FImage, FDepth, Cam.Calibration, Poly,
    Max(0.0, AHeightMm), nil, Objs, AError) then Exit;
  if Length(Objs) = 0 then
  begin
    AError := SuiteTr('Nenhum objeto encontrado dentro do retangulo.');
    Exit;
  end;
  if Length(Objs) > 1 then
  begin
    AError := SuiteTr('Mais de um objeto dentro do retangulo: selecione apenas um.');
    Exit;
  end;
  if Objs[0].Doubtful then
  begin
    AError := Format(SuiteTr('Objeto duvidoso (%s): ajuste a selecao.'), [Objs[0].Reason]);
    Exit;
  end;
  AObj := Objs[0];
  AObj.Height := Max(0.0, AHeightMm);
  Result := True;
end;

procedure TMACameraView.Paint;
var
  C: TCanvas;
  R: TRect;
  Cam: TMACameraEntry;
  I, J: Integer;
  Area: TMAAreaEntry;
  Pts: array of TPoint;
  U, V, AngRad: Double;
  P, P2: TPoint;
  SelR: TRect;
  ModeStr: string;
begin
  C := Canvas;
  C.Brush.Style := bsSolid;
  C.Brush.Color := clSuiteCard;
  C.FillRect(ClientRect);
  C.Font.Name := SUITE_FONT;
  C.Font.Size := 9;

  if not FHasImage then
  begin
    C.Font.Color := clSuiteMuted;
    C.TextOut(16, 16, SuiteTr('Nenhuma imagem capturada. Selecione uma camera e clique em Capturar.'));
    Exit;
  end;

  R := ImageFitRect;
  C.StretchDraw(R, FDisplayBmp);

  Cam := nil;
  if FStore <> nil then Cam := FStore.FindCamera(FCameraName);

  { areas cadastradas }
  if (FStore <> nil) and (Cam <> nil) and Cam.Calibration.Valid then
  begin
    C.Pen.Width := 2;
    C.Pen.Color := clSuiteSuccess;
    C.Brush.Style := bsClear;
    for I := 0 to FStore.AreaCount - 1 do
    begin
      Area := FStore.AreaAt(I);
      if Length(Area.Points) < 3 then System.Continue;
      SetLength(Pts, Length(Area.Points));
      for J := 0 to High(Area.Points) do
      begin
        if Cam.Calibration.TableToPixel(Area.Points[J].X, Area.Points[J].Y, U, V) then
          Pts[J] := ImageToView(U, V)
        else
          Pts[J] := Point(R.Left, R.Top);
      end;
      C.Polygon(Pts);
      C.Font.Color := clSuiteSuccess;
      C.TextOut(Pts[0].X + 4, Pts[0].Y + 4, Area.Name);
    end;
  end;

  { zona da vigia de pessoa }
  if FGuardZoneActive and (Length(FGuardZonePx) >= 3) then
  begin
    C.Pen.Width := 3;
    C.Pen.Color := clSuiteDanger;
    C.Brush.Style := bsClear;
    SetLength(Pts, Length(FGuardZonePx));
    for J := 0 to High(FGuardZonePx) do
      Pts[J] := ImageToView(FGuardZonePx[J].X, FGuardZonePx[J].Y);
    C.Polygon(Pts);
    C.Font.Color := clSuiteDanger;
    C.TextOut(Pts[0].X + 4, Pts[0].Y + 18, 'VIGIA');
  end;

  { pontos de calibracao }
  if Cam <> nil then
  begin
    C.Pen.Width := 2;
    for I := 0 to Cam.Calibration.PointCount - 1 do
    begin
      P := ImageToView(Cam.Calibration[I].U, Cam.Calibration[I].V);
      C.Pen.Color := clSuiteWarning;
      C.Line(P.X - 6, P.Y, P.X + 7, P.Y);
      C.Line(P.X, P.Y - 6, P.X, P.Y + 7);
      C.Font.Color := clSuiteWarning;
      C.TextOut(P.X + 8, P.Y - 8, IntToStr(I + 1));
    end;
  end;

  { pontos do braco: os elos medidos }
  C.Pen.Color := clSuitePrimary;
  C.Pen.Width := 3;
  for I := 1 to High(FArmMarks) do
    C.Line(ImageToView(FArmMarks[I - 1].U, FArmMarks[I - 1].V), ImageToView(FArmMarks[I].U, FArmMarks[I].V));
  C.Pen.Width := 2;
  for I := 0 to High(FArmMarks) do
  begin
    P := ImageToView(FArmMarks[I].U, FArmMarks[I].V);
    C.Brush.Style := bsSolid; C.Brush.Color := clSuiteCard;
    C.Ellipse(P.X - 6, P.Y - 6, P.X + 7, P.Y + 7);
    C.Font.Color := clSuitePrimary;
    C.TextOut(P.X + 10, P.Y - 8, FArmMarks[I].Text);
  end;
  C.Brush.Style := bsClear;

  { objetos detectados }
  if (Cam <> nil) and Cam.Calibration.Valid then
  begin
    for I := 0 to High(FDetected) do
    begin
      if not Cam.Calibration.TableToPixel(FDetected[I].X, FDetected[I].Y, U, V) then
        System.Continue;
      P := ImageToView(U, V);
      if FDetected[I].Doubtful then C.Pen.Color := clSuiteDanger
      else C.Pen.Color := clSuitePrimary;
      C.Pen.Width := 2;
      C.Brush.Style := bsClear;
      C.Ellipse(P.X - 10, P.Y - 10, P.X + 11, P.Y + 11);
      AngRad := DegToRad(FDetected[I].Angle);
      P2 := Point(P.X + Round(Cos(AngRad) * 18), P.Y - Round(Sin(AngRad) * 18));
      C.Line(P, P2);
      if Length(FDetected[I].ContourPx) >= 3 then
      begin
        SetLength(Pts, Length(FDetected[I].ContourPx));
        for J := 0 to High(FDetected[I].ContourPx) do
          Pts[J] := ImageToView(FDetected[I].ContourPx[J].X, FDetected[I].ContourPx[J].Y);
        C.Polygon(Pts);
      end;
      C.Font.Color := C.Pen.Color;
      C.TextOut(P.X + 12, P.Y - 8, Format('%s (%.0f, %.0f) %.0f° %.0f%%',
        [FDetected[I].Name, FDetected[I].X, FDetected[I].Y,
         FDetected[I].Angle, FDetected[I].Confidence]));
    end;
  end;

  { retangulo sendo arrastado }
  if FDragging then
  begin
    SelR := Rect(Min(FDragStartPx.X, FDragEndPx.X), Min(FDragStartPx.Y, FDragEndPx.Y),
      Max(FDragStartPx.X, FDragEndPx.X), Max(FDragStartPx.Y, FDragEndPx.Y));
    C.Pen.Color := clSuitePrimary;
    C.Pen.Style := psDash;
    C.Pen.Width := 2;
    C.Brush.Style := bsClear;
    C.Rectangle(SelR);
    C.Pen.Style := psSolid;
  end;

  { legenda do modo }
  case FMode of
    ctmView: ModeStr := SuiteTr('Visualizacao');
    ctmCalibrate: ModeStr := SuiteTr('Calibrar: clique em 4+ pontos da mesa');
    ctmDrawArea: ModeStr := SuiteTr('Area: arraste um retangulo na imagem');
    ctmTeachObject: ModeStr := SuiteTr('Ensinar: arraste um retangulo sobre o objeto');
    ctmArmPoints: ModeStr := FArmHint;
  end;
  if FStatusText <> '' then ModeStr := ModeStr + '  |  ' + FStatusText;
  C.Brush.Style := bsSolid;
  C.Brush.Color := clSuiteCard;
  C.Font.Color := clSuiteText;
  C.TextOut(12, Height - 24, ModeStr);
end;

procedure TMACameraView.MouseDown(Button: TMouseButton; Shift: TShiftState;
  X, Y: Integer);
var
  U, V: Double;
begin
  inherited MouseDown(Button, Shift, X, Y);
  if Button <> mbLeft then Exit;
  if not ViewToImage(X, Y, U, V) then Exit;
  if FMode = ctmCalibrate then
  begin
    if Assigned(FOnCalibrationClick) then FOnCalibrationClick(Self, U, V);
    Invalidate;
    Exit;
  end;
  if FMode = ctmArmPoints then
  begin
    if Assigned(FOnArmClick) then FOnArmClick(Self, U, V);
    Invalidate;
    Exit;
  end;
  if FMode in [ctmDrawArea, ctmTeachObject] then
  begin
    FDragging := True;
    FDragStartPx := Point(X, Y);
    FDragEndPx := Point(X, Y);
    Invalidate;
  end;
end;

procedure TMACameraView.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseMove(Shift, X, Y);
  if FDragging then
  begin
    FDragEndPx := Point(X, Y);
    Invalidate;
  end;
end;

procedure TMACameraView.MouseUp(Button: TMouseButton; Shift: TShiftState;
  X, Y: Integer);
var
  U1, V1, U2, V2: Double;
  Poly: TAIPolygon2D;
  Obj: TAIDetectedObject;
  Err: string;
begin
  inherited MouseUp(Button, Shift, X, Y);
  if (Button <> mbLeft) or (not FDragging) then Exit;
  FDragging := False;
  FDragEndPx := Point(X, Y);
  if not (ViewToImage(FDragStartPx.X, FDragStartPx.Y, U1, V1) and
          ViewToImage(FDragEndPx.X, FDragEndPx.Y, U2, V2)) then
  begin
    Invalidate;
    Exit;
  end;
  if FMode = ctmDrawArea then
  begin
    if BuildAreaPolygonFromPixels(U1, V1, U2, V2, Poly, Err) then
    begin
      FMode := ctmView;
      if Assigned(FOnAreaDrawn) then FOnAreaDrawn(Self, Poly);
    end
    else
      NotifyError(Err);
  end
  else if FMode = ctmTeachObject then
  begin
    if ComputeObjectFromRect(U1, V1, U2, V2, FTeachHeightMm, Obj, Err) then
    begin
      FMode := ctmView;
      if Assigned(FOnObjectSelected) then FOnObjectSelected(Self, Obj);
    end
    else
      NotifyError(Err);
  end;
  Invalidate;
end;

end.
