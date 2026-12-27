unit multiproject_approval;

{ Aprovacao do projeto (MA08): o que a pessoa faz com a regra guardada em
  TPJProject.Approval (TAIApprovalLog, da CHATGPT).

  - Quem trava e solta e TPJProject.ApprovalLock, dentro do DecisionLock.
  - PJHear entende "a Carla aprovou", sem IA. So monta um rascunho: quem grava e
    PJRecordAnswer, depois do sim da pessoa. "Acho que ela aprovou" nunca vira
    resposta.
  - O programa nao envia nada: PJRequestText da o texto para a pessoa enviar.
  - Nada daqui entra no desfazer: corrige-se com outra resposta.

  Sem tela. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, aiapprovallog, aidocversions, multiproject_types, multiproject_document, multiproject_lang;

type
  TPJHeardKind = (hkNone, hkUnsure, hkStill, hkAnswer);

  TPJHeard = record
    Kind: TPJHeardKind;
    Decision: TAIApprovalDecision;
    Approver: string;          // Id; '' = falta saber quem
    Candidates: TPJStrings;    // Ids, quando mais de um serve
    Name: string;              // nome dito que nao esta na lista
    Version: Integer;
    At: TDateTime;
    Through, Reason: string;
    Proof, ProofHash: string;
  end;

{ quem conduz o projeto, para assinar o que registra }
function PJOwner(P: TPJProject): string;

function PJSetApprovalRules(P: TPJProject; const R: TAIApprovalRules; out Err: string): Boolean;
function PJWaiveApproval(P: TPJProject; out Err: string): Boolean;
function PJNeedApproval(P: TPJProject; out Err: string): Boolean;
{ acrescenta a lista; '' em Err }
function PJAddApprovers(P: TPJProject; const A: TAIApprovers; out Err: string): Boolean;
function PJSendRequest(P: TPJProject; out Err: string): Boolean;
function PJRemindRequest(P: TPJProject): Boolean;
function PJRecordAnswer(P: TPJProject; const H: TPJHeard; out Err: string): Boolean;
{ depois de confirmar uma versao: a regra pode manter a aprovacao da anterior }
procedure PJCarryApproval(P: TPJProject);

{ entende a fala. AToday = agora }
function PJHear(P: TPJProject; const AText: string; ANow: TDateTime): TPJHeard;
{ "Carla Souza aprovou a versao 3, hoje, por mensagem." }
function PJAnswerLine(P: TPJProject; const H: TPJHeard; ANow: TDateTime): string;

{ texto curto para a pessoa enviar com o Word }
function PJRequestText(P: TPJProject; AReminder: Boolean = False): string;
{ "4. Requisitos, 5. Especificacoes"; '' = nada, ou nao ha versao pedida antes }
function PJChangedChapters(P: TPJProject; out ASince: Integer): string;
{ "Todos precisam aprovar. Mudanca no projeto volta para aprovacao." }
function PJRulesText(const R: TAIApprovalRules): string;
{ uma linha por aprovador, com a situacao e ha quanto tempo }
function PJApproversText(P: TPJProject; ANow: TDateTime): string;
{ pedidos, respostas e mudancas de regra, do mais novo para o mais velho }
function PJApprovalHistory(P: TPJProject): string;
{ aprovador que tambem desenvolve, sem a regra deixar; '' = nenhum }
function PJSelfApprover(P: TPJProject): string;
{ "hoje", "ontem" ou a data }
function PJDayText(D, ANow: TDateTime): string;

implementation

uses aiquantity, aijsonutils;

const
  { se nada disto mudou, a regra "so se mudar escopo, prazo ou custo" mantem }
  SCOPE_CHAPTERS: array[0..6] of string = ('what', 'how', 'requirements', 'specs', 'time_cost', 'out', 'done');
  LINES: array[TAIApprovalDecision] of string = ('%s aprovou a versão %d', '%s recusou a versão %d', '%s pediu mudança na versão %d');

function PJOwner(P: TPJProject): string;
begin
  Result := Trim(P.Author);
  if Result = '' then Result := PJT('Responsável pelo projeto');
end;

function PJSetApprovalRules(P: TPJProject; const R: TAIApprovalRules; out Err: string): Boolean;
begin
  Result := P.Approval.SetRules(R, PJOwner(P), Now, Err);
  if Result then P.Modified := True;
end;

function PJWaiveApproval(P: TPJProject; out Err: string): Boolean;
var R: TAIApprovalRules;
begin
  R := P.Approval.Rules; R.Need := aanWaived;
  Result := PJSetApprovalRules(P, R, Err);
end;

function PJNeedApproval(P: TPJProject; out Err: string): Boolean;
var R: TAIApprovalRules;
begin
  R := P.Approval.Rules; R.Need := aanNeeded;
  Result := PJSetApprovalRules(P, R, Err);
end;

function PJAddApprovers(P: TPJProject; const A: TAIApprovers; out Err: string): Boolean;
var R: TAIApprovalRules; X: TAIApprover;
begin
  if A = nil then begin Err := PJT('Escreva o nome de quem aprova.'); Exit(False); end;
  R := P.Approval.Rules; R.Need := aanNeeded; R.Approvers := Copy(R.Approvers);
  for X in A do begin SetLength(R.Approvers, Length(R.Approvers) + 1); R.Approvers[High(R.Approvers)] := X; end;
  Result := PJSetApprovalRules(P, R, Err);
end;

function PJSendRequest(P: TPJProject; out Err: string): Boolean;
begin
  Result := False; Err := '';
  { ainda ha o que resolver antes: a versao nao esta pronta para ninguem ler }
  if (P.Docs.Last < 0) or (P.DecisionLock <> P.ApprovalLock) then begin Err := P.DecisionLock; Exit; end;
  Result := P.Approval.AddRequest(P.Docs[P.Docs.Last].Number, P.Docs[P.Docs.Last].Print, PJOwner(P), Now, Err) <> '';
  if Result then P.Modified := True;
end;

function PJRemindRequest(P: TPJProject): Boolean;
begin
  Result := P.Approval.Remind(Now);
  if Result then P.Modified := True;
end;

function PJRecordAnswer(P: TPJProject; const H: TPJHeard; out Err: string): Boolean;
var A: TAIApprovalAnswer;
begin
  A := Default(TAIApprovalAnswer);
  A.Approver := H.Approver; A.Version := H.Version; A.Decision := H.Decision; A.Reason := H.Reason; A.Through := H.Through;
  A.Form := aafReported; A.By := PJOwner(P); A.At := H.At; A.Proof := H.Proof; A.ProofHash := H.ProofHash;
  Result := P.Approval.Respond(A, P.Author, Now, Err);
  if Result then P.Modified := True;
end;

procedure PJCarryApproval(P: TPJProject);
var I, K, N: Integer; A, B: TAIDocChapters; S: string;
begin
  I := P.Docs.Last;
  if (I < 1) or (P.Approval.Rules.Need <> aanNeeded) or (P.Approval.Rules.Change = aacAlways) then Exit;
  { a ultima versao aprovada antes desta }
  K := I - 1;
  while (K >= 0) and (P.Approval.Status(P.Docs[K].Number, P.Docs[K].Print).State <> aasApproved) do Dec(K);
  if K < 0 then Exit;
  if P.Approval.Rules.Change = aacScope then
  begin
    A := nil; B := nil;
    for S in SCOPE_CHAPTERS do
    begin
      N := AIDocChapterIndex(P.Docs[K].Chapters, S); if N >= 0 then begin SetLength(A, Length(A) + 1); A[High(A)] := P.Docs[K].Chapters[N]; end;
      N := AIDocChapterIndex(P.Docs[I].Chapters, S); if N >= 0 then begin SetLength(B, Length(B) + 1); B[High(B)] := P.Docs[I].Chapters[N]; end;
    end;
    AIDocCompare(A, B, N);
    if N > 0 then Exit;
  end;
  if P.Approval.Carry(P.Docs[K].Number, P.Docs[K].Print, P.Docs[I].Number, P.Docs[I].Print, Now) then P.Modified := True;
end;

{ ---------------- a fala ---------------- }

const
  STILL: array[0..7] of string = (' ainda nao ', ' nao respond', ' not yet ', ' has not ', ' todavia no ', ' aun no ', ' pas encore ', ' noch nicht ');
  UNSURE: array[0..24] of string = (' acho ', ' achei ', ' talvez ', ' parece ', ' deve ', ' vai ', ' se ', ' quando ', ' creio ', ' imagino ', ' acredito ',
    ' quase ', ' think ', ' maybe ', ' if ', ' will ', ' creo ', ' quiza', ' forse ', ' penso ', ' crois ', ' peut ', ' vielleicht ', ' glaube ', ' wenn ');
  NO: array[0..19] of string = (' nao aprov', ' nao foi aprov', ' nao libero', ' nao autoriz', ' recusou', ' recusaram', ' reprovou', ' rejeit', ' vetou',
    ' not approve', ' t approve', ' reject', ' declined', ' no aprob', ' rechaz', ' non ha approv', ' rifiut', ' pas approuve', ' nicht genehmigt', ' abgelehnt');
  CHANGE: array[0..14] of string = (' pediu mudanca', ' pediu para mudar', ' pediu pra mudar', ' pediu alterac', ' pediu para alterar', ' pediu ajuste', ' pediu corre', ' pediu para corrigir',
    ' quer mudar', ' quer mudanca', ' asked for change', ' requested change', ' pidio cambio', ' chiesto modific', ' demande des modif');
  YES: array[0..13] of string = (' aprovou', ' aprovaram', ' aprovado', ' aprovada', ' liberou', ' autorizou', ' deu ok', ' deu o ok', ' approved', ' aprobo', ' aprobado', ' approvato', ' approuve', ' genehmigt');
  { quem respondeu, dito sem nome }
  SOMEONE: array[0..11] of string = (' aprovador', ' ele ', ' ela ', ' eles ', ' elas ', ' projeto ', ' versao ', ' documentacao ', ' todos ', ' project ', ' version ', ' approver');
  NOT_NAMES: array[0..18] of string = ('a', 'o', 'as', 'os', 'ele', 'ela', 'eles', 'elas', 'projeto', 'versao', 'foi', 'sim', 'ja', 'hoje', 'ontem', 'aprovador', 'aprovadora', 'the', 'todos');

function Flat(const S: string): string;
var I: Integer;
begin
  Result := AIFold(S);
  for I := 1 to Length(Result) do
    if Result[I] in [#0..#31, ',', '.', ';', ':', '!', '?', '"', '''', '(', ')', '-', '*'] then Result[I] := ' ';
  while Pos('  ', Result) > 0 do Result := StringReplace(Result, '  ', ' ', [rfReplaceAll]);
  Result := ' ' + Trim(Result) + ' ';
end;

{ onde comeca o primeiro achado; 0 = nenhum }
function Find(const L: array of string; const S: string): Integer;
var I, K: Integer;
begin
  Result := 0;
  for I := 0 to High(L) do
  begin
    K := Pos(L[I], S);
    if (K > 0) and ((Result = 0) or (K < Result)) then Result := K;
  end;
end;

{ o miolo da frase traduzida: "aprovou a versao" }
function Middle(D: TAIApprovalDecision): string;
var S: string; K: Integer;
begin
  S := StringReplace(StringReplace(PJT(LINES[D]), '%s', '|', []), '%d', '|', []);
  { o maior pedaco entre os dois }
  Result := '';
  repeat
    K := Pos('|', S); if K = 0 then K := Length(S) + 1;
    if Length(Trim(Copy(S, 1, K - 1))) > Length(Result) then Result := Trim(Copy(S, 1, K - 1));
    Delete(S, 1, K);
  until S = '';
  Result := Trim(Flat(Result));
end;

function IsName(const W: string): Boolean;
var S: string;
begin
  Result := (Length(W) > 1) and ((W[1] in ['A'..'Z']) or ((W[1] = #$C3) and (W[2] in [#$80..#$9E])));
  if Result then
    for S in NOT_NAMES do if Trim(Flat(W)) = S then Exit(False);
end;

{ os nomes logo antes do verbo: "o Pedro Alves nao aprovou" }
function NameBefore(const AText: string): string;
var L: TStringList; I, K: Integer; F: string;
begin
  Result := '';
  L := TStringList.Create;
  try
    L.Delimiter := ' '; L.StrictDelimiter := True; L.QuoteChar := #0;
    L.DelimitedText := StringReplace(StringReplace(AText, LineEnding, ' ', [rfReplaceAll]), ',', ' ', [rfReplaceAll]);
    for I := 0 to L.Count - 1 do
    begin
      F := Flat(L[I]);
      if (Find(YES, F) = 0) and (Find(NO, F) = 0) and (F <> ' pediu ') and (F <> ' deu ') and (F <> ' quer ') then Continue;
      K := I - 1;
      while (K >= 0) and ((Flat(L[K]) = ' nao ') or (Flat(L[K]) = ' ja ') or (Trim(L[K]) = '')) do Dec(K);
      while (K >= 0) and IsName(L[K]) do begin Result := Trim(L[K] + ' ' + Result); Dec(K); end;
      if Result <> '' then Exit;
    end;
  finally
    L.Free;
  end;
end;

{ aprovadores que a fala pode estar citando }
function Named(P: TPJProject; const S: string): TPJStrings;
var X: TAIApprover; Full, Some_: TPJStrings; F, W, C: string; K, Best: Integer;

  procedure Put(var L: TPJStrings);
  begin SetLength(L, Length(L) + 1); L[High(L)] := X.Id; end;

begin
  Full := nil; Some_ := nil; Best := 0;
  for X in P.Approval.Rules.Approvers do
  begin
    F := Flat(X.Name); C := Trim(Flat(X.Contact));
    { duas pessoas com o mesmo nome: o contato decide }
    if (C <> '') and (Pos(' ' + C + ' ', S) > 0) then begin Result := nil; Put(Result); Exit; end;
    if Pos(F, S) > 0 then
    begin
      if Length(F) > Best then begin Full := nil; Best := Length(F); end;
      if Length(F) = Best then Put(Full);
      Continue;
    end;
    { um dos nomes basta, se tiver ao menos tres letras }
    F := Trim(F) + ' ';
    while F <> '' do
    begin
      K := Pos(' ', F); W := Copy(F, 1, K - 1); Delete(F, 1, K);
      if (Length(W) >= 3) and (Pos(' ' + W + ' ', S) > 0) then begin Put(Some_); Break; end;
    end;
  end;
  if Full <> nil then Result := Full else Result := Some_;
end;

{ dd/mm ou dd/mm/aaaa }
function SaidDate(const S: string; ANow: TDateTime; out D: TDateTime): Boolean;
var L: TStringList; W: string; A: TStringArray; Y, M, T: Word; I: Integer;
begin
  Result := False;
  L := TStringList.Create;
  try
    L.Delimiter := ' '; L.StrictDelimiter := True; L.DelimitedText := Trim(S);
    for I := 0 to L.Count - 1 do
    begin
      W := L[I];
      if Pos('/', W) = 0 then Continue;
      A := W.Split(['/']);
      if (Length(A) < 2) or (Length(A) > 3) then Continue;
      DecodeDate(ANow, Y, M, T);
      if Length(A) = 3 then begin Y := StrToIntDef(A[2], 0); if Y < 100 then Inc(Y, 2000); end;
      if not TryEncodeDate(Y, StrToIntDef(A[1], 0), StrToIntDef(A[0], 0), D) then Continue;
      { 28/12 dito em janeiro: do ano passado }
      if (Length(A) = 2) and (D > ANow) then D := IncMonth(D, -12);
      D := D + 0.5; if D > ANow then D := ANow;
      Exit(True);
    end;
  finally
    L.Free;
  end;
end;

{ o numero depois de "versao", ou da palavra que faz esse papel na frase traduzida }
function SaidVersion(const S: string): Integer;
var L: TPJStrings; D: TAIApprovalDecision; K: Integer; W, N: string;
begin
  Result := 0; L := nil; SetLength(L, 6);
  L[0] := 'versao '; L[1] := 'version '; L[2] := 'versione ';
  for D := Low(D) to High(D) do
  begin
    W := PJT(LINES[D]); W := Trim(Copy(W, 1, Pos('%d', W) - 1));
    K := Length(W); while (K > 0) and (W[K] <> ' ') do Dec(K);
    L[3 + Ord(D)] := Trim(Flat(Copy(W, K + 1, MaxInt))) + ' ';
  end;
  for W in L do
  begin
    K := Pos(W, S);
    if (K = 0) or (W = ' ') then Continue;
    Inc(K, Length(W)); N := '';
    while (K <= Length(S)) and (S[K] in ['0'..'9']) do begin N := N + S[K]; Inc(K); end;
    Result := StrToIntDef(N, 0);
    if Result > 0 then Exit;
  end;
end;

function Reason(const S: string): string;
const MARKS: array[0..3] of string = (':', ' porque ', ' pois ', ' because ');
var M: string; K: Integer;
begin
  Result := '';
  for M in MARKS do
  begin
    K := Pos(M, S);
    if K > 0 then Exit(Trim(Copy(S, K + Length(M), MaxInt)));
  end;
end;

function PJHear(P: TPJProject; const AText: string; ANow: TDateTime): TPJHeard;
const WAYS: array[0..3] of string = ('por mensagem', 'por e-mail', 'por telefone', 'pessoalmente');
  STEMS: array[0..9] of string = ('0 mensagem', '0 whatsapp', '0 zap', '1 e mail', '1 email', '2 telefone', '2 ligacao', '2 ligou', '3 pessoalmente', '3 reuniao');
var S, T: string; D: TAIApprovalDecision; K: Integer; Hit: Boolean; X: TAIApprover;
begin
  Result := Default(TPJHeard);
  if (P.Mode <> pmAssisted) or (P.Approval.Rules.Need <> aanNeeded) or (P.Approval.RequestCount = 0) or (Length(AText) > 600) then Exit;
  S := Flat(AText);
  { a mais forte primeiro: "nao aprovou" tambem tem "aprovou" }
  Hit := True;
  if Find(NO, S) > 0 then Result.Decision := aadRejected
  else if Find(CHANGE, S) > 0 then Result.Decision := aadChanges
  else if Find(YES, S) > 0 then Result.Decision := aadApproved
  else
  begin
    Hit := False;
    for D := Low(D) to High(D) do
      if (Middle(D) <> '') and (Pos(Middle(D), S) > 0) then begin Hit := True; Result.Decision := D; end;
  end;
  if not Hit then Exit;
  Result.Candidates := Named(P, S);
  if Result.Candidates = nil then Result.Name := NameBefore(AText);
  { "material aprovado pelo Inmetro" nao e resposta de ninguem }
  if (Result.Candidates = nil) and (Result.Name = '') and (Find(SOMEONE, S) = 0) then Exit(Default(TPJHeard));
  if (Result.Candidates = nil) and (Result.Name = '') then
    for X in P.Approval.Rules.Approvers do
    begin SetLength(Result.Candidates, Length(Result.Candidates) + 1); Result.Candidates[High(Result.Candidates)] := X.Id; end;
  if Length(Result.Candidates) = 1 then Result.Approver := Result.Candidates[0];
  if Find(STILL, S) > 0 then begin Result.Kind := hkStill; Exit; end;
  Result.Kind := hkAnswer;
  if (Find(UNSURE, S) > 0) or (Pos('?', AText) > 0) then Result.Kind := hkUnsure;
  Result.Version := SaidVersion(S);
  if Result.Version = 0 then Result.Version := P.Approval.Requests[P.Approval.RequestCount - 1].Version;
  Result.At := ANow;
  if Pos(' anteontem ', S) > 0 then Result.At := Trunc(ANow) - 2 + 0.5
  else if (Pos(' ontem ', S) > 0) or (Pos(Flat(PJT('ontem')), S) > 0) then Result.At := Trunc(ANow) - 1 + 0.5
  else SaidDate(S, ANow, Result.At);
  if Result.At <= 0 then Result.At := ANow;
  for T in STEMS do
    if (Result.Through = '') and (Pos(Copy(T, 2, MaxInt), S) > 0) then Result.Through := PJT(WAYS[StrToInt(T[1])]);
  for K := 0 to High(WAYS) do
    if (Result.Through = '') and (Pos(Trim(Flat(PJT(WAYS[K]))), S) > 0) then Result.Through := PJT(WAYS[K]);
  if Result.Decision <> aadApproved then Result.Reason := Reason(AText);
end;

function PJDayText(D, ANow: TDateTime): string;
begin
  if Trunc(D) = Trunc(ANow) then Result := PJT('hoje')
  else if Trunc(D) = Trunc(ANow) - 1 then Result := PJT('ontem')
  else Result := FormatDateTime('dd"/"mm"/"yyyy', D);
end;

function PJAnswerLine(P: TPJProject; const H: TPJHeard; ANow: TDateTime): string;
var K: Integer; S: string;
begin
  K := P.Approval.IndexOfApprover(H.Approver);
  if K < 0 then S := H.Name else S := P.Approval.Rules.Approvers[K].Name;
  Result := Format(PJT(LINES[H.Decision]), [S, H.Version]) + ', ' + PJDayText(H.At, ANow);
  if H.Through <> '' then Result := Result + ', ' + H.Through;
end;

{ ---------------- textos ---------------- }

function PJChangedChapters(P: TPJProject; out ASince: Integer): string;
var I, K, N, C, X: Integer; A, B: TAIDocChapters;
begin
  Result := ''; ASince := 0; I := P.Docs.Last;
  if I < 1 then Exit;
  for K := P.Approval.RequestCount - 1 downto 0 do
  begin
    N := P.Docs.IndexOf(P.Approval.Requests[K].Version);
    if (N < 0) or (N >= I) then Continue;
    ASince := P.Docs[N].Number;
    for C := 0 to High(P.Docs[I].Chapters) do
    begin
      A := nil; B := nil; SetLength(B, 1); B[0] := P.Docs[I].Chapters[C];
      X := AIDocChapterIndex(P.Docs[N].Chapters, B[0].Id);
      if X >= 0 then begin SetLength(A, 1); A[0] := P.Docs[N].Chapters[X]; end;
      AIDocCompare(A, B, X);
      if X = 0 then Continue;
      if Result <> '' then Result := Result + ', ';
      Result := Result + B[0].Title;
    end;
    Exit;
  end;
end;

function PJRequestText(P: TPJProject; AReminder: Boolean): string;
var V: TAIDocVersion; S: string; N, Q: Integer;
begin
  Result := '';
  if P.Docs.Last < 0 then Exit;
  V := P.Docs[P.Docs.Last]; Q := P.Approval.RequestOf(V.Number);
  if AReminder and (Q >= 0) then
    Result := Format(PJT('Lembrete: o pedido enviado em %s ainda aguarda a sua resposta.'), [FormatDateTime('dd"/"mm"/"yyyy', P.Approval.Requests[Q].SentAt)]) + LineEnding + LineEnding;
  Result := Result + Format(PJT('Projeto: %s'), [P.Name]) + LineEnding;
  if Trim(P.ObjectiveShort) <> '' then Result := Result + Trim(P.ObjectiveShort) + LineEnding;
  Result := Result + LineEnding + Format(PJT('Peço a sua aprovação da versão %d da documentação, de %s, que vai em anexo.'), [V.Number, FormatDateTime('dd"/"mm"/"yyyy', V.CreatedAt)]) + LineEnding +
    PJT('Leia e responda se aprova, se recusa ou o que precisa mudar, com o motivo.') + LineEnding;
  S := PJChangedChapters(P, N);
  if S <> '' then Result := Result + LineEnding + Format(PJT('O que mudou desde a versão %d: %s.'), [N, S]) + LineEnding;
  Result := Result + LineEnding + PJT('Nada é produzido antes da sua resposta. Depois da aprovação, começa a preparação das tarefas.') + LineEnding;
end;

function PJRulesText(const R: TAIApprovalRules): string;
const CH: array[TAIApprovalChange] of string = ('Mudança no projeto volta para aprovação.', 'Só volta para aprovação se mudar escopo, prazo ou custo.', 'Mudança no projeto não volta para aprovação.');
begin
  if Length(R.Approvers) < 2 then Result := ''
  else if R.Quorum = 0 then Result := PJT('Todos precisam aprovar.') + ' '
  else if R.Quorum = 1 then Result := PJT('Basta um aprovar.') + ' '
  else Result := Format(PJT('Precisam aprovar: %d de %d.'), [R.Quorum, Length(R.Approvers)]) + ' ';
  Result := Result + PJT(CH[R.Change]);
  if R.DeveloperMay then Result := Result + ' ' + PJT('Quem desenvolve pode aprovar.');
  if R.Days > 0 then Result := Result + ' ' + Format(PJT('Prazo para responder, em dias: %d.'), [R.Days]);
end;

function Did(const A: TAIApprovalAnswer): string;
const DONE: array[TAIApprovalDecision] of string = ('aprovou', 'recusou', 'pediu mudança');
begin
  Result := PJT(DONE[A.Decision]);
  if A.Form = aafDirect then Result := Result + ', ' + PJT('no sistema') else Result := Result + ', ' + Format(PJT('informado por %s'), [A.By]);
end;

function PJApproversText(P: TPJProject; ANow: TDateTime): string;
var S: TAIApprovalStatus; I, K, N: Integer; T: string;
begin
  Result := '';
  S := P.ApprovalStatus;
  for I := 0 to High(P.Approval.Rules.Approvers) do
  begin
    K := -1; if I <= High(S.Answers) then K := S.Answers[I];
    if K >= 0 then T := Did(P.Approval.Answers[K]) + ', ' + PJDayText(P.Approval.Answers[K].At, ANow)
    else if (S.State = aasWaiting) and (S.Request >= 0) then
    begin
      N := Trunc(ANow) - Trunc(P.Approval.Requests[S.Request].SentAt);
      if N <= 0 then T := PJT('aguardando desde hoje') else T := Format(PJT('aguardando, dias: %d'), [N]);
    end
    else begin T := P.Approval.Rules.Approvers[I].Contact; if T = '' then T := PJT('sem contato'); end;
    if Result <> '' then Result := Result + LineEnding;
    Result := Result + '• ' + P.Approval.Rules.Approvers[I].Name + ': ' + T;
  end;
end;

function PJApprovalHistory(P: TPJProject): string;
type TLine = record At: TDateTime; Key, Text: string; end;
var L: array of TLine; I, K: Integer; X: TLine; E: TAIApprovalEvent; A: TAIApprovalAnswer; S: string;

  procedure Put(AAt: TDateTime; const T: string);
  begin
    if T = '' then Exit;
    SetLength(L, Length(L) + 1); L[High(L)].At := AAt; L[High(L)].Text := T;
    { a ordem usa a hora como vai para o arquivo: abrir de novo nao troca as linhas }
    L[High(L)].Key := AIDateToISO(AAt);
  end;

begin
  Result := ''; L := nil;
  for I := 0 to P.Approval.EventCount - 1 do
  begin
    E := P.Approval.Events[I]; S := '';
    case E.Kind of
      'need': if E.ToText = 'no' then S := Format(PJT('%s dispensou a aprovação'), [E.By]) else S := Format(PJT('%s disse que precisa de aprovação'), [E.By]);
      'approvers': S := Format(PJT('Aprovadores: %s'), [E.ToText]);
      'cancel': S := Format(PJT('Pedido %s cancelado'), [E.FromText]);
      'remind': S := Format(PJT('Lembrete do pedido %s'), [E.ToText]);
      'carry': S := Format(PJT('A aprovação da versão %s passou a valer para a %s'), [E.FromText, E.ToText]);
      else S := Format(PJT('%s mudou as regras da aprovação'), [E.By]);
    end;
    { trocar varias regras de uma vez e uma linha so }
    if (Length(L) > 0) and (L[High(L)].Text = S) and (L[High(L)].At = E.At) then Continue;
    Put(E.At, S);
  end;
  for I := 0 to P.Approval.RequestCount - 1 do
    Put(P.Approval.Requests[I].SentAt, Format(PJT('Pedido %s: versão %d enviada por %s'), [P.Approval.Requests[I].Id, P.Approval.Requests[I].Version, P.Approval.Requests[I].By]));
  for I := 0 to P.Approval.AnswerCount - 1 do
  begin
    A := P.Approval.Answers[I];
    S := A.Name + ' ' + Did(A) + ' (' + Format(PJT('versão %d'), [A.Version]) + ')';
    if A.Reason <> '' then S := S + ', "' + A.Reason + '"';
    if A.Proof <> '' then S := S + ', ' + Format(PJT('comprovante %s'), [ExtractFileName(A.Proof)]);
    Put(A.RecordedAt, S);
  end;
  for I := 1 to High(L) do
  begin
    X := L[I]; K := I - 1;
    while (K >= 0) and (L[K].Key <= X.Key) do begin L[K + 1] := L[K]; Dec(K); end;
    L[K + 1] := X;
  end;
  for I := 0 to High(L) do
  begin
    if Result <> '' then Result := Result + LineEnding;
    Result := Result + FormatDateTime('dd"/"mm"/"yyyy', L[I].At) + '  ' + L[I].Text;
  end;
end;

function PJSelfApprover(P: TPJProject): string;
var X: TAIApprover;
begin
  Result := '';
  if P.Approval.Rules.DeveloperMay or (Trim(P.Author) = '') then Exit;
  for X in P.Approval.Rules.Approvers do if SameText(X.Name, Trim(P.Author)) then Exit(X.Name);
end;

end.
