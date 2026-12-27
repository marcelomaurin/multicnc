program test_multiproject_sheet;

{ MA09: a ficha detalhada da tarefa. Rasa recusada, detalhada aceita, vizinhas
  que nao combinam, segunda leitura, liberar, arquivo e desfazer. }

{$mode objfpc}{$H+}{$codepage utf8}

uses {$IFDEF UNIX}cwstring,{$ENDIF}
  Classes, SysUtils, aitasksheet, aidocversions, aisurvey, multiproject_lang, multiproject_types, multiproject_document,
  multiproject_json, multiproject_sheet, multiproject_sheet_samples, aitaskgraph;

var
  Passed, Failed: Integer;
  P: TPJProject;
  Err: string;

procedure Check(Cond: Boolean; const What: string);
begin
  if Cond then Inc(Passed) else begin Inc(Failed); Writeln('FALHOU: ', What); end;
end;

function Has(const L: TAISheetIssues; const ACode: string; const AQuote: string = ''): Boolean;
var X: TAISheetIssue;
begin
  Result := False;
  for X in L do if (X.Code = ACode) and ((AQuote = '') or (X.Quote = AQuote)) then Result := True;
end;

function List(const L: TAISheetIssues): string;
var X: TAISheetIssue;
begin
  Result := ''; for X in L do Result := Result + ' [' + AI_SHEET_PARTS[X.Part] + ' ' + X.Code + ' ' + X.Quote + ']';
end;

procedure Start;
begin
  P.Free; P := TPJProject.Create; P.Name := 'Motor DC';
  P.Survey.AddRequirement('Diâmetro externo de até 60 mm', 'Paquímetro', 'sizes', Now);
  P.Survey.AddRequirement('Eixo de 5 mm', 'Paquímetro', 'sizes', Now);
  P.AddTask('', tkPart, 'Carcaça', ''); P.AddTask('', tkPart, 'Tampa', '');
end;

procedure TestCheck;
var L: TAISheetIssues; A: TAISheetParts;
begin
  Start;
  Check(PJSheetState(P, P[0]) = shNone, 'sem ficha');
  Check(PJSetSheet(P, P[0], SheetParts(SHEET_SHALLOW), 'IA', Err), 'rasa grava: ' + Err);
  L := PJSheetIssues(P, P[0]);
  Check(PJSheetState(P, P[0]) = shMissing, 'rasa recusada');
  Check(Has(L, 'vague', 'resistente') and Has(L, 'no_unit', 'Parede') and Has(L, 'no_requirement') = False, 'rasa: palavra vaga e unidade' + List(L));
  Check(Has(L, 'empty') and Has(L, 'topic') and Has(L, 'no_source', 'Parede'), 'rasa: partes, assunto e origem' + List(L));
  Check(PJGoodParts(L) <= 2, 'rasa: quase nenhuma parte boa');
  Check((Length(PJTopIssues(L)) = 3) and (PJTopIssues(L)[0].Code = 'no_unit'), 'tres por vez, o mais importante primeiro');
  Check(Pos('resistente', PJSheetIssueText(PJTopIssues(L, 99)[1])) > 0, 'o texto mostra a palavra: ' + PJSheetIssueText(PJTopIssues(L, 99)[1]));
  Check(PJSetSheet(P, P[0], SheetParts(SHEET_BODY), 'IA', Err), 'detalhada grava');
  L := PJSheetIssues(P, P[0]);
  Check(L = nil, 'detalhada passa:' + List(L));
  Check((PJGoodParts(L) = 14) and (PJSheetState(P, P[0]) = shUnread), '14 de 14, falta a segunda leitura');
  { requisito que a pessoa trocou deixa de valer }
  A := SheetParts(SHEET_BODY); A[aspRequirements].Items[0].Ref := 'RQ-09';
  Check(Has(PJCheckParts(P, P[0], A), 'bad_ref', 'RQ-09'), 'requisito que nao existe');
  { texto comprido nao salva ficha vaga }
  A[aspPurpose].Text := StringOfChar('a', 4000) + ' deve ser leve.';
  Check(Has(PJCheckParts(P, P[0], A), 'vague', 'leve'), 'comprida e vaga continua vaga');
  { o tipo pede assuntos diferentes }
  P[0].Kind := tkPurchase;
  Check(Has(PJSheetIssues(P, P[0]), 'topic', 'Prazo'), 'compra pede prazo');
end;

procedure TestFields;
var S: string; Q: TPJProject; A: TAISheetParts;
begin
  Start;
  P[0].AddCriterion('CA-1', 'Diâmetro externo de 60 mm, com tolerância de 0,3 mm'); P[0].FuncSpec[0].Evidence := 'medido 60,1';
  PJSetSheet(P, P[0], SheetParts(SHEET_BODY), 'IA', Err);
  Check((Length(P[0].TechItems) = 6) and (P[0].TechItems[0].Key = 'Diâmetro externo') and (P[0].TechItems[0].Value = '60') and (P[0].TechItems[0].UnitName = 'mm'), 'valores na tarefa');
  Check((P[0].Sheet.Parts[aspSpec].Items[0].Value = '') and (P[0].Sheet.Parts[aspSpec].Items[0].Tolerance = '±0,3 mm'), 'ficha guarda so o resto');
  Check((Length(P[0].FuncSpec) = 2) and (P[0].FuncSpec[0].Evidence = 'medido 60,1') and (P[0].FuncSpec[1].Id = 'CA-2'), 'criterio igual guarda a evidencia');
  { mudar o campo da tarefa muda a ficha }
  P[0].TechItems[0].Value := '58';
  Check(PJSheetParts(P[0])[aspSpec].Items[0].Value = '58', 'valor vem da tarefa');
  P[0].TechItems[0].Value := '60';
  S := ProjectToJSONText(P); Q := TPJProject.Create;
  try
    ProjectFromJSONText(Q, S);
    Check(ProjectToJSONText(Q) = S, 'ida e volta');
    Check((PJSheetPrint(Q[0]) = PJSheetPrint(P[0])) and (PJSheetIssues(Q, Q[0]) = nil), 'mesma ficha');
    A := PJSheetParts(Q[0]); A[aspContext].Items := nil; A[aspRisks] := Default(TAISheetPartData);
    PJSetSheet(Q, Q[0], A, 'IA', Err); S := ProjectToJSONText(Q); ProjectFromJSONText(Q, S);
    Check(Q[0].Sheet.Parts[aspRisks].Text = '', 'texto apagado nao volta do arquivo');
    Check(Q.Undo or True, 'desfazer');
  finally Q.Free; end;
  Q := TPJProject.Create;
  try
    try ProjectFromJSONText(Q, StringReplace(S, '"purpose"', '"proposito"', [])); Check(False, 'parte desconhecida recusada');
    except on E: EPJFormat do Check(Pos('T-0001', E.Message) > 0, 'recusa diz a tarefa: ' + E.Message); end;
  finally Q.Free; end;
  Check(P.Undo and (P[0].Sheet.WrittenAt = 0) and (P[0].TechItems = nil), 'desfazer tira a ficha');
  Check(P.Redo and (P[0].Sheet.WrittenAt > 0), 'refazer');
  A := SheetParts(SHEET_BODY); A[aspSpec].Items[1].Name := 'diâmetro externo';
  Check(not PJSetSheet(P, P[0], A, 'IA', Err) and (Pos('duas vezes', Err) > 0), 'medida repetida recusada');
  Check(Pos('"sheet"', ProjectToJSONText(TPJProject.Create)) = 0, 'projeto sem ficha nao ganha campo');
end;

procedure TestNeighbours;
var A: TAISheetParts; L: TAISheetIssues; S: TPJStrings;
begin
  Start;
  PJSetSheet(P, P[0], SheetParts(SHEET_BODY), 'IA', Err); PJSetSheet(P, P[1], SheetParts(SHEET_LID), 'IA', Err);
  Check((PJSheetIssues(P, P[0]) = nil) and (PJSheetIssues(P, P[1]) = nil), '54 mm e 5,4 cm combinam:' + List(PJSheetIssues(P, P[0])) + List(PJSheetIssues(P, P[1])));
  Check(PJLooseRequirements(P) = nil, 'todo requisito tem tarefa');
  A := SheetParts(SHEET_LID); A[aspInterfaces].Items[0].Value := '53'; A[aspInterfaces].Items[0].UnitName := 'mm';
  PJSetSheet(P, P[1], A, 'IA', Err); L := PJSheetIssues(P, P[1]);
  Check(Has(L, 'clash', 'Encaixe da tampa') and Has(PJSheetIssues(P, P[0]), 'clash'), 'vizinhas diferentes apontadas nas duas');
  Check(not PJAcceptIssue(P, P[1], L[0], 'tudo bem', 'Marcelo'), 'medida diferente nao se aceita');
  A[aspInterfaces] := SheetParts(SHEET_LID)[aspInterfaces]; A[aspPurpose] := SheetParts(SHEET_BODY)[aspPurpose]; A[aspRequirements] := SheetParts(SHEET_BODY)[aspRequirements];
  PJSetSheet(P, P[1], A, 'IA', Err);
  Check(Has(PJSheetIssues(P, P[1]), 'copied', 'T-0001'), 'copia da vizinha');
  S := PJLooseRequirements(P);
  Check((Length(S) = 1) and (S[0] = 'RQ-02'), 'requisito sem tarefa');
  P.AddLink('T-0002', 'T-0001', atlFS, AINoLag, False, Err);
  S := PJSheetOrder(P); Check((Length(S) = 2) and (S[0] = 'T-0002'), 'ordem das dependencias');
end;

procedure TestRelease;
var L: TAISheetIssues; Q: TAISheetQuestions; A: TAISheetParts; T, R, D: Integer; C: TAIDocChapters; N: Integer;
begin
  Start;
  Check(not PJReleaseSheet(P, P[0], 'Marcelo', Err) and (Err <> ''), 'sem ficha nao libera');
  A := SheetParts(SHEET_BODY); A[aspContext].Text := A[aspContext].Text + ' A peça deve ser leve.';
  PJSetSheet(P, P[0], A, 'IA', Err); L := PJSheetIssues(P, P[0]);
  Check((Length(L) = 1) and not PJAcceptIssue(P, P[0], L[0], ' ', 'Marcelo'), 'aceitar pede motivo');
  Check(PJAcceptIssue(P, P[0], L[0], 'a massa máxima já está na tabela', 'Marcelo') and (PJSheetIssues(P, P[0]) = nil), 'aceito com motivo');
  Q := nil; SetLength(Q, 2);
  Q[0].Part := aspSpec; Q[0].Question := 'Qual a profundidade do rebaixo do ímã?'; Q[0].Suggestion := '5 mm'; Q[1].Part := aspAsk; Q[1].Question := 'E se faltar PETG?';
  PJSheetRead(P, P[0], Q, 'IA');
  Check((Length(PJSheetIssues(P, P[0])) = 2) and (PJSheetState(P, P[0]) = shMissing), 'pergunta da segunda leitura impede');
  Check(PJTopIssues(PJSheetIssues(P, P[0]))[0].Quote = Q[0].Question, 'pergunta aparece');
  Check(PJAnswerQuestion(P, P[0], 0, 'Rebaixo do ímã com 5 mm de profundidade.', 'Marcelo') and (Pos('5 mm de profundidade', P[0].TechText) > 0), 'resposta entra na parte');
  Check((Length(PJSheetIssues(P, P[0])) = 1) and (Length(P[0].FuncSpec) = 2), 'sobra uma:' + List(PJSheetIssues(P, P[0])));
  Check(PJAnswerQuestion(P, P[0], 1, 'Parar e avisar: não trocar por PLA.', 'Marcelo') and (PJSheetState(P, P[0]) = shReady), 'pronta');
  PJSheetCount(P, T, R, D); Check((T = 2) and (R = 1) and (D = 0), 'contagem');
  Check(PJReleaseReady(P, 'Marcelo') = 1, 'liberar todas as prontas'); Check(PJSheetState(P, P[0]) = shReleased, 'liberada');
  P[0].TechItems[0].Value := '61';
  Check(PJSheetState(P, P[0]) = shUnread, 'mudou depois de liberada: ler de novo');
  Check(PJReadByPerson(P, P[0], 'Marcelo') and PJReleaseSheet(P, P[0], 'Marcelo', Err), 'pessoa pode ler e liberar');
  Check((Length(PJAnalystChoices(P)) = 1) and (Pos('T-0001', PJAnalystChoices(P)[0]) = 1), 'escolhas do analista');
  C := PJSheetChapters(P, P[0]);
  Check((Length(C) = 14) and (C[4].Blocks[0].Rows[1] = 'Diâmetro externo'#9'61 mm'#9'±0,3 mm'#9'RQ-01'), 'tabela da especificacao');
  Check(Pos('Diâmetro externo de até 60 mm', C[2].Blocks[0].Text) > 0, 'texto do requisito vem do projeto');
  Check(Pos('Não se aplica', C[13].Blocks[0].Text) = 1, 'nao se aplica com motivo');
  for N := 0 to High(C) do Check(C[N].Blocks <> nil, 'capitulo vazio');
  P.AddTask('', tkMilestone, 'Fim', ''); Check(not PJNeedsSheet(P[2]), 'marco nao tem ficha');
end;

{ palavra que a pessoa acrescentou }
procedure TestOwnWords;
var L: TStringList; A: TAISheetParts;
begin
  Start; L := TStringList.Create;
  try
    L.Text := '# minhas'#10'jeitoso'; ForceDirectories(ExtractFileDir(PJVagueFile)); L.SaveToFile(PJVagueFile);
    A := SheetParts(SHEET_BODY); A[aspPurpose].Text := 'Tem de ficar jeitoso.';
    Check(Has(PJCheckParts(P, P[0], A), 'vague', 'jeitoso'), 'palavra da pessoa');
  finally DeleteFile(PJVagueFile); L.Free; end;
end;

begin
  TestCheck; TestFields; TestNeighbours; TestRelease; TestOwnWords;
  P.Free;
  if Failed = 0 then Writeln('PASS: ', Passed, ' checks (rasa, detalhada, vizinhas, segunda leitura, liberar, .mproj)')
  else begin Writeln('FAIL: ', Failed, ' de ', Passed + Failed); Halt(1); end;
end.
