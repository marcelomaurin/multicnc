unit multiarm_view;

{ MultiArm - vista do braco (projecao ortografica desenhada no Canvas).

  Mostra a bancada com grade de 50 mm, os eixos do mundo, os segmentos e as
  juntas na pose atual (cheia) e, quando diferente, a pose alvo ou a do passo
  selecionado (fantasma tracejado). A cinematica e a do perfil
  (TAIRobotModel.JointFrames); a vista nao inventa geometria.

  Esta vista e de programacao, nao o simulador 3D com colisao e cameras
  sinteticas (tarefas S01 a S03).

  Mouse: arrastar com o botao esquerdo gira, com o direito ou o do meio
  desloca, roda amplia. Duplo clique ajusta. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Controls, Graphics, ExtCtrls, Types, LCLType,
  airobot_model, multisuite_controls, multisuite_i18n;

type
  TMAViewPreset = (mvp3D, mvpFront, mvpSide, mvpTop);

  TMAArmView = class(TCustomControl)
  private
    FModel: TAIRobotModel;
    FActual, FGhost: TAIRobotJointValues;
    FShowGhost: Boolean;
    FTrajectory: array of TAIRobotVec3;
    FShowTrajectory: Boolean;
    FGripper: Double;
    FYaw, FPitch: Double;     // graus
    FScale: Double;           // px por mm
    FPanX, FPanY: Double;     // px
    FDragging: Boolean;
    FDragButton: TMouseButton;
    FLastPt: TPoint;
    FCaption: string;
    function Project(const V: TAIRobotVec3): TPointF;
    function Pt(const V: TAIRobotVec3): TPoint;
    procedure DrawGrid;
    procedure DrawAxes;
    procedure DrawArm(const Q: TAIRobotJointValues; AGhost: Boolean);
    function Reach: Double;
  protected
    procedure Paint; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
    procedure DblClick; override;
    procedure Resize; override;
  public
    constructor Create(AOwner: TComponent); override;
    procedure SetModel(AModel: TAIRobotModel);
    procedure SetPose(const AActual: TAIRobotJointValues; AGripper: Double);
    procedure SetGhost(const AGhost: TAIRobotJointValues; AVisible: Boolean);
    procedure SetTrajectory(const APts: array of TAIRobotVec3; AVisible: Boolean);
    procedure SetPreset(APreset: TMAViewPreset);
    procedure Fit;
    procedure ZoomBy(AFactor: Double);
    { texto no canto (ex.: "Simulacao - driver de teste") }
    property Caption: string read FCaption write FCaption;
  end;

implementation

const
  GRID_STEP = 50;

function SamePose(const A, B: TAIRobotJointValues): Boolean;
var I: Integer;
begin
  Result := Length(A) = Length(B);
  if Result then
    for I := 0 to High(A) do
      if Abs(A[I] - B[I]) > 0.05 then Exit(False);
end;

constructor TMAArmView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  DoubleBuffered := True;
  Color := clSuiteCard;
  FScale := 1;
  SetPreset(mvp3D);
end;

procedure TMAArmView.SetModel(AModel: TAIRobotModel);
begin
  FModel := AModel;
  if FModel <> nil then
  begin
    FActual := FModel.HomePosition;
    FGhost := Copy(FActual);
  end;
  Fit;
end;

procedure TMAArmView.SetPose(const AActual: TAIRobotJointValues; AGripper: Double);
begin
  FActual := Copy(AActual);
  FGripper := AGripper;
  Invalidate;
end;

procedure TMAArmView.SetGhost(const AGhost: TAIRobotJointValues; AVisible: Boolean);
begin
  FGhost := Copy(AGhost);
  FShowGhost := AVisible;
  Invalidate;
end;

procedure TMAArmView.SetTrajectory(const APts: array of TAIRobotVec3; AVisible: Boolean);
var I: Integer;
begin
  SetLength(FTrajectory, Length(APts));
  for I := 0 to High(APts) do FTrajectory[I] := APts[I];
  FShowTrajectory := AVisible;
  Invalidate;
end;

procedure TMAArmView.SetPreset(APreset: TMAViewPreset);
begin
  case APreset of
    mvp3D:    begin FYaw := -35; FPitch := 22; end;
    mvpFront: begin FYaw := 0; FPitch := 0; end;
    mvpSide:  begin FYaw := -90; FPitch := 0; end;
    mvpTop:   begin FYaw := 0; FPitch := 90; end;
  end;
  Fit;
end;

function TMAArmView.Reach: Double;
var I: Integer; J: TAIRobotJointDef; T: TAIRobotVec3;
begin
  Result := 200;
  if (FModel = nil) or (FModel.JointCount = 0) then Exit;
  Result := 0;
  for I := 0 to FModel.JointCount - 1 do
  begin
    J := FModel.Joints[I];
    if J.Kind = jkPrismatic then
      { maior distancia do curso: trilho centrado conta so a metade }
      Result := Result + Max(
        Sqrt(Sqr(J.Offset.X + J.Axis.X * J.MinValue) + Sqr(J.Offset.Y + J.Axis.Y * J.MinValue) + Sqr(J.Offset.Z + J.Axis.Z * J.MinValue)),
        Sqrt(Sqr(J.Offset.X + J.Axis.X * J.MaxValue) + Sqr(J.Offset.Y + J.Axis.Y * J.MaxValue) + Sqr(J.Offset.Z + J.Axis.Z * J.MaxValue)))
    else
      Result := Result + Sqrt(Sqr(J.Offset.X) + Sqr(J.Offset.Y) + Sqr(J.Offset.Z));
  end;
  T := FModel.TcpOffset;
  Result := Max(150, Result + Sqrt(Sqr(T.X) + Sqr(T.Y) + Sqr(T.Z)));
end;

procedure TMAArmView.Fit;
var R: Double;
begin
  R := Reach;
  FScale := Max(0.05, Min(ClientWidth, ClientHeight) / (1.55 * R));
  FPanX := 0;
  { a base fica abaixo do centro: o braco cresce para cima }
  if FPitch < 60 then FPanY := ClientHeight * 0.24 else FPanY := 0;
  Invalidate;
end;

procedure TMAArmView.ZoomBy(AFactor: Double);
begin
  FScale := EnsureRange(FScale * AFactor, 0.02, 40);
  Invalidate;
end;

procedure TMAArmView.Resize;
begin
  inherited Resize;
  Fit;
end;

function TMAArmView.Project(const V: TAIRobotVec3): TPointF;
var A, E, XR, YR, Up: Double;
begin
  A := DegToRad(FYaw); E := DegToRad(FPitch);
  XR := V.X * Cos(A) - V.Y * Sin(A);
  YR := V.X * Sin(A) + V.Y * Cos(A);
  Up := V.Z * Cos(E) + YR * Sin(E);
  Result.X := ClientWidth / 2 + FPanX + XR * FScale;
  Result.Y := ClientHeight / 2 + FPanY - Up * FScale;
end;

function TMAArmView.Pt(const V: TAIRobotVec3): TPoint;
var P: TPointF;
begin
  P := Project(V);
  Result := Point(Round(P.X), Round(P.Y));
end;

procedure TMAArmView.DrawGrid;
var R, X: Double; N, I: Integer; C: TCanvas;
begin
  C := Canvas;
  R := Reach;
  N := Ceil(R * 1.1 / GRID_STEP);
  C.Pen.Width := 1;
  for I := -N to N do
  begin
    X := I * GRID_STEP;
    if I = 0 then C.Pen.Color := SuiteMix(clSuiteBorder, clSuiteFaint, 0.5)
    else C.Pen.Color := clSuiteBorder;
    C.Line(Pt(Vec3(X, -N * GRID_STEP, 0)), Pt(Vec3(X, N * GRID_STEP, 0)));
    C.Line(Pt(Vec3(-N * GRID_STEP, X, 0)), Pt(Vec3(N * GRID_STEP, X, 0)));
  end;
end;

procedure TMAArmView.DrawAxes;
var C: TCanvas; O: TPoint; L: Double;
  procedure Axis(const V: TAIRobotVec3; AColor: TColor; const AName: string);
  var P: TPoint;
  begin
    P := Pt(V);
    C.Pen.Color := AColor; C.Pen.Width := 2;
    C.Line(O, P);
    C.Font.Color := AColor;
    C.Brush.Style := bsClear;
    C.TextOut(P.X + 3, P.Y - 8, AName);
  end;
begin
  C := Canvas;
  L := 60;
  O := Pt(Vec3(0, 0, 0));
  C.Font.Style := [fsBold];
  Axis(Vec3(L, 0, 0), clSuiteAxisX, 'X');
  Axis(Vec3(0, L, 0), clSuiteAxisY, 'Y');
  Axis(Vec3(0, 0, L), clSuiteAxisZ, 'Z');
  C.Font.Style := [];
end;

procedure TMAArmView.DrawArm(const Q: TAIRobotJointValues; AGhost: Boolean);
var
  C: TCanvas; F: TAIRobotPoses; I, W, R: Integer; Prev, P, Tcp: TPoint;
  LinkColor, JointColor: TColor; Base: TAIRobotPose; Dir, Side: TAIRobotVec3; G: Double;
  FingerA, FingerB: TAIRobotVec3; TcpW: TAIRobotVec3;
  J0: TAIRobotJointDef; Rail0, Rail1: TAIRobotVec3;
begin
  if (FModel = nil) or (FModel.JointCount = 0) or (Length(Q) <> FModel.JointCount) then Exit;
  try
    F := FModel.JointFrames(Q);
  except
    Exit;
  end;
  C := Canvas;
  W := Max(3, Round(9 * Min(1.6, Max(0.5, FScale))));
  R := Max(4, Round(W * 0.85));
  if AGhost then
  begin
    LinkColor := SuiteMix(clSuitePrimary, clSuiteCard, 0.55);
    JointColor := LinkColor;
  end
  else
  begin
    LinkColor := clSuiteNavy2;
    JointColor := clSuitePrimary;
  end;

  { base: disco na bancada; com eixo linear na primeira junta (esteira,
    portico) o trilho aparece e a base acompanha o carro }
  Base := PoseMultiply(PoseTranslation(FModel.BaseOffset), PoseRotation(Vec3(0, 0, 1), FModel.BaseYawDeg));
  J0 := FModel.Joints[0];
  if not AGhost then
  begin
    if J0.Kind = jkPrismatic then
    begin
      Rail0 := PoseTransformPoint(Base, Vec3(J0.Offset.X + J0.Axis.X * J0.MinValue,
        J0.Offset.Y + J0.Axis.Y * J0.MinValue, J0.Offset.Z + J0.Axis.Z * J0.MinValue));
      Rail1 := PoseTransformPoint(Base, Vec3(J0.Offset.X + J0.Axis.X * J0.MaxValue,
        J0.Offset.Y + J0.Axis.Y * J0.MaxValue, J0.Offset.Z + J0.Axis.Z * J0.MaxValue));
      C.Pen.Color := SuiteMix(clSuiteFaint, clSuiteCard, 0.2);
      C.Pen.Width := Max(4, W + 4);
      C.Line(Pt(Rail0), Pt(Rail1));
      C.Pen.Color := clSuiteCard; C.Pen.Width := Max(1, W div 3);
      C.Line(Pt(Rail0), Pt(Rail1));
    end;
    C.Pen.Color := clSuiteFaint; C.Pen.Width := 1; C.Brush.Color := SuiteMix(clSuiteBorder, clSuiteCard, 0.3);
    C.Brush.Style := bsSolid;
    if J0.Kind = jkPrismatic then P := Pt(F[0].P) else P := Pt(Base.P);
    C.Ellipse(P.X - R * 3, P.Y - R, P.X + R * 3, P.Y + R);
  end;

  { com eixo linear na primeira junta o braco comeca no carro, nao no centro }
  if J0.Kind = jkPrismatic then Prev := Pt(F[0].P) else Prev := Pt(Base.P);
  C.Pen.Style := psSolid;
  if AGhost then C.Pen.Style := psDash;
  for I := 0 to High(F) do
  begin
    P := Pt(F[I].P);
    C.Pen.Color := LinkColor;
    if AGhost then C.Pen.Width := 1 else C.Pen.Width := W;
    C.Line(Prev, P);
    Prev := P;
  end;
  C.Pen.Style := psSolid;

  { juntas }
  for I := 0 to High(F) - 1 do
  begin
    P := Pt(F[I].P);
    C.Pen.Width := 2;
    C.Pen.Color := JointColor;
    if AGhost then C.Brush.Style := bsClear
    else begin C.Brush.Style := bsSolid; C.Brush.Color := clSuiteCard; end;
    C.Ellipse(P.X - R, P.Y - R, P.X + R + 1, P.Y + R + 1);
  end;

  { pinca: dois dedos perpendiculares ao ultimo segmento, abertos pelo curso }
  Tcp := Pt(F[High(F)].P);
  TcpW := F[High(F)].P;
  if FModel.Gripper.Present then
  begin
    Dir := Vec3(F[High(F)].R[0, 0], F[High(F)].R[1, 0], F[High(F)].R[2, 0]);   // eixo X da ferramenta
    Side := Vec3(F[High(F)].R[0, 1], F[High(F)].R[1, 1], F[High(F)].R[2, 1]);  // eixo Y
    if (FModel.Kind in [rkSCARA, rkCartesian]) then
      Dir := Vec3(-F[High(F)].R[0, 2], -F[High(F)].R[1, 2], -F[High(F)].R[2, 2]);
    G := 6;
    if not AGhost then G := 4 + Max(0, FGripper) / 2;
    FingerA := Vec3(TcpW.X + Side.X * G, TcpW.Y + Side.Y * G, TcpW.Z + Side.Z * G);
    FingerB := Vec3(TcpW.X - Side.X * G, TcpW.Y - Side.Y * G, TcpW.Z - Side.Z * G);
    if AGhost then C.Pen.Width := 1 else C.Pen.Width := Max(2, W div 2);
    C.Pen.Color := LinkColor;
    C.Line(Pt(FingerA), Pt(FingerB));
    C.Line(Pt(FingerA), Pt(Vec3(FingerA.X + Dir.X * 18, FingerA.Y + Dir.Y * 18, FingerA.Z + Dir.Z * 18)));
    C.Line(Pt(FingerB), Pt(Vec3(FingerB.X + Dir.X * 18, FingerB.Y + Dir.Y * 18, FingerB.Z + Dir.Z * 18)));
  end;

  { TCP }
  C.Pen.Width := 2;
  if AGhost then C.Pen.Color := LinkColor else C.Pen.Color := clSuiteDanger;
  C.Line(Tcp.X - 6, Tcp.Y, Tcp.X + 7, Tcp.Y);
  C.Line(Tcp.X, Tcp.Y - 6, Tcp.X, Tcp.Y + 7);
end;

procedure TMAArmView.Paint;
var C: TCanvas; F: TAIRobotPoses; S: string; Y: Integer;
begin
  C := Canvas;
  C.Brush.Style := bsSolid;
  C.Brush.Color := clSuiteCard;
  C.FillRect(ClientRect);
  C.Font.Name := SUITE_FONT;
  C.Font.Size := 9;
  DrawGrid;
  DrawAxes;
  if (FModel = nil) or (FModel.JointCount = 0) then
  begin
    C.Font.Color := clSuiteMuted;
    C.TextOut(16, 16, 'Escolha um robo do catalogo (etapa 1).');
    Exit;
  end;
  if FShowGhost and not SamePose(FGhost, FActual) then DrawArm(FGhost, True);
  if FShowTrajectory and (Length(FTrajectory) >= 2) then
  begin
    C.Pen.Color := clSuiteWarning;
    C.Pen.Style := psDash;
    C.Pen.Width := 2;
    for Y := 0 to High(FTrajectory) - 1 do
      C.Line(Pt(FTrajectory[Y]), Pt(FTrajectory[Y + 1]));
    C.Pen.Style := psSolid;
    C.Brush.Style := bsSolid;
    C.Brush.Color := clSuiteWarning;
    for Y := 0 to High(FTrajectory) do
      C.Ellipse(Pt(FTrajectory[Y]).X - 3, Pt(FTrajectory[Y]).Y - 3,
        Pt(FTrajectory[Y]).X + 4, Pt(FTrajectory[Y]).Y + 4);
  end;
  DrawArm(FActual, False);

  { legenda }
  C.Brush.Style := bsClear;
  C.Font.Color := clSuiteMuted;
  Y := 12;
  if FCaption <> '' then begin C.TextOut(14, Y, FCaption); Inc(Y, 18); end;
  try
    if Length(FActual) = FModel.JointCount then
    begin
      F := FModel.JointFrames(FActual);
      S := Format('TCP  X %.1f   Y %.1f   Z %.1f mm', [F[High(F)].P.X, F[High(F)].P.Y, F[High(F)].P.Z]);
      C.Font.Color := clSuiteText;
      C.TextOut(14, Y, S);
    end;
  except
  end;
  if FShowGhost and not SamePose(FGhost, FActual) then
  begin
    C.Font.Color := clSuitePrimary;
    C.TextOut(14, Y + 18, SuiteTr('Tracejado: pose alvo / passo'));
  end;
end;

procedure TMAArmView.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  FDragging := True;
  FDragButton := Button;
  FLastPt := Point(X, Y);
  SetFocus;
end;

procedure TMAArmView.MouseMove(Shift: TShiftState; X, Y: Integer);
var DX, DY: Integer;
begin
  inherited MouseMove(Shift, X, Y);
  if not FDragging then Exit;
  DX := X - FLastPt.X; DY := Y - FLastPt.Y;
  FLastPt := Point(X, Y);
  if FDragButton = mbLeft then
  begin
    FYaw := FYaw - DX * 0.5;
    FPitch := EnsureRange(FPitch + DY * 0.5, -10, 90);
  end
  else
  begin
    FPanX := FPanX + DX;
    FPanY := FPanY + DY;
  end;
  Invalidate;
end;

procedure TMAArmView.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseUp(Button, Shift, X, Y);
  FDragging := False;
end;

function TMAArmView.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
begin
  Result := True;
  if WheelDelta > 0 then ZoomBy(1.15) else ZoomBy(1 / 1.15);
end;

procedure TMAArmView.DblClick;
begin
  inherited DblClick;
  Fit;
end;

end.
