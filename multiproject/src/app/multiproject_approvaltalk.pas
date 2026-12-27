unit multiproject_approvaltalk;

{ A aprovacao dentro da conversa (MA08): os cartoes e o que cada botao faz.
  A conversa (TPJChatPanel) mostra os cartoes, passa os cliques e empresta o
  campo de texto quando Asking <> ''. O que grava esta em multiproject_approval.

  Nada e presumido: a resposta de quem aprova so entra depois do Registrar, e
  "acho que aprovou" vira pergunta. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Graphics, aichatview, aiapprovallog, multisuite_controls, multiproject_types, multiproject_document,
  multiproject_approval, multiproject_lang;

type
  { o que a conversa precisa fazer depois do clique }
  TPJApprovalWish = (awNone, awAsk, awCopy, awWord, awProof, awSay, awPrepare);

  TPJApprovalTalk = class
  private type
    TAsking = (akNone, akPeople, akDays, akReason, akFix);
  private
    FDoc: TPJProject;
    FAsking: TAsking;
    FHeard: TPJHeard;
    FHas: Boolean;                 // ha uma resposta em rascunho
    FPickWhat: Boolean;            // falta dizer o que respondeu
    FSaid: string;                 // a fala que deu nela
    FRules: TAIApprovalRules;
    FEditing: Boolean;             // cartao das regras
    FDropping: Boolean;            // confirmando o "nao precisa mais"
    FReplacing: Boolean;           // a lista nova toma o lugar da antiga
    FLater: Boolean;               // agora nao, para as tarefas
    function Ask(A: TAsking; const AText: string): TPJApprovalWish;
    function DraftCard: TAIChatItem;
    function RulesCard: TAIChatItem;
    function Settle: TPJApprovalWish;
    procedure DropDraft;
    function Candidate(I: Integer): string;
  public
    WishText: string;              // texto para copiar, dizer ou comecar o campo
    Note: string;                  // aviso curto para a pessoa
    constructor Create(ADoc: TPJProject);
    { no meio de uma pergunta daqui: nada mais sobre aprovacao aparece }
    function Busy: Boolean;
    { outro projeto na tela }
    procedure Reset;
    { cartoes da vez }
    function Cards(AReadOnly: Boolean): TAIChatItems;
    { clique num cartao daqui; False = nao e daqui }
    function Press(const AId, ACaption: string; AButton: Integer; out AWish: TPJApprovalWish): Boolean;
    { a fala e sobre a aprovacao? Entao fica aqui, e nao vai para a IA }
    function Hear(const AText: string): Boolean;
    { o rotulo do campo emprestado; '' = nao esta perguntando }
    function Asking: string;
    function Enter(const AText: string): TPJApprovalWish;
    procedure CancelAsk;
    { "Informar que aprovou" }
    procedure Inform;
    procedure Proof(const AFile, AHash: string);
  end;

const
  { cartoes daqui, na ordem em que a conversa os procura }
  PJ_APPROVAL_CARDS: array[0..12] of string = ('certeza', 'desconhecido', 'quem', 'oque', 'resposta', 'largar', 'regras', 'aprovar', 'quemaprova', 'pedido', 'recusa', 'aguarda', 'preparar');

implementation

constructor TPJApprovalTalk.Create(ADoc: TPJProject);
begin
  inherited Create;
  FDoc := ADoc;
end;

procedure TPJApprovalTalk.DropDraft;
begin
  FHas := False; FPickWhat := False; FHeard := Default(TPJHeard); FSaid := '';
end;

procedure TPJApprovalTalk.Reset;
begin
  DropDraft;
  FAsking := akNone; FEditing := False; FDropping := False; FReplacing := False; FLater := False; Note := ''; WishText := '';
end;

function TPJApprovalTalk.Ask(A: TAsking; const AText: string): TPJApprovalWish;
begin
  FAsking := A; WishText := AText;
  Result := awAsk;
end;

function TPJApprovalTalk.Asking: string;
begin
  case FAsking of
    akPeople: Result := PJT('Quem aprova? Nome e contato de cada pessoa, separados por vírgula ou ponto e vírgula.');
    akDays: Result := PJT('Quantos dias para responder? 0 deixa sem prazo.');
    akReason: Result := PJT('Qual foi o motivo? Use as palavras de quem respondeu.');
    akFix: Result := PJT('Corrija a frase: quem, o quê, versão, quando e por onde.');
    else Result := '';
  end;
end;

procedure TPJApprovalTalk.CancelAsk;
begin
  FAsking := akNone; FReplacing := False;
end;

{ nome; com o contato, se houver outro igual }
function TPJApprovalTalk.Candidate(I: Integer): string;
var K, N: Integer; A: TAIApprovers;
begin
  A := FDoc.Approval.Rules.Approvers; K := FDoc.Approval.IndexOfApprover(FHeard.Candidates[I]);
  if K < 0 then Exit('');
  Result := A[K].Name;
  for N := 0 to High(A) do
    if (N <> K) and SameText(A[N].Name, A[K].Name) then Exit(Result + ' (' + A[K].Contact + ')');
end;

function TPJApprovalTalk.DraftCard: TAIChatItem;
const WHAT: array[TAIApprovalDecision] of string = ('Sim, aprovou', 'Sim, recusou', 'Sim, pediu mudança');
var I, N: Integer;
begin
  if (FHeard.Approver = '') and (FHeard.Candidates = nil) then
  begin
    Result := AIChatItem(cikCard, 'desconhecido', Format(PJT('Aprovadores: %s'), [AIApproverNames(FDoc.Approval.Rules.Approvers)]));
    Result.Title := Format(PJT('%s não está entre os aprovadores deste projeto.'), [FHeard.Name]);
    if FDoc.Approval.OpenRequest >= 0 then Result.Detail := PJT('Incluir muda a lista: o pedido em andamento é cancelado, fica no histórico, e precisa ser enviado de novo.');
    Result.Buttons := [PJT('Incluir'), PJT('Era outra pessoa'), PJT('Não é sobre a aprovação')];
  end
  else if FHeard.Approver = '' then
  begin
    Result := AIChatItem(cikCard, 'quem', '');
    Result.Title := PJT('Quem respondeu?');
    N := Length(FHeard.Candidates); if N > 5 then N := 5;
    SetLength(Result.Buttons, N + 1);
    for I := 0 to N - 1 do Result.Buttons[I] := Candidate(I);
    Result.Buttons[N] := PJT('Cancelar');
    if Length(FHeard.Candidates) > N then Result.Text := PJT('Se não estiver aqui, escreva na conversa: "Ana aprovou".');
  end
  else if FPickWhat then
  begin
    Result := AIChatItem(cikCard, 'oque', '');
    Result.Title := Format(PJT('O que %s respondeu?'), [FDoc.Approval.Rules.Approvers[FDoc.Approval.IndexOfApprover(FHeard.Approver)].Name]);
    Result.Buttons := [PJT('Aprovou'), PJT('Recusou'), PJT('Pediu mudança'), PJT('Cancelar')];
  end
  else if FHeard.Kind = hkUnsure then
  begin
    Result := AIChatItem(cikCard, 'certeza', PJT('Só registro com certeza: sem a resposta, o projeto continua esperando.'));
    Result.Title := Format(PJT('%s já respondeu mesmo?'), [FDoc.Approval.Rules.Approvers[FDoc.Approval.IndexOfApprover(FHeard.Approver)].Name]);
    Result.Buttons := [PJT(WHAT[FHeard.Decision]), PJT('Ainda não'), PJT('Não é sobre a aprovação')];
  end
  else
  begin
    Result := AIChatItem(cikCard, 'resposta', PJAnswerLine(FDoc, FHeard, Now) + '.');
    Result.Title := PJT('Registro assim?');
    if FHeard.Reason <> '' then Result.Text := Result.Text + LineEnding + Format(PJT('Motivo: "%s"'), [FHeard.Reason]);
    if FHeard.Proof <> '' then Result.Text := Result.Text + LineEnding + Format(PJT('comprovante %s'), [ExtractFileName(FHeard.Proof)]);
    Result.Detail := Format(PJT('Fica registrado como informado por %s.'), [PJOwner(FDoc)]);
    if (FDoc.Docs.Last >= 0) and (FHeard.Version < FDoc.Docs[FDoc.Docs.Last].Number) then
      Result.Detail := Format(PJT('Vale só para a versão %d. A versão %d continua esperando.'), [FHeard.Version, FDoc.Docs[FDoc.Docs.Last].Number]) + LineEnding + Result.Detail;
    if (FHeard.Decision <> aadApproved) and (FHeard.Reason = '') then
      Result.Buttons := [PJT('Escrever o motivo'), PJT('Corrigir'), PJT('Cancelar')]
    else Result.Buttons := [PJT('Registrar'), PJT('Corrigir'), PJT('Anexar comprovante'), PJT('Cancelar')];
    Result.MainButton := True;
  end;
end;

function TPJApprovalTalk.RulesCard: TAIChatItem;
const CH: array[TAIApprovalChange] of string = ('Mudança: sempre volta', 'Mudança: só escopo, prazo ou custo', 'Mudança: não volta');
var S: string;
begin
  Result := AIChatItem(cikCard, 'regras', Format(PJT('Aprovadores: %s'), [AIApproverNames(FRules.Approvers)]) + LineEnding + PJRulesText(FRules));
  Result.Title := PJT('Regras da aprovação');
  Result.Detail := PJT('Cada botão troca a opção. Nada muda antes de Guardar.');
  SetLength(Result.Buttons, 6);
  Result.Buttons[0] := PJT('Guardar');
  Result.Buttons[1] := PJT('Trocar os aprovadores');
  if FRules.Quorum = 0 then S := PJT('todos') else S := IntToStr(FRules.Quorum);
  Result.Buttons[2] := Format(PJT('Quantos aprovam: %s'), [S]);
  Result.Buttons[3] := PJT(CH[FRules.Change]);
  if FRules.DeveloperMay then Result.Buttons[4] := PJT('Quem desenvolve: pode aprovar') else Result.Buttons[4] := PJT('Quem desenvolve: não aprova');
  if FRules.Days = 0 then Result.Buttons[5] := PJT('Prazo: sem prazo') else Result.Buttons[5] := Format(PJT('Prazo em dias: %d'), [FRules.Days]);
  Result.MainButton := True;
end;

function TPJApprovalTalk.Cards(AReadOnly: Boolean): TAIChatItems;
var S: TAIApprovalStatus; M: TAIChatItem; T: string; N, I: Integer;

  procedure Add;
  begin
    if M.Accent = clNone then M.Accent := clSuiteWarning;
    if AReadOnly then M.Buttons := nil;
    SetLength(Result, Length(Result) + 1); Result[High(Result)] := M;
  end;

begin
  Result := nil;
  if FDoc.Mode <> pmAssisted then Exit;
  { a resposta pode ser de uma versao que ja passou: aparece sempre }
  if FHas then begin M := DraftCard; Add; Exit; end;
  if (FDoc.Docs.Count = 0) or (FDoc.DecisionLock <> FDoc.ApprovalLock) then Exit;
  if FDropping then
  begin
    M := AIChatItem(cikCard, 'largar', PJT('O projeto fica liberado para produzir sem ninguém aprovar.'));
    M.Title := PJT('Não precisa mais de aprovação?');
    if FDoc.Approval.OpenRequest >= 0 then
      M.Text := M.Text + ' ' + Format(PJT('O pedido %s é cancelado e fica no histórico.'), [FDoc.Approval.Requests[FDoc.Approval.OpenRequest].Id]);
    M.Buttons := [PJT('Cancelar o pedido e liberar'), PJT('Voltar')];
    if FDoc.Approval.OpenRequest < 0 then M.Buttons[0] := PJT('Liberar sem aprovação');
    Add; Exit;
  end;
  if FEditing then begin M := RulesCard; Add; Exit; end;
  S := FDoc.ApprovalStatus; N := FDoc.Docs[FDoc.Docs.Last].Number;
  case S.State of
    aasUnset:
      begin
        { decisao da pessoa: nenhum dos dois tem destaque }
        M := AIChatItem(cikCard, 'aprovar', PJT('Se precisar, nada é produzido até a pessoa aprovar.'));
        M.Title := PJT('Este projeto precisa de aprovação antes de começar?');
        M.Buttons := [PJT('Não precisa'), PJT('Precisa, e eu digo quem')];
        Add;
      end;
    aasNoApprover:
      begin
        M := AIChatItem(cikCard, 'quemaprova', PJT('Sem lista, ninguém aprova.'));
        M.Title := FDoc.ApprovalLock; M.MainButton := True;
        M.Buttons := [PJT('Dizer quem aprova'), PJT('Não precisa')];
        Add;
      end;
    aasNoRequest, aasExpired:
      begin
        M := AIChatItem(cikCard, 'pedido', PJApproversText(FDoc, Now) + LineEnding + LineEnding + PJRulesText(FDoc.Approval.Rules));
        M.Title := FDoc.ApprovalLock;
        M.Detail := PJT('O programa não envia nada sozinho. Salve o Word, copie o texto, envie como quiser e volte para marcar.');
        T := PJChangedChapters(FDoc, I);
        if T <> '' then M.Text := M.Text + LineEnding + Format(PJT('O que mudou desde a versão %d: %s.'), [I, T]);
        T := PJSelfApprover(FDoc);
        if T <> '' then M.Text := M.Text + LineEnding + Format(PJT('%s desenvolve este projeto e, pela regra, não aprova. Tire da lista ou mude a regra.'), [T]);
        M.Buttons := [PJT('Salvar em Word'), PJT('Copiar o texto'), PJT('Já enviei'), PJT('Mudar as regras'), PJT('Não precisa mais de aprovação')];
        Add;
      end;
    aasWaiting:
      begin
        M := AIChatItem(cikCard, 'aguarda', PJApproversText(FDoc, Now));
        M.Title := FDoc.ApprovalLock; M.MainButton := True;
        I := FDoc.Approval.LateDays(Now);
        if I > 0 then M.Detail := Format(PJT('Passou do prazo, em dias: %d. Lembrar gera um texto novo.'), [I])
        else M.Detail := PJT('Quando houver resposta, me conte: "a pessoa aprovou".');
        M.Buttons := [PJT('Informar a resposta…'), PJT('Lembrar'), PJT('Copiar o pedido'), PJT('Salvar em Word'), PJT('Mudar as regras'), PJT('Não precisa mais de aprovação')];
        Add;
      end;
    aasRejected:
      begin
        M := AIChatItem(cikCard, 'recusa', '"' + FDoc.Approval.Answers[S.Blocking].Reason + '"');
        if FDoc.Approval.Answers[S.Blocking].Decision = aadChanges then M.Title := Format(PJT('%s pediu mudança na versão %d'), [FDoc.Approval.Answers[S.Blocking].Name, N])
        else M.Title := Format(PJT('%s recusou a versão %d'), [FDoc.Approval.Answers[S.Blocking].Name, N]);
        M.Detail := PJApproversText(FDoc, Now) + LineEnding + PJT('Mudando o projeto, a versão nova vai para aprovação com o que mudou.');
        M.Buttons := [PJT('Quero mudar o projeto'), PJT('Informar outra resposta'), PJT('Mudar as regras')]; M.MainButton := True;
        Add;
      end;
    aasWaived, aasApproved:
      begin
        if (FDoc.Count > 0) or FLater then Exit;
        M := AIChatItem(cikCard, 'preparar', FDoc.ApprovalText);
        M.Title := PJT('Posso preparar as tarefas?'); M.Accent := clSuiteSuccess;
        M.Buttons := [PJT('Preparar as tarefas'), PJT('Agora não')]; M.MainButton := True;
        if S.State = aasWaived then begin SetLength(M.Buttons, 3); M.Buttons[2] := PJT('Precisa de aprovação, sim'); end;
        Add;
      end;
  end;
end;

function TPJApprovalTalk.Busy: Boolean;
begin
  Result := FHas or FDropping or FEditing or (FAsking <> akNone);
end;

{ com quem e o que, falta talvez o motivo }
function TPJApprovalTalk.Settle: TPJApprovalWish;
begin
  Result := awNone;
  FHas := True;
  if (FHeard.Approver <> '') and not FPickWhat and (FHeard.Kind <> hkUnsure) and (FHeard.Decision <> aadApproved) and (FHeard.Reason = '') then
    Result := Ask(akReason, '');
end;

procedure TPJApprovalTalk.Inform;
var X: TAIApprover; S: TAIApprovalStatus;
begin
  DropDraft; Note := '';
  if FDoc.Approval.RequestCount = 0 then Exit;
  FHeard.Kind := hkAnswer; FHeard.At := Now; FHeard.Version := FDoc.Approval.Requests[FDoc.Approval.RequestCount - 1].Version;
  S := FDoc.ApprovalStatus;
  { quem falta primeiro; se nao falta ninguem, quem quer mudar a resposta }
  for X in S.Missing do begin SetLength(FHeard.Candidates, Length(FHeard.Candidates) + 1); FHeard.Candidates[High(FHeard.Candidates)] := X.Id; end;
  if FHeard.Candidates = nil then
    for X in FDoc.Approval.Rules.Approvers do begin SetLength(FHeard.Candidates, Length(FHeard.Candidates) + 1); FHeard.Candidates[High(FHeard.Candidates)] := X.Id; end;
  if Length(FHeard.Candidates) = 1 then FHeard.Approver := FHeard.Candidates[0];
  FHas := FHeard.Candidates <> nil; FPickWhat := True;
end;

procedure TPJApprovalTalk.Proof(const AFile, AHash: string);
begin
  FHeard.Proof := AFile; FHeard.ProofHash := AHash;
end;

function TPJApprovalTalk.Hear(const AText: string): Boolean;
var H: TPJHeard;
begin
  Result := False; Note := '';
  H := PJHear(FDoc, AText, Now);
  if H.Kind = hkNone then Exit;
  Result := True;
  if H.Kind = hkStill then begin Note := PJT('Certo, continuo esperando.'); Exit; end;
  DropDraft; FEditing := False; FDropping := False;
  FHeard := H; FHas := True; FSaid := AText;
end;

function Used(const A: TAIApprovers; const AId: string): Boolean;
var X: TAIApprover;
begin
  for X in A do if X.Id = AId then Exit(True);
  Result := False;
end;

function TPJApprovalTalk.Enter(const AText: string): TPJApprovalWish;
var Err, S: string; A: TAIApprovers; H: TPJHeard; K: TAsking; Ok: Boolean; I: Integer; X: TAIApprover;
begin
  Result := awNone; Note := ''; Err := ''; K := FAsking; S := Trim(AText);
  case K of
    akPeople:
      begin
        A := AIReadApprovers(S);
        if A = nil then begin Note := PJT('Escreva o nome de quem aprova.'); Exit(Ask(akPeople, AText)); end;
        if FReplacing then
        begin
          { quem continua na lista continua sendo a mesma pessoa, com o que ja respondeu }
          for I := 0 to High(A) do
            for X in FRules.Approvers do
              if (X.Id <> '') and SameText(X.Name, A[I].Name) and ((A[I].Contact = '') or SameText(X.Contact, A[I].Contact)) and not Used(A, X.Id) then
              begin A[I] := X; Break; end;
          FRules.Approvers := A; FEditing := True;
        end
        else
        begin
          Ok := PJAddApprovers(FDoc, A, Err);
          if not Ok then begin Note := Err; Exit(Ask(akPeople, AText)); end;
        end;
      end;
    akDays:
      begin
        if (StrToIntDef(S, -1) < 0) or (StrToIntDef(S, -1) > 3650) then begin Note := PJT('Escreva só o número de dias.'); Exit(Ask(akDays, '')); end;
        FRules.Days := StrToInt(S);
      end;
    akReason:
      begin
        if S = '' then Exit(Ask(akReason, ''));
        FHeard.Reason := S;
      end;
    akFix:
      begin
        H := PJHear(FDoc, S, Now);
        if not (H.Kind in [hkAnswer, hkUnsure]) then begin Note := PJT('Não entendi. Exemplo: Carla aprovou a versão 1, ontem, por mensagem.'); Exit(Ask(akFix, AText)); end;
        if H.Reason = '' then H.Reason := FHeard.Reason;
        H.Proof := FHeard.Proof; H.ProofHash := FHeard.ProofHash;
        FHeard := H; FPickWhat := False;
      end;
  end;
  FAsking := akNone; FReplacing := False;
  if K = akFix then Result := Settle;
end;

function TPJApprovalTalk.Press(const AId, ACaption: string; AButton: Integer; out AWish: TPJApprovalWish): Boolean;
var Err, C: string; A: TAIApprovers;
begin
  AWish := awNone; Result := False;
  for C in PJ_APPROVAL_CARDS do if C = AId then Result := True;
  if not Result then Exit;
  Err := ''; Note := '';
  { nao era sobre isto: a fala segue para o analista }
  if ACaption = PJT('Não é sobre a aprovação') then begin WishText := FSaid; DropDraft; AWish := awSay; Exit; end;
  if (ACaption = PJT('Cancelar')) and FHas then begin DropDraft; Exit; end;
  if ACaption = PJT('Mudar as regras') then begin FRules := FDoc.Approval.Rules; FEditing := True; Exit; end;
  if ACaption = PJT('Não precisa mais de aprovação') then begin FDropping := True; Exit; end;
  if ACaption = PJT('Salvar em Word') then begin AWish := awWord; Exit; end;
  case AId of
    'desconhecido':
      if AButton = 0 then
      begin
        A := nil; SetLength(A, 1); A[0] := AIApprover(FHeard.Name, '');
        if PJAddApprovers(FDoc, A, Err) then
        begin
          A := FDoc.Approval.Rules.Approvers; FHeard.Approver := A[High(A)].Id;
          SetLength(FHeard.Candidates, 1); FHeard.Candidates[0] := FHeard.Approver;
          AWish := Settle;
        end;
      end
      else
      begin
        A := FDoc.Approval.Rules.Approvers; FHeard.Name := ''; SetLength(FHeard.Candidates, Length(A));
        for AButton := 0 to High(A) do FHeard.Candidates[AButton] := A[AButton].Id;
        if Length(A) = 1 then FHeard.Approver := A[0].Id;
        AWish := Settle;
      end;
    'quem': begin FHeard.Approver := FHeard.Candidates[AButton]; AWish := Settle; end;
    'oque': begin FHeard.Decision := TAIApprovalDecision(AButton); FPickWhat := False; AWish := Settle; end;
    'certeza': if AButton = 0 then begin FHeard.Kind := hkAnswer; AWish := Settle; end else begin DropDraft; Note := PJT('Certo, continuo esperando.'); end;
    'resposta':
      if ACaption = PJT('Escrever o motivo') then AWish := Ask(akReason, '')
      else if ACaption = PJT('Corrigir') then AWish := Ask(akFix, PJAnswerLine(FDoc, FHeard, Now))
      else if ACaption = PJT('Anexar comprovante') then AWish := awProof
      else if PJRecordAnswer(FDoc, FHeard, Err) then
      begin
        DropDraft;
        if FDoc.ApprovalStatus.State = aasWaiting then Note := Format(PJT('Registrado. Ainda falta: %s.'), [AIApproverNames(FDoc.ApprovalStatus.Missing)])
        else if FDoc.ApprovalText <> '' then Note := FDoc.ApprovalText
        else Note := PJT('Registrado.');
      end;
    'largar':
      begin FDropping := False; if AButton = 0 then PJWaiveApproval(FDoc, Err); end;
    'regras':
      case AButton of
        0: if PJSetApprovalRules(FDoc, FRules, Err) then FEditing := False;
        1: begin FReplacing := True; C := AIPeopleText(FRules.Approvers); AWish := Ask(akPeople, C); end;
        2: if Length(FRules.Approvers) > 1 then FRules.Quorum := (FRules.Quorum + 1) mod Length(FRules.Approvers);
        3: if FRules.Change = High(FRules.Change) then FRules.Change := Low(FRules.Change) else Inc(FRules.Change);
        4: FRules.DeveloperMay := not FRules.DeveloperMay;
        5: AWish := Ask(akDays, IntToStr(FRules.Days));
      end;
    'aprovar', 'quemaprova':
      if ACaption = PJT('Não precisa') then PJWaiveApproval(FDoc, Err)
      else if PJNeedApproval(FDoc, Err) then AWish := Ask(akPeople, '');
    'pedido', 'aguarda':
      if (ACaption = PJT('Copiar o texto')) or (ACaption = PJT('Copiar o pedido')) then
      begin WishText := PJRequestText(FDoc); Note := PJT('Texto copiado. Cole na mensagem e anexe o Word.'); AWish := awCopy; end
      else if ACaption = PJT('Já enviei') then PJSendRequest(FDoc, Err)
      else if ACaption = PJT('Lembrar') then
      begin
        WishText := PJRequestText(FDoc, True);
        if PJRemindRequest(FDoc) then Note := PJT('Lembrete copiado. Cole na mensagem e envie.');
        AWish := awCopy;
      end
      else Inform;
    'recusa':
      if AButton = 0 then
      begin
        with FDoc.Approval.Answers[FDoc.ApprovalStatus.Blocking] do WishText := Format(PJT('%s não aceitou esta versão: "%s". Vamos ver o que mudar.'), [Name, Reason]);
        AWish := awSay;
      end
      else Inform;
    'preparar':
      case AButton of
        0: AWish := awPrepare;
        1: FLater := True;
        2: if PJNeedApproval(FDoc, Err) and (FDoc.Approval.Rules.Approvers = nil) then AWish := Ask(akPeople, '');
      end;
  end;
  if Err <> '' then Note := Err;
end;

end.
