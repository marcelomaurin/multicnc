unit multiproject_json;

{ Formato .mproj (JSON) do MultiProject (PJ-X01, PJ-Q02, PJ-Q04, D3).

  - "format": "MultiProject", "schema_version": 1.
  - Datas em ISO 8601 local sem fuso; numeros inteiros (minutos); nada depende
    da configuracao regional.
  - Campos que esta versao nao conhece sao preservados: a gravacao parte do
    objeto lido (Raw) e substitui apenas as chaves conhecidas, mantendo a ordem.
    Vale para o projeto, para objetos aninhados (objective, options, tech_spec)
    e para cada tarefa.
  - Versao futura ou arquivo invalido: EPJFormat, sem tocar no documento.
  - Salvamento atomico: grava <arquivo>.tmp, confere a leitura e so entao
    substitui o arquivo.

  Leitura tipada, mescla, datas e gravacao atomica: aijsonutils
  (CHATGPT / AI Project Core). Duracao: aiprojectduration. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpjson, multiproject_types, multiproject_document, aidecisionlog, aireviewcycle, aifeasibilitylog, aichattranscript, aisurvey, aireferencelog, aiconflictlog, aidocversions, aiapprovallog, multiproject_survey;

const
  PJ_FORMAT = 'MultiProject';
  PJ_SCHEMA_VERSION = 1;

type
  EPJFormat = class(EPJError);

function ProjectToJSON(P: TPJProject): TJSONObject;
function ProjectToJSONText(P: TPJProject): string;
procedure ProjectFromJSON(P: TPJProject; Obj: TJSONObject);
procedure ProjectFromJSONText(P: TPJProject; const Text: string);
procedure SaveProjectFile(P: TPJProject; const FileName: string);
procedure LoadProjectFile(P: TPJProject; const FileName: string);

implementation

uses
  Contnrs, aijsonutils, aiprojectduration, aitaskgraph, aiworkcalendar, aicpmscheduler,
  aitasktype, aicostmodel, multiproject_graph;

{ ---------------- gravacao ---------------- }
function StringsToJSON(const S: TPJStrings): TJSONArray;
var I: Integer;
begin
  Result := TJSONArray.Create;
  for I := 0 to High(S) do Result.Add(S[I]);
end;
function StringsFromJSON(A: TJSONArray): TPJStrings;
var I: Integer;
begin
  Result := nil;
  if A = nil then Exit;
  SetLength(Result, A.Count);
  for I := 0 to A.Count-1 do
  begin
    if A[I].JSONType <> jtString then raise EPJFormat.Create('Esperada lista de textos');
    Result[I] := A.Strings[I];
  end;
end;

function CriteriaToJSON(const C: TPJCriteria): TJSONArray;
var I: Integer; O: TJSONObject;
begin
  Result := TJSONArray.Create;
  for I := 0 to High(C) do
  begin
    O := TJSONObject.Create;
    O.Add('id', C[I].Id);
    O.Add('text', C[I].Text);
    O.Add('state', CriterionStateName(C[I].State));
    O.Add('evidence', C[I].Evidence);
    Result.Add(O);
  end;
end;

function MoneyJSON(V: Double): TJSONData; forward;
function JSONNumber(O: TJSONObject; const K: string; Def: Double; const Where: string): Double; forward;

function TaskToJSON(P: TPJProject; Index: Integer): TJSONObject;
var
  T: TPJTask;
  O, Spec, It: TJSONObject;
  Items: TJSONArray;
  I: Integer;
begin
  T := P[Index];
  O := TJSONObject.Create;
  O.Add('id', T.Id);
  O.Add('name', T.Name);
  O.Add('short', T.ShortDesc);
  O.Add('long', T.LongDesc);
  O.Add('parent', P.ParentId(Index));
  Spec := TJSONObject.Create;
  Spec.Add('path', T.Artifact.Path); Spec.Add('tool', T.Artifact.Tool);
  Spec.Add('hash', T.Artifact.Hash); Spec.Add('size', T.Artifact.Size);
  Spec.Add('mtime', T.Artifact.MTime); Spec.Add('status', T.Artifact.Status);
  Spec.Add('checked_at', T.Artifact.CheckedAt); Spec.Add('check_msg', T.Artifact.CheckMessage);
  if T.Artifact.RunStatus <> '' then
  begin
    Spec.Add('run_status', T.Artifact.RunStatus); Spec.Add('run_at', T.Artifact.RunAt);
    Spec.Add('run_msg', T.Artifact.RunMessage);
  end;
  if T.Artifact.RevokedHash <> '' then
  begin
    Spec.Add('revoked_hash', T.Artifact.RevokedHash); Spec.Add('revoked_in', T.Artifact.RevokedIn);
  end;
  if T.Artifact.Script <> '' then Spec.Add('script', T.Artifact.Script);
  O.Add('artifact', Spec);
  Spec := TJSONObject.Create;
  Spec.Add('by', T.Origin.By); Spec.Add('rule', T.Origin.Rule);
  Spec.Add('scope', T.Origin.Scope); Spec.Add('sources', StringsToJSON(T.Origin.Sources));
  O.Add('origin', Spec);
  O.Add('kind', KindName(T.Kind));
  O.Add('process', ProcessName(T.Process));
  O.Add('state', StateName(T.State));
  O.Add('mode', ModeName(T.Mode));
  O.Add('duration', AIJSONInt(T.Duration.Minutes));
  O.Add('duration_unit', AIDurationUnitName(T.Duration.DisplayUnit));
  O.Add('elapsed', T.Duration.Elapsed);
  O.Add('estimated', T.Duration.Estimated);
  Spec := TJSONObject.Create;
  Spec.Add('type', AIConstraintCode(T.Constraint));
  Spec.Add('date', AIDateToISO(T.ConstraintDate));
  O.Add('constraint', Spec);
  O.Add('deadline', AIDateToISO(T.Deadline));
  O.Add('manual_start', AIDateToISO(T.ManualStart));
  O.Add('manual_finish', AIDateToISO(T.ManualFinish));
  O.Add('calendar', T.CalendarName);
  O.Add('priority', T.Priority);
  O.Add('level_start', AIDateToISO(T.LevelStart));
  if T.TaskTypeAuto then O.Add('task_type', '')
  else O.Add('task_type', AITaskTypeName(T.TaskType));
  O.Add('effort_driven', T.EffortDriven);
  O.Add('fixed_cost', MoneyJSON(T.FixedCost));
  O.Add('fixed_cost_accrual', AICostAccrualName(T.FixedCostAccrual));
  Spec := TJSONObject.Create;
  if T.Estimate.Minutes > 0 then
  begin
    Spec.Add('minutes', AIJSONInt(T.Estimate.Minutes));
    Spec.Add('mass_g', MoneyJSON(T.Estimate.MassG));
    Spec.Add('material', T.Estimate.Material);
    Spec.Add('source', T.Estimate.Source);
    Spec.Add('file', T.Estimate.FileName);
    Spec.Add('machine', T.Estimate.Machine);
    Spec.Add('date', T.Estimate.Date);
    Spec.Add('note', T.Estimate.Note);
  end;
  O.Add('estimate', Spec);
  Spec := TJSONObject.Create;
  Items := TJSONArray.Create;
  for I := 0 to High(T.TechItems) do
  begin
    It := TJSONObject.Create;
    It.Add('key', T.TechItems[I].Key);
    It.Add('value', T.TechItems[I].Value);
    It.Add('unit', T.TechItems[I].UnitName);
    Items.Add(It);
  end;
  Spec.Add('items', Items);
  Spec.Add('text', T.TechText);
  O.Add('tech_spec', Spec);
  O.Add('func_spec', CriteriaToJSON(T.FuncSpec));
  if not T.Sheet.Empty or (T.Sheet.WrittenAt > 0) then O.Add('sheet', T.Sheet.ToJSON);
  O.Add('notes', T.Notes);
  { a ficha e sempre regravada inteira: texto apagado nao volta pela copia do
    arquivo lido }
  if (T.Raw <> nil) and (T.Raw.IndexOfName('sheet') >= 0) then
    if O.IndexOfName('sheet') < 0 then T.Raw.Delete('sheet') else T.Raw.Items[T.Raw.IndexOfName('sheet')] := TJSONNull.Create;
  Result := AIJSONMergeKnown(T.Raw, O);
end;

function LinkToJSON(L: TPJLink): TJSONObject;
var O: TJSONObject;
begin
  O := TJSONObject.Create;
  O.Add('from', L.FromId);
  O.Add('to', L.ToId);
  O.Add('type', AILinkTypeCode(L.LinkType, False));
  O.Add('lag', AIJSONInt(L.Lag.Minutes));
  O.Add('lag_unit', AIDurationUnitName(L.Lag.DisplayUnit));
  O.Add('lag_elapsed', L.Lag.Elapsed);
  O.Add('lag_is_percent', L.Lag.IsPercent);
  O.Add('lag_percent', L.Lag.Percent);
  O.Add('artifact', L.Artifact);
  Result := AIJSONMergeKnown(L.Raw, O);
end;

function PercentOf(U: Double): Int64;
begin
  Result := Round(U * 100);
end;

function NumberJSON(V: Double): TJSONData;
begin
  if Abs(V - Round(V)) < 1E-9 then Result := AIJSONInt(Round(V))
  else Result := TJSONFloatNumber.Create(V);
end;

{ dinheiro e massa: duas casas, inteiro quando nao ha centavos }
function MoneyJSON(V: Double): TJSONData;
begin
  V := Round(V * 100) / 100;
  Result := NumberJSON(V);
end;

function ResourceToJSON(R: TPJResource): TJSONObject;
var O: TJSONObject;
begin
  O := TJSONObject.Create;
  O.Add('id', R.Id);
  O.Add('name', R.Name);
  O.Add('type', ResourceTypeName(R.RType));
  O.Add('max_units', AIJSONInt(PercentOf(R.MaxUnits)));
  O.Add('calendar', R.CalendarName);
  O.Add('group', R.Group);
  O.Add('role', R.Role);
  O.Add('email', R.Email);
  O.Add('machine_type', MachineTypeName(R.MachineType));
  O.Add('equipment', R.Equipment);
  O.Add('unit', R.MaterialUnit);
  O.Add('rate', MoneyJSON(R.Rate));
  O.Add('per_use', MoneyJSON(R.PerUse));
  O.Add('unit_cost', MoneyJSON(R.UnitCost));
  Result := AIJSONMergeKnown(R.Raw, O);
end;

function AssignmentToJSON(A: TPJAssignment): TJSONObject;
var O: TJSONObject;
begin
  O := TJSONObject.Create;
  O.Add('task', A.TaskId);
  O.Add('resource', A.ResourceId);
  O.Add('units', AIJSONInt(PercentOf(A.Units)));
  O.Add('quantity', NumberJSON(A.Quantity));
  O.Add('cost', MoneyJSON(A.Cost));
  O.Add('source', A.Source);
  Result := AIJSONMergeKnown(A.Raw, O);
end;

function ProjectToJSON(P: TPJProject): TJSONObject;
var
  Asked, Clash: Boolean;
  O, Obj, Opt: TJSONObject;
  Arr: TJSONArray;
  I: Integer;
begin
  O := TJSONObject.Create;
  O.Add('schema_version', PJ_SCHEMA_VERSION);
  O.Add('format', PJ_FORMAT);
  O.Add('id', P.Id);
  O.Add('name', P.Name);
  O.Add('revision', P.Revision);
  O.Add('author', P.Author);
  Obj := TJSONObject.Create;
  Obj.Add('short', P.ObjectiveShort);
  Obj.Add('long', P.ObjectiveLong);
  Obj.Add('scope', P.ObjectiveScope);
  Obj.Add('success', CriteriaToJSON(P.ObjectiveSuccess));
  O.Add('objective', Obj);
  O.Add('start', AIDateToISO(P.StartDate));
  O.Add('status_date', AIDateToISO(P.StatusDate));
  O.Add('schedule_from', ScheduleFromName(P.ScheduleFrom));
  O.Add('calendar', P.ProjectCalendarName);
  Opt := TJSONObject.Create;
  Opt.Add('fabrication_gate', P.FabricationGate);
  Opt.Add('mode', ProjectModeName(P.Mode));
  Opt.Add('rules', StringsToJSON(P.EnabledRules));
  Opt.Add('minutes_per_day', P.MinutesPerDay);
  Opt.Add('minutes_per_week', P.MinutesPerWeek);
  Opt.Add('critical_slack', AIJSONInt(P.CriticalSlack));
  O.Add('options', Opt);
  Arr := TJSONArray.Create;
  for I := 0 to P.CalendarCount - 1 do Arr.Add(P.Calendars[I].ToJSON);
  O.Add('calendars', Arr);
  O.Add('next_task_number', P.NextNumber);
  Arr := TJSONArray.Create;
  for I := 0 to P.Count - 1 do Arr.Add(TaskToJSON(P, I));
  O.Add('tasks', Arr);
  Arr := TJSONArray.Create;
  for I := 0 to P.LinkCount - 1 do Arr.Add(LinkToJSON(P.Links[I]));
  O.Add('links', Arr);
  Arr := TJSONArray.Create;
  for I := 0 to P.ResourceCount - 1 do Arr.Add(ResourceToJSON(P.Resources[I]));
  O.Add('resources', Arr);
  Arr := TJSONArray.Create;
  for I := 0 to P.AssignmentCount - 1 do Arr.Add(AssignmentToJSON(P.Assignments[I]));
  O.Add('assignments', Arr);
  O.Add('decisions', P.Decisions.ToJSON);
  O.Add('reviews', P.Reviews.ToJSON);
  O.Add('feasibility', P.Feasibility.ToJSON);
  O.Add('conversation', P.Conversation.ToJSON);
  { projeto manual que nunca conversou continua com o arquivo de sempre }
  Asked := (P.Mode = pmAssisted) or PJSurveyUsed(P.Survey);
  if Asked then
  begin
    O.Add('survey', P.Survey.ToJSON);
    O.Add('requirements', P.Survey.RequirementsToJSON);
  end;
  if P.Refs.Count > 0 then O.Add('references', P.Refs.ToJSON);
  Clash := (P.Conflicts.Count > 0) or (P.Conflicts.Checked <> '');
  if Clash then O.Add('conflicts', P.Conflicts.ToJSON);
  if P.Docs.Count > 0 then O.Add('documents', P.Docs.ToJSON);
  if not P.Approval.Empty then O.Add('approval', P.Approval.ToJSON);
  if P.FinishedAt > 0 then O.Add('finished', TJSONObject.Create(['at', AIDateToISO(P.FinishedAt), 'by', P.FinishedBy]));
  Result := AIJSONMergeKnown(P.Raw, O);
  if (P.Refs.Count = 0) and (Result.IndexOfName('references') >= 0) then Result.Delete('references');
  if (P.Docs.Count = 0) and (Result.IndexOfName('documents') >= 0) then Result.Delete('documents');
  if P.Approval.Empty and (Result.IndexOfName('approval') >= 0) then Result.Delete('approval');
  if (P.FinishedAt = 0) and (Result.IndexOfName('finished') >= 0) then Result.Delete('finished');
  if not Clash and (Result.IndexOfName('conflicts') >= 0) then Result.Delete('conflicts');
  { Raw guarda o arquivo lido: sem isto, um levantamento apagado voltaria }
  if not Asked then
  begin
    if Result.IndexOfName('survey') >= 0 then Result.Delete('survey');
    if Result.IndexOfName('requirements') >= 0 then Result.Delete('requirements');
  end;
end;

function ProjectToJSONText(P: TPJProject): string;
var O: TJSONObject;
begin
  O := ProjectToJSON(P);
  try
    Result := AIJSONFormat(O);
  finally
    O.Free;
  end;
end;

{ ---------------- leitura ---------------- }

function CriteriaFromJSON(A: TJSONArray; const Where: string): TPJCriteria;
var I: Integer; O: TJSONObject; S: string;
begin
  Result := nil;
  if A = nil then Exit;
  SetLength(Result, A.Count);
  for I := 0 to A.Count - 1 do
  begin
    if A.Items[I].JSONType = jtString then
    begin
      { forma curta: lista de textos }
      Result[I].Id := Format('F-%d', [I + 1]);
      Result[I].Text := A.Items[I].AsString;
      Result[I].State := csPending;
      Result[I].Evidence := '';
      Continue;
    end;
    if A.Items[I].JSONType <> jtObject then
      raise EPJFormat.CreateFmt('%s: critério %d inválido', [Where, I + 1]);
    O := TJSONObject(A.Items[I]);
    Result[I].Id := AIJSONStr(O, 'id', Format('F-%d', [I + 1]));
    Result[I].Text := AIJSONStr(O, 'text');
    S := AIJSONStr(O, 'state', 'pending');
    if not TryCriterionStateFromName(S, Result[I].State) then
      raise EPJFormat.CreateFmt('%s: estado de critério desconhecido "%s"', [Where, S]);
    Result[I].Evidence := AIJSONStr(O, 'evidence');
  end;
end;

function TaskFromJSON(O: TJSONObject): TPJTask;
var
  S: string;
  Spec, It: TJSONObject;
  Items: TJSONArray;
  I: Integer;
begin
  Result := TPJTask.Create;
  try
    Result.Id := Trim(AIJSONStr(O, 'id'));
    if Result.Id = '' then raise EPJFormat.Create('tarefa sem "id"');
    Result.Name := AIJSONStr(O, 'name');
    Result.ShortDesc := AIJSONStr(O, 'short');
    Result.LongDesc := AIJSONStr(O, 'long');
    S := AIJSONStr(O, 'kind', 'general');
    if not TryKindFromName(S, Result.Kind) then
      raise EPJFormat.CreateFmt('%s: tipo desconhecido "%s"', [Result.Id, S]);
    S := AIJSONStr(O, 'process', 'none');
    if not TryProcessFromName(S, Result.Process) then
      raise EPJFormat.CreateFmt('%s: processo desconhecido "%s"', [Result.Id, S]);
    S := AIJSONStr(O, 'state', 'planned');
    if not TryStateFromName(S, Result.State) then
      raise EPJFormat.CreateFmt('%s: estado desconhecido "%s"', [Result.Id, S]);
    S := AIJSONStr(O, 'mode', 'auto');
    if not TryModeFromName(S, Result.Mode) then
      raise EPJFormat.CreateFmt('%s: modo desconhecido "%s"', [Result.Id, S]);
    Result.Duration.Minutes := AIJSONInt64(O, 'duration', 0);
    if Result.Duration.Minutes < 0 then
      raise EPJFormat.CreateFmt('%s: duração negativa', [Result.Id]);
    S := AIJSONStr(O, 'duration_unit', 'd');
    if not AITryDurationUnitFromName(S, Result.Duration.DisplayUnit) then
      raise EPJFormat.CreateFmt('%s: unidade de duração desconhecida "%s"', [Result.Id, S]);
    Result.Duration.Elapsed := AIJSONBool(O, 'elapsed', False);
    Result.Duration.Estimated := AIJSONBool(O, 'estimated', False);
    Spec := AIJSONObj(O, 'constraint');
    if Spec <> nil then
    begin
      S := AIJSONStr(Spec, 'type', 'ASAP');
      if not AITryConstraintFromCode(S, Result.Constraint) then
        raise EPJFormat.CreateFmt('%s: restrição desconhecida "%s"', [Result.Id, S]);
      Result.ConstraintDate := AIJSONDate(Spec, 'date');
    end;
    Result.Deadline := AIJSONDate(O, 'deadline');
    Result.ManualStart := AIJSONDate(O, 'manual_start');
    Result.ManualFinish := AIJSONDate(O, 'manual_finish');
    Result.CalendarName := Trim(AIJSONStr(O, 'calendar'));
    Result.Priority := AIJSONInt64(O, 'priority', 500);
    if (Result.Priority < 0) or (Result.Priority > 1000) then
      raise EPJFormat.CreateFmt('%s: prioridade fora de 0..1000', [Result.Id]);
    Result.LevelStart := AIJSONDate(O, 'level_start');
    S := Trim(AIJSONStr(O, 'task_type'));
    Result.TaskTypeAuto := S = '';
    if not Result.TaskTypeAuto and not AITryTaskTypeFromName(S, Result.TaskType) then
      raise EPJFormat.CreateFmt('%s: tipo de tarefa desconhecido "%s"', [Result.Id, S]);
    if Result.TaskTypeAuto then Result.TaskType := PJDefaultTaskType(Result.Kind);
    Result.EffortDriven := AIJSONBool(O, 'effort_driven', False);
    Result.FixedCost := JSONNumber(O, 'fixed_cost', 0, Result.Id);
    if Result.FixedCost < 0 then raise EPJFormat.CreateFmt('%s: custo fixo negativo', [Result.Id]);
    S := AIJSONStr(O, 'fixed_cost_accrual', 'prorated');
    if not AITryCostAccrualFromName(S, Result.FixedCostAccrual) then
      raise EPJFormat.CreateFmt('%s: acumulação desconhecida "%s"', [Result.Id, S]);
    Spec := AIJSONObj(O, 'estimate');
    if Spec <> nil then
    begin
      Result.Estimate.Minutes := AIJSONInt64(Spec, 'minutes', 0);
      if Result.Estimate.Minutes < 0 then
        raise EPJFormat.CreateFmt('%s: estimativa negativa', [Result.Id]);
      Result.Estimate.MassG := JSONNumber(Spec, 'mass_g', 0, Result.Id);
      Result.Estimate.Material := AIJSONStr(Spec, 'material');
      Result.Estimate.Source := AIJSONStr(Spec, 'source');
      Result.Estimate.FileName := AIJSONStr(Spec, 'file');
      Result.Estimate.Machine := AIJSONStr(Spec, 'machine');
      Result.Estimate.Date := AIJSONStr(Spec, 'date');
      Result.Estimate.Note := AIJSONStr(Spec, 'note');
    end;
    Spec := AIJSONObj(O, 'tech_spec');
    if Spec <> nil then
    begin
      Items := AIJSONArr(Spec, 'items');
      if Items <> nil then
        for I := 0 to Items.Count - 1 do
        begin
          if Items.Items[I].JSONType <> jtObject then
            raise EPJFormat.CreateFmt('%s: item %d da especificação técnica inválido', [Result.Id, I + 1]);
          It := TJSONObject(Items.Items[I]);
          Result.AddTechItem(AIJSONStr(It, 'key'), AIJSONStr(It, 'value'), AIJSONStr(It, 'unit'));
        end;
      Result.TechText := AIJSONStr(Spec, 'text');
    end;
    Result.FuncSpec := CriteriaFromJSON(AIJSONArr(O, 'func_spec'), Result.Id);
    Spec := AIJSONObj(O, 'sheet');
    if Spec <> nil then
      try Result.Sheet.LoadJSON(Spec); except on E: EAIJSONFormat do raise EPJFormat.Create(Result.Id + ': ' + E.Message); end;
    Spec := AIJSONObj(O, 'artifact');
    if Spec <> nil then
    begin
      Result.Artifact.Path := AIJSONStr(Spec, 'path');
      Result.Artifact.Tool := AIJSONStr(Spec, 'tool');
      Result.Artifact.Hash := AIJSONStr(Spec, 'hash');
      Result.Artifact.Size := AIJSONInt64(Spec, 'size', -1);
      Result.Artifact.MTime := AIJSONInt64(Spec, 'mtime', -1);
      Result.Artifact.Status := AIJSONStr(Spec, 'status');
      Result.Artifact.CheckedAt := AIJSONStr(Spec, 'checked_at');
      Result.Artifact.CheckMessage := AIJSONStr(Spec, 'check_msg');
      Result.Artifact.RunStatus := AIJSONStr(Spec, 'run_status');
      Result.Artifact.RunAt := AIJSONStr(Spec, 'run_at');
      Result.Artifact.RunMessage := AIJSONStr(Spec, 'run_msg');
      Result.Artifact.RevokedHash := AIJSONStr(Spec, 'revoked_hash');
      Result.Artifact.RevokedIn := AIJSONStr(Spec, 'revoked_in');
      Result.Artifact.Script := AIJSONStr(Spec, 'script');
    end;
    Spec := AIJSONObj(O, 'origin');
    if Spec <> nil then
    begin
      Result.Origin.By := AIJSONStr(Spec, 'by'); Result.Origin.Rule := AIJSONStr(Spec, 'rule');
      Result.Origin.Scope := AIJSONStr(Spec, 'scope');
      Result.Origin.Sources := StringsFromJSON(AIJSONArr(Spec, 'sources'));
    end;
    Result.Notes := AIJSONStr(O, 'notes');
    Result.Raw := TJSONObject(O.Clone);
  except
    Result.Free;
    raise;
  end;
end;

function LinkFromJSON(O: TJSONObject; Index: Integer): TPJLink;
var S: string;
begin
  Result := TPJLink.Create;
  try
    Result.FromId := Trim(AIJSONStr(O, 'from'));
    Result.ToId := Trim(AIJSONStr(O, 'to'));
    if (Result.FromId = '') or (Result.ToId = '') then
      raise EPJFormat.CreateFmt('vínculo %d sem "from"/"to"', [Index + 1]);
    S := AIJSONStr(O, 'type', 'FS');
    if not AITryLinkTypeFromCode(S, Result.LinkType) then
      raise EPJFormat.CreateFmt('vínculo %s -> %s: tipo desconhecido "%s"', [Result.FromId, Result.ToId, S]);
    Result.Lag := AINoLag;
    Result.Lag.Minutes := AIJSONInt64(O, 'lag', 0);
    S := AIJSONStr(O, 'lag_unit', 'd');
    if not AITryDurationUnitFromName(S, Result.Lag.DisplayUnit) then
      raise EPJFormat.CreateFmt('vínculo %s -> %s: unidade de latência desconhecida "%s"', [Result.FromId, Result.ToId, S]);
    Result.Lag.Elapsed := AIJSONBool(O, 'lag_elapsed', False);
    Result.Lag.IsPercent := AIJSONBool(O, 'lag_is_percent', False);
    Result.Lag.Percent := AIJSONInt64(O, 'lag_percent', 0);
    Result.Artifact := AIJSONBool(O, 'artifact', False);
    Result.Raw := TJSONObject(O.Clone);
  except
    Result.Free;
    raise;
  end;
end;

function JSONNumber(O: TJSONObject; const K: string; Def: Double; const Where: string): Double;
var D: TJSONData;
begin
  D := O.Find(K);
  if (D = nil) or (D.JSONType = jtNull) then Exit(Def);
  if D.JSONType <> jtNumber then
    raise EPJFormat.CreateFmt('%s: "%s" deve ser número', [Where, K]);
  Result := D.AsFloat;
end;

function ResourceFromJSON(O: TJSONObject; Index: Integer): TPJResource;
var S: string;
begin
  Result := TPJResource.Create;
  try
    Result.Id := Trim(AIJSONStr(O, 'id'));
    if Result.Id = '' then raise EPJFormat.CreateFmt('recurso %d sem "id"', [Index + 1]);
    Result.Name := AIJSONStr(O, 'name');
    S := AIJSONStr(O, 'type', 'person');
    if not TryResourceTypeFromName(S, Result.RType) then
      raise EPJFormat.CreateFmt('%s: tipo de recurso desconhecido "%s"', [Result.Id, S]);
    Result.MaxUnits := JSONNumber(O, 'max_units', 100, Result.Id) / 100;
    if Result.MaxUnits < 0 then raise EPJFormat.CreateFmt('%s: unidades máximas negativas', [Result.Id]);
    Result.CalendarName := Trim(AIJSONStr(O, 'calendar'));
    Result.Group := AIJSONStr(O, 'group');
    Result.Role := AIJSONStr(O, 'role');
    Result.Email := AIJSONStr(O, 'email');
    S := AIJSONStr(O, 'machine_type');
    if (S <> '') and not TryMachineTypeFromName(S, Result.MachineType) then
      raise EPJFormat.CreateFmt('%s: tipo de máquina desconhecido "%s"', [Result.Id, S]);
    Result.Equipment := AIJSONStr(O, 'equipment');
    Result.MaterialUnit := AIJSONStr(O, 'unit');
    Result.Rate := JSONNumber(O, 'rate', 0, Result.Id);
    Result.PerUse := JSONNumber(O, 'per_use', 0, Result.Id);
    Result.UnitCost := JSONNumber(O, 'unit_cost', 0, Result.Id);
    if (Result.Rate < 0) or (Result.PerUse < 0) or (Result.UnitCost < 0) then
      raise EPJFormat.CreateFmt('%s: custo negativo', [Result.Id]);
    Result.Raw := TJSONObject(O.Clone);
  except
    Result.Free;
    raise;
  end;
end;

function AssignmentFromJSON(O: TJSONObject; Index: Integer): TPJAssignment;
begin
  Result := TPJAssignment.Create;
  try
    Result.TaskId := Trim(AIJSONStr(O, 'task'));
    Result.ResourceId := Trim(AIJSONStr(O, 'resource'));
    if (Result.TaskId = '') or (Result.ResourceId = '') then
      raise EPJFormat.CreateFmt('atribuição %d sem "task"/"resource"', [Index + 1]);
    Result.Units := JSONNumber(O, 'units', 100, Result.TaskId) / 100;
    Result.Quantity := JSONNumber(O, 'quantity', 0, Result.TaskId);
    Result.Cost := JSONNumber(O, 'cost', 0, Result.TaskId);
    Result.Source := AIJSONStr(O, 'source');
    if (Result.Units < 0) or (Result.Quantity < 0) or (Result.Cost < 0) then
      raise EPJFormat.CreateFmt('atribuição %s/%s com valor negativo', [Result.TaskId, Result.ResourceId]);
    Result.Raw := TJSONObject(O.Clone);
  except
    Result.Free;
    raise;
  end;
end;

procedure ProjectFromJSON(P: TPJProject; Obj: TJSONObject);
var
  Ver: Int64;
  Fmt, S, Par: string;
  ObjO, Opt, TaskObj: TJSONObject;
  Arr: TJSONArray;
  List, LinkList, ResList, AsgList: TFPObjectList;
  G: TAITaskGraph;
  GErr: string;
  Stack, Ids: TStringList;
  I, MaxNum, Num: Integer;
  T: TPJTask;
  { tudo e lido antes de alterar o documento }
  NId, NName, NRev, NAuthor, NShort, NLong, NScope: string;
  NSuccess: TPJCriteria;
  NStart, NStatus, NFinAt: TDateTime; NFinBy: string;
  NFrom: TPJScheduleFrom;
  NMpd, NMpw, NNext, NCrit: Int64;
  NCalName: string;
  NGate: Boolean; NMode: TPJProjectMode; NDecisions: TAIDecisionLog; NReviews: TAIReviewLog; NFeas: TAIFeasibilityLog; NChat: TAIChatTranscript; NSurvey: TAISurvey; NRefs: TAIReferenceLog; NConflicts: TAIConflictLog; NDocs: TAIDocLog; NApproval: TAIApprovalLog; NRules: TPJStrings;
  CalList: TFPObjectList;
  Cal: TAIWorkCalendar;
  K: Integer;
begin
  Fmt := AIJSONStr(Obj, 'format');
  if Fmt <> PJ_FORMAT then
    raise EPJFormat.CreateFmt('arquivo não é do MultiProject (format = "%s")', [Fmt]);
  if Obj.Find('schema_version') = nil then
    raise EPJFormat.Create('arquivo sem "schema_version"');
  Ver := AIJSONInt64(Obj, 'schema_version', 0);
  if Ver > PJ_SCHEMA_VERSION then
    raise EPJFormat.CreateFmt('arquivo da versão %d do formato; esta versão do MultiProject lê até a %d. ' +
      'Atualize o programa; o arquivo não foi alterado.', [Ver, PJ_SCHEMA_VERSION]);
  if Ver < 1 then
    raise EPJFormat.CreateFmt('schema_version inválido: %d', [Ver]);

  NId := AIJSONStr(Obj, 'id');
  NName := AIJSONStr(Obj, 'name');
  NRev := AIJSONStr(Obj, 'revision', 'A');
  NAuthor := AIJSONStr(Obj, 'author');
  NShort := ''; NLong := ''; NScope := ''; NSuccess := nil;
  ObjO := AIJSONObj(Obj, 'objective');
  if ObjO <> nil then
  begin
    NShort := AIJSONStr(ObjO, 'short');
    NLong := AIJSONStr(ObjO, 'long');
    NScope := AIJSONStr(ObjO, 'scope');
    NSuccess := CriteriaFromJSON(AIJSONArr(ObjO, 'success'), 'objetivo');
  end;
  NStart := AIJSONDate(Obj, 'start');
  NStatus := AIJSONDate(Obj, 'status_date');
  S := AIJSONStr(Obj, 'schedule_from', 'start');
  if not TryScheduleFromFromName(S, NFrom) then
    raise EPJFormat.CreateFmt('schedule_from desconhecido "%s"', [S]);
  NMpd := AI_DEFAULT_MINUTES_PER_DAY;
  NMpw := AI_DEFAULT_MINUTES_PER_WEEK;
  NCrit := 0;
  Opt := AIJSONObj(Obj, 'options');
  NGate := True;
  if Opt<>nil then NGate := AIJSONBool(Opt, 'fabrication_gate', True);
  { arquivo sem o campo e projeto anterior a pergunta: segue manual }
  NMode := pmManual;
  if Opt <> nil then
  begin
    S := AIJSONStr(Opt, 'mode', 'manual');
    if not TryProjectModeFromName(S, NMode) then
      raise EPJFormat.CreateFmt('options.mode desconhecido "%s"', [S]);
  end;
  NRules := ['A01','A02','A03','A04','A05','A06','A07'];
  if (Opt <> nil) and (Opt.Find('rules') <> nil) then NRules := StringsFromJSON(AIJSONArr(Opt, 'rules'));
  if Opt <> nil then
  begin
    NMpd := AIJSONInt64(Opt, 'minutes_per_day', NMpd);
    NMpw := AIJSONInt64(Opt, 'minutes_per_week', NMpw);
    NCrit := AIJSONInt64(Opt, 'critical_slack', 0);
  end;
  NCalName := Trim(AIJSONStr(Obj, 'calendar', PJ_CAL_STANDARD));
  if NCalName = '' then NCalName := PJ_CAL_STANDARD;
  if (NMpd <= 0) or (NMpd > 24 * 60) or (NMpw <= 0) or (NMpw > 7 * 24 * 60) then
    raise EPJFormat.Create('options: minutos por dia/semana fora da faixa');
  NNext := AIJSONInt64(Obj, 'next_task_number', 1);

  List := TFPObjectList.Create(True);
  LinkList := TFPObjectList.Create(True);
  ResList := TFPObjectList.Create(True);
  AsgList := TFPObjectList.Create(True);
  CalList := nil;
  Stack := TStringList.Create;
  Ids := TStringList.Create;
  try
    Ids.Sorted := True;
    Ids.CaseSensitive := False;
    MaxNum := 0;
    Arr := AIJSONArr(Obj, 'tasks');
    if Arr <> nil then
      for I := 0 to Arr.Count - 1 do
      begin
        if Arr.Items[I].JSONType <> jtObject then
          raise EPJFormat.CreateFmt('tarefa %d inválida', [I + 1]);
        TaskObj := TJSONObject(Arr.Items[I]);
        T := TaskFromJSON(TaskObj);
        List.Add(T);
        if Ids.IndexOf(T.Id) >= 0 then
          raise EPJFormat.CreateFmt('ID repetido no arquivo: %s', [T.Id]);
        Ids.Add(T.Id);
        { nivel pelo pai: o pai precisa ser um ancestral aberto (ordem de topicos) }
        Par := Trim(AIJSONStr(TaskObj, 'parent'));
        while (Stack.Count > 0) and not SameText(Stack[Stack.Count - 1], Par) do
          Stack.Delete(Stack.Count - 1);
        if (Par <> '') and (Stack.Count = 0) then
          raise EPJFormat.CreateFmt('%s: o pai "%s" precisa vir antes e conter a tarefa (ordem de tópicos)', [T.Id, Par]);
        T.Level := Stack.Count + 1;
        Stack.Add(T.Id);
        { o contador nunca fica abaixo do maior numero ja usado }
        Num := StrToIntDef(Copy(T.Id, 3, MaxInt), 0);
        if (Length(T.Id) > 2) and (T.Id[2] = '-') and (Num > MaxNum) then MaxNum := Num;
      end;
    if NNext <= MaxNum then NNext := MaxNum + 1;

    Arr := AIJSONArr(Obj, 'links');
    if Arr <> nil then
      for I := 0 to Arr.Count - 1 do
      begin
        if Arr.Items[I].JSONType <> jtObject then
          raise EPJFormat.CreateFmt('vínculo %d inválido', [I + 1]);
        LinkList.Add(LinkFromJSON(TJSONObject(Arr.Items[I]), I));
      end;
    for I := 0 to LinkList.Count - 1 do
      for Num := I + 1 to LinkList.Count - 1 do
        if SameText(TPJLink(LinkList[I]).FromId, TPJLink(LinkList[Num]).FromId) and
           SameText(TPJLink(LinkList[I]).ToId, TPJLink(LinkList[Num]).ToId) then
          raise EPJFormat.CreateFmt('vínculo repetido: %s -> %s',
            [TPJLink(LinkList[I]).FromId, TPJLink(LinkList[I]).ToId]);
    { calendarios: lidos antes de trocar o documento; ausentes = padrao + 24 h }
    Arr := AIJSONArr(Obj, 'calendars');
    if Arr <> nil then
    begin
      CalList := TFPObjectList.Create(True);
      for I := 0 to Arr.Count - 1 do
      begin
        if Arr.Items[I].JSONType <> jtObject then
          raise EPJFormat.CreateFmt('calendário %d inválido', [I + 1]);
        Cal := TAIWorkCalendar.Create;
        CalList.Add(Cal);
        try
          Cal.FromJSON(TJSONObject(Arr.Items[I]));
        except
          on E: EAIWorkCalendar do raise EPJFormat.Create(E.Message);
        end;
        if Trim(Cal.Name) = '' then raise EPJFormat.CreateFmt('calendário %d sem nome', [I + 1]);
        for K := 0 to CalList.Count - 2 do
          if SameText(TAIWorkCalendar(CalList[K]).Name, Cal.Name) then
            raise EPJFormat.CreateFmt('calendário repetido: %s', [Cal.Name]);
      end;
    end;

    { recursos e atribuicoes (fase 7) }
    Arr := AIJSONArr(Obj, 'resources');
    if Arr <> nil then
      for I := 0 to Arr.Count - 1 do
      begin
        if Arr.Items[I].JSONType <> jtObject then
          raise EPJFormat.CreateFmt('recurso %d inválido', [I + 1]);
        ResList.Add(ResourceFromJSON(TJSONObject(Arr.Items[I]), I));
        for K := 0 to ResList.Count - 2 do
          if SameText(TPJResource(ResList[K]).Id, TPJResource(ResList[ResList.Count - 1]).Id) then
            raise EPJFormat.CreateFmt('recurso repetido: %s', [TPJResource(ResList[K]).Id]);
      end;
    Arr := AIJSONArr(Obj, 'assignments');
    if Arr <> nil then
      for I := 0 to Arr.Count - 1 do
      begin
        if Arr.Items[I].JSONType <> jtObject then
          raise EPJFormat.CreateFmt('atribuição %d inválida', [I + 1]);
        AsgList.Add(AssignmentFromJSON(TJSONObject(Arr.Items[I]), I));
      end;

    { ciclo, tarefa inexistente ou resumo ligado a subtarefa: recusa o arquivo }
    G := BuildTaskGraphFrom(List, LinkList, GErr);
    if G = nil then raise EPJFormat.Create('vínculos inválidos: ' + GErr);
    G.Free;

    { os seis registros sao lidos a parte: se um for recusado, o documento fica como estava }
    NDecisions := TAIDecisionLog.Create;
    NReviews := TAIReviewLog.Create;
    NFeas := TAIFeasibilityLog.Create;
    NChat := TAIChatTranscript.Create;
    NSurvey := TAISurvey.Create;
    NRefs := TAIReferenceLog.Create;
    NConflicts := TAIConflictLog.Create;
    NDocs := TAIDocLog.Create;
    NApproval := TAIApprovalLog.Create;
    try
      S := 'decisions';
      try
        if (Obj.Find(S) <> nil) and not (Obj.Find(S) is TJSONArray) then
          raise EAIJSONFormat.Create('deveria ser uma lista');
        NDecisions.LoadJSON(AIJSONArr(Obj, S));
        S := 'reviews';
        if (Obj.Find(S) <> nil) and not (Obj.Find(S) is TJSONArray) then
          raise EAIJSONFormat.Create('deveria ser uma lista');
        NReviews.LoadJSON(AIJSONArr(Obj, S));
        S := 'feasibility';
        if (Obj.Find(S) <> nil) and not (Obj.Find(S) is TJSONArray) then
          raise EAIJSONFormat.Create('deveria ser uma lista');
        NFeas.LoadJSON(AIJSONArr(Obj, S));
        S := 'conversation';
        if (Obj.Find(S) <> nil) and not (Obj.Find(S) is TJSONArray) then
          raise EAIJSONFormat.Create('deveria ser uma lista');
        NChat.LoadJSON(AIJSONArr(Obj, S));
        S := 'requirements';
        if (Obj.Find(S) <> nil) and not (Obj.Find(S) is TJSONArray) then
          raise EAIJSONFormat.Create('deveria ser uma lista');
        S := 'survey';
        if (Obj.Find(S) <> nil) and not (Obj.Find(S) is TJSONObject) then
          raise EAIJSONFormat.Create('deveria ser um objeto');
        NSurvey.LoadJSON(AIJSONObj(Obj, S), AIJSONArr(Obj, 'requirements'));
        PJDefineSurvey(NSurvey);
        S := 'references';
        if (Obj.Find(S) <> nil) and not (Obj.Find(S) is TJSONArray) then
          raise EAIJSONFormat.Create('deveria ser uma lista');
        NRefs.LoadJSON(AIJSONArr(Obj, S));
        S := 'conflicts';
        if (Obj.Find(S) <> nil) and not (Obj.Find(S) is TJSONObject) then
          raise EAIJSONFormat.Create('deveria ser um objeto');
        NConflicts.LoadJSON(AIJSONObj(Obj, S));
        S := 'documents';
        if (Obj.Find(S) <> nil) and not (Obj.Find(S) is TJSONArray) then
          raise EAIJSONFormat.Create('deveria ser uma lista');
        NDocs.LoadJSON(AIJSONArr(Obj, S));
        S := 'approval';
        if (Obj.Find(S) <> nil) and not (Obj.Find(S) is TJSONObject) then
          raise EAIJSONFormat.Create('deveria ser um objeto');
        NApproval.LoadJSON(AIJSONObj(Obj, S));
        S := 'finished'; NFinAt := 0; NFinBy := '';
        if Obj.Find(S) is TJSONObject then begin NFinAt := AIJSONDate(AIJSONObj(Obj, S), 'at'); NFinBy := AIJSONStr(AIJSONObj(Obj, S), 'by'); end;
      except on E: EAIJSONFormat do raise EPJFormat.Create(S + ': ' + E.Message); end;
    except
      NDecisions.Free;
      NReviews.Free;
      NFeas.Free;
      NChat.Free;
      NSurvey.Free;
      NRefs.Free;
      NConflicts.Free;
      NDocs.Free;
      NApproval.Free;
      raise;
    end;
    P.Decisions.Free; P.Decisions := NDecisions;
    P.Reviews.Free; P.Reviews := NReviews;
    P.Feasibility.Free; P.Feasibility := NFeas;
    P.Conversation.Free; P.Conversation := NChat;
    P.Survey.Free; P.Survey := NSurvey;
    P.Refs.Free; P.Refs := NRefs;
    P.Conflicts.Free; P.Conflicts := NConflicts;
    P.Docs.Free; P.Docs := NDocs;
    P.Approval.Free; P.Approval := NApproval;

    { tudo lido sem erro: substitui o conteudo do documento }
    P.Id := NId; P.Name := NName; P.Revision := NRev; P.Author := NAuthor;
    P.ObjectiveShort := NShort; P.ObjectiveLong := NLong; P.ObjectiveScope := NScope;
    P.ObjectiveSuccess := NSuccess;
    P.StartDate := NStart; P.StatusDate := NStatus; P.ScheduleFrom := NFrom;
    P.MinutesPerDay := NMpd; P.MinutesPerWeek := NMpw;
    P.NextNumber := NNext;
    P.ProjectCalendarName := NCalName;
    P.FabricationGate := NGate; P.Mode := NMode; P.EnabledRules := NRules;
    P.CriticalSlack := NCrit;
    P.FinishedAt := NFinAt; P.FinishedBy := NFinBy;
    if CalList <> nil then P.AdoptCalendars(CalList) else P.ResetCalendars;
    P.Raw.Free;
    P.Raw := TJSONObject(Obj.Clone);
    P.AdoptTasks(List);
    P.AdoptLinks(LinkList);
    P.AdoptResources(ResList, AsgList);
  finally
    List.Free;
    LinkList.Free;
    ResList.Free;
    AsgList.Free;
    CalList.Free;
    Stack.Free;
    Ids.Free;
  end;
end;

procedure ProjectFromJSONText(P: TPJProject; const Text: string);
var O: TJSONObject;
begin
  try
    O := AIJSONParseObject(Text);
    try
      ProjectFromJSON(P, O);
    finally
      O.Free;
    end;
  except
    on E: EAIJSONFormat do raise EPJFormat.Create(E.Message);
  end;
end;

type
  TPJSaveCheck = class
    procedure Validate(const AText: string);
  end;

procedure TPJSaveCheck.Validate(const AText: string);
var Check: TPJProject;
begin
  { confere o que foi gravado antes de substituir o arquivo bom }
  Check := TPJProject.Create;
  try
    ProjectFromJSONText(Check, AText);
  finally
    Check.Free;
  end;
end;

procedure SaveProjectFile(P: TPJProject; const FileName: string);
var C: TPJSaveCheck;
begin
  C := TPJSaveCheck.Create;
  try
    AISaveTextFileAtomic(FileName, ProjectToJSONText(P), @C.Validate);
  finally
    C.Free;
  end;
  P.MarkSaved;
end;

procedure LoadProjectFile(P: TPJProject; const FileName: string);
begin
  if not FileExists(FileName) then
    raise EPJError.CreateFmt('arquivo não encontrado: %s', [FileName]);
  ProjectFromJSONText(P, AIReadTextFile(FileName));
  P.ClearHistory;
  P.MarkSaved;
end;

end.
