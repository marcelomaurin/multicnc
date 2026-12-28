program test_multiproject_approverui;

{ MA12, as telas: o administrador cadastra, quem conduz pede e envia na conversa, quem aprova entra, le e
  responde na janela dele, e a resposta chega sozinha. O servidor e de mentira e
  fica na memoria; a regra do banco esta em test_multiproject_approvalserver. }

{$mode objfpc}{$H+}{$codepage utf8}

uses
  {$IFDEF UNIX}cthreads, cwstring,{$ENDIF}
  Interfaces, Classes, SysUtils, Forms, Controls, Graphics, ExtCtrls, LCLIntf, StdCtrls, Clipbrd, Process, fpjson, jsonparser,
  aiapprovallog, aichatview, aidocview, aidocversions, aisha256, aipasswordkey, multisuite_controls, multisuite_paths, multisuite_i18n,
  multiproject_lang, multiproject_dpi, multiproject_types, multiproject_document, multiproject_json, multiproject_projectdoc, multiproject_approval, multiproject_refs, aireferencelog,
  multiproject_approvalserver, multiproject_pg_link, multiproject_approverdlg, multiproject_approvalsync, multiproject_peopledlg, multiproject_databasedlg, multisuite_database, multiproject_log, multiproject_pg_store, IniFiles, multiproject_main, multiproject_chat, multiproject_agent_sample;

const
  PW = 'uma frase bem comprida';
  ID = '11111111-1111-4111-8111-111111111111';

type
  TFake = class(TPJServerLink)
    function Call(const AName: string; const AArgs: array of string): TJSONObject; override;
  end;

  THost = class
    FileName: string;
    Saved: Boolean;
    function Pick(var AFile: string): Boolean;
    function ProjectId: string;
    function Save: Boolean;
    procedure OnException(Sender: TObject; E: Exception);
  end;

  { uma pessoa e os pedidos bastam para as telas }
  TRequest = record Id, Print, Project, By, State, Decision, Reason, Comments: string; Version: Integer; Doc: TJSONObject; end;

var
  Passed, Failed: Integer;
  F: TMultiProjectForm;
  H: THost;
  Prefix, Dir: string;
  Lock: TRTLCriticalSection;
  { o servidor }
  Down, Expired: Boolean;
  PName, PEmail, PCode, PSalt, PKey: string;
  Asked: Boolean;                  // pedido de cadastro, ainda sem convite
  Wrong, Cancels: Integer;
  Reqs: array of TRequest;

procedure Check(Cond: Boolean; const What: string);
begin
  if Cond then Inc(Passed) else begin Inc(Failed); Writeln('FALHOU: ', What); end;
end;

procedure Pump(ATimes: Integer = 5);
var I: Integer;
begin
  for I := 1 to ATimes do begin Application.ProcessMessages; CheckSynchronize; Sleep(10); end;
end;

procedure Shot(const AName: string);
var S: string;
begin
  if Prefix = '' then Exit;
  Pump(10); RunCommand('import', ['-window', 'root', Prefix + AName + '.png'], S);
end;

function NewFake(const A: TPJServerAddress): TPJServerLink;
begin
  Result := TFake.Create;
end;

function Owner_(out A: TPJServerAddress): Boolean;
begin
  A := Default(TPJServerAddress); A.Host := '10.0.0.5'; A.Port := 5432; A.Database := 'projetos'; A.Schema := 'multiproject'; A.User := 'u'; A.SSLMode := 'require'; Result := True;
end;

function Inviter(out A: TPJServerAddress; out Problem: string): Boolean;
begin
  Problem := ''; Result := Owner_(A);
end;

function NoBank(out A: TPJServerAddress): Boolean;
begin
  A := Default(TPJServerAddress); Result := False;
end;

function THost.Pick(var AFile: string): Boolean; begin AFile := FileName; Result := FileName <> ''; end;
function THost.ProjectId: string; begin if Saved then Result := ID else Result := ''; end;
function THost.Save: Boolean; begin Saved := True; Result := True; end;
procedure THost.OnException(Sender: TObject; E: Exception);
begin
  Writeln('EXCECAO NA TELA: ', E.ClassName, ': ', E.Message); DumpExceptionBackTrace(Output); Flush(Output); Halt(2);
end;

function State(const R: TRequest): TJSONObject;
var N: Integer;
begin
  Result := TJSONObject.Create(['id', R.Id, 'project', R.Project, 'version', R.Version, 'print', R.Print, 'by', R.By, 'sent_at', 1798300000, 'state', R.State]);
  if R.Decision <> '' then begin Result.Add('decision', R.Decision); Result.Add('answered_at', 1798300100); end;
  N := High(Reqs);
  if (R.State = 'replaced') then Result.Add('newer', TJSONObject.Create(['id', Reqs[N].Id, 'version', Reqs[N].Version]));
end;

function TFake.Call(const AName: string; const AArgs: array of string): TJSONObject;
var I: Integer; A: TJSONArray;

  function St(const S: string): TJSONObject;
  begin Result := TJSONObject.Create(['status', S]); end;
  function Enter: TJSONObject;
  begin Wrong := 0; Expired := False; Result := TJSONObject.Create(['status', 'ok', 'token', 'entrada', 'name', PName, 'email', PEmail]); end;
  function Request(const AId: string): Integer;
  begin Result := High(Reqs); while (Result >= 0) and (Reqs[Result].Id <> AId) do Dec(Result); end;

begin
  EnterCriticalSection(Lock);
  try
    if Down then raise EPJServer.Create(PJServerText(ssOffline));
    if (Pos('approver_', AName) = 1) and (AArgs[0] = 'entrada') and Expired then Exit(St('session'));
    case AName of
      'approver_salt': Result := TJSONObject.Create(['status', 'ok', 'salt', PSalt, 'rounds', AI_PASSWORD_ROUNDS]);
      'approver_login':
        if Wrong >= 2 then Result := TJSONObject.Create(['status', 'blocked', 'seconds', 60])
        else if (LowerCase(AArgs[0]) = PEmail) and (AArgs[1] = PKey) and (PKey <> '') then Result := Enter
        else begin Inc(Wrong); Result := St('wrong'); end;
      'approver_join':
        if (LowerCase(AArgs[0]) <> PEmail) or (AArgs[1] <> PCode) or (PCode = '') then Result := St('wrong')
        else begin PSalt := AArgs[2]; PKey := AArgs[4]; PCode := ''; Result := Enter; end;
      'approver_leave': Result := St('ok');
      'approver_list':
        begin
          A := TJSONArray.Create; for I := High(Reqs) downto 0 do A.Add(State(Reqs[I]));
          Result := TJSONObject.Create(['status', 'ok', 'items', A]);
        end;
      'approver_read':
        begin
          I := Request(AArgs[1]); if I < 0 then Exit(St('role'));
          Result := TJSONObject.Create(['status', 'ok', 'item', State(Reqs[I]), 'document', Reqs[I].Doc.Clone]);
        end;
      'approver_answer':
        begin
          I := Request(AArgs[1]);
          if Reqs[I].State <> 'open' then Exit(TJSONObject.Create(['status', Reqs[I].State, 'item', State(Reqs[I])]));
          if (AArgs[4] <> 'approved') and (Trim(AArgs[5]) = '') then Exit(St('reason'));
          Reqs[I].State := 'answered'; Reqs[I].Decision := AArgs[4]; Reqs[I].Reason := AArgs[5]; Reqs[I].Comments := AArgs[6];
          Result := TJSONObject.Create(['status', 'ok', 'item', State(Reqs[I])]);
        end;
      'owner_people', 'admin_people':
        begin
          A := TJSONArray.Create;
          if (PEmail <> '') and ((AName = 'admin_people') or (Pos('"' + PEmail + '"', AArgs[1]) > 0)) then
            A.Add(TJSONObject.Create(['name', PName, 'email', PEmail, 'state', BoolToStr(Asked, 'asked', BoolToStr(PKey <> '', 'registered', 'invited')), 'project', 'Suporte do motor', 'by', 'Marcelo', 'projects', 1]));
          Result := TJSONObject.Create(['status', 'ok', 'items', A]);
          if (Reqs <> nil) and (Reqs[High(Reqs)].State <> 'cancelled') then Result.Add('open', TJSONObject.Create(['version', Reqs[High(Reqs)].Version, 'print', Reqs[High(Reqs)].Print]));
        end;
      'owner_ask': begin PName := AArgs[1]; PEmail := AArgs[2]; Asked := True; Result := St('ok'); end;
      'admin_invite':
        if (AArgs[1] = PEmail) and not Asked and (AArgs[4] = 'false') then Result := St('registered')
        else begin PName := AArgs[0]; PEmail := AArgs[1]; PCode := AArgs[2]; PKey := ''; Asked := False; Result := St('invited'); end;
      'admin_remove': begin PEmail := ''; PKey := ''; PCode := ''; Asked := False; Result := St('ok'); end;
      'owner_send':
        begin
          if Reqs <> nil then if Reqs[High(Reqs)].State = 'open' then Reqs[High(Reqs)].State := 'replaced';
          SetLength(Reqs, Length(Reqs) + 1);
          with Reqs[High(Reqs)] do
          begin
            Id := Format('22222222-2222-4222-8222-%.12d', [Length(Reqs)]); Project := AArgs[1]; Version := StrToInt(AArgs[2]); Print := AArgs[3]; By := AArgs[4]; State := 'open';
            Doc := TJSONObject(GetJSON(AArgs[5]));
          end;
          Result := St('ok');
        end;
      'owner_cancel': begin Inc(Cancels); if Reqs <> nil then if Reqs[High(Reqs)].State = 'open' then Reqs[High(Reqs)].State := 'cancelled'; Result := St('ok'); end;
      'owner_answers':
        begin
          A := TJSONArray.Create;
          for I := 0 to High(Reqs) do
            if Reqs[I].Decision <> '' then A.Add(TJSONObject.Create(['id', I + 1, 'version', Reqs[I].Version, 'print', Reqs[I].Print, 'name', PName, 'email', PEmail, 'decision', Reqs[I].Decision,
              'reason', Reqs[I].Reason, 'comments', GetJSON(Reqs[I].Comments), 'at', 1798300100 + I]));
          Result := TJSONObject.Create(['status', 'ok', 'items', A]);
        end;
      else Result := St('refused');
    end;
  finally LeaveCriticalSection(Lock); end;
end;

{ ---------------- as telas ---------------- }

function CardText(V: TAIChatView; const AId: string): string;
var K: Integer;
begin
  K := V.IndexOfId(AId); if K < 0 then Exit('(sem ' + AId + ')');
  Result := V.Item(K).Title + '|' + V.Item(K).Text + '|' + V.Item(K).Detail + '|' + string.Join(' / ', V.Item(K).Buttons);
end;

procedure Press(V: TAIChatView; const AId, AButton: string);
var K, I: Integer;
begin
  K := V.IndexOfId(AId);
  if K >= 0 then
    for I := 0 to High(V.Item(K).Buttons) do
      if Pos(AButton, V.Item(K).Buttons[I]) = 1 then begin V.PressButton(K, I); Pump; Exit; end;
  Check(False, 'botao "' + AButton + '" em ' + CardText(V, AId));
end;

{ nada cortado, nada por cima de nada }
procedure Fits(A: TForm; const AWhat: string);
var I, K: Integer; B, D: TControl; S: string; R, Q: TRect;
begin
  S := ''; Pump;
  for I := 0 to A.ComponentCount - 1 do
  begin
    if not (A.Components[I] is TControl) then Continue;
    B := TControl(A.Components[I]); if not B.IsVisible or (B is TPanel) or (B is TAIDocView) or (B is TAIChatView) then Continue;
    if (B is TSuiteButton) and (B.Caption <> '') and (PJButtonNeeds(TSuiteButton(B), False) > B.Width) then S := S + ' cortado:' + B.Caption;
    if (B.Left < 0) or (B.Top < 0) or (B.Left + B.Width > B.Parent.ClientWidth) or (B.Top + B.Height > B.Parent.ClientHeight) then S := S + Format(' fora:%s (%d+%d de %d, %d+%d de %d)', [B.Caption, B.Left, B.Width, B.Parent.ClientWidth, B.Top, B.Height, B.Parent.ClientHeight]);
    R := B.BoundsRect;
    for K := I + 1 to A.ComponentCount - 1 do
    begin
      if not (A.Components[K] is TControl) then Continue;
      D := TControl(A.Components[K]); if not D.IsVisible or (D.Parent <> B.Parent) then Continue;
      if IntersectRect(Q, R, D.BoundsRect) then S := S + ' por cima:' + B.Caption + '/' + D.Caption + Format(' (%d+%d, %d+%d)', [B.Top, B.Height, D.Top, D.Height]);
    end;
  end;
  Check(S = '', AWhat + ':' + S);
end;

function Png(const AName: string): string;
var B: TBitmap; P: TPortableNetworkGraphic;
begin
  Result := Dir + AName; B := TBitmap.Create; P := TPortableNetworkGraphic.Create;
  try
    B.SetSize(420, 260); B.Canvas.Brush.Color := $E8D8C8; B.Canvas.FillRect(0, 0, 420, 260); B.Canvas.Brush.Color := $806040; B.Canvas.Rectangle(60, 60, 360, 200);
    P.Assign(B); P.SaveToFile(Result);
  finally P.Free; B.Free; end;
end;

procedure Look(S: TPJApprovalSync);
begin
  S.Look; Pump(15);
end;

function PieceOf(V: TAIDocView; const AText: string): Integer;
begin
  Result := V.PieceCount - 1;
  while (Result >= 0) and (Pos(AText, V.PieceText(Result)) = 0) do Dec(Result);
end;

procedure NewVersion(const AText: string);
var Err: string;
begin
  F.Doc.Survey.AddRequirement(AText, 'Medir', 'sizes', Now); F.Doc.Survey.Confirm(Now, Err);
  Err := PJWriteDoc(F.Doc); if Err = '' then PJConfirmDoc(F.Doc, 'Marcelo', Err); Check(Err = '', 'versao nova: ' + Err);
  F.RefreshAll; F.Chat.Rebuild; Pump;
end;

var
  TestAnswer, TestGot: string;
  TestTables: Boolean;

function FakeTest(const D: TSuiteDatabase; const APassword: string; out Tables: Boolean): string;
begin
  TestGot := D.Host + ':' + IntToStr(D.Port) + '/' + D.Name + ' ' + D.User + ' ' + D.SSLMode + ' ' + APassword; Tables := TestTables; Result := TestAnswer;
end;

{ a configuracao unica: arquivo, senha fora dele e a janela }
procedure Database_;
var D: TSuiteDatabase; B: TPJDatabaseForm; L: TStringList; I: TIniFile; A: TPJServerAddress; Tables: Boolean; S: string;
begin
  D := LoadSuiteDatabase; Check(not D.Enabled and not FileExists(SuiteDatabaseFile) and not PJPGEnabled, 'sem arquivo, banco desligado');
  B := TPJDatabaseForm.CreateFor(F); B.OnTest := @FakeTest; B.Show; Pump; Fits(B, 'banco vazio');
  B.CUse.Checked := True; B.BSave.Click; Check((B.ModalResult = mrNone) and (Pos('Preencha', B.StatusText) = 1) and not FileExists(SuiteDatabaseFile), 'falta o usuario: ' + B.StatusText);
  B.EHost.Text := 'servidor'; B.EPort.Text := '70000'; B.EUser.Text := 'maria'; B.BTest.Click; Check((TestGot = '') and (Pos('Preencha', B.StatusText) = 1), 'porta impossivel');
  B.EPort.Text := '5433'; B.EPassword.Text := 'segredo-1'; B.CSecure.Checked := True; TestAnswer := ''; TestTables := False; B.BTest.Click;
  Check((TestGot = 'servidor:5433/multicnc maria require segredo-1') and (Pos('ainda não tem as tabelas', B.StatusText) > 0), 'teste: ' + TestGot); Fits(B, 'banco sem tabelas'); Shot('40_banco');
  TestTables := True; B.BTest.Click; Check(B.StatusText = 'A conexão funcionou.', 'teste bom');
  { outro programa guarda a propria secao no mesmo arquivo }
  I := TIniFile.Create(SuiteDatabaseFile); I.WriteString('admin', 'user', 'chefe'); I.Free;
  B.BSave.Click; B.Free;
  L := TStringList.Create; L.LoadFromFile(SuiteDatabaseFile); Check((Pos('segredo', L.Text) = 0) and (Pos('chefe', L.Text) > 0), 'senha fora do arquivo, e a outra secao fica: ' + L.Text); L.Free;
  D := LoadSuiteDatabase; Check(D.Enabled and (D.Host = 'servidor') and (D.Port = 5433) and (D.SSLMode = 'require') and (D.PasswordVar = 'MULTICNC_DB_PASSWORD'), 'gravou');
  Check(PJPGEnabled and PJOwnerAddress(A) and (A.Host = 'servidor') and (A.Database = 'multicnc') and (A.User = 'maria') and (A.Key = SuiteDatabasePassword(D.PasswordVar)), 'o MultiProject le o mesmo');
  Check(PJAdminAddress(A) and (A.User = 'chefe') and (A.Host = 'servidor'), 'administrador no mesmo lugar');
  { reabrir nao mostra a senha, e vazio mantem }
  B := TPJDatabaseForm.CreateFor(F); B.OnTest := @FakeTest; B.Show; Pump; S := B.EPassword.Text; Check((S = '') and B.CSecure.Checked, 'reabrir nao mostra a senha');
  B.CSecure.Checked := False; B.CUse.Checked := False; B.BSave.Click; Check((B.ModalResult = mrOk) and not PJPGEnabled and (LoadSuiteDatabase.SSLMode = 'prefer'), 'desligar mantem o endereco'); B.Free;
  { ninguem escuta nesta porta }
  D := LoadSuiteDatabase; D.Host := '127.0.0.1'; D.Port := 1; S := PJTestDatabase(D, 'segredo-1', Tables);
  Check((S <> '') and (Pos('segredo', S) = 0) and (Pos('127', S) = 0), 'erro sem endereco nem senha: ' + S);
  { o motivo de verdade fica no registro, sem a senha }
  L := TStringList.Create; L.LoadFromFile(PJLogFilePath); S := L.Text; L.Free;
  Check((Pos(SuiteConfigDir, PJLogFilePath) = 1) and (Pos('[ERRO] banco de dados: teste', S) > 0) and (Pos('segredo-1', S) = 0), 'motivo no registro: ' + PJLogFilePath);
  DeleteFile(SuiteDatabaseFile);
end;

procedure Run;
var C: TPJChatPanel; S: TPJApprovalSync; A: TPJApproverForm; R: TAIApprovalRules; Err, T, Invite, Code: string; G: TPJPeopleForm; I: Integer; X: TPJInviteFile;
begin
  F.NewProject(pmAssisted); Pump; BuildPlate(F.Doc); C := F.Chat; S := F.Sync; S.Timer.Enabled := False;
  Png('placa.png');
  S.OnAddress := @NoBank; S.OnProjectId := @H.ProjectId; S.OnSaveDatabase := @H.Save;
  R := F.Doc.Approval.Rules; R.Need := aanNeeded; R.Quorum := 1; R.Approvers := AIReadApprovers('Carla Souza carla@exemplo.org, Bruno Lima (61) 99999-0000');
  Check(PJSetApprovalRules(F.Doc, R, Err), 'regras: ' + Err);
  F.RefreshAll; F.ShowChat; C.Rebuild; Pump;
  Check((C.View.IndexOfId('pelosistema') < 0) and (C.View.IndexOfId('pedido') >= 0), 'sem banco, tudo como antes: ' + CardText(C.View, 'pelosistema'));
  { ligado, mas o projeto ainda e so um arquivo }
  S.OnAddress := @Owner_; C.Rebuild; Pump;
  Check(Pos('Salvar no banco', CardText(C.View, 'pelosistema')) > 0, 'pede para salvar no banco: ' + CardText(C.View, 'pelosistema'));
  Down := True; Press(C.View, 'pelosistema', 'Salvar no banco'); Pump(15);
  Check(Pos('Sem ligação', CardText(C.View, 'pelosistema')) > 0, 'sem rede: ' + CardText(C.View, 'pelosistema'));
  Down := False; Press(C.View, 'pelosistema', 'Tentar de novo'); Pump(15);
  T := CardText(C.View, 'pelosistema');
  Check((Pos('Carla Souza: ainda não está no cadastro', T) > 0) and (Pos('Bruno Lima: falta o e-mail', T) > 0) and (Pos('Enviar pelo sistema', T) = 0), 'quem falta convidar: ' + T);
  Shot('01_convidar');
  { quem conduz pede, e nao convida }
  Check(Pos('Convidar', T) = 0, 'sem convite daqui: ' + T);
  Press(C.View, 'pelosistema', 'Pedir o cadastro de Carla'); Pump(15);
  T := CardText(C.View, 'pelosistema'); Check(Asked and (PEmail = 'carla@exemplo.org') and (Pos('cadastro pedido', T) > 0) and (Pos('Enviar', T) = 0), 'pedido ao administrador: ' + T);
  Shot('02_pedido_de_cadastro');

  { ---- o administrador ---- }
  G := TPJPeopleForm.CreateFor(F); G.OnAddress := @Owner_; G.OnInviteAddress := @Inviter; G.OnSaveAs := @H.Pick; G.Timer.Interval := 600000;
  G.Show; G.Load; Pump;
  T := CardText(G.List, 'carla@exemplo.org'); Check((Pos('Pedido por Marcelo, para o projeto "Suporte do motor"', T) > 0) and (Pos('Dispensar', T) > 0), 'pedido na tela do administrador: ' + T);
  Fits(G, 'administrador'); Shot('02a_administrador');
  { desistir de salvar o arquivo nao deixa convite no banco }
  Invite := Dir + 'carla.mpconvite'; H.FileName := ''; Press(G.List, 'carla@exemplo.org', 'Cadastrar'); Check(Asked and (G.Code = ''), 'cancelar o arquivo nao convida');
  Down := True; H.FileName := Invite; Press(G.List, 'carla@exemplo.org', 'Cadastrar'); Check((G.Code = '') and not FileExists(Invite) and (Pos('Sem ligação', G.StatusText) = 1), 'sem rede nao sobra arquivo: ' + G.StatusText); Fits(G, 'administrador sem rede');
  Down := False; Press(G.List, 'carla@exemplo.org', 'Cadastrar');
  Check(not Asked and PJLoadInvite(Invite, X, Err) and (X.Name = 'Carla Souza') and (X.Address.Host = '10.0.0.5'), 'convite gravado: ' + Err);
  Check((G.Code <> '') and (Pos(G.Code, CardText(G.List, 'codigo')) > 0), 'o codigo aparece uma vez: ' + CardText(G.List, 'codigo'));
  with TStringList.Create do try LoadFromFile(Invite); Check(Pos(G.Code, Text) = 0, 'o codigo nao vai no arquivo'); finally Free; end;
  Shot('02b_codigo');
  Press(G.List, 'codigo', 'Copiar o texto'); Check((Pos(G.Code, Clipboard.AsText) > 0) and (Pos('Entrar para aprovar', Clipboard.AsText) > 0), 'texto pronto: ' + Clipboard.AsText);
  Code := G.Code; Press(G.List, 'codigo', 'Já anotei'); Check((G.Code = '') and (G.List.IndexOfId('codigo') < 0), 'depois some');
  { a mao, com os erros }
  G.BAdd.Click; Check(G.StatusText = 'Falta o nome.', 'sem nome'); G.EName.Text := 'Carla'; G.EEmail.Text := 'carla'; G.BAdd.Click; Check(G.StatusText = 'Falta o e-mail.', 'e-mail errado');
  H.FileName := Dir + 'outra.mpconvite'; G.EEmail.Text := 'Carla@exemplo.org'; G.BAdd.Click; Check((Pos('já está no cadastro', G.StatusText) > 0) and (PCode = AINormalCode(Code)) and not FileExists(H.FileName), 'repetida: ' + G.StatusText);
  { retirar pede confirmacao }
  Press(G.List, 'carla@exemplo.org', 'Retirar'); T := CardText(G.List, 'carla@exemplo.org'); Check((PEmail <> '') and (Pos('sai de todos os projetos', T) > 0), 'confirma antes: ' + T); Shot('02c_retirar');
  Press(G.List, 'carla@exemplo.org', 'Voltar'); Check(PEmail <> '', 'voltar nao retira');
  G.SetBounds(0, 0, PJPx(560), PJPx(460)); Pump; Fits(G, 'administrador pequena'); G.Free; Pump;
  Look(S); T := CardText(C.View, 'pelosistema'); Check((Pos('ainda não entrou', T) > 0) and (Pos('Enviar pelo sistema', T) > 0), 'a conversa ja pode enviar: ' + T);
  T := Code;
  { enviar }
  I := F.Doc.Approval.RequestCount; Down := True; Press(C.View, 'pelosistema', 'Enviar pelo sistema'); Check((F.Doc.Approval.RequestCount = I) and (Reqs = nil), 'sem rede nada fica como enviado');
  Down := False; Press(C.View, 'pelosistema', 'Enviar pelo sistema'); Pump(15); Look(S);
  Check((F.Doc.ApprovalStatus.State = aasWaiting) and (Length(Reqs) = 1) and (Pos('está no sistema', CardText(C.View, 'pelosistema')) > 0) and (Pos('Enviar', CardText(C.View, 'pelosistema')) = 0), 'enviado: ' + CardText(C.View, 'pelosistema'));
  Shot('03_enviado');

  { ---- quem aprova ---- }
  A := TPJApproverForm.CreateFor(F);
  A.Show; Pump; A.Timer.Interval := 600000;
  Check((A.Page = apEnter) and A.BInvite.IsVisible and not A.EEmail.IsVisible and not PJApproverKnown, 'sem convite, so abrir o convite');
  Fits(A, 'entrada vazia'); Shot('04_sem_convite');
  Check(A.OpenInvite(Dir + 'placa.png') <> '', 'outro arquivo nao serve');
  Check(A.OpenInvite(Invite) = '', 'abre o convite'); Pump;
  Check((A.EEmail.Text = 'carla@exemplo.org') and A.ECode.IsVisible and A.EPass2.IsVisible, 'primeira vez pede codigo e senha');
  A.EPass.Text := PW; A.BEnter.Click; Check(Pos('código', A.StatusText) > 0, 'falta o codigo: ' + A.StatusText);
  A.ECode.Text := 'AAAA-AAAA-AAAA'; A.EPass.Text := 'curta'; A.BEnter.Click; Check(Pos('10', A.StatusText) > 0, 'senha curta: ' + A.StatusText);
  A.EPass.Text := PW; A.EPass2.Text := 'outra'; A.BEnter.Click; Check(Pos('diferentes', A.StatusText) > 0, 'senhas diferentes: ' + A.StatusText);
  A.EPass2.Text := PW; A.BEnter.Click; Pump; Check((A.Page = apEnter) and (Pos('Não confere', A.StatusText) = 1) and (A.EPass.Text = PW), 'codigo errado nao apaga a senha: ' + A.StatusText);
  Fits(A, 'primeira vez com erro'); Shot('05_primeira_vez');
  A.ECode.Text := LowerCase(T); A.BEnter.Click; Pump;
  Check((A.Page = apList) and (A.EPass.Text = '') and PJApproverKnown, 'entrou: ' + A.StatusText);
  with TStringList.Create do try LoadFromFile(SuiteConfigDir + 'aprovacao.mpconvite'); Check((Pos(PW, Text) = 0) and (Pos(T, Text) = 0) and (Pos(PKey, Text) = 0), 'o que fica no computador nao tem senha nem codigo'); finally Free; end;
  Check(Pos('Suporte do motor, versão 1', CardText(A.List, 'p0')) = 1, 'para voce aprovar: ' + CardText(A.List, 'p0'));
  Fits(A, 'lista'); Shot('06_lista');
  { le e comenta }
  Press(A.List, 'p0', 'Ler'); Check((A.Page = apRead) and (A.Mode = amChoose) and A.BApprove.IsVisible and not A.BCompare.IsVisible, 'primeira versao abre inteira');
  Fits(A, 'leitura'); Shot('07_ler');
  A.View.OnTalk(A.View, PieceOf(A.View, '60 mm')); Pump; Check((A.Mode = amComment) and (Pos('60 mm', A.AskText) > 0), 'comentar o trecho: ' + A.AskText);
  A.BSend.Click; Check(Pos('Escreva', A.StatusText) = 1, 'comentario vazio');
  A.Memo.Text := 'Pode ser 58?'; Fits(A, 'comentando'); A.BSend.Click; Pump; Check((A.Mode = amChoose) and (Pos('1', A.AskText) > 0), 'comentario guardado: ' + A.AskText);
  A.View.OnNote(A.View, A.View.PieceChapter(PieceOf(A.View, '60 mm'))); Pump; Check((A.Mode = amComment) and (A.Memo.Text = 'Pode ser 58?'), 'tirar devolve o texto ao campo');
  A.BSend.Click; Pump; Shot('08_comentario');
  { pedir mudanca: motivo obrigatorio, e a entrada vence no meio }
  A.BChanges.Click; A.BSend.Click; Pump; Check((Reqs[0].State = 'open') and (Pos('Falta escrever', A.StatusText) = 1), 'sem motivo: ' + A.StatusText);
  A.Memo.Text := 'Falta a carga'; Expired := True; A.BSend.Click; Pump;
  Check((A.Page = apEnter) and (Pos('venceu', A.StatusText) > 0) and not A.ECode.IsVisible, 'entrada vencida: ' + A.StatusText); Fits(A, 'entrar de novo'); Shot('09_vencida');
  A.EPass.Text := PW; A.BEnter.Click; Pump;
  Check((A.Page = apRead) and (Pos('versão 1', A.LTitleText) > 0) and (A.Mode = amChanges) and (A.Memo.Text = 'Falta a carga'), 'volta ao mesmo ponto, com o texto: ' + A.Memo.Text);
  Down := True; A.BSend.Click; Pump; Check((Pos('Sem ligação', A.StatusText) = 1) and (A.Memo.Text = 'Falta a carga') and A.BSend.IsVisible, 'sem rede guarda o texto: ' + A.StatusText);
  Fits(A, 'sem rede'); Shot('10_sem_rede');
  Down := False; A.BSend.Click; Pump;
  Check((A.Mode = amClosed) and (Reqs[0].Decision = 'changes') and (Pos('58', Reqs[0].Comments) > 0) and not A.BApprove.IsVisible, 'mudanca registrada: ' + A.StatusText); Shot('11_mudanca');
  { chega sozinha na conversa }
  Look(S); Check((F.Doc.Approval.AnswerCount = 1) and (F.Doc.ApprovalStatus.State = aasRejected) and (F.Doc.Approval.Answers[0].Form = aafDirect) and (Pos('Falta a carga', CardText(C.View, 'recusa')) > 0),
    'a conversa mostra o motivo: ' + CardText(C.View, 'recusa'));
  A.Hide; Shot('12_na_conversa'); A.Show;

  { versao nova, com imagem }
  T := PJAddImage(F.Doc, F.FileName, Dir + 'placa.png', 'placa.png', -1, Err); Check((T <> '') and PJDecideRef(F.Doc, T, arsConfirmed, 'a posição dos furos', Err), 'imagem no projeto: ' + Err);
  NewVersion('A placa aguenta 2 kg'); Press(C.View, 'pelosistema', 'Enviar pelo sistema'); Look(S);
  A.BBack.Click; Pump; Check((Length(Reqs) = 2) and (Pos('versão 2', CardText(A.List, 'p0')) > 0) and (Pos('pediu mudança', CardText(A.List, 'p1')) > 0), 'a nova em cima: ' + CardText(A.List, 'p1'));
  Press(A.List, 'p0', 'Ler'); Check(A.BCompare.IsVisible and (A.BCompare.Caption = PJT('Ver sem as marcas')) and (Pos('Comentários', A.AskText) = 0), 'abre pelo que mudou, sem o comentario antigo');
  Check((TJSONObject(Reqs[1].Doc.Find('images')).Count = 1) and (A.ImagesShown = 1), 'a imagem chega e aparece');
  Check(A.View.ScrollY > 0, 'ja no que mudou'); Fits(A, 'comparando'); Shot('13_o_que_mudou'); A.BCompare.Click; Pump; Check(A.BCompare.Caption = PJT('O que mudou'), 'e sem as marcas');
  { sai outra enquanto le: o relogio avisa }
  A.BApprove.Click; NewVersion('A placa aguenta 3 kg'); Press(C.View, 'pelosistema', 'Enviar pelo sistema'); A.Look; Pump(15);
  Check((A.Mode = amClosed) and not A.BApprove.IsVisible and A.BSend.IsVisible and (Pos('versão 3', A.StatusText) > 0), 'trocada enquanto lia: ' + A.StatusText); Fits(A, 'trocada'); Shot('14_trocada');
  A.BSend.Click; Pump; Check((A.Mode = amChoose) and (Pos('versão 3', A.Caption + CardText(A.List, 'x') + A.LTitleText) > 0), 'vai para a nova: ' + A.LTitleText);
  { aprovar pede confirmacao }
  A.BApprove.Click; Pump; Check((Reqs[2].State = 'open') and (Pos('Você aprova a versão 3 de "Suporte do motor"', A.AskText) = 1), 'confirma antes: ' + A.AskText); Fits(A, 'confirmar'); Shot('15_confirmar');
  A.BCancel.Click; Check((A.Mode = amChoose) and (Reqs[2].State = 'open'), 'voltar nao aprova'); A.BApprove.Click; A.BSend.Click; Pump;
  Check((Reqs[2].Decision = 'approved') and (Pos('Aprovado. Marcelo', A.StatusText) = 1), 'aprovado: ' + A.StatusText); Shot('16_aprovado');
  Look(S); Check((F.Doc.ApprovalStatus.State = aasApproved) and (F.Doc.DecisionLock = '') and (C.View.IndexOfId('pelosistema') < 0), 'liberado na conversa: ' + F.Doc.DecisionLock);
  T := F.Doc.ApprovalText; Check((Pos('Carla Souza', T) > 0) and (Pos('informado por', T) = 0), 'diz que ela respondeu, e nao que alguem informou: ' + T);

  { dispensada enquanto ela le: retirada do servidor }
  NewVersion('A placa aguenta 4 kg'); Press(C.View, 'pelosistema', 'Enviar pelo sistema'); Look(S); A.BBack.Click; Pump; Press(A.List, 'p0', 'Ler');
  Check(PJWaiveApproval(F.Doc, Err), 'dispensa: ' + Err); Look(S); Check((Cancels = 1) and (Reqs[3].State = 'cancelled'), 'pedido retirado');
  A.BApprove.Click; A.BSend.Click; Pump; Check((A.Mode = amClosed) and (Pos('cancelado', A.StatusText) > 0) and (Reqs[3].Decision = ''), 'cancelado: ' + A.StatusText); Fits(A, 'cancelado');
  Look(S); Check(Cancels = 1, 'uma vez so');

  { janela pequena, sair e senha errada }
  A.BBack.Click; Pump; Press(A.List, 'p1', 'Ler'); A.SetBounds(0, 0, PJPx(660), PJPx(540)); Pump; Fits(A, 'pequena'); Shot('17_pequena');
  A.BLeave.Click; Pump; Check((A.Page = apEnter) and not A.Approver.Inside and (A.BFirst.Caption = PJT('É a primeira vez')), 'saiu'); Fits(A, 'entrar pequena');
  for I := 1 to 2 do begin A.EPass.Text := 'errada errada'; A.BEnter.Click; end;
  A.EPass.Text := PW; A.BEnter.Click; Check((A.Page = apEnter) and (Pos('60', A.StatusText) > 0), 'bloqueio: ' + A.StatusText);
  A.Free; Pump;
  { fechar com pergunta no ar }
  A := TPJApproverForm.CreateFor(F); Check(A.EEmail.Text = 'carla@exemplo.org', 'lembra o e-mail, nao a senha'); Wrong := 0; A.EPass.Text := PW; A.Show; A.BEnter.Click; A.Look; A.Free; Pump(15);
end;

{ os mesmos passos nos outros idiomas: nada cortado e nada em portugues }
procedure Tour;
var L: TSuiteLang; A: TPJApproverForm; G: TPJPeopleForm; Pt: TStringList; N, T: string; B: TPJDatabaseForm;

  procedure Look_(const AWhere: string);
  var I: Integer; C, Left_: string;
  begin
    Fits(A, N + ', ' + AWhere); Left_ := '';
    for I := 0 to A.ComponentCount - 1 do
      if (A.Components[I] is TControl) and TControl(A.Components[I]).IsVisible and not (A.Components[I] is TCustomEdit) then
      begin
        C := TControl(A.Components[I]).Caption;
        if (Length(C) < 4) or (C = 'Carla Souza') or (C = 'E-mail') then Continue;   { em italiano tambem e E-mail }
        if L = slPtBR then Pt.Add(C) else if Pt.IndexOf(C) >= 0 then Left_ := Left_ + ' "' + C + '"';
      end;
    for I := 0 to A.List.Count - 1 do
      if A.List.IsVisible then if L = slPtBR then Pt.Add(A.List.Item(I).Text) else if Pt.IndexOf(A.List.Item(I).Text) >= 0 then Left_ := Left_ + ' "' + A.List.Item(I).Text + '"';
    Check(Left_ = '', N + ', ' + AWhere + ' em portugues:' + Left_);
  end;

  procedure Bank(const AWhere: string);
  var I: Integer; C, Left_: string;
  begin
    Fits(B, N + ', banco ' + AWhere); Left_ := '';
    for I := 0 to B.ComponentCount - 1 do if (B.Components[I] is TControl) and not (B.Components[I] is TCustomEdit) then
    begin
      C := TControl(B.Components[I]).Caption;
      { a mesma palavra nos dois idiomas }
      if ((L = slEsES) and (C = 'Cancelar')) or ((L = slItIT) and (C = 'Porta')) then Continue;
      if Length(C) > 4 then if L = slPtBR then Pt.Add(C) else if Pt.IndexOf(C) >= 0 then Left_ := Left_ + ' "' + C + '"';
    end;
    Check(Left_ = '', N + ', banco ' + AWhere + ' em portugues:' + Left_);
  end;

  procedure Admin(const AWhere: string);
  var I: Integer; C, Left_: string; Q: TStringList;
  begin
    Fits(G, N + ', administrador ' + AWhere); Left_ := ''; Q := TStringList.Create;
    for I := 0 to G.ComponentCount - 1 do if (G.Components[I] is TControl) and TControl(G.Components[I]).IsVisible and not (G.Components[I] is TCustomEdit) then Q.Add(TControl(G.Components[I]).Caption);
    for I := 0 to G.List.Count - 1 do Q.Add(G.List.Item(I).Text + '|' + string.Join('|', G.List.Item(I).Buttons));
    for C in Q do if (Length(C) > 4) and (C <> 'E-mail') then if L = slPtBR then Pt.Add(C) else if Pt.IndexOf(C) >= 0 then Left_ := Left_ + ' "' + C + '"';
    Q.Free; Check(Left_ = '', N + ', administrador ' + AWhere + ' em portugues:' + Left_);
  end;

begin
  Pt := TStringList.Create; Pt.Sorted := True; Pt.Duplicates := dupIgnore; Pt.CaseSensitive := True;
  for L in TSuiteLang do
  begin
    SuiteSetLang(L, False); Str(L, N); Wrong := 0;
    Reqs[2].State := 'open'; Reqs[2].Decision := '';
    A := TPJApproverForm.CreateFor(F); A.SetBounds(0, 0, PJPx(720), PJPx(600)); A.Show; Pump; A.Timer.Interval := 600000;
    A.OpenInvite(Dir + 'carla.mpconvite'); A.BEnter.Click; Look_('primeira vez'); A.BFirst.Click; Look_('entrar');
    A.EPass.Text := PW; A.BEnter.Click; Look_('lista');
    A.List.PressButton(A.List.IndexOfId('p1'), 0); Look_('ler'); A.BReject.Click; A.BSend.Click; Look_('recusar'); A.BCancel.Click;
    A.BApprove.Click; Look_('confirmar'); if Ord(L) mod 3 = 1 then Shot('30_' + N); A.BSend.Click; Look_('fim');
    A.Free;
    { o administrador, nos tres estados e na confirmacao }
    G := TPJPeopleForm.CreateFor(F); G.OnAddress := @Owner_; G.Timer.Interval := 600000; G.SetBounds(0, 0, PJPx(560), PJPx(520)); G.Show;
    G.Load; Pump; Admin('com senha'); G.List.PressButton(0, 1); Admin('retirar'); G.List.PressButton(0, 1); G.List.PressButton(0, 0); Admin('refazer'); G.List.PressButton(0, 1);
    Asked := True; G.Load; Admin('pedido'); if Ord(L) mod 3 = 1 then Shot('31_' + N); Asked := False; T := PEmail; PEmail := ''; G.Load; Admin('vazio'); PEmail := T; G.Free; Pump;
    { o banco, na largura minima }
    B := TPJDatabaseForm.CreateFor(F); B.OnTest := @FakeTest; B.Width := PJPx(480); B.Show; Pump; Bank('aberto'); B.EUser.Text := ''; B.BTest.Click; Bank('falta');
    B.EUser.Text := 'maria'; TestAnswer := ''; TestTables := False; B.BTest.Click; Bank('sem tabelas'); if Ord(L) mod 3 = 1 then Shot('41_' + N); B.Free; Pump;
  end;
  SuiteSetLang(slPtBR, False); Pt.Free;
end;

var I: Integer;
begin
  Dir := IncludeTrailingPathDelimiter(GetTempDir) + 'mp_aprui_' + IntToStr(GetProcessID) + DirectorySeparator; ForceDirectories(Dir);
  { nunca a configuracao de verdade }
  if GetEnvironmentVariable('MULTISUITE_CONFIG_DIR') = '' then begin Writeln('falta MULTISUITE_CONFIG_DIR'); Halt(2); end;
  DeleteFile(SuiteConfigDir + 'aprovacao.mpconvite'); DeleteFile(SuiteDatabaseFile);
  for I := 1 to ParamCount - 1 do if ParamStr(I) = '--shot' then Prefix := ParamStr(I + 1);
  InitCriticalSection(Lock); PJMakeLink := @NewFake; H := THost.Create;
  RequireDerivedFormResource := False; Application.Initialize; Application.OnException := @H.OnException;
  Application.CreateForm(TMultiProjectForm, F); F.SetBounds(0, 0, 1360, 860); F.Show; Pump;
  try Database_; Run; Tour; finally F.Doc.Modified := False; end;
  F.Free;
  if Failed = 0 then Writeln(Format('PASS: %d checks (convite, entrada, leitura, resposta e conversa)', [Passed])) else begin Writeln(Format('FAIL: %d de %d checks', [Failed, Passed + Failed])); Halt(1); end;
end.
