unit airobot_kinematics;

{ Cinematica inversa numerica (Levenberg-Marquardt com limites de junta) para
  qualquer TAIRobotModel: articulado (incluindo Doctor com e sem esteira),
  SCARA, cartesiano e cadeias seriais genericas.

  Sem interface grafica; depende apenas de airobot_model. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, airobot_model;

type
  TAIRobotIKOptions = record
    MatchOrientation: Boolean;
    PositionToleranceMm: Double;
    OrientationToleranceDeg: Double;
    MaxIterations: Integer;
    Restarts: Integer;
  end;

  TAIRobotIKResult = record
    Success: Boolean;
    Joints: TAIRobotJointValues;
    PositionErrorMm: Double;
    OrientationErrorDeg: Double;
    Iterations: Integer;
    Reason: string;
  end;

function DefaultIKOptions(AMatchOrientation: Boolean = False): TAIRobotIKOptions;

function SolveInverseKinematics(
  AModel: TAIRobotModel;
  const ATarget: TAIRobotPose;
  const ASeed: TAIRobotJointValues;
  const AOptions: TAIRobotIKOptions
): TAIRobotIKResult; overload;

function SolveInverseKinematics(
  AModel: TAIRobotModel;
  const ATargetPos: TAIRobotVec3;
  const ASeed: TAIRobotJointValues
): TAIRobotIKResult; overload;

implementation

function DefaultIKOptions(AMatchOrientation: Boolean): TAIRobotIKOptions;
begin
  Result.MatchOrientation := AMatchOrientation;
  Result.PositionToleranceMm := 0.1;
  Result.OrientationToleranceDeg := 1.0;
  Result.MaxIterations := 300;
  Result.Restarts := 20;
end;

function ValidVec3(const V: TAIRobotVec3): Boolean;
begin
  Result := (not IsNan(V.X)) and (not IsInfinite(V.X)) and
            (not IsNan(V.Y)) and (not IsInfinite(V.Y)) and
            (not IsNan(V.Z)) and (not IsInfinite(V.Z));
end;

function ValidPose(const P: TAIRobotPose; CheckRot: Boolean): Boolean;
var I, J: Integer;
begin
  Result := ValidVec3(P.P);
  if not Result or not CheckRot then Exit;
  for I := 0 to 2 do
    for J := 0 to 2 do
      if IsNan(P.R[I, J]) or IsInfinite(P.R[I, J]) then Exit(False);
end;

function ClampJoints(AModel: TAIRobotModel; const Q: TAIRobotJointValues): TAIRobotJointValues;
var I, N: Integer; D: TAIRobotJointDef;
begin
  N := AModel.JointCount;
  SetLength(Result, N);
  for I := 0 to N - 1 do
  begin
    D := AModel.Joints[I];
    if (Length(Q) = N) and (not IsNan(Q[I])) and (not IsInfinite(Q[I])) then
      Result[I] := EnsureRange(Q[I], D.MinValue, D.MaxValue)
    else
      Result[I] := EnsureRange(D.HomeValue, D.MinValue, D.MaxValue);
  end;
end;

function PosePosErrorMm(const A, B: TAIRobotVec3): Double;
var DX, DY, DZ: Double;
begin
  DX := A.X - B.X;
  DY := A.Y - B.Y;
  DZ := A.Z - B.Z;
  Result := Sqrt(DX * DX + DY * DY + DZ * DZ);
end;

function PoseRotErrorDeg(const Cur, Tgt: TAIRobotPose): Double;
var Tr: Double; I, J: Integer;
begin
  Tr := 0;
  for I := 0 to 2 do
    for J := 0 to 2 do
      Tr := Tr + Cur.R[I, J] * Tgt.R[I, J];
  Result := RadToDeg(ArcCos(EnsureRange((Tr - 1.0) * 0.5, -1.0, 1.0)));
end;

{ vetor erro de orientacao SO(3) em radianos (log map: theta * eixo) }
procedure RotErrorVec(const Cur, Tgt: TAIRobotPose; out EX, EY, EZ: Double);
var K: Integer; Tr, S, Theta, Scale: Double;
begin
  EX := 0; EY := 0; EZ := 0;
  for K := 0 to 2 do
  begin
    EX := EX + (Cur.R[1, K] * Tgt.R[2, K] - Cur.R[2, K] * Tgt.R[1, K]);
    EY := EY + (Cur.R[2, K] * Tgt.R[0, K] - Cur.R[0, K] * Tgt.R[2, K]);
    EZ := EZ + (Cur.R[0, K] * Tgt.R[1, K] - Cur.R[1, K] * Tgt.R[0, K]);
  end;
  EX := 0.5 * EX;
  EY := 0.5 * EY;
  EZ := 0.5 * EZ;
  S := Sqrt(EX * EX + EY * EY + EZ * EZ);
  Tr := Cur.R[0,0]*Tgt.R[0,0] + Cur.R[1,0]*Tgt.R[1,0] + Cur.R[2,0]*Tgt.R[2,0] +
        Cur.R[0,1]*Tgt.R[0,1] + Cur.R[1,1]*Tgt.R[1,1] + Cur.R[2,1]*Tgt.R[2,1] +
        Cur.R[0,2]*Tgt.R[0,2] + Cur.R[1,2]*Tgt.R[1,2] + Cur.R[2,2]*Tgt.R[2,2];
  Theta := ArcTan2(S, EnsureRange((Tr - 1.0) * 0.5, -1.0, 1.0));
  if S > 1e-9 then
  begin
    Scale := Theta / S;
    EX := EX * Scale;
    EY := EY * Scale;
    EZ := EZ * Scale;
  end
  else if Theta > 1.0 then
  begin
    EX := 0.5;
    EY := 0.5;
    EZ := 0.5;
  end;
end;

function SolveLinear(N: Integer; var A: array of Double; var B, X: array of Double): Boolean;
var
  I, J, K, Piv: Integer;
  MaxV, Tmp, Factor: Double;
begin
  Result := False;
  for K := 0 to N - 1 do
  begin
    Piv := K;
    MaxV := Abs(A[K * N + K]);
    for I := K + 1 to N - 1 do
      if Abs(A[I * N + K]) > MaxV then
      begin
        MaxV := Abs(A[I * N + K]);
        Piv := I;
      end;
    if MaxV < 1e-12 then Exit;
    if Piv <> K then
    begin
      for J := K to N - 1 do
      begin
        Tmp := A[K * N + J];
        A[K * N + J] := A[Piv * N + J];
        A[Piv * N + J] := Tmp;
      end;
      Tmp := B[K]; B[K] := B[Piv]; B[Piv] := Tmp;
    end;
    for I := K + 1 to N - 1 do
    begin
      Factor := A[I * N + K] / A[K * N + K];
      if Factor = 0 then Continue;
      for J := K to N - 1 do
        A[I * N + J] := A[I * N + J] - Factor * A[K * N + J];
      B[I] := B[I] - Factor * B[K];
    end;
  end;
  for I := N - 1 downto 0 do
  begin
    Tmp := B[I];
    for J := I + 1 to N - 1 do
      Tmp := Tmp - A[I * N + J] * X[J];
    if Abs(A[I * N + I]) < 1e-12 then Exit;
    X[I] := Tmp / A[I * N + I];
  end;
  Result := True;
end;

function CostOf(const Cur, Tgt: TAIRobotPose; MatchRot: Boolean): Double;
var DX, DY, DZ, EX, EY, EZ: Double;
begin
  DX := Tgt.P.X - Cur.P.X;
  DY := Tgt.P.Y - Cur.P.Y;
  DZ := Tgt.P.Z - Cur.P.Z;
  Result := DX * DX + DY * DY + DZ * DZ;
  if MatchRot then
  begin
    RotErrorVec(Cur, Tgt, EX, EY, EZ);
    { 1 rad ~ 30 mm de peso para equilibrar rotacao e translacao }
    Result := Result + 900.0 * (EX * EX + EY * EY + EZ * EZ);
  end;
end;

procedure RunLM(
  AModel: TAIRobotModel;
  const ATarget: TAIRobotPose;
  const AStart: TAIRobotJointValues;
  const AOpts: TAIRobotIKOptions;
  out ABestQ: TAIRobotJointValues;
  out ABestPosErr, ABestRotErr: Double;
  out AIters: Integer);
const
  EPS = 1e-4;
  ROT_W = 30.0;
var
  N, M, Iter, I, J, R: Integer;
  Q, QTry, QPlus, QMinus: TAIRobotJointValues;
  Cur, TryP, Pp, Pm: TAIRobotPose;
  Cost, TryCost, Lambda, StepScale, StepNorm, MaxStep: Double;
  Err: array[0..5] of Double;
  Jac: array of Double;     // M x N
  H: array of Double;       // N x N
  G, Dq: array of Double;   // N
  D: TAIRobotJointDef;
  Accepted: Boolean;
  Active: array of Boolean;
  Ls: Integer;
  LsScale: Double;
begin
  N := AModel.JointCount;
  M := 3;
  if AOpts.MatchOrientation then M := 6;
  SetLength(Jac, M * N);
  SetLength(H, N * N);
  SetLength(G, N);
  SetLength(Dq, N);
  SetLength(Active, N);

  Q := ClampJoints(AModel, AStart);
  Cur := AModel.ForwardKinematics(Q);
  Cost := CostOf(Cur, ATarget, AOpts.MatchOrientation);
  ABestQ := Copy(Q);
  ABestPosErr := PosePosErrorMm(Cur.P, ATarget.P);
  ABestRotErr := PoseRotErrorDeg(Cur, ATarget);
  Lambda := 1e-2;
  AIters := 0;

  for Iter := 1 to Max(1, AOpts.MaxIterations) do
  begin
    AIters := Iter;
    if (ABestPosErr <= AOpts.PositionToleranceMm) and
       ((not AOpts.MatchOrientation) or (ABestRotErr <= AOpts.OrientationToleranceDeg)) then
      Break;

    Err[0] := ATarget.P.X - Cur.P.X;
    Err[1] := ATarget.P.Y - Cur.P.Y;
    Err[2] := ATarget.P.Z - Cur.P.Z;
    if AOpts.MatchOrientation then
    begin
      RotErrorVec(Cur, ATarget, Err[3], Err[4], Err[5]);
      Err[3] := Err[3] * ROT_W;
      Err[4] := Err[4] * ROT_W;
      Err[5] := Err[5] * ROT_W;
    end;

    for J := 0 to N - 1 do
    begin
      QPlus := Copy(Q);
      QMinus := Copy(Q);
      QPlus[J] := QPlus[J] + EPS;
      QMinus[J] := QMinus[J] - EPS;
      Pp := AModel.ForwardKinematics(QPlus);
      Pm := AModel.ForwardKinematics(QMinus);
      Jac[0 * N + J] := (Pp.P.X - Pm.P.X) / (2.0 * EPS);
      Jac[1 * N + J] := (Pp.P.Y - Pm.P.Y) / (2.0 * EPS);
      Jac[2 * N + J] := (Pp.P.Z - Pm.P.Z) / (2.0 * EPS);
      if AOpts.MatchOrientation then
      begin
        { derivada do erro de rotacao: RotErrorVec(Cur, Pp) ~ dTheta }
        RotErrorVec(Pm, Pp, Jac[3 * N + J], Jac[4 * N + J], Jac[5 * N + J]);
        Jac[3 * N + J] := Jac[3 * N + J] * ROT_W / (2.0 * EPS);
        Jac[4 * N + J] := Jac[4 * N + J] * ROT_W / (2.0 * EPS);
        Jac[5 * N + J] := Jac[5 * N + J] * ROT_W / (2.0 * EPS);
      end;
    end;

    for I := 0 to N - 1 do
    begin
      G[I] := 0;
      for R := 0 to M - 1 do
        G[I] := G[I] + Jac[R * N + I] * Err[R];
      D := AModel.Joints[I];
      Active[I] := ((Q[I] <= D.MinValue + 1e-7) and (G[I] < 0)) or
                   ((Q[I] >= D.MaxValue - 1e-7) and (G[I] > 0));
      if Active[I] then G[I] := 0;
    end;

    for I := 0 to N - 1 do
      for J := 0 to N - 1 do
      begin
        if Active[I] or Active[J] then
        begin
          if I = J then H[I * N + J] := 1.0 else H[I * N + J] := 0.0;
        end
        else
        begin
          H[I * N + J] := 0;
          for R := 0 to M - 1 do
            H[I * N + J] := H[I * N + J] + Jac[R * N + I] * Jac[R * N + J];
          if I = J then H[I * N + J] := H[I * N + J] + Lambda;
        end;
      end;

    if not SolveLinear(N, H, G, Dq) then
    begin
      Lambda := Lambda * 10.0;
      if Lambda > 1e8 then Break;
      Continue;
    end;

    { limita o passo maximo por iteracao para nao pular de ramo }
    MaxStep := 0;
    for I := 0 to N - 1 do
      if Abs(Dq[I]) > MaxStep then MaxStep := Abs(Dq[I]);
    StepScale := 1.0;
    if MaxStep > 30.0 then StepScale := 30.0 / MaxStep;

    Accepted := False;
    LsScale := StepScale;
    for Ls := 1 to 5 do
    begin
      QTry := Copy(Q);
      StepNorm := 0;
      for I := 0 to N - 1 do
      begin
        D := AModel.Joints[I];
        QTry[I] := EnsureRange(Q[I] + LsScale * Dq[I], D.MinValue, D.MaxValue);
        StepNorm := StepNorm + Abs(QTry[I] - Q[I]);
      end;
      if StepNorm < 1e-9 then Break;
      TryP := AModel.ForwardKinematics(QTry);
      TryCost := CostOf(TryP, ATarget, AOpts.MatchOrientation);
      if TryCost < Cost then
      begin
        Q := QTry;
        Cur := TryP;
        Cost := TryCost;
        Lambda := Max(1e-7, Lambda * 0.5);
        Accepted := True;

        ABestQ := Copy(Q);
        ABestPosErr := PosePosErrorMm(Cur.P, ATarget.P);
        ABestRotErr := PoseRotErrorDeg(Cur, ATarget);
        Break;
      end;
      LsScale := LsScale * 0.5;
    end;
    if not Accepted then
    begin
      Lambda := Lambda * 4.0;
      if Lambda > 1e8 then Break;
    end;
    if Accepted and (StepNorm < 1e-7) and (ABestPosErr <= AOpts.PositionToleranceMm) then Break;
  end;
end;

function NextRand01(var S: Cardinal): Double;
begin
  S := Cardinal(QWord(S) * 1664525 + 1013904223);
  Result := (S and $FFFFFF) / 16777216.0;
end;

function SolveInverseKinematics(
  AModel: TAIRobotModel;
  const ATarget: TAIRobotPose;
  const ASeed: TAIRobotJointValues;
  const AOptions: TAIRobotIKOptions
): TAIRobotIKResult;
var
  N, R, I, Iters: Integer;
  StartQ, CandQ: TAIRobotJointValues;
  PosErr, RotErr, BestScore, CandScore: Double;
  Rng: Cardinal;
  D: TAIRobotJointDef;
  LimitMsg: string;
begin
  Result.Success := False;
  Result.PositionErrorMm := NaN;
  Result.OrientationErrorDeg := NaN;
  Result.Iterations := 0;
  Result.Reason := '';
  SetLength(Result.Joints, 0);

  if AModel = nil then
  begin
    Result.Reason := 'Modelo do robo nao informado.';
    Exit;
  end;
  N := AModel.JointCount;
  if N <= 0 then
  begin
    Result.Reason := 'O modelo nao possui juntas.';
    Exit;
  end;
  if not ValidPose(ATarget, AOptions.MatchOrientation) then
  begin
    Result.Reason := 'Alvo invalido (NaN ou infinito).';
    Exit;
  end;

  BestScore := 1e30;
  Rng := 20261221;
  for R := 0 to Max(0, AOptions.Restarts) do
  begin
    if R = 0 then
      StartQ := ClampJoints(AModel, ASeed)
    else if R = 1 then
      StartQ := ClampJoints(AModel, AModel.HomePosition)
    else
    begin
      SetLength(StartQ, N);
      for I := 0 to N - 1 do
      begin
        D := AModel.Joints[I];
        StartQ[I] := D.MinValue + NextRand01(Rng) * (D.MaxValue - D.MinValue);
      end;
    end;

    RunLM(AModel, ATarget, StartQ, AOptions, CandQ, PosErr, RotErr, Iters);
    Result.Iterations := Result.Iterations + Iters;

    CandScore := PosErr;
    if AOptions.MatchOrientation then CandScore := CandScore + RotErr;

    if CandScore < BestScore then
    begin
      BestScore := CandScore;
      Result.Joints := Copy(CandQ);
      Result.PositionErrorMm := PosErr;
      Result.OrientationErrorDeg := RotErr;
    end;

    if (Result.PositionErrorMm <= AOptions.PositionToleranceMm) and
       ((not AOptions.MatchOrientation) or (Result.OrientationErrorDeg <= AOptions.OrientationToleranceDeg)) then
      Break;
  end;

  if not AModel.WithinLimits(Result.Joints, LimitMsg) then
  begin
    Result.Reason := 'Solucao fora dos limites: ' + LimitMsg;
    Exit;
  end;

  if Result.PositionErrorMm > AOptions.PositionToleranceMm then
  begin
    Result.Reason := Format('Alvo fora do alcance ou bloqueado pelos limites (erro=%.2f mm).', [Result.PositionErrorMm]);
    Exit;
  end;

  if AOptions.MatchOrientation and (Result.OrientationErrorDeg > AOptions.OrientationToleranceDeg) then
  begin
    Result.Reason := Format('Orientacao fora do alcance (erro=%.2f graus).', [Result.OrientationErrorDeg]);
    Exit;
  end;

  Result.Success := True;
  Result.Reason := 'OK';
end;

function SolveInverseKinematics(
  AModel: TAIRobotModel;
  const ATargetPos: TAIRobotVec3;
  const ASeed: TAIRobotJointValues
): TAIRobotIKResult;
var T: TAIRobotPose; I, J: Integer;
begin
  T.P := ATargetPos;
  for I := 0 to 2 do
    for J := 0 to 2 do
      if I = J then T.R[I, J] := 1.0 else T.R[I, J] := 0.0;
  Result := SolveInverseKinematics(AModel, T, ASeed, DefaultIKOptions(False));
end;

end.
