program test_multiproject_projectdoc;

{ MA07: a documentacao montada dos registros, versoes, trava, texto da IA e a
  conferencia dos numeros, .mproj. }

{$mode objfpc}{$H+}{$codepage utf8}

uses {$IFDEF UNIX}cwstring,{$ENDIF}
  Classes, SysUtils, aisurvey, aifeasibilitylog, aireferencelog, aidocversions, multiproject_types, multiproject_document,
  multiproject_json, multiproject_survey, multiproject_analyst, multiproject_conflicts, multiproject_phase, multiproject_projectdoc, multiproject_approval;

var
  Passed, Failed: Integer;
  P: TPJProject;

procedure Check(Cond: Boolean; const What: string);
begin
  if Cond then Inc(Passed) else begin Inc(Failed); Writeln('FALHOU: ', What); end;
end;

procedure Answer(const AItem, AValue: string);
var Err: string;
begin
  if not P.Survey.SetItem(AItem, assAnswered, AValue, '', AValue, -1, Now, Err) then Writeln(Err);
end;

procedure Accept;
var Op: TAIFeasibilityOpinion; Err: string;
begin
  Op := Default(TAIFeasibilityOpinion); Op.Verdict := afvViable; Op.Reasons := 'Servo pequeno levanta isso.'; Op.Limits := 'A garra pode escorregar em tampa molhada.';
  Op.AssessedBy := 'IA'; Op.AcceptedBy := 'Marcelo';
  Check(P.AddFeasibility(Op, Err) <> '', 'parecer: ' + Err);
end;

{ o braco das tampinhas, com tudo respondido }
procedure Arm;
var I: Integer; Err: string; R: TAIReference;
begin
  P.Free; P := TPJProject.Create; P.Mode := pmAssisted; P.Author := 'Marcelo'; P.Name := 'Braço para tampinhas';
  for I := 0 to P.Survey.Count - 1 do Answer(P.Survey[I].Id, 'sem preferência');
  Answer('purpose', 'Pegar tampinhas e soltar numa caixa');
  Answer('sequence', 'Espera a tampinha; desce; fecha a garra; gira; solta');
  Answer('failure', 'Tenta mais uma vez; se falhar, para e acende o aviso');
  Answer('sizes', 'Alcance de 200 mm'); Answer('cost', 'Até R$ 1.500'); Answer('quantity', '1 peça'); Answer('done_when', '10 ciclos seguidos sem deixar cair');
  P.Survey.SetItem('load', assEstimated, '5 g', 'peso comum de tampinha', '', -1, Now, Err);
  P.Survey.SetItem('power', assNotApplicable, '', 'usa a fonte que já existe', 'usa a fonte', -1, Now, Err);
  P.Survey.AddRequirement('Alcance de 200 mm a partir da base', 'Régua, da base ao centro da garra', 'sizes', Now);
  P.Survey.AddRequirement('Tentar de novo uma vez e avisar se falhar', '', 'failure', Now);
  R := AIReference(arkLink, arfPerson, 'Braço do vizinho'); R.Location := 'https://exemplo.com/braco'; P.Refs.Add(R, Now, Err); P.Refs.Decide('RF-01', arsConfirmed, 'a garra', Now, Err);
  R := AIReference(arkIdea, arfAI, 'Garra de imã'); P.Refs.Add(R, Now, Err); P.Refs.Decide('RF-02', arsRejected, 'tampinha de plástico', Now, Err);
  Check(PJConfirmUnderstanding(P, Err), 'entendimento: ' + Err);
end;

function Chapter(const AId: string): string;
var K: Integer; C: TAIDocChapters;
begin
  C := P.Docs[P.Docs.Last].Chapters; K := AIDocChapterIndex(C, AId);
  if K < 0 then Result := '' else Result := AIDocPlain([C[K]]);
end;

procedure TestBuild;
var S: string; C: TAIDocChapters; I: Integer;
begin
  Arm;
  Check((PJWriteDoc(P) <> '') and (P.Docs.Count = 0) and (PJPhase(P) = phUnderstand), 'sem viabilidade aceita, nao escreve');
  Accept;
  Check((Pos('documentação', P.DecisionLock) > 0) and (PJPhase(P) = phDocument) and (PJPhaseInfo(P, phProduce).State = psFuture), 'viavel: falta a documentacao: ' + P.DecisionLock);
  S := PJWriteDoc(P); Check((S = '') and (P.Docs.Count = 1) and (Length(P.Docs[0].Chapters) = PJ_CHAPTERS), 'escreveu: ' + S);
  for I := 0 to High(P.Docs[0].Chapters) do
    Check((Length(P.Docs[0].Chapters[I].Blocks) > 0) and (Pos(IntToStr(I + 1) + '. ', P.Docs[0].Chapters[I].Title) = 1), 'capitulo ' + IntToStr(I + 1) + ' tem conteudo');
  { quem nao viu a conversa responde: o que e, o que faz quando da errado, quanto custa, como conferir }
  Check(Pos('Pegar tampinhas e soltar numa caixa', Chapter('what')) > 0, 'o que e');
  Check(Pos('acende o aviso', Chapter('how')) > 0, 'quando da errado');
  Check((Pos('R$ 1.500', Chapter('time_cost')) > 0) and (Pos('10 ciclos', Chapter('done')) > 0), 'quanto custa e como conferir');
  Check((Pos('RQ-01 | Alcance de 200 mm a partir da base | Régua', Chapter('requirements')) > 0) and (Pos('RQ-02', Chapter('requirements')) > 0), 'requisitos: ' + Chapter('requirements'));
  Check((Pos('5 g (estimativa: peso comum de tampinha)', Chapter('specs')) > 0) and (Pos('não se aplica (usa a fonte que já existe)', Chapter('specs')) > 0), 'estimativa ao lado do numero: ' + Chapter('specs'));
  Check((Pos('RF-01', Chapter('references')) > 0) and (Pos('RF-02', Chapter('references')) = 0) and (Pos('RF-02', Chapter('decisions')) > 0) and
    (Pos('tampinha de plástico', Chapter('decisions')) > 0), 'a confirmada entra; a descartada, com o motivo');
  Check((Pos('escorregar', Chapter('risks')) > 0) and (Pos('estimativa', Chapter('risks')) > 0) and (Pos('Marcelo', Chapter('feasibility')) > 0), 'riscos e parecer');
  C := PJBuildDoc(P);
  Check(AIDocPrint(C) = P.Docs[0].Print, 'gerada duas vezes, a mesma impressao');
  Check(Pos('a definir', LowerCase(AIDocPlain(C))) = 0, 'nada "a definir"');
end;

procedure TestVersions;
var Err, S1: string; Q: TPJProject;
begin
  Check((Pos('confirmar a versão 1', P.DecisionLock) > 0) and (PJPhase(P) = phDocument), 'rascunho espera a pessoa: ' + P.DecisionLock);
  Check(not PJConfirmDoc(P, '', Err) and (Err <> ''), 'confirmar pede quem');
  Check(PJConfirmDoc(P, 'Marcelo', Err) and (P.DocumentLock = '') and (PJPhase(P) = phApprove) and (PJPhaseInfo(P, phDocument).State = psDone), 'confirmada passa para a aprovacao: ' + Err + P.DecisionLock);
  Check((P.DecisionLock <> '') and PJWaiveApproval(P, Err) and (P.DecisionLock = '') and (PJPhase(P) = phProduce), 'dispensada a aprovacao, libera: ' + Err + P.DecisionLock);
  P.Undo; Check(P.Docs[0].State = adsDraft, 'um desfazer'); P.Redo;
  { mudar uma medida envelhece na hora }
  Check(PJCorrectItem(P, 'sizes', 'Alcance de 210 mm', Err), 'corrigir: ' + Err);
  Check(not P.DocCurrent and (P.DecisionLock <> '') and (P.Docs[0].State = adsConfirmed), 'a versao envelhece e nao muda');
  Check(not PJConfirmDoc(P, 'Marcelo', Err), 'velha nao se confirma');
  Check(PJConfirmUnderstanding(P, Err), 'confere de novo: ' + Err);
  if P.FeasibilityLock <> '' then Accept;
  Check(Pos('versão 2', P.DecisionLock) > 0, 'pede a versao 2: ' + P.DecisionLock);
  Check((PJWriteDoc(P) = '') and (P.Docs.Count = 2) and (Pos('210 mm', Chapter('specs')) > 0) and PJConfirmDoc(P, 'Marcelo', Err) and (P.Docs[0].State = adsReplaced), 'versao 2');
  Q := TPJProject.Create;
  try
    S1 := ProjectToJSONText(P); ProjectFromJSONText(Q, S1);
    Check((Q.Docs.Count = 2) and Q.DocCurrent and (Q.DecisionLock = '') and (ProjectToJSONText(Q) = S1), '.mproj ida e volta');
    try ProjectFromJSONText(Q, StringReplace(S1, 'R$ 1.500', 'R$ 9.500', [rfReplaceAll])); Err := 'abriu'; except on E: Exception do Err := E.Message; end;
    Check(Pos('impressao', Err) > 0, 'documento adulterado e recusado: ' + Err);
    Q.Docs.Clear; Check(Pos('"documents"', ProjectToJSONText(Q)) = 0, 'sem documentacao o arquivo nao tem a chave');
  finally Q.Free; end;
end;

procedure TestOld;
var T: TPJTask;
begin
  Arm; Accept;
  T := P.AddTask('', tkPart, 'Montar', '');
  Check(P.DocumentLock <> '', 'tarefa planejada nao dispensa a documentacao');
  T.State := tsInProgress;
  Check((P.DocumentLock = '') and (PJPhaseInfo(P, phDocument).State = psMissing), 'projeto que ja produzia segue como estava');
  P.Mode := pmManual; T.State := tsPlanned;
  Check((P.DocumentLock = '') and (PJWriteDoc(P) <> ''), 'manual nao muda');
end;

procedure TestProse;
const F = '{"format":"MultiProject.AIChapter","schema_version":1,"chapter":"what","paragraphs":[%s]}';
var L: TPJStrings; Why, C, Facts_: string; N: Integer;

  procedure Good(const AText, AWhat: string);
  begin Check(PJCheckProse(AText, Facts_, Why), AWhat + ': ' + Why); end;
  procedure Bad(const AText, AWhat: string);
  begin Check(not PJCheckProse(AText, Facts_, Why) and (Why <> ''), AWhat); end;

begin
  Facts_ := 'RQ-01 | Alcance de 200 mm | até 1.500 reais | 0,5 kg | D-0002 | três vezes | 10 ciclos';
  Good('O RQ-01 pede 200 mm.', 'o que existe');
  C := Facts_; Facts_ := 'Parecido | não se aplica (A pessoa não tem) | 1' + LineEnding + 'Medidas | Cubo com 40 mm de lado';
  Good('O cubo tem 40 mm de lado.', 'medida depois de um "não se aplica"');
  Bad('O cubo tem 40 cm de lado.', 'outra unidade ali tambem');
  Facts_ := C;
  Good('Custa até 1500 reais e pesa 0,5 kg; são 10 ciclos, três vezes.', 'milhar e decimal');
  Good('O braço (D-0002) termina a frase com 200.', 'ponto final nao e decimal');
  Bad('O alcance é de 250 mm.', 'numero inventado');
  Bad('Pesa 200 g.', 'numero certo com a unidade errada');
  Bad('O RQ-09 pede isso.', 'id inventado');
  Bad('São sete etapas.', 'numero por extenso inventado');
  Good('Tem dez ciclos.', 'por extenso do que existe');
  Bad('A cor é a definir.', 'a definir');
  Good('Os seismógrafos não são citados.', 'numero dentro de palavra nao conta');

  Arm; Accept; Check(PJWriteDoc(P) = '', 'rascunho');
  C := PJChapterContext(P, 'what');
  Check((Length(PJMissingProse(P)) = 5) and (Pos('RQ-01', PJChapterPrompt(P, 'what')) > 0), 'cinco capitulos esperam texto');
  Check(PJParseChapter(Format(F, ['"Um braço que alcança 200 mm."']), L, Why, C) and (Length(L) = 1), 'aceita: ' + Why);
  Check(PJApplyChapter(P, 'what', L) and (Pos('Um braço que alcança', Chapter('what')) > 0) and (Length(PJMissingProse(P)) = 4), 'entra no capitulo');
  Check(not PJParseChapter(Format(F, ['"Alcança 999 mm."']), L, Why, C) and (Pos('999', Why) > 0) and (L = nil), 'numero inventado recusa o capitulo: ' + Why);
  Check(not PJParseChapter(Format(F, ['']), L, Why, C), 'sem paragrafo');
  Check(not PJParseChapter(StringReplace(Format(F, ['"x"']), '"what"', '"how"', []), L, Why, C), 'outro capitulo');
  Check(not PJParseChapter('oi', L, Why, C), 'fora do contrato');
  { mudou outro capitulo: este texto fica }
  N := P.Docs.Count;
  Answer('failure', 'Para e acende a luz'); Check(PJConfirmUnderstanding(P, Why), Why); if P.FeasibilityLock <> '' then Accept;
  Check((PJWriteDoc(P) = '') and (P.Docs.Count = N) and (Pos('Um braço que alcança', Chapter('what')) > 0) and (Pos('acende a luz', Chapter('how')) > 0), 'o texto do capitulo que nao mudou continua');
  { mudou a medida que ele cita: sai }
  Answer('sizes', 'Alcance de 210 mm'); P.Survey.SwapRequirement('RQ-01', 'Alcance de 210 mm a partir da base', Now); Check(PJConfirmUnderstanding(P, Why), Why); if P.FeasibilityLock <> '' then Accept;
  Check((PJWriteDoc(P) = '') and (Pos('Um braço que alcança', Chapter('what')) = 0), 'o texto que cita a medida antiga sai');
end;

begin
  Passed := 0; Failed := 0; P := nil;
  TestBuild; TestVersions; TestOld; TestProse;
  P.Free;
  if Failed = 0 then Writeln(Format('PASS: %d checks (capitulos, versoes, trava, texto da IA, .mproj)', [Passed]))
  else begin Writeln(Format('FAIL: %d de %d checks', [Failed, Passed + Failed])); Halt(1); end;
end.
