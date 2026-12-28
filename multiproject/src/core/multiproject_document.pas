unit multiproject_document;

{ Documento do MultiProject: objetivo, tarefas em estrutura de topicos (EAP),
  comandos com desfazer/refazer e validacao (fase 1 de multiproject/docs/TAREFA.md).

  Estrutura de topicos como no Microsoft Project: a lista de tarefas e plana,
  em ordem de exibicao, e cada tarefa tem um nivel (1 = filha do objetivo).
  O pai de uma tarefa e a tarefa anterior mais proxima com nivel - 1.
  Invariante: Level[0] = 1 e Level[i] <= Level[i-1] + 1.

  O codigo EAP e calculado (nunca gravado). O ID e estavel e nunca reaproveitado
  (PJ-T10): T-0001 para tarefas, M-0001 para marcos, mesmo contador.

  Vinculos (fase 2, PJ-G01..G07): TI/II/TT/IT com latencia, guardados no
  documento e conferidos pelo grafo (aitaskgraph, via multiproject_graph).
  Vinculo em tarefa de resumo vale para as folhas dela; o grafo expandido e
  sempre aciclico, entao ligar um resumo a propria subtarefa e recusado.

  Reuso do CHATGPT / AI Project Core: TAIUndoHistory (desfazer por fotos do
  documento em JSON), TAIDuration (duracao), TAITaskGraph (grafo). }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Contnrs, fpjson, aiprojectduration, aiundohistory, aidecisionlog, aireviewcycle, aifeasibilitylog, aitextpack, aichattranscript, aisurvey, aireferencelog, aiconflictlog, aidocversions, aiapprovallog, aitasksheet, aisha256, aitaskgraph,
  aiworkcalendar, aicpmscheduler, aitasktype, aicostmodel, multiproject_types, multiproject_lang, multiproject_survey;

const
  PJ_UNDO_LIMIT = 100;
  PJ_CAL_STANDARD = 'padrao';
  PJ_CAL_24H = '24h';

type
  TPJArtifact = record
    Path, Tool, Hash, Status, CheckMessage, CheckedAt: string;
    Size, MTime: Int64;
    { ultima execucao informada pela ferramenta (<artefato>.result.json):
      done, stopped, failed ou sent; RunAt e a data de termino informada }
    RunStatus, RunAt, RunMessage: string;
    { arquivo que uma revisao derrubou: continua guardado, mas nao vale mais }
    RevokedHash, RevokedIn: string;
    Script: string;      // o script que faz a peca, relativo ao projeto
  end;
  TPJOrigin = record
    By, Rule, Scope: string;
    Sources: TPJStrings;
  end;
  { estimativa automatica da fabricacao (fase 7.6, PJ-L08): sugestao com
    origem e data; so vira duracao quando o usuario aceita }
  TPJEstimate = record
    Minutes: Int64;                // 0 = sem estimativa
    MassG: Double;                 // filamento (MultiSlicer)
    Material: string;              // MS-MATERIAL
    Source: string;                // 'multislicer' ou 'gcode'
    FileName: string;              // relativo a pasta do projeto
    Machine: string;               // equipamento usado no calculo
    Date: string;                  // ISO 8601
    Note: string;
  end;
  TPJTask = class
  public
    Id: string;
    Name: string;
    ShortDesc: string;
    LongDesc: string;
    TechItems: TPJSpecItems;
    TechText: string;
    FuncSpec: TPJCriteria;
    Kind: TPJTaskKind;
    Process: TPJProcess;
    State: TPJTaskState;
    Mode: TPJScheduleMode;
    Duration: TAIDuration;
    { cronograma (fase 3, PJ-S01..S05, PJ-T16, PJ-C04) }
    Constraint: TAIConstraintType;
    ConstraintDate: TDateTime;
    Deadline: TDateTime;           // 0 = sem data limite
    ManualStart, ManualFinish: TDateTime;
    CalendarName: string;          // '' = calendario do projeto
    { recursos (fase 7, PJ-T24, PJ-R05) }
    Priority: Integer;             // 0..1000, padrao 500 (nivelamento)
    LevelStart: TDateTime;         // atraso do nivelamento: nao iniciar antes; 0 = sem
    { tipo de tarefa (fase 7.7, PJ-T19); TaskTypeAuto = padrao pelo tipo }
    TaskTypeAuto: Boolean;
    TaskType: TAITaskType;
    EffortDriven: Boolean;
    { custos (fase 7.5, PJ-$02) }
    FixedCost: Double;
    FixedCostAccrual: TAICostAccrual;
    Estimate: TPJEstimate;
    Artifact: TPJArtifact;
    Origin: TPJOrigin;
    Notes: string;
    Level: Integer;
    { objeto JSON lido do arquivo: preserva campos que esta versao nao conhece }
    Raw: TJSONObject;
    { ficha detalhada (MA09): as 14 partes, menos os valores de TechItems e FuncSpec }
    Sheet: TAITaskSheet;
    constructor Create;
    destructor Destroy; override;
    procedure AddTechItem(const AKey, AValue, AUnit: string);
    procedure AddCriterion(const AId, AText: string);
    function TechValue(const AKey: string): string;
  end;

  { vinculo predecessora -> sucessora (aresta do grafo) }
  TPJLink = class
  public
    FromId, ToId: string;
    LinkType: TAITaskLinkType;
    Lag: TAITaskLag;
    { a sucessora consome o arquivo da predecessora (PJ-G06) }
    Artifact: Boolean;
    Raw: TJSONObject;
    destructor Destroy; override;
  end;

  { recurso: pessoa (usuario), IA, maquina, material ou custo (PJ-R01) }
  TPJResource = class
  public
    Id: string;                    // R-001
    Name: string;
    RType: TPJResourceType;
    MaxUnits: Double;              // 1 = 100%
    CalendarName: string;          // '' = calendario do projeto
    Group: string;                 // equipe, oficina...
    Role: string;                  // funcao da pessoa (projetista, eletronica...)
    Email: string;
    MachineType: TPJMachineType;
    Equipment: string;             // nome do equipamento no cadastro do MultiCNC
    MaterialUnit: string;          // kg, m2, un
    { custos (fase 7.5, PJ-$01) }
    Rate: Double;                  // por hora de trabalho (pessoa, IA, maquina)
    PerUse: Double;                // por uso numa tarefa (preparacao)
    UnitCost: Double;              // por unidade de material
    Raw: TJSONObject;
    constructor Create;
    destructor Destroy; override;
  end;

  { atribuicao tarefa x recurso (PJ-R03) }
  TPJAssignment = class
  public
    TaskId, ResourceId: string;
    Units: Double;                 // 1 = 100% (pessoa e maquina)
    Quantity: Double;              // material
    Cost: Double;                  // recurso do tipo custo (frete, servico)
    Source: string;                // '' = usuario, 'multislicer', 'bom' (PJ-$03)
    Raw: TJSONObject;
    destructor Destroy; override;
  end;

  TPJProject = class
  private
    FTasks: TFPObjectList;
    FLinks: TFPObjectList;
    FCalendars: TFPObjectList;
    FResources: TFPObjectList;
    FAssignments: TFPObjectList;
    FLastError: string;
    FHistory: TAIUndoHistory;
    FModified: Boolean;
    FHoldTaskType: Integer;        // > 0: atribuicoes em lote, sem recalculo
    procedure ApplyUnitsChange(const ATaskId: string; AOldUnits: Double; ASetChanged: Boolean);
    procedure ScaleWorkUnits(const ATaskId: string; AFactor: Double);
    function WorkResourceSet(const ATaskId: string): string;
    function GetCalendarCount: Integer;
    function GetCalendar(I: Integer): TAIWorkCalendar;
    function GetLinkCount: Integer;
    function GetLink(I: Integer): TPJLink;
    function GetResourceCount: Integer;
    function GetResource(I: Integer): TPJResource;
    function GetAssignmentCount: Integer;
    function GetAssignment(I: Integer): TPJAssignment;
    procedure DeleteAssignmentsOf(const ATaskId, AResourceId: string);
    function IdExists(const AId: string): Boolean;
    function LevelsKeepGraph(AFirst, ALast, ADelta: Integer; out Err: string): Boolean;
    function GetCount: Integer;
    function GetTask(I: Integer): TPJTask;
    procedure RestoreSnapshot(const Snap: string);
    function SnapshotText: string;
    function FrozenText: string;
    procedure RequireIndex(I: Integer);
  public
    Id: string;
    Name: string;
    Revision: string;
    Author: string;
    ObjectiveShort: string;
    ObjectiveLong: string;
    ObjectiveScope: string;
    ObjectiveSuccess: TPJCriteria;
    StartDate: TDateTime;
    StatusDate: TDateTime;
    ScheduleFrom: TPJScheduleFrom;
    MinutesPerDay: Integer;
    MinutesPerWeek: Integer;
    NextNumber: Integer;
    ProjectCalendarName: string;
    FabricationGate: Boolean;
    Mode: TPJProjectMode;
    FinishedAt: TDateTime;         // projeto finalizado pela pessoa; 0 = ainda nao
    FinishedBy: string;
    Decisions: TAIDecisionLog;     // duvidas e decisoes (CHATGPT / AI Project Core)
    Conversation: TAIChatTranscript; // conversa com o analista (idem)
    Survey: TAISurvey;             // o que ja sabemos e os requisitos (idem); ver multiproject_survey
    Conflicts: TAIConflictLog;     // o que nao combina (idem); ver multiproject_conflicts
    Docs: TAIDocLog;               // documentacao do projeto, por versao (idem); ver multiproject_projectdoc
    Approval: TAIApprovalLog;      // quem aprova, pedidos e respostas; desfazer nao mexe nele (ver ApprovalLock)
    Refs: TAIReferenceLog;         // imagens e referencias mostradas (idem); ver multiproject_refs
    Feasibility: TAIFeasibilityLog; // pareceres de viabilidade (idem)
    Reviews: TAIReviewLog;         // revisoes em cascata (idem); ver multiproject_review
    EnabledRules: TPJStrings;
    CriticalSlack: Int64;          // minutos; critica = margem total <= limiar
    Raw: TJSONObject;
    constructor Create;
    destructor Destroy; override;
    procedure Clear;

    { --- consulta --- }
    function IndexOfId(const AId: string): Integer;
    function FindTask(const AId: string): TPJTask;
    function ParentIndex(I: Integer): Integer;
    function ParentId(I: Integer): string;
    function SubtreeEnd(I: Integer): Integer;
    function HasChildren(I: Integer): Boolean;
    function IsSummary(I: Integer): Boolean;
    function ChildIndexes(I: Integer): TPJIntArray;
    function WBS(I: Integer): string;
    function IndexOfWBS(const Code: string): Integer;
    function FormatDur(const D: TAIDuration): string;
    function ParseDur(const S: string; out D: TAIDuration; out Err: string): Boolean;

    { --- comandos (cada um e um passo de desfazer) --- }
    function NewTaskId(AKind: TPJTaskKind): string;
    function InsertTask(AtIndex: Integer; AKind: TPJTaskKind; const AName, AShort: string): TPJTask;
    function AddTask(const AParentId: string; AKind: TPJTaskKind; const AName, AShort: string): TPJTask;
    function DeleteTask(const AId: string): Boolean;
    function Indent(const AId: string): Boolean;
    function Outdent(const AId: string): Boolean;
    function MoveUp(const AId: string): Boolean;
    function MoveDown(const AId: string): Boolean;
    function SetKind(const AId: string; AKind: TPJTaskKind): Boolean;
    function SetDurationText(const AId, AText: string; out Err: string): Boolean;

    { --- vinculos (PJ-G01..G07) --- }
    function IndexOfLink(const AFromId, AToId: string): Integer;
    function AddLink(const AFromId, AToId: string; AType: TAITaskLinkType;
      const ALag: TAITaskLag; AArtifact: Boolean; out Err: string): Boolean;
    function UpdateLink(const AFromId, AToId: string; AType: TAITaskLinkType;
      const ALag: TAITaskLag; AArtifact: Boolean; out Err: string): Boolean;
    function RemoveLink(const AFromId, AToId: string): Boolean;
    { vincula a selecao em cadeia TI (Ctrl+F2 do Project) }
    function LinkChain(const AIds: array of string; out Err: string): Boolean;
    function PredecessorsText(const ATaskId: string): string;
    function SuccessorsText(const ATaskId: string): string;
    function SetPredecessorsText(const ATaskId, AText: string; out Err: string): Boolean;
    function CheckLinks(out Err: string): Boolean;

    { --- calendarios (PJ-C01..C05) --- }
    function FindCalendar(const AName: string): TAIWorkCalendar;
    function IndexOfCalendar(const AName: string): Integer;
    function ProjectCalendar: TAIWorkCalendar;
    function AddCalendar(const AName: string; ATemplate: TAIWorkCalendar = nil): TAIWorkCalendar;
    procedure ResetCalendars;
    procedure AdoptCalendars(AList: TFPObjectList);

    { --- recursos e atribuicoes (PJ-R01..R05) --- }
    function NewResourceId: string;
    function IndexOfResource(const AIdOrName: string): Integer;
    function FindResource(const AIdOrName: string): TPJResource;
    function AddResource(const AName: string; AType: TPJResourceType): TPJResource;
    function DeleteResource(const AId: string): Boolean;
    function IndexOfAssignment(const ATaskId, AResourceId: string): Integer;
    { atribui (ou muda as unidades); recusa resumo, marco e unidades invalidas }
    function Assign(const ATaskId, AResourceId: string; AUnits: Double; out Err: string): Boolean;
    function Unassign(const ATaskId, AResourceId: string): Boolean;
    function AssignmentsOfTask(const ATaskId: string): TPJIntArray;
    function AssignmentsOfResource(const AResourceId: string): TPJIntArray;
    { texto da coluna Recursos, como no Project: "Ender-3; Ana[50%]" }
    function ResourcesText(const ATaskId: string): string;
    function SetResourcesText(const ATaskId, AText: string; out Err: string): Boolean;
    function SetPriority(const ATaskId: string; APriority: Integer): Boolean;

    { --- tipo de tarefa e trabalho (fase 7.7, PJ-T19) --- }
    function EffectiveTaskType(T: TPJTask): TAITaskType;
    function IsEffortDriven(T: TPJTask): Boolean;
    { soma das unidades dos recursos de trabalho (pessoa, IA, maquina) }
    function TaskWorkUnits(const ATaskId: string): Double;
    { Trabalho = Duracao x Unidades, em minutos }
    function TaskWork(const ATaskId: string): Int64;
    function AssignmentWorkOf(A: TPJAssignment): Int64;
    { muda a duracao respeitando o tipo da tarefa (trabalho fixo ajusta unidades) }
    function SetTaskDuration(const ATaskId: string; const D: TAIDuration; out Err: string): Boolean;
    { trabalho digitado ("16h", "2d"): unidades fixas e trabalho fixo mudam a
      duracao; duracao fixa muda as unidades }
    function SetWorkText(const ATaskId, AText: string; out Err: string): Boolean;
    function SetTaskType(const ATaskId: string; AAuto: Boolean; AType: TAITaskType;
      AEffortDriven: Boolean): Boolean;
    function FormatWork(AMinutes: Int64): string;

    { --- custos (fase 7.5, PJ-$01..$03) --- }
    function AssignmentCost(A: TPJAssignment): TAICostBreakdown;
    { custo da tarefa; resumo = soma das subtarefas mais o custo fixo dele }
    function TaskCost(const ATaskId: string): TAICostBreakdown;
    function ProjectCost: TAICostBreakdown;
    function SetFixedCost(const ATaskId: string; AValue: Double; AAccrual: TAICostAccrual): Boolean;
    { quantidade de material com origem (MultiSlicer, BOM); cria ou atualiza }
    function SetMaterialQuantity(const ATaskId, AResourceId: string; AQuantity: Double;
      const ASource: string; out Err: string): Boolean;

    { --- estimativas (fase 7.6, PJ-L08) --- }
    function SetEstimate(const ATaskId: string; const E: TPJEstimate): Boolean;
    { aplica a duracao estimada e o filamento num passo de desfazer }
    function AcceptEstimate(const ATaskId: string; out Msg: string): Boolean;
    procedure ValidateResources(var Issues: TPJIssues);
    function HasLeveling: Boolean;
    procedure AdoptResources(AResources, AAssignments: TFPObjectList);

    { edicao livre de campos: BeginChange antes, EndChange depois }
    procedure BeginChange(const Desc: string);
    procedure EndChange;
    function Undo: Boolean;
    function Redo: Boolean;
    function CanUndo: Boolean;
    function CanRedo: Boolean;
    function UndoDescription: string;
    function RedoDescription: string;
    procedure ClearHistory;

    { --- validacao (PJ-T10, PJ-T13, PJ-T15) --- }
    function Validate: TPJIssues;
    { motivo do bloqueio, ou '': so o modo assistido bloqueia: duvida aberta,
      revisao em cascata nao aprovada ou escopo sem parecer viavel e aceito }
    function DecisionLock: string;
    { texto avaliado na checagem de viabilidade e o que serve de evidencia }
    function ScopeText: string;
    function EvidenceText: string;
    function FeasibilityLock: string;
    { falta saber alguma coisa, ou a pessoa ainda nao confirmou o entendimento }
    function SurveyLock: string;
    { contradicao aberta, com certeza ou confirmada pela pessoa }
    function ConflictLock: string;
    { impressao dos registros de que a documentacao nasce }
    function DocSource: string;
    { a versao mais nova foi escrita com os registros de agora }
    function DocCurrent: Boolean;
    function DocumentLock: string;
    { a aprovacao da versao confirmada mais nova da documentacao (MA08) }
    function ApprovalStatus: TAIApprovalStatus;
    { '' = dispensada ou aprovada; senao, o que falta para produzir }
    function ApprovalLock: string;
    { como ela foi aprovada ou dispensada, sempre com a forma; '' = ainda nao }
    function ApprovalText: string;
    function AddFeasibility(const AOpinion: TAIFeasibilityOpinion; out Err: string): string;
    function AddDecision(const AQuestion, AOrigin, ATaskId: string; out Err: string): string;
    function ResolveDecision(const AId, AAnswer, AEvidence, AApprovedBy: string; out Err: string): Boolean;
    function CheckOutline(out Msg: string): Boolean;

    { usado pelo leitor do arquivo (multiproject_json) }
    procedure AdoptTasks(AList: TFPObjectList);
    procedure AdoptLinks(AList: TFPObjectList);
    procedure MarkSaved;

    property Count: Integer read GetCount;
    property Tasks[I: Integer]: TPJTask read GetTask; default;
    property CalendarCount: Integer read GetCalendarCount;
    property Calendars[I: Integer]: TAIWorkCalendar read GetCalendar;
    property LinkCount: Integer read GetLinkCount;
    property Links[I: Integer]: TPJLink read GetLink;
    property ResourceCount: Integer read GetResourceCount;
    property Resources[I: Integer]: TPJResource read GetResource;
    property AssignmentCount: Integer read GetAssignmentCount;
    property Assignments[I: Integer]: TPJAssignment read GetAssignment;
    { motivo da ultima recusa de Indent/Outdent }
    property LastError: string read FLastError;
    property Modified: Boolean read FModified write FModified;
  end;

{ tipo padrao (PJ-T19): duracao fixa para tarefa de maquina, trabalho fixo
  para tarefa de pessoa; resumo e marco ficam em duracao fixa }
function PJDefaultTaskType(K: TPJTaskKind): TAITaskType;
{ recursos que entram em Trabalho = Duracao x Unidades }
function PJIsWorkResource(R: TPJResource): Boolean;

implementation

uses
  Math, multiproject_json, multiproject_graph;

{ ---------------- TPJLink ---------------- }

destructor TPJLink.Destroy;
begin
  Raw.Free;
  inherited Destroy;
end;

{ ---------------- TPJResource / TPJAssignment ---------------- }

constructor TPJResource.Create;
begin
  inherited Create;
  RType := rtPerson;
  MaxUnits := 1;
  MachineType := pmNone;
end;

destructor TPJResource.Destroy;
begin
  Raw.Free;
  inherited Destroy;
end;

destructor TPJAssignment.Destroy;
begin
  Raw.Free;
  inherited Destroy;
end;

{ ---------------- TPJTask ---------------- }

constructor TPJTask.Create;
begin
  inherited Create;
  Sheet := TAITaskSheet.Create;
  Artifact.Status := 'none'; Artifact.Size := -1; Artifact.MTime := -1;
  Kind := tkGeneral;
  Process := prNone;
  State := tsPlanned;
  Mode := smAuto;
  Duration := AIMakeDuration(AI_DEFAULT_MINUTES_PER_DAY, aduDay, False, True);
  Constraint := actASAP;
  Priority := 500;
  TaskTypeAuto := True;
  TaskType := attFixedDuration;
  EffortDriven := False;
  FixedCostAccrual := acaProrated;
  Level := 1;
end;

destructor TPJTask.Destroy;
begin
  Sheet.Free;
  Raw.Free;
  inherited Destroy;
end;

procedure TPJTask.AddTechItem(const AKey, AValue, AUnit: string);
begin
  SetLength(TechItems, Length(TechItems) + 1);
  TechItems[High(TechItems)].Key := AKey;
  TechItems[High(TechItems)].Value := AValue;
  TechItems[High(TechItems)].UnitName := AUnit;
end;

procedure TPJTask.AddCriterion(const AId, AText: string);
begin
  SetLength(FuncSpec, Length(FuncSpec) + 1);
  FuncSpec[High(FuncSpec)].Id := AId;
  FuncSpec[High(FuncSpec)].Text := AText;
  FuncSpec[High(FuncSpec)].State := csPending;
  FuncSpec[High(FuncSpec)].Evidence := '';
end;

function TPJTask.TechValue(const AKey: string): string;
var I: Integer;
begin
  for I := 0 to High(TechItems) do
    if SameText(TechItems[I].Key, AKey) then Exit(TechItems[I].Value);
  Result := '';
end;

{ ---------------- TPJProject ---------------- }

constructor TPJProject.Create;
begin
  inherited Create;
  FTasks := TFPObjectList.Create(True);
  FLinks := TFPObjectList.Create(True);
  FCalendars := TFPObjectList.Create(True);
  FResources := TFPObjectList.Create(True);
  FAssignments := TFPObjectList.Create(True);
  Decisions := TAIDecisionLog.Create;
  Reviews := TAIReviewLog.Create;
  Feasibility := TAIFeasibilityLog.Create;
  Conversation := TAIChatTranscript.Create;
  Survey := TAISurvey.Create;
  Refs := TAIReferenceLog.Create;
  Conflicts := TAIConflictLog.Create;
  Docs := TAIDocLog.Create;
  Approval := TAIApprovalLog.Create;
  FHistory := TAIUndoHistory.Create(PJ_UNDO_LIMIT);
  Clear;
end;

destructor TPJProject.Destroy;
begin
  FLinks.Free;
  FTasks.Free;
  FCalendars.Free;
  FAssignments.Free;
  FResources.Free;
  FHistory.Free;
  Decisions.Free;
  Reviews.Free;
  Feasibility.Free;
  Conversation.Free;
  Survey.Free;
  Refs.Free;
  Conflicts.Free;
  Docs.Free;
  Approval.Free;
  Raw.Free;
  inherited Destroy;
end;

procedure TPJProject.Clear;
begin
  FLinks.Clear;
  FTasks.Clear;
  FAssignments.Clear;
  FResources.Clear;
  FreeAndNil(Raw);
  Id := '';
  Name := '';
  Revision := 'A';
  Author := '';
  ObjectiveShort := '';
  ObjectiveLong := '';
  ObjectiveScope := '';
  ObjectiveSuccess := nil;
  StartDate := Date + EncodeTime(8, 0, 0, 0);
  StatusDate := 0;
  ScheduleFrom := sfStart;
  MinutesPerDay := AI_DEFAULT_MINUTES_PER_DAY;
  MinutesPerWeek := AI_DEFAULT_MINUTES_PER_WEEK;
  NextNumber := 1;
  ProjectCalendarName := PJ_CAL_STANDARD;
  FabricationGate := True;
  Mode := pmManual;
  FinishedAt := 0; FinishedBy := '';
  Decisions.Clear;
  Reviews.Clear;
  Feasibility.Clear;
  Conversation.Clear;
  Survey.Clear; PJDefineSurvey(Survey);
  Refs.Clear;
  Conflicts.Clear;
  Docs.Clear;
  Approval.Clear;
  EnabledRules := ['A01','A02','A03','A04','A05','A06','A07'];
  CriticalSlack := 0;
  ResetCalendars;
  ClearHistory;
  FModified := False;
end;

function TPJProject.GetCount: Integer;
begin
  Result := FTasks.Count;
end;

function TPJProject.GetTask(I: Integer): TPJTask;
begin
  Result := TPJTask(FTasks[I]);
end;

procedure TPJProject.RequireIndex(I: Integer);
begin
  if (I < 0) or (I >= Count) then
    raise EPJError.CreateFmt(PJT('índice de tarefa inválido: %d'), [I]);
end;

function TPJProject.IndexOfId(const AId: string): Integer;
var I: Integer;
begin
  for I := 0 to Count - 1 do
    if SameText(Tasks[I].Id, AId) then Exit(I);
  Result := -1;
end;

function TPJProject.FindTask(const AId: string): TPJTask;
var I: Integer;
begin
  I := IndexOfId(AId);
  if I < 0 then Result := nil else Result := Tasks[I];
end;

function TPJProject.ParentIndex(I: Integer): Integer;
var J: Integer;
begin
  RequireIndex(I);
  for J := I - 1 downto 0 do
    if Tasks[J].Level < Tasks[I].Level then Exit(J);
  Result := -1;
end;

function TPJProject.ParentId(I: Integer): string;
var P: Integer;
begin
  P := ParentIndex(I);
  if P < 0 then Result := '' else Result := Tasks[P].Id;
end;

function TPJProject.SubtreeEnd(I: Integer): Integer;
begin
  RequireIndex(I);
  Result := I;
  while (Result + 1 < Count) and (Tasks[Result + 1].Level > Tasks[I].Level) do
    Inc(Result);
end;

function TPJProject.HasChildren(I: Integer): Boolean;
begin
  RequireIndex(I);
  Result := (I + 1 < Count) and (Tasks[I + 1].Level > Tasks[I].Level);
end;

function TPJProject.IsSummary(I: Integer): Boolean;
begin
  Result := HasChildren(I);
end;

function TPJProject.ChildIndexes(I: Integer): TPJIntArray;
var J, E, L: Integer;
begin
  Result := nil;
  if I < 0 then
  begin
    { filhas do objetivo: nivel 1 }
    for J := 0 to Count - 1 do
      if Tasks[J].Level = 1 then
      begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := J;
      end;
    Exit;
  end;
  E := SubtreeEnd(I);
  L := Tasks[I].Level + 1;
  for J := I + 1 to E do
    if Tasks[J].Level = L then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := J;
    end;
end;

function TPJProject.WBS(I: Integer): string;
var
  Counters: array of Integer;
  J, K, L: Integer;
begin
  RequireIndex(I);
  Counters := nil;
  for J := 0 to I do
  begin
    L := Tasks[J].Level;
    if Length(Counters) < L then SetLength(Counters, L);
    Inc(Counters[L - 1]);
    for K := L to High(Counters) do Counters[K] := 0;
  end;
  Result := '';
  for K := 0 to Tasks[I].Level - 1 do
  begin
    if K > 0 then Result := Result + '.';
    Result := Result + IntToStr(Counters[K]);
  end;
end;

function TPJProject.IndexOfWBS(const Code: string): Integer;
var I: Integer;
begin
  for I := 0 to Count - 1 do
    if WBS(I) = Code then Exit(I);
  Result := -1;
end;

function TPJProject.FormatDur(const D: TAIDuration): string;
begin
  Result := AIFormatDuration(D, MinutesPerDay, MinutesPerWeek);
end;

function TPJProject.ParseDur(const S: string; out D: TAIDuration; out Err: string): Boolean;
begin
  Result := AITryParseDuration(S, MinutesPerDay, MinutesPerWeek, D, Err);
end;

{ ---------------- historico ---------------- }

{ copia do projeto como esta agora, sem as copias que ja estao dentro dele:
  senao cada revisao guardaria todas as anteriores de novo }
function TPJProject.FrozenText: string;
var O: TJSONObject; L: TJSONArray; I, N: Integer;
begin
  O := ProjectToJSON(Self);
  try
    L := O.Find('reviews') as TJSONArray;
    if L <> nil then
      for I := 0 to L.Count - 1 do
      begin
        N := L.Objects[I].IndexOfName('snapshot');
        if N >= 0 then L.Objects[I].Delete(N);
      end;
    Result := AIPackText(O.AsJSON);
  finally
    O.Free;
  end;
end;

function TPJProject.SnapshotText: string;
begin
  Result := ProjectToJSONText(Self);
end;

procedure TPJProject.RestoreSnapshot(const Snap: string);
var Keep: Boolean; HighWater: Integer; Given: TJSONObject;
begin
  { a leitura recria o documento; o historico fica intacto e nao grava fotos.
    O contador de IDs nunca volta: um ID desfeito pode ja ter dado nome a um
    arquivo (T-0008_peca.mcad) e nao pode ser entregue a outra tarefa.
    A aprovacao tambem nao volta: resposta de outra pessoa nao se desfaz, corrige-se
    com outra resposta. }
  FHistory.Suspend;
  Keep := FModified;
  HighWater := NextNumber;
  Given := Approval.ToJSON;
  try
    ProjectFromJSONText(Self, Snap);
    Approval.LoadJSON(Given);
  finally
    Given.Free;
    FHistory.Resume;
    FModified := Keep;
    if NextNumber < HighWater then NextNumber := HighWater;
  end;
end;

procedure TPJProject.BeginChange(const Desc: string);
begin
  FHistory.BeginChange(Desc, SnapshotText);
end;

procedure TPJProject.EndChange;
begin
  if FHistory.EndChange then FModified := True;
end;

function TPJProject.CanUndo: Boolean;
begin
  Result := FHistory.CanUndo;
end;

function TPJProject.CanRedo: Boolean;
begin
  Result := FHistory.CanRedo;
end;

function TPJProject.UndoDescription: string;
begin
  Result := FHistory.UndoDescription;
end;

function TPJProject.RedoDescription: string;
begin
  Result := FHistory.RedoDescription;
end;

function TPJProject.Undo: Boolean;
begin
  Result := CanUndo;
  if not Result then Exit;
  RestoreSnapshot(FHistory.Undo(SnapshotText));
  FModified := True;
end;

function TPJProject.Redo: Boolean;
begin
  Result := CanRedo;
  if not Result then Exit;
  RestoreSnapshot(FHistory.Redo(SnapshotText));
  FModified := True;
end;

procedure TPJProject.ClearHistory;
begin
  FHistory.Clear;
end;

procedure TPJProject.MarkSaved;
begin
  FModified := False;
end;

{ ---------------- comandos ---------------- }

function TPJProject.NewTaskId(AKind: TPJTaskKind): string;
var Prefix: string;
begin
  if AKind = tkMilestone then Prefix := 'M-' else Prefix := 'T-';
  { o contador nunca volta: excluir uma tarefa nao libera o numero }
  repeat
    Result := Prefix + Format('%.4d', [NextNumber]);
    Inc(NextNumber);
  until (IndexOfId('T-' + Copy(Result, 3, MaxInt)) < 0) and
        (IndexOfId('M-' + Copy(Result, 3, MaxInt)) < 0);
end;

function TPJProject.InsertTask(AtIndex: Integer; AKind: TPJTaskKind;
  const AName, AShort: string): TPJTask;
begin
  if (AtIndex < 0) or (AtIndex > Count) then
    raise EPJError.CreateFmt(PJT('posição de inserção inválida: %d'), [AtIndex]);
  BeginChange('Inserir tarefa');
  try
    Result := TPJTask.Create;
    Result.Id := NewTaskId(AKind);
    Result.Name := AName;
    Result.ShortDesc := AShort;
    Result.Kind := AKind;
    if AKind = tkMilestone then Result.Duration := AIMakeDuration(0, aduDay);
    { como no Project: a nova linha fica no nivel da linha onde entra }
    if AtIndex < Count then Result.Level := Tasks[AtIndex].Level
    else if Count > 0 then Result.Level := Tasks[Count - 1].Level
    else Result.Level := 1;
    FTasks.Insert(AtIndex, Result);
  finally
    EndChange;
  end;
end;

function TPJProject.AddTask(const AParentId: string; AKind: TPJTaskKind;
  const AName, AShort: string): TPJTask;
var P, At: Integer;
begin
  if AParentId = '' then
  begin
    Result := InsertTask(Count, AKind, AName, AShort);
    Result.Level := 1;
    Exit;
  end;
  P := IndexOfId(AParentId);
  if P < 0 then
    raise EPJError.CreateFmt(PJT('tarefa pai inexistente: %s'), [AParentId]);
  At := SubtreeEnd(P) + 1;
  BeginChange('Inserir tarefa');
  try
    Result := InsertTask(At, AKind, AName, AShort);
    Result.Level := Tasks[P].Level + 1;
  finally
    EndChange;
  end;
end;

function TPJProject.DeleteTask(const AId: string): Boolean;
var I, E, J, A, B: Integer;
begin
  I := IndexOfId(AId);
  Result := I >= 0;
  if not Result then Exit;
  E := SubtreeEnd(I);
  BeginChange('Excluir tarefa');
  try
    { os vinculos das tarefas excluidas saem junto }
    for J := FLinks.Count - 1 downto 0 do
    begin
      A := IndexOfId(Links[J].FromId);
      B := IndexOfId(Links[J].ToId);
      if ((A >= I) and (A <= E)) or ((B >= I) and (B <= E)) then FLinks.Delete(J);
    end;
    for J := FAssignments.Count - 1 downto 0 do
    begin
      A := IndexOfId(Assignments[J].TaskId);
      if (A >= I) and (A <= E) then FAssignments.Delete(J);
    end;
    for J := E downto I do FTasks.Delete(J);
  finally
    EndChange;
  end;
end;

function TPJProject.Indent(const AId: string): Boolean;
var I, E, J: Integer;
begin
  I := IndexOfId(AId);
  { so recua se a anterior estiver no mesmo nivel ou mais funda:
    a tarefa vira filha da irma anterior }
  FLastError := '';
  Result := (I > 0) and (Tasks[I].Level <= Tasks[I - 1].Level);
  if not Result then Exit;
  E := SubtreeEnd(I);
  { a nova hierarquia muda os vinculos expandidos dos resumos: confere antes }
  Result := LevelsKeepGraph(I, E, +1, FLastError);
  if not Result then Exit;
  BeginChange('Recuar tarefa');
  try
    for J := I to E do Inc(Tasks[J].Level);
  finally
    EndChange;
  end;
end;

function TPJProject.Outdent(const AId: string): Boolean;
var I, E, J: Integer;
begin
  I := IndexOfId(AId);
  FLastError := '';
  Result := (I >= 0) and (Tasks[I].Level > 1);
  if not Result then Exit;
  E := SubtreeEnd(I);
  Result := LevelsKeepGraph(I, E, -1, FLastError);
  if not Result then Exit;
  BeginChange('Avançar tarefa');
  try
    { como no Project: a subarvore sobe um nivel; as irmas seguintes passam a
      ser filhas da tarefa avancada }
    for J := I to E do Dec(Tasks[J].Level);
  finally
    EndChange;
  end;
end;

function TPJProject.MoveUp(const AId: string): Boolean;
var I, E, P, J, N: Integer;
begin
  I := IndexOfId(AId);
  Result := False;
  if I <= 0 then Exit;
  { irma anterior: primeira tarefa acima com o mesmo nivel, sem passar pelo pai }
  P := -1;
  for J := I - 1 downto 0 do
  begin
    if Tasks[J].Level < Tasks[I].Level then Break;
    if Tasks[J].Level = Tasks[I].Level then begin P := J; Break; end;
  end;
  if P < 0 then Exit;
  E := SubtreeEnd(I);
  N := E - I + 1;
  BeginChange('Mover tarefa');
  try
    { leva o bloco [I..E] para a posicao P, mantendo a ordem interna }
    FTasks.OwnsObjects := False;
    try
      for J := 0 to N - 1 do FTasks.Move(I + J, P + J);
    finally
      FTasks.OwnsObjects := True;
    end;
  finally
    EndChange;
  end;
  Result := True;
end;

function TPJProject.MoveDown(const AId: string): Boolean;
var I, N: Integer;
begin
  I := IndexOfId(AId);
  Result := False;
  if I < 0 then Exit;
  N := SubtreeEnd(I) + 1;
  if (N >= Count) or (Tasks[N].Level <> Tasks[I].Level) then Exit;
  { descer = subir a irma seguinte }
  BeginChange('Mover tarefa');
  try
    Result := MoveUp(Tasks[N].Id);
  finally
    EndChange;
  end;
end;

function TPJProject.SetKind(const AId: string; AKind: TPJTaskKind): Boolean;
var T: TPJTask;
begin
  T := FindTask(AId);
  Result := T <> nil;
  if not Result or (T.Kind = AKind) then Exit;
  BeginChange('Alterar tipo');
  try
    T.Kind := AKind;
    if AKind = tkMilestone then T.Duration := AIMakeDuration(0, aduDay);
  finally
    EndChange;
  end;
end;

function TPJProject.SetDurationText(const AId, AText: string; out Err: string): Boolean;
var T: TPJTask; D: TAIDuration;
begin
  Err := '';
  T := FindTask(AId);
  if T = nil then
  begin
    Err := Format(PJT('tarefa inexistente: %s'), [AId]);
    Exit(False);
  end;
  Result := ParseDur(AText, D, Err);
  if not Result then Exit;
  if (T.Kind = tkMilestone) and (D.Minutes <> 0) then
  begin
    Err := Format(PJT('%s é um marco: a duração deve ser zero'), [T.Id]);
    Exit(False);
  end;
  Result := SetTaskDuration(T.Id, D, Err);
end;

procedure TPJProject.AdoptLinks(AList: TFPObjectList);
var I: Integer;
begin
  FLinks.Clear;
  AList.OwnsObjects := False;
  for I := 0 to AList.Count - 1 do FLinks.Add(AList[I]);
end;

procedure TPJProject.AdoptTasks(AList: TFPObjectList);
var I: Integer;
begin
  FTasks.Clear;
  AList.OwnsObjects := False;
  for I := 0 to AList.Count - 1 do FTasks.Add(AList[I]);
end;

{ ---------------- calendarios ---------------- }

function TPJProject.GetCalendarCount: Integer;
begin
  Result := FCalendars.Count;
end;

function TPJProject.GetCalendar(I: Integer): TAIWorkCalendar;
begin
  Result := TAIWorkCalendar(FCalendars[I]);
end;

function TPJProject.IndexOfCalendar(const AName: string): Integer;
var I: Integer;
begin
  for I := 0 to CalendarCount - 1 do
    if SameText(Calendars[I].Name, AName) then Exit(I);
  Result := -1;
end;

function TPJProject.FindCalendar(const AName: string): TAIWorkCalendar;
var I: Integer;
begin
  I := IndexOfCalendar(AName);
  if I < 0 then Result := nil else Result := Calendars[I];
end;

function TPJProject.ProjectCalendar: TAIWorkCalendar;
begin
  Result := FindCalendar(ProjectCalendarName);
  if Result = nil then Result := FindCalendar(PJ_CAL_STANDARD);
  if Result = nil then
    raise EPJError.CreateFmt(PJT('calendário do projeto "%s" inexistente'), [ProjectCalendarName]);
end;

function TPJProject.AddCalendar(const AName: string; ATemplate: TAIWorkCalendar): TAIWorkCalendar;
begin
  if Trim(AName) = '' then raise EPJError.Create(PJT('calendário sem nome'));
  if IndexOfCalendar(AName) >= 0 then
    raise EPJError.CreateFmt(PJT('já existe o calendário "%s"'), [AName]);
  BeginChange('Novo calendário');
  try
    Result := TAIWorkCalendar.Create(AName);
    if ATemplate <> nil then
    begin
      Result.Assign(ATemplate);
      Result.Name := AName;
    end;
    FCalendars.Add(Result);
  finally
    EndChange;
  end;
end;

procedure TPJProject.ResetCalendars;
var C: TAIWorkCalendar; Y: Word; M, D: Word;
begin
  { Padrao (seg-sex 08-12/13-17) com feriados nacionais e 24 Horas (maquinas) }
  FCalendars.Clear;
  DecodeDate(StartDate, Y, M, D);
  C := TAIWorkCalendar.Create(PJ_CAL_STANDARD);
  C.SetStandard;
  C.AddBrazilianHolidays(Y - 1, Y + 5);
  FCalendars.Add(C);
  C := TAIWorkCalendar.Create(PJ_CAL_24H);
  C.Set24Hours;
  FCalendars.Add(C);
end;

procedure TPJProject.AdoptCalendars(AList: TFPObjectList);
var I: Integer;
begin
  FCalendars.Clear;
  AList.OwnsObjects := False;
  for I := 0 to AList.Count - 1 do FCalendars.Add(AList[I]);
end;

{ ---------------- vinculos ---------------- }

{ ---------------- recursos e atribuicoes ---------------- }

function TPJProject.GetResourceCount: Integer;
begin
  Result := FResources.Count;
end;

function TPJProject.GetResource(I: Integer): TPJResource;
begin
  Result := TPJResource(FResources[I]);
end;

function TPJProject.GetAssignmentCount: Integer;
begin
  Result := FAssignments.Count;
end;

function TPJProject.GetAssignment(I: Integer): TPJAssignment;
begin
  Result := TPJAssignment(FAssignments[I]);
end;

function TPJProject.NewResourceId: string;
var N: Integer;
begin
  N := FResources.Count + 1;
  repeat
    Result := Format('R-%.3d', [N]);
    Inc(N);
  until IndexOfResource(Result) < 0;
end;

function TPJProject.IndexOfResource(const AIdOrName: string): Integer;
var I: Integer;
begin
  for I := 0 to FResources.Count - 1 do
    if SameText(Resources[I].Id, Trim(AIdOrName)) then Exit(I);
  for I := 0 to FResources.Count - 1 do
    if SameText(Resources[I].Name, Trim(AIdOrName)) then Exit(I);
  Result := -1;
end;

function TPJProject.FindResource(const AIdOrName: string): TPJResource;
var I: Integer;
begin
  I := IndexOfResource(AIdOrName);
  if I < 0 then Result := nil else Result := Resources[I];
end;

function TPJProject.AddResource(const AName: string; AType: TPJResourceType): TPJResource;
begin
  if Trim(AName) = '' then raise EPJError.Create(PJT('recurso sem nome'));
  if IndexOfResource(AName) >= 0 then
    raise EPJError.CreateFmt(PJT('já existe um recurso "%s"'), [AName]);
  BeginChange('Inserir recurso');
  try
    Result := TPJResource.Create;
    Result.Id := NewResourceId;
    Result.Name := Trim(AName);
    Result.RType := AType;
    if AType in [rtMaterial, rtCost] then Result.MaxUnits := 0;
    if AType = rtMachine then Result.CalendarName := PJ_CAL_24H;
    FResources.Add(Result);
  finally
    EndChange;
  end;
end;

procedure TPJProject.DeleteAssignmentsOf(const ATaskId, AResourceId: string);
var J: Integer;
begin
  for J := FAssignments.Count - 1 downto 0 do
    if ((ATaskId <> '') and SameText(Assignments[J].TaskId, ATaskId)) or
       ((AResourceId <> '') and SameText(Assignments[J].ResourceId, AResourceId)) then
      FAssignments.Delete(J);
end;

function TPJProject.DeleteResource(const AId: string): Boolean;
var I: Integer;
begin
  I := IndexOfResource(AId);
  Result := I >= 0;
  if not Result then Exit;
  BeginChange('Excluir recurso');
  try
    DeleteAssignmentsOf('', Resources[I].Id);
    FResources.Delete(I);
  finally
    EndChange;
  end;
end;

function TPJProject.IndexOfAssignment(const ATaskId, AResourceId: string): Integer;
var I: Integer;
begin
  for I := 0 to FAssignments.Count - 1 do
    if SameText(Assignments[I].TaskId, ATaskId) and SameText(Assignments[I].ResourceId, AResourceId) then
      Exit(I);
  Result := -1;
end;

function TPJProject.Assign(const ATaskId, AResourceId: string; AUnits: Double; out Err: string): Boolean;
var T, R, A: Integer; X: TPJAssignment; OldUnits: Double; IsNew: Boolean;
begin
  Err := '';
  T := IndexOfId(ATaskId);
  R := IndexOfResource(AResourceId);
  if T < 0 then Err := Format(PJT('tarefa inexistente: %s'), [ATaskId])
  else if R < 0 then Err := Format(PJT('recurso inexistente: %s'), [AResourceId])
  else if HasChildren(T) then
    Err := Format(PJT('%s é um resumo: atribua o recurso nas subtarefas'), [ATaskId])
  else if AUnits < 0 then
    Err := Format(PJT('%s: valor negativo'), [Resources[R].Name])
  else if (AUnits <= 0) and not (Resources[R].RType in [rtMaterial, rtCost]) then
    Err := Format(PJT('%s: unidades devem ser maiores que zero'), [Resources[R].Name])
  else if (AUnits > 100) and PJIsWorkResource(Resources[R]) then
    Err := Format(PJT('%s: %.0f%% é demais'), [Resources[R].Name, AUnits * 100]);
  Result := Err = '';
  if not Result then Exit;
  BeginChange('Atribuir recurso');
  try
    OldUnits := TaskWorkUnits(Tasks[T].Id);
    A := IndexOfAssignment(Tasks[T].Id, Resources[R].Id);
    IsNew := A < 0;
    if not IsNew then X := Assignments[A]
    else
    begin
      X := TPJAssignment.Create;
      X.TaskId := Tasks[T].Id;
      X.ResourceId := Resources[R].Id;
      FAssignments.Add(X);
    end;
    case Resources[R].RType of
      rtMaterial:
        begin
          X.Quantity := AUnits;
          X.Units := 0;
          X.Source := '';             // valor digitado pelo usuario
        end;
      rtCost:
        begin
          X.Cost := AUnits;
          X.Units := 0;
        end;
    else
      X.Units := AUnits;
    end;
    if PJIsWorkResource(Resources[R]) then
      ApplyUnitsChange(Tasks[T].Id, OldUnits, IsNew);
  finally
    EndChange;
  end;
end;

function TPJProject.Unassign(const ATaskId, AResourceId: string): Boolean;
var A, R: Integer; OldUnits: Double;
begin
  R := IndexOfResource(AResourceId);
  if R < 0 then Exit(False);
  A := IndexOfAssignment(ATaskId, Resources[R].Id);
  Result := A >= 0;
  if not Result then Exit;
  BeginChange('Remover atribuição');
  try
    OldUnits := TaskWorkUnits(ATaskId);
    FAssignments.Delete(A);
    if PJIsWorkResource(Resources[R]) then ApplyUnitsChange(ATaskId, OldUnits, True);
  finally
    EndChange;
  end;
end;

function TPJProject.AssignmentsOfTask(const ATaskId: string): TPJIntArray;
var I: Integer;
begin
  Result := nil;
  for I := 0 to FAssignments.Count - 1 do
    if SameText(Assignments[I].TaskId, ATaskId) then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := I;
    end;
end;

function TPJProject.AssignmentsOfResource(const AResourceId: string): TPJIntArray;
var I: Integer;
begin
  Result := nil;
  for I := 0 to FAssignments.Count - 1 do
    if SameText(Assignments[I].ResourceId, AResourceId) then
      begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := I;
    end;
end;

function UnitsText(U: Double): string;
begin
  Result := IntToStr(Round(U * 100)) + '%';
end;

function TPJProject.ResourcesText(const ATaskId: string): string;
var A, R: Integer; X: TPJAssignment; S: string;
begin
  Result := '';
  for A in AssignmentsOfTask(ATaskId) do
  begin
    X := Assignments[A];
    R := IndexOfResource(X.ResourceId);
    if R < 0 then S := X.ResourceId else S := Resources[R].Name;
    if (R >= 0) and (Resources[R].RType = rtMaterial) then
      S := S + '[' + FloatToStr(X.Quantity) + ' ' + Resources[R].MaterialUnit + ']'
    else if (R >= 0) and (Resources[R].RType = rtCost) then
      S := S + '[' + AIFormatMoney(X.Cost) + ']'
    else if Abs(X.Units - 1) > 1E-6 then
      S := S + '[' + UnitsText(X.Units) + ']';
    if Result <> '' then Result := Result + '; ';
    Result := Result + Trim(S);
  end;
end;

function TPJProject.SetResourcesText(const ATaskId, AText: string; out Err: string): Boolean;
var
  Parts: TStringList;
  I, P, Q, R: Integer;
  Item, NamePart, Inner: string;
  U: Double;
  Ids: array of string;
  Units: array of Double;
  FS: TFormatSettings;
  OldUnits: Double;
  OldSet: string;
  OldQty, OldSrc: TStringList;
  Depth: Integer;
begin
  Err := '';
  if IndexOfId(ATaskId) < 0 then begin Err := Format(PJT('tarefa inexistente: %s'), [ATaskId]); Exit(False); end;
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  Ids := nil; Units := nil;
  Parts := TStringList.Create;
  try
    { ";" ou "," separam os recursos, mas nao dentro dos colchetes
      ("Frete[R$ 1.250,00]", "PETG[0,12 kg]") }
    Item := '';
    Depth := 0;
    for I := 1 to Length(AText) do
    begin
      if AText[I] = '[' then Inc(Depth)
      else if (AText[I] = ']') and (Depth > 0) then Dec(Depth);
      if (AText[I] in [';', ',']) and (Depth = 0) then
      begin
        Parts.Add(Item);
        Item := '';
      end
      else
        Item := Item + AText[I];
    end;
    Parts.Add(Item);
    for I := 0 to Parts.Count - 1 do
    begin
      Item := Trim(Parts[I]);
      if Item = '' then Continue;
      U := 1;
      P := Pos('[', Item);
      if P > 0 then
      begin
        Q := Pos(']', Item);
        if Q < P then begin Err := Format(PJT('"%s": feche o colchete, ex.: Ana[50%%]'), [Item]); Exit(False); end;
        NamePart := Trim(Copy(Item, 1, P - 1));
        R := IndexOfResource(NamePart);
        Inner := Trim(Copy(Item, P + 1, Q - P - 1));
        if (R >= 0) and (Resources[R].RType = rtCost) then
        begin
          { recurso de custo: valor em dinheiro ("150", "R$ 1.250,00") }
          if not AITryParseMoney(Inner, U) or (U < 0) then
          begin
            Err := Format(PJT('"%s": valor inválido'), [Item]);
            Exit(False);
          end;
        end
        else
        begin
          Inner := Trim(StringReplace(Inner, '%', '', []));
          if Pos(' ', Inner) > 0 then Inner := Copy(Inner, 1, Pos(' ', Inner) - 1);   // "0.4 kg"
          if not TryStrToFloat(StringReplace(Inner, ',', '.', []), U, FS) then
          begin
            Err := Format(PJT('"%s": unidades inválidas'), [Item]);
            Exit(False);
          end;
          if (R >= 0) and PJIsWorkResource(Resources[R]) then U := U / 100;
        end;
      end
      else
      begin
        NamePart := Item;
        R := IndexOfResource(NamePart);
      end;
      if R < 0 then
      begin
        Err := Format(PJT('recurso "%s" não existe: cadastre na etapa 4 Recursos'), [NamePart]);
        Exit(False);
      end;
      SetLength(Ids, Length(Ids) + 1); Ids[High(Ids)] := Resources[R].Id;
      SetLength(Units, Length(Units) + 1); Units[High(Units)] := U;
    end;
  finally
    Parts.Free;
  end;
  BeginChange('Recursos da tarefa');
  try
    OldUnits := TaskWorkUnits(ATaskId);
    OldSet := WorkResourceSet(ATaskId);
    { origem do material (MultiSlicer, BOM) fica se a quantidade nao mudou }
    OldQty := TStringList.Create;
    OldSrc := TStringList.Create;
    try
      for I in AssignmentsOfTask(ATaskId) do
        if Assignments[I].Source <> '' then
        begin
          OldQty.Values[Assignments[I].ResourceId] := FloatToStr(Assignments[I].Quantity, FS);
          OldSrc.Values[Assignments[I].ResourceId] := Assignments[I].Source;
        end;
      DeleteAssignmentsOf(ATaskId, '');
      Inc(FHoldTaskType);
      try
        for I := 0 to High(Ids) do
          if not Assign(ATaskId, Ids[I], Units[I], Err) then
          begin
            Result := False;
            Exit;
          end;
      finally
        Dec(FHoldTaskType);
      end;
      for I in AssignmentsOfTask(ATaskId) do
        if (OldSrc.Values[Assignments[I].ResourceId] <> '') and
           (OldQty.Values[Assignments[I].ResourceId] = FloatToStr(Assignments[I].Quantity, FS)) then
          Assignments[I].Source := OldSrc.Values[Assignments[I].ResourceId];
    finally
      OldQty.Free;
      OldSrc.Free;
    end;
    ApplyUnitsChange(ATaskId, OldUnits, OldSet <> WorkResourceSet(ATaskId));
    Result := True;
  finally
    EndChange;
    if Err <> '' then Undo;
  end;
end;

function TPJProject.SetPriority(const ATaskId: string; APriority: Integer): Boolean;
var T: TPJTask;
begin
  T := FindTask(ATaskId);
  Result := (T <> nil) and (APriority >= 0) and (APriority <= 1000);
  if not Result or (T.Priority = APriority) then Exit;
  BeginChange('Prioridade');
  try
    T.Priority := APriority;
  finally
    EndChange;
  end;
end;

{ ---------------- tipo de tarefa e trabalho (fase 7.7) ---------------- }

function PJDefaultTaskType(K: TPJTaskKind): TAITaskType;
begin
  if (K in [tkSummary, tkMilestone]) or (MachineTypesFor(K) <> []) then
    Result := attFixedDuration
  else
    Result := attFixedWork;
end;

function PJIsWorkResource(R: TPJResource): Boolean;
begin
  Result := (R <> nil) and (R.RType in [rtPerson, rtAI, rtMachine]);
end;

function TPJProject.EffectiveTaskType(T: TPJTask): TAITaskType;
begin
  if T.TaskTypeAuto then Result := PJDefaultTaskType(T.Kind) else Result := T.TaskType;
end;

function TPJProject.IsEffortDriven(T: TPJTask): Boolean;
begin
  Result := AIIsEffortDriven(EffectiveTaskType(T), T.EffortDriven);
end;

function TPJProject.TaskWorkUnits(const ATaskId: string): Double;
var A: Integer;
begin
  Result := 0;
  for A in AssignmentsOfTask(ATaskId) do
    if PJIsWorkResource(FindResource(Assignments[A].ResourceId)) then
      Result := Result + Assignments[A].Units;
end;

function TPJProject.TaskWork(const ATaskId: string): Int64;
var I: Integer;
begin
  I := IndexOfId(ATaskId);
  if (I < 0) or HasChildren(I) then
  begin
    Result := 0;
    if I >= 0 then
      for I in ChildIndexes(I) do Result := Result + TaskWork(Tasks[I].Id);
    Exit;
  end;
  Result := AIWorkOf(Tasks[I].Duration.Minutes, TaskWorkUnits(ATaskId));
end;

function TPJProject.AssignmentWorkOf(A: TPJAssignment): Int64;
var T: TPJTask;
begin
  T := FindTask(A.TaskId);
  if (T = nil) or not PJIsWorkResource(FindResource(A.ResourceId)) then Exit(0);
  Result := AIWorkOf(T.Duration.Minutes, A.Units);
end;

function TPJProject.WorkResourceSet(const ATaskId: string): string;
var A: Integer; L: TStringList;
begin
  L := TStringList.Create;
  try
    L.Sorted := True;
    for A in AssignmentsOfTask(ATaskId) do
      if PJIsWorkResource(FindResource(Assignments[A].ResourceId)) then
        L.Add(UpperCase(Assignments[A].ResourceId));
    Result := L.CommaText;
  finally
    L.Free;
  end;
end;

procedure TPJProject.ScaleWorkUnits(const ATaskId: string; AFactor: Double);
var A: Integer;
begin
  if Abs(AFactor - 1) < 1E-9 then Exit;
  for A in AssignmentsOfTask(ATaskId) do
    if PJIsWorkResource(FindResource(Assignments[A].ResourceId)) then
      Assignments[A].Units := Max(AI_MIN_UNITS, Assignments[A].Units * AFactor);
end;

procedure TPJProject.ApplyUnitsChange(const ATaskId: string; AOldUnits: Double; ASetChanged: Boolean);
var T: TPJTask; R: TAITaskTypeResult;
begin
  if FHoldTaskType > 0 then Exit;
  T := FindTask(ATaskId);
  if (T = nil) or (T.Kind = tkMilestone) or (T.Mode = smManual) then Exit;
  R := AIOnUnitsChange(EffectiveTaskType(T), T.EffortDriven, ASetChanged,
    T.Duration.Minutes, AOldUnits, TaskWorkUnits(ATaskId));
  if not R.Ok then Exit;
  T.Duration.Minutes := R.Duration;
  ScaleWorkUnits(ATaskId, R.UnitScale);
end;

function TPJProject.SetTaskDuration(const ATaskId: string; const D: TAIDuration; out Err: string): Boolean;
var T: TPJTask; R: TAITaskTypeResult; Units: Double;
begin
  Err := '';
  T := FindTask(ATaskId);
  if T = nil then begin Err := Format(PJT('tarefa inexistente: %s'), [ATaskId]); Exit(False); end;
  if (T.Kind = tkMilestone) and (D.Minutes <> 0) then
  begin
    Err := Format(PJT('%s é um marco: a duração deve ser zero'), [T.Id]);
    Exit(False);
  end;
  if AISameDuration(T.Duration, D) then Exit(True);
  Units := TaskWorkUnits(ATaskId);
  R := AIOnDurationChange(EffectiveTaskType(T), T.Duration.Minutes, D.Minutes, Units);
  if not R.Ok then begin Err := T.Id + ': ' + R.Error; Exit(False); end;
  BeginChange('Alterar duração');
  try
    T.Duration := D;
    ScaleWorkUnits(ATaskId, R.UnitScale);
  finally
    EndChange;
  end;
  Result := True;
end;

function TPJProject.FormatWork(AMinutes: Int64): string;
begin
  Result := AIFormatDuration(AIMakeDuration(AMinutes, aduHour), MinutesPerDay, MinutesPerWeek);
end;

function TPJProject.SetWorkText(const ATaskId, AText: string; out Err: string): Boolean;
var
  T: TPJTask;
  D: TAIDuration;
  R: TAITaskTypeResult;
  S: string;
begin
  Err := '';
  T := FindTask(ATaskId);
  if T = nil then begin Err := Format(PJT('tarefa inexistente: %s'), [ATaskId]); Exit(False); end;
  if HasChildren(IndexOfId(ATaskId)) then
  begin
    Err := Format(PJT('%s é um resumo: o trabalho é a soma das subtarefas'), [T.Id]);
    Exit(False);
  end;
  S := Trim(AText);
  { trabalho sem unidade e em horas (como no Project) }
  if (S <> '') and (S[Length(S)] in ['0'..'9']) then S := S + 'h';
  if not ParseDur(S, D, Err) then Exit(False);
  if D.Elapsed then begin Err := PJT('trabalho não pode ser decorrido'); Exit(False); end;
  R := AIOnWorkChange(EffectiveTaskType(T), T.Duration.Minutes, TaskWorkUnits(ATaskId), D.Minutes);
  if not R.Ok then begin Err := T.Id + ': ' + R.Error; Exit(False); end;
  BeginChange('Alterar trabalho');
  try
    T.Duration.Minutes := R.Duration;
    ScaleWorkUnits(ATaskId, R.UnitScale);
  finally
    EndChange;
  end;
  Result := True;
end;

function TPJProject.SetTaskType(const ATaskId: string; AAuto: Boolean; AType: TAITaskType;
  AEffortDriven: Boolean): Boolean;
var T: TPJTask;
begin
  T := FindTask(ATaskId);
  Result := T <> nil;
  if not Result then Exit;
  if (T.TaskTypeAuto = AAuto) and (AAuto or (T.TaskType = AType)) and
     (T.EffortDriven = AEffortDriven) then Exit;
  BeginChange('Tipo de tarefa');
  try
    T.TaskTypeAuto := AAuto;
    if AAuto then T.TaskType := PJDefaultTaskType(T.Kind) else T.TaskType := AType;
    T.EffortDriven := AEffortDriven;
  finally
    EndChange;
  end;
end;

{ ---------------- custos (fase 7.5) ---------------- }

function TPJProject.AssignmentCost(A: TPJAssignment): TAICostBreakdown;
var R: TPJResource;
begin
  AIClearCost(Result);
  R := FindResource(A.ResourceId);
  if R = nil then Exit;
  case R.RType of
    rtMaterial: Result.Material := AIMaterialCost(A.Quantity, R.UnitCost);
    rtCost: Result.Resource := Max(0, A.Cost);
  else
    Result.Work := AIWorkCost(AssignmentWorkOf(A), R.Rate);
  end;
  if R.RType <> rtCost then Result.PerUse := Max(0, R.PerUse);
end;

function TPJProject.TaskCost(const ATaskId: string): TAICostBreakdown;
var I, A, C: Integer;
begin
  AIClearCost(Result);
  I := IndexOfId(ATaskId);
  if I < 0 then Exit;
  if Tasks[I].State = tsCancelled then Exit;
  if HasChildren(I) then
    for C in ChildIndexes(I) do AIAddCost(Result, TaskCost(Tasks[C].Id))
  else
    for A in AssignmentsOfTask(ATaskId) do AIAddCost(Result, AssignmentCost(Assignments[A]));
  Result.Fixed := Result.Fixed + Max(0, Tasks[I].FixedCost);
end;

function TPJProject.ProjectCost: TAICostBreakdown;
var I: Integer;
begin
  AIClearCost(Result);
  for I := 0 to Count - 1 do
    if Tasks[I].Level = 1 then AIAddCost(Result, TaskCost(Tasks[I].Id));
end;

function TPJProject.SetFixedCost(const ATaskId: string; AValue: Double; AAccrual: TAICostAccrual): Boolean;
var T: TPJTask;
begin
  T := FindTask(ATaskId);
  Result := (T <> nil) and (AValue >= 0);
  if not Result then Exit;
  if (Abs(T.FixedCost - AValue) < 0.005) and (T.FixedCostAccrual = AAccrual) then Exit;
  BeginChange('Custo fixo');
  try
    T.FixedCost := AValue;
    T.FixedCostAccrual := AAccrual;
  finally
    EndChange;
  end;
end;

function TPJProject.SetMaterialQuantity(const ATaskId, AResourceId: string; AQuantity: Double;
  const ASource: string; out Err: string): Boolean;
var R, A: Integer;
begin
  R := IndexOfResource(AResourceId);
  if (R >= 0) and (Resources[R].RType <> rtMaterial) then
  begin
    Err := Format(PJT('%s não é material'), [Resources[R].Name]);
    Exit(False);
  end;
  BeginChange('Material da tarefa');
  try
    Result := Assign(ATaskId, AResourceId, AQuantity, Err);
    if Result then
    begin
      A := IndexOfAssignment(ATaskId, Resources[R].Id);
      if A >= 0 then Assignments[A].Source := ASource;
    end;
  finally
    EndChange;
  end;
end;

{ ---------------- estimativas (fase 7.6) ---------------- }

function TPJProject.SetEstimate(const ATaskId: string; const E: TPJEstimate): Boolean;
var T: TPJTask;
begin
  T := FindTask(ATaskId);
  Result := T <> nil;
  if not Result then Exit;
  BeginChange('Estimativa da fabricação');
  try
    T.Estimate := E;
  finally
    EndChange;
  end;
end;

{ material ja atribuido medido em massa (kg ou g); senao, o de mesmo nome do filamento }
function FindFilament(P: TPJProject; T: TPJTask; out Factor: Double): TPJResource;
var A, I: Integer; R: TPJResource;

  function MassFactor(const U: string): Double;
  begin
    if SameText(Trim(U), 'kg') then Result := 0.001
    else if SameText(Trim(U), 'g') then Result := 1
    else Result := 0;
  end;

begin
  Result := nil;
  Factor := 0;
  for A in P.AssignmentsOfTask(T.Id) do
  begin
    R := P.FindResource(P.Assignments[A].ResourceId);
    if (R <> nil) and (R.RType = rtMaterial) and (MassFactor(R.MaterialUnit) > 0) then
    begin
      Factor := MassFactor(R.MaterialUnit);
      Exit(R);
    end;
  end;
  if T.Estimate.Material = '' then Exit;
  for I := 0 to P.ResourceCount - 1 do
  begin
    R := P.Resources[I];
    if (R.RType = rtMaterial) and (MassFactor(R.MaterialUnit) > 0) and
       ((Pos(UpperCase(T.Estimate.Material), UpperCase(R.Name)) > 0) or
        (Pos(UpperCase(R.Name), UpperCase(T.Estimate.Material)) > 0)) then
    begin
      Factor := MassFactor(R.MaterialUnit);
      Exit(R);
    end;
  end;
end;

function TPJProject.AcceptEstimate(const ATaskId: string; out Msg: string): Boolean;
var
  T: TPJTask;
  D: TAIDuration;
  R: TPJResource;
  Factor: Double;
  Err: string;
begin
  Msg := '';
  T := FindTask(ATaskId);
  if (T = nil) or (T.Estimate.Minutes <= 0) then
  begin
    Msg := PJT('Sem estimativa para aplicar');
    Exit(False);
  end;
  D := T.Duration;
  D.Minutes := T.Estimate.Minutes;
  D.Estimated := False;
  if D.Minutes < MinutesPerDay then D.DisplayUnit := aduHour;
  BeginChange('Aplicar estimativa');
  try
    Result := SetTaskDuration(T.Id, D, Err);
    if not Result then begin Msg := Err; Exit; end;
    Msg := Format(PJT('Duração %s'), [FormatDur(T.Duration)]);
    if T.Estimate.MassG > 0 then
    begin
      R := FindFilament(Self, T, Factor);
      if R = nil then
        Msg := Msg + Format(PJT('; %.0f g de filamento: cadastre o material (kg ou g) para lançar o custo'),
          [T.Estimate.MassG])
      else if SetMaterialQuantity(T.Id, R.Id, T.Estimate.MassG * Factor, T.Estimate.Source, Err) then
        Msg := Msg + Format('; %s %s %s', [FloatToStrF(T.Estimate.MassG * Factor, ffGeneral, 4, 0),
          R.MaterialUnit, R.Name])
      else
        Msg := Msg + '; ' + Err;
    end;
  finally
    EndChange;
  end;
end;

function TPJProject.HasLeveling: Boolean;
var I: Integer;
begin
  for I := 0 to Count - 1 do
    if Tasks[I].LevelStart > 0 then Exit(True);
  Result := False;
end;

procedure TPJProject.AdoptResources(AResources, AAssignments: TFPObjectList);
var I: Integer;
begin
  FAssignments.Clear;
  FResources.Clear;
  AResources.OwnsObjects := False;
  for I := 0 to AResources.Count - 1 do FResources.Add(AResources[I]);
  AAssignments.OwnsObjects := False;
  for I := 0 to AAssignments.Count - 1 do FAssignments.Add(AAssignments[I]);
end;

function TPJProject.GetLinkCount: Integer;
begin
  Result := FLinks.Count;
end;

function TPJProject.GetLink(I: Integer): TPJLink;
begin
  Result := TPJLink(FLinks[I]);
end;

function TPJProject.IdExists(const AId: string): Boolean;
begin
  Result := IndexOfId(Trim(AId)) >= 0;
end;

function TPJProject.IndexOfLink(const AFromId, AToId: string): Integer;
var I: Integer;
begin
  for I := 0 to LinkCount - 1 do
    if SameText(Links[I].FromId, AFromId) and SameText(Links[I].ToId, AToId) then Exit(I);
  Result := -1;
end;

function TPJProject.CheckLinks(out Err: string): Boolean;
var G: TAITaskGraph;
begin
  G := BuildTaskGraph(Self, Err);
  Result := G <> nil;
  G.Free;
end;

function TPJProject.LevelsKeepGraph(AFirst, ALast, ADelta: Integer; out Err: string): Boolean;
var J: Integer;
begin
  Err := '';
  if LinkCount = 0 then Exit(True);
  for J := AFirst to ALast do Inc(Tasks[J].Level, ADelta);
  try
    Result := CheckLinks(Err);
  finally
    for J := AFirst to ALast do Dec(Tasks[J].Level, ADelta);
  end;
  if not Result then Err := Format(PJT('a mudança de nível deixaria um vínculo inválido: %s'), [Err]);
end;

function TPJProject.AddLink(const AFromId, AToId: string; AType: TAITaskLinkType;
  const ALag: TAITaskLag; AArtifact: Boolean; out Err: string): Boolean;
var L: TPJLink;
begin
  Err := '';
  Result := False;
  if not IdExists(AFromId) then begin Err := Format(PJT('tarefa inexistente: %s'), [AFromId]); Exit; end;
  if not IdExists(AToId) then begin Err := Format(PJT('tarefa inexistente: %s'), [AToId]); Exit; end;
  if SameText(AFromId, AToId) then
  begin
    Err := Format(PJT('%s não pode depender de si mesma'), [AFromId]);
    Exit;
  end;
  if IndexOfLink(AFromId, AToId) >= 0 then
  begin
    Err := Format(PJT('já existe vínculo de %s para %s'), [AFromId, AToId]);
    Exit;
  end;
  L := TPJLink.Create;
  L.FromId := FindTask(AFromId).Id;
  L.ToId := FindTask(AToId).Id;
  L.LinkType := AType;
  L.Lag := ALag;
  L.Artifact := AArtifact;
  { experimenta no grafo antes de entrar no historico }
  FLinks.Add(L);
  if not CheckLinks(Err) then
  begin
    FLinks.Delete(FLinks.Count - 1);
    Exit;
  end;
  FLinks.OwnsObjects := False;
  FLinks.Delete(FLinks.Count - 1);
  FLinks.OwnsObjects := True;
  BeginChange('Vincular tarefas');
  try
    FLinks.Add(L);
  finally
    EndChange;
  end;
  Result := True;
end;

function TPJProject.UpdateLink(const AFromId, AToId: string; AType: TAITaskLinkType;
  const ALag: TAITaskLag; AArtifact: Boolean; out Err: string): Boolean;
var I: Integer; L: TPJLink;
begin
  Err := '';
  I := IndexOfLink(AFromId, AToId);
  if I < 0 then
  begin
    Err := Format(PJT('não há vínculo de %s para %s'), [AFromId, AToId]);
    Exit(False);
  end;
  L := Links[I];
  if (L.LinkType = AType) and AISameLag(L.Lag, ALag) and (L.Artifact = AArtifact) then Exit(True);
  { tipo e latencia nao mudam a estrutura do grafo: nao ha ciclo novo }
  BeginChange('Alterar vínculo');
  try
    L.LinkType := AType;
    L.Lag := ALag;
    L.Artifact := AArtifact;
  finally
    EndChange;
  end;
  Result := True;
end;

function TPJProject.RemoveLink(const AFromId, AToId: string): Boolean;
var I: Integer;
begin
  I := IndexOfLink(AFromId, AToId);
  Result := I >= 0;
  if not Result then Exit;
  BeginChange('Desvincular tarefas');
  try
    FLinks.Delete(I);
  finally
    EndChange;
  end;
end;

function TPJProject.LinkChain(const AIds: array of string; out Err: string): Boolean;
var I: Integer; Keep: Integer;
begin
  Err := '';
  Result := True;
  if Length(AIds) < 2 then Exit;
  Keep := FLinks.Count;
  BeginChange('Vincular tarefas');
  try
    for I := 1 to High(AIds) do
      if IndexOfLink(AIds[I - 1], AIds[I]) < 0 then
        if not AddLink(AIds[I - 1], AIds[I], atlFS, AINoLag, False, Err) then
        begin
          { desfaz os vinculos que ja entraram nesta cadeia }
          while FLinks.Count > Keep do FLinks.Delete(FLinks.Count - 1);
          Result := False;
          Break;
        end;
  finally
    EndChange;
  end;
end;

function TPJProject.PredecessorsText(const ATaskId: string): string;
var I: Integer; Item: TAIPredecessorItem;
begin
  Result := '';
  for I := 0 to LinkCount - 1 do
    if SameText(Links[I].ToId, ATaskId) then
    begin
      Item.Id := Links[I].FromId;
      Item.LinkType := Links[I].LinkType;
      Item.Lag := Links[I].Lag;
      if Result <> '' then Result := Result + ';';
      Result := Result + AIFormatPredecessor(Item, MinutesPerDay, MinutesPerWeek);
    end;
end;

function TPJProject.SuccessorsText(const ATaskId: string): string;
var I: Integer; Item: TAIPredecessorItem;
begin
  Result := '';
  for I := 0 to LinkCount - 1 do
    if SameText(Links[I].FromId, ATaskId) then
    begin
      Item.Id := Links[I].ToId;
      Item.LinkType := Links[I].LinkType;
      Item.Lag := Links[I].Lag;
      if Result <> '' then Result := Result + ';';
      Result := Result + AIFormatPredecessor(Item, MinutesPerDay, MinutesPerWeek);
    end;
end;

function TPJProject.SetPredecessorsText(const ATaskId, AText: string; out Err: string): Boolean;
var
  Items: TAIPredecessorItems;
  T: TPJTask;
  Old, New_: TFPObjectList;
  I, J: Integer;
  L, Prev: TPJLink;
begin
  Result := False;
  T := FindTask(ATaskId);
  if T = nil then begin Err := Format(PJT('tarefa inexistente: %s'), [ATaskId]); Exit; end;
  if not AITryParsePredecessors(AText, MinutesPerDay, MinutesPerWeek, @IdExists, Items, Err) then
  begin
    Err := T.Id + ': ' + Err;
    Exit;
  end;
  for I := 0 to High(Items) do
    if SameText(Items[I].Id, T.Id) then
    begin
      Err := Format(PJT('%s não pode depender de si mesma'), [T.Id]);
      Exit;
    end;
  { monta a lista nova: vinculos de outras tarefas + as predecessoras digitadas,
    mantendo "entrega artefato" e campos desconhecidos dos vinculos que ja existiam }
  Old := FLinks;
  New_ := TFPObjectList.Create(True);
  try
    for I := 0 to Old.Count - 1 do
      if not SameText(TPJLink(Old[I]).ToId, T.Id) then
      begin
        L := TPJLink.Create;
        Prev := TPJLink(Old[I]);
        L.FromId := Prev.FromId; L.ToId := Prev.ToId; L.LinkType := Prev.LinkType;
        L.Lag := Prev.Lag; L.Artifact := Prev.Artifact;
        if Prev.Raw <> nil then L.Raw := TJSONObject(Prev.Raw.Clone);
        New_.Add(L);
      end;
    for I := 0 to High(Items) do
    begin
      L := TPJLink.Create;
      L.FromId := FindTask(Items[I].Id).Id;
      L.ToId := T.Id;
      L.LinkType := Items[I].LinkType;
      L.Lag := Items[I].Lag;
      J := IndexOfLink(L.FromId, T.Id);
      if J >= 0 then
      begin
        L.Artifact := Links[J].Artifact;
        if Links[J].Raw <> nil then L.Raw := TJSONObject(Links[J].Raw.Clone);
      end;
      New_.Add(L);
    end;
    FLinks := New_;
    try
      Result := CheckLinks(Err);
    finally
      FLinks := Old;
    end;
    if not Result then Exit;
    BeginChange('Alterar predecessoras');
    try
      FLinks.Clear;
      New_.OwnsObjects := False;
      for I := 0 to New_.Count - 1 do FLinks.Add(New_[I]);
    finally
      EndChange;
    end;
  finally
    New_.Free;
  end;
end;

{ ---------------- validacao ---------------- }

function TPJProject.CheckOutline(out Msg: string): Boolean;
var I: Integer;
begin
  Msg := '';
  for I := 0 to Count - 1 do
  begin
    if (I = 0) and (Tasks[I].Level <> 1) then
    begin
      Msg := Format(PJT('%s: a primeira tarefa deve estar no nível 1'), [Tasks[I].Id]);
      Exit(False);
    end;
    if Tasks[I].Level < 1 then
    begin
      Msg := Format(PJT('%s: nível inválido %d'), [Tasks[I].Id, Tasks[I].Level]);
      Exit(False);
    end;
    if (I > 0) and (Tasks[I].Level > Tasks[I - 1].Level + 1) then
    begin
      Msg := Format(PJT('%s: nível %d depois de %s no nível %d'),
        [Tasks[I].Id, Tasks[I].Level, Tasks[I - 1].Id, Tasks[I - 1].Level]);
      Exit(False);
    end;
  end;
  Result := True;
end;

function TPJProject.DecisionLock: string;
begin
  Result := '';
  if Mode <> pmAssisted then Exit;
  if (Decisions.OpenCount = 0) and (Reviews.ActiveIndex >= 0) then
    Exit(Format(PJT('Projeto assistido parado na revisão %s. Confira as atividades e aprove.'), [Reviews[Reviews.ActiveIndex].Id]));
  if Decisions.OpenCount > 0 then
    Result := Format(PJT('Projeto assistido parado por dúvida aberta (%s). Responda na conversa.'), [Decisions.OpenIds])
  else
  begin
    { faltando resposta, primeiro ela; com tudo respondido, o que nao combina }
    if not Survey.Complete then Result := SurveyLock;
    if Result = '' then Result := ConflictLock;
    if Result = '' then Result := SurveyLock;
    if Result = '' then Result := FeasibilityLock;
    if Result = '' then Result := DocumentLock;
    if Result = '' then Result := ApprovalLock;
  end;
end;

{ textos crus, sem data nem idioma: abrir em outro idioma nao envelhece a
  documentacao }
function TPJProject.DocSource: string;
var S: string; I, K: Integer;

  procedure Put(const A: array of string);
  var T: string;
  begin
    for T in A do S := S + IntToStr(Length(T)) + ':' + T;
    S := S + #10;
  end;

begin
  S := '';
  Put(['name', Name, ScopeText]);
  for I := 0 to Survey.Count - 1 do
    if Survey.Resolved(I) then Put(['item', Survey[I].Id, IntToStr(Ord(Survey[I].State)), Survey[I].Value, Survey[I].Basis]);
  for I := 0 to Survey.RequirementCount - 1 do
    if Survey.InForce(I) then Put(['req', Survey.Requirements[I].Id, Survey.Requirements[I].Text, Survey.Requirements[I].Check]);
  Put(['answers', EvidenceText]);
  for I := 0 to Refs.Count - 1 do
    if Refs[I].State <> arsShown then
      Put(['ref', Refs[I].Id, IntToStr(Ord(Refs[I].State)), Refs[I].Title, Refs[I].Note, Refs[I].Hash]);
  for I := 0 to Conflicts.Count - 1 do
    if Conflicts[I].State in [acsResolved, acsDismissed] then
      Put(['conflict', Conflicts[I].Id, IntToStr(Ord(Conflicts[I].State)), Conflicts[I].Reason, Conflicts[I].Resolution]);
  K := Feasibility.Current(ScopeText);
  if K >= 0 then Put(['feasibility', Feasibility[K].Id, Feasibility[K].Reasons, Feasibility[K].Limits]);
  { pessoa entra e sai do projeto sem mudar o que vai ser feito }
  for I := 0 to ResourceCount - 1 do
    if Resources[I].RType in [rtMachine, rtMaterial] then Put(['resource', Resources[I].Name]);
  Result := AISha256Text(S);
end;

function TPJProject.DocCurrent: Boolean;
begin
  Result := (Docs.Last >= 0) and (Docs[Docs.Last].Source = DocSource);
end;

function TPJProject.DocumentLock: string;
var I: Integer;
begin
  Result := '';
  if Mode <> pmAssisted then Exit;
  if Docs.Count = 0 then
  begin
    { projeto que ja produzia antes de existir a documentacao segue como estava }
    for I := 0 to Count - 1 do if Tasks[I].State in [tsInProgress, tsReview, tsDone] then Exit;
    Exit(PJT('Projeto assistido parado: falta a documentação do projeto. Peça na conversa.'));
  end;
  if not DocCurrent then
  begin
    I := Docs[Docs.Last].Number;
    if Docs[Docs.Last].State = adsDraft then Exit(Format(PJT('O projeto mudou depois da versão %d da documentação. Falta escrever de novo.'), [I]));
    Exit(Format(PJT('O projeto mudou depois da versão %d da documentação. Falta escrever a versão %d.'), [I, I + 1]));
  end;
  if Docs[Docs.Last].State = adsDraft then
    Result := Format(PJT('Falta você ler e confirmar a versão %d da documentação.'), [Docs[Docs.Last].Number]);
end;

function TPJProject.ApprovalStatus: TAIApprovalStatus;
begin
  if Docs.Last < 0 then Result := Approval.Status(0, '')
  else Result := Approval.Status(Docs[Docs.Last].Number, Docs[Docs.Last].Print);
end;

function TPJProject.ApprovalLock: string;
var S: TAIApprovalStatus; N: Integer;
begin
  Result := '';
  { sem documentacao so passa o projeto que ja produzia antes dela existir }
  if (Mode <> pmAssisted) or (Docs.Count = 0) then Exit;
  S := ApprovalStatus; N := Docs[Docs.Last].Number;
  case S.State of
    aasUnset: Result := PJT('Falta dizer se este projeto precisa de aprovação.');
    aasNoApprover: Result := PJT('Falta dizer quem aprova este projeto.');
    aasNoRequest: Result := Format(PJT('Falta pedir a aprovação da versão %d.'), [N]);
    aasExpired: Result := Format(PJT('A aprovação valia para a versão %d. Falta pedir a da versão %d.'), [S.Previous, N]);
    aasWaiting: Result := Format(PJT('Aguardando a aprovação de %s. A produção começa depois.'), [AIApproverNames(S.Missing)]);
    aasRejected:
      if Approval.Answers[S.Blocking].Decision = aadChanges then
        Result := Format(PJT('%s pediu mudança na versão %d'), [Approval.Answers[S.Blocking].Name, N]) + ': ' + Approval.Answers[S.Blocking].Reason
      else Result := Format(PJT('%s recusou a versão %d'), [Approval.Answers[S.Blocking].Name, N]) + ': ' + Approval.Answers[S.Blocking].Reason;
  end;
end;

function TPJProject.ApprovalText: string;
var S: TAIApprovalStatus; I, K: Integer; T: string;
begin
  Result := '';
  if (Mode <> pmAssisted) or (Docs.Count = 0) then Exit;
  S := ApprovalStatus;
  if S.State = aasWaived then
  begin
    for I := 0 to Approval.EventCount - 1 do
      if (Approval.Events[I].Kind = 'need') and (Approval.Events[I].ToText = 'no') then Result := Format(PJT('Aprovação dispensada por %s.'), [Approval.Events[I].By]);
    Exit;
  end;
  if S.State <> aasApproved then Exit;
  if S.Carried then Exit(Format(PJT('A aprovação da versão %d continua valendo, pela regra do projeto.'), [S.Previous]));
  T := '';
  for K in S.Answers do
  begin
    if (K < 0) or (Approval.Answers[K].Decision <> aadApproved) then Continue;
    if T <> '' then T := T + '; ';
    if Approval.Answers[K].Form = aafDirect then T := T + Format(PJT('%s, no sistema'), [Approval.Answers[K].Name])
    else T := T + Format(PJT('%s, informado por %s'), [Approval.Answers[K].Name, Approval.Answers[K].By]);
  end;
  Result := Format(PJT('Versão %d aprovada: %s.'), [Docs[Docs.Last].Number, T]);
end;

function TPJProject.ScopeText: string;
var I: Integer;
begin
  Result := Trim(ObjectiveShort);
  if Trim(ObjectiveLong) <> '' then Result := Result + #10 + Trim(ObjectiveLong);
  if Trim(ObjectiveScope) <> '' then Result := Result + #10 + 'Escopo: ' + Trim(ObjectiveScope);
  for I := 0 to High(ObjectiveSuccess) do
    Result := Result + #10 + 'Critério: ' + Trim(ObjectiveSuccess[I].Text);
  Result := Trim(Result);
end;

function TPJProject.EvidenceText: string;
var I: Integer;
begin
  Result := '';
  for I := 0 to Decisions.Count - 1 do
    if Decisions[I].State = adsResolved then
      Result := Result + Decisions[I].Id + ' ' + Decisions[I].Question + ' = ' + Decisions[I].Answer +
        ' (' + Decisions[I].Evidence + ')' + #10;
end;

function TPJProject.ConflictLock: string;
begin
  Result := '';
  if (Mode = pmAssisted) and (Conflicts.BlockingCount > 0) then
    Result := Format(PJT('Projeto assistido parado: duas coisas não combinam (%s). Resolva na conversa.'), [Conflicts[Conflicts.FirstOpen].Id]);
end;

function TPJProject.SurveyLock: string;
var I: Integer;
begin
  Result := '';
  if (Mode <> pmAssisted) or Survey.Confirmed then Exit;
  I := Survey.FirstOpen;
  if I >= 0 then Result := Format(PJT('Projeto assistido parado: falta saber "%s". Continue a conversa com o analista.'), [PJTopicText(Survey[I])])
  else Result := PJT('Projeto assistido parado: falta você confirmar o entendimento, na conversa.');
end;

function TPJProject.FeasibilityLock: string;
var I: Integer;
begin
  Result := '';
  if (Mode <> pmAssisted) or Feasibility.Cleared(ScopeText) then Exit;
  I := Feasibility.Current(ScopeText);
  if I >= 0 then
  begin
    if Feasibility[I].Verdict = afvUnviable then
      Result := Format(PJT('Escopo atual inviável (%s). Escolha uma alternativa, na conversa.'), [Feasibility[I].Id])
    else
      Result := Format(PJT('Viabilidade indeterminada (%s). Responda o que falta e avalie de novo, na conversa.'), [Feasibility[I].Id]);
  end
  else if Feasibility.Count > 0 then
    Result := PJT('O objetivo mudou depois da checagem de viabilidade. Avalie de novo, na conversa.')
  else
    Result := PJT('Projeto assistido parado: falta a checagem de viabilidade, na conversa.');
end;

function TPJProject.AddFeasibility(const AOpinion: TAIFeasibilityOpinion; out Err: string): string;
begin
  BeginChange('Checar viabilidade');
  try
    Result := Feasibility.Add(AOpinion, ScopeText, EvidenceText, Now, Err);
  finally
    EndChange;
  end;
end;

function TPJProject.AddDecision(const AQuestion, AOrigin, ATaskId: string; out Err: string): string;
begin
  Result := '';
  Err := '';
  if (ATaskId <> '') and (FindTask(ATaskId) = nil) then
  begin
    Err := Format(PJT('tarefa inexistente: %s'), [ATaskId]);
    Exit;
  end;
  BeginChange('Registrar dúvida');
  try
    Result := Decisions.Add(AQuestion, AOrigin, ATaskId, Now, Err);
  finally
    EndChange;
  end;
end;

function TPJProject.ResolveDecision(const AId, AAnswer, AEvidence, AApprovedBy: string;
  out Err: string): Boolean;
var I, Old: Integer; Work: Boolean; NewRev, Frozen: string;
begin
  { a versao anterior e a de antes da resposta, com a duvida ainda aberta }
  Frozen := '';
  if (Mode = pmAssisted) and (Decisions.OpenCount = 1) then Frozen := FrozenText;
  BeginChange('Resolver dúvida');
  try
    Result := Decisions.Resolve(AId, AAnswer, AEvidence, AApprovedBy, Now, Err);
    { assistido: respondida a ultima duvida, tudo e conferido desde a primeira
      tarefa. Uma revisao em andamento e substituida: a conferencia recomeca. }
    if Result and (Mode = pmAssisted) and (Decisions.OpenCount = 0) then
    begin
      Work := False;
      for I := 0 to Count - 1 do
        if not (Tasks[I].State in [tsSuggested, tsCancelled]) then Work := True;
      if Work then
      begin
        NewRev := AINextRevision(Revision);
        Old := Reviews.ActiveIndex;
        Reviews.Start(AId, Revision, NewRev, Now, Frozen);
        Revision := NewRev;
        { o que ja estava decidido volta como proposta: a pessoa ve e confirma. Vale
          tambem o de antes, que ela ainda nao tinha reconfirmado }
        if Old >= 0 then
          for I := 0 to High(Reviews[Old].Proposals) do
            if Reviews[Old].Proposals[I].Decision <> ardNone then Reviews.Propose(Reviews[Old].Proposals[I]);
        if Old >= 0 then
          for I := 0 to High(Reviews[Old].Items) do Reviews.Propose(Reviews[Old].Items[I]);
      end;
    end;
  finally
    EndChange;
  end;
end;

function TPJProject.Validate: TPJIssues;
var
  I, J: Integer;
  T: TPJTask;
  Msg: string;
  Ids: TStringList;
begin
  Result := nil;
  if IndexOfCalendar(ProjectCalendarName) < 0 then
    AddIssue(Result, '', svError, Format(PJT('calendário do projeto "%s" inexistente'), [ProjectCalendarName]));
  if Trim(ObjectiveShort) = '' then
    AddIssue(Result, '', svWarning, PJT('o objetivo não tem descrição curta'));
  for I := 0 to Decisions.Count - 1 do
    if Decisions[I].State = adsOpen then
      AddIssue(Result, Decisions[I].Ref, svWarning, Format(PJT('dúvida aberta %s: %s'), [Decisions[I].Id, Decisions[I].Question]));
  if not CheckOutline(Msg) then
    AddIssue(Result, '', svError, Format(PJT('estrutura de tópicos inválida: %s'), [Msg]));
  Ids := TStringList.Create;
  try
    Ids.Sorted := True;
    Ids.CaseSensitive := False;
    for I := 0 to Count - 1 do
    begin
      T := Tasks[I];
      if Trim(T.Id) = '' then
        AddIssue(Result, '', svError, Format(PJT('linha %d sem ID'), [I + 1]))
      else if Ids.IndexOf(T.Id) >= 0 then
        AddIssue(Result, T.Id, svError, Format(PJT('ID repetido: %s'), [T.Id]))
      else
        Ids.Add(T.Id);
      if Trim(T.Name) = '' then
        AddIssue(Result, T.Id, svError, Format(PJT('%s: a tarefa precisa de um nome'), [T.Id]));
      if Trim(T.ShortDesc) = '' then
        AddIssue(Result, T.Id, svError, Format(PJT('%s: a tarefa precisa de uma descrição curta'), [T.Id]));
      if (T.Kind = tkMilestone) and (T.Duration.Minutes <> 0) then
        AddIssue(Result, T.Id, svError, Format(PJT('%s: marco com duração diferente de zero'), [T.Id]));
      if T.Duration.Minutes < 0 then
        AddIssue(Result, T.Id, svError, Format(PJT('%s: duração negativa'), [T.Id]));
      if HasChildren(I) and not (T.Kind in [tkSummary, tkGeneral]) then
        AddIssue(Result, T.Id, svWarning, Format(PJT('%s tem subtarefas e tipo "%s"; tarefas com subtarefas são resumos'),
          [T.Id, KindCaption(T.Kind)]))
      else if (T.Kind = tkSummary) and not HasChildren(I) then
        AddIssue(Result, T.Id, svWarning, Format(PJT('%s: resumo sem subtarefas'), [T.Id]));
      if (T.CalendarName <> '') and (IndexOfCalendar(T.CalendarName) < 0) then
        AddIssue(Result, T.Id, svError, Format(PJT('%s usa o calendário inexistente "%s"'), [T.Id, T.CalendarName]));
      if (T.Constraint in [actSNET, actSNLT, actFNET, actFNLT, actMSO, actMFO]) and (T.ConstraintDate = 0) then
        AddIssue(Result, T.Id, svError, Format(PJT('%s: restrição %s sem data'), [T.Id, AIConstraintCode(T.Constraint)]));
      if (T.Mode = smManual) and (T.ManualStart = 0) then
        AddIssue(Result, T.Id, svWarning, Format(PJT('%s: tarefa manual sem data de início'), [T.Id]));
      if (T.Kind = tkPart) and (T.Process = prNone) then
        AddIssue(Result, T.Id, svWarning, Format(PJT('%s: peça sem processo de fabricação definido'), [T.Id]));
      for J := 0 to High(T.FuncSpec) do
        if Trim(T.FuncSpec[J].Text) = '' then
          AddIssue(Result, T.Id, svWarning, Format(PJT('%s: critério de aceite %d vazio'), [T.Id, J + 1]));
    end;
  finally
    Ids.Free;
  end;
  if not CheckLinks(Msg) then
    AddIssue(Result, '', svError, Format(PJT('vínculos inválidos: %s'), [Msg]));
  ValidateResources(Result);
end;

procedure TPJProject.ValidateResources(var Issues: TPJIssues);
var
  I, J, R, Machines: Integer;
  Res: TPJResource;
  X: TPJAssignment;
  T: TPJTask;
  Need: TPJMachineTypes;
begin
  for I := 0 to ResourceCount - 1 do
  begin
    Res := Resources[I];
    if Trim(Res.Name) = '' then
      AddIssue(Issues, '', svError, Format(PJT('%s: recurso sem nome'), [Res.Id]));
    for J := 0 to I - 1 do
      if SameText(Resources[J].Name, Res.Name) then
        AddIssue(Issues, '', svError, Format(PJT('recursos %s e %s com o mesmo nome "%s"'), [Resources[J].Id, Res.Id, Res.Name]));
    if Res.MaxUnits < 0 then
      AddIssue(Issues, '', svError, Format(PJT('%s: unidades máximas negativas'), [Res.Name]));
    if (Res.CalendarName <> '') and (IndexOfCalendar(Res.CalendarName) < 0) then
      AddIssue(Issues, '', svError, Format(PJT('%s usa o calendário inexistente "%s"'), [Res.Name, Res.CalendarName]));
    if (Res.RType = rtMachine) and (Res.MachineType = pmNone) then
      AddIssue(Issues, '', svWarning, Format(PJT('%s: máquina sem tipo (router, laser, impressora 3D, torno)'), [Res.Name]));
  end;
  for I := 0 to AssignmentCount - 1 do
  begin
    X := Assignments[I];
    if IndexOfId(X.TaskId) < 0 then
      AddIssue(Issues, '', svError, Format(PJT('atribuição de %s para a tarefa inexistente %s'), [X.ResourceId, X.TaskId]))
    else if IndexOfResource(X.ResourceId) < 0 then
      AddIssue(Issues, X.TaskId, svError, Format(PJT('%s usa o recurso inexistente %s'), [X.TaskId, X.ResourceId]))
    else if HasChildren(IndexOfId(X.TaskId)) then
      AddIssue(Issues, X.TaskId, svWarning, Format(PJT('%s é um resumo com recurso (%s): atribua nas subtarefas'),
        [X.TaskId, FindResource(X.ResourceId).Name]));
  end;
  { compatibilidade maquina x tipo de tarefa (PJ-R03) }
  for I := 0 to Count - 1 do
  begin
    T := Tasks[I];
    if HasChildren(I) or (T.State = tsCancelled) then Continue;
    Need := MachineTypesFor(T.Kind);
    Machines := 0;
    for J in AssignmentsOfTask(T.Id) do
    begin
      R := IndexOfResource(Assignments[J].ResourceId);
      if (R < 0) or (Resources[R].RType <> rtMachine) then Continue;
      Inc(Machines);
      if Need = [] then
        AddIssue(Issues, T.Id, svWarning, Format(PJT('%s (%s) não usa máquina, mas tem %s atribuída'),
          [T.Id, KindCaption(T.Kind), Resources[R].Name]))
      else if not (Resources[R].MachineType in Need) then
        AddIssue(Issues, T.Id, svError, Format(PJT('%s (%s) precisa de %s, mas %s e %s'),
          [T.Id, KindCaption(T.Kind), MachineTypesCaption(Need), Resources[R].Name,
           MachineTypeCaption(Resources[R].MachineType)]));
    end;
    if (Need <> []) and (Machines = 0) and (ResourceCount > 0) then
      AddIssue(Issues, T.Id, svWarning, Format(PJT('%s (%s) sem máquina atribuída: escolha %s'),
        [T.Id, KindCaption(T.Kind), MachineTypesCaption(Need)]));
  end;
end;

end.
