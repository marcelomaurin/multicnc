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
    FAsk: TCadAskAI;
    FText, FMore: TLabel;
    FAnswer: TComboBox;
    FRow: TPanel;
    FButtons: array[0..2] of TSuiteButton;
    FUsed: Integer;
    FLang, FShown: string;
    FHidden, FBusy, FForceReady, FDocked: Boolean;
    FSince: QWord;
    FSaid: Integer;
    procedure Hook(const AArtifact, ATaskFile: string);
    procedure Log(const AText: string; ABad: Boolean);
    procedure ScriptCame(Sender: TObject);
    procedure Saved(Sender: TObject);
    procedure AgainClick(Sender: TObject);
    procedure SaveClick(Sender: TObject);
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
    { para o painel do script, que hospeda a faixa }
    OnLog: TCadAgentLog;
    OnScript, OnState, OnHide: TNotifyEvent;
    OnWish: function: string of object;
    { AArtifact: a peca da tarefa. AAsk: outra IA no lugar da configurada (testes) }
    constructor CreateFor(AMain: TMainForm; const AArtifact, ATaskFile: string; AAsk: TCadAskAI = nil; AHost: TWinControl = nil);
    destructor Destroy; override;
    { para o teste de interface }
    procedure Press(I: Integer);
    procedure Refresh_;
    procedure ForceReady;
    function Caption_: string;
    function ButtonCaption(I: Integer): string;
    property Agent: TCadAgent read FAgent;
    property AnswerBox: TComboBox read FAnswer;
  end;

{ cria a faixa quando ha tarefa e a peca e .mcad; nil = nada a fazer }
function StartCadAgent(AMain: TMainForm; const ATaskFile: string): TCadAgentBar;

implementation

uses fpjson, jsonparser, multicad_i18n, multicad_aiask, multicad_aiconfig, multicad_log;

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

constructor TCadAgentBar.CreateFor(AMain: TMainForm; const AArtifact, ATaskFile: string; AAsk: TCadAskAI; AHost: TWinControl);
var I: Integer;
begin
  inherited Create(AMain);
  FMain := AMain; Visible := False; Align := alTop; FDocked := AHost <> nil; FAsk := AAsk;
  if FDocked then Parent := AHost else begin Parent := AMain; Top := AMain.CommandTabs.Top + AMain.CommandTabs.Height + 1; end;
  BevelOuter := bvNone; Color := clSuiteCard; Caption := ''; Height := 44;
  FRow := TPanel.Create(Self); FRow.Parent := Self; FRow.Align := alRight; FRow.BevelOuter := bvNone; FRow.Color := Color; FRow.Caption := '';
  for I := 0 to High(FButtons) do
  begin
    FButtons[I] := TSuiteButton.Create(Self); FButtons[I].Parent := FRow; FButtons[I].BackColor := Color; FButtons[I].Visible := False;
  end;
  FText := TLabel.Create(Self); FText.Parent := Self; FText.AutoSize := False; FText.Font.Style := [fsBold]; FText.Font.Color := clSuiteText; FText.ShowAccelChar := False;
  FMore := TLabel.Create(Self); FMore.Parent := Self; FMore.AutoSize := False; FMore.Font.Color := clSuiteMuted; FMore.ShowAccelChar := False; FMore.WordWrap := True; FMore.ShowHint := True;
  FAnswer := TComboBox.Create(Self); FAnswer.Parent := Self; FAnswer.Visible := False;
  Hook(AArtifact, ATaskFile);
  AMain.OnUserEdit := @UserEdit; AMain.OnOtherFile := @OtherFile; AMain.OnSaved := @Saved;
  OnResize := @Changed;
  FBusy := True; try FAgent.Start; finally FBusy := False; end;
  Fill;
  FTimer := TTimer.Create(Self); FTimer.Interval := 200; FTimer.OnTimer := @Timer;
end;

procedure TCadAgentBar.Hook(const AArtifact, ATaskFile: string);
var Id: string;
begin
  Id := ''; if ATaskFile <> '' then Id := TaskIdOf(ATaskFile);
  FAgent := TCadAgent.Create(FMain.Document, FMain.Rebuilder, AArtifact, ATaskFile, Id);
  FAgent.OnAsk := FAsk; if FAsk = nil then FAgent.OnAsk := @AskText;
  FAgent.OnReady := @AIReady;
  FAgent.OnPicture := @Picture; FAgent.OnChanged := @Changed; FAgent.OnModel := @ModelChanged; FAgent.OnRebuilt := @Rebuilt;
  FAgent.OnLog := @Log; FAgent.OnScript := @ScriptCame;
end;

procedure TCadAgentBar.Log(const AText: string; ABad: Boolean);
begin
  if Assigned(OnLog) then OnLog(AText, ABad);
end;

procedure TCadAgentBar.ScriptCame(Sender: TObject);
begin
  if Assigned(OnScript) then OnScript(Self);
end;

procedure TCadAgentBar.Saved(Sender: TObject);
begin
  if FAgent <> nil then FAgent.Saved;
end;

destructor TCadAgentBar.Destroy;
begin
  if FTimer <> nil then FTimer.Enabled := False;
  if FAgent <> nil then begin FAgent.OnChanged := nil; FAgent.Close; end;
  FreeAndNil(FAgent);
  inherited Destroy;
end;

procedure TCadAgentBar.Timer(Sender: TObject);
var N: Integer;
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
      { a IA pode demorar minutos: a janela mostra que continua esperando }
      if FAgent.State <> casPlanning then FSince := 0
      else
      begin
        if FSince = 0 then begin FSince := GetTickCount64; FSaid := 0; end;
        N := (GetTickCount64 - FSince) div 1000;
        if FDocked and (N > 0) then Say(FText.Caption, Format(CadTr('Esperando a resposta há %d s.'), [N]));
        if N >= FSaid + 20 then begin FSaid := N; Log(Format(CadTr('Esperando a resposta há %d s.'), [N]), False); end;
      end;
    except
      { erro num passo nao pode virar uma janela de erro a cada passo do relogio }
      on E: Exception do begin CadLogException('peca por IA', E); FAgent.Stop; end;
    end;
  finally FBusy := False; FTimer.Enabled := FAgent <> nil; end;
end;

procedure TCadAgentBar.Changed(Sender: TObject);
begin
  if FAgent <> nil then Fill;
  if Assigned(OnState) then OnState(Self);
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
  { sem tarefa, Salvar como nao troca de peca: o script continua com ela }
  if FDocked and FMain.SavingAs and (FAgent.TaskId = '') then Exit;
  FAgent.Leaving('a pessoa abriu outra peça no MultiCAD');
  if FDocked then
  begin
    FAgent.OnChanged := nil; FAgent.Close; FreeAndNil(FAgent); Hook('', ''); ScriptCame(nil); Changed(nil); Exit;
  end;
  FTimer.Enabled := False; FMain.OnUserEdit := nil; FMain.OnOtherFile := nil; FMain.OnSaved := nil;
  FAgent.OnChanged := nil; if not (FAgent.State in [casIdle, casDone, casHand]) then FAgent.TakeOver;
  FAgent.Close; FreeAndNil(FAgent); Visible := False;
end;

function TCadAgentBar.Picture(const AFile: string): Boolean;
begin
  Result := FMain.View3D.SavePicture(AFile);
end;

{ quem recebe a ficha, para a permissao }
function TCadAgentBar.Provider(out ALocal: Boolean): string;
var C: TCadAIConfig; P: TCadTextAIProvider; M, K, E: string;
begin
  C := FMain.AIConfig; CadAIPick(C, C.Script, P, M, K, E); Result := CadAIWho(P, E, ALocal);
end;

function TCadAgentBar.AIReady: TCadAIReady;
var C: TCadAIConfig; Local: Boolean; Who, M, K, E: string; P: TCadTextAIProvider;
begin
  if FForceReady then Exit(carReady);
  C := FMain.AIConfig;
  CadAIPick(C, C.Script, P, M, K, E);
  if CadTextAIRequiresKey[P] and (Trim(K) = '') then Exit(carMissing);
  Who := Provider(Local);
  if Local or CadAIHasConsent(Who) then Result := carReady else Result := carConsent;
end;

function TCadAgentBar.AskText(const ASystem, AUser: string): ICadPlanReply;
var C: TCadAIConfig; P: TCadTextAIProvider; M, K, E: string;
begin
  C := FMain.AIConfig; CadAIPick(C, C.Script, P, M, K, E);
  Log(CadTextAIProviderNames[P] + ', ' + M, False);
  Result := CadAskAI(P, M, K, E, ASystem, AUser);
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
var M, K, E: string; P: TCadTextAIProvider; S, Id, Doing: string; Local, Ask, Vis: Boolean; I, N, W, H: Integer; C: TCadAIConfig;
begin
  FLang := CAD_LANG_CODES[CadCurrentLang]; Id := FAgent.TaskId; Local := FAgent.LocalMode; Ask := False;
  S := FAgent.Message_ + '|' + IntToStr(Ord(FAgent.State));
  if S <> FShown then begin FHidden := False; FShown := S; end;
  DisableAlign;
  try
    FRow.Width := 4; FUsed := 0;
    for I := 0 to High(FButtons) do FButtons[I].Visible := False;
    case FAgent.State of
      casIdle:
        if FDocked then
        begin
          if Id <> '' then Say(CadTr('Para começar, clique em Gerar script e executar.'), Format(CadTr('A IA lê a ficha da %s, escreve o script em Pascal, o MultiCAD roda e confere as medidas.'), [Id]))
          else Say(CadTr('Escreva abaixo o que a peça deve ser, e clique em Gerar script e executar.'), CadTr('A IA escreve o script em Pascal, o MultiCAD roda e a peça aparece.'));
          Button('Gerar script e executar', @AcceptClick, True); Button('Configurar', @ConfigureClick); if Assigned(OnHide) then Button('Fechar', @HideClick);
        end
        else Say('', '');
      casOffer:
        if FDocked then
        begin
          Say(CadTr('Para começar, clique em Gerar script e executar.'), Format(CadTr('A IA lê a ficha da %s, escreve o script em Pascal, o MultiCAD roda e confere as medidas.'), [Id]));
          Button('Gerar script e executar', @AcceptClick, True); Button('Configurar', @ConfigureClick);
        end
        else
        begin
          Say(Format(CadTr('A IA pode desenhar a peça da %s com as medidas da ficha.'), [Id]), '');
          Button('Desenhar com IA', @AcceptClick, True); if Id <> '' then Button('Ver a ficha', @SheetClick); Button('Agora não', @HideClick);
        end;
      casKeep:
        begin
          Say(CadTr('Esta peça tem trabalho feito à mão.'), CadTr('Refazer com IA começa a peça de novo. Desfazer traz a de agora de volta.'));
          Button('Refazer com IA', @AcceptClick, True); Button('Deixar como está', @TakeClick); if Id <> '' then Button('Ver a ficha', @SheetClick);
        end;
      casNoAI:
        begin
          Say(CadTr('Falta configurar a IA no MultiCAD.'), CadTr('Escolha o serviço da IA de texto e informe a chave.'));
          Button('Configurar', @ConfigureClick, True); if Id <> '' then Button('Ver a ficha', @SheetClick);
        end;
      casConsent:
        begin
          C := FMain.AIConfig; CadAIPick(C, C.Script, P, M, K, E);
          if Id = '' then S := CadTr('Para desenhar, o que você escreveu vai para %s. Pode enviar?') else S := CadTr('Para desenhar, o texto da ficha vai para %s. Pode enviar?');
          Say(Format(S, [CadTextAIProviderNames[P]]), CadTr('A resposta vale também para as próximas peças.'));
          Button('Pode enviar', @ConsentClick, True); Button('Agora não', @TakeClick); if Id <> '' then Button('Ver a ficha', @SheetClick);
        end;
      casPlanning, casChecking:
        begin
          if FAgent.State = casPlanning then S := CadTr('A IA está escrevendo o script.')
          else S := CadTr('Rodando o script e conferindo as medidas.');
          Say(S, '');
          Button('Parar', @StopClick); if Id <> '' then Button('Ver a ficha', @SheetClick);
        end;
      casDrawing:
        begin
          N := FAgent.Plan.Done; Doing := '';
          if N < FAgent.Plan.Count then begin Doing := FAgent.Plan.Title(N); Inc(N); end;
          if Local then S := CadTr('Desenhando a %s, passo %d de %d.') else S := CadTr('Fazendo a %s para o MultiProject, passo %d de %d.');
          if Id = '' then S := Format(CadTr('Desenhando a peça, passo %d de %d.'), [N, FAgent.Plan.Count]) else S := Format(S, [Id, N, FAgent.Plan.Count]);
          Say(S, Doing);
          Button('Parar', @StopClick); if Id <> '' then Button('Ver a ficha', @SheetClick);
        end;
      casWaiting:
        begin
          Ask := Local;
          if Local then S := CadTr('Falta uma medida para desenhar.') else S := CadTr('Esperando uma resposta no MultiProject.');
          Say(S, FAgent.Question.Text);
          if Local then Button('Responder', @AnswerClick, True);
          if Id <> '' then Button('Ver a ficha', @SheetClick);
        end;
      casPaused:
        begin
          Say(CadTr('Pausado, porque você mudou a peça.'), '');
          Button('Continuar daqui', @ContinueClick, True); Button('Assumir a peça', @TakeClick); if Id <> '' then Button('Ver a ficha', @SheetClick);
        end;
      casStopped:
        if FAgent.Cancelled then
        begin Say(CadTr('O MultiProject parou este trabalho.'), FAgent.Message_); Button('Fechar', @HideClick); end
        else
        begin Say(CadTr('Parado por você.'), ''); Button('Continuar', @ContinueClick, True); Button('Assumir a peça', @TakeClick); if Id <> '' then Button('Ver a ficha', @SheetClick); end;
      casFailed:
        begin
          if FAgent.ByHand then
          begin Say(CadTr('O script parou com erro. A peça não foi mudada.'), FAgent.Message_); Button('Gerar de novo com IA', @AgainClick, True); end
          else
          begin Say(CadTr('A IA não conseguiu fazer a peça.'), FAgent.Message_); Button('Tentar de novo', @AcceptClick, True); end;
          Button('Configurar', @ConfigureClick); Button('Assumir a peça', @TakeClick);
        end;
      casHand:
        if Local then
        begin
          Say(CadTr('A peça está com você.'), ''); Button('Gerar de novo com IA', @AgainClick);
          if Assigned(OnHide) then Button('Fechar', @HideClick);
        end
        else
        begin
          Say(CadTr('A peça está com você.'), CadTr('Quando terminar, ela é medida e entregue ao MultiProject.'));
          Button('Entregar ao MultiProject', @DeliverClick, True); if Id <> '' then Button('Ver a ficha', @SheetClick);
        end;
      casDone:
        begin
          if Local then S := 'A peça foi desenhada, medida e salva.' else S := 'A peça foi medida e entregue ao MultiProject.';
          if FAgent.TaskId = '' then S := 'A peça foi desenhada. Confira e salve.';
          Say(CadTr('Pronto.'), CadTr(S));
          if FDocked then
          begin
            if FAgent.TaskId = '' then Button('Salvar a peça', @SaveClick, True);
            Button('Gerar de novo com IA', @AgainClick);
            if Assigned(OnHide) then Button('Fechar', @HideClick);
          end
          else Button('Fechar', @HideClick);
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
    Vis := FDocked or not FHidden and (FAgent.State <> casIdle) and not ((FAgent.State = casHand) and Local);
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

procedure TCadAgentBar.Refresh_;
begin
  if FAgent <> nil then Fill;
end;

{ ---------------- os botoes ---------------- }

procedure TCadAgentBar.AcceptClick(Sender: TObject);
var S: string;
begin
  { o pedido e o que esta escrito no painel; com tarefa, o que a pessoa mudou nele }
  if Assigned(OnWish) and (FAgent.TaskId <> '') then FAgent.Extra(OnWish())
  else if FDocked and FAgent.LocalMode and (FAgent.State in [casIdle, casFailed]) and Assigned(OnWish) then
  begin S := OnWish(); if S = '' then Exit; FAgent.Describe(S); end;
  FAgent.Accept;
end;

procedure TCadAgentBar.AgainClick(Sender: TObject);
var S: string;
begin
  if Assigned(OnWish) then
  begin
    S := OnWish();
    if FAgent.TaskId <> '' then FAgent.Extra(S) else begin if S = '' then Exit; FAgent.Describe(S); end;
  end;
  FAgent.Again_;
end;

procedure TCadAgentBar.SaveClick(Sender: TObject);
begin
  FMain.SaveClick(Sender);
end;

procedure TCadAgentBar.ContinueClick(Sender: TObject); begin FAgent.Continue_; end;
procedure TCadAgentBar.StopClick(Sender: TObject); begin FAgent.Stop; end;
procedure TCadAgentBar.TakeClick(Sender: TObject); begin FAgent.TakeOver; end;
procedure TCadAgentBar.DeliverClick(Sender: TObject); begin FAgent.Deliver; end;
procedure TCadAgentBar.AnswerClick(Sender: TObject); begin FAgent.AnswerHere(FAnswer.Text); end;

procedure TCadAgentBar.ConsentClick(Sender: TObject);
var Local: Boolean;
begin
  CadAISaveConsent(Provider(Local)); FAgent.Accept;
end;

procedure TCadAgentBar.ConfigureClick(Sender: TObject);
begin
  FMain.ConfigureAI;
  { configurar nao e mandar comecar }
  if (AIReady <> carMissing) and (FAgent.State in [casNoAI, casFailed]) then FAgent.Accept;
end;

procedure TCadAgentBar.HideClick(Sender: TObject);
begin
  if FDocked then begin if Assigned(OnHide) then OnHide(Self); Exit; end;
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
