program test_multiproject_repact;

{ Repactuar dentro da revisao (MA10), sem tela e sem IA. }

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Classes, SysUtils, aireviewcycle, aicostmodel, aiprojectduration, multiproject_types, multiproject_document, multiproject_review, multiproject_schedule,
  multiproject_json, multiproject_artifacts, multiproject_review_ai, multiproject_sheet, multiproject_sheet_ai, multiproject_servo_sample;

var
  Passed, Failed: Integer;

procedure Check(Cond: Boolean; const What: string);
begin
  if Cond then Inc(Passed)
  else begin Inc(Failed); Writeln('FALHOU: ', What); end;
end;

function Accept(P: TPJProject; out Err: string; const APayer: string = 'project'): Boolean;
var It: TAIReviewItem; L: TPJStrings;
begin
  L := PJReviewPending(P); Err := 'nada';
  if (L = nil) or not P.Reviews.FindProposal(L[0], It) then Exit(False);
  It.Decision := ardAccepted;
  if PJReviewNeedsPayer(P, It) and (APayer <> '') then
  begin SetLength(It.Changes, Length(It.Changes) + 1); It.Changes[High(It.Changes)] := AIReviewChange('payer', '', '', APayer); end;
  Result := PJReviewDecide(P, It, Err);
end;

function Day(D: TDateTime): string;
begin
  Result := FormatDateTime('dd"/"mm', D);
end;

{ sem as revisoes e as datas: o que a pessoa ve do projeto }
function Body(P: TPJProject): string;
var S: string; I: Integer;
begin
  S := '';
  for I := 0 to P.Count - 1 do S := S + P[I].Id + StateName(P[I].State) + P[I].ShortDesc + IntToStr(P[I].Duration.Minutes) + FloatToStr(P[I].FixedCost) +
    P[I].TechValue('Largura') + P[I].TechValue('Alojamento') + P[I].TechValue('Encaixe') + P.PredecessorsText(P[I].Id) + P[I].Artifact.Status + ModeName(P[I].Mode) + #10;
  Result := S;
end;

procedure TestServo;
var P, Q: TPJProject; Err, Before, S: string; Sum, Last: TPJReviewSum; Sch: TPJSchedule; L: TPJStrings; It: TAIReviewItem; N: Integer; X3: TDateTime;
begin
  P := TPJProject.Create; Q := TPJProject.Create; Sch := TPJSchedule.Create(P);
  try
    BuildServoArm(P);
    Check(Sch.Compute and (Day(Sch.ProjectFinish) = '15/01') and (Abs(AICostTotal(P.ProjectCost) - 312) < 0.01), 'antes: 15/01 e R$ 312: ' + Day(Sch.ProjectFinish));
    X3 := Sch.StartOf('T-0003');
    AnswerServo(P); ProposeServo(P);
    Check((P.Revision = 'B') and (Length(PJReviewPending(P)) = 9), 'nove para conferir');
    Before := Body(P);
    Q.Free; Q := PJReviewDraft(P, Err); Sum := PJReviewSum(P, Q);
    Check(Sum.Valid and (Sum.FinishBefore = Sum.FinishAfter) and (Sum.CostAfter = Sum.CostBefore) and (Sum.Total = 9), 'sem decisao nao muda nada');
    N := 0;
    while Length(PJReviewPending(P)) > 0 do
    begin
      if PJReviewPending(P)[0] = 'T-0003' then
      begin
        Check(not Accept(P, Err, '') and (Pos('quem paga', Err) > 0), 'pronta e paga: pergunta quem paga: ' + Err);
        Check(P.Reviews.FindProposal('T-0003', It) and PJReviewNeedsPayer(P, It), 'e sabe quando perguntar');
      end;
      if not Accept(P, Err) then begin Check(False, 'aceitar: ' + Err); Break; end;
      Inc(N);
      if N = 3 then
      begin
        { fechar no meio e reabrir continua do mesmo ponto }
        L := PJReviewPending(P); ProjectFromJSONText(P, ProjectToJSONText(P));
        Check((PJReviewPending(P)[0] = L[0]) and (Length(PJReviewPending(P)) = 6) and P.Reviews.FindProposal(L[0], It), 'reabre no mesmo ponto, com as propostas');
      end;
    end;
    Check(N = 9, 'nove decididas');
    Check(Body(P) = Before, 'ate aprovar, o projeto nao muda');
    Q.Free; Q := PJReviewDraft(P, Err); Sum := PJReviewSum(P, Q);
    Check(Sum.Valid and (Day(Sum.FinishBefore) = '15/01') and (Day(Sum.FinishAfter) = '16/01'), 'termino 15/01 para 16/01: ' + Day(Sum.FinishAfter));
    Check((Abs(Sum.CostBefore - 312) < 0.01) and (Abs(Sum.CostAfter - 321) < 0.01), 'custo 312 para 321');
    Check((Sum.Redo = 1) and (Sum.Adjust = 2) and (Sum.Checked = 9) and (Sum.AlsoOutdated = nil), 'refaz 1, ajusta 2');
    Last := Sum; S := ProjectToJSONText(P);
    Check(not PJReviewApprove(P, ' ', Err), 'aprovar exige nome');
    Check(PJReviewApprove(P, 'Marcelo', Err), 'aprovada: ' + Err);
    Check((P.FindTask('T-0002').TechValue('Alojamento') = '14,4') and (P.FindTask('T-0003').TechValue('Largura') = '20') and
      (P.FindTask('T-0004').TechValue('Encaixe') = '20,2') and (P.FindTask('T-0002').TechValue('Comprimento') = '120'), 'as medidas novas');
    Check((P.FindTask('T-0002').Duration.Minutes = 300) and (P.FindTask('T-0003').Duration.Minutes = 420) and (P.FindTask('T-0004').Duration.Minutes = 240), 'os prazos novos');
    Check((P.FindTask('T-0003').State = tsOutdated) and (P.FindTask('T-0002').State = tsOutdated) and (P.FindTask('T-0001').State = tsDone) and
      (P.FindTask('T-0004').State = tsPlanned) and (P.FindTask('T-0003').FuncSpec[0].State = csPending), 'situacao de cada uma');
    Check((P.FindTask('T-0003').Artifact.RevokedHash = 'aaaa') and (P.FindTask('T-0003').Artifact.RevokedIn = 'A') and (P.FindTask('T-0003').Artifact.Path <> ''), 'o arquivo antigo fica, marcado com a revisao');
    Check(Sch.Compute and (Sch.ProjectFinish = Last.FinishAfter) and (Abs(AICostTotal(P.ProjectCost) - Last.CostAfter) < 0.001), 'o termino mostrado e o do cronograma depois de aprovar');
    Check(Sch.StartOf('T-0003') = X3, 'o que ja aconteceu nao muda de data');
    Check(PJReviewLast(P, 'T-0002', It) and (It.Impact = ariAdjust) and not PJReviewLast(P, 'T-0001', It), 'o que foi combinado fica achavel');
    S := PJReviewText(P);
    Check((Pos('Largura: era 18, fica 20 mm', S) > 0) and (Pos('o projeto', S) > 0), 'relatorio com antes e depois');
    { um Ctrl+Z desfaz tudo }
    P.Undo;
    Check((Body(P) = Before) and (P.Reviews.ActiveIndex = 0) and (Length(PJReviewPending(P)) = 0), 'um Ctrl+Z desfaz a aprovacao inteira');
    Check(P.Redo and (P.FindTask('T-0003').TechValue('Largura') = '20') and (P.Reviews.ActiveIndex < 0), 'e refaz');
    ProjectFromJSONText(Q, ProjectToJSONText(P));
    Check(ProjectToJSONText(Q) = ProjectToJSONText(P), 'arquivo ida e volta');
  finally Sch.Free; P.Free; Q.Free; end;
end;

procedure TestRefuse;
var P, Q: TPJProject; Err: string; It: TAIReviewItem; Sum: TPJReviewSum; L: TPJStrings;
begin
  P := TPJProject.Create; Q := nil;
  try
    BuildServoArm(P); AnswerServo(P); ProposeServo(P);
    { as que nao mudam, juntas, so as consecutivas }
    L := PJReviewSame(P);
    Check((Length(L) >= 1) and (L[0] = 'T-0001'), 'comeca nas que nao mudam');
    while PJReviewPending(P)[0] <> 'T-0002' do if not Accept(P, Err) then Break;
    Check(PJReviewSame(P) = nil, 'a proxima muda: sem grupo');
    P.Reviews.FindProposal('T-0002', It); It.Decision := ardRefused;
    Check(not PJReviewDecide(P, It, Err) and (Pos('motivo', Err) > 0), 'recusar pede motivo');
    It.Answer := 'Troco o alojamento por fora';
    Check(PJReviewDecide(P, It, Err), 'recusada: ' + Err);
    Check(Pos('Troco o alojamento por fora', PJReviewText(P)) > 0, 'o motivo fica registrado');
    { voltar }
    Check((PJReviewBack(P) = 'T-0002') and (PJReviewPending(P)[0] = 'T-0002'), 'voltar reabre a ultima');
    Check(PJReviewDecide(P, It, Err), 'recusa de novo');
    { mudar a proposta }
    P.Reviews.FindProposal('T-0003', It); It.Decision := ardEdited; It.Answer := 'So 1 h a mais';
    It.Changes[1].NewValue := 'cinco';
    SetLength(It.Changes, 4); It.Changes[3] := AIReviewChange('payer', '', '', 'other');
    Check(not PJReviewDecide(P, It, Err) and (PJReviewPending(P)[0] = 'T-0003'), 'prazo que nao se le e recusado: ' + Err);
    It.Changes[1].NewValue := '5h';
    Check(PJReviewDecide(P, It, Err), 'mudada: ' + Err);
    while Length(PJReviewPending(P)) > 0 do if not Accept(P, Err) then Break;
    Q := PJReviewDraft(P, Err); Sum := PJReviewSum(P, Q);
    Check((Q.FindTask('T-0002').TechValue('Alojamento') = '12,4') and (Q.FindTask('T-0002').Duration.Minutes = 240) and (Q.FindTask('T-0002').State = tsDone), 'recusar mantem o valor antigo');
    Check((Q.FindTask('T-0003').Duration.Minutes = 300) and (Abs(Sum.CostAfter - 312) < 0.01), 'outro paga: o custo do projeto nao sobe');
    Check((Sum.Adjust = 1) and (Sum.Redo = 1), 'recusada nao conta');
    Check(PJReviewApprove(P, 'Marcelo', Err) and (P.FindTask('T-0002').TechValue('Alojamento') = '12,4'), 'aprovada: ' + Err);
  finally P.Free; Q.Free; end;
end;

procedure TestStructure;
var P, Q: TPJProject; Err: string; It: TAIReviewItem; I: Integer; T: TPJTask;

  procedure Until_(const AId: string);
  begin while PJReviewPending(P)[0] <> AId do if not Accept(P, Err) then begin Check(False, Err); Break; end; end;

  procedure One(const AId: string; const C: TAIReviewChange);
  begin
    It := Default(TAIReviewItem); It.Ref := AId; It.Impact := ariAdjust; It.Note := 'teste'; It.Decision := ardAccepted;
    SetLength(It.Changes, 1); It.Changes[0] := C;
  end;

begin
  P := TPJProject.Create; Q := nil;
  try
    BuildServoArm(P); AnswerServo(P); ProposeServo(P);
    One('T-0001', AIReviewChange('cancel', '', '', 'yes'));
    Check(not PJReviewDecide(P, It, Err) and (Pos('já foi feita', Err) > 0), 'pronta nao sai do projeto: ' + Err);
    One('T-0001', AIReviewChange('cor', '', '', 'x'));
    Check(not PJReviewDecide(P, It, Err), 'campo desconhecido');
    One('T-0001', AIReviewChange('predecessors', '', '', 'T-0009'));
    Check(not PJReviewDecide(P, It, Err) and (P.Reviews[0].Items = nil), 'ciclo recusado na hora: ' + Err);
    Until_('T-0004');
    One('T-0004', AIReviewChange('new_task', 'Calço do servo', '', '{"kind":"part","summary":"Compensa os 2 mm","duration":"2h","after":["T-0003"],"before":["T-0005"]}'));
    Check(PJReviewDecide(P, It, Err), 'atividade nova: ' + Err);
    One(PJReviewPending(P)[0], AIReviewChange('cancel', '', '', 'yes'));
    if It.Ref = 'T-0007' then begin Accept(P, Err); Until_('T-0005'); end;
    Until_('T-0006');
    One('T-0006', AIReviewChange('cancel', '', '', 'yes'));
    Check(PJReviewDecide(P, It, Err), 'retirar a simulacao: ' + Err);
    while Length(PJReviewPending(P)) > 0 do if not Accept(P, Err) then Break;
    Check(P.Count = 9, 'ate aprovar continuam nove');
    Check(PJReviewApprove(P, 'Marcelo', Err), 'aprovada: ' + Err);
    T := nil; for I := 0 to P.Count - 1 do if P[I].Name = 'Calço do servo' then T := P[I];
    Check((P.Count = 10) and (T <> nil), 'a atividade nova entrou');
    if T <> nil then Check((T.State = tsPlanned) and (T.Duration.Minutes = 120) and (P.IndexOfLink('T-0003', T.Id) >= 0) and (P.IndexOfLink(T.Id, 'T-0005') >= 0), 'com prazo e ligacoes');
    Check((P.FindTask('T-0006').State = tsCancelled) and (P.IndexOfLink('T-0005', 'T-0009') >= 0) and (P.IndexOfLink('T-0006', 'T-0009') < 0), 'a retirada sai, e a ordem continua');
    Check(PJReviewLast(P, 'T-0006', It), 'fica registrado');
  finally P.Free; Q.Free; end;
end;

procedure TestAgain;
{ duvida nova no meio: recomeca, mostra o que ja estava decidido }
var P, Q: TPJProject; Err, Id: string; It: TAIReviewItem; T3: TDateTime; S: TPJSchedule;
begin
  P := TPJProject.Create; Q := nil;
  try
    BuildServoArm(P); AnswerServo(P); ProposeServo(P);
    while PJReviewPending(P)[0] <> 'T-0004' do if not Accept(P, Err) then Break;
    Id := P.AddDecision('E o parafuso?', '', '', Err);
    Check(PJReviewBack(P) = '', 'com duvida aberta nao volta');
    Check(P.ResolveDecision(Id, 'M3', '', 'Marcelo', Err) and (P.Revision = 'C') and (Length(PJReviewPending(P)) = 9), 'recomeca na revisao C');
    Check(P.Reviews.FindProposal('T-0003', It) and (It.Decision = ardAccepted) and (Length(It.Changes) = 4), 'o que ja estava decidido volta como proposta');
    Check(not P.Reviews.FindProposal('T-0004', It), 'o que faltava decidir e proposto de novo');
    Check(P.FindTask('T-0003').TechValue('Largura') = '18', 'nada tinha mudado');
    Accept(P, Err); Id := P.AddDecision('E a arruela?', '', '', Err); P.ResolveDecision(Id, 'M3', '', 'Marcelo', Err);
    Check(P.Reviews.FindProposal('T-0001', It) and P.Reviews.FindProposal('T-0003', It) and (It.Decision = ardAccepted), 'outra duvida antes de reconfirmar: nada decidido se perde');
    { concluida ha tempo: o retrabalho conta de agora, nao do passado }
    BuildServoArm(P); P.StartDate := EncodeDate(2024, 1, 10) + EncodeTime(8, 0, 0, 0);
    S := TPJSchedule.Create(P);
    try
      S.Compute; T3 := S.StartOf('T-0003');
      AnswerServo(P); ProposeServo(P);
      while Length(PJReviewPending(P)) > 0 do if not Accept(P, Err) then Break;
      Check(PJReviewApprove(P, 'Marcelo', Err), 'aprovada: ' + Err);
      Check(S.Compute and (S.StartOf('T-0003') = T3) and (S.FinishOf('T-0003') > Now), 'o retrabalho e tempo novo');
    finally S.Free; end;
  finally P.Free; Q.Free; end;
end;

procedure TestFile;
{ o arquivo que perdeu a validade e guardado e nao volta a valer sozinho }
var P: TPJProject; Err, Dir, W, Kept: string; L: TStringList; T: TPJTask; I: Integer;
begin
  P := TPJProject.Create; L := TStringList.Create;
  Dir := IncludeTrailingPathDelimiter(GetTempDir) + 'pj_repact_' + IntToStr(Random(1000000)) + PathDelim;
  try
    ForceDirectories(Dir); L.Text := 'G21'; L.Add('G1 X1 F100'); L.SaveToFile(Dir + 'antebraco.txt');
    BuildServoArm(P); T := P.FindTask('T-0003'); T.Kind := tkGeneral;
    T.Artifact := Default(TPJArtifact); T.Artifact.Status := 'none'; T.Artifact.Path := 'antebraco.txt'; T.Artifact.Size := -1;
    PJRefreshArtifacts(P, Dir + 'p.mproj', True, W);
    Check(P.FindTask('T-0003').Artifact.Hash <> '', 'arquivo lido');
    AnswerServo(P); ProposeServo(P);
    while Length(PJReviewPending(P)) > 0 do if not Accept(P, Err) then Break;
    Check(PJReviewApprove(P, 'Marcelo', Err), 'aprovada: ' + Err);
    Check(PJKeepRevoked(P, Dir + 'p.mproj', Kept, Err) and FileExists(Dir + 'antebraco_rev_A.txt') and FileExists(Dir + 'antebraco.txt'), 'copia guardada: ' + Err);
    Check(PJKeepRevoked(P, Dir + 'p.mproj', Kept, Err) and (Kept = ''), 'uma vez so');
    PJRefreshArtifacts(P, Dir + 'p.mproj', True, W);
    Check(P.FindTask('T-0003').Artifact.Status = 'revoked', 'o mesmo arquivo nao volta a valer');
    L.Add('G1 X2'); L.SaveToFile(Dir + 'antebraco.txt');
    PJRefreshArtifacts(P, Dir + 'p.mproj', True, W);
    Check(P.FindTask('T-0003').Artifact.Status <> 'revoked', 'o arquivo novo e conferido como sempre');
  finally
    for I := 0 to 0 do begin DeleteFile(Dir + 'antebraco.txt'); DeleteFile(Dir + 'antebraco_rev_A.txt'); RemoveDir(Dir); end;
    P.Free; L.Free;
  end;
end;

procedure TestAI;
{ o que o analista propoe, conferido antes de aparecer }
const
  HEAD = '{"format":"MultiProject.AIReview","schema_version":1,"review":"R-0001","items":[';
  NONE = '{"task":"%s","impact":"none","reason":"Nada nela usa o servo."}';
var P: TPJProject; Err, S, Before, Good: string; It: TAIReviewItem;

  function Items(const A2, A3, A4: string): string;
  var K: Integer; X: string;
  begin
    Result := '';
    for K := 1 to 9 do
    begin
      X := Format(NONE, ['T-000' + IntToStr(K)]);
      case K of 2: if A2 <> '' then X := A2; 3: if A3 <> '' then X := A3; 4: if A4 <> '' then X := A4; end;
      if Result <> '' then Result := Result + ','; Result := Result + X;
    end;
    Result := HEAD + Result + ']}';
  end;

  procedure Bad(const AText, APart, AWhat: string);
  begin
    Check(not PJCheckRepact(AText, PJSheetContext(P, ''), Err), AWhat);
    Check(Pos(APart, Err) > 0, AWhat + ', com o motivo: ' + Err);
  end;

  function Change(const AId, AImpact, AChange: string): string;
  begin Result := '{"task":"' + AId + '","impact":"' + AImpact + '","reason":"porque sim","changes":[' + AChange + ']}'; end;

begin
  P := TPJProject.Create;
  try
    BuildServoArm(P); AnswerServo(P);
    S := PJRepactPrompt(P);
    Check((Pos('2 mm mais largo', S) > 0) and (Pos('Usar o servo comprado', S) > 0) and (Pos('"Alojamento"', S) > 0) and (Pos('"R-0001"', S) > 0), 'o pedido leva a duvida, a resposta e as fichas');
    Good := Items(Change('T-0002', 'adjust', '{"field":"spec","name":"alojamento","old":"12.4","new":"14.4 mm"},{"field":"duration","old":"4 h","new":"5h"},{"field":"spec","name":"Comprimento","old":"120","new":"120"}'),
      Change('T-0003', 'redo', '{"field":"spec","name":"Largura","old":"18","new":"20","unit":"mm"},{"field":"cost","old":"9","new":"18"}'), '');
    Before := ProjectToJSONText(P);
    Check(PJCheckRepact(Good, PJSheetContext(P, ''), Err) and (ProjectToJSONText(P) = Before), 'conferir nao muda o projeto: ' + Err);
    Check(PJImportRepact(P, Good, '', 'modelo', Err), 'entra: ' + Err);
    Check(P.Reviews.FindProposal('T-0002', It) and (Length(It.Changes) = 2) and (It.Changes[0].OldValue = '12,4') and (It.Changes[0].NewValue = '14.4') and (It.Changes[0].UnitName = 'mm') and (It.By = 'modelo'), 'valor igual sai, unidade no lugar');
    Check((P.Reviews[0].Items = nil) and (P.FindTask('T-0002').TechValue('Alojamento') = '12,4'), 'proposta nao decide nem muda nada');
    Bad('nao sei', 'token', 'sem JSON');
    Bad(StringReplace(Good, 'R-0001', 'R-0009', []), 'R-0001', 'outra revisao');
    Bad(StringReplace(Good, ',' + Format(NONE, ['T-0009']), '', []), 'T-0009', 'faltando uma');
    Bad(StringReplace(Good, 'T-0009', 'T-0008', []), 'repetida', 'atividade repetida');
    Bad(Items(Change('T-0002', 'adjust', '{"field":"spec","name":"Alojamento","old":"13","new":"14"}'), '', ''), '12,4', 'valor antigo inventado');
    Bad(Items(Change('T-0002', 'none', '{"field":"duration","old":"4h","new":"5h"}'), '', ''), 'none', 'nao muda, mas muda');
    Bad(Items(Change('T-0002', 'adjust', '{"field":"duration","old":"4h","new":"depressa"}'), '', ''), 'T-0002', 'prazo que nao se le');
    Bad(Items(Change('T-0002', 'adjust', '{"field":"predecessors","old":"T-0001","new":"T-0009"}'), '', ''), 'T-000', 'ciclo');
    Bad(Items(Change('T-0002', 'adjust', '{"field":"resources","old":"","new":"Fulano"}'), '', ''), 'Fulano', 'recurso que nao existe');
    Bad(Items(Change('T-0002', 'redo', '{"field":"payer","old":"","new":"project"}'), '', ''), 'pessoa', 'quem paga nao e dela');
    Bad(Items(Change('T-0002', 'adjust', '{"field":"finish","old":"","new":"16/01"}'), '', ''), 'finish', 'termino do projeto nao e dela');
    Bad(Items(Change('T-0002', 'adjust', '{"field":"new_task","name":"x","old":"","new":"y"}'), '', ''), 'new_task', 'atividade nova sem dados');
    { refazer a proposta de uma so }
    while PJReviewPending(P)[0] <> 'T-0002' do if not Accept(P, Err) then Break;
    S := PJRepactPrompt(P, 'T-0002', 'sem mudar o prazo');
    Check((Pos('sem mudar o prazo', S) > 0) and (Pos('proposed_before', S) > 0) and (Pos('"decided"', S) > 0), 'o pedido de uma leva o que a pessoa disse');
    S := HEAD + Change('T-0002', 'adjust', '{"field":"spec","name":"Alojamento","old":"12,4","new":"14,4"}') + ']}';
    Check(not PJImportRepact(P, S, '', 'm', Err) and PJImportRepact(P, S, 'T-0002', 'm', Err), 'uma so: ' + Err);
    Check(P.Reviews.FindProposal('T-0002', It) and (Length(It.Changes) = 1), 'no lugar da anterior');
    { a ficha reescrita usa o que foi combinado }
    while Length(PJReviewPending(P)) > 0 do if not Accept(P, Err) then Break;
    Check(PJReviewApprove(P, 'Marcelo', Err), 'aprovada: ' + Err);
    S := PJSheetPrompt(P, P.FindTask('T-0002'));
    Check((Pos('"agreed"', S) > 0) and (Pos('14,4', S) > 0), 'o pedido da ficha leva o combinado');
    Check(Pos('"agreed"', PJSheetPrompt(P, P.FindTask('T-0001'))) = 0, 'e so nas que mudaram');
  finally P.Free; end;
end;

begin
  Randomize;
  Passed := 0; Failed := 0;
  TestServo; TestRefuse; TestStructure; TestAgain; TestFile; TestAI;
  if Failed = 0 then Writeln(Format('PASS: %d checks (repactuar na revisao)', [Passed]))
  else begin Writeln(Format('FAIL: %d de %d checks', [Failed, Passed + Failed])); Halt(1); end;
end.
