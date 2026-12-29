unit multiphysics_conclusions;

{ Conclusoes calculadas e limites de cada tipo de estudo, para o documento.
  So regra e numero do proprio resultado: nada de IA aqui. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Math, multiphysics_types, multiphysics_tests, multiphysics_vector, multiphysics_mesh, multiphysics_fem,
  multiphysics_geometry, multiphysics_project, multiphysics_analysis, multiphysics_study, multiphysics_cfd, multiphysics_hydro,
  multiphysics_fatigue, multiphysics_cnc_program, multiphysics_board, multiphysics_units, aimotionaxis,
  multiphysics_studydoc, multisuite_i18n;

type
  TMotorNumbers = record
    Seconds, SetPoint, Speed, PeakCurrent, LimitCurrent, Temp, TempStart, PWM: Double;
    Heating: Boolean;       { ainda esquentando no fim }
  end;

procedure ConcludeFEM(D: TStudyDoc; Run: TAnalysisRun; P: TPhysicsProject);
procedure ConcludeCFD(D: TStudyDoc; C: TCFDSolver);
procedure ConcludeDrag(D: TStudyDoc; Drag, Speed, Lift, Weight, Mach: Double);
procedure ConcludeFloat(D: TStudyDoc; const F: TFlotation; const C: THeelCurve);
procedure ConcludeLife(D: TStudyDoc; const R: TLifeResult; Horizon: Double);
procedure ConcludeMotor(D: TStudyDoc; const M: TMotorNumbers);
procedure ConcludeCNC(D: TStudyDoc; const R: TCNCProgramResult);
procedure ConcludeBoard(D: TStudyDoc; const F: TBoardFindings; Seconds: Double);
procedure ConcludeAxis(D: TStudyDoc; const R: TAIAxisResult; const M: TAIAxisCommand; Margin, TrySpeed: Double);
{ o que o calculo nao considera }
procedure StudyLimits(D: TStudyDoc; Kind: TTestKind);
{ temperatura maxima e minima de uma peca }
function PartTemp(Run: TAnalysisRun; Part: Integer; out Lo, Hi: Double): Boolean;

implementation

function T(const S: string): string;
begin
  Result := SuiteTr(S);
end;

function PartTemp(Run: TAnalysisRun; Part: Integer; out Lo, Hi: Double): Boolean;
var
  E, K: Integer;
begin
  Lo := MaxDouble; Hi := -MaxDouble;
  for E := 0 to Run.Mesh.ElemCount - 1 do
    if Run.Mesh.Elems[E].Part = Part then
      for K := 0 to Run.Mesh.NodesPerElement - 1 do
      begin
        Lo := Min(Lo, Run.ThermalRes.T[Run.Mesh.Elems[E].N[K]]);
        Hi := Max(Hi, Run.ThermalRes.T[Run.Mesh.Elems[E].N[K]]);
      end;
  Result := Hi >= Lo;
end;

function Size(M: TFEMMesh): Double;
var
  I: Integer;
  Lo, Hi: TVector3;
begin
  if M.NodeCount = 0 then Exit(0);
  Lo := M.Nodes[0]; Hi := Lo;
  for I := 1 to M.NodeCount - 1 do
    with M.Nodes[I] do
    begin
      Lo.X := Min(Lo.X, X); Lo.Y := Min(Lo.Y, Y); Lo.Z := Min(Lo.Z, Z);
      Hi.X := Max(Hi.X, X); Hi.Y := Max(Hi.Y, Y); Hi.Z := Max(Hi.Z, Z);
    end;
  Result := MaxValue([Hi.X - Lo.X, Hi.Y - Lo.Y, Hi.Z - Lo.Z]);
end;

procedure ConcludeStrength(D: TStudyDoc; Run: TAnalysisRun);
var
  S: TStaticResult;
  L, W, Best, F: Double;
  I, K: Integer;
  V: TVector3;
begin
  S := Run.StaticRes;
  if S.MinSafety >= 1e30 then
    D.Finding(fmWarn, T('Não dá para dizer se a peça aguenta: falta a tensão de escoamento do material.'))
  else if S.MinSafety < 1 then
    D.Finding(fmBad, Format(T('A peça deforma de vez com esta carga: fator de segurança %s, abaixo de 1.'), [Sig4(S.MinSafety)]))
  else if S.MinSafety < 1.5 then
    D.Finding(fmWarn, Format(T('A peça aguenta, mas com pouca folga: fator de segurança %s. É comum pedir pelo menos 1,5.'), [Sig4(S.MinSafety)]))
  else
    D.Finding(fmOk, Format(T('A peça aguenta esta carga sem deformar de vez: fator de segurança %s.'), [Sig4(S.MinSafety)]));
  if (S.MaxVonMisesNode >= 0) and (S.MaxVonMisesNode < Run.Mesh.NodeCount) and (S.MaxVonMises > 0) then
  begin
    V := Run.Mesh.Nodes[S.MaxVonMisesNode];
    D.Finding(fmInfo, Format(T('O ponto mais exigido fica em X %s, Y %s, Z %s mm, com tensão de %s.'),
      [Sig4(V.X * 1000), Sig4(V.Y * 1000), Sig4(V.Z * 1000), FormatStress(S.MaxVonMises)]));
  end;
  L := Size(Run.Mesh);
  if L > 0 then
    D.Finding(fmInfo, Format(T('A peça se desloca no máximo %s, ou %s%% do tamanho dela.'), [FormatLength(S.MaxDisp), Sig2(100 * S.MaxDisp / L)]));
  if S.Ramp.Active then
  begin
    if S.Ramp.YieldFactor >= 0 then
      D.Finding(fmInfo, Format(T('Força em que começa a deformar de vez: %s.'), [FormatForce(S.Ramp.YieldFactor * S.Ramp.FinalForce)]));
    if S.Ramp.BreakFactor >= 0 then
      D.Finding(fmInfo, Format(T('Força estimada de ruptura: %s.'), [FormatForce(S.Ramp.BreakFactor * S.Ramp.FinalForce)]));
  end;
  { apoio mais exigido, e apoio que segura a peca para nao levantar }
  if (Run.Kind = akStatic) and Run.Study.HasForce and (Length(Run.Supports) > 0) then
  begin
    K := 0; Best := -1; W := VLength(S.Applied);
    for I := 0 to High(Run.Supports) do
    begin
      F := SupportForce(Run.Study, Run.Supports[I], 1);
      if Abs(F) > Best then begin Best := Abs(F); K := I; end;
    end;
    F := SupportForce(Run.Study, Run.Supports[K], 1);
    if Length(Run.Supports) > 1 then
      D.Finding(fmInfo, Format(T('O apoio mais exigido é %s, com %s.'), [Run.Supports[K].Name, FormatForce(Abs(F))]));
    for I := 0 to High(Run.Supports) do
      if SupportForce(Run.Study, Run.Supports[I], 1) < -1e-3 * W then
        D.Finding(fmWarn, Format(T('%s precisa segurar a peça para ela não levantar. Um apoio simples não faz isso.'), [Run.Supports[I].Name]));
  end;
  W := VLength(S.Applied);
  if W > 0 then
  begin
    F := 100 * VLength(VAdd(S.Applied, S.Reaction)) / W;
    if F < 0.01 then D.Finding(fmOk, T('Conferência do cálculo: as reações dos apoios equilibram as cargas, com diferença menor que 0,01%.'))
    else D.Finding(fmWarn, Format(T('Conferência do cálculo: as reações dos apoios e as cargas diferem %s%%.'), [Sig2(F)]));
  end;
end;

procedure ConcludeThermal(D: TStudyDoc; Run: TAnalysisRun; P: TPhysicsProject);
var
  I: Integer;
  Lo, Hi: Double;
begin
  for I := 0 to P.PartCount - 1 do
  begin
    if not PartTemp(Run, I, Lo, Hi) then Continue;
    with P.Part(I).Material do
      if MaxServiceTemperature <= 0 then
        D.Finding(fmInfo, Format(T('%s chega a %s °C.'), [P.Part(I).ID, Sig4(Hi)]))
      else if Hi > MaxServiceTemperature then
        D.Finding(fmBad, Format(T('%s chega a %s °C, acima do limite de uso do material (%s °C).'), [P.Part(I).ID, Sig4(Hi), Sig4(MaxServiceTemperature)]))
      else
        D.Finding(fmOk, Format(T('%s chega a %s °C, dentro do limite de uso do material (%s °C).'), [P.Part(I).ID, Sig4(Hi), Sig4(MaxServiceTemperature)]));
  end;
end;

procedure ConcludeModal(D: TStudyDoc; Run: TAnalysisRun);
const
  AX: array[0..2] of string = ('X', 'Y', 'Z');
var
  I, K, B: Integer;
begin
  if Length(Run.ModalRes.Freq) = 0 then Exit;
  if Run.ModalRes.Freq[0] < 0.1 then
    D.Finding(fmWarn, T('Há modo com frequência quase zero: a peça está solta ou mal presa.'))
  else
    D.Finding(fmInfo, Format(T('A primeira frequência natural é %s Hz. Um motor perto de %s rpm faria a peça vibrar forte.'),
      [Sig4(Run.ModalRes.Freq[0]), Sig4(60 * Run.ModalRes.Freq[0])]));
  if Length(Run.ModalRes.EffMass) > 0 then
    for K := 0 to 2 do
    begin
      B := 0;
      for I := 1 to High(Run.ModalRes.EffMass) do if Run.ModalRes.EffMass[I][K] > Run.ModalRes.EffMass[B][K] then B := I;
      if Run.ModalRes.EffMass[B][K] > 0.1 then
        D.Finding(fmInfo, Format(T('Vibração na direção %s: o modo %d (%s Hz) é o que mais conta, com %s%% da massa.'),
          [AX[K], B + 1, Sig4(Run.ModalRes.Freq[B]), Sig2(100 * Run.ModalRes.EffMass[B][K])]));
    end;
end;

procedure ConcludeFEM(D: TStudyDoc; Run: TAnalysisRun; P: TPhysicsProject);
begin
  if Run.Kind in [akStatic, akThermoMechanical] then ConcludeStrength(D, Run);
  if Run.Kind in [akThermal, akThermoMechanical] then ConcludeThermal(D, Run, P);
  if Run.Kind = akModal then ConcludeModal(D, Run);
  if Run.Convergence < 0 then
    D.Finding(fmWarn, T('A malha não foi conferida com outra: os números podem mudar.'))
  else if Run.Convergence > 0.05 then
    D.Finding(fmWarn, Format(T('O resultado muda %s%% de uma malha para outra. Use elementos menores.'), [Sig2(100 * Run.Convergence)]))
  else
    D.Finding(fmOk, Format(T('O resultado muda só %s%% de uma malha para outra.'), [Sig2(100 * Run.Convergence)]));
  if Run.Kind = akThermoMechanical then
    D.Finding(fmWarn, T('A tensão máxima não foi conferida com outra malha. Junto de uma fixação rígida, ela costuma sair maior que a real.'));
  if (Run.Kind = akStatic) and (Run.StressVariation > 0.05) then
    D.Finding(fmWarn, Format(T('A tensão máxima ainda muda %s%% com a malha: trate esse número como aproximado.'), [Sig2(100 * Run.StressVariation)]));
end;

procedure ConcludeCFD(D: TStudyDoc; C: TCFDSolver);
var
  F: Double;
begin
  F := VDot(C.Drag, C.S.FlowDir);
  D.Finding(fmInfo, Format(T('O fluido empurra a peça com %s, com coeficiente de arrasto %s ao ar livre.'), [FormatForce(F), Sig4(C.FreeDragCoefficient)]));
  D.Finding(fmInfo, Format(T('Potência para vencer esse arrasto a %s m/s: %s W.'), [Sig4(C.S.Speed), Sig4(Abs(F) * C.S.Speed)]));
  D.Finding(fmInfo, Format(T('A velocidade chega a %s m/s em volta da peça, %s vezes a de entrada.'), [Sig4(C.MaxSpeed), Sig4(C.MaxSpeed / Max(1e-9, C.S.Speed))]));
  if C.Converged then D.Finding(fmOk, T('O escoamento estabilizou antes do fim do cálculo.'))
  else D.Finding(fmWarn, T('O escoamento não estabilizou: os valores são a média dos últimos passos.'));
  if C.ReGrid < 0.5 * C.ReFisico then
    D.Finding(fmWarn, Format(T('A grade resolve Reynolds %s, e o real é %s: use a força e o coeficiente só como indicação.'), [Sig4(C.ReGrid), Sig4(C.ReFisico)]));
  if C.Blockage > 0.1 then
    D.Finding(fmWarn, Format(T('A peça ocupa %s%% da seção do túnel: alargue o túnel para medir melhor.'), [Sig2(100 * C.Blockage)]));
end;

procedure ConcludeDrag(D: TStudyDoc; Drag, Speed, Lift, Weight, Mach: Double);
begin
  D.Finding(fmInfo, Format(T('Arrasto de %s a %s m/s. Vencer esse arrasto gasta %s W.'), [FormatForce(Drag), Sig4(Speed), Sig4(Drag * Abs(Speed))]));
  D.Finding(fmInfo, T('Com o dobro da velocidade, o arrasto fica 4 vezes maior e a potência, 8 vezes.'));
  if Abs(Lift - Weight) <= 0.01 * Weight then D.Finding(fmInfo, T('O empuxo é igual ao peso: o corpo fica parado no meio do fluido.'))
  else if Lift > Weight then D.Finding(fmInfo, Format(T('O empuxo (%s) é maior que o peso (%s): o corpo sobe.'), [FormatForce(Lift), FormatForce(Weight)]))
  else D.Finding(fmInfo, Format(T('O empuxo (%s) é menor que o peso (%s): o corpo desce.'), [FormatForce(Lift), FormatForce(Weight)]));
  if Mach > 0.3 then
    D.Finding(fmWarn, Format(T('Mach %s: acima de 0,3 o ar se comprime, e esta conta deixa de valer.'), [Sig4(Mach)]));
end;

procedure ConcludeFloat(D: TStudyDoc; const F: TFlotation; const C: THeelCurve);
var
  I, B: Integer;
  A: Double;
begin
  if not F.Ok then begin D.Finding(fmBad, F.Message); Exit; end;
  D.Finding(fmOk, Format(T('Flutua, com %s de casco dentro da água.'), [FormatLength(F.Draft)]));
  if F.GM > 0 then D.Finding(fmOk, Format(T('Fica em pé: depois de um balanço pequeno, volta sozinho (GM de %s).'), [FormatLength(F.GM)]))
  else D.Finding(fmBad, Format(T('Não fica em pé nesta posição: tomba para um lado (GM de %s).'), [FormatLength(F.GM)]));
  if Length(C) = 0 then Exit;
  B := 0;
  for I := 1 to High(C) do if C[I].GZ > C[B].GZ then B := I;
  if C[B].GZ > 0 then
    D.Finding(fmInfo, Format(T('A maior força para endireitar aparece a %s graus de inclinação.'), [Sig4(C[B].Angle)]));
  A := VanishingAngle(C);
  if (A > 0) and (F.GM > 0) then
    D.Finding(fmInfo, Format(T('Inclinado mais de %s graus, ele vira.'), [Sig4(A)]));
end;

procedure ConcludeLife(D: TStudyDoc; const R: TLifeResult; Horizon: Double);

  function Years(Y: Double): string;
  begin
    if Y < 1 then Result := Format(T('%s dias'), [Sig4(Y * 365.25)]) else Result := Format(T('%s anos'), [Sig4(Y)]);
  end;

  function Endless(Y: Double): Boolean;
  begin
    Result := IsInfinite(Y) or (Y > 1e6);
  end;

begin
  if R.SafetyStatic < 1 then
    D.Finding(fmBad, Format(T('A tensão máxima já passa do escoamento com a peça nova: fator de segurança %s.'), [Sig4(R.SafetyStatic)]));
  if R.SafetyStatic >= 1 then
    D.Finding(fmInfo, Format(T('Com a peça nova, o fator de segurança é %s.'), [Sig4(R.SafetyStatic)]));
  if Endless(R.LifeYears) then
    D.Finding(fmOk, Format(T('Pelo modelo, a peça passa do prazo de %s anos sem falhar.'), [Sig4(Horizon)]))
  else if R.LifeYears >= Horizon then
    D.Finding(fmOk, Format(T('A vida estimada é de %s, mais que o prazo de %s anos.'), [Years(R.LifeYears), Sig4(Horizon)]))
  else
    D.Finding(fmBad, Format(T('A vida estimada é de %s, menos que o prazo de %s anos.'), [Years(R.LifeYears), Sig4(Horizon)]));
  if not Endless(R.LifeYears) then
  begin
    if Endless(R.FatigueYears) then
      D.Finding(fmInfo, T('Quem limita a vida é a corrosão: só com a carga repetida, a peça não falharia.'))
    else if R.LifeYears < 0.95 * R.FatigueYears then
      D.Finding(fmInfo, Format(T('Sem corrosão, a vida seria de %s.'), [Years(R.FatigueYears)]))
    else
      D.Finding(fmInfo, T('Quem limita a vida é a carga repetida: a corrosão quase não muda o resultado.'));
  end;
end;

procedure ConcludeMotor(D: TStudyDoc; const M: TMotorNumbers);
var
  E: Double;
begin
  if M.SetPoint <> 0 then
  begin
    E := 100 * Abs(M.Speed - M.SetPoint) / Abs(M.SetPoint);
    if E <= 2 then
      D.Finding(fmOk, Format(T('O motor atinge a velocidade pedida: %s de %s rad/s.'), [Sig4(M.Speed), Sig4(M.SetPoint)]))
    else
      D.Finding(fmWarn, Format(T('Ao fim de %s s o motor está a %s%% da velocidade pedida: %s de %s rad/s.'),
        [Sig4(M.Seconds), Sig2(E), Sig4(M.Speed), Sig4(M.SetPoint)]));
  end;
  if M.PeakCurrent >= 0.99 * M.LimitCurrent then
    D.Finding(fmWarn, Format(T('A corrente bate no limite da fonte (%s A).'), [Sig4(M.LimitCurrent)]))
  else
    D.Finding(fmOk, Format(T('A maior corrente é %s A, abaixo do limite da fonte (%s A).'), [Sig4(M.PeakCurrent), Sig4(M.LimitCurrent)]));
  if M.PWM > 0.98 then D.Finding(fmWarn, T('O controle está no máximo: não sobra tensão para acelerar mais.'));
  if M.Heating then
    D.Finding(fmWarn, Format(T('O motor vai de %s a %s °C e ainda está esquentando: rode por mais tempo para achar a temperatura final.'), [Sig4(M.TempStart), Sig4(M.Temp)]))
  else
    D.Finding(fmInfo, Format(T('A temperatura do motor fica em %s °C.'), [Sig4(M.Temp)]));
end;

procedure ConcludeCNC(D: TStudyDoc; const R: TCNCProgramResult);
begin
  if R.Errors > 0 then
    D.Finding(fmBad, Format(T('O programa tem %d erros nesta máquina. Corrija antes de usar.'), [R.Errors]))
  else if R.Moves = 0 then
    D.Finding(fmWarn, T('O programa não tem movimento.'))
  else
    D.Finding(fmOk, T('O programa cabe no curso, na velocidade e no torque desta máquina.'));
  if R.Warnings > 0 then D.Finding(fmWarn, Format(T('Há %d avisos para conferir.'), [R.Warnings]));
  if R.Moves > 0 then
    D.Finding(fmInfo, Format(T('Tempo estimado: %d min %d s, com %s mm de corte e %s mm de movimento rápido.'),
      [Trunc(R.TotalTime) div 60, Trunc(R.TotalTime) mod 60, Sig4(R.CutLength), Sig4(R.RapidLength)]));
end;

procedure ConcludeBoard(D: TStudyDoc; const F: TBoardFindings; Seconds: Double);
var
  I, E, W: Integer;
begin
  E := 0; W := 0;
  for I := 0 to High(F) do
    if F[I].Level = multiphysics_board.flError then Inc(E) else if F[I].Level = multiphysics_board.flWarning then Inc(W);
  if E > 0 then D.Finding(fmBad, Format(T('A placa tem %d erros de ligação.'), [E]))
  else D.Finding(fmOk, T('Nenhum erro de ligação encontrado na placa.'));
  if W > 0 then D.Finding(fmWarn, Format(T('Há %d avisos para conferir.'), [W]));
  if Seconds > 0 then D.Finding(fmInfo, Format(T('O programa rodou %s s na placa simulada.'), [Sig4(Seconds)]))
  else D.Finding(fmWarn, T('O programa não foi rodado: só as ligações foram conferidas.'));
end;

procedure ConcludeAxis(D: TStudyDoc; const R: TAIAxisResult; const M: TAIAxisCommand; Margin, TrySpeed: Double);
begin
  if R.Stalled then
    D.Finding(fmBad, Format(T('O motor perde passo aos %s s: falta torque para este movimento.'), [Sig4(R.StallTimeS)]))
  else if R.LimitReached then
    D.Finding(fmBad, Format(T('O eixo bate no fim de curso aos %s s.'), [Sig4(R.LimitTimeS)]))
  else if Margin < 0.3 then
    D.Finding(fmWarn, Format(T('O movimento termina, mas sobra só %s%% de torque. É comum deixar 30%% ou mais.'), [Sig2(100 * Margin)]))
  else
    D.Finding(fmOk, Format(T('O movimento termina sem perder passo, com %s%% de torque sobrando.'), [Sig2(100 * Margin)]));
  if R.LoadMayFall then D.Finding(fmBad, T('A carga pode cair com o motor parado: falta torque para segurar.'));
  if Length(R.Samples) > 0 then
    D.Finding(fmInfo, Format(T('Posição final: %s mm de %s mm pedidos, com %d passos perdidos.'),
      [Sig4(1000 * R.Samples[High(R.Samples)].ActualM), Sig4(1000 * M.TargetM), R.LostSteps]));
  if TrySpeed > 0 then D.Finding(fmInfo, Format(T('Com %s mm/s, o mesmo movimento termina sem perder passo.'), [Sig4(1000 * TrySpeed)]));
  if R.UsesEstimatedCurve then D.Finding(fmWarn, T('A curva de torque é estimada. Use a do fabricante para decidir.'));
end;

procedure StudyLimits(D: TStudyDoc; Kind: TTestKind);

  procedure L(const S: string);
  begin
    D.Finding(fmInfo, T(S));
  end;

begin
  case Kind of
    tkStatic, tkContact, tkThermoMech:
      begin
        L('Cálculo linear: material elástico e deslocamentos pequenos. Depois do escoamento, a peça real se comporta de outro jeito.');
        L('Não considera impacto, fadiga, flambagem, trincas nem defeitos do material.');
        L('Os dados do material são os informados no teste. Confira na ficha do fornecedor.');
      end;
    tkThermal:
      begin
        L('Regime permanente: mostra a temperatura final, e não o tempo até chegar nela.');
        L('Propriedades do material iguais em qualquer temperatura, sem radiação.');
      end;
    tkModal:
      begin
        L('Vibração livre, sem amortecimento: mostra em que frequência a peça vibra, e não com que tamanho.');
        L('A forma do modo não tem escala: compare as regiões entre si, e não em mm.');
      end;
    tkLife:
      begin
        L('Curva de fadiga e taxa de corrosão estimadas. A vida real pode ser várias vezes maior ou menor.');
        L('Não considera corrosão localizada, trinca já existente, solda nem temperatura alta.');
      end;
    tkCFD:
      begin
        L('Escoamento sem compressão, com modelo simples de turbulência e grade regular: serve para comparar formas e ver o caminho do fluido.');
        L('A força e o coeficiente de arrasto precisam de ensaio em túnel para decidir um projeto.');
      end;
    tkDrag:
      begin
        L('Conta com um coeficiente de arrasto só, informado no teste. Ele muda com a forma, a posição e a velocidade.');
        L('Não considera sustentação, ondas nem outro corpo por perto.');
      end;
    tkFloat:
      begin
        L('Água parada, casco fechado e carga que não se mexe.');
        L('Não considera ondas, vento, água dentro do casco nem gente andando a bordo.');
      end;
    tkMotor:
      begin
        L('Modelo reduzido do motor DC: uma temperatura só, sem desgaste nem saturação do ímã.');
        L('Os dados do motor são os informados no teste. Confira na ficha do fabricante.');
      end;
    tkCNC:
      begin
        L('Confere curso, velocidade e torque pelos dados informados. Não vê colisão com a peça, a morsa ou a ferramenta.');
        L('Só cálculo: nada foi enviado para a máquina.');
      end;
    tkBoard:
      begin
        L('Componentes simplificados: não considera ruído, interferência, trilha longa nem aquecimento.');
        L('Simulação: a placa real não foi ligada.');
      end;
    tkNetlist:
      begin
        L('Componentes ideais, com os parâmetros da netlist. Não considera tolerância, temperatura nem o desenho da placa.');
      end;
    tkVirtualAxis:
      begin
        L('Não simula ressonância, corrente, elasticidade ou temperatura.');
        L('Atrito e inércia são os informados no teste.');
      end;
  end;
  L('Resultado de simulação: não substitui ensaio, norma nem a avaliação de um responsável técnico.');
end;

end.
