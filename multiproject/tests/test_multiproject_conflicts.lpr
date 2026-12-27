program test_multiproject_conflicts;

{ MA06: o que nao combina. Contas do programa, uma por uma; saidas com um
  desfazer; leitura da IA, que so pergunta; .mproj. }

{$mode objfpc}{$H+}{$codepage utf8}

uses {$IFDEF UNIX}cwstring,{$ENDIF}
  Classes, SysUtils, DateUtils, fpjson, aisurvey, aireferencelog, aiconflictlog, multiproject_types, multiproject_document, multiproject_json,
  multiproject_survey, multiproject_analyst, multiproject_conflicts;

var
  Passed, Failed: Integer;
  P: TPJProject;

procedure Check(Cond: Boolean; const What: string);
begin
  if Cond then Inc(Passed) else begin Inc(Failed); Writeln('FALHOU: ', What); end;
end;

procedure Fresh;
begin
  P.Free; P := TPJProject.Create; P.Mode := pmAssisted; P.Author := 'Marcelo';
end;

procedure Req(const AText: string; const AItem: string = 'looks');
begin
  P.Survey.AddRequirement(AText, '', AItem, EncodeDate(2026, 12, 27));
end;

procedure Answer(const AItem, AValue: string);
var Err: string;
begin
  if not P.Survey.SetItem(AItem, assAnswered, AValue, '', AValue, -1, Now, Err) then Writeln(Err);
end;

{ '' = nada; '!valor' = trava; '?part' = pergunta }
function Rules: string;
var C: TAIConflict;
begin
  Result := '';
  for C in PJFindConflicts(P, PJStatements(P)) do
  begin
    if Result <> '' then Result := Result + ' ';
    if C.Certain then Result := Result + '!' + C.Rule else Result := Result + '?' + C.Rule;
  end;
end;

procedure Pair(const A, B, AWant: string);
begin
  Fresh; Req(A); Req(B);
  Check(Rules = AWant, Format('%s + %s: "%s", esperado "%s"', [A, B, Rules, AWant]));
  Fresh; Req(B); Req(A);
  Check(Rules = AWant, Format('na outra ordem, %s + %s: "%s", esperado "%s"', [B, A, Rules, AWant]));
end;

procedure TestPairs;
begin
  { mesma grandeza }
  Pair('Largura de 300 mm', 'Largura de 30 cm', '');
  Pair('Largura de 300 mm', 'Largura de 35 cm', '!value');
  Pair('Peso no máximo 2 kg', 'Pesa pelo menos 3 kg', '!value');
  Pair('Peso do robô até 2 kg', 'O robô pesa 1.500 g', '');
  Pair('Furo de 5 mm', 'Furo de 8 mm', '?value');
  Pair('Largura interna de 280 mm', 'Largura externa de 300 mm', '');
  Pair('Peso máximo de 2 kg', 'Peso do motor 3 kg', '?part');
  Pair('Altura mínima de 100 mm', 'Altura do botão 5 mm', '');
  Pair('Suporta carga de 5 kg', 'Peso até 2 kg', '');
  Pair('Altura de 30 mm', 'Altura de 2 kg', '?unit');
  Pair('Custa até R$ 500', 'Custo de R$ 800', '!value');
  Pair('Temperatura até 60 °C', 'Temperatura de 80 °C', '!value');
  Pair('Parafuso M3 na base', 'Parafuso M5 na tampa', '');
  { cabe dentro }
  Pair('Gabinete com no máximo 300 mm', 'Conjunto interno de 380 mm', '!inside');
  Pair('Gabinete com no máximo 300 mm', 'Conjunto interno de 280 mm', '');
  Pair('Gabinete com no máximo 40 cm', 'Conjunto interno de 380 mm', '');
  Pair('Largura do gabinete até 300 mm', 'Conjunto interno de 380 mm', '?inside');
  Pair('Caixa de 200x100x50 mm', 'Placa interna de 190x90x60 mm', '!inside');
  Pair('Caixa de 200x100x50 mm', 'Placa interna de 90x40x190 mm', '');
  Pair('Gabinete de 300 mm', 'Parede interna do gabinete com 380 mm', '');
end;

procedure TestSums;
begin
  Fresh; Req('Custo total até R$ 500'); Req('Motor custa R$ 300'); Req('Chapa custa R$ 250');
  Check(Rules = '!sum', 'soma passa do limite: ' + Rules);
  Check(Pos('R$ 300,00 + R$ 250,00 = R$ 550,00', PJFindConflicts(P, PJStatements(P))[0].Reason) = 1, 'a conta inteira: ' + PJFindConflicts(P, PJStatements(P))[0].Reason);
  Fresh; Req('Custo total até R$ 600'); Req('Motor custa R$ 300'); Req('Chapa custa R$ 250');
  Check(Rules = '', 'soma dentro do limite');
  Fresh; Req('Peso total até 2 kg'); Req('Motor pesa 1,5 kg'); Req('Base pesa 800 g');
  Check(Rules = '!sum', 'pesos em unidades diferentes: ' + Rules);
  Fresh; Req('Custo total até R$ 500'); Req('Motor A custa R$ 300 ou o motor B custa R$ 350');
  Check(Rules = '?sum', 'uma escolha nao e soma certa: ' + Rules);
end;

procedure TestLimits;
var D: string;
begin
  Fresh; Answer('resources', 'Impressora 3D de 220x220x250 mm'); Req('Peça de 400 mm', 'sizes');
  Check(Rules = '?machine', 'maior que a maquina e pergunta: ' + Rules);
  Fresh; Answer('resources', 'Impressora 3D de 220x220x250 mm e mesa CNC de 600x400 mm'); Req('Peça de 400 mm', 'sizes');
  Check(Rules = '', 'a maior maquina serve');
  Fresh; Answer('deadline', '10/01/2020'); Check(Rules = '!deadline', 'prazo que ja passou: ' + Rules);
  D := FormatDateTime('dd"/"mm"/"yyyy', Date + 7);
  Fresh; Answer('deadline', 'até ' + D); Answer('quantity', '100 peças'); Req('Imprimir leva 2 h cada', 'speed');
  Check(Rules = '?time', '200 h em uma semana: ' + Rules);
  Fresh; Answer('deadline', 'até ' + D); Answer('quantity', '2 peças'); Req('Imprimir leva 2 h cada', 'speed');
  Check(Rules = '', '4 h em uma semana: ' + Rules);
end;

procedure TestSources;
var R: TAIReference; Err: string;
begin
  Fresh; Answer('sizes', 'Largura até 300 mm'); Req('Largura até 300 mm', 'sizes');
  Check((Rules = '') and (Length(PJStatements(P)) = 2) and not PJStatements(P)[1].Sums, 'a resposta e o requisito dela sao a mesma coisa');
  Answer('sizes', 'Largura até 300 mm'); Req('Largura mínima de 350 mm', 'environment');
  Check(Rules = '!value', 'conta uma vez so: ' + Rules);
  { medida nunca sai de imagem }
  Fresh; Req('Gabinete com no máximo 300 mm');
  R := AIReference(arkImage, arfPerson, 'Foto'); R.Location := 'a.png'; P.Refs.Add(R, Now, Err); P.Refs.Decide('RF-01', arsConfirmed, 'conjunto interno de 380 mm', Now, Err);
  Check(Rules = '', 'imagem nao entra em conta');
  R := AIReference(arkLink, arfPerson, 'Catálogo'); R.Location := 'https://exemplo.com'; P.Refs.Add(R, Now, Err);
  Check(Rules = '', 'endereco sem confirmar nao entra');
  P.Refs.Decide('RF-02', arsConfirmed, 'conjunto interno de 380 mm', Now, Err);
  Check(Rules = '!inside', 'endereco confirmado entra');
  PJCheckConflicts(P);
  Check((Length(PJConflictWays(P, 0)) = 1) and (PJConflictWays(P, 0)[0].Ref = 'RQ-01'), 'referencia nao se muda por aqui');
end;

procedure TestSolve;
var W: TPJWays; Err: string; I: Integer; Q: TPJProject; S1: string;
begin
  Fresh; for I := 0 to P.Survey.Count - 1 do Answer(P.Survey[I].Id, 'x');
  Answer('sizes', 'Gabinete com no máximo 300 mm'); Req('Gabinete com no máximo 300 mm', 'sizes'); Req('Conjunto interno de 380 mm', 'materials'); Req('Gabinete mede no máximo 350 mm', 'place');
  PJCheckConflicts(P);
  Check((P.Conflicts.Count = 2) and (P.Conflicts.BlockingCount = 2) and (Pos('CF-01', P.DecisionLock) > 0), 'trava: ' + P.DecisionLock);
  Check(P.Conflicts[0].Reason = '300 mm de espaço, menos 380 mm do que vai dentro: faltam 80 mm.', P.Conflicts[0].Reason);
  Check(not PJConfirmUnderstanding(P, Err) and (Err = P.ConflictLock), 'nao fecha o entendimento: ' + Err);
  W := PJConflictWays(P, 0);
  Check((Length(W) = 2) and (W[0].Caption = 'Mudar RQ-01 para 380 mm') and (W[1].NewText = 'Conjunto interno de 300 mm'), 'as duas saidas');
  if Length(W) <> 2 then Exit;
  Check((Pos('Medidas', W[0].Effect) > 0) and (Pos('não combinar com RQ-03', W[0].Effect) = 0) and (W[1].Effect = 'não muda mais nada'), 'o que cada uma muda: ' + W[0].Effect + ' / ' + W[1].Effect);
  Check(PJSolveConflict(P, 'CF-01', W[0], Err) and (P.Survey[P.Survey.IndexOf('sizes')].Value = 'Gabinete com no máximo 380 mm') and
    (P.Survey.Requirements[3].Text = 'Gabinete com no máximo 380 mm') and not P.Survey.InForce(0), 'muda o requisito e a resposta de onde ele saiu: ' + Err);
  Check((P.Conflicts[0].State = acsResolved) and (P.Conflicts[0].By = 'Marcelo') and (P.Conflicts.BlockingCount = 1), 'resolvida; a do RQ-03 continua');
  P.Undo;
  Check((P.Survey.InForce(0)) and (P.Conflicts[0].State = acsOpen) and (P.Survey[P.Survey.IndexOf('sizes')].Value = 'Gabinete com no máximo 300 mm'), 'um desfazer');
  P.Redo;
  { descartar guarda o motivo e nao volta }
  Check(not PJDismissConflict(P, 'CF-02', ' ', Err) and (Err <> ''), 'descartar pede o motivo');
  Check(PJDismissConflict(P, 'CF-02', 'fica metade para fora', Err) and (P.ConflictLock = ''), 'descartada: ' + Err);
  PJCheckConflicts(P);
  Check(P.Conflicts.OpenCount = 0, 'nao volta');
  { o arquivo guarda tudo }
  Q := TPJProject.Create;
  try
    S1 := ProjectToJSONText(P); ProjectFromJSONText(Q, S1);
    Check((Q.Conflicts.Count = 2) and (Q.Conflicts[1].Resolution = 'fica metade para fora') and (ProjectToJSONText(Q) = S1), '.mproj ida e volta');
    Q.Conflicts.Clear;
    Check(Pos('"conflicts"', ProjectToJSONText(Q)) = 0, 'sem contradicao o arquivo nao tem a chave');
  finally Q.Free; end;
  Check(PJConfirmUnderstanding(P, Err), 'agora fecha: ' + Err);
  { corrigir a resposta confere sozinho }
  Check(PJCorrectItem(P, 'materials', 'Conjunto interno de 500 mm', Err) and (P.Conflicts.BlockingCount = 2), 'item mudou: confere de novo');
  Check(PJCorrectItem(P, 'materials', 'Aço', Err) and (P.Conflicts.OpenCount = 0) and (P.Conflicts[P.Conflicts.Count - 1].State = acsGone), 'e some sozinha');
  { manual nao confere }
  Fresh; P.Mode := pmManual; Req('Largura 300 mm'); Req('Largura 400 mm'); PJCheckConflicts(P);
  Check((P.Conflicts.Count = 0) and (P.DecisionLock = ''), 'manual fica como era');
end;

procedure TestReading;
const F = '{"format":"MultiProject.AICongruence","schema_version":1,"suspicions":[%s]}';
var L: TPJSuspicions; Why, C: string; N: Integer;

  procedure Bad(const AText, AWhat: string);
  begin Check(not PJParseCongruence(Format(F, [AText]), L, Why, C) and (Why <> '') and (Length(L) = 0), AWhat + ': ' + Why); end;

begin
  Fresh; Req('Funciona debaixo de chuva'); Req('Caixa de papelão'); Answer('users', 'Crianças');
  C := PJCongruenceContext(P);
  Check(Pos('RQ-02', PJCongruencePrompt(P)) > 0, 'o pedido leva os ids');
  Bad('{"refs":["RQ-01","RQ-77"],"reason":"x"}', 'id que nao existe e recusado');
  Bad('{"refs":["RQ-01"],"reason":"x"}', 'um lado so');
  Bad('{"refs":["RQ-01","RQ-01"],"reason":"x"}', 'o mesmo lado duas vezes');
  Bad('{"refs":["RQ-01","RQ-02"],"reason":""}', 'sem motivo');
  Bad('7', 'item que nao e objeto');
  Check(not PJParseCongruence('{"format":"outro"}', L, Why, C), 'outro contrato');
  Check(PJParseCongruence(Format(F, ['']), L, Why, C) and (Length(L) = 0), 'nada suspeito: ' + Why);
  Check(PJParseCongruence(Format(F, ['{"refs":["RQ-01","RQ-02"],"reason":"Papelão aguenta chuva?"},{"refs":["users","RQ-02"],"reason":"Outra?"}']), L, Why, C), 'aceita: ' + Why);
  N := PJApplyCongruence(P, L, PJConflictMark(P));
  Check((N = 2) and (P.Conflicts.OpenCount = 2) and (P.Conflicts.BlockingCount = 0) and (P.ConflictLock = '') and (P.Conflicts.Checked = PJConflictMark(P)), 'a IA so pergunta');
  Check(Length(PJConflictWays(P, 0)) = 0, 'sem conta nao ha saida pronta');
  Check(PJDismissConflict(P, 'CF-01', 'fica coberta', Why) and (PJApplyCongruence(P, L, 'x') = 0), 'suspeita descartada nao reaparece');
  Check(PJConfirmConflict(P, 'CF-02') and (P.Conflicts.BlockingCount = 1), 'com o sim da pessoa, trava');
  PJCheckConflicts(P); Check(P.Conflicts.BlockingCount = 1, 'a conferencia do programa nao derruba a que a pessoa confirmou');
  PJCorrectItem(P, 'users', 'Adultos', Why);
  Check((P.Conflicts[1].State = acsGone) and (P.Conflicts.Checked <> PJConflictMark(P)), 'o item mudou: sai, e a IA pode ler de novo');
end;

begin
  Passed := 0; Failed := 0; P := nil;
  TestPairs; TestSums; TestLimits; TestSources; TestSolve; TestReading;
  P.Free;
  if Failed = 0 then Writeln(Format('PASS: %d checks (contas, saidas, leitura da IA, desfazer, .mproj)', [Passed]))
  else begin Writeln(Format('FAIL: %d de %d checks', [Failed, Passed + Failed])); Halt(1); end;
end.
