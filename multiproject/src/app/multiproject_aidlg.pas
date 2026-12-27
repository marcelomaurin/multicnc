unit multiproject_aidlg;

{ MultiProject - telas da IA (biblioteca CHATGPT, TAIUnifiedLLM).

  - PJConfigureAI: provedor, endereco, modelo, chave e tempo limite, com botao
    de teste; grava em <AppData>/MultiProject/chatgpt.ini pelo proprio
    componente (SaveConfigToAppData). A chave fica nesse arquivo local.
  - PJCreateLLM: carrega a configuracao (MULTIPROJECT_AI_CONFIG, MultiProject
    ou ChatGPT, nessa ordem); sem nenhuma, abre a tela de configuracao.
  - PJAskChecked: pergunta e confere a resposta; se o verificador recusar, pede
    a IA para corrigir (ate 2 novas tentativas), mandando o motivo da recusa.
  - PJShowAdvice: mostra a orientacao da IA e pergunta o que aplicar. }

{$mode objfpc}{$H+}

interface

uses Classes, SysUtils, Math, Forms, Controls, StdCtrls, Dialogs, ExtCtrls, aiunifiedllm, aillmproviders, multiproject_lang;

type
  { devolve True quando a resposta passa no verificador; Reason diz por que nao }
  TPJAnswerCheck = function(const Text: string; out Reason: string): Boolean of object;

function PJConfigureAI(AOwner: TComponent): Boolean;
function PJCreateLLM(AOwner: TComponent; out LLM: TAIUnifiedLLM; out Why: string): Boolean;
function PJAskChecked(LLM: TAIUnifiedLLM; const Prompt: string; Check: TPJAnswerCheck;
  out Answer, Reason: string; out Tries: Integer): Boolean;
{ Updates/Plan: o que oferecer; devolve False se o usuario cancelar }
function PJShowAdvice(AOwner: TComponent; const Title, Text: string; HasUpdates, HasPlan: Boolean;
  out ApplyUpdates, ImportPlan: Boolean): Boolean;

implementation

uses multiproject_ai_assist, multiproject_dpi;

const
  APP_CONFIG = 'MultiProject';

type
  TPJAIConfigDialog = class(TForm)
  private
    FProvider: TComboBox;
    FEndpoint, FModel, FToken, FTimeout: TEdit;
    FStatus: TLabel;
    FKinds: array of TAILLMProviderKind;
    procedure TestClick(Sender: TObject);
    function Apply(LLM: TAIUnifiedLLM): Boolean;
  public
    constructor CreateFor(AOwner: TComponent; LLM: TAIUnifiedLLM);
  end;

constructor TPJAIConfigDialog.CreateFor(AOwner: TComponent; LLM: TAIUnifiedLLM);
var K: TAILLMProviderKind; Y: Integer; B: TButton;

  function Field(const Cap, Value, Hint: string): TEdit;
  var L: TLabel;
  begin
    L := TLabel.Create(Self); L.Parent := Self; L.SetBounds(12, Y + 4, 150, 20); L.Caption := Cap;
    Result := TEdit.Create(Self); Result.Parent := Self; Result.SetBounds(170, Y, 360, 28);
    Result.Text := Value; Result.TextHint := Hint;
    Inc(Y, 38);
  end;

begin
  inherited CreateNew(AOwner);
  Caption := PJT('MultiProject · Configurar IA');
  BorderStyle := bsDialog;
  Position := poOwnerFormCenter;
  ClientWidth := 544; ClientHeight := 330;
  Y := 14;
  with TLabel.Create(Self) do
  begin
    Parent := Self; SetBounds(12, Y + 4, 150, 20); Caption := PJT('Provedor');
  end;
  FProvider := TComboBox.Create(Self); FProvider.Parent := Self; FProvider.SetBounds(170, Y, 360, 28);
  FProvider.Style := csDropDownList;
  for K := Low(TAILLMProviderKind) to High(TAILLMProviderKind) do
    if Pos('antigravity', LowerCase(AILLMProviderKindName(K))) = 0 then        { agente de linha de comando nao serve para planejar }
    begin
      SetLength(FKinds, Length(FKinds) + 1); FKinds[High(FKinds)] := K;
      FProvider.Items.Add(AILLMProviderKindName(K));
      if K = LLM.ProviderKind then FProvider.ItemIndex := FProvider.Items.Count - 1;
    end;
  if FProvider.ItemIndex < 0 then FProvider.ItemIndex := 0;
  Inc(Y, 38);
  FEndpoint := Field(PJT('Endereço (opcional)'), LLM.Endpoint, PJT('vazio = padrão do provedor; ex. http://127.0.0.1:8080/v1/chat/completions'));
  FModel := Field(PJT('Modelo'), LLM.Model, PJT('ex. gpt-4o-mini, claude-sonnet, qwen2.5-14b'));
  FToken := Field(PJT('Chave da API'), LLM.Token, PJT('vazio para modelo local'));
  FToken.PasswordChar := '*';
  FTimeout := Field(PJT('Tempo limite (s)'), IntToStr(Max(10, LLM.Timeout div 1000)), '120');
  FStatus := TLabel.Create(Self); FStatus.Parent := Self; FStatus.SetBounds(12, Y, 518, 50);
  FStatus.WordWrap := True; FStatus.AutoSize := False;
  FStatus.Caption := PJT('A configuração e a chave ficam no seu computador, na pasta de configuração do MultiProject.');
  B := TButton.Create(Self); B.Parent := Self; B.SetBounds(12, 282, 120, 32); B.Caption := PJT('Testar');
  B.OnClick := @TestClick;
  B := TButton.Create(Self); B.Parent := Self; B.SetBounds(300, 282, 110, 32); B.Caption := PJT('Salvar');
  B.ModalResult := mrOK; B.Default := True;
  B := TButton.Create(Self); B.Parent := Self; B.SetBounds(420, 282, 110, 32); B.Caption := PJT('Cancelar');
  B.ModalResult := mrCancel; B.Cancel := True;
  PJFitDpi(Self);
end;

function TPJAIConfigDialog.Apply(LLM: TAIUnifiedLLM): Boolean;
begin
  Result := False;
  if Trim(FModel.Text) = '' then begin FStatus.Caption := PJT('Informe o modelo.'); Exit; end;
  LLM.ProviderKind := FKinds[FProvider.ItemIndex];
  LLM.Endpoint := Trim(FEndpoint.Text);
  LLM.Model := Trim(FModel.Text);
  LLM.Token := Trim(FToken.Text);
  LLM.Timeout := Max(10, StrToIntDef(Trim(FTimeout.Text), 120)) * 1000;
  Result := True;
end;

procedure TPJAIConfigDialog.TestClick(Sender: TObject);
var LLM: TAIUnifiedLLM;
begin
  LLM := TAIUnifiedLLM.Create(nil);
  try
    if not Apply(LLM) then Exit;
    LLM.MaxTokens := 20; LLM.Temperature := 0; LLM.Stream := False;
    FStatus.Caption := PJT('Testando...');
    Screen.Cursor := crHourGlass;
    Application.ProcessMessages;
    try
      if LLM.Ask('Responda apenas: OK') then
        FStatus.Caption := Format(PJT('A IA respondeu: %s'), [Copy(Trim(LLM.LastResult), 1, 80)])
      else
        FStatus.Caption := Format(PJT('Falhou: %s'), [LLM.LastError]);
    finally
      Screen.Cursor := crDefault;
    end;
  finally
    LLM.Free;
  end;
end;

function PJConfigureAI(AOwner: TComponent): Boolean;
var LLM: TAIUnifiedLLM; D: TPJAIConfigDialog;
begin
  Result := False;
  LLM := TAIUnifiedLLM.Create(nil);
  try
    if not LLM.LoadConfigFromAppData(APP_CONFIG) then LLM.LoadConfigFromAppData('ChatGPT');
    D := TPJAIConfigDialog.CreateFor(AOwner, LLM);
    try
      repeat
        if D.ShowModal <> mrOK then Exit;
      until D.Apply(LLM);
      Result := LLM.SaveConfigToAppData(APP_CONFIG);
      if not Result then MessageDlg('IA', PJT('Não foi possível gravar a configuração.'), mtError, [mbOK], 0);
    finally
      D.Free;
    end;
  finally
    LLM.Free;
  end;
end;

function PJCreateLLM(AOwner: TComponent; out LLM: TAIUnifiedLLM; out Why: string): Boolean;
var Config: string; Loaded: Boolean;
begin
  Result := False; Why := '';
  LLM := TAIUnifiedLLM.Create(nil);
  Config := GetEnvironmentVariable('MULTIPROJECT_AI_CONFIG');
  if Config <> '' then Loaded := LLM.LoadFromIni(Config)
  else
  begin
    Loaded := LLM.LoadConfigFromAppData(APP_CONFIG);
    if not Loaded then Loaded := LLM.LoadConfigFromAppData('ChatGPT');
  end;
  if not Loaded or (Trim(LLM.Model) = '') then
  begin
    if (AOwner = nil) or not PJConfigureAI(AOwner) then
    begin
      Why := PJT('IA não configurada');
      FreeAndNil(LLM);
      Exit;
    end;
    LLM.LoadConfigFromAppData(APP_CONFIG);
  end;
  if Pos('antigravity', LowerCase(AILLMProviderKindName(LLM.ProviderKind))) > 0 then
  begin
    Why := PJT('Provedor de agente de linha de comando não serve para planejar');
    FreeAndNil(LLM);
    Exit;
  end;
  if Trim(LLM.Model) = '' then
  begin
    Why := PJT('Configure o modelo da IA');
    FreeAndNil(LLM);
    Exit;
  end;
  Result := True;
end;

function PJAskChecked(LLM: TAIUnifiedLLM; const Prompt: string; Check: TPJAnswerCheck;
  out Answer, Reason: string; out Tries: Integer): Boolean;
var Ask: string;
begin
  Result := False; Answer := ''; Reason := ''; Tries := 0;
  Ask := Prompt;
  while Tries < 3 do
  begin
    Inc(Tries);
    if not LLM.Ask(Ask) then
    begin
      Reason := Format(PJT('Falha do provedor de IA: %s'), [LLM.LastError]);
      Exit;
    end;
    Answer := LLM.LastResult;
    if Check(Answer, Reason) then Exit(True);
    { pede para corrigir, com o motivo da recusa }
    Ask := PJAIRepairPrompt(Prompt, Answer, Reason);
  end;
end;

function PJShowAdvice(AOwner: TComponent; const Title, Text: string; HasUpdates, HasPlan: Boolean;
  out ApplyUpdates, ImportPlan: Boolean): Boolean;
var F: TForm; M: TMemo; CU, CP: TCheckBox; B: TButton; Bottom: TPanel;
begin
  ApplyUpdates := False; ImportPlan := False;
  F := TForm.CreateNew(AOwner);
  try
    F.Caption := Title;
    F.Position := poOwnerFormCenter;
    F.Width := 640; F.Height := 520;
    Bottom := TPanel.Create(F); Bottom.Parent := F; Bottom.Align := alBottom; Bottom.Height := 96;
    Bottom.BevelOuter := bvNone;
    M := TMemo.Create(F); M.Parent := F; M.Align := alClient; M.ReadOnly := True;
    M.ScrollBars := ssAutoVertical; M.WordWrap := True; M.Text := Text;
    CU := TCheckBox.Create(F); CU.Parent := Bottom; CU.SetBounds(12, 6, 600, 24);
    CU.Caption := PJT('Aplicar os prazos sugeridos (Ctrl+Z desfaz)'); CU.Visible := HasUpdates;
    CP := TCheckBox.Create(F); CP.Parent := Bottom; CP.SetBounds(12, 32, 600, 24);
    CP.Caption := PJT('Trazer as tarefas novas como sugestões (aceite ou recuse na lateral)'); CP.Visible := HasPlan;
    CP.Checked := HasPlan;
    B := TButton.Create(F); B.Parent := Bottom; B.SetBounds(400, 58, 110, 30); B.Caption := 'OK';
    B.ModalResult := mrOK; B.Default := True;
    B := TButton.Create(F); B.Parent := Bottom; B.SetBounds(516, 58, 110, 30); B.Caption := PJT('Fechar');
    B.ModalResult := mrCancel; B.Cancel := True;
    PJFitDpi(F);
    Result := F.ShowModal = mrOK;
    if Result then
    begin
      ApplyUpdates := HasUpdates and CU.Checked;
      ImportPlan := HasPlan and CP.Checked;
    end;
  finally
    F.Free;
  end;
end;

end.
