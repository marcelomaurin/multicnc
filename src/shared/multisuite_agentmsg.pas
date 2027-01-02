unit multisuite_agentmsg;

{ MultiSuite - conversa entre o MultiProject e o programa que executa uma tarefa.

  Os dois trocam arquivos numa pasta ao lado do artefato, "<artefato>.agent":

    p-000001-task_request.json   escrito pelo MultiProject
    a-000001-status.json         escrito pelo programa (o agente)
    a-alive.json                 o agente conta, para se saber que esta aberto

  Cada lado so escreve os seus, entao nunca dois programas gravam o mesmo
  arquivo. Grava-se num temporario e troca-se o nome: ninguem le pela metade.

    { "format": "MultiSuite.AgentMessage", "schema_version": 1,
      "id": "a-000002", "seq": 2, "from": "MultiCAD", "to": "MultiProject",
      "kind": "question", "task": "T-0003", "revision": "A",
      "request": "p-000001", "reply_to": "", "sent": "2026-12-27T18:00:00",
      "body": { ... } }

  A ordem e o numero, nunca a hora: os relogios podem ser diferentes. "request"
  e o pedido a que a mensagem pertence. Mensagem repetida, de outra tarefa, de
  outro formato ou de revisao que nao vale mais chega marcada em Refused, e
  quem le nao a executa.

  Corpo minimo de cada uma (SuiteAgentBodyError confere ao gravar e ao ler):
    task_request  artifact, sheet, sheet_sha256      MultiProject
    status        step, steps, doing                 agente
    question      question, part, why, options       agente
    answer        answer, origin, origin_kind, sheet MultiProject
    task_result   files, measures, differences       agente
    cancel        reason                             MultiProject

  So FCL: sem tela, sem rede e sem temporizador. Ver docs/MENSAGENS_ENTRE_PROGRAMAS.md. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpjson;

const
  SUITE_AGENT_FORMAT = 'MultiSuite.AgentMessage';
  SUITE_AGENT_SCHEMA = 1;

  SAK_REQUEST  = 'task_request';
  SAK_STATUS   = 'status';
  SAK_QUESTION = 'question';
  SAK_ANSWER   = 'answer';
  SAK_RESULT   = 'task_result';
  SAK_CANCEL   = 'cancel';

type
  { quem usa a caixa: o MultiProject ou o programa que executa }
  TSuiteAgentSide = (sasProject, sasAgent);

  { por que a mensagem nao vale }
  TSuiteAgentRefusal = (sarNone, sarFormat, sarSender, sarTask, sarRevision, sarRequest, sarRepeated, sarMissing);

  TSuiteAgentPulse = (sapNever,    // o agente nunca escreveu
    sapUnsure,                     // ha sinal antigo: ainda nao deu para saber
    sapAlive, sapSilent,           // parou de contar: caiu ou travou
    sapClosed);                    // avisou que ia fechar

  TSuiteAgentMessage = class
  public
    Id, Sender, Recipient, Kind, Task, Revision, Request, ReplyTo, Sent: string;
    Seq: Integer;
    Body: TJSONObject;             // sempre existe
    Refused: TSuiteAgentRefusal;
    Detail: string;                // o motivo, para o registro
    FileName: string;
    constructor Create;
    destructor Destroy; override;
  end;

  { a caixa de uma tarefa. Quem abre le tudo desde a primeira: o andamento se
    refaz pelos arquivos, depois de fechar qualquer um dos dois programas }
  TSuiteAgentBox = class
  private
    FFolder: string;
    FSide: TSuiteAgentSide;
    FName, FTask, FRevision, FRequest: string;
    FNext: Integer;
    FSeen, FRevisions: TStringList;
    FWaitSeq: Integer;
    FWaitSince: QWord;
    FBeat: Int64;
    FBeatRun: string;
    FPulseText: string;
    FPulseSince: QWord;
    FPulseMoved, FPulseSeen: Boolean;
    function Prefix(ASide: TSuiteAgentSide): string;
    function OtherSide: TSuiteAgentSide;
    function FindFileOf(ASide: TSuiteAgentSide; ASeq: Integer; out ALast: Integer): string;
    procedure Judge(M: TSuiteAgentMessage);
  public
    RetryMs: Integer;              // quanto insistir com o arquivo preso por outro programa
    SilentMs: Integer;             // sem sinal por este tempo: parou
    { ATask e ARevision: o que o MultiProject tem hoje. O agente comeca com a
      revisao vazia e passa a valer a do pedido }
    constructor Create(const AFolder: string; ASide: TSuiteAgentSide; const AName, ATask, ARevision: string);
    destructor Destroy; override;
    { grava. ABody passa a ser da caixa, mesmo com erro. Devolve o id, ou '' com o motivo }
    function Send(const AKind: string; ABody: TJSONObject; const AReplyTo: string; out AErr: string): string;
    { a proxima do outro lado, na ordem; nil = nada novo. Quem chama libera.
      A recusada tambem vem, com Refused: serve para o registro }
    function Next: TSuiteAgentMessage;
    { as minhas, para saber o que ja respondi. Quem chama libera a lista e os itens }
    function Mine: TList;
    { ja gravei uma AKind em resposta a esta? '' = qualquer tipo }
    function Replied(const AId: string; const AKind: string = ''): Boolean;
    { agente: chame a cada segundo, mais ou menos. AClosing ao sair }
    procedure Beat(AClosing: Boolean = False);
    { MultiProject: como esta o agente }
    function Pulse: TSuiteAgentPulse;
    { vai abrir o programa de novo: o sinal antigo nao conta }
    procedure ForgetPulse;
    property Folder: string read FFolder;
    property Task: string read FTask;
    property Revision: string read FRevision write FRevision;
    property Request: string read FRequest write FRequest;     // o pedido que vale
  end;

{ a pasta das mensagens de um artefato }
function SuiteAgentFolder(const AArtifactFile: string): string;
{ '' = o corpo tem o minimo para este tipo }
function SuiteAgentBodyError(const AKind: string; ABody: TJSONObject): string;
{ quem pode mandar este tipo }
function SuiteAgentKindSide(const AKind: string; out ASide: TSuiteAgentSide): Boolean;
function SuiteAgentRefusalName(R: TSuiteAgentRefusal): string;
{ o programa foi feito com esta unidade? Procura o nome do formato dentro dele,
  sem executar: uma versao antiga nao sabe trabalhar sozinha }
function SuiteProgramHasAgent(const AExecutable: string): Boolean;
{ grava num temporario e troca o nome; insiste por ARetryMs se estiver preso }
function SuiteAgentWriteFile(const AFile, AText: string; ARetryMs: Integer; out AErr: string): Boolean;

implementation

uses {$IFDEF WINDOWS}Windows,{$ELSE}BaseUnix,{$ENDIF} Math, jsonparser;

{$IFDEF WINDOWS}
const
  MOVEFILE_WRITE_THROUGH = 8;   { falta na unidade Windows do FPC 3.2.2 }
{$ENDIF}

const
  MAX_FILE = 16 * 1024 * 1024;
  ALIVE = 'a-alive.json';

var
  GAgentTmpSeq: LongInt = 0;

function JsonSafeInt(O: TJSONObject; const Name: string; out Value: Integer): Boolean;
var D: TJSONData; V64: Int64;
begin
  Result := False; Value := 0;
  D := O.Find(Name);
  if (D = nil) or (D.JSONType <> jtNumber) then Exit;
  if not (TJSONNumber(D).NumberType in [ntInteger, ntInt64]) then Exit;
  V64 := D.AsInt64;
  if (V64 < Low(Integer)) or (V64 > High(Integer)) then Exit;
  Value := Integer(V64);
  Result := True;
end;

function JsonSafeStr(O: TJSONObject; const Name: string): string;
var D: TJSONData;
begin
  Result := '';
  D := O.Find(Name);
  if (D <> nil) and (D.JSONType = jtString) then Result := D.AsString;
end;

function SuiteAgentFolder(const AArtifactFile: string): string;
begin
  Result := AArtifactFile + '.agent';
end;

function SuiteAgentRefusalName(R: TSuiteAgentRefusal): string;
const NAMES: array[TSuiteAgentRefusal] of string = ('', 'format', 'sender', 'task', 'revision', 'request', 'repeated', 'missing');
begin
  Result := NAMES[R];
end;

function SuiteAgentKindSide(const AKind: string; out ASide: TSuiteAgentSide): Boolean;
begin
  ASide := sasProject; Result := True;
  case AKind of
    SAK_REQUEST, SAK_ANSWER, SAK_CANCEL: ;
    SAK_STATUS, SAK_QUESTION, SAK_RESULT: ASide := sasAgent;
    else Result := False;
  end;
end;

function SuiteAgentBodyError(const AKind: string; ABody: TJSONObject): string;

  function Has(const AName: string; AType: TJSONtype): Boolean;
  var D: TJSONData;
  begin
    D := ABody.Find(AName);
    Result := (D <> nil) and (D.JSONType = AType);
    if not Result and (SuiteAgentBodyError = '') then SuiteAgentBodyError := 'falta ' + AName;
  end;

  procedure Text(const AName: string);
  begin
    if Has(AName, jtString) and (Trim(ABody.Strings[AName]) = '') then SuiteAgentBodyError := AName + ' vazio';
  end;

  procedure Objects(const AName: string; const AFields: array of string);
  var A: TJSONArray; I: Integer; F: string; D: TJSONData;
  begin
    if not Has(AName, jtArray) then Exit;
    A := ABody.Arrays[AName];
    for I := 0 to A.Count - 1 do
    begin
      if not (A.Items[I] is TJSONObject) then begin SuiteAgentBodyError := AName + ' invalido'; Exit; end;
      for F in AFields do
      begin
        D := A.Objects[I].Find(F);
        if (D = nil) or (D.JSONType <> jtString) then begin SuiteAgentBodyError := AName + ': falta ' + F; Exit; end;
      end;
    end;
  end;

  procedure Strings(const AName: string);
  var A: TJSONArray; I: Integer;
  begin
    if not Has(AName, jtArray) then Exit;
    A := ABody.Arrays[AName];
    for I := 0 to A.Count - 1 do if A.Items[I].JSONType <> jtString then begin SuiteAgentBodyError := AName + ' invalido'; Exit; end;
  end;

var N, S: Integer;
begin
  Result := '';
  if ABody = nil then Exit('sem corpo');
  case AKind of
    SAK_REQUEST: begin Text('artifact'); Text('sheet_sha256'); Has('sheet', jtObject); end;
    SAK_STATUS:
      begin
        Text('doing');
        if Has('step', jtNumber) and Has('steps', jtNumber) then
        begin
          if (not JsonSafeInt(ABody, 'step', N)) or (not JsonSafeInt(ABody, 'steps', S)) or
             (S < 1) or (N < 0) or (N > S) then Result := 'passo invalido';
        end;
      end;
    SAK_QUESTION: begin Text('question'); Text('part'); Text('why'); Objects('options', ['answer', 'effect']); end;
    SAK_ANSWER:
      begin
        Text('answer'); Text('origin'); Has('sheet', jtObject);
        if Has('origin_kind', jtString) and (ABody.Strings['origin_kind'] <> 'record') and (ABody.Strings['origin_kind'] <> 'developer') then
          Result := 'origin_kind invalido';
      end;
    SAK_RESULT:
      begin
        Objects('files', ['path', 'sha256', 'role']); Objects('measures', ['name', 'value', 'unit']); Strings('differences');
      end;
    SAK_CANCEL: Text('reason');
    else Result := 'tipo desconhecido: ' + AKind;
  end;
end;

{ ---------------- arquivos ---------------- }

function SuiteAgentWriteFile(const AFile, AText: string; ARetryMs: Integer; out AErr: string): Boolean;
var F: TFileStream; Tmp: string; T: QWord; Replaced: Boolean;
begin
  Result := False; AErr := ''; T := GetTickCount64;
  repeat
    Tmp := AFile + '.' + IntToStr(GetProcessID) + '.' + IntToStr(InterlockedIncrement(GAgentTmpSeq)) + '.tmp';
    Replaced := False;
    try
      try
        F := TFileStream.Create(Tmp, fmCreate);
        try if AText <> '' then F.WriteBuffer(AText[1], Length(AText)); finally F.Free; end;
        {$IFDEF WINDOWS}
        Replaced := MoveFileExW(PWideChar(UTF8Decode(Tmp)), PWideChar(UTF8Decode(AFile)),
          MOVEFILE_REPLACE_EXISTING or MOVEFILE_WRITE_THROUGH);
        if not Replaced then AErr := SysErrorMessage(GetLastError);
        {$ELSE}
        Replaced := fpRename(Tmp, AFile) = 0;
        if not Replaced then AErr := 'nao foi possivel renomear ' + AFile;
        {$ENDIF}
      except
        on E: EStreamError do AErr := E.Message;
      end;
    finally
      if (not Replaced) and FileExists(Tmp) then SysUtils.DeleteFile(Tmp);
    end;
    if Replaced then begin Result := True; AErr := ''; Exit; end;
    if GetTickCount64 - T >= QWord(ARetryMs) then Break;
    Sleep(50);
  until False;
  if AErr = '' then AErr := 'nao foi possivel gravar ' + AFile;
end;

{ '' = preso, sumiu ou grande demais }
function ReadText(const AFile: string): string;
var F: TFileStream;
begin
  Result := '';
  try
    F := TFileStream.Create(AFile, fmOpenRead or fmShareDenyNone);
    try
      if (F.Size = 0) or (F.Size > MAX_FILE) then Exit;
      SetLength(Result, F.Size); F.ReadBuffer(Result[1], Length(Result));
    finally F.Free; end;
  except
    on E: EStreamError do Result := '';
  end;
end;

function SuiteProgramHasAgent(const AExecutable: string): Boolean;
const BLOCK = 1024 * 1024;
var F: TFileStream; S, Rest: string; N: Integer;
begin
  Result := False;
  try
    F := TFileStream.Create(AExecutable, fmOpenRead or fmShareDenyNone);
    try
      Rest := '';
      repeat
        SetLength(S, BLOCK); N := F.Read(S[1], BLOCK); SetLength(S, N);
        if Pos(SUITE_AGENT_FORMAT, Rest + S) > 0 then Exit(True);
        Rest := Copy(S, Length(S) - Length(SUITE_AGENT_FORMAT), MaxInt);
      until N < BLOCK;
    finally F.Free; end;
  except
    on E: EStreamError do Result := False;
  end;
end;

{ ---------------- mensagem ---------------- }

constructor TSuiteAgentMessage.Create;
begin
  Body := TJSONObject.Create;
end;

destructor TSuiteAgentMessage.Destroy;
begin
  Body.Free;
  inherited Destroy;
end;

function Load(const AFile, AText: string): TSuiteAgentMessage;
var J, D: TJSONData; O: TJSONObject; SchemaVer, SeqVal: Integer;
begin
  Result := TSuiteAgentMessage.Create; Result.FileName := AFile; J := nil;
  try
    try
      J := GetJSON(AText);
      if not (J is TJSONObject) then raise EConvertError.Create('nao e um objeto');
      O := TJSONObject(J);
      if JsonSafeStr(O, 'format') <> SUITE_AGENT_FORMAT then raise EConvertError.Create('formato desconhecido');
      if (not JsonSafeInt(O, 'schema_version', SchemaVer)) or (SchemaVer <> SUITE_AGENT_SCHEMA) then
        raise EConvertError.Create('versao do formato: ' + IntToStr(SchemaVer));
      if not JsonSafeInt(O, 'seq', SeqVal) then raise EConvertError.Create('seq invalido');
      Result.Id := JsonSafeStr(O, 'id'); Result.Seq := SeqVal;
      Result.Sender := JsonSafeStr(O, 'from'); Result.Recipient := JsonSafeStr(O, 'to');
      Result.Kind := JsonSafeStr(O, 'kind'); Result.Task := JsonSafeStr(O, 'task');
      Result.Revision := JsonSafeStr(O, 'revision'); Result.Request := JsonSafeStr(O, 'request');
      Result.ReplyTo := JsonSafeStr(O, 'reply_to'); Result.Sent := JsonSafeStr(O, 'sent');
      if (Result.Id = '') or (Result.Task = '') or (Result.Revision = '') then raise EConvertError.Create('envelope incompleto');
      D := O.Find('body');
      if not (D is TJSONObject) then raise EConvertError.Create('sem corpo');
      Result.Body.Free; Result.Body := TJSONObject(O.Extract(O.IndexOf(D)));
      Result.Detail := SuiteAgentBodyError(Result.Kind, Result.Body);
      if Result.Detail <> '' then Result.Refused := sarFormat;
    except
      on E: Exception do begin Result.Refused := sarFormat; Result.Detail := E.Message; end;
    end;
  finally J.Free; end;
end;

{ ---------------- caixa ---------------- }

constructor TSuiteAgentBox.Create(const AFolder: string; ASide: TSuiteAgentSide; const AName, ATask, ARevision: string);
begin
  FFolder := IncludeTrailingPathDelimiter(AFolder); FSide := ASide; FName := AName; FTask := ATask; FRevision := ARevision;
  FNext := 1; RetryMs := 3000; SilentMs := 15000;
  FSeen := TStringList.Create; FRevisions := TStringList.Create;
  FBeatRun := FormatDateTime('hhnnsszzz', Now) + '-' + IntToStr(GetProcessID);
end;

destructor TSuiteAgentBox.Destroy;
begin
  FSeen.Free; FRevisions.Free;
  inherited Destroy;
end;

function TSuiteAgentBox.Prefix(ASide: TSuiteAgentSide): string;
begin
  if ASide = sasProject then Result := 'p-' else Result := 'a-';
end;

function TSuiteAgentBox.OtherSide: TSuiteAgentSide;
begin
  if FSide = sasProject then Result := sasAgent else Result := sasProject;
end;

{ ALast: o maior numero que ja existe deste lado }
function TSuiteAgentBox.FindFileOf(ASide: TSuiteAgentSide; ASeq: Integer; out ALast: Integer): string;
var SR: TSearchRec; N: Integer;
begin
  Result := ''; ALast := 0;
  if FindFirst(FFolder + Prefix(ASide) + '*.json', faAnyFile, SR) = 0 then
  begin
    repeat
      N := StrToIntDef(Copy(SR.Name, 3, 6), 0);
      if (N < 1) or (Copy(SR.Name, 9, 1) <> '-') then Continue;
      if N > ALast then ALast := N;
      if N = ASeq then Result := FFolder + SR.Name;
    until FindNext(SR) <> 0;
    SysUtils.FindClose(SR);
  end;
end;

function TSuiteAgentBox.Send(const AKind: string; ABody: TJSONObject; const AReplyTo: string; out AErr: string): string;
var O: TJSONObject; N: Integer; Id, S, Owner: string; Side: TSuiteAgentSide;
begin
  Result := ''; O := TJSONObject.Create;
  try
    { Transfere posse de ABody antes de qualquer validacao para nunca vazar memoria. }
    if ABody <> nil then O.Add('body', ABody);
    AErr := SuiteAgentBodyError(AKind, ABody);
    if AErr <> '' then Exit;
    if not SuiteAgentKindSide(AKind, Side) or (Side <> FSide) then begin AErr := AKind + ': nao e deste lado'; Exit; end;
    if (AKind <> SAK_REQUEST) and (FRequest = '') then begin AErr := 'sem pedido'; Exit; end;
    if FRevision = '' then begin AErr := 'sem revisao'; Exit; end;
    if not ForceDirectories(FFolder) then begin AErr := 'nao foi possivel criar ' + FFolder; Exit; end;
    FindFileOf(FSide, 0, N); Inc(N);
    Id := Prefix(FSide) + Format('%.6d', [N]);
    if AKind = SAK_REQUEST then Owner := Id else Owner := FRequest;
    if FSide = sasProject then S := 'agent' else S := 'MultiProject';
    O.Add('format', SUITE_AGENT_FORMAT); O.Add('schema_version', SUITE_AGENT_SCHEMA);
    O.Add('id', Id); O.Add('seq', N); O.Add('from', FName); O.Add('to', S); O.Add('kind', AKind);
    O.Add('task', FTask); O.Add('revision', FRevision); O.Add('request', Owner); O.Add('reply_to', AReplyTo);
    O.Add('sent', FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', Now));
    if SuiteAgentWriteFile(FFolder + Id + '-' + AKind + '.json', O.FormatJSON, RetryMs, AErr) then
    begin
      Result := Id; FRequest := Owner;
    end;
  finally O.Free; end;
end;

procedure TSuiteAgentBox.Judge(M: TSuiteAgentMessage);
var Side: TSuiteAgentSide;

  procedure No(R: TSuiteAgentRefusal; const S: string);
  begin
    if M.Refused = sarNone then begin M.Refused := R; M.Detail := S; end;
  end;

begin
  if M.Refused <> sarNone then Exit;
  if FSeen.IndexOf(M.Id) >= 0 then begin No(sarRepeated, M.Id); Exit; end;
  FSeen.Add(M.Id);
  if not SuiteAgentKindSide(M.Kind, Side) or (Side <> OtherSide) then No(sarSender, M.Kind);
  if M.Task <> FTask then No(sarTask, M.Task);
  if M.Refused <> sarNone then Exit;
  if FSide = sasProject then
  begin
    if M.Revision <> FRevision then No(sarRevision, M.Revision)
    else if M.Request <> FRequest then No(sarRequest, M.Request);
    Exit;
  end;
  { o agente segue a revisao do MultiProject, e nunca volta a uma que ja passou }
  if (M.Revision <> FRevision) and (FRevisions.IndexOf(M.Revision) >= 0) then begin No(sarRevision, M.Revision); Exit; end;
  if M.Kind = SAK_REQUEST then
  begin
    if M.Request <> M.Id then begin No(sarRequest, M.Request); Exit; end;
    FRequest := M.Id;
  end
  else if M.Request <> FRequest then begin No(sarRequest, M.Request); Exit; end;
  if FRevisions.IndexOf(M.Revision) < 0 then FRevisions.Add(M.Revision);
  FRevision := M.Revision;
end;

function TSuiteAgentBox.Next: TSuiteAgentMessage;
var F, S: string; Last: Integer; Late: Boolean;
begin
  Result := nil;
  F := FindFileOf(OtherSide, FNext, Last);
  if (F = '') and (Last < FNext) then Exit;
  { o arquivo pode estar preso, ou a pasta de rede mostrar um numero antes do outro }
  if FWaitSeq <> FNext then begin FWaitSeq := FNext; FWaitSince := GetTickCount64; end;
  Late := GetTickCount64 - FWaitSince >= QWord(RetryMs);
  if F = '' then
  begin
    if not Late then Exit;
    Result := TSuiteAgentMessage.Create; Result.Seq := FNext; Result.Refused := sarMissing; Result.Detail := IntToStr(FNext);
    Inc(FNext);
    Exit;
  end;
  S := ReadText(F);
  if (S = '') and not Late then Exit;
  Result := Load(F, S); Inc(FNext);
  if (Result.Refused = sarNone) and (Result.Seq <> FNext - 1) then
    { copiada com outro numero: o que vale e o id }
    if FSeen.IndexOf(Result.Id) < 0 then begin Result.Refused := sarFormat; Result.Detail := 'numero trocado'; end;
  Judge(Result);
end;

function TSuiteAgentBox.Mine: TList;
type
  TSeqFile = record Seq: Integer; Path: string; end;
var
  Items: array of TSeqFile;
  SR: TSearchRec;
  I, J, Count, N: Integer;
  KeyItem: TSeqFile;
  M: TSuiteAgentMessage;
begin
  Result := TList.Create;
  Items := nil; Count := 0;
  if FindFirst(FFolder + Prefix(FSide) + '*.json', faAnyFile, SR) = 0 then
  begin
    try
      repeat
        N := StrToIntDef(Copy(SR.Name, 3, 6), 0);
        if (N < 1) or (Copy(SR.Name, 9, 1) <> '-') then Continue;
        if Count >= Length(Items) then SetLength(Items, Max(16, Count * 2));
        Items[Count].Seq := N;
        Items[Count].Path := FFolder + SR.Name;
        Inc(Count);
      until FindNext(SR) <> 0;
    finally
      SysUtils.FindClose(SR);
    end;
  end;
  { Ordena por numero de sequencia (uma unica varredura de diretorio). }
  for I := 1 to Count - 1 do
  begin
    KeyItem := Items[I]; J := I - 1;
    while (J >= 0) and (Items[J].Seq > KeyItem.Seq) do
    begin
      Items[J + 1] := Items[J]; Dec(J);
    end;
    Items[J + 1] := KeyItem;
  end;
  for I := 0 to Count - 1 do
  begin
    M := Load(Items[I].Path, ReadText(Items[I].Path));
    if (M.Refused = sarNone) and (M.Task = FTask) then Result.Add(M) else M.Free;
  end;
end;

function TSuiteAgentBox.Replied(const AId: string; const AKind: string): Boolean;
var L: TList; I: Integer;
begin
  Result := False; L := Mine;
  for I := 0 to L.Count - 1 do
  begin
    with TSuiteAgentMessage(L[I]) do Result := Result or (ReplyTo = AId) and ((AKind = '') or (Kind = AKind));
    TObject(L[I]).Free;
  end;
  L.Free;
end;

{ ---------------- sinal de vida ---------------- }

procedure TSuiteAgentBox.Beat(AClosing: Boolean);
var O: TJSONObject; Err: string;
begin
  if not DirectoryExists(FFolder) then Exit;
  Inc(FBeat);
  O := TJSONObject.Create(['format', 'MultiSuite.AgentAlive', 'schema_version', SUITE_AGENT_SCHEMA, 'app', FName, 'run', FBeatRun, 'count', FBeat, 'closed', AClosing]);
  { perder um sinal nao faz falta; o de saida vale insistir }
  try if AClosing then SuiteAgentWriteFile(FFolder + ALIVE, O.AsJSON, 1000, Err) else SuiteAgentWriteFile(FFolder + ALIVE, O.AsJSON, 0, Err);
  finally O.Free; end;
end;

function TSuiteAgentBox.Pulse: TSuiteAgentPulse;
var S: string; Closed: Boolean; J, D: TJSONData;
begin
  S := ReadText(FFolder + ALIVE);
  { na troca do nome o arquivo some por um instante: vale o ultimo lido }
  if S = '' then S := FPulseText;
  if S = '' then Exit(sapNever);
  if S <> FPulseText then
  begin
    FPulseMoved := FPulseMoved or FPulseSeen;
    FPulseText := S; FPulseSince := GetTickCount64;
  end;
  if not FPulseSeen then begin FPulseSeen := True; FPulseSince := GetTickCount64; end;
  Closed := False; J := nil;
  try
    try
      J := GetJSON(S);
      if J is TJSONObject then
      begin
        D := TJSONObject(J).Find('closed');
        Closed := (D <> nil) and (D.JSONType = jtBoolean) and D.AsBoolean;
      end;
    except
      Closed := False;
    end;
  finally
    J.Free;
  end;
  if Closed then Exit(sapClosed);
  if GetTickCount64 - FPulseSince >= QWord(SilentMs) then Exit(sapSilent);
  if FPulseMoved then Result := sapAlive else Result := sapUnsure;
end;

procedure TSuiteAgentBox.ForgetPulse;
var Err: string;
begin
  FPulseText := ''; FPulseSeen := True; FPulseMoved := False;
  if FileExists(FFolder + ALIVE) and not SysUtils.DeleteFile(FFolder + ALIVE) then SuiteAgentWriteFile(FFolder + ALIVE, '', 0, Err);
end;

end.
