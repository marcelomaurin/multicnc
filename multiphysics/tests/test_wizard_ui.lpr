program test_wizard_ui;
{ Tela inicial, assistente Novo teste e as etapas de todos os tipos, pelos
  botoes da janela. --shots <pasta> grava capturas. }
{$mode objfpc}{$H+}{$codepage utf8}
uses {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Forms, Classes, SysUtils, Math, Graphics, Controls, StdCtrls, Spin, EditBtn, LMessages,
  multisuite_controls, multisuite_context, multiphysics_types, multiphysics_project, multiphysics_tests, multiphysics_wizard,
  multiphysics_main, multiphysics_i18n, multisuite_i18n, multiphysics_chart, multiphysics_view3d, multiphysics_check, aimotionaxis, multiphysics_axis_chart,
  multiphysics_studydoc, multiphysics_docdialog, multicad_aiask;
const
  VIEW_FACE: array[1..6] of string = ('zmax', 'zmin', 'ymin', 'ymax', 'xmin', 'xmax');
var
  View3: TPhysicsView3D; Yaw: Double; CB: TComboBox;
  F: TMultiPhysicsForm; W: TTestWizard; Shots, Dir, FN, Txt, Before: string; K: TTestKind; SD: TStudyDoc; I, N, Guard: Integer; L: TStringList;
  P: TPhysicsProject; Q: TPhysicsProject; T0: QWord; B: TBoundaryCondition;
  AxisSamples: TAIAxisSamples; Lang: TSuiteLang;

type
  TReply = class(TInterfacedObject, ICadAIReply)
    FAnswer: string;
    function Ready: Boolean; function Answer: string; function Error: string;
  end;
  { mexe na janela do documento, com uma IA de mentira }
  TDocDriver = class
    Mode, Calls: Integer; Hold: Boolean; Said, Reply: string; W: TStudyDocDialog;
    function Ask(const ASystem, AUser: string): ICadAIReply;
    procedure Opened(Sender: TObject);
    procedure Drive(Data: PtrInt);
    procedure Oops(Sender: TObject; E: Exception);
  end;
var
  Doc: TDocDriver;

function TReply.Ready: Boolean; begin Result := not Doc.Hold; end;
function TReply.Answer: string; begin Result := FAnswer; end;
function TReply.Error: string; begin if FAnswer = '' then Result := 'HTTP 503: servidor ocupado' else Result := ''; end;

function TDocDriver.Ask(const ASystem, AUser: string): ICadAIReply;
var R: TReply;
begin
  R := TReply.Create; R.FAnswer := Reply; Inc(Calls); Said := AUser; Result := R;
end;

procedure TDocDriver.Oops(Sender: TObject; E: Exception);
begin WriteLn('FAIL ', E.Message); Halt(1); end;

procedure TDocDriver.Opened(Sender: TObject);
begin W := TStudyDocDialog(Sender); Application.QueueAsyncCall(@Drive, 0); end;

procedure DocShot(X: TForm; const N: string); forward;

procedure TDocDriver.Drive(Data: PtrInt);

  function B(const N: string): TSuiteButton; begin Result := TSuiteButton(W.FindComponent(N)); end;
  function Status: string; begin Result := TLabel(W.FindComponent('DocStatus')).Caption; end;
  procedure Pump(MS: Integer);
  var T: QWord;
  begin T := GetTickCount64; repeat Application.ProcessMessages; Sleep(5); until GetTickCount64 - T > QWord(MS); end;

begin
  Calls := 0; Hold := False;
  case Mode of
    1: { sem IA }
      begin
        Check(not TCheckBox(W.FindComponent('DocUseAI')).Checked and not B('DocSetupAI').Visible, 'a IA vem desmarcada');
        DocShot(W, 'documento_sem_ia'); B('DocCreate').Click;
        Check((W.ModalResult = mrOk) and (Calls = 0), 'cria sem chamar a IA');
      end;
    2: { espera, para, erro, e enfim responde }
      begin
        TCheckBox(W.FindComponent('DocUseAI')).Checked := True;
        Check(B('DocSetupAI').Visible, 'marcar mostra Configurar IA'); DocShot(W, 'documento_com_ia');
        Hold := True; B('DocCreate').Click; Pump(400);
        Check((Pos('Esperando a resposta da IA', Status) = 1) and not B('DocCreate').Enabled, 'mostra que espera a IA');
        B('DocCancel').Click; Hold := False; Pump(300);
        Check((W.ModalResult = 0) and (Pos('Parado.', Status) = 1) and not FileExists(FN) and B('DocCreate').Enabled, 'parar nao cria documento');
        Reply := ''; W.TargetFile := FN; B('DocCreate').Click; Pump(400);
        Check((W.ModalResult = 0) and (Pos('A IA não respondeu', Status) = 1) and not FileExists(FN), 'erro da IA: avisa e deixa tentar de novo');
        Reply := '## O que o estudo mostra'#10'A peça **aguenta**. Um número inventado: 98765,4 MPa.'; W.TargetFile := FN; B('DocCreate').Click; Pump(400);
        Check((W.ModalResult = mrOk) and (Calls = 3), 'com a resposta, cria o documento');
      end;
    3: begin B('DocCancel').Click; Check(W.ModalResult = mrCancel, 'Cancelar fecha'); end;
  end;
end;

function C(const N: string): TComponent;
begin
  Result := F.FindComponent(N);
  if Result = nil then raise Exception.Create('controle ausente: ' + N);
end;

procedure Click(const N: string);
begin
  Check(TSuiteButton(C(N)).Enabled and TSuiteButton(C(N)).IsVisible, N + ' visivel e habilitado');
  TSuiteButton(C(N)).Click;
end;

procedure ClickText(const S: string);
var X: Integer;
begin
  for X := 0 to F.ComponentCount - 1 do
    if (F.Components[X] is TSuiteButton) and (TSuiteButton(F.Components[X]).Caption = S) and TSuiteButton(F.Components[X]).IsVisible then
    begin TSuiteButton(F.Components[X]).Click; Exit; end;
  raise Exception.Create('Botao ausente: ' + S);
end;

procedure ClickView;
var
  V: TControl; Pt: PtrInt;
begin
  V := TControl(C('MainView')); V.Repaint; Application.ProcessMessages;
  Pt := ((V.Height div 2) shl 16) or (V.Width div 2);
  V.Perform(LM_LBUTTONDOWN, 1, Pt); V.Perform(LM_LBUTTONUP, 0, Pt);
end;

function FaceOf(I: Integer): string;
begin
  Result := F.Project.BC(I).TargetFace; Result := Copy(Result, LastDelimiter('/', Result) + 1, 9);
end;

procedure SelectLang(Lang: TSuiteLang);
var I: Integer; H: TSuiteHeader;
begin
  for I := 0 to F.ComponentCount-1 do
    if F.Components[I] is TSuiteHeader then
    begin
      H := TSuiteHeader(F.Components[I]);
      H.LangCombo.ItemIndex := Ord(Lang);
      H.LangCombo.OnChange(H.LangCombo);
      Application.ProcessMessages;
      Check(SuiteCurrentLang=Lang, 'seletor muda o idioma da suite');
      Exit;
    end;
  raise Exception.Create('cabecalho ausente');
end;

function HasMotorLabel(const Caption: string): Boolean;
var J: Integer;
begin
  for J := 0 to F.ComponentCount - 1 do
    if (F.Components[J] is TLabel) and (TLabel(F.Components[J]).Caption = Caption)
       and TLabel(F.Components[J]).IsVisible then Exit(True);
  Result := False;
end;

function HasVisibleHint(const Hint: string): Boolean;
var J: Integer;
begin
  for J := 0 to F.ComponentCount - 1 do
    if (F.Components[J] is TFloatSpinEdit) and TFloatSpinEdit(F.Components[J]).IsVisible
       and TFloatSpinEdit(F.Components[J]).ShowHint and
       (TFloatSpinEdit(F.Components[J]).Hint = Hint) then Exit(True);
  Result := False;
end;

function HasButtonCaption(const Caption: string): Boolean;
var I: Integer;
begin
  for I := 0 to F.ComponentCount-1 do
    if (F.Components[I] is TSuiteButton) and
       (TSuiteButton(F.Components[I]).Caption=Caption) and
       TSuiteButton(F.Components[I]).IsVisible then Exit(True);
  Result := False;
end;

procedure DocShot(X: TForm; const N: string);
var Bm: TBitmap; Pn: TPortableNetworkGraphic;
begin
  if Shots = '' then Exit;
  Application.ProcessMessages; Bm := X.GetFormImage; Pn := TPortableNetworkGraphic.Create;
  try Pn.Assign(Bm); Pn.SaveToFile(Shots + '/' + N + '.png'); finally Pn.Free; Bm.Free; end;
end;

{ o documento do teste aberto: todas as partes, conclusoes e o minimo de imagens }
procedure CheckDocument;
const
  IMAGES: array[TTestKind] of Integer = (0, 5, 5, 4, 5, 5, 1, 4, 1, 4, 1, 1, 1, 1, 1);
var
  Part, S: string; J: Integer;
begin
  SD := F.BuildDocument;
  try
    S := SD.Plain;
    for Part in TStringArray.Create('Conclusões', 'Dados informados', 'Resultado', 'Limites do cálculo') do
      Check(Pos('## ' + Part + LineEnding, S) > 0, 'documento tem ' + Part);
    Check(SD.ImageCount >= IMAGES[K], Format('imagens e graficos no documento: %d', [SD.ImageCount]));
    Check(SD.FindingCount >= 5, Format('conclusoes e limites: %d', [SD.FindingCount]));
    J := Pos('## Conclusões', S);
    Check(Length(Trim(Copy(S, J + 15, Pos('## Dados informados', S) - J - 15))) > 20, 'conclusao escrita: ' + Copy(StringReplace(Trim(Copy(S, J + 15, 160)), LineEnding, ' | ', [rfReplaceAll]), 1, 120));
    Check((Pos('E-3', S) = 0) and (Pos('Nan', S) = 0) and (Pos('Inf ', S) = 0), 'sem numero de lixo');
  finally
    SD.Free;
  end;
end;

procedure Shot(const N: string);
var Bm: TBitmap; Pn: TPortableNetworkGraphic;
begin
  if Shots = '' then Exit;
  Application.ProcessMessages; F.Repaint; Application.ProcessMessages;
  Bm := F.GetFormImage; Pn := TPortableNetworkGraphic.Create;
  try Pn.Assign(Bm); Pn.SaveToFile(Shots + '/' + N + '.png'); finally Pn.Free; Bm.Free; end;
end;

{ ha entrada nas tabelas da suite }
function TrOk(const S: string): Boolean;
var Old: TSuiteLang;
begin
  Old := SuiteCurrentLang; SuiteSetLang(slRuRU, False); Result := (SuiteTr(S) <> S) or (S = 'Netlist'); SuiteSetLang(Old, False);
end;

function VisibleSteps: Integer;
begin
  Result := 0;
  while (Result < 9) and TSuiteButton(C('TestStep' + IntToStr(Result))).IsVisible do Inc(Result);
end;

procedure Open(AKind: TTestKind; Example: Boolean);
begin
  if F.TestKind = tkNone then Click('WizNew') else ClickText('Novo teste');
  TKindCard(C('WizKind_' + TEST_INFO[AKind].Code)).Click;
  TDateEdit(C('WizDate')).Date := EncodeDate(2026, 12, 20);
  TMemo(C('WizDesc')).Text := 'Ensaio de ' + TEST_INFO[AKind].Title;
  if Example then
  begin
    if TCheckBox(C('WizExample')).IsVisible then TCheckBox(C('WizExample')).Checked := True;
    if AKind = tkBoard then
    begin
      W.Files.Add(ExpandFileName(ExtractFilePath(ParamStr(0)) + '../../projects/samples/arduino/01_semaforo/semaforo.mpcb'));
      W.Files.Add(ChangeFileExt(W.Files[0], '.hex'));
      W.RefreshFiles;
    end;
  end;
end;

procedure WaitSolve;
begin
  T0 := GetTickCount64;
  while (F.Solving <> nil) and (GetTickCount64 - T0 < 90000) do begin Application.ProcessMessages; Sleep(5); end;
end;

begin
  Application.Initialize;
  if ParamStr(1) = '--shots' then Shots := ParamStr(2);
  Dir := IncludeTrailingPathDelimiter(GetTempDir) + 'mpwiz' + IntToStr(GetProcessID);
  ForceDirectories(Dir);
  F := TMultiPhysicsForm.Create(nil); P := TPhysicsProject.Create; Q := TPhysicsProject.Create; L := TStringList.Create;
  try
    Check((F.Width<=Screen.WorkAreaWidth) and (F.Height<=Screen.WorkAreaHeight),
      'tamanho inicial pertence a area util do monitor');
    F.SetBounds(20, 20, 1366, 860); F.Show; Application.ProcessMessages;
    for I := 0 to F.ComponentCount - 1 do if F.Components[I] is TTestWizard then W := TTestWizard(F.Components[I]);

    Section('Abre sem opcoes');
    N := 0;
    for I := 0 to F.ComponentCount - 1 do
      if (F.Components[I] is TSuiteButton) and TSuiteButton(F.Components[I]).IsVisible then Inc(N);
    Check((N = 2) and TSuiteButton(C('WizNew')).IsVisible and TSuiteButton(C('WizOpen')).IsVisible, 'so Novo teste e Abrir teste');
    Check(VisibleSteps = 0, 'nenhuma etapa antes de escolher o teste');
    Shot('00_inicio');
    Section('Traducao real do assistente');
    SelectLang(slEnUS);
    Check((TSuiteButton(C('WizNew')).Caption=SuiteTr('Novo teste')) and
      (TSuiteButton(C('WizNew')).Caption<>'Novo teste'), 'inicio inteiro muda para ingles');
    Check(TSuiteButton(C('WizOpen')).Caption=SuiteTr('Abrir teste'), 'abrir traduzido');
    Check(TSuiteBadge(C('ResultBadge')).Caption='No result', 'selo sem resultado em ingles');
    SelectLang(slDeDE);
    Check(TSuiteButton(C('WizNew')).Caption=SuiteTr('Novo teste'), 'inicio muda para alemao');
    SelectLang(slRuRU);
    Check(TSuiteButton(C('WizNew')).Caption=SuiteTr('Novo teste'), 'inicio muda para russo');
    SelectLang(slPtBR);
    Check((TSuiteButton(C('WizNew')).Caption='Novo teste') and
      (TSuiteButton(C('WizOpen')).Caption='Abrir teste'), 'volta ao portugues original');
    Click('WizNew');
    N := 0; for K := Succ(tkNone) to High(TTestKind) do if TKindCard(C('WizKind_' + TEST_INFO[K].Code)).IsVisible then Inc(N);
    Check(N = Ord(High(TTestKind)), Format('%d tipos de teste', [N]));
    Shot('01_tipos');

    Section('Dados do teste');
    TKindCard(C('WizKind_static')).Click;
    Click('WizStart');
    Check((F.TestKind = tkNone) and (TLabel(C('WizError')).Caption <> ''), 'sem descricao nao comeca');
    Shot('02_dados');
    Click('WizBack'); Check(W.Page = wpKinds, 'Voltar mostra os tipos');
    TKindCard(C('WizKind_board')).Click; TMemo(C('WizDesc')).Text := 'x'; Click('WizStart');
    Check((F.TestKind = tkNone) and (Pos('placa', TLabel(C('WizError')).Caption) > 0), 'teste de placa pede a placa');
    Click('WizBack'); Click('WizKindBack'); Check(W.Page = wpHome, 'volta ao inicio');

    Section('Suavizacao da velocidade real');
    SetLength(AxisSamples, 4);
    AxisSamples[0].TimeS := 0; AxisSamples[0].ActualM := 0;
    AxisSamples[1].TimeS := 0.01; AxisSamples[1].ActualM := 0.001;
    AxisSamples[2].TimeS := 0.02; AxisSamples[2].ActualM := 0.002;
    AxisSamples[3].TimeS := 0.05; AxisSamples[3].ActualM := 0.002;
    Check(Abs(AxisDisplaySpeed(AxisSamples,2)-0.1)<1e-10, 'velocidade media em SI');
    Check(Abs(AxisDisplaySpeed(AxisSamples,3))<1e-10, 'sem deslocamento na janela apos estol');
    Section('Traducao');
    for K := Succ(tkNone) to High(TTestKind) do
    begin
      Check(TrOk(TEST_INFO[K].Title), 'titulo traduzido: ' + TEST_INFO[K].Title);
      for I := 0 to High(StepsOf(K, True)) do Check(TrOk(StepTitle(K, StepsOf(K, True)[I])), 'etapa traduzida: ' + StepTitle(K, StepsOf(K, True)[I]));
    end;

    Section('Etapa incompleta segura o avanco');
    Open(tkStatic, False); Click('WizStart');
    Check((F.TestKind = tkStatic) and (VisibleSteps = Length(StepsOf(tkStatic))), 'mostra so as etapas do teste');
    Check(F.Step = tsParts, 'comeca pelas pecas');
    TEdit(C('PartIDEdit')).Text := 'Novo teste'; { texto da pessoa nao e chave de traducao }
    SelectLang(slEnUS);
    Check((TSuiteButton(C('TestBack')).Caption=SuiteTr('Voltar')) and
      (TSuiteButton(C('TestBack')).Caption<>'Voltar'), 'rodape Voltar traduzido');
    Check(HasButtonCaption(SuiteTr('Novo teste')), 'barra principal traduzida');
    Check(HasButtonCaption('Add part') and HasButtonCaption('Delete part'), 'botoes da etapa Pecas em ingles');
    Check(TLabel(C('DocumentInfo')).Caption='Test not saved yet', 'documento nao salvo em ingles');
    Check((F.Step=tsParts) and (TEdit(C('PartIDEdit')).Text='Novo teste'), 'mesma etapa e entrada intacta');
    SelectLang(slDeDE);
    Check(HasButtonCaption('Bauteil hinzufügen'), 'adicionar peca em alemao');
    SelectLang(slRuRU);
    Check(HasButtonCaption('Добавить деталь'), 'adicionar peca em russo');
    SelectLang(slPtBR);
    Check(HasButtonCaption('Adicionar peça') and HasButtonCaption('Excluir peça'), 'etapa Pecas volta ao portugues');
    Check((TSuiteButton(C('TestBack')).Caption='Voltar') and HasButtonCaption('Novo teste'), 'barra e rodape voltam ao portugues');
    Check(TEdit(C('PartIDEdit')).Text='Novo teste', 'entrada intacta apos quatro trocas');
    TEdit(C('PartIDEdit')).Text := '';
    Click('TestNext'); Check(F.Step = tsParts, 'sem peca nao avanca');
    Click('TestStep6'); Check(F.Step = tsParts, 'nem pula para Resultados');
    TEdit(C('PartIDEdit')).Text := 'A'; ClickText('Adicionar peça');
    Click('TestNext'); Check(F.Step = tsMaterial, 'com peca avanca para Materiais');
    Click('TestNext'); Click('TestNext'); Check(F.Step = tsLoads, 'sem fixacao fica em Fixacoes e cargas');
    F.Project.AddBC(NewBC('f', 'A', 'xmin', bkFixed)); Click('TestNext'); Check(F.Step = tsLoads, 'sem carga tambem');
    B := NewBC('c', 'A', 'xmax', bkForce); B.Z := -10; F.Project.AddBC(B);
    Click('TestNext'); Check(F.Step = tsMesh, 'fixada e carregada: segue');
    Before := TFloatSpinEdit(C('MeshSizeEdit')).Text;
    SelectLang(slEnUS);
    Check(HasButtonCaption('Generate mesh'), 'gerar malha em ingles');
    SelectLang(slDeDE);
    Check(HasButtonCaption('Netz erzeugen'), 'gerar malha em alemao');
    SelectLang(slRuRU);
    Check(HasButtonCaption('Построить сетку'), 'gerar malha em russo');
    SelectLang(slPtBR);
    Check(HasButtonCaption('Gerar malha') and (F.Step=tsMesh), 'malha volta ao portugues sem mudar etapa');
    Check(TFloatSpinEdit(C('MeshSizeEdit')).Text=Before, 'tamanho de elemento preservado na troca do idioma');
    TEdit(C('PartIDEdit')).Text := 'B'; Click('TestStep1'); ClickText('Adicionar peça');
    Check((VisibleSteps = Length(StepsOf(tkStatic)) + 1) and (F.Steps[2] = tsContacts), 'segunda peca faz aparecer Contatos');
    F.SaveTo(Dir + '/meio.mphys');

    for K := Succ(tkNone) to High(TTestKind) do
    begin
      Section(TEST_INFO[K].Title);
      Open(K, True); Click('WizStart');
      Check((F.TestKind = K) and (F.Step = F.Steps[1]) and (F.Steps[0] = tsData), 'abre na primeira etapa de trabalho');
      if K = tkVirtualAxis then
      begin
        Check(TEdit(C('axis_mass_kg')).Text = '2', 'exemplo do eixo carregado');
        Check(TControl(C('axis_lead_mm')).IsVisible, 'fuso visivel');
        Check(not TControl(C('axis_belt_pitch_mm')).IsVisible, 'correia escondida com fuso');
        TComboBox(C('axis_transmission')).ItemIndex := 1;
        TComboBox(C('axis_transmission')).OnChange(C('axis_transmission'));
        Check(not TControl(C('axis_lead_mm')).IsVisible, 'fuso escondido com correia');
        Check(TControl(C('axis_belt_pitch_mm')).IsVisible, 'correia visivel');
        TComboBox(C('axis_transmission')).ItemIndex := 0;
        TComboBox(C('axis_transmission')).OnChange(C('axis_transmission'));
      end;
      if K = tkCNC then Check(Pos('G1', TMemo(C('GCodeMemo')).Text) > 0, 'exemplo carregado');
      if K = tkCFD then TSpinEdit(C('CFDResolution')).Value := 32;
      Guard := 0;
      while (F.Step <> F.Steps[High(F.Steps)]) and (Guard < 12) do
      begin
        if (Shots <> '') and (K in [tkStatic, tkContact, tkThermoMech, tkCFD, tkLife, tkMotor, tkCNC, tkBoard, tkNetlist, tkFloat, tkDrag]) then
          Shot(Format('%.2d_%s_%d', [10 + Ord(K), TEST_INFO[K].Code, Guard]));
        if (K = tkVirtualAxis) and (F.Step = tsAxisMove) then
          Check(Pos('Tempo ideal do percurso:',TLabel(C('VirtualAxisTime')).Caption)>0, 'tempo ideal enquanto edita');
        Click('TestNext'); WaitSolve; Inc(Guard);
      end;
      Check(F.Step = F.Steps[High(F.Steps)], Format('Avancar chega ao fim em %d passos', [Guard]));
      if K = tkVirtualAxis then
      begin
        Check(Pos('O eixo perde passo', F.ResultText) > 0, 'eixo do exemplo perde passo');
        Check(TControl(C('VirtualAxisChart')).IsVisible, 'graficos temporais visiveis');
        Check(not TControl(C('SimulationLog')).Visible, 'resultado do eixo oculta log vazio');
        Check(not TControl(C('SimulationLogSplit')).Visible, 'sem divisor vazio no resultado');
        Check(TControl(C('VirtualAxisChart')).Height>=TControl(C('VirtualAxisChart')).Parent.ClientHeight-4,
          'graficos ocupam a altura de trabalho');
        F.SetBounds(0,0,1000,720); Application.ProcessMessages;
        Check(F.Width<=1024, 'janela pode caber em monitor de 1024 pixels');
        Shot('eixo_compacto');
        F.SetBounds(20,20,1366,860); Application.ProcessMessages;
        Check(Pos('Não atende',TLabel(C('VirtualAxisConclusion')).Caption)>0, 'conclusao destacada');
        Check(Pos('Posição final real:', F.ResultText)>0, 'posicao real na conclusao');
        Check(TControl(C('VirtualAxisTry')).IsVisible, 'alternativa de velocidade verificada');
        Shot('eixo_estol');
        Click('VirtualAxisTry'); WaitSolve;
        Check(Pos('Movimento concluido sem perda de passos', F.ResultText)>0, 'alternativa sem perda');
        Check(TEdit(C('axis_speed_mm_s')).Text='50', 'teste alternativo modifica a entrada');
        Click('TestBack');
        Check(TControl(C('SimulationLog')).Visible, 'log volta ao sair do resultado');
        Click('TestNext');
        Check(F.Solving<>nil, 'eixo roda em thread');
        Click('TestNext'); WaitSolve;
        Check(Pos('Simulação cancelada',TLabel(C('VirtualAxisConclusion')).Caption)>0, 'cancelamento nao publica resultado');
        Check(F.ResultText='', 'sem resultado parcial');
        Click('TestNext'); WaitSolve;
        Check(Pos('Movimento concluido sem perda de passos',F.ResultText)>0, 'simulacao retomada apos cancelar');
        { Mesmo sem deslocamento, um fuso vertical pode nao sustentar a carga. }
        Click('TestStep1');
        TEdit(C('axis_incline_deg')).Text := '90';
        Click('TestStep3');
        TEdit(C('axis_target_mm')).Text := '0';
        Click('TestNext'); WaitSolve;
        Check(Pos('Atenção: a carga pode cair',TLabel(C('VirtualAxisConclusion')).Caption)>0,
          'risco de queda em destaque no eixo vertical parado');
        Check(Pos('Atenção: a carga pode cair',F.ResultText)>0, 'risco de queda no resultado e relatorio');
        Check(Pos('percurso curto',F.ResultText)=0, 'sem alegar percurso curto para comando parado');
        Check(not TControl(C('VirtualAxisTry')).IsVisible, 'reduzir velocidade nao resolve sustentacao estatica');
        Shot('eixo_vertical_risco');
        Click('TestStep1');
        TEdit(C('axis_incline_deg')).Text := '0';
        Click('TestStep3');
        TEdit(C('axis_target_mm')).Text := '100';
        Click('TestNext'); WaitSolve;
        Check(Pos('Movimento concluido sem perda de passos',F.ResultText)>0, 'restaura ensaio horizontal');
      end;
      if K = tkMotor then
      begin
        Click('TestNext'); ClickText('Ligar'); T0 := GetTickCount64;
        while GetTickCount64 - T0 < 1500 do begin Application.ProcessMessages; Sleep(5); end;
        ClickText('Pausar');
      end;
      if K = tkBoard then
      begin
        Check(F.BoardStation.Start, 'o programa do exemplo roda'); F.BoardStation.Advance(0.5, 5000); F.BoardStation.Pause;
        Check(Pos('D1 (LED): aceso', F.BoardStation.ReportText) > 0, 'ao pausar, a lista de saidas e o relatorio mostram o LED aceso');
      end;
      Shot(Format('%.2d_%s_fim', [10 + Ord(K), TEST_INFO[K].Code]));
      Check(TSuiteButton(C('TestNext')).Caption = 'Documento', 'na ultima etapa o botao vira Documento');
      CheckDocument;
      FN := Dir + '/r.html'; F.SaveReport(FN); L.LoadFromFile(FN); Txt := L.Text;
      Check((Pos('Ensaio de ' + TEST_INFO[K].Title, Txt) > 0) and (Pos('20/12/2026', Txt) > 0) and (Pos('data:image/png;base64,', Txt) > 0), 'documento com data, descricao e imagem');
      I := Pos('<h2>Resultado</h2>', Txt); Check(I > 0, 'parte do resultado'); Txt := Copy(Txt, I + 18, MaxInt); Txt := Copy(Txt, 1, Pos('<h2>', Txt) - 1);
      Check(Length(Txt) > 40, 'resultado no relatorio: ' + Copy(StringReplace(Trim(Txt), LineEnding, ' | ', [rfReplaceAll]), 1, 110));
      if K = tkStatic then
      begin
        Check(Pos('<html lang="pt-BR"', L.Text) > 0, 'idioma do relatorio em portugues');
        SelectLang(slEnUS); F.SaveReport(FN); L.LoadFromFile(FN);
        Check((Pos('<html lang="en-US"', L.Text) > 0) and
          (Pos('<h2>Result</h2>', L.Text) > 0), 'relatorio em ingles');
        SelectLang(slArSA); F.SaveReport(FN); L.LoadFromFile(FN);
        Check((Pos('<html lang="ar-SA" dir="rtl">', L.Text) > 0) and
          (Pos('<h2>' + SuiteTr('Resultado') + '</h2>', L.Text) > 0), 'relatorio em arabe com RTL');
        SelectLang(slPtBR); F.SaveReport(FN);
      end;
      { salvar e abrir de novo }
      FN := Dir + '/' + TEST_INFO[K].Code + '.mphys'; F.SaveTo(FN); P.LoadFromFile(FN); Before := P.ToJSON;
      F.ApplySuiteContext(ParseSuiteContext(['--file', FN]));
      Check((F.TestKind = K) and (F.Step = tsData), 'reabre no mesmo tipo de teste');
      F.SaveTo(FN); Q.LoadFromFile(FN);
      Check(Q.ToJSON = Before, 'abrir e salvar nao muda nada');
      Check((K in [tkDrag, tkLife, tkMotor, tkStatic, tkContact, tkThermal, tkThermoMech, tkModal, tkCFD, tkFloat]) or (P.Inputs.Count > 0), 'campos das etapas salvos');
    end;

    Section('Forca em zero: avisa antes de calcular');
    Open(tkStatic, True); Click('WizStart');
    Click('TestStep3'); N := F.Project.BCCount;
    TComboBox(C('BCKind')).ItemIndex := TComboBox(C('BCKind')).Items.IndexOf(BoundaryKindName(bkForce));
    ClickText('Incluir');
    Check(F.Project.BCCount = N, 'forca 0,0,0 nao entra na lista');
    Check(Pos('A força está em zero', TLabel(C('StatusLine')).Caption) = 1, 'e diz o motivo');
    { arquivo que ja veio com a forca em zero, como o do usuario }
    B := F.Project.BC(1); B.X := 0; B.Y := 0; B.Z := 0; F.Project.SetBC(1, B);
    Click('TestNext'); Check(F.Step = tsLoads, 'nao avanca sem carga');
    Check(Pos('informe a força em N', TLabel(C('StatusLine')).Caption) > 0, 'pede a forca');
    Click('TestStep5'); Check((F.Step = tsLoads) and (F.Solving = nil), 'nem vai para a analise');

    Section('Ensaio de flexao na tela');
    Check(TControl(C('BendApply')).IsVisible, 'quadro do ensaio visivel');
    Check(not TControl(C('BendCount')).IsVisible, 'quantidade de apoios so na multiapoiada');
    TFloatSpinEdit(C('BendForce')).Value := 1000;
    Click('BendApply');
    Check(F.Project.BCCount = 3, 'biapoiada: dois apoios e a forca no lugar das condicoes antigas');
    Check((F.Project.BC(2).Kind = bkForce) and F.Project.BC(2).Ramp and SameValue(F.Project.BC(2).PX, 0.1, 1e-9), 'forca variavel no meio');
    TListBox(C('BCList')).ItemIndex := 2; TListBox(C('BCList')).OnClick(nil);
    Check(TCheckBox(C('BCRamp')).Checked and (TComboBox(C('BCRegion')).ItemIndex = 3), 'a lista mostra linha e forca variavel');
    Check(SameValue(TFloatSpinEdit(C('BCPosX')).Value, 100, 1e-6) and SameValue(TFloatSpinEdit(C('BCVecZ')).Value, -1000, 1e-6), 'posicao em mm e forca em N');
    TFloatSpinEdit(C('BCPosX')).Value := 60; ClickText('Atualizar');
    Check(SameValue(F.Project.BC(2).PX, 0.06, 1e-9) and F.Project.BC(2).Ramp, 'mudar o ponto da forca');
    Click('BendApply');
    TComboBox(C('BendKind')).ItemIndex := 1; TComboBox(C('BendKind')).OnChange(nil);
    Check(TControl(C('BendCount')).IsVisible, 'multiapoiada pergunta quantos');
    TSpinEdit(C('BendCount')).Value := 4; Click('BendApply');
    Check(F.Project.BCCount = 5, 'quatro apoios e uma forca');
    ClickText('Desfazer'); Check(F.Project.BCCount = 3, 'desfazer volta ao ensaio anterior');
    if F.Step <> tsLoads then Click('TestStep3');
    TComboBox(C('BendKind')).ItemIndex := 2; TComboBox(C('BendKind')).OnChange(nil); Click('BendApply');
    Check((F.Project.BCCount = 2) and (F.Project.BC(0).Region = 0), 'um apoio: engaste na face da ponta');
    TListBox(C('BCList')).ItemIndex := 0; TListBox(C('BCList')).OnClick(nil); ClickText('Atualizar');
    Check(Pos('xmin', F.Project.BC(0).TargetFace) > 0, 'atualizar o engaste nao troca a face por todas');
    TComboBox(C('BendKind')).ItemIndex := 0; TComboBox(C('BendKind')).OnChange(nil); Click('BendApply');
    Shot('flexao_montagem');
    { girar e marcar em cada face }
    N := F.Project.BCCount;
    Click('Place1');
    for I := 1 to 6 do
    begin
      Click('ViewDir' + IntToStr(I)); ClickView;
      Check((F.Project.BCCount = N + I) and (FaceOf(N + I - 1) = string(VIEW_FACE[I])), 'vista ' + TSuiteButton(C('ViewDir' + IntToStr(I))).Caption + ' mostra e marca ' + VIEW_FACE[I]);
    end;
    Shot('flexao_direita');
    { arrastar gira e nao marca; por baixo tambem da para chegar arrastando }
    Click('ViewDir0'); View3 := TPhysicsView3D(C('MainView')); Yaw := View3.Yaw;
    View3.Perform(LM_LBUTTONDOWN, 1, (200 shl 16) or 200); View3.Perform(LM_MOUSEMOVE, 1, (100 shl 16) or 260);
    View3.Perform(LM_LBUTTONUP, 0, (100 shl 16) or 260);
    Check((F.Project.BCCount = N + 6) and SameValue(View3.Yaw, Yaw + 30, 1e-6) and (View3.Pitch < -20), 'arrastar gira a peca, ate por baixo, sem marcar');
    ClickView; Check(F.Project.BCCount = N + 7, 'depois de girar, o clique marca');
    Shot('flexao_por_baixo');
    Click('ViewTurn1'); Check(SameValue(View3.Yaw, Yaw + 45, 1e-6), 'botao gira 15 graus');
    Click('Place1'); ClickView; Check(F.Project.BCCount = N + 7, 'marcacao desligada: clicar nao inclui');
    Click('Place3'); Click('ViewDir1'); ClickView;
    Check((F.Project.BC(N + 7).Kind = bkForce) and (F.Project.BC(N + 7).Z < 0) and F.Project.BC(N + 7).Ramp, 'forca marcada por cima empurra para baixo');
    Click('ViewDir0'); Click('Place3');
    Click('BendApply'); Check(F.Project.BCCount = 3, 'Montar ensaio substitui o que foi marcado');
    { a peca clicada marca o ponto }
    { a escolha usa o ultimo desenho da vista, como para quem clica }
    TControl(C('MainView')).Repaint; Application.ProcessMessages;
    TFloatSpinEdit(C('BCPosX')).Value := -5; TFloatSpinEdit(C('BCPosY')).Value := -5;
    I := TControl(C('MainView')).Width div 2; N := TControl(C('MainView')).Height div 2;
    TControl(C('MainView')).Perform(LM_LBUTTONDOWN, 1, (N shl 16) or I); TControl(C('MainView')).Perform(LM_LBUTTONUP, 0, (N shl 16) or I);
    Check(InRange(TFloatSpinEdit(C('BCPosX')).Value, 50, 150) and InRange(TFloatSpinEdit(C('BCPosY')).Value, -1e-6, 10.000001) and
      InRange(TFloatSpinEdit(C('BCPosZ')).Value, -1e-6, 20.000001), 'clicar na peca preenche o ponto em mm');
    Guard := 0;
    while (F.Step <> tsResults) and (Guard < 6) do begin Click('TestNext'); WaitSolve; Inc(Guard); end;
    Txt := TLabel(C('ResultSummary')).Caption;
    Check(F.Step = tsResults, 'calculado');
    Check((Pos('Ruptura estimada: ', Txt) > 0) and (Pos('Começa a deformar de vez: ', Txt) > 0), 'forcas de escoamento e de ruptura');
    Check(Pos('FORÇA VARIÁVEL (ESTIMATIVA)', Txt) = 1, 'primeiro no texto e marcadas como estimativa');
    Check((Pos('Apoio 1: reação', Txt) > 0) and (Pos('a peça cede', Txt) > 0), 'reacao dos apoios e flecha no ponto da forca');
    Check(TPhysicsChart(C('MainChart')).IsVisible and TControl(C('MainView')).IsVisible and
      (TPhysicsChart(C('MainChart')).SampleCount = 41) and (TControl(C('MainChart')).Height > 150), 'curva e peca na mesma tela');
    Shot('flexao_resultado');
    { a lista mostra todos os graficos do ensaio, e cada um tem o que desenhar }
    CB := TComboBox(C('StudyChart'));
    Check(CB.IsVisible and (CB.Items.Count = 8) and (CB.Text = 'Força x flexão'), 'lista de graficos, comecando por forca x flexao');
    for I := 0 to CB.Items.Count - 1 do
    begin
      CB.ItemIndex := I; CB.OnChange(nil); Application.ProcessMessages;
      Check((TPhysicsChart(C('MainChart')).SampleCount > 20) or (TPhysicsChart(C('MainChart')).BarCount = 2), 'gráfico: ' + CB.Text);
      if CB.Text = 'Esforço em cada apoio' then
        Check(SameValue(TPhysicsChart(C('MainChart')).BarValue(0) + TPhysicsChart(C('MainChart')).BarValue(1), TFloatSpinEdit(C('BendForce')).Value, 5), 'os apoios somam a forca');
      if CB.Text = 'Momento fletor' then Shot('flexao_momento');
    end;
    Click('StudyNext'); Check(CB.ItemIndex = 0, 'a seta passa ao grafico seguinte e da a volta');
    N := TControl(C('MainChart')).Height; Click('StudyBig'); Application.ProcessMessages;
    Check(TControl(C('MainChart')).Height > N + 100, 'ampliar aumenta o grafico'); Click('StudyBig');
    for Lang := Low(TSuiteLang) to High(TSuiteLang) do
    begin
      SelectLang(Lang);
      Check(Pos(SuiteTr('FORÇA VARIÁVEL (ESTIMATIVA)'), TLabel(C('ResultSummary')).Caption) = 1, 'resultado no idioma ' + SUITE_LANG_CODES[Lang]);
      Check((Lang = slPtBR) or (TComboBox(C('BendKind')).Text <> 'Biapoiada (dois apoios)'), 'lista de apoios no idioma ' + SUITE_LANG_CODES[Lang]);
    end;
    SelectLang(slPtBR);
    Check(TComboBox(C('BendKind')).ItemIndex = 0, 'a troca de idioma guarda a escolha');
    FN := Dir + '/r.html'; F.SaveReport(FN); L.LoadFromFile(FN);
    Check((Pos('Ruptura estimada', L.Text) > 0) and (Pos('<figcaption>Força x flexão', L.Text) > 0), 'documento com a ruptura e a curva');
    for I := 0 to CB.Items.Count - 1 do
      Check(Pos('<figcaption>' + CB.Items[I], L.Text) > 0, 'grafico no documento: ' + CB.Items[I]);
    Check(Pos('<figcaption>Momento nos apoios', L.Text) = 0, 'sem momento em apoio simples');

    Section('Peca do MultiCAD com furos: calculada com a forma do desenho');
    { salva antes: com mudancas, Novo teste pergunta se pode descartar e espera o operador }
    F.SaveTo(Dir + '/antes_da_peca.mphys');
    Open(tkStatic, False);
    W.Files.Add(ExpandFileName(ExtractFilePath(ParamStr(0)) + '../../models/multicad/placa_furos.mcad')); W.RefreshFiles;
    Click('WizStart');
    Check((F.Project.PartCount = 1) and (F.Project.Part(0).Shape <> nil), 'peca importada com a forma real');
    Check(SameValue(TFloatSpinEdit(C('MeshSizeEdit')).Value, F.Project.Settings.MeshSize * 1000, 0.006) and
      (F.Project.Settings.MeshSize > 0.001), 'tamanho sugerido aparece no campo');
    Click('TestStep3');
    CB := TComboBox(C('BCFace'));
    Check((CB.Items.Count = F.Project.Part(0).Shape.FaceNames.Count + 1) and (Pos('/cad/', CB.Items[1]) > 0), 'a lista mostra as faces do desenho');
    TComboBox(C('BendKind')).ItemIndex := 0; TComboBox(C('BendKind')).OnChange(nil);
    TFloatSpinEdit(C('BendForce')).Value := 1000; Click('BendApply');
    Check(F.Project.BCCount = 3, 'ensaio montado na peca com furos');
    Shot('cad_montagem');
    Click('TestStep4');
    Check(F.Step = tsMesh, 'etapa da malha');
    ClickText('Gerar malha'); Shot('cad_malha');
    Guard := 0;
    while (F.Step <> tsResults) and (Guard < 6) do begin Click('TestNext'); WaitSolve; Inc(Guard); end;
    Txt := TLabel(C('ResultSummary')).Caption;
    Check((F.Step = tsResults) and (Pos('Apoio 1: reação', Txt) > 0), 'calculado');
    Check(Pos('bloco maciço', Txt) = 0, 'sem aviso de bloco macico');
    Shot('cad_resultado');
    FN := Dir + '/r.html'; F.SaveReport(FN); L.LoadFromFile(FN);
    Check(Pos('Forma do desenho do MultiCAD', L.Text) > 0, 'o documento diz que usou a forma do desenho');
    Check(Pos('bloco maciço', L.Text) = 0, 'e nao fala em bloco macico');
    FN := Dir + '/furos.mphys'; F.SaveTo(FN); P.LoadFromFile(FN);
    Check((P.Part(0).Shape <> nil) and (P.Part(0).Shape.FaceNames.Count = F.Project.Part(0).Shape.FaceNames.Count), 'o arquivo guarda a forma');

    Section('Janela do documento, com IA de mentira');
    Doc := TDocDriver.Create; F.OnDocDialog := @Doc.Opened; F.DocAsk := @Doc.Ask; Application.OnException := @Doc.Oops;
    FN := Dir + '/doc.html'; F.DocTarget := FN;
    for I := 1 to 3 do
    begin
      DeleteFile(FN); Doc.Mode := I; Click('TestNext'); Txt := '';
      if FileExists(FN) then begin L.LoadFromFile(FN); Txt := L.Text; end;
      case I of
        1: Check((Pos('Conclusões', Txt) > 0) and (Pos('Análise por IA', Txt) = 0), 'documento completo sem parte de IA');
        2:
          begin
            if Shots <> '' then L.SaveToFile(Shots + '/documento_ia.html');
            Check((Pos('<h2>Análise por IA</h2>', Txt) > 0) and (Pos('<b>aguenta</b>', Txt) > 0) and (Pos('Não faz parte do cálculo', Txt) > 0), 'texto da IA em parte separada e identificada');
            Check(Pos('não estão no estudo: 98765,4', Txt) > 0, 'numero inventado pela IA e apontado');
            Check((Pos('Ruptura', Doc.Said) > 0) and (Pos('base64', Doc.Said) = 0) and (Pos(ExcludeTrailingPathDelimiter(GetTempDir), Doc.Said) = 0) and
              (Pos(':\', Doc.Said) = 0), 'para a IA vao os numeros, sem imagem nem pasta');
          end;
        3: Check(Txt = '', 'cancelar nao cria arquivo');
      end;
    end;
    DeleteFile(FN);
    F.OnDocDialog := nil; F.DocAsk := nil; F.DocTarget := '';
    Click('TestStep4'); Check(not TControl(C('MainChart')).Visible and TControl(C('SimulationLog')).Visible, 'nas outras etapas a peca volta a ocupar a tela');
    FN := Dir + '/static.mphys'; F.SaveTo(FN); P.LoadFromFile(FN);
    Check(P.BC(2).Ramp and (P.BC(2).Region = 3), 'ensaio salvo no arquivo');

    Section('Do motor para a termica');
    Open(tkMotor, True); Click('WizStart');
    for Lang := Low(TSuiteLang) to High(TSuiteLang) do
    begin
      SelectLang(Lang);
      Check(HasMotorLabel(SuiteTr('Resistência térmica (°C/W)')), 'rotulo rth: ' + SUITE_LANG_CODES[Lang]);
      Check(HasMotorLabel(SuiteTr('Capacidade térmica (J/°C)')), 'rotulo cth: ' + SUITE_LANG_CODES[Lang]);
      Check(HasVisibleHint(SuiteTr('Elevação de temperatura por watt dissipado.')), 'dica rth: ' + SUITE_LANG_CODES[Lang]);
      Check(HasVisibleHint(SuiteTr('Energia necessária para elevar a temperatura em um grau.')), 'dica cth: ' + SUITE_LANG_CODES[Lang]);
      Check((Lang = slPtBR) or (SuiteTr('Resistência térmica (°C/W)') <> 'Resistência térmica (°C/W)'), 'traducao nao e fallback: ' + SUITE_LANG_CODES[Lang]);
    end;
    SelectLang(slPtBR);
    Click('TestNext'); ClickText('Ligar'); T0 := GetTickCount64;
    while GetTickCount64 - T0 < 600 do begin Application.ProcessMessages; Sleep(5); end;
    ClickText('Perdas -> térmica');
    Check((W.Kind = tkThermal) and W.Visible and (Pos('Calor do motor', W.Description) = 1), 'abre o assistente da termica');
    F.SaveTo(Dir + '/m.mphys');
    TCheckBox(C('WizExample')).Checked := True; Click('WizStart');
    N := 0; for I := 0 to F.Project.BCCount - 1 do if (F.Project.BC(I).Kind = bkHeatPower) and (F.Project.BC(I).Value > 0) then Inc(N);
    Check((F.TestKind = tkThermal) and (N = 1), 'a peca recebe o calor do motor');

    Section('Abrir pela suite');
    L.Text := '{}'; L.SaveToFile(Dir + '/x.massembly');
    F.SaveTo(Dir + '/t.mphys');
    F.ApplySuiteContext(ParseSuiteContext(['--file', Dir + '/x.massembly']));
    Check(W.Visible and (W.Page = wpKinds) and TKindCard(C('WizKind_static')).IsVisible and not TKindCard(C('WizKind_cnc')).IsVisible, 'montagem: pergunta qual teste, so com os que servem');
    Click('WizKindBack'); Check(not W.Visible and (F.TestKind = tkThermal), 'Voltar retorna ao teste aberto');
  finally
    F.Free; P.Free; Q.Free; L.Free;
    for K := Low(TTestKind) to High(TTestKind) do DeleteFile(Dir + '/' + TEST_INFO[K].Code + '.mphys');
    for I := 0 to 5 do DeleteFile(Dir + '/' + StringReplace('r.html r.png m.mphys t.mphys x.massembly meio.mphys', ' ', #10, [rfReplaceAll]).Split([#10])[I]);
    RemoveDir(Dir);
  end;
  Finish('assistente Novo teste e etapas');
end.
