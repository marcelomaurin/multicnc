program test_multiproject_states;

{ Fase 4 (nucleo usado pela tela): exemplo do motor (Demo) e regras de
  mudanca de estado do Quadro (PJ-L06, sem a parte de artefato da fase 5). }

{$mode objfpc}{$H+}

uses
  Classes, SysUtils, aicpmscheduler, multiproject_types, multiproject_document,
  multiproject_graph, multiproject_schedule, multiproject_states, multiproject_examples, multiproject_json, multiproject_rules, multiproject_ai_contract, multiproject_templates;

var
  Passed, Failed: Integer;

procedure Check(Cond: Boolean; const What: string);
begin
  if Cond then Inc(Passed)
  else
  begin
    Inc(Failed);
    Writeln('FALHOU: ', What);
  end;
end;

procedure TestExample;
var P: TPJProject; Sc: TPJSchedule;
begin
  P := TPJProject.Create;
  Sc := TPJSchedule.Create(P);
  try
    BuildMotorExample(P);
    Check((P.Count = 17) and (P.LinkCount = 17), Format('exemplo: %d tarefas e %d vinculos', [P.Count, P.LinkCount]));
    Check(ErrorCount(P.Validate) = 0, 'exemplo sem erros de validacao');
    Check(not P.CanUndo and not P.Modified, 'exemplo abre limpo');
    Check(Sc.Compute, 'exemplo calculado: ' + Sc.Error);
    Check(Abs(Sc.ProjectFinish - (EncodeDate(2026, 11, 3) + EncodeTime(10, 0, 0, 0))) < 1 / 1440,
      'exemplo termina 03/11 10:00: ' + FormatDateTime('dd/mm hh:nn', Sc.ProjectFinish));
    Check(Sc.CriticalIds = 'T-0005,T-0006,T-0007,M-0008,T-0011,T-0014,T-0015,T-0016,M-0017',
      'caminho critico do exemplo: ' + Sc.CriticalIds);
    Check(Length(TaskChains(P)) = 1, 'uma cadeia');
    Check(P.FindTask('T-0002').TechValue('material') = 'PETG', 'especificacao tecnica do exemplo');
  finally
    Sc.Free;
    P.Free;
  end;
end;

procedure TestStates;
var P: TPJProject; Why: string; T: TPJTask; I: Integer;
begin
  P := TPJProject.Create;
  try
    BuildMotorExample(P);
    Check(not SetTaskState(P, 'T-0003', tsDone, Why), 'peca sem artefato nao conclui');
    for I := 0 to P.Count-1 do
    begin
      P[I].Artifact.Hash := 'fixture-verificada'; P[I].Artifact.Status := 'valid';
    end;
    Check(not SetTaskState(P, 'T-0006', tsInProgress, Why) and (Pos('T-0002', Why) > 0),
      'montagem espera as pecas: ' + Why);
    Check(not SetTaskState(P, 'T-0001', tsDone, Why) and (Pos('resumo', Why) > 0), 'resumo nao muda pelo quadro');
    Check(SetTaskState(P, 'T-0003', tsInProgress, Why), 'peca sem predecessora entra em andamento: ' + Why);
    Check(P.FindTask('T-0003').State = tsInProgress, 'estado aplicado');
    Check(P.UndoDescription = 'Alterar estado', 'estado entra no desfazer');
    Check(not SetTaskState(P, 'T-0002', tsDone, Why) and (Pos('criterio', Why) > 0), 'criterio pendente impede concluir: ' + Why);
    T := P.FindTask('T-0002');
    T.FuncSpec[0].State := csPassed;
    Check(SetTaskState(P, 'T-0002', tsDone, Why), 'criterio aprovado conclui: ' + Why);
    Check(SetTaskState(P, 'T-0003', tsDone, Why) and SetTaskState(P, 'T-0004', tsCancelled, Why), 'eixo concluido, base cancelada');
    Check(not SetTaskState(P, 'T-0006', tsInProgress, Why) and (Pos('T-0005', Why) > 0) and (Pos('T-0004', Why) = 0),
      'cancelada nao bloqueia; falta so o driver: ' + Why);
    P.FindTask('T-0005').FuncSpec[0].State := csWaived;
    Check(SetTaskState(P, 'T-0005', tsDone, Why) and SetTaskState(P, 'T-0006', tsInProgress, Why), 'montagem libera: ' + Why);
    Check(SetTaskState(P, 'T-0006', tsPlanned, Why), 'voltar para planejada e livre');
    Check(not SetTaskState(P, 'T-9999', tsDone, Why), 'tarefa inexistente');
  finally
    P.Free;
  end;
end;

procedure TestDecisionLock;
var P, Q, M: TPJProject; Why, Id, Before: string; Raised: Boolean; N: Integer; S: TPJTask;
begin
  P := TPJProject.Create; Q := TPJProject.Create; M := TPJProject.Create;
  try
    BuildMotorExample(P);
    { manual: a duvida so avisa }
    N := Length(P.Validate);
    Id := P.AddDecision('Qual a temperatura maxima?', 'Marcelo', 'T-0002', Why);
    Check(Id = 'D-0001', 'duvida registrada: ' + Why);
    Check(P.UndoDescription = 'Registrar duvida', 'registrar entra no desfazer');
    Check(Length(P.Validate) = N + 1, 'duvida aberta vira aviso');
    Check((P.DecisionLock = '') and SetTaskState(P, 'T-0003', tsInProgress, Why), 'manual nao trava: ' + Why);
    { assistido: a mesma duvida para o projeto inteiro }
    P.Mode := pmAssisted;
    Check(Pos('D-0001', P.DecisionLock) > 0, 'assistido trava e diz a duvida');
    Check(not SetTaskState(P, 'T-0004', tsInProgress, Why) and (Pos('D-0001', Why) > 0), 'outra tarefa tambem nao inicia: ' + Why);
    Check(not SetTaskState(P, 'T-0003', tsReview, Why) and (Pos('D-0001', Why) > 0), 'em andamento nao vai para revisao');
    Check(CanSetState(P, 'T-0003', tsInProgress, Why), 'regravar o mesmo estado e livre');
    Check(SetTaskState(P, 'T-0003', tsPlanned, Why), 'voltar para planejada e livre');
    Before := ProjectToJSONText(P);
    Check((PJGenerateSuggestions(P, Why) = -1) and (Pos('D-0001', Why) > 0), 'regras nao geram tarefas');
    S := P.AddTask('', tkGeneral, 'Sugestao', 'Sugestao'); S.State := tsSuggested; Before := ProjectToJSONText(P);
    Check(not PJDecideSuggestions(P, [S.Id], True, Why) and (Pos('D-0001', Why) > 0), 'nao aceita sugestao');
    Check((PJImportAIPlan(P, '{}', 'teste', Why) = -1) and (Pos('D-0001', Why) > 0), 'nao importa plano da IA');
    Check(ProjectToJSONText(P) = Before, 'nada mudou no projeto travado');
    Check(PJDecideSuggestions(P, [S.Id], False, Why), 'recusar sugestao e livre: ' + Why);
    { gravar e reabrir nao solta a trava }
    ProjectFromJSONText(Q, ProjectToJSONText(P));
    Check((Q.Decisions.Count = 1) and (Q.DecisionLock = P.DecisionLock), 'trava volta do arquivo');
    { arquivo ruim nao mexe no documento aberto }
    Raised := False; Before := ProjectToJSONText(Q);
    try
      ProjectFromJSONText(Q, '{"schema_version":1,"format":"MultiProject","decisions":[{"id":"D-1","state":"talvez"}]}');
    except on E: EPJFormat do Raised := Pos('decisions', E.Message) > 0; end;
    Check(Raised and (ProjectToJSONText(Q) = Before), 'decisao invalida recusa o arquivo inteiro');
    { modelo com duvida cria projeto limpo }
    PJCreateFromTemplate(M, P);
    Check((M.Decisions.Count = 0) and (P.Decisions.Count = 1), 'modelo nao leva as duvidas');
    { resolver libera; desfazer trava de novo }
    Check(not P.ResolveDecision(Id, '60 C', '', '', Why) and (P.DecisionLock <> ''), 'sem aprovador continua parado');
    Check((P.AddDecision('Outra', '', '', Why) = 'D-0002') and P.ResolveDecision(Id, '60 C', 'Ficha', 'Marcelo', Why) and
      (Pos('D-0002', P.DecisionLock) > 0) and (Pos('D-0001', P.DecisionLock) = 0), 'falta a segunda duvida');
    Check(P.ResolveDecision('D-0002', 'Sim', '', 'Marcelo', Why) and (P.DecisionLock = ''), 'todas resolvidas liberam');
    Check(SetTaskState(P, 'T-0003', tsInProgress, Why), 'tarefa anda depois de liberar: ' + Why);
    P.Undo; P.Undo;
    Check(Pos('D-0002', P.DecisionLock) > 0, 'desfazer a resposta trava de novo');
    Check((P.AddDecision('x', '', 'T-9999', Why) = '') and (Pos('T-9999', Why) > 0), 'tarefa inexistente recusada');
  finally P.Free; Q.Free; M.Free; end;
end;

begin
  Passed := 0; Failed := 0;
  TestExample;
  TestStates;
  TestDecisionLock;
  if Failed = 0 then
    Writeln(Format('PASS: %d checks (exemplo do motor, estados do quadro, duvidas e bloqueio)', [Passed]))
  else
  begin
    Writeln(Format('FAIL: %d de %d checks', [Failed, Passed + Failed]));
    Halt(1);
  end;
end.
