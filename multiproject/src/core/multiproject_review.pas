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
  - refazer: a tarefa e tudo o que depende dela e ja comecou ficam
    desatualizadas, os criterios de aceite voltam a pendentes e o arquivo que
    existia deixa de valer (continua guardado).

  Repactuar (MA10): cada item traz as mudancas, campo a campo. Enquanto a revisao
  esta aberta o projeto nao muda: PJReviewDraft monta uma copia com o que ja foi
  decidido, e prazo e custo saem dela. PJReviewApprove faz no projeto exatamente
  o mesmo, num passo de desfazer. Por isso o termino mostrado antes e o do
  cronograma depois.

  O que ja aconteceu nao muda de data: tarefa pronta fica com as datas que tinha,
  e o retrabalho e tempo novo, contado depois delas e nunca antes da revisao.

  Campos de uma mudanca: spec e output (Name diz qual), criterion (Name = ID, ou
  vazio para um novo), duration, cost (custo fixo), resources, predecessors,
  summary, cancel, new_task (Name = nome, valor novo em JSON) e payer (quem paga
  refazer o que ja estava pronto e pago: project ou other).

  O registro generico e o TAIReviewLog da biblioteca CHATGPT. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, fpjson, jsonparser, aijsonutils, aitaskgraph, aidecisionlog, aireviewcycle, aitasksheet, aiprojectduration, aicostmodel,
  multiproject_types, multiproject_document, multiproject_graph, multiproject_schedule, multiproject_lang;

type
  { antes e depois do projeto, com o que ja foi decidido }
  TPJReviewSum = record
    Valid: Boolean;
    Error: string;
    FinishBefore, FinishAfter: TDateTime;
    CostBefore, CostAfter: Double;
    Redo, Adjust, Checked, Total: Integer;
    AlsoOutdated: TPJStrings;       // prontas que voltam a conferir por dependerem do que sera refeito
  end;

{ tarefas que faltam conferir, em ordem }
function PJReviewPending(P: TPJProject): TPJStrings;
{ confere a proxima da ordem; outra tarefa e recusada }
function PJReviewCheck(P: TPJProject; const ATaskId: string; AImpact: TAIReviewImpact;
  const ANote: string; out Err: string): Boolean;
{ confere a proxima com a decisao e as mudancas dela. Uma mudanca que nao da para
  aplicar e recusada aqui, com o motivo. Recusar guarda o que foi proposto e o
  motivo, e nada muda na tarefa }
function PJReviewDecide(P: TPJProject; const AItem: TAIReviewItem; out Err: string): Boolean;
{ volta a ultima decidida: a proposta dela aparece de novo. '' = nenhuma }
function PJReviewBack(P: TPJProject): string;
{ copia do projeto com o que ja foi decidido, mais AExtra. nil = nao deu, com o motivo }
function PJReviewDraft(P: TPJProject; out Err: string; const AExtra: TAIReviewItems = nil): TPJProject;
function PJReviewSum(P, ADraft: TPJProject): TPJReviewSum;
{ propostas consecutivas, a partir da proxima, que nao mudam nada }
function PJReviewSame(P: TPJProject): TPJStrings;
{ refazer algo que ja estava pronto e custou: quem paga e decisao da pessoa }
function PJReviewNeedsPayer(P: TPJProject; const AItem: TAIReviewItem): Boolean;
{ o que vale hoje para um campo, na forma em que a mudanca o escreve }
function PJReviewValue(P: TPJProject; T: TPJTask; const AField, AName: string; out AUnit: string): string;
{ o mesmo valor escrito de outro jeito: 12,4 = 12.4; 1d = 8h }
function PJSameValue(P: TPJProject; const AField, A, B: string): Boolean;
{ para a pessoa: o nome do campo, e o valor com unidade }
function PJChangeCaption(const C: TAIReviewChange): string;
function PJChangeValue(P: TPJProject; const C: TAIReviewChange; ANew: Boolean): string;
{ a revisao aprovada em que esta tarefa mudou por ultimo; False = nunca }
function PJReviewLast(P: TPJProject; const ATaskId: string; out AItem: TAIReviewItem): Boolean;
{ so com tudo conferido; libera o projeto }
function PJReviewApprove(P: TPJProject; const AApprovedBy: string; out Err: string): Boolean;
{ "Continuar como esta": a resposta fica guardada, nenhuma atividade muda, e a
  revisao fecha. A mudanca que ja tinha sido decidida nela continua valendo }
function PJReviewKeep(P: TPJProject; const AWho: string; out Err: string): Boolean;
function PJReviewText(P: TPJProject): string;
{ grava num arquivo novo o projeto como era antes da revisao AIndex }
function PJSaveReviewSnapshot(P: TPJProject; AIndex: Integer; const AFileName: string; out Err: string): Boolean;
function ReviewImpactCaption(I: TAIReviewImpact): string;

implementation

uses aitextpack, multiproject_json;

const
  PJ_MINUTE = 1 / 1440;

function ReviewImpactCaption(I: TAIReviewImpact): string;
const CAPTIONS: array[TAIReviewImpact] of string =
  ('Não muda', 'Ajuste', 'Refazer');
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

procedure Put(var L: TPJStrings; const S: string);
begin
  SetLength(L, Length(L) + 1); L[High(L)] := S;
end;

{ ---------------- aplicar ---------------- }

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

procedure ApplyImpact(P: TPJProject; const ATaskId: string; AImpact: TAIReviewImpact; const AFrom: string);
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
      if P[I].Artifact.Hash <> '' then
      begin
        P[I].Artifact.RevokedHash := P[I].Artifact.Hash; P[I].Artifact.RevokedIn := AFrom;
        P[I].Artifact.Status := 'revoked';
        P[I].Artifact.CheckMessage := Format(PJT('este arquivo é da revisão %s e não vale mais; faça de novo'), [AFrom]);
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

function TryNumber(const S: string; out V: Double): Boolean;
var FS: TFormatSettings;
begin
  FS := DefaultFormatSettings; FS.DecimalSeparator := '.'; FS.ThousandSeparator := #0;
  Result := TryStrToFloat(StringReplace(Trim(S), ',', '.', []), V, FS);
end;

{ valor de custo: "18", "18,50" ou "R$ 1.250,00" }
function TryMoney(const S: string; out V: Double): Boolean;
begin
  Result := (TryNumber(S, V) or AITryParseMoney(S, V)) and (V >= 0);
end;

function NumberText(V: Double): string;
var FS: TFormatSettings;
begin
  FS := DefaultFormatSettings; FS.DecimalSeparator := '.';
  Result := FormatFloat('0.##', V, FS);
end;

function TechIndex(T: TPJTask; const AName: string): Integer;
begin
  Result := High(T.TechItems);
  while (Result >= 0) and not SameText(T.TechItems[Result].Key, Trim(AName)) do Dec(Result);
end;

function OutputIndex(T: TPJTask; const AName: string): Integer;
begin
  Result := High(T.Sheet.Parts[aspOutputs].Items);
  while (Result >= 0) and not SameText(T.Sheet.Parts[aspOutputs].Items[Result].Name, Trim(AName)) do Dec(Result);
end;

function CriterionIndex(T: TPJTask; const AName: string): Integer;
begin
  Result := High(T.FuncSpec);
  while (Result >= 0) and not SameText(T.FuncSpec[Result].Id, Trim(AName)) do Dec(Result);
end;

type
  TNewTask = record
    Kind: TPJTaskKind;
    Summary, Duration: string;
    After, Before: TPJStrings;
  end;

function ReadNewTask(const AText: string): TNewTask;
var J: TJSONData; O: TJSONObject;

  function List(const AKey: string): TPJStrings;
  var A: TJSONArray; I: Integer;
  begin
    Result := nil; A := AIJSONArr(O, AKey);
    if A <> nil then for I := 0 to A.Count - 1 do Put(Result, A.Items[I].AsString);
  end;

begin
  Result := Default(TNewTask); J := nil;
  try
    try J := GetJSON(AText, True); except J := nil; end;
    if not (J is TJSONObject) then raise EPJError.Create(PJT('atividade nova sem os dados dela'));
    O := TJSONObject(J);
    if not TryKindFromName(AIJSONStr(O, 'kind'), Result.Kind) or (Result.Kind = tkSummary) then
      raise EPJError.Create(PJT('atividade nova com tipo desconhecido'));
    Result.Summary := AIJSONStr(O, 'summary'); Result.Duration := AIJSONStr(O, 'duration');
    Result.After := List('after'); Result.Before := List('before');
  finally J.Free; end;
end;

procedure ApplyChange(P: TPJProject; const ATaskId: string; const C: TAIReviewChange);
var T, N: TPJTask; I: Integer; D: TAIDuration; V: Double; Err, S, Id: string; It: TAISheetItem; W: TNewTask; Pre, Suc: TPJStrings;

  procedure Need(AOk: Boolean);
  begin
    if not AOk then raise EPJError.Create(ATaskId + ', ' + PJChangeCaption(C) + ': ' + PJTMsg(Err));
  end;

begin
  T := P.FindTask(ATaskId); Err := '';
  if T = nil then raise EPJError.Create(Format(PJT('tarefa inexistente: %s'), [ATaskId]));
  case C.Field of
    'spec':
      begin
        Err := PJT('falta o nome'); Need(Trim(C.Name) <> '');
        I := TechIndex(T, C.Name);
        if Trim(C.NewValue) = '' then
        begin
          if I < 0 then Exit;
          for I := I to High(T.TechItems) - 1 do T.TechItems[I] := T.TechItems[I + 1];
          SetLength(T.TechItems, Length(T.TechItems) - 1);
        end
        else if I < 0 then T.AddTechItem(Trim(C.Name), Trim(C.NewValue), Trim(C.UnitName))
        else begin T.TechItems[I].Value := Trim(C.NewValue); if Trim(C.UnitName) <> '' then T.TechItems[I].UnitName := Trim(C.UnitName); end;
      end;
    'output':
      begin
        Err := PJT('falta o nome'); Need(Trim(C.Name) <> '');
        { sem ficha ainda, a entrega combinada vai no pedido da ficha }
        if T.Sheet.WrittenAt = 0 then Exit;
        I := OutputIndex(T, C.Name);
        if I < 0 then begin It := Default(TAISheetItem); It.Name := Trim(C.Name); It.Text := C.NewValue; AISheetAdd(T.Sheet.Parts[aspOutputs], It); end
        else T.Sheet.Parts[aspOutputs].Items[I].Text := C.NewValue;
      end;
    'criterion':
      begin
        Err := PJT('falta o texto'); Need(Trim(C.NewValue) <> '');
        I := CriterionIndex(T, C.Name);
        if (I < 0) and (Trim(C.Name) <> '') then begin Err := PJT('critério inexistente'); Need(False); end;
        if I < 0 then
        begin
          I := Length(T.FuncSpec);
          repeat Inc(I); S := 'CA-' + Format('%.2d', [I]); until CriterionIndex(T, S) < 0;
          T.AddCriterion(S, Trim(C.NewValue));
        end
        else begin T.FuncSpec[I].Text := Trim(C.NewValue); T.FuncSpec[I].State := csPending; T.FuncSpec[I].Evidence := ''; end;
      end;
    'duration':
      begin
        Need(P.ParseDur(C.NewValue, D, Err));
        if (T.Kind = tkMilestone) and (D.Minutes <> 0) then begin Err := PJT('marco tem duração zero'); Need(False); end;
        if P.HasChildren(P.IndexOfId(T.Id)) then begin Err := PJT('o prazo do resumo vem das subtarefas'); Need(False); end;
        T.Duration := D;
      end;
    'cost':
      begin
        Err := PJT('valor inválido'); Need(TryMoney(C.NewValue, V));
        T.FixedCost := V;
      end;
    'resources': Need(P.SetResourcesText(T.Id, C.NewValue, Err));
    'predecessors': Need(P.SetPredecessorsText(T.Id, C.NewValue, Err));
    'summary': begin Err := PJT('falta o texto'); Need(Trim(C.NewValue) <> ''); T.ShortDesc := Trim(C.NewValue); end;
    'payer': begin Err := PJT('valor inválido'); Need((C.NewValue = 'project') or (C.NewValue = 'other')); end;
    'cancel':
      begin
        if P.HasChildren(P.IndexOfId(T.Id)) then begin Err := PJT('retire as subtarefas, uma por uma'); Need(False); end;
        if T.State in [tsReview, tsDone] then begin Err := PJT('esta já foi feita; marque para refazer, ou deixe como está'); Need(False); end;
        { quem esperava por ela passa a esperar pelo que vinha antes dela }
        Pre := nil; Suc := nil;
        for I := 0 to P.LinkCount - 1 do
          if P.Links[I].ToId = T.Id then Put(Pre, P.Links[I].FromId) else if P.Links[I].FromId = T.Id then Put(Suc, P.Links[I].ToId);
        for Id in Pre do P.RemoveLink(Id, T.Id);
        for Id in Suc do
        begin
          P.RemoveLink(T.Id, Id);
          for S in Pre do if P.IndexOfLink(S, Id) < 0 then Need(P.AddLink(S, Id, atlFS, AINoLag, False, Err));
        end;
        T.State := tsCancelled; T.Duration := AIMakeDuration(0, aduDay);
      end;
    'new_task':
      begin
        Err := PJT('falta o nome'); Need(Trim(C.Name) <> '');
        W := ReadNewTask(C.NewValue);
        Need(P.ParseDur(W.Duration, D, Err));
        I := P.SubtreeEnd(P.IndexOfId(T.Id)) + 1;
        N := P.InsertTask(I, W.Kind, Trim(C.Name), W.Summary);
        N.Level := T.Level; N.State := tsPlanned;
        if W.Kind <> tkMilestone then N.Duration := D;
        N.Origin.By := 'review'; Id := N.Id;
        for S in W.After do Need(P.AddLink(S, Id, atlFS, AINoLag, False, Err));
        for S in W.Before do Need(P.AddLink(Id, S, atlFS, AINoLag, False, Err));
      end;
    else begin Err := PJT('campo desconhecido'); Need(False); end;
  end;
end;

{ a mesma conta para o rascunho e para o projeto }
procedure ApplyReview(P: TPJProject; const C: TAIReviewCycle; const AItems: TAIReviewItems);
type TOld = record Id: string; Start, Finish: TDateTime; Minutes: Int64; end;
var S: TPJSchedule; Old: array of TOld; I, K, N: Integer; T: TPJTask; D: TAIDuration; Other, Ok: Boolean; X: TOld; Base, Finish: TDateTime; Why: string;

  procedure Pin(ATask: TPJTask; AStart, AFinish: TDateTime);
  begin
    ATask.Mode := smManual; ATask.ManualStart := AStart; ATask.ManualFinish := AFinish; ATask.LevelStart := 0;
  end;

begin
  Old := nil;
  S := TPJSchedule.Create(P);
  try
    if S.Compute then
      for I := 0 to P.Count - 1 do
        if (P[I].State in [tsReview, tsDone]) and not P.HasChildren(I) then
        begin
          X.Id := P[I].Id; X.Start := S[I].Start; X.Finish := S[I].Finish; X.Minutes := P[I].Duration.Minutes;
          SetLength(Old, Length(Old) + 1); Old[High(Old)] := X;
        end;
    for I := 0 to High(AItems) do
    begin
      if AItems[I].Decision = ardRefused then Continue;
      T := P.FindTask(AItems[I].Ref);
      if T = nil then raise EPJError.Create(Format(PJT('tarefa inexistente: %s'), [AItems[I].Ref]));
      Other := False;
      for K := 0 to High(AItems[I].Changes) do Other := Other or ((AItems[I].Changes[K].Field = 'payer') and (AItems[I].Changes[K].NewValue = 'other'));
      for K := 0 to High(AItems[I].Changes) do
        if not (Other and (AItems[I].Changes[K].Field = 'cost')) then ApplyChange(P, T.Id, AItems[I].Changes[K]);
      { depois das mudancas: retirar olha se a tarefa ja estava pronta }
      ApplyImpact(P, AItems[I].Ref, AItems[I].Impact, C.FromRevision);
      { trocar recurso pode esticar a tarefa por conta do trabalho: vale o prazo combinado }
      for K := 0 to High(AItems[I].Changes) do
        if (AItems[I].Changes[K].Field = 'duration') and P.ParseDur(AItems[I].Changes[K].NewValue, D, Why) then P.FindTask(AItems[I].Ref).Duration := D;
    end;
    Ok := S.Compute;
    if Ok then
      for X in Old do
      begin
        I := P.IndexOfId(X.Id); if I < 0 then Continue;
        T := P[I]; N := T.Duration.Minutes - X.Minutes;
        if N <= 0 then
        begin
          if (Abs(S[I].Start - X.Start) > PJ_MINUTE) or (Abs(S[I].Finish - X.Finish) > PJ_MINUTE) then Pin(T, X.Start, X.Finish);
          Continue;
        end;
        Base := Max(X.Finish, C.StartedAt);
        if (Base <= X.Finish) and (T.Mode = smAuto) and (Abs(S[I].Start - X.Start) <= PJ_MINUTE) then Continue;
        Finish := PJTaskCalendar(P, I).AddWorkingMinutes(Base, N);
        Pin(T, X.Start, Finish);
      end;
  finally
    S.Free;
  end;
end;

{ ---------------- rascunho e contas ---------------- }

function PJReviewDraft(P: TPJProject; out Err: string; const AExtra: TAIReviewItems): TPJProject;
var L: TAIReviewItems; I, N: Integer; O: TJSONObject; C: TAIReviewCycle;
begin
  Result := nil; Err := '';
  if P.Reviews.ActiveIndex < 0 then begin Err := PJT('não há revisão em andamento'); Exit; end;
  C := P.Reviews[P.Reviews.ActiveIndex];
  L := Copy(C.Items); N := Length(L); SetLength(L, N + Length(AExtra));
  for I := 0 to High(AExtra) do L[N + I] := AExtra[I];
  Result := TPJProject.Create;
  try
    O := ProjectToJSON(P);
    try
      { as copias das versoes anteriores nao entram na conta }
      if O.IndexOfName('reviews') >= 0 then O.Delete('reviews');
      ProjectFromJSON(Result, O);
    finally O.Free; end;
    Result.BeginChange('Rascunho da revisão');
    try ApplyReview(Result, C, L); finally Result.EndChange; end;
  except
    on E: Exception do begin Err := E.Message; FreeAndNil(Result); end;
  end;
end;

function PJReviewSum(P, ADraft: TPJProject): TPJReviewSum;
var S: TPJSchedule; C: TAIReviewCycle; I, K: Integer; Named: Boolean;
begin
  Result := Default(TPJReviewSum);
  if (P.Reviews.ActiveIndex < 0) or (ADraft = nil) then Exit;
  S := TPJSchedule.Create(P);
  try Result.Valid := S.Compute; if Result.Valid then Result.FinishBefore := S.ProjectFinish else Result.Error := S.Error; finally S.Free; end;
  S := TPJSchedule.Create(ADraft);
  try
    if S.Compute then Result.FinishAfter := S.ProjectFinish else begin Result.Valid := False; Result.Error := S.Error; end;
  finally S.Free; end;
  Result.CostBefore := AICostTotal(P.ProjectCost); Result.CostAfter := AICostTotal(ADraft.ProjectCost);
  C := P.Reviews[P.Reviews.ActiveIndex];
  Result.Checked := Length(C.Items); Result.Total := Result.Checked + Length(PJReviewPending(P));
  for I := 0 to High(C.Items) do
    if C.Items[I].Decision <> ardRefused then
      case C.Items[I].Impact of ariAdjust: Inc(Result.Adjust); ariInvalid: Inc(Result.Redo); end;
  for I := 0 to P.Count - 1 do
    if (P[I].State in [tsInProgress, tsReview, tsDone]) and (ADraft.FindTask(P[I].Id) <> nil) and (ADraft.FindTask(P[I].Id).State = tsOutdated) then
    begin
      Named := False;
      for K := 0 to High(C.Items) do Named := Named or (SameText(C.Items[K].Ref, P[I].Id) and (C.Items[K].Impact <> ariNone) and (C.Items[K].Decision <> ardRefused));
      if not Named then Put(Result.AlsoOutdated, P[I].Id);
    end;
end;

{ ---------------- decidir ---------------- }

function ReviewBlocked(P: TPJProject; out Err: string): Boolean;
begin
  Err := '';
  if P.Reviews.ActiveIndex < 0 then Err := PJT('não há revisão em andamento')
  else if P.Decisions.OpenCount > 0 then Err := Format(PJT('resolva antes a dúvida aberta (%s)'), [P.Decisions.OpenIds]);
  Result := Err <> '';
end;

function PJReviewNeedsPayer(P: TPJProject; const AItem: TAIReviewItem): Boolean;
var T: TPJTask;
begin
  T := P.FindTask(AItem.Ref);
  Result := (T <> nil) and (AItem.Impact = ariInvalid) and (T.State in [tsReview, tsDone]) and (AICostTotal(P.TaskCost(T.Id)) > 0.004);
end;

function PJReviewDecide(P: TPJProject; const AItem: TAIReviewItem; out Err: string): Boolean;
var L: TPJStrings; X: TAIReviewItems; Q: TPJProject; I: Integer; Paid: Boolean; S: TPJSchedule;
begin
  Result := False;
  if ReviewBlocked(P, Err) then Exit;
  L := PJReviewPending(P);
  if Length(L) = 0 then begin Err := PJT('todas as tarefas já foram conferidas; falta aprovar'); Exit; end;
  if not SameText(L[0], AItem.Ref) then
  begin
    Err := Format(PJT('confira na ordem: a próxima é %s'), [L[0]]);
    Exit;
  end;
  if AItem.Decision <> ardRefused then
  begin
    if (AItem.Impact = ariNone) and (Length(AItem.Changes) > 0) then begin Err := PJT('se nada muda na atividade, não há o que mudar nela'); Exit; end;
    if PJReviewNeedsPayer(P, AItem) and (AItem.Decision <> ardNone) then
    begin
      Paid := False;
      for I := 0 to High(AItem.Changes) do Paid := Paid or (AItem.Changes[I].Field = 'payer');
      if not Paid then begin Err := PJT('esta já estava pronta e paga: diga quem paga para refazer'); Exit; end;
    end;
    if (AItem.Impact <> ariNone) or (Length(AItem.Changes) > 0) then
    begin
      SetLength(X, 1); X[0] := AItem;
      Q := PJReviewDraft(P, Err, X);
      if Q = nil then Exit;
      S := TPJSchedule.Create(Q);
      try
        if not S.Compute then begin Err := S.Error; Exit; end;
      finally S.Free; Q.Free; end;
    end;
  end;
  P.BeginChange('Conferir na revisão');
  try
    Result := P.Reviews.Decide(AItem, Now, Err);
  finally
    P.EndChange;
  end;
end;

function PJReviewCheck(P: TPJProject; const ATaskId: string; AImpact: TAIReviewImpact;
  const ANote: string; out Err: string): Boolean;
var It: TAIReviewItem;
begin
  It := Default(TAIReviewItem);
  It.Ref := ATaskId; It.Impact := AImpact; It.Note := ANote;
  Result := PJReviewDecide(P, It, Err);
end;

function PJReviewBack(P: TPJProject): string;
begin
  Result := '';
  if (P.Reviews.ActiveIndex < 0) or (Length(P.Reviews[P.Reviews.ActiveIndex].Items) = 0) or (P.Decisions.OpenCount > 0) then Exit;
  P.BeginChange('Voltar uma atividade');
  try Result := P.Reviews.Reopen; finally P.EndChange; end;
end;

function PJReviewSame(P: TPJProject): TPJStrings;
var S: string; It: TAIReviewItem;
begin
  Result := nil;
  if P.Decisions.OpenCount > 0 then Exit;
  for S in PJReviewPending(P) do
  begin
    if not P.Reviews.FindProposal(S, It) or (It.Impact <> ariNone) or (Length(It.Changes) > 0) or (It.Decision = ardRefused) then Exit;
    Put(Result, S);
  end;
end;

function PJReviewKeep(P: TPJProject; const AWho: string; out Err: string): Boolean;
var L: TPJStrings;
begin
  Result := False; Err := '';
  if (P.Reviews.ActiveIndex < 0) or (Trim(AWho) = '') then Exit;
  P.BeginChange('Continuar como está');
  try
    repeat
      L := PJReviewPending(P);
      if L = nil then Break;
      if not PJReviewCheck(P, L[0], ariNone, PJT('Escolhi continuar como está.'), Err) then Exit;
    until False;
    Result := PJReviewApprove(P, AWho, Err);
  finally P.EndChange; end;
end;

function PJReviewApprove(P: TPJProject; const AApprovedBy: string; out Err: string): Boolean;
var L: TPJStrings; Q: TPJProject; C: TAIReviewCycle;
begin
  Result := False;
  if ReviewBlocked(P, Err) then Exit;
  L := PJReviewPending(P);
  if Length(L) > 0 then
  begin
    Err := Format(PJT('faltam %d tarefas para conferir; a próxima é %s'), [Length(L), L[0]]);
    Exit;
  end;
  if Trim(AApprovedBy) = '' then begin Err := PJT('informe quem aprovou a revisão'); Exit; end;
  { o que nao da para aplicar aparece aqui, sem mexer no projeto }
  Q := PJReviewDraft(P, Err);
  if Q = nil then Exit;
  Q.Free;
  C := P.Reviews[P.Reviews.ActiveIndex];
  P.BeginChange('Aprovar revisão');
  try
    ApplyReview(P, C, C.Items);
    Result := P.Reviews.Approve(AApprovedBy, Now, Err);
  finally
    P.EndChange;
  end;
end;

{ ---------------- valores e textos ---------------- }

function PJReviewValue(P: TPJProject; T: TPJTask; const AField, AName: string; out AUnit: string): string;
var I: Integer;
begin
  Result := ''; AUnit := '';
  case AField of
    'spec': begin I := TechIndex(T, AName); if I >= 0 then begin Result := T.TechItems[I].Value; AUnit := T.TechItems[I].UnitName; end; end;
    'output': begin I := OutputIndex(T, AName); if I >= 0 then Result := T.Sheet.Parts[aspOutputs].Items[I].Text; end;
    'criterion': begin I := CriterionIndex(T, AName); if I >= 0 then Result := T.FuncSpec[I].Text; end;
    'duration': Result := P.FormatDur(T.Duration);
    'cost': Result := NumberText(T.FixedCost);
    'resources': Result := P.ResourcesText(T.Id);
    'predecessors': Result := P.PredecessorsText(T.Id);
    'summary': Result := T.ShortDesc;
  end;
end;

function PJSameValue(P: TPJProject; const AField, A, B: string): Boolean;
var X, Y: Double; D, E: TAIDuration; Err: string;
begin
  Result := SameText(StringReplace(Trim(A), ' ', '', [rfReplaceAll]), StringReplace(Trim(B), ' ', '', [rfReplaceAll]));
  if Result then Exit;
  if AField = 'duration' then Exit(P.ParseDur(A, D, Err) and P.ParseDur(B, E, Err) and (D.Minutes = E.Minutes) and (D.Elapsed = E.Elapsed));
  if AField = 'cost' then Exit(TryMoney(A, X) and TryMoney(B, Y) and (Abs(X - Y) < 0.005));
  Result := TryNumber(A, X) and TryNumber(B, Y) and (Abs(X - Y) < 1E-9);
end;

function PJChangeCaption(const C: TAIReviewChange): string;
begin
  case C.Field of
    'spec': Result := C.Name;
    'output': Result := Format(PJT('Entrega %s'), [C.Name]);
    'criterion': Result := Trim(PJT('Critério') + ' ' + C.Name);
    'duration': Result := PJT('Duração');
    'cost': Result := PJT('Custo fixo');
    'resources': Result := PJT('Recursos');
    'predecessors': Result := PJT('Depende de');
    'summary': Result := PJT('Descrição');
    'cancel': Result := PJT('Sai do projeto');
    'new_task': Result := PJT('Atividade nova');
    'payer': Result := PJT('Quem paga para refazer');
    else Result := C.Field;
  end;
end;

function PJChangeValue(P: TPJProject; const C: TAIReviewChange; ANew: Boolean): string;
var V: Double; W: TNewTask; S: string;
begin
  if ANew then Result := C.NewValue else Result := C.OldValue;
  case C.Field of
    'spec': if (Result <> '') and (C.UnitName <> '') and ANew then Result := Result + ' ' + C.UnitName;
    'cost': if TryMoney(Result, V) then Result := AIFormatMoney(V);
    'cancel': Result := '';
    'payer': if Result = 'project' then Result := PJT('o projeto') else if Result = 'other' then Result := PJT('outra pessoa');
    'new_task':
      begin
        if not ANew then Exit('');
        try
          W := ReadNewTask(C.NewValue);
          Result := C.Name + ' (' + KindCaption(W.Kind) + ', ' + W.Duration + ')';
          S := ''; for S in W.After do Result := Result + ', ' + Format(PJT('depois de %s'), [S]);
          for S in W.Before do Result := Result + ', ' + Format(PJT('antes de %s'), [S]);
          if W.Summary <> '' then Result := Result + '. ' + W.Summary;
        except
          Result := C.Name;
        end;
      end;
  end;
end;

function PJReviewLast(P: TPJProject; const ATaskId: string; out AItem: TAIReviewItem): Boolean;
var I, K: Integer; C: TAIReviewCycle;
begin
  Result := False; AItem := Default(TAIReviewItem);
  for I := P.Reviews.Count - 1 downto 0 do
  begin
    C := P.Reviews[I];
    if C.State <> arsApproved then Continue;
    for K := 0 to High(C.Items) do
      if SameText(C.Items[K].Ref, ATaskId) and (C.Items[K].Decision <> ardRefused) and (C.Items[K].Impact <> ariNone) then
      begin AItem := C.Items[K]; Exit(True); end;
  end;
end;

function PJReviewText(P: TPJProject): string;
const STATES: array[TAIReviewState] of string = ('em andamento', 'aprovada', 'substituída');
var L: TStringList; I, J, K, D: Integer; C: TAIReviewCycle; T: TPJTask; S: string;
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
        for K := 0 to High(C.Items[J].Changes) do
          with C.Items[J] do
            if Trim(PJChangeValue(P, Changes[K], False)) = '' then L.Add('    ' + PJChangeCaption(Changes[K]) + ': ' + PJChangeValue(P, Changes[K], True))
            else L.Add('    ' + PJChangeCaption(Changes[K]) + ': ' + Format(PJT('era %s, fica %s'), [PJChangeValue(P, Changes[K], False), PJChangeValue(P, Changes[K], True)]));
        case C.Items[J].Decision of
          ardRefused: L.Add('    ' + Format(PJT('Recusada, ficou como era: %s'), [C.Items[J].Answer]));
          ardEdited: L.Add('    ' + Trim(PJT('Mudada pela pessoa.') + ' ' + C.Items[J].Answer));
        end;
      end;
    end;
    Result := TrimRight(L.Text);
  finally
    L.Free;
  end;
end;

end.
