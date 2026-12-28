program test_multiproject_approvalserver;

{ MA12: o aprovador entra no sistema. Sem banco, confere o que e daqui (senha,
  convite, documento do pedido, resposta gravada no projeto). Com banco, a regra:

    MULTIPROJECT_TEST_PG=host:porta:banco:dono:senha ./test_multiproject_approvalserver

  O banco tem de ser so de teste: o esquema mp_teste e apagado e refeito, e os
  acessos multiproject_projeto, multiproject_administrador e multiproject_aprovador precisam existir com a
  senha "teste". Ver sql/admin/README.md. }

{$mode objfpc}{$H+}{$codepage utf8}

uses
  {$IFDEF UNIX}cthreads, cwstring,{$ENDIF}
  Classes, SysUtils, Process, IniFiles, fpjson, SQLDB, PQConnection, aiapprovallog, aidocversions, aipasswordkey, aisha256,
  multiproject_lang, multiproject_types, multiproject_document, multiproject_json, multiproject_projectdoc, multiproject_approval,
  multiproject_approvalserver, multiproject_pg_link, multiproject_pg_bootstrap, multiproject_pg_store, multiproject_agent_sample;

const
  PW = 'uma frase bem comprida';

var
  Passed, Failed: Integer;
  Err, Dir: string;
  Host, Base, Owner, OwnerKey: string;
  Port: Integer;

procedure Check(Cond: Boolean; const What: string);
begin
  if Cond then Inc(Passed) else begin Inc(Failed); Writeln('FALHOU: ', What); end;
end;

function Name_(S: TPJServerState): string;
begin
  Str(S, Result);
end;

{ projeto documentado, com Carla e Bruno na lista }
procedure Prepare(P: TPJProject);
var R: TAIApprovalRules;
begin
  BuildPlate(P);
  R := P.Approval.Rules; R.Need := aanNeeded; R.Approvers := AIReadApprovers('Carla Souza carla@exemplo.org, Bruno Lima bruno@exemplo.org'); R.Quorum := 1;
  Check(PJSetApprovalRules(P, R, Err), 'regras: ' + Err);
  Check(PJSendRequest(P, Err), 'pedido: ' + Err);
end;

procedure NewVersion(P: TPJProject);
begin
  P.Survey.AddRequirement('A placa aguenta 2 kg', 'Pendurar 2 kg por uma hora', 'sizes', Now);
  P.Survey.Confirm(Now, Err);
  Err := PJWriteDoc(P); if Err = '' then PJConfirmDoc(P, 'Marcelo', Err);
end;

procedure TestHere;
var P: TPJProject; A, B: TPJInviteFile; S: string; L: TStringList; O: TJSONObject; J: TJSONArray; Lines, Bad: TStringList; V: TAIDocVersion; Log: TAIDocLog;
begin
  Check((PJPasswordProblem('curta', 'x@y') <> '') and (PJPasswordProblem('aaaaaaaaaaaa', '') <> '') and (PJPasswordProblem('1234567890', '') <> '') and
    (PJPasswordProblem('carla@exemplo.org', 'carla@exemplo.org') <> '') and (PJPasswordProblem(PW, 'x@y') = ''), 'senha fraca');
  Check(PJPasswordProblem('ação ação!', '') = '', 'conta letras, e nao bytes');
  Check((PJContactEmail('Carla (Carla@Exemplo.org), 61 9999') = 'carla@exemplo.org') and (PJContactEmail('61 9999') = '') and (PJContactEmail('@') = '') and (PJContactEmail('a@') = ''), 'e-mail no contato');
  A := Default(TPJInviteFile); A.Address.Host := '10.0.0.5'; A.Address.Port := 5432; A.Address.Database := 'projetos'; A.Address.Schema := 'multiproject';
  A.Address.User := 'multiproject_aprovador'; A.Address.Key := 'k'; A.Address.SSLMode := 'require'; A.Name := 'Carla Souza Vã'; A.Email := 'carla@exemplo.org';
  S := Dir + 'carla.mpconvite';
  Check((PJSaveInvite(S, A) = '') and PJLoadInvite(S, B, Err) and (B.Address.Host = '10.0.0.5') and (B.Name = 'Carla Souza Vã') and (B.Address.Key = 'k'), 'convite vai e volta: ' + Err);
  A.Address.SSLMode := 'qualquer'; PJSaveInvite(S, A); Check(not PJLoadInvite(S, B, Err) and (Err <> ''), 'convite com endereco invalido');
  L := TStringList.Create; L.Text := '{"format":"outro"}'; L.SaveToFile(S); Check(not PJLoadInvite(S, B, Err), 'outro arquivo'); L.Text := 'nada'; L.SaveToFile(S); Check(not PJLoadInvite(S, B, Err), 'nem JSON'); L.Free;
  P := TPJProject.Create; Lines := TStringList.Create; Bad := TStringList.Create; Log := TAIDocLog.Create;
  try
    Prepare(P); V := P.Docs[P.Docs.Last];
    O := PJRequestDocument(P, nil);
    try
      Check((O.Arrays['versions'].Count = 1) and (Pos('Marcelo', O.AsJSON) >= 0), 'primeira versao vai sozinha');
      Log.LoadJSON(O.Arrays['versions']); Check(AIDocPrint(Log[0].Chapters) = V.Print, 'chega com a mesma impressao digital');
    finally O.Free; end;
    J := TJSONArray.Create;
    J.Add(TJSONObject.Create(['id', 1, 'version', V.Number, 'print', V.Print, 'name', 'Carla Souza', 'email', 'carla@exemplo.org', 'decision', 'changes', 'reason', 'Falta a massa',
      'comments', TJSONArray.Create([TJSONObject.Create(['chapter', '5. Especificações', 'quote', '40 g', 'text', 'Medida como?'])]), 'at', 1800000000 - 100000000]));
    J.Add(TJSONObject.Create(['id', 2, 'version', V.Number, 'print', V.Print, 'name', 'Outro', 'email', 'outro@exemplo.org', 'decision', 'approved', 'reason', '', 'at', 1700000000]));
    J.Add(TJSONObject.Create(['id', 3, 'version', V.Number, 'print', 'trocada', 'name', 'Bruno Lima', 'email', 'bruno@exemplo.org', 'decision', 'approved', 'reason', '', 'at', 1700000000]));
    Check((PJTakeAnswers(P, J, Lines, Bad) = 1) and (Bad.Count = 2), 'so entra a de quem esta na lista e da versao certa: ' + Lines.Text + Bad.Text);
    with P.Approval.Answers[0] do
      Check((Form = aafDirect) and (By = '') and (Decision = aadChanges) and (Pos('Falta a massa', Reason) = 1) and (Pos('"40 g": Medida como?', Reason) > 0) and (Name = 'Carla Souza'), 'gravada como direta, com os comentarios: ' + Reason);
    Check((P.ApprovalStatus.State = aasRejected) and (P.DecisionLock <> ''), 'pedido de mudanca segura o projeto');
    Check(PJTakeAnswers(P, J, nil, nil) = 0, 'a mesma resposta entra uma vez so');
    J.Free;
  finally Log.Free; Bad.Free; Lines.Free; P.Free; end;
end;

{ ---------------- com banco ---------------- }

function Link(const AUser, AKey: string): TPJPGLink;
var A: TPJServerAddress;
begin
  A := Default(TPJServerAddress); A.Host := Host; A.Port := Port; A.Database := Base; A.Schema := 'mp_teste'; A.User := AUser; A.Key := AKey; A.SSLMode := 'prefer';
  Result := TPJPGLink.Create(A);
end;

{ '' = deixou }
function Direct(const AUser, AKey, ASQL: string): string;
var C: TPQConnection; T: TSQLTransaction;
begin
  Result := ''; C := TPQConnection.Create(nil); T := TSQLTransaction.Create(nil);
  try
    C.HostName := Host; C.Params.Values['port'] := IntToStr(Port); C.DatabaseName := Base; C.UserName := AUser; C.Password := AKey; C.Transaction := T; T.Database := C;
    try C.Connected := True; T.StartTransaction; C.ExecuteDirect(ASQL); T.Commit; except on E: Exception do Result := E.Message; end;
  finally T.Free; C.Free; end;
end;

function Value(const ASQL: string): string;
var C: TPQConnection; T: TSQLTransaction; Q: TSQLQuery;
begin
  C := TPQConnection.Create(nil); T := TSQLTransaction.Create(nil); Q := TSQLQuery.Create(nil);
  try
    C.HostName := Host; C.Params.Values['port'] := IntToStr(Port); C.DatabaseName := Base; C.UserName := Owner; C.Password := OwnerKey; C.Transaction := T; T.Database := C;
    Q.Database := C; Q.Transaction := T; Q.SQL.Text := ASQL; Q.Open; Result := Q.Fields[0].AsString; Q.Close;
  finally Q.Free; T.Free; C.Free; end;
end;

procedure Config(const AUser, APassVar: string);
var I: TIniFile;
begin
  I := TIniFile.Create(Dir + 'postgres.ini');
  I.WriteString('postgres', 'enabled', '1'); I.WriteString('postgres', 'host', Host); I.WriteInteger('postgres', 'port', Port); I.WriteString('postgres', 'database', Base);
  I.WriteString('postgres', 'user', AUser); I.WriteString('postgres', 'schema', 'mp_teste'); I.WriteString('postgres', 'password_env', APassVar);
  I.WriteString('postgres', 'migrations_dir', ExpandFileName('../sql/migrations')); I.WriteString('approver', 'user', 'multiproject_aprovador'); I.UpdateFile; I.Free;
end;

procedure TestServer;
var O: TPJApprovalOwner; M: TPJApprovalAdmin; C, B: TPJApprover; P: TPJProject; Id, Id2, Code, S, Out_: string; Rev: Int64; St: TPJServerState; L: TPJApprovalItems; It: TPJApprovalItem;
    New_, Old: TAIDocVersion; Img, Lines: TStringList; Notes: TPJApprovalNotes; People: TPJPeople; Reply: TJSONObject; J: TJSONArray; I: Integer; T: string; R: TAIApprovalRules;
begin
  Direct(Owner, OwnerKey, 'DROP SCHEMA IF EXISTS mp_teste CASCADE');
  Config(Owner, 'MP_TESTE_DONO');
  Check(PJBootstrapPostgres(S), 'tabelas criadas pelo programa: ' + S);
  Check(RunCommand('psql', ['-q', '-h', Host, '-p', IntToStr(Port), '-U', Owner, '-d', Base, '-v', 'schema=mp_teste', '-f', '../sql/admin/acessos_direitos.sql'], Out_, [poStderrToOutPut]), 'direitos: ' + Out_);
  Config('multiproject_projeto', 'MP_TESTE_PROJETO');
  Check(PJBootstrapPostgres(S), 'quem conduz abre sem ser dono: ' + S);
  P := TPJProject.Create; Img := TStringList.Create; Lines := TStringList.Create;
  O := TPJApprovalOwner.Create(Link('multiproject_projeto', 'teste')); M := TPJApprovalAdmin.Create(Link('multiproject_administrador', 'teste'));
  C := TPJApprover.Create(Link('multiproject_aprovador', 'teste')); B := TPJApprover.Create(Link('multiproject_aprovador', 'teste'));
  try
    Prepare(P); PJPGCreate(P.Name, ProjectToJSONText(P), Id, Rev); PJPGCreate('Outro projeto', '{}', Id2, Rev);
    Check(O.Send(P, Id, nil) = ssPeople, 'sem convidado nao ha pedido');
    Code := AIInviteCode;
    { quem conduz pede; so o administrador cadastra }
    Check((O.People(P, Id, People) = ssOk) and (People = nil), 'ninguem no cadastro');
    Check((O.AskFor(P, Id, 'Carla Souza', 'Carla@exemplo.org') = ssOk) and (O.AskFor(P, Id, 'Carla Souza', 'carla@exemplo.org') = ssOk) and (O.AskFor(P, Id, 'x', 'sem arroba') = ssRefused), 'pede o cadastro');
    Check((O.People(P, Id, People) = ssOk) and (Length(People) = 1) and (People[0].State = psAsked), 'quem conduz ve que pediu');
    Check(O.Send(P, Id, nil) = ssPeople, 'pedido de cadastro ainda nao e cadastro');
    Check((M.People(People) = ssOk) and (Length(People) = 1) and (People[0].State = psAsked) and (People[0].Project = P.Name) and (People[0].By = 'Marcelo'), 'o administrador ve quem pediu e para que');
    Check(M.Invite('Carla Souza', 'Carla@exemplo.org', Code, False) = ssInvited, 'convidada');
    Check((M.Invite('Bruno Lima', 'bruno@exemplo.org', AIInviteCode, False) = ssInvited) and (M.Invite('', 'x', Code, False) = ssRefused), 'convite sem nome ou e-mail e recusado');
    Check(M.Invite('Bruno Lima', 'bruno@exemplo.org', AIInviteCode, False) = ssRegistered, 'cadastrar de novo nao troca o convite sem querer');
    M.Invite('Fulano', 'fulano@exemplo.org', AIInviteCode, False);
    Check((M.People(People) = ssOk) and (Length(People) = 3) and (People[0].State = psInvited), 'lista do administrador, sem o pedido');
    Check((O.People(P, Id, People) = ssOk) and (Length(People) = 2), 'quem conduz so ve os da lista dele');
    Check(O.Send(P, Id, nil) = ssOk, 'pedido no banco');
    with Link('multiproject_projeto', 'teste') do
      try
        Reply := Call('owner_people', [Id, PJApproverEmails(P)]);
        Check(PJReadPeople(Reply, People, I, T) and (I = 1) and (T = P.Docs[P.Docs.Last].Print), 'quem conduz ve a versao que espera'); Reply.Free;
      finally Free; end;

    { a primeira vez }
    Check((C.Join('carla@exemplo.org', 'AAAA-AAAA-AAAA', PW) = ssWrong) and not C.Inside, 'codigo errado');
    Check((C.Join(' CARLA@exemplo.org ', LowerCase(Code), PW) = ssOk) and C.Inside and (C.Name = 'Carla Souza'), 'entrou com o convite');
    Check(B.Join('carla@exemplo.org', Code, 'outra senha comprida') = ssWrong, 'o codigo vale uma vez so');
    S := Value('SELECT string_agg(t::text, '' '') FROM mp_teste.people t') + Value('SELECT string_agg(t::text, '' '') FROM mp_teste.person_sessions t');
    Check((Pos(PW, S) = 0) and (Pos(AINormalCode(Code), S) = 0), 'nem a senha nem o codigo estao no banco');
    S := Value('SELECT salt || '' '' || verifier FROM mp_teste.people WHERE email = ''carla@exemplo.org''');
    T := AIDerivePassword(PW, Copy(S, 1, 32), AI_PASSWORD_ROUNDS);
    Check((Copy(S, 34, 64) = AISha256Text(T)) and (Pos(T, S) = 0), 'o banco guarda so o resumo do resultado');

    { ler }
    Check((C.List(L) = ssOk) and (Length(L) = 1) and (L[0].State = ssOk) and (L[0].Version = P.Docs[P.Docs.Last].Number) and (L[0].By = 'Marcelo') and (Abs(Now - L[0].SentAt) < 1 / 24), 'para voce aprovar');
    if L = nil then Exit;
    Check((C.Read(L[0].Id, It, New_, Old, Img) = ssOk) and (AIDocPrint(New_.Chapters) = P.Docs[P.Docs.Last].Print) and (Old.Number = 0), 'le a versao pedida');

    { quem nao tem papel }
    Check(M.Invite('Davi Reis', 'davi@exemplo.org', Code, False) = ssInvited, 'Davi, de fora do projeto');
    Check(B.Join('davi@exemplo.org', Code, PW) = ssOk, 'Davi entra');
    Check((B.List(L) = ssOk) and (L = nil), 'e nao ve o projeto dos outros');
    S := It.Id; Check((B.Read(S, It, New_, Old, Img) = ssRole), 'nem lendo pelo numero do pedido');
    C.List(L); It := L[0]; Check(B.Answer(It, aadApproved, '', nil) = ssRole, 'nem respondendo');
    for S in TStringArray.Create('SELECT * FROM mp_teste.people', 'SELECT document FROM mp_teste.projects', 'UPDATE mp_teste.approval_requests SET version = 9',
      'INSERT INTO mp_teste.approval_answers (request_id, person_id, person_name, decision) VALUES (''' + It.Id + ''', gen_random_uuid(), ''x'', ''approved'')',
      'SELECT mp_teste.owner_answers(''' + Id + ''')', 'SELECT mp_teste.admin_people()', 'SELECT mp_teste.approval_open_session(gen_random_uuid())', 'CREATE TABLE mp_teste.x (a int)') do
      Check(Pos('permission denied', LowerCase(Direct('multiproject_aprovador', 'teste', S))) > 0, 'acesso de quem aprova: ' + S);
    for S in TStringArray.Create('INSERT INTO mp_teste.approval_answers (request_id, person_id, person_name, decision) VALUES (''' + It.Id + ''', gen_random_uuid(), ''x'', ''approved'')',
      'UPDATE mp_teste.people SET verifier = ''x''', 'SELECT verifier FROM mp_teste.people', 'SELECT mp_teste.approval_open_session(gen_random_uuid())',
      'SELECT mp_teste.approver_login(''a'', ''b'')', 'SELECT mp_teste.admin_people()', 'SELECT mp_teste.admin_invite(''a'', ''a@b'', ''AAAABBBBCCCC'', 7, false)', 'SELECT mp_teste.admin_remove(''a@b'')',
      'INSERT INTO mp_teste.people (name, email) VALUES (''x'', ''x@y'')', 'DELETE FROM mp_teste.approval_answers') do
      Check(Pos('permission denied', LowerCase(Direct('multiproject_projeto', 'teste', S))) > 0, 'acesso de quem conduz: ' + S);
    for S in TStringArray.Create('SELECT document FROM mp_teste.projects', 'SELECT * FROM mp_teste.approval_requests', 'SELECT mp_teste.owner_answers(''' + Id + ''')',
      'SELECT mp_teste.approver_login(''a'', ''b'')', 'SELECT verifier FROM mp_teste.people') do
      Check(Pos('permission denied', LowerCase(Direct('multiproject_administrador', 'teste', S))) > 0, 'acesso do administrador: ' + S);

    { responder }
    Check(C.Answer(It, aadChanges, '  ', nil) = ssReason, 'mudanca sem motivo');
    Notes := nil; SetLength(Notes, 1); Notes[0].Chapter := '5'; Notes[0].Quote := '40 g'; Notes[0].Text := 'Como mede?';
    Check((C.Answer(It, aadChanges, 'Falta a carga', Notes) = ssOk) and (It.State = ssAnswered) and (It.Decision = aadChanges), 'pediu mudanca');
    Check((C.Answer(It, aadApproved, '', nil) = ssAnswered) and (It.Decision = aadChanges), 'nao responde duas vezes');
    Check((O.Answers(Id, J) = ssOk) and (PJTakeAnswers(P, J, Lines, nil) = 1) and (P.ApprovalStatus.State = aasRejected), 'chegou ao projeto: ' + Lines.Text); J.Free;
    Check((Lines.Count > 0) and (Pos('Carla Souza pediu mudança', Lines[0]) = 1), 'dito para quem conduz');

    { versao nova: a anterior nao pode mais }
    NewVersion(P); Check(PJSendRequest(P, Err), 'pedido da versao nova: ' + Err);
    Check(O.Send(P, Id, nil) = ssOk, 'versao nova no banco');
    Check((C.List(L) = ssOk) and (Length(L) = 2) and (L[0].State = ssOk) and (L[0].Version = 2) and (L[1].State = ssAnswered), 'a nova em cima');
    Check((C.Read(L[0].Id, It, New_, Old, Img) = ssOk) and (Old.Number = 1) and (New_.Number = 2), 'com a versao que ela ja leu, para comparar');
    NewVersion(P); PJSendRequest(P, Err); O.Send(P, Id, nil);
    Check((C.Answer(It, aadApproved, '', nil) = ssReplaced) and (It.NewerVersion = 3) and (It.NewerId <> ''), 'saiu outra enquanto lia');
    C.List(L); It := L[0]; It.Print := 'outra'; Check(C.Answer(It, aadApproved, '', nil) = ssReplaced, 'impressao digital diferente nao vale');
    It := L[0]; T := It.Id;

    { o relogio e do banco }
    Check((C.Answer(It, aadApproved, '', nil) = ssOk) and (O.Answers(Id, J) = ssOk) and (PJTakeAnswers(P, J, nil, nil) = 1), 'aprovou'); J.Free;
    Check((P.ApprovalStatus.State = aasApproved) and (P.ApprovalLock = '') and (P.Approval.Answers[P.Approval.AnswerCount - 1].Form = aafDirect), 'projeto liberado por resposta direta: ' + P.ApprovalLock);

    { cancelado }
    NewVersion(P); PJSendRequest(P, Err); O.Send(P, Id, nil); C.List(L); It := L[0];
    Check((O.Cancel(Id) = ssOk) and (C.Answer(It, aadApproved, '', nil) = ssCancelled), 'cancelado enquanto lia');
    { tirada da lista }
    O.Send(P, Id, nil); C.List(L); It := L[0]; R := P.Approval.Rules; R.Approvers := AIReadApprovers('Bruno Lima bruno@exemplo.org'); PJSetApprovalRules(P, R, Err); PJSendRequest(P, Err); O.Send(P, Id, nil);
    Check((C.Answer(It, aadApproved, '', nil) = ssRole) and (C.List(L) = ssOk) and (L = nil), 'fora da lista nao ve nem responde');

    { senha errada: espera que cresce, igual para e-mail que nao existe }
    { o codigo usado de novo ja contou uma tentativa; a entrada certa zera }
    Check(C.Login('carla@exemplo.org', PW) = ssOk, 'entra com a senha');
    C.Leave; Check(not C.Inside and (C.List(L) = ssSession), 'saiu');
    for I := 1 to 4 do Check(C.Login('carla@exemplo.org', 'errada errada') = ssWrong, 'senha errada ' + IntToStr(I));
    Check((C.Login('carla@exemplo.org', 'errada errada') = ssBlocked) and (C.Seconds > 30) and (C.Seconds <= 60), 'na quinta, espera: ' + IntToStr(C.Seconds));
    Check(C.Login('carla@exemplo.org', PW) = ssBlocked, 'nem a certa passa durante a espera');
    Direct(Owner, OwnerKey, 'UPDATE mp_teste.login_failures SET blocked_until = now()');
    Check((C.Login('carla@exemplo.org', 'errada errada') = ssBlocked) and (C.Seconds > 100), 'a espera dobra: ' + IntToStr(C.Seconds));
    Direct(Owner, OwnerKey, 'UPDATE mp_teste.login_failures SET blocked_until = now()');
    Check(C.Login('Carla@Exemplo.org', PW) = ssOk, 'a certa entra e zera');
    Check(Value('SELECT count(*) FROM mp_teste.login_failures WHERE email = ''carla@exemplo.org''') = '0', 'zerou');
    for I := 1 to 5 do St := B.Login('ninguem@exemplo.org', 'errada errada');
    Check(St = ssBlocked, 'quem nao existe recebe o mesmo: ' + Name_(St));

    { refazer a senha }
    Check(M.Invite('Carla', 'carla@exemplo.org', Code, False) = ssRegistered, 'quem ja tem senha nao perde sem querer');
    Check((M.Invite('Davi', 'davi@exemplo.org', Code, True) = ssInvited) and (B.Login('davi@exemplo.org', PW) = ssWrong), 'senha antiga deixa de valer');
    Direct(Owner, OwnerKey, 'UPDATE mp_teste.people SET invite_expires = now() - interval ''1 day'' WHERE email = ''davi@exemplo.org''');
    Check(B.Join('davi@exemplo.org', Code, PW) = ssExpired, 'convite vencido');

    { senha refeita pelo administrador aparece junto da resposta }
    R := P.Approval.Rules; R.Approvers := AIReadApprovers('Carla Souza carla@exemplo.org'); PJSetApprovalRules(P, R, Err); NewVersion(P); PJSendRequest(P, Err); O.Send(P, Id, nil);
    M.Invite('Carla Souza', 'carla@exemplo.org', Code, True); Check(C.Join('carla@exemplo.org', Code, PW) = ssOk, 'entra com o convite refeito');
    C.List(L); It := L[0]; C.Answer(It, aadApproved, '', nil); O.Answers(Id, J); PJTakeAnswers(P, J, nil, nil); J.Free;
    Check(Pos('refeita pelo administrador', P.Approval.Answers[P.Approval.AnswerCount - 1].Through) > 0, 'dito na resposta: ' + P.Approval.Answers[P.Approval.AnswerCount - 1].Through);
    { retirada: nao entra, nao aprova, e a resposta dada continua }
    NewVersion(P); PJSendRequest(P, Err); O.Send(P, Id, nil); C.List(L); It := L[0];
    Check((M.Remove('Carla@exemplo.org') = ssOk) and (C.Answer(It, aadApproved, '', nil) = ssSession) and (C.Login('carla@exemplo.org', PW) = ssWrong), 'retirada no meio nao responde');
    NewVersion(P); PJSendRequest(P, Err); Check(O.Send(P, Id, nil) = ssPeople, 'e nao recebe papel de novo');
    Check((M.People(People) = ssOk) and (Length(People) = 3) and (O.Answers(Id, J) = ssOk) and (J.Count = 3), 'sai da lista; as respostas ficam'); J.Free;

    { entrada vencida; sem ligacao }
    Direct(Owner, OwnerKey, 'UPDATE mp_teste.person_sessions SET expires_at = now()'); Check(C.List(L) = ssSession, 'entrada vencida');
    C.Free; C := TPJApprover.Create(Link('multiproject_aprovador', 'senha-que-nao-serve'));
    Check((C.Login('carla@exemplo.org', PW) = ssOffline) and (Pos('senha-que', C.Problem) = 0) and (Pos('aprovador', C.Problem) = 0) and (Pos(Host, C.Problem) = 0), 'erro sem endereco nem acesso: ' + C.Problem);
    Check(PJPGEnabled and (O.Send(P, '00000000-0000-4000-8000-000000000009', nil) = ssProject), 'projeto que nao existe');
  finally
    C.Free; B.Free; O.Free; M.Free; Lines.Free; Img.Free; P.Free;
  end;
end;

var S: string; L: TStringList;
begin
  Dir := IncludeTrailingPathDelimiter(GetTempDir) + 'mp_apr_' + IntToStr(GetProcessID) + DirectorySeparator; ForceDirectories(Dir);
  TestHere;
  S := GetEnvironmentVariable('MULTIPROJECT_TEST_PG');
  if S = '' then Writeln('SEM BANCO: a parte do PostgreSQL nao rodou (MULTIPROJECT_TEST_PG)')
  else if GetEnvironmentVariable('MULTIPROJECT_DB_CONFIG') = '' then
  begin
    { o programa le a configuracao do ambiente: roda de novo com ele pronto }
    L := TStringList.Create; L.Delimiter := ':'; L.StrictDelimiter := True; L.DelimitedText := S;
    with TProcess.Create(nil) do
    begin
      Executable := ParamStr(0);
      for S in TStringArray.Create('PATH', 'HOME', 'TMPDIR', 'MULTIPROJECT_TEST_PG') do Environment.Add(S + '=' + GetEnvironmentVariable(S));
      Environment.Add('MULTIPROJECT_DB_CONFIG=' + Dir + 'postgres.ini'); Environment.Add('MP_TESTE_DONO=' + L[4]); Environment.Add('PGPASSWORD=' + L[4]); Environment.Add('MP_TESTE_PROJETO=teste');
      Options := [poWaitOnExit]; Execute; Halt(ExitStatus);
    end;
  end
  else
  begin
    Dir := ExtractFilePath(GetEnvironmentVariable('MULTIPROJECT_DB_CONFIG'));
    L := TStringList.Create; L.Delimiter := ':'; L.StrictDelimiter := True; L.DelimitedText := S;
    Host := L[0]; Port := StrToInt(L[1]); Base := L[2]; Owner := L[3]; OwnerKey := L[4]; L.Free;
    TestServer;
  end;
  if Failed = 0 then Writeln(Format('PASS: %d checks (senha, convite, pedido, regra no banco, resposta no projeto)', [Passed])) else begin Writeln(Format('FAIL: %d de %d checks', [Failed, Passed + Failed])); Halt(1); end;
end.
