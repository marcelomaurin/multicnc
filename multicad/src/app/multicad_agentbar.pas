unit multicad_agentbar;

{ MultiCAD - a faixa da peca feita por IA (ficha CAD6): o que esta acontecendo,
  numa linha, e os botoes do momento. O trabalho esta em multicad_agentplan.

  Sem tarefa ela nao aparece nem ocupa espaco.

  A ficha so sai do computador depois que a pessoa permite, uma vez para cada
  servico. Servico neste computador nao precisa de permissao. }

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, SysUtils, Controls, ExtCtrls, StdCtrls, Forms, Graphics, multisuite_controls, multicad_textai,
  multicad_agentplan, multicad_main;

type
  TCadAgentBar = class(TPanel)
  private
    FMain: TMainForm;
    FAgent: TCadAgent;
    FTimer: TTimer;
    FText, FMore: TLabel;
    FAnswer: TComboBox;
    FRow: TPanel;
    FButtons: array[0..2] of TSuiteButton;
    FUsed: Integer;
    FLang, FShown: string;
    FHidden, FBusy, FForceReady: Boolean;
    procedure Timer(Sender: TObject);
    procedure Changed(Sender: TObject);
    procedure ModelChanged(Sender: TObject);
    procedure Rebuilt(Sender: TObject);
    procedure UserEdit(Sender: TObject);
    procedure OtherFile(Sender: TObject);
    function Picture(const AFile: string): Boolean;
    function AskText(const ASystem, AUser: string): ICadPlanReply;
    function AIReady: TCadAIReady;
    function Provider(out ALocal: Boolean): string;
    procedure Fill;
    procedure Say(const AText, AMore: string);
    procedure Button(const ACaption: string; AClick: TNotifyEvent; AMain: Boolean = False);
    procedure AcceptClick(Sender: TObject);
    procedure ConsentClick(Sender: TObject);
    procedure ConfigureClick(Sender: TObject);
    procedure ContinueClick(Sender: TObject);
    procedure StopClick(Sender: TObject);
    procedure TakeClick(Sender: TObject);
    procedure DeliverClick(Sender: TObject);
    procedure AnswerClick(Sender: TObject);
    procedure SheetClick(Sender: TObject);
    procedure HideClick(Sender: TObject);
  public
    { AArtifact: a peca da tarefa. AAsk: outra IA no lugar da configurada (testes) }
    constructor CreateFor(AMain: TMainForm; const AArtifact, ATaskFile: string; AAsk: TCadAskAI = nil);
    destructor Destroy; override;
    { para o teste de interface }
    procedure Press(I: Integer);
    procedure ForceReady;
    function Caption_: string;
    function ButtonCaption(I: Integer): string;
    property Agent: TCadAgent read FAgent;
    property AnswerBox: TComboBox read FAnswer;
  end;

{ cria a faixa quando ha tarefa e a peca e .mcad; nil = nada a fazer }
function StartCadAgent(AMain: TMainForm; const ATaskFile: string): TCadAgentBar;

implementation

uses fpjson, jsonparser, URIParser, multicad_i18n, multicad_aiconfig, multicad_log;

type
  { a resposta fica viva enquanto alguem precisar dela: a faixa ou o pedido }
  TReply = class(TInterfacedObject, ICadPlanReply)
  private
    FLock: TRTLCriticalSection;
    FReady: Boolean;
    FAnswer, FError: string;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Give(const AAnswer, AError: string);
    function Ready: Boolean;
    function Answer: string;
    function Error: string;
  end;

  TAskThread = class(TThread)
  private
    FReply: TReply;
    FHold: ICadPlanReply;
    FProvider: TCadTextAIProvider;
    FModel, FKey, FEndpoint, FSystem, FUser: string;
  protected
    procedure Execute; override;
  end;

constructor TReply.Create;
begin
  inherited Create; InitCriticalSection(FLock);
end;

destructor TReply.Destroy;
begin
  DoneCriticalSection(FLock);
  inherited Destroy;
end;

procedure TReply.Give(const AAnswer, AError: string);
begin
  EnterCriticalSection(FLock);
  try FAnswer := AAnswer; FError := AError; FReady := True; finally LeaveCriticalSection(FLock); end;
end;

function TReply.Ready: Boolean;
begin
  EnterCriticalSection(FLock); Result := FReady; LeaveCriticalSection(FLock);
end;

function TReply.Answer: string;
begin
  Result := FAnswer;
end;

function TReply.Error: string;
begin
  Result := FError;
end;

procedure TAskThread.Execute;
var A, E: string; Tokens: Integer;
begin
  A := ''; E := '';
  { estes modelos recusam um limite de resposta maior }
  Tokens := 16000;
  if (Pos('claude-3-5', FModel) = 1) or (Pos('deepseek-chat', FModel) = 1) or (Pos('gpt-3.5', FModel) = 1) then Tokens := 4096;
  try
    if not CadTextAISend(FProvider, FModel, FKey, FEndpoint, FSystem, FUser, A, E, 300000, Tokens) and (E = '') then E := 'sem resposta';
  except
    on X: Exception do E := X.Message;
  end;
  FReply.Give(A, E); FHold := nil;
end;

{ ---------------- a permissao ---------------- }

function ConsentFile: string;
begin
  Result := IncludeTrailingPathDelimiter(GetAppConfigDir(False)) + 'envio_ia.txt';
end;

function HasConsent(const AWho: string): Boolean;
var L: TStringList;
begin
  Result := False;
  if not FileExists(ConsentFile) then Exit;
  L := TStringList.Create;
  try
    try L.LoadFromFile(ConsentFile); Result := L.IndexOf(AWho) >= 0;
    except on E: Exception do CadLogException('ler ' + ConsentFile, E); end;
  finally L.Free; end;
end;

procedure SaveConsent(const AWho: string);
var L: TStringList;
begin
  L := TStringList.Create;
  try
    try
      if FileExists(ConsentFile) then L.LoadFromFile(ConsentFile);
      if L.IndexOf(AWho) < 0 then L.Add(AWho);
      ForceDirectories(ExtractFilePath(ConsentFile)); L.SaveToFile(ConsentFile);
    except on E: Exception do CadLogException('gravar ' + ConsentFile, E); end;
  finally L.Free; end;
end;

{ ---------------- a faixa ---------------- }

function TaskIdOf(const AFile: string): string;
var L: TStringList; J: TJSONData;
begin
  Result := ''; L := TStringList.Create; J := nil;
  try
    try
      L.LoadFromFile(AFile); J := GetJSON(L.Text);
      if J is TJSONObject then Result := TJSONObject(J).Get('task', '');
    except on E: Exception do CadLogException('ler a tarefa ' + AFile, E); end;
  finally J.Free; L.Free; end;
end;

function StartCadAgent(AMain: TMainForm; const ATaskFile: string): TCadAgentBar;
begin
  Result := nil;
  if (ATaskFile = '') or not FileExists(ATaskFile) or not SameText(ExtractFileExt(AMain.Document.FileName), '.mcad') then Exit;
  Result := TCadAgentBar.CreateFor(AMain, AMain.Document.FileName, ATaskFile);
end;

constructor TCadAgentBar.CreateFor(AMain: TMainForm; const AArtifact, ATaskFile: string; AAsk: TCadAskAI);
var I: Integer;
begin
  inherited Create(AMain);
  FMain := AMain; Visible := False; Parent := AMain; Align := alTop; Top := AMain.CommandTabs.Top + AMain.CommandTabs.Height + 1;
  BevelOuter := bvNone; Color := clSuiteCard; Caption := ''; Height := 44;
  FRow := TPanel.Create(Self); FRow.Parent := Self; FRow.Align := alRight; FRow.BevelOuter := bvNone; FRow.Color := Color; FRow.Caption := '';
  for I := 0 to High(FButtons) do
  begin
    FButtons[I] := TSuiteButton.Create(Self); FButtons[I].Parent := FRow; FButtons[I].BackColor := Color; FButtons[I].Visible := False;
  end;
  FText := TLabel.Create(Self); FText.Parent := Self; FText.AutoSize := False; FText.Font.Style := [fsBold]; FText.Font.Color := clSuiteText; FText.ShowAccelChar := False;
  FMore := TLabel.Create(Self); FMore.Parent := Self; FMore.AutoSize := False; FMore.Font.Color := clSuiteMuted; FMore.ShowAccelChar := False; FMore.WordWrap := True; FMore.ShowHint := True;
  FAnswer := TComboBox.Create(Self); FAnswer.Parent := Self; FAnswer.Visible := False;
  FAgent := TCadAgent.Create(AMain.Document, AMain.Rebuilder, AArtifact, ATaskFile, TaskIdOf(ATaskFile));
  FAgent.OnAsk := AAsk;
  FAgent.OnReady := @AIReady;
  if AAsk = nil then FAgent.OnAsk := @AskText;
  FAgent.OnPicture := @Picture; FAgent.OnChanged := @Changed; FAgent.OnModel := @ModelChanged; FAgent.OnRebuilt := @Rebuilt;
  AMain.OnUserEdit := @UserEdit; AMain.OnOtherFile := @OtherFile;
  OnResize := @Changed;
  FBusy := True; try FAgent.Start; finally FBusy := False; end;
  Fill;
  FTimer := TTimer.Create(Self); FTimer.Interval := 200; FTimer.OnTimer := @Timer;
end;

destructor TCadAgentBar.Destroy;
begin
  if FTimer <> nil then FTimer.Enabled := False;
  if FAgent <> nil then begin FAgent.OnChanged := nil; FAgent.Close; end;
  FreeAndNil(FAgent);
  inherited Destroy;
end;

procedure TCadAgentBar.Timer(Sender: TObject);
begin
  if FBusy or (FAgent = nil) then Exit;
  { desligado durante o passo: um passo longo nao pode emendar no outro, senao
    a janela nao desenha nem atende o botao Parar }
  FBusy := True; FTimer.Enabled := False;
  try
    try
      { esboco ou operacao aberta: a pessoa esta com a peca na mao }
      if (FAgent.State = casDrawing) and FMain.Editing then FAgent.UserEdited;
      FAgent.Tick(Application.ModalLevel > 0);
      if FLang <> CAD_LANG_CODES[CadCurrentLang] then Fill;
    except
      { erro num passo nao pode virar uma janela de erro a cada passo do relogio }
      on E: Exception do begin CadLogException('peca por IA', E); FAgent.Stop; end;
    end;
  finally FBusy := False; FTimer.Enabled := FAgent <> nil; end;
end;

procedure TCadAgentBar.Changed(Sender: TObject);
begin
  if FAgent <> nil then Fill;
end;

procedure TCadAgentBar.ModelChanged(Sender: TObject);
begin
  FMain.AgentChanged;
end;

procedure TCadAgentBar.Rebuilt(Sender: TObject);
begin
  FMain.RefreshModel;
end;

procedure TCadAgentBar.UserEdit(Sender: TObject);
begin
  if FAgent <> nil then FAgent.UserEdited;
end;

{ outra peca na janela: o trabalho desta tarefa acaba aqui, e nao toca na outra }
procedure TCadAgentBar.OtherFile(Sender: TObject);
begin
  if FAgent = nil then Exit;
  FTimer.Enabled := False; FMain.OnUserEdit := nil; FMain.OnOtherFile := nil;
  FAgent.OnChanged := nil; if not (FAgent.State in [casIdle, casDone, casHand]) then FAgent.TakeOver;
  FAgent.Close; FreeAndNil(FAgent); Visible := False;
end;

function TCadAgentBar.Picture(const AFile: string): Boolean;
begin
  Result := FMain.View3D.SavePicture(AFile);
end;

{ quem recebe a ficha, para a permissao: servico e endereco }
function TCadAgentBar.Provider(out ALocal: Boolean): string;
var C: TCadAIConfig; U: TURI;
begin
  C := FMain.AIConfig; ALocal := False; Result := CadTextAIProviderIDs[C.TextProvider];
  if C.TextProvider = ctapAntigravity then Exit;
  U := ParseURI(CadTextAINormalizeEndpoint(C.TextProvider, C.TextEndpoints[C.TextProvider]));
  ALocal := SameText(U.Host, 'localhost') or (U.Host = '127.0.0.1') or (U.Host = '[::1]') or (U.Host = '::1');
  Result := Result + ' ' + LowerCase(U.Host);
end;

function TCadAgentBar.AIReady: TCadAIReady;
var C: TCadAIConfig; Local: Boolean; Who: string;
begin
  if FForceReady then Exit(carReady);
  C := FMain.AIConfig;
  if CadTextAIRequiresKey[C.TextProvider] and (Trim(C.TextKeys[C.TextProvider]) = '') then Exit(carMissing);
  Who := Provider(Local);
  if Local or HasConsent(Who) then Result := carReady else Result := carConsent;
end;

function TCadAgentBar.AskText(const ASystem, AUser: string): ICadPlanReply;
var C: TCadAIConfig; T: TAskThread; R: TReply;
begin
  C := FMain.AIConfig; R := TReply.Create; Result := R;
  T := TAskThread.Create(True); T.FreeOnTerminate := True;
  T.FReply := R; T.FHold := R; T.FProvider := C.TextProvider; T.FModel := C.TextModels[C.TextProvider]; T.FKey := C.TextKeys[C.TextProvider];
  T.FEndpoint := C.TextEndpoints[C.TextProvider]; T.FSystem := ASystem; T.FUser := AUser;
  T.Start;
end;

{ ---------------- o que aparece ---------------- }

procedure TCadAgentBar.Say(const AText, AMore: string);
begin
  FText.Caption := AText; FMore.Caption := AMore; FMore.Hint := AMore;
end;

procedure TCadAgentBar.Button(const ACaption: string; AClick: TNotifyEvent; AMain: Boolean);
var B: TSuiteButton; W: Integer;
begin
  B := FButtons[FUsed]; Inc(FUsed);
  B.Caption := CadTr(ACaption); B.OnClick := AClick;
  if AMain then B.SetLook(sbsSolid, clSuitePrimary) else B.SetLook(sbsSoft, clSuitePrimary);
  Canvas.Font := B.Font; W := Canvas.TextWidth(B.Caption) + 34;
  B.SetBounds(FRow.Width, 7, W, 30); B.Visible := True;
  FRow.Width := FRow.Width + W + 8;
end;

procedure TCadAgentBar.Fill;
var S, Id, Doing: string; Local, Ask, Vis: Boolean; I, N, W, H: Integer; C: TCadAIConfig;
begin
  FLang := CAD_LANG_CODES[CadCurrentLang]; Id := FAgent.TaskId; Local := FAgent.LocalMode; Ask := False;
  S := FAgent.Message_ + '|' + IntToStr(Ord(FAgent.State));
  if S <> FShown then begin FHidden := False; FShown := S; end;
  DisableAlign;
  try
    FRow.Width := 4; FUsed := 0;
    for I := 0 to High(FButtons) do FButtons[I].Visible := False;
    case FAgent.State of
      casOffer:
        begin
          Say(Format(CadTr('A IA pode desenhar a peça da %s com as medidas da ficha.'), [Id]), '');
          Button('Desenhar com IA', @AcceptClick, True); Button('Ver a ficha', @SheetClick); Button('Agora não', @HideClick);
        end;
      casKeep:
        begin
          Say(CadTr('Esta peça tem trabalho feito à mão.'), CadTr('Refazer com IA começa a peça de novo. Desfazer traz a de agora de volta.'));
          Button('Refazer com IA', @AcceptClick, True); Button('Deixar como está', @TakeClick); Button('Ver a ficha', @SheetClick);
        end;
      casNoAI:
        begin
          Say(CadTr('Falta configurar a IA no MultiCAD.'), CadTr('Escolha o serviço da IA de texto e informe a chave.'));
          Button('Configurar', @ConfigureClick, True); Button('Ver a ficha', @SheetClick);
        end;
      casConsent:
        begin
          C := FMain.AIConfig;
          Say(Format(CadTr('Para desenhar, o texto da ficha vai para %s. Pode enviar?'), [CadTextAIProviderNames[C.TextProvider]]), CadTr('A resposta vale também para as próximas peças.'));
          Button('Pode enviar', @ConsentClick, True); Button('Agora não', @TakeClick); Button('Ver a ficha', @SheetClick);
        end;
      casPlanning, casChecking:
        begin
          if FAgent.State = casPlanning then S := CadTr('A IA está lendo a ficha da %s e montando a lista de operações.')
          else S := CadTr('Conferindo as operações da %s antes de desenhar.');
          Say(Format(S, [Id]), '');
          Button('Parar', @StopClick); Button('Ver a ficha', @SheetClick);
        end;
      casDrawing:
        begin
          N := FAgent.Plan.Done; Doing := '';
          if N < FAgent.Plan.Count then begin Doing := FAgent.Plan.Title(N); Inc(N); end;
          if Local then S := CadTr('Desenhando a %s, passo %d de %d.') else S := CadTr('Fazendo a %s para o MultiProject, passo %d de %d.');
          Say(Format(S, [Id, N, FAgent.Plan.Count]), Doing);
          Button('Parar', @StopClick); Button('Ver a ficha', @SheetClick);
        end;
      casWaiting:
        begin
          Ask := Local;
          if Local then S := CadTr('Falta uma medida para desenhar.') else S := CadTr('Esperando uma resposta no MultiProject.');
          Say(S, FAgent.Question.Text);
          if Local then Button('Responder', @AnswerClick, True);
          Button('Ver a ficha', @SheetClick);
        end;
      casPaused:
        begin
          Say(CadTr('Pausado, porque você mudou a peça.'), '');
          Button('Continuar daqui', @ContinueClick, True); Button('Assumir a peça', @TakeClick); Button('Ver a ficha', @SheetClick);
        end;
      casStopped:
        if FAgent.Cancelled then
        begin Say(CadTr('O MultiProject parou este trabalho.'), FAgent.Message_); Button('Fechar', @HideClick); end
        else
        begin Say(CadTr('Parado por você.'), ''); Button('Continuar', @ContinueClick, True); Button('Assumir a peça', @TakeClick); Button('Ver a ficha', @SheetClick); end;
      casFailed:
        begin
          Say(CadTr('A IA não conseguiu fazer a peça.'), FAgent.Message_);
          Button('Tentar de novo', @AcceptClick, True); Button('Configurar', @ConfigureClick); Button('Assumir a peça', @TakeClick);
        end;
      casHand:
        begin
          Say(CadTr('A peça está com você.'), CadTr('Quando terminar, ela é medida e entregue ao MultiProject.'));
          Button('Entregar ao MultiProject', @DeliverClick, True); Button('Ver a ficha', @SheetClick);
        end;
      casDone:
        begin
          if Local then S := 'A peça foi desenhada, medida e salva.' else S := 'A peça foi medida e entregue ao MultiProject.';
          Say(CadTr('Pronto.'), CadTr(S)); Button('Fechar', @HideClick);
        end;
      else Say('', '');
    end;
    H := 44; W := ClientWidth - FRow.Width - 24; if W < 80 then W := 80;
    if FMore.Caption = '' then FText.SetBounds(14, 13, W, 20)
    else
    begin
      FText.SetBounds(14, 6, W, 18);
      { a frase quebra ate tres linhas; o resto fica na dica }
      Canvas.Font := FMore.Font; N := 1 + Canvas.TextWidth(FMore.Caption) div W; if N > 3 then N := 3;
      FMore.SetBounds(14, 24, W, 17 * N); H := 30 + 17 * N; if H < 44 then H := 44;
    end;
    if Ask then
    begin
      if not FAnswer.Visible then
      begin
        FAnswer.Items.Clear; for S in FAgent.Question.Answers do FAnswer.Items.Add(S);
        if FAnswer.Items.Count > 0 then FAnswer.Text := FAnswer.Items[0] else FAnswer.Text := '';
      end;
      FAnswer.SetBounds(14, H + 2, W, 28); H := H + 38;
    end;
    FAnswer.Visible := Ask;
    { a peca assumida sem MultiProject esperando nao precisa de faixa }
    Vis := not FHidden and (FAgent.State <> casIdle) and not ((FAgent.State = casHand) and Local);
    if Height <> H then Height := H;
    if Visible <> Vis then
    begin if Vis then Top := FMain.CommandTabs.Top + FMain.CommandTabs.Height + 1; Visible := Vis; end;
  finally EnableAlign; end;
end;

function TCadAgentBar.Caption_: string;
begin
  Result := FText.Caption; if FMore.Caption <> '' then Result := Result + ' ' + FMore.Caption;
end;

function TCadAgentBar.ButtonCaption(I: Integer): string;
begin
  if I < FUsed then Result := FButtons[I].Caption else Result := '';
end;

procedure TCadAgentBar.ForceReady;
begin
  FForceReady := True; FAgent.OnReady := @AIReady;
end;

procedure TCadAgentBar.Press(I: Integer);
begin
  FButtons[I].Click;
end;

{ ---------------- os botoes ---------------- }

procedure TCadAgentBar.AcceptClick(Sender: TObject); begin FAgent.Accept; end;
procedure TCadAgentBar.ContinueClick(Sender: TObject); begin FAgent.Continue_; end;
procedure TCadAgentBar.StopClick(Sender: TObject); begin FAgent.Stop; end;
procedure TCadAgentBar.TakeClick(Sender: TObject); begin FAgent.TakeOver; end;
procedure TCadAgentBar.DeliverClick(Sender: TObject); begin FAgent.Deliver; end;
procedure TCadAgentBar.AnswerClick(Sender: TObject); begin FAgent.AnswerHere(FAnswer.Text); end;

procedure TCadAgentBar.ConsentClick(Sender: TObject);
var Local: Boolean;
begin
  SaveConsent(Provider(Local)); FAgent.Accept;
end;

procedure TCadAgentBar.ConfigureClick(Sender: TObject);
begin
  FMain.ConfigureAI;
  if AIReady <> carMissing then FAgent.Accept;
end;

procedure TCadAgentBar.HideClick(Sender: TObject);
begin
  FHidden := True; Fill;
end;

procedure TCadAgentBar.SheetClick(Sender: TObject);
var F: TForm; M: TMemo;
begin
  F := TForm.CreateNew(Self);
  try
    F.Caption := CadTr('Ficha da tarefa') + ' ' + FAgent.TaskId; F.Position := poOwnerFormCenter; F.Width := 720; F.Height := 520; F.KeyPreview := True;
    M := TMemo.Create(F); M.Parent := F; M.Align := alClient; M.ReadOnly := True; M.WordWrap := True; M.ScrollBars := ssAutoVertical;
    M.Text := AdjustLineBreaks(FAgent.Sheet.Text);
    F.ShowModal;
  finally F.Free; end;
end;

end.
