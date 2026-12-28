unit multiproject_agents;

{ O trabalho entregue a outro programa (MA11). Sem tela.

  Um TPJAgentJob por tarefa, refeito a partir dos arquivos da pasta
  "<artefato>.agent" (multisuite_agentmsg): fechar o MultiProject ou o programa
  que executa nao perde o andamento.

  Regras garantidas aqui:
  - so parte com a ficha liberada e o projeto sem trava;
  - a pergunta e procurada nos registros. Com certeza, responde e cita a origem;
    sem certeza vira duvida, e o projeto inteiro para;
  - duvida aberta para tambem os outros que estavam trabalhando;
  - a ficha so muda por aqui, e nunca pelo agente;
  - o resultado e conferido de novo: SHA-256 do arquivo no disco e cada medida
    contra a ficha do projeto. O que o agente diz sobre o pedido nao conta;
  - aceitar e da pessoa. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Contnrs, fpjson, aidecisionlog, aiquantity, aitasksheet, multisuite_agentmsg,
  multiproject_types, multiproject_document, multiproject_lang, multiproject_records;

type
  TPJJobState = (
    jsOpening,       // pedido gravado, programa ainda nao respondeu
    jsWorking,
    jsAsking,        // espera a pessoa
    jsAnswered,      // respondida; falta o projeto voltar a andar para ela seguir
    jsStopped,       // parado pela pessoa ou por duvida de outra tarefa
    jsFell,          // fechou ou parou de dar sinal no meio
    jsMute,          // abriu e nunca respondeu: versao sem agente
    jsDone,          // resultado para a pessoa ver
    jsAccepted);

  TPJJobNote = record      // resposta dada sozinho
    QuestionId, Question, Answer, Ref, Text: string;
    Reopened: Boolean;     // a pessoa clicou em Corrigir
  end;

  TPJJobQuestion = record
    Id, Text, Part, Why, Subject: string;
    Options: TAIDecisionOptions;
  end;

  TPJMeasureState = (msOk, msOut, msMissing, msUnsure);
  TPJMeasure = record
    Name, Asked, Got: string;
    State: TPJMeasureState;
    Exact: Boolean;        // a ficha nao da tolerancia: tem de ser igual
  end;
  TPJMeasures = array of TPJMeasure;

  TPJJobResult = record
    Present: Boolean;
    Measures: TPJMeasures; // as que estao fora primeiro
    Differences, Problems: TPJStrings;   // o que o agente disse; o que impede de aceitar
    Primary, PrimaryHash, Image: string;
  end;

  TPJAgentJob = class
  public
    TaskId, App, Artifact, RequestId, Reason: string;
    State: TPJJobState;
    Step, Steps: Integer;
    Doing: string;
    Notes: array of TPJJobNote;
    Question: TPJJobQuestion;      // a ultima feita
    Result: TPJJobResult;
    Started: QWord;                // quando este programa mandou abrir; 0 = nao foi agora
    Box: TSuiteAgentBox;
    Raw: TJSONObject;              // o ultimo task_result
    destructor Destroy; override;
    function Busy: Boolean;
  end;

  TPJLaunchAgent = function(T: TPJTask; const AArtifact: string; out AErr: string): Boolean of object;

  TPJAgentDesk = class
  private
    FDoc: TPJProject;
    FFile: string;
    FJobs: TObjectList;
    function GetCount: Integer;
    function GetJob(I: Integer): TPJAgentJob;
    function Attach(T: TPJTask; const AArtifact, AApp: string): TPJAgentJob;
    procedure Take(J: TPJAgentJob; M: TSuiteAgentMessage; AReplay: Boolean);
    function Read(J: TPJAgentJob; AReplay: Boolean): Boolean;
    function AnswerAlone(J: TPJAgentJob; T: TPJTask): Boolean;
    procedure AskPerson(J: TPJAgentJob; T: TPJTask; const AFound: TPJRecords);
    function SendAnswer(J: TPJAgentJob; T: TPJTask; const AText, AOrigin, AKind: string): Boolean;
    function Request(J: TPJAgentJob; T: TPJTask; const AAdjust: string; out AErr: string): Boolean;
    function DoubtOf(J: TPJAgentJob): Integer;
    function SheetJSON(T: TPJTask): TJSONObject;
    procedure StopOthers(AExcept: TPJAgentJob; const AReason: string);
  public
    OnLaunch: TPJLaunchAgent;
    Touched: Boolean;              // o projeto mudou, e nao so o andamento; quem le apaga
    { quanto esperar o programa abrir e dizer a primeira coisa }
    OpenMs: Integer;
    SilentMs: Integer;
    constructor Create(ADoc: TPJProject);
    destructor Destroy; override;
    { outro projeto, ou o mesmo salvo noutro lugar: refaz tudo pelos arquivos }
    procedure Open(const AProjectFile: string);
    { le o que chegou e age. True = algo mudou }
    function Poll: Boolean;
    function Find(const ATaskId: string): TPJAgentJob;
    { '' = pode ser entregue a um agente agora }
    function CannotStart(T: TPJTask): string;
    function Start(T: TPJTask; const AArtifact: string; out AErr: string): Boolean;
    { abre o programa de novo, no mesmo pedido }
    function Resume(J: TPJAgentJob; out AErr: string): Boolean;
    { pedido novo; AAdjust = o que a pessoa quer diferente }
    function Again(J: TPJAgentJob; const AAdjust: string; out AErr: string): Boolean;
    function Stop(J: TPJAgentJob; const AReason: string; out AErr: string): Boolean;
    { a resposta automatica nao serve: vira duvida }
    function Reopen(J: TPJAgentJob; ANote: Integer; out AErr: string): Boolean;
    { AReason: por que aceita com medida fora ou diferenca; vazio quando nao ha }
    function Accept(J: TPJAgentJob; const AWho, AReason: string; out AErr: string): Boolean;
    { ha medida fora, nao medida ou diferenca declarada }
    function Differs(J: TPJAgentJob): Boolean;
    { quem fez a pergunta desta duvida; nil = nenhum agente }
    function JobOfDoubt(const AId: string): TPJAgentJob;
    { algum trabalho espera sinal: vale a pena olhar a pasta }
    function Watching: Boolean;
    property ProjectFile: string read FFile;
    property Count: Integer read GetCount;
    property Jobs[I: Integer]: TPJAgentJob read GetJob; default;
  end;

const
  PJ_SAVE_FIRST = 'Salve o projeto primeiro.';

{ confere uma medida: pedido, unidade e tolerancia da ficha contra o que foi medido }
function PJCheckMeasure(const AName, AValue, AUnit, ATolerance, AGot, AGotUnit: string): TPJMeasure;
{ "±0,3 mm", "+0,15/+0,10 mm", "-0,1": limites em torno do valor, em mm quando ha unidade }
function PJTolerance(const S, AUnit: string; out ALow, AHigh: Double): Boolean;

implementation

uses
  StrUtils, aisha256, multiproject_states, multiproject_sheet, multiproject_kinds, multiproject_checks, multiproject_artifacts, multiproject_taskctx;

procedure Put(var L: TPJStrings; const S: string);
begin
  SetLength(L, Length(L) + 1); L[High(L)] := S;
end;

destructor TPJAgentJob.Destroy;
begin
  Box.Free; Raw.Free;
  inherited Destroy;
end;

function TPJAgentJob.Busy: Boolean;
begin
  Result := State in [jsOpening, jsWorking];
end;

{ ---------------- medidas ---------------- }

function PJTolerance(const S, AUnit: string; out ALow, AHigh: Double): Boolean;
var T, U: string; L: TStringArray; V: array of Double; Q: TAIQuantities; I, Sign: Integer; Both: Boolean;
begin
  Result := False; ALow := 0; AHigh := 0; V := nil;
  T := Trim(StringReplace(S, 'mais ou menos', '±', [rfIgnoreCase]));
  T := StringReplace(T, '+/-', '±', [rfReplaceAll]); T := StringReplace(T, '−', '-', [rfReplaceAll]);
  if T = '' then Exit;
  { a unidade pode vir so no fim, valendo para os dois }
  U := AUnit; I := Length(T); while (I > 0) and not (T[I] in ['0'..'9']) do Dec(I);
  if Trim(Copy(T, I + 1, MaxInt)) <> '' then U := Trim(Copy(T, I + 1, MaxInt));
  T := Trim(Copy(T, 1, I)); Both := Pos('±', T) > 0; T := Trim(StringReplace(T, '±', '', [rfReplaceAll]));
  L := T.Split(['/']);
  if (Length(L) > 2) or (Both and (Length(L) > 1)) then Exit;
  for T in L do
  begin
    Sign := 1; I := 1;
    if (Trim(T) <> '') and (Trim(T)[1] in ['+', '-']) then begin if Trim(T)[1] = '-' then Sign := -1; I := 2; end
    { "+0,1/0": o zero nao precisa de sinal }
    else if not Both and ((Length(L) < 2) or (Trim(StringReplace(StringReplace(T, '0', '', [rfReplaceAll]), ',', '', [])) <> '')) then Exit;
    Q := AIFindQuantities(Trim(Copy(Trim(T), I, MaxInt)) + ' ' + U);
    if (Length(Q) <> 1) or not Q[0].Exact then Exit;
    SetLength(V, Length(V) + 1); V[High(V)] := Sign * Q[0].Low;
  end;
  if Both then begin ALow := -V[0]; AHigh := V[0]; end
  else if Length(V) = 1 then begin if V[0] < 0 then ALow := V[0] else AHigh := V[0]; end
  else begin ALow := V[0]; AHigh := V[1]; if ALow > AHigh then begin ALow := V[1]; AHigh := V[0]; end; end;
  Result := True;
end;

function PJCheckMeasure(const AName, AValue, AUnit, ATolerance, AGot, AGotUnit: string): TPJMeasure;
var A, B: TAIQuantities; Lo, Hi, X: Double; I: Integer; Ok: Boolean;
const
  { a conta do programa de desenho arredonda; abaixo disto e o mesmo numero }
  NOISE = 1E-3;
begin
  Result := Default(TPJMeasure); Result.Name := AName; Result.State := msUnsure;
  Result.Asked := Trim(AValue + ' ' + AUnit); if Trim(ATolerance) <> '' then Result.Asked := Result.Asked + ' (' + Trim(ATolerance) + ')';
  Result.Got := Trim(AGot + ' ' + AGotUnit);
  if Result.Got = '' then begin Result.State := msMissing; Exit; end;
  A := AIFindQuantities(Trim(AValue + ' ' + AUnit)); B := AIFindQuantities(Result.Got);
  if (Length(A) = 0) and (Length(B) = 0) then
  begin
    { material, cor: ou e o mesmo, ou nao e }
    if AIFold(Trim(AValue + ' ' + AUnit)) = AIFold(Result.Got) then Result.State := msOk else Result.State := msOut;
    Exit;
  end;
  if (Length(A) <> 1) or (Length(B) <> 1) or (A[0].Kind <> B[0].Kind) or not B[0].Exact or (Length(A[0].Sizes) <> Length(B[0].Sizes)) then Exit;
  { "Massa maxima: 80 g" e um limite, mesmo sem dizer "ate" no valor }
  if A[0].Exact and (Pos('maxim', AIFold(AName)) > 0) then A[0].HasLow := False;
  if A[0].Exact and (Pos('minim', AIFold(AName)) > 0) then A[0].HasHigh := False;
  Lo := 0; Hi := 0;
  if Trim(ATolerance) <> '' then begin if not PJTolerance(ATolerance, AUnit, Lo, Hi) then Exit; end
  else Result.Exact := A[0].HasLow and A[0].HasHigh and A[0].Exact;
  if Length(A[0].Sizes) > 0 then
  begin
    Ok := True;
    for I := 0 to High(A[0].Sizes) do
    begin X := B[0].Sizes[I] - A[0].Sizes[I]; Ok := Ok and (X >= Lo - NOISE) and (X <= Hi + NOISE); end;
  end
  else
  begin
    X := B[0].Low;
    Ok := (not A[0].HasLow or (X >= A[0].Low + Lo - NOISE)) and (not A[0].HasHigh or (X <= A[0].High + Hi + NOISE));
  end;
  if Ok then Result.State := msOk else Result.State := msOut;
end;

{ ---------------- a mesa ---------------- }

constructor TPJAgentDesk.Create(ADoc: TPJProject);
begin
  FDoc := ADoc; FJobs := TObjectList.Create(True); OpenMs := 25000; SilentMs := 15000;
end;

destructor TPJAgentDesk.Destroy;
begin
  FJobs.Free;
  inherited Destroy;
end;

function TPJAgentDesk.GetCount: Integer;
begin
  Result := FJobs.Count;
end;

function TPJAgentDesk.GetJob(I: Integer): TPJAgentJob;
begin
  Result := TPJAgentJob(FJobs[I]);
end;

function TPJAgentDesk.Find(const ATaskId: string): TPJAgentJob;
var I: Integer;
begin
  for I := 0 to Count - 1 do if Jobs[I].TaskId = ATaskId then Exit(Jobs[I]);
  Result := nil;
end;

function TPJAgentDesk.Watching: Boolean;
var I: Integer;
begin
  Result := False;
  for I := 0 to Count - 1 do Result := Result or (Jobs[I].State in [jsOpening, jsWorking, jsAsking, jsAnswered, jsFell, jsMute]);
end;

function TPJAgentDesk.SheetJSON(T: TPJTask): TJSONObject;
begin
  Result := AISheetPartsToJSON(PJSheetParts(T));
end;

function TPJAgentDesk.Attach(T: TPJTask; const AArtifact, AApp: string): TPJAgentJob;
begin
  Result := TPJAgentJob.Create; FJobs.Add(Result);
  Result.TaskId := T.Id; Result.App := AApp; Result.Artifact := AArtifact;
  Result.Box := TSuiteAgentBox.Create(SuiteAgentFolder(AArtifact), sasProject, 'MultiProject', T.Id, FDoc.Revision);
  Result.Box.SilentMs := SilentMs;
end;

procedure TPJAgentDesk.Open(const AProjectFile: string);
var I, K: Integer; J: TPJAgentJob; L: TList; M: TSuiteAgentMessage; F: string; O: TJSONData; Cancelled: Boolean; N: TPJJobNote;
begin
  FJobs.Clear; FFile := AProjectFile;
  if (FFile = '') or (FDoc.Mode <> pmAssisted) then Exit;
  for I := 0 to FDoc.Count - 1 do
  begin
    F := PJArtifactFile(FDoc[I], FFile);
    if (F = '') or not DirectoryExists(SuiteAgentFolder(F)) then Continue;
    J := Attach(FDoc[I], F, PJKindInfo(FDoc[I].Kind).ToolName);
    L := J.Box.Mine; Cancelled := False;
    for K := 0 to L.Count - 1 do
    begin
      M := TSuiteAgentMessage(L[K]);
      case M.Kind of
        SAK_REQUEST: begin J.RequestId := M.Id; J.Notes := nil; Cancelled := False; J.Reason := ''; end;
        SAK_CANCEL: begin Cancelled := True; J.Reason := M.Body.Get('reason', ''); end;
        SAK_ANSWER:
          if M.Body.Get('origin_kind', '') = 'record' then
          begin
            N := Default(TPJJobNote); N.QuestionId := M.ReplyTo; N.Answer := M.Body.Get('answer', ''); N.Ref := M.Body.Get('origin', ''); N.Text := M.Body.Get('origin_text', '');
            SetLength(J.Notes, Length(J.Notes) + 1); J.Notes[High(J.Notes)] := N;
          end;
      end;
    end;
    for K := 0 to L.Count - 1 do TObject(L[K]).Free;
    L.Free;
    if J.RequestId = '' then begin FJobs.Remove(J); Continue; end;
    J.Box.Request := J.RequestId;
    if Cancelled then J.State := jsStopped else J.State := jsWorking;
    Read(J, True);
    if FDoc[I].Raw <> nil then
    begin
      O := FDoc[I].Raw.Find('agent_result');
      if (O is TJSONObject) and (TJSONObject(O).Get('request', '') = J.RequestId) then J.State := jsAccepted;
    end;
  end;
end;

{ uma mensagem que vale entra no estado; nada e respondido aqui }
procedure TPJAgentDesk.Take(J: TPJAgentJob; M: TSuiteAgentMessage; AReplay: Boolean);
var A: TJSONArray; I: Integer;
begin
  if (M.Request <> J.RequestId) or not (M.Refused in [sarNone, sarRevision]) then Exit;
  { de antes de o projeto mudar de revisao: conta a historia, mas nao vale como resultado }
  if (M.Refused = sarRevision) and (not AReplay or (M.Kind = SAK_RESULT)) then Exit;
  case M.Kind of
    SAK_STATUS:
      begin
        J.Step := M.Body.Get('step', 0); J.Steps := M.Body.Get('steps', 0); J.Doing := M.Body.Get('doing', '');
        { depois de parado ele ainda pode contar que terminou o passo }
        if J.State in [jsOpening, jsMute, jsFell] then J.State := jsWorking;
      end;
    SAK_QUESTION:
      begin
        J.Question := Default(TPJJobQuestion);
        J.Question.Id := M.Id; J.Question.Text := M.Body.Get('question', ''); J.Question.Part := M.Body.Get('part', '');
        J.Question.Why := M.Body.Get('why', ''); J.Question.Subject := M.Body.Get('subject', '');
        A := M.Body.Arrays['options'];
        SetLength(J.Question.Options, A.Count);
        for I := 0 to A.Count - 1 do
        begin J.Question.Options[I].Answer := A.Objects[I].Get('answer', ''); J.Question.Options[I].Effect := A.Objects[I].Get('effect', ''); end;
        for I := 0 to High(J.Notes) do if J.Notes[I].QuestionId = M.Id then J.Notes[I].Question := J.Question.Text;
        if (J.State <> jsStopped) then J.State := jsAsking;
      end;
    SAK_RESULT:
      if J.State <> jsStopped then begin FreeAndNil(J.Raw); J.Raw := TJSONObject(M.Body.Clone); J.State := jsDone; end;
  end;
end;

{ ---------------- resultado ---------------- }

{ o caminho que o agente deu, dentro da pasta do projeto; '' = fora dela }
function SafePath(const ABase, ARoot, APath: string): string;
var R: string;
begin
  Result := '';
  if (Trim(APath) = '') or (ExtractFileDrive(APath) <> '') or (APath[1] in ['/', '\']) then Exit;
  R := ExpandFileName(ABase + StringReplace(APath, '/', DirectorySeparator, [rfReplaceAll]));
  if Pos({$IFDEF WINDOWS}LowerCase{$ENDIF}(ARoot), {$IFDEF WINDOWS}LowerCase{$ENDIF}(R)) = 1 then Result := R;
end;

procedure CheckResult(J: TPJAgentJob; T: TPJTask; const AProjectFile: string);
var A, L: TJSONArray; I, K: Integer; F, Role: string; Parts: TAISheetParts; X: TAISheetItem; M: TPJMeasure; All: TPJMeasures; Found, Verified: Boolean; Msg: string; R: TPJJobResult;
begin
  R := Default(TPJJobResult);
  if (J.Raw = nil) or (T = nil) then begin J.Result := R; Exit; end;
  R.Present := True;
  A := J.Raw.Arrays['files'];
  for I := 0 to A.Count - 1 do
  begin
    Role := A.Objects[I].Get('role', '');
    F := SafePath(ExtractFilePath(J.Artifact), ExtractFilePath(ExpandFileName(AProjectFile)), A.Objects[I].Get('path', ''));
    if F = '' then begin Put(R.Problems, Format(PJT('O arquivo "%s" fica fora da pasta do projeto.'), [A.Objects[I].Get('path', '')])); Continue; end;
    if not FileExists(F) then begin Put(R.Problems, Format(PJT('O arquivo "%s" não está no disco.'), [ExtractFileName(F)])); Continue; end;
    if not SameText(AISha256File(F), A.Objects[I].Get('sha256', '')) then
    begin Put(R.Problems, Format(PJT('O arquivo "%s" mudou depois de pronto.'), [ExtractFileName(F)])); Continue; end;
    if Role = 'primary' then begin R.Primary := F; R.PrimaryHash := LowerCase(A.Objects[I].Get('sha256', '')); end;
    if (Role = 'image') and (R.Image = '') then R.Image := F;
  end;
  if (R.Primary = '') and (R.Problems = nil) then Put(R.Problems, PJT('Nenhum arquivo da peça foi entregue.'));
  if (R.Primary <> '') and not SameText(R.Primary, ExpandFileName(J.Artifact)) then Put(R.Problems, Format(PJT('A peça foi entregue em outro arquivo: %s.'), [ExtractFileName(R.Primary)]));
  { o mesmo exame de um arquivo feito a mao: abre, reconstroi e tem corpo }
  if (R.Primary <> '') and not PJCheckArtifact(T.Kind, R.Primary, Verified, Msg) then Put(R.Problems, PJT(Msg));
  L := J.Raw.Arrays['differences'];
  for I := 0 to L.Count - 1 do if Trim(L.Strings[I]) <> '' then Put(R.Differences, Trim(L.Strings[I]));
  { o pedido vem da ficha do projeto, e nunca da mensagem }
  Parts := PJSheetParts(T); L := J.Raw.Arrays['measures']; All := nil;
  for X in Parts[aspSpec].Items do
  begin
    Found := False;
    for K := 0 to L.Count - 1 do
      if not Found and SameText(Trim(L.Objects[K].Get('name', '')), Trim(X.Name)) then
      begin Found := True; M := PJCheckMeasure(X.Name, X.Value, X.UnitName, X.Tolerance, L.Objects[K].Get('value', ''), L.Objects[K].Get('unit', '')); end;
    if not Found then M := PJCheckMeasure(X.Name, X.Value, X.UnitName, X.Tolerance, '', '');
    SetLength(All, Length(All) + 1); All[High(All)] := M;
  end;
  for I := 0 to 3 do
    for M in All do
      if M.State = TPJMeasureState((I + 1) mod 4) then begin SetLength(R.Measures, Length(R.Measures) + 1); R.Measures[High(R.Measures)] := M; end;
  J.Result := R;
end;

function TPJAgentDesk.Differs(J: TPJAgentJob): Boolean;
var M: TPJMeasure;
begin
  Result := J.Result.Differences <> nil;
  for M in J.Result.Measures do Result := Result or (M.State <> msOk);
end;

{ ---------------- leitura ---------------- }

function TPJAgentDesk.Read(J: TPJAgentJob; AReplay: Boolean): Boolean;
var M: TSuiteAgentMessage; Before: TPJJobState;
begin
  Result := False; Before := J.State;
  repeat
    M := J.Box.Next;
    if M = nil then Break;
    try Take(J, M, AReplay); finally M.Free; end;
    Result := True;
  until False;
  if (J.State = jsDone) and (Before <> jsDone) then CheckResult(J, FDoc.FindTask(J.TaskId), FFile);
end;

{ a duvida aberta por esta pergunta; -1 = ainda nenhuma. A ultima, porque Corrigir
  e "Mudar" abrem outra com o mesmo texto }
function TPJAgentDesk.DoubtOf(J: TPJAgentJob): Integer;
begin
  Result := FDoc.Decisions.Count - 1;
  while (Result >= 0) and not ((FDoc.Decisions[Result].Ref = J.TaskId) and (FDoc.Decisions[Result].Question = J.Question.Text)) do Dec(Result);
end;

function TPJAgentDesk.JobOfDoubt(const AId: string): TPJAgentJob;
var I, K: Integer;
begin
  Result := nil; K := FDoc.Decisions.IndexOf(AId);
  if K < 0 then Exit;
  Result := Find(FDoc.Decisions[K].Ref);
  if (Result = nil) or (Result.State in [jsAccepted, jsStopped]) then Exit(nil);
  if Result.Question.Text = FDoc.Decisions[K].Question then Exit;
  for I := 0 to High(Result.Notes) do if Result.Notes[I].Question = FDoc.Decisions[K].Question then Exit;
  Result := nil;
end;

function TPJAgentDesk.SendAnswer(J: TPJAgentJob; T: TPJTask; const AText, AOrigin, AKind: string): Boolean;
var O: TJSONObject; Err: string;
begin
  J.Box.Revision := FDoc.Revision;
  O := TJSONObject.Create(['answer', AText, 'origin', AOrigin, 'origin_kind', AKind, 'sheet', SheetJSON(T), 'sheet_sha256', PJSheetPrint(T)]);
  Result := J.Box.Send(SAK_ANSWER, O, J.Question.Id, Err) <> '';
  if Result then begin J.State := jsWorking; J.Reason := ''; end else J.Reason := Err;
end;

function TPJAgentDesk.AnswerAlone(J: TPJAgentJob; T: TPJTask): Boolean;
var L: TPJRecords; Part: TAISheetPart; N: TPJJobNote; Kind: TPJRecordFind;
begin
  Result := False;
  { projeto parado por outra coisa: ninguem anda }
  if FDoc.DecisionLock <> '' then Exit;
  Kind := PJFindRecord(FDoc, T, J.Question.Subject, L);
  if not AISheetPartFromId(J.Question.Part, Part) then Part := aspSpec;
  if (Kind = rfFound) and PJCompleteSheet(FDoc, T, Part, J.Question.Subject, L[0]) then
  begin
    Touched := True;
    if SendAnswer(J, T, PJRecordValue(L[0]), L[0].Ref, 'record') then
    begin
      N := Default(TPJJobNote); N.QuestionId := J.Question.Id; N.Question := J.Question.Text; N.Answer := PJRecordValue(L[0]); N.Ref := L[0].Ref; N.Text := L[0].Text;
      SetLength(J.Notes, Length(J.Notes) + 1); J.Notes[High(J.Notes)] := N;
    end;
    Exit(True);
  end;
  if Kind = rfNone then L := nil;
  AskPerson(J, T, L);
  Result := True;
end;

procedure TPJAgentDesk.AskPerson(J: TPJAgentJob; T: TPJTask; const AFound: TPJRecords);
var Op: TAIDecisionOptions; I: Integer; Id, Err: string;
begin
  Op := nil;
  if Length(AFound) > 1 then
  begin
    { o projeto diz duas coisas: as saidas sao elas, com quem as disse }
    SetLength(Op, Length(AFound));
    for I := 0 to High(Op) do begin Op[I].Answer := PJRecordValue(AFound[I]); Op[I].Effect := AFound[I].Ref + ': ' + AFound[I].Text; end;
  end
  else Op := J.Question.Options;
  Touched := True;
  FDoc.BeginChange('Pergunta do programa');
  try
    Id := FDoc.AddDecision(J.Question.Text, J.App, T.Id, Err);
    if (Id <> '') and (Op <> nil) then FDoc.Decisions.SetOptions(Id, Op);
  finally FDoc.EndChange; end;
  if Id = '' then J.Reason := Err else StopOthers(J, Format(PJT('O projeto parou na dúvida %s.'), [Id]));
end;

procedure TPJAgentDesk.StopOthers(AExcept: TPJAgentJob; const AReason: string);
var I: Integer; Err: string;
begin
  for I := 0 to Count - 1 do if (Jobs[I] <> AExcept) and Jobs[I].Busy then Stop(Jobs[I], AReason, Err);
end;

function TPJAgentDesk.Poll: Boolean;
var I, K, N: Integer; J: TPJAgentJob; T: TPJTask; Old: TPJJobState; Sent: Boolean; L: TList; R: TPJRecord; Part: TAISheetPart; Err: string;

  { esta decisao ja foi mandada? }
  function Told(const AId: string): Boolean;
  var X: Integer;
  begin
    Result := False; L := J.Box.Mine;
    for X := 0 to L.Count - 1 do
    begin
      with TSuiteAgentMessage(L[X]) do Result := Result or (Kind = SAK_ANSWER) and (Request = J.RequestId) and (Body.Get('origin', '') = AId);
      TObject(L[X]).Free;
    end;
    L.Free;
  end;

begin
  Result := False;
  for I := Count - 1 downto 0 do
  begin
    J := Jobs[I]; T := FDoc.FindTask(J.TaskId);
    if T = nil then Continue;
    if J.State = jsAccepted then
    begin
      { desfeito: volta a esperar a pessoa }
      if (T.Raw <> nil) and (T.Raw.IndexOfName('agent_result') >= 0) or (J.Raw = nil) then Continue;
      J.State := jsDone; CheckResult(J, T, FFile); Result := True;
    end;
    J.Box.Revision := FDoc.Revision;
    if Read(J, False) then Result := True;
    Old := J.State;
    if (J.State = jsAnswered) and (FDoc.Decisions.OpenCount > 0) then J.State := jsAsking;
    if J.State in [jsAsking, jsAnswered] then
    begin
      K := DoubtOf(J);
      if K < 0 then
      begin
        { depois de reabrir: ja respondida, o agente e que ainda nao leu }
        if J.Box.Replied(J.Question.Id, SAK_ANSWER) then begin J.State := jsWorking; Result := True; end
        else if AnswerAlone(J, T) then Result := True;
      end
      else if FDoc.Decisions[K].State = adsResolved then
      begin
        Sent := Told(FDoc.Decisions[K].Id);
        if Sent then J.State := jsWorking
        { so depois da revisao aprovada e da ficha em dia }
        else if (FDoc.DecisionLock = '') and (PJSheetState(FDoc, T) = shReleased) then
        begin
          N := K;
          { a resposta e uma medida: entra na ficha, com a decisao como origem }
          if PJDecisionRecord(FDoc.Decisions[N], R) and (Trim(J.Question.Subject) <> '') then
          begin
            if not AISheetPartFromId(J.Question.Part, Part) then Part := aspSpec;
            PJCompleteSheet(FDoc, T, Part, J.Question.Subject, R); Touched := True;
          end;
          SendAnswer(J, T, FDoc.Decisions[N].Answer, FDoc.Decisions[N].Id, 'developer');
        end
        else J.State := jsAnswered;
      end;
    end
    else if J.Busy and (FDoc.Decisions.OpenCount > 0) then
    begin
      { duvida que nasceu fora daqui para todos; a que saiu do Corrigir espera a resposta }
      K := DoubtOf(J);
      if (K >= 0) and (FDoc.Decisions[K].State = adsOpen) then J.State := jsAsking
      else Stop(J, Format(PJT('O projeto parou na dúvida %s.'), [FDoc.Decisions.OpenIds]), Err);
      Result := True;
    end;
    { o programa esta aberto? }
    if J.State in [jsOpening, jsWorking, jsFell, jsMute] then
      case J.Box.Pulse of
        sapAlive: if J.State in [jsFell, jsMute] then J.State := jsWorking;
        sapClosed: J.State := jsFell;
        sapSilent: J.State := jsFell;
        sapNever:
          if (J.State = jsOpening) and (GetTickCount64 - J.Started >= QWord(OpenMs)) then J.State := jsMute
          else if (J.State = jsWorking) and (J.Started = 0) then J.State := jsFell;
        else ;
      end;
    if J.State <> Old then Result := True;
  end;
end;

{ ---------------- o que a pessoa manda ---------------- }

function TPJAgentDesk.CannotStart(T: TPJTask): string;
var J: TPJAgentJob; Why: string;
begin
  Result := '';
  if (T = nil) or (FDoc.Mode <> pmAssisted) or (T.Kind <> tkPart) then Exit(PJT('Esta tarefa não é feita por um agente.'));
  if FDoc.DecisionLock <> '' then Exit(FDoc.DecisionLock);
  if PJSheetState(FDoc, T) <> shReleased then Exit(T.Id + ': ' + PJSheetStateText(PJSheetState(FDoc, T)));
  if T.State in [tsDone, tsCancelled, tsSuggested] then Exit(T.Id + ': ' + StateCaption(T.State));
  J := Find(T.Id);
  if (J <> nil) and (J.State in [jsOpening, jsWorking, jsAsking, jsAnswered]) then Exit(Format(PJT('O %s já está fazendo a %s.'), [J.App, T.Id]));
  if not CanSetState(FDoc, T.Id, tsInProgress, Why) then Exit(Why);
  { por ultimo: a oferta aparece mesmo assim, e o botao pede para salvar }
  if FFile = '' then Result := PJT(PJ_SAVE_FIRST);
end;

function TPJAgentDesk.Request(J: TPJAgentJob; T: TPJTask; const AAdjust: string; out AErr: string): Boolean;
var O: TJSONObject; Id, Why: string;
begin
  Result := False; AErr := '';
  try
    PJWriteTaskContext(FDoc, T, FFile, J.Artifact);
  except on E: Exception do begin AErr := E.Message; Exit; end; end;
  J.Box.Revision := FDoc.Revision;
  O := TJSONObject.Create(['artifact', ExtractFileName(J.Artifact), 'task_file', ExtractFileName(J.Artifact) + '.task.json', 'sheet_sha256', PJSheetPrint(T), 'sheet', SheetJSON(T)]);
  if AAdjust <> '' then O.Add('adjust', AAdjust);
  Id := J.Box.Send(SAK_REQUEST, O, '', AErr);
  if Id = '' then Exit;
  J.RequestId := Id; J.State := jsOpening; J.Step := 0; J.Steps := 0; J.Doing := ''; J.Notes := nil; J.Question := Default(TPJJobQuestion); J.Result := Default(TPJJobResult);
  J.Reason := ''; FreeAndNil(J.Raw);
  if T.State <> tsInProgress then SetTaskState(FDoc, T.Id, tsInProgress, Why);
  Result := True;
end;

function TPJAgentDesk.Start(T: TPJTask; const AArtifact: string; out AErr: string): Boolean;
var J: TPJAgentJob;
begin
  AErr := CannotStart(T);
  if AErr <> '' then Exit(False);
  if not Assigned(OnLaunch) then begin AErr := PJT('Ferramenta não cadastrada'); Exit(False); end;
  J := Find(T.Id);
  if (J <> nil) and not SameFileName(J.Artifact, ExpandFileName(AArtifact)) then begin FJobs.Remove(J); J := nil; end;
  if J = nil then J := Attach(T, ExpandFileName(AArtifact), PJKindInfo(T.Kind).ToolName);
  if not ForceDirectories(ExtractFilePath(J.Artifact)) then begin AErr := PJT('Não foi possível criar a pasta'); Exit(False); end;
  Result := Request(J, T, '', AErr);
  if not Result then begin if J.RequestId = '' then FJobs.Remove(J); Exit; end;
  if T.Artifact.Path = '' then PJLinkArtifact(FDoc, T, FFile, J.Artifact);
  Result := Resume(J, AErr);
end;

function TPJAgentDesk.Resume(J: TPJAgentJob; out AErr: string): Boolean;
var T: TPJTask;
begin
  AErr := ''; T := FDoc.FindTask(J.TaskId);
  if (T = nil) or not Assigned(OnLaunch) then Exit(False);
  if FDoc.DecisionLock <> '' then begin AErr := FDoc.DecisionLock; Exit(False); end;
  J.Box.ForgetPulse; J.Started := GetTickCount64;
  Result := OnLaunch(T, J.Artifact, AErr);
  if Result then J.State := jsOpening else begin J.State := jsFell; J.Reason := AErr; end;
end;

function TPJAgentDesk.Again(J: TPJAgentJob; const AAdjust: string; out AErr: string): Boolean;
var T: TPJTask; Alive: Boolean; P: TSuiteAgentPulse; Err: string;
begin
  Result := False; T := FDoc.FindTask(J.TaskId);
  if (T = nil) or (FDoc.DecisionLock <> '') then begin AErr := FDoc.DecisionLock; Exit; end;
  if PJSheetState(FDoc, T) <> shReleased then begin AErr := T.Id + ': ' + PJSheetStateText(PJSheetState(FDoc, T)); Exit; end;
  { aberto, ele le o pedido novo ali mesmo }
  P := J.Box.Pulse; Alive := P in [sapAlive, sapUnsure];
  if (J.State in [jsOpening, jsWorking, jsAsking]) then Stop(J, PJT('Pedido refeito.'), Err);
  Result := Request(J, T, AAdjust, AErr);
  if not Result then Exit;
  if Alive then J.Started := GetTickCount64 else Result := Resume(J, AErr);
end;

function TPJAgentDesk.Stop(J: TPJAgentJob; const AReason: string; out AErr: string): Boolean;
begin
  AErr := '';
  if J.State in [jsStopped, jsAccepted, jsDone] then Exit(True);
  Result := J.Box.Send(SAK_CANCEL, TJSONObject.Create(['reason', AReason]), '', AErr) <> '';
  if Result then begin J.State := jsStopped; J.Reason := AReason; end;
end;

function TPJAgentDesk.Reopen(J: TPJAgentJob; ANote: Integer; out AErr: string): Boolean;
var Op: TAIDecisionOptions; Id: string;
begin
  Result := False; AErr := '';
  if (ANote < 0) or (ANote > High(J.Notes)) or J.Notes[ANote].Reopened then Exit;
  FDoc.BeginChange('Corrigir a resposta automática');
  try
    Id := FDoc.AddDecision(J.Notes[ANote].Question, J.App, J.TaskId, AErr);
    if Id <> '' then
    begin
      SetLength(Op, 1); Op[0].Answer := J.Notes[ANote].Answer; Op[0].Effect := J.Notes[ANote].Ref + ': ' + J.Notes[ANote].Text;
      FDoc.Decisions.SetOptions(Id, Op);
    end;
  finally FDoc.EndChange; end;
  Result := Id <> '';
  if not Result then Exit;
  J.Notes[ANote].Reopened := True;
  { a pergunta em pauta volta a ser esta }
  J.Question.Id := J.Notes[ANote].QuestionId; J.Question.Text := J.Notes[ANote].Question;
  if J.State in [jsOpening, jsWorking] then J.State := jsAsking;
  StopOthers(J, Format(PJT('O projeto parou na dúvida %s.'), [Id]));
end;

function TPJAgentDesk.Accept(J: TPJAgentJob; const AWho, AReason: string; out AErr: string): Boolean;
var T: TPJTask; I: Integer; M: TPJMeasure; Q: TAIQuantities; W: string; O: TJSONObject; Hash, Why: string; Dif: Boolean;
begin
  Result := False; AErr := ''; T := FDoc.FindTask(J.TaskId);
  if (T = nil) or (J.State <> jsDone) then Exit;
  if FDoc.DecisionLock <> '' then begin AErr := FDoc.DecisionLock; Exit; end;
  { o arquivo pode ter mudado enquanto a pessoa lia }
  CheckResult(J, T, FFile);
  if J.Result.Problems <> nil then begin AErr := J.Result.Problems[0]; Exit; end;
  PJRefreshArtifacts(FDoc, FFile, False, Why); T := FDoc.FindTask(J.TaskId);
  Dif := Differs(J);
  if Dif and (Trim(AReason) = '') then begin AErr := PJT('Diga por que aceita diferente do pedido.'); Exit; end;
  Hash := J.Result.PrimaryHash;
  FDoc.BeginChange('Aceitar o resultado');
  try
    { so passa o criterio que fala de uma medida conferida; o resto e na peca pronta }
    for I := 0 to High(T.FuncSpec) do
    begin
      if T.FuncSpec[I].State <> csPending then Continue;
      Q := AIFindQuantities(T.FuncSpec[I].Text);
      if (Q = nil) then Continue;
      for M in J.Result.Measures do
      begin
        W := AIFold(M.Name);
        if (M.State <> msOk) or (Pos(W, AIFold(T.FuncSpec[I].Text)) = 0) then Continue;
        if (Length(AIFindQuantities(M.Got)) <> 1) or (Q[0].Kind <> AIFindQuantities(M.Got)[0].Kind) then Continue;
        T.FuncSpec[I].State := csPassed; T.FuncSpec[I].Evidence := Format(PJT('%s mediu no desenho: %s. Aceito por %s.'), [J.App, M.Got, AWho]);
        Break;
      end;
    end;
    if T.Raw = nil then T.Raw := TJSONObject.Create;
    if T.Raw.IndexOfName('agent_result') >= 0 then T.Raw.Delete('agent_result');
    O := TJSONObject.Create(['app', J.App, 'request', J.RequestId, 'sha256', Hash, 'accepted_by', AWho, 'accepted_at', FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', Now)]);
    if Dif then O.Add('reason', Trim(AReason));
    T.Raw.Add('agent_result', O);
    { com tudo conferido fica pronta; senao, falta a pessoa conferir a peca }
    if not SetTaskState(FDoc, T.Id, tsDone, Why) then if not SetTaskState(FDoc, T.Id, tsReview, Why) then AErr := Why;
    J.State := jsAccepted;
  finally FDoc.EndChange; end;
  Result := True;
end;

end.
