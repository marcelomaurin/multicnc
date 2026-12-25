program test_cfd;

{ Escoamento externo (Lattice Boltzmann D3Q19): conversao de unidades,
  voxelizacao do corpo, escoamento livre preservado, conservacao de massa,
  ponto de estagnacao (Cp ~ 1), esteira, Cd de um cubo na faixa conhecida,
  linhas de corrente, corte, pressao na superficie, determinismo e
  cancelamento. Resultado do escoamento e sempre ESTIMATIVA. }

{$mode objfpc}{$H+}

uses
  SysUtils, Math, multiphysics_vector, multiphysics_geometry, multiphysics_mesh,
  multiphysics_cfd, multiphysics_check;

function CubeMesh(Size: Double): TFEMMesh;
var
  P: Integer;
begin
  Result := TFEMMesh.Create;
  P := Result.AddPart('CUBO');
  Result.AddPrimitive(P, BoxPrim('b', V3(0, 0, 0), V3(Size, Size, Size)), IdentityTransform, Size / 4);
  Result.Finalize;
end;

var
  M, Empty: TFEMMesh;
  S: TCFDSettings;
  Sol, Sol2: TCFDSolver;
  I, J, K, Cnt: Integer;
  V, Wake: TVector3;
  Vol, Nu, DtRef, Pmax, Cp, MaxDev: Double;
  Lines: TCFDLines;
  Sl: TCFDSlice;
  SP: TDoubleArrayCFD;
  T0: QWord;

begin
  M := CubeMesh(0.1);
  S := DefaultCFDSettings;
  S.Speed := 1.0;
  S.Density := 1.2;
  S.Viscosity := 1.8e-5;
  S.Resolution := 48;

  Section('Grade e unidades');
  Sol := TCFDSolver.Create;
  Check(Sol.Setup(M, S), 'monta a grade em torno do cubo: ' + Sol.Message);
  Check(Sol.NX = 48, Format('maior eixo com 48 celulas (%d x %d x %d)', [Sol.NX, Sol.NY, Sol.NZ]));
  CheckNear(Sol.DX, (0.1 * (1 + 1 + 2.5)) / 48, 1e-9, 'DX = comprimento da caixa / resolucao');
  DtRef := 0.1 * Sol.DX / 1.0;
  CheckNear(Sol.DT, DtRef, 1e-12, 'dt = ULat DX / U');
  Nu := 1.8e-5 / 1.2;
  CheckNear(Sol.ReFisico, 1.0 * 0.1 / Nu, 1e-9, 'Reynolds fisico = U L / nu');
  Check(Sol.TauEff0 >= S.TauMin, 'tempo de relaxacao respeita o piso de estabilidade');
  Check(Sol.ReGrid < Sol.ReFisico, 'Reynolds da grade abaixo do fisico (ar real, grade grossa)');
  Vol := Sol.SolidCells * Power(Sol.DX, 3);
  CheckNear(Vol, 1e-3, 0.35, Format('volume voxelizado ~ volume do cubo (%.3g m3)', [Vol]));
  CheckNear(Sol.FrontalArea, 0.01, 0.35, Format('area frontal ~ 0,01 m2 (%.4g)', [Sol.FrontalArea]));
  Check(Sol.IsSolidAt(V3(0.05, 0.05, 0.05)), 'centro do cubo e solido');
  Check(not Sol.IsSolidAt(V3(-0.05, 0.05, 0.05)), 'a montante e fluido');
  Sol.Free;

  Section('Recusas');
  Empty := TFEMMesh.Create;
  Sol := TCFDSolver.Create;
  Check(not Sol.Setup(Empty, S), 'sem malha: recusado');
  Check(Pos('malha', Sol.Message) > 0, 'mensagem diz o que falta');
  S.Density := 0;
  Check(not Sol.Setup(M, S), 'vacuo (densidade 0): recusado');
  S.Density := 1.2;
  Sol.Free;
  Empty.Free;

  Section('Escoamento resolvido');
  S.MaxSteps := 900;
  Sol := TCFDSolver.Create;
  Check(Sol.Setup(M, S), 'grade');
  T0 := GetTickCount64;
  Check(Sol.Run, 'executa sem instabilidade: ' + Sol.Message);
  Writeln(Format('  %d passos em %d ms, %d celulas', [Sol.Steps, GetTickCount64 - T0, Sol.N]));
  Writeln('  ', StringReplace(Sol.Summary, #13#10, #10'  ', [rfReplaceAll]));
  { massa: vazao de entrada ~ vazao de saida }
  CheckNear(Sol.OutletFlux, Sol.InletFlux, 0.03, Format('vazao conservada (entrada %.4g, saida %.4g m3/s)', [Sol.InletFlux, Sol.OutletFlux]));
  { estagnacao: logo a montante do centro da face frontal }
  Pmax := Sol.Pressure(V3(-1.0 * Sol.DX, 0.05, 0.05));
  Cp := Pmax / (0.5 * S.Density * Sqr(S.Speed));
  { teoria: Cp = 1; o bloqueio de ~13% da caixa, a grade grossa e as ondas
    acusticas residuais (corrida curta) elevam e espalham a pressao }
  Check((Cp > 0.8) and (Cp < 1.6), Format('ponto de estagnacao: Cp = %.2f (teoria 1, bloqueio %.0f%%)', [Cp, 100 * Sol.Blockage]));
  V := Sol.Velocity(V3(-1.0 * Sol.DX, 0.05, 0.05));
  Check(VLength(V) < 0.5 * S.Speed, Format('velocidade cai na estagnacao (%.3f m/s)', [VLength(V)]));
  Wake := Sol.Velocity(V3(0.1 + 1.5 * Sol.DX, 0.05, 0.05));
  Check(Wake.X < 0.5 * S.Speed, Format('esteira atras do cubo (u = %.3f m/s)', [Wake.X]));
  V := Sol.Velocity(V3(0.05, 0.1 + 0.6 * 0.1, 0.05));
  Check(V.X > S.Speed, Format('escoamento acelera ao contornar o cubo (u = %.3f m/s)', [V.X]));
  Check(VLength(Sol.Velocity(V3(0.05, 0.05, 0.05))) = 0, 'velocidade nula dentro do corpo');
  Check(Sol.Drag.X > 0, 'arrasto no sentido do escoamento');
  Check((Sol.DragCoefficient > 0.6) and (Sol.DragCoefficient < 2.5),
    Format('Cd do cubo na faixa de referencia 0,6..2,5 (Re baixo): %.2f', [Sol.DragCoefficient]));
  { ar livre: Hoerner da 1,05 para o cubo; a grade grossa fica acima }
  Check((Sol.FreeDragCoefficient > 0.9) and (Sol.FreeDragCoefficient < 1.35) and (Sol.FreeDragCoefficient < Sol.DragCoefficient),
    Format('Cd do cubo sem o bloqueio perto de 1,05: %.2f', [Sol.FreeDragCoefficient]));
  Check(Abs(Sol.Drag.Y) < 0.2 * Sol.Drag.X, 'forca lateral pequena (cubo simetrico)');

  Section('Linhas de corrente, corte e superficie');
  Lines := Sol.Streamlines(5, 4, 1.4);
  Check(Length(Lines) >= 15, Format('%d de 20 linhas de corrente tracadas', [Length(Lines)]));
  Cnt := 0;
  for I := 0 to High(Lines) do
    if Lines[I].Pts[High(Lines[I].Pts)].X > 0.1 then Inc(Cnt);
  Check(Cnt >= Length(Lines) - 4, Format('linhas passam pelo corpo e seguem a jusante (%d)', [Cnt]));
  for I := 0 to High(Lines) do
    for J := 0 to High(Lines[I].Pts) do
      if Sol.IsSolidAt(Lines[I].Pts[J]) then
      begin
        Check(False, 'linha de corrente entrou no corpo');
        Break;
      end;
  Sl := Sol.Slice(2, 0.5);
  Check(Length(Sl.Speed) > 0, 'corte em Z tem celulas de fluido');
  Check(Length(Sl.Speed) < Sol.NX * Sol.NY, 'corte exclui as celulas solidas do corpo');
  Check(Length(Sl.Corner) = 4 * Length(Sl.Speed), '4 cantos por celula do corte');
  SP := Sol.SurfacePressure(M);
  Check(Length(SP) = M.NodeCount, 'pressao por no da malha');
  Pmax := -MaxDouble;
  for I := 0 to High(SP) do Pmax := Max(Pmax, SP[I]);
  Check(Pmax > 0, Format('face frontal com sobrepressao (max %.3f Pa)', [Pmax]));
  Sol.SaveVTK(GetTempDir + 'mp_cfd_test.vtk');
  Check(FileExists(GetTempDir + 'mp_cfd_test.vtk'), 'VTK da grade salvo');
  DeleteFile(GetTempDir + 'mp_cfd_test.vtk');

  Section('Escoamento livre (sem perturbacao)');
  { o mesmo cubo com o escoamento resolvido alguns passos: longe do corpo a
    velocidade continua igual a de entrada }
  V := Sol.Velocity(V3(Sol.BoxLo.X + 2 * Sol.DX, Sol.BoxLo.Y + 2 * Sol.DX, Sol.BoxLo.Z + 2 * Sol.DX));
  CheckNear(V.X, S.Speed, 0.05, 'canto da caixa a montante: u = U');

  Section('Determinismo e cancelamento');
  S.MaxSteps := 120;
  Sol2 := TCFDSolver.Create;
  Sol2.Setup(M, S);
  Sol2.Run;
  Sol.Free;
  Sol := TCFDSolver.Create;
  Sol.Setup(M, S);
  Sol.Run;
  MaxDev := 0;
  for K := 0 to Sol.N - 1 do
    MaxDev := Max(MaxDev, VLength(VSub(Sol.CellVelocity(K), Sol2.CellVelocity(K))));
  Check(MaxDev = 0, 'mesma entrada, mesmo resultado');
  Sol2.Free;
  Sol.Free;
  Sol := TCFDSolver.Create;
  Sol.Setup(M, S);
  Sol.CancelRequested := True;
  Check(not Sol.Run, 'cancelamento interrompe');
  Check(Pos('cancelado', Sol.Message) > 0, 'mensagem de cancelamento');
  Sol.Free;
  M.Free;
  Finish('escoamento externo (Lattice Boltzmann)');
end.
