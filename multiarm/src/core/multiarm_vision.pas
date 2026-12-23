unit multiarm_vision;

{ MultiArm - cadastro e fonte abstrata de visao (tarefa C6).
  Sem dependencia de interface grafica (LCL/Graphics): compila no multiarmc
  e nos testes sem tela. A fonte real de webcam/Kinect entra por MACameraFactory
  no aplicativo. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, fpjson, jsonparser,
  FPImage, FPReadPNG, FPReadJPEG, FPReadBMP, FPWritePNG,
  airobot_tablecal, airobot_objects;

const
  MA_VISION_FORMAT = 'MultiArm.Vision';
  MA_VISION_VERSION = 1;
  MA_VISION_FILENAME = 'multiarm_visao.json';
  MA_MAX_IMAGE_AGE_MS = 2000;

type
  TMACameraSourceKind = (mckWebcam, mckKinectV1, mckFile, mckFake);
  TMACameraSourceState = (mcsLive, mcsNoSignal, mcsSimulated);

  { Fonte abstrata de imagem (substituivel nos testes; sem LCL) }
  TMACameraSource = class
  public
    function Open: Boolean; virtual; abstract;
    procedure Close; virtual; abstract;
    function Grab: Boolean; virtual; abstract;
    function IsOpen: Boolean; virtual; abstract;
    function IsSimulated: Boolean; virtual; abstract;
    function State: TMACameraSourceState; virtual; abstract;
    function FrameAgeMs: QWord; virtual; abstract;
    function Width: Integer; virtual; abstract;
    function Height: Integer; virtual; abstract;
    function HasDepth: Boolean; virtual; abstract;
    function LastError: string; virtual; abstract;
    function ReadFrame(var AImage: TAIVisionImage;
      out ADepth: TAIDepthMap): Boolean; virtual; abstract;
    { distancia (mm) em cada ponto da foto; so o Kinect tem }
    function ReadDepthOnColor(out ADepth: TAIDepthMap): Boolean; virtual;
    function SensorName: string; virtual;
  end;

  { Fonte falsa para testes sem hardware }
  TMAFakeCameraSource = class(TMACameraSource)
  private
    FOpen: Boolean;
    FSimulated: Boolean;
    FSignalLost: Boolean;
    FAgeMs: QWord;
    FHasFrame: Boolean;
    FHasDepth: Boolean;
    FLastError: string;
    FImage: TAIVisionImage;
    FDepth: TAIDepthMap;
  public
    constructor Create(ASimulated: Boolean = True);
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

    procedure PushFrame(AImage: TAIVisionImage; const ADepth: TAIDepthMap;
      ASimulated: Boolean; AAgeMs: QWord = 0);
    procedure PushSolidFrame(AWidth, AHeight: Integer; R, G, B: Byte;
      ASimulated: Boolean; AHasDepth: Boolean = False; ADepthMm: Word = 0;
      AAgeMs: QWord = 0);
    procedure SetSignalLost(ALost: Boolean);
    procedure SetAgeMs(AAgeMs: QWord);
  end;

  { Fonte baseada em arquivo de imagem (sempre simulada) }
  TMAFileCameraSource = class(TMACameraSource)
  private
    FFilePath: string;
    FOpen: Boolean;
    FHasFrame: Boolean;
    FAgeMs: QWord;
    FLastError: string;
    FImage: TAIVisionImage;
  public
    constructor Create(const AFilePath: string);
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
    procedure SetAgeMs(AAgeMs: QWord);
  end;

  TMACameraEntry = class
  public
    Name: string;
    Kind: TMACameraSourceKind;
    CameraIndex: Integer;
    FilePath: string;
    Calibration: TAITableCalibration;
    EmptyImage: TAIVisionImage;
    EmptyDepth: TAIDepthMap;
    HasEmptyTable: Boolean;
    HasLensPos: Boolean;
    CamX, CamY, CamZ: Double;
    constructor Create(const AName: string);
    destructor Destroy; override;
  end;

  TMAAreaEntry = class
  public
    Name: string;
    Points: TAIPolygon2D;
  end;

  TMAOccupiedSlot = record
    Id: Integer;
    AreaName: string;
    X, Y: Double;
    Radius: Double;
  end;

  TMACameraFactoryFunc = function(AEntry: TMACameraEntry;
    out AError: string): TMACameraSource;

  { Cadastro completo de visao (cameras, calibracoes, areas e objetos) }
  TMAVisionStore = class
  private
    FCameras: TList;
    FAreas: TList;
    FOverrides: TStringList;
    FCatalog: TAIObjectCatalog;
    FDetector: TAIObjectDetector;
    FOccupied: array of TMAOccupiedSlot;
    FLastSlots: array of TMAOccupiedSlot;
    FNextSlotId: Integer;
    function FindOverrideIndex(const AName: string): Integer;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Clear;

    class function DefaultFilePath: string;
    function SaveToFile(const AFileName: string = ''): Boolean;
    function LoadFromFile(const AFileName: string; out AError: string): Boolean; overload;
    function LoadFromFile(out AError: string): Boolean; overload;

    function CameraCount: Integer;
    function CameraAt(I: Integer): TMACameraEntry;
    function FindCamera(const AName: string): TMACameraEntry;
    function AddOrUpdateCamera(const AName: string; AKind: TMACameraSourceKind;
      AIndex: Integer = 0; const AFilePath: string = ''): TMACameraEntry;
    function DeleteCamera(const AName: string): Boolean;

    procedure SetCameraOverride(const AName: string; ASource: TMACameraSource);
    procedure ClearCameraOverrides;
    function AcquireCameraSource(const AName: string;
      out AOwned: Boolean; out AError: string): TMACameraSource;

    function AreaCount: Integer;
    function AreaAt(I: Integer): TMAAreaEntry;
    function FindArea(const AName: string): TMAAreaEntry;
    function DefineArea(const AName: string; const APolygon: TAIPolygon2D;
      out AError: string): Boolean;
    function DeleteArea(const AName: string): Boolean;

    procedure ClearRuntimeSlots(const AAreaName: string = '');
    function FindFreeSlotInPolygon(const AAreaName: string; const APoly: TAIPolygon2D;
      AObjWidth, AObjLength, AClearance: Double; out ASlotId: Integer; out AX, AY: Double;
      out AError: string): Boolean;
    function FindFreeSlot(const AAreaName: string; AObjWidth, AObjLength,
      AClearance: Double; out ASlotId: Integer; out AX, AY: Double;
      out AError: string): Boolean;
    procedure OccupySlot(const AAreaName: string; ASlotId: Integer;
      AX, AY, ARadius: Double);

    procedure ListNames(ACameras, AAreas, AObjects: TStrings);
    function ValidateAreaPolygon(const APolygon: TAIPolygon2D; out AError: string): Boolean;

    property Catalog: TAIObjectCatalog read FCatalog;
    property Detector: TAIObjectDetector read FDetector;
  end;

var
  MACameraFactory: TMACameraFactoryFunc = nil;

function CameraKindToStr(K: TMACameraSourceKind): string;
function StrToCameraKind(const S: string): TMACameraSourceKind;
function PointInPolygon2D(X, Y: Double; const Poly: TAIPolygon2D): Boolean;

implementation

function CameraKindToStr(K: TMACameraSourceKind): string;
begin
  case K of
    mckWebcam: Result := 'webcam';
    mckKinectV1: Result := 'kinect';
    mckFile: Result := 'arquivo';
    mckFake: Result := 'falsa';
  end;
end;

function StrToCameraKind(const S: string): TMACameraSourceKind;
var
  L: string;
begin
  L := LowerCase(Trim(S));
  if (L = 'kinect') or (L = 'kinectv1') then Result := mckKinectV1
  else if (L = 'arquivo') or (L = 'file') then Result := mckFile
  else if (L = 'falsa') or (L = 'fake') then Result := mckFake
  else Result := mckWebcam;
end;

function PointInPolygon2D(X, Y: Double; const Poly: TAIPolygon2D): Boolean;
var
  I, J, N: Integer;
begin
  Result := False;
  N := Length(Poly);
  if N < 3 then Exit;
  J := N - 1;
  for I := 0 to N - 1 do
  begin
    if ((Poly[I].Y > Y) <> (Poly[J].Y > Y)) and
       (X < (Poly[J].X - Poly[I].X) * (Y - Poly[I].Y) / (Poly[J].Y - Poly[I].Y) + Poly[I].X) then
      Result := not Result;
    J := I;
  end;
end;

function DistPointToSegment(PX, PY, AX, AY, BX, BY: Double): Double;
var
  DX, DY, Len2, T, CX, CY: Double;
begin
  DX := BX - AX;
  DY := BY - AY;
  Len2 := DX * DX + DY * DY;
  if Len2 <= 1e-12 then
    Exit(Hypot(PX - AX, PY - AY));
  T := EnsureRange(((PX - AX) * DX + (PY - AY) * DY) / Len2, 0.0, 1.0);
  CX := AX + T * DX;
  CY := AY + T * DY;
  Result := Hypot(PX - CX, PY - CY);
end;

function MinDistToPolygonEdges(X, Y: Double; const Poly: TAIPolygon2D): Double;
var
  I, J, N: Integer;
  D: Double;
begin
  Result := 1e12;
  N := Length(Poly);
  if N < 3 then Exit(0);
  J := N - 1;
  for I := 0 to N - 1 do
  begin
    D := DistPointToSegment(X, Y, Poly[J].X, Poly[J].Y, Poly[I].X, Poly[I].Y);
    if D < Result then Result := D;
    J := I;
  end;
end;

function LoadVisionImageFromFile(const APath: string; AOut: TAIVisionImage;
  out AError: string): Boolean;
var
  Img: TFPMemoryImage;
begin
  Result := False;
  AError := '';
  if not FileExists(APath) then
  begin
    AError := 'Arquivo de imagem nao encontrado: ' + APath;
    Exit;
  end;
  Img := TFPMemoryImage.Create(1, 1);
  try
    try
      Img.LoadFromFile(APath);
      AOut.LoadFromFPImage(Img);
      Result := (AOut.Width > 0) and (AOut.Height > 0);
      if not Result then AError := 'Imagem vazia: ' + APath;
    except
      on E: Exception do
        AError := 'Falha ao ler imagem (' + APath + '): ' + E.Message;
    end;
  finally
    Img.Free;
  end;
end;

function SaveVisionImageToFile(AImg: TAIVisionImage; const APath: string): Boolean;
var
  Mem: TFPMemoryImage;
  Writer: TFPWriterPNG;
  X, Y, P: Integer;
  C: TFPColor;
begin
  Result := False;
  if (AImg = nil) or (AImg.Width <= 0) or (AImg.Height <= 0) then Exit;
  ForceDirectories(ExtractFileDir(APath));
  Mem := TFPMemoryImage.Create(AImg.Width, AImg.Height);
  Writer := TFPWriterPNG.Create;
  try
    for Y := 0 to AImg.Height - 1 do
      for X := 0 to AImg.Width - 1 do
      begin
        P := (Y * AImg.Width + X) * 3;
        C.Red := Word(AImg.Data[P]) * 257;
        C.Green := Word(AImg.Data[P + 1]) * 257;
        C.Blue := Word(AImg.Data[P + 2]) * 257;
        C.Alpha := alphaOpaque;
        Mem.Colors[X, Y] := C;
      end;
    Mem.SaveToFile(APath, Writer);
    Result := True;
  finally
    Writer.Free;
    Mem.Free;
  end;
end;

{ TMAFakeCameraSource }

function TMACameraSource.ReadDepthOnColor(out ADepth: TAIDepthMap): Boolean;
begin
  ADepth := nil;
  Result := False;
end;

function TMACameraSource.SensorName: string;
begin
  Result := '';
end;

constructor TMAFakeCameraSource.Create(ASimulated: Boolean);
begin
  inherited Create;
  FSimulated := ASimulated;
  FImage := TAIVisionImage.Create(0, 0);
end;

destructor TMAFakeCameraSource.Destroy;
begin
  FImage.Free;
  inherited Destroy;
end;

function TMAFakeCameraSource.Open: Boolean;
begin
  FOpen := True;
  Result := True;
end;

procedure TMAFakeCameraSource.Close;
begin
  FOpen := False;
end;

function TMAFakeCameraSource.Grab: Boolean;
begin
  if not FOpen then Open;
  if FSignalLost or not FHasFrame then
  begin
    FLastError := 'Camera falsa sem sinal.';
    Exit(False);
  end;
  FLastError := '';
  Result := True;
end;

function TMAFakeCameraSource.IsOpen: Boolean;
begin
  Result := FOpen;
end;

function TMAFakeCameraSource.IsSimulated: Boolean;
begin
  Result := FSimulated;
end;

function TMAFakeCameraSource.State: TMACameraSourceState;
begin
  if FSignalLost or not FOpen or not FHasFrame then
    Result := mcsNoSignal
  else if FSimulated then
    Result := mcsSimulated
  else
    Result := mcsLive;
end;

function TMAFakeCameraSource.FrameAgeMs: QWord;
begin
  Result := FAgeMs;
end;

function TMAFakeCameraSource.Width: Integer;
begin
  Result := FImage.Width;
end;

function TMAFakeCameraSource.Height: Integer;
begin
  Result := FImage.Height;
end;

function TMAFakeCameraSource.HasDepth: Boolean;
begin
  Result := FHasDepth and (Length(FDepth) = FImage.Width * FImage.Height);
end;

function TMAFakeCameraSource.LastError: string;
begin
  Result := FLastError;
end;

function TMAFakeCameraSource.ReadFrame(var AImage: TAIVisionImage;
  out ADepth: TAIDepthMap): Boolean;
begin
  SetLength(ADepth, 0);
  if not FHasFrame or FSignalLost then Exit(False);
  if AImage = nil then AImage := TAIVisionImage.Create(0, 0);
  AImage.Assign(FImage);
  if Length(FDepth) > 0 then
    ADepth := Copy(FDepth);
  Result := True;
end;

procedure TMAFakeCameraSource.PushFrame(AImage: TAIVisionImage;
  const ADepth: TAIDepthMap; ASimulated: Boolean; AAgeMs: QWord);
begin
  FSimulated := ASimulated;
  FSignalLost := False;
  FAgeMs := AAgeMs;
  FImage.Assign(AImage);
  FDepth := Copy(ADepth);
  FHasDepth := Length(FDepth) = FImage.Width * FImage.Height;
  FHasFrame := (FImage.Width > 0) and (FImage.Height > 0);
end;

procedure TMAFakeCameraSource.PushSolidFrame(AWidth, AHeight: Integer;
  R, G, B: Byte; ASimulated: Boolean; AHasDepth: Boolean; ADepthMm: Word;
  AAgeMs: QWord);
var
  X, Y: Integer;
begin
  FSimulated := ASimulated;
  FSignalLost := False;
  FAgeMs := AAgeMs;
  FImage.SetSize(AWidth, AHeight);
  for Y := 0 to AHeight - 1 do
    for X := 0 to AWidth - 1 do
      FImage.SetPixel(X, Y, R, G, B);
  FHasDepth := AHasDepth;
  if AHasDepth then
  begin
    SetLength(FDepth, AWidth * AHeight);
    for X := 0 to High(FDepth) do FDepth[X] := ADepthMm;
  end
  else
    SetLength(FDepth, 0);
  FHasFrame := (AWidth > 0) and (AHeight > 0);
end;

procedure TMAFakeCameraSource.SetSignalLost(ALost: Boolean);
begin
  FSignalLost := ALost;
end;

procedure TMAFakeCameraSource.SetAgeMs(AAgeMs: QWord);
begin
  FAgeMs := AAgeMs;
end;

{ TMAFileCameraSource }

constructor TMAFileCameraSource.Create(const AFilePath: string);
begin
  inherited Create;
  FFilePath := AFilePath;
  FImage := TAIVisionImage.Create(0, 0);
end;

destructor TMAFileCameraSource.Destroy;
begin
  FImage.Free;
  inherited Destroy;
end;

function TMAFileCameraSource.Open: Boolean;
begin
  FOpen := LoadVisionImageFromFile(FFilePath, FImage, FLastError);
  FHasFrame := FOpen;
  Result := FOpen;
end;

procedure TMAFileCameraSource.Close;
begin
  FOpen := False;
end;

function TMAFileCameraSource.Grab: Boolean;
begin
  if not FOpen then
    Result := Open
  else
    Result := LoadVisionImageFromFile(FFilePath, FImage, FLastError);
  FHasFrame := Result;
end;

function TMAFileCameraSource.IsOpen: Boolean;
begin
  Result := FOpen;
end;

function TMAFileCameraSource.IsSimulated: Boolean;
begin
  Result := True;
end;

function TMAFileCameraSource.State: TMACameraSourceState;
begin
  if FOpen and FHasFrame then Result := mcsSimulated
  else Result := mcsNoSignal;
end;

function TMAFileCameraSource.FrameAgeMs: QWord;
begin
  Result := FAgeMs;
end;

function TMAFileCameraSource.Width: Integer;
begin
  Result := FImage.Width;
end;

function TMAFileCameraSource.Height: Integer;
begin
  Result := FImage.Height;
end;

function TMAFileCameraSource.HasDepth: Boolean;
begin
  Result := False;
end;

function TMAFileCameraSource.LastError: string;
begin
  Result := FLastError;
end;

function TMAFileCameraSource.ReadFrame(var AImage: TAIVisionImage;
  out ADepth: TAIDepthMap): Boolean;
begin
  SetLength(ADepth, 0);
  if not FOpen or not FHasFrame then Exit(False);
  if AImage = nil then AImage := TAIVisionImage.Create(0, 0);
  AImage.Assign(FImage);
  Result := True;
end;

procedure TMAFileCameraSource.SetAgeMs(AAgeMs: QWord);
begin
  FAgeMs := AAgeMs;
end;

{ TMACameraEntry }

constructor TMACameraEntry.Create(const AName: string);
begin
  inherited Create;
  Name := AName;
  Calibration := TAITableCalibration.Create;
  EmptyImage := TAIVisionImage.Create(0, 0);
end;

destructor TMACameraEntry.Destroy;
begin
  Calibration.Free;
  EmptyImage.Free;
  inherited Destroy;
end;

{ TMAVisionStore }

constructor TMAVisionStore.Create;
begin
  inherited Create;
  FCameras := TList.Create;
  FAreas := TList.Create;
  FOverrides := TStringList.Create;
  FCatalog := TAIObjectCatalog.Create;
  FDetector := TAIObjectDetector.Create;
  FNextSlotId := 1;
end;

destructor TMAVisionStore.Destroy;
begin
  Clear;
  FCameras.Free;
  FAreas.Free;
  FOverrides.Free;
  FCatalog.Free;
  FDetector.Free;
  inherited Destroy;
end;

procedure TMAVisionStore.Clear;
var
  I: Integer;
begin
  for I := 0 to FCameras.Count - 1 do
    TMACameraEntry(FCameras[I]).Free;
  FCameras.Clear;
  for I := 0 to FAreas.Count - 1 do
    TMAAreaEntry(FAreas[I]).Free;
  FAreas.Clear;
  FOverrides.Clear;
  FCatalog.Clear;
  SetLength(FOccupied, 0);
  FNextSlotId := 1;
end;

class function TMAVisionStore.DefaultFilePath: string;
var EnvDir, BaseDir: string;
begin
  EnvDir := Trim(GetEnvironmentVariable('MULTISUITE_CONFIG_DIR'));
  if EnvDir <> '' then
    Exit(IncludeTrailingPathDelimiter(ExcludeTrailingPathDelimiter(EnvDir)) + MA_VISION_FILENAME);
  {$IFDEF WINDOWS}
  BaseDir := Trim(GetEnvironmentVariable('LOCALAPPDATA'));
  if BaseDir = '' then
    BaseDir := ExcludeTrailingPathDelimiter(GetUserDir);
  Result := IncludeTrailingPathDelimiter(BaseDir) + 'Maurinsoft' + PathDelim + 'MultiSuite' + PathDelim + MA_VISION_FILENAME;
  {$ELSE}
  BaseDir := Trim(GetEnvironmentVariable('XDG_CONFIG_HOME'));
  if BaseDir = '' then
    BaseDir := IncludeTrailingPathDelimiter(ExcludeTrailingPathDelimiter(GetUserDir)) + '.config';
  Result := IncludeTrailingPathDelimiter(BaseDir) + 'Maurinsoft' + PathDelim + 'MultiSuite' + PathDelim + MA_VISION_FILENAME;
  {$ENDIF}
end;

function TMAVisionStore.FindOverrideIndex(const AName: string): Integer;
var
  I: Integer;
begin
  for I := 0 to FOverrides.Count - 1 do
    if SameText(FOverrides[I], AName) then Exit(I);
  Result := -1;
end;

function TMAVisionStore.CameraCount: Integer;
begin
  Result := FCameras.Count;
end;

function TMAVisionStore.CameraAt(I: Integer): TMACameraEntry;
begin
  if (I >= 0) and (I < FCameras.Count) then
    Result := TMACameraEntry(FCameras[I])
  else
    Result := nil;
end;

function TMAVisionStore.FindCamera(const AName: string): TMACameraEntry;
var
  I: Integer;
begin
  for I := 0 to FCameras.Count - 1 do
    if SameText(TMACameraEntry(FCameras[I]).Name, Trim(AName)) then
      Exit(TMACameraEntry(FCameras[I]));
  Result := nil;
end;

function TMAVisionStore.AddOrUpdateCamera(const AName: string;
  AKind: TMACameraSourceKind; AIndex: Integer;
  const AFilePath: string): TMACameraEntry;
var
  N: string;
begin
  N := Trim(AName);
  Result := FindCamera(N);
  if Result = nil then
  begin
    Result := TMACameraEntry.Create(N);
    FCameras.Add(Result);
  end;
  Result.Kind := AKind;
  Result.CameraIndex := AIndex;
  Result.FilePath := AFilePath;
end;

function TMAVisionStore.DeleteCamera(const AName: string): Boolean;
var
  I: Integer;
begin
  for I := 0 to FCameras.Count - 1 do
    if SameText(TMACameraEntry(FCameras[I]).Name, Trim(AName)) then
    begin
      TMACameraEntry(FCameras[I]).Free;
      FCameras.Delete(I);
      Exit(True);
    end;
  Result := False;
end;

procedure TMAVisionStore.SetCameraOverride(const AName: string;
  ASource: TMACameraSource);
var
  Idx: Integer;
begin
  Idx := FindOverrideIndex(Trim(AName));
  if ASource = nil then
  begin
    if Idx >= 0 then FOverrides.Delete(Idx);
    Exit;
  end;
  if Idx >= 0 then
    FOverrides.Objects[Idx] := ASource
  else
    FOverrides.AddObject(Trim(AName), ASource);
end;

procedure TMAVisionStore.ClearCameraOverrides;
begin
  FOverrides.Clear;
end;

function TMAVisionStore.AcquireCameraSource(const AName: string;
  out AOwned: Boolean; out AError: string): TMACameraSource;
var
  Idx: Integer;
  Entry: TMACameraEntry;
begin
  Result := nil;
  AOwned := False;
  AError := '';
  Idx := FindOverrideIndex(Trim(AName));
  if Idx >= 0 then
    Exit(TMACameraSource(FOverrides.Objects[Idx]));

  Entry := FindCamera(AName);
  if Entry = nil then
  begin
    AError := 'Camera nao cadastrada: ' + AName;
    Exit;
  end;

  if Entry.Kind = mckFile then
  begin
    AOwned := True;
    Exit(TMAFileCameraSource.Create(Entry.FilePath));
  end;
  if Assigned(MACameraFactory) then
  begin
    Result := MACameraFactory(Entry, AError);
    AOwned := Result <> nil;
    Exit;
  end;
  AError := 'Camera "' + AName + '" exige o aplicativo MultiArm ou fonte de teste.';
end;

function TMAVisionStore.AreaCount: Integer;
begin
  Result := FAreas.Count;
end;

function TMAVisionStore.AreaAt(I: Integer): TMAAreaEntry;
begin
  if (I >= 0) and (I < FAreas.Count) then
    Result := TMAAreaEntry(FAreas[I])
  else
    Result := nil;
end;

function TMAVisionStore.FindArea(const AName: string): TMAAreaEntry;
var
  I: Integer;
begin
  for I := 0 to FAreas.Count - 1 do
    if SameText(TMAAreaEntry(FAreas[I]).Name, Trim(AName)) then
      Exit(TMAAreaEntry(FAreas[I]));
  Result := nil;
end;

function TMAVisionStore.ValidateAreaPolygon(const APolygon: TAIPolygon2D;
  out AError: string): Boolean;
var
  I: Integer;
  MinX, MaxX, MinY, MaxY: Double;
begin
  Result := False;
  AError := '';
  if Length(APolygon) < 3 then
  begin
    AError := 'Area precisa de pelo menos 3 pontos.';
    Exit;
  end;
  MinX := APolygon[0].X; MaxX := MinX;
  MinY := APolygon[0].Y; MaxY := MinY;
  for I := 0 to High(APolygon) do
  begin
    if IsNan(APolygon[I].X) or IsInfinite(APolygon[I].X) or
       IsNan(APolygon[I].Y) or IsInfinite(APolygon[I].Y) then
    begin
      AError := 'Ponto invalido na area.';
      Exit;
    end;
    if APolygon[I].X < MinX then MinX := APolygon[I].X;
    if APolygon[I].X > MaxX then MaxX := APolygon[I].X;
    if APolygon[I].Y < MinY then MinY := APolygon[I].Y;
    if APolygon[I].Y > MaxY then MaxY := APolygon[I].Y;
  end;
  if (MaxX - MinX > 2000.0) or (MaxY - MinY > 2000.0) then
  begin
    AError := 'Area muito grande (maximo 2000 mm).';
    Exit;
  end;
  if not ValidPolygon(APolygon, AError) then
    Exit;
  Result := True;
end;

function TMAVisionStore.DefineArea(const AName: string;
  const APolygon: TAIPolygon2D; out AError: string): Boolean;
var
  N: string;
  Entry: TMAAreaEntry;
begin
  Result := False;
  AError := '';
  N := Trim(AName);
  if N = '' then
  begin
    AError := 'Nome da area nao pode ser vazio.';
    Exit;
  end;
  if not ValidateAreaPolygon(APolygon, AError) then
    Exit;
  Entry := FindArea(N);
  if Entry = nil then
  begin
    Entry := TMAAreaEntry.Create;
    Entry.Name := N;
    FAreas.Add(Entry);
  end;
  Entry.Points := Copy(APolygon);
  Result := True;
end;

function TMAVisionStore.DeleteArea(const AName: string): Boolean;
var
  I: Integer;
begin
  for I := 0 to FAreas.Count - 1 do
    if SameText(TMAAreaEntry(FAreas[I]).Name, Trim(AName)) then
    begin
      TMAAreaEntry(FAreas[I]).Free;
      FAreas.Delete(I);
      Exit(True);
    end;
  Result := False;
end;

procedure TMAVisionStore.ClearRuntimeSlots(const AAreaName: string);
var
  I, N: Integer;
begin
  if Trim(AAreaName) = '' then
  begin
    SetLength(FOccupied, 0);
    SetLength(FLastSlots, 0);
    FNextSlotId := 1;
    Exit;
  end;
  N := 0;
  for I := 0 to High(FOccupied) do
    if not SameText(FOccupied[I].AreaName, Trim(AAreaName)) then
    begin
      FOccupied[N] := FOccupied[I];
      Inc(N);
    end;
  SetLength(FOccupied, N);
end;

function TMAVisionStore.FindFreeSlot(const AAreaName: string; AObjWidth,
  AObjLength, AClearance: Double; out ASlotId: Integer; out AX, AY: Double;
  out AError: string): Boolean;
var
  Area: TMAAreaEntry;
begin
  Result := False;
  ASlotId := 0;
  AX := 0;
  AY := 0;
  AError := '';
  Area := FindArea(AAreaName);
  if Area = nil then
  begin
    AError := 'Area nao definida: ' + AAreaName;
    Exit;
  end;
  Result := FindFreeSlotInPolygon(Area.Name, Area.Points, AObjWidth, AObjLength,
    AClearance, ASlotId, AX, AY, AError);
end;

function TMAVisionStore.FindFreeSlotInPolygon(const AAreaName: string;
  const APoly: TAIPolygon2D; AObjWidth, AObjLength, AClearance: Double;
  out ASlotId: Integer; out AX, AY: Double; out AError: string): Boolean;
var
  MinX, MaxX, MinY, MaxY, Step, Radius, X, Y: Double;
  I: Integer;
  Ok: Boolean;
begin
  Result := False;
  ASlotId := 0;
  AX := 0;
  AY := 0;
  AError := '';
  if not ValidateAreaPolygon(APoly, AError) then Exit;
  MinX := APoly[0].X; MaxX := MinX;
  MinY := APoly[0].Y; MaxY := MinY;
  for I := 1 to High(APoly) do
  begin
    if APoly[I].X < MinX then MinX := APoly[I].X;
    if APoly[I].X > MaxX then MaxX := APoly[I].X;
    if APoly[I].Y < MinY then MinY := APoly[I].Y;
    if APoly[I].Y > MaxY then MaxY := APoly[I].Y;
  end;
  Radius := Max(2.5, 0.5 * Sqrt(Sqr(AObjWidth) + Sqr(AObjLength)));
  if AClearance < 0 then AClearance := 0;
  Step := Max(2.0, Min(Radius * 0.5, 10.0));
  if (MaxX - MinX) / Step > 250 then Step := (MaxX - MinX) / 250;
  if (MaxY - MinY) / Step > 250 then Step := Max(Step, (MaxY - MinY) / 250);
  Y := MinY + Radius;
  while Y <= MaxY - Radius + 0.001 do
  begin
    X := MinX + Radius;
    while X <= MaxX - Radius + 0.001 do
    begin
      if PointInPolygon2D(X, Y, APoly) and
         (MinDistToPolygonEdges(X, Y, APoly) >= Radius) then
      begin
        Ok := True;
        for I := 0 to High(FOccupied) do
          if Hypot(X - FOccupied[I].X, Y - FOccupied[I].Y) <
             Radius + FOccupied[I].Radius + AClearance then
          begin
            Ok := False;
            Break;
          end;
        if Ok then
        begin
          ASlotId := FNextSlotId;
          Inc(FNextSlotId);
          AX := X;
          AY := Y;
          I := Length(FLastSlots);
          SetLength(FLastSlots, I + 1);
          FLastSlots[I].Id := ASlotId;
          FLastSlots[I].AreaName := Trim(AAreaName);
          FLastSlots[I].X := X;
          FLastSlots[I].Y := Y;
          FLastSlots[I].Radius := Radius;
          Exit(True);
        end;
      end;
      X := X + Step;
    end;
    Y := Y + Step;
  end;
  AError := 'Sem lugar livre na area: ' + AAreaName;
end;

procedure TMAVisionStore.OccupySlot(const AAreaName: string; ASlotId: Integer;
  AX, AY, ARadius: Double);
var
  I, N: Integer;
  UseR: Double;
begin
  UseR := ARadius;
  if UseR <= 0 then
    for I := High(FLastSlots) downto 0 do
      if FLastSlots[I].Id = ASlotId then
      begin
        UseR := FLastSlots[I].Radius;
        Break;
      end;
  if UseR <= 0 then
    raise Exception.Create('Lugar desconhecido ou expirado para ocupar');
  N := Length(FOccupied);
  SetLength(FOccupied, N + 1);
  FOccupied[N].Id := ASlotId;
  FOccupied[N].AreaName := Trim(AAreaName);
  FOccupied[N].X := AX;
  FOccupied[N].Y := AY;
  FOccupied[N].Radius := Max(UseR, 2.5);
end;

procedure TMAVisionStore.ListNames(ACameras, AAreas, AObjects: TStrings);
var
  I: Integer;
begin
  if ACameras <> nil then
  begin
    ACameras.Clear;
    for I := 0 to FCameras.Count - 1 do
      ACameras.Add(TMACameraEntry(FCameras[I]).Name);
  end;
  if AAreas <> nil then
  begin
    AAreas.Clear;
    for I := 0 to FAreas.Count - 1 do
      AAreas.Add(TMAAreaEntry(FAreas[I]).Name);
  end;
  if AObjects <> nil then
  begin
    AObjects.Clear;
    for I := 0 to FCatalog.Count - 1 do
      AObjects.Add(FCatalog.Items[I].Name);
  end;
end;

function SanitizeCamFileKey(const AName: string): string;
var
  I: Integer;
  H: Cardinal;
  C: Char;
begin
  Result := '';
  H := 2166136261;
  for I := 1 to Length(AName) do
  begin
    C := AName[I];
    {$PUSH}{$Q-}{$R-}
    H := (H xor Ord(C)) * 16777619;
    {$POP}
    if C in ['A'..'Z', 'a'..'z', '0'..'9', '-', '_'] then
      Result := Result + C
    else
      Result := Result + '_';
  end;
  if Result = '' then Result := 'cam';
  Result := Result + '_' + IntToHex(H, 8);
end;

function SaveDepthMapToFile(const ADepth: TAIDepthMap; W, H: Integer; const AFileName: string): Boolean;
var
  TmpPath: string;
  FS: TFileStream;
  W32, H32: LongInt;
begin
  Result := False;
  if (W <= 0) or (H <= 0) or (Length(ADepth) <> W * H) then Exit;
  TmpPath := AFileName + '.tmp';
  try
    FS := TFileStream.Create(TmpPath, fmCreate);
    try
      W32 := W;
      H32 := H;
      FS.WriteBuffer(W32, SizeOf(W32));
      FS.WriteBuffer(H32, SizeOf(H32));
      FS.WriteBuffer(ADepth[0], W * H * SizeOf(Word));
    finally
      FS.Free;
    end;
    if FileExists(AFileName) then DeleteFile(AFileName);
    Result := RenameFile(TmpPath, AFileName);
  except
    if FileExists(TmpPath) then DeleteFile(TmpPath);
    Result := False;
  end;
end;

function LoadDepthMapFromFile(const AFileName: string; W, H: Integer; out ADepth: TAIDepthMap): Boolean;
var
  FS: TFileStream;
  W32, H32: LongInt;
begin
  Result := False;
  SetLength(ADepth, 0);
  if (W <= 0) or (H <= 0) or (not FileExists(AFileName)) then Exit;
  try
    FS := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
    try
      if FS.Size < SizeOf(W32) + SizeOf(H32) + Int64(W) * H * SizeOf(Word) then Exit;
      FS.ReadBuffer(W32, SizeOf(W32));
      FS.ReadBuffer(H32, SizeOf(H32));
      if (W32 <> W) or (H32 <> H) then Exit;
      SetLength(ADepth, W * H);
      FS.ReadBuffer(ADepth[0], W * H * SizeOf(Word));
      Result := True;
    finally
      FS.Free;
    end;
  except
    SetLength(ADepth, 0);
    Result := False;
  end;
end;

function TMAVisionStore.SaveToFile(const AFileName: string): Boolean;
var
  Path, TmpPath, BaseDir, Key, EmptyPath, EmptyTmp, DepthPath: string;
  Root, CamObj, AreaObj, PtObj: TJSONObject;
  CamsArr, AreasArr, PtsArr: TJSONArray;
  CalData, CatData: TJSONData;
  Cam: TMACameraEntry;
  Area: TMAAreaEntry;
  I, J: Integer;
  SL: TStringList;
begin
  Result := False;
  Path := Trim(AFileName);
  if Path = '' then Path := DefaultFilePath;
  BaseDir := ExtractFileDir(Path);
  ForceDirectories(BaseDir);

  Root := TJSONObject.Create;
  try
    Root.Add('format', MA_VISION_FORMAT);
    Root.Add('version', MA_VISION_VERSION);

    CamsArr := TJSONArray.Create;
    for I := 0 to FCameras.Count - 1 do
    begin
      Cam := TMACameraEntry(FCameras[I]);
      CamObj := TJSONObject.Create;
      CamObj.Add('name', Cam.Name);
      CamObj.Add('kind', CameraKindToStr(Cam.Kind));
      CamObj.Add('index', Cam.CameraIndex);
      CamObj.Add('file', Cam.FilePath);
      CamObj.Add('has_lens', Cam.HasLensPos);
      CamObj.Add('cam_x', Cam.CamX);
      CamObj.Add('cam_y', Cam.CamY);
      CamObj.Add('cam_z', Cam.CamZ);
      CalData := GetJSON(Cam.Calibration.ToJSON);
      CamObj.Add('calibration', CalData);
      if Cam.HasEmptyTable and (Cam.EmptyImage.Width > 0) then
      begin
        Key := SanitizeCamFileKey(Cam.Name);
        EmptyPath := IncludeTrailingPathDelimiter(BaseDir) + 'mesa_' + Key + '.png';
        EmptyTmp := EmptyPath + '.tmp.png';
        if SaveVisionImageToFile(Cam.EmptyImage, EmptyTmp) then
        begin
          if FileExists(EmptyPath) then DeleteFile(EmptyPath);
          if RenameFile(EmptyTmp, EmptyPath) then
            CamObj.Add('empty_image', EmptyPath);
        end;
        if Length(Cam.EmptyDepth) = Cam.EmptyImage.Width * Cam.EmptyImage.Height then
        begin
          DepthPath := IncludeTrailingPathDelimiter(BaseDir) + 'mesa_' + Key + '.depth';
          if SaveDepthMapToFile(Cam.EmptyDepth, Cam.EmptyImage.Width, Cam.EmptyImage.Height, DepthPath) then
            CamObj.Add('empty_depth', DepthPath);
        end;
      end;
      CamsArr.Add(CamObj);
    end;
    Root.Add('cameras', CamsArr);

    AreasArr := TJSONArray.Create;
    for I := 0 to FAreas.Count - 1 do
    begin
      Area := TMAAreaEntry(FAreas[I]);
      AreaObj := TJSONObject.Create;
      AreaObj.Add('name', Area.Name);
      PtsArr := TJSONArray.Create;
      for J := 0 to High(Area.Points) do
      begin
        PtObj := TJSONObject.Create;
        PtObj.Add('x', Area.Points[J].X);
        PtObj.Add('y', Area.Points[J].Y);
        PtsArr.Add(PtObj);
      end;
      AreaObj.Add('points', PtsArr);
      AreasArr.Add(AreaObj);
    end;
    Root.Add('areas', AreasArr);

    CatData := GetJSON(FCatalog.ToJSON);
    Root.Add('objects', CatData);

    TmpPath := Path + '.tmp';
    SL := TStringList.Create;
    try
      SL.Text := Root.FormatJSON;
      SL.SaveToFile(TmpPath);
      if FileExists(Path) then DeleteFile(Path);
      Result := RenameFile(TmpPath, Path);
    finally
      if FileExists(TmpPath) then DeleteFile(TmpPath);
      SL.Free;
    end;
  finally
    Root.Free;
  end;
end;

function TMAVisionStore.LoadFromFile(out AError: string): Boolean;
begin
  Result := LoadFromFile(DefaultFilePath, AError);
end;

function TMAVisionStore.LoadFromFile(const AFileName: string;
  out AError: string): Boolean;
var
  Path, Raw, Err, EmptyPath, DepthPath: string;
  SL: TStringList;
  Data, CalNode, ObjNode, Node: TJSONData;
  Root, CamObj, AreaObj, PtObj: TJSONObject;
  CamsArr, AreasArr, PtsArr: TJSONArray;
  Cam: TMACameraEntry;
  Poly: TAIPolygon2D;
  Tmp: TMAVisionStore;
  I, J: Integer;

  function JsonStr(O: TJSONObject; const K, Def: string): string;
  var D: TJSONData;
  begin
    D := O.Find(K);
    if (D <> nil) and (D.JSONType = jtString) then Result := D.AsString else Result := Def;
  end;

  function JsonInt(O: TJSONObject; const K: string; Def: Integer): Integer;
  var D: TJSONData;
  begin
    D := O.Find(K);
    if (D <> nil) and (D.JSONType = jtNumber) then Result := D.AsInteger else Result := Def;
  end;

  function JsonBool(O: TJSONObject; const K: string; Def: Boolean): Boolean;
  var D: TJSONData;
  begin
    D := O.Find(K);
    if (D <> nil) and (D.JSONType = jtBoolean) then Result := D.AsBoolean else Result := Def;
  end;

  function JsonNum(O: TJSONObject; const K: string; Def: Double): Double;
  var D: TJSONData;
  begin
    D := O.Find(K);
    if (D <> nil) and (D.JSONType = jtNumber) then Result := D.AsFloat else Result := Def;
  end;

begin
  Result := False;
  AError := '';
  Path := Trim(AFileName);
  if Path = '' then Path := DefaultFilePath;
  if not FileExists(Path) then
  begin
    AError := 'Arquivo de visao nao encontrado: ' + Path;
    Exit;
  end;
  SL := TStringList.Create;
  try
    SL.LoadFromFile(Path);
    Raw := SL.Text;
  finally
    SL.Free;
  end;

  Data := nil;
  Tmp := TMAVisionStore.Create;
  try
    try
      Data := GetJSON(Raw);
    except
      on E: Exception do
      begin
        AError := 'JSON de visao invalido: ' + E.Message;
        Exit;
      end;
    end;
    if (Data = nil) or (Data.JSONType <> jtObject) then
    begin
      AError := 'Arquivo de visao deve ser um objeto JSON.';
      Exit;
    end;
    Root := TJSONObject(Data);
    if JsonStr(Root, 'format', '') <> MA_VISION_FORMAT then
    begin
      AError := 'Formato de visao invalido.';
      Exit;
    end;

    Node := Root.Find('cameras');
    if Node <> nil then
    begin
      if Node.JSONType <> jtArray then begin AError := 'Campo cameras invalido.'; Exit; end;
      CamsArr := TJSONArray(Node);
      for I := 0 to CamsArr.Count - 1 do
      begin
        { item estragado recusa o arquivo: pular em silencio perderia o item na proxima gravacao }
        if (CamsArr.Items[I] = nil) or (CamsArr.Items[I].JSONType <> jtObject) or
           (Trim(JsonStr(TJSONObject(CamsArr.Items[I]), 'name', '')) = '') then
        begin
          AError := Format('Camera %d do cadastro esta invalida.', [I + 1]);
          Exit;
        end;
        CamObj := TJSONObject(CamsArr.Items[I]);
        Cam := Tmp.AddOrUpdateCamera(
          JsonStr(CamObj, 'name', ''),
          StrToCameraKind(JsonStr(CamObj, 'kind', '')),
          JsonInt(CamObj, 'index', 0),
          JsonStr(CamObj, 'file', ''));
        Cam.HasLensPos := JsonBool(CamObj, 'has_lens', False);
        Cam.CamX := JsonNum(CamObj, 'cam_x', 0.0);
        Cam.CamY := JsonNum(CamObj, 'cam_y', 0.0);
        Cam.CamZ := JsonNum(CamObj, 'cam_z', 0.0);
        CalNode := CamObj.Find('calibration');
        if (CalNode <> nil) and (CalNode.JSONType = jtObject) then
          Cam.Calibration.LoadFromJSON(CalNode.AsJSON, Err);
        EmptyPath := JsonStr(CamObj, 'empty_image', '');
        if (EmptyPath <> '') and FileExists(EmptyPath) then
        begin
          Cam.HasEmptyTable := LoadVisionImageFromFile(EmptyPath, Cam.EmptyImage, Err);
          DepthPath := JsonStr(CamObj, 'empty_depth', '');
          if Cam.HasEmptyTable and (DepthPath <> '') and FileExists(DepthPath) then
            LoadDepthMapFromFile(DepthPath, Cam.EmptyImage.Width, Cam.EmptyImage.Height, Cam.EmptyDepth);
        end;
      end;
    end;

    Node := Root.Find('areas');
    if Node <> nil then
    begin
      if Node.JSONType <> jtArray then begin AError := 'Campo areas invalido.'; Exit; end;
      AreasArr := TJSONArray(Node);
      for I := 0 to AreasArr.Count - 1 do
      begin
        if (AreasArr.Items[I] = nil) or (AreasArr.Items[I].JSONType <> jtObject) then
        begin
          AError := Format('Area %d do cadastro esta invalida.', [I + 1]);
          Exit;
        end;
        AreaObj := TJSONObject(AreasArr.Items[I]);
        Node := AreaObj.Find('points');
        if (Node <> nil) and (Node.JSONType = jtArray) then
        begin
          PtsArr := TJSONArray(Node);
          SetLength(Poly, PtsArr.Count);
          for J := 0 to PtsArr.Count - 1 do
          begin
            if (PtsArr.Items[J] = nil) or (PtsArr.Items[J].JSONType <> jtObject) then
            begin
              AError := Format('Area %d do cadastro tem ponto invalido.', [I + 1]);
              Exit;
            end;
            PtObj := TJSONObject(PtsArr.Items[J]);
            Poly[J].X := JsonNum(PtObj, 'x', 0.0);
            Poly[J].Y := JsonNum(PtObj, 'y', 0.0);
          end;
          if not Tmp.DefineArea(JsonStr(AreaObj, 'name', ''), Poly, Err) then
          begin
            AError := Format('Area %d do cadastro: %s', [I + 1, Err]);
            Exit;
          end;
        end;
      end;
    end;

    ObjNode := Root.Find('objects');
    if (ObjNode <> nil) and (ObjNode.JSONType = jtObject) then
      Tmp.FCatalog.LoadFromJSON(ObjNode.AsJSON, Err);

    Clear;
    for I := 0 to Tmp.FCameras.Count - 1 do FCameras.Add(Tmp.FCameras[I]);
    Tmp.FCameras.Clear;
    for I := 0 to Tmp.FAreas.Count - 1 do FAreas.Add(Tmp.FAreas[I]);
    Tmp.FAreas.Clear;
    FCatalog.LoadFromJSON(Tmp.FCatalog.ToJSON, Err);
    Result := True;
  finally
    Tmp.Free;
    Data.Free;
  end;
end;

end.
