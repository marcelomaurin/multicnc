program test_agent_cycle;

{ CAD6: o ciclo inteiro com os dois programas de verdade. Este teste e o lado do
  MultiProject (a mesma mesa de trabalho que a tela usa) e abre o executavel do
  MultiCAD. So a IA e de mentira (multicad/tests/fake_cad_ai.py). Sem
  argumentos nao ha o que ensaiar, e ele diz isso.

  Uso: test_agent_cycle EXECUTAVEL_DO_MULTICAD ENDERECO_DA_IA
    ENDERECO: o caminho de fake_cad_ai.py (Linux, vai no lugar da linha de comando
    do Antigravity) ou http://127.0.0.1:PORTA/v1/chat/completions (Windows).

  A configuracao e gravada na pasta do usuario: rode com HOME (Linux) ou
  LOCALAPPDATA (Windows) apontando para uma pasta temporaria, e FAKE_CAD_DIR para
  outra (as medidas que a IA de mentira exige). }

{$mode objfpc}{$H+}{$codepage utf8}

uses
  {$IFDEF UNIX}cthreads, cwstring,{$ENDIF}
  Classes, SysUtils, Process, aitasksheet, multisuite_agentmsg, multiproject_lang, multiproject_types, multiproject_document,
  multiproject_json, multiproject_sheet, multiproject_artifacts, multiproject_agents, multiproject_agent_sample, multisuite_taskresult, multicad_document;

type
  TBench = class
    P: TPJProject;
    Desk: TPJAgentDesk;
    App: TProcess;
    Base: string;
    Launches: Integer;
    constructor Create(const AName: string);
    destructor Destroy; override;
    function Launch(T: TPJTask; const AArtifact: string; out AErr: string): Boolean;
    function Part: string;
    function Job: TPJAgentJob;
    { le ate o trabalho chegar a este estado, ou a este passo }
    function Wait(AState: TPJJobState; AStep: Integer = 0; ASec: Integer = 40): Boolean;
    procedure Kill;
  end;

var
  Passed, Failed, Rooms: Integer;
  Exe, Address, Err: string;

procedure Check(Cond: Boolean; const What: string);
begin
  if Cond then begin Inc(Passed); WriteLn('PASS: ', What); end else begin Inc(Failed); WriteLn('FALHOU: ', What); end;
  Flush(Output);
end;

procedure WriteText(const AFile, AText: string);
var L: TStringList;
begin
  ForceDirectories(ExtractFilePath(AFile)); L := TStringList.Create;
  try L.Text := AText; L.SaveToFile(AFile); finally L.Free; end;
end;

procedure Configure;
var Dir: string;
begin
  {$IFDEF WINDOWS}
  Dir := GetEnvironmentVariable('LOCALAPPDATA') + '\MultiCAD\privado\';
  {$ELSE}
  { o GitHub define XDG_CONFIG_HOME, e o MultiCAD o respeita }
  Dir := GetEnvironmentVariable('XDG_CONFIG_HOME'); if Dir = '' then Dir := GetEnvironmentVariable('HOME') + '/.config';
  { a permissao de envio, que a pessoa da uma vez na faixa }
  WriteText(Dir + '/multicad/envio_ia.txt', 'antigravity'); Dir := Dir + '/MultiCAD/privado/';
  {$ENDIF}
  if Pos('http', Address) = 1 then
    WriteText(Dir + 'configuracao-ia.ini', '[Geral]'#10'texto=openai-compatible'#10'[Texto.openai-compatible]'#10'modelo=teste'#10'endpoint=' + Address)
  else
    WriteText(Dir + 'configuracao-ia.ini', '[Geral]'#10'texto=antigravity'#10'[Texto.antigravity]'#10'endpoint=' + Address);
end;

constructor TBench.Create(const AName: string);
begin
  Inc(Rooms);
  Base := IncludeTrailingPathDelimiter(GetTempDir) + 'mcad_ciclo_' + IntToStr(GetProcessID) + '_' + IntToStr(Rooms) + ' ' + AName + DirectorySeparator;
  ForceDirectories(Base + 'pecas');
  P := TPJProject.Create; BuildPlate(P); SaveProjectFile(P, Base + 'suporte.mproj');
  Desk := TPJAgentDesk.Create(P); Desk.OnLaunch := @Launch; Desk.OpenMs := 20000; Desk.SilentMs := 15000; Desk.Open(Base + 'suporte.mproj');
end;

procedure TBench.Kill;
begin
  if App <> nil then begin App.Terminate(1); App.WaitOnExit; end;
  FreeAndNil(App);
end;

destructor TBench.Destroy;
begin
  Kill; Desk.Free; P.Free;
  inherited Destroy;
end;

function TBench.Launch(T: TPJTask; const AArtifact: string; out AErr: string): Boolean;
var Task: string;
begin
  Inc(Launches); AErr := ''; Kill;
  Task := AArtifact + '.task.json'; if not FileExists(Task) then WriteText(Task, '{"format":"MultiProject.Task","schema_version":1,"task":"' + T.Id + '","name":"Placa"}');
  App := TProcess.Create(nil); App.Executable := Exe;
  App.Parameters.Add('--project'); App.Parameters.Add(ExcludeTrailingPathDelimiter(Base));
  if FileExists(AArtifact) then App.Parameters.Add('--file') else App.Parameters.Add('--new');
  App.Parameters.Add(AArtifact); App.Parameters.Add('--task'); App.Parameters.Add(Task);
  App.Execute; Result := True;
end;

function TBench.Part: string;
begin
  Result := Base + 'pecas' + DirectorySeparator + 'T-0001_placa.mcad';
end;

function TBench.Job: TPJAgentJob;
begin
  Result := Desk.Find('T-0001');
end;

function TBench.Wait(AState: TPJJobState; AStep, ASec: Integer): Boolean;
var T: QWord;
begin
  T := GetTickCount64;
  repeat
    Desk.Poll; Result := (Job.State = AState) and (Job.Step >= AStep);
    if not Result then Sleep(50);
  until Result or (GetTickCount64 - T > QWord(ASec) * 1000);
end;

function Table(J: TPJAgentJob): string;
var M: TPJMeasure;
begin
  Result := ''; for M in J.Result.Measures do Result := Result + ' [' + M.Name + ': ' + M.Asked + ' / ' + M.Got + ']';
end;

function Tree(const AFile: string): string;
var D: TCadDocument; I: Integer; E: string;
begin
  Result := ''; D := TCadDocument.Create;
  try
    if not D.LoadFromFile(AFile, E) then Exit(E);
    for I := 4 to D.Count - 1 do Result := Result + D.Feature(I).Name + ';';
  finally D.Free; end;
end;

procedure Need(const AName: string);
var F: string;
begin
  F := GetEnvironmentVariable('FAKE_CAD_DIR'); F := IncludeTrailingPathDelimiter(F) + 'fake_cad_ai.pergunta';
  if AName = '' then DeleteFile(F) else WriteText(F, AName);
end;

const
  WHOLE = 'Esboço1;Placa;Esboço2;Furos dos parafusos;Cantos externos;';

{ a peca simples, do pedido ao aceite. Falta o raio dos cantos na ficha, mas ele
  esta num requisito: o MultiProject responde sozinho }
procedure TestWhole;
var B: TBench; J: TPJAgentJob; T: QWord; Ok: Boolean; S: string;
begin
  Need('Raio dos cantos externos'); B := TBench.Create('inteiro');
  try
    T := GetTickCount64;
    Check(B.Desk.Start(B.P.FindTask('T-0001'), B.Part, Err), 'pedido: ' + Err); J := B.Job;
    Ok := B.Wait(jsDone); Check(Ok, 'terminou em ' + IntToStr(GetTickCount64 - T) + ' ms: ' + J.Doing + J.Reason);
    Check((Length(J.Notes) = 1) and (J.Notes[0].Ref = 'RQ-02') and (B.P.Decisions.Count = 0), 'o raio veio do requisito, sem perguntar à pessoa');
    Check(J.Result.Present and (J.Result.Problems = nil) and not B.Desk.Differs(J), 'medidas certas:' + Table(J));
    Check(Tree(B.Part) = WHOLE, 'árvore: ' + Tree(B.Part));
    Check(FileExists(ChangeFileExt(B.Part, '.png')), 'imagem da peça');
    Check(B.Desk.Accept(J, 'Marcelo', '', Err), 'aceita no MultiProject: ' + Err);
    Check(B.App.Running, 'o MultiCAD continua aberto');
    { o script fica com a tarefa; refazer guarda o anterior, se era outro (aqui, mexido a mao) }
    S := ChangeFileExt(B.Part, '.mcscript');
    Check(SameFileName(PJScriptFile(B.P.FindTask('T-0001'), B.Base + 'suporte.mproj'), S) and FileExists(S), 'script na tarefa: ' + B.P.FindTask('T-0001').Artifact.Script);
    Check(Length(J.Log) > 5, 'registro com ' + IntToStr(Length(J.Log)) + ' linhas');
    with TStringList.Create do try LoadFromFile(S); Add('// mexido a mao'); SaveToFile(S); finally Free; end;
    Ok := B.Desk.Redo(B.P.FindTask('T-0001'), B.Part, Err); Check(Ok, 'gerar de novo: ' + Err);
    Ok := B.Wait(jsDone); Check(Ok and (Tree(B.Part) = WHOLE), 'peça refeita: ' + Tree(B.Part) + B.Job.Doing + B.Job.Reason);
    Ok := B.Desk.CloseAlone(B.Job, Err); Check(Ok and (B.P.FindTask('T-0001').State = tsDone), 'com tudo certo a tarefa fecha sozinha: ' + Err + Table(B.Job));
    Check(FileExists(S) and FileExists(ChangeFileExt(B.Part, '') + ' (anterior 1).mcscript'), 'o script anterior fica guardado');
  finally B.Free; end;
end;

{ medida que ninguem disse: vira duvida, o projeto para, e segue com a resposta }
procedure TestPerson;
var B: TBench; J: TPJAgentJob; T: QWord; Ok: Boolean;
begin
  Need('Raio dos cantos internos'); B := TBench.Create('pergunta');
  try
    B.Desk.Start(B.P.FindTask('T-0001'), B.Part, Err); J := B.Job; B.Wait(jsWorking); T := GetTickCount64;
    Ok := B.Wait(jsAsking); Check(Ok and (B.P.Decisions.OpenCount = 1), 'virou dúvida em ' + IntToStr(GetTickCount64 - T) + ' ms');
    Check(not FileExists(B.Part) or (Tree(B.Part) = ''), 'e nada foi desenhado');
    Check(B.P.ResolveDecision(B.P.Decisions[0].Id, '2 mm', '', 'Marcelo', Err), 'respondida: ' + Err); ApprovePlate(B.P);
    Ok := B.Wait(jsDone); Check(Ok and (Tree(B.Part) <> ''), 'segue com a resposta e termina: ' + Tree(B.Part) + ' ' + J.Reason);
    { a IA de mentira nao fez o raio pedido: com medida faltando, a tarefa nao fecha }
    Ok := B.Desk.CloseAlone(J, Err); Check(B.Desk.Differs(J) and not Ok and (B.P.FindTask('T-0001').State = tsInProgress), 'com medida faltando a tarefa fica aberta:' + Table(J));
  finally B.Free; end;
end;

{ o MultiCAD cai no meio }
procedure TestFall;
var B: TBench; J: TPJAgentJob; Before: string; Ok: Boolean;
begin
  Need('Raio dos cantos externos'); B := TBench.Create('queda');
  try
    B.Desk.SilentMs := 3000; B.Desk.Open(B.Base + 'suporte.mproj');
    B.Desk.Start(B.P.FindTask('T-0001'), B.Part, Err); J := B.Job;
    Ok := B.Wait(jsWorking, 2); Check(Ok, 'no passo ' + IntToStr(J.Step)); B.Kill; Before := Tree(B.Part);
    Ok := B.Wait(jsFell); Check(Ok, 'queda percebida, com ' + Before);
    Check(B.Desk.Resume(J, Err), 'continuar: ' + Err);
    Ok := B.Wait(jsDone); Check(Ok and (Tree(B.Part) = WHOLE), 'termina com as mesmas operações, sem repetir: ' + Tree(B.Part) + J.Reason);
    { ajuste com ele aberto }
    Ok := B.Desk.Again(J, 'deixe como está, só confira', Err) and B.Wait(jsDone); Check(Ok and (B.Launches = 2) and (Tree(B.Part) = WHOLE), 'ajuste no programa aberto: ' + Tree(B.Part) + Err);
  finally B.Free; end;
end;

begin
  if ParamCount < 2 then begin WriteLn('NÃO TESTADO: test_agent_cycle precisa do executável do MultiCAD e da IA de mentira'); Exit; end;
  Exe := ExpandFileName(ParamStr(1)); Address := ParamStr(2);
  Configure;
  TestWhole; TestPerson; TestFall; Need('');
  WriteLn(Format('PASS test_agent_cycle: %d verificações, falhas=%d', [Passed + Failed, Failed]));
  if Failed > 0 then Halt(1);
end.
