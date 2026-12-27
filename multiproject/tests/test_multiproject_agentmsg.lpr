program test_multiproject_agentmsg;

{ Mensagens entre o MultiProject e o programa que executa (MA11): so arquivos. }

{$mode objfpc}{$H+}

uses
  { cwstring: sem ela, programa sem janela no Linux rele em dobro os acentos do JSON }
  {$IFDEF UNIX}cwstring,{$ENDIF}
  Classes, SysUtils, fpjson, multisuite_agentmsg, multiproject_lang;

var
  Passed, Failed: Integer;
  Base: string;

procedure Check(Cond: Boolean; const What: string);
begin
  if Cond then Inc(Passed)
  else begin Inc(Failed); Writeln('FALHOU: ', What); end;
end;

function Fresh(const AName: string): string;
var SR: TSearchRec;
begin
  Result := Base + AName + DirectorySeparator;
  ForceDirectories(Result);
  if FindFirst(Result + '*', faAnyFile, SR) = 0 then
  begin repeat if (SR.Attr and faDirectory) = 0 then DeleteFile(Result + SR.Name); until FindNext(SR) <> 0; FindClose(SR); end;
end;

function Request: TJSONObject;
begin
  Result := TJSONObject.Create(['artifact', 'placa.mcad', 'sheet_sha256', 'abc', 'sheet', TJSONObject.Create(['spec', 'ç'])]);
end;

function Status(AStep: Integer): TJSONObject;
begin
  Result := TJSONObject.Create(['step', AStep, 'steps', 7, 'doing', 'furos do servo']);
end;

function Question: TJSONObject;
begin
  Result := TJSONObject.Create(['question', 'Qual o raio?', 'part', 'spec', 'why', 'sem isso não fecho o contorno',
    'options', TJSONArray.Create([TJSONObject.Create(['answer', '3 mm', 'effect', 'cabe a fresa'])])]);
end;

procedure WriteRaw(const AFile, S: string);
var L: TStringList;
begin
  L := TStringList.Create; try L.Text := S; L.SaveToFile(AFile); finally L.Free; end;
end;

function ReadRaw(const AFile: string): string;
var L: TStringList;
begin
  L := TStringList.Create; try L.LoadFromFile(AFile); Result := L.Text; finally L.Free; end;
end;

procedure TestTalk;
var P, A: TSuiteAgentBox; Err, R, Q, D, Text: string; M: TSuiteAgentMessage;
begin
  D := Fresh('conversa com espaço');
  P := TSuiteAgentBox.Create(D, sasProject, 'MultiProject', 'T-0003', 'A'); A := TSuiteAgentBox.Create(D, sasAgent, 'MultiCAD', 'T-0003', '');
  try
    Check((A.Next = nil) and (P.Next = nil), 'pasta vazia nao tem nada');
    Check((A.Send(SAK_STATUS, Status(1), '', Err) = '') and (Err = 'sem pedido'), 'agente nao comeca sem pedido: ' + Err);
    R := P.Send(SAK_REQUEST, Request, '', Err);
    Check((R = 'p-000001') and FileExists(D + 'p-000001-task_request.json') and (Err = ''), 'pedido gravado: ' + Err);
    Check(not FileExists(D + 'p-000001-task_request.json.tmp'), 'sem temporario');
    M := A.Next; Text := M.Body.Objects['sheet'].Strings['spec'];
    Check((M <> nil) and (M.Refused = sarNone) and (M.Kind = SAK_REQUEST) and (Text = 'ç'), 'agente leu o pedido');
    M.Free;
    Check((A.Request = R) and (A.Revision = 'A') and (A.Next = nil), 'agente assumiu o pedido e a revisao');
    Check(A.Send(SAK_STATUS, Status(1), R, Err) = 'a-000001', 'estado: ' + Err);
    Q := A.Send(SAK_QUESTION, Question, '', Err);
    Check(Q = 'a-000002', 'pergunta: ' + Err);
    M := P.Next; Check((M.Kind = SAK_STATUS) and (M.Body.Get('step', 0) = 1) and (M.Refused = sarNone), 'na ordem: estado'); M.Free;
    M := P.Next; Check((M.Kind = SAK_QUESTION) and (M.Id = Q) and (M.Refused = sarNone) and (M.Request = R), 'na ordem: pergunta'); M.Free;
    Check(not P.Replied(Q), 'ainda sem resposta');
    P.Send(SAK_ANSWER, TJSONObject.Create(['answer', '3 mm', 'origin', 'RQ-03', 'origin_kind', 'record', 'sheet', TJSONObject.Create]), Q, Err);
    Check(P.Replied(Q) and P.Replied(Q, SAK_ANSWER) and not P.Replied(Q, SAK_CANCEL), 'respondida: ' + Err);
    M := A.Next; Check((M.Kind = SAK_ANSWER) and (M.ReplyTo = Q), 'agente leu a resposta'); M.Free;
    { cada lado so manda o que e dele }
    Check((A.Send(SAK_CANCEL, TJSONObject.Create(['reason', 'x']), '', Err) = '') and (Err <> ''), 'agente nao cancela');
    Check((P.Send(SAK_RESULT, TJSONObject.Create(['files', TJSONArray.Create, 'measures', TJSONArray.Create, 'differences', TJSONArray.Create]), '', Err) = '') and (Err <> ''), 'MultiProject nao entrega resultado');
  finally P.Free; A.Free; end;
  { reabrir: tudo se refaz pelos arquivos }
  P := TSuiteAgentBox.Create(D, sasProject, 'MultiProject', 'T-0003', 'A');
  try
    P.Request := R;
    M := P.Next; Check((M.Seq = 1) and (M.Refused = sarNone), 'reaberto le do comeco'); M.Free;
    M := P.Next; Check(P.Replied(M.Id), 'reaberto sabe que ja respondeu'); M.Free;
  finally P.Free; end;
end;

procedure TestRefusals;
var P, A: TSuiteAgentBox; Err, D, R, S: string; M: TSuiteAgentMessage;

  procedure Expect(ABox: TSuiteAgentBox; R: TSuiteAgentRefusal; const What: string);
  begin
    M := ABox.Next;
    if M = nil then begin Check(False, What + ': nada chegou'); Exit; end;
    Check(M.Refused = R, What + ': ' + SuiteAgentRefusalName(M.Refused) + ' ' + M.Detail); M.Free;
  end;

begin
  D := Fresh('recusas');
  P := TSuiteAgentBox.Create(D, sasProject, 'MultiProject', 'T-0003', 'A'); A := TSuiteAgentBox.Create(D, sasAgent, 'MultiCAD', 'T-0003', '');
  try
    P.RetryMs := 120; A.RetryMs := 120;
    R := P.Send(SAK_REQUEST, Request, '', Err); Expect(A, sarNone, 'pedido');
    A.Send(SAK_STATUS, Status(1), '', Err); Expect(P, sarNone, 'estado');
    { repetida: o mesmo conteudo com outro nome de arquivo }
    WriteRaw(D + 'a-000002-status.json', ReadRaw(D + 'a-000001-status.json')); Expect(P, sarRepeated, 'repetida para o MultiProject');
    WriteRaw(D + 'p-000002-task_request.json', ReadRaw(D + 'p-000001-task_request.json')); Expect(A, sarRepeated, 'pedido repetido nao executa duas vezes');
    { revisao antiga }
    A.Send(SAK_STATUS, Status(2), '', Err); P.Revision := 'B'; Expect(P, sarRevision, 'agente ainda na revisao A');
    P.Send(SAK_ANSWER, TJSONObject.Create(['answer', 'x', 'origin', 'D-0001', 'origin_kind', 'developer', 'sheet', TJSONObject.Create]), '', Err);
    Expect(A, sarNone, 'resposta na revisao B: ' + Err); Check(A.Revision = 'B', 'agente passou para a B');
    P.Revision := 'A'; P.Send(SAK_CANCEL, TJSONObject.Create(['reason', 'x']), '', Err); Expect(A, sarRevision, 'nunca volta para a A');
    Check(A.Revision = 'B', 'continua na B');
    P.Revision := 'B';
    { pedido novo: o que o agente ainda manda do velho nao vale }
    A.Send(SAK_STATUS, Status(3), '', Err); P.Send(SAK_REQUEST, Request, '', Err); Expect(P, sarRequest, 'do pedido anterior');
    Expect(A, sarNone, 'pedido novo'); Check(A.Request <> R, 'segue o novo');
    { outra tarefa, formato e lixo }
    A.Send(SAK_STATUS, Status(4), '', Err); S := D + 'a-000005-status.json';
    Check(FileExists(S), 'quinta do agente');
    WriteRaw(S, StringReplace(ReadRaw(S), 'T-0003', 'T-0004', [])); Expect(P, sarTask, 'outra tarefa');
    A.Send(SAK_STATUS, Status(4), '', Err); S := D + 'a-000006-status.json';
    WriteRaw(S, StringReplace(StringReplace(ReadRaw(S), '"schema_version" : 1', '"schema_version" : 2', []), '"schema_version": 1', '"schema_version": 2', [])); Expect(P, sarFormat, 'versao do formato');
    WriteRaw(D + 'a-000007-status.json', '{"format": "MultiSuite.Agent'); Expect(P, sarFormat, 'pela metade');
    WriteRaw(D + 'a-000008-status.json', '[]'); Expect(P, sarFormat, 'lista');
    { do lado errado }
    WriteRaw(D + 'a-000009-cancel.json', StringReplace(StringReplace(ReadRaw(D + 'p-000004-cancel.json'), 'p-000004', 'a-000009', []), '4,', '9,', []));
    Expect(P, sarSender, 'cancelamento vindo do agente');
    { buraco na numeracao: espera um pouco e segue }
    WriteRaw(D + 'a-000011-status.json', '[]');
    M := P.Next; Check(M = nil, 'espera o numero que falta'); M.Free;
    Sleep(150); Expect(P, sarMissing, 'desistiu do numero que falta'); Expect(P, sarFormat, 'leu o seguinte');
    { arquivo vazio: pode estar sendo gravado }
    TFileStream.Create(D + 'a-000012-status.json', fmCreate).Free;
    M := P.Next; Check(M = nil, 'arquivo vazio espera'); M.Free;
    Sleep(150); Expect(P, sarFormat, 'vazio para sempre e recusado');
    Check(P.Next = nil, 'fim');
  finally P.Free; A.Free; end;
end;

procedure TestBodies;
var B: TJSONObject;

  procedure Bad(const AKind: string; AB: TJSONObject; const What: string);
  begin Check(SuiteAgentBodyError(AKind, AB) <> '', What); AB.Free; end;

  procedure Good(const AKind: string; AB: TJSONObject);
  begin Check(SuiteAgentBodyError(AKind, AB) = '', AKind + ': ' + SuiteAgentBodyError(AKind, AB)); AB.Free; end;

begin
  Good(SAK_REQUEST, Request); Good(SAK_STATUS, Status(7)); Good(SAK_QUESTION, Question);
  Bad(SAK_STATUS, Status(8), 'passo 8 de 7'); Bad(SAK_STATUS, TJSONObject.Create, 'estado vazio'); Bad('dance', TJSONObject.Create, 'tipo inventado');
  B := Question; B.Delete('why'); Bad(SAK_QUESTION, B, 'pergunta sem dizer por que trava');
  B := Question; B.Arrays['options'].Objects[0].Delete('effect'); Bad(SAK_QUESTION, B, 'opcao sem consequencia');
  B := Question; B.Strings['question'] := '  '; Bad(SAK_QUESTION, B, 'pergunta em branco');
  Bad(SAK_ANSWER, TJSONObject.Create(['answer', '3', 'origin', 'RQ-03', 'origin_kind', 'ia', 'sheet', TJSONObject.Create]), 'origem inventada');
  Bad(SAK_ANSWER, TJSONObject.Create(['answer', '3', 'origin', '', 'origin_kind', 'record', 'sheet', TJSONObject.Create]), 'resposta sem origem');
  Bad(SAK_RESULT, TJSONObject.Create(['files', TJSONArray.Create([TJSONObject.Create(['path', 'a.mcad', 'role', 'primary'])]), 'measures', TJSONArray.Create, 'differences', TJSONArray.Create]), 'arquivo sem SHA-256');
  Bad(SAK_CANCEL, TJSONObject.Create, 'cancelar sem motivo');
end;

procedure TestPulse;
var P, A: TSuiteAgentBox; D, Err: string;
begin
  D := Fresh('sinal');
  P := TSuiteAgentBox.Create(D, sasProject, 'MultiProject', 'T-0003', 'A'); A := TSuiteAgentBox.Create(D, sasAgent, 'MultiCAD', 'T-0003', '');
  try
    P.SilentMs := 200;
    Check(P.Pulse = sapNever, 'nunca abriu');
    A.Beat; Check(P.Pulse = sapUnsure, 'um sinal so pode ser velho');
    A.Beat; Check(P.Pulse = sapAlive, 'contou: esta aberto');
    Sleep(250); Check(P.Pulse = sapSilent, 'parou de contar');
    A.Beat; Check(P.Pulse = sapAlive, 'voltou');
    A.Beat(True); Check(P.Pulse = sapClosed, 'avisou que fechou');
    P.ForgetPulse; Check(P.Pulse = sapNever, 'vai abrir de novo');
    A.Beat; Check(P.Pulse = sapAlive, 'depois de esquecer, o primeiro sinal ja vale');
    Check(SuiteAgentWriteFile(D + 'x.json', 'abc', 0, Err) and SuiteAgentWriteFile(D + 'x.json', 'de', 0, Err) and (Trim(ReadRaw(D + 'x.json')) = 'de'), 'grava por cima');
    Check(not SuiteAgentWriteFile(Base + 'nao' + DirectorySeparator + 'ha' + DirectorySeparator + 'x', 'a', 0, Err) and (Err <> ''), 'sem pasta diz o motivo');
  finally P.Free; A.Free; end;
end;

procedure TestProgram;
var L: string;
begin
  Check(SuiteProgramHasAgent(ParamStr(0)), 'este programa sabe conversar');
  L := Base + 'velho.exe'; WriteRaw(L, StringOfChar('x', 3000000)); Check(not SuiteProgramHasAgent(L), 'programa antigo');
  WriteRaw(L, StringOfChar('x', 1024 * 1024 - 9) + SUITE_AGENT_FORMAT + 'yyy'); Check(SuiteProgramHasAgent(L), 'nome partido entre dois blocos');
  Check(not SuiteProgramHasAgent(Base + 'nao_existe'), 'programa que nao existe');
end;

begin
  Base := IncludeTrailingPathDelimiter(GetTempDir) + 'mp_agentmsg_' + IntToStr(GetProcessID) + DirectorySeparator;
  TestTalk; TestRefusals; TestBodies; TestPulse; TestProgram;
  Writeln('verificacoes=', Passed + Failed, ' falhas=', Failed);
  if Failed = 0 then Writeln('PASS test_multiproject_agentmsg') else Halt(1);
end.
