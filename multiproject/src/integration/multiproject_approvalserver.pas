unit multiproject_approvalserver;

{ A aprovacao feita pelo proprio aprovador (MA12). Os dois lados da conversa com o
  banco: quem aprova entra, le e responde; quem conduz convida, pede e recebe.

  A regra mora no banco (sql/migrations/008_approval_functions.sql). Aqui so se
  chama e se traduz a resposta. A senha nunca sai deste computador: vai o
  resultado de aipasswordkey, e o banco guarda o SHA-256 dele. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Base64, fpjson, jsonparser, aiapprovallog, aidocversions, aipasswordkey, aijsonutils,
  multiproject_types, multiproject_document, multiproject_approval, multiproject_lang;

type
  { sem ligacao com o banco. A mensagem ja e para a pessoa, sem endereco nem senha }
  EPJServer = class(Exception);

  { quem leva a chamada: PostgreSQL, ou um faz de conta no teste }
  TPJServerLink = class
  public
    function Call(const AName: string; const AArgs: array of string): TJSONObject; virtual; abstract;
  end;

  TPJServerState = (ssOk, ssWrong, ssBlocked, ssExpired, ssSession, ssRole, ssReplaced, ssCancelled, ssAnswered, ssReason,
    ssRefused, ssProject, ssPeople, ssInvited, ssRegistered, ssOffline);

  TPJApprovalItem = record
    Id, Project, Print, By: string;
    Version: Integer;
    SentAt, AnsweredAt: TDateTime;       // hora do banco, no fuso deste computador
    State: TPJServerState;               // ssOk = aberto; ssAnswered, ssReplaced, ssCancelled
    Decision: TAIApprovalDecision;
    NewerId: string;                     // a versao que tomou o lugar
    NewerVersion: Integer;
  end;
  TPJApprovalItems = array of TPJApprovalItem;

  TPJApprovalNote = record Chapter, Quote, Text: string; end;
  TPJApprovalNotes = array of TPJApprovalNote;

  { o lado de quem aprova }
  TPJApprover = class
  private
    FLink: TPJServerLink;
    FToken: string;
    function Ask(const AName: string; const AArgs: array of string; out AState: TPJServerState): TJSONObject;
    function Opened(O: TJSONObject; AState: TPJServerState): TPJServerState;
  public
    Email, Name: string;
    Seconds: Integer;                    // quanto esperar, em ssBlocked
    Problem: string;                     // o que dizer, em ssOffline
    { fica dono da ligacao }
    constructor Create(ALink: TPJServerLink);
    destructor Destroy; override;
    function Login(const AEmail, APassword: string): TPJServerState;
    { primeira vez, com o codigo do convite }
    function Join(const AEmail, ACode, APassword: string): TPJServerState;
    procedure Leave;
    function List(out AItems: TPJApprovalItems): TPJServerState;
    { a versao pedida, a anterior que esta pessoa pode ter visto e as imagens }
    function Read(AId: string; out AItem: TPJApprovalItem; out ANew, AOld: TAIDocVersion; AImages: TStrings): TPJServerState;
    function Answer(var AItem: TPJApprovalItem; ADecision: TAIApprovalDecision; const AReason: string; const ANotes: TPJApprovalNotes): TPJServerState;
    function Inside: Boolean;
    { para perguntar a lista fora da linha da tela }
    property Token: string read FToken;
  end;

  TPJPersonState = (psAsked, psInvited, psExpired, psRegistered);
  TPJPerson = record
    Name, Email: string;
    State: TPJPersonState;
    Project, By: string;                 // em psAsked: para que projeto, e quem pediu
    Projects: Integer;                   // em quantos aprova
  end;
  TPJPeople = array of TPJPerson;

  { o lado de quem conduz o projeto }
  TPJApprovalOwner = class
  private
    FLink: TPJServerLink;
  public
    constructor Create(ALink: TPJServerLink);
    destructor Destroy; override;
    { a situacao de quem esta na lista do projeto; quem nao aparece ainda nao foi cadastrado }
    function People(P: TPJProject; const AProjectId: string; out AList: TPJPeople): TPJServerState;
    { pede o cadastro ao administrador }
    function AskFor(P: TPJProject; const AProjectId, AName, AEmail: string): TPJServerState;
    { a ultima versao documentada. AImages: hash=arquivo }
    function Send(P: TPJProject; const AProjectId: string; AImages: TStrings): TPJServerState;
    function Cancel(const AProjectId: string): TPJServerState;
    { as respostas, para PJTakeAnswers }
    function Answers(const AProjectId: string; out AList: TJSONArray): TPJServerState;
  end;

  { so ele cadastra quem aprova (decisao do usuario em 28/12/2026) }
  TPJApprovalAdmin = class
  private
    FLink: TPJServerLink;
  public
    constructor Create(ALink: TPJServerLink);
    destructor Destroy; override;
    function People(out AList: TPJPeople): TPJServerState;
    function Invite(const AName, AEmail, ACode: string; AAgain: Boolean): TPJServerState;
    function Remove(const AEmail: string): TPJServerState;
  end;

const
  PJ_PASSWORD_MIN = 10;
  PJ_INVITE_DAYS = 7;
  { o que passa disso nao vai no pedido, e a leitura diz que falta }
  PJ_IMAGES_MAX = 12 * 1024 * 1024;

{ os e-mails da lista de quem aprova, em JSON }
function PJApproverEmails(P: TPJProject): string;
{ a resposta de owner_people e admin_people: as pessoas e a versao que espera resposta la }
function PJReadPeople(O: TJSONObject; out AList: TPJPeople; out AVersion: Integer; out APrint: string): Boolean;
function PJSamePeople(const A, B: TPJPeople): Boolean;
{ a resposta de approver_list. False = nao e a lista }
function PJReadList(O: TJSONObject; out AItems: TPJApprovalItems): Boolean;
{ '' = serve }
function PJPasswordProblem(const APassword, AEmail: string): string;
{ o que dizer em cada situacao }
function PJServerText(S: TPJServerState; ASeconds: Integer = 0): string;
{ o e-mail que esta no contato; '' = nao tem }
function PJContactEmail(const AContact: string): string;
{ o conteudo do pedido: a ultima versao, a ultima pedida antes dela e as imagens }
function PJRequestDocument(P: TPJProject; AImages: TStrings): TJSONObject;
{ grava no projeto as respostas que ainda nao estao nele, como diretas. Quantas entraram.
  ALines: uma frase por resposta nova; ARefused: as que a regra do projeto nao aceita }
function PJTakeAnswers(P: TPJProject; AList: TJSONArray; ALines, ARefused: TStrings): Integer;

implementation

uses DateUtils;

const
  STATES: array[TPJServerState] of string = ('ok', 'wrong', 'blocked', 'expired', 'session', 'role', 'replaced', 'cancelled', 'answered', 'reason',
    'refused', 'project', 'people', 'invited', 'registered', 'offline');
  DECISIONS: array[TAIApprovalDecision] of string = ('approved', 'rejected', 'changes');

function StateOf(O: TJSONObject): TPJServerState;
var N: string;
begin
  if O <> nil then
  begin
    N := O.Get('status', '');
    for Result := Low(Result) to High(Result) do if STATES[Result] = N then Exit;
  end;
  Result := ssRefused;
end;

function LocalTime(ASeconds: Int64): TDateTime;
begin
  if ASeconds <= 0 then Exit(0);
  Result := UniversalTimeToLocal(UnixToDateTime(ASeconds));
end;

function Decision(const S: string): TAIApprovalDecision;
begin
  for Result := Low(Result) to High(Result) do if DECISIONS[Result] = S then Exit;
  Result := aadRejected;
end;

function PJPasswordProblem(const APassword, AEmail: string): string;
var I: Integer; Same: Boolean;
begin
  Result := ''; Same := True;
  for I := 2 to Length(APassword) do Same := Same and (APassword[I] = APassword[1]);
  if Length(UTF8Decode(APassword)) < PJ_PASSWORD_MIN then Result := Format(PJT('A senha precisa de pelo menos %d letras ou números. Uma frase curta serve.'), [PJ_PASSWORD_MIN])
  else if Same or SameText(APassword, Trim(AEmail)) or (Pos(APassword, '01234567890123456789') > 0) then Result := PJT('Esta senha é fácil de adivinhar. Escolha outra.');
end;

function PJServerText(S: TPJServerState; ASeconds: Integer): string;
begin
  case S of
    ssOk: Result := '';
    ssWrong: Result := PJT('Não confere. Confira o e-mail e o que você digitou.');
    ssBlocked:
      if ASeconds < 90 then Result := Format(PJT('Muitas tentativas. Espere, em segundos: %d.'), [ASeconds])
      else Result := Format(PJT('Muitas tentativas. Espere, em minutos: %d.'), [(ASeconds + 59) div 60]);
    ssExpired: Result := PJT('Este convite venceu. Peça outro a quem enviou.');
    ssSession: Result := PJT('Sua entrada venceu. Entre de novo; o que você escreveu continua aqui.');
    ssRole: Result := PJT('Você não está mais entre os aprovadores deste projeto.');
    ssReplaced: Result := PJT('Saiu uma versão nova. Esta não pode mais ser aprovada.');
    ssCancelled: Result := PJT('Este pedido foi cancelado por quem enviou. Não precisa responder.');
    ssAnswered: Result := PJT('Você já respondeu este pedido.');
    ssReason: Result := PJT('Falta escrever o motivo.');
    ssProject: Result := PJT('Este projeto não está mais no banco. Salve-o no banco de novo.');
    ssPeople: Result := PJT('Ninguém da lista foi cadastrado ainda. Peça ao administrador.');
    ssOffline: Result := PJT('Sem ligação com o servidor. Confira a rede e tente de novo.');
    else Result := PJT('O servidor não aceitou. Tente de novo; se continuar, atualize o MultiProject.');
  end;
end;

function PJContactEmail(const AContact: string): string;
var I, A, B: Integer;
begin
  Result := ''; I := Pos('@', AContact);
  if I < 2 then Exit;
  A := I; while (A > 1) and not (AContact[A - 1] in [' ', ',', ';', '<', '(', '"', #9]) do Dec(A);
  B := I; while (B < Length(AContact)) and not (AContact[B + 1] in [' ', ',', ';', '>', ')', '"', #9]) do Inc(B);
  if (A = I) or (B = I) then Exit;
  Result := LowerCase(Copy(AContact, A, B - A + 1));
end;

{ ---------------- quem aprova ---------------- }

constructor TPJApprover.Create(ALink: TPJServerLink);
begin
  inherited Create;
  FLink := ALink;
end;

destructor TPJApprover.Destroy;
begin
  Leave; FLink.Free;
  inherited Destroy;
end;

{ quem chama libera; nil so em ssOffline }
function TPJApprover.Ask(const AName: string; const AArgs: array of string; out AState: TPJServerState): TJSONObject;
begin
  Seconds := 0; Problem := '';
  try
    Result := FLink.Call(AName, AArgs);
    AState := StateOf(Result);
    if AState = ssBlocked then Seconds := Result.Get('seconds', 60);
    if AState = ssSession then FToken := '';
  except
    on E: EPJServer do begin Result := nil; AState := ssOffline; Problem := E.Message; end;
  end;
end;

function TPJApprover.Opened(O: TJSONObject; AState: TPJServerState): TPJServerState;
begin
  Result := AState;
  if Result <> ssOk then Exit;
  FToken := O.Get('token', ''); Name := O.Get('name', ''); Email := O.Get('email', '');
  if FToken = '' then Result := ssRefused;
end;

function TPJApprover.Login(const AEmail, APassword: string): TPJServerState;
var O: TJSONObject; Salt: string; Rounds: Integer;
begin
  O := Ask('approver_salt', [Trim(AEmail)], Result);
  try
    if Result <> ssOk then Exit;
    Salt := O.Get('salt', ''); Rounds := O.Get('rounds', 0);
  finally O.Free; end;
  { um servidor de mentira pediria uma conta facil para descobrir a senha }
  if (Rounds < AI_PASSWORD_ROUNDS) or (Rounds > 20 * AI_PASSWORD_ROUNDS) or (Length(Salt) < 32) then Exit(ssRefused);
  O := Ask('approver_login', [Trim(AEmail), AIDerivePassword(APassword, Salt, Rounds)], Result);
  try Result := Opened(O, Result); finally O.Free; end;
end;

function TPJApprover.Join(const AEmail, ACode, APassword: string): TPJServerState;
var O: TJSONObject; Salt: string;
begin
  Salt := AIRandomHex(16);
  O := Ask('approver_join', [Trim(AEmail), AINormalCode(ACode), Salt, IntToStr(AI_PASSWORD_ROUNDS), AIDerivePassword(APassword, Salt, AI_PASSWORD_ROUNDS)], Result);
  try Result := Opened(O, Result); finally O.Free; end;
end;

procedure TPJApprover.Leave;
var S: TPJServerState;
begin
  if FToken = '' then Exit;
  Ask('approver_leave', [FToken], S).Free; FToken := '';
end;

function TPJApprover.Inside: Boolean;
begin
  Result := FToken <> '';
end;

function ReadItem(O: TJSONObject): TPJApprovalItem;
var N: TJSONData;

  function Text(const AName: string): string;
  begin
    if O.Find(AName) is TJSONString then Result := O.Get(AName, '') else Result := '';
  end;

  function Time(const AName: string): TDateTime;
  begin
    if O.Find(AName) is TJSONNumber then Result := LocalTime(O.Get(AName, Int64(0))) else Result := 0;
  end;

begin
  Result := Default(TPJApprovalItem);
  Result.Id := Text('id'); Result.Project := Text('project'); Result.Print := Text('print'); Result.By := Text('by');
  Result.Version := O.Get('version', 0); Result.SentAt := Time('sent_at'); Result.AnsweredAt := Time('answered_at');
  case Text('state') of
    'open': Result.State := ssOk;
    'answered': Result.State := ssAnswered;
    'replaced': Result.State := ssReplaced;
    else Result.State := ssCancelled;
  end;
  Result.Decision := Decision(Text('decision'));
  N := O.Find('newer');
  if N is TJSONObject then begin Result.NewerId := TJSONObject(N).Get('id', ''); Result.NewerVersion := TJSONObject(N).Get('version', 0); end;
end;

function PJReadList(O: TJSONObject; out AItems: TPJApprovalItems): Boolean;
var A: TJSONArray; I: Integer;
begin
  AItems := nil; Result := StateOf(O) = ssOk;
  if not Result then Exit;
  A := O.Get('items', TJSONArray(nil));
  if A = nil then Exit(False);
  SetLength(AItems, A.Count);
  for I := 0 to A.Count - 1 do AItems[I] := ReadItem(A.Objects[I]);
end;

function TPJApprover.List(out AItems: TPJApprovalItems): TPJServerState;
var O: TJSONObject;
begin
  AItems := nil; O := Ask('approver_list', [FToken], Result);
  try if (Result = ssOk) and not PJReadList(O, AItems) then Result := ssRefused; finally O.Free; end;
end;

function TPJApprover.Read(AId: string; out AItem: TPJApprovalItem; out ANew, AOld: TAIDocVersion; AImages: TStrings): TPJServerState;
var O, D, M: TJSONObject; L: TAIDocLog; V: TJSONArray; I: Integer;
begin
  AItem := Default(TPJApprovalItem); ANew := Default(TAIDocVersion); AOld := Default(TAIDocVersion); AImages.Clear;
  O := Ask('approver_read', [FToken, AId], Result);
  try
    if Result <> ssOk then Exit;
    L := TAIDocLog.Create;
    try
      try
        AItem := ReadItem(O.Objects['item']); D := O.Objects['document']; V := D.Arrays['versions'];
        L.LoadJSON(V);
        if L.Count = 0 then Exit(ssRefused);
        ANew := L[L.Last]; if L.Count > 1 then AOld := L[0];
        { o que se le e o que se aprova: a impressao digital e refeita aqui }
        if (ANew.Number <> AItem.Version) or (ANew.Print <> AItem.Print) or (AIDocPrint(ANew.Chapters) <> AItem.Print) then Exit(ssRefused);
        M := D.Get('images', TJSONObject(nil));
        if M <> nil then for I := 0 to M.Count - 1 do AImages.Values[M.Names[I]] := M.Items[I].AsString;
      except
        on E: Exception do Result := ssRefused;
      end;
    finally L.Free; end;
  finally O.Free; end;
end;

function TPJApprover.Answer(var AItem: TPJApprovalItem; ADecision: TAIApprovalDecision; const AReason: string; const ANotes: TPJApprovalNotes): TPJServerState;
var O: TJSONObject; A: TJSONArray; I: Integer;
begin
  if (ADecision <> aadApproved) and (Trim(AReason) = '') then Exit(ssReason);
  A := TJSONArray.Create;
  try
    for I := 0 to High(ANotes) do A.Add(TJSONObject.Create(['chapter', ANotes[I].Chapter, 'quote', ANotes[I].Quote, 'text', ANotes[I].Text]));
    O := Ask('approver_answer', [FToken, AItem.Id, IntToStr(AItem.Version), AItem.Print, DECISIONS[ADecision], Trim(AReason), A.AsJSON], Result);
    try
      if (O <> nil) and (O.Find('item') is TJSONObject) then AItem := ReadItem(O.Objects['item']);
    finally O.Free; end;
  finally A.Free; end;
end;

{ ---------------- quem conduz ---------------- }

constructor TPJApprovalOwner.Create(ALink: TPJServerLink);
begin
  inherited Create;
  FLink := ALink;
end;

destructor TPJApprovalOwner.Destroy;
begin
  FLink.Free;
  inherited Destroy;
end;

function PJApproverEmails(P: TPJProject): string;
var E: TJSONArray; X: TAIApprover;
begin
  E := TJSONArray.Create;
  try
    for X in P.Approval.Rules.Approvers do if PJContactEmail(X.Contact) <> '' then E.Add(PJContactEmail(X.Contact));
    Result := E.AsJSON;
  finally E.Free; end;
end;

function PJReadPeople(O: TJSONObject; out AList: TPJPeople; out AVersion: Integer; out APrint: string): Boolean;
const STATES_: array[TPJPersonState] of string = ('asked', 'invited', 'expired', 'registered');
var A: TJSONArray; I: Integer; S: TPJPersonState;
begin
  AList := nil; AVersion := 0; APrint := ''; Result := StateOf(O) = ssOk; A := O.Get('items', TJSONArray(nil));
  if not Result or (A = nil) then Exit(False);
  if O.Find('open') is TJSONObject then begin AVersion := O.Objects['open'].Get('version', 0); APrint := O.Objects['open'].Get('print', ''); end;
  SetLength(AList, A.Count);
  for I := 0 to A.Count - 1 do
  begin
    AList[I].Name := A.Objects[I].Get('name', ''); AList[I].Email := A.Objects[I].Get('email', '');
    AList[I].Project := A.Objects[I].Get('project', ''); AList[I].By := A.Objects[I].Get('by', ''); AList[I].Projects := A.Objects[I].Get('projects', 0);
    for S := Low(S) to High(S) do if STATES_[S] = A.Objects[I].Get('state', '') then AList[I].State := S;
  end;
end;

function PJSamePeople(const A, B: TPJPeople): Boolean;
var I: Integer;
begin
  Result := Length(A) = Length(B);
  if Result then for I := 0 to High(A) do Result := Result and (A[I].Email = B[I].Email) and (A[I].State = B[I].State) and (A[I].Name = B[I].Name) and (A[I].Projects = B[I].Projects);
end;

function TPJApprovalOwner.People(P: TPJProject; const AProjectId: string; out AList: TPJPeople): TPJServerState;
var O: TJSONObject; V: Integer; S: string;
begin
  AList := nil; O := FLink.Call('owner_people', [AProjectId, PJApproverEmails(P)]);
  try
    Result := StateOf(O); if (Result = ssOk) and not PJReadPeople(O, AList, V, S) then Result := ssRefused;
  finally O.Free; end;
end;

function TPJApprovalOwner.AskFor(P: TPJProject; const AProjectId, AName, AEmail: string): TPJServerState;
var O: TJSONObject;
begin
  O := FLink.Call('owner_ask', [AProjectId, AName, AEmail, P.Name, PJOwner(P)]);
  try Result := StateOf(O); finally O.Free; end;
end;

{ ---------------- o administrador ---------------- }

constructor TPJApprovalAdmin.Create(ALink: TPJServerLink);
begin
  inherited Create;
  FLink := ALink;
end;

destructor TPJApprovalAdmin.Destroy;
begin
  FLink.Free;
  inherited Destroy;
end;

function TPJApprovalAdmin.People(out AList: TPJPeople): TPJServerState;
var O: TJSONObject; V: Integer; S: string;
begin
  AList := nil; O := FLink.Call('admin_people', []);
  try
    Result := StateOf(O); if (Result = ssOk) and not PJReadPeople(O, AList, V, S) then Result := ssRefused;
  finally O.Free; end;
end;

function TPJApprovalAdmin.Invite(const AName, AEmail, ACode: string; AAgain: Boolean): TPJServerState;
var O: TJSONObject;
begin
  O := FLink.Call('admin_invite', [AName, AEmail, AINormalCode(ACode), IntToStr(PJ_INVITE_DAYS), BoolToStr(AAgain, 'true', 'false')]);
  try Result := StateOf(O); finally O.Free; end;
end;

function TPJApprovalAdmin.Remove(const AEmail: string): TPJServerState;
var O: TJSONObject;
begin
  O := FLink.Call('admin_remove', [AEmail]);
  try Result := StateOf(O); finally O.Free; end;
end;

function PJRequestDocument(P: TPJProject; AImages: TStrings): TJSONObject;
var All, Some: TJSONArray; I, K, N, Old, New_, C, B: Integer; M: TJSONObject; S: string; F: TFileStream; Buf: string; Total: Int64; V: TAIDocVersion;
begin
  New_ := P.Docs.Last; Old := -1;
  { a ultima pedida antes desta: e o que o aprovador pode ter lido }
  for K := P.Approval.RequestCount - 1 downto 0 do
  begin
    N := P.Docs.IndexOf(P.Approval.Requests[K].Version);
    if (N >= 0) and (N < New_) then begin Old := N; Break; end;
  end;
  Some := TJSONArray.Create; All := P.Docs.ToJSON;
  try
    for I := 0 to All.Count - 1 do if (I = Old) or (I = New_) then Some.Add(All[I].Clone);
  finally All.Free; end;
  M := TJSONObject.Create; Total := 0; V := P.Docs[New_];
  if AImages <> nil then
    for C := 0 to High(V.Chapters) do
      for B := 0 to High(V.Chapters[C].Blocks) do
      begin
        if V.Chapters[C].Blocks[B].Kind <> adbImage then Continue;
        S := V.Chapters[C].Blocks[B].Hash;
        if (S = '') or (M.Find(S) <> nil) or not FileExists(AImages.Values[S]) then Continue;
        F := TFileStream.Create(AImages.Values[S], fmOpenRead or fmShareDenyNone);
        try
          if Total + F.Size > PJ_IMAGES_MAX then Continue;
          Buf := ''; SetLength(Buf, F.Size); if Buf <> '' then F.ReadBuffer(Buf[1], Length(Buf)); Inc(Total, F.Size);
        finally F.Free; end;
        M.Add(S, EncodeStringBase64(Buf));
      end;
  Result := TJSONObject.Create(['versions', Some, 'images', M]);
end;

function TPJApprovalOwner.Send(P: TPJProject; const AProjectId: string; AImages: TStrings): TPJServerState;
var O, D: TJSONObject; V: TAIDocVersion;
begin
  V := P.Docs[P.Docs.Last]; D := PJRequestDocument(P, AImages);
  try
    O := FLink.Call('owner_send', [AProjectId, P.Name, IntToStr(V.Number), V.Print, PJOwner(P), D.AsJSON, PJApproverEmails(P)]);
    try Result := StateOf(O); finally O.Free; end;
  finally D.Free; end;
end;

function TPJApprovalOwner.Cancel(const AProjectId: string): TPJServerState;
var O: TJSONObject;
begin
  O := FLink.Call('owner_cancel', [AProjectId]);
  try Result := StateOf(O); finally O.Free; end;
end;

function TPJApprovalOwner.Answers(const AProjectId: string; out AList: TJSONArray): TPJServerState;
var O: TJSONObject;
begin
  AList := nil; O := FLink.Call('owner_answers', [AProjectId]);
  try
    Result := StateOf(O);
    if (Result = ssOk) and (O.Find('items') is TJSONArray) then AList := TJSONArray(O.Extract('items'));
  finally O.Free; end;
end;

function PJTakeAnswers(P: TPJProject; AList: TJSONArray; ALines, ARefused: TStrings): Integer;
const LINES: array[TAIApprovalDecision] of string = ('%s aprovou a versão %d', '%s recusou a versão %d', '%s pediu mudança na versão %d');
var I, K, D: Integer; O, N: TJSONObject; A: TAIApprovalAnswer; X: TAIApprover; Err, S: string; Known: Boolean; At: TDateTime; Notes: TJSONArray;
begin
  Result := 0;
  if AList = nil then Exit;
  for I := 0 to AList.Count - 1 do
  begin
    O := AList.Objects[I]; A := Default(TAIApprovalAnswer); At := LocalTime(O.Get('at', Int64(0)));
    A.Form := aafDirect; A.Version := O.Get('version', 0); A.Decision := Decision(O.Get('decision', '')); A.Reason := O.Get('reason', '');
    { a hora e a do banco; se o relogio daqui esta atrasado, nao e motivo para recusar }
    A.At := At; if A.At > Now then A.At := Now;
    A.Through := PJT('direto no sistema');
    if O.Find('again') is TJSONNumber then
      A.Through := A.Through + ' (' + Format(PJT('com a senha refeita pelo administrador, em %s'), [DateTimeToStr(LocalTime(O.Get('again', Int64(0))))]) + ')';
    for X in P.Approval.Rules.Approvers do if (PJContactEmail(X.Contact) <> '') and (PJContactEmail(X.Contact) = O.Get('email', '')) then A.Approver := X.Id;
    Known := False;
    for K := 0 to P.Approval.AnswerCount - 1 do
      if (P.Approval.Answers[K].Form = aafDirect) and (P.Approval.Answers[K].Version = A.Version) and (P.Approval.Answers[K].Approver = A.Approver) and
         (P.Approval.Answers[K].Decision = A.Decision) then Known := True;
    if Known then Continue;
    Notes := O.Get('comments', TJSONArray(nil));
    if Notes <> nil then
      for D := 0 to Notes.Count - 1 do
      begin
        N := Notes.Objects[D];
        S := N.Get('chapter', '') + ', "' + N.Get('quote', '') + '": ' + N.Get('text', '');
        if A.Reason <> '' then A.Reason := A.Reason + LineEnding;
        A.Reason := A.Reason + S;
      end;
    K := P.Docs.IndexOf(A.Version); Err := '';
    if A.Approver = '' then Err := PJT('quem respondeu não está entre os aprovadores')
    else if (K < 0) or (P.Docs[K].Print <> O.Get('print', '')) then Err := PJT('a versão respondida não é a que está neste projeto')
    else if P.Approval.Respond(A, P.Author, Now, Err) then
    begin
      Inc(Result); P.Modified := True;
      if ALines <> nil then
      begin
        S := Format(PJT(LINES[A.Decision]), [O.Get('name', ''), A.Version]) + '.';
        if A.Reason <> '' then S := S + ' "' + A.Reason + '"';
        ALines.Add(S);
      end;
      Continue;
    end;
    if ARefused <> nil then ARefused.Add(O.Get('name', '') + ': ' + PJTMsg(Err));
  end;
end;

end.
