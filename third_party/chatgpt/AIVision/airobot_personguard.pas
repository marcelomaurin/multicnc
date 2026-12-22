unit airobot_personguard;

{ Vigia de presenca humana na area vigiada (P1):
  - Combina duas fontes: pose humana (TAIHumanPoseDetector / MediaPipe local,
    sem nuvem e sem download) e mudanca grande na zona fora da mascara do robo
    e dos objetos conhecidos. Basta uma acusar.
  - UsePose (padrao True): quando False, so a fonte de mudanca decide e o
    motivo informa "sem detector de corpo".
  - Respostas: pgsClear (livre), pgsPerson (pessoa), pgsUnknown (nao sei).
  - Sem referencia, referencia/mascara de tamanho diferente, mascara invalida,
    zona fora da imagem ou toda coberta pela mascara, quadro analisado velho
    (> 1 s), camera sem sinal, DLL/modelo ausente, erro ou backend <> 'REAL'
    retornam pgsUnknown (nunca livre).
  - Voltar de pessoa para livre exige 1 s continuo de imagens livres (intervalo
    > 300 ms entre quadros reinicia a contagem).
  - Analise roda em thread propria usando apenas TAIVisionImage entre threads. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, SyncObjs, Math, Graphics, IntfGraphics, FPImage,
  aihumanpose_types, aihumanposedetector, airobot_objects, airobot_camera;

type
  TAIPersonGuardState = (
    pgsClear,    // livre
    pgsPerson,   // pessoa detectada
    pgsUnknown   // nao sei (sem sinal, quadro velho, sem referencia, erro)
  );

  TAIPersonGuardStatus = record
    State: TAIPersonGuardState;
    Reason: string;
    FrameAgeMs: QWord;
    FrameNumber: Int64;
    PoseDetected: Boolean;
    MotionDetected: Boolean;
  end;

  TAIPersonGuardPoseHook = function(
    ABitmap: Graphics.TBitmap;
    out ABackend: string;
    out AResult: TAIHumanPoseResult;
    out AError: string
  ): Boolean;

  TAIPersonGuard = class;

  TAIPersonGuardThread = class(TThread)
  private
    FOwnerLock: TCriticalSection;
    FOwner: TAIPersonGuard;
    FWakeEvent: TEvent;
    FFinishedFlag: Boolean;
  protected
    procedure Execute; override;
  public
    constructor Create(AOwner: TAIPersonGuard; AWakeEvent: TEvent);
    destructor Destroy; override;
    procedure DetachOwner;
    property FinishedFlag: Boolean read FFinishedFlag;
  end;

  TAIPersonGuard = class
  private
    FLock: TCriticalSection;
    { zona, referencia e mascara: a analise usa esta trava, e nao FLock, para
      SubmitImage e GetStatus nunca esperarem a analise terminar.
      Ordem fixa: FSetupLock antes de FLock }
    FSetupLock: TCriticalSection;
    FWakeEvent: TEvent;
    FIdleEvent: TEvent;
    FThread: TAIPersonGuardThread;
    FStopping: Boolean;

    { configuracao }
    FZone: TAIPolygon2D;
    FZoneValid: Boolean;
    FZoneError: string;
    FStaleThresholdMs: QWord;
    FClearHoldMs: QWord;
    FClearMaxGapMs: QWord;
    FMinChangeRatio: Double;
    FMinBlobRatio: Double;
    FAbandoned: Boolean;
    FPixelDiffThreshold: Integer;
    FMinLandmarkConfidence: Single;
    FUsePose: Boolean;

    { fundo e mascaras }
    FBaseline: TAIVisionImage;
    FRobotMask: array of Boolean;
    FMaskSet: Boolean;
    FMaskValid: Boolean;
    FMaskError: string;
    FMaskWidth, FMaskHeight: Integer;

    { fila de 1 quadro (so o ultimo, sem TBitmap compartilhado entre threads) }
    FPendingImage: TAIVisionImage;
    FPendingFrameNumber: Int64;
    FPendingTimestampMs: QWord;
    FPendingCameraState: TAIRobotCameraState;
    FHasPending: Boolean;

    { detector real (lazy, na thread) }
    FPoseDetector: TAIHumanPoseDetector;
    FPoseHook: TAIPersonGuardPoseHook;
    FNowMsFunc: TAIRobotNowMsFunc;
    FRuntimePath: string;
    FBridgeDLLPath: string;
    FModelFile: string;

    { estado calculado (sempre baseado no ultimo quadro ANALISADO) }
    FStatus: TAIPersonGuardStatus;
    FAnalyzedTimestampMs: QWord;
    FLastStateBeforeClearWait: TAIPersonGuardState;
    FClearSinceMs: QWord;
    FLastClearFrameTsMs: QWord;

    function CurrentNowMs: QWord;
    function EnsurePoseDetector(out ABackend, AError: string): Boolean;
    function CheckPoseInZone(const AResult: TAIHumanPoseResult; W, H: Integer): Boolean;
    function CheckMotionInZone(AImg: TAIVisionImage; out ATotalZone: Integer; out ARatio: Double): Boolean;
    function LargestBlob(var AChanged: TBytes; W, H: Integer): Integer;
    procedure ProcessPending;
  public
    constructor Create;
    destructor Destroy; override;
    procedure FreeInstance; override;

    procedure SetZone(const AZone: TAIPolygon2D);
    procedure SetBaseline(ABitmap: Graphics.TBitmap);
    procedure SetBaselineImage(AImage: TAIVisionImage);
    procedure SetRobotMask(const AMask: array of Boolean; AWidth, AHeight: Integer);
    procedure ClearRobotMask;

    procedure SubmitFrame(ABitmap: Graphics.TBitmap; AFrameNumber: Int64;
      ATimestampMs: QWord; ACameraState: TAIRobotCameraState);
    procedure SubmitImage(AImage: TAIVisionImage; AFrameNumber: Int64;
      ATimestampMs: QWord; ACameraState: TAIRobotCameraState);
    procedure SubmitCamera(ACamera: TAIRobotCameraSource);

    function GetStatus: TAIPersonGuardStatus;
    function WaitForIdle(ATimeoutMs: Integer = 2000): Boolean;

    property UsePose: Boolean read FUsePose write FUsePose;
    property StaleThresholdMs: QWord read FStaleThresholdMs write FStaleThresholdMs;
    property ClearHoldMs: QWord read FClearHoldMs write FClearHoldMs;
    property ClearMaxGapMs: QWord read FClearMaxGapMs write FClearMaxGapMs;
    property MinChangeRatio: Double read FMinChangeRatio write FMinChangeRatio;
    { menor mancha continua que acusa, em fracao da imagem inteira: uma mao e
      pequena perto da zona, por isso MinChangeRatio sozinho nao a ve }
    property MinBlobRatio: Double read FMinBlobRatio write FMinBlobRatio;
    property PixelDiffThreshold: Integer read FPixelDiffThreshold write FPixelDiffThreshold;
    property MinLandmarkConfidence: Single read FMinLandmarkConfidence write FMinLandmarkConfidence;
    property PoseHook: TAIPersonGuardPoseHook read FPoseHook write FPoseHook;
    property NowMsFunc: TAIRobotNowMsFunc read FNowMsFunc write FNowMsFunc;
    property RuntimePath: string read FRuntimePath write FRuntimePath;
    property BridgeDLLPath: string read FBridgeDLLPath write FBridgeDLLPath;
    property ModelFile: string read FModelFile write FModelFile;
  end;

function PersonGuardStateToStr(AState: TAIPersonGuardState): string;

implementation

function PersonGuardStateToStr(AState: TAIPersonGuardState): string;
begin
  case AState of
    pgsClear: Result := 'livre';
    pgsPerson: Result := 'pessoa';
    pgsUnknown: Result := 'nao_sei';
  end;
end;

procedure CopyBitmapToVisionImage(ABitmap: Graphics.TBitmap; AOut: TAIVisionImage);
var
  X, Y, W, H, Idx: Integer;
  Intf: TLazIntfImage;
  C: TFPColor;
begin
  if (ABitmap = nil) or (ABitmap.Width <= 0) or (ABitmap.Height <= 0) then
  begin
    AOut.SetSize(0, 0);
    Exit;
  end;
  W := ABitmap.Width;
  H := ABitmap.Height;
  AOut.SetSize(W, H);
  Intf := ABitmap.CreateIntfImage;
  try
    for Y := 0 to H - 1 do
      for X := 0 to W - 1 do
      begin
        C := Intf.Colors[X, Y];
        Idx := (Y * W + X) * 3;
        AOut.Data[Idx] := C.Red shr 8;
        AOut.Data[Idx + 1] := C.Green shr 8;
        AOut.Data[Idx + 2] := C.Blue shr 8;
      end;
  finally
    Intf.Free;
  end;
end;

function VisionImageToBitmap(AImg: TAIVisionImage): Graphics.TBitmap;
var
  X, Y, W, H, Idx: Integer;
  Intf: TLazIntfImage;
  C: TFPColor;
begin
  Result := Graphics.TBitmap.Create;
  if (AImg = nil) or (AImg.Width <= 0) or (AImg.Height <= 0) then Exit;
  W := AImg.Width;
  H := AImg.Height;
  Result.SetSize(W, H);
  Intf := Result.CreateIntfImage;
  try
    for Y := 0 to H - 1 do
      for X := 0 to W - 1 do
      begin
        Idx := (Y * W + X) * 3;
        C.Red := Word(AImg.Data[Idx]) shl 8;
        C.Green := Word(AImg.Data[Idx + 1]) shl 8;
        C.Blue := Word(AImg.Data[Idx + 2]) shl 8;
        C.Alpha := $FFFF;
        Intf.Colors[X, Y] := C;
      end;
    Result.LoadFromIntfImage(Intf);
  finally
    Intf.Free;
  end;
end;

{ TAIPersonGuardThread }

constructor TAIPersonGuardThread.Create(AOwner: TAIPersonGuard; AWakeEvent: TEvent);
begin
  FOwnerLock := TCriticalSection.Create;
  FOwner := AOwner;
  FWakeEvent := AWakeEvent;
  FreeOnTerminate := False;
  inherited Create(False);
end;

destructor TAIPersonGuardThread.Destroy;
begin
  FOwnerLock.Free;
  inherited Destroy;
end;

procedure TAIPersonGuardThread.DetachOwner;
begin
  FOwnerLock.Acquire;
  try
    FOwner := nil;
    FreeOnTerminate := True;
  finally
    FOwnerLock.Release;
  end;
end;

procedure TAIPersonGuardThread.Execute;
var OwnerRef: TAIPersonGuard;
begin
  while not Terminated do
  begin
    if FWakeEvent <> nil then FWakeEvent.WaitFor(100);
    if Terminated then Break;
    FOwnerLock.Acquire;
    try
      OwnerRef := FOwner;
    finally
      FOwnerLock.Release;
    end;
    if OwnerRef = nil then Break;
    OwnerRef.ProcessPending;
  end;
  FFinishedFlag := True;
end;

{ TAIPersonGuard }

constructor TAIPersonGuard.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FSetupLock := TCriticalSection.Create;
  FWakeEvent := TEvent.Create(nil, False, False, '');
  FIdleEvent := TEvent.Create(nil, True, True, '');
  FStaleThresholdMs := 1000;
  FClearHoldMs := 1000;
  FClearMaxGapMs := 300;
  FMinChangeRatio := 0.08;
  FMinBlobRatio := 0.002;
  FPixelDiffThreshold := 60;
  FMinLandmarkConfidence := 0.30;
  FUsePose := True;
  FMaskValid := True;

  FBaseline := TAIVisionImage.Create(0, 0);
  FPendingImage := TAIVisionImage.Create(0, 0);

  FStatus.State := pgsUnknown;
  FStatus.Reason := 'Aguardando primeira imagem.';
  FStatus.FrameAgeMs := High(QWord);
  FLastStateBeforeClearWait := pgsUnknown;

  FThread := TAIPersonGuardThread.Create(Self, FWakeEvent);
end;

destructor TAIPersonGuard.Destroy;
var T0: QWord;
begin
  FStopping := True;
  if FThread <> nil then
  begin
    FThread.Terminate;
    FWakeEvent.SetEvent;
    T0 := GetTickCount64;
    while (not FThread.FinishedFlag) and (GetTickCount64 - T0 < 1000) do
      Sleep(10);
    if FThread.FinishedFlag then
    begin
      FThread.WaitFor;
      FreeAndNil(FThread);
      if FPoseDetector <> nil then
      begin
        FPoseDetector.FinalizeDetector;
        FreeAndNil(FPoseDetector);
      end;
      FPendingImage.Free;
      FBaseline.Free;
      FIdleEvent.Free;
      FWakeEvent.Free;
      FLock.Free;
      FSetupLock.Free;
    end
    else
    begin
      { analise externa presa: a thread ainda vai usar este objeto quando voltar.
        Ele fica na memoria de proposito (FreeInstance); FStopping impede que
        ela publique qualquer resultado }
      FAbandoned := True;
      FThread.DetachOwner;
      FThread := nil;
    end;
  end
  else
  begin
    FPendingImage.Free;
    FBaseline.Free;
    FIdleEvent.Free;
    FWakeEvent.Free;
    FLock.Free;
    FSetupLock.Free;
  end;
  inherited Destroy;
end;

procedure TAIPersonGuard.FreeInstance;
begin
  if not FAbandoned then inherited FreeInstance;
end;

function TAIPersonGuard.CurrentNowMs: QWord;
begin
  if Assigned(FNowMsFunc) then
    Result := FNowMsFunc()
  else
    Result := GetTickCount64;
end;

procedure TAIPersonGuard.SetZone(const AZone: TAIPolygon2D);
var Err: string; I: Integer;
begin
  FSetupLock.Acquire;
  FLock.Acquire;
  try
    SetLength(FZone, Length(AZone));
    for I := 0 to High(AZone) do FZone[I] := AZone[I];
    FZoneValid := ValidPolygon(FZone, Err);
    FZoneError := Err;
  finally
    FLock.Release;
    FSetupLock.Release;
  end;
end;

procedure TAIPersonGuard.SetBaseline(ABitmap: Graphics.TBitmap);
begin
  FSetupLock.Acquire;
  FLock.Acquire;
  try
    CopyBitmapToVisionImage(ABitmap, FBaseline);
  finally
    FLock.Release;
    FSetupLock.Release;
  end;
end;

procedure TAIPersonGuard.SetBaselineImage(AImage: TAIVisionImage);
begin
  FSetupLock.Acquire;
  FLock.Acquire;
  try
    if AImage <> nil then FBaseline.Assign(AImage)
    else FBaseline.SetSize(0, 0);
  finally
    FLock.Release;
    FSetupLock.Release;
  end;
end;

procedure TAIPersonGuard.SetRobotMask(const AMask: array of Boolean; AWidth, AHeight: Integer);
var I, Total: Integer;
begin
  FSetupLock.Acquire;
  FLock.Acquire;
  try
    FMaskSet := True;
    if (AWidth <= 0) or (AHeight <= 0) or (Length(AMask) <> AWidth * AHeight) then
    begin
      FMaskValid := False;
      FMaskError := 'Mascara do robo invalida.';
      FMaskWidth := 0;
      FMaskHeight := 0;
      SetLength(FRobotMask, 0);
      Exit;
    end;
    Total := AWidth * AHeight;
    FMaskValid := True;
    FMaskError := '';
    FMaskWidth := AWidth;
    FMaskHeight := AHeight;
    SetLength(FRobotMask, Total);
    for I := 0 to Total - 1 do FRobotMask[I] := AMask[I];
  finally
    FLock.Release;
    FSetupLock.Release;
  end;
end;

procedure TAIPersonGuard.ClearRobotMask;
begin
  FSetupLock.Acquire;
  FLock.Acquire;
  try
    FMaskSet := False;
    FMaskValid := True;
    FMaskError := '';
    FMaskWidth := 0;
    FMaskHeight := 0;
    SetLength(FRobotMask, 0);
  finally
    FLock.Release;
    FSetupLock.Release;
  end;
end;

procedure TAIPersonGuard.SubmitFrame(ABitmap: Graphics.TBitmap; AFrameNumber: Int64;
  ATimestampMs: QWord; ACameraState: TAIRobotCameraState);
begin
  FLock.Acquire;
  try
    if FStopping then Exit;
    CopyBitmapToVisionImage(ABitmap, FPendingImage);
    FPendingFrameNumber := AFrameNumber;
    FPendingTimestampMs := ATimestampMs;
    FPendingCameraState := ACameraState;
    FHasPending := True;
    FIdleEvent.ResetEvent;
    FWakeEvent.SetEvent;
  finally
    FLock.Release;
  end;
end;

procedure TAIPersonGuard.SubmitImage(AImage: TAIVisionImage; AFrameNumber: Int64;
  ATimestampMs: QWord; ACameraState: TAIRobotCameraState);
begin
  FLock.Acquire;
  try
    if FStopping then Exit;
    if AImage <> nil then FPendingImage.Assign(AImage)
    else FPendingImage.SetSize(0, 0);
    FPendingFrameNumber := AFrameNumber;
    FPendingTimestampMs := ATimestampMs;
    FPendingCameraState := ACameraState;
    FHasPending := True;
    FIdleEvent.ResetEvent;
    FWakeEvent.SetEvent;
  finally
    FLock.Release;
  end;
end;

procedure TAIPersonGuard.SubmitCamera(ACamera: TAIRobotCameraSource);
begin
  if ACamera = nil then
  begin
    SubmitFrame(nil, 0, 0, rcsNoSignal);
    Exit;
  end;
  SubmitFrame(ACamera.ColorBitmap, ACamera.FrameNumber, ACamera.FrameTimestampMs, ACamera.State);
end;

function TAIPersonGuard.EnsurePoseDetector(out ABackend, AError: string): Boolean;
begin
  Result := False;
  ABackend := 'UNKNOWN';
  AError := '';
  if FPoseDetector = nil then
  begin
    FPoseDetector := TAIHumanPoseDetector.Create(nil);
    if FBridgeDLLPath <> '' then FPoseDetector.LoadMode := mplmManualPath
    else FPoseDetector.LoadMode := mplmAuto;
    FPoseDetector.ExecutionMode := mpemDLL;
    FPoseDetector.RunningMode := hprImage;
    FPoseDetector.NumPoses := 2;
    if FRuntimePath <> '' then FPoseDetector.RuntimePath := FRuntimePath;
    if FBridgeDLLPath <> '' then FPoseDetector.BridgeDLLPath := FBridgeDLLPath;
    if FModelFile <> '' then FPoseDetector.ModelFile := FModelFile;
  end;
  if not FPoseDetector.Initialized then
  begin
    if not FPoseDetector.Initialize then
    begin
      AError := FPoseDetector.LastError;
      if AError = '' then AError := 'Detector de pose indisponivel (DLL ou modelo ausente).';
      Exit(False);
    end;
  end;
  ABackend := UpperCase(Trim(FPoseDetector.BridgeBackend));
  if ABackend <> 'REAL' then
  begin
    AError := 'Detector de pose nao esta em modo REAL (' + ABackend + ').';
    Exit(False);
  end;
  Result := True;
end;

function TAIPersonGuard.CheckPoseInZone(const AResult: TAIHumanPoseResult; W, H: Integer): Boolean;
var
  P, L: Integer;
  Lm: TAIHumanPoseLandmark;
  PX, PY: Double;
begin
  Result := False;
  if (AResult.PoseCount <= 0) or (W <= 0) or (H <= 0) then Exit;
  for P := 0 to Min(AResult.PoseCount, AI_HUMAN_POSE_MAX_POSES) - 1 do
  begin
    for L := 0 to Min(22, AResult.Poses[P].LandmarkCount - 1) do
    begin
      Lm := AResult.Poses[P].Landmarks[L];
      if (Lm.Visibility < FMinLandmarkConfidence) and (Lm.Presence < FMinLandmarkConfidence) then
        Continue;
      PX := Lm.X * W;
      PY := Lm.Y * H;
      if PointInPolygon(FZone, PX, PY) then
        Exit(True);
    end;
  end;
end;

{ maior mancha continua (vizinhos de lado) entre os pixels que mudaram }
function TAIPersonGuard.LargestBlob(var AChanged: TBytes; W, H: Integer): Integer;
var Stack: array of Integer; Top, I, P, X, Area: Integer;

  procedure Push(Q: Integer);
  begin
    if AChanged[Q] = 0 then Exit;
    AChanged[Q] := 0;
    Stack[Top] := Q;
    Inc(Top);
  end;

begin
  Result := 0;
  SetLength(Stack, W * H);
  for I := 0 to W * H - 1 do
  begin
    if AChanged[I] = 0 then Continue;
    Top := 0; Area := 0;
    Push(I);
    while Top > 0 do
    begin
      Dec(Top); P := Stack[Top]; Inc(Area);
      X := P mod W;
      if X > 0 then Push(P - 1);
      if X < W - 1 then Push(P + 1);
      if P >= W then Push(P - W);
      if P < W * (H - 1) then Push(P + W);
    end;
    if Area > Result then Result := Area;
  end;
end;

function TAIPersonGuard.CheckMotionInZone(AImg: TAIVisionImage; out ATotalZone: Integer; out ARatio: Double): Boolean;
var
  X, Y, W, H, Idx, ChangedZone, Diff: Integer;
  HasMask: Boolean;
  Changed: TBytes;
begin
  ATotalZone := 0;
  ARatio := 0;
  Result := False;
  if (AImg = nil) or (FBaseline = nil) then Exit;
  W := AImg.Width;
  H := AImg.Height;
  if (W <= 0) or (H <= 0) or (FBaseline.Width <> W) or (FBaseline.Height <> H) then Exit;
  HasMask := FMaskSet and FMaskValid and (FMaskWidth = W) and (FMaskHeight = H);
  ChangedZone := 0;
  SetLength(Changed, W * H);
  FillChar(Changed[0], W * H, 0);
  for Y := 0 to H - 1 do
    for X := 0 to W - 1 do
    begin
      if HasMask and FRobotMask[Y * W + X] then Continue;
      if not PointInPolygon(FZone, X + 0.5, Y + 0.5) then Continue;
      Inc(ATotalZone);
      Idx := (Y * W + X) * 3;
      Diff := Abs(Integer(AImg.Data[Idx]) - Integer(FBaseline.Data[Idx])) +
              Abs(Integer(AImg.Data[Idx + 1]) - Integer(FBaseline.Data[Idx + 1])) +
              Abs(Integer(AImg.Data[Idx + 2]) - Integer(FBaseline.Data[Idx + 2]));
      if Diff > FPixelDiffThreshold then
      begin
        Inc(ChangedZone);
        Changed[Y * W + X] := 1;
      end;
    end;
  if ATotalZone > 0 then
  begin
    ARatio := ChangedZone / ATotalZone;
    Result := (ARatio >= FMinChangeRatio) or
      ((ChangedZone > 0) and (LargestBlob(Changed, W, H) >= Max(1, Round(FMinBlobRatio * W * H))));
  end;
end;

procedure TAIPersonGuard.ProcessPending;
var
  WorkImg: TAIVisionImage;
  WorkBmp: Graphics.TBitmap;
  FrameNum: Int64;
  TsMs, NowMs, AgeMs: QWord;
  CamState: TAIRobotCameraState;
  ZoneOk, UsePoseLocal, HasBase, BaseSizeOk, MaskOk, MaskSizeOk: Boolean;
  ZoneErr, MaskErrLocal, Backend, PoseErr: string;
  PoseHookLocal: TAIPersonGuardPoseHook;
  PoseRes: TAIHumanPoseResult;
  PoseOk, PoseHit, MotionHit: Boolean;
  TotalZone: Integer;
  MotionRatio: Double;
  NextState: TAIPersonGuardState;
  NextReason: string;
begin
  while not FStopping do
  begin
    WorkImg := nil;
    WorkBmp := nil;
    FLock.Acquire;
    try
      if not FHasPending then
      begin
        FIdleEvent.SetEvent;
        Break;
      end;
      FHasPending := False;
      WorkImg := TAIVisionImage.Create(0, 0);
      WorkImg.Assign(FPendingImage);
      FrameNum := FPendingFrameNumber;
      TsMs := FPendingTimestampMs;
      CamState := FPendingCameraState;
      ZoneOk := FZoneValid;
      ZoneErr := FZoneError;
      UsePoseLocal := FUsePose;
      PoseHookLocal := FPoseHook;
      HasBase := (FBaseline <> nil) and (FBaseline.Width > 0) and (FBaseline.Height > 0);
      BaseSizeOk := HasBase and (FBaseline.Width = WorkImg.Width) and (FBaseline.Height = WorkImg.Height);
      MaskOk := (not FMaskSet) or FMaskValid;
      MaskErrLocal := FMaskError;
      MaskSizeOk := (not FMaskSet) or (FMaskValid and (FMaskWidth = WorkImg.Width) and (FMaskHeight = WorkImg.Height));
    finally
      FLock.Release;
    end;

    try
      NowMs := CurrentNowMs;
      if (FrameNum <= 0) or (TsMs = 0) then AgeMs := High(QWord)
      else if NowMs >= TsMs then AgeMs := NowMs - TsMs
      else AgeMs := 0;

      PoseHit := False;
      MotionHit := False;

      if not ZoneOk then
      begin
        NextState := pgsUnknown;
        NextReason := 'Zona vigiada invalida: ' + ZoneErr;
      end
      else if CamState = rcsNoSignal then
      begin
        NextState := pgsUnknown;
        NextReason := 'Camera sem sinal.';
      end
      else if AgeMs > FStaleThresholdMs then
      begin
        NextState := pgsUnknown;
        NextReason := 'Imagem velha (> ' + IntToStr(FStaleThresholdMs) + ' ms).';
      end
      else if (WorkImg.Width <= 0) or (WorkImg.Height <= 0) then
      begin
        NextState := pgsUnknown;
        NextReason := 'Quadro vazio.';
      end
      else if not HasBase then
      begin
        NextState := pgsUnknown;
        NextReason := 'Sem foto de referencia da mesa vazia.';
      end
      else if not BaseSizeOk then
      begin
        NextState := pgsUnknown;
        NextReason := 'Foto de referencia com tamanho diferente da imagem.';
      end
      else if not MaskOk then
      begin
        NextState := pgsUnknown;
        NextReason := MaskErrLocal;
      end
      else if not MaskSizeOk then
      begin
        NextState := pgsUnknown;
        NextReason := 'Mascara do robo com tamanho diferente da imagem.';
      end
      else
      begin
        PoseOk := True;
        PoseErr := '';
        if UsePoseLocal then
        begin
          FillChar(PoseRes, SizeOf(PoseRes), 0);
          Backend := 'UNKNOWN';
          WorkBmp := VisionImageToBitmap(WorkImg);
          if Assigned(PoseHookLocal) then
            PoseOk := PoseHookLocal(WorkBmp, Backend, PoseRes, PoseErr)
          else
            PoseOk := EnsurePoseDetector(Backend, PoseErr) and FPoseDetector.DetectBitmap(WorkBmp);

          if Assigned(PoseHookLocal) then
          begin
            if PoseOk and (UpperCase(Trim(Backend)) <> 'REAL') then
            begin
              PoseOk := False;
              PoseErr := 'Backend de pose nao e REAL (' + Backend + ').';
            end;
          end
          else if PoseOk then
            PoseRes := FPoseDetector.LastResultData;
        end;

        if not PoseOk then
        begin
          if PoseErr = '' then PoseErr := 'Falha no detector de pose.';
          NextState := pgsUnknown;
          NextReason := PoseErr;
        end
        else
        begin
          if UsePoseLocal then
            PoseHit := CheckPoseInZone(PoseRes, WorkImg.Width, WorkImg.Height);
          FSetupLock.Acquire;
          try
            MotionHit := CheckMotionInZone(WorkImg, TotalZone, MotionRatio);
          finally
            FSetupLock.Release;
          end;
          if TotalZone <= 0 then
          begin
            NextState := pgsUnknown;
            NextReason := 'Zona vigiada fora da imagem ou totalmente coberta pela mascara.';
          end
          else if PoseHit or MotionHit then
          begin
            NextState := pgsPerson;
            if PoseHit and MotionHit then NextReason := 'Pessoa detectada (pose e mudanca na zona).'
            else if PoseHit then NextReason := 'Pessoa detectada por pose na zona vigiada.'
            else if not UsePoseLocal then
              NextReason := Format('Mudanca na zona (%.1f%%; sem detector de corpo).', [MotionRatio * 100.0])
            else
              NextReason := Format('Mudanca na zona (%.1f%%).', [MotionRatio * 100.0]);
          end
          else
          begin
            NextState := pgsClear;
            if not UsePoseLocal then NextReason := 'Zona livre (sem detector de corpo).'
            else NextReason := 'Zona livre.';
          end;
        end;
      end;

      FLock.Acquire;
      try
        if FStopping then Break;
        if NextState = pgsPerson then
        begin
          FClearSinceMs := 0;
          FLastClearFrameTsMs := 0;
          FLastStateBeforeClearWait := pgsPerson;
          FStatus.State := pgsPerson;
          FStatus.Reason := NextReason;
        end
        else if NextState = pgsUnknown then
        begin
          FClearSinceMs := 0;
          FLastClearFrameTsMs := 0;
          FStatus.State := pgsUnknown;
          FStatus.Reason := NextReason;
        end
        else
        begin
          if FLastStateBeforeClearWait = pgsPerson then
          begin
            if (FLastClearFrameTsMs <> 0) and ((TsMs < FLastClearFrameTsMs) or (TsMs - FLastClearFrameTsMs > FClearMaxGapMs)) then
              FClearSinceMs := TsMs;
            if FClearSinceMs = 0 then FClearSinceMs := TsMs;
            FLastClearFrameTsMs := TsMs;
            if (TsMs >= FClearSinceMs) and (TsMs - FClearSinceMs >= FClearHoldMs) then
            begin
              FLastStateBeforeClearWait := pgsClear;
              FClearSinceMs := 0;
              FLastClearFrameTsMs := 0;
              FStatus.State := pgsClear;
              FStatus.Reason := NextReason;
            end
            else
            begin
              FStatus.State := pgsPerson;
              FStatus.Reason := 'Aguardando confirmacao de zona livre (1 s continuo).';
            end;
          end
          else
          begin
            FStatus.State := pgsClear;
            FStatus.Reason := NextReason;
          end;
        end;
        FAnalyzedTimestampMs := TsMs;
        FStatus.FrameNumber := FrameNum;
        FStatus.PoseDetected := PoseHit;
        FStatus.MotionDetected := MotionHit;
        NowMs := CurrentNowMs;
        if (FAnalyzedTimestampMs = 0) or (NowMs < FAnalyzedTimestampMs) then
          FStatus.FrameAgeMs := High(QWord)
        else
          FStatus.FrameAgeMs := NowMs - FAnalyzedTimestampMs;
      finally
        FLock.Release;
      end;
    finally
      if WorkBmp <> nil then WorkBmp.Free;
      WorkImg.Free;
    end;
  end;
end;

function TAIPersonGuard.GetStatus: TAIPersonGuardStatus;
var NowMs, Age: QWord;
begin
  FLock.Acquire;
  try
    Result := FStatus;
    if (FStatus.FrameNumber <= 0) or (FAnalyzedTimestampMs = 0) then
    begin
      Result.State := pgsUnknown;
      Result.FrameAgeMs := High(QWord);
      Exit;
    end;
    NowMs := CurrentNowMs;
    if NowMs >= FAnalyzedTimestampMs then Age := NowMs - FAnalyzedTimestampMs
    else Age := 0;
    Result.FrameAgeMs := Age;
    if Age > FStaleThresholdMs then
    begin
      Result.State := pgsUnknown;
      Result.Reason := 'Imagem analisada velha (> ' + IntToStr(FStaleThresholdMs) + ' ms).';
    end;
  finally
    FLock.Release;
  end;
end;

function TAIPersonGuard.WaitForIdle(ATimeoutMs: Integer): Boolean;
begin
  Result := FIdleEvent.WaitFor(ATimeoutMs) = wrSignaled;
end;

end.
