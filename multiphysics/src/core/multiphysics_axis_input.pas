unit multiphysics_axis_input;

{ Contrato dos inputs .mphys do eixo virtual. Valores da tela em mm, ms,
  graus, rpm; modelo recebe SI. Campos ausentes nunca viram valores padrao. }
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Math, aimotionaxis;
function ReadAxisInputs(L: TStrings; Stage: Integer; out C: TAIAxisConfig;
  out M: TAIAxisCommand; out Problem: string): Boolean;
procedure AxisReferenceInputs(L: TStrings);
function AxisTravelTime(const M: TAIAxisCommand): Double;
implementation
uses multiphysics_units;

function ReadAxisInputs(L: TStrings; Stage: Integer; out C: TAIAxisConfig;
  out M: TAIAxisCommand; out Problem: string): Boolean;
var
  FS: TFormatSettings;
  A: TStringList;
  V, W: Double;
  I, J: Integer;
  S, TorqueUnit: string;

  function Parse(const S: string; out D: Double): Boolean;
  begin
    Result := TryStrToFloat(StringReplace(Trim(S), ',', '.', [rfReplaceAll]), D, FS);
    if Result then Result := not (IsNan(D) or IsInfinite(D));
  end;

  function Number(const Key: string; out D: Double; Min, Max: Double): Boolean;
  begin
    Problem := Key;
    Result := Parse(L.Values[Key], D);
    if Result then Result := (D >= Min) and (D <= Max);
  end;

  function Whole(const Key: string; out N: Integer): Boolean;
  begin
    Problem := Key;
    Result := TryStrToInt(Trim(L.Values[Key]), N);
    if Result then Result := N > 0;
  end;

begin
  Result := False;
  C := Default(TAIAxisConfig);
  M := Default(TAIAxisCommand);
  FS := DefaultFormatSettings; FS.DecimalSeparator := '.'; FS.ThousandSeparator := #0;
  Problem := 'axis_transmission';
  S := L.Values[Problem];
  if S = '0' then
  begin
    C.Transmission := atScrew;
    if not Number('axis_lead_mm', V, 1e-9, 1e9) then Exit;
    C.ScrewLeadM := MmToM(V);
  end
  else if S = '1' then
  begin
    C.Transmission := atBelt;
    if not Number('axis_belt_pitch_mm', V, 1e-9, 1e9) then Exit;
    C.BeltPitchM := MmToM(V);
    if not Whole('axis_belt_teeth', C.BeltTeeth) then Exit;
  end
  else Exit;
  if not Number('axis_efficiency', C.Efficiency, 1e-9, 1) then Exit;
  if not Number('axis_mass_kg', C.MassKg, 0, 1e12) then Exit;
  if not Number('axis_incline_deg', V, -90, 90) then Exit;
  C.InclineRad := DegToRad(V);
  if not Number('axis_friction_n', C.FrictionN, 0, 1e12) then Exit;
  if not Number('axis_cut_n', C.CutForceN, 0, 1e12) then Exit;
  if not Number('axis_min_mm', V, -1e12, 1e12) then Exit;
  C.MinM := MmToM(V);
  if not Number('axis_max_mm', V, -1e12, 1e12) then Exit;
  C.MaxM := MmToM(V);
  if C.MaxM <= C.MinM then Exit;
  if not Number('axis_transmission_inertia', C.TransmissionInertiaKgM2, 0, 1e12) then Exit;
  Problem := 'axis_locked';
  S := L.Values[Problem];
  if (S <> '0') and (S <> '1') then Exit;
  C.Locked := S = '1';
  if Stage >= 2 then
  begin
    if not Number('axis_motor_inertia', C.MotorInertiaKgM2, 0, 1e12) then Exit;
    { Chave historica axis_holding_nm: valor do campo na unidade declarada.
      Arquivos virtuais da primeira versao sem unidade sempre eram N m. }
    TorqueUnit := L.Values['axis_torque_unit'];
    if L.IndexOfName('axis_torque_unit')<0 then TorqueUnit := 'N m';
    Problem := 'axis_torque_unit';
    if not TryTorqueToNm(0,TorqueUnit,V) then Exit;
    if not Number('axis_holding_nm', V, 0, 1e12) then Exit;
    if not TryTorqueToNm(V,TorqueUnit,C.HoldingTorqueNm) then Exit;
    if not Whole('axis_steps_turn', C.StepsPerTurn) then Exit;
    S := Trim(L.Values['axis_curve']);
    if S = '' then
    begin
      if not Number('axis_no_load_mm_s', V, 1e-9, 1e12) then Exit;
      C.NoLoadSpeedRadS := MmToM(V) * 2 * Pi / AxisAdvancePerTurn(C);
    end
    else
    begin
      Problem := 'axis_curve';
      A := TStringList.Create;
      try
        A.Text := StringReplace(S, '\n', LineEnding, [rfReplaceAll]);
        if A.Count < 2 then Exit;
        SetLength(C.Curve, A.Count);
        for I := 0 to A.Count - 1 do
        begin
          J := Pos(';', A[I]);
          if J = 0 then Exit;
          if not Parse(Copy(A[I], 1, J-1), V) then Exit;
          if not Parse(Copy(A[I], J+1, MaxInt), W) then Exit;
          if (V < 0) or (W < 0) then Exit;
          if (I = 0) and (V <> 0) then Exit;
          C.Curve[I].SpeedRadS := RpmToRadS(V);
          if not TryTorqueToNm(W,TorqueUnit,C.Curve[I].TorqueNm) then Exit;
          if I > 0 then
            if C.Curve[I].SpeedRadS <= C.Curve[I-1].SpeedRadS then Exit;
        end;
      finally
        A.Free;
      end;
    end;
  end;
  if Stage >= 3 then
  begin
    if not Whole('axis_microsteps', C.Microsteps) then Exit;
    if not Number('axis_start_mm', V, MToMm(C.MinM), MToMm(C.MaxM)) then Exit;
    M.StartM := MmToM(V);
    if not Number('axis_target_mm', V, -1e12, 1e12) then Exit;
    M.TargetM := MmToM(V);
    if not Number('axis_speed_mm_s', V, 1e-9, 1e12) then Exit;
    M.SpeedMS := MmToM(V);
    if not Number('axis_accel_mm_s2', V, 1e-9, 1e12) then Exit;
    M.AccelMS2 := MmToM(V);
    if not Number('axis_dt_ms', V, 1e-9, 1e12) then Exit;
    M.DtS := V / 1000;
  end;
  Problem := '';
  Result := True;
end;

function AxisTravelTime(const M: TAIAxisCommand): Double;
var D: Double;
begin
  D := Abs(M.TargetM-M.StartM);
  if (M.SpeedMS<=0) or (M.AccelMS2<=0) then Exit(0);
  if D>=Sqr(M.SpeedMS)/M.AccelMS2 then Result := D/M.SpeedMS+M.SpeedMS/M.AccelMS2
  else Result := 2*Sqrt(D/M.AccelMS2);
end;

procedure AxisReferenceInputs(L: TStrings);
begin
  L.Clear;
  L.Add('axis_transmission=0');
  L.Add('axis_lead_mm=8');
  L.Add('axis_efficiency=0.9');
  L.Add('axis_mass_kg=2');
  L.Add('axis_incline_deg=0');
  L.Add('axis_friction_n=5');
  L.Add('axis_cut_n=0');
  L.Add('axis_min_mm=0');
  L.Add('axis_max_mm=200');
  L.Add('axis_transmission_inertia=0');
  L.Add('axis_locked=0');
  L.Add('axis_motor_inertia=0.0000054');
  L.Add('axis_torque_unit=N m');
  L.Add('axis_holding_nm=0.020');
  L.Add('axis_steps_turn=200');
  L.Add('axis_no_load_mm_s=200');
  L.Add('axis_curve=');
  L.Add('axis_microsteps=16');
  L.Add('axis_start_mm=0');
  L.Add('axis_target_mm=100');
  L.Add('axis_speed_mm_s=100');
  L.Add('axis_accel_mm_s2=1000');
  L.Add('axis_dt_ms=1');
end;
end.
