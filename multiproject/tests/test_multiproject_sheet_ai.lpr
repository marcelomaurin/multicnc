program test_multiproject_sheet_ai;

{ MA09: os tres pedidos a IA. A lista com requisitos, a ficha de uma tarefa e a
  segunda leitura. Respostas prontas: nenhuma IA e chamada. }

{$mode objfpc}{$H+}{$codepage utf8}

uses {$IFDEF UNIX}cwstring,{$ENDIF}
  Classes, SysUtils, aitasksheet, aisurvey, aidecisionlog, multiproject_ai_assist, multiproject_lang, multiproject_types, multiproject_document,
  multiproject_json, multiproject_rules, multiproject_sheet, multiproject_sheet_ai, multiproject_sheet_samples;

const
  LIST_OK = '{"format":"MultiProject.AITaskList","schema_version":1,"tasks":[' +
    '{"ref":"a1","name":"Carcaça do motor","short":"Segura os ímãs","kind":"part","process":"print3d","duration":"6h","requirements":["RQ-01"],"after":[]},' +
    '{"ref":"a2","name":"Tampa do motor","short":"Alinha o eixo","kind":"part","process":"print3d","duration":"4h","requirements":["RQ-02"],"after":["a1"]},' +
    '{"ref":"a3","name":"Montagem do motor","short":"Junta as peças","kind":"assembly","process":"none","duration":"1d","requirements":["RQ-01","RQ-02"],"after":["a1","a2"]}]}';

var
  Passed, Failed: Integer;
  P: TPJProject;
  Err: string;

procedure Check(Cond: Boolean; const What: string);
begin
  if Cond then Inc(Passed) else begin Inc(Failed); Writeln('FALHOU: ', What); end;
end;

function Swap(const S, A, B: string): string;
begin
  Result := StringReplace(S, A, B, []);
  Check(Result <> S, 'troca do teste: ' + A);
end;

procedure Start;
begin
  P.Free; P := TPJProject.Create; P.Name := 'Motor DC'; P.ObjectiveShort := 'Motor didático de 12 V';
  P.Survey.AddRequirement('Diâmetro externo de até 60 mm', 'Paquímetro', 'sizes', Now);
  P.Survey.AddRequirement('Eixo de 5 mm', 'Paquímetro', 'sizes', Now);
end;

procedure Refused(const S, AWhy, AWhat: string);
var J: string;
begin
  J := ProjectToJSONText(P);
  Check((PJImportTaskList(P, S, 'x', Err) = -1) and (Pos(AWhy, Err) > 0), AWhat + ': ' + Err);
  Check(ProjectToJSONText(P) = J, AWhat + ': nada mudou');
end;

procedure TestList;
var L: TPJStrings; I, N, M: Integer;
begin
  Start;
  Check(Pos('RQ-02', PJTaskListPrompt(P)) > 0, 'pedido leva os requisitos');
  Check(PJCheckTaskList(LIST_OK, PJSheetContext(P, ''), Err) and (P.Count = 0), 'conferencia pura: ' + Err);
  { pediu impresso: lista so de modelo digital nao serve }
  P.Survey.AddRequirement('Tampa impressa em 3D em modo simulado', '', 'materials', Now);
  Check(PJWantsPrint(P), 'pediu impressao');
  Check((PJImportTaskList(P, StringReplace(Swap(LIST_OK, '"requirements":["', '"requirements":["RQ-03","'), '"print3d"', '"none"', [rfReplaceAll]), 'x', Err) = -1) and (Pos('impressão 3D', Err) > 0), 'lista sem impressao: ' + Err);
  P.Survey.RejectRequirement('RQ-03');
  Refused(Swap(LIST_OK, '["RQ-02"]', '["RQ-07"]'), 'RQ-07', 'requisito inventado');
  Refused(Swap(LIST_OK, '["RQ-02"]', '[]'), 'requisito', 'tarefa sem requisito');
  Refused(Swap(Swap(LIST_OK, '["RQ-02"]', '["RQ-01"]'), '["RQ-01","RQ-02"]', '["RQ-01"]'), 'RQ-02', 'requisito sem tarefa');
  Refused(Swap(LIST_OK, '"requirements":["RQ-01"],"after":[]', '"requirements":["RQ-01"],"after":["a3"]'), 'a', 'ciclo');
  Refused(Swap(LIST_OK, '"after":["a1"]', '"after":["a9"]'), 'a9', 'dependencia inventada');
  Refused(Swap(LIST_OK, '"kind":"assembly"', '"kind":"print3d"'), 'criada pelo programa', 'tarefa de maquina');
  Refused(Swap(LIST_OK, '"ref":"a2"', '"ref":"a1"'), 'repetida', 'ref repetida');
  Refused(Swap(LIST_OK, 'AITaskList', 'AIPlan'), 'format', 'outro contrato');
  Refused(Swap(LIST_OK, '"tasks"', '"extra":1,"tasks"'), 'extra', 'campo desconhecido');
  Refused('{"tasks":[]}', 'format', 'texto solto');
  Check(PJImportTaskList(P, 'Aqui está: ' + LIST_OK, 'modelo', Err) = 3, 'lista entra: ' + Err);
  Check((P[1].State = tsSuggested) and (P[1].Sheet.Parts[aspRequirements].Items[0].Ref = 'RQ-02') and (P.IndexOfLink(P[0].Id, P[1].Id) >= 0), 'sugestao, requisito e dependencia');
  Check(Length(PJListWaiting(P)) = 3, 'esperando a pessoa');
  Check(PJSheetStep(P, P[0], 0) = ssDone, 'sugestao ainda nao tem ficha');
  { pedir ajuste troca a lista, nao soma }
  Check(Pos('junte as peças', PJTaskListPrompt(P, 'junte as peças')) > 0, 'ajuste vai no pedido');
  Check((PJImportTaskList(P, Swap(LIST_OK, 'Tampa do motor', 'Tampa dianteira'), 'modelo', Err) = 3) and (P.Count = 3) and (P[1].Name = 'Tampa dianteira'), 'lista nova no lugar: ' + Err);
  Check(P.Undo and (P[1].Name = 'Tampa do motor'), 'desfazer volta a anterior');
  Check(PJAcceptList(P, Err), 'aceitar: ' + Err);
  N := 0; M := 0;
  for I := 0 to P.Count - 1 do
  begin
    Check(P[I].State <> tsSuggested, P[I].Id + ' aceita');
    if PJIsFabrication(P[I].Kind) then begin Inc(N); if P[I].Sheet.Parts[aspRequirements].Items <> nil then Inc(M); end;
  end;
  Check((N = 2) and (M = 2), Format('impressao das duas pecas, com o requisito delas (%d, %d)', [N, M]));
  L := PJSheetOrder(P); Check((Length(L) = 5) and (L[0] = P[0].Id), 'ordem de escrever');
  Check(P.Undo and (Length(PJListWaiting(P)) = 3) and (P.Count = 3), 'aceitar e um passo so');
end;

function Sheet(const AId, AParts: string): string;
begin
  Result := '{"format":"MultiProject.AISheet","schema_version":1,"task":"' + AId + '","parts":' + AParts + '}';
end;

procedure TestSheet;
var N: Integer; S, J: string; Q: TAISheetQuestions; T: TPJTask;

  procedure Bad(const AText, AWhy, AWhat: string);
  begin
    J := ProjectToJSONText(P);
    Check(not PJImportSheet(P, 'T-0001', AText, 'x', N, Err) and (Pos(AWhy, Err) > 0) and (ProjectToJSONText(P) = J), AWhat + ': ' + Err);
  end;

begin
  Start;
  P.AddTask('', tkPart, 'Carcaça', ''); P.AddTask('', tkPart, 'Tampa', ''); T := P[0];
  Check(PJSheetStep(P, T, 0) = ssWrite, 'comeca escrevendo');
  S := PJSheetPrompt(P, T);
  Check((Pos('T-0001', S) > 0) and (Pos('Tolerância', S) > 0) and (Pos('missing diz', S) = 0), 'pedido da ficha');
  Bad(Sheet('T-0002', SHEET_BODY), 'T-0001', 'ficha de outra tarefa');
  Bad(Sheet('T-0001', SHEET_SHALLOW), 'faltam as partes', 'rasa');
  Bad(Swap(Sheet('T-0001', SHEET_BODY), '"RQ-01"}]', '"RQ-08"}]'), 'RQ-08', 'requisito inventado');
  Bad(Swap(Sheet('T-0001', SHEET_BODY), '"purpose"', '"objetivo"'), 'objetivo', 'parte desconhecida');
  T.AddTechItem('Parede', '4', 'mm');
  Bad(Sheet('T-0001', SHEET_BODY), 'Parede = 4', 'valor da pessoa nao muda calado');
  T.TechItems := nil;
  Check(PJCheckSheet(Sheet('T-0001', SHEET_BODY), PJSheetContext(P, 'T-0001'), Err) and (T.Sheet.WrittenAt = 0), 'conferencia pura: ' + Err);
  { falta algo: a IA corrige uma vez, e so quando a pessoa manda refazer }
  Check(PJImportSheet(P, 'T-0001', Swap(Sheet('T-0001', SHEET_BODY), 'raspa e o motor', 'raspa. Deve ser leve. O motor'), 'modelo', N, Err), 'entra com falta: ' + Err);
  Check((PJSheetStep(P, T, 0) = ssFix) and (PJSheetStep(P, T, PJ_SHEET_ROUNDS) = ssDone), 'corrige com limite');
  S := PJSheetPrompt(P, T); Check((Pos('missing diz', S) > 0) and (Pos('leve', S) > 0), 'pedido diz o que falta');
  Check(PJImportSheet(P, 'T-0001', Sheet('T-0001', SHEET_BODY), 'modelo', N, Err) and (N = 0) and (T.Sheet.WrittenBy = 'modelo'), 'corrigida: ' + Err);
  { "parts" fechado cedo: as partes seguintes caem fora, e o conteudo vale }
  S := Sheet('T-0001', SHEET_BODY);
  Check(PJJoinParts(S) = S, 'ficha certa fica como veio');
  J := Swap(S, ',"procedure":', '},"procedure":'); Delete(J, Length(J), 1);
  Check((Pos('"procedure"', J) > 0) and PJCheckSheet(J, PJSheetContext(P, 'T-0001'), Err), 'partes fora do lugar sao juntadas: ' + Err);
  Check(PJCheckSheet(Swap(S, ',"procedure":', '}},"procedure":'), PJSheetContext(P, 'T-0001'), Err), 'objeto fechado no meio tambem: ' + Err);
  Check(not PJCheckSheet(Copy(J, 1, Pos('"acceptance"', J) - 2) + '}', PJSheetContext(P, 'T-0001'), Err) and (Pos('faltam', Err) > 0), 'parte que nao veio continua faltando: ' + Err);
  Check(PJSheetStep(P, T, 1) = ssRead, 'falta a segunda leitura');
  { segunda leitura }
  S := PJReviewPrompt(P, T);
  Check((Pos('Você vai executar', S) > 0) and (Pos('Motor didático', S) = 0), 'quem relê so tem a ficha');
  Check(not PJParseReview('{"format":"MultiProject.AISheetReview","schema_version":1,"task":"T-0001","questions":[{"part":"x","question":"?"}]}', 'T-0001', Q, Err), 'parte que nao existe');
  Check(PJCheckReview('{"format":"MultiProject.AISheetReview","schema_version":1,"task":"T-0001","questions":[]}', PJSheetContext(P, 'T-0001'), Err), 'nada a perguntar: ' + Err);
  Check(PJParseReview('{"format":"MultiProject.AISheetReview","schema_version":1,"task":"T-0001","questions":[{"part":"spec","question":"Qual a profundidade do rebaixo?","suggestion":"5 mm"}]}', 'T-0001', Q, Err), 'pergunta: ' + Err);
  PJSheetRead(P, T, Q, 'modelo');
  Check((PJSheetStep(P, T, 0) = ssFix) and (Pos('profundidade do rebaixo', PJSheetPrompt(P, T)) > 0), 'a pergunta volta para quem escreve');
  PJImportSheet(P, 'T-0001', Sheet('T-0001', SHEET_BODY), 'modelo', N, Err); PJSheetRead(P, T, nil, 'modelo');
  Check(PJSheetStep(P, T, 0) = ssDone, 'pronta');
  { o requisito que ela cita mudou }
  P.Survey.AddRequirement('Novo', 'x', 'sizes', Now);
  Check(PJSheetState(P, T) = shReady, 'requisito que ela nao cita nao envelhece a ficha');
  { continua no dia seguinte: a proxima da ordem e a que falta }
  S := ProjectToJSONText(P); ProjectFromJSONText(P, S); T := P[0];
  Check((PJSheetStep(P, P[0], 0) = ssDone) and (PJSheetStep(P, P[1], 0) = ssWrite), 'retoma na ficha certa');
  Check(Pos('54', PJSheetPrompt(P, P[1])) > 0, 'a vizinha vai no pedido');
  { a ficha sempre sai: pergunta sozinha e recusada, e junto dela nao para o projeto }
  S := '{"format":"MultiProject.AISheet","schema_version":1,"task":"T-0002","doubts":[{"question":"O eixo pode ter 6 mm?","options":[{"answer":"Sim","effect":"muda o rolamento"}]}]}';
  Check(not PJCheckSheet(S, PJSheetContext(P, 'T-0002'), Err) and (Pos('ficha inteira', Err) > 0), 'so a pergunta nao serve: ' + Err);
  S := Sheet('T-0002', SHEET_LID); Delete(S, Length(S), 1);
  J := S + ',"doubts":[{"question":"O eixo pode ter 6 mm?","suggestion":"6 mm"},{"question":"Qual impressora vai usar?","suggestion":"a de sempre"}]}';
  Check(PJImportSheet(P, 'T-0002', J, 'modelo', N, Err) and (N = 1), 'pergunta vai com a ficha, e a da impressora nao: ' + Err);
  T := P[1];
  Check((P.Decisions.OpenCount = 0) and (T.Sheet.WrittenAt > 0) and (Length(T.Sheet.Questions) = 1) and (T.Sheet.Questions[0].Suggestion = '6 mm') and
    (PJSheetState(P, T) = shMissing) and (PJSheetStep(P, T, PJ_SHEET_ROUNDS) = ssDone), 'sem duvida aberta: a ficha espera a escolha da pessoa');
  { refazer: a IA resolve, e a mesma pergunta nao volta }
  Check(Pos('6 mm', PJSheetPrompt(P, T)) > 0, 'a sugestao vai no pedido');
  S := ProjectToJSONText(P);
  Check(PJImportSheet(P, 'T-0002', J, 'modelo', N, Err) and (N = 0) and (T.Sheet.Questions = nil), 'refeita sem perguntar de novo: ' + Err);
  { continuar como esta: aceita, libera, e nao pergunta de novo }
  ProjectFromJSONText(P, S); T := P[1];
  Check((PJKeepSheets(P, 'Ana') = 1) and (PJSheetState(P, T) = shReady) and (PJSheetIssues(P, T) = nil), 'continuar como esta');
  Check((PJReleaseReady(P, 'Ana') >= 1) and (PJSheetState(P, T) = shReleased), 'e segue para a execucao');
  { o que envelhece uma ficha }
  P.Survey.SetItem('result', assEstimated, 'O pedido em outras palavras', 'x', '', 0, Now, Err);
  Check(PJSheetState(P, T) = shReleased, 'reescrever a frase do pedido nao envelhece as fichas');
  P.Survey.SetItem('materials', assEstimated, 'Outro material', 'x', '', 0, Now, Err);
  Check((PJSheetState(P, T) = shOutdated) and (PJKeepSheets(P, 'Ana', True) >= 1) and (PJSheetState(P, T) <> shOutdated), 'mudou o material: a pessoa pode continuar assim');
  { pergunta da impressora }
  Check(PJAsksPrinter('Considerei A. Sua impressora tem gabinete fechado?') and PJAsksPrinter('Qual o diâmetro de bico instalado?'), 'reconhece a pergunta da impressora');
  Check(not PJAsksPrinter('Vou usar a sua impressora. Qual a altura?') and not PJAsksPrinter('Qual a cor?') and (PJQuestion('Certo. Usei X. Qual a cor? E a altura?') = 'Qual a cor? E a altura?'), 'e nao confunde');
end;

begin
  TestList; TestSheet;
  P.Free;
  if Failed = 0 then Writeln('PASS: ', Passed, ' checks (lista com requisitos, ficha, perguntas, refazer ou continuar, segunda leitura, retomar)')
  else begin Writeln('FAIL: ', Failed, ' de ', Passed + Failed); Halt(1); end;
end.
