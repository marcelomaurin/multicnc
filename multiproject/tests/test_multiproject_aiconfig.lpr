program test_multiproject_aiconfig;

{ Tela Configurar IA: conta, chave ou modelo local. Usa um "codex" e um "agy" de
  mentira: nao gasta conta, chave nem rede.
  Opcional: --shot <prefixo>. Linux: xvfb-run -a ./test_multiproject_aiconfig }

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}cthreads, BaseUnix,{$ENDIF}
  Interfaces, Classes, SysUtils, Forms, Controls, StdCtrls, Process, FileUtil,
  aiunifiedllm, aillmproviders, aillmmodelcatalog, aicodexbridge, aibackgroundask,
  multisuite_types, multisuite_controls, multisuite_i18n, multiproject_i18n, multiproject_dpi, multiproject_ask, multiproject_aiconfig;

var
  Passed, Failed: Integer;
  ShotPrefix, Dir: string;
  D: TPJAIConfigDialog;

type
  TFailFast = class
    procedure OnException(Sender: TObject; E: Exception);
  end;

procedure TFailFast.OnException(Sender: TObject; E: Exception);
begin
  Writeln('EXCECAO NA TELA: ', E.ClassName, ': ', E.Message);
  Halt(2);
end;

procedure Check(Cond: Boolean; const What: string);
begin
  if Cond then Inc(Passed) else begin Inc(Failed); Writeln('FALHOU: ', What); end;
end;

procedure Pump(AMs: Integer = 40);
var T: QWord;
begin
  T := GetTickCount64;
  repeat Application.ProcessMessages; CheckSynchronize(5); until GetTickCount64 - T >= AMs;
end;

procedure Shot(const AName: string);
var Output: string;
begin
  if ShotPrefix = '' then Exit;
  Pump(120); D.Repaint; Pump(60);
  RunCommand('import', ['-window', 'root', ShotPrefix + AName + '.png'], Output);
end;

procedure WaitLogin;
var T: QWord;
begin
  T := GetTickCount64;
  while D.CheckingLogin and (GetTickCount64 - T < 8000) do Pump(20);
  Pump;
end;

procedure WaitTest;
var T: QWord;
begin
  T := GetTickCount64;
  while not D.TestButton.Enabled and (GetTickCount64 - T < 10000) do Pump(20);
  Pump;
end;

function Script(const AName, ABody: string): string;
var L: TStringList;
begin
  Result := Dir + AName;
  L := TStringList.Create;
  try
    L.Text := '#!/bin/sh' + LineEnding + ABody;
    L.SaveToFile(Result);
  finally
    L.Free;
  end;
  {$IFDEF UNIX}fpChmod(Result, &700);{$ENDIF}
end;

function Load(const AName: string): string;
begin
  if FileExists(Dir + AName) then Result := ReadFileToString(Dir + AName) else Result := '';
end;

{ tudo o que esta visivel cabe na janela e nao fica por cima do vizinho }
procedure Fits(const Where: string);
var I, J: Integer; A, B: TControl;
begin
  for I := 0 to D.ControlCount - 1 do
  begin
    A := D.Controls[I];
    if not A.Visible then Continue;
    if (A.Left < 0) or (A.Top < 0) or (A.Left + A.Width > D.ClientWidth) or (A.Top + A.Height > D.ClientHeight) then
      Check(False, Where + ': fora da janela: ' + A.ClassName + ' ' + A.Caption);
    if (A is TSuiteButton) and (PJButtonNeeds(TSuiteButton(A), True) > A.Width) then Check(False, Where + ': botao cortado: ' + A.Caption);
    for J := I + 1 to D.ControlCount - 1 do
    begin
      B := D.Controls[J];
      if B.Visible and (A.Left < B.Left + B.Width) and (B.Left < A.Left + A.Width) and (A.Top < B.Top + B.Height) and (B.Top < A.Top + A.Height) then
        Check(False, Format('%s: um por cima do outro: %s "%s" e %s "%s"', [Where, A.ClassName, A.Caption, B.ClassName, B.Caption]));
    end;
  end;
  Check(D.ClientHeight <= PJPx(700), Format('%s: cabe em 768 (%d)', [Where, D.ClientHeight]));
end;

procedure Open(AKind: TAILLMProviderKind; const AEndpoint, AModel, AToken: string; ATimeout: Integer = 120000);
var LLM: TAIUnifiedLLM;
begin
  FreeAndNil(D);
  LLM := TAIUnifiedLLM.Create(nil);
  try
    LLM.ProviderKind := AKind; LLM.Endpoint := AEndpoint; LLM.Model := AModel; LLM.Token := AToken; LLM.Timeout := ATimeout;
    D := TPJAIConfigDialog.CreateFor(nil, LLM);
  finally
    LLM.Free;
  end;
  D.Show; Pump;
end;

{ configuracao antiga abre e grava igual }
procedure TestOld;
var K: TAILLMProviderKind; LLM: TAIUnifiedLLM; A: TAIProviderAccess;
begin
  LLM := TAIUnifiedLLM.Create(nil);
  try
    for K := Low(TAILLMProviderKind) to High(TAILLMProviderKind) do
    begin
      A := AILLMProviderAccess(K);
      if A = paAccount then Open(K, Dir + 'naoexiste', 'modelo-meu', '', 77000) else Open(K, 'http://servidor.exemplo:9/v1', 'modelo-meu', 'segredo', 77000);
      WaitLogin;
      Check((D.Access = A) and D.Choices[A].Checked and (D.Kind = K), AILLMProviderKindName(K) + ': abre na escolha certa');
      LLM.ProviderKind := llmOpenAI; LLM.Endpoint := ''; LLM.Model := ''; LLM.Token := '';
      Check(D.Apply(LLM) and (LLM.ProviderKind = K) and (LLM.Model = 'modelo-meu') and (LLM.Timeout = 77000) and (LLM.Endpoint <> ''),
        AILLMProviderKindName(K) + ': grava igual');
      Check((LLM.Token = 'segredo') = (A <> paAccount), AILLMProviderKindName(K) + ': chave');
      Fits(AILLMProviderKindName(K));
    end;
  finally
    LLM.Free;
  end;
  Open(llmOpenAICompatible, 'http://127.0.0.1:8080/v1/chat/completions', 'qwen', '');
  Check(D.Access = paLocal, 'servidor compativel na maquina abre em Modelo na minha maquina');
  Open(llmOpenAICompatible, 'http://172.20.1.5/v1', 'qwen', '');
  Check(D.Access = paLocal, 'rede da pessoa tambem');
  Open(llmOpenAICompatible, 'https://api.exemplo.com/v1', 'qwen', 'x');
  Check(D.Access = paKey, 'servidor de fora abre em chave');
end;

procedure TestChoices;
var LLM: TAIUnifiedLLM;
begin
  Open(llmOpenAI, '', 'gpt-x', 'chave-da-openai');
  Check((D.Provider.Items.IndexOf('OpenAI') >= 0) and (D.Provider.Items.IndexOf('Kimi') >= 0) and (D.Provider.Items.IndexOf('GLM') >= 0) and
    (D.Provider.Items.IndexOf('Ollama') < 0) and (D.Provider.Items.IndexOf('Google Antigravity') < 0), 'chave: so os que cobram por uso');
  Check(D.Token.Visible and not D.CheckButton.Visible and not D.LoginButton.Visible, 'chave: campo da chave, sem login');
  Check(D.Model.Items.Count > 0, 'sugestoes de modelo do catalogo');
  Shot('chave');
  { a chave nunca vai de um provedor para o outro }
  D.ChooseProvider(llmDeepSeek);
  Check((D.Token.Text = '') and (D.Model.Text = GetAILLMDefaultModel('DeepSeek')), 'provedor novo comeca sem a chave do outro');
  Check(Pos('China', D.NoteText) > 0, 'aviso dos provedores da China');
  Fits('china'); Shot('china');
  D.ChooseProvider(llmQwen); Check(Pos('China', D.NoteText) > 0, 'Qwen');
  D.ChooseProvider(llmKimi); Check(Pos('China', D.NoteText) > 0, 'Kimi');
  D.ChooseProvider(llmGLM); Check(Pos('China', D.NoteText) > 0, 'GLM');
  D.ChooseProvider(llmOpenAI);
  Check((D.Token.Text = 'chave-da-openai') and (D.Model.Text = 'gpt-x') and (D.NoteText = ''), 'voltar traz o que estava escrito');
  D.Choose(paLocal);
  Check((D.Provider.Items.IndexOf('Ollama') = 0) and (D.Provider.Items.IndexOf('OpenAI') < 0) and D.Endpoint.Visible, 'local: so os da maquina');
  Fits('local'); Shot('local');
  D.Choose(paAccount); WaitLogin;
  Check((D.Provider.Items.Count = 2) and not D.Token.Visible, 'conta: dois provedores e nenhuma chave');
  D.ChooseProvider(llmAntigravity);
  Check((Pos('termos do Google', D.NoteText) > 0) and not D.CheckButton.Visible, 'aviso dos termos do Google');
  Check(D.TimeoutEdit.Text = '300', 'a conta espera mais');
  Fits('antigravity'); Shot('antigravity');
  LLM := TAIUnifiedLLM.Create(nil);
  Check(D.Apply(LLM) and (LLM.Model = '') and (LLM.Token = ''), 'antigravity grava sem modelo e sem chave');
  LLM.Free;
  D.Choose(paKey);
  Check((D.Kind = llmOpenAI) and (D.Token.Text = 'chave-da-openai') and (D.TimeoutEdit.Text = '120'), 'volta a chave, intacta');
end;

{$IFDEF UNIX}
procedure TestCodex;
var T: QWord; P: string; LLM: TAIUnifiedLLM; Spec: TPJAskSpec; W: TPJAskWork; A, Why: string; N: Integer;

  procedure State(const AFile, ALogin, AText: string; AWant: TAICodexLogin; ALoginButton: Boolean);
  begin
    if ALogin = '' then P := Dir + 'naoexiste'
    else P := Script(AFile, 'if [ "$1" = "login" ] && [ "$2" = "status" ]; then ' + ALogin + '; exit $?; fi' + LineEnding +
      'if [ "$1" = "login" ]; then echo x > "' + Dir + 'entrou.txt"; exit 0; fi' + LineEnding +
      'cat > /dev/null; while [ $# -gt 0 ]; do [ "$1" = "--output-last-message" ] && OUT="$2"; shift; done; echo OK > "$OUT"');
    Open(llmCodex, P, CODEX_ACCOUNT_MODEL, '');
    WaitLogin;
    Check(D.LoginState = AWant, AFile + ': estado');
    Check(Pos(AText, D.AccountLabel.Caption) > 0, AFile + ': ' + D.AccountLabel.Caption);
    Check(D.LoginButton.Visible = ALoginButton, AFile + ': botao de entrar');
    Check(not FileExists(Dir + 'entrou.txt'), AFile + ': nada de login sem clique');
    Fits('codex ' + AFile); Shot('codex_' + AFile);
  end;

begin
  { a pergunta demorada nao prende a janela }
  P := Script('lento', 'sleep 2; echo "Logged in using ChatGPT"; exit 0');
  T := GetTickCount64;
  Open(llmCodex, P, '', '');
  Check(GetTickCount64 - T < 1500, Format('abrir nao espera o Codex: %d ms', [GetTickCount64 - T]));
  Check(D.CheckingLogin and not D.CheckButton.Enabled and (Pos('Verificando', D.AccountLabel.Caption) > 0), 'diz que esta verificando');
  T := GetTickCount64;
  FreeAndNil(D);
  Check(GetTickCount64 - T < 1000, 'fechar no meio da verificacao nao espera');

  State('ausente', '', 'não está instalado', cxlNotInstalled, False);
  State('com_chave', 'echo "Logged in using an API key - sk-***"; true', 'cobra por uso', cxlAPIKey, True);
  State('conectado', 'echo "Logged in using ChatGPT" >&2; true', 'conectada', cxlAccount, False);
  Check(D.Model.Text = 'padrão da conta', 'modelo da conta escrito para gente: ' + D.Model.Text);
  LLM := TAIUnifiedLLM.Create(nil);
  Check(D.Apply(LLM) and (LLM.Model = CODEX_ACCOUNT_MODEL) and (LLM.Token = ''), 'grava o padrao da conta');
  LLM.Free;
  D.TestButton.Click; WaitTest;
  Check(D.Status.Caption = 'A IA respondeu: OK', 'testar pela conta: ' + D.Status.Caption);

  State('sem_conta', 'if [ -f "' + Dir + 'entrou.txt" ]; then echo "Logged in using ChatGPT"; true; else echo "Not logged in"; false; fi',
    'sem conta conectada', cxlNotLoggedIn, True);
  D.TestButton.Click; WaitTest;
  Check(Pos('A conta da IA não está pronta', D.Status.Caption) = 1, 'testar sem conta explica: ' + D.Status.Caption);
  D.LoginButton.Click;
  Check(Pos('navegador', D.AccountLabel.Caption) > 0, 'depois do clique, diz o que fazer: ' + D.AccountLabel.Caption + D.Status.Caption);
  T := GetTickCount64;
  while not FileExists(Dir + 'entrou.txt') and (GetTickCount64 - T < 5000) do Pump(20);
  Check(FileExists(Dir + 'entrou.txt'), 'o clique abriu o login oficial');
  Shot('codex_entrando');
  D.CheckButton.Click; WaitLogin;
  Check((D.LoginState = cxlAccount) and not D.LoginButton.Visible, 'verificar de novo mostra a conta');

  { Antigravity: planeja numa pasta vazia, longe dos arquivos da pessoa }
  P := Script('agy', 'printf "%s\n" "$@" > "' + Dir + 'args.txt"; pwd > "' + Dir + 'pwd.txt"; ls -A | wc -l > "' + Dir + 'count.txt"; echo ''{"status":"SUCCESS","response":"OK"}''');
  Spec := Default(TPJAskSpec); Spec.Provider := llmAntigravity; Spec.Endpoint := P; Spec.Timeout := 20000; Spec.MaxTries := 1; Spec.Prompt := 'oi';
  W := TPJAskWork.Create(Spec);
  try
    Check(W.Run(A, Why, N) and (Trim(A) = 'OK'), 'antigravity responde: ' + Why);
  finally
    W.Free;
  end;
  Check((Trim(Load('count.txt')) = '0') and (Trim(Load('pwd.txt')) <> GetCurrentDir) and not DirectoryExists(Trim(Load('pwd.txt'))), 'pasta vazia, apagada no fim');
  Check((Pos('--mode'#10'plan', Load('args.txt')) > 0) and (Pos('dangerously', Load('args.txt')) = 0), 'so planeja, sem permissao total');
end;
{$ENDIF}

procedure TestFaults;
begin
  Check(PJClassifyAsk('Codex nao encontrado. Instale o Codex da OpenAI e entre com a sua conta, ou informe o caminho dele em URL.') = afAccount, 'sem o programa');
  Check(PJClassifyAsk('Nenhuma conta do ChatGPT conectada. Entre com a sua conta (codex login).') = afAccount, 'sem conta');
  Check(PJClassifyAsk('O Codex esta conectado com uma chave de API, que cobra por uso.') = afAccount, 'com chave');
  Check(PJClassifyAsk('ChatGPT: Error: usage limit reached') = afLimit, 'limite do plano');
  Check(PJClassifyAsk('O ChatGPT nao respondeu em 300 s.') = afTimeout, 'demora');
  Check(PJClassifyAsk('HTTP 401: x') = afKey, 'chave recusada continua');
end;

var I: Integer;
begin
  Passed := 0; Failed := 0; ShotPrefix := '';
  for I := 1 to ParamCount - 1 do if ParamStr(I) = '--shot' then ShotPrefix := ParamStr(I + 1);
  SuiteSetLang(slPtBR, False);
  Application.Initialize;
  Application.OnException := @TFailFast(nil).OnException;
  Dir := GetTempFileName('', 'pjcfg'); DeleteFile(Dir); Dir := IncludeTrailingPathDelimiter(Dir); ForceDirectories(Dir);
  D := nil;
  try
    TestFaults;
    TestOld;
    TestChoices;
    {$IFDEF UNIX}TestCodex;{$ENDIF}
  finally
    FreeAndNil(D);
    DeleteDirectory(Dir, False);
  end;
  if Failed = 0 then Writeln(Format('PASS: %d checks (conta, chave, local, login do ChatGPT, avisos, configuracao antiga)', [Passed]))
  else begin Writeln(Format('FAIL: %d de %d checks', [Failed, Passed + Failed])); Halt(1); end;
end.
