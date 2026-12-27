program fake_agent;

{ O agente de mentira como programa, aberto do mesmo jeito que o MultiCAD:
    fake_agent --project <pasta> --new <artefato> --task <artefato>.task.json
  FAKE_AGENT_ASK=<assunto> pergunta no passo 3; FAKE_AGENT_DIE=<passo> cai ali. }

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, multiproject_lang, multisuite_taskresult, multiproject_fake_agent;

var
  A: TFakeAgent;
  I, N, Die: Integer;
  F, T: string;

begin
  F := ''; T := '';
  for I := 1 to ParamCount - 1 do
    if (ParamStr(I) = '--new') or (ParamStr(I) = '--file') then F := ParamStr(I + 1)
    else if ParamStr(I) = '--task' then T := ParamStr(I + 1);
  if ParamCount = 0 then begin Writeln('uso: fake_agent --new <artefato> --task <artefato>.task.json'); Exit; end;
  if (F = '') or (T = '') then Halt(2);
  A := TFakeAgent.Create(F, SuiteTaskIdFromContext(T));
  A.Subject := GetEnvironmentVariable('FAKE_AGENT_ASK'); A.Question := 'Qual é o valor de: ' + A.Subject + '?';
  if A.Subject <> '' then A.AskAt := 3;
  Die := StrToIntDef(GetEnvironmentVariable('FAKE_AGENT_DIE'), 0);
  for N := 1 to 1200 do
  begin
    A.Tick;
    if (Die > 0) and (A.Step >= Die) then Halt(3);
    if A.Done or A.Cancelled then Break;
    Sleep(StrToIntDef(GetEnvironmentVariable('FAKE_AGENT_MS'), 500));
  end;
  A.Close; A.Free;
end.
