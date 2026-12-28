program test_multiproject_example;

{ MA09: o motor DC com as fichas completas. Monta o projeto a partir de
  examples/motor_dc_fichas.json, pelos mesmos caminhos da tela, e confere que
  nenhuma ficha tem falta. Com --write grava examples/motor_dc_assistido.mproj. }

{$mode objfpc}{$H+}{$codepage utf8}

uses {$IFDEF UNIX}cwstring,{$ENDIF}
  Classes, SysUtils, fpjson, jsonparser, aisurvey, aitasksheet, aitaskgraph, aifeasibilitylog, multiproject_types, multiproject_document,
  multiproject_json, multiproject_kinds, multiproject_analyst, multiproject_projectdoc, multiproject_approval, multiproject_phase, multiproject_sheet;

var
  Passed, Failed: Integer;
  P: TPJProject;
  Err, Dir: string;

procedure Check(Cond: Boolean; const What: string);
begin
  if Cond then Inc(Passed) else begin Inc(Failed); Writeln('FALHOU: ', What); end;
end;

function Load(const F: string): TJSONObject;
var S: TStringStream;
begin
  S := TStringStream.Create('');
  try S.LoadFromFile(F); Result := TJSONObject(GetJSON(S.DataString)); finally S.Free; end;
end;

procedure Build;
var J, X: TJSONObject; A: TJSONArray; I, K: Integer; T: TPJTask; Op: TAIFeasibilityOpinion; S: string; Kind: TPJTaskKind; Pr: TPJProcess;
begin
  J := Load(Dir + 'motor_dc_fichas.json');
  try
    P.Mode := pmAssisted; P.Name := J.Get('name', ''); P.Author := J.Get('author', ''); P.ObjectiveShort := J.Get('short', ''); P.ObjectiveLong := J.Get('long', '');
    for I := 0 to P.Survey.Count - 1 do
    begin
      S := J.Objects['answers'].Get(P.Survey[I].Id, '');
      Check((S <> '') and P.Survey.SetItem(P.Survey[I].Id, assAnswered, S, '', S, -1, Now, Err), P.Survey[I].Id);
    end;
    A := J.Arrays['requirements'];
    for I := 0 to A.Count - 1 do P.Survey.AddRequirement(A.Objects[I].Get('text', ''), A.Objects[I].Get('check', ''), A.Objects[I].Get('item', 'sizes'), Now);
    Check(PJConfirmUnderstanding(P, Err), Err);
    Op := Default(TAIFeasibilityOpinion); Op.Verdict := afvViable; Op.Reasons := 'Motores deste tipo e tamanho são comuns em kits de aula.'; Op.AssessedBy := 'Exemplo'; Op.AcceptedBy := P.Author;
    P.AddFeasibility(Op, Err); Check(P.FeasibilityLock = '', P.FeasibilityLock);
    Err := PJWriteDoc(P); Check(Err = '', Err); Check(PJConfirmDoc(P, P.Author, Err), Err); Check(PJWaiveApproval(P, Err) and (P.DecisionLock = ''), P.DecisionLock);
    A := J.Arrays['tasks'];
    for I := 0 to A.Count - 1 do
    begin
      X := A.Objects[I]; Check(TryKindFromName(X.Get('kind', ''), Kind) and TryProcessFromName(X.Get('process', ''), Pr), 'tipo de ' + X.Get('name', ''));
      T := P.AddTask('', Kind, X.Get('name', ''), X.Get('short', '')); T.Process := Pr;
      Check(P.SetDurationText(T.Id, X.Get('duration', ''), Err), Err);
      for K := 0 to X.Arrays['after'].Count - 1 do Check(P.AddLink(Format('T-%.4d', [X.Arrays['after'].Integers[K]]), T.Id, atlFS, AINoLag, True, Err), Err);
    end;
    for I := 0 to A.Count - 1 do Check(PJSetSheet(P, P[I], AISheetPartsFromJSON(A.Objects[I].Objects['parts']), 'Exemplo', Err), P[I].Id + ': ' + Err);
  finally J.Free; end;
end;

procedure Verify(const AWhat: string);
var I: Integer; X: TAISheetIssue;
begin
  Check(P.Count = 14, AWhat + ': 14 tarefas');
  for I := 0 to P.Count - 1 do
  begin
    for X in PJSheetIssues(P, P[I]) do Check(False, AWhat + ', ' + P[I].Id + ' ' + PJPartTitle(X.Part) + ': ' + PJSheetIssueText(X) + ' [' + X.Sentence + ']');
    Check(PJSheetState(P, P[I]) = shUnread, AWhat + ': ' + P[I].Id + ' completa, esperando a leitura de uma pessoa');
  end;
  Check(PJLooseRequirements(P) = nil, AWhat + ': todo requisito tem tarefa');
  Check(PJPhase(P) = phTasks, AWhat + ': na fase das tarefas, com fichas por liberar');
end;

begin
  Dir := ExpandFileName(ExtractFilePath(ParamStr(0)) + '../examples/');
  if not FileExists(Dir + 'motor_dc_fichas.json') then Dir := ExpandFileName('../examples/');
  if not FileExists(Dir + 'motor_dc_fichas.json') then Dir := ExpandFileName('multiproject/examples/');
  P := TPJProject.Create;
  Build; Verify('montado');
  if ParamStr(1) = '--write' then SaveProjectFile(P, Dir + 'motor_dc_assistido.mproj');
  P.Free; P := TPJProject.Create;
  LoadProjectFile(P, Dir + 'motor_dc_assistido.mproj'); Verify('gravado');
  P.Free;
  if Failed = 0 then Writeln('PASS: ', Passed, ' checks (14 fichas completas do motor DC)')
  else begin Writeln('FAIL: ', Failed, ' de ', Passed + Failed); Halt(1); end;
end.
