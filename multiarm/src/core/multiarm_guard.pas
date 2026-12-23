unit multiarm_guard;

{ MultiArm - vigia de pessoa na area vigiada (P2).

  - Usa TAIPersonGuard.SetBaselineImage / SubmitImage diretamente com
    TAIVisionImage (sem TBitmap / Canvas.Pixels na thread principal).
  - Respeita FrameAgeMs da camera: timestamp = Now - FrameAgeMs. Quadro
    congelado ou velho vira nao sei e interrompe.
  - Poll no Timer nao usa WaitForIdle e limita envio a no maximo 100 ms.
  - Antes de cada linha de movimento, exige quadro analisado com <= 300 ms;
    com quadro mais velho, MotionReady manda esperar, sem parar a tela; mais
    de 1 s esperando vira nao sei.
  - Camera simulada ou arquivo de imagem nao vigia o robo real (RequireLive).
  - Se Enable falhar, fecha a camera e quem chamou continua dono (nao libera).
  - Quando ligada e acionada, StateText informa "acionada: libere".
  - Compartilha a mesma fonte de camera entre vigia, Capturar e Camera.Usar.
  - AVISO: e uma ajuda visual e NAO e protecao de seguranca. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, SyncObjs,
  airobot_objects, airobot_camera, airobot_personguard,
  multiarm_vision;

type
  TMAMotionGuardState = (
    mgsOff,      // vigia desligada
    mgsClear,    // livre
    mgsPerson,   // pessoa detectada
    mgsUnknown   // sem imagem / nao sei
  );

  { resposta antes de cada linha de movimento }
  TMAMotionReady = (
    mrGo,        // livre, com imagem recente
    mrWait,      // livre, mas a imagem tem mais de 300 ms: segure e pergunte de novo
    mrStop       // acionada
  );

  TMAGuardTripEvent = procedure(Sender: TObject; const AReason: string) of object;

  { Compartilha uma mesma TMACameraSource entre multiplos leitores (vigia +
    Capturar + Camera.Usar). Quem fecha primeiro nao fecha a fonte enquanto
    outro leitor estiver aberto. Detached: a lista ja largou o slot, e o ultimo
    leitor o libera. }
  TMASharedCameraSlot = class
  public
    Name: string;
    Source: TMACameraSource;
    OwnsSource: Boolean;
    OpenCount: Integer;
    ReaderCount: Integer;
    Detached: Boolean;
    Seq: Int64;              // quadros recebidos da fonte
    Lock: TCriticalSection;
    constructor Create(const AName: string; ASource: TMACameraSource; AOwns: Boolean);
    destructor Destroy; override;
  end;

  TMASharedCameraReader = class(TMACameraSource)
  private
    FSlot: TMASharedCameraSlot;
    FReaderOpen: Boolean;
    FSeen: Int64;            // ultimo quadro que este leitor recebeu
  public
    constructor Create(ASlot: TMASharedCameraSlot);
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
    function ReadFrame(var AImage: TAIVisionImage; out ADepth: TAIDepthMap): Boolean; override;
    function ReadDepthOnColor(out ADepth: TAIDepthMap): Boolean; override;
    function SensorName: string; override;
  end;

  TMASharedCameraHub = class
  private
    FSlots: TList;
    FLock: TCriticalSection;
    function FindSlot(const AName: string): TMASharedCameraSlot;
  public
    constructor Create;
    destructor Destroy; override;
    function AcquireReader(const AName: string; ASource: TMACameraSource;
      AOwnsSource: Boolean): TMASharedCameraReader;
    function FindOpenSource(const AName: string): TMACameraSource;
    procedure Clear;
  end;

  TMAMotionGuard = class
  private
    FGuard: TAIPersonGuard;
    FCamera: TMACameraSource;
    FOwnsCamera: Boolean;
    FEnabled: Boolean;
    FTripped: Boolean;
    FTrippedReason: string;
    FFrameNum: Int64;
    FLastPollMs: QWord;
    FNowMsFunc: TAIRobotNowMsFunc;
    FOnTrip: TMAGuardTripEvent;
    FWorkImg: TAIVisionImage;
    FRequireLive: Boolean;
    FWaitSinceMs: QWord;
    procedure ResetGuard;
    function CurrentNowMs: QWord;
    function FrameTimestampMs(AAgeMs: QWord): QWord;
    function MapState(S: TAIPersonGuardState): TMAMotionGuardState;
    procedure SubmitCurrentFrame;
    procedure TripNow(const AReason: string);
  public
    constructor Create;
    destructor Destroy; override;

    { Liga a vigia. Se falhar, fecha ACamera mas NAO a libera (quem chamou continua dono). }
    function Enable(ACamera: TMACameraSource; AOwnsCamera: Boolean;
      const AZonePx: TAIPolygon2D; AEmptyImage: TAIVisionImage;
      out AError: string): Boolean;
    procedure Disable;

    { Envia quadro no maximo a cada 100 ms sem WaitForIdle e le ultimo resultado. }
    function Poll: TMAMotionGuardState;

    { Antes de cada linha de movimento. Nunca espera: devolve mrWait. }
    function MotionReady(out AReason: string): TMAMotionReady;

    { Para o que nao passa pela fila do driver (abrir a porta do Doctor, firmware da
      esteira): espera a imagem nova, ate 1 s, e so devolve True com a zona livre. }
    function CheckMotionAllowed(out AReason: string): Boolean;

    function Acknowledge(out AError: string): Boolean;
    function MaxChunkDeg: Double;
    function State: TMAMotionGuardState;
    function Reason: string;
    function StateText: string;

    property Enabled: Boolean read FEnabled;
    property Tripped: Boolean read FTripped;
    property TrippedReason: string read FTrippedReason;
    property PersonGuard: TAIPersonGuard read FGuard;
    property Camera: TMACameraSource read FCamera;
    { ligado com o robo real: camera simulada ou arquivo de imagem nao serve }
    property RequireLive: Boolean read FRequireLive write FRequireLive;
    property NowMsFunc: TAIRobotNowMsFunc read FNowMsFunc write FNowMsFunc;
    property OnTrip: TMAGuardTripEvent read FOnTrip write FOnTrip;
  end;

{ a mesma webcam cadastrada com dois nomes e um aparelho so }
function SharedCameraKey(AEntry: TMACameraEntry): string;

implementation

const
  READY_AGE_MS = 300;
  WAIT_LIMIT_MS = 1000;
  NOT_LIVE_TEXT = 'Camera simulada ou foto nao vigia o robo real.';

function SharedCameraKey(AEntry: TMACameraEntry): string;
begin
  if AEntry = nil then Exit('');
  if AEntry.Kind in [mckWebcam, mckKinectV1] then
    Result := CameraKindToStr(AEntry.Kind) + '#' + IntToStr(AEntry.CameraIndex)
  else
    Result := AEntry.Name;
end;

{ TMASharedCameraSlot }

constructor TMASharedCameraSlot.Create(const AName: string;
  ASource: TMACameraSource; AOwns: Boolean);
begin
  inherited Create;
  Name := AName;
  Source := ASource;
  OwnsSource := AOwns;
  OpenCount := 0;
  ReaderCount := 0;
  Lock := TCriticalSection.Create;
end;

destructor TMASharedCameraSlot.Destroy;
begin
  if OwnsSource and (Source <> nil) then
  begin
    if Source.IsOpen then Source.Close;
    Source.Free;
  end;
  Lock.Free;
  inherited Destroy;
end;

{ TMASharedCameraReader }

constructor TMASharedCameraReader.Create(ASlot: TMASharedCameraSlot);
begin
  inherited Create;
  FSlot := ASlot;
  FReaderOpen := False;
  if FSlot <> nil then
  begin
    FSlot.Lock.Acquire;
    try
      Inc(FSlot.ReaderCount);
    finally
      FSlot.Lock.Release;
    end;
  end;
end;

destructor TMASharedCameraReader.Destroy;
var LastOne: Boolean;
begin
  Close;
  if FSlot <> nil then
  begin
    FSlot.Lock.Acquire;
    try
      Dec(FSlot.ReaderCount);
      LastOne := FSlot.Detached and (FSlot.ReaderCount <= 0);
    finally
      FSlot.Lock.Release;
    end;
    if LastOne then FreeAndNil(FSlot);
  end;
  inherited Destroy;
end;

function TMASharedCameraReader.Open: Boolean;
begin
  if (FSlot = nil) or (FSlot.Source = nil) then Exit(False);
  FSlot.Lock.Acquire;
  try
    if FReaderOpen then Exit(FSlot.Source.IsOpen);
    if not FSlot.Source.IsOpen then
    begin
      if not FSlot.Source.Open then Exit(False);
    end;
    Inc(FSlot.OpenCount);
    FReaderOpen := True;
    FSeen := FSlot.Seq;
    Result := True;
  finally
    FSlot.Lock.Release;
  end;
end;

procedure TMASharedCameraReader.Close;
begin
  if (FSlot = nil) or (FSlot.Source = nil) then Exit;
  FSlot.Lock.Acquire;
  try
    if not FReaderOpen then Exit;
    FReaderOpen := False;
    if FSlot.OpenCount > 0 then Dec(FSlot.OpenCount);
    if (FSlot.OpenCount = 0) and FSlot.Source.IsOpen then
      FSlot.Source.Close;
  finally
    FSlot.Lock.Release;
  end;
end;

function TMASharedCameraReader.Grab: Boolean;
begin
  if (FSlot = nil) or (FSlot.Source = nil) then Exit(False);
  FSlot.Lock.Acquire;
  try
    { um quadro pedido por outro leitor tambem e novo para este; sem isto, dois
      leitores juntos tirariam quadros um do outro }
    if FSlot.Source.Grab then Inc(FSlot.Seq);
    Result := (FSeen <> FSlot.Seq) and (FSlot.Source.State <> mcsNoSignal);
    FSeen := FSlot.Seq;
  finally
    FSlot.Lock.Release;
  end;
end;

function TMASharedCameraReader.IsOpen: Boolean;
begin
  if (FSlot = nil) or (FSlot.Source = nil) then Exit(False);
  FSlot.Lock.Acquire;
  try
    Result := FReaderOpen and FSlot.Source.IsOpen;
  finally
    FSlot.Lock.Release;
  end;
end;

function TMASharedCameraReader.IsSimulated: Boolean;
begin
  if (FSlot = nil) or (FSlot.Source = nil) then Exit(True);
  Result := FSlot.Source.IsSimulated;
end;

function TMASharedCameraReader.State: TMACameraSourceState;
begin
  if (FSlot = nil) or (FSlot.Source = nil) then Exit(mcsNoSignal);
  FSlot.Lock.Acquire;
  try
    Result := FSlot.Source.State;
  finally
    FSlot.Lock.Release;
  end;
end;

function TMASharedCameraReader.FrameAgeMs: QWord;
begin
  if (FSlot = nil) or (FSlot.Source = nil) then Exit(High(QWord));
  FSlot.Lock.Acquire;
  try
    Result := FSlot.Source.FrameAgeMs;
  finally
    FSlot.Lock.Release;
  end;
end;

function TMASharedCameraReader.Width: Integer;
begin
  if (FSlot = nil) or (FSlot.Source = nil) then Exit(0);
  Result := FSlot.Source.Width;
end;

function TMASharedCameraReader.Height: Integer;
begin
  if (FSlot = nil) or (FSlot.Source = nil) then Exit(0);
  Result := FSlot.Source.Height;
end;

function TMASharedCameraReader.HasDepth: Boolean;
begin
  if (FSlot = nil) or (FSlot.Source = nil) then Exit(False);
  Result := FSlot.Source.HasDepth;
end;

function TMASharedCameraReader.LastError: string;
begin
  if (FSlot = nil) or (FSlot.Source = nil) then Exit('');
  Result := FSlot.Source.LastError;
end;

function TMASharedCameraReader.ReadFrame(var AImage: TAIVisionImage;
  out ADepth: TAIDepthMap): Boolean;
begin
  ADepth := nil;
  if (FSlot = nil) or (FSlot.Source = nil) then Exit(False);
  FSlot.Lock.Acquire;
  try
    Result := FSlot.Source.ReadFrame(AImage, ADepth);
  finally
    FSlot.Lock.Release;
  end;
end;

function TMASharedCameraReader.ReadDepthOnColor(out ADepth: TAIDepthMap): Boolean;
begin
  ADepth := nil;
  if (FSlot = nil) or (FSlot.Source = nil) then Exit(False);
  FSlot.Lock.Acquire;
  try
    Result := FSlot.Source.ReadDepthOnColor(ADepth);
  finally
    FSlot.Lock.Release;
  end;
end;

function TMASharedCameraReader.SensorName: string;
begin
  if (FSlot = nil) or (FSlot.Source = nil) then Exit('');
  Result := FSlot.Source.SensorName;
end;

{ TMASharedCameraHub }

constructor TMASharedCameraHub.Create;
begin
  inherited Create;
  FSlots := TList.Create;
  FLock := TCriticalSection.Create;
end;

destructor TMASharedCameraHub.Destroy;
begin
  Clear;
  FLock.Free;
  FSlots.Free;
  inherited Destroy;
end;

function TMASharedCameraHub.FindSlot(const AName: string): TMASharedCameraSlot;
var I: Integer; S: TMASharedCameraSlot;
begin
  Result := nil;
  for I := 0 to FSlots.Count - 1 do
  begin
    S := TMASharedCameraSlot(FSlots[I]);
    if SameText(S.Name, Trim(AName)) then Exit(S);
  end;
end;

function TMASharedCameraHub.AcquireReader(const AName: string;
  ASource: TMACameraSource; AOwnsSource: Boolean): TMASharedCameraReader;
var Slot: TMASharedCameraSlot;
begin
  FLock.Acquire;
  try
    Slot := FindSlot(AName);
    if (Slot <> nil) and (Slot.ReaderCount = 0) and (ASource <> nil) and (ASource <> Slot.Source) then
    begin
      FSlots.Remove(Slot);
      Slot.Free;
      Slot := nil;
    end;
    if Slot = nil then
    begin
      if ASource = nil then Exit(nil);
      Slot := TMASharedCameraSlot.Create(Trim(AName), ASource, AOwnsSource);
      FSlots.Add(Slot);
    end
    else if AOwnsSource and (ASource <> nil) and (ASource <> Slot.Source) then
    begin
      if ASource.IsOpen then ASource.Close;
      ASource.Free;
    end;
    Result := TMASharedCameraReader.Create(Slot);
  finally
    FLock.Release;
  end;
end;

function TMASharedCameraHub.FindOpenSource(const AName: string): TMACameraSource;
var Slot: TMASharedCameraSlot;
begin
  FLock.Acquire;
  try
    Slot := FindSlot(AName);
    if (Slot <> nil) and (Slot.OpenCount > 0) and (Slot.Source <> nil) and Slot.Source.IsOpen then
      Result := Slot.Source
    else
      Result := nil;
  finally
    FLock.Release;
  end;
end;

procedure TMASharedCameraHub.Clear;
var I: Integer; S: TMASharedCameraSlot; InUse: Boolean;
begin
  FLock.Acquire;
  try
    for I := 0 to FSlots.Count - 1 do
    begin
      S := TMASharedCameraSlot(FSlots[I]);
      S.Lock.Acquire;
      try
        InUse := S.ReaderCount > 0;
        S.Detached := InUse;
      finally
        S.Lock.Release;
      end;
      if not InUse then S.Free;
    end;
    FSlots.Clear;
  finally
    FLock.Release;
  end;
end;

{ TMAMotionGuard }

constructor TMAMotionGuard.Create;
begin
  inherited Create;
  ResetGuard;
  FWorkImg := TAIVisionImage.Create(1, 1);
end;

{ cada vez que liga comeca do zero: nem o resultado velho nem a espera de 1 s de
  uma recusa anterior valem para a imagem de agora }
procedure TMAMotionGuard.ResetGuard;
begin
  FreeAndNil(FGuard);
  FGuard := TAIPersonGuard.Create;
  FGuard.UsePose := False;
  if Assigned(FNowMsFunc) then FGuard.NowMsFunc := FNowMsFunc;
  FFrameNum := 0;
  FWaitSinceMs := 0;
end;

destructor TMAMotionGuard.Destroy;
begin
  Disable;
  FWorkImg.Free;
  FGuard.Free;
  inherited Destroy;
end;

function TMAMotionGuard.CurrentNowMs: QWord;
begin
  if Assigned(FNowMsFunc) then Result := FNowMsFunc()
  else Result := GetTickCount64;
end;

function TMAMotionGuard.FrameTimestampMs(AAgeMs: QWord): QWord;
var NowMs: QWord;
begin
  NowMs := CurrentNowMs;
  if AAgeMs < NowMs then Result := NowMs - AAgeMs
  else Result := 0;
end;

function TMAMotionGuard.MapState(S: TAIPersonGuardState): TMAMotionGuardState;
begin
  case S of
    pgsClear: Result := mgsClear;
    pgsPerson: Result := mgsPerson;
  else
    Result := mgsUnknown;
  end;
end;

procedure TMAMotionGuard.TripNow(const AReason: string);
var JustTripped: Boolean;
begin
  JustTripped := not FTripped;
  FTripped := True;
  if AReason <> '' then FTrippedReason := AReason
  else FTrippedReason := 'Vigia interrompeu o movimento.';
  if JustTripped and Assigned(FOnTrip) then FOnTrip(Self, FTrippedReason);
end;

procedure TMAMotionGuard.SubmitCurrentFrame;
var
  DummyDepth: TAIDepthMap;
  CamSt: TAIRobotCameraState;
  TsMs: QWord;
begin
  if FCamera = nil then Exit;
  DummyDepth := nil;
  if FCamera.Grab and (FCamera.State <> mcsNoSignal) and
     FCamera.ReadFrame(FWorkImg, DummyDepth) then
  begin
    if FCamera.IsSimulated then CamSt := rcsSimulated else CamSt := rcsLive;
    TsMs := FrameTimestampMs(FCamera.FrameAgeMs);
  end
  else
  begin
    CamSt := rcsNoSignal;
    TsMs := CurrentNowMs;
  end;
  Inc(FFrameNum);
  FGuard.SubmitImage(FWorkImg, FFrameNum, TsMs, CamSt);
end;

function TMAMotionGuard.Enable(ACamera: TMACameraSource; AOwnsCamera: Boolean;
  const AZonePx: TAIPolygon2D; AEmptyImage: TAIVisionImage;
  out AError: string): Boolean;
var
  DummyDepth: TAIDepthMap;
  St: TAIPersonGuardStatus;
  CamSt: TAIRobotCameraState;
  TsMs: QWord;
begin
  Result := False;
  AError := '';
  if ACamera = nil then
  begin
    AError := 'Selecione uma camera antes de ligar a vigia.';
    Exit;
  end;
  if not ACamera.IsOpen then
  begin
    if not ACamera.Open then
    begin
      AError := ACamera.LastError;
      if AError = '' then AError := 'Nao foi possivel abrir a camera da vigia.';
      Exit;
    end;
  end;
  if (not ACamera.Grab) or (ACamera.State = mcsNoSignal) then
  begin
    AError := 'Camera da vigia sem sinal.';
    ACamera.Close;
    Exit;
  end;
  if FRequireLive and ACamera.IsSimulated then
  begin
    AError := NOT_LIVE_TEXT;
    ACamera.Close;
    Exit;
  end;
  if Length(AZonePx) < 3 then
  begin
    AError := 'Escolha uma area cadastrada valida (3+ pontos) e calibre a mesa.';
    ACamera.Close;
    Exit;
  end;
  if (AEmptyImage = nil) or (AEmptyImage.Width <= 0) or (AEmptyImage.Height <= 0) then
  begin
    AError := 'Guarde a mesa vazia antes de ligar a vigia.';
    ACamera.Close;
    Exit;
  end;

  Disable;
  ResetGuard;
  FGuard.SetZone(AZonePx);
  FGuard.SetBaselineImage(AEmptyImage);

  DummyDepth := nil;
  if ACamera.ReadFrame(FWorkImg, DummyDepth) then
  begin
    if ACamera.IsSimulated then CamSt := rcsSimulated else CamSt := rcsLive;
    TsMs := FrameTimestampMs(ACamera.FrameAgeMs);
    Inc(FFrameNum);
    FGuard.SubmitImage(FWorkImg, FFrameNum, TsMs, CamSt);
    FGuard.WaitForIdle(1000);
  end;

  St := FGuard.GetStatus;
  if St.State <> pgsClear then
  begin
    if St.State = pgsPerson then
      AError := 'A zona nao esta igual a foto da mesa vazia: ' + St.Reason
    else
      AError := 'Vigia nao pode ligar: ' + St.Reason;
    ACamera.Close;
    Exit;
  end;

  FCamera := ACamera;
  FOwnsCamera := AOwnsCamera;
  FEnabled := True;
  FTripped := False;
  FTrippedReason := '';
  FLastPollMs := CurrentNowMs;
  Result := True;
end;

procedure TMAMotionGuard.Disable;
begin
  FEnabled := False;
  FTripped := False;
  FTrippedReason := '';
  if FCamera <> nil then
  begin
    FCamera.Close;
    if FOwnsCamera then FCamera.Free;
  end;
  FCamera := nil;
  FOwnsCamera := False;
end;

function TMAMotionGuard.Poll: TMAMotionGuardState;
var
  NowMs: QWord;
  GSt: TAIPersonGuardStatus;
begin
  if not FEnabled then Exit(mgsOff);
  if FCamera = nil then
  begin
    TripNow('Camera da vigia indisponivel.');
    Exit(mgsUnknown);
  end;

  NowMs := CurrentNowMs;
  if (FLastPollMs = 0) or (NowMs - FLastPollMs >= 100) then
  begin
    FLastPollMs := NowMs;
    SubmitCurrentFrame;
  end;

  GSt := FGuard.GetStatus;
  Result := MapState(GSt.State);
  if Result <> mgsClear then
    TripNow(GSt.Reason)
  else if GSt.FrameAgeMs <= READY_AGE_MS then
    FWaitSinceMs := 0;
end;

function TMAMotionGuard.MotionReady(out AReason: string): TMAMotionReady;
var
  GSt: TAIPersonGuardStatus;
  NowMs: QWord;
begin
  AReason := '';
  if not FEnabled then Exit(mrGo);
  if not FTripped then
  begin
    if FCamera = nil then TripNow('Camera da vigia indisponivel.')
    else if FRequireLive and FCamera.IsSimulated then TripNow(NOT_LIVE_TEXT)
    else
    begin
      GSt := FGuard.GetStatus;
      if (GSt.State = pgsClear) and (GSt.FrameAgeMs <= READY_AGE_MS) then
      begin
        FWaitSinceMs := 0;
        Exit(mrGo);
      end;
      if GSt.State <> pgsClear then TripNow(GSt.Reason)
      else
      begin
        NowMs := CurrentNowMs;
        if FWaitSinceMs = 0 then FWaitSinceMs := NowMs;
        if NowMs - FWaitSinceMs < WAIT_LIMIT_MS then
        begin
          Poll;   // pede quadro novo, no maximo um a cada 100 ms
          if not FTripped then Exit(mrWait);
        end
        else
          TripNow('Quadro da vigia atrasado (> 1 s).');
      end;
    end;
  end;
  AReason := FTrippedReason;
  if AReason = '' then AReason := 'Vigia acionada; clique em Liberar vigia.';
  Result := mrStop;
end;

function TMAMotionGuard.CheckMotionAllowed(out AReason: string): Boolean;
var R: TMAMotionReady;
begin
  R := MotionReady(AReason);
  while R = mrWait do
  begin
    Sleep(15);
    R := MotionReady(AReason);
  end;
  Result := R = mrGo;
end;

function TMAMotionGuard.Acknowledge(out AError: string): Boolean;
var
  GSt: TAIPersonGuardStatus;
begin
  AError := '';
  if not FEnabled then
  begin
    FTripped := False;
    FTrippedReason := '';
    Exit(True);
  end;
  SubmitCurrentFrame;
  FGuard.WaitForIdle(500);
  GSt := FGuard.GetStatus;
  if GSt.State <> pgsClear then
  begin
    AError := GSt.Reason;
    if AError = '' then AError := 'A zona vigiada ainda nao esta livre.';
    Exit(False);
  end;
  FTripped := False;
  FTrippedReason := '';
  FWaitSinceMs := 0;
  Result := True;
end;

function TMAMotionGuard.MaxChunkDeg: Double;
begin
  if FEnabled then Result := 10.0
  else Result := 0.0;
end;

function TMAMotionGuard.State: TMAMotionGuardState;
begin
  if not FEnabled then Exit(mgsOff);
  Result := MapState(FGuard.GetStatus.State);
end;

function TMAMotionGuard.Reason: string;
begin
  if not FEnabled then Exit('Vigia desligada');
  if FTripped and (FTrippedReason <> '') then Exit(FTrippedReason);
  Result := FGuard.GetStatus.Reason;
end;

function TMAMotionGuard.StateText: string;
begin
  if not FEnabled then Exit('vigia desligada');
  if FTripped then Exit('acionada: libere');
  case State of
    mgsClear: Result := 'livre';
    mgsPerson: Result := 'pessoa';
  else
    Result := 'sem imagem';
  end;
end;

end.
