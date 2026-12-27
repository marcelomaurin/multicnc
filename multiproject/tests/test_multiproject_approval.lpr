program test_multiproject_approval;

{ MA08: aprovacao opcional. A trava, quem aprova, a fala "a Carla aprovou", a
  versao nova, o historico e o arquivo. }

{$mode objfpc}{$H+}{$codepage utf8}

uses {$IFDEF UNIX}cwstring,{$ENDIF}
  Classes, SysUtils, aisurvey, aifeasibilitylog, aiapprovallog, multiproject_lang, multiproject_types, multiproject_document,
  multiproject_json, multiproject_survey, multiproject_analyst, multiproject_phase, multiproject_projectdoc, multiproject_approval,
  multiproject_ai_contract, multiproject_rules, multiproject_states;

var
  Passed, Failed: Integer;
  P: TPJProject;
  Err: string;

procedure Check(Cond: Boolean; const What: string);
begin
  if Cond then Inc(Passed) else begin Inc(Failed); Writeln('FALHOU: ', What); end;
end;

procedure Accept;
var Op: TAIFeasibilityOpinion;
begin
  Op := Default(TAIFeasibilityOpinion); Op.Verdict := afvViable; Op.Reasons := 'Dá para fazer.'; Op.AssessedBy := 'IA'; Op.AcceptedBy := 'Marcelo';
  Check(P.AddFeasibility(Op, Err) <> '', 'parecer: ' + Err);
end;

{ escreve e confirma a versao da vez }
procedure Document;
var Why: string;
begin
  Check(PJConfirmUnderstanding(P, Err) or P.Survey.Confirmed, 'entendimento: ' + Err);
  if P.FeasibilityLock <> '' then Accept;
  Why := PJWriteDoc(P);
  Check((Why = '') and PJConfirmDoc(P, 'Marcelo', Why), 'documentacao: ' + Why);
end;

procedure Start;
var I: Integer;
begin
  P.Free; P := TPJProject.Create; P.Mode := pmAssisted; P.Author := 'Marcelo'; P.Name := 'Braço para tampinhas';
  for I := 0 to P.Survey.Count - 1 do
    P.Survey.SetItem(P.Survey[I].Id, assAnswered, 'sem preferência', '', 'sem preferência', -1, Now, Err);
  P.Survey.SetItem('purpose', assAnswered, 'Pegar tampinhas', '', 'Pegar tampinhas', -1, Now, Err);
  P.Survey.SetItem('sizes', assAnswered, 'Alcance de 200 mm', '', 'Alcance de 200 mm', -1, Now, Err);
  P.Survey.AddRequirement('Alcance de 200 mm a partir da base', 'Régua', 'sizes', Now);
  Document;
end;

function Hear(const S: string): TPJHeard;
begin
  Result := PJHear(P, S, Now);
end;

function Tell(const S: string): Boolean;
var H: TPJHeard;
begin
  H := Hear(S);
  Result := (H.Kind = hkAnswer) and (H.Approver <> '') and PJRecordAnswer(P, H, Err);
end;

{ mudar uma medida e fechar a versao seguinte }
procedure Grow(const ASize: string);
begin
  Check(PJCorrectItem(P, 'sizes', ASize, Err), 'corrigir: ' + Err);
  Document;
end;

procedure TestLock;
var Id, Why, S: string;

  procedure Refused(const AWhen: string);
  begin
    Check((PJImportAIPlan(P, '{}', 'x', Why) = -1) and (Why = P.ApprovalLock), AWhen + ': tarefa por IA recusada');
    Check((PJGenerateSuggestions(P, Why) = -1) and (Why = P.ApprovalLock), AWhen + ': tarefa por regra recusada');
    Check(not PJDecideSuggestions(P, [], True, Why) and (Why = P.ApprovalLock), AWhen + ': aceitar sugestao recusado');
    Check(not CanSetState(P, Id, tsInProgress, Why) and (Pos(P.ApprovalLock, Why) > 0), AWhen + ': avancar tarefa recusado');
  end;

begin
  Start;
  Id := P.AddTask('', tkPart, 'Montar', '').Id;
  Check((P.DecisionLock = PJT('Falta dizer se este projeto precisa de aprovação.')) and (PJPhase(P) = phApprove) and (PJPhaseInfo(P, phApprove).State = psCurrent), 'pergunta: ' + P.DecisionLock);
  Check(Pos('"approval"', ProjectToJSONText(P)) = 0, 'sem escolha, o arquivo nao tem a chave');
  Refused('sem escolha');
  Check(PJWaiveApproval(P, Err) and (P.DecisionLock = '') and (PJPhase(P) = phProduce) and (PJPhaseInfo(P, phApprove).State = psDone) and
    (P.ApprovalText = 'Aprovação dispensada por Marcelo.'), 'dispensada libera e diz quem: ' + P.ApprovalText);
  Check(PJNeedApproval(P, Err) and (Pos('quem aprova', P.DecisionLock) > 0), 'mudou de ideia: falta quem');
  Check(not PJSendRequest(P, Err) and (Err <> ''), 'sem aprovador nao se pede');
  Check(PJAddApprovers(P, AIReadApprovers('Carla Souza, carla@x.com'), Err) and (Pos('Falta pedir a aprovação da versão 1', P.DecisionLock) = 1), 'com quem, falta pedir');
  Refused('sem pedido');
  Check(PJSendRequest(P, Err) and (P.DecisionLock = 'Aguardando a aprovação de Carla Souza. A produção começa depois.') and (PJPhaseInfo(P, phApprove).State = psWaiting), 'aguardando: ' + P.DecisionLock);
  Refused('aguardando');
  Check(P.Modified, 'aprovacao marca o projeto como alterado');
  { as duas falas: a pessoa conta e confirma }
  Check(PJAnswerLine(P, Hear('a Carla aprovou por mensagem'), Now) = 'Carla Souza aprovou a versão 1, hoje, por mensagem', 'rascunho: ' + PJAnswerLine(P, Hear('a Carla aprovou por mensagem'), Now));
  Check(P.DecisionLock <> '', 'ouvir nao libera');
  Check(Tell('a Carla aprovou por mensagem') and (P.DecisionLock = '') and (P.Approval.Answers[0].Form = aafReported) and
    (P.ApprovalText = 'Versão 1 aprovada: Carla Souza, informado por Marcelo.'), 'registrada como informada: ' + P.ApprovalText);
  Check(CanSetState(P, Id, tsInProgress, Why), 'aprovada libera a tarefa: ' + Why);
  { desfazer, salvar, abrir }
  P.BeginChange('Nome'); P.Name := 'Outro'; P.EndChange; S := P.Approval.ToJSON.AsJSON;
  P.Undo; Check((P.Approval.AnswerCount = 1) and (P.Name <> 'Outro') and (P.Approval.ToJSON.AsJSON = S), 'desfazer nao mexe na aprovacao');
  P.Undo; P.Undo; Check(P.Approval.AnswerCount = 1, 'nem desfazer o que veio antes dela'); P.Redo; P.Redo;
  Check(P.DecisionLock = '', 'refazer volta ao aprovado: ' + P.DecisionLock);
  { mudar uma medida }
  Grow('Alcance de 210 mm');
  Check((Pos('valia para a versão 1. Falta pedir a da versão 2', P.DecisionLock) > 0) and (P.Approval.AnswerCount = 1), 'medida mudada vence a aprovacao: ' + P.DecisionLock);
  Refused('vencida');
  Check(Pos('desde a versão 1', PJRequestText(P)) > 0, 'o pedido novo diz o que mudou');
  { a resposta da versao antiga chega depois }
  PJSendRequest(P, Err);
  Check(Tell('a Carla aprovou a versão 1') and (Pos('Aguardando', P.DecisionLock) = 1), 'resposta da 1 nao libera a 2');
  Check(Tell('Carla pediu mudança: falta dizer o peso') and (P.DecisionLock = 'Carla Souza pediu mudança na versão 2: falta dizer o peso') and (PJPhase(P) = phApprove), 'mudanca com as palavras dela: ' + P.DecisionLock);
  Refused('com mudanca pedida');
end;

procedure TestHear;
var H: TPJHeard; D: TAIApprovalDecision; T: TDateTime; S: string;
begin
  Start; PJAddApprovers(P, AIReadApprovers('Carla Souza, carla@x.com; Bruno Lima; Carla Dias, dias@x.com'), Err);
  Check(Hear('a Carla aprovou').Kind = hkNone, 'sem pedido, nao ouve'); PJSendRequest(P, Err);
  H := Hear('A Carla aprovou'); Check((H.Kind = hkAnswer) and (H.Approver = '') and (Length(H.Candidates) = 2), 'duas Carlas: pergunta qual');
  Check(Hear('a Carla Souza aprovou').Approver = 'AP-1', 'nome inteiro decide');
  Check(Hear('a Carla (dias@x.com) aprovou').Approver = 'AP-3', 'o contato tambem');
  Check((Hear('acho que o Bruno aprovou').Kind = hkUnsure) and (Hear('o Bruno aprovou?').Kind = hkUnsure) and (Hear('talvez o Bruno tenha aprovado').Kind = hkUnsure), 'palpite nao e resposta');
  Check(Hear('o Bruno ainda não aprovou').Kind = hkStill, 'ainda nao');
  H := Hear('o Bruno não aprovou porque ficou caro'); Check((H.Decision = aadRejected) and (H.Reason = 'ficou caro'), 'nao aprovou: ' + H.Reason);
  H := Hear('Pedro Alves aprovou ontem'); Check((H.Name = 'Pedro Alves') and (H.Approver = '') and (H.Candidates = nil) and (Trunc(H.At) = Date - 1), 'fora da lista: ' + H.Name);
  Check((Hear('usar material aprovado para alimento').Kind = hkNone) and (Hear('o Bruno vai comprar o motor').Kind = hkNone) and (Hear('quero garra de silicone').Kind = hkNone), 'conversa comum nao e resposta');
  H := Hear('o Bruno aprovou em 01/02/2026 por e-mail'); Check((H.Through = 'por e-mail') and (FormatDateTime('dd/mm/yyyy', H.At) = FormatDateTime('dd/mm/yyyy', EncodeDate(2026, 2, 1))), 'data e meio');
  Check(Length(Hear('o projeto foi aprovado').Candidates) = 3, 'sem nome: pergunta quem');
  { quem nao esta na lista nao aprova }
  H := Hear('Pedro aprovou'); Check(not PJRecordAnswer(P, H, Err) and (Pos('aprovadores', Err) > 0), 'fora da lista e recusado: ' + Err);
  { a frase montada e entendida de volta: e assim que Corrigir funciona }
  T := Now;
  for D := Low(D) to High(D) do
  begin
    H := Default(TPJHeard); H.Approver := 'AP-2'; H.Decision := D; H.Version := 1; H.At := T - 1; H.Through := 'por telefone';
    S := PJAnswerLine(P, H, T); H := PJHear(P, S, T);
    Check((H.Kind = hkAnswer) and (H.Approver = 'AP-2') and (H.Decision = D) and (H.Version = 1) and (Trunc(H.At) = Trunc(T) - 1) and (H.Through = 'por telefone'), 'ida e volta: ' + S);
  end;
end;

procedure TestRules;
var R: TAIApprovalRules; Q: TPJProject; S, H: string;

  procedure Fresh(AQuorum: Integer; AChange: TAIApprovalChange);
  begin
    Start; PJAddApprovers(P, AIReadApprovers('Carla; Bruno'), Err);
    R := P.Approval.Rules; R.Quorum := AQuorum; R.Change := AChange; Check(PJSetApprovalRules(P, R, Err), 'regra: ' + Err); PJSendRequest(P, Err);
  end;

begin
  Fresh(1, aacAlways); Check(Tell('o Bruno aprovou') and (P.DecisionLock = ''), 'um so: o primeiro libera');
  Check(PJRulesText(P.Approval.Rules) = 'Basta um aprovar. Mudança no projeto volta para aprovação.', PJRulesText(P.Approval.Rules));
  Fresh(0, aacAlways); Check(Tell('o Bruno aprovou') and (Pos('Aguardando a aprovação de Carla.', P.DecisionLock) = 1), 'todos: falta a Carla');
  Check(Pos('Bruno: aprovou, informado por Marcelo, hoje', PJApproversText(P, Now)) > 0, PJApproversText(P, Now));
  Check(Pos('Carla: aguardando desde hoje', PJApproversText(P, Now)) > 0, 'e ha quanto tempo');
  Check(Tell('a Carla aprovou') and (P.DecisionLock = ''), 'todos: o ultimo libera');
  { a regra mantem }
  Fresh(1, aacNever); Tell('o Bruno aprovou'); Grow('Alcance de 210 mm');
  Check((P.DecisionLock = '') and (Pos('continua valendo', P.ApprovalText) > 0), 'nunca volta: mantida: ' + P.DecisionLock);
  Fresh(1, aacScope); Tell('o Bruno aprovou'); Grow('Alcance de 210 mm'); Check(P.DecisionLock <> '', 'mudou medida: volta');
  { dispensar com pedido aberto cancela e fica no historico }
  Check(PJSendRequest(P, Err) and PJWaiveApproval(P, Err) and (P.DecisionLock = '') and (P.Approval.OpenRequest = -1), 'nao precisa mais');
  H := PJApprovalHistory(P);
  Check((Pos('Pedido PA-02 cancelado', H) > 0) and (Pos('Bruno aprovou, informado por Marcelo (versão 1)', H) > 0) and (Pos('Marcelo dispensou a aprovação', H) > 0), 'historico: ' + H);
  { quem desenvolve }
  Start; PJAddApprovers(P, AIReadApprovers('Marcelo'), Err); Check(PJSelfApprover(P) = 'Marcelo', 'avisa antes'); PJSendRequest(P, Err);
  Check(not Tell('Marcelo aprovou') and (P.DecisionLock <> ''), 'quem desenvolve nao aprova: ' + Err);
  { prazo so avisa }
  R := P.Approval.Rules; R.Days := 1; PJSetApprovalRules(P, R, Err); Check((P.Approval.LateDays(Now + 40) > 0) and (Pos('Aguardando', P.DecisionLock) = 1), 'prazo vencido nao aprova');
  { arquivo }
  Q := TPJProject.Create;
  try
    S := ProjectToJSONText(P); ProjectFromJSONText(Q, S);
    Check((ProjectToJSONText(Q) = S) and (Q.DecisionLock = P.DecisionLock) and (PJApprovalHistory(Q) = PJApprovalHistory(P)), '.mproj ida e volta');
    try ProjectFromJSONText(Q, StringReplace(S, '"on_change" : "always"', '"on_change" : "depois"', [])); H := 'abriu'; except on E: Exception do H := E.Message; end;
    Check(Pos('approval', H) = 1, 'valor desconhecido recusa o arquivo: ' + H);
    Check(ProjectToJSONText(Q) = S, 'e nao muda o que estava aberto');
  finally Q.Free; end;
end;

procedure TestOthers;
var T: TPJTask;
begin
  { manual e projeto antigo }
  Start; P.Mode := pmManual; Check((P.ApprovalLock = '') and (P.DecisionLock = '') and (P.ApprovalText = '') and (Hear('a Carla aprovou').Kind = hkNone), 'tradicional nao tem aprovacao');
  Start; T := P.AddTask('', tkPart, 'Montar', ''); T.State := tsInProgress; P.Docs.Clear;
  Check((P.DecisionLock = '') and (PJPhaseInfo(P, phApprove).State = psMissing), 'projeto que ja produzia segue como estava: ' + P.DecisionLock);
end;

begin
  Passed := 0; Failed := 0; P := nil;
  TestLock; TestHear; TestRules; TestOthers;
  P.Free;
  if Failed = 0 then Writeln('PASS: ', Passed, ' checks (trava, resposta informada, regras, versao nova, historico, .mproj)')
  else begin Writeln('FAIL: ', Failed, ' de ', Passed + Failed); Halt(1); end;
end.
