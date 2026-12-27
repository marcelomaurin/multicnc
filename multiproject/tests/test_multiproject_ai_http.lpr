program test_multiproject_ai_http;
{ MultiProject: "Gerar com IA" pela biblioteca CHATGPT (TAIUnifiedLLM) contra um
  servidor simulado compativel com OpenAI (tests/fake_llm_server.py). A primeira
  resposta vem quebrada; TPJAskWork manda o motivo e a IA corrige na segunda.
  Sem MP_FAKE_LLM o teste so confere a montagem do pedido de correcao. }
{$mode objfpc}{$H+}
uses {$IFDEF UNIX}cthreads,{$ENDIF} Interfaces, Classes, SysUtils, aibackgroundask, aillmproviders, multiproject_types, multiproject_document,
  multiproject_json, multiproject_ai_contract, multiproject_ai_assist, multiproject_ask;
type
  TSink = class
    Done, Ok: Boolean; Answer, Reason, Progress: string; Tries: Integer;
    procedure Finished(Sender: TObject; AOk: Boolean; const AAnswer, AReason: string; ATries: Integer);
    procedure Moving(Sender: TObject; const AText: string);
  end;
procedure TSink.Finished(Sender: TObject; AOk: Boolean; const AAnswer, AReason: string; ATries: Integer);
begin
  Done := True; Ok := AOk; Answer := AAnswer; Reason := AReason; Tries := ATries;
end;
procedure TSink.Moving(Sender: TObject; const AText: string);
begin
  Progress := Progress + AText;
end;
var P: TPJProject; Ask: TAIBackgroundAsk; Spec: TPJAskSpec; K: TSink; Reason: string; N: Integer;
begin
  if GetEnvironmentVariable('MP_FAKE_LLM') = '' then
  begin
    if Pos('recusada', PJAIRepairPrompt('x', 'y', 'z')) = 0 then begin WriteLn('FAIL: pedido de correcao'); Halt(1); end;
    WriteLn('PASS: sem servidor simulado (rode tests/fake_llm_server.py)');
    Exit;
  end;
  P := TPJProject.Create; Ask := TAIBackgroundAsk.Create(nil); K := TSink.Create;
  try
    P.ObjectiveShort := 'Suporte de celular para carro';
    Spec := Default(TPJAskSpec);
    Spec.Provider := llmOpenAICompatible;
    Spec.Endpoint := 'http://127.0.0.1:' + GetEnvironmentVariable('MP_FAKE_LLM') + '/v1/chat/completions';
    Spec.Model := 'simulado'; Spec.Token := 'x'; Spec.MaxTokens := 4000; Spec.Timeout := 20000; Spec.MaxTries := 3;
    Spec.Prompt := PJAIPlanPrompt(P); Spec.Context := ProjectToJSONText(P); Spec.Check := @PJCheckPlan;
    Ask.OnDone := @K.Finished; Ask.OnProgress := @K.Moving;
    if not Ask.Start(TPJAskWork.Create(Spec), Reason) then begin WriteLn('FAIL: ', Reason); Halt(1); end;
    N := 0;
    while not K.Done and (N < 3000) do begin CheckSynchronize(10); Inc(N); end;
    if not K.Ok then begin WriteLn('FAIL: ', K.Reason); Halt(1); end;
    N := PJImportAIPlan(P, PJExtractJSON(K.Answer), 'simulado', Reason);
    if (K.Tries <> 2) or (K.Progress <> PJ_ASK_RETRY) or (N <> 2) or (P.Count <> 2) or (P.LinkCount <> 1) then
    begin WriteLn(Format('FAIL: tentativas=%d andamento=%s tarefas=%d (%s)', [K.Tries, K.Progress, N, Reason])); Halt(1); end;
    WriteLn('ok   resposta quebrada recusada e corrigida na 2a tentativa; 2 tarefas e 1 vinculo sugeridos');
    WriteLn('PASS: IA pela biblioteca CHATGPT, fora da linha principal');
  finally Ask.Free; K.Free; P.Free; end;
end.
