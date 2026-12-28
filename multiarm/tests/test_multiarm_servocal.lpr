program test_multiarm_servocal;

{ MultiArm - calibracao dos servos pela camera, sem camera, internet ou porta:
  pedido e resposta do Google, angulo na foto, reta, correcao no driver Doctor. }

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Types, Classes, SysUtils, Math, fpjson, jsonparser, airobot_model, airobot_driver, airobot_objects,
  multiarm_catalog, multiarm_protocol, multiarm_serialdriver, multiarm_gemini, multiarm_servocal, multiarm_movecheck, multiarm_video, multiarm_guard, multiarm_vision,
  aillmproviders;

var
  Passed: Integer;

procedure Check(B: Boolean; const Msg: string);
begin
  if not B then begin Writeln('FAIL: ', Msg); Halt(1); end;
  Inc(Passed);
end;

type
  { Doctor de mentira: confirma cada linha na hora }
  TAckLink = class(TMALink)
  public
    Opened: Boolean; Sent: TStringList; Pending: Integer;
    constructor Create;
    destructor Destroy; override;
    function Open(out AError: string): Boolean; override;
    procedure Close; override;
    function IsOpen: Boolean; override;
    function Send(const AData: string; out AError: string): Boolean; override;
    procedure Poll; override;
    function Describe: string; override;
  end;

  THost = class
  public
    D: TMADoctorDriver;
    Stops, Grabs: Integer;
    CamOff: Boolean;
    function Move(const APose: TAIRobotJointValues; ASpeed: Double; out AId: Int64; out AError: string): Boolean;
    function MoveStatus(AId: Int64; out AMessage: string): TAIRobotCommandStatus;
    function Grab(AImage: TAIVisionImage): Boolean;
    procedure StopMotion(Sender: TObject);
  end;

constructor TAckLink.Create;
begin
  inherited Create;
  Sent := TStringList.Create;
end;

destructor TAckLink.Destroy;
begin
  Sent.Free;
  inherited Destroy;
end;

function TAckLink.Open(out AError: string): Boolean;
begin
  AError := ''; Opened := True; Result := True;
end;

procedure TAckLink.Close;
begin
  Opened := False;
end;

function TAckLink.IsOpen: Boolean;
begin
  Result := Opened;
end;

function TAckLink.Send(const AData: string; out AError: string): Boolean;
begin
  AError := ''; Sent.Add(Trim(AData)); Inc(Pending); Result := True;
end;

procedure TAckLink.Poll;
begin
  if Pending > 0 then begin Dec(Pending); OnData('flgComando=false'#10); end;
end;

function TAckLink.Describe: string;
begin
  Result := 'teste';
end;

function THost.Move(const APose: TAIRobotJointValues; ASpeed: Double; out AId: Int64; out AError: string): Boolean;
var Info: TAIRobotCommandInfo;
begin
  AId := D.MoveJoints(APose, ASpeed);
  Result := D.CommandInfo(AId, Info) and (Info.Status <> rcsRejected);
  AError := Info.Message;
end;

function THost.MoveStatus(AId: Int64; out AMessage: string): TAIRobotCommandStatus;
var Info: TAIRobotCommandInfo;
begin
  AMessage := '';
  Result := rcsFailed;
  if not D.CommandInfo(AId, Info) then Exit;
  AMessage := Info.Message;
  Result := Info.Status;
end;

function THost.Grab(AImage: TAIVisionImage): Boolean;
begin
  Inc(Grabs);
  if CamOff then Exit(False);
  AImage.SetSize(640, 480);
  Result := True;
end;

procedure THost.StopMotion(Sender: TObject);
begin
  Inc(Stops);
  D.Stop;
end;

var
  Link: TAckLink;
  FakeStatus: Integer = 200;
  FakeHide: Boolean = False;
  FakeCalls: Integer = 0;
  LastKey, LastURL: string;
  LastBody: RawByteString;
  { erro de verdade do servo do cotovelo simulado: real = 0,95 * pedido - 8 }
  TrueScale: Double = 0.95;
  TrueOffset: Double = -8;

{ ultimo angulo de servo mandado para o eixo }
function ServoSent(AAxis: Integer): Integer;
var I: Integer; P: string;
begin
  Result := 90;
  P := Format('MOVESERVO=%d,', [AAxis]);
  for I := 0 to Link.Sent.Count - 1 do
    if Pos(P, Link.Sent[I]) = 1 then Result := StrToInt(Copy(Link.Sent[I], Length(P) + 1, 9));
end;

function PointJSON(const AName: string; X, Y: Double): string;
begin
  Result := Format('{\"point\": [%d, %d], \"label\": \"%s\"}', [Round(Y / 480 * 1000), Round(X / 640 * 1000), AName]);
end;

{ o "Google": enxerga o braco de lado conforme o servo mandado }
function FakePost(const AURL, AKey: string; const ABody: RawByteString;
  out AResponse: RawByteString; out AStatus: Integer; out AError: string): Boolean;
var A1, A2, X, Y, X2, Y2: Double; S: string;
begin
  AError := ''; Result := True;
  Inc(FakeCalls);
  LastKey := AKey; LastURL := AURL; LastBody := ABody;
  UniqueString(LastKey); UniqueString(LastURL); UniqueString(LastBody);
  AStatus := FakeStatus;
  if FakeStatus <> 200 then
  begin
    AResponse := '{"error":{"message":"chave ' + AKey + ' recusada"}}';
    Exit;
  end;
  if FakeHide then S := '[]'
  else
  begin
    A1 := DegToRad(ServoSent(2) - 90);
    A2 := A1 + DegToRad(TrueScale * (ServoSent(3) - 90) + TrueOffset);
    X := 250 + 130 * Cos(A1); Y := 300 - 130 * Sin(A1);
    X2 := X + 150 * Cos(A2); Y2 := Y - 150 * Sin(A2);
    S := '[' + PointJSON('proximal', 250, 300) + ',' + PointJSON('pivot', X, Y) + ',' + PointJSON('distal', X2, Y2) + ']';
  end;
  AResponse := '{"candidates":[{"content":{"parts":[{"text":"```json\n' + S + '\n```"}]}}]}';
end;

procedure TestPlan;
var M: TAIRobotModel; P: TMAMeasurePlan;
begin
  M := TAIRobotModel.Create;
  try
    BuildCatalogModel(CatalogIndexOf('doctor.robo01'), M);
    Check(not BuildMeasurePlan(M, 0).Supported, 'esteira nao e servo');
    P := BuildMeasurePlan(M, 1);
    Check(P.Supported and P.FromAbove and not P.Relative and (P.ArmIndex = 0) and (Length(P.Labels) = 2), 'base: camera de cima');
    P := BuildMeasurePlan(M, 2);
    Check(P.Supported and not P.FromAbove and not P.Relative and (Length(P.Labels) = 2), 'ombro: camera de lado');
    P := BuildMeasurePlan(M, 3);
    Check(P.Supported and P.Relative and (Length(P.Labels) = 3) and (P.ArmIndex = 2), 'cotovelo: angulo entre os elos');
    BuildCatalogModel(CatalogIndexOf('generic.articulated6'), M);
    Check(not BuildMeasurePlan(M, 5).Supported and not BuildMeasurePlan(M, 3).Supported, 'giro no proprio elo nao aparece na foto');
  finally M.Free; end;
end;

procedure TestFit;
var C, G: TMADoubleArray; I: Integer; F: TMAServoFit;

  procedure Make(A, B: Double; Sign, Turn: Integer; Noise: Double);
  var K: Integer;
  begin
    SetLength(C, 10); SetLength(G, 10);
    for K := 0 to 9 do
    begin
      C[K] := -30 + 15 * (K div 2);
      G[K] := Sign * (A * C[K] + B - Turn) + Noise * IfThen(Odd(K), 1, -1);
    end;
  end;

begin
  Make(0.95, -8, 1, 0, 0);
  F := FitServo(C, G, True);
  Check(F.Ok and SameValue(F.Scale, 0.95, 1e-6) and SameValue(F.Offset, -8, 1e-6), 'reta exata');
  Make(1.04, 5, -1, 180, 0);
  F := FitServo(C, G, False);
  Check(F.Ok and SameValue(F.Scale, 1.04, 1e-6) and SameValue(F.Offset, 5, 1e-6), 'braco virado para o outro lado');
  Make(1, 6, 1, 90, 1);
  F := FitServo(C, G, False);
  Check(F.Ok and SameValue(F.Offset, 6, 0.2) and SameValue(F.Scale, 1, 0.02), 'referencia perpendicular');
  Make(1, 6, 1, 0, 0.5);
  G[4] := 80; G[7] := -120;
  F := FitServo(C, G, True);
  Check(F.Ok and (F.Used = 8) and SameValue(F.Offset, 6, 0.6), 'duas fotos erradas sao descartadas');
  Make(1, 6, 1, 0, 0);
  for I := 0 to 9 do G[I] := 10;
  Check(not FitServo(C, G, True).Ok, 'braco parado nao vira calibracao');
  Make(1, 0, 1, 0, 12);
  Check(not FitServo(C, G, True).Ok, 'fotos que discordam sao recusadas');
  Make(1, 0, 1, 0, 0);
  SetLength(C, 3);
  Check(not FitServo(C, G, True).Ok, 'poucas fotos');
  C := CalTargets(-90, 60, -90, 90, 5);
  Check((Length(C) = 5) and SameValue(C[0], -90) and SameValue(C[4], -30), 'ensaio fica dentro do limite da junta');
end;

{ camera de lado: o angulo real sai da foto, mesmo com o servo invertido }
procedure TestSide;
var P: TMAMeasurePlan; Pt: TMAImagePoints; A, S: Double; C, G, D: TMADoubleArray; F: TMAServoFit; I: Integer;
  Src, Dst: TAIVisionImage; R: TRect;

  procedure Pto(K: Integer; X, Y: Double);
  begin
    Pt[K].Found := True; Pt[K].X := X; Pt[K].Y := Y;
  end;

  { real = A * servo + B, visto da direita (Left=False) ou da esquerda }
  procedure Make(AScale, AOff: Double; ALeft, ARel: Boolean);
  var K: Integer; V: Double;
  begin
    SetLength(C, 10); SetLength(G, 10); SetLength(D, 10);
    for K := 0 to 9 do
    begin
      C[K] := -30 + 15 * (K div 2);
      V := AScale * C[K] + AOff;
      G[K] := SideToJoint(V, ALeft, ARel);
      if ARel then D[K] := IfThen(ALeft, -0.8, 0.8) else D[K] := Cos(DegToRad(G[K]));
    end;
  end;

begin
  { pontos medidos na foto do Kinect de 22/12/2026, com o braco virado para a esquerda }
  SetLength(Pt, 3);
  Pto(0, 160 + 290 / 4, 170 + 100 / 4); Pto(1, 160 + 45 / 4, 170 + 350 / 4); Pto(2, 160 + 495 / 4, 170 + 262 / 4);
  P := Default(TMAMeasurePlan); P.Relative := True;
  Check(ImageAngle(P, Pt, 0, A, S) and (S < 0) and SameValue(SideToJoint(A, S < 0, True), -84, 1.5), 'foto real: cotovelo 84 graus para baixo');
  Pt[1] := Pt[0]; Pt[0] := Pt[2]; P.Relative := False;
  Check(ImageAngle(P, Pt, 0, A, S) and (S < 0) and SameValue(SideToJoint(A, S < 0, False), 38, 1.5), 'foto real: ombro 38 graus acima da horizontal');
  Make(0.97, 12, False, False); F := FitServo(C, G, False, D);
  Check(F.Ok and SameValue(F.Scale, 0.97, 1e-6) and SameValue(F.Offset, 12, 1e-6), 'lado direito');
  Make(1, 90, True, False); F := FitServo(C, G, False, D);
  Check(not F.Ok, 'ombro que passa pela vertical no meio do ensaio e recusado');
  Make(1, -45, True, False); F := FitServo(C, G, False, D);
  Check(F.Ok and SameValue(F.Scale, 1, 1e-6) and SameValue(F.Offset, -45, 1e-6), 'servo 45 graus fora do centro nao vira outro angulo');
  Make(-1.03, -40, True, True); F := FitServo(C, G, True, D);
  Check(F.Ok and SameValue(F.Scale, -1.03, 1e-6) and SameValue(F.Offset, -40, 1e-6), 'servo invertido');
  Make(1, 170, False, True); F := FitServo(C, G, True, D);
  Check(F.Ok and SameValue(Abs(F.Offset), 170, 20.001) and SameValue(F.Scale, 1, 1e-6), 'virada de 180 graus nao quebra a reta');
  Make(1, 6, True, True); G[4] := 80; G[7] := -120; F := FitServo(C, G, True, D);
  Check(F.Ok and (F.Used = 8) and SameValue(F.Offset, 6, 0.1), 'de lado tambem descarta foto errada');
  Src := TAIVisionImage.Create(640, 480); Dst := TAIVisionImage.Create(0, 0);
  try
    for I := 0 to 639 do Src.SetPixel(I, 200, 250, 10, 10);
    R := CropImage(Src, Dst, Rect(160, 170, 310, 270));
    Check((R.Left = 160) and (R.Bottom = 270) and (Dst.Width = 1200) and (Dst.Height = 800), 'pedaco ampliado');
    Check((Dst.Data[(243 * 1200 + 600) * 3] > 200) and (Dst.Data[(300 * 1200 + 600) * 3] = 0), 'pedaco mostra o lugar certo');
    R := CropImage(Src, Dst, Rect(0, 0, 0, 0));
    Check((R.Right = 640) and (Dst.Width = 640), 'sem pedaco vai a foto inteira');
  finally Src.Free; Dst.Free; end;
end;

{ distancias do Kinect: angulo certo com a camera fora de frente }
procedure TestDepth;
var P: TMAMeasurePlan; Pt: TMAImagePoints; D: TAIDepthMap; A, S, Dist, Yaw: Double; I: Integer; M: TAIRobotModel;

  { braco com o ombro a 38 graus e o cotovelo a -84, girado Yaw graus em torno da vertical }
  procedure Scene(ASide, AZ: Double);
  var K, X, Y, U, V: Integer; H, Up, Z, C: Double; Q: array[0..2] of TAIRobotVec3;
  begin
    SetLength(Pt, 3); SetLength(D, 640 * 480);
    for K := 0 to High(D) do D[K] := 1500;     // parede
    C := DegToRad(Yaw);
    for K := 0 to 2 do
    begin
      H := 0; Up := 0;
      if K <> 2 then begin H := 70 * Cos(DegToRad(38)); Up := 70 * Sin(DegToRad(38)); end;
      if K = 1 then begin H := H + 92 * Cos(DegToRad(-46)); Up := Up + 92 * Sin(DegToRad(-46)); end;
      Q[K] := Vec3(ASide * H * Cos(C), Up, AZ + H * Sin(C));
      Z := Q[K].Z;
      Pt[K].Found := True;
      Pt[K].X := 320 + 531.15 * Q[K].X / Z; Pt[K].Y := 240 - 531.15 * Q[K].Y / Z;
      for V := -6 to 6 do for U := -6 to 6 do
      begin
        X := Round(Pt[K].X) + U; Y := Round(Pt[K].Y) + V;
        D[Y * 640 + X] := Round(Z);
      end;
    end;
  end;

begin
  M := TAIRobotModel.Create;
  try
    BuildCatalogModel(CatalogIndexOf('doctor.robo01'), M);
    P := BuildMeasurePlan(M, 3);
    Check((P.ProximalLen > 1) and (P.DistalLen > 1), 'comprimento dos elos vem do perfil');
  finally M.Free; end;
  P.ProximalLen := 70; P.DistalLen := 92;
  for I := -1 to 1 do
  begin
    if I = 0 then Continue;
    Yaw := 0; Scene(I, 900);
    Check(Angle3D(P, Pt, D, 640, 480, 0, A, S, Dist) and (S * I > 0) and SameValue(SideToJoint(A, S < 0, True), -84, 1.5) and
      SameValue(Dist, 900, 1), 'cotovelo em 3D, de frente');
    Check(SameValue(GuessDistance(P, Pt, 640), 900, 20), 'distancia estimada pelo tamanho do elo');
    Yaw := 40; Scene(I, 900);
    Check(ImageAngle(P, Pt, 0, A, S) and (Abs(SideToJoint(A, S < 0, True) + 84) > 5), 'so pela foto a camera torta engana');
    Check(Angle3D(P, Pt, D, 640, 480, 0, A, S, Dist) and SameValue(SideToJoint(A, S < 0, True), -84, 2.5), Format('em 3D nao: %.1f', [A]));
  end;
  Yaw := 85; Scene(1, 900);
  Check(not Angle3D(P, Pt, D, 640, 480, 0, A, S, Dist), 'braco apontado para a camera e recusado');
  Yaw := 0; Scene(1, 900);
  for I := 0 to High(D) do if D[I] < 1400 then D[I] := 0;
  Check(not Angle3D(P, Pt, D, 640, 480, 0, A, S, Dist), 'sem leitura no braco');
  for I := 0 to High(D) do D[I] := 1500;
  Check(not Angle3D(P, Pt, D, 640, 480, 0, A, S, Dist), 'distancia da parede nao vira angulo');
  Check(not Angle3D(P, Pt, nil, 640, 480, 0, A, S, Dist), 'camera sem distancia');
end;

{ a camera confere se a junta andou: braco de mentira que obedece, trava ou nao volta }
type
  TMoveBench = class
    Mode: Integer;       // 0 obedece; 1 parado; 2 nao volta; 3 luz muda; 4 algo treme; 5 camera some; 6 foto toda
    Angle, Asked: Double;
    Moves, Grabs: Integer;
    function Move(const APose: TAIRobotJointValues; ASpeed: Double; out AId: Int64; out AError: string): Boolean;
    function Status(AId: Int64; out AMessage: string): TAIRobotCommandStatus;
    function Grab(AImage: TAIVisionImage): Boolean;
  end;

function TMoveBench.Move(const APose: TAIRobotJointValues; ASpeed: Double; out AId: Int64; out AError: string): Boolean;
begin
  Inc(Moves); AId := Moves; AError := ''; Asked := APose[1];
  if (Mode <> 1) and not ((Mode = 2) and (Moves = 2)) then Angle := APose[1];
  Result := True;
end;

function TMoveBench.Status(AId: Int64; out AMessage: string): TAIRobotCommandStatus;
begin
  AMessage := ''; Result := rcsCompleted;
end;

function TMoveBench.Grab(AImage: TAIVisionImage): Boolean;
var I, K, U, V, L: Integer; X, Y: Double;
begin
  Inc(Grabs);
  if (Mode = 5) and (Moves = 1) then Exit(False);
  Result := True;
  AImage.SetSize(320, 240);
  L := 170; if (Mode = 3) and (Moves > 0) then L := 185;
  for I := 0 to High(AImage.Data) do AImage.Data[I] := L + Random(7);
  if (Mode = 6) and (Moves = 1) then
    for I := 0 to High(AImage.Data) div 2 do AImage.Data[I] := 40;
  { braco claro contra parede clara, como na bancada }
  for K := 0 to 65 do
  begin
    X := 150 + K * Cos(DegToRad(Angle)); Y := 120 - K * Sin(DegToRad(Angle));
    for V := -5 to 5 do for U := -5 to 5 do
      AImage.SetPixel(Round(X) + U, Round(Y) + V, L + 30 + Random(7), L + 30 + Random(7), L + 28 + Random(7));
  end;
  if (Mode = 4) and (Moves < 2) then
  begin
    K := (Grabs div 4) mod 2 * 40;
    for V := 10 to 50 do for U := 10 to 50 do AImage.SetPixel(U + K, V, 20, 20, 20);
  end;
end;

procedure TestMoveCheck;
const Want: array[0..6] of TMAMoveVerdict = (mvMoved, mvStill, mvNoReturn, mvMoved, mvNoisy, mvNone, mvScene);
var C: TMAMoveCheck; B: TMoveBench; K: Integer; T: QWord; Pose: TAIRobotJointValues; Err: string;
begin
  Check(SameValue(MoveCheckTarget(-89, -90, 90, 20), -69) and SameValue(MoveCheckTarget(80, -90, 90, 20), 60),
    'teste de movimento vai para o lado com mais curso');
  SetLength(Pose, 3); Pose[0] := 5; Pose[1] := 10; Pose[2] := 7;
  for K := 0 to High(Want) do
  begin
    C := TMAMoveCheck.Create; B := TMoveBench.Create;
    try
      B.Mode := K; B.Angle := 10;
      C.OnMove := @B.Move; C.OnMoveStatus := @B.Status; C.OnGrab := @B.Grab;
      T := 1000;
      Check(C.Start(Pose, 1, 30, 0.2, Rect(0, 0, 0, 0), 500, T, Err), 'teste de movimento comeca: ' + Err);
      Check(B.Moves = 0, 'antes de mover fotografa o braco parado');
      while C.Busy and (T < 60000) do begin C.Poll(T); Inc(T, 40); end;
      Check(not C.Busy and (C.Verdict = Want[K]) and ((C.Outcome = coDone) = (C.Verdict = mvMoved)),
        Format('teste de movimento, caso %d: %d (mudou %d, parado %d) %s', [K, Ord(C.Verdict), C.Changed, C.Noise, C.Message]));
      Check((B.Moves = 2) and SameValue(B.Asked, 10), Format('caso %d termina com a volta pedida', [K]));
      if K = 0 then Check((C.Box.Left >= 130) and (C.Box.Right <= 230) and (C.Box.Bottom <= 135), 'marca so onde o braco passou');
    finally C.Free; B.Free; end;
  end;
  C := TMAMoveCheck.Create; B := TMoveBench.Create;
  try
    B.Angle := 10;
    C.OnMove := @B.Move; C.OnMoveStatus := @B.Status; C.OnGrab := @B.Grab;
    T := 1000;
    Check(C.Start(Pose, 1, 30, 0.2, Rect(0, 0, 0, 0), 500, T, Err), 'comeca de novo');
    while (C.State <> msGo) and (T < 60000) do begin C.Poll(T); Inc(T, 40); end;
    C.Cancel('parado');
    for K := 1 to 50 do begin C.Poll(T); Inc(T, 40); end;
    Check((C.Outcome = coCancelled) and (B.Moves = 1), 'PARAR no teste de movimento nao manda mais nada');
  finally C.Free; B.Free; end;
end;

procedure TestVideo;
var V: TMAVideoRecorder; I, K: Integer; Img: TAIVisionImage; F: string; S: TMemoryStream; P: PLongWord;
begin
  F := GetTempDir + 'multiarm_teste_video.avi';
  if ParamCount > 0 then F := ParamStr(1);
  Img := TAIVisionImage.Create(0, 0);
  V := TMAVideoRecorder.Create(F, 320, 240, 10, 1000);
  try
    for I := 0 to 29 do
    begin
      if (I >= 10) and (I < 15) then Continue;    // meio segundo sem quadro
      Img.SetSize(320, 240);
      for K := 0 to High(Img.Data) do Img.Data[K] := 40;
      for K := 0 to 39 do Img.SetPixel(I * 8 + K mod 8, 100 + K div 8, 250, 20, 20);
      while not V.AddFrame(Img, 1000 + I * 100) do Sleep(5);
    end;
    Img.SetSize(100, 100);
    Check(not V.AddFrame(Img, 9000), 'video recusa quadro de outro tamanho');
    Check(V.Finish and (V.Frames = 30), Format('video dura o tempo real, com buraco preenchido: %d %s', [V.Frames, V.LastError]));
  finally V.Free; Img.Free; end;
  S := TMemoryStream.Create;
  try
    S.LoadFromFile(F);
    P := S.Memory;
    Check((S.Size > 1000) and (LEtoN(P[1]) = S.Size - 8) and (LEtoN(P[12]) = 30), 'cabecalho do video com tamanho e quadros');
  finally S.Free; end;
  if ParamCount = 0 then SysUtils.DeleteFile(F);
  V := TMAVideoRecorder.Create(F + '2', 320, 240, 10, 1000);
  try
    Check(not V.Finish and not FileExists(F + '2'), 'video sem imagem nao deixa arquivo');
  finally V.Free; end;
end;

{ vigia, ao vivo e calibracao leem a mesma camera }
type
  TOneFrameCam = class(TMAFakeCameraSource)
    Fresh: Boolean;
    function Grab: Boolean; override;
    function SensorName: string; override;
    function ReadDepthOnColor(out ADepth: TAIDepthMap): Boolean; override;
  end;

function TOneFrameCam.Grab: Boolean;
begin
  Result := Fresh and inherited Grab;
  Fresh := False;
end;

function TOneFrameCam.SensorName: string;
begin
  Result := 'Kinect 360';
end;

function TOneFrameCam.ReadDepthOnColor(out ADepth: TAIDepthMap): Boolean;
begin
  ADepth := nil; SetLength(ADepth, 5); Result := True;
end;

procedure TestShared;
var H: TMASharedCameraHub; A, B: TMACameraSource; Cam: TOneFrameCam; D: TAIDepthMap;
begin
  H := TMASharedCameraHub.Create;
  Cam := TOneFrameCam.Create(False);
  Cam.PushSolidFrame(32, 24, 9, 9, 9, False);
  A := H.AcquireReader('k', Cam, True);
  B := H.AcquireReader('k', Cam, False);
  try
    Check(A.Open and B.Open, 'dois leitores abrem a mesma camera');
    Cam.Fresh := True;
    Check(A.Grab and B.Grab, 'o mesmo quadro chega aos dois leitores');
    Check(not A.Grab and not B.Grab, 'quadro repetido nao conta como novo');
    Cam.Fresh := True;
    Check(A.Grab, 'quadro novo');
    Cam.SetSignalLost(True);
    Check(not B.Grab, 'sem sinal o quadro guardado nao e entregue');
    Check((A.SensorName = 'Kinect 360') and A.ReadDepthOnColor(D) and (Length(D) = 5), 'modelo e distancia passam pela camera compartilhada');
  finally A.Free; B.Free; H.Free; end;
end;

procedure TestGemini;
var L: TMALabelTexts; P: TMAImagePoints; E: string; J: RawByteString; Img: TAIVisionImage; D: TJSONData;
begin
  SetLength(L, 2);
  L[0].Name := 'pivot'; L[0].Text := 'a'; L[1].Name := 'distal'; L[1].Text := 'b';
  Check(GeminiParsePoints('{"candidates":[{"content":{"parts":[{"thought":true,"text":"[9]"},{"text":"[{\"point\":[500,250],\"label\":\"Pivot\"}]"}]}}]}',
    L, 640, 480, P, E) and P[0].Found and not P[1].Found and SameValue(P[0].X, 160) and SameValue(P[0].Y, 240), 'pontos em [y, x]');
  Check(GeminiParsePoints('{"candidates":[{"content":{"parts":[{"text":"[{\"point\":[500,2500],\"label\":\"pivot\"},{\"point\":\"x\",\"label\":\"distal\"}]"}]}}]}',
    L, 640, 480, P, E) and not P[0].Found and not P[1].Found, 'ponto fora da foto e ignorado');
  Check(not GeminiParsePoints('nada', L, 640, 480, P, E) and (E <> ''), 'resposta sem JSON');
  Check(not GeminiParsePoints('{"candidates":[]}', L, 640, 480, P, E), 'resposta vazia');
  Img := TAIVisionImage.Create(64, 48);
  try J := ImageToJPEG(Img); finally Img.Free; end;
  Check((Length(J) > 100) and (J[1] = #$FF) and (J[2] = #$D8), 'foto em JPEG');
  D := GetJSON(GeminiRequestBody(J, L));
  try
    Check((D.FindPath('contents[0].parts[0].inlineData.mimeType').AsString = 'image/jpeg') and
      (Pos('"distal"', D.FindPath('contents[0].parts[1].text').AsString) > 0), 'pedido no formato da API');
  finally D.Free; end;
  Check(GeminiValidModel(MA_GEMINI_MODELS[0]) and not GeminiValidModel('../x?key=1'), 'nome de modelo');
end;

function RunCal(C: TMAServoCalibrator; H: THost; const Cfg: TMACalConfig): Boolean;
var E: string; T: QWord; Lim: QWord;
begin
  T := 1000;
  Result := C.Start(Cfg, T, E);
  Lim := GetTickCount64 + 20000;
  while C.Busy and (GetTickCount64 < Lim) do
  begin
    if H.D.State <> rdsDisconnected then H.D.Poll;
    Inc(T, 100);
    if C.State = csLocate then Sleep(1);
    C.Poll(T);
  end;
  Result := Result and not C.Busy;
end;

procedure TestPose;
var M: TAIRobotModel; PP: TMAPosePlan; C: TMAServoCalibrator; H: THost; Cfg: TMACalConfig; K: TMAServoCorrection;
    E: string; Id: Int64; Pose, Before: TAIRobotJointValues; I, N, Calls: Integer; Corr: TMAServoCorrections;
    Ord_: TMAIntArray; Pts: TMAImagePoints;

  procedure Mark(X1, Y1, X2, Y2, X3, Y3: Double);
    procedure Put(K: Integer; X, Y: Double);
    begin
      Pts[Ord_[K]].Found := True; Pts[Ord_[K]].X := X; Pts[Ord_[K]].Y := Y;
    end;
  begin
    SetLength(Pts, 3);
    Put(0, X1, Y1); Put(1, X2, Y2); Put(2, X3, Y3);
  end;

begin
  M := TAIRobotModel.Create; H := THost.Create; C := TMAServoCalibrator.Create;
  try
    BuildCatalogModel(CatalogIndexOf('doctor.robo01'), M);
    PP := BuildPosePlan(M);
    Check((Length(PP.Joints) = 2) and (PP.Joints[0].Plan.JointIndex = 2) and (PP.Joints[1].Plan.JointIndex = 3), 'pose: ombro e cotovelo na mesma foto');
    Check((Length(PP.Labels) = 3) and (PP.Labels[0].Name = 'pivot') and (PP.Labels[2].Name = 'proximal'), 'pose: tres pontos bastam');
    Check((PP.Joints[0].Points[0] = 2) and (PP.Joints[0].Points[1] = 0) and (PP.Joints[0].Points[2] = -1) and
      (PP.Joints[1].Points[1] = 1), 'pose: cada junta sabe os seus pontos');
    K := Default(TMAServoCorrection);
    K := ShiftCorrection(K, -5);
    Check(K.Active and SameValue(K.Scale, 1) and SameValue(K.Offset, -5), 'pose: primeira correcao so desloca');
    K.Scale := 0.9;
    K := ShiftCorrection(K, 2);
    Check(SameValue(K.Scale, 0.9) and SameValue(K.Offset, -3), 'pose: soma na correcao que ja existe');

    H.D := TMADoctorDriver.Create(nil);
    H.D.EventMode := remDirect; H.D.BootWaitMs := 0; H.D.SourceMmPerStep := 0.1;
    H.D.SetModel(M);
    Link := TAckLink.Create;
    H.D.SetLink(Link);
    Check(H.D.Connect, 'pose: conecta');
    H.D.AuthorizePhysicalMotion('teste');
    Check(H.D.Enable, 'pose: habilita');
    for I := 1 to 10 do H.D.Poll;
    Pose := M.HomePosition; Pose[2] := 40; Pose[3] := -20;
    Id := H.D.MoveJoints(Pose, 0.5);
    for I := 1 to 400 do H.D.Poll;
    Check(H.D.CommandStatus(Id) = rcsCompleted, 'pose: braco na posicao');
    C.OnMove := @H.Move; C.OnMoveStatus := @H.MoveStatus; C.OnGrab := @H.Grab; C.OnStopMotion := @H.StopMotion;
    Cfg := Default(TMACalConfig);
    Cfg.Pose := PP; Cfg.Plan := PP.Joints[1].Plan; Cfg.ProbeOnly := True; Cfg.Photos := 3; Cfg.SettleMs := 500;
    Cfg.Key := 'CHAVE'; Cfg.Model := MA_GEMINI_MODELS[0];
    Cfg.StartPose := Copy(H.D.JointPositions);
    N := Link.Sent.Count; Calls := FakeCalls;
    Check(RunCal(C, H, Cfg) and (C.Outcome = coDone) and (Link.Sent.Count = N) and (FakeCalls = Calls + 3), 'pose: tres fotos e nada se move: ' + C.Message);
    Check((Length(C.Readings) = 2) and C.Readings[0].Found and SameValue(C.Readings[0].Real, 40, 0.7) and
      C.Readings[1].Found and SameValue(C.Readings[1].Real, -27, 0.7) and SameValue(C.Readings[1].Diff, -7, 0.7),
      Format('pose: angulo dos dois segmentos: %.1f %.1f', [C.Readings[0].Real, C.Readings[1].Real]));

    { o programa se ajusta: mesma posicao do servo, outro angulo lido }
    Before := Copy(H.D.JointPositions);
    SetLength(Corr, 3);
    Corr[2] := ShiftCorrection(Corr[2], C.Readings[1].Diff);
    H.D.SetServoCorrections(Corr);
    Check((Link.Sent.Count = N) and SameValue(H.D.JointPositions[3], C.Readings[1].Real, 0.01) and
      SameValue(H.D.JointPositions[2], Before[2], 0.01), Format('pose: o programa passa a mostrar o angulo real: %.1f', [H.D.JointPositions[3]]));
    Cfg.StartPose := Copy(H.D.JointPositions);
    Check(RunCal(C, H, Cfg) and (C.Outcome = coDone) and (Abs(C.Readings[1].Diff) < 0.3), 'pose: segunda medida sem diferenca');
    H.D.SetServoCorrections(nil);
    Check(SameValue(H.D.JointPositions[3], -20, 0.01), 'pose: sem a correcao volta a leitura de antes');

    { programa muito longe da foto: nao ajusta sozinho }
    Cfg.StartPose := Copy(H.D.JointPositions); Cfg.StartPose[3] := 30;
    Check(RunCal(C, H, Cfg) and (C.Outcome = coFailed) and (Pos('35 graus', C.Message) > 0), 'pose: diferenca grande demais e recusada');
    { sem robo ligado: so informa }
    Cfg.StartPose := nil;
    Check(RunCal(C, H, Cfg) and (C.Outcome = coDone) and SameValue(C.Readings[1].Real, -27, 0.7), 'pose: mede sem robo ligado');
    FakeHide := True;
    Check(RunCal(C, H, Cfg) and (C.Outcome = coFailed) and (Length(C.Readings) = 0), 'pose: braco fora da foto');
    FakeHide := False;
    { ombro na vertical: o lado sai do que o programa espera }
    Pose[2] := 89; Pose[3] := -60;
    Id := H.D.MoveJoints(Pose, 0.5);
    for I := 1 to 400 do H.D.Poll;
    Cfg.StartPose := Copy(H.D.JointPositions);
    Check((H.D.CommandStatus(Id) = rcsCompleted) and RunCal(C, H, Cfg) and (C.Outcome = coDone) and not C.PoseLeft and
      SameValue(C.Readings[0].Real, 89, 0.7) and SameValue(C.Readings[1].Real, -65, 0.7), 'pose: ombro quase na vertical: ' + C.Message);
    Cfg.StartPose := nil;
    Check(RunCal(C, H, Cfg) and (C.Outcome = coFailed) and (Pos('vertical', C.Message) > 0), 'pose: na vertical e sem robo nao adivinha');
    Check(not C.Start(Default(TMACalConfig), 1, E), 'pose: sem plano nao comeca');

    { pontos marcados pelo operador: a mesma conta, sem foto e sem mover }
    Ord_ := ClickOrder(PP);
    Check((Length(Ord_) = 3) and (Ord_[0] = 2) and (Ord_[1] = 0) and (Ord_[2] = 1), 'pontos: ombro, cotovelo e garra, nesta ordem');
    N := Link.Sent.Count; Calls := FakeCalls;
    Before := M.HomePosition; Before[2] := 60; Before[3] := -90;
    { os pontos 2, 3 e 5 da imagem que o usuario mandou, braco para a esquerda }
    Mark(257, 236, 206, 196, 149, 241);
    Check(C.MeasurePoints(PP, Pts, Before, 350, 262, nil, E) and C.PoseLeft and SameValue(C.Readings[0].Real, 38.1, 0.2) and
      SameValue(C.Readings[1].Real, -76.4, 0.2), Format('pontos: braco para a esquerda: %.1f %.1f ', [C.Readings[0].Real, C.Readings[1].Real]) + E);
    Check(SameValue(C.Readings[0].Diff, -21.9, 0.2) and SameValue(C.Readings[1].Diff, 13.6, 0.2), 'pontos: diferenca para o programa');
    { o mesmo braco espelhado da os mesmos angulos }
    Mark(100, 236, 151, 196, 208, 241);
    Check(C.MeasurePoints(PP, Pts, Before, 350, 262, nil, E) and not C.PoseLeft and SameValue(C.Readings[0].Real, 38.1, 0.2) and
      SameValue(C.Readings[1].Real, -76.4, 0.2), 'pontos: espelhado da os mesmos angulos');
    Check(C.MeasurePoints(PP, Pts, nil, 350, 262, nil, E) and SameValue(C.Readings[1].Real, -76.4, 0.2), 'pontos: so mede sem robo ligado');
    Mark(100, 236, 110, 230, 208, 241);
    Check(not C.MeasurePoints(PP, Pts, Before, 350, 262, nil, E) and (Pos('perto demais', E) > 0) and (Length(C.Readings) = 0), 'pontos: dois no mesmo lugar sao recusados: ' + E);
    Mark(100, 236, 151, 296, 208, 241);
    Check(not C.MeasurePoints(PP, Pts, Before, 350, 262, nil, E) and (Pos('35 graus', E) > 0), 'pontos: diferenca grande demais e recusada: ' + E);
    Check((Link.Sent.Count = N) and (FakeCalls = Calls), 'pontos: nada foi enviado ao braco nem a IA');
  finally C.Free; H.D.Free; H.Free; M.Free; end;
end;

procedure TestRun;
var
  M: TAIRobotModel; H: THost; C: TMAServoCalibrator; Cfg: TMACalConfig; Corr: TMAServoCorrections;
  Pose: TAIRobotJointValues; E, F: string; Id: Int64; I, N: Integer; RunOk: Boolean;

  procedure Go(V: Double);
  var K: Integer;
  begin
    Pose[3] := V;
    Id := H.D.MoveJoints(Pose, 0.5);
    for K := 1 to 200 do if H.D.CommandStatus(Id) in [rcsQueued, rcsAccepted] then H.D.Poll;
    Check(H.D.CommandStatus(Id) = rcsCompleted, 'movimento do cotovelo');
  end;

begin
  M := TAIRobotModel.Create; H := THost.Create; C := TMAServoCalibrator.Create;
  try
    BuildCatalogModel(CatalogIndexOf('doctor.robo01'), M);
    H.D := TMADoctorDriver.Create(nil);
    H.D.EventMode := remDirect;
    H.D.BootWaitMs := 0;
    H.D.SourceMmPerStep := 0.1;
    H.D.SetModel(M);
    Link := TAckLink.Create;
    H.D.SetLink(Link);
    Check(H.D.Connect, 'conecta');
    H.D.AuthorizePhysicalMotion('teste');
    Check(H.D.Enable, 'habilita');
    for I := 1 to 10 do H.D.Poll;
    C.OnMove := @H.Move; C.OnMoveStatus := @H.MoveStatus; C.OnGrab := @H.Grab; C.OnStopMotion := @H.StopMotion;
    Cfg := Default(TMACalConfig);
    Cfg.Plan := BuildMeasurePlan(M, 3);
    Cfg.MinValue := -90; Cfg.MaxValue := 90;
    Pose := M.HomePosition; Pose[2] := 40; Pose[3] := -20;
    Cfg.StartPose := Copy(Pose);
    Cfg.SpanDeg := 60; Cfg.Positions := 5; Cfg.Photos := 2; Cfg.Speed := 0.3; Cfg.SettleMs := 500;
    Cfg.Key := 'CHAVE-SECRETA'; Cfg.Model := MA_GEMINI_MODELS[0];
    Check(RunCal(C, H, Cfg), 'calibracao termina');
    Check((C.Outcome = coDone) and C.Fit.Ok and (FakeCalls = 10), 'calibracao ok: ' + C.Message);
    Check(SameValue(C.Fit.Scale, 0.95, 0.03) and SameValue(C.Fit.Offset, -8, 1), Format('mede o erro do servo: %.3f %.2f', [C.Fit.Scale, C.Fit.Offset]));
    Check(ServoSent(3) = 70, 'volta para onde comecou');
    Check((LastKey = 'CHAVE-SECRETA') and (Pos('CHAVE', LastURL) = 0) and (Pos('CHAVE', LastBody) = 0), 'chave so no cabecalho');
    Check(C.Config.Key = '', 'chave nao fica guardada depois do ensaio');

    { primeira vez na bancada: esteira no inicio e mm por passo ainda desconhecidos }
    H.D.Disconnect;
    H.D.SourceMmPerStep := 0;
    Check(H.D.Connect and SameValue(H.D.JointPositions[0], 0), 'reconecta com a esteira no inicio');
    H.D.AuthorizePhysicalMotion('teste');
    Check(H.D.Enable, 'habilita de novo');
    for I := 1 to 10 do H.D.Poll;
    N := Link.Sent.Count;
    Cfg.StartPose := Copy(H.D.JointPositions);
    Cfg.StartPose[2] := 40; { o ombro simulado em 1 grau sairia da foto }
    RunOk := RunCal(C, H, Cfg);
    Check(RunOk and (C.Outcome = coDone), 'ensaio sem mm por passo: ' + C.Message);
    F := '';
    for I := N to Link.Sent.Count - 1 do
      if (Pos('MOVEPASSO', Link.Sent[I]) = 1) and (Link.Sent[I] <> 'MOVEPASSO=0') then F := Link.Sent[I];
    Check(F = '', 'ensaio nao anda com a esteira: ' + F);
    Pose := Copy(H.D.JointPositions); Pose[0] := 50;
    N := Link.Sent.Count;
    Id := H.D.MoveJoints(Pose, 0.5);
    Check((H.D.CommandStatus(Id) = rcsFailed) and (Link.Sent.Count = N), 'andar com a esteira continua exigindo mm por passo');
    H.D.SourceMmPerStep := 0.1;
    Pose := M.HomePosition; Pose[2] := 40; Pose[3] := -20;
    Id := H.D.MoveJoints(Pose, 0.5);
    for I := 1 to 400 do H.D.Poll;
    Check(H.D.CommandStatus(Id) = rcsCompleted, 'volta a pose do teste');
    Cfg.StartPose := Copy(Pose);

    { correcao no driver: o angulo real passa a ser o pedido }
    SetLength(Corr, 3);
    Corr[2].Active := True; Corr[2].Scale := C.Fit.Scale; Corr[2].Offset := C.Fit.Offset;
    H.D.SetServoCorrections(Corr);
    N := Link.Sent.Count;
    for I := 1 to 20 do H.D.Poll;
    Check(Link.Sent.Count = N, 'aplicar a correcao nao move nada');
    for I := -4 to 4 do
    begin
      Go(I * 15);
      Check(Abs(TrueScale * (ServoSent(3) - 90) + TrueOffset - I * 15) <= 1.6,
        Format('pedido %d, real %.1f', [I * 15, TrueScale * (ServoSent(3) - 90) + TrueOffset]));
    end;
    N := Link.Sent.Count;
    Pose[3] := 90;
    Id := H.D.MoveJoints(Pose, 0.5);
    Check((H.D.CommandStatus(Id) = rcsFailed) and (Link.Sent.Count = N), 'angulo que o servo nao alcanca e recusado, sem mover');
    Go(77.4);
    Check(ServoSent(3) = 180, 'servo nao passa de 180');
    Link.OnData('BRACO:3=98'#10);
    Check(SameValue(H.D.JointPositions[3], (98 - 90) * C.Fit.Scale + C.Fit.Offset, 0.01), 'posicao informada pela placa volta corrigida');
    Check(ServoSent(2) = 130, 'junta sem correcao nao muda');
    H.D.SetServoCorrections(nil);
    Go(30);
    Check(ServoSent(3) = 120, 'sem correcao volta ao valor original');

    F := GetTempDir + 'multiarm_servocal_teste.ini';
    SaveServoCorrections(F, 'doctor', Corr);
    Corr := LoadServoCorrections(F, 'doctor', 3);
    Check(Corr[2].Active and SameValue(Corr[2].Scale, C.Fit.Scale, 1e-5) and not Corr[0].Active, 'salva e abre');
    Corr[2].Scale := 5; SaveServoCorrections(F, 'doctor', Corr);
    Check(not LoadServoCorrections(F, 'doctor', 3)[2].Active, 'valor absurdo no arquivo e ignorado');
    DeleteFile(F);

    { falhas: para sem mexer mais no braco }
    FakeStatus := 403; FakeCalls := 0;
    Check(RunCal(C, H, Cfg) and (C.Outcome = coFailed) and (FakeCalls = 1), 'chave recusada para na hora');
    Check((Pos('403', C.Message) > 0) and (Pos('SECRETA', C.Message) = 0), 'mensagem nao mostra a chave');
    FakeStatus := 503; FakeCalls := 0;
    Check(RunCal(C, H, Cfg) and (C.Outcome = coFailed) and (FakeCalls = 3), 'Google fora do ar: tenta 3 vezes');
    FakeStatus := 200; FakeHide := True;
    Check(RunCal(C, H, Cfg) and (C.Outcome = coFailed), 'braco nao reconhecido');
    FakeHide := False;
    H.CamOff := True;
    Check(RunCal(C, H, Cfg) and (C.Outcome = coFailed), 'camera sem imagem');
    H.CamOff := False;
    TrueScale := 0;
    Check(RunCal(C, H, Cfg) and (C.Outcome = coFailed), 'servo que nao anda');
    TrueScale := 0.95;

    Check(C.Start(Cfg, 1, E) and (C.State = csMove), 'comeca de novo');
    N := H.Stops;
    C.Cancel('parado');
    Check((C.Outcome = coCancelled) and (H.Stops = N + 1), 'cancelar no meio do movimento para o braco');
    for I := 1 to 20 do H.D.Poll;

    Cfg.ProbeOnly := True;
    N := Link.Sent.Count;
    Check(RunCal(C, H, Cfg) and (C.Outcome = coDone) and (Link.Sent.Count = N) and (Length(C.Points) = 3), 'so testar a deteccao nao move');
    { pedaco enviado: os pontos voltam no lugar certo da foto inteira }
    Cfg.Crop := Rect(100, 60, 420, 300);
    N := FakeCalls;
    Check(RunCal(C, H, Cfg) and C.Points[2].Found and SameValue(C.Points[2].X, 100 + 250 / 640 * 320, 0.5) and
      SameValue(C.Points[2].Y, 60 + 300 / 480 * 240, 0.5) and (FakeCalls = N + 1), 'pontos do pedaco voltam para a foto inteira');
    Cfg.Key := ''; Cfg.LocalOnly := True;
    Check(RunCal(C, H, Cfg) and (C.Outcome = coDone) and (FakeCalls = N + 1) and (C.Image.Width = 640), 'tirar foto nao precisa de chave e nao envia nada');
    Cfg.LocalOnly := False;
    Cfg.Key := '';
    Check(not C.Start(Cfg, 1, E) and (E <> ''), 'sem chave nao comeca');
  finally C.Free; H.D.Free; H.Free; M.Free; end;
end;

procedure TestChatGPTVision;
var
  L: TMALabelTexts; P: TMAImagePoints; E, Req: string;
  Cfg: TAILLMProviderConfig; Prov: IAILLMProvider;
begin
  SetLength(L, 2);
  L[0].Name := 'pivot'; L[0].Text := 'shoulder pivot';
  L[1].Name := 'distal'; L[1].Text := 'elbow joint';
  Check(ChatGPTParsePoints('```json' + LineEnding +
    '[{"point":[500,250],"label":"pivot"},{"point":[400,600],"label":"distal"}]' + LineEnding + '```',
    L, 640, 480, P, E) and P[0].Found and P[1].Found and
    SameValue(P[0].X, 160, 0.5) and SameValue(P[0].Y, 240, 0.5), 'chatgpt parse pontos em markdown');
  Check(ChatGPTValidModel('openai/gpt-4o-mini') and ChatGPTValidModel('qwen2.5vl:7b') and
    not ChatGPTValidModel('../x?key=1'), 'chatgpt valida nome de modelo');

  InitAILLMProviderConfig(Cfg);
  Cfg.Model := 'gpt-4o-mini';
  Cfg.UserPrompt := ChatGPTVisionPrompt(L);
  Cfg.ImageBase64 := 'QUJD';
  Cfg.ImageMimeType := 'image/jpeg';

  Prov := TAILLMProviderFactory.CreateProvider(llmOpenAI);
  Req := Prov.BuildRequest(Cfg);
  Check((Pos('image_url', Req) > 0) and (Pos('data:image/jpeg;base64,QUJD', Req) > 0), 'openai envia imagem em base64');

  Prov := TAILLMProviderFactory.CreateProvider(llmGemini);
  Req := Prov.BuildRequest(Cfg);
  Check((Pos('inlineData', Req) > 0) and (Pos('QUJD', Req) > 0), 'gemini via chatgpt envia inlineData');

  Prov := TAILLMProviderFactory.CreateProvider(llmClaude);
  Req := Prov.BuildRequest(Cfg);
  Check((Pos('media_type', Req) > 0) and (Pos('QUJD', Req) > 0), 'claude via chatgpt envia image source');
end;

begin
  MAGeminiPost := @FakePost;
  TestPlan;
  TestFit;
  TestSide;
  TestDepth;
  TestMoveCheck;
  TestVideo;
  TestShared;
  TestGemini;
  TestRun;
  TestPose;
  TestChatGPTVision;
  Writeln('MultiArm servocal: OK checks=', Passed);
end.
