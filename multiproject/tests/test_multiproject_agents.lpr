program test_multiproject_agents;

{ MA11: o trabalho entregue a outro programa. A resposta que ja esta no projeto,
  a pergunta que para tudo, a queda no meio, a conferencia do resultado e o
  aceite. O outro programa e de mentira (multiproject_fake_agent). }

{$mode objfpc}{$H+}{$codepage utf8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  Classes, SysUtils, fpjson, aisurvey, aidecisionlog, aitasksheet, multisuite_agentmsg, multiproject_lang, multiproject_types, multiproject_document,
  multiproject_json, multiproject_sheet, multiproject_artifacts, multiproject_records, multiproject_execute, multiproject_agents, multiproject_fake_agent, multiproject_agent_sample;

type
  TBench = class
    P: TPJProject;
    Desk: TPJAgentDesk;
    A: TFakeAgent;
    Base: string;
    Launches: Integer;
    NoProgram: Boolean;
    constructor Create(const AName: string);
    destructor Destroy; override;
    function Launch(T: TPJTask; const AArtifact: string; out AErr: string): Boolean;
    function Part: string;
    function Job: TPJAgentJob;
    { os dois andam N vezes }
    procedure Run(N: Integer);
  end;

var
  Passed, Failed, Rooms: Integer;
  Err: string;

procedure Check(Cond: Boolean; const What: string);
begin
  if Cond then Inc(Passed) else begin Inc(Failed); Writeln('FALHOU: ', What); end;
end;

constructor TBench.Create(const AName: string);
begin
  Inc(Rooms);
  Base := IncludeTrailingPathDelimiter(GetTempDir) + 'mp_agents_' + IntToStr(GetProcessID) + '_' + IntToStr(Rooms) + ' ' + AName + DirectorySeparator;
  ForceDirectories(Base);
  P := TPJProject.Create; BuildPlate(P); SaveProjectFile(P, Base + 'suporte.mproj');
  Desk := TPJAgentDesk.Create(P); Desk.OnLaunch := @Launch; Desk.OpenMs := 150; Desk.SilentMs := 150; Desk.Open(Base + 'suporte.mproj');
end;

destructor TBench.Destroy;
begin
  Desk.Free; A.Free; P.Free;
  inherited Destroy;
end;

function TBench.Launch(T: TPJTask; const AArtifact: string; out AErr: string): Boolean;
begin
  Inc(Launches); AErr := ''; Result := not NoProgram;
  if NoProgram then begin AErr := 'Executável não encontrado'; Exit; end;
  if A = nil then A := TFakeAgent.Create(AArtifact, T.Id);
end;

function TBench.Part: string;
begin
  Result := Base + 'pecas' + DirectorySeparator + 'T-0001_placa.mcad';
end;

function TBench.Job: TPJAgentJob;
begin
  Result := Desk.Find('T-0001');
end;

function Table(J: TPJAgentJob): string;
var M: TPJMeasure;
begin
  Result := ''; for M in J.Result.Measures do Result := Result + ' [' + M.Name + ' ' + M.Asked + ' / ' + M.Got + ' ' + IntToStr(Ord(M.State)) + ']';
end;

function Sent(ABox: TSuiteAgentBox): Integer;
var L: TList; I: Integer;
begin
  L := ABox.Mine; Result := L.Count;
  for I := 0 to L.Count - 1 do TObject(L[I]).Free;
  L.Free;
end;

procedure TBench.Run(N: Integer);
var I: Integer;
begin
  for I := 1 to N do begin if A <> nil then A.Tick; Desk.Poll; end;
end;

{ a IA fez e o programa terminou: a tarefa fecha; com algo errado, nao }
procedure TestAuto;
var B: TBench; J: TPJAgentJob; T: TPJTask; E: string; Ok: Boolean; Q: TPJAgentDesk; P: TPJProject; K: Integer;

  { um trabalho novo ate o fim, e a tentativa de fechar }
  function Try_(const AName, AWrong, ASkip, ADif: string): Boolean;
  begin
    B := TBench.Create(AName); T := B.P.FindTask('T-0001');
    B.Desk.Start(T, B.Part, E); B.A.Wrong := AWrong; B.A.Skip := ASkip; B.A.Difference := ADif;
    B.Run(4); J := B.Job; Check(not B.Desk.CloseAlone(J, E) and (J.State = jsWorking), AName + ': trabalhando, nao fecha');
    B.Run(4); Check(J.State = jsDone, AName + ': terminou'); Result := B.Desk.CloseAlone(J, E);
    if not Result then Check((J.State = jsDone) and (B.P.FindTask('T-0001').State = tsInProgress) and not B.Desk.Watching, AName + ': fica aberta');
  end;

begin
  Ok := Try_('fecha fora', 'Largura', '', ''); Check(not Ok, 'medida errada nao fecha'); B.Free;
  Ok := Try_('fecha falta', '', 'Espessura', ''); Check(not Ok, 'medida que faltou tambem nao'); B.Free;
  Ok := Try_('fecha ressalva', '', '', 'Canto sem raio'); Check(not Ok, 'nem com diferenca declarada'); B.Free;
  B := TBench.Create('fecha arquivo');
  try
    B.Desk.Start(B.P.FindTask('T-0001'), B.Part, E); B.A.BadHash := True; B.Run(8);
    Check((B.Job.State = jsDone) and not B.Desk.CloseAlone(B.Job, E), 'arquivo que nao confere nao fecha');
  finally B.Free; end;
  Ok := Try_('fecha certo', '', '', '');
  try
    Check(Ok and (J.State = jsAccepted) and J.Auto, 'tudo certo: fecha ' + E); T := B.P.FindTask('T-0001');
    Check((T.State = tsDone) and (T.FuncSpec[0].State = csPassed) and (Pos('fechamento automático', T.FuncSpec[0].Evidence) > 0), 'concluida, com o registro: ' + T.FuncSpec[0].Evidence);
    Check((T.FuncSpec[1].State = csWaived) and (Pos('Não conferido na peça pronta', T.FuncSpec[1].Evidence) = 1), 'o que ninguem viu nao vira conferido: ' + T.FuncSpec[1].Evidence);
    Check(PJUncheckedText(B.P) = '• T-0001: ' + T.FuncSpec[1].Text, 'e volta ao finalizar: ' + PJUncheckedText(B.P));
    SaveProjectFile(B.P, B.Base + 'suporte.mproj'); P := TPJProject.Create; Q := TPJAgentDesk.Create(P);
    try LoadProjectFile(P, B.Base + 'suporte.mproj'); Q.Open(B.Base + 'suporte.mproj'); Check((Q[0].State = jsAccepted) and Q[0].Auto and not Q.Watching, 'reaberto continua fechada, com o registro'); finally Q.Free; P.Free; end;
    Check(B.P.Undo and (B.P.FindTask('T-0001').State = tsInProgress) and (B.P.FindTask('T-0001').FuncSpec[1].State = csPending), 'um passo de desfazer'); B.Desk.Poll; J := B.Job;
    Check((J.State = jsDone) and not B.Desk.CloseAlone(J, E), 'desfeita pela pessoa, nao fecha de novo sozinha');
    SaveProjectFile(B.P, B.Base + 'suporte.mproj'); P := TPJProject.Create; Q := TPJAgentDesk.Create(P);
    try LoadProjectFile(P, B.Base + 'suporte.mproj'); Q.Open(B.Base + 'suporte.mproj'); Check((Q[0].State = jsDone) and not Q.CloseAlone(Q[0], E), 'nem depois de reabrir'); finally Q.Free; P.Free; end;
    Check(B.Desk.Again(J, 'mais arredondada', E), 'ajuste: ' + E); B.Run(8);
    Ok := B.Desk.CloseAlone(B.Job, E); Check(Ok and (B.P.FindTask('T-0001').State = tsDone), 'o ajuste terminado fecha: ' + E);
    Check(B.Desk.Again(B.Job, 'com raio', E) and (B.P.FindTask('T-0001').State = tsInProgress), 'fechada ainda aceita ajuste, e volta a andar: ' + E); Check((B.P.FindTask('T-0001').FuncSpec[0].State = csPending) and (B.P.FindTask('T-0001').FuncSpec[1].State = csPending) and (PJUncheckedText(B.P) = ''), 'peca nova: os criterios voltam a pendentes'); B.Run(8);
    Check(B.Desk.CloseAlone(B.Job, E), 'e fecha outra vez: ' + E);
  finally B.Free; end;
  { terminou com o MultiProject fechado }
  B := TBench.Create('fecha relido');
  try
    B.Desk.Start(B.P.FindTask('T-0001'), B.Part, E); for K := 1 to 9 do B.A.Tick; B.Desk.Open(B.Base + 'suporte.mproj');
    Check((B.Job.State = jsDone) and B.Desk.Watching and B.Desk.CloseAlone(B.Job, E) and not B.Desk.Watching, 'terminou com o MultiProject fechado: fecha ao abrir ' + E);
  finally B.Free; end;
  { no Tradicional, sem medida pedida: nada errado, nada faltando }
  B := TBench.Create('fecha tradicional');
  try
    B.P.Mode := pmManual; T := B.P.FindTask('T-0001'); T.Sheet.Free; T.Sheet := TAITaskSheet.Create; T.TechItems := nil;
    B.Desk.Redo(T, B.Part, E); B.Run(8); Ok := B.Desk.CloseAlone(B.Job, E); Check(Ok and (B.P.FindTask('T-0001').State = tsDone), 'fecha no Tradicional: ' + E);
  finally B.Free; end;
end;

procedure TestRecords;
var P: TPJProject; L: TPJRecords; T: TPJTask; Id: string;

  function Find(const S: string): TPJRecordFind;
  begin Result := PJFindRecord(P, T, S, L); end;

begin
  P := TPJProject.Create;
  try
    BuildPlate(P); T := P.FindTask('T-0001');
    Check((Find('Raio dos cantos externos') = rfFound) and (L[0].Ref = 'RQ-02') and (PJRecordValue(L[0]) = '3 mm'), 'requisito, com a origem');
    Check(Find('Raio dos cantos internos') = rfNone, 'cantos internos sao outra coisa');
    Check(Find('Raio') = rfNone, 'pergunta curta demais nao pega o raio dos cantos');
    Check((Find('Espessura') = rfFound) and (L[0].Ref = 'T-0001') and (PJRecordValue(L[0]) = '5 mm'), 'ficha');
    Check((Find('Material') = rfFound) and (PJRecordValue(L[0]) = 'PETG'), 'texto da ficha');
    Check((Find('Distância entre furos') = rfFound) and (PJRecordValue(L[0]) = '80 mm'), 'tabela de interfaces: ' + PJRecordValue(L[0]) + ' ' + L[0].Ref);
    Check((Find('Folga do parafuso') = rfNone) and (L = nil), 'o que ninguem disse');
    Check(Find('') = rfNone, 'sem assunto nao adivinha');
    Check(Find('Largura') = rfFound, 'valor dentro do limite de 60');
    { limite nao e resposta }
    P.Survey.AddRequirement('Altura de até 20 mm', 'Régua', 'sizes', Now);
    Check(Find('Altura') = rfNone, 'limite nao diz quanto e');
    { a outra peca }
    P.Survey.AddRequirement('Raio da borda do suporte de 7 mm', 'Régua', 'sizes', Now);
    Check(Find('Raio da borda') = rfNone, 'medida da outra peca nao serve');
    { decisao }
    Id := P.AddDecision('Qual a folga do parafuso?', 'Marcelo', 'T-0001', Err);
    P.Decisions.Resolve(Id, 'Usar 0,3 mm', '', 'Marcelo', Now, Err);
    Check((Find('Folga do parafuso') = rfFound) and (L[0].Ref = Id) and (PJRecordValue(L[0]) = '0,3 mm'), 'decisao, com a origem');
    Id := P.AddDecision('Qual a folga do rasgo?', 'Marcelo', 'T-0002', Err);
    P.Decisions.Resolve(Id, '0,5 mm', '', 'Marcelo', Now, Err);
    Check(Find('Folga do rasgo') = rfNone, 'decisao de outra tarefa');
    { a mesma pergunta respondida de novo }
    Id := P.AddDecision('Qual a folga do parafuso?', 'Mudança da D-0001', 'T-0001', Err);
    P.Decisions.Resolve(Id, '0,4 mm', '', 'Marcelo', Now, Err);
    Check((Find('Folga do parafuso') = rfFound) and (L[0].Ref = Id) and (PJRecordValue(L[0]) = '0,4 mm'), 'vale a ultima resposta');
    { dois registros diferentes }
    T.AddTechItem('Raio dos cantos externos', '2', 'mm');
    Check((Find('Raio dos cantos externos') = rfConflict) and (Length(L) = 2) and (L[0].Ref = 'RQ-02') and (L[1].Ref = 'T-0001'), 'dois valores voltam os dois');
    T.TechItems[High(T.TechItems)].Value := '0,3'; T.TechItems[High(T.TechItems)].UnitName := 'cm';
    Check((Find('Raio dos cantos externos') = rfFound) and (L[0].Ref = 'RQ-02'), '0,3 cm e 3 mm sao o mesmo');
    T.TechItems[1].Value := '70'; Check(Find('Largura') = rfConflict, 'valor que passa do limite de um requisito');
  finally P.Free; end;
end;

procedure TestMeasures;

  function St(const V, U, Tol, G, GU: string; const N: string = 'Largura'): TPJMeasureState;
  begin Result := PJCheckMeasure(N, V, U, Tol, G, GU).State; end;

var Lo, Hi: Double;
begin
  Check(PJTolerance('±0,3 mm', 'mm', Lo, Hi) and (Abs(Lo + 0.3) < 1E-9) and (Abs(Hi - 0.3) < 1E-9), 'mais ou menos');
  Check(PJTolerance('+0,15/+0,10 mm', 'mm', Lo, Hi) and (Abs(Lo - 0.1) < 1E-9) and (Abs(Hi - 0.15) < 1E-9), 'as duas para cima');
  Check(PJTolerance('+0,1/-0,2', 'mm', Lo, Hi) and (Abs(Lo + 0.2) < 1E-9) and (Abs(Hi - 0.1) < 1E-9), 'uma para cada lado');
  Check(PJTolerance('-0,1', 'mm', Lo, Hi) and (Abs(Lo + 0.1) < 1E-9) and (Hi = 0), 'so para baixo');
  Check(PJTolerance('+0,1/0 mm', 'mm', Lo, Hi) and (Lo = 0) and (Abs(Hi - 0.1) < 1E-9), 'zero sem sinal');
  Check(not PJTolerance('H7', 'mm', Lo, Hi) and not PJTolerance('boa', 'mm', Lo, Hi) and not PJTolerance('', 'mm', Lo, Hi), 'o que nao se sabe ler');
  Check((St('60', 'mm', '±0,3 mm', '60,3', 'mm') = msOk) and (St('60', 'mm', '±0,3 mm', '60,31', 'mm') = msOut), 'no limite');
  Check((St('60', 'mm', '±0,3 mm', '6', 'cm') = msOk) and (St('60', 'mm', '', '60', 'mm') = msOk) and (St('60', 'mm', '', '60,1', 'mm') = msOut), 'unidades e sem tolerancia');
  Check(PJCheckMeasure('a', '60', 'mm', '', '60', 'mm').Exact and not PJCheckMeasure('a', '60', 'mm', '±1 mm', '60', 'mm').Exact, 'diz que nao havia tolerancia');
  Check((St('PETG', '', '', 'petg', '') = msOk) and (St('PETG', '', '', 'PLA', '') = msOut), 'texto');
  Check((St('60', 'mm', '', '', '') = msMissing) and (St('60', 'mm', '', '5', 'g') = msUnsure) and (St('60', 'mm', 'H7', '60', 'mm') = msUnsure), 'nao medida, e o que nao da para comparar');
  Check((St('80', 'g', '', '31', 'g', 'Massa máxima') = msOk) and (St('80', 'g', '', '81', 'g', 'Massa máxima') = msOut), 'maxima e limite');
  Check((St('até 80', 'g', '', '31', 'g', 'Massa') = msOk) and (St('100 x 60', 'mm', '', '100 x 60', 'mm') = msOk) and (St('100 x 60', 'mm', '', '100 x 61', 'mm') = msOut), 'limite escrito e medida dupla');
end;

procedure TestGood;
{ a placa de quatro furos, do pedido ao aceite }
var B: TBench; J: TPJAgentJob; S: string; T: TPJTask; Q: TPJAgentDesk;
begin
  B := TBench.Create('certo');
  try
    Check(B.Desk.CannotStart(B.P.FindTask('T-0001')) = '', 'pode comecar: ' + B.Desk.CannotStart(B.P.FindTask('T-0001')));
    Check(B.Desk.CannotStart(B.P.FindTask('T-0002')) <> '', 'sem ficha nao comeca');
    Check(B.Desk.Start(B.P.FindTask('T-0001'), B.Part, Err) and (B.Launches = 1), 'comecou: ' + Err);
    J := B.Job; T := B.P.FindTask('T-0001');
    Check((J.State = jsOpening) and (T.State = tsInProgress) and FileExists(B.Part + '.task.json'), 'abrindo');
    Check(B.Desk.CannotStart(T) <> '', 'nao comeca duas vezes');
    B.Run(4);
    Check((J.State = jsWorking) and (J.Step = 4) and (J.Steps = 7) and (J.Doing = 'corte'), 'andamento no lugar: ' + IntToStr(J.Step));
    B.Run(4);
    Check((J.State = jsDone) and J.Result.Present and (J.Result.Problems = nil), 'terminou');
    if J.Result.Problems <> nil then Writeln(J.Result.Problems[0]);
    Check((Length(J.Result.Measures) = 6) and not B.Desk.Differs(J), 'seis medidas, todas certas:' + Table(J));
    Check((B.A.Runs = 1) and (T.State = tsInProgress), 'so a pessoa aceita');
    PJRefreshArtifacts(B.P, B.Base + 'suporte.mproj', True, S); S := ProjectToJSONText(B.P);
    Check(B.Desk.Accept(J, 'Marcelo', '', Err), 'aceita: ' + Err);
    T := B.P.FindTask('T-0001');
    Check((T.FuncSpec[0].State = csPassed) and (Pos('100 mm', T.FuncSpec[0].Evidence) > 0) and (Pos('Marcelo', T.FuncSpec[0].Evidence) > 0), 'o criterio medido passou: ' + T.FuncSpec[0].Evidence);
    Check((T.FuncSpec[1].State = csPending) and (T.State = tsReview), 'o parafuso so se confere na peca: ' + StateName(T.State) + Err);
    { reabrir: continua aceita, sem perguntar de novo }
    SaveProjectFile(B.P, B.Base + 'suporte.mproj'); Q := TPJAgentDesk.Create(B.P);
    try Q.Open(B.Base + 'suporte.mproj'); Check((Q.Count = 1) and (Q[0].State = jsAccepted) and not Q.Watching, 'reaberto continua aceita'); finally Q.Free; end;
    Check(B.P.Undo and (ProjectToJSONText(B.P) = S), 'aceitar e um passo de desfazer');
    B.Desk.Poll; Check(B.Job.State = jsDone, 'desfeito, volta a esperar');
  finally B.Free; end;
end;

procedure TestAlone;
{ a resposta esta no projeto }
var B: TBench; J: TPJAgentJob; T: TPJTask; Q: TPJAgentDesk; C: Integer;
begin
  B := TBench.Create('sozinho');
  try
    B.Desk.Start(B.P.FindTask('T-0001'), B.Part, Err); J := B.Job;
    B.A.AskAt := 3; B.A.Subject := 'Raio dos cantos externos'; B.A.Question := 'Qual é o raio dos cantos externos?';
    B.Run(3);
    Check((B.P.Decisions.Count = 0) and (Length(J.Notes) = 1) and (J.Notes[0].Answer = '3 mm') and (J.Notes[0].Ref = 'RQ-02'), 'respondeu com a origem');
    T := B.P.FindTask('T-0001');
    Check((T.TechValue('Raio dos cantos externos') = '3') and (PJSheetState(B.P, T) = shReleased), 'ficha completada e ainda liberada');
    Check(B.P.DecisionLock = '', 'projeto nao parou: ' + B.P.DecisionLock);
    B.Run(6);
    Check((B.A.LastAnswer = '3 mm') and (B.A.LastOrigin = 'RQ-02') and (J.State = jsDone) and (Length(J.Result.Measures) = 7) and not B.Desk.Differs(J), 'seguiu e mediu tambem o raio');
    { reabrir nao responde de novo }
    C := Sent(J.Box);
    Q := TPJAgentDesk.Create(B.P);
    try
      Q.Open(B.Base + 'suporte.mproj'); Q.Poll;
      Check((Q[0].State = jsDone) and (Length(Q[0].Notes) = 1) and (Q[0].Notes[0].Question = B.A.Question) and (Q[0].Notes[0].Ref = 'RQ-02'), 'reaberto lembra a resposta');
      Check(Sent(Q[0].Box) = C, 'sem responder duas vezes');
    finally Q.Free; end;
  finally B.Free; end;
end;

procedure TestAsk;
{ a resposta nao esta no projeto: para tudo }
var B: TBench; J: TPJAgentJob; Id: string; Q: TPJAgentDesk; T: TPJTask;
begin
  B := TBench.Create('pergunta');
  try
    B.Desk.Start(B.P.FindTask('T-0001'), B.Part, Err); J := B.Job;
    B.A.AskAt := 3; B.A.Subject := 'Raio dos cantos internos'; B.A.Question := 'Qual é o raio dos cantos internos?';
    B.Run(3);
    Check((B.P.Decisions.OpenCount = 1) and (J.State = jsAsking), 'virou duvida na mesma leitura');
    Id := B.P.Decisions[0].Id;
    Check((B.P.Decisions[0].Origin = 'MultiCAD') and (B.P.Decisions[0].Ref = 'T-0001') and (Length(B.P.Decisions[0].Options) = 2), 'com quem perguntou e as saidas');
    Check((B.Desk.JobOfDoubt(Id) = J) and (B.P.DecisionLock <> ''), 'projeto parado');
    B.Run(3); Check((B.P.Decisions.Count = 1) and (B.A.Step = 2), 'uma duvida so, e o agente espera');
    { fechar e abrir no meio da pergunta }
    Q := TPJAgentDesk.Create(B.P);
    try Q.Open(B.Base + 'suporte.mproj'); Q.Poll; Check((Q[0].State = jsAsking) and (B.P.Decisions.Count = 1) and (Q.JobOfDoubt(Id) <> nil), 'reaberto continua na pergunta'); finally Q.Free; end;
    Check(B.P.ResolveDecision(Id, '2 mm', '', 'Marcelo', Err) and (B.P.Revision = 'B'), 'respondida: revisao B');
    B.Run(2); Check((J.State = jsAnswered) and (B.A.LastAnswer = ''), 'antes de aprovar a revisao o agente nao recebe nada');
    ApprovePlate(B.P); Check(B.P.DecisionLock = '', 'aprovada: ' + B.P.DecisionLock);
    B.Run(1); T := B.P.FindTask('T-0001');
    Check((T.TechValue('Raio dos cantos internos') = '2') and (PJSheetState(B.P, T) = shReleased), 'a decisao entrou na ficha');
    B.Run(7);
    Check((B.A.LastAnswer = '2 mm') and (B.A.LastOrigin = Id) and (B.A.Box.Revision = 'B'), 'recebeu a resposta na revisao nova');
    Check((J.State = jsDone) and (B.A.Runs = 1) and not B.Desk.Differs(J), 'terminou de onde parou');
  finally B.Free; end;
end;

procedure TestConflict;
{ o projeto diz duas coisas }
var B: TBench;
begin
  B := TBench.Create('dois valores');
  try
    B.P.Survey.AddRequirement('Os cantos externos têm raio de 4 mm', 'Gabarito', 'sizes', Now); FreePlate(B.P);
    B.Desk.Start(B.P.FindTask('T-0001'), B.Part, Err);
    if B.Job = nil then begin Check(False, 'comecou: ' + Err); Exit; end;
    B.A.AskAt := 2; B.A.Subject := 'Raio dos cantos externos'; B.A.Question := 'Qual é o raio?';
    B.Run(2);
    Check((B.P.Decisions.OpenCount = 1) and (Length(B.P.Decisions[0].Options) = 2) and (B.P.Decisions[0].Options[0].Answer = '3 mm') and (B.P.Decisions[0].Options[1].Answer = '4 mm') and
      (Pos('RQ-02', B.P.Decisions[0].Options[0].Effect) = 1), 'as saidas sao os dois registros');
  finally B.Free; end;
end;

procedure TestReopenNote;
{ Corrigir a resposta automatica }
var B: TBench; J: TPJAgentJob;
begin
  B := TBench.Create('corrigir');
  try
    B.Desk.Start(B.P.FindTask('T-0001'), B.Part, Err); J := B.Job;
    B.A.AskAt := 2; B.A.Subject := 'Raio dos cantos externos'; B.A.Question := 'Qual é o raio dos cantos?';
    B.Run(3);
    Check(B.Desk.Reopen(J, 0, Err) and (B.P.Decisions.OpenCount = 1) and (J.State = jsAsking) and (B.P.Decisions[0].Options[0].Answer = '3 mm'), 'Corrigir vira duvida: ' + Err);
    Check(not B.Desk.Reopen(J, 0, Err), 'uma vez so');
    B.Desk.Poll; Check(J.State = jsAsking, 'continua esperando a pessoa');
    B.P.ResolveDecision(B.P.Decisions[0].Id, '5 mm', '', 'Marcelo', Err); ApprovePlate(B.P);
    B.Desk.Poll; B.A.Tick;
    Check((B.A.LastAnswer = '5 mm') and (B.A.LastOrigin = B.P.Decisions[0].Id), 'a resposta nova substitui: ' + B.A.LastAnswer);
  finally B.Free; end;
end;

procedure TestFall;
var B: TBench; J: TPJAgentJob; S: string;
begin
  B := TBench.Create('queda');
  try
    B.Desk.Start(B.P.FindTask('T-0001'), B.Part, Err); J := B.Job; B.Run(4);
    { fechado pela pessoa }
    B.A.Close; B.Desk.Poll; Check((J.State = jsFell) and (J.Step = 4), 'fechou no passo 4');
    FreeAndNil(B.A);
    Check(B.Desk.Resume(J, Err) and (J.State = jsOpening), 'continuar: ' + Err);
    B.Run(1); Check((B.A.Runs = 0) and (B.A.Step = 5) and (J.State = jsWorking) and (J.Step = 5), 'segue do 5, sem recomecar');
    { travado: so para de dar sinal }
    Sleep(200); B.Desk.Poll; Check(J.State = jsFell, 'sem sinal');
    B.A.Tick; B.Desk.Poll; Check(J.State = jsWorking, 'voltou sozinho');
    { recomecar }
    B.A.Close; B.Desk.Poll; FreeAndNil(B.A); S := J.RequestId;
    Check(B.Desk.Again(J, '', Err) and (J.RequestId <> S), 'recomecar e outro pedido: ' + Err);
    B.Run(1); Check((B.A.Runs = 1) and (B.A.Step = 1), 'desde o primeiro passo');
    B.Run(7); Check(J.State = jsDone, 'terminou');
    { ajuste, com ele aberto: nao abre outro }
    Check(B.Desk.Again(J, 'arredonde os cantos', Err) and (B.Launches = 3), 'ajuste no programa aberto: ' + IntToStr(B.Launches));
    B.Run(8); Check((B.A.LastAdjust = 'arredonde os cantos') and (J.State = jsDone), 'ajuste feito');
  finally B.Free; end;
  B := TBench.Create('mudo');
  try
    { versao antiga: abre e nao diz nada }
    B.Desk.Start(B.P.FindTask('T-0001'), B.Part, Err); B.Desk.Poll; Check(B.Job.State = jsOpening, 'ainda abrindo');
    Sleep(200); B.Desk.Poll; Check(B.Job.State = jsMute, 'abriu e nao respondeu');
    B.Run(1); Check(B.Job.State = jsWorking, 'so estava lento');
  finally B.Free; end;
  B := TBench.Create('ausente');
  try
    B.NoProgram := True;
    Check(not B.Desk.Start(B.P.FindTask('T-0001'), B.Part, Err) and (B.Job.State = jsFell) and (B.Job.Reason <> ''), 'programa que nao abre diz o motivo');
  finally B.Free; end;
end;

procedure TestStop;
var B: TBench; J: TPJAgentJob; Id: string;
begin
  B := TBench.Create('parar');
  try
    B.Desk.Start(B.P.FindTask('T-0001'), B.Part, Err); J := B.Job; B.Run(3);
    Check(B.Desk.Stop(J, 'Parado por você.', Err) and (J.State = jsStopped), 'parar: ' + Err);
    B.Run(3); Check(B.A.Cancelled and (B.A.Step = 3) and (J.State = jsStopped), 'o agente parou onde estava');
    Check(B.Desk.CannotStart(B.P.FindTask('T-0001')) = '', 'pode pedir de novo');
    B.Desk.Again(J, '', Err); B.Run(2); Check((J.State = jsWorking) and (B.A.Runs = 2), 'pediu de novo');
    { duvida de outra tarefa para este tambem }
    Id := B.P.AddDecision('Qual o motor?', 'Marcelo', 'T-0002', Err); B.Desk.Poll; B.A.Tick;
    Check((J.State = jsStopped) and (Pos(Id, J.Reason) > 0) and B.A.Cancelled, 'o projeto parou, ele tambem: ' + J.Reason);
  finally B.Free; end;
end;

procedure TestBad;
var B: TBench; J: TPJAgentJob; T: TPJTask;
begin
  B := TBench.Create('diferente');
  try
    B.Desk.Start(B.P.FindTask('T-0001'), B.Part, Err); J := B.Job;
    B.A.Wrong := 'Espessura'; B.A.Skip := 'Material'; B.A.Difference := 'O furo ficou passante.'; B.Run(8);
    Check((J.State = jsDone) and (J.Result.Measures[0].Name = 'Espessura') and (J.Result.Measures[0].State = msOut) and (J.Result.Measures[1].State = msMissing), 'a de fora primeiro, depois a que nao foi medida');
    Check(B.Desk.Differs(J) and (Length(J.Result.Differences) = 1), 'diferencas ditas');
    Check(not B.Desk.Accept(J, 'Marcelo', '', Err) and (Err <> ''), 'diferente pede motivo');
    Check(B.Desk.Accept(J, 'Marcelo', 'a espessura maior ajuda', Err), 'aceita com motivo: ' + Err);
    T := B.P.FindTask('T-0001');
    Check((T.TechValue('Espessura') = '5') and (Pos('ajuda', ProjectToJSONText(B.P)) > 0), 'a ficha nao mudou, e o motivo ficou');
  finally B.Free; end;
  B := TBench.Create('hash');
  try
    B.Desk.Start(B.P.FindTask('T-0001'), B.Part, Err); J := B.Job; B.A.BadHash := True; B.Run(8);
    Check((J.State = jsDone) and (Length(J.Result.Problems) = 1) and not B.Desk.Accept(J, 'Marcelo', 'x', Err), 'arquivo que nao confere nao se aceita');
  finally B.Free; end;
  B := TBench.Create('trocado');
  try
    B.Desk.Start(B.P.FindTask('T-0001'), B.Part, Err); J := B.Job; B.Run(8);
    Check((J.State = jsDone) and (J.Result.Problems = nil), 'certo ao terminar');
    with TStringList.Create do try Text := 'outro'; SaveToFile(B.Part); finally Free; end;
    Check(not B.Desk.Accept(J, 'Marcelo', '', Err), 'mudou depois de pronto: ' + Err);
  finally B.Free; end;
end;

procedure TestOldRevision;
var B: TBench; J: TPJAgentJob; Id: string;
begin
  B := TBench.Create('revisao velha');
  try
    B.Desk.Start(B.P.FindTask('T-0001'), B.Part, Err); J := B.Job; B.Run(6);
    { o projeto muda de revisao enquanto o agente termina }
    B.A.Tick; Check(B.A.Done, 'o agente terminou na A');
    Id := B.P.AddDecision('Qual o motor?', 'Marcelo', 'T-0002', Err); B.P.ResolveDecision(Id, 'O de 12 V', '', 'Marcelo', Err);
    ApprovePlate(B.P); B.Desk.Poll;
    Check((B.P.Revision = 'B') and (J.State <> jsDone) and not J.Result.Present, 'resultado da revisao A e recusado');
  finally B.Free; end;
end;

function Story(J: TPJAgentJob): string;
var I: Integer;
begin
  Result := ''; for I := 0 to High(J.Log) do Result := Result + '|' + J.Log[I].Text;
end;

{ o registro que a pessoa le, o programa que espera por ela, e o script na tarefa }
procedure TestStory;
var B: TBench; J: TPJAgentJob; S, F: string; T: TPJTask; Q: TPJProject;
begin
  B := TBench.Create('registro');
  try
    T := B.P.FindTask('T-0001'); B.Desk.Start(T, B.Part, Err); J := B.Job;
    Check(Story(J) = '|Pedido enviado ao MultiCAD.|Abrindo o MultiCAD.', 'comeca pelo pedido: ' + Story(J));
    B.A.WaitFor := 'Falta permitir o envio da ficha'; B.Run(2);
    Check(J.Waits and J.Seen and (J.State = jsWorking) and (Pos('|Falta permitir o envio da ficha', Story(J)) > 0), 'esperando a pessoa: ' + Story(J));
    B.A.WaitFor := ''; B.A.Script := 'T-0001_placa.mcscript'; B.Run(2);
    Check(not J.Waits and (Pos('|script pronto|Passo 1 de 7: esboço|Passo 2 de 7: extrusão', Story(J)) > 0), 'cada passo e uma linha: ' + Story(J));
    F := 'pecas' + DirectorySeparator + 'T-0001_placa.mcscript';
    Check((T.Artifact.Script = F) and SameFileName(PJScriptFile(T, B.Base + 'suporte.mproj'), B.Base + F), 'script vinculado na tarefa: ' + T.Artifact.Script);
    Check((PJSheetState(B.P, T) = shReleased), 'e a ficha continua liberada');
    SaveProjectFile(B.P, B.Base + 'outro.mproj'); Q := TPJProject.Create;
    try LoadProjectFile(Q, B.Base + 'outro.mproj'); Check(Q.FindTask('T-0001').Artifact.Script = F, 'vai e volta no arquivo'); finally Q.Free; end;
    { sem sinal nao e fechado }
    Sleep(200); B.Desk.Poll; Check((J.State = jsFell) and J.Silent, 'sem sinal, e nao fechado');
    B.Run(1); Check((J.State = jsWorking) and not J.Silent and (Pos('voltou a responder', Story(J)) > 0), 'voltou: ' + Story(J));
    B.A.Close; B.Desk.Poll; Check((J.State = jsFell) and not J.Silent and (Pos('fechou antes de terminar', Story(J)) > 0), 'fechou: ' + Story(J));
    { reaberto: o sinal de saida da janela velha nao derruba a nova }
    B.Desk.OpenMs := 5000; B.Desk.Resume(J, Err); B.A.Close; B.Desk.Poll;
    Check(J.State = jsOpening, 'abrindo, o sinal velho nao conta');
    B.Desk.OpenMs := 150; Sleep(200); B.Desk.Poll; Check(J.State = jsFell, 'passado o tempo, conta');
    { refeito pelos arquivos }
    S := Story(J); B.Desk.Open(B.Base + 'suporte.mproj');
    Check((Pos('|Pedido enviado ao MultiCAD.', Story(B.Job)) = 1) and (Pos('|script pronto|Passo 1 de 7: esboço', Story(B.Job)) > 0) and (B.Job.Script <> ''), 'reaberto, o registro volta: ' + Story(B.Job));
  finally B.Free; end;
end;

{ botao direito: gerar de novo, com a peca ja aceita e no modo Tradicional }
procedure TestRedo;
var Ok: Boolean; B: TBench; J: TPJAgentJob; T: TPJTask; S: string;
begin
  B := TBench.Create('de novo');
  try
    T := B.P.FindTask('T-0001'); B.Desk.Start(T, B.Part, Err); J := B.Job; Check(B.Desk.CannotRedo(T) <> '', 'trabalhando, nao da para pedir outra');
    B.Run(8); Check((J.State = jsDone) and B.Desk.Accept(J, 'Marcelo', '', Err), 'aceita: ' + Err);
    S := J.RequestId; Check((B.Desk.CannotRedo(T) = '') and B.Desk.Redo(T, B.Part, Err) and (J.RequestId <> S) and J.Busy and (T.State = tsInProgress), 'aceita tambem se refaz: ' + Err);
    B.Run(8); Check(J.State = jsDone, 'e termina de novo');
    Check(B.Desk.CannotRedo(B.P.FindTask('T-0002')) <> '', 'so tarefa do MultiCAD');
  finally B.Free; end;
  B := TBench.Create('pasta usada');
  try
    { outro projeto ja usou esta pasta, e foi ate a revisao B }
    T := B.P.FindTask('T-0001'); B.P.Revision := 'A'; B.Desk.Start(T, B.Part, Err); B.Run(8);
    B.P.Revision := 'B'; Check(B.Desk.Redo(T, B.Part, Err), 'na B: ' + Err); B.Run(8);
    B.P.Revision := 'A'; B.A.Close; FreeAndNil(B.A); B.Desk.Open(B.Base + 'suporte.mproj');
    { quem trabalhava ja fechou: a mesa percebe, e so entao o menu deixa refazer }
    Sleep(200); B.Run(2); Check(B.Desk.CannotRedo(T) = '', 'pode refazer: ' + B.Desk.CannotRedo(T));
    Ok := B.Desk.Redo(T, B.Part, Err); Check(Ok, 'projeto refeito na A: ' + Err); B.Run(8);
    Check((B.Job.State = jsDone) and DirectoryExists(B.Part + '.agent.antes-1'), 'o pedido chega, e a conversa antiga fica guardada: ' + Story(B.Job));
  finally B.Free; end;
  B := TBench.Create('tradicional');
  try
    B.P.Mode := pmManual; T := B.P.FindTask('T-0001'); T.Sheet.Free; T.Sheet := TAITaskSheet.Create; B.Desk.Open(B.Base + 'suporte.mproj');
    Check(B.Desk.CannotStart(T) <> '', 'a oferta sozinha continua so do assistido');
    Check((B.Desk.CannotRedo(T) = '') and B.Desk.Redo(T, B.Part, Err), 'pedido no Tradicional: ' + Err); J := B.Job;
    B.A.AskAt := 3; B.A.Subject := 'Folga'; B.A.Question := 'Qual é a folga?'; B.Run(4);
    Check((J.State = jsAsking) and (B.P.Decisions.OpenCount = 0), 'a pergunta nao vira duvida do projeto');
    Check(B.Desk.Reply(J, '0,2 mm', Err), 'respondida: ' + Err); B.Run(7);
    Check((B.A.LastAnswer = '0,2 mm') and (J.State = jsDone) and (J.Result.Problems = nil), 'e termina: ' + Story(J));
    Check(B.Desk.Accept(J, 'Marcelo', 'conferida', Err), 'aceita: ' + Err);
  finally B.Free; end;
end;

begin
  TestStory; TestRedo; TestAuto; TestRecords; TestMeasures; TestGood; TestAlone; TestAsk; TestConflict; TestReopenNote; TestFall; TestStop; TestBad; TestOldRevision;
  Writeln('verificacoes=', Passed + Failed, ' falhas=', Failed);
  if Failed = 0 then Writeln('PASS test_multiproject_agents') else Halt(1);
end.
