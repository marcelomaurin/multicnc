program test_multiproject_ai;
{ MultiProject: IA acompanhando a execucao, sem rede (respostas gravadas).
  - parte local: o que pode ser feito agora e o que esta travado, com a volta da
    maquina (erro) e arquivo invalido;
  - prompt com o estado do projeto, sem caminhos completos de arquivo;
  - resposta: cercas Markdown removidas, tarefa inexistente recusada, duracao
    invalida recusada, prazos aplicados num unico desfazer, replanejamento que
    vira sugestao pelo contrato do plano;
  - pedido de correcao quando a resposta e recusada. }
{$mode objfpc}{$H+}
{ cwstring: sem ela, programa sem janela no Linux rele em dobro os acentos do JSON }
uses {$IFDEF UNIX}cwstring,{$ENDIF}
  Classes, SysUtils, fpjson, aitaskgraph, aiprojectduration, multiproject_types, multiproject_document, multiproject_schedule,
  multiproject_states, multiproject_ai_assist, multiproject_ai_contract, multiproject_json;
var Passed: Integer;
procedure Check(B: Boolean; const Msg: string);
begin if not B then raise Exception.Create(Msg); Inc(Passed); WriteLn('ok   ', Msg); end;

procedure TestAssist;
var
  P: TPJProject; A, B, C, D: TPJTask; Lag: TAITaskLag; Why, Prompt, Answer, Snap: string; S: TPJSchedule;
  R, Bl: TPJTaskNotes; Adv: TPJAdvice; N, I: Integer; Dur: TAIDuration; Err, CId: string;
begin
  P := TPJProject.Create;
  try
    P.Name := 'Suporte'; P.ObjectiveShort := 'Suporte de celular';
    A := P.AddTask('', tkPart, 'Modelar suporte', 'Modelar');
    B := P.AddTask('', tkGeneral, 'Comprar imas', 'Comprar');
    C := P.AddTask('', tkLaserCut, 'Cortar base', 'Cortar');
    D := P.AddTask('', tkGeneral, 'Montar', 'Montar');
    Lag := Default(TAITaskLag);
    Check(P.AddLink(A.Id, C.Id, atlFS, Lag, True, Why), 'vinculo A C');
    Check(P.AddLink(B.Id, D.Id, atlFS, Lag, True, Why), 'vinculo B D');
    Check(P.AddLink(C.Id, D.Id, atlFS, Lag, True, Why), 'vinculo C D');
    A.State := tsPlanned; B.State := tsPlanned; C.State := tsPlanned; D.State := tsPlanned;
    S := TPJSchedule.Create(P);
    try
      S.Compute;
      R := PJReadyTasks(P, S);
      Check((Length(R) = 2) and ((R[0].TaskId = A.Id) or (R[1].TaskId = A.Id)), 'agora: modelar e comprar (sem predecessoras)');
      A.State := tsDone;
      R := PJReadyTasks(P, S);
      Check((Length(R) = 2), 'concluir a peca libera o corte');
      C.Artifact.Path := 'base.gcode'; C.Artifact.Status := 'valid';
      C.Artifact.RunStatus := 'failed'; C.Artifact.RunMessage := 'Alarme 2: limite';
      Bl := PJBlockedTasks(P);
      Check((Length(Bl) = 1) and (Bl[0].TaskId = C.Id) and (Pos('Alarme 2', Bl[0].Text) > 0), 'travado: erro na maquina');
      Check(Pos('TRAVADAS', PJLocalAdviceText(P, S)) > 0, 'texto local lista travadas');
      Prompt := PJAIAdvicePrompt(P, S, EncodeDate(2026, 12, 19));
      Check((Pos('"machine_run" : "failed"', Prompt) > 0) or (Pos('"machine_run":"failed"', Prompt) > 0),
        'prompt leva a volta da maquina');
      Check((Pos('base.gcode', Prompt) > 0) and (Pos('MultiProject.AIAdvice', Prompt) > 0), 'prompt com arquivo e contrato');
    finally
      S.Free;
    end;

    { respostas gravadas }
    Answer := 'Claro! Aqui esta:' + LineEnding + '```json' + LineEnding +
      '{"format":"MultiProject.AIAdvice","schema_version":1,"summary":"Corrigir o limite e recortar.",' +
      '"next_steps":[{"task_id":"' + C.Id + '","action":"Conferir zero e limites e cortar de novo","reason":"alarme 2"},' +
      '{"task_id":"' + B.Id + '","action":"Comprar os imas","reason":"em paralelo"}],' +
      '"blocked":[{"task_id":"' + C.Id + '","cause":"alarme de limite","fix":"reduzir a area"}],' +
      '"risks":["Atraso na montagem"],"duration_updates":[{"task_id":"' + C.Id + '","duration":"3h","reason":"refazer"}],' +
      '"plan":{"format":"MultiProject.AIPlan","schema_version":1,"objective_ref":"' + P.Id + '","tasks":[' +
      '{"ref":"r1","parent_ref":"","name":"Conferir area de corte","short":"Medir","long":"","kind":"general",' +
      '"process":"none","duration":"1h","tech_spec":{"items":[],"text":""},"func_spec":["Area cabe na mesa"]}],' +
      '"links":[],"notes":""}}' + LineEnding + '```';
    Check(PJParseAdvice(P, Answer, Adv, Why), 'resposta com cercas Markdown aceita: ' + Why);
    Check((Length(Adv.Steps) = 2) and (Length(Adv.Blocked) = 1) and (Length(Adv.Updates) = 1) and (Adv.PlanJSON <> ''),
      'passos, travado, prazo e replanejamento lidos');
    Check(Pos('O QUE FAZER AGORA', PJAdviceText(P, Adv)) > 0, 'texto da IA para o usuario');
    Snap := ProjectToJSONText(P);
    Check(not PJParseAdvice(P, StringReplace(Answer, B.Id, 'T-9999', []), Adv, Why) and (Pos('T-9999', Why) > 0),
      'tarefa inexistente recusada');
    Check(not PJParseAdvice(P, StringReplace(Answer, '"3h"', '"tres horas"', []), Adv, Why) and (Pos('duração', Why) > 0),
      'duracao invalida recusada');
    Check(not PJParseAdvice(P, 'nao sei', Adv, Why), 'texto sem JSON recusado');
    Check(ProjectToJSONText(P) = Snap, 'respostas recusadas nao mudam o projeto');
    Check(PJParseAdvice(P, Answer, Adv, Why), 'resposta valida de novo');
    Check(PJApplyDurationUpdates(P, Adv, N, Why) and (N = 1), 'prazo aplicado');
    Check(P.ParseDur('3h', Dur, Err) and (C.Duration.Minutes = Dur.Minutes), 'corte com 3h');
    CId := C.Id;  { o desfazer recria as tarefas }
    Check(P.Undo and (P.FindTask(CId).Duration.Minutes <> Dur.Minutes), 'desfazer volta o prazo');
    N := PJImportAIPlan(P, Adv.PlanJSON, 'mock', Why);
    Check(N = 1, 'replanejamento vira sugestao: ' + Why);
    I := P.Count - 1;
    Check(P[I].State = tsSuggested, 'tarefa nova fica como sugestao');
    Prompt := PJAIRepairPrompt('PEDIDO', '{"x":1', 'JSON incompleto');
    Check((Pos('PEDIDO', Prompt) = 1) and (Pos('JSON incompleto', Prompt) > 0) and (Pos('{"x":1', Prompt) > 0),
      'pedido de correcao leva o motivo e a resposta anterior');
    Check(PJExtractJSON('texto {"a":"}"} fim') = '{"a":"}"}', 'extrai JSON respeitando chaves dentro de texto');
  finally
    P.Free;
  end;
end;

begin
  try
    TestAssist;
    WriteLn('PASS: ', Passed, ' checks');
  except
    on E: Exception do begin WriteLn('FAIL: ', E.Message); ExitCode := 1; end;
  end;
end.
