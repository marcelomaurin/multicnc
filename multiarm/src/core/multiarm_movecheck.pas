unit multiarm_movecheck;

{ Confere pela camera se uma junta realmente se mexe: fotografa, move a junta
  um pouco, fotografa, volta e fotografa de novo. Nada sai do computador.

  Compara blocos da media de varias fotos, descontando a mudanca de luz, e usa
  duas fotos do braco parado para saber quanto a imagem varia sozinha. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, airobot_model, airobot_driver, airobot_objects, multiarm_servocal;

type
  TMAMoveState = (msIdle, msStill1, msStill2, msGo, msSettleGo, msMoved, msBack, msSettleBack, msReturned);
  TMAMoveVerdict = (mvNone, mvMoved, mvNoReturn, mvStill, mvNoisy, mvScene);

  { media de blocos da foto, tres cores por bloco }
  TMABlocks = record
    W, H, Count: Integer;
    V: TMADoubleArray;
  end;

  TMAMoveCheck = class
  private
    FState: TMAMoveState;
    FOutcome: TMACalOutcome;
    FVerdict: TMAMoveVerdict;
    FMessage: string;
    FPose: TAIRobotJointValues;
    FJoint, FFrames, FSettleMs: Integer;
    FTarget, FSpeed: Double;
    FCrop, FBox: TRect;
    FMoveId: Int64;
    FSince: QWord;
    FImage: TAIVisionImage;
    FShots: array[0..3] of TMABlocks;
    FNoise, FChanged, FAfter: Integer;
    FLost: Boolean;
    FOnMove: TMACalMove;
    FOnMoveStatus: TMACalMoveStatus;
    FOnGrab: TMACalGrab;
    FOnChange, FOnStopMotion: TNotifyEvent;
    procedure SetState(AState: TMAMoveState; ANow: QWord);
    procedure Finish(AOutcome: TMACalOutcome; const AMessage: string);
    procedure Go(AValue: Double; AState: TMAMoveState; ANow: QWord);
    procedure Judge;
  public
    constructor Create;
    destructor Destroy; override;
    function Start(const APose: TAIRobotJointValues; AJoint: Integer; ATarget, ASpeed: Double;
      const ACrop: TRect; ASettleMs: Integer; ANow: QWord; out AError: string): Boolean;
    procedure Cancel(const AReason: string);
    procedure Poll(ANow: QWord);
    function Busy: Boolean;
    function Moving: Boolean;      // andando ou esperando parar: a tela pode mostrar ao vivo
    property State: TMAMoveState read FState;
    property Outcome: TMACalOutcome read FOutcome;
    property Verdict: TMAMoveVerdict read FVerdict;
    property Message: string read FMessage;
    property Image: TAIVisionImage read FImage;   // foto com a junta deslocada
    property Box: TRect read FBox;                // onde a imagem mudou, em pixels
    property Changed: Integer read FChanged;
    property Noise: Integer read FNoise;
    property OnMove: TMACalMove read FOnMove write FOnMove;
    property OnMoveStatus: TMACalMoveStatus read FOnMoveStatus write FOnMoveStatus;
    property OnGrab: TMACalGrab read FOnGrab write FOnGrab;
    property OnStopMotion: TNotifyEvent read FOnStopMotion write FOnStopMotion;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

{ destino do teste: ADelta graus para o lado em que a junta tem mais curso }
function MoveCheckTarget(AStart, AMin, AMax, ADelta: Double): Double;
procedure AddBlocks(var B: TMABlocks; AImage: TAIVisionImage);
{ blocos que mudaram entre duas fotos, sem contar pontos soltos nem a luz geral }
function CountChanged(const A, B: TMABlocks; const ACrop: TRect; out ABox: TRect; out ATotal: Integer): Integer;

implementation

const
  BLOCK = 4;
  FRAMES_EACH = 4;
  SKIP_FRAMES = 3;          // quadros guardados pela camera antes de o braco parar
  MIN_DIFF = 8;             // tons de cor (0..255)
  MIN_BLOCKS = 12;
  PHOTO_TIMEOUT_MS = 8000;

function MoveCheckTarget(AStart, AMin, AMax, ADelta: Double): Double;
begin
  if AMax - AStart >= AStart - AMin then Result := Min(AMax, AStart + ADelta)
  else Result := Max(AMin, AStart - ADelta);
end;

procedure AddBlocks(var B: TMABlocks; AImage: TAIVisionImage);
var X, Y, K, P, C, BW, BH: Integer;
begin
  BW := AImage.Width div BLOCK; BH := AImage.Height div BLOCK;
  if (B.Count > 0) and ((B.W <> BW) or (B.H <> BH)) then Exit;
  if B.Count = 0 then
  begin
    B.W := BW; B.H := BH;
    B.V := nil;
    SetLength(B.V, BW * BH * 3);
  end;
  for Y := 0 to BH * BLOCK - 1 do
  begin
    P := Y * AImage.Width * 3;
    for X := 0 to BW * BLOCK - 1 do
    begin
      K := ((Y div BLOCK) * BW + X div BLOCK) * 3;
      for C := 0 to 2 do B.V[K + C] := B.V[K + C] + AImage.Data[P + C];
      Inc(P, 3);
    end;
  end;
  Inc(B.Count);
end;

function CountChanged(const A, B: TMABlocks; const ACrop: TRect; out ABox: TRect; out ATotal: Integer): Integer;
var
  X, Y, U, V, C, K, N, X0, Y0, X1, Y1: Integer; D, SA, SB, Light: Double;
  Mark: array of Boolean; Hist: array[-255..255] of Integer;
begin
  Result := 0; ATotal := 0;
  ABox := Rect(0, 0, 0, 0);
  if (A.Count = 0) or (B.Count = 0) or (A.W <> B.W) or (A.H <> B.H) then Exit;
  X0 := 0; Y0 := 0; X1 := A.W - 1; Y1 := A.H - 1;
  if (ACrop.Right > ACrop.Left) and (ACrop.Bottom > ACrop.Top) then
  begin
    X0 := EnsureRange(ACrop.Left div BLOCK, 0, X1); X1 := EnsureRange((ACrop.Right - 1) div BLOCK, X0, X1);
    Y0 := EnsureRange(ACrop.Top div BLOCK, 0, Y1); Y1 := EnsureRange((ACrop.Bottom - 1) div BLOCK, Y0, Y1);
  end;
  ATotal := (X1 - X0 + 1) * (Y1 - Y0 + 1);
  SetLength(Mark, A.W * A.H);
  SA := 1 / (A.Count * BLOCK * BLOCK); SB := 1 / (B.Count * BLOCK * BLOCK);
  for C := 0 to 2 do
  begin
    { a mediana e o que mudou na foto toda: exposicao automatica ou luz }
    FillChar(Hist, SizeOf(Hist), 0);
    for Y := Y0 to Y1 do for X := X0 to X1 do
    begin
      K := (Y * A.W + X) * 3 + C;
      Inc(Hist[EnsureRange(Round(B.V[K] * SB - A.V[K] * SA), -255, 255)]);
    end;
    N := 0; K := -255;
    while (K < 255) and (N + Hist[K] <= ATotal div 2) do begin N := N + Hist[K]; Inc(K); end;
    Light := K;
    for Y := Y0 to Y1 do for X := X0 to X1 do
    begin
      K := (Y * A.W + X) * 3 + C;
      D := B.V[K] * SB - A.V[K] * SA - Light;
      if Abs(D) >= MIN_DIFF then Mark[Y * A.W + X] := True;
    end;
  end;
  for Y := Y0 to Y1 do for X := X0 to X1 do
  begin
    if not Mark[Y * A.W + X] then Continue;
    N := 0;
    for V := Max(Y0, Y - 1) to Min(Y1, Y + 1) do
      for U := Max(X0, X - 1) to Min(X1, X + 1) do
        if Mark[V * A.W + U] then Inc(N);
    if N < 3 then Continue;     // ele mesmo e mais dois vizinhos
    Inc(Result);
    if ABox.Right = 0 then ABox := Rect(X, Y, X + 1, Y + 1)
    else ABox := Rect(Min(ABox.Left, X), Min(ABox.Top, Y), Max(ABox.Right, X + 1), Max(ABox.Bottom, Y + 1));
  end;
  ABox := Rect(ABox.Left * BLOCK, ABox.Top * BLOCK, ABox.Right * BLOCK, ABox.Bottom * BLOCK);
end;

constructor TMAMoveCheck.Create;
begin
  inherited Create;
  FImage := TAIVisionImage.Create(0, 0);
end;

destructor TMAMoveCheck.Destroy;
begin
  FImage.Free;
  inherited Destroy;
end;

function TMAMoveCheck.Busy: Boolean;
begin
  Result := FState <> msIdle;
end;

function TMAMoveCheck.Moving: Boolean;
begin
  Result := FState in [msGo, msSettleGo, msBack, msSettleBack];
end;

procedure TMAMoveCheck.SetState(AState: TMAMoveState; ANow: QWord);
begin
  FState := AState;
  FSince := ANow;
  FFrames := 0;
  if Assigned(FOnChange) then FOnChange(Self);
end;

procedure TMAMoveCheck.Finish(AOutcome: TMACalOutcome; const AMessage: string);
begin
  FOutcome := AOutcome;
  FMessage := AMessage;
  FState := msIdle;
  if Assigned(FOnChange) then FOnChange(Self);
end;

function TMAMoveCheck.Start(const APose: TAIRobotJointValues; AJoint: Integer; ATarget, ASpeed: Double;
  const ACrop: TRect; ASettleMs: Integer; ANow: QWord; out AError: string): Boolean;
var I: Integer;
begin
  Result := False;
  AError := '';
  if Busy then begin AError := 'A calibracao ja esta em andamento.'; Exit; end;
  if (AJoint < 0) or (AJoint > High(APose)) then begin AError := 'Posicao do braco desconhecida.'; Exit; end;
  FPose := Copy(APose);
  FJoint := AJoint; FTarget := ATarget; FSpeed := ASpeed; FCrop := ACrop; FSettleMs := ASettleMs;
  for I := 0 to High(FShots) do FShots[I] := Default(TMABlocks);
  FLost := False;
  FNoise := 0; FChanged := 0; FAfter := 0; FBox := Rect(0, 0, 0, 0);
  FOutcome := coNone; FVerdict := mvNone; FMessage := '';
  SetState(msStill1, ANow);
  Result := True;
end;

procedure TMAMoveCheck.Cancel(const AReason: string);
var WasMoving: Boolean;
begin
  if not Busy then Exit;
  WasMoving := FState in [msGo, msBack];
  Finish(coCancelled, AReason);
  if WasMoving and Assigned(FOnStopMotion) then FOnStopMotion(Self);
end;

procedure TMAMoveCheck.Go(AValue: Double; AState: TMAMoveState; ANow: QWord);
var P: TAIRobotJointValues; Err: string;
begin
  P := Copy(FPose);
  P[FJoint] := AValue;
  Err := '';
  if not Assigned(FOnMove) or not FOnMove(P, FSpeed, FMoveId, Err) then Finish(coFailed, Err)
  else SetState(AState, ANow);
end;

procedure TMAMoveCheck.Judge;
var Total: Integer; R: TRect;
begin
  FNoise := CountChanged(FShots[0], FShots[1], FCrop, R, Total);
  FChanged := CountChanged(FShots[1], FShots[2], FCrop, FBox, Total);
  FAfter := CountChanged(FShots[1], FShots[3], FCrop, R, Total);
  if FChanged * 10 > Total * 4 then FVerdict := mvScene
  else if FChanged < MIN_BLOCKS then FVerdict := mvStill
  else if FChanged < 4 * FNoise then FVerdict := mvNoisy
  else if FAfter > Max(MIN_BLOCKS, Round(FChanged * 0.4)) then FVerdict := mvNoReturn
  else FVerdict := mvMoved;
  case FVerdict of
    mvMoved: Finish(coDone, 'O eixo se mexeu e voltou ao lugar.');
    mvNoReturn: Finish(coFailed, 'A imagem mudou, mas o braco nao voltou ao lugar. Confira o servo e se algo mais se mexeu.');
    mvStill: Finish(coFailed, 'A placa aceitou o comando, mas a camera nao viu o braco se mexer. Confira a fonte dos servos, o conector desta junta e se o braco aparece na foto.');
    mvNoisy: Finish(coFailed, 'Algo mais esta se mexendo na imagem. Marque so o braco com o retangulo e repita.');
  else
    Finish(coFailed, 'A imagem inteira mudou. Deixe a camera e a luz paradas e repita.');
  end;
end;

procedure TMAMoveCheck.Poll(ANow: QWord);
var Msg: string; St: TAIRobotCommandStatus; Shot: Integer; Img: TAIVisionImage;
begin
  case FState of
    msGo, msBack:
      begin
        Msg := '';
        St := rcsFailed;
        if Assigned(FOnMoveStatus) then St := FOnMoveStatus(FMoveId, Msg);
        case St of
          rcsCompleted:
            if FState = msGo then SetState(msSettleGo, ANow)
            else if FLost then Finish(coFailed, 'A camera nao mandou imagem nova.')
            else SetState(msSettleBack, ANow);
          rcsRejected, rcsFailed, rcsCancelled:
            begin
              if Msg = '' then Msg := 'O movimento foi interrompido.';
              Finish(coFailed, Msg);
            end;
        end;
      end;
    msSettleGo: if ANow - FSince >= QWord(FSettleMs) then SetState(msMoved, ANow);
    msSettleBack: if ANow - FSince >= QWord(FSettleMs) then SetState(msReturned, ANow);
    msStill1, msStill2, msMoved, msReturned:
      begin
        case FState of
          msStill1: Shot := 0;
          msStill2: Shot := 1;
          msMoved: Shot := 2;
        else Shot := 3;
        end;
        { FImage fica com a foto do braco deslocado }
        if FState = msReturned then Img := TAIVisionImage.Create(0, 0) else Img := FImage;
        try
          if Assigned(FOnGrab) and FOnGrab(Img) then
          begin
            Inc(FFrames);
            if (FFrames > SKIP_FRAMES) or (FState = msStill2) then AddBlocks(FShots[Shot], Img);
          end;
        finally if Img <> FImage then Img.Free; end;
        if FShots[Shot].Count >= FRAMES_EACH then
          case FState of
            msStill1: SetState(msStill2, ANow);
            msStill2: Go(FTarget, msGo, ANow);
            msMoved: Go(FPose[FJoint], msBack, ANow);
          else Judge;
          end
        else if ANow - FSince > PHOTO_TIMEOUT_MS then
        begin
          { sem imagem com a junta deslocada: volta antes de desistir }
          FLost := FState = msMoved;
          if FLost then Go(FPose[FJoint], msBack, ANow)
          else Finish(coFailed, 'A camera nao mandou imagem nova.');
        end;
      end;
  end;
end;

end.
