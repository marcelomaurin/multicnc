program test_multiproject_ai_http;
{ MultiProject: "Gerar com IA" pela biblioteca CHATGPT (TAIUnifiedLLM) contra um
  servidor simulado compativel com OpenAI (tests/fake_llm_server.py). A primeira
  resposta vem quebrada; PJAskChecked manda o motivo e a IA corrige na segunda.
  Sem MP_FAKE_LLM o teste so confere a montagem do pedido de correcao. }
{$mode objfpc}{$H+}
uses Interfaces, Classes, SysUtils, aiunifiedllm, aillmproviders, multiproject_types, multiproject_document,
  multiproject_json, multiproject_ai_contract, multiproject_ai_assist, multiproject_aidlg;
type
  TChecker = class
    Doc: TPJProject;
    function Check(const AText: string; out Reason: string): Boolean;
  end;
function TChecker.Check(const AText: string; out Reason: string): Boolean;
var Q: TPJProject;
begin
  Q := TPJProject.Create;
  try
    ProjectFromJSONText(Q, ProjectToJSONText(Doc));
    Result := PJImportAIPlan(Q, PJExtractJSON(AText), 'conferencia', Reason) >= 0;
  finally Q.Free; end;
end;
var P: TPJProject; LLM: TAIUnifiedLLM; C: TChecker; Answer, Reason: string; Tries, N: Integer;
begin
  if GetEnvironmentVariable('MP_FAKE_LLM') = '' then
  begin
    if Pos('recusada', PJAIRepairPrompt('x', 'y', 'z')) = 0 then begin WriteLn('FAIL: pedido de correcao'); Halt(1); end;
    WriteLn('PASS: sem servidor simulado (rode tests/fake_llm_server.py)');
    Exit;
  end;
  P := TPJProject.Create; LLM := TAIUnifiedLLM.Create(nil); C := TChecker.Create;
  try
    P.ObjectiveShort := 'Suporte de celular para carro';
    C.Doc := P;
    LLM.ProviderKind := llmOpenAICompatible;
    LLM.Endpoint := 'http://127.0.0.1:' + GetEnvironmentVariable('MP_FAKE_LLM') + '/v1/chat/completions';
    LLM.Model := 'simulado'; LLM.Token := 'x'; LLM.Stream := False; LLM.MaxTokens := 4000;
    if not PJAskChecked(LLM, PJAIPlanPrompt(P), @C.Check, Answer, Reason, Tries) then
    begin WriteLn('FAIL: ', Reason); Halt(1); end;
    N := PJImportAIPlan(P, PJExtractJSON(Answer), 'simulado', Reason);
    if (Tries <> 2) or (N <> 2) or (P.Count <> 2) or (P.LinkCount <> 1) then
    begin WriteLn(Format('FAIL: tentativas=%d tarefas=%d (%s)', [Tries, N, Reason])); Halt(1); end;
    WriteLn('ok   resposta quebrada recusada e corrigida na 2a tentativa; 2 tarefas e 1 vinculo sugeridos');
    WriteLn('PASS: IA pela biblioteca CHATGPT');
  finally C.Free; LLM.Free; P.Free; end;
end.
