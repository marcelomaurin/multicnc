unit multiproject_review;

{ Revisao em cascata do modo assistido
  (multiproject/docs/PENDENCIAS_REVISAO_INTEGRAL_CASCATA.md, secao 4).

  Comeca quando a ultima duvida aberta e respondida (TPJProject.ResolveDecision)
  e passa por todas as tarefas e resumos, inclusive concluidas, na ordem das
  dependencias; empate pela ordem da tela. Sugeridas e canceladas ficam fora.
  Tarefa criada durante a revisao tambem precisa ser conferida.

  Impacto:
  - nenhum: so registra o que foi conferido;
  - ajuste: tarefa pronta para revisao ou concluida fica desatualizada;
  - invalida: a tarefa e tudo o que depende dela e ja comecou ficam
    desatualizadas, e os criterios de aceite voltam a pendentes.

  O registro generico e o TAIReviewLog da biblioteca CHATGPT. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, aitaskgraph, aidecisionlog, aireviewcycle,
  multiproject_types, multiproject_document, multiproject_graph, multiproject_lang;

{ tarefas que faltam conferir, em ordem }
function PJReviewPending(P: TPJProject): TPJStrings;
{ confere a proxima da ordem; outra tarefa e recusada }
function PJReviewCheck(P: TPJProject; const ATaskId: string; AImpact: TAIReviewImpact;
  const ANote: string; out Err: string): Boolean;
{ so com tudo conferido; libera o projeto }
function PJReviewApprove(P: TPJProject; const AApprovedBy: string; out Err: string): Boolean;
function PJReviewText(P: TPJProject): string;
{ grava num arquivo novo o projeto como era antes da revisao AIndex }
function PJSaveReviewSnapshot(P: TPJProject; AIndex: Integer; const AFileName: string; out Err: string): Boolean;
function ReviewImpactCaption(I: TAIReviewImpact): string;

implementation

uses aitextpack, multiproject_json;

function ReviewImpactCaption(I: TAIReviewImpact): string;
const CAPTIONS: array[TAIReviewImpact] of string =
  ('Sem impacto', 'Precisa de ajuste', 'O resultado não vale mais');
begin
  Result := PJT(CAPTIONS[I]);
end;

function PJSaveReviewSnapshot(P: TPJProject; AIndex: Integer; const AFileName: string; out Err: string): Boolean;
var Q: TPJProject; Text: string;
begin
  Result := False;
  if (AIndex < 0) or (AIndex >= P.Reviews.Count) then begin Err := PJT('revisão inexistente'); Exit; end;
  if P.Reviews[AIndex].Snapshot = '' then
  begin
    Err := Format(PJT('%s não tem cópia da versão anterior'), [P.Reviews[AIndex].Id]);
    Exit;
  end;
  { a versao guardada nunca passa por cima de um arquivo }
  if FileExists(AFileName) then begin Err := PJT('o arquivo já existe; escolha outro nome'); Exit; end;
  if not AITryUnpackText(P.Reviews[AIndex].Snapshot, Text, Err) then Exit;
  Q := TPJProject.Create;
  try
    try
      ProjectFromJSONText(Q, Text);
      SaveProjectFile(Q, AFileName);
      Result := True;
    except
      on E: Exception do Err := E.Message;
    end;
  finally
    Q.Free;
  end;
end;

function PJReviewPending(P: TPJProject): TPJStrings;
var G: TAITaskGraph; Err: string; N: Integer; T: TPJTask;
begin
  Result := nil;
  if P.Reviews.ActiveIndex < 0 then Exit;
  G := BuildTaskGraph(P, Err);
  if G = nil then raise EPJError.Create(Format(PJT('revisão: %s'), [Err]));
  try
    for N in G.TopologicalOrder do
    begin
      T := P[N];   { o no tem o mesmo indice da tarefa }
      if (T.State in [tsSuggested, tsCancelled]) or P.Reviews.Checked(T.Id) then Continue;
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := T.Id;
    end;
  finally
    G.Free;
  end;
end;

procedure Outdate(T: TPJTask; AResetCriteria: Boolean);
var I: Integer;
begin
  T.State := tsOutdated;
  if not AResetCriteria then Exit;
  for I := 0 to High(T.FuncSpec) do
  begin
    T.FuncSpec[I].State := csPending;
    T.FuncSpec[I].Evidence := '';
  end;
end;

procedure ApplyImpact(P: TPJProject; const ATaskId: string; AImpact: TAIReviewImpact);
var G: TAITaskGraph; Err: string; I, N, K: Integer;
begin
  if AImpact = ariNone then Exit;
  G := nil;
  try
    if AImpact = ariInvalid then
    begin
      G := BuildTaskGraph(P, Err);
      if G = nil then raise EPJError.Create(Format(PJT('revisão: %s'), [Err]));
    end;
    { resumo nao tem estado proprio: o efeito vale para as folhas dele }
    for I in LeafIndexes(P, P.IndexOfId(ATaskId)) do
    begin
      if P[I].State in [tsSuggested, tsCancelled] then Continue;
      if AImpact = ariAdjust then
      begin
        if P[I].State in [tsReview, tsDone] then Outdate(P[I], False);
        Continue;
      end;
      if P[I].State in [tsInProgress, tsReview, tsDone] then Outdate(P[I], True);
      for N in G.AllSuccessors(I) do
      begin
        K := N;
        if P[K].State in [tsInProgress, tsReview, tsDone] then Outdate(P[K], True);
      end;
    end;
  finally
    G.Free;
  end;
end;

function PJReviewCheck(P: TPJProject; const ATaskId: string; AImpact: TAIReviewImpact;
  const ANote: string; out Err: string): Boolean;
var L: TPJStrings;
begin
  Result := False;
  Err := '';
  if P.Reviews.ActiveIndex < 0 then begin Err := PJT('não há revisão em andamento'); Exit; end;
  if P.Decisions.OpenCount > 0 then
  begin
    Err := Format(PJT('resolva antes a dúvida aberta (%s)'), [P.Decisions.OpenIds]);
    Exit;
  end;
  L := PJReviewPending(P);
  if Length(L) = 0 then begin Err := PJT('todas as tarefas já foram conferidas; falta aprovar'); Exit; end;
  if not SameText(L[0], ATaskId) then
  begin
    Err := Format(PJT('confira na ordem: a próxima é %s'), [L[0]]);
    Exit;
  end;
  P.BeginChange('Conferir na revisão');
  try
    Result := P.Reviews.Check(L[0], AImpact, ANote, Now, Err);
    if Result then ApplyImpact(P, L[0], AImpact);
  finally
    P.EndChange;
  end;
end;

function PJReviewApprove(P: TPJProject; const AApprovedBy: string; out Err: string): Boolean;
var L: TPJStrings;
begin
  Result := False;
  Err := '';
  if P.Decisions.OpenCount > 0 then
  begin
    Err := Format(PJT('resolva antes a dúvida aberta (%s)'), [P.Decisions.OpenIds]);
    Exit;
  end;
  L := PJReviewPending(P);
  if Length(L) > 0 then
  begin
    Err := Format(PJT('faltam %d tarefas para conferir; a próxima é %s'), [Length(L), L[0]]);
    Exit;
  end;
  P.BeginChange('Aprovar revisão');
  try
    Result := P.Reviews.Approve(AApprovedBy, Now, Err);
  finally
    P.EndChange;
  end;
end;

function PJReviewText(P: TPJProject): string;
const STATES: array[TAIReviewState] of string = ('em andamento', 'aprovada', 'substituída');
var L: TStringList; I, J, D: Integer; C: TAIReviewCycle; T: TPJTask; S: string;
begin
  L := TStringList.Create;
  try
    { a mais recente primeiro }
    for I := P.Reviews.Count - 1 downto 0 do
    begin
      C := P.Reviews[I];
      if L.Count > 0 then L.Add('');
      S := Format(PJT('%s %s: revisão %s para %s'), [C.Id, PJT(STATES[C.State]), C.FromRevision, C.ToRevision]);
      if C.State = arsApproved then S := S + Format(PJT(', por %s'), [C.ApprovedBy]);
      L.Add(S);
      D := P.Decisions.IndexOf(C.Reason);
      if D >= 0 then
        L.Add(Format(PJT('Motivo: %s %s Resposta: %s'), [C.Reason, P.Decisions[D].Question, P.Decisions[D].Answer]));
      for J := 0 to High(C.Items) do
      begin
        S := C.Items[J].Ref;
        T := P.FindTask(S);
        if T <> nil then S := S + ' ' + T.Name;
        L.Add('- ' + S + ': ' + ReviewImpactCaption(C.Items[J].Impact) + '. ' + C.Items[J].Note);
      end;
    end;
    Result := TrimRight(L.Text);
  finally
    L.Free;
  end;
end;

end.
