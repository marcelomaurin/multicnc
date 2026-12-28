unit multiarm_servocal;

{ MultiArm - calibracao dos servos pela camera.

  Leva UMA junta a varios angulos, fotografa cada um, pede ao Google os
  pontos das articulacoes (multiarm_gemini) e calcula o angulo real na foto:
    - junta com eixo horizontal (ombro, cotovelo): camera de lado;
    - junta com eixo vertical (base): camera de cima.
  Quando a junta anterior gira no mesmo plano (cotovelo depois do ombro), o
  angulo e o do cotovelo entre os dois elos e nao depende da inclinacao da
  camera. Nas outras, e medido contra uma linha de referencia da foto.

  Com a camera de lado, a foto mostra para que lado o braco aponta: o angulo
  real sai sem adivinhar, mesmo com o servo invertido ou longe do centro.

  Resultado: real = Scale * pedido + Offset, com descarte de fotos ruins. Quem
  aplica e o driver serial (SetServoCorrections); aqui nada e aplicado.

  Com o Kinect longe o bastante, a distancia de cada articulacao da o angulo em
  3D (Angle3D), certo mesmo com a camera fora de frente. O comprimento dos elos do
  perfil confere a leitura: ponto que caiu no fundo nao entra.

  O movimento passa por OnMove (as mesmas regras do resto do programa). Em
  falha ou cancelamento o braco NAO volta sozinho: so para. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, IniFiles, airobot_model, airobot_driver, airobot_objects,
  multiarm_protocol, multiarm_gemini;

type
  TMADoubleArray = array of Double;
  TMAIntArray = array of Integer;

  TMAMeasurePlan = record
    Supported: Boolean;
    JointIndex: Integer;       // no perfil (com a esteira)
    ArmIndex: Integer;         // sem a esteira
    FromAbove: Boolean;        // camera de cima
    Relative: Boolean;         // angulo entre dois elos
    Labels: TMALabelTexts;     // pivot, distal e, no relativo, proximal
    DistalLen, ProximalLen: Double;   // mm no perfil; 0 = desconhecido
  end;

  { todos os segmentos numa foto so, com o braco parado }
  TMAPoseJoint = record
    Plan: TMAMeasurePlan;
    Points: array[0..2] of Integer;   // pivot, distal e proximal em Labels; -1 = nao usa
  end;

  TMAPosePlan = record
    Joints: array of TMAPoseJoint;    // da base para a garra; vazio = nao da
    Labels: TMALabelTexts;            // a ultima junta vem primeiro
  end;

  TMAPoseReading = record
    JointIndex, ArmIndex: Integer;
    Found: Boolean;
    Real, Expected, Diff: Double;     // graus no perfil: foto, programa e foto - programa
    Spread: Double;                   // maior diferenca entre as fotos
  end;
  TMAPoseReadings = array of TMAPoseReading;

  TMAServoFit = record
    Ok: Boolean;
    Scale, Offset: Double;
    Rms: Double;               // espalhamento das fotos em torno da reta
    MeanBefore, MaxBefore: Double;   // erro do servo sem corrigir
    Used, Total: Integer;
    Error: string;
  end;

  TMACalState = (csIdle, csMove, csSettle, csPhoto, csLocate, csReturn);
  TMACalOutcome = (coNone, coDone, coFailed, coCancelled);

  TMACalConfig = record
    Plan: TMAMeasurePlan;
    MinValue, MaxValue: Double;    // limites da junta
    StartPose: TAIRobotJointValues;
    SpanDeg: Double;               // curso total do ensaio
    Positions, Photos: Integer;
    Speed: Double;
    ReferenceDeg: Double;          // inclinacao da linha de referencia na foto
    SettleMs: Integer;
    Key, Model: string;
    ProviderKind: Integer;         // -1 = auto / config CHATGPT, >=0 = TAILLMProviderKind
    UseChatGPT: Boolean;           // True = aceita chave/modelo salvos no CHATGPT (AppData) ou local
    ProbeOnly: Boolean;            // so uma foto, sem mover
    LocalOnly: Boolean;            // so fotografa, nada vai para o Google
    Pose: TMAPosePlan;             // com juntas: mede todas em Photos fotos, sem mover
    Crop: TRect;                   // pedaco enviado, em pixels; vazio = foto inteira
  end;

  TMACalMove = function(const APose: TAIRobotJointValues; ASpeed: Double;
    out AId: Int64; out AError: string): Boolean of object;
  TMACalMoveStatus = function(AId: Int64; out AMessage: string): TAIRobotCommandStatus of object;
  TMACalGrab = function(AImage: TAIVisionImage): Boolean of object;
  TMACalDepth = function(out ADepth: TAIDepthMap): Boolean of object;

  TMAServoCalibrator = class
  private
    FCfg: TMACalConfig;
    FState: TMACalState;
    FOutcome: TMACalOutcome;
    FMessage: string;
    FTargets: TMADoubleArray;
    FPos, FPhoto, FFrames, FRetries, FMisses, FAsked: Integer;
    FMoveId: Int64;
    FSince: QWord;
    FJob: TMAGeminiJob;
    FImage: TAIVisionImage;
    FPoints: TMAImagePoints;
    FCommanded, FMeasured, FSides: TMADoubleArray;
    FCommanded3, FMeasured3, FSides3: TMADoubleArray;
    FDepth: TAIDepthMap;
    FUsed3D: Boolean;
    FArmDistance: Double;
    FOnDepth: TMACalDepth;
    FSent: TRect;
    FFit: TMAServoFit;
    FPoseA, FPoseS, FPose3: array of TMADoubleArray;   // por junta: angulo e lado na foto; angulo em 3D
    FReadings: TMAPoseReadings;
    FPoseLeft: Boolean;
    procedure AddPosePhoto;
    procedure FinishPose;
  private
    FOnMove: TMACalMove;
    FOnMoveStatus: TMACalMoveStatus;
    FOnGrab: TMACalGrab;
    FOnChange, FOnStopMotion: TNotifyEvent;
    procedure SetState(AState: TMACalState; ANow: QWord);
    procedure Finish(AOutcome: TMACalOutcome; const AMessage: string);
    procedure DropJob;
    procedure BeginMove(ANow: QWord);
    procedure SendMove(AValue: Double; AState: TMACalState; ANow: QWord);
    procedure PhotoDone(ANow: QWord);
    procedure HandleAnswer(ANow: QWord);
  public
    constructor Create;
    destructor Destroy; override;
    function Start(const ACfg: TMACalConfig; ANow: QWord; out AError: string): Boolean;
    { a mesma conta com os pontos marcados pelo operador, na ordem de APose.Labels.
      AStart = pose do programa; vazio = so mede. Nada e enviado nem movido }
    function MeasurePoints(const APose: TMAPosePlan; const APoints: TMAImagePoints;
      const AStart: TAIRobotJointValues; AWidth, AHeight: Integer; const ADepth: TAIDepthMap;
      out AError: string): Boolean;
    procedure Cancel(const AReason: string);
    procedure Poll(ANow: QWord);
    function Busy: Boolean;
    function Progress: Integer;    // 0..100
    property State: TMACalState read FState;
    property Outcome: TMACalOutcome read FOutcome;
    property Message: string read FMessage;
    property Config: TMACalConfig read FCfg;
    property Image: TAIVisionImage read FImage;
    property Points: TMAImagePoints read FPoints;
    property Commanded: TMADoubleArray read FCommanded;
    property Measured: TMADoubleArray read FMeasured;
    { o resultado veio das distancias do Kinect }
    property Used3D: Boolean read FUsed3D;
    { mm da camera ao pivo na ultima foto; 0 = sem leitura }
    property ArmDistance: Double read FArmDistance;
    property Depth: TAIDepthMap read FDepth;
    property OnDepth: TMACalDepth read FOnDepth write FOnDepth;
    property Misses: Integer read FMisses;
    property Fit: TMAServoFit read FFit;
    property Readings: TMAPoseReadings read FReadings;
    { na foto o braco aponta para a esquerda }
    property PoseLeft: Boolean read FPoseLeft;
    property OnMove: TMACalMove read FOnMove write FOnMove;
    property OnMoveStatus: TMACalMoveStatus read FOnMoveStatus write FOnMoveStatus;
    property OnGrab: TMACalGrab read FOnGrab write FOnGrab;
    property OnStopMotion: TNotifyEvent read FOnStopMotion write FOnStopMotion;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

function BuildMeasurePlan(AModel: TAIRobotModel; AJoint: Integer): TMAMeasurePlan;
{ as juntas que aparecem com a camera de lado, medidas juntas }
function BuildPosePlan(AModel: TAIRobotModel): TMAPosePlan;
{ a correcao que faz o programa mostrar o angulo da foto: so desloca, a escala fica }
function ShiftCorrection(const AOld: TMAServoCorrection; ADiff: Double): TMAServoCorrection;
{ em que ordem o operador marca os pontos: da base para a garra (indices em Labels) }
function ClickOrder(const APose: TMAPosePlan): TMAIntArray;
{ angulo na foto (graus, anti-horario); False se faltou ponto ou estao juntos demais.
  ASide: para que lado o braco aponta na foto, de 1 (direita) a -1 (esquerda) }
function ImageAngle(const APlan: TMAMeasurePlan; const P: TMAImagePoints; AReferenceDeg: Double;
  out AAngle, ASide: Double): Boolean;
{ o mesmo angulo e lado de ImageAngle, medidos em 3D com o mapa de distancias na
  foto (AWidth x AHeight). False se faltou leitura em algum ponto, se o elo nao
  tem o comprimento do perfil ou se o braco aponta para a camera }
function Angle3D(const APlan: TMAMeasurePlan; const P: TMAImagePoints; const ADepth: TAIDepthMap;
  AWidth, AHeight: Integer; AReferenceDeg: Double; out AAngle, ASide, ADistance: Double): Boolean;
{ distancia estimada pelo tamanho do elo na foto do Kinect (mm); 0 = nao deu }
function GuessDistance(const APlan: TMAMeasurePlan; const P: TMAImagePoints; AWidth: Integer): Double;
{ angulo da foto de lado -> angulo da junta no perfil (e a conta inversa e a mesma) }
function SideToJoint(AAngle: Double; ALeft, ARelative: Boolean): Double;
{ sem ASides (camera de cima) vale o sentido que mais se parece com o pedido }
function FitServo(const ACommanded, AImageAngle: TMADoubleArray; ARelative: Boolean;
  const ASides: TMADoubleArray = nil): TMAServoFit;
{ pedaco da foto ampliado para o Google; devolve o retangulo usado }
function CropImage(ASource, ADest: TAIVisionImage; const ACrop: TRect): TRect;
function CalTargets(ACenter, ASpan, AMin, AMax: Double; ACount: Integer): TMADoubleArray;

procedure SaveServoCorrections(const AFile, ASection: string; const C: TMAServoCorrections);
function LoadServoCorrections(const AFile, ASection: string; ACount: Integer): TMAServoCorrections;

implementation

const
  MIN_LINK_PX = 25;
  MAX_FIT_RMS = 3.0;
  MAX_OFFSET = 35;           // acima disto a foto pode estar girada de 90 graus
  PHOTO_TIMEOUT_MS = 8000;
  SKIP_FRAMES = 3;           // quadros guardados pela camera antes de o braco parar
  MAX_RETRIES = 2;
  MAX_POSE_SPREAD = 6;       // fotos da mesma pose, em graus
  MIN_SIDE = 0.12;           // braco a menos de 7 graus da vertical: lado incerto
  CROP_TARGET = 1200;        // lado maior da foto ampliada
  KINECT_FOCAL = 531.15 / 640;   // da camera colorida, em larguras de foto (SDK)
  LINK_TOLERANCE = 0.25;

function Wrap180(A: Double): Double;
begin
  Result := A - 360 * Floor((A + 180) / 360);
end;

function Median(const V: TMADoubleArray): Double;
var A: TMADoubleArray; I, J: Integer; T: Double;
begin
  Result := 0;
  if Length(V) = 0 then Exit;
  A := Copy(V);
  for I := 1 to High(A) do
  begin
    T := A[I]; J := I - 1;
    while (J >= 0) and (A[J] > T) do begin A[J + 1] := A[J]; Dec(J); end;
    A[J + 1] := T;
  end;
  if Odd(Length(A)) then Result := A[Length(A) div 2]
  else Result := (A[Length(A) div 2 - 1] + A[Length(A) div 2]) / 2;
end;

function VLen(const V: TAIRobotVec3): Double;
begin
  Result := Sqrt(Sqr(V.X) + Sqr(V.Y) + Sqr(V.Z));
end;

{ parte de V que nao esta ao longo do eixo }
function Across(const V, Axis: TAIRobotVec3): Double;
var D, L: Double;
begin
  L := VLen(Axis);
  if L < 1e-9 then Exit(0);
  D := (V.X * Axis.X + V.Y * Axis.Y + V.Z * Axis.Z) / L;
  Result := Sqrt(Max(0, Sqr(VLen(V)) - Sqr(D)));
end;

function Parallel(const A, B: TAIRobotVec3): Boolean;
begin
  Result := Abs(A.X * B.X + A.Y * B.Y + A.Z * B.Z) > 0.98 * VLen(A) * VLen(B);
end;

function BuildMeasurePlan(AModel: TAIRobotModel; AJoint: Integer): TMAMeasurePlan;
var
  I, First: Integer; J: TAIRobotJointDef; HasParallel: Boolean; Distal: string;

  function PivotText(K: Integer): string;
  begin
    Result := Format('center of the rotation axis (servo shaft) of arm joint %d of %d, counted from the base ("%s")',
      [K - First + 1, AModel.JointCount - First, AModel.Joints[K].Name]);
  end;

  procedure Add(const AName, AText: string);
  begin
    SetLength(Result.Labels, Length(Result.Labels) + 1);
    Result.Labels[High(Result.Labels)].Name := AName;
    Result.Labels[High(Result.Labels)].Text := AText;
  end;

begin
  Result := Default(TMAMeasurePlan);
  Result.JointIndex := AJoint;
  First := 0;
  if (AModel.JointCount > 0) and (AModel.Joints[0].Kind = jkPrismatic) then First := 1;
  Result.ArmIndex := AJoint - First;
  if (AJoint < First) or (AJoint >= AModel.JointCount) then Exit;
  J := AModel.Joints[AJoint];
  if J.Kind <> jkRevolute then Exit;
  Result.FromAbove := Abs(J.Axis.Z) > 0.98 * VLen(J.Axis);
  { giro em torno do proprio elo (punho rolante) nao muda a foto }
  if not Result.FromAbove and (Abs(J.Axis.Y) <= 0.98 * VLen(J.Axis)) then Exit;
  HasParallel := False;
  for I := First to AJoint - 1 do
    if (AModel.Joints[I].Kind = jkRevolute) and Parallel(AModel.Joints[I].Axis, J.Axis) then HasParallel := True;
  if HasParallel then
  begin
    Result.Relative := (AModel.Joints[AJoint - 1].Kind = jkRevolute) and
      Parallel(AModel.Joints[AJoint - 1].Axis, J.Axis) and (Across(J.Offset, J.Axis) > 1);
    if not Result.Relative then Exit;
  end;
  Distal := '';
  if not (Result.FromAbove and not HasParallel) then
    for I := AJoint + 1 to AModel.JointCount - 1 do
    begin
      if VLen(AModel.Joints[I].Offset) <= 1 then
      begin
        if Parallel(AModel.Joints[I].Axis, J.Axis) then Break;
        Continue;
      end;
      if Across(AModel.Joints[I].Offset, J.Axis) > 1 then Distal := PivotText(I);
      Break;
    end;
  if Distal = '' then
  begin
    if (AJoint = AModel.JointCount - 1) and (Across(AModel.TcpOffset, J.Axis) <= 1) then Exit;
    Distal := 'tip of the gripper, midway between the two fingers';
  end;
  Result.DistalLen := 0;
  for I := AJoint + 1 to AModel.JointCount - 1 do
    if Result.DistalLen <= 1 then Result.DistalLen := Across(AModel.Joints[I].Offset, J.Axis);
  if Result.DistalLen <= 1 then Result.DistalLen := Across(AModel.TcpOffset, J.Axis);
  if Result.Relative then Result.ProximalLen := Across(J.Offset, J.Axis);
  Add('pivot', PivotText(AJoint));
  Add('distal', Distal);
  if Result.Relative then Add('proximal', PivotText(AJoint - 1));
  Result.Supported := True;
end;

function BuildPosePlan(AModel: TAIRobotModel): TMAPosePlan;
var I, J, K, N: Integer; P: TMAMeasurePlan; Pose: TMAPosePlan;

  function LabelOf(const L: TMALabelText): Integer;
  var Q: Integer;
  begin
    for Q := 0 to High(Pose.Labels) do
      if Pose.Labels[Q].Text = L.Text then Exit(Q);
    Result := Length(Pose.Labels);
    SetLength(Pose.Labels, Length(Pose.Labels) + 1);
    Pose.Labels[High(Pose.Labels)] := L;
    if High(Pose.Labels) > 2 then
      Pose.Labels[High(Pose.Labels)].Name := Format('point%d', [Length(Pose.Labels)]);
  end;

begin
  Pose := Default(TMAPosePlan);
  for I := 0 to AModel.JointCount - 1 do
  begin
    P := BuildMeasurePlan(AModel, I);
    if not P.Supported or P.FromAbove then Continue;
    { cada elo parte do anterior: uma junta sem medida quebra a corrente }
    if P.Relative <> (Length(Pose.Joints) > 0) then Break;
    if P.Relative and (Pose.Joints[High(Pose.Joints)].Plan.JointIndex <> I - 1) then Break;
    N := Length(Pose.Joints);
    SetLength(Pose.Joints, N + 1);
    Pose.Joints[N].Plan := P;
  end;
  for J := High(Pose.Joints) downto 0 do
    for K := 0 to 2 do
      if K <= High(Pose.Joints[J].Plan.Labels) then
        Pose.Joints[J].Points[K] := LabelOf(Pose.Joints[J].Plan.Labels[K])
      else
        Pose.Joints[J].Points[K] := -1;
  Result := Pose;
end;

function ShiftCorrection(const AOld: TMAServoCorrection; ADiff: Double): TMAServoCorrection;
begin
  Result := AOld;
  if not Result.Active then begin Result.Scale := 1; Result.Offset := 0; end;
  Result.Active := True;
  Result.Offset := Result.Offset + ADiff;
end;

function ClickOrder(const APose: TMAPosePlan): TMAIntArray;
var I: Integer;
begin
  Result := nil;
  if Length(APose.Joints) = 0 then Exit;
  SetLength(Result, Length(APose.Joints) + 1);
  Result[0] := APose.Joints[0].Points[0];
  for I := 0 to High(APose.Joints) do Result[I + 1] := APose.Joints[I].Points[1];
end;

function ImageAngle(const APlan: TMAMeasurePlan; const P: TMAImagePoints; AReferenceDeg: Double;
  out AAngle, ASide: Double): Boolean;

  function Dir(const A, B: TMAImagePoint; out D: Double): Boolean;
  begin
    Result := A.Found and B.Found and (Hypot(B.X - A.X, B.Y - A.Y) >= MIN_LINK_PX);
    if Result then D := RadToDeg(ArcTan2(A.Y - B.Y, B.X - A.X)) else D := 0;
  end;

var D1, D2: Double;
begin
  AAngle := 0; ASide := 0;
  Result := (Length(P) >= 2) and Dir(P[0], P[1], D1);
  if not Result then Exit;
  if APlan.Relative then
  begin
    Result := (Length(P) >= 3) and Dir(P[2], P[0], D2);
    if not Result then Exit;
    AAngle := Wrap180(D1 - D2);
    ASide := Cos(DegToRad(D2 - AReferenceDeg));
  end
  else
  begin
    AAngle := Wrap180(D1 - AReferenceDeg);
    ASide := Cos(DegToRad(AAngle));
  end;
end;

function Angle3D(const APlan: TMAMeasurePlan; const P: TMAImagePoints; const ADepth: TAIDepthMap;
  AWidth, AHeight: Integer; AReferenceDeg: Double; out AAngle, ASide, ADistance: Double): Boolean;
var V: array[0..2] of TAIRobotVec3; I, N: Integer; HX, HZ, L, A1, A2, S, C, T: Double; U, W: TAIRobotVec3;

  { leitura no centro da articulacao: o grupo mais perto da camera em volta do ponto }
  function DepthNear(AX, AY: Double; out AZ: Double): Boolean;
  const R = 5;
  var X, Y, K, M, CX, CY: Integer; Q: TMADoubleArray; Z: Double;
  begin
    AZ := 0; M := 0;
    CX := Round(AX); CY := Round(AY);
    SetLength(Q, Sqr(2 * R + 1));
    for Y := Max(0, CY - R) to Min(AHeight - 1, CY + R) do
      for X := Max(0, CX - R) to Min(AWidth - 1, CX + R) do
      begin
        Z := ADepth[Y * AWidth + X];
        if Z <= 0 then Continue;
        K := M;
        while (K > 0) and (Q[K - 1] > Z) do begin Q[K] := Q[K - 1]; Dec(K); end;
        Q[K] := Z; Inc(M);
      end;
    Result := M >= 8;
    if not Result then Exit;
    K := M div 10; CX := K;
    while (CX < M - 1) and (Q[CX + 1] <= Q[K] + 25) do Inc(CX);
    Result := CX - K >= 5;
    AZ := Q[(K + CX) div 2];
  end;

  function Diff(const A, B: TAIRobotVec3): TAIRobotVec3;
  begin
    Result := Vec3(B.X - A.X, B.Y - A.Y, B.Z - A.Z);
  end;

  function LengthOk(const A: TAIRobotVec3; AExpected: Double): Boolean;
  begin
    Result := (AExpected > 1) and (Abs(VLen(A) / AExpected - 1) <= LINK_TOLERANCE);
  end;

begin
  AAngle := 0; ASide := 0; ADistance := 0;
  Result := False;
  if APlan.FromAbove or (AWidth <= 0) or (Length(ADepth) <> AWidth * AHeight) then Exit;
  N := 2;
  if APlan.Relative then N := 3;
  if Length(P) < N then Exit;
  S := Sin(DegToRad(AReferenceDeg)); C := Cos(DegToRad(AReferenceDeg));
  for I := 0 to N - 1 do
  begin
    if not P[I].Found or not DepthNear(P[I].X, P[I].Y, V[I].Z) then Exit;
    HX := (P[I].X - AWidth / 2) * V[I].Z / (KINECT_FOCAL * AWidth);
    T := (AHeight / 2 - P[I].Y) * V[I].Z / (KINECT_FOCAL * AWidth);
    { desfaz a inclinacao da camera marcada na referencia }
    V[I].X := HX * C + T * S; V[I].Y := T * C - HX * S;
    if I = 0 then ADistance := V[0].Z;
  end;
  U := Diff(V[0], V[1]);
  if not LengthOk(U, APlan.DistalLen) then Exit;
  if APlan.Relative then
  begin
    W := Diff(V[2], V[0]);
    if not LengthOk(W, APlan.ProximalLen) then Exit;
  end
  else
    W := U;
  { direcao horizontal do plano do braco: dada pelo elo que mais se afasta da vertical }
  HX := W.X; HZ := W.Z;
  if Hypot(U.X, U.Z) > Hypot(HX, HZ) then begin HX := U.X; HZ := U.Z; end;
  L := Hypot(HX, HZ);
  if (L < 1) or (Abs(HX) < 0.3 * L) then Exit;
  { aponta para o lado do primeiro elo, como na foto }
  if (HX * W.X + HZ * W.Z) < 0 then begin HX := -HX; HZ := -HZ; end;
  HX := HX / L; HZ := HZ / L;
  A1 := ArcTan2(W.Y, W.X * HX + W.Z * HZ);
  A2 := ArcTan2(U.Y, U.X * HX + U.Z * HZ);
  if APlan.Relative then AAngle := RadToDeg(A2 - A1) else AAngle := RadToDeg(A2);
  AAngle := Wrap180(AAngle);
  ASide := Cos(A1);
  if HX < 0 then
  begin
    AAngle := SideToJoint(AAngle, True, APlan.Relative);   // a conta inversa e a mesma
    ASide := -ASide;
  end;
  Result := True;
end;

function GuessDistance(const APlan: TMAMeasurePlan; const P: TMAImagePoints; AWidth: Integer): Double;

  function One(A, B: Integer; ALen: Double): Double;
  var D: Double;
  begin
    Result := 0;
    if (A > High(P)) or (B > High(P)) or not P[A].Found or not P[B].Found or (ALen <= 1) then Exit;
    D := Hypot(P[A].X - P[B].X, P[A].Y - P[B].Y);
    if D >= 10 then Result := KINECT_FOCAL * AWidth * ALen / D;
  end;

begin
  Result := One(0, 1, APlan.DistalLen);
  { elo fora de frente parece menor e mais longe: vale o que da a menor distancia }
  if APlan.Relative and (One(0, 2, APlan.ProximalLen) > 0) then
    if Result > 0 then Result := Min(Result, One(0, 2, APlan.ProximalLen))
    else Result := One(0, 2, APlan.ProximalLen);
end;

function SideToJoint(AAngle: Double; ALeft, ARelative: Boolean): Double;
begin
  if not ALeft then Result := AAngle
  else if ARelative then Result := -AAngle
  else Result := Wrap180(180 - AAngle);
end;

function CropImage(ASource, ADest: TAIVisionImage; const ACrop: TRect): TRect;
var
  X, Y, K, W, H, X0, Y0, X1, Y1, D, SW: Integer; S, FX, FY, A, B: Double;
begin
  Result.Left := EnsureRange(ACrop.Left, 0, ASource.Width);
  Result.Top := EnsureRange(ACrop.Top, 0, ASource.Height);
  Result.Right := EnsureRange(ACrop.Right, 0, ASource.Width);
  Result.Bottom := EnsureRange(ACrop.Bottom, 0, ASource.Height);
  if (Result.Right - Result.Left < 32) or (Result.Bottom - Result.Top < 32) then
  begin
    Result.Left := 0; Result.Top := 0; Result.Right := ASource.Width; Result.Bottom := ASource.Height;
    ADest.Assign(ASource);
    Exit;
  end;
  W := Result.Right - Result.Left; H := Result.Bottom - Result.Top;
  S := Max(1, CROP_TARGET / Max(W, H));
  ADest.SetSize(Round(W * S), Round(H * S));
  SW := ASource.Width; D := 0;
  for Y := 0 to ADest.Height - 1 do
  begin
    FY := EnsureRange(Result.Top + (Y + 0.5) * H / ADest.Height - 0.5, 0, ASource.Height - 1);
    Y0 := Trunc(FY); Y1 := Min(Y0 + 1, ASource.Height - 1); FY := FY - Y0;
    for X := 0 to ADest.Width - 1 do
    begin
      FX := EnsureRange(Result.Left + (X + 0.5) * W / ADest.Width - 0.5, 0, SW - 1);
      X0 := Trunc(FX); X1 := Min(X0 + 1, SW - 1); FX := FX - X0;
      for K := 0 to 2 do
      begin
        A := ASource.Data[(Y0 * SW + X0) * 3 + K] * (1 - FX) + ASource.Data[(Y0 * SW + X1) * 3 + K] * FX;
        B := ASource.Data[(Y1 * SW + X0) * 3 + K] * (1 - FX) + ASource.Data[(Y1 * SW + X1) * 3 + K] * FX;
        ADest.Data[D] := Round(A * (1 - FY) + B * FY);
        Inc(D);
      end;
    end;
  end;
end;

function FitServo(const ACommanded, AImageAngle: TMADoubleArray; ARelative: Boolean;
  const ASides: TMADoubleArray): TMAServoFit;
var
  N, I, J, K, BestK, M: Integer; S, BestS: Integer; Cost, Best, A, B, Lim, Sx, Sy, Sxx, Sxy, Mx, My, SE, D: Double;
  R, T, Res: TMADoubleArray; Use: array of Boolean; CMin, CMax, Turn: Double; Known: Boolean;

  procedure Fail(const AMsg: string);
  begin
    Result.Ok := False;
    Result.Error := AMsg;
  end;

begin
  Result := Default(TMAServoFit);
  Result.Scale := 1;
  N := Min(Length(ACommanded), Length(AImageAngle));
  Result.Total := N;
  if N < 4 then begin Fail('Poucas fotos com o braco reconhecido (minimo 4).'); Exit; end;
  SetLength(R, N); SetLength(T, N); SetLength(Res, N); SetLength(Use, N);
  Known := Length(ASides) >= N;
  if Known then
  begin
    { o lado e o mesmo no ensaio inteiro: decide a mediana, nao cada foto }
    D := Median(Copy(ASides, 0, N));
    if Abs(D) < MIN_SIDE then
    begin
      Fail('O braco esta quase na vertical e a foto nao mostra o lado. Incline o ombro e repita.');
      Exit;
    end;
    for I := 0 to N - 1 do R[I] := SideToJoint(AImageAngle[I], D < 0, ARelative);
    { mesma volta para todas: em torno da foto mais central }
    Best := MaxDouble; Turn := R[0];
    for J := 0 to N - 1 do
    begin
      Cost := 0;
      for I := 0 to N - 1 do Cost := Cost + Abs(Wrap180(R[I] - R[J]));
      if Cost < Best then begin Best := Cost; Turn := R[J]; end;
    end;
    Turn := Wrap180(Turn);
    for I := 0 to N - 1 do R[I] := Turn + Wrap180(R[I] - Turn);
  end;
  { a foto pode mostrar o braco virado para o outro lado e a referencia pode ser
    perpendicular: vale o sentido que mais se parece com o pedido }
  Best := MaxDouble; BestS := 1; BestK := 0;
  for S := -1 to 1 do
  begin
    if (S = 0) or Known then Continue;
    for K := 0 to 3 do
    begin
      if ARelative and (K > 0) then Break;
      for I := 0 to N - 1 do
        T[I] := Abs(Wrap180(S * AImageAngle[I] + 90 * K - ACommanded[I]));
      Cost := Median(T);
      if Cost < Best then begin Best := Cost; BestS := S; BestK := K; end;
    end;
  end;
  CMin := ACommanded[0]; CMax := ACommanded[0];
  for I := 0 to N - 1 do
  begin
    if not Known then R[I] := ACommanded[I] + Wrap180(BestS * AImageAngle[I] + 90 * BestK - ACommanded[I]);
    CMin := Min(CMin, ACommanded[I]); CMax := Max(CMax, ACommanded[I]);
  end;
  if CMax - CMin < 20 then begin Fail('O curso do ensaio e curto demais (minimo 20 graus).'); Exit; end;
  { reta resistente a foto ruim: mediana das inclinacoes }
  T := nil;
  for I := 0 to N - 2 do
    for J := I + 1 to N - 1 do
      if Abs(ACommanded[J] - ACommanded[I]) > 1 then
      begin
        SetLength(T, Length(T) + 1);
        T[High(T)] := (R[J] - R[I]) / (ACommanded[J] - ACommanded[I]);
      end;
  A := Median(T);
  SetLength(T, N);
  for I := 0 to N - 1 do T[I] := R[I] - A * ACommanded[I];
  B := Median(T);
  for I := 0 to N - 1 do Res[I] := Abs(R[I] - A * ACommanded[I] - B);
  Lim := Max(3, 3 * 1.4826 * Median(Res));
  M := 0; Sx := 0; Sy := 0;
  CMin := MaxDouble; CMax := -MaxDouble;
  for I := 0 to N - 1 do
  begin
    Use[I] := Res[I] <= Lim;
    if not Use[I] then Continue;
    Inc(M); Sx := Sx + ACommanded[I]; Sy := Sy + R[I];
    CMin := Min(CMin, ACommanded[I]); CMax := Max(CMax, ACommanded[I]);
  end;
  Result.Used := M;
  if (M < 4) or (M * 10 < N * 6) or (CMax - CMin < 20) then
  begin
    Fail('As fotos nao concordam entre si. Melhore a luz e o enquadramento e repita.');
    Exit;
  end;
  Mx := Sx / M; My := Sy / M; Sxx := 0; Sxy := 0;
  for I := 0 to N - 1 do
    if Use[I] then
    begin
      Sxx := Sxx + Sqr(ACommanded[I] - Mx);
      Sxy := Sxy + (ACommanded[I] - Mx) * (R[I] - My);
      D := Abs(R[I] - ACommanded[I]);
      Result.MeanBefore := Result.MeanBefore + D / M;
      Result.MaxBefore := Max(Result.MaxBefore, D);
    end;
  A := Sxy / Sxx; B := My - A * Mx;
  D := 0;
  for I := 0 to N - 1 do if Use[I] then D := D + Sqr(R[I] - A * ACommanded[I] - B);
  SE := Sqrt(D / Max(1, M - 2) / Sxx);
  { escala que nao se distingue do ruido fica em 1: nao extrapola o ruido ate o fim do curso }
  if Abs(Abs(A) - 1) <= 2 * SE then
  begin
    if A < 0 then A := -1 else A := 1;
    B := My - A * Mx;
    D := 0;
    for I := 0 to N - 1 do if Use[I] then D := D + Sqr(R[I] - A * ACommanded[I] - B);
  end;
  Result.Scale := A; Result.Offset := B; Result.Rms := Sqrt(D / M);
  if Result.Rms > MAX_FIT_RMS then
    Fail('As fotos nao concordam entre si. Melhore a luz e o enquadramento e repita.')
  else if (Abs(A) < 0.7) or (Abs(A) > 1.3) or (not Known and (A < 0)) then
    Fail('O braco nao acompanhou os angulos pedidos. Confira a junta escolhida e a posicao da camera.')
  else if not Known and (Abs(My - Mx) > MAX_OFFSET) then
    Fail('A diferenca passa de 35 graus. Confira a camera, a linha de referencia e a montagem do servo.')
  else
    Result.Ok := True;
end;

function CalTargets(ACenter, ASpan, AMin, AMax: Double; ACount: Integer): TMADoubleArray;
var I: Integer; C, H: Double;
begin
  Result := nil;
  ACount := Max(2, ACount);
  H := Min(ASpan, AMax - AMin) / 2;
  C := EnsureRange(ACenter, AMin + H, AMax - H);
  SetLength(Result, ACount);
  { sempre no mesmo sentido, para a folga do servo nao entrar na conta }
  for I := 0 to ACount - 1 do Result[I] := Round((C - H + 2 * H * I / (ACount - 1)) * 10) / 10;
end;

procedure SaveServoCorrections(const AFile, ASection: string; const C: TMAServoCorrections);
var Ini: TIniFile; I: Integer; F: TFormatSettings;
begin
  F := DefaultFormatSettings; F.DecimalSeparator := '.';
  ForceDirectories(ExtractFileDir(AFile));
  Ini := TIniFile.Create(AFile);
  try
    Ini.EraseSection(ASection);
    for I := 0 to High(C) do
      if C[I].Active then
      begin
        Ini.WriteString(ASection, Format('escala%d', [I + 1]), FloatToStrF(C[I].Scale, ffFixed, 12, 6, F));
        Ini.WriteString(ASection, Format('ajuste%d', [I + 1]), FloatToStrF(C[I].Offset, ffFixed, 12, 4, F));
      end;
  finally Ini.Free; end;
end;

function LoadServoCorrections(const AFile, ASection: string; ACount: Integer): TMAServoCorrections;
var Ini: TIniFile; I: Integer; F: TFormatSettings; S, O: Double;
begin
  Result := nil;
  SetLength(Result, Max(0, ACount));
  for I := 0 to High(Result) do Result[I].Scale := 1;
  if not FileExists(AFile) then Exit;
  F := DefaultFormatSettings; F.DecimalSeparator := '.';
  Ini := TIniFile.Create(AFile);
  try
    for I := 0 to High(Result) do
      { arquivo editado ou estragado nao vira movimento: fora da faixa, sem correcao }
      if TryStrToFloat(Ini.ReadString(ASection, Format('escala%d', [I + 1]), ''), S, F) and
        TryStrToFloat(Ini.ReadString(ASection, Format('ajuste%d', [I + 1]), ''), O, F) and
        (Abs(S) >= 0.7) and (Abs(S) <= 1.3) and (Abs(O) <= 270) then
      begin
        Result[I].Active := True; Result[I].Scale := S; Result[I].Offset := O;
      end;
  finally Ini.Free; end;
end;

{ ---------------- execucao ---------------- }

constructor TMAServoCalibrator.Create;
begin
  inherited Create;
  FImage := TAIVisionImage.Create(0, 0);
end;

destructor TMAServoCalibrator.Destroy;
begin
  DropJob;
  FImage.Free;
  inherited Destroy;
end;

procedure TMAServoCalibrator.DropJob;
begin
  if FJob <> nil then FJob.Release;
  FJob := nil;
end;

function TMAServoCalibrator.Busy: Boolean;
begin
  Result := FState <> csIdle;
end;

function TMAServoCalibrator.Progress: Integer;
begin
  if FOutcome = coDone then Exit(100);
  if Length(FCfg.Pose.Joints) > 0 then Exit(EnsureRange(100 * FPhoto div Max(1, FCfg.Photos), 0, 99));
  if FCfg.ProbeOnly or (Length(FTargets) = 0) then Exit(0);
  Result := EnsureRange(Round(100 * (FPos * FCfg.Photos + FPhoto) / (Length(FTargets) * FCfg.Photos)), 0, 99);
end;

procedure TMAServoCalibrator.SetState(AState: TMACalState; ANow: QWord);
begin
  FState := AState;
  FSince := ANow;
  if Assigned(FOnChange) then FOnChange(Self);
end;

procedure TMAServoCalibrator.Finish(AOutcome: TMACalOutcome; const AMessage: string);
begin
  DropJob;
  FCfg.Key := '';
  FOutcome := AOutcome;
  FMessage := AMessage;
  FState := csIdle;
  if Assigned(FOnChange) then FOnChange(Self);
end;

function TMAServoCalibrator.Start(const ACfg: TMACalConfig; ANow: QWord; out AError: string): Boolean;
begin
  Result := False;
  AError := '';
  if Busy then begin AError := 'A calibracao ja esta em andamento.'; Exit; end;
  if not ACfg.Plan.Supported then begin AError := 'Esta junta nao pode ser medida pela foto.'; Exit; end;
  if not ACfg.LocalOnly and not ACfg.UseChatGPT and (Trim(ACfg.Key) = '') then begin AError := 'Digite a sua chave da API.'; Exit; end;
  if not ACfg.LocalOnly and (not ACfg.UseChatGPT or (Trim(ACfg.Model) <> '')) and not ChatGPTValidModel(ACfg.Model) then
  begin
    AError := 'Nome de modelo invalido.';
    Exit;
  end;
  if not ACfg.ProbeOnly and ((ACfg.Positions < 3) or (ACfg.Photos < 1) or
    (ACfg.Positions * ACfg.Photos < 4) or (ACfg.Plan.JointIndex > High(ACfg.StartPose))) then
  begin
    AError := 'Use pelo menos 3 posicoes e 4 fotos no total.';
    Exit;
  end;
  FCfg := ACfg;
  if FCfg.LocalOnly then FCfg.ProbeOnly := True;
  if not FCfg.ProbeOnly or FCfg.LocalOnly then FCfg.Pose := Default(TMAPosePlan);
  FReadings := nil; FPoseLeft := False;
  FPoseA := nil; FPoseS := nil; FPose3 := nil;
  if Length(FCfg.Pose.Joints) > 0 then
  begin
    FCfg.Photos := Max(1, FCfg.Photos);
    FCfg.Plan := FCfg.Pose.Joints[High(FCfg.Pose.Joints)].Plan;
    FCfg.Plan.Labels := FCfg.Pose.Labels;
    SetLength(FPoseA, Length(FCfg.Pose.Joints));
    SetLength(FPoseS, Length(FCfg.Pose.Joints));
    SetLength(FPose3, Length(FCfg.Pose.Joints));
  end;
  FOutcome := coNone; FMessage := '';
  FPos := 0; FPhoto := 0; FFrames := 0; FRetries := 0; FMisses := 0; FAsked := 0;
  FCommanded := nil; FMeasured := nil; FSides := nil; FPoints := nil;
  FCommanded3 := nil; FMeasured3 := nil; FSides3 := nil; FDepth := nil;
  FUsed3D := False; FArmDistance := 0;
  FFit := Default(TMAServoFit);
  FTargets := nil;
  if FCfg.ProbeOnly then
    SetState(csPhoto, ANow)
  else
  begin
    FTargets := CalTargets(FCfg.StartPose[FCfg.Plan.JointIndex], FCfg.SpanDeg, FCfg.MinValue, FCfg.MaxValue, FCfg.Positions);
    BeginMove(ANow);
  end;
  Result := Busy;
  if not Result then AError := FMessage;
end;

function TMAServoCalibrator.MeasurePoints(const APose: TMAPosePlan; const APoints: TMAImagePoints;
  const AStart: TAIRobotJointValues; AWidth, AHeight: Integer; const ADepth: TAIDepthMap;
  out AError: string): Boolean;
var I: Integer;
begin
  Result := False;
  AError := '';
  if Busy then begin AError := 'A calibracao ja esta em andamento.'; Exit; end;
  FReadings := nil;
  if (Length(APose.Joints) = 0) or (Length(APoints) <> Length(APose.Labels)) then
  begin
    AError := 'Este braco nao pode ser medido pela foto.';
    Exit;
  end;
  FCfg := Default(TMACalConfig);
  FCfg.Pose := APose;
  FCfg.Plan := APose.Joints[High(APose.Joints)].Plan;
  FCfg.Plan.Labels := APose.Labels;
  FCfg.StartPose := Copy(AStart);
  FCfg.Photos := 1; FCfg.ProbeOnly := True; FCfg.LocalOnly := True;
  FPoints := Copy(APoints);
  FDepth := Copy(ADepth);
  FImage.SetSize(AWidth, AHeight);
  FPoseLeft := False; FArmDistance := 0; FUsed3D := False;
  FPoseA := nil; FPoseS := nil; FPose3 := nil;
  SetLength(FPoseA, Length(APose.Joints));
  SetLength(FPoseS, Length(APose.Joints));
  SetLength(FPose3, Length(APose.Joints));
  AddPosePhoto;
  for I := 0 to High(FPoseA) do
    if Length(FPoseA[I]) = 0 then
    begin
      AError := 'Dois pontos ficaram perto demais. Aproxime a camera do braco e marque de novo.';
      Exit;
    end;
  FinishPose;
  Result := FOutcome = coDone;
  if not Result then AError := FMessage;
end;

procedure TMAServoCalibrator.Cancel(const AReason: string);
var WasMoving: Boolean;
begin
  if not Busy then Exit;
  WasMoving := FState in [csMove, csReturn];
  Finish(coCancelled, AReason);
  if WasMoving and Assigned(FOnStopMotion) then FOnStopMotion(Self);
end;

procedure TMAServoCalibrator.SendMove(AValue: Double; AState: TMACalState; ANow: QWord);
var P: TAIRobotJointValues; Err: string;
begin
  P := Copy(FCfg.StartPose);
  P[FCfg.Plan.JointIndex] := AValue;
  Err := '';
  if not Assigned(FOnMove) or not FOnMove(P, FCfg.Speed, FMoveId, Err) then
    Finish(coFailed, Err)
  else
    SetState(AState, ANow);
end;

procedure TMAServoCalibrator.BeginMove(ANow: QWord);
begin
  FPhoto := 0;
  SendMove(FTargets[FPos], csMove, ANow);
end;

procedure TMAServoCalibrator.PhotoDone(ANow: QWord);
begin
  FRetries := 0;
  FFrames := 0;
  Inc(FPhoto);
  if FPhoto < FCfg.Photos then begin SetState(csPhoto, ANow); Exit; end;
  Inc(FPos);
  if FPos <= High(FTargets) then BeginMove(ANow)
  else
  begin
    { 3D so quando quase todas as fotos tem distancia: nao mistura as duas medidas }
    FUsed3D := (Length(FMeasured3) >= 4) and (Length(FMeasured3) * 5 >= Length(FMeasured) * 4);
    if FUsed3D then
    begin
      FFit := FitServo(FCommanded3, FMeasured3, FCfg.Plan.Relative, FSides3);
      FUsed3D := FFit.Ok;
    end;
    if FUsed3D then
    else if FCfg.Plan.FromAbove then FFit := FitServo(FCommanded, FMeasured, FCfg.Plan.Relative)
    else FFit := FitServo(FCommanded, FMeasured, FCfg.Plan.Relative, FSides);
    SendMove(FCfg.StartPose[FCfg.Plan.JointIndex], csReturn, ANow);
  end;
end;

procedure TMAServoCalibrator.AddPosePhoto;
var I, K: Integer; Q: TMAImagePoints; A, Side, A3, S3, D: Double;

  procedure Push(var V: TMADoubleArray; X: Double);
  begin
    SetLength(V, Length(V) + 1);
    V[High(V)] := X;
  end;

begin
  for I := 0 to High(FCfg.Pose.Joints) do
  begin
    SetLength(Q, 3);
    for K := 0 to 2 do
    begin
      Q[K] := Default(TMAImagePoint);
      if (FCfg.Pose.Joints[I].Points[K] >= 0) and (FCfg.Pose.Joints[I].Points[K] <= High(FPoints)) then
        Q[K] := FPoints[FCfg.Pose.Joints[I].Points[K]];
    end;
    if not ImageAngle(FCfg.Pose.Joints[I].Plan, Q, FCfg.ReferenceDeg, A, Side) then Continue;
    Push(FPoseA[I], A); Push(FPoseS[I], Side);
    if Angle3D(FCfg.Pose.Joints[I].Plan, Q, FDepth, FImage.Width, FImage.Height, FCfg.ReferenceDeg, A3, S3, D) then
    begin
      Push(FPose3[I], A3);
      FArmDistance := D;
    end;
  end;
end;

procedure TMAServoCalibrator.FinishPose;
var I, K, N3, Seen: Integer; Side, CostL, CostR: Double; Use3: Boolean; V, Dif: TMADoubleArray; Msg: string;

  function Expected(J: Integer): Double;
  begin
    Result := 0;
    if FCfg.Pose.Joints[J].Plan.JointIndex <= High(FCfg.StartPose) then
      Result := FCfg.StartPose[FCfg.Pose.Joints[J].Plan.JointIndex];
  end;

  function Off(J: Integer; X: Double; ALeft: Boolean): Double;
  begin
    Result := Wrap180(SideToJoint(X, ALeft, FCfg.Pose.Joints[J].Plan.Relative) - Expected(J));
  end;

begin
  Seen := 0; N3 := 0; Side := 0; CostL := 0; CostR := 0;
  for I := 0 to High(FPoseA) do
  begin
    { metade das fotos ou mais }
    if (Length(FPoseA[I]) = 0) or (Length(FPoseA[I]) * 2 < FCfg.Photos) then Continue;
    if Seen = 0 then Side := Median(FPoseS[I]);
    Inc(Seen);
    if Length(FPose3[I]) = Length(FPoseA[I]) then Inc(N3);
    CostL := CostL + Abs(Off(I, Median(FPoseA[I]), True));
    CostR := CostR + Abs(Off(I, Median(FPoseA[I]), False));
  end;
  if Seen = 0 then
  begin
    Finish(coFailed, 'O braco nao foi reconhecido na foto. Ajuste a camera e a luz.');
    Exit;
  end;
  Use3 := N3 = Seen;
  FUsed3D := Use3;
  { quase na vertical a foto nao mostra o lado: vale o que combina com o programa }
  if Abs(Side) >= MIN_SIDE then FPoseLeft := Side < 0
  else if Length(FCfg.StartPose) > 0 then FPoseLeft := CostL < CostR
  else
  begin
    Finish(coFailed, 'O braco esta quase na vertical e a foto nao mostra o lado. Incline o ombro e repita.');
    Exit;
  end;
  Msg := '';
  SetLength(FReadings, Length(FPoseA));
  for I := 0 to High(FReadings) do
  begin
    FReadings[I] := Default(TMAPoseReading);
    FReadings[I].JointIndex := FCfg.Pose.Joints[I].Plan.JointIndex;
    FReadings[I].ArmIndex := FCfg.Pose.Joints[I].Plan.ArmIndex;
    FReadings[I].Expected := Expected(I);
    if (Length(FPoseA[I]) = 0) or (Length(FPoseA[I]) * 2 < FCfg.Photos) then Continue;
    FReadings[I].Found := True;
    if Use3 then V := FPose3[I] else V := FPoseA[I];
    SetLength(Dif, Length(V));
    for K := 0 to High(V) do Dif[K] := Off(I, V[K], FPoseLeft);
    { em volta da primeira foto: perto de 180 graus o sinal troca }
    for K := 1 to High(Dif) do Dif[K] := Dif[0] + Wrap180(Dif[K] - Dif[0]);
    FReadings[I].Diff := Wrap180(Median(Dif));
    FReadings[I].Real := FReadings[I].Expected + FReadings[I].Diff;
    FReadings[I].Spread := MaxValue(Dif) - MinValue(Dif);
    if FReadings[I].Spread > MAX_POSE_SPREAD then
      Msg := 'As fotos nao concordam entre si. Melhore a luz e o enquadramento e repita.'
    else if (Msg = '') and (Length(FCfg.StartPose) > 0) and (Abs(FReadings[I].Diff) > MAX_OFFSET) then
      Msg := 'A diferenca passa de 35 graus. Confira a camera, a linha de referencia e a montagem do servo.';
  end;
  if Msg <> '' then Finish(coFailed, Msg) else Finish(coDone, '');
end;

procedure TMAServoCalibrator.HandleAnswer(ANow: QWord);
var A, Side, D: Double; Err: string; Kind: TMAGeminiFailure; I: Integer;
begin
  Kind := FJob.Failure; Err := FJob.Error;
  if Kind = gfNone then
  begin
    { do pedaco ampliado para a foto inteira }
    FPoints := Copy(FJob.Points);
    for I := 0 to High(FPoints) do
    begin
      FPoints[I].X := FSent.Left + FPoints[I].X;
      FPoints[I].Y := FSent.Top + FPoints[I].Y;
    end;
  end;
  DropJob;
  if Kind = gfFatal then begin Finish(coFailed, Err); Exit; end;
  if Kind = gfRetry then
  begin
    Inc(FRetries);
    if FRetries > MAX_RETRIES then Finish(coFailed, Err)
    else begin FFrames := 0; SetState(csSettle, ANow); end;
    Exit;
  end;
  if Length(FCfg.Pose.Joints) > 0 then
  begin
    AddPosePhoto;
    FRetries := 0; FFrames := 0;
    Inc(FPhoto);
    if FPhoto < FCfg.Photos then SetState(csPhoto, ANow) else FinishPose;
    Exit;
  end;
  if FCfg.ProbeOnly then
  begin
    FUsed3D := Angle3D(FCfg.Plan, FPoints, FDepth, FImage.Width, FImage.Height, FCfg.ReferenceDeg, A, Side, FArmDistance);
    if ImageAngle(FCfg.Plan, FPoints, FCfg.ReferenceDeg, A, Side) then Finish(coDone, '')
    else Finish(coFailed, 'O braco nao foi reconhecido na foto. Ajuste a camera e a luz.');
    Exit;
  end;
  Inc(FAsked);
  if ImageAngle(FCfg.Plan, FPoints, FCfg.ReferenceDeg, A, Side) then
  begin
    SetLength(FSides, Length(FSides) + 1);
    FSides[High(FSides)] := Side;
    SetLength(FCommanded, Length(FCommanded) + 1);
    SetLength(FMeasured, Length(FMeasured) + 1);
    FCommanded[High(FCommanded)] := FTargets[FPos];
    FMeasured[High(FMeasured)] := A;
    if Angle3D(FCfg.Plan, FPoints, FDepth, FImage.Width, FImage.Height, FCfg.ReferenceDeg, A, Side, D) then
    begin
      FArmDistance := D;
      SetLength(FCommanded3, Length(FCommanded3) + 1);
      SetLength(FMeasured3, Length(FMeasured3) + 1);
      SetLength(FSides3, Length(FSides3) + 1);
      FCommanded3[High(FCommanded3)] := FTargets[FPos];
      FMeasured3[High(FMeasured3)] := A;
      FSides3[High(FSides3)] := Side;
    end;
  end
  else
  begin
    Inc(FMisses);
    if FMisses * 2 > Length(FTargets) * FCfg.Photos then
    begin
      Finish(coFailed, 'O braco nao foi reconhecido em metade das fotos. Ajuste a camera e a luz.');
      Exit;
    end;
  end;
  PhotoDone(ANow);
end;

procedure TMAServoCalibrator.Poll(ANow: QWord);
var Msg: string; St: TAIRobotCommandStatus; Part: TAIVisionImage;
begin
  case FState of
    csMove, csReturn:
      begin
        Msg := '';
        St := rcsFailed;
        if Assigned(FOnMoveStatus) then St := FOnMoveStatus(FMoveId, Msg);
        case St of
          rcsCompleted:
            if FState = csMove then begin FFrames := 0; SetState(csSettle, ANow); end
            else if FFit.Ok then Finish(coDone, '')
            else Finish(coFailed, FFit.Error);
          rcsRejected, rcsFailed, rcsCancelled:
            begin
              if Msg = '' then Msg := 'O movimento foi interrompido.';
              Finish(coFailed, Msg);
            end;
        end;
      end;
    csSettle:
      if ANow - FSince >= QWord(FCfg.SettleMs) then SetState(csPhoto, ANow);
    csPhoto:
      begin
        if Assigned(FOnGrab) and FOnGrab(FImage) then
        begin
          Inc(FFrames);
          if FFrames > SKIP_FRAMES then
          begin
            FPoints := nil;
            FDepth := nil;
            if not Assigned(FOnDepth) or not FOnDepth(FDepth) then FDepth := nil;
            if FCfg.LocalOnly then begin Finish(coDone, ''); Exit; end;
            Part := TAIVisionImage.Create(0, 0);
            try
              FSent := CropImage(FImage, Part, FCfg.Crop);
              if FCfg.UseChatGPT then
                FJob := StartChatGPTVisionJob(FCfg.Key, FCfg.Model, FCfg.ProviderKind, Part, FCfg.Plan.Labels,
                  FSent.Right - FSent.Left, FSent.Bottom - FSent.Top)
              else
                FJob := StartGeminiJob(FCfg.Key, FCfg.Model, Part, FCfg.Plan.Labels,
                  FSent.Right - FSent.Left, FSent.Bottom - FSent.Top);
            finally Part.Free; end;
            SetState(csLocate, ANow);
            Exit;
          end;
        end;
        if ANow - FSince > PHOTO_TIMEOUT_MS then Finish(coFailed, 'A camera nao mandou imagem nova.');
      end;
    csLocate:
      if (FJob <> nil) and FJob.Done then HandleAnswer(ANow);
  end;
end;

end.
