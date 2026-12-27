unit multiproject_aiconfig;

{ MultiProject - tela Configurar IA (biblioteca CHATGPT, TAIUnifiedLLM).

  A primeira pergunta e como a pessoa quer usar a IA: com a conta que ja tem,
  com chave paga por uso ou com um modelo na propria maquina. So aparecem os
  provedores e os campos daquela escolha.

  Grava em <AppData>/MultiProject/chatgpt.ini pelo proprio componente. A chave
  fica nesse arquivo local; trocar de provedor nunca leva a chave de um para o
  outro. O login do ChatGPT e do programa oficial da OpenAI (Codex): esta tela
  so pergunta como ele esta, fora da linha principal, e abre a entrada quando a
  pessoa clica. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Forms, Controls, StdCtrls, Dialogs, ExtCtrls, Graphics, LCLType,
  aiunifiedllm, aillmproviders, aillmmodelcatalog, aicodexbridge, aibackgroundask,
  multisuite_controls, multisuite_icons, multiproject_dpi, multiproject_ask, multiproject_lang;

type
  TPJAIFields = record
    Known: Boolean;
    Endpoint, Model, Token: string;
  end;

  TPJAIConfigDialog = class(TForm)
  private
    FKinds: array of TAILLMProviderKind;
    FKept: array[TAILLMProviderKind] of TPJAIFields;
    FKind: TAILLMProviderKind;
    FAccess: TAIProviderAccess;
    FFilling: Boolean;
    FCaptions: array[0..5] of TLabel;       // provedor, modelo, chave, endereco, tempo, pergunta
    FNote: TLabel;
    FAsk, FLogin: TAIBackgroundAsk;
    FLoginState: TAICodexLogin;
    FLoginKnown, FEntering: Boolean;
    procedure AccessClick(Sender: TObject);
    procedure ProviderChange(Sender: TObject);
    procedure EndpointExit(Sender: TObject);
    procedure TestClick(Sender: TObject);
    procedure TestDone(Sender: TObject; AOk: Boolean; const AAnswer, AReason: string; ATries: Integer);
    procedure CheckClick(Sender: TObject);
    procedure LoginClick(Sender: TObject);
    procedure LoginDone(Sender: TObject; AOk: Boolean; const AAnswer, AReason: string; ATries: Integer);
    procedure SaveClick(Sender: TObject);
    procedure CancelClick(Sender: TObject);
    procedure DialogKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure Keep;
    procedure FillProviders;
    procedure FillFields;
    procedure CheckLogin;
    procedure ShowLogin;
    procedure Arrange;
    procedure SetAccess(AValue: TAIProviderAccess);
    function ModelValue: string;
  public
    Choices: array[TAIProviderAccess] of TRadioButton;
    Provider, Model: TComboBox;
    Endpoint, Token, TimeoutEdit: TEdit;
    AccountLabel, Status: TLabel;
    LoginButton, CheckButton, TestButton, SaveButton, CancelButton: TSuiteButton;
    constructor CreateFor(AOwner: TComponent; LLM: TAIUnifiedLLM);
    function Apply(LLM: TAIUnifiedLLM): Boolean;
    { mesmo caminho dos cliques }
    procedure Choose(AAccess: TAIProviderAccess);
    procedure ChooseProvider(AKind: TAILLMProviderKind);
    function CheckingLogin: Boolean;
    function NoteText: string;
    property Access: TAIProviderAccess read FAccess;
    property Kind: TAILLMProviderKind read FKind;
    property LoginState: TAICodexLogin read FLoginState;
  end;

function PJConfigureAI(AOwner: TComponent): Boolean;

implementation

const
  APP_CONFIG = 'MultiProject';
  ACCESS_CAPTION: array[TAIProviderAccess] of string = ('Com chave de API, que cobra por uso',
    'Com a conta que já tenho', 'Modelo na minha máquina');
  ACCESS_ORDER: array[0..2] of TAIProviderAccess = (paAccount, paKey, paLocal);

type
  { pergunta ao programa oficial como ele esta conectado }
  TLoginWork = class(TAIBackgroundWork)
    Path: string;
    function Run(out AAnswer, AReason: string; out ATries: Integer): Boolean; override;
  end;

function TLoginWork.Run(out AAnswer, AReason: string; out ATries: Integer): Boolean;
begin
  AReason := ''; ATries := 1;
  AAnswer := IntToStr(Ord(CodexLoginState(Path)));
  Result := True;
end;

{ servidor compativel com OpenAI: na maquina ou na rede da pessoa? }
function LocalAddress(const AEndpoint: string): Boolean;
var S: string; P, Second: Integer;
begin
  S := LowerCase(Trim(AEndpoint));
  P := Pos('://', S);
  if P > 0 then Delete(S, 1, P + 2);
  Result := (Pos('localhost', S) = 1) or (Pos('127.', S) = 1) or (Pos('[::1]', S) = 1) or (Pos('0.0.0.0', S) = 1) or
    (Pos('192.168.', S) = 1) or (Pos('10.', S) = 1);
  if not Result and (Pos('172.', S) = 1) then
  begin
    Delete(S, 1, 4); P := Pos('.', S);
    Second := StrToIntDef(Copy(S, 1, P - 1), 0);
    Result := (Second >= 16) and (Second <= 31);
  end;
end;

{ os que aparecem em cada escolha; o compativel serve tanto para chave como para servidor proprio }
function Fits(AKind: TAILLMProviderKind; AAccess: TAIProviderAccess): Boolean;
begin
  if AKind = llmOpenAICompatible then Exit(AAccess in [paKey, paLocal]);
  Result := AILLMProviderAccess(AKind) = AAccess;
end;

{ nome do provedor no catalogo de modelos }
function CatalogName(AKind: TAILLMProviderKind): string;
begin
  case AKind of
    llmGemini: Result := 'Gemini';
    llmClaude: Result := 'Claude';
    llmOllama: Result := 'Local';
    llmAntigravity: Result := 'Antigravity';
    llmCodex: Result := 'Codex';
    else Result := AILLMProviderKindName(AKind);
  end;
end;

{ ---------------- montagem ---------------- }

constructor TPJAIConfigDialog.CreateFor(AOwner: TComponent; LLM: TAIUnifiedLLM);
var A: TAIProviderAccess; I: Integer;

  function Lbl(const ACaption: string): TLabel;
  begin
    Result := TLabel.Create(Self); Result.Parent := Self;
    Result.AutoSize := False; Result.WordWrap := True;
    Result.Font.Color := clSuiteText; Result.Caption := ACaption;
  end;

  function Btn(const ACaption: string; AStyle: TSuiteButtonStyle; AIcon: TSuiteIconKind; AClick: TNotifyEvent): TSuiteButton;
  begin
    Result := TSuiteButton.Create(Self); Result.Parent := Self;
    Result.Caption := ACaption; Result.SetLook(AStyle, clSuitePrimary, AIcon);
    Result.OnClick := AClick; Result.TabStop := True;
  end;

begin
  inherited CreateNew(AOwner);
  Caption := PJT('MultiProject · Configurar IA');
  BorderStyle := bsDialog; Position := poOwnerFormCenter; Color := clWhite;
  KeyPreview := True; OnKeyDown := @DialogKeyDown;
  Font.Color := clSuiteText;
  ClientWidth := PJPx(600);
  FCaptions[5] := Lbl(PJT('Como você quer usar a IA?'));
  FCaptions[5].Font.Style := [fsBold]; FCaptions[5].Font.Size := 11;
  for I := 0 to 2 do
  begin
    A := ACCESS_ORDER[I];
    Choices[A] := TRadioButton.Create(Self); Choices[A].Parent := Self;
    Choices[A].Caption := PJT(ACCESS_CAPTION[A]); Choices[A].Tag := Ord(A); Choices[A].OnClick := @AccessClick;
  end;
  FCaptions[0] := Lbl(PJT('Provedor'));
  Provider := TComboBox.Create(Self); Provider.Parent := Self; Provider.Style := csDropDownList; Provider.OnChange := @ProviderChange;
  AccountLabel := Lbl('');
  LoginButton := Btn(PJT('Entrar com o ChatGPT'), sbsSolid, sikArrowRight, @LoginClick);
  CheckButton := Btn(PJT('Verificar de novo'), sbsSoft, sikRedo, @CheckClick);
  FCaptions[1] := Lbl(PJT('Modelo'));
  Model := TComboBox.Create(Self); Model.Parent := Self; Model.Style := csDropDown;
  FCaptions[2] := Lbl(PJT('Chave da API'));
  Token := TEdit.Create(Self); Token.Parent := Self; Token.PasswordChar := '*';
  FCaptions[3] := Lbl(PJT('Endereço (opcional)'));
  Endpoint := TEdit.Create(Self); Endpoint.Parent := Self; Endpoint.OnExit := @EndpointExit;
  FCaptions[4] := Lbl(PJT('Tempo limite (s)'));
  TimeoutEdit := TEdit.Create(Self); TimeoutEdit.Parent := Self;
  FNote := Lbl(''); FNote.Font.Color := clSuiteWarning;
  Status := Lbl(PJT('A configuração e a chave ficam no seu computador, na pasta de configuração do MultiProject.'));
  Status.Font.Color := clSuiteMuted;
  TestButton := Btn(PJT('Testar'), sbsSoft, sikTests, @TestClick);
  SaveButton := Btn(PJT('Salvar'), sbsSolid, sikSave, @SaveClick);
  CancelButton := Btn(PJT('Cancelar'), sbsSoft, sikClose, @CancelClick);
  FAsk := TAIBackgroundAsk.Create(Self);
  FAsk.ShutdownWaitMs := 0;       { fechar a janela nao espera a rede }
  FAsk.OnDone := @TestDone;
  FLogin := TAIBackgroundAsk.Create(Self);
  FLogin.ShutdownWaitMs := 0; FLogin.OnDone := @LoginDone;
  { a configuracao gravada abre como estava }
  FKind := LLM.ProviderKind;
  FKept[FKind].Known := True; FKept[FKind].Endpoint := LLM.Endpoint; FKept[FKind].Model := LLM.Model; FKept[FKind].Token := LLM.Token;
  TimeoutEdit.Text := IntToStr(Max(10, LLM.Timeout div 1000));
  FAccess := AILLMProviderAccess(FKind);
  if (FKind = llmOpenAICompatible) and LocalAddress(LLM.Endpoint) then FAccess := paLocal;
  FFilling := True; Choices[FAccess].Checked := True; FFilling := False;
  FillProviders;
  FillFields;
end;

procedure TPJAIConfigDialog.FillProviders;
const FIRST: array[0..18] of TAILLMProviderKind = (llmCodex, llmAntigravity, llmOpenAI, llmGemini, llmClaude, llmOpenRouter,
  llmMistral, llmGroq, llmCerebras, llmXAI, llmDeepSeek, llmQwen, llmKimi, llmGLM, llmRunPod, llmOllama, llmLlamaCpp, llmNeuralAPI,
  llmOpenAICompatible);
var K: TAILLMProviderKind;
begin
  FKinds := nil; Provider.Items.Clear;
  for K in FIRST do
    if Fits(K, FAccess) then
    begin
      SetLength(FKinds, Length(FKinds) + 1); FKinds[High(FKinds)] := K;
      Provider.Items.Add(PJProviderText(K));
      if K = FKind then Provider.ItemIndex := High(FKinds);
    end;
  if Provider.ItemIndex < 0 then begin Provider.ItemIndex := 0; FKind := FKinds[0]; end;
end;

{ guarda o que foi digitado no provedor que sai }
procedure TPJAIConfigDialog.Keep;
begin
  FKept[FKind].Known := True;
  FKept[FKind].Endpoint := Trim(Endpoint.Text); FKept[FKind].Model := ModelValue; FKept[FKind].Token := Trim(Token.Text);
end;

function TPJAIConfigDialog.ModelValue: string;
begin
  Result := Trim(Model.Text);
  if FAccess <> paAccount then Exit;
  if (Result = '') or (Result = PJT('padrão da conta')) then
    if FKind = llmCodex then Result := CODEX_ACCOUNT_MODEL else Result := '';
end;

procedure TPJAIConfigDialog.FillFields;
var L: TStringList; S: string;
begin
  if not FKept[FKind].Known then
  begin
    FKept[FKind].Known := True;
    if FAccess <> paAccount then FKept[FKind].Model := GetAILLMDefaultModel(CatalogName(FKind));
  end;
  L := TStringList.Create;
  try
    if FKind <> llmCodex then GetAILLMModelsForProvider(CatalogName(FKind), L);
    if FAccess = paAccount then L.Insert(0, PJT('padrão da conta'));
    Model.Items.Assign(L);
  finally
    L.Free;
  end;
  S := FKept[FKind].Model;
  if (FAccess = paAccount) and ((S = '') or (S = CODEX_ACCOUNT_MODEL)) then S := PJT('padrão da conta');
  Model.Text := S;
  Token.Text := FKept[FKind].Token;
  Endpoint.Text := FKept[FKind].Endpoint;
  if FAccess = paAccount then
  begin
    FCaptions[3].Caption := PJT('Caminho do programa (opcional)');
    Endpoint.TextHint := PJT('vazio = procurar sozinho');
  end
  else
  begin
    FCaptions[3].Caption := PJT('Endereço (opcional)');
    Endpoint.TextHint := PJT('vazio = padrão do provedor; ex. http://127.0.0.1:8080/v1/chat/completions');
  end;
  { avisos: o que a pessoa precisa saber antes de escolher }
  case FKind of
    llmAntigravity: FNote.Caption := PJT('Os termos do Google não deixam claro se outro programa pode usar esta conta. O risco de bloqueio é da sua conta.');
    llmDeepSeek, llmQwen, llmKimi, llmGLM:
      FNote.Caption := PJT('Este provedor é da China. Não envie dado pessoal nem de prefeitura sem autorização de quem responde por ele.');
    else FNote.Caption := '';
  end;
  FLoginKnown := False; FEntering := False;
  FLogin.Cancel;
  ShowLogin;
  if FKind = llmCodex then CheckLogin;
end;

{ ---------------- lugar das coisas ---------------- }

procedure TPJAIConfigDialog.Arrange;
var Y, M, W, X, I: Integer; Bmp: TBitmap;

  function Tall(L: TLabel; AWidth: Integer): Integer;
  begin
    Bmp.Canvas.Font.Assign(L.Font);
    if Bmp.Canvas.Font.Size = 0 then Bmp.Canvas.Font.Size := 10;
    Result := PJTextRect(Bmp.Canvas, L.Caption, AWidth).Bottom + PJPx(4);
  end;

  procedure Text(L: TLabel);
  var H: Integer;
  begin
    if L.Caption = '' then begin L.Visible := False; Exit; end;
    H := Tall(L, W);
    L.SetBounds(M, Y, W, H);
    L.Visible := True;
    Inc(Y, H + PJPx(8));
  end;

  procedure Row(L: TLabel; C: TControl; AShow: Boolean; AWidth: Integer = 0);
  var H: Integer;
  begin
    L.Visible := AShow; C.Visible := AShow;
    if not AShow then Exit;
    if AWidth = 0 then AWidth := W - X;
    H := Tall(L, X - PJPx(10));
    L.SetBounds(M, Y + PJPx(4), X - PJPx(10), H);
    C.SetBounds(M + X, Y, AWidth, C.Height);
    Inc(Y, Max(H, C.Height) + PJPx(10));
  end;

  procedure Place(B: TSuiteButton; var AX: Integer; ARight: Boolean);
  var N: Integer;
  begin
    N := Max(PJPx(110), PJButtonNeeds(B, True) + PJPx(12));
    if ARight then Dec(AX, N);
    B.SetBounds(AX, Y, N, PJPx(36));
    if ARight then Dec(AX, PJPx(8)) else Inc(AX, N + PJPx(8));
  end;

begin
  Bmp := TBitmap.Create;
  try
    Bmp.SetSize(4, 4);
    M := PJPx(18); W := ClientWidth - 2 * M; X := PJPx(190); Y := PJPx(14);
    Text(FCaptions[5]);
    for I := 0 to 2 do
    begin
      Choices[ACCESS_ORDER[I]].SetBounds(M, Y, W, PJPx(26));
      Inc(Y, PJPx(28));
    end;
    Inc(Y, PJPx(8));
    Row(FCaptions[0], Provider, True);
    Text(FNote);
    Text(AccountLabel);
    LoginButton.Visible := (FKind = llmCodex) and FLoginKnown and (FLoginState in [cxlNotLoggedIn, cxlAPIKey]);
    CheckButton.Visible := FKind = llmCodex;
    if CheckButton.Visible then
    begin
      I := M;
      if LoginButton.Visible then Place(LoginButton, I, False);
      Place(CheckButton, I, False);
      Inc(Y, PJPx(46));
    end;
    Row(FCaptions[1], Model, True);
    Row(FCaptions[2], Token, FAccess <> paAccount);
    Row(FCaptions[3], Endpoint, True);
    Row(FCaptions[4], TimeoutEdit, True, PJPx(90));
    Status.SetBounds(M, Y, W, Max(PJPx(56), Tall(Status, W)));
    Inc(Y, Status.Height + PJPx(8));
    I := M; Place(TestButton, I, False);
    I := M + W; Place(CancelButton, I, True); Place(SaveButton, I, True);
    ClientHeight := Y + PJPx(50);
  finally
    Bmp.Free;
  end;
end;

{ ---------------- conta do ChatGPT ---------------- }

procedure TPJAIConfigDialog.ShowLogin;
begin
  AccountLabel.Font.Color := clSuiteText;
  if FKind = llmAntigravity then
    AccountLabel.Caption := PJT('Precisa do Antigravity instalado, com a sua conta já conectada nele. Gasta o limite do seu plano.')
  else if FKind <> llmCodex then AccountLabel.Caption := ''
  else if FEntering then
    AccountLabel.Caption := PJT('Termine de entrar na página que abriu no navegador. Depois, clique em Verificar de novo.')
  else if not FLoginKnown then AccountLabel.Caption := PJT('Verificando a conta...')
  else
    case FLoginState of
      cxlNotInstalled: AccountLabel.Caption := PJT('O Codex, programa oficial da OpenAI, não está instalado. Instale e clique em Verificar de novo.');
      cxlNotLoggedIn: AccountLabel.Caption := PJT('O Codex está instalado, mas sem conta conectada.');
      cxlAPIKey: AccountLabel.Caption := PJT('O Codex está com uma chave de API, que cobra por uso. Entre com a sua conta para usar o plano.');
      cxlAccount:
        begin
          AccountLabel.Caption := PJT('Conta do ChatGPT conectada. Gasta o limite do seu plano.');
          AccountLabel.Font.Color := clSuiteSuccess;
        end;
    end;
  CheckButton.Enabled := not FLogin.Busy;
  Arrange;
end;

procedure TPJAIConfigDialog.CheckLogin;
var W: TLoginWork; Why: string;
begin
  if FLogin.Busy then Exit;
  W := TLoginWork.Create; W.Path := Trim(Endpoint.Text); UniqueString(W.Path);
  FLoginKnown := False; FEntering := False;
  FLogin.Start(W, Why);
  ShowLogin;
end;

procedure TPJAIConfigDialog.LoginDone(Sender: TObject; AOk: Boolean; const AAnswer, AReason: string; ATries: Integer);
begin
  if FKind <> llmCodex then Exit;
  FLoginKnown := True;
  FLoginState := cxlNotInstalled;
  if AOk then FLoginState := TAICodexLogin(StrToIntDef(AAnswer, 0));
  ShowLogin;
end;

procedure TPJAIConfigDialog.CheckClick(Sender: TObject);
begin
  CheckLogin;
end;

procedure TPJAIConfigDialog.LoginClick(Sender: TObject);
var Why: string;
begin
  if StartCodexLogin(Why, Trim(Endpoint.Text)) then begin FEntering := True; ShowLogin; end
  else begin Status.Caption := Why; Arrange; end;
end;

function TPJAIConfigDialog.CheckingLogin: Boolean;
begin
  Result := FLogin.Busy;
end;

{ ---------------- escolhas ---------------- }

procedure TPJAIConfigDialog.SetAccess(AValue: TAIProviderAccess);
begin
  if AValue = FAccess then Exit;
  Keep;
  { resposta de agente demora mais que a de um servidor }
  if (AValue = paAccount) and (Trim(TimeoutEdit.Text) = '120') then TimeoutEdit.Text := '300'
  else if (FAccess = paAccount) and (Trim(TimeoutEdit.Text) = '300') then TimeoutEdit.Text := '120';
  FAccess := AValue;
  FillProviders;
  FillFields;
end;

procedure TPJAIConfigDialog.AccessClick(Sender: TObject);
begin
  if FFilling or not TRadioButton(Sender).Checked then Exit;
  SetAccess(TAIProviderAccess(TRadioButton(Sender).Tag));
end;

procedure TPJAIConfigDialog.ProviderChange(Sender: TObject);
begin
  if (Provider.ItemIndex < 0) or (FKinds[Provider.ItemIndex] = FKind) then Exit;
  Keep;
  FKind := FKinds[Provider.ItemIndex];
  FillFields;
end;

{ outro caminho para o Codex: confere de novo }
procedure TPJAIConfigDialog.EndpointExit(Sender: TObject);
begin
  if (FKind = llmCodex) and (Trim(Endpoint.Text) <> FKept[FKind].Endpoint) then
  begin
    FKept[FKind].Endpoint := Trim(Endpoint.Text);
    FLogin.Cancel;
    CheckLogin;
  end;
end;

procedure TPJAIConfigDialog.Choose(AAccess: TAIProviderAccess);
begin
  Choices[AAccess].Checked := True;
  SetAccess(AAccess);
end;

procedure TPJAIConfigDialog.ChooseProvider(AKind: TAILLMProviderKind);
var I: Integer;
begin
  for I := 0 to High(FKinds) do if FKinds[I] = AKind then Provider.ItemIndex := I;
  ProviderChange(Provider);
end;

function TPJAIConfigDialog.NoteText: string;
begin
  Result := FNote.Caption;
end;

{ ---------------- testar e gravar ---------------- }

function TPJAIConfigDialog.Apply(LLM: TAIUnifiedLLM): Boolean;
begin
  Result := False;
  if (ModelValue = '') and (FAccess <> paAccount) then begin Status.Caption := PJT('Informe o modelo.'); Arrange; Exit; end;
  LLM.ProviderKind := FKind;
  LLM.Endpoint := Trim(Endpoint.Text);
  LLM.Model := ModelValue;
  if FAccess = paAccount then LLM.Token := '' else LLM.Token := Trim(Token.Text);
  LLM.Timeout := Max(10, StrToIntDef(Trim(TimeoutEdit.Text), 120)) * 1000;
  Result := True;
end;

procedure TPJAIConfigDialog.TestClick(Sender: TObject);
var LLM: TAIUnifiedLLM; Spec: TPJAskSpec; Why: string;
begin
  LLM := TAIUnifiedLLM.Create(nil);
  try
    if not Apply(LLM) then Exit;
    Spec := Default(TPJAskSpec);
    Spec.Provider := LLM.ProviderKind; Spec.Endpoint := LLM.Endpoint; Spec.Model := LLM.Model; Spec.Token := LLM.Token;
    Spec.Timeout := LLM.Timeout; Spec.MaxTokens := 20; Spec.MaxTries := 1; Spec.Prompt := 'Responda apenas: OK';
  finally
    LLM.Free;
  end;
  if not FAsk.Start(TPJAskWork.Create(Spec), Why) then Exit;
  TestButton.Enabled := False;
  Status.Font.Color := clSuiteMuted;
  Status.Caption := PJT('Testando...');
  Arrange;
end;

procedure TPJAIConfigDialog.TestDone(Sender: TObject; AOk: Boolean; const AAnswer, AReason: string; ATries: Integer);
var W: TPJAskWork;
begin
  TestButton.Enabled := True;
  W := FAsk.Work as TPJAskWork;
  if AOk then
  begin
    Status.Font.Color := clSuiteSuccess;
    Status.Caption := Format(PJT('A IA respondeu: %s'), [Copy(Trim(AAnswer), 1, 80)]);
  end
  else
  begin
    Status.Font.Color := clSuiteDanger;
    Status.Caption := PJAskFaultText(W.Fault, PJAskPlace(W.Spec), W.Seconds) + LineEnding + Copy(AReason, 1, 300);
  end;
  Arrange;
end;

procedure TPJAIConfigDialog.SaveClick(Sender: TObject);
var LLM: TAIUnifiedLLM;
begin
  LLM := TAIUnifiedLLM.Create(nil);
  try
    if Apply(LLM) then ModalResult := mrOK;
  finally
    LLM.Free;
  end;
end;

procedure TPJAIConfigDialog.CancelClick(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

procedure TPJAIConfigDialog.DialogKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Key = VK_ESCAPE) and not Provider.DroppedDown and not Model.DroppedDown then begin Key := 0; ModalResult := mrCancel; end
  else if (Key = VK_RETURN) and (ActiveControl is TEdit) then begin Key := 0; SaveClick(nil); end;
end;

function PJConfigureAI(AOwner: TComponent): Boolean;
var LLM: TAIUnifiedLLM; D: TPJAIConfigDialog;
begin
  Result := False;
  LLM := TAIUnifiedLLM.Create(nil);
  try
    if not LLM.LoadConfigFromAppData(APP_CONFIG) and not LLM.LoadConfigFromAppData('ChatGPT') then
    begin LLM.ProviderKind := llmCodex; LLM.Timeout := 300000; end;       { primeira vez: comeca pela conta, sem cobranca por uso }
    D := TPJAIConfigDialog.CreateFor(AOwner, LLM);
    try
      if (D.ShowModal <> mrOK) or not D.Apply(LLM) then Exit;
      Result := LLM.SaveConfigToAppData(APP_CONFIG);
      if not Result then MessageDlg('IA', PJT('Não foi possível gravar a configuração.'), mtError, [mbOK], 0);
    finally
      D.Free;
    end;
  finally
    LLM.Free;
  end;
end;

end.
