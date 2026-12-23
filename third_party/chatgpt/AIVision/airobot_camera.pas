unit airobot_camera;

{ Fonte unica de imagem para visao robotica (C2 / V01):
  - Webcam por indice (via TAICaptureSource)
  - Kinect v1 cor e profundidade via Kinect10.dll (via AIKinect)
  - Arquivo de imagem e fonte falsa (para testes)

  Regras de seguranca:
  - Quadro velho (> StaleThresholdMs, padrao 1000 ms) conta como sem sinal.
  - Kinect: cor e profundidade acompanham o FrameNumber proprio de cada fluxo;
    quadro repetido nao renova a hora e profundidade velha nao acompanha cor nova.
  - Webcam: quadro com pixels identicos ao anterior nao renova a hora.
  - Modo simulado (arquivo, fake ou Kinect sem DLL/sensor) aparece como
    rcsSimulated (IsSimulated=True) e nunca autoriza movimento fisico. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Graphics,
  aicapturesource, aikinect_types, aikinectsensor, aikinectcolor, aikinectdepth;

type
  TAIRobotCameraKind = (
    rckWebcam,
    rckKinectV1,
    rckFile,
    rckFake
  );

  TAIRobotCameraState = (
    rcsLive,
    rcsNoSignal,
    rcsSimulated
  );

  TAIRobotCameraSource = class;

  TAIRobotNowMsFunc = function: QWord;
  TAIRobotWebcamOpenHook = function(ACam: TAIRobotCameraSource; out AError: string): Boolean;
  TAIRobotWebcamGrabHook = function(ACam: TAIRobotCameraSource; out ABmp: Graphics.TBitmap): Boolean;
  TAIRobotKinectOpenHook = function(ACam: TAIRobotCameraSource; out AIsSimulated: Boolean; out AError: string): Boolean;
  TAIRobotKinectGrabHook = function(ACam: TAIRobotCameraSource;
    out AColorInfo, ADepthInfo: TAIKinectFrameInfo;
    ABmp: Graphics.TBitmap; var ADepthMap: array of Word): Boolean;

  TAIRobotCameraSource = class
  private
    FId: string;
    FKind: TAIRobotCameraKind;
    FCameraIndex: Integer;
    FFilePath: string;
    FOpen: Boolean;
    FIsSimulated: Boolean;
    FBaseState: TAIRobotCameraState;
    FWidth: Integer;
    FHeight: Integer;
    FFrameNumber: Int64;
    FFrameTimestampMs: QWord;
    FStaleThresholdMs: QWord;
    FLastError: string;
    FHasColor: Boolean;
    FHasDepth: Boolean;
    FColorBitmap: Graphics.TBitmap;
    FPrevWebcamBitmap: Graphics.TBitmap;
    FHasPrevWebcam: Boolean;
    FDepthMap: array of Word;
    FDepthWidth: Integer;
    FDepthHeight: Integer;
    FColorFrameSeq: DWord;
    FDepthFrameSeq: DWord;
    FDepthTimestampMs: QWord;
    FNowMsFunc: TAIRobotNowMsFunc;

    { ganchos substituiveis para testes sem hardware }
    FOnWebcamOpen: TAIRobotWebcamOpenHook;
    FOnWebcamGrab: TAIRobotWebcamGrabHook;
    FOnKinectOpen: TAIRobotKinectOpenHook;
    FOnKinectGrab: TAIRobotKinectGrabHook;

    { backends reutilizados sem alterar seu comportamento }
    FCapture: TAICaptureSource;
    FKinectSensor: TAIKinectSensor;
    FKinectColor: TAIKinectColorStream;
    FKinectDepth: TAIKinectDepthStream;

    FFakeSignalLost: Boolean;

    function CurrentNowMs: QWord;
    function GetState: TAIRobotCameraState;
    function GetHasDepth: Boolean;
    function GetFrameAgeMs: QWord;
    procedure ClearFrameData;
  public
    constructor Create(const AId: string; AKind: TAIRobotCameraKind);
    destructor Destroy; override;

    class function CreateWebcam(const AId: string; AIndex: Integer): TAIRobotCameraSource;
    class function CreateKinectV1(const AId: string; AIndex: Integer = 0): TAIRobotCameraSource;
    class function CreateFromFile(const AId, AFilePath: string): TAIRobotCameraSource;
    class function CreateFake(const AId: string; ASimulated: Boolean = True): TAIRobotCameraSource;

    function Open: Boolean;
    procedure Close;
    function Grab: Boolean;

    { metodos auxiliares para testes com fonte falsa }
    procedure PushFakeFrame(AWidth, AHeight: Integer; ASimulated: Boolean; AHasDepth: Boolean = False; ADepthMm: Word = 500);
    procedure SetFakeSignalLost(ALost: Boolean);

    function DepthAt(AX, AY: Integer): Word;
    { Kinect: mm em cada ponto da foto colorida (0 = sem leitura) }
    function CopyDepthOnColor(out AMap: array of Word): Boolean;
    { modelo do Kinect ligado, dito pelo aparelho }
    function SensorName: string;
    function CanMovePhysicalEquipment: Boolean;

    property Id: string read FId;
    property Kind: TAIRobotCameraKind read FKind;
    property CameraIndex: Integer read FCameraIndex write FCameraIndex;
    property FilePath: string read FFilePath write FFilePath;
    property IsOpen: Boolean read FOpen;
    property IsSimulated: Boolean read FIsSimulated;
    property State: TAIRobotCameraState read GetState;
    property Width: Integer read FWidth;
    property Height: Integer read FHeight;
    property FrameNumber: Int64 read FFrameNumber;
    property FrameTimestampMs: QWord read FFrameTimestampMs;
    property FrameAgeMs: QWord read GetFrameAgeMs;
    property DepthFrameNumber: DWord read FDepthFrameSeq;
    property DepthTimestampMs: QWord read FDepthTimestampMs;
    property StaleThresholdMs: QWord read FStaleThresholdMs write FStaleThresholdMs;
    property HasColor: Boolean read FHasColor;
    property HasDepth: Boolean read GetHasDepth;
    property ColorBitmap: Graphics.TBitmap read FColorBitmap;
    property DepthWidth: Integer read FDepthWidth;
    property DepthHeight: Integer read FDepthHeight;
    property LastError: string read FLastError;
    property NowMsFunc: TAIRobotNowMsFunc read FNowMsFunc write FNowMsFunc;
    property OnWebcamOpen: TAIRobotWebcamOpenHook read FOnWebcamOpen write FOnWebcamOpen;
    property OnWebcamGrab: TAIRobotWebcamGrabHook read FOnWebcamGrab write FOnWebcamGrab;
    property OnKinectOpen: TAIRobotKinectOpenHook read FOnKinectOpen write FOnKinectOpen;
    property OnKinectGrab: TAIRobotKinectGrabHook read FOnKinectGrab write FOnKinectGrab;
  end;

function CameraStateToStr(AState: TAIRobotCameraState): string;

implementation

function CameraStateToStr(AState: TAIRobotCameraState): string;
begin
  case AState of
    rcsLive: Result := 'ao_vivo';
    rcsNoSignal: Result := 'sem_sinal';
    rcsSimulated: Result := 'simulada';
  end;
end;

function BitmapsEqualPixels(A, B: Graphics.TBitmap): Boolean;
var
  X, Y: Integer;
begin
  if (A = nil) or (B = nil) then Exit(False);
  if (A.Width <> B.Width) or (A.Height <> B.Height) then Exit(False);
  if (A.Width <= 0) or (A.Height <= 0) then Exit(False);
  for Y := 0 to A.Height - 1 do
    for X := 0 to A.Width - 1 do
      if A.Canvas.Pixels[X, Y] <> B.Canvas.Pixels[X, Y] then
        Exit(False);
  Result := True;
end;

constructor TAIRobotCameraSource.Create(const AId: string; AKind: TAIRobotCameraKind);
begin
  inherited Create;
  FId := AId;
  FKind := AKind;
  FCameraIndex := 0;
  FFilePath := '';
  FOpen := False;
  FIsSimulated := (AKind in [rckFile, rckFake]);
  FBaseState := rcsNoSignal;
  FStaleThresholdMs := 1000;
  FColorBitmap := Graphics.TBitmap.Create;
  FPrevWebcamBitmap := Graphics.TBitmap.Create;
end;

destructor TAIRobotCameraSource.Destroy;
begin
  Close;
  FPrevWebcamBitmap.Free;
  FColorBitmap.Free;
  inherited Destroy;
end;

class function TAIRobotCameraSource.CreateWebcam(const AId: string; AIndex: Integer): TAIRobotCameraSource;
begin
  Result := TAIRobotCameraSource.Create(AId, rckWebcam);
  Result.CameraIndex := AIndex;
end;

class function TAIRobotCameraSource.CreateKinectV1(const AId: string; AIndex: Integer): TAIRobotCameraSource;
begin
  Result := TAIRobotCameraSource.Create(AId, rckKinectV1);
  Result.CameraIndex := AIndex;
end;

class function TAIRobotCameraSource.CreateFromFile(const AId, AFilePath: string): TAIRobotCameraSource;
begin
  Result := TAIRobotCameraSource.Create(AId, rckFile);
  Result.FilePath := AFilePath;
end;

class function TAIRobotCameraSource.CreateFake(const AId: string; ASimulated: Boolean): TAIRobotCameraSource;
begin
  Result := TAIRobotCameraSource.Create(AId, rckFake);
  Result.FIsSimulated := ASimulated;
end;

function TAIRobotCameraSource.CurrentNowMs: QWord;
begin
  if Assigned(FNowMsFunc) then
    Result := FNowMsFunc()
  else
    Result := GetTickCount64;
end;

procedure TAIRobotCameraSource.ClearFrameData;
begin
  FWidth := 0;
  FHeight := 0;
  FHasColor := False;
  FHasDepth := False;
  FHasPrevWebcam := False;
  FDepthWidth := 0;
  FDepthHeight := 0;
  FColorFrameSeq := 0;
  FDepthFrameSeq := 0;
  FDepthTimestampMs := 0;
  SetLength(FDepthMap, 0);
end;

function TAIRobotCameraSource.GetFrameAgeMs: QWord;
var NowMs: QWord;
begin
  if (FFrameNumber <= 0) or (FFrameTimestampMs = 0) then Exit(High(QWord));
  NowMs := CurrentNowMs;
  if NowMs < FFrameTimestampMs then Exit(0);
  Result := NowMs - FFrameTimestampMs;
end;

function TAIRobotCameraSource.GetState: TAIRobotCameraState;
begin
  if not FOpen then Exit(rcsNoSignal);
  if FBaseState = rcsNoSignal then Exit(rcsNoSignal);
  if FFrameNumber <= 0 then Exit(rcsNoSignal);
  if GetFrameAgeMs > FStaleThresholdMs then Exit(rcsNoSignal);
  if FIsSimulated then Exit(rcsSimulated);
  Result := FBaseState;
end;

function TAIRobotCameraSource.GetHasDepth: Boolean;
var NowMs: QWord;
begin
  if (not FOpen) or (not FHasDepth) or (FDepthFrameSeq = 0) or (FDepthTimestampMs = 0) then
    Exit(False);
  NowMs := CurrentNowMs;
  if (NowMs >= FDepthTimestampMs) and (NowMs - FDepthTimestampMs > FStaleThresholdMs) then
    Exit(False);
  Result := True;
end;

function TAIRobotCameraSource.Open: Boolean;
var BackendNameLower, Err: string; Sim: Boolean;
begin
  Close;
  FLastError := '';
  FFrameNumber := 0;
  FFrameTimestampMs := 0;
  ClearFrameData;

  case FKind of
    rckWebcam:
      begin
        FIsSimulated := False;
        if Assigned(FOnWebcamOpen) then
        begin
          if not FOnWebcamOpen(Self, Err) then
          begin
            FLastError := Err;
            FBaseState := rcsNoSignal;
            Exit(False);
          end;
        end
        else
        begin
          FCapture := TAICaptureSource.Create(nil);
          FCapture.SourceKind := cskCameraLocal;
          FCapture.CameraIndex := FCameraIndex;
          FCapture.PreviewEnabled := False;
          FCapture.AutoStart := False;
          if not FCapture.StartCapture then
          begin
            FLastError := 'Falha ao abrir webcam #' + IntToStr(FCameraIndex);
            FBaseState := rcsNoSignal;
            Exit(False);
          end;
        end;
        FOpen := True;
        FBaseState := rcsLive;
        Result := True;
      end;

    rckKinectV1:
      begin
        if Assigned(FOnKinectOpen) then
        begin
          Sim := False;
          Err := '';
          if not FOnKinectOpen(Self, Sim, Err) then
          begin
            FIsSimulated := Sim;
            FBaseState := rcsNoSignal;
            FLastError := Err;
            Exit(False);
          end;
          FIsSimulated := Sim;
        end
        else
        begin
          FKinectSensor := TAIKinectSensor.Create(nil);
          FKinectSensor.DeviceIndex := FCameraIndex;
          FKinectSensor.KinectModel := kmXbox360;
          FKinectSensor.Backend := kbKinectSDK10;
          if not FKinectSensor.Open then
          begin
            { Sem DLL ou sem sensor: nunca marcar como ao vivo; sinalizar simulada/sem sinal }
            FIsSimulated := True;
            FBaseState := rcsNoSignal;
            FLastError := 'Kinect10.dll ou sensor Kinect v1 indisponivel (modo simulado/sem sinal).';
            Exit(False);
          end;
          BackendNameLower := LowerCase(FKinectSensor.BackendName);
          FIsSimulated := (Pos('sim', BackendNameLower) > 0) or (Pos('stub', BackendNameLower) > 0);
          FKinectColor := TAIKinectColorStream.Create(nil);
          FKinectColor.Sensor := FKinectSensor;
          FKinectColor.StartStream;
          FKinectDepth := TAIKinectDepthStream.Create(nil);
          FKinectDepth.Sensor := FKinectSensor;
          FKinectDepth.DepthFormat := kdRawMM;
          FKinectDepth.StartStream;
          { o robo trabalha perto: liga onde existe; o Kinect 360 recusa e segue no modo normal }
          FKinectSensor.BackendObject.SetNearMode(True);
        end;
        FOpen := True;
        if FIsSimulated then FBaseState := rcsSimulated
        else FBaseState := rcsLive;
        Result := True;
      end;

    rckFile:
      begin
        FIsSimulated := True;
        if (FFilePath = '') or (not FileExists(FFilePath)) then
        begin
          FLastError := 'Arquivo de imagem nao encontrado: ' + FFilePath;
          FBaseState := rcsNoSignal;
          Exit(False);
        end;
        FCapture := TAICaptureSource.Create(nil);
        FCapture.SourceKind := cskFile;
        FCapture.InputFile := FFilePath;
        FCapture.PreviewEnabled := False;
        FCapture.AutoStart := False;
        if not FCapture.StartCapture then
        begin
          FLastError := 'Falha ao abrir arquivo de imagem: ' + FFilePath;
          FBaseState := rcsNoSignal;
          Exit(False);
        end;
        FOpen := True;
        FBaseState := rcsSimulated;
        Result := Grab;
      end;

    rckFake:
      begin
        FOpen := True;
        FFakeSignalLost := False;
        if FIsSimulated then FBaseState := rcsSimulated
        else FBaseState := rcsLive;
        Result := True;
      end;
  end;
end;

procedure TAIRobotCameraSource.Close;
begin
  FOpen := False;
  FBaseState := rcsNoSignal;
  if FKinectDepth <> nil then
  begin
    FKinectDepth.StopStream;
    FreeAndNil(FKinectDepth);
  end;
  if FKinectColor <> nil then
  begin
    FKinectColor.StopStream;
    FreeAndNil(FKinectColor);
  end;
  if FKinectSensor <> nil then
  begin
    FKinectSensor.Close;
    FreeAndNil(FKinectSensor);
  end;
  if FCapture <> nil then
  begin
    FCapture.StopCapture;
    FreeAndNil(FCapture);
  end;
end;

function TAIRobotCameraSource.Grab: Boolean;
var
  Bmp: Graphics.TBitmap;
  GotColor, GotDepth, SamePixels, AnyUpdate: Boolean;
  ColorInfo, DepthInfo: TAIKinectFrameInfo;
  NewDepth: array of Word;
begin
  Result := False;
  if not FOpen then
  begin
    FLastError := 'Camera fechada.';
    FBaseState := rcsNoSignal;
    Exit;
  end;

  case FKind of
    rckWebcam:
      begin
        Bmp := nil;
        if Assigned(FOnWebcamGrab) then
          GotColor := FOnWebcamGrab(Self, Bmp)
        else
          GotColor := (FCapture <> nil) and FCapture.CaptureToBitmap(Bmp);

        if GotColor and (Bmp <> nil) then
        try
          SamePixels := FHasPrevWebcam and BitmapsEqualPixels(Bmp, FPrevWebcamBitmap);
          if SamePixels then
          begin
            { quadro congelado/repetido na webcam: nao renova numero nem hora }
            Result := False;
            Exit;
          end;
          FColorBitmap.Assign(Bmp);
          FPrevWebcamBitmap.Assign(Bmp);
          FHasPrevWebcam := True;
          FWidth := FColorBitmap.Width;
          FHeight := FColorBitmap.Height;
          FHasColor := (FWidth > 0) and (FHeight > 0);
          FHasDepth := False;
          if FHasColor then
          begin
            Inc(FFrameNumber);
            FFrameTimestampMs := CurrentNowMs;
            FBaseState := rcsLive;
          end;
          Result := FHasColor;
        finally
          Bmp.Free;
        end
        else
        begin
          if Bmp <> nil then Bmp.Free;
          FBaseState := rcsNoSignal;
          FLastError := 'Sem sinal ao capturar quadro da webcam.';
        end;
      end;

    rckFile:
      begin
        Bmp := nil;
        if (FCapture <> nil) and FCapture.CaptureToBitmap(Bmp) and (Bmp <> nil) then
        try
          FColorBitmap.Assign(Bmp);
          FWidth := FColorBitmap.Width;
          FHeight := FColorBitmap.Height;
          FHasColor := (FWidth > 0) and (FHeight > 0);
          FHasDepth := False;
          Inc(FFrameNumber);
          FFrameTimestampMs := CurrentNowMs;
          FBaseState := rcsSimulated;
          Result := FHasColor;
        finally
          Bmp.Free;
        end
        else
        begin
          FBaseState := rcsNoSignal;
          FLastError := 'Sem sinal ao capturar quadro do arquivo.';
        end;
      end;

    rckKinectV1:
      begin
        FillChar(ColorInfo, SizeOf(ColorInfo), 0);
        FillChar(DepthInfo, SizeOf(DepthInfo), 0);
        AnyUpdate := False;

        if Assigned(FOnKinectGrab) then
        begin
          SetLength(NewDepth, 640 * 480);
          Bmp := Graphics.TBitmap.Create;
          try
            if FOnKinectGrab(Self, ColorInfo, DepthInfo, Bmp, NewDepth) then
            begin
              if (ColorInfo.FrameNumber <> 0) and (ColorInfo.FrameNumber <> FColorFrameSeq) and
                 (Bmp.Width > 0) and (Bmp.Height > 0) then
              begin
                FColorBitmap.Assign(Bmp);
                FColorFrameSeq := ColorInfo.FrameNumber;
                FWidth := FColorBitmap.Width;
                FHeight := FColorBitmap.Height;
                FHasColor := True;
                Inc(FFrameNumber);
                FFrameTimestampMs := CurrentNowMs;
                AnyUpdate := True;
              end;
              if (DepthInfo.FrameNumber <> 0) and (DepthInfo.FrameNumber <> FDepthFrameSeq) and
                 (Length(NewDepth) > 0) then
              begin
                FDepthMap := Copy(NewDepth);
                FDepthFrameSeq := DepthInfo.FrameNumber;
                if DepthInfo.Width > 0 then FDepthWidth := DepthInfo.Width else FDepthWidth := 640;
                if DepthInfo.Height > 0 then FDepthHeight := DepthInfo.Height else FDepthHeight := 480;
                FHasDepth := True;
                FDepthTimestampMs := CurrentNowMs;
                if not FHasColor then
                begin
                  FWidth := FDepthWidth;
                  FHeight := FDepthHeight;
                  Inc(FFrameNumber);
                  FFrameTimestampMs := FDepthTimestampMs;
                end;
                AnyUpdate := True;
              end;
            end;
          finally
            Bmp.Free;
          end;
        end
        else
        begin
          GotColor := (FKinectColor <> nil) and FKinectColor.GetLastFrameInfo(ColorInfo) and
            (ColorInfo.FrameNumber <> 0) and (ColorInfo.FrameNumber <> FColorFrameSeq);
          if GotColor and FKinectColor.CopyLastFrame(FColorBitmap) and
             (FColorBitmap.Width > 0) and (FColorBitmap.Height > 0) then
          begin
            FColorFrameSeq := ColorInfo.FrameNumber;
            FWidth := FColorBitmap.Width;
            FHeight := FColorBitmap.Height;
            FHasColor := True;
            Inc(FFrameNumber);
            FFrameTimestampMs := CurrentNowMs;
            AnyUpdate := True;
          end;

          GotDepth := (FKinectDepth <> nil) and FKinectDepth.GetLastFrameInfo(DepthInfo) and
            (DepthInfo.FrameNumber <> 0) and (DepthInfo.FrameNumber <> FDepthFrameSeq);
          if GotDepth then
          begin
            SetLength(NewDepth, 640 * 480);
            if FKinectDepth.GetDepthMap(NewDepth) then
            begin
              FDepthMap := Copy(NewDepth);
              FDepthFrameSeq := DepthInfo.FrameNumber;
              FDepthWidth := 640;
              FDepthHeight := 480;
              FHasDepth := True;
              FDepthTimestampMs := CurrentNowMs;
              if not FHasColor then
              begin
                FWidth := FDepthWidth;
                FHeight := FDepthHeight;
                Inc(FFrameNumber);
                FFrameTimestampMs := FDepthTimestampMs;
              end;
              AnyUpdate := True;
            end;
          end;
        end;

        if AnyUpdate then
        begin
          if FIsSimulated then FBaseState := rcsSimulated
          else FBaseState := rcsLive;
        end;
        Result := AnyUpdate;
      end;

    rckFake:
      begin
        if FFakeSignalLost then
        begin
          FBaseState := rcsNoSignal;
          FLastError := 'Sinal perdido na fonte falsa.';
          Exit(False);
        end;
        Result := FFrameNumber > 0;
      end;
  end;
end;

procedure TAIRobotCameraSource.PushFakeFrame(AWidth, AHeight: Integer; ASimulated: Boolean;
  AHasDepth: Boolean; ADepthMm: Word);
var I: Integer;
begin
  FOpen := True;
  FFakeSignalLost := False;
  FIsSimulated := ASimulated;
  FColorBitmap.SetSize(AWidth, AHeight);
  FWidth := AWidth;
  FHeight := AHeight;
  FHasColor := (AWidth > 0) and (AHeight > 0);
  FHasDepth := AHasDepth and (AWidth > 0) and (AHeight > 0);
  if FHasDepth then
  begin
    FDepthWidth := AWidth;
    FDepthHeight := AHeight;
    SetLength(FDepthMap, AWidth * AHeight);
    for I := 0 to High(FDepthMap) do FDepthMap[I] := ADepthMm;
    Inc(FDepthFrameSeq);
    FDepthTimestampMs := CurrentNowMs;
  end
  else
  begin
    FDepthWidth := 0;
    FDepthHeight := 0;
    SetLength(FDepthMap, 0);
  end;
  Inc(FFrameNumber);
  FFrameTimestampMs := CurrentNowMs;
  if FIsSimulated then FBaseState := rcsSimulated
  else FBaseState := rcsLive;
end;

procedure TAIRobotCameraSource.SetFakeSignalLost(ALost: Boolean);
begin
  FFakeSignalLost := ALost;
  if ALost then FBaseState := rcsNoSignal
  else if FIsSimulated then FBaseState := rcsSimulated
  else FBaseState := rcsLive;
end;

function TAIRobotCameraSource.DepthAt(AX, AY: Integer): Word;
begin
  if (not GetHasDepth) or (AX < 0) or (AY < 0) or (AX >= FDepthWidth) or (AY >= FDepthHeight) then
    Exit(0);
  Result := FDepthMap[AY * FDepthWidth + AX];
end;

function TAIRobotCameraSource.CopyDepthOnColor(out AMap: array of Word): Boolean;
begin
  if Length(AMap) > 0 then FillChar(AMap[0], Length(AMap) * SizeOf(Word), 0);
  Result := GetHasDepth and (FKinectSensor <> nil) and (FKinectSensor.BackendObject <> nil) and
    FKinectSensor.BackendObject.CopyDepthOnColor(AMap);
end;

function TAIRobotCameraSource.SensorName: string;
begin
  Result := '';
  if (FKinectSensor <> nil) and (FKinectSensor.BackendObject <> nil) then
    Result := FKinectSensor.BackendObject.SensorName;
end;

function TAIRobotCameraSource.CanMovePhysicalEquipment: Boolean;
begin
  Result := (not FIsSimulated) and (State = rcsLive);
end;

end.
