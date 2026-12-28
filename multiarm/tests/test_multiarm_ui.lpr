program test_multiarm_ui;

{ Teste da interface nativa do MultiArm com o driver de teste (simulacao):
  abertura sem conexao, exemplo, validacao, conexao e habilitacao,
  execucao ate o fim, PARAR, perda de comunicacao e reconhecimento da falha,
  ensino de uma posicao e ida e volta do arquivo .marm.

  test_multiarm_ui [--shots <pasta>]  grava capturas de cada etapa (PNG). }

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Classes, SysUtils, Math, Forms, Graphics,
  Menus, airobot_model, airobot_driver, airobot_objects, airobot_fakedriver,
  multiarm_catalog, multiarm_program, multiarm_runner, multiarm_serialdriver, multiarm_main, multiarm_vision, multiarm_camview, multiarm_view, multiarm_audit, multiarm_protocol, multiarm_gemini, multiarm_servocal, multiarm_servocalform, multiarm_liveform, multiarm_movecheck, aijoystick, multiarm_joystick, multisuite_i18n, multisuite_controls, StdCtrls, Controls, FileUtil;

var
  Checks, Failures: Integer;
  F: TMultiArmForm;
  ShotDir, FN: string;
  I, N: Integer;
  JoyS: TMAJoystickSettings;
  InSt: TAIJoystickState;
  InitCount: Integer;
  Pose: TAIRobotJointValues;
  S: string;
  Last: TMAStep;
  ProbedPorts, LastConfirmMsg, DoctorPort: string;
  ConfirmCalls: Integer;
  ConfirmAnswer, FakeLinkOpened: Boolean;

type
  TUIFakeLink = class(TMALink)
  public
    Opened: Boolean;
    Sent: TStringList;
    constructor Create;
    destructor Destroy; override;
    function Open(out AError: string): Boolean; override;
    procedure Close; override;
    function IsOpen: Boolean; override;
    function Send(const AData: string; out AError: string): Boolean; override;
    procedure Poll; override;
    function Describe: string; override;
    procedure Push(const AData: string);
  end;

var
  LastUILink: TUIFakeLink = nil;

function JoyWindowOn: Boolean;
begin
  Result := True;
end;

function JoyWindowOff: Boolean;
begin
  Result := False;
end;

constructor TUIFakeLink.Create;
begin
  inherited Create;
  Sent := TStringList.Create;
end;

destructor TUIFakeLink.Destroy;
begin
  Sent.Free;
  if LastUILink = Self then LastUILink := nil;
  inherited Destroy;
end;

function TUIFakeLink.Open(out AError: string): Boolean;
begin
  AError := '';
  Opened := True;
  FakeLinkOpened := True;
  Result := True;
end;

procedure TUIFakeLink.Close;
begin
  Opened := False;
end;

function TUIFakeLink.IsOpen: Boolean;
begin
  Result := Opened;
end;

function TUIFakeLink.Send(const AData: string; out AError: string): Boolean;
begin
  AError := '';
  Sent.Add(Trim(AData));
  Result := True;
end;

procedure TUIFakeLink.Poll;
begin
end;

function TUIFakeLink.Describe: string;
begin
  Result := 'UI-FAKE';
end;

procedure TUIFakeLink.Push(const AData: string);
begin
  if Assigned(OnData) then OnData(AData);
end;

function FakeCreateUILink(const APort: string; ABaud: Integer): TMALink;
begin
  LastUILink := TUIFakeLink.Create;
  Result := LastUILink;
end;

procedure FakeListPorts(AList: TStrings);
begin
  AList.Clear;
  AList.Add('COM3');
  AList.Add('COM7');
end;

function FakeConfirmDetect(const ACaption, AMsg: string): Boolean;
begin
  Inc(ConfirmCalls);
  LastConfirmMsg := AMsg;
  Result := ConfirmAnswer;
end;

function FakeProbeDoctor(AForm: TObject; const APort: string; out AVersion: string): Boolean;
begin
  if ProbedPorts <> '' then ProbedPorts := ProbedPorts + ',';
  ProbedPorts := ProbedPorts + APort;
  Result := (DoctorPort <> '') and (APort = DoctorPort);
  if Result then AVersion := 'v1.2' else AVersion := '';
end;

procedure Check(Cond: Boolean; const Msg: string);
begin
  Inc(Checks);
  if not Cond then
  begin
    Inc(Failures);
    Writeln('FALHA: ', Msg);
  end;
end;

procedure Pump(AMs: Integer = 200);
var T0: QWord;
begin
  T0 := GetTickCount64;
  repeat
    Application.ProcessMessages;
    CheckSynchronize(0);
    Sleep(5);
  until GetTickCount64 - T0 >= QWord(AMs);
end;

procedure Shot(const Name: string);
var B: TBitmap; P: TPortableNetworkGraphic;
begin
  if ShotDir = '' then Exit;
  Pump(150);
  B := F.GetFormImage;
  P := TPortableNetworkGraphic.Create;
  try
    P.Assign(B);
    P.SaveToFile(IncludeTrailingPathDelimiter(ShotDir) + Name + '.png');
  finally
    P.Free;
    B.Free;
  end;
end;

function WaitRunner(ATimeoutMs: Integer): Boolean;
var T0: QWord;
begin
  T0 := GetTickCount64;
  while F.Runner.Busy and (GetTickCount64 - T0 < QWord(ATimeoutMs)) do Pump(20);
  Result := not F.Runner.Busy;
end;

procedure FakeListCamDevices(AKind: TMACameraSourceKind; AList: TStrings);
begin
  if AList = nil then Exit;
  if AKind = mckWebcam then
  begin
    AList.Add('0 - Logitech C270');
    AList.Add('1 - Integrated Camera');
  end
  else if AKind = mckKinectV1 then
    AList.Add('0: Microsoft Kinect (Xbox 360)');
end;

type
  { sem isto, um erro dentro do temporizador fechava o teste com codigo 0 }
  TCatcher = class
    procedure Caught(Sender: TObject; E: Exception);
  end;

procedure TCatcher.Caught(Sender: TObject; E: Exception);
begin
  Writeln('FALHA: excecao na tela: ', E.ClassName, ': ', E.Message);
  DumpExceptionBackTrace(Output);
  Flush(Output);
  Halt(1);
end;

var
  Catcher: TCatcher;

function MenuNames(AItem: TMenuItem): string;
var K: Integer;
begin
  Result := '';
  for K := 0 to AItem.Count - 1 do
    Result := Result + BoolToStr(K > 0, '|', '') + AItem.Items[K].Caption;
end;

{ ---- calibracao dos servos: Doctor, camera e Google de mentira ---- }

type
  TCalLink = class(TUIFakeLink)
  public
    Pending: Integer;
    function Send(const AData: string; out AError: string): Boolean; override;
    procedure Poll; override;
  end;

  { fotografa o braco simulado, de lado }
  TCalCamera = class(TMAFakeCameraSource)
  public
    function Grab: Boolean; override;
  end;

var
  CalSimCam: Boolean = False;
  CalFrozen: Boolean = False;
  CalCalls: Integer = 0;

function TCalLink.Send(const AData: string; out AError: string): Boolean;
begin
  Result := inherited Send(AData, AError);
  Inc(Pending);
end;

procedure TCalLink.Poll;
var S: string; P: Integer;
begin
  if Pending = 0 then Exit;
  { como a placa: informa o angulo do servo e so depois a conclusao. Sem isso, a
    posicao depois de PARAR dependia do instante em que o comando saiu }
  S := Sent[Sent.Count - Pending];
  P := Pos(',', S);
  if (Pos('MOVESERVO=', S) = 1) and (P > 0) then
    Push('BRACO:' + Copy(S, 11, P - 11) + '=' + Copy(S, P + 1, 9) + #10);
  Dec(Pending);
  Push('flgComando=false'#10);
end;

function CalLinkFactory(const APort: string; ABaud: Integer): TMALink;
begin
  LastUILink := TCalLink.Create;
  Result := LastUILink;
end;

{ cotovelo com erro conhecido: real = 0,95 * pedido - 8 }
procedure CalArm(out X, Y, X2, Y2: Double);
var A1, A2: Double;

  function Sent(AAxis: Integer): Integer;
  var K: Integer; P: string;
  begin
    { sem comando ainda: a posicao que o teste informou nas linhas BRACO: }
    case AAxis of 2: Result := 130; 3: Result := 70; else Result := 90; end;
    if LastUILink = nil then Exit;
    P := Format('MOVESERVO=%d,', [AAxis]);
    for K := 0 to LastUILink.Sent.Count - 1 do
      if Pos(P, LastUILink.Sent[K]) = 1 then Result := StrToInt(Copy(LastUILink.Sent[K], Length(P) + 1, 9));
  end;

begin
  A1 := DegToRad(Sent(2) - 90);
  A2 := A1 + DegToRad(0.95 * (Sent(3) - 90) - 8);
  X := 250 + 130 * Cos(A1); Y := 300 - 130 * Sin(A1);
  X2 := X + 150 * Cos(A2); Y2 := Y - 150 * Sin(A2);
end;

function TCalCamera.Grab: Boolean;
var Img: TAIVisionImage; X, Y, X2, Y2: Double; D: TAIDepthMap;

  procedure Bar(XA, YA, XB, YB: Double; R, G, B: Byte);
  var K, U, V: Integer; T: Double;
  begin
    for K := 0 to 300 do
    begin
      T := K / 300;
      for V := -9 to 9 do for U := -9 to 9 do
        if InRange(XA + (XB - XA) * T, 10, 629) and InRange(YA + (YB - YA) * T, 10, 469) then
        Img.SetPixel(Round(XA + (XB - XA) * T) + U, Round(YA + (YB - YA) * T) + V, R, G, B);
    end;
  end;

begin
  SetLength(D, 0);
  Img := TAIVisionImage.Create(640, 480);
  try
    FillChar(Img.Data[0], Length(Img.Data), 215);
    if CalFrozen then begin X := 250; Y := 170; X2 := 400; Y2 := 170; end
    else CalArm(X, Y, X2, Y2);
    Bar(120, 420, 520, 420, 120, 90, 60);
    Bar(250, 410, 250, 300, 60, 60, 70);
    Bar(250, 300, X, Y, 240, 140, 30);
    Bar(X, Y, X2, Y2, 40, 90, 200);
    PushFrame(Img, D, CalSimCam);
  finally Img.Free; end;
  Result := inherited Grab;
end;

function CalCameraFactory(AEntry: TMACameraEntry; out AError: string): TMACameraSource;
begin
  AError := '';
  Result := TCalCamera.Create(CalSimCam);
end;

function CalGoogle(const AURL, AKey: string; const ABody: RawByteString;
  out AResponse: RawByteString; out AStatus: Integer; out AError: string): Boolean;
var X, Y, X2, Y2: Double;

  function P(const AName: string; PX, PY: Double): string;
  begin
    Result := Format('{\"point\": [%d, %d], \"label\": \"%s\"}', [Round(PY / 480 * 1000), Round(PX / 640 * 1000), AName]);
  end;

begin
  AError := ''; AStatus := 200; Result := True;
  Inc(CalCalls);
  CalArm(X, Y, X2, Y2);
  AResponse := '{"candidates":[{"content":{"parts":[{"text":"[' + P('proximal', 250, 300) + ',' + P('pivot', X, Y) + ',' +
    P('distal', X2, Y2) + ']"}]}}]}';
end;

type
  TViewMouse = class(TMAArmView);
  TCamMouse = class(TMACameraView);

{ etapa Visao: pontos no braco viram a calibracao; etapa Manual: arrastar no desenho }
procedure TestArmPoints;
var OldFactory: TMACameraFactoryFunc; K, N, I: Integer; V: TViewMouse; Q: TAIRobotJointValues; T0: QWord; P: TPoint; S: string;

  procedure ClickAt(U, W: Double);
  var A: TPoint;
  begin
    A := F.CameraView.ImageToViewPublic(U, W);
    TCamMouse(F.CameraView).MouseDown(mbLeft, [], A.X, A.Y);
    TCamMouse(F.CameraView).MouseUp(mbLeft, [], A.X, A.Y);
  end;

  { ombro em (300,300), elos de 100 px: 45 graus e -30 no cotovelo }
  procedure MarkArm;
  begin
    ClickAt(300, 300);
    ClickAt(370.7, 229.3);
    ClickAt(467.3, 203.4);
  end;

  procedure WaitIdle;
  begin
    T0 := GetTickCount64;
    Pump(100);
    while (F.Driver.State = rdsMoving) and (GetTickCount64 - T0 < 15000) do Pump(10);
  end;

  procedure Drag(ANode, DX, DY: Integer; ARelease: Boolean = True);
  var J: Integer;
  begin
    P := V.NodePoint(ANode);
    V.MouseDown(mbLeft, [ssLeft], P.X, P.Y);
    for J := 1 to 10 do V.MouseMove([ssLeft], P.X + DX * J div 10, P.Y + DY * J div 10);
    if ARelease then V.MouseUp(mbLeft, [], P.X + DX, P.Y + DY);
  end;

  procedure Shot(const AName: string);
  var Pic: TPortableNetworkGraphic; B: TBitmap;
  begin
    if ShotDir = '' then Exit;
    B := F.GetFormImage; Pic := TPortableNetworkGraphic.Create;
    try
      Pic.Assign(B);
      Pic.SaveToFile(IncludeTrailingPathDelimiter(ShotDir) + AName + '.png');
    finally Pic.Free; B.Free; end;
  end;

begin
  OldFactory := MACameraFactory;
  MACameraFactory := @CalCameraFactory;
  MAConfirmConnect := @FakeConfirmDetect;
  MACreateSerialLink := @CalLinkFactory;
  ConfirmAnswer := True;
  try
    F.StopClick(nil);
    F.Driver.Disconnect;
    F.SetSimulation(False);
    Pump(50);
    { desligado: video, pontos e so a medida }
    F.ShowStep(5);
    F.VisionCamBox.ItemIndex := F.VisionCamBox.Items.IndexOf('cam_teste');
    F.VisionCamBox.OnChange(nil);
    Check(not F.CamLiveOn and not F.CameraView.HasImage, 'ao vivo: comeca desligado');
    F.ArmCalMarkClick(nil);
    T0 := GetTickCount64;
    while not F.CameraView.HasImage and (GetTickCount64 - T0 < 5000) do Pump(10);
    Check(F.CamLiveOn and F.CameraView.HasImage, 'ao vivo: marcar sem imagem liga o video: ' + F.StatusText);
    Check(Pos('Ponto 1 de 3', F.StatusText) > 0, 'pontos: diz o que clicar primeiro: ' + F.StatusText);
    F.ArmCalSolveClick(nil);
    Check(Pos('marque todos os pontos', F.StatusText) > 0, 'pontos: calcular sem pontos nao faz nada: ' + F.StatusText);
    MarkArm;
    Check(Length(F.CameraView.ArmMarks) = 3, 'pontos: os tres cliques entraram');
    Pump(300);
    Check((Length(F.CameraView.ArmMarks) = 3) and F.CamLiveOn, 'pontos: continuam na tela com o video andando');
    F.ArmCalSolveClick(nil);
    Check((Pos('nada foi ajustado', F.StatusText) > 0) and (Pos('45', F.ArmCalInfo.Caption) > 0) and (Pos('-30', F.ArmCalInfo.Caption) > 0),
      'pontos: desligado so mede: ' + F.ArmCalInfo.Caption + ' / ' + F.StatusText);

    F.ConnectClick(nil);
    Check((F.Driver.State = rdsConnected) and (LastUILink <> nil), 'pontos: conecta: ' + F.StatusText);
    if LastUILink = nil then Exit;
    LastUILink.Push('BRACO:1=90'#10'BRACO:2=130'#10'BRACO:3=70'#10'MAN para ajuda'#10);
    Pump(50);
    F.Driver.AuthorizePhysicalMotion('teste');
    F.EnableClick(nil);
    Pump(300);
    Check(F.Driver.State = rdsEnabled, 'pontos: habilita: ' + F.StatusText);
    F.ArmCalRemoveClick(nil);
    Pump(50);
    Check(SameValue(F.Driver.JointPositions[2], 40, 0.1) and SameValue(F.Driver.JointPositions[3], -20, 0.1), 'pontos: programa sem calibracao');
    { pontos de antes de habilitar nao servem: a pose era desconhecida }
    F.ArmCalMarkClick(nil);
    MarkArm;
    Shot('9h_pontos_no_braco');
    N := LastUILink.Sent.Count;
    F.ArmCalSolveClick(nil);
    Pump(200);
    Check((LastUILink.Sent.Count = N) and SameValue(F.Driver.JointPositions[2], 45, 1) and SameValue(F.Driver.JointPositions[3], -30, 1),
      Format('pontos: Calcular ja calibra e o braco nao se move: %.1f %.1f ', [F.Driver.JointPositions[2], F.Driver.JointPositions[3]]) + F.StatusText);
    Check(Pos('Braco calibrado', F.StatusText) > 0, 'pontos: avisa que calibrou: ' + F.StatusText);
    Shot('9i_braco_calibrado');
    F.ArmCalSolveClick(nil);
    Check(SameValue(F.Driver.JointPositions[2], 45, 1), 'pontos: calcular de novo nao soma duas vezes');
    { o movimento usa a calibracao: 50 graus no programa = 45 no servo }
    F.ArmCalMarkClick(nil);
    MarkArm;
    LastUILink.Push('BRACO:3=80'#10);
    Pump(100);
    F.ArmCalSolveClick(nil);
    Check(Pos('mudou de posicao', F.StatusText) > 0, 'pontos: braco andou depois dos pontos: ' + F.StatusText);
    LastUILink.Push('BRACO:3=70'#10);
    Pump(100);

    { mesa: o mesmo X e Y duas vezes e recusado na hora }
    F.VisionStore.FindCamera('cam_teste').Calibration.Clear;
    F.CameraView.Mode := ctmCalibrate;
    ClickAt(100, 100); ClickAt(200, 200);
    Check((F.VisionStore.FindCamera('cam_teste').Calibration.PointCount = 1) and (Pos('ja foi usado', F.StatusText) > 0),
      'mesa: X e Y repetidos sao recusados: ' + F.StatusText);
    F.VisionStore.FindCamera('cam_teste').Calibration.Clear;
    F.CameraView.Mode := ctmView;

    { arrastar no desenho }
    F.ShowStep(2);
    Check(not F.CamLiveOn, 'ao vivo: sair da etapa Visao desliga a camera');
    V := TViewMouse(F.ArmView);
    V.SetPreset(mvpFront);
    F.CopyPoseClick(nil);
    Pump(100);
    F.MoveOnRelease.Checked := False;
    Q := Copy(F.Driver.JointPositions);
    N := LastUILink.Sent.Count;
    K := F.ArmView.NodePoint(3).Y;
    Drag(3, 6, -14);
    Pump(200);
    Check((LastUILink.Sent.Count = N) and (F.ArmView.NodePoint(3).Y < K) and not SameValue(F.Target[2], Q[2], 0.5) and
      SameValue(F.Target[3], Round(Q[3]), 1) and SameValue(F.Target[1], Q[1], 0.5),
      Format('arrastar o cotovelo gira so o ombro e, sem Mover ao soltar, nada sai: %.1f %.1f %.1f / %.1f %.1f %.1f y %d %d n %d ', [Q[1], Q[2], Q[3], F.Target[1], F.Target[2], F.Target[3], K, F.ArmView.NodePoint(3).Y, LastUILink.Sent.Count - N]) + F.StatusText);
    F.MoveOnRelease.Checked := True;
    Pump(200);
    Check(LastUILink.Sent.Count = N, 'arrastar: marcar a opcao nao envia o ajuste de antes');
    F.CopyPoseClick(nil);
    Pump(100);
    Drag(3, 6, -14, False);
    Pump(200);
    Check((LastUILink.Sent.Count = N) and F.ArmView.ArmDragging, 'arrastar: com o botao apertado nada sai');
    Shot('9j_arrastando');
    P := F.ArmView.NodePoint(3);
    V.MouseUp(mbLeft, [], P.X, P.Y);
    Q := Copy(F.Target);
    WaitIdle;
    Check((LastUILink.Sent.Count > N) and SameValue(F.Driver.JointPositions[2], Q[2], 1), Format('arrastar: ao soltar o braco acompanha: %.1f %.1f ', [F.Driver.JointPositions[2], Q[2]]) + F.StatusText);
    S := '';
    for I := N to LastUILink.Sent.Count - 1 do S := S + LastUILink.Sent[I] + ' ';
    { o servo recebe o angulo com a calibracao: 90 + programa - 5 }
    Check(Pos(IntToStr(Round(90 + Q[2] - 5)), S) > 0, 'arrastar: o servo recebe o angulo calibrado: ' + S);
    { garra -> cotovelo; de cima -> base }
    F.CopyPoseClick(nil);
    Q := Copy(F.Target);
    Drag(4, 0, 12, False);
    Check(not SameValue(F.Target[3], Q[3], 0.5) and SameValue(F.Target[2], Q[2], 0.6), 'arrastar a garra dobra o cotovelo');
    N := LastUILink.Sent.Count;
    F.StopClick(nil);
    P := F.ArmView.NodePoint(4);
    V.MouseUp(mbLeft, [], P.X, P.Y);
    Pump(200);
    Check((LastUILink.Sent.Count - N <= 1) and (F.Driver.State <> rdsMoving), 'arrastar: PARAR no meio cancela o ajuste');
    if F.Driver.State <> rdsEnabled then F.EnableClick(nil);
    Pump(200);
    F.MoveOnRelease.Checked := False;
    F.CopyPoseClick(nil);
    V.SetPreset(mvpTop);
    Q := Copy(F.Target);
    Drag(4, 0, 30);
    Check(not SameValue(F.Target[1], Q[1], 0.5) and SameValue(F.Target[2], Q[2], 0.6) and SameValue(F.Target[3], Q[3], 0.6), Format('arrastar de cima gira a base: %.1f %.1f %.1f / %.1f %.1f %.1f', [Q[1], Q[2], Q[3], F.Target[1], F.Target[2], F.Target[3]]));
    { fora dos limites o alvo para no limite }
    V.SetPreset(mvpFront);
    F.CopyPoseClick(nil);
    Drag(3, -600, 600);
    Check((F.Target[2] >= F.Prog.Profile.Joints[2].MinValue) and (F.Target[2] <= F.Prog.Profile.Joints[2].MaxValue), 'arrastar: respeita o limite da junta');
    { desligado so o desenho muda, e habilitar depois nao move }
    F.ShowStep(5);
    F.ArmCalRemoveClick(nil);
    Check(SameValue(F.Driver.JointPositions[3], -20, 90) and (Pos('removida', F.StatusText) > 0), 'pontos: remover calibracao: ' + F.StatusText);
    F.ShowStep(2);
    F.MoveOnRelease.Checked := True;
    F.Driver.Disconnect;
    Pump(50);
    F.HomeClick(nil);
    Pump(50);
    Drag(3, 6, -14);
    Check(Pos('So o desenho mudou', F.StatusText) > 0, 'arrastar desligado: ' + F.StatusText);
    F.ConnectClick(nil);
    LastUILink.Push('BRACO:1=90'#10'BRACO:2=130'#10'BRACO:3=70'#10'MAN para ajuda'#10);
    Pump(50);
    F.Driver.AuthorizePhysicalMotion('teste');
    F.EnableClick(nil);
    Pump(400);
    S := LastUILink.Sent.Text;
    Check((F.Driver.State = rdsEnabled) and (Pos('MOVESERVO', S) = 0) and (Pos('MOVEPASSO', S) = 0), 'arrastar: habilitar depois nao move o braco: ' + S);
    F.MoveOnRelease.Checked := False;
    F.StopClick(nil);
    F.Driver.Disconnect;
  finally
    MACameraFactory := OldFactory;
  end;
end;

procedure TestServoCal;
var
  C: TMAServoCalForm; OldFactory: TMACameraFactoryFunc; V: TMALiveForm; PicName: string; N, K: Integer; T0: QWord; Err: string; L: TStringList;

  function ActiveCorrections: Integer;
  var V: TMAServoCorrections; J: Integer;
  begin
    Result := 0;
    V := TMASerialRobotDriver(F.Driver).ServoCorrections;
    for J := 0 to High(V) do if V[J].Active then Inc(Result);
  end;

  procedure WaitCal;
  begin
    T0 := GetTickCount64;
    while C.Busy and (GetTickCount64 - T0 < 45000) do Pump(20);
  end;

  procedure CalShot(const AName: string);
  var Pic: TPortableNetworkGraphic; B: TBitmap;
  begin
    if ShotDir = '' then Exit;
    Pump(100);
    B := C.GetFormImage; Pic := TPortableNetworkGraphic.Create;
    try
      Pic.Assign(B);
      Pic.SaveToFile(IncludeTrailingPathDelimiter(ShotDir) + AName + '.png');
    finally Pic.Free; B.Free; end;
  end;

  procedure LiveShot(const AName: string);
  var Pic: TPortableNetworkGraphic; B: TBitmap;
  begin
    if ShotDir = '' then Exit;
    B := V.GetFormImage; Pic := TPortableNetworkGraphic.Create;
    try
      Pic.Assign(B);
      Pic.SaveToFile(IncludeTrailingPathDelimiter(ShotDir) + AName + '.png');
    finally Pic.Free; B.Free; end;
  end;

begin
  OldFactory := MACameraFactory;
  MACameraFactory := @CalCameraFactory;
  MAGeminiPost := @CalGoogle;
  MAConfirmConnect := @FakeConfirmDetect;
  MACreateSerialLink := @CalLinkFactory;
  try
    F.StopClick(nil);
    F.Driver.Disconnect;
    Pump(50);
    F.SetSimulation(False);
    Check(not F.Driver.Simulated, 'calibracao: equipamento real (de mentira)');
    Check(F.VisionStore.FindCamera('cam_teste') <> nil, 'calibracao: camera cadastrada');
    F.ServoCalClick(nil);
    C := F.ServoCalForm;
    Check((C <> nil) and C.Visible, 'calibracao: tela abre pelo menu');
    K := C.CameraField.Items.IndexOf('cam_teste');
    C.CameraField.ItemIndex := K;
    Check((K >= 0) and (C.JointField.Items.Count = 3), Format('calibracao: base, ombro e cotovelo: %d', [C.JointField.Items.Count]));
    ConfirmAnswer := True;
    ConfirmCalls := 0;
    C.ProbeButton.OnClick(nil);
    Check(not C.Busy and (CalCalls = 0) and (ConfirmCalls = 0), 'calibracao: sem chave nada sai: ' + C.StatusLabel.Caption);
    C.LocalButton.OnClick(nil);
    WaitCal;
    Check((C.Calibrator.Outcome = coDone) and (CalCalls = 0) and (C.Calibrator.Image.Width = 640), 'calibracao: tirar foto nao envia nada: ' + C.StatusLabel.Caption);
    C.SendArea := Rect(200, 90, 560, 440);
    CalShot('9a_tirar_foto');
    C.SendArea := Rect(0, 0, 0, 0);
    C.KeyField.Text := 'CHAVE-DE-TESTE';
    C.RememberField.Checked := True;

    ConfirmAnswer := False;
    C.ProbeButton.OnClick(nil);
    Check(not C.Busy and (ConfirmCalls = 1) and (CalCalls = 0), 'calibracao: Nao na pergunta nao manda foto');
    ConfirmAnswer := True;
    C.ProbeButton.OnClick(nil);
    WaitCal;
    Check((C.Calibrator.Outcome = coDone) and (CalCalls = 1) and (F.Driver.State = rdsDisconnected) and
      not C.ApplyButton.Enabled, 'calibracao: testar foto funciona sem conectar o robo: ' + C.StatusLabel.Caption);
    CalShot('9_calibrar_foto');
    C.StartButton.OnClick(nil);
    Check(not C.Busy, 'calibracao: ensaio recusado com o robo desconectado');

    F.PortCombo.Text := 'COM7';
    F.MmStepEdit.Text := '0.1';
    F.ConnectClick(nil);
    Check((F.Driver.State = rdsConnected) and (LastUILink <> nil), 'calibracao: conecta ao Doctor: ' + F.StatusText);
    if LastUILink = nil then Exit;
    LastUILink.Push('BRACO:1=90'#10'BRACO:2=130'#10'BRACO:3=70'#10'MAN para ajuda'#10);
    Pump(50);
    F.Driver.AuthorizePhysicalMotion('teste');
    F.EnableClick(nil);
    Pump(300);
    Check(F.Driver.State = rdsEnabled, 'calibracao: robo habilitado: ' + F.StatusText);

    { ombro com o curso todo passaria abaixo da mesa: nem pergunta, nem move }
    N := LastUILink.Sent.Count;
    K := C.JointField.ItemIndex;
    ConfirmCalls := 0;
    C.JointField.ItemIndex := 1;
    C.SpanField.Text := '180';
    C.StartButton.OnClick(nil);
    Check(not C.Busy and (ConfirmCalls = 0) and (LastUILink.Sent.Count = N) and (Pos('abaixo da mesa', C.StatusLabel.Caption) > 0),
      'calibracao: ensaio que passaria abaixo da mesa recusado antes de mover: ' + C.StatusLabel.Caption);
    CalShot('9c_mesa');
    C.SpanField.Text := '60';
    C.JointField.ItemIndex := K;

    N := LastUILink.Sent.Count;
    C.ProbeButton.OnClick(nil);
    WaitCal;
    Check((C.Calibrator.Outcome = coDone) and (LastUILink.Sent.Count = N) and (Pos('(', C.ResultText.Text) > 0),
      'calibracao: compara o angulo da foto com o do programa: ' + C.ResultText.Text);
    CalShot('9a2_foto_e_programa');
    { todos os segmentos na mesma foto: o programa se ajusta e o braco nao se move }
    N := LastUILink.Sent.Count; K := CalCalls;
    C.PoseButton.OnClick(nil);
    WaitCal;
    Check((C.Calibrator.Outcome = coDone) and (CalCalls = K + 3) and (LastUILink.Sent.Count = N) and C.ApplyButton.Enabled and
      (Pos('62', C.ResultText.Text) > 0), 'ajuste pela foto: mede ombro e cotovelo parado: ' + C.ResultText.Text + C.StatusLabel.Caption);
    Check(ActiveCorrections = 0, 'ajuste pela foto: medir nao aplica nada');
    CalShot('9f_ajuste_medido');
    C.ApplyButton.OnClick(nil);
    Pump(200);
    Check((LastUILink.Sent.Count = N) and SameValue(F.Driver.JointPositions[3], -27, 1) and SameValue(F.Driver.JointPositions[2], 40, 1) and
      not C.ApplyButton.Enabled, Format('ajuste pela foto: o programa mostra o angulo real sem mover: %.1f ', [F.Driver.JointPositions[3]]) + C.StatusLabel.Caption);
    CalShot('9g_ajuste_aplicado');
    K := C.JointField.ItemIndex;
    C.RemoveButton.OnClick(nil);
    C.JointField.ItemIndex := 1;
    C.RemoveButton.OnClick(nil);
    C.JointField.ItemIndex := K;
    Check((ActiveCorrections = 0) and SameValue(F.Driver.JointPositions[3], -20, 0.1), 'ajuste pela foto: remover volta a leitura de antes');
    { foto velha nao ajusta o braco que ja mudou de lugar }
    C.PoseButton.OnClick(nil);
    WaitCal;
    LastUILink.Push('BRACO:3=80'#10);
    Pump(50);
    C.ApplyButton.OnClick(nil);
    Check((ActiveCorrections = 0) and (Pos('mudou de posicao', C.StatusLabel.Caption) > 0), 'ajuste pela foto: braco andou depois da foto: ' + C.StatusLabel.Caption);
    LastUILink.Push('BRACO:3=70'#10);
    Pump(50);
    CalSimCam := True;
    N := LastUILink.Sent.Count;
    C.StartButton.OnClick(nil);
    Pump(100);
    Check(not C.Busy and (LastUILink.Sent.Count = N), 'calibracao: camera simulada recusada com o braco real');
    CalSimCam := False;

    ConfirmAnswer := False;
    C.StartButton.OnClick(nil);
    Pump(100);
    Check(not C.Busy and (LastUILink.Sent.Count = N), 'calibracao: Nao na pergunta nao move o braco');
    ConfirmAnswer := True;
    C.StartButton.OnClick(nil);
    Pump(200);
    F.RunClick(nil);
    Check(C.Busy and not F.Runner.Busy and not C.StartButton.Enabled, 'calibracao: ensaio ocupa o robo: ' + C.StatusLabel.Caption + ' / ' + F.StatusText);
    { parado para fotografar, o robo esta livre no driver, mas o ensaio continua }
    T0 := GetTickCount64;
    while C.Busy and (F.Driver.State <> rdsEnabled) and (GetTickCount64 - T0 < 10000) do Pump(5);
    F.RunClick(nil);
    Check(C.Busy and not F.Runner.Busy and (F.Driver.State = rdsEnabled) and (Pos('calibracao', F.StatusText) > 0),
      'calibracao: entre um movimento e outro a sequencia nao comeca: ' + F.StatusText);
    F.StopClick(nil);
    N := LastUILink.Sent.Count;
    Pump(300);
    Check(not C.Busy and (C.Calibrator.Outcome = coCancelled) and (LastUILink.Sent.Count = N) and not C.ApplyButton.Enabled,
      'calibracao: PARAR interrompe o ensaio e nada mais e enviado');

    if F.Driver.State <> rdsEnabled then F.EnableClick(nil);
    Pump(200);
    Check(F.Driver.State = rdsEnabled, 'calibracao: robo habilitado de novo: ' + F.StatusText);

    { camera ao vivo, gravacao e teste de movimento }
    MALiveFolder := GetTempDir + 'multiarm_ao_vivo_teste';
    F.LiveClick(nil);
    V := F.LiveForm;
    V.PowerButton.OnClick(nil);
    Check(not V.Live, 'ao vivo: Desligar solta a camera');
    V.TurnOn('cam_teste');
    Pump(500);
    Check(V.Live and V.RecordButton.Enabled, 'ao vivo: imagem na tela: ' + V.StatusLabel.Caption);
    V.PhotoButton.OnClick(nil);
    PicName := Copy(V.StatusLabel.Caption, Pos(MALiveFolder, V.StatusLabel.Caption), 500);
    Check(FileExists(PicName), 'ao vivo: foto salva: ' + V.StatusLabel.Caption);
    SysUtils.DeleteFile(PicName);
    V.RecordButton.OnClick(nil);
    Check(V.Recording, 'ao vivo: gravando');
    ConfirmAnswer := False;
    N := LastUILink.Sent.Count;
    C.MoveButton.OnClick(nil);
    Pump(100);
    Check(not C.Busy and (LastUILink.Sent.Count = N), 'movimento: Nao na pergunta nao move');
    ConfirmAnswer := True;
    K := CalCalls;
    C.MoveButton.OnClick(nil);
    Check(C.Busy and not C.StartButton.Enabled and not C.MoveButton.Enabled, 'movimento: ocupa o robo: ' + C.StatusLabel.Caption);
    T0 := GetTickCount64;
    while (C.MoveCheck.State <> msMoved) and C.Busy and (GetTickCount64 - T0 < 20000) do Pump(20);
    LiveShot('9c_ao_vivo');
    WaitCal;
    Check((C.MoveCheck.Outcome = coDone) and (C.MoveCheck.Verdict = mvMoved) and (CalCalls = K) and
      not C.ApplyButton.Enabled, 'movimento: camera viu a junta andar e voltar, sem Google: ' + C.StatusLabel.Caption);
    CalShot('9d_testar_movimento');
    CalFrozen := True;
    C.MoveButton.OnClick(nil);
    WaitCal;
    CalFrozen := False;
    Check((C.MoveCheck.Outcome = coFailed) and (C.MoveCheck.Verdict = mvStill), 'movimento: braco parado e avisado: ' + C.StatusLabel.Caption);
    C.MoveButton.OnClick(nil);
    Pump(700);
    F.StopClick(nil);
    N := LastUILink.Sent.Count;
    Pump(300);
    Check(not C.Busy and (C.MoveCheck.Outcome = coCancelled) and (LastUILink.Sent.Count = N), 'movimento: PARAR interrompe');
    V.RecordButton.OnClick(nil);
    PicName := Copy(V.StatusLabel.Caption, Pos(MALiveFolder, V.StatusLabel.Caption), 500);
    Check(not V.Recording and FileExists(PicName), 'ao vivo: video salvo: ' + V.StatusLabel.Caption);
    if ShotDir <> '' then CopyFile(PicName, IncludeTrailingPathDelimiter(ShotDir) + '9e_video.avi');
    SysUtils.DeleteFile(PicName);
    RemoveDir(MALiveFolder);
    V.Close;
    Check(not V.Live, 'ao vivo: fechar a janela solta a camera');
    if F.Driver.State <> rdsEnabled then F.EnableClick(nil);
    Pump(200);
    C.StartButton.OnClick(nil);
    WaitCal;
    Check((C.Calibrator.Outcome = coDone) and C.Calibrator.Fit.Ok and SameValue(C.Calibrator.Fit.Scale, 0.95, 0.04) and
      SameValue(C.Calibrator.Fit.Offset, -8, 1.5), 'calibracao: mede o erro do cotovelo: ' + C.StatusLabel.Caption);
    Check(ActiveCorrections = 0, 'calibracao: medir nao aplica nada');
    CalShot('9b_calibrar_resultado');
    N := LastUILink.Sent.Count;
    C.ApplyButton.OnClick(nil);
    Pump(200);
    Check((Length(TMASerialRobotDriver(F.Driver).ServoCorrections) = 3) and
      TMASerialRobotDriver(F.Driver).ServoCorrections[2].Active and (LastUILink.Sent.Count = N),
      'calibracao: Aplicar liga a correcao sem mover');

    C.VerifyField.Checked := True;
    C.StartButton.OnClick(nil);
    WaitCal;
    Check((C.Calibrator.Outcome = coDone) and (C.Calibrator.Fit.MeanBefore < 1.5) and not C.ApplyButton.Enabled,
      'calibracao: conferir com a correcao mostra erro pequeno: ' + C.StatusLabel.Caption);

    F.Driver.Disconnect;
    F.ConnectClick(nil);
    Check((F.Driver.State = rdsConnected) and (Length(TMASerialRobotDriver(F.Driver).ServoCorrections) = 3) and
      TMASerialRobotDriver(F.Driver).ServoCorrections[2].Active, 'calibracao: correcao salva volta ao conectar');
    C.RemoveButton.OnClick(nil);
    Check(not TMASerialRobotDriver(F.Driver).ServoCorrections[2].Active, 'calibracao: remover desliga a correcao');

    L := TStringList.Create;
    try
      L.LoadFromFile(ServoCalFile);
      Check((Pos('chave_dpapi=', L.Text) > 0) and (Pos('CHAVE-DE-TESTE', L.Text) = 0), 'calibracao: chave guardada so cifrada');
    finally L.Free; end;
    Check(Pos('CHAVE-DE-TESTE', MultiArmAudit.ReadTail(5000)) = 0, 'calibracao: chave fora da auditoria');
    C.Close;
    F.ServoCalClick(nil);
    C := F.ServoCalForm;
    Check(C.KeyField.Text = 'CHAVE-DE-TESTE', 'calibracao: chave lembrada ao reabrir');
    C.RememberField.Checked := False;
    C.ProbeButton.OnClick(nil);
    WaitCal;
    L := TStringList.Create;
    try
      L.LoadFromFile(ServoCalFile);
      Check(Pos('chave_dpapi=', L.Text) = 0, 'calibracao: desmarcar apaga a chave guardada');
    finally L.Free; end;
    C.Close;
    F.DisableClick(nil);
    Check(Pos('corte a energia', F.StatusText) > 0, 'desabilitar avisa que os servos continuam com forca: ' + F.StatusText);
    F.Driver.Disconnect;
    Pump;
  finally
    MACameraFactory := OldFactory;
    MAGeminiPost := nil;
    MAConfirmConnect := nil;
    MACreateSerialLink := nil;
  end;
end;

var
  CamEntry: TMACameraEntry;

begin
  ShotDir := '';
  for I := 1 to ParamCount - 1 do
    if ParamStr(I) = '--shots' then ShotDir := ParamStr(I + 1);
  if ShotDir <> '' then ForceDirectories(ShotDir);
  RequireDerivedFormResource := False;
  Application.Initialize;
  Catcher := TCatcher.Create;
  Application.OnException := @Catcher.Caught;
  SuiteSetLang(slPtBR, False);
  Application.CreateForm(TMultiArmForm, F);
  F.Show;
  Pump;

  { abre sem conexao e sem movimento }
  Check(F.Driver.State = rdsDisconnected, 'abre desconectado');
  Check((F.Driver is TMADoctorDriver) and not F.Driver.Simulated, 'conexao comeca no driver real do Doctor');
  Check(F.Prog.Profile.Id = 'doctor.robo01', 'robo inicial e o Doctor');
  Check(HasTrack(F.Prog.Profile), 'Doctor comeca com a esteira');
  Check(F.Prog.Profile.AllowedMode = ramPhysicalAllowed, 'perfil do Doctor permite movimento fisico (com autorizacao)');
  Shot('1_robo');
  for I := 0 to F.ComponentCount - 1 do
    if (F.Components[I] is TScrollBox) and TScrollBox(F.Components[I]).IsVisible then
      TScrollBox(F.Components[I]).VertScrollBar.Position := 760;
  Application.ProcessMessages;
  Shot('1b_robo_firmware');

  { T2: procurar portas nao abre porta; detectar pergunta (padrao Nao) e preserva porta }
  MAListPorts := @FakeListPorts;
  MAConfirmDetect := @FakeConfirmDetect;
  MAProbeDoctor := @FakeProbeDoctor;
  try
    F.PortCombo.Text := 'COM5';
    F.FwPortCombo.Text := 'COM5';
    ProbedPorts := '';
    ConfirmCalls := 0;
    F.PortsRefreshClick(F.PortCombo);
    F.FwPortsClick(F.FwPortCombo);
    Check((ProbedPorts = '') and (ConfirmCalls = 0), 'Procurar portas nao abre nenhuma porta');
    Check((F.PortCombo.Items.Count = 2) and (F.PortCombo.Text = 'COM5'), 'Procurar portas lista e mantem porta escolhida');

    ConfirmAnswer := False;
    DoctorPort := 'COM7';
    ProbedPorts := '';
    ConfirmCalls := 0;
    F.DetectDoctorClick(nil);
    Check((ConfirmCalls = 1) and (Pos('COM3', LastConfirmMsg) > 0) and (Pos('COM7', LastConfirmMsg) > 0) and
      (Pos('reiniciar', LastConfirmMsg) > 0), 'Detectar pergunta mostrando as portas e avisando sobre reinicio');
    Check(ProbedPorts = '', 'resposta Nao nao abre nenhuma porta');
    Check((F.PortCombo.Text = 'COM5') and (F.FwPortCombo.Text = 'COM5'), 'resposta Nao mantem a porta escolhida');

    ConfirmAnswer := True;
    DoctorPort := '';
    ProbedPorts := '';
    F.DetectDoctorClick(nil);
    Check((Pos('COM3', ProbedPorts) > 0) and (Pos('COM7', ProbedPorts) > 0), 'Detectar com Sim testa as portas');
    Check((F.PortCombo.Text = 'COM5') and (F.FwPortCombo.Text = 'COM5'), 'sem Doctor mantem a porta escolhida');

    ConfirmAnswer := True;
    DoctorPort := 'COM7';
    ProbedPorts := '';
    F.DetectDoctorClick(nil);
    Check((Pos('COM7 - Doctor (v1.2)', F.PortCombo.Text) > 0) and
      (Pos('COM7 - Doctor (v1.2)', F.FwPortCombo.Text) > 0), 'Doctor achado quando existe');
  finally
    MAListPorts := nil;
    MAConfirmDetect := nil;
    MAProbeDoctor := nil;
  end;

  { T9: conectar ao Doctor pergunta (padrao Nao), usa pose BRACO: e espera MAN para ajuda }
  MAConfirmConnect := @FakeConfirmDetect;
  MACreateSerialLink := @FakeCreateUILink;
  try
    F.PortCombo.Text := 'COM7';
    ConfirmAnswer := False;
    FakeLinkOpened := False;
    LastUILink := nil;
    F.ConnectClick(nil);
    Check((F.Driver.State = rdsDisconnected) and (not FakeLinkOpened), 'T9 UI: Nao na confirmacao nao abre a porta');

    ConfirmAnswer := True;
    F.ConnectClick(nil);
    Check((F.Driver.State = rdsConnected) and (LastUILink <> nil) and LastUILink.Opened, 'T9 UI: Sim abre a porta');
    Check(SameValue(F.Driver.JointPositions[1], -89), 'T9 UI: pose inicial -89 apos conectar');
    F.EnableClick(nil);
    Check((F.Driver.State = rdsConnected) and (LastUILink.Sent.Count = 0), 'T9 UI: nao habilita nem envia antes de MAN para ajuda');
    LastUILink.Push('BRACO:1=100'#10'MAN para ajuda'#10);
    Pump(50);
    Check(SameValue(F.Driver.JointPositions[1], 10), 'T9 UI: pose segue BRACO:1=100');
    Check(TMASerialRobotDriver(F.Driver).BootReady, 'T9 UI: MAN para ajuda libera partida');
    { T3 UI: mensagem de PARAR muda entre protocolo sem parada (Doctor) e com parada }
    F.StopClick(nil);
    Check((Pos('termina no equipamento', F.StatusText) > 0) and (Pos('parada fisica', F.StatusText) > 0),
      'T3 UI: PARAR no Doctor avisa que movimento termina no equipamento: ' + F.StatusText);
    F.Driver.Disconnect;
    Pump;
  finally
    MAConfirmConnect := nil;
    MACreateSerialLink := nil;
  end;

  { exemplo e validacao }
  F.DemoClick(nil);
  Pump;
  Check(F.Prog.Count = 14, 'exemplo com 14 passos');
  Check(HasTrack(F.Prog.Profile) and (F.Prog.Profile.JointCount = 4), 'Doctor do exemplo sobre a esteira');
  F.ValidateClick(nil);
  Check(Pos('valida', F.StatusText) > 0, 'exemplo valido: ' + F.StatusText);
  Shot('2_sequencia');

  { executar sem habilitar e recusado }
  F.RunClick(nil);
  Check(not F.Runner.Busy, 'execucao recusada com o robo desconectado');

  { equipamento real desconectado: Habilitar leva a etapa Conexao, nada se move }
  F.EnableToggleClick(nil);
  Pump;
  Check(F.Driver.State = rdsDisconnected, 'sem conexao Habilitar nao liga o equipamento');
  Shot('2b_conexao');
  { simulacao: modo separado, fora da lista de drivers }
  F.SetSimulation(True);
  Check(F.Driver.Simulated, 'simulacao ligada pela barra');

  { conectar, habilitar e executar ate o fim }
  F.EnableToggleClick(nil);
  Pump;
  Check(F.Driver.State = rdsEnabled, 'conectado e habilitado');
  TAIRobotFakeDriver(F.Driver).TimeScale := 6;
  F.ShowStep(3);
  F.RunClick(nil);
  Pump(400);
  Check(F.Runner.Busy, 'sequencia em execucao');
  Shot('3_execucao');
  Check(WaitRunner(60000), 'sequencia termina');
  Check(F.Runner.State = mrsFinished, 'sequencia concluida: ' + F.Runner.Message);
  Last := F.Prog[F.Prog.Count - 1];
  Pose := F.Driver.JointPositions;
  Check((Length(Pose) = Length(Last.Joints)) and SameValue(Pose[0], Last.Joints[0], 0.05) and
    SameValue(Pose[1], Last.Joints[1], 0.05), 'robo termina na ultima pose ensinada');
  Check(SameValue(Pose[0], 225, 0.05), 'esteira volta ao meio do curso');
  Shot('4_concluida');

  { PARAR no meio }
  TAIRobotFakeDriver(F.Driver).TimeScale := 0.5;
  F.RunClick(nil);
  Pump(200);
  F.StopClick(nil);
  Pump;
  Check(F.Runner.State = mrsStopped, 'PARAR interrompe a sequencia');
  Check(Pos('Parado pelo operador', F.StatusText) > 0, 'T3 UI: PARAR em modo com parada usa mensagem padrao');
  Check(F.Driver.State = rdsEnabled, 'robo parado e ainda habilitado');

  { perda de comunicacao: a sequencia para e o robo fica em falha }
  F.RunClick(nil);
  Pump(200);
  F.LinkLossClick(nil);
  Pump(300);
  Check(F.Runner.State = mrsFailed, 'perda de comunicacao interrompe');
  Check(F.Driver.State = rdsFault, 'robo em falha');
  F.ShowStep(1);
  Shot('5_falha');
  F.ResetClick(nil);
  Pump;
  Check(F.Driver.State = rdsConnected, 'reconhecer falha volta desabilitado');

  { ensinar: grava a pose do robo }
  N := F.Prog.Count;
  F.ShowStep(2);
  F.RecordPoseClick(nil);
  Check(F.Prog.Count = N + 1, 'gravar posicao acrescenta um passo');
  Shot('6_manual');
  F.ShowStep(4);
  Check(Pos('MOVEJUNTAS=', F.ScriptText) > 0, 'script gerado da sequencia');
  F.SetScriptText('# teste'#10'VELOCIDADE=50'#10'MOVEESTEIRA=100'#10'MOVESERVO=1,120'#10'GARRA=100');
  S := F.TranslateScriptTo('doctor');
  Check((Pos('MOVESERVO=1,120', S) > 0) and (Pos('MOVESERVO=4,120', S) > 0), 'traduz para o Doctor: ' + S);
  S := F.TranslateScriptTo('ssc32');
  Check((Pos('#0P1833T2000', S) > 0) and (Pos('ERRO', S) > 0), 'SSC-32 traduz o servo e recusa a esteira: ' + S);
  S := F.TranslateScriptTo('gcode');
  Check(Pos('G1 B100.00', S) > 0, 'G-code leva a esteira ao eixo B: ' + S);
  Shot('7_script');

  { idioma: textos do MultiArm seguem o idioma da suite }
  SuiteSetLang(slDeDE, False);
  SuiteTranslateForm(F);
  F.ShowStep(1);
  Pump;
  S := '';
  for I := 0 to F.ComponentCount - 1 do
    if F.Components[I] is TControl then S := S + '|' + TControl(F.Components[I]).Caption;
  Check((Pos('|Verbinden', S) > 0) and (Pos('|Ausführen', S) > 0) and (Pos('Simulation (ohne Gerät)', S) > 0),
    'interface traduzida para o alemao');
  Shot('8_deutsch');
  SuiteSetLang(slPtBR, False);
  SuiteTranslateForm(F);
  S := '';
  for I := 0 to F.ComponentCount - 1 do
    if F.Components[I] is TControl then S := S + '|' + TControl(F.Components[I]).Caption;
  Check(Pos('|Conectar', S) > 0, 'volta ao portugues');
  F.ScriptToSequence;
  Check(F.Prog.Count = 3, 'script vira 3 passos na sequencia: ' + F.StatusText);
  N := F.Prog.Count;

  { ida e volta do arquivo }
  FN := GetTempDir + 'test_multiarm_ui.marm';
  F.Prog.SaveToFile(FN);
  F.Driver.Disconnect;
  Pump;
  Check(F.OpenFile(FN), 'abre o .marm salvo');
  Check(F.Prog.Count = N, 'arquivo com todos os passos');
  DeleteFile(FN);

  F.Prog.Modified := False;
  { T5: controle manual por joystick }
  F.SetSimulation(True);
  if F.Driver.State = rdsDisconnected then F.Driver.Connect;
  if F.Driver.State = rdsConnected then F.Driver.Enable;
  F.ShowStep(PAGE_MANUAL);
  Pump;
  AppJoyWindowActiveHook := @JoyWindowOn;   { o teste roda em segundo plano }
  JoyS := DefaultMAJoystickSettings;
  JoyS.Enabled := True;
  JoyS.DeviceID := 'fake-ui-joy';
  JoyS.SafetyButton := ajLB;
  JoyS.RecordButton := ajY;
  JoyS.JointAxes[0] := 0;
  JoyS.DeadZone := 0.20;
  JoyS.StepDeg := 8.0;
  F.ApplyJoystickSettings(JoyS);
  F.SaveSettings;
  F.LoadSettings;
  Check(F.JoySettings.Enabled and (F.JoySettings.SafetyButton = ajLB),
    'T5 UI: configuracao do joystick salva e relida');

  InitCount := F.Prog.Count;
  InSt := Default(TAIJoystickState);
  InSt.Connected := True;
  InSt.DeviceID := 'fake-ui-joy';
  InSt.Axes[0] := 0.8;
  F.StepJoystick(InSt, 100);
  Check(not F.JoyControl.OwnMotion, 'T5 UI: sem seguranca nao envia');

  InSt.Controls[ajLB] := True;
  InSt.Axes[0] := 0.15;
  F.StepJoystick(InSt, 200);
  Check(not F.JoyControl.OwnMotion, 'T5 UI: zona morta nao envia');

  InSt.Axes[0] := 1.0;
  InSt.Controls[ajY] := True;
  F.StepJoystick(InSt, 300);
  Check(F.JoyControl.OwnMotion, 'T5 UI: envia movimento com seguranca ativa');
  Check(F.Prog.Count = InitCount + 1, 'T5 UI: botao Gravar posicao registra passo');
  Check(F.Driver.State = rdsMoving, 'T5 UI: robo em movimento pelo joystick');
  { ainda segurando: o movimento segue, sem parar a cada leitura }
  InSt.Controls[ajY] := False;
  F.StepJoystick(InSt, 340);
  F.StepJoystick(InSt, 400);
  Check((F.Driver.State = rdsMoving) and F.JoyControl.OwnMotion, 'T5 UI: segurando o botao o movimento continua');

  InSt.Controls[ajLB] := False;
  F.StepJoystick(InSt, 420);
  Check(not F.JoyControl.OwnMotion, 'T5 UI: soltar seguranca para envio');
  Check(F.Driver.State = rdsEnabled, 'T5 UI: soltar a seguranca PARA o robo no meio do movimento');
  Pose := Copy(F.Driver.JointPositions);
  Sleep(150); Pump;
  Check(SameValue(F.Driver.JointPositions[0], Pose[0], 1e-6), 'T5 UI: robo fica parado depois de soltar');

  { soltar so a alavanca, desconectar e perder a janela tambem param }
  for I := 1 to 3 do
  begin
    InSt.Connected := True; InSt.Axes[0] := -1.0; InSt.Controls[ajLB] := True;
    F.StepJoystick(InSt, 1000 * I);
    Check(F.Driver.State = rdsMoving, 'T5 UI: volta a mover ' + IntToStr(I));
    case I of
      1: InSt.Axes[0] := 0;
      2: InSt.Connected := False;
      3: AppJoyWindowActiveHook := @JoyWindowOff;
    end;
    F.StepJoystick(InSt, 1000 * I + 40);
    Check(F.Driver.State = rdsEnabled, 'T5 UI: parou no meio do movimento, caso ' + IntToStr(I));
  end;
  InSt.Connected := True; InSt.Axes[0] := -1.0; InSt.Controls[ajLB] := True;
  F.StepJoystick(InSt, 5000);
  Check((F.Driver.State = rdsEnabled) and not F.JoyControl.OwnMotion, 'T5 UI: janela em segundo plano nao move');
  AppJoyWindowActiveHook := @JoyWindowOn;

  { T6: ponto de parada e desfazer/refazer na sequencia }
  F.ShowStep(PAGE_SEQ);
  Pump;
  Check(F.Prog.Count > 0, 'T6 UI: sequencia tem passos');
  F.BreakCheck.Checked := True;
  Pump;
  Check(F.Prog[F.Prog.Count - 1].Breakpoint, 'T6 UI: marca ponto de parada no passo');
  F.UndoSequence;
  Pump;
  Check(not F.Prog[F.Prog.Count - 1].Breakpoint, 'T6 UI: desfazer remove ponto de parada');
  F.RedoSequence;
  Pump;
  Check(F.Prog[F.Prog.Count - 1].Breakpoint, 'T6 UI: refazer restaura ponto de parada');
  { valor recusado nao gasta o desfazer nem apaga o refazer }
  F.UndoSequence;
  Pump;
  Check(F.Prog.CanRedo and (F.Prog[F.Prog.Count - 1].Kind = mskMove), 'T6 UI: ha o que refazer');
  F.SpeedField.Text := '500';
  N := 0;
  for I := 0 to F.ComponentCount - 1 do
    if (F.Components[I] is TSuiteButton) and (TSuiteButton(F.Components[I]).Caption = SuiteTr('Aplicar')) then
    begin
      Inc(N);
      TSuiteButton(F.Components[I]).OnClick(F.Components[I]);
    end;
  Check(N = 1, 'T6 UI: botao de aplicar o passo');
  Check(F.Prog.CanRedo, 'T6 UI: velocidade recusada mantem o refazer');
  F.RedoSequence;
  Pump;
  Check(F.Prog[F.Prog.Count - 1].Breakpoint, 'T6 UI: refazer depois de valor recusado');

  { T10: menu suspenso e selecao de dispositivo webcam / Kinect }
  Check(MenuNames(F.MainMenu.Items) = 'Arquivo|Configuracoes|Sobre|Sair',
    'T10 UI: menu Arquivo, Configuracoes, Sobre e Sair: ' + MenuNames(F.MainMenu.Items));
  Check(MenuNames(F.MainMenu.Items[0]) = 'Abrir...|Salvar|Salvar como...',
    'T10 UI: menu Arquivo: ' + MenuNames(F.MainMenu.Items[0]));
  Check((F.MainMenu.Items[1].Items[0].Caption = SuiteTr('Parametros...')) and
    Assigned(F.MainMenu.Items[1].Items[0].OnClick), 'T10 UI: Configuracoes comeca por Parametros');
  Check(Assigned(F.MainMenu.Items[2].OnClick) and Assigned(F.MainMenu.Items[3].OnClick),
    'T10 UI: Sobre e Sair abrem direto');
  Check((F.WebcamMenu <> nil) and (F.KinectMenu <> nil),
    'T10 UI: menu Dispositivo tem submenus Webcam e Kinect');

  AppListCameraDevicesHook := @FakeListCamDevices;
  try
    F.RefreshDeviceMenus;
    Check((F.WebcamMenu.Count = 2) and (F.KinectMenu.Count = 1),
      'T10 UI: submenus listam webcams e Kinects detectados');

    F.ShowStep(PAGE_VISION);
    F.VisionCamNameEdit.Text := 'cam_teste';
    F.VisionCamKindBox.ItemIndex := 1;
    if Assigned(F.VisionCamKindBox.OnChange) then
      F.VisionCamKindBox.OnChange(F.VisionCamKindBox);
    Pump;
    Check(F.VisionCamDeviceBox.Visible and (F.VisionCamDeviceBox.Items.Count = 2),
      'T10 UI: tipo Webcam exibe combo de dispositivos preenchido');
    F.VisionCamDeviceBox.ItemIndex := 1;
    if Assigned(F.VisionCamDeviceBox.OnChange) then
      F.VisionCamDeviceBox.OnChange(F.VisionCamDeviceBox);
    Check(F.VisionCamSourceEdit.Text = '1',
      'T10 UI: selecionar webcam no combo atualiza indice');

    Check(F.SelectCameraDevice(mckKinectV1, 0, '0: Microsoft Kinect (Xbox 360)'),
      'T10 UI: seleciona Kinect pelo menu');
    CamEntry := F.VisionStore.FindCamera('cam_teste');
    Check((CamEntry <> nil) and (CamEntry.Kind = mckKinectV1) and (CamEntry.CameraIndex = 0),
      'T10 UI: Kinect salvo na camera ativa');
    Check(F.KinectMenu.Items[0].Checked and (F.VisionCamKindBox.ItemIndex = 2),
      'T10 UI: menu e pagina Visao sincronizados com Kinect');

    Check(F.SelectCameraDevice(mckWebcam, 1, '1 - Integrated Camera'),
      'T10 UI: seleciona webcam 1 pelo menu');
    CamEntry := F.VisionStore.FindCamera('cam_teste');
    Check((CamEntry <> nil) and (CamEntry.Kind = mckWebcam) and (CamEntry.CameraIndex = 1),
      'T10 UI: webcam 1 salva na camera ativa');
    Check(F.WebcamMenu.Items[1].Checked and (not F.WebcamMenu.Items[0].Checked),
      'T10 UI: item da webcam selecionada fica marcado no menu');
  finally
    AppListCameraDevicesHook := nil;
  end;

  { T11: auditarm.log e opcoes de auditoria }
  Check((MultiArmAudit.Config.LogFile <> '') and FileExists(MultiArmAudit.Config.LogFile),
    'T11 UI: auditarm.log criado na pasta de configuracao');
  Check(Pos('INICIO', MultiArmAudit.ReadTail(50)) > 0,
    'T11 UI: auditarm.log registra INICIO');
  Check(Pos('DISPOSITIVO_CAMERA', MultiArmAudit.ReadTail(50)) > 0,
    'T11 UI: auditarm.log registra selecao de camera');
  MultiArmAudit.SetCategoryEnabled(acSerial, False);
  MultiArmAudit.Write(acSerial, 'TX', 'IGNORADO');
  Check(Pos('IGNORADO', MultiArmAudit.ReadTail(20)) = 0,
    'T11 UI: filtro de categoria desativada bloqueia registro');
  MultiArmAudit.SetCategoryEnabled(acSerial, True);

  try
    TestServoCal;
    TestArmPoints;
  except
    on E: Exception do
    begin
      Check(False, 'calibracao: ' + E.ClassName + ': ' + E.Message);
      DumpExceptionBackTrace(Output);
    end;
  end;
  F.Prog.Modified := False;
  F.Free;
  if Failures = 0 then
    Writeln('MultiArm UI: OK checks=', Checks)
  else
  begin
    Writeln('MultiArm UI: ', Failures, ' falha(s) em ', Checks, ' verificacoes');
    Halt(1);
  end;
end.
