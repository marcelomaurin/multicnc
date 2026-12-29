program test_bending;

{ Ensaio de flexao com apoio e forca em ponto ou linha, comparado com as
  formulas da viga: biapoiada, engastada, tres apoios, forca variavel,
  escoamento e ruptura, e as recusas (sem carga, apoio unico simples). }

{$mode objfpc}{$H+}

uses
  Classes, SysUtils, Math, multiphysics_types, multiphysics_materials, multiphysics_vector,
  multiphysics_geometry, multiphysics_mesh, multiphysics_project, multiphysics_region,
  multiphysics_bending, multiphysics_study, multiphysics_sparse, multiphysics_analysis, multiphysics_fem, multiphysics_scenario, multiphysics_check;

const
  LX = 0.2; BY = 0.01; HZ = 0.02;
  E = 200e9; SY = 250e6; SU = 400e6;
  IY = BY * HZ * HZ * HZ / 12;
  WY = BY * HZ * HZ / 6;

procedure CheckAbs(Got, Expected, Tol: Double; const Msg: string);
begin
  Check(Abs(Got - Expected) <= Tol, Format('%s (%.6g, esperado %.6g)', [Msg, Got, Expected]));
end;

function Project(H: Double; Round_: Boolean = False): TPhysicsProject;
var
  Part: TPhysicsPart;
begin
  Result := TPhysicsProject.Create;
  Part := TPhysicsPart.Create;
  Part.ID := 'VIGA'; Part.Name := 'Viga';
  Part.Material := MaterialByIndex(FindMaterial('Aco carbono'));
  Part.Material.Poisson := 0.3;
  if Round_ then Part.AddPrimitive(CylPrim('c', 'x', V3(0, 0, 0), 0.01, LX))
  else Part.AddPrimitive(BoxPrim('b', V3(0, 0, 0), V3(LX, BY, HZ)));
  Result.AddPart(Part);
  Result.Settings.MeshSize := H;
  Result.Settings.CheckConvergence := False;
end;

function Setup(P: TPhysicsProject; R: TAnalysisRun; const S: TBendingSetup): string;
var
  Q: TMeshQuality;
begin
  R.MeshOnly(Q);
  BuildBendingTest(P, R.Mesh, 0, S, Result);
end;

procedure TestShapes;
var
  M: TFEMMesh;
  Tags: TIntArray;
  Info: TRegionInfo;
  Pts: TRegionPoints;
  I, K, Order: Integer;
  Sum, SX, SY_, Share: Double;
  Ok: Boolean;
begin
  Section('Pontos e linhas fora dos nos da malha');
  for Order := 1 to 2 do
  begin
    M := TFEMMesh.Create;
    try
      M.AddPart('P');
      M.AddPrimitive(0, BoxPrim('b', V3(0, 0, 0), V3(0.1, 0.03, 0.02)), EulerTransform(V3(0, 0, 0), 0, 0, 0), 0.007);
      M.Finalize;
      if Order = 2 then M.ConvertToTet10;
      SetLength(Tags, 1); Tags[0] := M.FindTag('P/b/zmax');
      Pts := RegionPoints(M, Tags, rgPoint, V3(0.0333, 0.0111, 0.02), Info);
      Sum := 0; SX := 0; SY_ := 0;
      for K := 0 to Pts[0].NN - 1 do
      begin
        Sum := Sum + Pts[0].W[K];
        SX := SX + Pts[0].W[K] * M.Nodes[Pts[0].N[K]].X;
        SY_ := SY_ + Pts[0].W[K] * M.Nodes[Pts[0].N[K]].Y;
      end;
      CheckAbs(Sum, 1, 1e-12, Format('TET%d: pesos somam 1', [IfThen(Order = 1, 4, 10)]));
      CheckAbs(SX, 0.0333, 1e-9, 'posicao X exata');
      CheckAbs(SY_, 0.0111, 1e-9, 'posicao Y exata');
      { linha fora dos nos e linha em cima de uma aresta da peca }
      for I := 0 to 1 do
      begin
        Pts := RegionPoints(M, Tags, rgLineY, V3(0.0333 * (1 - I), 0.01, 0.02), Info);
        Share := 0; Ok := True;
        for K := 0 to High(Pts) do
        begin
          Share := Share + Pts[K].Share;
          Ok := Ok and (Abs(Pts[K].Pos.X - 0.0333 * (1 - I)) < 1e-9);
        end;
        CheckAbs(Share, 1, 1e-9, 'linha: parcelas somam 1');
        CheckAbs(Info.Length, 0.03, 1e-6, 'linha: atravessa a largura toda, sem repetir trecho');
        Check(Ok, 'linha: todos os pontos em cima dela');
      end;
    finally
      M.Free;
    end;
  end;
end;

procedure TestSimple;
var
  P: TPhysicsProject;
  R: TAnalysisRun;
  S: TBendingSetup;
  F, Span, Defl, Shear, A: Double;
  I: Integer;
begin
  Section('Biapoiada, forca no meio: F L^3 / (48 E I)');
  P := Project(0.005);
  R := TAnalysisRun.Create(P);
  try
    S := BendingSetup(bnTwoSupports);
    F := 1000; S.Force := F; S.Margin := 0.0137; Span := LX - 2 * S.Margin;
    S.Ramp := True; S.RampSteps := 10;
    Check(Setup(P, R, S) = '', 'ensaio montado');
    Check(P.BCCount = 3, '2 apoios e 1 forca');
    Check(SameValue(P.BC(0).PZ, 0) and SameValue(P.BC(2).PZ, HZ, 1e-9), 'apoio embaixo, forca em cima');
    Check(R.Run(akStatic), 'resolvido: ' + R.Message);
    { com a parcela do cisalhamento (Timoshenko, k = 5/6) }
    Shear := F * Span / (4 * (5 / 6) * (E / 2.6) * BY * HZ);
    Defl := F * Power(Span, 3) / (48 * E * IY) + Shear;
    CheckAbs(-R.Regions[2].Disp.Z, Defl, 0.05 * Defl, 'flecha embaixo da forca');
    CheckAbs(R.Regions[0].Reaction.Z, F / 2, 0.005 * F, 'reacao do apoio 1 = F/2');
    CheckAbs(R.Regions[1].Reaction.Z, F / 2, 0.005 * F, 'reacao do apoio 2 = F/2');
    CheckAbs(R.Regions[1].Reaction.X, 0, 1e-6 * F, 'o rolete nao segura ao longo da peca');
    CheckAbs(R.StaticRes.Reaction.Z, F, 0.005 * F, 'equilibrio');
    { tensao: M / W, com M = F L / 4 }
    A := F * Span / 4 / WY;
    CheckAbs(R.StaticRes.MaxVonMises, A, 0.06 * A, 'tensao maxima longe do contato = M/W');
    Section('Forca variavel, escoamento e ruptura');
    Check(R.StaticRes.Ramp.Active, 'rampa calculada');
    CheckAbs(R.StaticRes.Ramp.FinalForce, F, 1e-6, 'forca final');
    CheckAbs(R.StaticRes.Ramp.YieldFactor * F, SY * WY * 4 / Span, 0.06 * SY * WY * 4 / Span, 'forca de escoamento = 4 Sy W / L');
    CheckAbs(R.StaticRes.Ramp.BreakFactor / R.StaticRes.Ramp.YieldFactor, SU / SY, 1e-6, 'ruptura / escoamento = Su / Sy');
    CheckAbs(1 / R.StaticRes.Ramp.YieldFactor, 1 / R.StaticRes.MinSafety, 1e-6, 'mesma conta do fator de seguranca');
    Check(Length(R.StaticRes.Ramp.Factor) = 11, '10 passos, 11 pontos');
    CheckAbs(R.StaticRes.Ramp.Disp[0], 0, 1e-15, 'comeca em zero');
    CheckAbs(R.StaticRes.Ramp.Disp[10], R.StaticRes.MaxDisp, 1e-12, 'termina no resultado final');
    CheckAbs(R.StaticRes.Ramp.Disp[5], R.StaticRes.MaxDisp / 2, 1e-9, 'metade da forca, metade da flecha');
    CheckAbs(R.StaticRes.Ramp.Stress[10], R.StaticRes.MaxVonMises, 1, 'tensao final');
    Check(R.Fidelity = flEstimate, 'sempre ESTIMATIVA');
    for I := 0 to R.Notes.Count - 1 do Check(False, 'aviso inesperado: ' + R.Notes[I]);
  finally
    R.Free; P.Free;
  end;
end;

procedure TestCantilever;
var
  P: TPhysicsProject;
  R: TAnalysisRun;
  S: TBendingSetup;
  F, Defl: Double;
begin
  Section('Um apoio (engastada), forca na ponta: F L^3 / (3 E I)');
  P := Project(0.005);
  R := TAnalysisRun.Create(P);
  try
    S := BendingSetup(bnCantilever);
    F := 200; S.Force := F;
    Check(Setup(P, R, S) = '', 'ensaio montado');
    Check(SameText(P.BC(0).TargetFace, 'VIGA/b/xmin') and (P.BC(0).Region = 0), 'engaste na face da ponta');
    Check(R.Run(akStatic), 'resolvido: ' + R.Message);
    Defl := F * Power(LX, 3) / (3 * E * IY);
    CheckAbs(-R.Regions[0].Disp.Z, Defl, 0.03 * Defl, 'flecha na ponta');
    CheckAbs(R.StaticRes.Reaction.Z, F, 1e-3 * F, 'reacao no engaste');
    Check(R.Regions[0].Ramp = False, 'sem rampa');
    Check(not R.StaticRes.Ramp.Active, 'sem curva quando a forca e fixa');
  finally
    R.Free; P.Free;
  end;
end;

procedure TestMany;
var
  P: TPhysicsProject;
  R: TAnalysisRun;
  S: TBendingSetup;
  F, A1, A2, A3: Double;
begin
  Section('Tres apoios, forca no meio do primeiro vao');
  P := Project(0.005);
  R := TAnalysisRun.Create(P);
  try
    { viga esbelta: a formula nao conta o cisalhamento }
    P.Part(0).Primitives[0].Size := V3(0.6, 0.01, 0.01);
    S := BendingSetup(bnManySupports);
    F := 100; S.Force := F;
    Check(Setup(P, R, S) = '', 'ensaio montado');
    Check(P.BCCount = 4, '3 apoios e 1 forca');
    Check(R.Run(akStatic), 'resolvido: ' + R.Message);
    { equacao dos tres momentos, vaos iguais: 13/32, 22/32, -3/32 }
    A1 := 13 / 32 * F; A2 := 22 / 32 * F; A3 := -3 / 32 * F;
    CheckAbs(R.Regions[0].Reaction.Z, A1, 0.01 * F, 'reacao 1 = 13/32 F');
    CheckAbs(R.Regions[1].Reaction.Z, A2, 0.01 * F, 'reacao 2 = 22/32 F');
    CheckAbs(R.Regions[2].Reaction.Z, A3, 0.01 * F, 'reacao 3 = -3/32 F');
    Check(R.Notes.IndexOf('lift|Apoio 3') >= 0, 'avisa que a peca levantaria do apoio 3');
    Check(R.Notes.IndexOf('lift|Apoio 1') < 0, 'e nao avisa do apoio 1');
  finally
    R.Free; P.Free;
  end;
end;

procedure TestRound;
var
  P: TPhysicsProject;
  R: TAnalysisRun;
  S: TBendingSetup;
  F, Defl, I_: Double;
begin
  Section('Barra redonda biapoiada (toca o apoio num ponto)');
  P := Project(0.004, True);
  R := TAnalysisRun.Create(P);
  try
    S := BendingSetup(bnTwoSupports);
    F := 500; S.Force := F;
    Check(Setup(P, R, S) = '', 'ensaio montado');
    Check(P.BC(0).Region = rgPoint, 'apoio em ponto');
    Check(R.Run(akStatic), 'resolvido: ' + R.Message);
    I_ := Pi * Power(0.01, 4) / 4;
    Defl := F * Power(LX, 3) / (48 * E * I_);
    { a flecha na linha de centro nao inclui o amassado do contato }
    CheckAbs(R.StaticRes.Reaction.Z, F, 0.005 * F, 'equilibrio');
    Check((R.StaticRes.MaxDisp > 0.95 * Defl) and (R.StaticRes.MaxDisp < 1.4 * Defl),
      Format('flecha %.4f mm perto de %.4f mm', [R.StaticRes.MaxDisp * 1000, Defl * 1000]));
  finally
    R.Free; P.Free;
  end;
end;

procedure TestRefusals;
var
  P, Q: TPhysicsProject;
  R: TAnalysisRun;
  S: TBendingSetup;
  B: TBoundaryCondition;
  J: string;
begin
  Section('Recusas e avisos');
  P := Project(0.01);
  R := TAnalysisRun.Create(P);
  Q := TPhysicsProject.Create;
  try
    P.AddBC(NewBC('Base', 'VIGA', 'xmin', bkFixed));
    P.AddBC(NewBC('Forca', 'VIGA', 'xmax', bkForce));
    Check(not R.Run(akStatic) and (R.Message = MSG_NOLOAD), 'forca 0,0,0 nao e calculada');
    S := BendingSetup(bnTwoSupports);
    Check(Setup(P, R, S) = '', 'ensaio montado');
    P.DeleteBC(1);
    Check(not R.Run(akStatic) and (Pos('Apoios insuficientes', R.Message) = 1), 'um apoio simples sozinho e recusado');
    B := P.BC(0); B.DofMask := 4; P.SetBC(0, B);
    B.PX := LX; P.AddBC(B);
    Check(not R.Run(akStatic) and (Pos('Apoios insuficientes', R.Message) = 1), 'dois roletes, sem apoio fixo, tambem');
    S.ForcePos := 0; Check(Setup(P, R, S) = 'onsupport', 'forca em cima do apoio');
    S.ForcePos := 1; Check(Setup(P, R, S) = 'pos', 'forca fora da peca');
    S.ForcePos := -1; S.Down := V3(1, 0, 0); Check(Setup(P, R, S) = 'along', 'forca ao longo da peca');
    S.Down := V3(0, 0, 0); S.Force := 0; Check(Setup(P, R, S) = 'force', 'forca zero');
    Check(P.BCCount = 3, 'pedido recusado nao mexe nas condicoes');
    S.Force := 100; S.Ramp := True; S.RampFrom := 20; S.RampSteps := 7;
    Check(Setup(P, R, S) = '', 'ensaio com forca variavel');
    Q.FromJSON(P.ToJSON);
    B := Q.BC(2);
    Check(B.Ramp and (B.Region = rgLineY) and (B.Value = 20) and (B.Value2 = 7) and SameValue(B.PX, 0.1, 1e-12), 'arquivo guarda ponto e rampa');
    P.Part(0).Material.UltimateStrength := 0;
    P.Part(0).ShapeFill := 0.6;
    Check(R.Run(akStatic), 'resolvido');
    Check((R.StaticRes.Ramp.BreakFactor < 0) and (R.StaticRes.Ramp.MissingUltimate = 'VIGA'), 'sem a tensao de ruptura, diz o que falta');
    CheckAbs(R.StaticRes.Ramp.Factor[0], 0.2, 1e-9, 'curva comeca na forca inicial');
    Check(R.Notes.IndexOf('block|VIGA|60') >= 0, 'avisa que a peca virou bloco macico');
    P.Settings.Solver := 1;
    Check(not R.Run(akStatic) and (Pos('FEM próprio', R.Message) > 0), 'CalculiX recusado com o motivo');
    { arquivo de antes: sem os campos novos }
    J := '{"format":1,"parts":[{"id":"A","material":{"name":"Aco carbono","young":200e9,"poisson":0.3,"yield":250e6}}],' +
      '"boundary_conditions":[{"name":"F","part":"A","face":"zmax","kind":1,"vector":[0,0,-5],"value":0,"value2":0,"dof_mask":0}]}';
    Q.FromJSON(J);
    Check((Q.BC(0).Region = 0) and not Q.BC(0).Ramp, 'arquivo antigo: forca na face inteira');
    Check(Q.Part(0).Material.UltimateStrength = SU, 'arquivo antigo: ruptura do material da biblioteca');
  finally
    Q.Free; R.Free; P.Free;
  end;
end;

procedure TestPlaced;
var
  P: TPhysicsProject;
  R: TAnalysisRun;
  Q: TMeshQuality;
  B: TBoundaryCondition;
  Defl: Double;
begin
  Section('Apoio e forca no lugar clicado');
  P := Project(0.005);
  R := TAnalysisRun.Create(P);
  try
    R.MeshOnly(Q);
    B := PlacedCondition(R.Mesh, 0, R.Mesh.FindTag('VIGA/b/zmin'), V3(0.02, 0.003, 0), plFixed, True, 0, 'a');
    Check((B.Region = rgLineY) and (B.DofMask = 0) and SameValue(B.PX, 0.02, 1e-9), 'apoio fixo embaixo, de lado a lado');
    P.AddBC(B);
    B := PlacedCondition(R.Mesh, 0, R.Mesh.FindTag('VIGA/b/zmin'), V3(0.18, 0.003, 0), plRoller, True, 0, 'b');
    Check(B.DofMask = 4, 'rolete segura so em Z');
    P.AddBC(B);
    B := PlacedCondition(R.Mesh, 0, R.Mesh.FindTag('VIGA/b/zmax'), V3(0.1, 0.003, HZ), plForce, True, 1000, 'f');
    Check((B.Z = -1000) and (B.X = 0) and (B.Y = 0), 'forca em cima empurra para baixo');
    P.AddBC(B);
    Check(R.Run(akStatic), 'resolvido: ' + R.Message);
    Defl := 1000 * Power(0.16, 3) / (48 * E * IY);
    CheckAbs(-R.Regions[2].Disp.Z, Defl, 0.08 * Defl, 'flecha do vao marcado');
    B := PlacedCondition(R.Mesh, 0, R.Mesh.FindTag('VIGA/b/zmin'), V3(0.1, 0.003, 0), plForce, False, 50, 'g');
    Check((B.Z = 50) and (B.Region = rgPoint) and SameValue(B.PY, 0.003, 1e-9), 'forca por baixo empurra para cima, num ponto');
    B := PlacedCondition(R.Mesh, 0, R.Mesh.FindTag('VIGA/b/ymax'), V3(0.1, BY, 0.01), plRoller, True, 0, 'h');
    Check((B.DofMask = 2) and (B.Region = rgLineZ), 'rolete na lateral segura em Y');
    B := PlacedCondition(R.Mesh, 0, R.Mesh.FindTag('VIGA/b/xmax'), V3(LX, 0.005, 0.01), plFixed, True, 0, 'i');
    Check(B.Region = rgLineY, 'na ponta atravessa o lado menor');
  finally
    R.Free; P.Free;
  end;
end;

{ graficos ao longo da peca e esforco nos apoios, contra a estatica da viga }
procedure TestStudy;
var
  P: TPhysicsProject;
  R: TAnalysisRun;
  S: TBendingSetup;
  B: TBoundaryCondition;
  F: Double;

  { maior e menor valor da serie }
  procedure Span(const A: TDoubleArray; out Lo, Hi: Double);
  var
    K: Integer;
  begin
    Lo := A[0]; Hi := A[0];
    for K := 1 to High(A) do begin Lo := Min(Lo, A[K]); Hi := Max(Hi, A[K]); end;
  end;

  function ValueAt(const X, A: TDoubleArray; AX: Double): Double;
  var
    K, Best: Integer;
  begin
    Best := 0;
    for K := 1 to High(X) do if Abs(X[K] - AX) < Abs(X[Best] - AX) then Best := K;
    Result := A[Best];
  end;

var
  Lo, Hi: Double;
begin
  Section('Estudo da flexao: cortante, momento, apoios');
  F := 1000;
  P := Project(0.005); R := TAnalysisRun.Create(P);
  try
    S := BendingSetup(bnTwoSupports); S.Force := F; S.Margin := 0.02; S.Ramp := True;
    Check(Setup(P, R, S) = '', 'biapoiada montada');
    Check(R.Run(akStatic), 'resolvido: ' + R.Message);
    Check(R.Study.HasForce and R.Study.Beam and not R.Study.Short, 'graficos ao longo da peca valem');
    Check((R.Study.L = 0) and (R.Study.D = 2), 'comprimento X, flexao Z');
    Span(R.Study.V, Lo, Hi);
    CheckAbs(Hi, F / 2, 0.005 * F, 'cortante maximo = F/2');
    CheckAbs(Lo, -F / 2, 0.005 * F, 'cortante minimo = -F/2');
    Span(R.Study.M, Lo, Hi);
    CheckAbs(Hi, F * 0.16 / 4, 0.01 * F * 0.16 / 4, 'momento maximo = F L / 4');
    CheckAbs(Lo, 0, 0.01 * F * 0.16 / 4, 'sem momento negativo');
    CheckAbs(ValueAt(R.Study.X, R.Study.M, 0.06), F / 2 * 0.04, 0.02 * F / 2 * 0.04, 'momento a 40 mm do apoio');
    CheckAbs(ValueAt(R.Study.X, R.Study.V, 0.01), 0, 1e-6 * F, 'sem cortante na ponta livre');
    CheckAbs(ValueAt(R.Study.DX, R.Study.Defl, 0.1), R.Regions[2].Disp.Z, 0.1 * Abs(R.Regions[2].Disp.Z), 'flecha no meio');
    Check(ValueAt(R.Study.DX, R.Study.Defl, 0) > 0, 'a ponta alem do apoio sobe');
    Span(R.Study.Stress, Lo, Hi);
    CheckAbs(Hi, R.StaticRes.MaxVonMises, 1, 'maior tensao do grafico = resultado');
    Check(Length(R.Supports) = 2, 'dois apoios');
    CheckAbs(SupportForce(R.Study, R.Supports[0], 1), F / 2, 0.005 * F, 'a peca empurra o apoio com F/2');
    CheckAbs(SupportForce(R.Study, R.Supports[1], 2), F, 0.01 * F, 'dobro da forca, dobro no apoio');
    CheckAbs(SupportMoment(R.Study, R.Supports[0], 1), 0, 1e-6 * F, 'apoio simples nao tem momento');
    CheckAbs(ValueAt(R.StaticRes.Ramp.XFactor, R.StaticRes.Ramp.XSafety, R.StaticRes.Ramp.XFactor[40]),
      R.StaticRes.Ramp.YieldFactor / R.StaticRes.Ramp.XFactor[40], 1e-3, 'fator de seguranca x forca');
    CheckAbs(R.StaticRes.Ramp.XFactor[40], R.StaticRes.Ramp.BreakFactor, 1e-9, 'a curva vai ate a ruptura');
  finally
    R.Free; P.Free;
  end;

  P := Project(0.005); R := TAnalysisRun.Create(P);
  try
    S := BendingSetup(bnCantilever); S.Force := F; S.Ramp := False;
    Check(Setup(P, R, S) = '', 'engastada montada');
    Check(R.Run(akStatic), 'resolvido: ' + R.Message);
    Check(Length(R.Supports) = 1, 'um apoio, de face inteira');
    CheckAbs(SupportForce(R.Study, R.Supports[0], 1), F, 0.005 * F, 'engaste segura F');
    CheckAbs(SupportMoment(R.Study, R.Supports[0], 1), F * LX, 0.01 * F * LX, 'momento no engaste = F L');
    Span(R.Study.M, Lo, Hi);
    CheckAbs(Lo, -F * LX, 0.01 * F * LX, 'momento fletor no engaste = -F L');
    CheckAbs(ValueAt(R.Study.X, R.Study.M, 0.1), -F * 0.1, 0.02 * F * 0.1, 'momento no meio = -F L / 2');
    CheckAbs(ValueAt(R.Study.X, R.Study.V, 0.1), F, 0.005 * F, 'cortante constante');
  finally
    R.Free; P.Free;
  end;

  { carga espalhada na face de cima: q = F / L }
  P := Project(0.005); R := TAnalysisRun.Create(P);
  try
    S := BendingSetup(bnTwoSupports); S.Force := F; S.Margin := 0;
    Check(Setup(P, R, S) = '', 'montada');
    P.DeleteBC(2);
    B := NewBC('q', 'VIGA', 'VIGA/b/zmax', bkForce); B.Z := -F; P.AddBC(B);
    Check(R.Run(akStatic), 'resolvido: ' + R.Message);
    Span(R.Study.M, Lo, Hi);
    CheckAbs(Hi, F * LX / 8, 0.01 * F * LX / 8, 'carga espalhada: momento maximo = q L^2 / 8');
    CheckAbs(ValueAt(R.Study.X, R.Study.V, 0.05), F / 4, 0.02 * F, 'cortante cai em linha reta');
    CheckAbs(ValueAt(R.Study.X, R.Study.M, 0.05), F * LX * 3 / 32, 0.01 * F * LX, 'momento a um quarto do vao');
  finally
    R.Free; P.Free;
  end;

  { puxada pelo comprimento: nada de grafico de viga }
  P := Project(0.005); R := TAnalysisRun.Create(P);
  try
    P.AddBC(NewBC('a', 'VIGA', 'VIGA/b/xmin', bkFixed));
    B := NewBC('f', 'VIGA', 'VIGA/b/xmax', bkForce); B.X := F; P.AddBC(B);
    Check(R.Run(akStatic), 'resolvido: ' + R.Message);
    Check(R.Study.HasForce and not R.Study.Beam and (R.Study.Reason <> ''), 'tracao: graficos de viga recusados, com motivo');
    CheckAbs(SupportForce(R.Study, R.Supports[0], 1), F, 0.005 * F, 'mas o esforco no apoio aparece');
  finally
    R.Free; P.Free;
  end;
end;

procedure TestBrittle;
var
  P: TPhysicsProject;
  R: TAnalysisRun;
  S: TBendingSetup;
  W: Double;
  B: TBoundaryCondition;
begin
  Section('Material fragil e carga fixa junto da variavel');
  P := Project(0.005);
  R := TAnalysisRun.Create(P);
  try
    P.Part(0).Material := MaterialByIndex(FindMaterial('Vidro soda-cal generico'));
    S := BendingSetup(bnTwoSupports);
    S.Force := 100; S.Ramp := True;
    Check(Setup(P, R, S) = '', 'ensaio montado');
    Check(R.Run(akStatic), 'resolvido: ' + R.Message);
    W := 41e6 * WY * 4 / LX;
    CheckAbs(R.StaticRes.Ramp.BreakFactor * 100, W, 0.06 * W, 'vidro: quebra quando a tracao chega ao limite');
    { uma forca fixa igual a metade da de ruptura no mesmo lugar }
    B := P.BC(2); B.Name := 'Fixa'; B.Ramp := False; B.Value := 0; B.Value2 := 0; B.Z := -W / 2;
    P.AddBC(B);
    Check(R.Run(akStatic), 'resolvido com carga fixa');
    CheckAbs(R.StaticRes.Ramp.BreakFactor * 100, W / 2, 0.06 * W, 'a carga fixa ja gasta metade da resistencia');
    Check(R.StaticRes.Ramp.Disp[0] > 0, 'a curva comeca com a flecha da carga fixa');
  finally
    R.Free; P.Free;
  end;
end;

begin
  TestShapes;
  TestSimple;
  TestCantilever;
  TestMany;
  TestRound;
  TestRefusals;
  TestBrittle;
  TestPlaced;
  TestStudy;
  Finish('Ensaio de flexao');
end.
