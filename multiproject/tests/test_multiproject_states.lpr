program test_multiproject_states;

{ Fase 4 (nucleo usado pela tela): exemplo do motor (Demo) e regras de
  mudanca de estado do Quadro (PJ-L06, sem a parte de artefato da fase 5). }

{$mode objfpc}{$H+}

{ cwstring: sem ela, programa sem janela no Linux rele em dobro os acentos do JSON }
uses {$IFDEF UNIX}cwstring,{$ENDIF}
  Classes, SysUtils, aicpmscheduler, multiproject_types, multiproject_document,
  multiproject_graph, multiproject_schedule, multiproject_states, multiproject_examples, multiproject_json, multiproject_rules, multiproject_ai_contract, multiproject_templates, multiproject_review, aireviewcycle, aifeasibilitylog, multiproject_feasibility, aitextpack, aisurvey, fpjson, multiproject_analyst, multiproject_projectdoc, multiproject_approval;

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
    Check(not SetTaskState(P, 'T-0002', tsDone, Why) and (Pos('critério', Why) > 0), 'criterio pendente impede concluir: ' + Why);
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

function Opinion(V: TAIFeasibility; const Alt, Accepted: string): TAIFeasibilityOpinion;
begin
  Result := Default(TAIFeasibilityOpinion);
  Result.Verdict := V; Result.Reasons := 'razoes'; Result.Alternatives := Alt;
  Result.AssessedBy := 'Marcelo'; Result.AcceptedBy := Accepted;
end;

{ os testes de duvida e revisao partem de um escopo ja aceito }
{ MA07: a producao tambem espera a documentacao confirmada }
procedure Document(P: TPJProject);
var Why: string;
begin
  Check(P.DocumentLock <> '', 'sem documentacao, para');
  Why := PJWriteDoc(P);
  Check((Why = '') and PJConfirmDoc(P, 'Marcelo', Why), 'documentacao: ' + Why);
  { MA08: e a escolha sobre a aprovacao }
  Check(P.DecisionLock = P.ApprovalLock, 'documentado, so falta a aprovacao: ' + P.DecisionLock);
  Check((P.ApprovalLock = '') or PJWaiveApproval(P, Why), 'dispensar: ' + Why);
end;

procedure FillSurvey(P: TPJProject);
var Why: string; I: Integer;
begin
  Check((P.Decisions.OpenCount > 0) or (Pos('falta saber "O que vai ser feito"', P.DecisionLock) > 0), 'sem levantamento o assistido fica parado: ' + P.DecisionLock);
  for I := 0 to P.Survey.Count - 1 do P.Survey.SetItem(P.Survey[I].Id, assAnswered, 'x', '', 'x', -1, Now, Why);
  Check((P.Decisions.OpenCount > 0) or (Pos('confirmar o entendimento', P.DecisionLock) > 0), 'respondido nao basta: falta a pessoa confirmar');
  Check(P.Survey.Confirm(Now, Why) and (P.SurveyLock = ''), 'entendimento confirmado');
end;

procedure ClearScope(P: TPJProject);
var Why: string;
begin
  FillSurvey(P);
  Check(P.AddFeasibility(Opinion(afvViable, '', 'Marcelo'), Why) <> '', 'escopo aceito: ' + Why);
end;

procedure TestAnalyst;
const
  BASE = '{"format":"MultiProject.AIAnalyst","schema_version":1,"message":"%s","objective":%s,"doubts":[%s]}';
  OBJ = '{"short":"Bomba de 24 V","long":"","scope":"Uma unidade","success":["10 L/min a 1 m","Nao vaza"]}';
var P, Q: TPJProject; R: TPJAnalystReply; Why, Before: string; I: Integer;
begin
  P := TPJProject.Create; Q := TPJProject.Create;
  try
    P.Mode := pmAssisted; P.ObjectiveLong := 'Texto da pessoa';
    SetLength(P.ObjectiveSuccess, 1);
    P.ObjectiveSuccess[0].Id := 'OK-1'; P.ObjectiveSuccess[0].Text := 'Nao vaza'; P.ObjectiveSuccess[0].State := csPassed;
    Before := ProjectToJSONText(P);
    Check(PJParseAnalyst('Ola! ' + Format(BASE, ['Qual a tensao?', 'null', '']), R, Why) and not R.HasObjective and
      (R.Message = 'Qual a tensao?'), 'so pergunta: ' + Why);
    Check(not PJApplyAnalystObjective(P, R, Why), 'sem proposta nada a usar');
    Check(PJParseAnalyst(Format(BASE, ['Proponho', OBJ, '"Agua ou oleo?"']), R, Why) and R.HasObjective and
      (Length(R.Success) = 2) and (Length(R.Doubts) = 1), 'le proposta e duvida: ' + Why);
    Check(ProjectToJSONText(P) = Before, 'ler a resposta nao muda o projeto');
    Check(PJApplyAnalystObjective(P, R, Why) and (P.ObjectiveShort = 'Bomba de 24 V') and (P.ObjectiveScope = 'Uma unidade'), 'usa a proposta');
    Check(P.ObjectiveLong = 'Texto da pessoa', 'campo vazio nao apaga o que a pessoa escreveu');
    Check((P.ObjectiveSuccess[1].State = csPassed) and (P.ObjectiveSuccess[0].State = csPending) and
      (P.ObjectiveSuccess[1].Id = 'OK-2'), 'criterio igual mantem o estado');
    Check(P.UndoDescription = 'Usar o objetivo do analista', 'um passo de desfazer');
    P.AddFeasibility(Opinion(afvViable, '', 'M'), Why);
    R.ShortText := 'Bomba de 48 V'; PJApplyAnalystObjective(P, R, Why);
    Check(Pos('mudou', P.FeasibilityLock) > 0, 'objetivo novo derruba o parecer');
    Check((PJAddAnalystDoubts(P, R) = 1) and (PJAddAnalystDoubts(P, R) = 0) and (P.Decisions.OpenCount = 1), 'duvida entra uma vez so');
    PJAddAnalystTurn(P, 'Quero uma bomba "forte"', 'Qual a vazao?');
    Check((P.Conversation.Count = 2) and (Pos('Você: Quero', PJConversationText(P)) = 1), 'conversa guardada');
    ProjectFromJSONText(Q, ProjectToJSONText(P));
    Check(PJConversationText(Q) = PJConversationText(P), 'conversa volta do arquivo');
    P.Undo; Check(P.Conversation.Count = 0, 'desfazer tira pergunta e resposta juntas');
    PJAddAnalystTurn(P, 'primeira fala antiga', 'ok');
    for I := 1 to 40 do PJAddAnalystTurn(P, StringOfChar('x', 1000), 'certo');
    Before := PJAnalystPrompt(P, 'e agora?');
    Check((Length(Before) < PJ_ANALYST_CONTEXT + 12000) and (Pos('primeira fala antiga', Before) = 0) and
      (Pos('e agora?', Before) > 0) and (Pos('Bomba de 48 V', Before) > 0), 'pedido limitado leva objetivo e fala nova');
    Check(not PJParseAnalyst(Format(BASE, ['', 'null', '']), R, Why), 'sem mensagem recusado');
    Check(not PJParseAnalyst(Format(BASE, ['x', '{"long":"y"}', '']), R, Why), 'proposta sem descricao curta recusada');
    Check(not PJParseAnalyst('{"format":"Outro","schema_version":1,"message":"x"}', R, Why) and
      not PJParseAnalyst('oi', R, Why), 'fora do contrato recusado');
    PJCreateFromTemplate(Q, P); Check(Q.Conversation.Count = 0, 'modelo nao leva a conversa');
  finally P.Free; Q.Free; end;
end;

{ da conversa vazia ao "Esta certo", com respostas gravadas de uma IA de mentira }
procedure TestSurvey;
const
  V2 = '{"format":"MultiProject.AIAnalyst","schema_version":2,"message":"%s","survey_updates":[%s],"new_items":[%s],"requirements":[%s],' +
    '"asking":[%s],"quick_replies":["Uns 200 mm"],"objective":null,"doubts":[]}';
var P, Q: TPJProject; R: TPJAnalystReply; W: TPJSurveyUpdates; Why, A, FN, Before: string; I, N: Integer; J: TJSONObject;

  function Up(const AItem, AState, AValue, AQuote, ABasis: string): string;
  begin
    Result := Format('{"item":"%s","state":"%s","value":"%s","quote":"%s","basis":"%s"}', [AItem, AState, AValue, AQuote, ABasis]);
  end;

  function Turn(const AUser, AUpdates, ANew, AReqs, AAsk: string): Boolean;
  begin
    Result := PJParseAnalyst(Format(V2, ['ok', AUpdates, ANew, AReqs, AAsk]), R, Why, PJAnalystContext(P, AUser));
    if Result then PJApplyAnalystTurn(P, AUser, R, W);
  end;

begin
  P := TPJProject.Create; Q := TPJProject.Create;
  FN := GetTempFileName('', 'pjv') + '.mproj';
  try
    Check(Pos('"survey"', ProjectToJSONText(P)) = 0, 'projeto manual continua com o arquivo de sempre');
    P.Mode := pmAssisted;
    Check((P.Survey.Count = 23) and (P.Survey.FirstOpen = 0), 'os assuntos de sempre');
    { cinco caminhos param, com o nome do item }
    A := 'O que vai ser feito';
    Check(Pos(A, P.DecisionLock) > 0, 'o bloqueio diz o que falta: ' + P.DecisionLock);
    Check((PJGenerateSuggestions(P, Why, FN) < 0) and (Pos(A, Why) > 0), 'regras paradas: ' + Why);
    P.AddTask('', tkGeneral, 'Peca', '');
    Check(not CanSetState(P, P[0].Id, tsInProgress, Why) and (Pos(A, Why) > 0), 'tarefa nao avanca: ' + Why);
    P.Undo;
    Before := ProjectToJSONText(P);
    { a IA so anota o que a pessoa disse }
    Check(not Turn('Quero um braço para tampinhas', Up('purpose', 'answered', 'Pegar tampinhas', 'quero um guindaste', ''), '', '', ''), 'trecho inventado');
    Check((Pos('guindaste', Why) > 0) and (P.Conversation.Count = 0), 'recusa com o motivo, sem mudar nada: ' + Why);
    Check(not Turn('oi', Up('purpose', 'answered', 'x', '', ''), '', '', ''), 'resposta sem trecho');
    Check(not Turn('oi', Up('nada', 'answered', 'x', 'oi', ''), '', '', ''), 'assunto desconhecido');
    Check(not Turn('oi', Up('purpose', 'not_applicable', '', '', 'acho'), '', '', ''), 'obrigatorio nao sai sem a fala');
    Check(not Turn('oi', Up('purpose', 'talvez', 'x', 'oi', ''), '', '', ''), 'estado que nao existe');
    Check(PJParseAnalyst(Format(V2, ['ok', Up('purpose', 'asking', 'x', 'oi', ''), '', '', '']), R, Why, PJAnalystContext(P, 'oi')) and (R.Updates = nil), 'estado que a IA nao pode dar nao anota nem recusa o resto: ' + Why);
    Check(not Turn('oi', '', '', '', '"users","place","sizes"'), 'no maximo duas perguntas');
    Check(not PJParseAnalyst(Format(V2, ['ok', Up('purpose', 'answered', 'x', 'oi', ''), '', '', '']), R, Why), 'sem as falas nada e aceito');
    Check(Turn('Quero um braço que pegue uma tampinha, com uns 200 mm de alcance',
      Up('purpose', 'answered', 'Pegar tampinhas', 'pegue uma tampinha', '') + ',' + Up('reach', 'answered', '200 mm', 'uns 200 MM', ''),
      '{"id":"reach","group":"spec","caption":"Alcance"}', '{"text":"Alcança 200 mm","check":"régua","item":"reach"}', '"users"'), 'anota: ' + Why);
    N := P.Survey.IndexOf('reach');
    Check((P.Survey.ResolvedCount = 2) and (P.Survey[N].Value = '200 mm') and (P.Survey[N].Turn = 1) and (P.Survey.RequirementCount = 1), 'item proprio, resposta e requisito');
    Check((P.Survey[P.Survey.IndexOf('users')].State = assAsking) and (R.Quick[0] = 'Uns 200 mm'), 'perguntando agora');
    Check(PJFindQuote(P, P.Survey[N].Quote) = 0, 'de onde veio');
    P.Undo; Check(ProjectToJSONText(P) = Before, 'conversa e anotacoes num passo de desfazer'); P.Redo;
    Check(PJParseAnalyst(StringReplace(Format(V2, ['ok', '', '', '', '']), '"doubts":[]', '"doubts":["Cabe?",{"question":"Alargar ou trocar?","options":[{"answer":"Alargar","effect":"refaz 1"}]}]', []), R, Why) and
      (Length(R.Doubts) = 2) and (Length(R.DoubtOptions[1]) = 1) and (PJAddAnalystDoubts(P, R) = 2) and (P.Decisions[1].Options[0].Effect = 'refaz 1'), 'duvida com saidas: ' + Why);
    P.Undo;
    Check(not PJParseAnalyst(StringReplace(Format(V2, ['ok', '', '', '', '']), '"doubts":[]', '"doubts":[{"question":"x","options":[{"answer":"a"}]}]', []), R, Why), 'saida sem o que muda e recusada');
    { trocar o que ja foi dito por palavra antiga, ou por conta do analista, espera o sim }
    Check(Turn('Hum', Up('reach', 'answered', '20 cm', 'uns 200 mm', ''), '', '', '"looks"') and (Length(W) = 1) and
      (P.Survey[P.Survey.IndexOf('reach')].Value = '200 mm'), 'troca de resposta espera');
    Check(PJAcceptUpdate(P, W[0], R, Why) and (P.Survey[P.Survey.IndexOf('reach')].Value = '20 cm'), 'troca aceita');
    P.Undo; P.Undo;
    { o valor novo esta na fala de agora: vale, sem perguntar se e para usar }
    Check(Turn('Pensando melhor, 300 mm', Up('reach', 'answered', '300 mm', '300 mm', ''), '', '', '"looks"') and (Length(W) = 0) and
      (P.Survey[P.Survey.IndexOf('reach')].Value = '300 mm'), 'a pessoa acabou de dizer: vale');
    Check((P.Survey.Requirements[0].State = arqReplaced) and (P.Survey.Requirements[1].Text = 'Alcança 300 mm'), 'o requisito acompanha');
    { escolha do analista: entra marcada como dele, sem um clique para cada uma }
    Check(Turn('Não sei o peso', Up('load', 'estimated', '3 g', '', 'tampinha comum'), '', '', '"place"') and (Length(W) = 0) and
      (P.Survey[P.Survey.IndexOf('load')].State = assEstimated), 'escolha do analista fica marcada como dele');
    Check(Turn('Pesa 5 g', Up('load', 'answered', '5 g', 'Pesa 5 g', ''), '', '', '"looks"') and (Length(W) = 0) and (P.Survey[P.Survey.IndexOf('load')].Value = '5 g'), 'a pessoa corrige a escolha dele sem outro clique');
    Check(Turn('Tanto faz', Up('load', 'estimated', '3 g', '', 'tampinha comum'), '', '', '"place"') and (Length(W) = 1) and (P.Survey[P.Survey.IndexOf('load')].Value = '5 g'), 'escolha dele nao passa por cima da pessoa');
    P.Undo; P.Undo;
    { corrigir: item e requisito num desfazer }
    Before := ProjectToJSONText(P);
    Check(PJCorrectItem(P, 'reach', '250 mm', Why) and (P.Survey.Requirements[2].Text = 'Alcança 250 mm'), 'corrigir');
    P.Undo; Check(ProjectToJSONText(P) = Before, 'corrigir num desfazer so'); P.Redo;
    Check(not PJConfirmUnderstanding(P, Why) and (Pos('O que vai ser feito', Why) > 0), 'nao confirma com item aberto: ' + Why);
    A := '';
    for I := 0 to P.Survey.Count - 1 do
      if not P.Survey.Resolved(I) then
      begin
        if A <> '' then A := A + ',';
        if P.Survey[I].Needed or (P.Survey[I].Group = 'limits') then A := A + Up(P.Survey[I].Id, 'answered', 'pega em 5 s; solta na caixa', 'resolvido', '')
        else A := A + Up(P.Survey[I].Id, 'not_applicable', '', '', 'não muda este projeto');
      end;
    Check(Turn('O resto está resolvido', A, '', '', '') and P.Survey.Complete, 'tudo respondido: ' + Why);
    Check(Pos('confirmar', P.DecisionLock) > 0, 'falta o sim');
    Check(PJConfirmUnderstanding(P, Why) and (P.SurveyLock = '') and (P.ObjectiveShort = 'pega em 5 s; solta na caixa'), 'esta certo: ' + Why);
    Check((Length(P.ObjectiveSuccess) = 3) and (P.ObjectiveSuccess[2].Text = 'Alcança 250 mm') and (Pos('Alcance: 250 mm', P.ObjectiveLong) > 0) and
      (Pos('estimativa: tampinha comum', P.ObjectiveLong) > 0) and (Pos('Prazo', P.ObjectiveScope) > 0), 'o objetivo sai do levantamento');
    A := ProjectToJSONText(P);
    ProjectFromJSONText(Q, A);
    Check((ProjectToJSONText(Q) = A) and Q.Survey.Confirmed, 'ida e volta no arquivo');
    J := GetJSON(A) as TJSONObject;
    try
      J.Objects['survey'].Arrays['items'].Objects[0].Strings['state'] := 'talvez';
      try ProjectFromJSONText(Q, J.AsJSON); Check(False, 'estado desconhecido abriu'); except on E: Exception do Check(ProjectToJSONText(Q) = A, 'recusado sem mexer: ' + E.Message); end;
    finally
      J.Free;
    end;
    Check(PJCorrectItem(P, 'reach', '260 mm', Why) and not P.Survey.Confirmed and (P.SurveyLock <> ''), 'mudar depois de fechado reabre');
    PJCreateFromTemplate(Q, P); Check(Q.Survey.ResolvedCount = 0, 'modelo nao leva o levantamento');
  finally
    P.Free; Q.Free; DeleteFile(FN);
  end;
end;

{ o pedido inteiro chega ao objetivo e aos requisitos; sem pergunta repetida }
procedure TestAnalystHabits;
var P, Q: TPJProject; R: TPJAnalystReply; W: TPJSurveyUpdates; Why, S, All: string; I: Integer;

  function Reply(const AUpdates, AAsk: string): string;
  begin
    Result := '{"format":"MultiProject.AIAnalyst","schema_version":2,"message":"ok","survey_updates":[' + AUpdates + '],"asking":[' + AAsk + ']}';
  end;
  function Turn(const AUser, AUpdates, AAsk: string): Boolean;
  begin
    Result := PJParseAnalyst(Reply(AUpdates, AAsk), R, Why, PJAnalystContext(P, AUser));
    if Result then PJApplyAnalystTurn(P, AUser, R, W);
  end;

begin
  P := TPJProject.Create; Q := TPJProject.Create;
  try
    P.Mode := pmAssisted;
    Check(Turn('Quero um cubo de 40 mm em PLA, impresso em 3D em modo simulado, para enfeite',
      '{"item":"result","state":"answered","value":"Cubo de 40 mm em PLA","quote":"um cubo de 40 mm"},' +
      '{"item":"purpose","state":"answered","value":"Enfeite","quote":"para enfeite"},' +
      '{"item":"sizes","state":"answered","value":"Cubo de 40 mm","quote":"cubo de 40 mm"},' +
      '{"item":"materials","state":"answered","value":"PLA","quote":"em PLA"}', '"looks"'), 'uma fala responde varios: ' + Why);
    Check(not Turn('Não sei', '', '"looks"') and (Pos('acabou de perguntar', Why) > 0) and (Pos('Não sei', Why) > 0), 'nao pergunta de novo: ' + Why);
    Check(PJParseAnalyst(Reply('', '"looks"'), R, Why, PJAnalystContext(P, 'Como assim?')), 'quem perguntou de volta ainda nao respondeu: ' + Why);
    Check(Turn('Tanto faz', '{"item":"looks","state":"estimated","value":"Lisa","basis":"enfeite simples"},' +
      '{"item":"result","state":"answered","value":"Cubo liso de 40 mm em PLA, impresso em 3D em modo simulado","quote":"impresso em 3D em modo simulado"}', '"place"') and (Length(W) = 0) and
      (Pos('simulado', P.Survey[P.Survey.IndexOf('result')].Value) > 0), 'a frase do pedido cresce sem clique: ' + Why);
    S := PJAnalystPrompt(P, 'Decida o resto por mim');
    Check((Pos('"finish" : true', S) > 0) and (Pos('"asked_now" : ["place"]', S) > 0) and (Pos('"turns" : 2', S) > 0), 'o pedido leva o fim das perguntas');
    Check(not Turn('Decida o resto por mim', '', '') and (Pos('falta resolver', Why) > 0) and (Pos('users', Why) > 0), 'encerrar resolve tudo: ' + Why);
    All := '';
    for I := 0 to P.Survey.Count - 1 do
      if not P.Survey.Resolved(I) then
      begin
        if All <> '' then All := All + ',';
        if P.Survey[I].Needed then All := All + '{"item":"' + P.Survey[I].Id + '","state":"estimated","value":"Cubo pronto no simulador","basis":"foi o pedido"}'
        else All := All + '{"item":"' + P.Survey[I].Id + '","state":"not_applicable","basis":"peça parada"}';
      end;
    Check(not PJParseAnalyst(Reply(All, '"users"'), R, Why, PJAnalystContext(P, 'Decida o resto por mim')), 'encerrar nao pergunta mais');
    Check(Turn('Decida o resto por mim', All, '') and P.Survey.Complete and (Length(W) = 0), 'encerrado numa resposta: ' + Why);
    Check(PJConfirmUnderstanding(P, Why) and (P.ObjectiveShort = 'Cubo liso de 40 mm em PLA, impresso em 3D em modo simulado') and
      (Pos('Para que serve: Enfeite', P.ObjectiveLong) > 0), 'o objetivo e o pedido, nao a finalidade: ' + P.ObjectiveShort);
    S := '';
    for I := 0 to P.Survey.RequirementCount - 1 do S := S + P.Survey.Requirements[I].Text + '|';
    Check((Pos('40 mm', S) > 0) and (Pos('PLA', S) > 0) and (Pos('Lisa', S) = 0), 'o que ela especificou vira requisito: ' + S);
    { a conversa mostra so a pergunta; quando a pessoa pergunta, a resposta inteira }
    Q.Mode := pmAssisted;
    S := StringReplace(Reply('', '"looks"'), '"ok"', '"Certo, usei encaixe de 5 mm. Considerei X. Qual a cor?"', []);
    Check(PJParseAnalyst(S, R, Why, PJAnalystContext(Q, 'oi')), 'recado e pergunta: ' + Why);
    PJApplyAnalystTurn(Q, 'com encaixe', R, W);
    Check(Q.Conversation[1].Text = 'Qual a cor?', 'so a pergunta: ' + Q.Conversation[1].Text);
    PJApplyAnalystTurn(Q, 'que encaixe?', R, W);
    Check(Pos('encaixe de 5 mm', Q.Conversation[3].Text) > 0, 'quem perguntou recebe a resposta');
    { a impressora nao se pergunta }
    S := StringReplace(Reply('', '"resources"'), '"ok"', '"Sua impressora tem gabinete fechado?"', []);
    Check(not PJParseAnalyst(S, R, Why, PJAnalystContext(Q, 'oi')) and (Pos('impressora', Why) > 0), 'pergunta da impressora recusada: ' + Why);
    { no fim, um recado curto que aponta o resumo }
    Check(PJParseAnalyst(StringReplace(Reply(All, ''), '"ok"', '"Considerei tudo isto e mais um pouco; já dá para conferir."', []), R, Why, PJAnalystContext(P, 'x')), 'ultima: ' + Why);
    ProjectFromJSONText(Q, ProjectToJSONText(P)); Q.Survey.SetItem('looks', assEstimated, 'Fosca', 'x', '', 0, Now, Why);
    Check(not Q.Survey.Confirmed, 'reaberto');
    PJApplyAnalystTurn(Q, 'fosca', R, W);
    Check(Q.Conversation[Q.Conversation.Count - 1].Text = 'Pronto, confira o resumo.', 'fim curto: ' + Q.Conversation[Q.Conversation.Count - 1].Text);
    { depois de confirmado, trocar pede o sim, com um cartao so }
    Check(Turn('cubo de 50 mm', '{"item":"result","state":"answered","value":"Cubo de 50 mm em PLA","quote":"cubo de 50 mm"},{"item":"sizes","state":"answered","value":"Cubo de 50 mm","quote":"cubo de 50 mm"}', '') and
      (Length(W) = 1) and (W[0].Item = 'sizes') and P.Survey.Confirmed, 'confirmado: um cartao so');
    Check(PJAcceptUpdate(P, W[0], R, Why) and (P.Survey[P.Survey.IndexOf('result')].Value = 'Cubo de 50 mm em PLA') and not P.Survey.Confirmed, 'a frase do pedido vai junto: ' + Why);
    P.Undo; P.Undo; Check(P.Survey.Confirmed, 'desfeito');
    { projeto confirmado antes de existir a frase do pedido }
    I := Pos('"id" : "result"', ProjectToJSONText(P)); Check(I > 0, 'a frase vai no arquivo');
    S := StringReplace(ProjectToJSONText(P), '"id" : "result"', '"id" : "extra"', []);
    ProjectFromJSONText(Q, S);
    Check(Q.Survey.Confirmed and (Q.Survey.IndexOf('result') < 0), 'projeto antigo confirmado continua confirmado');
  finally P.Free; Q.Free; end;
end;

procedure TestSnapshot;
var P, Q: TPJProject; Why, Id, Before, FN, Before2, Text: string; I: Integer;
begin
  P := TPJProject.Create; Q := TPJProject.Create;
  FN := GetTempFileName('', 'pjs'); DeleteFile(FN); FN := FN + '.mproj';
  try
    BuildMotorExample(P); P.Mode := pmAssisted; ClearScope(P);
    Id := P.AddDecision('Temperatura?', '', 'T-0002', Why);
    Before := ProjectToJSONText(P);
    P.ResolveDecision(Id, '60 C', '', 'Marcelo', Why);
    P.FindTask('T-0002').Name := 'Carcaca nova';
    Check(PJSaveReviewSnapshot(P, 0, FN, Why), 'salva a versao anterior: ' + Why);
    LoadProjectFile(Q, FN);
    Check(ProjectToJSONText(Q) = Before, 'copia igual ao projeto antes da resposta');
    Check((Q.Revision = 'A') and (Q.Decisions.OpenCount = 1) and (P.FindTask('T-0002').Name = 'Carcaca nova'), 'projeto aberto nao muda');
    Check(not PJSaveReviewSnapshot(P, 0, FN, Why) and (Pos('existe', Why) > 0), 'nao passa por cima de arquivo');
    Check(not PJSaveReviewSnapshot(P, 9, FN + 'x', Why) and not FileExists(FN + 'x'), 'revisao inexistente');
    { segunda revisao: a copia nao carrega a primeira dentro }
    Id := P.AddDecision('Umidade?', '', '', Why); P.ResolveDecision(Id, '80%', '', 'Marcelo', Why);
    Check((P.Reviews.Count = 2) and AITryUnpackText(P.Reviews[1].Snapshot, Text, Why) and (Pos('"snapshot"', Text) = 0) and
      (Pos('R-0001', Text) > 0), 'copia sem copias dentro, com o registro da anterior');
    Before2 := ProjectToJSONText(P);
    ProjectFromJSONText(Q, Before2);
    Check((Q.Reviews[0].Snapshot = P.Reviews[0].Snapshot) and (ProjectToJSONText(Q) = Before2), 'copias voltam do arquivo');
    { com duas duvidas abertas so a ultima resposta guarda copia }
    I := P.Reviews.Count;
    Id := P.AddDecision('A?', '', '', Why); P.AddDecision('B?', '', '', Why);
    P.ResolveDecision(Id, 'x', '', 'M', Why);
    Check(P.Reviews.Count = I, 'ainda ha duvida: sem revisao');
  finally P.Free; Q.Free; DeleteFile(FN); end;
end;

procedure TestFeasibility;
const OK = '{"format":"MultiProject.AIFeasibility","schema_version":1,"verdict":"%s","reasons":"r","limits":"l",' +
  '"alternatives":[%s],"questions":[%s]}';
var P, Q: TPJProject; Why, Id, Before: string; D: TPJFeasibilityDraft; Raised: Boolean;
begin
  P := TPJProject.Create; Q := TPJProject.Create;
  try
    BuildMotorExample(P);
    Check((P.FeasibilityLock = '') and SetTaskState(P, 'T-0003', tsInProgress, Why), 'manual nao pede viabilidade');
    P.Undo;
    P.Mode := pmAssisted; FillSurvey(P);
    Check(Pos('falta a checagem', P.DecisionLock) > 0, 'assistido pede a checagem');
    Check((PJImportAIPlan(P, '{}', 'x', Why) = -1) and (Pos('viabilidade', Why) > 0), 'sem parecer a IA nao planeja');
    Check(PJGenerateSuggestions(P, Why) = -1, 'nem as regras');
    { inviavel: para, exige alternativa e nao aceita insistir }
    Check(P.AddFeasibility(Opinion(afvUnviable, '', ''), Why) = '', 'inviavel sem alternativa');
    Id := P.AddFeasibility(Opinion(afvUnviable, 'Simulador', ''), Why);
    Check((Id = 'V-0001') and (Pos('inviável', P.DecisionLock) > 0), 'inviavel para: ' + P.DecisionLock);
    Check(not SetTaskState(P, 'T-0003', tsInProgress, Why), 'tarefa nao anda em escopo inviavel');
    Check(P.AddFeasibility(Opinion(afvViable, '', 'M'), Why) = '', 'mesmo escopo e evidencia nao e reavaliado: ' + Why);
    { mudar o escopo permite avaliar de novo }
    P.ObjectiveScope := 'Motor didatico de bancada';
    Check(Pos('mudou', P.DecisionLock) > 0, 'escopo novo pede nova checagem');
    Check((P.AddFeasibility(Opinion(afvViable, '', 'Marcelo'), Why) = 'V-0002') and (P.FeasibilityLock = ''), 'viavel e aceito libera');
    Document(P); Check(P.DecisionLock = '', 'viavel e documentado libera');
    Check(SetTaskState(P, 'T-0003', tsInProgress, Why), 'tarefa anda: ' + Why);
    P.Name := 'Outro nome';
    Check(P.FeasibilityLock = '', 'mudar o nome nao derruba o parecer');
    P.ObjectiveShort := P.ObjectiveShort + ' de 10 kW';
    Check(Pos('mudou', P.DecisionLock) > 0, 'mudar o objetivo depois derruba');
    { indeterminado + resposta = evidencia nova }
    Check(P.AddFeasibility(Opinion(afvUndetermined, '', ''), Why) = 'V-0003', 'indeterminado');
    Check(Pos('indeterminada', P.DecisionLock) > 0, 'indeterminado nao libera');
    Id := P.AddDecision('Qual a tensao?', '', '', Why); P.ResolveDecision(Id, '24 V', '', 'Marcelo', Why);
    Check(P.AddFeasibility(Opinion(afvViable, '', 'Marcelo'), Why) = 'V-0004', 'resposta nova permite reavaliar: ' + Why);
    { arquivo }
    ProjectFromJSONText(Q, ProjectToJSONText(P));
    Check((Q.Feasibility.Count = 4) and (Q.FeasibilityLock = ''), 'pareceres voltam do arquivo');
    Raised := False; Before := ProjectToJSONText(Q);
    try ProjectFromJSONText(Q, '{"schema_version":1,"format":"MultiProject","feasibility":[{"id":"V-1","verdict":"?"}]}');
    except on E: EPJFormat do Raised := Pos('feasibility', E.Message) > 0; end;
    Check(Raised and (ProjectToJSONText(Q) = Before), 'parecer invalido recusa o arquivo inteiro');
    PJCreateFromTemplate(Q, P);
    Check((Q.Feasibility.Count = 0) and (Q.Mode = pmManual), 'modelo nao leva os pareceres');
    { resposta da IA }
    Before := ProjectToJSONText(P);
    Check(PJParseFeasibility('Claro: ' + Format(OK, ['unviable', '"Simulador","Maquete"', '']), D, Why) and
      (D.Opinion.Verdict = afvUnviable) and (Pos('Maquete', D.Opinion.Alternatives) > 0), 'le inviavel: ' + Why);
    Check((D.Opinion.AcceptedBy = '') and (D.Opinion.AssessedBy = ''), 'IA nao aceita pelo usuario');
    Check(PJParseFeasibility(Format(OK, ['undetermined', '', '"Qual a potencia?"']), D, Why) and (Length(D.Questions) = 1), 'le perguntas');
    Check(not PJParseFeasibility(Format(OK, ['unviable', '', '']), D, Why), 'inviavel sem alternativa recusado');
    Check(not PJParseFeasibility(Format(OK, ['undetermined', '', '']), D, Why), 'indeterminado sem pergunta recusado');
    Check(not PJParseFeasibility(Format(OK, ['viable', '', '"Qual?"']), D, Why), 'viavel com pergunta aberta recusado');
    Check(not PJParseFeasibility(Format(OK, ['talvez', '', '']), D, Why) and not PJParseFeasibility('nao sei', D, Why), 'resposta fora do contrato');
    Check(ProjectToJSONText(P) = Before, 'ler resposta nao muda o projeto');
    Check((Pos('24 V', PJFeasibilityPrompt(P)) > 0) and (Pos('10 kW', PJFeasibilityPrompt(P)) > 0), 'pedido leva objetivo e respostas');
  finally P.Free; Q.Free; end;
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
    Check(P.UndoDescription = 'Registrar dúvida', 'registrar entra no desfazer');
    Check(Length(P.Validate) = N + 1, 'duvida aberta vira aviso');
    Check((P.DecisionLock = '') and SetTaskState(P, 'T-0003', tsInProgress, Why), 'manual nao trava: ' + Why);
    { assistido: a mesma duvida para o projeto inteiro }
    P.Mode := pmAssisted;
    ClearScope(P);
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
    Check(P.ResolveDecision('D-0002', 'Sim', '', 'Marcelo', Why) and (P.DecisionLock <> ''), 'todas resolvidas pedem a revisao');
    while Length(PJReviewPending(P)) > 0 do
      if not PJReviewCheck(P, PJReviewPending(P)[0], ariNone, 'conferida', Why) then Break;
    Check(PJReviewApprove(P, 'Marcelo', Why) and (P.DecisionLock = P.DocumentLock), 'revisao aprovada: ' + Why);
    Document(P); Check(P.DecisionLock = '', 'revisao aprovada e documentado libera: ' + P.DecisionLock);
    Check(SetTaskState(P, 'T-0003', tsInProgress, Why), 'tarefa anda depois de liberar: ' + Why);
    while (P.Decisions.OpenCount = 0) and P.CanUndo do P.Undo;
    Check(Pos('D-0002', P.DecisionLock) > 0, 'desfazer a resposta trava de novo');
    Check((P.AddDecision('x', '', 'T-9999', Why) = '') and (Pos('T-9999', Why) > 0), 'tarefa inexistente recusada');
  finally P.Free; Q.Free; M.Free; end;
end;

procedure TestReview;
var P, Q, D: TPJProject; Why, Id, Before: string; L: TPJStrings; I, N, Expected: Integer; T: TPJTask; Raised: Boolean;

  function Pos_(const AId: string): Integer;
  var K: Integer;
  begin
    for K := 0 to High(L) do if L[K] = AId then Exit(K);
    Result := -1;
  end;

  procedure CheckUntil(const AId: string);
  begin
    while (Length(PJReviewPending(P)) > 0) and (PJReviewPending(P)[0] <> AId) do
      if not PJReviewCheck(P, PJReviewPending(P)[0], ariNone, 'sem relacao', Why) then Break;
  end;

begin
  P := TPJProject.Create; Q := TPJProject.Create;
  try
    { manual: resolver nao abre revisao }
    BuildMotorExample(P);
    Id := P.AddDecision('Manual?', '', '', Why);
    Check(P.ResolveDecision(Id, 'sim', '', 'M', Why) and (P.Reviews.Count = 0) and (P.Revision = 'A'), 'manual sem revisao');

    BuildMotorExample(P);
    P.Mode := pmAssisted;
    ClearScope(P);
    for I := 0 to P.Count - 1 do
      if not P.HasChildren(I) then
      begin
        P[I].State := tsDone;
        for N := 0 to High(P[I].FuncSpec) do
        begin P[I].FuncSpec[N].State := csPassed; P[I].FuncSpec[N].Evidence := 'medido'; end;
      end;
    P.FindTask('T-0004').State := tsCancelled;
    Id := P.AddDecision('Temperatura?', '', 'T-0002', Why);
    Check(P.ResolveDecision(Id, '60 C', '', 'Marcelo', Why), 'resolve: ' + Why);
    Check((P.Reviews.ActiveIndex = 0) and (P.Revision = 'B') and (P.Reviews[0].FromRevision = 'A'), 'abre R-0001 na revisao B');
    Check(Pos('R-0001', P.DecisionLock) > 0, 'parado ate aprovar');
    L := PJReviewPending(P);
    Expected := P.Count - 1;
    Check(Length(L) = Expected, Format('todas menos a cancelada, inclusive concluidas: %d', [Length(L)]));
    Check((Pos_('T-0001') = 0) and (Pos_('T-0004') < 0), 'comeca na primeira tarefa');
    N := 0;
    for I := 0 to P.LinkCount - 1 do
      if (Pos_(P.Links[I].FromId) >= 0) and (Pos_(P.Links[I].ToId) >= 0) and
        (Pos_(P.Links[I].FromId) >= Pos_(P.Links[I].ToId)) then Inc(N);
    Check(N = 0, 'cada tarefa vem depois das que ela depende');
    Check(not PJReviewCheck(P, L[1], ariNone, 'x', Why) and (Pos(L[0], Why) > 0), 'nao pula a ordem: ' + Why);
    Check(not PJReviewCheck(P, L[0], ariNone, ' ', Why), 'conferencia precisa de texto');
    Check(not PJReviewApprove(P, 'Marcelo', Why) and (P.DecisionLock <> ''), 'nao aprova faltando conferir');

    { sem impacto nao mexe em nada; invalida derruba a tarefa e o que depende dela }
    CheckUntil('T-0002');
    Check(P.FindTask('T-0003').State = tsDone, 'sem impacto mantem concluida');
    Check(PJReviewCheck(P, 'T-0002', ariInvalid, 'PETG nao aguenta', Why), 'invalida T-0002: ' + Why);
    { MA10: o efeito so entra ao aprovar; antes, aparece no rascunho }
    Check((P.FindTask('T-0002').State = tsDone) and (P.FindTask('T-0002').FuncSpec[0].State = csPassed), 'conferir nao muda a tarefa');
    D := PJReviewDraft(P, Why);
    Check((D.FindTask('T-0002').State = tsOutdated) and (D.FindTask('T-0002').FuncSpec[0].State = csPending) and
      (D.FindTask('T-0002').FuncSpec[0].Evidence = ''), 'no rascunho, T-0002 desatualizada, criterio pendente');
    Check((D.FindTask('T-0006').State = tsOutdated) and (D.FindTask('M-0017').State = tsOutdated), 'dependentes ate o fim');
    Check((D.FindTask('T-0003').State = tsDone) and (D.FindTask('T-0004').State = tsCancelled), 'quem nao depende fica como estava');
    D.Free;
    P.Undo;
    Check((P.FindTask('T-0006').State = tsDone) and (PJReviewPending(P)[0] = 'T-0002'), 'desfazer a conferencia volta tudo');
    Check(PJReviewCheck(P, 'T-0002', ariAdjust, 'Engrossar a parede', Why), 'ajuste: ' + Why);
    D := PJReviewDraft(P, Why);
    Check((D.FindTask('T-0002').State = tsOutdated) and
      (D.FindTask('T-0002').FuncSpec[0].State = csPassed) and (D.FindTask('T-0006').State = tsDone), 'ajuste so na tarefa');
    D.Free;

    { gravar no meio e reabrir continua do mesmo ponto }
    ProjectFromJSONText(Q, ProjectToJSONText(P));
    Check((Length(PJReviewPending(Q)) = Length(PJReviewPending(P))) and (Q.DecisionLock = P.DecisionLock), 'revisao volta do arquivo');
    Raised := False; Before := ProjectToJSONText(Q);
    try ProjectFromJSONText(Q, '{"schema_version":1,"format":"MultiProject","reviews":[{"id":"R-1","state":"?"}]}');
    except on E: EPJFormat do Raised := Pos('reviews', E.Message) > 0; end;
    Check(Raised and (ProjectToJSONText(Q) = Before), 'revisao invalida recusa o arquivo inteiro');

    { duvida no meio: interrompe e recomeca da primeira }
    Id := P.AddDecision('E a umidade?', '', '', Why);
    Check(not PJReviewCheck(P, PJReviewPending(P)[0], ariNone, 'x', Why) and (Pos(Id, Why) > 0), 'duvida nova interrompe');
    Check(P.ResolveDecision(Id, 'ate 80%', '', 'Marcelo', Why) and (P.Reviews.Count = 2) and (P.Revision = 'C'), 'nova revisao C');
    { continuar como esta: fecha sem mudar atividade nenhuma }
    N := P.Count; Before := P[0].Name + P[0].TechText;
    Check(not PJReviewKeep(P, '', Why) and (P.Reviews.ActiveIndex >= 0), 'sem nome nao fecha');
    Check(PJReviewKeep(P, 'Marcelo', Why) and (P.Reviews.ActiveIndex < 0) and (P.Count = N) and (P[0].Name + P[0].TechText = Before), 'continuar como esta: ' + Why);
    P.Undo; Check(P.Reviews.ActiveIndex >= 0, 'num passo de desfazer');
    Check((P.Reviews[0].State = arsReplaced) and (Length(P.Reviews[0].Items) > 0) and
      (Length(PJReviewPending(P)) = Expected), 'recomeca do inicio, a anterior fica guardada');

    { tarefa criada durante a revisao tambem entra }
    T := P.AddTask('', tkGeneral, 'Medir umidade', 'Medir umidade');
    CheckUntil(T.Id);
    Check(not PJReviewApprove(P, 'Marcelo', Why) and (Pos(T.Id, Why) > 0), 'tarefa nova precisa ser conferida');
    CheckUntil('');
    Check(Length(PJReviewPending(P)) = 0, 'tudo conferido');
    Check(P.DecisionLock <> '', 'conferir sem aprovar nao libera');
    Check(not PJReviewApprove(P, '', Why), 'aprovar exige nome');
    Check(PJReviewApprove(P, 'Marcelo', Why) and (P.DecisionLock = ''), 'aprovada libera: ' + Why);
    Check((Pos('substituída', PJReviewText(P)) > 0) and (Pos('por Marcelo', PJReviewText(P)) > 0), 'relatorio guarda as duas');
    Check(SetTaskState(P, T.Id, tsInProgress, Why), 'projeto anda: ' + Why);

    { projeto assistido sem tarefas nao fica preso }
    Q.Clear; Q.Mode := pmAssisted;
    Id := Q.AddDecision('Potencia?', '', '', Why);
    Check(Q.ResolveDecision(Id, '10 W', '', 'M', Why) and (Q.Reviews.ActiveIndex < 0), 'sem tarefas nao abre revisao');
  finally P.Free; Q.Free; end;
end;

begin
  Passed := 0; Failed := 0;
  TestExample;
  TestStates;
  TestFeasibility;
  TestSnapshot;
  TestAnalyst;
  TestSurvey;
  TestAnalystHabits;
  TestDecisionLock;
  TestReview;
  if Failed = 0 then
    Writeln(Format('PASS: %d checks (exemplo do motor, estados do quadro, analista, viabilidade, duvidas, bloqueio e revisao em cascata)', [Passed]))
  else
  begin
    Writeln(Format('FAIL: %d de %d checks', [Failed, Passed + Failed]));
    Halt(1);
  end;
end.
