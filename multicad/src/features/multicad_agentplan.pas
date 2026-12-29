unit multicad_agentplan;

{ MultiCAD - do pedido a peca (ficha CAD6). Sem tela.

  Recebe a tarefa do MultiProject, pede a IA um programa em Pascal, roda o
  programa num documento a parte, confere, e so entao poe na peca aberta, uma
  operacao por Tick. No fim mede o solido e responde. O programa fica gravado ao
  lado da peca, com o mesmo nome e extensao .mcscript; o anterior e guardado.

  Tres jeitos de comecar:
  - com pedido na pasta "<artefato>.agent" (docs/MENSAGENS_ENTRE_PROGRAMAS.md):
    trabalha sozinho e conversa com o MultiProject;
  - so com --task: oferece desenhar, e a pessoa responde aqui mesmo;
  - sem tarefa: a pessoa escreve o que quer (Describe).

  Garantias:
  - lista recusada, ou que falha na conferencia, nao toca na peca aberta;
  - medida que falta vira pergunta, e nada e desenhado antes da resposta;
  - a peca e a lista sao gravadas a cada operacao: fechar no meio e abrir de
    novo continua do passo seguinte, sem repetir nenhum;
  - mexeu na peca, ele para e espera a pessoa. }

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, SysUtils, fpjson, multisuite_agentmsg, multicad_document, multicad_rebuild, multicad_agentops, multicad_aiask;

type
  TCadAgentState = (
    casIdle,        // nada para fazer
    casOffer,       // ha tarefa, mas nenhum pedido: a pessoa decide
    casKeep,        // a peca aberta tem trabalho feito a mao: refazer ou deixar?
    casNoAI,        // falta configurar a IA
    casConsent,     // falta a pessoa permitir o envio da ficha
    casPlanning,    // esperando a lista da IA
    casChecking,    // conferindo a lista num documento a parte
    casDrawing,
    casWaiting,     // esperando a resposta de uma pergunta
    casPaused,      // a pessoa mexeu na peca
    casStopped,     // a pessoa parou, aqui ou no MultiProject
    casFailed,      // a IA nao respondeu, ou a lista nao passou
    casHand,        // a pessoa assumiu a peca
    casDone);

  TCadAIReady = (carReady, carConsent, carMissing);

  ICadPlanReply = ICadAIReply;

  { ABad: e um erro }
  TCadAgentLog = procedure(const AText: string; ABad: Boolean) of object;
  TCadAskAI = function(const ASystem, AUser: string): ICadPlanReply of object;
  TCadAIReadyEvent = function: TCadAIReady of object;
  TCadPictureEvent = function(const AFile: string): Boolean of object;

  TCadAgent = class
  private
    FDoc: TCadDocument;
    FRB: TCadRebuilder;
    FArtifact, FTaskFile, FTaskId: string;
    FBox: TSuiteAgentBox;
    FSheet: TCadPlanSheet;
    FPlan: TCadPlan;
    FReply: ICadPlanReply;
    FTestDoc: TCadDocument;
    FTestRB: TCadRebuilder;
    FState: TCadAgentState;
    FMessage, FAdjust, FQuestionId, FOldPlan, FOldNumbers, FLastAnswer, FLastError: string;
    FQuestion: TCadPlanQuestion;
    FAnswers: TStringList;      // assunto=resposta, na ordem
    FTries: Integer;
    FEdited, FHasRequest, FOwnWork, FRedo: Boolean;
    FAgreed, FChecked: Boolean; // a pessoa deixou refazer; a lista ja passou na conferencia
    FBeat, FLooked: QWord;
    FFirst: string;             // a primeira mensagem da pasta: muda quando a pasta e outra
    FStillMine: Boolean;        // a pasta trocou, mas a peca aberta continua sendo a do agente
    FFree: string;              // o pedido escrito aqui, sem tarefa
    FExtra: string;             // o que a pessoa mudou aqui no texto da tarefa
    FByHand: Boolean;           // o programa em curso e da pessoa, e nao da IA
    FLoose: string;
    FScriptFile: string;
    FRunLine: Integer;
    FSheetJSON: TJSONObject;
    procedure Go(AState: TCadAgentState; const AMessage: string = '');
    procedure ReadAll;
    procedure LookAtFolder;
    procedure NewRequest(M: TSuiteAgentMessage);
    procedure Pending(out AResult, AQuestion: Boolean);
    procedure BuildSheet;
    procedure Begin_;
    procedure Ask;
    procedure TakeReply;
    function Answered(const ASubject: string; out AAnswer: string): Boolean;
    procedure Again(const AError: string);
    procedure CheckStep;
    procedure StartDrawing;
    procedure DrawStep;
    procedure Finish;
    procedure Rewind;
    procedure GoOn;
    procedure FreeTest;
    procedure Status(AStep: Integer; const ADoing: string; AWait: Boolean = False; ABad: Boolean = False);
    procedure Tell(const AText: string; ABad: Boolean = False);
    procedure RunLine(const AText: string; ALine: Integer);
    procedure RunProgram;
    procedure SaveScript;
    function Wanted: string;
    function FileSource: string;
    procedure TellMeasures(const M: TCadPlanMeasures);
    procedure NewTest;
    procedure SaveState;
    function LoadState(out ADone, ACount: Integer; out AIds, APlan, ANumbers, ARequest, ASha: string): Boolean;
    function SaveModel: Boolean;
    function StateFile: string;
    function GetLocalMode: Boolean;
  public
    OnAsk: TCadAskAI;
    OnReady: TCadAIReadyEvent;
    OnPicture: TCadPictureEvent;
    OnChanged: TNotifyEvent;    // o estado mudou: refazer a faixa
    OnModel: TNotifyEvent;      // a peca mudou: refazer a vista e guardar o desfazer
    OnLog: TCadAgentLog;        // o que esta acontecendo, uma linha por vez
    OnScript: TNotifyEvent;     // chegou um programa novo: Plan.Script
    OnRebuilt: TNotifyEvent;    // reconstruida sem mudar: a vista tem malhas velhas
    constructor Create(ADoc: TCadDocument; ARB: TCadRebuilder; const AArtifact, ATaskFile, ATaskId: string);
    destructor Destroy; override;
    { depois de ligar os eventos: le o pedido, se houver }
    procedure Start;
    { chame algumas vezes por segundo. AHold: so da sinal de vida (ha uma janela aberta por cima) }
    procedure Tick(AHold: Boolean = False);
    { ao fechar o programa }
    procedure Close;
    { a pessoa mudou a peca (nao chame para o que o agente desenhou) }
    procedure UserEdited;
    { depois de Assumir a peca: mede e entrega como esta }
    procedure Deliver;
    { parado pelo MultiProject: aqui nao ha o que continuar }
    function Cancelled: Boolean;
    { os botoes da faixa }
    procedure Accept;           // comecar, refazer, permitir ou tentar de novo
    procedure Continue_;
    procedure Stop;
    procedure TakeOver;
    procedure AnswerHere(const AText: string);
    { sem tarefa: o que a pessoa quer, escrito por ela. Comeca com Accept }
    procedure Describe(const AText: string);
    { com tarefa: o que a pessoa acrescentou ou mudou no texto dela. Vale mais que a ficha }
    procedure Extra(const AText: string);
    { roda o programa como a pessoa deixou, sem IA }
    procedure RunHere(const ASource: string);
    { pede de novo, do comeco }
    procedure Again_;
    { ha o que fazer aqui: tarefa, pedido ou descricao }
    function CanAsk: Boolean;
    { a peca aberta tem trabalho que nao e deste agente }
    function HandWork: Boolean;
    { a pessoa salvou a peca feita sem tarefa: o script vai junto }
    procedure Saved;
    { antes de soltar a peca: diz o motivo ao MultiProject }
    procedure Leaving(const AReason: string);
    property ScriptFile: string read FScriptFile;
    { o programa em curso foi mandado pela pessoa, sem IA }
    property ByHand: Boolean read FByHand;
    property RunningLine: Integer read FRunLine;
    function Working: Boolean;
    property State: TCadAgentState read FState;
    property Message_: string read FMessage;
    property Question: TCadPlanQuestion read FQuestion;
    property Plan: TCadPlan read FPlan;
    property Sheet: TCadPlanSheet read FSheet;
    property TaskId: string read FTaskId;
    { sem pedido do MultiProject: a pessoa responde aqui }
    property LocalMode: Boolean read GetLocalMode;
  end;

{ a descricao escrita no comeco de um script gravado sem tarefa; vazio se nao houver }
function CadScriptWish(const ASource: string): string;

implementation

uses
  Math, jsonparser, aisha256, aiquantity, multicad_types, multicad_modelscript, multicad_mesh, multicad_i18n, multicad_log;

const
  WISH_MARK = '{ Pedido: ';
  MAX_TRIES = 4;                // a primeira lista e tres correcoes
  MAX_ANSWERS = 5;              // perguntas respondidas por pedido
  EMPTY_COUNT = 4;              // tres planos e a origem

function CadScriptWish(const ASource: string): string;
var P: Integer;
begin
  Result := ''; if Copy(ASource, 1, Length(WISH_MARK)) <> WISH_MARK then Exit;
  P := Pos('}', ASource); if P > 0 then Result := Trim(Copy(ASource, Length(WISH_MARK) + 1, P - Length(WISH_MARK) - 1));
end;

function CadScriptNoWish(const ASource: string): string;
begin
  Result := ASource;
  if Copy(ASource, 1, Length(WISH_MARK)) = WISH_MARK then Result := TrimLeft(Copy(ASource, Pos('}', ASource) + 1, MaxInt));
end;

constructor TCadAgent.Create(ADoc: TCadDocument; ARB: TCadRebuilder; const AArtifact, ATaskFile, ATaskId: string);
begin
  FDoc := ADoc; FRB := ARB; FArtifact := AArtifact; FTaskFile := ATaskFile; FTaskId := ATaskId;
  FSheet := TCadPlanSheet.Create; FPlan := TCadPlan.Create(FSheet); FAnswers := TStringList.Create;
  FBox := TSuiteAgentBox.Create(SuiteAgentFolder(AArtifact), sasAgent, 'MultiCAD', ATaskId, '');
end;

procedure TCadAgent.Start;
begin
  if FArtifact <> '' then FScriptFile := ChangeFileExt(FArtifact, '.mcscript');
  ReadAll;
  if not FHasRequest and FSheet.ReadTaskFile(FTaskFile) and (FDoc.Count <= EMPTY_COUNT) then FState := casOffer;
end;

destructor TCadAgent.Destroy;
begin
  FreeTest; FReply := nil;
  FBox.Free; FPlan.Free; FSheet.Free; FAnswers.Free; FSheetJSON.Free;
  inherited Destroy;
end;

function TCadAgent.GetLocalMode: Boolean;
begin
  Result := not FHasRequest;
end;

function TCadAgent.Working: Boolean;
begin
  Result := FState in [casPlanning, casChecking, casDrawing];
end;

procedure TCadAgent.Go(AState: TCadAgentState; const AMessage: string);
begin
  FState := AState; FMessage := AMessage;
  CadLog('AGENT.STATE', Format('%s estado=%d %s', [FTaskId, Ord(AState), AMessage]));
  if Assigned(OnChanged) then OnChanged(Self);
end;

procedure TCadAgent.Tell(const AText: string; ABad: Boolean);
begin
  if Assigned(OnLog) then OnLog(AText, ABad);
end;

procedure TCadAgent.Status(AStep: Integer; const ADoing: string; AWait, ABad: Boolean);
var N: Integer; Err: string; O: TJSONObject;
begin
  if not FHasRequest then Exit;
  N := FPlan.Count + 1; if AStep > N then N := AStep;
  O := TJSONObject.Create(['step', AStep, 'steps', N, 'doing', ADoing]);
  { opcionais: docs/MENSAGENS_ENTRE_PROGRAMAS.md }
  if AWait then O.Add('wait', True);
  if ABad then O.Add('error', True);
  if (FPlan.Script <> '') and (FScriptFile <> '') and FileExists(FScriptFile) then O.Add('script', ExtractFileName(FScriptFile));
  if FBox.Send(SAK_STATUS, O, '', Err) = '' then CadLog('AGENT.SEND', Err);
end;

{ ---------------- o que fica no disco ---------------- }

function TCadAgent.StateFile: string;
begin
  Result := FBox.Folder + 'a-plan.json';
end;

function HashOf(const AFile: string): string;
begin
  Result := '';
  if FileExists(AFile) then Result := AISha256File(AFile);
end;

procedure TCadAgent.SaveState;
var O: TJSONObject; Err: string;
begin
  if not FHasRequest then Exit;
  O := TJSONObject.Create(['format', 'MultiCAD.AgentPlan', 'request', FBox.Request, 'plan', FPlan.JSON, 'numbers', FSheet.NumberList,
    'done', FPlan.Done, 'count', FDoc.Count, 'ids', FPlan.Ids.CommaText, 'edited', FEdited, 'sha256', HashOf(FArtifact)]);
  try if not SuiteAgentWriteFile(StateFile, O.AsJSON, 2000, Err) then CadLog('AGENT.STATE', Err);
  finally O.Free; end;
end;

function TCadAgent.LoadState(out ADone, ACount: Integer; out AIds, APlan, ANumbers, ARequest, ASha: string): Boolean;
var L: TStringList; J: TJSONData;
begin
  Result := False; ADone := 0; ACount := 0; AIds := ''; APlan := ''; ANumbers := ''; ARequest := ''; ASha := '';
  if not FileExists(StateFile) then Exit;
  L := TStringList.Create; J := nil;
  try
    try
      L.LoadFromFile(StateFile); J := GetJSON(L.Text);
      if not (J is TJSONObject) or (TJSONObject(J).Get('format', '') <> 'MultiCAD.AgentPlan') then Exit;
      with TJSONObject(J) do
      begin
        ADone := Get('done', 0); ACount := Get('count', 0); AIds := Get('ids', ''); APlan := Get('plan', ''); ANumbers := Get('numbers', '');
        ARequest := Get('request', ''); ASha := Get('sha256', ''); FEdited := Get('edited', False);
      end;
      Result := APlan <> '';
    except
      on E: Exception do CadLog('AGENT.STATE', E.Message);
    end;
  finally J.Free; L.Free; end;
end;

function TCadAgent.SaveModel: Boolean;
var Err: string;
begin
  Result := True;
  if FArtifact = '' then Exit;
  Result := FDoc.SaveToFile(FArtifact, Err);
  if not Result then Go(casFailed, 'Não foi possível salvar a peça: ' + Err);
end;

{ ---------------- mensagens ---------------- }

procedure TCadAgent.NewRequest(M: TSuiteAgentMessage);
begin
  FHasRequest := True; FAnswers.Clear; FQuestionId := ''; FReply := nil; FreeTest; FRedo := False;
  FQuestion := Default(TCadPlanQuestion); FTries := 0; FEdited := False; FAgreed := False; FChecked := False; FLastError := ''; FOldPlan := ''; FOldNumbers := '';
  FAdjust := M.Body.Get('adjust', ''); FExtra := '';
  FreeAndNil(FSheetJSON); FSheetJSON := TJSONObject(M.Body.Objects['sheet'].Clone);
end;

{ o que eu ja disse deste pedido, antes de o programa fechar }
procedure TCadAgent.Pending(out AResult, AQuestion: Boolean);
var L: TList; I, K: Integer; M: TSuiteAgentMessage; A: TJSONArray;
begin
  AResult := False; AQuestion := False; L := FBox.Mine;
  for I := 0 to L.Count - 1 do
  begin
    M := TSuiteAgentMessage(L[I]);
    if M.Request = FBox.Request then
      case M.Kind of
        SAK_RESULT: AResult := True;
        SAK_QUESTION:
          begin
            FQuestionId := M.Id; FQuestion := Default(TCadPlanQuestion);
            FQuestion.Text := M.Body.Get('question', ''); FQuestion.Subject := M.Body.Get('subject', '');
            A := M.Body.Arrays['options']; SetLength(FQuestion.Answers, A.Count); SetLength(FQuestion.Effects, A.Count);
            for K := 0 to A.Count - 1 do begin FQuestion.Answers[K] := A.Objects[K].Get('answer', ''); FQuestion.Effects[K] := A.Objects[K].Get('effect', ''); end;
            AQuestion := True;
          end;
      end;
    M.Free;
  end;
  L.Free;
end;

{ o projeto foi refeito no mesmo lugar: o MultiProject guarda a pasta de mensagens
  com outro nome e comeca uma nova, com a peca aberta aqui }
procedure TCadAgent.LookAtFolder;
var SR: TSearchRec; L: TStringList; S: string;
begin
  if (FLooked <> 0) and (GetTickCount64 - FLooked < 1000) then Exit;
  FLooked := GetTickCount64; S := '';
  if FindFirst(FBox.Folder + 'p-000001-*.json', faAnyFile, SR) = 0 then
  begin
    L := TStringList.Create;
    try L.LoadFromFile(FBox.Folder + SR.Name); S := L.Text; except S := ''; end;
    L.Free; FindClose(SR);
  end;
  if S = '' then Exit;
  if (FFirst <> '') and (S <> FFirst) then
  begin
    CadLog('AGENT.FOLDER', 'pasta de mensagens nova: ' + FBox.Folder);
    FStillMine := FOwnWork and not FDoc.Modified;
    FBox.Free; FBox := TSuiteAgentBox.Create(SuiteAgentFolder(FArtifact), sasAgent, 'MultiCAD', FTaskId, '');
  end;
  FFirst := S;
end;

procedure TCadAgent.ReadAll;
var M: TSuiteAgentMessage; Fresh, Came, HasResult, HasQuestion: Boolean; Replies: TStringList; Cancel, Subject: string; D: TJSONData;
begin
  if FArtifact = '' then Exit;
  LookAtFolder;
  Fresh := False; Came := False; Cancel := ''; HasResult := False; HasQuestion := False;
  Replies := TStringList.Create;
  try
    repeat
      M := FBox.Next;
      if M = nil then Break;
      if M.Refused <> sarNone then CadLog('AGENT.REFUSED', SuiteAgentRefusalName(M.Refused) + ' ' + M.Detail)
      else
        case M.Kind of
          SAK_REQUEST:
            begin
              NewRequest(M); Fresh := True; Came := False; Cancel := ''; Replies.Clear;
              Pending(HasResult, HasQuestion);
            end;
          SAK_ANSWER:
            if FHasRequest then
            begin
              Subject := M.Body.Get('subject', ''); if (Subject = '') and (M.ReplyTo = FQuestionId) then Subject := FQuestion.Subject;
              if Subject = '' then Subject := 'resposta';
              FAnswers.Add(StringReplace(Subject, '=', ' ', [rfReplaceAll]) + '=' + M.Body.Get('answer', ''));
              Replies.Add(M.ReplyTo); Came := True;
              D := M.Body.Find('sheet');
              if D is TJSONObject then begin FreeAndNil(FSheetJSON); FSheetJSON := TJSONObject(D.Clone); end;
            end;
          SAK_CANCEL: Cancel := M.Body.Get('reason', '');
        end;
      M.Free;
    until False;
    if not FHasRequest then Exit;
    if Cancel <> '' then
    begin FReply := nil; FreeTest; if FState <> casHand then Go(casStopped, Cancel); Exit; end;
    if Fresh then
    begin
      if HasResult then begin Go(casDone); Exit; end;
      if HasQuestion and (Replies.IndexOf(FQuestionId) < 0) then begin BuildSheet; Go(casWaiting); Exit; end;
      Begin_;
    end
    else if Came and (FState = casWaiting) then
    begin FQuestionId := ''; FTries := 0; BuildSheet; Ask; end;
  finally Replies.Free; end;
end;

procedure TCadAgent.BuildSheet;
var I: Integer;
begin
  FSheet.Clear;
  if FHasRequest then FSheet.ReadSheet(FSheetJSON)
  else if FFree <> '' then FSheet.AddSaid(FFree, '', 'pedido')
  else FSheet.ReadTaskFile(FTaskFile);
  for I := 0 to FAnswers.Count - 1 do FSheet.AddSaid(FAnswers.ValueFromIndex[I], FAnswers.Names[I], 'resposta');
  FSheet.AddSaid(FAdjust, 'Ajuste pedido', 'ajuste');
  FSheet.AddSaid(FExtra, 'Mudado pela pessoa no MultiCAD', 'ajuste');
end;

{ ---------------- do pedido a lista ---------------- }

{ um pedido novo, ou o mesmo de antes de fechar }
procedure TCadAgent.Begin_;
var Done, Cnt: Integer; Ids, PlanText, Numbers, Request, Sha, Err: string; Has: Boolean;
begin
  BuildSheet;
  Has := LoadState(Done, Cnt, Ids, PlanText, Numbers, Request, Sha);
  if Has and (Request = FBox.Request) and FPlan.Restore(PlanText, Err) and (FPlan.QuestionCount = 0) then
  begin
    FPlan.Resume(Done, Ids); FChecked := True;
    { gravou a peca e fechou antes de anotar: a operacao ja esta feita }
    if (FDoc.Count > Cnt) and (FPlan.Done < FPlan.Count) then
    begin
      Ids := Ids + ',' + FPlan.OpId(FPlan.Done) + '=' + IntToStr(FDoc.Feature(FDoc.Count - 1).Id);
      FPlan.Resume(FPlan.Done + 1, Ids);
    end
    else if FDoc.Count < Cnt then begin FPlan.Resume(0, ''); FRedo := FDoc.Count > EMPTY_COUNT; end;
    FOwnWork := True;
    if (FPlan.Done > 0) or (FDoc.Count <= EMPTY_COUNT) or FRedo then begin StartDrawing; Exit; end;
  end;
  if not (Has and (Request = FBox.Request)) then FEdited := False;
  if Has then begin FOldPlan := PlanText; FOldNumbers := Numbers; end;
  { a peca e a que o agente deixou, sem mudanca de ninguem? }
  FOwnWork := (FDoc.Count <= EMPTY_COUNT) or FStillMine or (Has and (Sha <> '') and not FDoc.Modified and SameText(Sha, HashOf(FArtifact)));
  FStillMine := False;
  if not FOwnWork then begin Status(0, 'esperando você no MultiCAD: a peça tem trabalho feito à mão', True); Go(casKeep); Exit; end;
  Ask;
end;

{ da lista gravada, so o que a IA escreveu: o resto e a peca inteira }
function OldText(const APlan: string): string;
var J: TJSONData;
begin
  Result := APlan; J := nil;
  try
    J := GetJSON(APlan);
    if (J is TJSONObject) and (TJSONObject(J).Get('programa', '') <> '') then Result := TJSONObject(J).Get('programa', '');
  except on E: Exception do CadLog('AGENT.PLAN', E.Message); end;
  J.Free;
end;

procedure TCadAgent.Ask;
var S: string; R: TCadAIReady;
begin
  FreeTest; FReply := nil; FChecked := False; FByHand := False; FLoose := ''; R := carMissing;
  if Assigned(OnReady) then R := OnReady();
  case R of
    carMissing: begin Status(0, 'falta configurar a IA no MultiCAD', True); Tell(CadTr('Falta configurar a IA no MultiCAD.')); Go(casNoAI); Exit; end;
    carConsent: begin Status(0, 'esperando sua permissão no MultiCAD', True); Tell(CadTr('Esperando sua permissão para enviar o texto à IA.')); Go(casConsent); Exit; end;
  end;
  S := 'MEDIDAS DA FICHA:'#10 + FSheet.NumberList + #10'FICHA:'#10 + FSheet.Text;
  if Wanted <> '' then
  begin
    if FOldPlan = '' then FOldPlan := FileSource;
    S := S + #10#10'AJUSTE PEDIDO PELA PESSOA: ' + Wanted + #10'Ele vale mais que a ficha. Mude só o que ele pede e devolva o programa inteiro.';
    if FOldPlan <> '' then S := S + #10'A peça atual foi feita assim:'#10 + OldText(FOldPlan) + #10'e com estas medidas, que podem ter outro número agora:'#10 + FOldNumbers;
  end;
  if FLastError <> '' then
    S := S + #10#10'SUA RESPOSTA ANTERIOR FOI RECUSADA: ' + FLastError + #10'Ela era:'#10 + Copy(FLastAnswer, 1, 20000) + #10'Corrija e devolva os dois blocos inteiros.';
  if FTries = 0 then begin Status(0, 'a IA está escrevendo o script'); Tell(CadTr('Pedido enviado. A IA está escrevendo o script.')); end
  else begin Status(0, 'a IA está corrigindo o script'); Tell(Format(CadTr('O erro voltou para a IA corrigir. Tentativa %d de %d.'), [FTries + 1, MAX_TRIES])); end;
  Inc(FTries);
  FReply := OnAsk(CadScriptInstructions, S);
  Go(casPlanning);
end;

{ este assunto ja foi respondido neste pedido? }
function TCadAgent.Answered(const ASubject: string; out AAnswer: string): Boolean;
var I: Integer;
begin
  Result := False; AAnswer := '';
  for I := 0 to FAnswers.Count - 1 do
    if AIFold(FAnswers.Names[I]) = AIFold(StringReplace(ASubject, '=', ' ', [rfReplaceAll])) then begin AAnswer := FAnswers.ValueFromIndex[I]; Result := True; end;
end;

procedure TCadAgent.NewTest;
begin
  FreeTest;
  FTestDoc := TCadDocument.Create; FTestRB := TCadRebuilder.Create(FTestDoc);
  FTestRB.UseOcct := FRB.UseOcct; FTestRB.ChordTol := FRB.ChordTol;
end;

function LineCount(const S: string): Integer;
var C: Char;
begin
  Result := 1; for C in S do if C = #10 then Inc(Result);
end;

procedure TCadAgent.TakeReply;
var S, Err: string; O: TJSONObject; A: TJSONArray; I: Integer;
begin
  Err := FReply.Error; S := FReply.Answer; FReply := nil;
  if Err <> '' then
  begin
    Status(0, 'parado: a IA não respondeu', True, True); Tell(CadTr('A IA não respondeu') + ': ' + Err, True); FTries := 0; FLastError := '';
    Go(casFailed, 'A IA não respondeu: ' + Err); Exit;
  end;
  FLastAnswer := S;
  if not FPlan.Parse(S, Err) then begin Again(Err); Exit; end;
  if FPlan.QuestionCount = 0 then
  begin
    FLastError := '';
    if FPlan.Script <> '' then
    begin
      Tell(Format(CadTr('Script pronto: %d linhas.'), [LineCount(FPlan.Script)])); Status(0, 'script pronto');
      if Assigned(OnScript) then OnScript(Self);
      FLoose := FPlan.LooseNumbers;
      { sem ficha nao ha de onde a medida vir: a escolha e da IA, e aparece no registro }
      if (FLoose <> '') and (FTries < 2) and (FFree = '') then
      begin Again('medidas que não vêm da ficha: ' + FLoose + '. Use as constantes M1, M2... ou faça uma pergunta'); Exit; end;
      if FLoose <> '' then Tell(CadTr('Medidas que a IA escolheu, e não estão na ficha:') + ' ' + FLoose);
    end;
    NewTest; Go(casChecking); Exit;
  end;
  { pergunta repetida nao chega a pessoa: a resposta ja esta na ficha }
  if Answered(FPlan.Question(0).Subject, S) then
  begin Again('você já perguntou "' + FPlan.Question(0).Subject + '", e a resposta foi: ' + S + '. Ela está na ficha. Use essa resposta.'); Exit; end;
  if FAnswers.Count >= MAX_ANSWERS then
  begin Again('já foram feitas ' + IntToStr(FAnswers.Count) + ' perguntas para esta peça. Desenhe com o que está na ficha.'); Exit; end;
  { uma pergunta por vez; a resposta entra na ficha e a lista e pedida de novo }
  FLastError := ''; FQuestion := FPlan.Question(0); FTries := 0; Tell(CadTr('A IA perguntou:') + ' ' + FQuestion.Text);
  if FHasRequest then
  begin
    A := TJSONArray.Create;
    for I := 0 to High(FQuestion.Answers) do A.Add(TJSONObject.Create(['answer', FQuestion.Answers[I], 'effect', FQuestion.Effects[I]]));
    O := TJSONObject.Create(['question', FQuestion.Text, 'part', 'spec', 'why', FQuestion.Why, 'options', A]);
    if FQuestion.Subject <> '' then O.Add('subject', FQuestion.Subject);
    FQuestionId := FBox.Send(SAK_QUESTION, O, '', Err);
    if FQuestionId = '' then begin Go(casFailed, 'Não foi possível mandar a pergunta ao MultiProject: ' + Err); Exit; end;
  end;
  Go(casWaiting);
end;

procedure TCadAgent.Again(const AError: string);
begin
  FreeTest; FLastError := AError; Tell(AError, True); Status(0, AError, False, True); CadLog('AGENT.PLAN', Format('tentativa %d recusada: %s', [FTries, AError]));
  if FByHand then begin Status(0, 'parado: ' + AError, True, True); Go(casFailed, AError); FLastError := ''; Exit; end;
  if FTries < MAX_TRIES then begin Ask; Exit; end;
  Status(0, 'parado: o script da IA não passou na conferência', True, True);
  Go(casFailed, 'O script da IA não passou na conferência: ' + AError);
  FTries := 0; FLastError := '';
end;

{ ---------------- conferir sem tocar na peca ---------------- }

procedure TCadAgent.FreeTest;
begin
  FreeAndNil(FTestRB); FreeAndNil(FTestDoc);
end;

procedure TCadAgent.RunLine(const AText: string; ALine: Integer);
begin
  FRunLine := ALine;
  Tell(Format(CadTr('Linha %d: %s'), [ALine, AText]));
  { um programa comprido nao pode parecer que o MultiCAD caiu }
  if FHasRequest then begin FBeat := GetTickCount64; FBox.Beat; end;
end;

procedure TCadAgent.RunProgram;
var L: TStringList; Err, S: string; Ok: Boolean;
begin
  Tell(CadTr('Rodando o script.')); Status(0, 'rodando o script'); L := TStringList.Create;
  try
    Ok := FPlan.RunScript(FTestDoc, FTestRB, L, @RunLine, Err);
    { o que o programa quis contar; os passos ja apareceram }
    for S in L do if Pos('Linha ', S) <> 1 then Tell('  ' + Trim(S));
  finally L.Free; FRunLine := 0; end;
  if not Ok then Again(Err);
end;

{ o programa anterior pode ter sido ajustado a mao: fica guardado }
procedure TCadAgent.SaveScript;
var L: TStringList; Old, Source: string; N: Integer;
begin
  if FArtifact = '' then begin FScriptFile := ''; if FDoc.FileName <> '' then FScriptFile := ChangeFileExt(FDoc.FileName, '.mcscript'); end;
  if (FScriptFile = '') or (FPlan.Script = '') then Exit;
  Source := AdjustLineBreaks(FPlan.Script);
  { sem tarefa, a descricao vai no comeco do arquivo, para voltar quando a peca for aberta }
  if (FFree <> '') and (CadScriptWish(Source) <> FFree) then Source := WISH_MARK + StringReplace(FFree, '}', ')', [rfReplaceAll]) + ' }' + LineEnding + CadScriptNoWish(Source);
  L := TStringList.Create;
  try
    try
      if FileExists(FScriptFile) then
      begin
        L.LoadFromFile(FScriptFile);
        if Trim(L.Text) = Trim(Source) then Exit;
        N := 0;
        repeat Inc(N); Old := ChangeFileExt(FScriptFile, '') + ' (anterior ' + IntToStr(N) + ').mcscript'; until not FileExists(Old);
        if not RenameFile(FScriptFile, Old) then raise Exception.Create(FScriptFile);
        Tell(Format(CadTr('O script anterior ficou guardado em %s.'), [ExtractFileName(Old)]));
      end;
      L.Text := Source; L.SaveToFile(FScriptFile);
      Tell(Format(CadTr('Script salvo em %s.'), [FScriptFile]));
    except
      on E: Exception do begin CadLog('AGENT.SCRIPT', E.Message); Tell(CadTr('Não foi possível salvar o script:') + ' ' + E.Message, True); end;
    end;
  finally L.Free; end;
end;

procedure TCadAgent.TellMeasures(const M: TCadPlanMeasures);
var X: TCadPlanMeasure; K, I, T: Integer; B: TCadBox3; Mesh: TCadMesh; S: TCadVec3;
begin
  B := BoxEmpty;
  for I := 0 to FRB.BodyCount - 1 do
  begin Mesh := FRB.Body(I).Mesh; for T := 0 to Mesh.VertCount - 1 do BoxAdd(B, Mesh.Verts[T]); end;
  if not B.Empty then
  begin
    S := BoxSize(B);
    Tell(Format(CadTr('Tamanho da peça: %s x %s x %s mm (largura, fundo, altura).'), [CadPlanNumber(S.X), CadPlanNumber(S.Z), CadPlanNumber(S.Y)]));
  end;
  for X in M do
  begin
    K := FSheet.FindAsk(X.Name);
    if K >= 0 then Tell(Format(CadTr('%s: pedido %s, a peça tem %s.'), [X.Name, Trim(FSheet.Asks[K].Value + ' ' + FSheet.Asks[K].UnitName), Trim(X.Value + ' ' + X.UnitName)]));
  end;
end;

procedure TCadAgent.CheckStep;
var Err: string;
begin
  if FPlan.NeedsRun then begin RunProgram; Exit; end;
  if FPlan.Done < FPlan.Count then
  begin
    if not FPlan.Step(FTestDoc, FTestRB, Err) then Again(Err);
    Exit;
  end;
  if not FPlan.Finished(FTestRB, Err) then begin Again(Err); Exit; end;
  Err := FPlan.Mismatch(FPlan.Measure(FTestDoc, FTestRB, nil));
  { com ajuste, a peca pode sair diferente da ficha de proposito. Na ultima
    tentativa desenha assim mesmo: a medida de verdade aparece como fora }
  if (Err <> '') and (Wanted = '') and (FTries < MAX_TRIES) and not FByHand then begin Again(Err); Exit; end;
  if Err <> '' then Tell(Err, True);
  FreeTest;
  FPlan.Resume(0, ''); FChecked := True;
  { a pessoa desenhou enquanto a IA pensava: nada e apagado sem perguntar }
  if (FDoc.Count > EMPTY_COUNT) and not FOwnWork and not FAgreed then
  begin Status(0, 'esperando você no MultiCAD: a peça tem trabalho feito à mão', True); Go(casKeep); Exit; end;
  FRedo := FDoc.Count > EMPTY_COUNT;
  StartDrawing;
end;

{ ---------------- desenhar ---------------- }

procedure TCadAgent.StartDrawing;
var N: string;
begin
  if FRedo and (FPlan.Done = 0) then
  begin
    N := FDoc.FileName; FDoc.NewPart; FDoc.FileName := N; FRB.Invalidate; FRB.Rebuild;
    if Assigned(OnModel) then OnModel(Self);
  end;
  FRedo := False; FOwnWork := True;
  { o arquivo e a anotacao andam juntos desde o comeco }
  if not SaveModel then Exit;
  SaveScript; SaveState;
  Go(casDrawing);
end;

procedure TCadAgent.DrawStep;
var Err, T: string;
begin
  if FPlan.Done >= FPlan.Count then begin Finish; Exit; end;
  T := FPlan.Title(FPlan.Done);
  if not FPlan.Step(FDoc, FRB, Err) then
  begin
    { a lista passou na conferencia: so falha aqui se a pessoa mudou a peca }
    if Assigned(OnModel) then OnModel(Self);
    Status(FPlan.Done, 'parado: ' + Err, True, True); Tell(Err, True); Go(casFailed, Err); Exit;
  end;
  Tell(Format(CadTr('Na peça: %s, %d de %d.'), [T, FPlan.Done, FPlan.Count]));
  if Assigned(OnModel) then OnModel(Self);
  if not SaveModel then Exit;
  SaveState;
  Status(FPlan.Done, T);
  if Assigned(OnChanged) then OnChanged(Self);
end;

procedure TCadAgent.Finish;
var Err, Pic: string; M: TCadPlanMeasures; X: TCadPlanMeasure; F, L, D: TJSONArray; Skipped: TStringList;
begin
  FRB.Rebuild;
  if Assigned(OnRebuilt) then OnRebuilt(Self);
  if not FPlan.Finished(FRB, Err) then begin Status(FPlan.Done, 'parado: ' + Err, True, True); Tell(Err, True); Go(casFailed, Err); Exit; end;
  Skipped := TStringList.Create;
  try
    M := FPlan.Measure(FDoc, FRB, Skipped);
    if Skipped.Count > 0 then CadLog('AGENT.MEASURE', 'fora da lista: ' + Skipped.CommaText);
  finally Skipped.Free; end;
  TellMeasures(M);
  if not SaveModel then Exit;
  Pic := '';
  if (FArtifact <> '') and Assigned(OnPicture) then
  begin
    Pic := ChangeFileExt(FArtifact, '.png');
    if not OnPicture(Pic) or not FileExists(Pic) then Pic := '';
  end;
  if FHasRequest then
  begin
    F := TJSONArray.Create([TJSONObject.Create(['path', ExtractFileName(FArtifact), 'sha256', HashOf(FArtifact), 'role', 'primary'])]);
    if Pic <> '' then F.Add(TJSONObject.Create(['path', ExtractFileName(Pic), 'sha256', HashOf(Pic), 'role', 'image']));
    if (FPlan.Script <> '') and (FScriptFile <> '') and FileExists(FScriptFile) then
      F.Add(TJSONObject.Create(['path', ExtractFileName(FScriptFile), 'sha256', HashOf(FScriptFile), 'role', 'script']));
    L := TJSONArray.Create; D := TJSONArray.Create;
    for X in M do L.Add(TJSONObject.Create(['name', X.Name, 'value', X.Value, 'unit', X.UnitName]));
    if FEdited then D.Add('A peça foi mudada à mão no MultiCAD durante o trabalho.');
    if FLoose <> '' then D.Add('Medidas que não estão na ficha: ' + FLoose);
    if Wanted <> '' then D.Add('Ajuste pedido: ' + Wanted);
    Status(FPlan.Count + 1, 'medir e salvar'); SaveState;
    if FBox.Send(SAK_RESULT, TJSONObject.Create(['files', F, 'measures', L, 'differences', D]), '', Err) = '' then
    begin Go(casFailed, 'Não foi possível avisar o MultiProject: ' + Err); Exit; end;
  end;
  if FArtifact <> '' then Tell(Format(CadTr('Pronto. Peça salva em %s.'), [FArtifact])) else Tell(CadTr('Pronto. Confira a peça e salve.'));
  if FHasRequest then Tell(CadTr('Entregue ao MultiProject.'));
  Go(casDone);
end;

{ ---------------- o relogio e a pessoa ---------------- }

procedure TCadAgent.Tick(AHold: Boolean);
begin
  if not AHold then ReadAll;
  if FHasRequest and ((FBeat = 0) or (GetTickCount64 - FBeat >= 1000)) then begin FBeat := GetTickCount64; FBox.Beat; end;
  if AHold then Exit;
  case FState of
    casPlanning: if (FReply <> nil) and FReply.Ready then TakeReply;
    casChecking: CheckStep;
    casDrawing: DrawStep;
  end;
end;

procedure TCadAgent.Close;
begin
  FReply := nil;
  if FHasRequest then FBox.Beat(True);
end;

procedure TCadAgent.UserEdited;
begin
  if FState <> casDrawing then begin FOwnWork := False; FAgreed := False; Exit; end;
  FEdited := True; Status(FPlan.Done, 'pausado: a peça foi mudada no MultiCAD', True); Tell(CadTr('Pausado, porque você mudou a peça.'));
  Go(casPaused);
end;

function TCadAgent.Cancelled: Boolean;
begin
  Result := (FState = casStopped) and (FMessage <> '');
end;

{ o que a pessoa desfez no fim da arvore volta para a fila. O que ela apagou no
  meio foi escolha dela, e fica apagado }
procedure TCadAgent.Rewind;
var N, I, K: Integer; Ids: string; First: Integer;
begin
  First := FPlan.Done; Ids := '';
  for I := FPlan.Done - 1 downto 0 do
  begin
    K := StrToIntDef(FPlan.Ids.Values[FPlan.OpId(I)], 0);
    if K = 0 then Continue;     { material nao e operacao da arvore }
    if FDoc.FindById(K) <> nil then Break;
    First := I;
  end;
  if First = FPlan.Done then Exit;
  for N := 0 to First - 1 do
    if FPlan.Ids.Values[FPlan.OpId(N)] <> '' then
    begin if Ids <> '' then Ids := Ids + ','; Ids := Ids + FPlan.OpId(N) + '=' + FPlan.Ids.Values[FPlan.OpId(N)]; end;
  FPlan.Resume(First, Ids);
end;

{ segue desenhando na peca como esta }
procedure TCadAgent.GoOn;
begin
  Rewind; FOwnWork := True;
  if not SaveModel then Exit;
  SaveState; Go(casDrawing);
end;

procedure TCadAgent.Accept;
begin
  case FState of
    casIdle, casOffer, casDone:
      if CanAsk and not FHasRequest then
      begin
        FTries := 0; FLastError := ''; BuildSheet;
        { nada vai para a IA antes de a pessoa deixar refazer }
        if HandWork and not FAgreed then begin FChecked := False; Go(casKeep); end else Ask;
      end;
    casConsent, casNoAI: Ask;
    casKeep:
      begin
        FAgreed := True;
        if FChecked then begin FRedo := FDoc.Count > EMPTY_COUNT; StartDrawing; end else Ask;
      end;
    casFailed:
      { a lista e boa e parou no meio do desenho: segue dali }
      if FChecked and FOwnWork then GoOn else begin FTries := 0; Ask; end;
  end;
end;

procedure TCadAgent.Continue_;
begin
  if FState = casPaused then GoOn
  else if (FState = casStopped) and not Cancelled then
    if FChecked then begin if FPlan.Done > 0 then GoOn else begin FRedo := FDoc.Count > EMPTY_COUNT; StartDrawing; end; end
    else begin FTries := 0; Ask; end;
end;

procedure TCadAgent.Deliver;
begin
  if FState <> casHand then Exit;
  FEdited := True; Finish;
end;

procedure TCadAgent.Stop;
begin
  if not (FState in [casPlanning, casChecking, casDrawing, casPaused]) then Exit;
  { conferindo, o que esta feito e so no documento a parte }
  if FState = casChecking then FPlan.Resume(0, '');
  FReply := nil; FreeTest; Status(FPlan.Done, 'parado no MultiCAD', True); Tell(CadTr('Parado por você.')); Go(casStopped);
end;

procedure TCadAgent.TakeOver;
begin
  FReply := nil; FreeTest; Status(FPlan.Done, 'a pessoa assumiu a peça no MultiCAD', True); Tell(CadTr('A peça está com você.')); Go(casHand);
end;

function TCadAgent.CanAsk: Boolean;
begin
  Result := FHasRequest or (FFree <> '') or ((FTaskFile <> '') and FileExists(FTaskFile));
end;

function TCadAgent.HandWork: Boolean;
begin
  Result := (FDoc.Count > EMPTY_COUNT) and not FOwnWork;
end;

procedure TCadAgent.Describe(const AText: string);
begin
  if FHasRequest or Working then Exit;
  if Trim(AText) <> FFree then begin FAnswers.Clear; FFree := Trim(AText); end;
  if (FFree <> '') and (FState in [casIdle, casOffer]) then BuildSheet;
end;

procedure TCadAgent.Extra(const AText: string);
begin
  if not Working then FExtra := Trim(AText);
end;

function TCadAgent.Wanted: string;
begin
  Result := Trim(FAdjust + LineEnding + FExtra);
end;

{ o script gravado ao lado da peca }
function TCadAgent.FileSource: string;
var L: TStringList;
begin
  Result := '';
  if (FScriptFile = '') or not FileExists(FScriptFile) then Exit;
  L := TStringList.Create;
  try
    try L.LoadFromFile(FScriptFile); Result := L.Text;
    except on E: Exception do CadLog('AGENT.SCRIPT', E.Message); end;
  finally L.Free; end;
end;

procedure TCadAgent.RunHere(const ASource: string);
begin
  if Working or (Trim(ASource) = '') then Exit;
  FReply := nil; FTries := 0; FLastError := ''; FQuestionId := ''; FByHand := True; FLoose := '';
  if FSheet.Text = '' then BuildSheet;
  { quem mandou rodar foi a pessoa: a peca que o programa refaz e a dele }
  FPlan.UseScript(ASource); FChecked := False; FEdited := FHasRequest;
  NewTest; Go(casChecking);
end;

procedure TCadAgent.Again_;
begin
  if Working then Exit;
  FReply := nil; FreeTest; FTries := 0; FLastError := '';
  if FPlan.Script <> '' then begin FOldPlan := FPlan.Script; FOldNumbers := FSheet.NumberList; end;
  BuildSheet;
  if HandWork and not FAgreed then begin FChecked := False; Go(casKeep); end else Ask;
end;

procedure TCadAgent.Saved;
begin
  if (FArtifact = '') and (FState = casDone) then SaveScript;
end;

procedure TCadAgent.Leaving(const AReason: string);
begin
  if FHasRequest and not (FState in [casDone, casIdle]) then Status(FPlan.Done, AReason, True);
end;

procedure TCadAgent.AnswerHere(const AText: string);
begin
  if (FState <> casWaiting) or FHasRequest or (Trim(AText) = '') then Exit;
  if FQuestion.Subject = '' then FQuestion.Subject := 'resposta';
  FAnswers.Add(StringReplace(FQuestion.Subject, '=', ' ', [rfReplaceAll]) + '=' + Trim(AText));
  FTries := 0; BuildSheet; Ask;
end;

end.
