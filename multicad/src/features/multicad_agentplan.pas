unit multicad_agentplan;

{ MultiCAD - do pedido a peca (ficha CAD6). Sem tela.

  Recebe a tarefa do MultiProject, pede a lista de operacoes a IA, confere a
  lista inteira num documento a parte, e so entao desenha na peca aberta, uma
  operacao por Tick. No fim mede o solido e responde.

  Dois jeitos de comecar:
  - com pedido na pasta "<artefato>.agent" (docs/MENSAGENS_ENTRE_PROGRAMAS.md):
    trabalha sozinho e conversa com o MultiProject;
  - so com --task: oferece desenhar, e a pessoa responde aqui mesmo.

  Garantias:
  - lista recusada, ou que falha na conferencia, nao toca na peca aberta;
  - medida que falta vira pergunta, e nada e desenhado antes da resposta;
  - a peca e a lista sao gravadas a cada operacao: fechar no meio e abrir de
    novo continua do passo seguinte, sem repetir nenhum;
  - mexeu na peca, ele para e espera a pessoa. }

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, SysUtils, fpjson, multisuite_agentmsg, multicad_document, multicad_rebuild, multicad_agentops;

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

  { a resposta da IA, que chega depois }
  ICadPlanReply = interface
    ['{5B0C3A52-6E0B-4B0E-9E2B-7C1F0A6D4E11}']
    function Ready: Boolean;
    function Answer: string;
    function Error: string;
  end;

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
    FBeat: QWord;
    FSheetJSON: TJSONObject;
    procedure Go(AState: TCadAgentState; const AMessage: string = '');
    procedure ReadAll;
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
    procedure Status(AStep: Integer; const ADoing: string);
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

implementation

uses
  jsonparser, aisha256, aiquantity, multicad_log;

const
  MAX_TRIES = 4;                // a primeira lista e tres correcoes
  MAX_ANSWERS = 5;              // perguntas respondidas por pedido
  EMPTY_COUNT = 4;              // tres planos e a origem

constructor TCadAgent.Create(ADoc: TCadDocument; ARB: TCadRebuilder; const AArtifact, ATaskFile, ATaskId: string);
begin
  FDoc := ADoc; FRB := ARB; FArtifact := AArtifact; FTaskFile := ATaskFile; FTaskId := ATaskId;
  FSheet := TCadPlanSheet.Create; FPlan := TCadPlan.Create(FSheet); FAnswers := TStringList.Create;
  FBox := TSuiteAgentBox.Create(SuiteAgentFolder(AArtifact), sasAgent, 'MultiCAD', ATaskId, '');
end;

procedure TCadAgent.Start;
begin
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

procedure TCadAgent.Status(AStep: Integer; const ADoing: string);
var N: Integer; Err: string;
begin
  if not FHasRequest then Exit;
  N := FPlan.Count + 1; if AStep > N then N := AStep;
  if FBox.Send(SAK_STATUS, TJSONObject.Create(['step', AStep, 'steps', N, 'doing', ADoing]), '', Err) = '' then CadLog('AGENT.SEND', Err);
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
  FAdjust := M.Body.Get('adjust', '');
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

procedure TCadAgent.ReadAll;
var M: TSuiteAgentMessage; Fresh, Came, HasResult, HasQuestion: Boolean; Replies: TStringList; Cancel, Subject: string; D: TJSONData;
begin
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
  if FHasRequest then FSheet.ReadSheet(FSheetJSON) else FSheet.ReadTaskFile(FTaskFile);
  for I := 0 to FAnswers.Count - 1 do FSheet.AddSaid(FAnswers.ValueFromIndex[I], FAnswers.Names[I], 'resposta');
  FSheet.AddSaid(FAdjust, 'Ajuste pedido', 'ajuste');
end;

{ ---------------- do pedido a lista ---------------- }

{ um pedido novo, ou o mesmo de antes de fechar }
procedure TCadAgent.Begin_;
var Done, Cnt: Integer; Ids, PlanText, Numbers, Request, Sha, Err: string; Has: Boolean;
begin
  BuildSheet;
  Has := LoadState(Done, Cnt, Ids, PlanText, Numbers, Request, Sha);
  if Has and (Request = FBox.Request) and FPlan.Parse(PlanText, Err) and (FPlan.QuestionCount = 0) then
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
  FOwnWork := (FDoc.Count <= EMPTY_COUNT) or (Has and (Sha <> '') and not FDoc.Modified and SameText(Sha, HashOf(FArtifact)));
  if not FOwnWork then begin Status(0, 'esperando você no MultiCAD: a peça tem trabalho feito à mão'); Go(casKeep); Exit; end;
  Ask;
end;

procedure TCadAgent.Ask;
var S: string; R: TCadAIReady;
begin
  FreeTest; FReply := nil; FChecked := False; R := carMissing;
  if Assigned(OnReady) then R := OnReady();
  case R of
    carMissing: begin Status(0, 'falta configurar a IA no MultiCAD'); Go(casNoAI); Exit; end;
    carConsent: begin Status(0, 'esperando sua permissão no MultiCAD'); Go(casConsent); Exit; end;
  end;
  S := 'MEDIDAS DA FICHA:'#10 + FSheet.NumberList + #10'FICHA:'#10 + FSheet.Text;
  if FAdjust <> '' then
  begin
    S := S + #10#10'AJUSTE PEDIDO PELA PESSOA: ' + FAdjust + #10'Ele vale mais que a ficha. Mude só o que ele pede e devolva a lista inteira.';
    if FOldPlan <> '' then S := S + #10'A peça atual foi feita com esta lista:'#10 + FOldPlan + #10'e com estas medidas, que podem ter outro número agora:'#10 + FOldNumbers;
  end;
  if FLastError <> '' then
    S := S + #10#10'SUA LISTA ANTERIOR FOI RECUSADA: ' + FLastError + #10'A lista era:'#10 + Copy(FLastAnswer, 1, 20000) + #10'Corrija e devolva a lista inteira.';
  if FTries = 0 then Status(0, 'lendo a ficha e montando a lista de operações');
  Inc(FTries);
  FReply := OnAsk(CadPlanInstructions, S);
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

procedure TCadAgent.TakeReply;
var S, Err: string; O: TJSONObject; A: TJSONArray; I: Integer;
begin
  Err := FReply.Error; S := FReply.Answer; FReply := nil;
  if Err <> '' then
  begin
    Status(0, 'parado: a IA não respondeu'); FTries := 0; FLastError := '';
    Go(casFailed, 'A IA não respondeu: ' + Err); Exit;
  end;
  FLastAnswer := S;
  if not FPlan.Parse(S, Err) then begin Again(Err); Exit; end;
  if FPlan.QuestionCount = 0 then
  begin
    FLastError := '';
    FTestDoc := TCadDocument.Create; FTestRB := TCadRebuilder.Create(FTestDoc);
    FTestRB.UseOcct := FRB.UseOcct; FTestRB.ChordTol := FRB.ChordTol;
    Go(casChecking); Exit;
  end;
  { pergunta repetida nao chega a pessoa: a resposta ja esta na ficha }
  if Answered(FPlan.Question(0).Subject, S) then
  begin Again('você já perguntou "' + FPlan.Question(0).Subject + '", e a resposta foi: ' + S + '. Ela está na ficha. Use essa resposta.'); Exit; end;
  if FAnswers.Count >= MAX_ANSWERS then
  begin Again('já foram feitas ' + IntToStr(FAnswers.Count) + ' perguntas para esta peça. Desenhe com o que está na ficha.'); Exit; end;
  { uma pergunta por vez; a resposta entra na ficha e a lista e pedida de novo }
  FLastError := ''; FQuestion := FPlan.Question(0); FTries := 0;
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
  FreeTest; FLastError := AError; CadLog('AGENT.PLAN', Format('tentativa %d recusada: %s', [FTries, AError]));
  if FTries < MAX_TRIES then begin Ask; Exit; end;
  Status(0, 'parado: a lista da IA não passou na conferência');
  Go(casFailed, 'A lista da IA não passou na conferência: ' + AError);
  FTries := 0; FLastError := '';
end;

{ ---------------- conferir sem tocar na peca ---------------- }

procedure TCadAgent.FreeTest;
begin
  FreeAndNil(FTestRB); FreeAndNil(FTestDoc);
end;

procedure TCadAgent.CheckStep;
var Err: string;
begin
  if FPlan.Done < FPlan.Count then
  begin
    if not FPlan.Step(FTestDoc, FTestRB, Err) then Again(Err);
    Exit;
  end;
  if not FPlan.Finished(FTestRB, Err) then begin Again(Err); Exit; end;
  Err := FPlan.Mismatch(FPlan.Measure(FTestDoc, FTestRB, nil));
  { com ajuste, a peca pode sair diferente da ficha de proposito. Na ultima
    tentativa desenha assim mesmo: a medida de verdade aparece como fora }
  if (Err <> '') and (FAdjust = '') and (FTries < MAX_TRIES) then begin Again(Err); Exit; end;
  FreeTest;
  FPlan.Resume(0, ''); FChecked := True;
  { a pessoa desenhou enquanto a IA pensava: nada e apagado sem perguntar }
  if (FDoc.Count > EMPTY_COUNT) and not FOwnWork and not FAgreed then
  begin Status(0, 'esperando você no MultiCAD: a peça tem trabalho feito à mão'); Go(casKeep); Exit; end;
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
  SaveState;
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
    Status(FPlan.Done, 'parado: ' + Err); Go(casFailed, Err); Exit;
  end;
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
  if not FPlan.Finished(FRB, Err) then begin Status(FPlan.Done, 'parado: ' + Err); Go(casFailed, Err); Exit; end;
  Skipped := TStringList.Create;
  try
    M := FPlan.Measure(FDoc, FRB, Skipped);
    if Skipped.Count > 0 then CadLog('AGENT.MEASURE', 'fora da lista: ' + Skipped.CommaText);
  finally Skipped.Free; end;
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
    L := TJSONArray.Create; D := TJSONArray.Create;
    for X in M do L.Add(TJSONObject.Create(['name', X.Name, 'value', X.Value, 'unit', X.UnitName]));
    if FEdited then D.Add('A peça foi mudada à mão no MultiCAD durante o trabalho.');
    if FAdjust <> '' then D.Add('Ajuste pedido: ' + FAdjust);
    Status(FPlan.Count + 1, 'medir e salvar'); SaveState;
    if FBox.Send(SAK_RESULT, TJSONObject.Create(['files', F, 'measures', L, 'differences', D]), '', Err) = '' then
    begin Go(casFailed, 'Não foi possível avisar o MultiProject: ' + Err); Exit; end;
  end;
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
  FEdited := True; Status(FPlan.Done, 'pausado: a peça foi mudada no MultiCAD');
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
    casOffer: begin BuildSheet; Ask; end;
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
  FReply := nil; FreeTest; Status(FPlan.Done, 'parado no MultiCAD'); Go(casStopped);
end;

procedure TCadAgent.TakeOver;
begin
  FReply := nil; FreeTest; Status(FPlan.Done, 'a pessoa assumiu a peça no MultiCAD'); Go(casHand);
end;

procedure TCadAgent.AnswerHere(const AText: string);
begin
  if (FState <> casWaiting) or FHasRequest or (Trim(AText) = '') then Exit;
  if FQuestion.Subject = '' then FQuestion.Subject := 'resposta';
  FAnswers.Add(StringReplace(FQuestion.Subject, '=', ' ', [rfReplaceAll]) + '=' + Trim(AText));
  FTries := 0; BuildSheet; Ask;
end;

end.
