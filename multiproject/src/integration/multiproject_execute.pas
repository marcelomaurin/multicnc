unit multiproject_execute;

{ As duas ultimas etapas do assistente: executar, uma tarefa por vez, e finalizar
  o projeto. Quem confere e a pessoa: concluir registra os criterios da tarefa como
  conferidos por ela, com nome e data. Sem tela. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, multiproject_types, multiproject_document, multiproject_lang;

{ a proxima tarefa que da para fazer; nil: nenhuma }
function PJNextTask(P: TPJProject): TPJTask;
{ posicao dela entre as tarefas de trabalho, para "tarefa 2 de 5" }
procedure PJTaskPlace(P: TPJProject; T: TPJTask; out ANumber, ATotal: Integer);
{ falta o arquivo da tarefa (a peca desenhada, por exemplo)? }
function PJNeedsFile(T: TPJTask): Boolean;
{ a pessoa conferiu: criterios aprovados e tarefa concluida, num desfazer so }
function PJConcludeTask(P: TPJProject; const ATaskId, AWho: string; out Err: string): Boolean;
{ o que ninguem conferiu na peca pronta, porque a tarefa fechou sozinha: "T-0001: ...", um por linha }
function PJUncheckedText(P: TPJProject): string;
{ criterios do objetivo, um por linha }
function PJCriteriaText(const A: TPJCriteria): string;
function PJFinishProject(P: TPJProject; const AWho: string; out Err: string): Boolean;
procedure PJReopenProject(P: TPJProject);

implementation

uses fpjson, aitaskgraph, multiproject_kinds, multiproject_phase, multiproject_sheet, multiproject_states;

function Ready(P: TPJProject; T: TPJTask): Boolean;
var I: Integer; Pred: TPJTask;
begin
  Result := (T.Kind <> tkSummary) and not P.HasChildren(P.IndexOfId(T.Id)) and not (T.State in [tsDone, tsCancelled, tsSuggested]);
  { ficha escrita e ainda nao liberada nao se executa }
  if Result and (T.Sheet.WrittenAt > 0) and (T.State in [tsPlanned]) then Result := PJSheetState(P, T) = shReleased;
  if not Result then Exit;
  for I := 0 to P.LinkCount - 1 do
    if SameText(P.Links[I].ToId, T.Id) and (P.Links[I].LinkType = atlFS) then
    begin
      Pred := P.FindTask(P.Links[I].FromId);
      if (Pred <> nil) and not (Pred.State in [tsDone, tsCancelled]) then Exit(False);
    end;
end;

function PJNextTask(P: TPJProject): TPJTask;
var Id: string; I: Integer;
begin
  Result := nil;
  if P.DecisionLock <> '' then Exit;
  { peca e fabricacao antes de conferir e montar }
  for Id in PJSheetOrder(P) do
    if Ready(P, P.FindTask(Id)) and (PJKindInfo(P.FindTask(Id).Kind).Fabrication or (P.FindTask(Id).Kind in [tkPart, tkElectronics, tkPurchase, tkLathe])) then Exit(P.FindTask(Id));
  for Id in PJSheetOrder(P) do if Ready(P, P.FindTask(Id)) then Exit(P.FindTask(Id));
  for I := 0 to P.Count - 1 do if Ready(P, P[I]) then Exit(P[I]);
end;

procedure PJTaskPlace(P: TPJProject; T: TPJTask; out ANumber, ATotal: Integer);
var I: Integer;
begin
  ANumber := 1; ATotal := 0;
  for I := 0 to P.Count - 1 do
  begin
    if (P[I].Kind = tkSummary) or (P[I].State in [tsCancelled, tsSuggested]) then Continue;
    Inc(ATotal);
    if (P[I].State = tsDone) and (P[I] <> T) then Inc(ANumber);
  end;
end;

function PJNeedsFile(T: TPJTask): Boolean;
begin
  Result := PJKindInfo(T.Kind).RequiresArtifact and ((T.Artifact.Hash = '') or not ((T.Artifact.Status = 'valid') or (T.Artifact.Status = 'ready')));
end;

function Checked(const AWho: string): string;
begin
  Result := Format(PJT('Conferido por %s em %s.'), [AWho, FormatDateTime('dd"/"mm"/"yyyy', Now)]);
end;

function PJConcludeTask(P: TPJProject; const ATaskId, AWho: string; out Err: string): Boolean;
var T: TPJTask; I: Integer; Old: TPJCriteria;
begin
  Result := False; Err := '';
  T := P.FindTask(ATaskId);
  if T = nil then begin Err := ATaskId; Exit; end;
  Old := Copy(T.FuncSpec, 0, Length(T.FuncSpec));
  P.BeginChange('Concluir tarefa');
  try
    for I := 0 to High(T.FuncSpec) do
      { reprovado ou dispensado foi decisao de alguem: nao se troca aqui }
      if T.FuncSpec[I].State = csPending then
      begin
        T.FuncSpec[I].State := csPassed;
        if Trim(T.FuncSpec[I].Evidence) = '' then T.FuncSpec[I].Evidence := Checked(AWho);
      end;
    Result := SetTaskState(P, T.Id, tsDone, Err);
    if Result then P.FinishedAt := 0 else T.FuncSpec := Old;
  finally
    P.EndChange;
  end;
end;

function PJCriteriaText(const A: TPJCriteria): string;
var I: Integer;
begin
  Result := '';
  for I := 0 to High(A) do
  begin
    if I > 0 then Result := Result + LineEnding;
    Result := Result + '• ' + A[I].Text;
  end;
end;

function PJUncheckedText(P: TPJProject): string;
var I, K: Integer; O: TJSONData;
begin
  Result := '';
  for I := 0 to P.Count - 1 do
  begin
    if P[I].Raw = nil then Continue;
    O := P[I].Raw.Find('agent_result');
    if not (O is TJSONObject) or not TJSONObject(O).Get('auto', False) then Continue;
    for K := 0 to High(P[I].FuncSpec) do
      if P[I].FuncSpec[K].State = csWaived then
      begin
        if Result <> '' then Result := Result + LineEnding;
        Result := Result + '• ' + P[I].Id + ': ' + P[I].FuncSpec[K].Text;
      end;
  end;
end;

function PJFinishProject(P: TPJProject; const AWho: string; out Err: string): Boolean;
var I: Integer;
begin
  Err := ''; Result := PJPhase(P) = phReady;
  if not Result then begin Err := PJPhaseInfo(P, phReady).Hint; Exit; end;
  P.BeginChange('Finalizar o projeto');
  try
    for I := 0 to High(P.ObjectiveSuccess) do
      if P.ObjectiveSuccess[I].State = csPending then
      begin
        P.ObjectiveSuccess[I].State := csPassed;
        if Trim(P.ObjectiveSuccess[I].Evidence) = '' then P.ObjectiveSuccess[I].Evidence := Checked(AWho);
      end;
    P.FinishedAt := Now; P.FinishedBy := AWho;
  finally
    P.EndChange;
  end;
end;

procedure PJReopenProject(P: TPJProject);
begin
  P.BeginChange('Reabrir o projeto');
  try
    P.FinishedAt := 0; P.FinishedBy := '';
  finally
    P.EndChange;
  end;
end;

end.
