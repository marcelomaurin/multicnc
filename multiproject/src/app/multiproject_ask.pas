unit multiproject_ask;

{ Perguntas a IA sem travar a janela (MA01).

  - TPJAskSpec: copia de tudo que a pergunta usa. A linha de fundo nunca le o
    projeto nem a tela.
  - TPJAskWork: pergunta, confere com uma funcao pura e, se a resposta vier fora
    do contrato, devolve o motivo e pede de novo, ate MaxTries.
  - TPJAskPanel: a faixa que mostra a espera, a falha com o que fazer, ou a
    resposta pronta esperando um clique.
  - TPJAsker: junta as tres coisas. Um pedido por vez; trocar de projeto ou
    fechar cancela, e a resposta atrasada se perde. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, SyncObjs, Math, Forms, Controls, StdCtrls, ExtCtrls, Graphics, Dialogs,
  aibackgroundask, aiunifiedllm, aillmproviders, aillmmodelcatalog, multisuite_controls, multisuite_icons, multiproject_dpi, multiproject_lang, multiproject_log, multiproject_reach;

type
  TPJAskFault = (afNone, afNoConfig, afNetwork, afKey, afLimit, afTimeout, afContract, afAccount, afCut, afOther);

  { conferencia pura: so usa o texto e a copia do projeto em AContext }
  TPJAskCheck = function(const AText, AContext: string; out Reason: string): Boolean;

  TPJAskSpec = record
    Provider: TAILLMProviderKind;
    Endpoint, Model, Token, System, Prompt, Context: string;
    Timeout, MaxTokens, MaxTries: Integer;
    Temperature: Double;
    Check: TPJAskCheck;
  end;

  TPJAskWork = class(TAIBackgroundWork)
  private
    FLock: TCriticalSection;
    FLLM: TAIUnifiedLLM;
    function Fail(AFault: TPJAskFault; const ADetail: string; out AReason: string): Boolean;
  public
    Spec: TPJAskSpec;
    { leia so depois de terminar }
    Fault: TPJAskFault;
    Seconds: Integer;              // quanto a ultima pergunta esperou
    constructor Create(const ASpec: TPJAskSpec);
    destructor Destroy; override;
    function Run(out AAnswer, AReason: string; out ATries: Integer): Boolean; override;
    procedure Abort; override;
  end;

  TPJAskEnd = procedure(AOk: Boolean; const AAnswer, AModel: string; ATries: Integer) of object;

  TPJPanelMode = (pmHidden, pmNote, pmWaiting, pmFailed, pmReady);

  TPJAskPanel = class(TPanel)
  private
    FMode: TPJPanelMode;
    FText: TLabel;
    FButtons: array[0..2] of TSuiteButton;
    FTimer: TTimer;
    FBase, FKept, FDetail, FPlace, FNote, FReadyButton: string;
    FFault: TPJAskFault;
    FSeconds: Integer;
    FRetrying: Boolean;
    FStarted: QWord;
    FHideWhenIdle: Boolean;
    procedure Tick(Sender: TObject);
    procedure SetMode(AMode: TPJPanelMode);
    procedure Click0(Sender: TObject);
    procedure Click1(Sender: TObject);
    procedure Click2(Sender: TObject);
    function Stacked: Boolean;
    procedure Place;
  protected
    procedure Resize; override;
    procedure Paint; override;
  public
    OnCancel, OnRetry, OnConfigure, OnReady, OnChange: TNotifyEvent;
    constructor Create(AOwner: TComponent); override;
    procedure Waiting(const ABase: string);
    procedure Retrying;
    { AKept: o que continua guardado ("Sua mensagem esta guardada.") }
    procedure Failed(AFault: TPJAskFault; const APlace, ADetail, AKept: string; ASeconds: Integer);
    procedure Ready(const AText, AButton: string);
    procedure Note(const AText: string);
    procedure Clear;
    { refaz os textos no idioma atual }
    procedure Relabel;
    function Text: string;
    function Button(I: Integer): TSuiteButton;
    function WantedHeight: Integer;
    property Mode: TPJPanelMode read FMode;
    { detalhe tecnico, ja sem a chave }
    property Detail: string read FDetail;
    property Fault: TPJAskFault read FFault;
    { False: o lugar continua reservado quando nao ha nada a dizer }
    property HideWhenIdle: Boolean read FHideWhenIdle write FHideWhenIdle;
  end;

  TPJAsker = class(TComponent)
  private
    FAsk: TAIBackgroundAsk;
    FPanel: TPJAskPanel;
    FKept: string;
    FOnEnd: TPJAskEnd;
    FOnBusy: TNotifyEvent;
    procedure Done(Sender: TObject; AOk: Boolean; const AAnswer, AReason: string; ATries: Integer);
    procedure Progress(Sender: TObject; const AText: string);
    procedure CancelClick(Sender: TObject);
    procedure Changed;
  public
    OnCancelled: TNotifyEvent;     // a pessoa clicou Cancelar
    constructor Create(AOwner: TComponent); override;
    { le a configuracao; sem ela, a faixa oferece Configurar }
    function Configured(out ASpec: TPJAskSpec; APanel: TPJAskPanel; const AKept: string): Boolean;
    function Start(const ASpec: TPJAskSpec; APanel: TPJAskPanel; const ABase, AKept: string; AEnd: TPJAskEnd): Boolean;
    procedure Cancel;
    function Busy: Boolean;
    property OnBusy: TNotifyEvent read FOnBusy write FOnBusy;
  end;

const
  PJ_ASK_RETRY = 'de novo';        // andamento: a resposta foi recusada e vai outra pergunta

var
  { os testes poem '-': nunca falam com a IA que a pessoa configurou }
  PJAIConfigFile: string = '';

{ Configuracao gravada (MULTIPROJECT_AI_CONFIG, MultiProject ou ChatGPT). }
function PJLoadAskSpec(out ASpec: TPJAskSpec; out AWhy: string): Boolean;
function PJAskModel(const ASpec: TPJAskSpec): string;
function PJAskPlace(const ASpec: TPJAskSpec): string;
{ para mostrar: provedor e modelo no idioma da tela }
function PJProviderText(AKind: TAILLMProviderKind): string;
function PJModelText(const ASpec: TPJAskSpec): string;
{ causa provavel pelo texto do erro do provedor }
function PJClassifyAsk(const AError: string): TPJAskFault;
{ resposta comprida (lista e fichas): mais espaco e mais tempo }
procedure PJLongAnswer(var ASpec: TPJAskSpec);
function PJAskFaultText(AFault: TPJAskFault; const APlace: string; ASeconds: Integer): string;
function PJWaitText(AMs: Int64; const ABase: string; ARetrying: Boolean): string;

{ conferencias puras, uma por contrato }
function PJCheckAnalyst(const AText, AContext: string; out Reason: string): Boolean;
function PJCheckFeasibility(const AText, AContext: string; out Reason: string): Boolean;
function PJCheckCongruence(const AText, AContext: string; out Reason: string): Boolean;
function PJCheckChapter(const AText, AContext: string; out Reason: string): Boolean;
function PJCheckPlan(const AText, AContext: string; out Reason: string): Boolean;
function PJCheckAdvice(const AText, AContext: string; out Reason: string): Boolean;

implementation

uses
  FileUtil, multiproject_document, multiproject_json, multiproject_ai_contract, multiproject_ai_assist,
  multiproject_analyst, multiproject_feasibility, multiproject_conflicts, multiproject_projectdoc, multiproject_types;

const
  APP_CONFIG = 'MultiProject';

{ ---------------- configuracao ---------------- }

function PJLoadAskSpec(out ASpec: TPJAskSpec; out AWhy: string): Boolean;
var LLM: TAIUnifiedLLM; Config: string; Loaded: Boolean;
begin
  Result := False; AWhy := '';
  ASpec := Default(TPJAskSpec);
  LLM := TAIUnifiedLLM.Create(nil);
  try
    Config := PJAIConfigFile;
    if Config = '' then Config := GetEnvironmentVariable('MULTIPROJECT_AI_CONFIG');
    if Config = '-' then Loaded := False
    else if Config <> '' then Loaded := LLM.LoadFromIni(Config)
    else
    begin
      Loaded := LLM.LoadConfigFromAppData(APP_CONFIG);
      if not Loaded then Loaded := LLM.LoadConfigFromAppData('ChatGPT');
    end;
    { a conta tem o proprio modelo padrao }
    if not Loaded or ((Trim(LLM.Model) = '') and (AILLMProviderAccess(LLM.ProviderKind) <> paAccount)) then
    begin AWhy := PJT('IA não configurada'); Exit; end;
    ASpec.Provider := LLM.ProviderKind; ASpec.Endpoint := LLM.Endpoint; ASpec.Model := LLM.Model;
    ASpec.Token := LLM.Token; ASpec.Timeout := LLM.Timeout; ASpec.MaxTries := 3;
    ASpec.MaxTokens := 6000; ASpec.Temperature := 0.2;
    Result := True;
  finally
    LLM.Free;
  end;
end;

function PJAskModel(const ASpec: TPJAskSpec): string;
begin
  Result := AILLMProviderKindName(ASpec.Provider) + '/' + ASpec.Model;
end;

function PJProviderText(AKind: TAILLMProviderKind): string;
begin
  Result := PJT(AILLMProviderKindName(AKind));
end;

function PJModelText(const ASpec: TPJAskSpec): string;
begin
  Result := ASpec.Model;
  if (AILLMProviderAccess(ASpec.Provider) = paAccount) and ((Result = '') or (Result = CODEX_ACCOUNT_MODEL)) then
    Result := PJT('padrão da conta');
end;

function PJAskPlace(const ASpec: TPJAskSpec): string;
var P: Integer;
begin
  { so o servidor: o resto do endereco nao ajuda, e um parametro pode levar chave }
  if AILLMProviderAccess(ASpec.Provider) = paAccount then Exit(PJProviderText(ASpec.Provider));
  Result := Trim(ASpec.Endpoint);
  P := Pos('://', Result);
  if P > 0 then Delete(Result, 1, P + 2);
  P := Pos('@', Result);
  if P > 0 then Delete(Result, 1, P);
  for P := 1 to Length(Result) do
    if Result[P] in ['/', '?', '#'] then begin SetLength(Result, P - 1); Break; end;
  if Result = '' then Result := AILLMProviderKindName(ASpec.Provider);
end;

{ ---------------- causas e textos ---------------- }

const
  MAX_TOKENS = 32000;
  LONG_TIME = 240000;

procedure PJLongAnswer(var ASpec: TPJAskSpec);
begin
  ASpec.MaxTokens := MAX_TOKENS div 2;
  { ate 1000 o provedor le em segundos }
  if (ASpec.Timeout >= 1000) and (ASpec.Timeout < LONG_TIME) then ASpec.Timeout := LONG_TIME
  else if (ASpec.Timeout > 0) and (ASpec.Timeout < LONG_TIME div 1000) then ASpec.Timeout := LONG_TIME div 1000;
end;

{ modelo que pensa antes de responder pode gastar o limite todo pensando }
function CutShort(const AError: string): Boolean;
var S: string;
begin
  S := StringReplace(StringReplace(LowerCase(AError), ' ', '', [rfReplaceAll]), #10, '', [rfReplaceAll]);
  Result := (Pos('"finish_reason":"length"', S) > 0) or (Pos('"stop_reason":"max_tokens"', S) > 0) or (Pos('"finishreason":"max_tokens"', S) > 0);
end;

function PJClassifyAsk(const AError: string): TPJAskFault;
var S: string; Code: Integer;

  function Has(const A: array of string): Boolean;
  var I: Integer;
  begin
    Result := False;
    for I := 0 to High(A) do if Pos(A[I], S) > 0 then Exit(True);
  end;

begin
  if CutShort(AError) then Exit(afCut);
  S := LowerCase(AError);
  { recusas dos provedores de conta: o programa oficial falta, esta sem conta ou com chave }
  if Has(['codex nao encontrado', '(agy) nao encontrado', 'nenhuma conta do chatgpt', 'chave de api, que cobra']) then Exit(afAccount);
  if Has([' nao respondeu em ']) then Exit(afTimeout);
  if Has(['usage limit', 'rate limit', 'quota']) then Exit(afLimit);
  Code := 0;
  if Pos('http ', S) = 1 then Code := StrToIntDef(Copy(S, 6, 3), 0);
  case Code of
    401, 403: Exit(afKey);
    408, 504: Exit(afTimeout);
    429: Exit(afLimit);
    404: Exit(afNetwork);
  end;
  if Code >= 400 then
  begin
    if Has(['api key', 'api_key', 'unauthorized']) then Exit(afKey);
    Exit(afOther);
  end;
  if Has(['timeout', 'timed out', 'time-out', 'time out']) then Exit(afTimeout);
  if Has(['connect', 'socket', 'host', 'resolution', 'resolve', 'refused', 'network', 'ssl', 'url', 'stream read']) then Exit(afNetwork);
  Result := afOther;
end;

function PJAskFaultText(AFault: TPJAskFault; const APlace: string; ASeconds: Integer): string;
begin
  case AFault of
    afNoConfig: Result := PJT('Nenhuma IA configurada ainda.');
    afNetwork: Result := Format(PJT('Não consegui falar com a IA em %s.'), [APlace]);
    afKey: Result := PJT('A chave da IA foi recusada.');
    afLimit: Result := PJT('A IA pediu para esperar um pouco.');
    afTimeout: Result := Format(PJT('A IA não respondeu em %d segundos.'), [ASeconds]);
    afAccount: Result := PJT('A conta da IA não está pronta para uso.');
    afCut: Result := PJT('A IA gastou o limite pensando e não chegou a escrever.');
    afContract: Result := PJT('A IA respondeu, mas não de um jeito que eu consiga usar.');
    else Result := PJT('A IA devolveu um erro.');
  end;
end;

function PJWaitText(AMs: Int64; const ABase: string; ARetrying: Boolean): string;
begin
  if ARetrying then Result := PJT('A resposta veio incompleta. Pedindo de novo.')
  else if AMs < 1000 then Exit('•  •  •')
  else Result := ABase;
  if AMs >= 45000 then Result := PJT('Está demorando mais que o normal. Você pode continuar olhando o projeto.');
  if AMs >= 5000 then Result := Result + '  (' + IntToStr(AMs div 1000) + ' s)';
end;

{ ---------------- conferencias ---------------- }

function PJCheckAnalyst(const AText, AContext: string; out Reason: string): Boolean;
var R: TPJAnalystReply;
begin
  Result := PJParseAnalyst(AText, R, Reason, AContext);
end;

function PJCheckFeasibility(const AText, AContext: string; out Reason: string): Boolean;
var D: TPJFeasibilityDraft;
begin
  Result := PJParseFeasibility(AText, D, Reason);
end;

function PJCheckCongruence(const AText, AContext: string; out Reason: string): Boolean;
var L: TPJSuspicions;
begin
  Result := PJParseCongruence(AText, L, Reason, AContext);
end;

function PJCheckChapter(const AText, AContext: string; out Reason: string): Boolean;
var L: TPJStrings;
begin
  Result := PJParseChapter(AText, L, Reason, AContext);
end;

function PJCheckPlan(const AText, AContext: string; out Reason: string): Boolean;
var Q: TPJProject;
begin
  Q := TPJProject.Create;
  try
    ProjectFromJSONText(Q, AContext);
    Result := PJImportAIPlan(Q, PJExtractJSON(AText), 'conferencia', Reason) >= 0;
  finally
    Q.Free;
  end;
end;

function PJCheckAdvice(const AText, AContext: string; out Reason: string): Boolean;
var Q: TPJProject; A: TPJAdvice;
begin
  Q := TPJProject.Create;
  try
    ProjectFromJSONText(Q, AContext);
    Result := PJParseAdvice(Q, AText, A, Reason);
  finally
    Q.Free;
  end;
end;

{ ---------------- TPJAskWork ---------------- }

constructor TPJAskWork.Create(const ASpec: TPJAskSpec);
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  Spec := ASpec;
  { copias proprias: a outra linha nao divide texto com a tela }
  UniqueString(Spec.Endpoint); UniqueString(Spec.Model); UniqueString(Spec.Token);
  UniqueString(Spec.System); UniqueString(Spec.Prompt); UniqueString(Spec.Context);
end;

destructor TPJAskWork.Destroy;
begin
  FLock.Free;
  inherited Destroy;
end;

function TPJAskWork.Fail(AFault: TPJAskFault; const ADetail: string; out AReason: string): Boolean;
begin
  Fault := AFault;
  AReason := ADetail;
  if Trim(Spec.Token) <> '' then AReason := StringReplace(AReason, Spec.Token, '***', [rfReplaceAll]);
  Result := False;
end;

function TPJAskWork.Run(out AAnswer, AReason: string; out ATries: Integer): Boolean;
var LLM: TAIUnifiedLLM; Ask, Empty, Place: string; Ok: Boolean; T: QWord; F: TPJAskFault; G: TGUID;
begin
  Result := False; AAnswer := ''; AReason := ''; ATries := 0; Fault := afNone;
  Empty := '';
  LLM := TAIUnifiedLLM.Create(nil);
  try
    if Spec.Provider = llmAntigravity then
    begin
      { agente com ferramentas: so planeja, e numa pasta vazia, longe dos arquivos da pessoa }
      CreateGUID(G);
      Empty := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'multiproject_' + Copy(GUIDToString(G), 2, 36);
      if not ForceDirectories(Empty) then Exit(Fail(afOther, Empty, AReason));
      LLM.WorkingDir := Empty; LLM.AgentMode := 'plan';
    end;
    LLM.ProviderKind := Spec.Provider; LLM.Endpoint := Spec.Endpoint; LLM.Model := Spec.Model;
    LLM.Token := Spec.Token; LLM.Timeout := Spec.Timeout; LLM.SystemPrompt := Spec.System;
    LLM.MaxTokens := Spec.MaxTokens; LLM.Temperature := Spec.Temperature; LLM.Stream := False;
    PJLog('AI', Format('INICIO provider=%s model=%s endpoint=%s timeout=%d max_tries=%d temp=%.2f',
      [PJProviderText(Spec.Provider), Spec.Model, Spec.Endpoint, Spec.Timeout, Max(1, Spec.MaxTries), Spec.Temperature]));
    if Trim(Spec.System) <> '' then
      PJLogBlock('AI', 'SYSTEM_PROMPT', Spec.System);
    FLock.Acquire; try FLLM := LLM; finally FLock.Release; end;
    { IA desligada ou sem rede: diz logo, em vez de esperar o tempo da resposta }
    if AILLMProviderAccess(Spec.Provider) <> paAccount then
    begin
      Place := Trim(Spec.Endpoint);
      if Place = '' then Place := TAILLMProviderFactory.CreateProvider(Spec.Provider).GetDefaultEndpoint;
      T := GetTickCount64;
      if not PJCanReach(Place, PJ_REACH_MS, AReason) then
      begin
        ATries := 1; Seconds := Round((GetTickCount64 - T) / 1000);
        PJLog('AI', Format('SEM_CONEXAO (%d s): %s', [Seconds, AReason]));
        if Cancelled then Exit;
        Exit(Fail(afNetwork, AReason, AReason));
      end;
    end;
    Ask := Spec.Prompt;
    while (ATries < Max(1, Spec.MaxTries)) and not Cancelled do
    begin
      Inc(ATries);
      PJLogBlock('AI', Format('PROMPT (tentativa %d/%d)', [ATries, Max(1, Spec.MaxTries)]), Ask);
      T := GetTickCount64;
      Ok := LLM.Ask(Ask);
      Seconds := Round((GetTickCount64 - T) / 1000);
      if Cancelled then
      begin
        PJLog('AI', Format('CANCELADO durante tentativa %d (%d s)', [ATries, Seconds]));
        Exit;
      end;
      if not Ok then
      begin
        F := PJClassifyAsk(LLM.LastError);
        { a RTL diz so "erro de leitura" quando o tempo acaba }
        if (F = afNetwork) and (Spec.Timeout > 0) and (GetTickCount64 - T >= Spec.Timeout - 50) then F := afTimeout;
        PJLog('AI', Format('ERRO_LLM (tentativa %d, %d s, fault=%d): %s', [ATries, Seconds, Ord(F), LLM.LastError]));
        if (F = afCut) and (ATries < Spec.MaxTries) and (LLM.MaxTokens < MAX_TOKENS) then
        begin
          LLM.MaxTokens := Min(MAX_TOKENS, LLM.MaxTokens * 2);
          if LLM.Timeout > 0 then LLM.Timeout := LLM.Timeout * 2;
          PJLog('AI', Format('de novo, com limite de %d', [LLM.MaxTokens]));
          Report(PJ_ASK_RETRY);
          Continue;
        end;
        Exit(Fail(F, LLM.LastError, AReason));
      end;
      AAnswer := LLM.LastResult;
      PJLogBlock('AI', Format('RESPOSTA_IA (tentativa %d, %d s)', [ATries, Seconds]), AAnswer);
      if not Assigned(Spec.Check) then
      begin
        PJLog('AI', Format('ACEITO (sem Check, tentativa %d)', [ATries]));
        Exit(True);
      end;
      try
        Ok := Spec.Check(AAnswer, Spec.Context, AReason);
      except
        on E: Exception do begin PJLogError('IA', 'ao conferir a resposta'); Ok := False; AReason := E.Message; end;
      end;
      if Ok then
      begin
        PJLog('AI', Format('ACEITO pelo Check (tentativa %d)', [ATries]));
        Exit(True);
      end;
      PJLog('AI', Format('RECUSADO pelo Check (tentativa %d): %s', [ATries, AReason]));
      { pede para corrigir, com o motivo da recusa }
      Ask := PJAIRepairPrompt(Spec.Prompt, AAnswer, AReason);
      if ATries < Spec.MaxTries then Report(PJ_ASK_RETRY);
    end;
    if not Cancelled then
    begin
      PJLog('AI', Format('FALHA_CONTRATO apos %d tentativas: %s', [ATries, AReason]));
      Fail(afContract, AReason, AReason);
    end;
  finally
    FLock.Acquire; try FLLM := nil; finally FLock.Release; end;
    LLM.Free;
    if Empty <> '' then DeleteDirectory(Empty, False);
  end;
end;

procedure TPJAskWork.Abort;
begin
  { o provedor so marca o pedido; a leitura parada na rede acaba no tempo limite,
    e ate la a linha fica abandonada, sem entregar nada }
  FLock.Acquire;
  try
    if FLLM <> nil then FLLM.Cancel;
  finally
    FLock.Release;
  end;
end;

{ ---------------- TPJAskPanel ---------------- }

constructor TPJAskPanel.Create(AOwner: TComponent);
var I: Integer;
begin
  inherited Create(AOwner);
  BevelOuter := bvNone; Color := clSuiteCard; Caption := '';
  FHideWhenIdle := True;
  FText := TLabel.Create(Self);
  FText.Parent := Self; FText.AutoSize := False; FText.WordWrap := True; FText.Layout := tlCenter;
  FText.Font.Color := clSuiteText;
  for I := 0 to 2 do
  begin
    FButtons[I] := TSuiteButton.Create(Self);
    FButtons[I].Parent := Self; FButtons[I].Height := PJPx(30); FButtons[I].TabStop := True;
    FButtons[I].SetLook(sbsSoft, clSuitePrimary);
    FButtons[I].Visible := False;
  end;
  FButtons[0].OnClick := @Click0; FButtons[1].OnClick := @Click1; FButtons[2].OnClick := @Click2;
  FTimer := TTimer.Create(Self);
  FTimer.Enabled := False; FTimer.Interval := 200; FTimer.OnTimer := @Tick;
  SetMode(pmHidden);
end;

procedure TPJAskPanel.Paint;
begin
  inherited Paint;
  if FMode in [pmHidden, pmNote] then Exit;
  Canvas.Brush.Style := bsClear;
  if FMode = pmFailed then Canvas.Pen.Color := clSuiteDanger else Canvas.Pen.Color := clSuiteBorder;
  Canvas.Rectangle(0, 0, Width, Height);
end;

procedure TPJAskPanel.Resize;
begin
  inherited Resize;
  if FText <> nil then Place;
end;

{ faixa estreita (dentro de um dialogo): texto em cima, botoes embaixo }
function TPJAskPanel.Stacked: Boolean;
var I, X: Integer;
begin
  X := Width - PJPx(24);
  for I := 0 to 2 do if FButtons[I].Visible then Dec(X, PJButtonNeeds(FButtons[I], False) + PJPx(14));
  Result := X < PJPx(330);
end;

function TPJAskPanel.WantedHeight: Integer;
var R: TRect; X, I: Integer; Bmp: TBitmap; Any: Boolean;
begin
  X := Width - PJPx(24); Any := False;
  for I := 0 to 2 do
    if FButtons[I].Visible then
    begin
      Any := True;
      if not Stacked then Dec(X, FButtons[I].Width + PJPx(6));
    end;
  Bmp := TBitmap.Create;
  try
    Bmp.SetSize(4, 4); Bmp.Canvas.Font.Assign(FText.Font);
    R := PJTextRect(Bmp.Canvas, FText.Caption, Max(PJPx(120), X));
  finally
    Bmp.Free;
  end;
  if Stacked and Any then Result := R.Bottom + PJPx(8 + 34)
  else Result := Max(PJPx(42), R.Bottom + PJPx(12));
end;

procedure TPJAskPanel.Place;
var I, X, Y: Integer; Any: Boolean;
begin
  X := ClientWidth - PJPx(10); Any := False;
  if Stacked then Y := ClientHeight - PJPx(34) else Y := (ClientHeight - PJPx(30)) div 2;
  for I := 2 downto 0 do
    if FButtons[I].Visible then
    begin
      Any := True;
      FButtons[I].Width := PJButtonNeeds(FButtons[I], False) + PJPx(8);
      Dec(X, FButtons[I].Width);
      FButtons[I].SetBounds(X, Y, FButtons[I].Width, PJPx(30));
      Dec(X, PJPx(6));
    end;
  if Stacked then
    FText.SetBounds(PJPx(12), PJPx(4), Max(PJPx(60), ClientWidth - PJPx(24)), Max(PJPx(18), ClientHeight - PJPx(8 + 34 * Ord(Any))))
  else
    FText.SetBounds(PJPx(12), PJPx(4), Max(PJPx(60), X - PJPx(14)), Max(PJPx(20), ClientHeight - PJPx(8)));
end;

procedure TPJAskPanel.SetMode(AMode: TPJPanelMode);
begin
  FMode := AMode;
  FTimer.Enabled := AMode = pmWaiting;
  Relabel;
end;

procedure TPJAskPanel.Relabel;

  procedure Show(I: Integer; const ACaption: string);
  begin
    FButtons[I].Caption := ACaption;
    FButtons[I].Visible := ACaption <> '';
  end;

var H: Integer;
begin
  Show(0, ''); Show(1, ''); Show(2, '');
  FText.Font.Color := clSuiteText;
  case FMode of
    pmHidden: FText.Caption := '';
    pmNote: begin FText.Caption := PJTMsg(FNote); FText.Font.Color := clSuiteMuted; end;
    pmWaiting:
      begin
        FText.Caption := PJWaitText(GetTickCount64 - FStarted, PJT(FBase), FRetrying);
        if GetTickCount64 - FStarted >= 5000 then Show(0, PJT('Cancelar'));
      end;
    pmFailed:
      begin
        FText.Caption := PJAskFaultText(FFault, FPlace, FSeconds) + ' ' + PJT(FKept);
        case FFault of
          afNoConfig: Show(1, PJT('Configurar'));
          afKey: Show(1, PJT('Conferir a chave'));
          afAccount: Show(1, PJT('Conferir a configuração'));
          afNetwork: begin Show(0, PJT('Tentar de novo')); Show(1, PJT('Conferir a configuração')); end;
          else Show(0, PJT('Tentar de novo'));
        end;
        if (FFault <> afNoConfig) and (FDetail <> '') then Show(2, PJT('Ver detalhes'));
      end;
    pmReady: begin FText.Caption := FNote; Show(0, FReadyButton); end;
  end;
  if FMode = pmReady then FButtons[0].SetLook(sbsSolid, clSuitePrimary) else FButtons[0].SetLook(sbsSoft, clSuitePrimary);
  if FHideWhenIdle then Visible := FMode <> pmHidden;
  Place;
  if FMode in [pmFailed, pmReady, pmWaiting] then
  begin
    { presa embaixo de uma area, cresce com o texto; num dialogo o lugar e fixo }
    H := WantedHeight;
    if (Align = alBottom) and (H <> Height) then Height := H;
  end;
  Invalidate;
  if Assigned(OnChange) then OnChange(Self);
end;

procedure TPJAskPanel.Tick(Sender: TObject);
var Old: string;
begin
  Old := FText.Caption;
  if (PJWaitText(GetTickCount64 - FStarted, PJT(FBase), FRetrying) <> Old) or
    (not FButtons[0].Visible and (GetTickCount64 - FStarted >= 5000)) then Relabel;
end;

procedure TPJAskPanel.Waiting(const ABase: string);
begin
  FBase := ABase; FRetrying := False; FStarted := GetTickCount64;
  SetMode(pmWaiting);
end;

procedure TPJAskPanel.Retrying;
begin
  FRetrying := True;
  if FMode = pmWaiting then Relabel;
end;

procedure TPJAskPanel.Failed(AFault: TPJAskFault; const APlace, ADetail, AKept: string; ASeconds: Integer);
begin
  FFault := AFault; FPlace := APlace; FDetail := ADetail; FKept := AKept; FSeconds := ASeconds;
  SetMode(pmFailed);
end;

procedure TPJAskPanel.Ready(const AText, AButton: string);
begin
  FNote := AText; FReadyButton := AButton;
  SetMode(pmReady);
end;

procedure TPJAskPanel.Note(const AText: string);
begin
  FNote := AText;
  SetMode(pmNote);
end;

procedure TPJAskPanel.Clear;
begin
  SetMode(pmHidden);
end;

procedure TPJAskPanel.Click0(Sender: TObject);
begin
  case FMode of
    pmWaiting: if Assigned(OnCancel) then OnCancel(Self);
    pmFailed: if Assigned(OnRetry) then OnRetry(Self);
    pmReady: if Assigned(OnReady) then OnReady(Self);
  end;
end;

procedure TPJAskPanel.Click1(Sender: TObject);
begin
  if Assigned(OnConfigure) then OnConfigure(Self);
end;

procedure TPJAskPanel.Click2(Sender: TObject);
begin
  MessageDlg('MultiProject', FDetail, mtInformation, [mbOK], 0);
end;

function TPJAskPanel.Text: string;
begin
  Result := FText.Caption;
end;

function TPJAskPanel.Button(I: Integer): TSuiteButton;
begin
  Result := FButtons[I];
end;

{ ---------------- TPJAsker ---------------- }

constructor TPJAsker.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FAsk := TAIBackgroundAsk.Create(Self);
  FAsk.OnDone := @Done; FAsk.OnProgress := @Progress;
end;

procedure TPJAsker.Changed;
begin
  if Assigned(FOnBusy) then FOnBusy(Self);
end;

function TPJAsker.Busy: Boolean;
begin
  Result := FAsk.Busy;
end;

function TPJAsker.Configured(out ASpec: TPJAskSpec; APanel: TPJAskPanel; const AKept: string): Boolean;
var Why: string;
begin
  Result := PJLoadAskSpec(ASpec, Why);
  if not Result then APanel.Failed(afNoConfig, '', Why, AKept, 0);
end;

function TPJAsker.Start(const ASpec: TPJAskSpec; APanel: TPJAskPanel; const ABase, AKept: string; AEnd: TPJAskEnd): Boolean;
var Why: string;
begin
  Result := not Busy and FAsk.Start(TPJAskWork.Create(ASpec), Why);
  if not Result then
  begin
    PJLogEvent('TPJAsker', 'Start.RECUSADO', Format('busy=%s base="%s" why="%s"', [BoolToStr(Busy, True), ABase, Why]));
    Exit;
  end;
  PJLogEvent('TPJAsker', 'Start', Format('base="%s" model=%s', [ABase, PJAskModel(ASpec)]));
  FPanel := APanel; FKept := AKept; FOnEnd := AEnd;
  APanel.OnCancel := @CancelClick;
  APanel.Waiting(ABase);
  Changed;
end;

procedure TPJAsker.Progress(Sender: TObject; const AText: string);
begin
  if (AText = PJ_ASK_RETRY) and (FPanel <> nil) then FPanel.Retrying;
end;

procedure TPJAsker.Done(Sender: TObject; AOk: Boolean; const AAnswer, AReason: string; ATries: Integer);
var W: TPJAskWork; P: TPJAskPanel; E: TPJAskEnd; F: TPJAskFault;
begin
  W := FAsk.Work as TPJAskWork;
  P := FPanel; FPanel := nil; E := FOnEnd; FOnEnd := nil;
  PJLogEvent('TPJAsker', 'Done', Format('ok=%s tries=%d sec=%d reason="%s"',
    [BoolToStr(AOk, True), ATries, W.Seconds, AReason]));
  if AOk then P.Clear
  else
  begin
    F := W.Fault;
    if F = afNone then F := afOther;      { excecao na outra linha }
    P.Failed(F, PJAskPlace(W.Spec), AReason, FKept, W.Seconds);
  end;
  Changed;
  if Assigned(E) then E(AOk, AAnswer, PJAskModel(W.Spec), ATries);
end;

procedure TPJAsker.Cancel;
begin
  if not Busy then Exit;
  PJLogEvent('TPJAsker', 'Cancel', '');
  FAsk.Cancel;
  FOnEnd := nil;
  if FPanel <> nil then FPanel.Clear;
  FPanel := nil;
  Changed;
end;

procedure TPJAsker.CancelClick(Sender: TObject);
var P: TPJAskPanel;
begin
  P := FPanel;
  Cancel;
  if P <> nil then P.Note('Envio cancelado.');
  if Assigned(OnCancelled) then OnCancelled(Self);
end;

end.
