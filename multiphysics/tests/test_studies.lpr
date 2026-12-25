program test_studies;
{ Estudos corrigidos com base em contas de referencia: peca redonda, montagem com
  contatos em TET10, fadiga e corrosao, G-code na maquina, estabilidade do casco,
  motor com falhas, tipos de teste e os dados do teste no .mphys. }
{$mode objfpc}{$H+}
uses Classes, SysUtils, Math, multiphysics_scenario, multiphysics_types, multiphysics_materials, multiphysics_vector, multiphysics_geometry,
  multiphysics_mesh, multiphysics_project, multiphysics_analysis, multiphysics_fatigue, multiphysics_cnc_program,
  multiphysics_hydro, multiphysics_runtime, multiphysics_runtime_types, multiphysics_components, multiphysics_degradation,
  multiphysics_tests, multiphysics_assembly_import, multiphysics_check;
var
  P, P2: TPhysicsProject; Q: TPhysicsPart; R: TAnalysisRun; B: TBoundaryCondition; I: Integer; V, Ref: Double;
  FM: TFatigueMaterial; L: TFatigueLoads; F: TLifeResult; CS: TCNCSetup; C: TCNCProgramResult; M: TFEMMesh; H: THeelCurve;
  Rt: TSimulationRuntime; K: TTestKind; Steps: TTestSteps; S: string; Env: TCorrosionEnvironment; PSU: TPowerSupply; Ld: TAxisLoad;

function Steel: TMaterial; begin Result := MaterialByIndex(FindMaterial('Aco carbono')); end;

function HasIssue(Kind: TCNCIssueKind; Line: Integer): Boolean;
var X: Integer;
begin
  Result := False;
  for X := 0 to High(C.Issues) do if (C.Issues[X].Kind = Kind) and (C.Issues[X].Line = Line) then Exit(True);
end;

procedure Shaft(MeshMM: Double);
begin
  P.Clear; Q := TPhysicsPart.Create; Q.ID := 'EIXO'; Q.Material := Steel;
  Q.AddPrimitive(CylPrim('c', 'x', V3(0, 0, 0), 0.01, 0.2)); P.AddPart(Q);
  P.AddBC(NewBC('Engaste', 'EIXO', 'base', bkFixed));
  B := NewBC('Carga', 'EIXO', 'topo', bkForce); B.Z := -100; P.AddBC(B);
  P.Settings.MeshSize := MeshMM / 1000;
  R.Run(akStatic);
end;

begin
  P := TPhysicsProject.Create; P2 := TPhysicsProject.Create; R := TAnalysisRun.Create(P); M := TFEMMesh.Create;
  try
    Section('Eixo redondo em balanco: d = F L3 / 3 E I');
    Ref := 100 * Power(0.2, 3) / (3 * Steel.YoungModulus * Pi * Power(0.02, 4) / 64);
    Shaft(8);
    Check(R.Ok, R.Message);
    CheckNear(R.StaticRes.MaxDisp, Ref, 0.01, 'flecha com malha grossa (8 mm) a menos de 1%');
    CheckNear(R.Mesh.Volume, Pi * 1e-4 * 0.2, 1e-6, 'volume da malha = volume do cilindro');
    Check(R.Fidelity = flEngineering, 'rotulo ENGENHARIA');
    CheckNear(R.StaticRes.Applied.Z, -100, 1e-6, 'carga aplicada: 100 N');
    CheckNear(R.StaticRes.Reaction.Z, 100, 1e-5, 'reacao equilibra a carga');

    Section('Temperatura sem tensao');
    P.Clear; Q := TPhysicsPart.Create; Q.ID := 'B'; Q.Material := Steel; Q.AddPrimitive(BoxPrim('b', V3(0, 0, 0), V3(0.1, 0.01, 0.01))); P.AddPart(Q);
    B := NewBC('X0', 'B', 'xmin', bkFixed); P.AddBC(B); B := NewBC('Quente', 'B', '', bkTemperature); B.Value := 70; P.AddBC(B);
    P.Settings.CheckConvergence := False; P.StressFreeTemp := 70;
    R.Run(akThermoMechanical);
    Check(R.Ok and (R.StaticRes.MaxDisp < 1e-12), 'montada a 70 C e usada a 70 C: nao dilata');
    P.StressFreeTemp := 20; R.Run(akThermoMechanical); V := R.StaticRes.MaxDisp;
    Check(R.Ok, 'resolve a 20 C'); CheckNear(V, Steel.ThermalExpansion * 50 * 0.1, 0.03, 'montada a 20 C: dilata alfa dT L');

    Section('Montagem com contato, TET10 e dois materiais');
    P.Clear; Q := TPhysicsPart.Create; Q.ID := 'BASE'; Q.Material := Steel; Q.AddPrimitive(BoxPrim('b', V3(0, 0, 0), V3(0.12, 0.08, 0.01))); P.AddPart(Q);
    Q := TPhysicsPart.Create; Q.ID := 'COLUNA'; Q.Material := MaterialByIndex(FindMaterial('Aluminio 6061')); Q.AddPrimitive(BoxPrim('b', V3(0.05, 0.03, 0.01), V3(0.02, 0.02, 0.1))); P.AddPart(Q);
    P.AddBC(NewBC('Fixa', 'BASE', 'zmin', bkFixed)); B := NewBC('Forca', 'COLUNA', 'zmax', bkForce); B.X := 100; P.AddBC(B);
    P.Settings.MeshSize := 0.006; P.Settings.CheckConvergence := False; DetectContacts(P, 0.0002, nil);
    Check(P.ContactCount = 1, 'contato detectado');
    R.Run(akStatic); Check(R.Ok, 'TET10 com contato resolve: ' + R.Message);
    { coluna engastada na base: a flexao da base so aumenta um pouco a flecha }
    Ref := 100 * Power(0.1, 3) / (3 * P.Part(1).Material.YoungModulus * Power(0.02, 4) / 12);
    Check((R.StaticRes.MaxDisp > 0.95 * Ref) and (R.StaticRes.MaxDisp < 1.6 * Ref), Format('flecha %.4g m perto da coluna engastada %.4g m', [R.StaticRes.MaxDisp, Ref]));
    CheckNear(R.StaticRes.Reaction.X, -100, 1e-4, 'a reacao atravessa o contato');
    V := MaxDouble; for I := 0 to High(R.StaticRes.NodeSafety) do V := Min(V, R.StaticRes.NodeSafety[I]);
    CheckNear(V, R.StaticRes.MinSafety, 1e-9, 'fator de seguranca por no usa o escoamento da propria peca');

    Section('Fadiga e corrosao');
    FM.Su := 400e6; FM.Se := 200e6; FM.HasLimit := True;
    CheckNear(GoodmanAmplitude(200e6, 0, 400e6), 100e6 / 0.75, 1e-6, 'Goodman: Sa / (1 - Sm/Su)');
    CheckNear(CyclesToFailure(FM, 360e6), 1000, 1e-6, '0,9 Su dura 1000 ciclos');
    Check(IsInfinite(CyclesToFailure(FM, 200e6)), 'abaixo do limite de fadiga nao falha');
    FM.HasLimit := False;
    CheckNear(CyclesToFailure(FM, 200e6), 1e6, 1e-6, 'Se corresponde a 1e6 ciclos');
    CheckNear(CyclesToFailure(FM, Sqrt(360e6 * 200e6)), Sqrt(1e3 * 1e6), 1e-6, 'meio da reta log-log');
    SetLength(L, 2); L[0].MaxStress := 200e6; L[0].MinStress := -200e6; L[0].CyclesPerDay := 1000; L[1] := L[0];
    F := EstimateLife(FM, 1e12, L, 10, 0, 30);
    Check(F.Ok, F.Message); CheckNear(F.LifeYears, 1e6 / 2000 / 365.25, 1e-6, 'Miner: dois carregamentos iguais gastam a vida pela metade');
    SetLength(L, 1); L[0].MaxStress := 100e6; L[0].MinStress := 100e6; L[0].CyclesPerDay := 0;
    F := EstimateLife(FM, 200e6, L, 10, 1, 30);
    CheckNear(F.LifeYears, 5, 0.03, 'corrosao de 1 mm/ano: tensao dobra em 5 anos e passa do escoamento');
    Env.TemperatureC := 20; Env.RelativeHumidity := 0.3; Env.ChlorideFactor := 0; Env.AcidityFactor := 0; Env.OxygenFactor := 1;
    Check(CorrosionRateMMYear(Env, 0.1) = 0, 'ar seco: sem corrosao');
    Env.RelativeHumidity := 1; CheckNear(CorrosionRateMMYear(Env, 0.1), 0.1, 1e-3, 'umidade 100% a 20 C: taxa de base');
    Env.TemperatureC := 30; Env.ChlorideFactor := 1; CheckNear(CorrosionRateMMYear(Env, 0.1), 0.4, 1e-3, '30 C com sal: 4 vezes');

    Section('G-code na maquina');
    CS := DefaultCNCSetup;
    C := RunCNCProgram('G21 G90'#10'M3 S10000'#10'G0 X10 Y10 Z5'#10'G1 Z-2 F600'#10'G1 X110'#10'G0 Z5'#10'M5', CS);
    Check((C.Errors = 0) and (C.Moves = 4), 'programa certo: ' + C.Message);
    CheckNear(C.CutLength, 107, 1e-9, 'comprimento de corte: 7 + 100 mm');
    Check((C.TotalTime > 107 / 10) and (C.TotalTime < 107 / 10 + 2), Format('tempo %.1f s: 107 mm a 10 mm/s mais rapido e rampas', [C.TotalTime]));
    C := RunCNCProgram('G0 X10'#10'M3 S1'#10'G1 X290 F500'#10'G1 X100'#10'G1 X400', CS);
    Check(HasIssue(ciOverTravel, 3) and HasIssue(ciOverTravel, 5) and not HasIssue(ciOverTravel, 4), 'curso estourado aponta as linhas 3 e 5');
    C := RunCNCProgram('G0 X279', CS); Check(HasIssue(ciNearLimit, 1) and (C.Errors = 0), 'perto do limite e so aviso');
    C := RunCNCProgram('M3 S1'#10'G2 X20 Y0 I10 J0 F600', CS);
    CheckNear(C.CutLength, Pi * 10, 0.002, 'G2: meia volta de raio 10'); CheckNear(C.MaxP[1], CS.Offset[1] + 10, 1e-3, 'G2 passa por cima');
    C := RunCNCProgram('M3 S1'#10'G3 X20 Y0 R10 F600', CS); CheckNear(C.MinP[1], CS.Offset[1] - 10, 1e-3, 'G3 com R passa por baixo');
    C := RunCNCProgram('G20 G91'#10'G0 X1'#10'G0 X1', CS); CheckNear(C.MaxP[0], CS.Offset[0] + 50.8, 1e-9, 'polegada e relativo');
    C := RunCNCProgram('G41 X1', CS); Check(HasIssue(ciUnsupported, 1), 'comando que nao simula e acusado');
    CS.Axes[0].Locked := True; C := RunCNCProgram('G0 Y5'#10'G0 X5', CS); Check(HasIssue(ciLostSteps, 2) and not HasIssue(ciLostSteps, 1), 'eixo X travado perde passos');
    CS := DefaultCNCSetup; CS.Axes[0].LoadTorque := 0.8; C := RunCNCProgram('G0 X50', CS); Check(HasIssue(ciLostSteps, 1), 'torque insuficiente na velocidade rapida');

    Section('Estabilidade do casco');
    M.AddPart('CASCO'); M.AddPrimitive(0, BoxPrim('b', V3(0, -0.2, 0), V3(1, 0.4, 0.3)), IdentityTransform, 0.05); M.Finalize;
    H := RightingCurve(M, 600 * 0.12, 1000, V3(0.5, 0, 0.1), 90, 5);
    Check(Length(H) = 19, 'de 0 a 90 graus de 5 em 5');
    CheckNear(H[1].GZ, SolveFlotation(M, 72, 1000, V3(0.5, 0, 0.1)).GM * Sin(DegToRad(5)), 0.03, 'a 5 graus GZ = GM sen(phi)');
    CheckNear(H[0].Draft, 0.18, 1e-6, 'calado sem inclinacao');
    { parede reta: GZ = sen(phi) (GM + BM tan2(phi) / 2) enquanto o conves nao molha }
    V := 0.16 / (12 * 0.18);
    CheckNear(H[4].GZ, Sin(DegToRad(20)) * (0.09 + V - 0.1 + V * Sqr(Tan(DegToRad(20))) / 2), 0.02, 'a 20 graus: formula da parede reta');
    M.Clear; M.AddPart('TORA'); M.AddPrimitive(0, CylPrim('c', 'x', V3(0, 0, 0), 0.1, 1), IdentityTransform, 0.02); M.Finalize;
    V := SolveFlotation(M, 0.5 * Pi * 0.01 * 1000, 1000, V3(0.5, 0, 0)).GM;
    Check(Abs(V) < 1e-3, Format('tora com peso no centro: GM = %.5f m, indiferente', [V]));

    Section('Motor: regime e falhas');
    Rt := TSimulationRuntime.Create;
    try
      Rt.ControlEnabled := False; Rt.ManualPWM := 1; Ld := Rt.Load; Ld.Friction := 0; Rt.Load := Ld; Rt.Start; for I := 1 to 20000 do Rt.Step;
      { w = V Kt / (R b + Kt Ke) sem resistencia interna }
      V := Rt.Snapshot.Mechanical.Velocity;
      Check((V > 0.9 * 24 * 0.08 / (2 * 0.001 + 0.0064)) and (V <= 1.001 * 24 * 0.08 / (2 * 0.001 + 0.0064)), Format('regime %.1f rad/s perto de V Kt / (R b + Kt Ke)', [V]));
      Rt.Reset; Rt.ControlEnabled := True; Rt.SetPoint := 100; Rt.Start; for I := 1 to 6000 do Rt.Step;
      CheckNear(Rt.Snapshot.Mechanical.Velocity, 100, 0.02, 'controlador chega em 100 rad/s');
      Rt.SensorGain := 0; for I := 1 to 6000 do Rt.Step;
      Check(Rt.Snapshot.Mechanical.Velocity > 150, 'sensor desligado: o motor dispara');
      Rt.SensorGain := 1; PSU := Rt.PSU; PSU.NominalVoltage := 6; Rt.PSU := PSU; for I := 1 to 8000 do Rt.Step;
      Check(Rt.Snapshot.Mechanical.Velocity < 80, 'fonte caida para 6 V: nao alcanca a velocidade');
    finally Rt.Free; end;

    Section('Tipos de teste');
    for K := Succ(tkNone) to High(TTestKind) do
    begin
      Steps := StepsOf(K);
      Check((Length(Steps) >= 3) and (Steps[0] = tsData) and (KindFromCode(TEST_INFO[K].Code) = K) and (TEST_INFO[K].Title <> ''),
        TEST_INFO[K].Title + Format(': %d etapas, comeca pelos dados do teste', [Length(Steps)]));
    end;
    Check(not HasStep(StepsOf(tkStatic), tsContacts) and HasStep(StepsOf(tkStatic, True), tsContacts) and HasStep(StepsOf(tkContact), tsContacts), 'contatos so com mais de uma peca');
    Check(not (bkForce in AllowedBC(tkThermal)) and (bkConvection in AllowedBC(tkThermal)), 'termica so oferece calor e temperatura');
    Check(AcceptsFile(tkBoard, 'C:\x\Placa.MPCB') and not AcceptsFile(tkCNC, 'placa.mpcb'), 'cada tipo aceita os seus arquivos');
    Check((InferKind([pkStructural, pkThermal], 0) = tkThermoMech) and (InferKind([pkStructural], 2) = tkContact), 'arquivo antigo ganha um tipo');

    Section('Dados do teste no .mphys');
    P.TestKind := 'static'; P.TestDate := EncodeDate(2026, 12, 24); P.TestDescription := 'Ensaio "A" da base'; P.TestFiles.Add('C:\pecas\base.massembly');
    P.Inputs.Add('GCode=G0 X1\nG1 Y2=3'); S := P.ToJSON; P2.FromJSON(S);
    Check((P2.TestKind = 'static') and (P2.TestDate = P.TestDate) and (P2.TestDescription = P.TestDescription) and (P2.TestFiles.Text = P.TestFiles.Text), 'tipo, data, descricao e arquivos voltam iguais');
    Check(P2.Inputs.Values['GCode'] = 'G0 X1\nG1 Y2=3', 'campos das etapas voltam iguais');
    P2.FromJSON(P.ToJSON(False)); Check((P2.TestKind = '') and (P2.PartCount = 2), 'desfazer nao guarda os dados do teste');
  finally
    R.Free; P.Free; P2.Free; M.Free;
  end;
  Finish('estudos e tipos de teste');
end.
