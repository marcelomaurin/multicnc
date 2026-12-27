program test_virtual_axis_inputs;
{$mode objfpc}{$H+}
uses Classes, SysUtils, Math, aimotionaxis, multiphysics_axis_input,
  multiphysics_tests, multiphysics_project;
var L: TStringList; C: TAIAxisConfig; M: TAIAxisCommand; R: TAIAxisResult;
  P, Q: TPhysicsProject; Problem, FN: string; Checks, Failures: Integer;
procedure Check(Ok: Boolean; const Msg: string);
begin
  Inc(Checks);
  if not Ok then begin Inc(Failures); WriteLn('FAIL: ', Msg); end;
end;
begin
  L := TStringList.Create;
  P := TPhysicsProject.Create; Q := TPhysicsProject.Create;
  FN := GetTempFileName(GetTempDir, 'mphys');
  try
    Check(KindFromCode('virtual_axis') = tkVirtualAxis, 'stable kind');
    Check(Length(StepsOf(tkVirtualAxis)) = 5, 'five steps');
    Check(not ReadAxisInputs(L, 1, C, M, Problem), 'missing fields refused');
    Check(Problem = 'axis_transmission', 'missing field identified');
    AxisReferenceInputs(L);
    Check(ReadAxisInputs(L, 3, C, M, Problem), 'reference inputs valid');
    Check(Abs(C.ScrewLeadM - 0.008) < 1e-12, 'lead converted to SI');
    Check(Abs(M.SpeedMS - 0.1) < 1e-12, 'speed converted to SI');
    Check(Abs(M.DtS - 0.001) < 1e-12, 'interval converted to SI');
    Check(Abs(AxisTravelTime(M)-1.1)<1e-12, 'trapezoid duration 1.1 s');
    M.TargetM := M.StartM+0.001;
    Check(Abs(AxisTravelTime(M)-2*Sqrt(0.001/M.AccelMS2))<1e-12, 'triangular duration');
    Check(ReadAxisInputs(L, 3, C, M, Problem), 'restore reference');
    R := RunMotionAxis(C, M);
    Check(R.Valid and R.Stalled, 'reference stalls');
    Check(Abs(R.StallTimeS - 0.0586) < 0.000293, 'stall within 0.5 percent');
    Check(Abs(R.StepsPerM - 400000) < 1e-6, 'resolution SI');
    P.TestKind := 'virtual_axis'; P.Inputs.Assign(L); P.SaveToFile(FN);
    Q.LoadFromFile(FN);
    Check(Q.TestKind = 'virtual_axis', 'kind in mphys');
    Check(ReadAxisInputs(Q.Inputs, 3, C, M, Problem), 'inputs restored');
    R := RunMotionAxis(C, M);
    Check(R.Valid and R.Stalled, 'restored result stalls');
    Check(Abs(R.StallTimeS - 0.0586) < 0.000293, 'restored result matches');
    L.Values['axis_microsteps'] := '0';
    Check(not ReadAxisInputs(L, 3, C, M, Problem), 'zero microsteps rejected');
    Check(Problem = 'axis_microsteps', 'bad field identified');
    L.Values['axis_microsteps'] := '16';
    L.Values['axis_curve'] := '0;0.02\n1500;0';
    L.Values['axis_no_load_mm_s'] := '';
    Check(ReadAxisInputs(L, 3, C, M, Problem), 'explicit curve without no-load speed');
    Check(Length(C.Curve) = 2, 'curve points preserved');
    L.Values['axis_torque_unit'] := 'N cm'; L.Values['axis_holding_nm'] := '2';
    L.Values['axis_curve'] := '0;2\n1500;0';
    Check(ReadAxisInputs(L,3,C,M,Problem),'N cm accepted');
    Check((Abs(C.HoldingTorqueNm-0.02)<1e-12) and (Abs(C.Curve[0].TorqueNm-0.02)<1e-12),'N cm converted to SI');
    L.Values['axis_torque_unit'] := 'kgf cm'; L.Values['axis_holding_nm'] := '1';
    Check(ReadAxisInputs(L,3,C,M,Problem),'kgf cm accepted');
    Check(Abs(C.HoldingTorqueNm-0.0980665)<1e-12,'kgf cm converted to SI');
    L.Values['axis_torque_unit'] := 'bad';
    Check(not ReadAxisInputs(L,3,C,M,Problem) and (Problem='axis_torque_unit'),'invalid unit rejected');
    L.Delete(L.IndexOfName('axis_torque_unit'));
    L.Values['axis_holding_nm'] := '0.020'; L.Values['axis_curve'] := '0;0.02\n1500;0';
    Check(ReadAxisInputs(L,3,C,M,Problem),'legacy axis with N m');
    Check(Abs(C.HoldingTorqueNm-0.02)<1e-12,'legacy holding torque unchanged');
    L.Values['axis_curve'] := '0;0.02\n0;0.01';
    Check(not ReadAxisInputs(L, 3, C, M, Problem), 'duplicate curve speed refused');
    L.Values['axis_curve'] := '';
    L.Values['axis_no_load_mm_s'] := '200';
    L.Values['axis_transmission'] := '1';
    L.Values['axis_belt_pitch_mm'] := '2';
    L.Values['axis_belt_teeth'] := '20';
    Check(ReadAxisInputs(L, 3, C, M, Problem), 'belt inputs valid');
    Check(Abs(AxisAdvancePerTurn(C) - 0.04) < 1e-12, 'belt advance SI');
  finally
    L.Free; Q.Free; P.Free; DeleteFile(FN);
  end;
  WriteLn('checks=', Checks, ' falhas=', Failures);
  if Failures <> 0 then Halt(1);
  WriteLn('PASS test_virtual_axis_inputs');
end.
