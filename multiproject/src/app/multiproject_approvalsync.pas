unit multiproject_approvalsync;

{ O lado de quem conduz, na conversa (MA12): convidar quem aprova, mandar a versao
  pelo sistema e receber a resposta sem recarregar.

  So aparece com o banco ligado em config/postgres.ini. Sem ele, fica o pedido por
  Word e texto, como antes. O servidor e perguntado fora da linha da tela. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, ExtCtrls, Dialogs, Graphics, Clipbrd, fpjson, aichatview, aiapprovallog, aipasswordkey, aireferencelog,
  multisuite_controls, multiproject_types, multiproject_document, multiproject_lang, multiproject_approval, multiproject_refs,
  multiproject_approvalserver, multiproject_pg_link, multiproject_approverdlg, multiproject_sheetpanel;

type
  TPJApprovalSync = class(TComponent)
  private
    FDoc: TPJProject;
    FTimer: TTimer;
    FPeopleCall, FAnswerCall, FCancelCall: TPJServerCall;
    FPeople: TPJInvitedList;
    FKnown, FReadOnly: Boolean;        // o servidor ja respondeu quem foi convidado
    FWaited: Boolean;                  // nesta sessao, a versao de la era a que se esperava aqui
    FOpenVersion: Integer;             // a versao que espera resposta la; 0 = nenhuma
    FOpenPrint, FProblem, FProject: string;
    FCode, FCodeName, FCodeText: string;   // convite recem-feito: o codigo so existe aqui
    procedure Tick(Sender: TObject);
    procedure PeopleTold(Sender: TObject);
    procedure AnswersTold(Sender: TObject);
    procedure CancelTold(Sender: TObject);
    procedure Withdraw;
    procedure Say(const S: string);
    procedure Changed;
    procedure Invite(const A: TAIApprover; AAgain: Boolean);
    procedure Send;
    function Active: Boolean;
    function ProjectId: string;
    function Find(const AEmail: string): Integer;
    function Images: TStringList;
  public
    { trocadas no teste }
    OnAddress: function(out A: TPJServerAddress): Boolean;
    OnInviteAddress: function(out A: TPJServerAddress; out Problem: string): Boolean;
    OnSaveAs: function(var AFile: string): Boolean of object;
    OnProjectId, OnProjectFile: function: string of object;
    OnSaveDatabase: function: Boolean of object;
    OnChanged, OnProgress: TNotifyEvent;
    OnStatus: TPJSheetEvent;
    constructor CreateFor(AOwner: TComponent; ADoc: TPJProject);
    destructor Destroy; override;
    procedure ProjectOpened;
    { pergunta ao servidor agora }
    procedure Look;
    function Card(AReadOnly: Boolean; out M: TAIChatItem): Boolean;
    function Press(const AId, ACaption: string): Boolean;
    property Timer: TTimer read FTimer;
    property Code: string read FCode;
  end;

implementation

const CARD_ID = 'pelosistema';

constructor TPJApprovalSync.CreateFor(AOwner: TComponent; ADoc: TPJProject);
begin
  inherited Create(AOwner);
  FDoc := ADoc; OnAddress := @PJOwnerAddress; OnInviteAddress := @PJInviteAddress;
  if PJMakeLink = nil then PJMakeLink := @PJPGMake;
  FTimer := TTimer.Create(Self); FTimer.Interval := 10000; FTimer.OnTimer := @Tick;
end;

destructor TPJApprovalSync.Destroy;
begin
  if FPeopleCall <> nil then FPeopleCall.OnDone := nil;
  if FAnswerCall <> nil then FAnswerCall.OnDone := nil;
  if FCancelCall <> nil then FCancelCall.OnDone := nil;
  inherited Destroy;
end;

procedure TPJApprovalSync.Say(const S: string);
begin
  if Assigned(OnStatus) then OnStatus(Self, S);
end;

procedure TPJApprovalSync.Changed;
begin
  if Assigned(OnChanged) then OnChanged(Self);
end;

function TPJApprovalSync.ProjectId: string;
begin
  if Assigned(OnProjectId) then Result := OnProjectId() else Result := '';
end;

{ ha banco, e este projeto aceita a resposta direta }
function TPJApprovalSync.Active: Boolean;
var A: TPJServerAddress;
begin
  Result := (FDoc.Mode = pmAssisted) and (FDoc.Approval.Rules.Need = aanNeeded) and (FDoc.Approval.Rules.Approvers <> nil) and
    (FDoc.Approval.Rules.Forms <> aapReported) and (FDoc.Docs.Count > 0) and OnAddress(A);
end;

procedure TPJApprovalSync.ProjectOpened;
begin
  FPeople := nil; FKnown := False; FOpenVersion := 0; FOpenPrint := ''; FProblem := ''; FCode := ''; FCodeText := ''; FProject := ProjectId; FWaited := False;
  if FPeopleCall <> nil then begin FPeopleCall.OnDone := nil; FPeopleCall := nil; end;
  if FAnswerCall <> nil then begin FAnswerCall.OnDone := nil; FAnswerCall := nil; end;
  { a retirada que ja saiu vai ate o fim }
  if FCancelCall <> nil then begin FCancelCall.OnDone := nil; FCancelCall := nil; end;
end;

procedure TPJApprovalSync.Tick(Sender: TObject);
begin
  Look;
end;

procedure TPJApprovalSync.Look;
var A: TPJServerAddress;
begin
  if ProjectId <> FProject then ProjectOpened;
  Withdraw;
  if (FProject = '') or FReadOnly or not Active or not OnAddress(A) then Exit;
  if FPeopleCall = nil then FPeopleCall := TPJServerCall.Start_(PJMakeLink(A), 'owner_people', [FProject], @PeopleTold);
  if (FAnswerCall = nil) and (FDoc.Approval.RequestCount > 0) then FAnswerCall := TPJServerCall.Start_(PJMakeLink(A), 'owner_answers', [FProject], @AnswersTold);
end;

{ dispensada, cancelada ou com versao nova por aqui: quem aprova fica sabendo, em vez de ler a toa.
  So quando a mudanca foi vista nesta sessao; uma copia velha do arquivo nao cancela o pedido de ninguem }
procedure TPJApprovalSync.Withdraw;
var A: TPJServerAddress;
begin
  if (FProject = '') or FReadOnly or (FCancelCall <> nil) or not OnAddress(A) then Exit;
  if FDoc.ApprovalStatus.State = aasWaiting then
  begin
    if (FOpenVersion > 0) and (FOpenPrint = FDoc.Docs[FDoc.Docs.Last].Print) then FWaited := True;
    Exit;
  end;
  if FDoc.ApprovalStatus.State in [aasApproved, aasRejected] then FWaited := False;
  if FWaited then FCancelCall := TPJServerCall.Start_(PJMakeLink(A), 'owner_cancel', [FProject], @CancelTold);
end;

procedure TPJApprovalSync.CancelTold(Sender: TObject);
begin
  FCancelCall := nil;
  { sem ligacao, o relogio tenta de novo }
  if TPJServerCall(Sender).Answer = nil then Exit;
  FWaited := False; FOpenVersion := 0; FOpenPrint := '';
  if Assigned(OnProgress) then OnProgress(Self);
end;

procedure TPJApprovalSync.PeopleTold(Sender: TObject);
var L: TPJInvitedList; V: Integer; P, Was: string; New_: Boolean;
begin
  FPeopleCall := nil; Was := FProblem; New_ := not FKnown;
  if (TPJServerCall(Sender).Answer = nil) or not PJReadPeople(TPJServerCall(Sender).Answer, L, V, P) then
  begin
    FProblem := PJServerText(ssOffline);
    if (FProblem <> Was) and Assigned(OnProgress) then OnProgress(Self);
    Exit;
  end;
  FProblem := ''; FKnown := True;
  New_ := New_ or (Was <> '') or (Length(L) <> Length(FPeople)) or (V <> FOpenVersion) or (P <> FOpenPrint) or not PJSamePeople(L, FPeople);
  FPeople := L; FOpenVersion := V; FOpenPrint := P;
  if New_ and Assigned(OnProgress) then OnProgress(Self);
end;

procedure TPJApprovalSync.AnswersTold(Sender: TObject);
var L, R: TStringList; N: Integer; A: TJSONData;
begin
  FAnswerCall := nil;
  if TPJServerCall(Sender).Answer = nil then Exit;
  A := TPJServerCall(Sender).Answer.Find('items');
  if not (A is TJSONArray) or FReadOnly then Exit;
  L := TStringList.Create; R := TStringList.Create;
  try
    N := PJTakeAnswers(FDoc, TJSONArray(A), L, R);
    if N = 0 then Exit;
    Changed; Say(StringReplace(Trim(L.Text), LineEnding, ' ', [rfReplaceAll]));
  finally R.Free; L.Free; end;
end;

function TPJApprovalSync.Find(const AEmail: string): Integer;
begin
  Result := High(FPeople);
  while (Result >= 0) and (FPeople[Result].Email <> AEmail) do Dec(Result);
end;

{ ---------------- o cartao ---------------- }

function TPJApprovalSync.Card(AReadOnly: Boolean; out M: TAIChatItem): Boolean;
var S: TAIApprovalStatus; X: TAIApprover; K, Ready: Integer; E, T: string; Sent: Boolean;

  procedure Put(const S: string);
  begin
    if AReadOnly or (Length(M.Buttons) >= 6) then Exit;
    SetLength(M.Buttons, Length(M.Buttons) + 1); M.Buttons[High(M.Buttons)] := S;
  end;

  procedure Line(const S: string);
  begin
    if M.Text <> '' then M.Text := M.Text + LineEnding;
    M.Text := M.Text + S;
  end;

begin
  Result := False; FReadOnly := AReadOnly; M := AIChatItem(cikCard, CARD_ID, '');
  if not Active or (FDoc.DecisionLock <> FDoc.ApprovalLock) then Exit;
  S := FDoc.ApprovalStatus;
  if not (S.State in [aasNoRequest, aasExpired, aasWaiting]) then Exit;
  Result := True; M.Accent := clSuitePrimary; M.Title := PJT('Responder pelo próprio MultiProject');
  if FCode <> '' then
  begin
    M.Title := Format(PJT('Convite de %s pronto'), [FCodeName]);
    M.Text := PJT('Mande o arquivo de convite. O código vai por outro caminho, como o telefone:') + LineEnding + '**' + FCode + '**';
    M.Detail := Format(PJT('O código vale uma vez, por %d dias, e não fica guardado aqui.'), [PJ_INVITE_DAYS]);
    Put(PJT('Copiar o texto com o código')); Put(PJT('Já anotei')); M.MainButton := True;
    Exit;
  end;
  if ProjectId = '' then
  begin
    M.Text := PJT('Quem aprova pode ler e responder no computador dele. Para isso, este projeto precisa estar no banco.');
    Put(PJT('Salvar no banco')); Exit;
  end;
  if FProblem <> '' then begin M.Accent := clSuiteWarning; M.Text := FProblem; Put(PJT('Tentar de novo')); Exit; end;
  if not FKnown then begin M.Text := PJT('Perguntando ao servidor quem já foi convidado.'); Exit; end;
  Ready := 0; Sent := (FOpenVersion > 0) and (FOpenVersion = FDoc.Docs[FDoc.Docs.Last].Number) and (FOpenPrint = FDoc.Docs[FDoc.Docs.Last].Print);
  for X in FDoc.Approval.Rules.Approvers do
  begin
    E := PJContactEmail(X.Contact);
    if E = '' then begin Line(Format(PJT('%s: falta o e-mail. Ponha em "Mudar as regras".'), [X.Name])); Continue; end;
    K := Find(E);
    if K < 0 then begin Line(Format(PJT('%s: ainda não foi convidado(a).'), [X.Name])); Put(Format(PJT('Convidar %s…'), [X.Name])); Continue; end;
    Inc(Ready);
    if FPeople[K].Registered then T := PJT('%s: já tem senha.') else if FPeople[K].Expired then T := PJT('%s: o convite venceu.') else T := PJT('%s: convite feito, ainda não entrou.');
    Line(Format(T, [X.Name]));
    if FPeople[K].Expired or not FPeople[K].Registered then Put(Format(PJT('Refazer o convite de %s…'), [X.Name]));
  end;
  if Sent then M.Detail := Format(PJT('A versão %d está no sistema. A resposta aparece aqui sozinha.'), [FOpenVersion])
  else if Ready > 0 then
  begin
    M.Detail := PJT('Vai a documentação desta versão, com as imagens. A conversa e as tarefas não vão.');
    { primeiro na fila, porque e o passo que falta }
    if not AReadOnly then begin Insert(PJT('Enviar pelo sistema'), M.Buttons, 0); M.MainButton := True; end;
  end;
end;

function TPJApprovalSync.Images: TStringList;
var I: Integer; F: string;
begin
  Result := TStringList.Create;
  if not Assigned(OnProjectFile) then Exit;
  for I := 0 to FDoc.Refs.Count - 1 do
  begin
    F := PJRefFile(FDoc, OnProjectFile(), I);
    if (FDoc.Refs[I].Hash <> '') and (F <> '') and (PJRefState(FDoc, OnProjectFile(), I) = rfOk) then Result.Values[FDoc.Refs[I].Hash] := F;
  end;
end;

procedure TPJApprovalSync.Send;
var O: TPJApprovalOwner; A: TPJServerAddress; S: TPJServerState; Err: string; L: TStringList; New_: Boolean;
begin
  if not OnAddress(A) then Exit;
  New_ := FDoc.ApprovalStatus.State <> aasWaiting;
  L := Images; O := TPJApprovalOwner.Create(PJMakeLink(A));
  try
    { primeiro la: se a rede falhar, aqui continua sem pedido }
    try S := O.Send(FDoc, FProject, L); except on E: EPJServer do begin Say(E.Message); Exit; end; end;
  finally O.Free; L.Free; end;
  if S <> ssOk then begin Say(PJServerText(S)); Exit; end;
  FOpenVersion := FDoc.Docs[FDoc.Docs.Last].Number; FOpenPrint := FDoc.Docs[FDoc.Docs.Last].Print;
  if New_ and not PJSendRequest(FDoc, Err) then begin Say(PJTMsg(Err)); Exit; end;
  FWaited := True; Changed; Say(Format(PJT('Versão %d enviada pelo sistema.'), [FOpenVersion]));
end;

procedure TPJApprovalSync.Invite(const A: TAIApprover; AAgain: Boolean);
var F: TPJInviteFile; O: TPJApprovalOwner; Addr: TPJServerAddress; Err, N, K: string; S: TPJServerState; D: TSaveDialog; Ok: Boolean;
begin
  if not OnInviteAddress(F.Address, Err) then begin Say(Err); Exit; end;
  if not OnAddress(Addr) then Exit;
  F.Name := A.Name; F.Email := PJContactEmail(A.Contact); F.Project := FDoc.Name; F.By := PJOwner(FDoc);
  { o arquivo antes: cancelar aqui nao deixa um convite perdido no banco }
  N := 'Convite.mpconvite';
  if Assigned(OnSaveAs) then Ok := OnSaveAs(N)
  else
  begin
    D := TSaveDialog.Create(Self);
    try
      D.Filter := PJT('Convite do MultiProject (*.mpconvite)|*.mpconvite'); D.DefaultExt := 'mpconvite'; D.FileName := N; D.Options := D.Options + [ofOverwritePrompt];
      Ok := D.Execute; N := D.FileName;
    finally D.Free; end;
  end;
  if not Ok then Exit;
  K := AIInviteCode; O := TPJApprovalOwner.Create(PJMakeLink(Addr));
  try
    try S := O.Invite(FProject, A.Name, F.Email, K, AAgain); except on E: EPJServer do begin Say(E.Message); Exit; end; end;
  finally O.Free; end;
  if S = ssRegistered then begin FKnown := False; Look; Changed; Say(Format(PJT('%s já tem senha e pode entrar.'), [A.Name])); Exit; end;
  if S <> ssInvited then begin Say(PJServerText(S)); Exit; end;
  Err := PJSaveInvite(N, F);
  if Err <> '' then begin Say(Err); Exit; end;
  FCode := K; FCodeName := A.Name;
  FCodeText := Format(PJT('%s, preciso que você leia e responda o projeto "%s".'), [A.Name, FDoc.Name]) + LineEnding +
    PJT('1. Abra o MultiProject e escolha Projetos, Entrar para aprovar.') + LineEnding +
    PJT('2. Abra o arquivo de convite que eu mandei.') + LineEnding +
    Format(PJT('3. Digite este código e escolha uma senha sua: %s'), [K]) + LineEnding + PJOwner(FDoc);
  FKnown := False; Look; Changed;
end;

function TPJApprovalSync.Press(const AId, ACaption: string): Boolean;
var X: TAIApprover;
begin
  Result := AId = CARD_ID;
  if not Result or FReadOnly then Exit;
  if ACaption = PJT('Copiar o texto com o código') then begin Clipboard.AsText := FCodeText; Say(PJT('Texto copiado.')); end
  else if ACaption = PJT('Já anotei') then begin FCode := ''; FCodeText := ''; Changed; end
  else if ACaption = PJT('Salvar no banco') then begin if Assigned(OnSaveDatabase) and OnSaveDatabase() then begin ProjectOpened; Look; Changed; end; end
  else if ACaption = PJT('Tentar de novo') then begin FProblem := ''; FKnown := False; Look; if Assigned(OnProgress) then OnProgress(Self); end
  else if ACaption = PJT('Enviar pelo sistema') then Send
  else
    for X in FDoc.Approval.Rules.Approvers do
      if ACaption = Format(PJT('Convidar %s…'), [X.Name]) then begin Invite(X, False); Exit; end
      else if ACaption = Format(PJT('Refazer o convite de %s…'), [X.Name]) then begin Invite(X, True); Exit; end;
end;

end.
