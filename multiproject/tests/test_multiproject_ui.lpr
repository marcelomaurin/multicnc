program test_multiproject_ui;

{ Fase 4 (item 4.8): tela do MultiProject sob Xvfb.
  Abre o exemplo do motor, confere as tres vistas (Gantt, Rede, Quadro),
  a pagina da tarefa, edicao na tabela (aceita e recusada), inserir/recuar/
  desfazer, vinculo pela rede, movimento recusado no quadro, filtros e
  agrupamento, salvar/abrir, layout em 1024 x 768 e que fechar a janela
  encerra o aplicativo (Application.CreateForm).
  Opcional: --shot <prefixo> salva capturas (precisa de "import" do ImageMagick).
  Linux: xvfb-run -a ./test_multiproject_ui }

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Classes, SysUtils, Forms, Menus, Controls, Graphics, ExtCtrls, Process, FileUtil, Clipbrd,
  aireviewcycle, aiprojectduration, aitasktype, aicostmodel, aiganttview, ainetworkview, aiboardview, aistepbar, aichattranscript, aisurvey, aidecisionlog, aireferencelog, LCLType,
  multiproject_types, multiproject_document, multiproject_conflicts, aiconflictlog, multiproject_views, multiproject_main, multiproject_ask, multiproject_dpi, multiproject_newdlg, multiproject_finddlg, multiproject_decisiondlg, multiproject_review, multiproject_feasibility, multiproject_analyst, multiproject_chat, aichatview, aifeasibilitylog, aidocversions, aisha256, multiproject_projectdoc, multiproject_approval, multiproject_docpanel, multiproject_sheet, multiproject_sheetpanel, multiproject_revpanel, multiproject_repactdlg, multiproject_servo_sample, aitasksheet, multiproject_phase, multisuite_controls, multiproject_docstore, multiproject_refs, multiproject_taskctx, multiproject_json, fpjson,
  multiproject_agentcards, multiproject_agents, multiproject_agent_sample, multiproject_fake_agent, multisuite_agentmsg;

type
  { responde a pergunta Manual ou Assistido enquanto ela esta aberta }
  TModeAnswer = class
    Which: Integer;     // 0 manual, 1 assistido, 2 cancelar
    Seen: Boolean;
    procedure Tick(Sender: TObject);
  end;

  TFailFast = class
    procedure OnException(Sender: TObject; E: Exception);
  end;

var
  Passed, Failed: Integer;
  F: TMultiProjectForm;
  ShotPrefix: string;
  Real: Boolean;                   // --agente-real
  Only: Boolean;                   // --agentes: so a parte da MA11

procedure TFailFast.OnException(Sender: TObject; E: Exception);
begin
  { sem dialogo modal no teste: excecao na tela e falha imediata }
  Writeln('EXCECAO NA TELA: ', E.ClassName, ': ', E.Message);
  DumpExceptionBackTrace(Output); Flush(Output);
  Halt(2);
end;

procedure Check(Cond: Boolean; const What: string);
begin
  if Cond then Inc(Passed)
  else
  begin
    Inc(Failed);
    Writeln('FALHOU: ', What);
  end;
end;

{ MA07: a producao tambem espera a documentacao confirmada }
procedure Document;
var Why: string;
begin
  Why := PJWriteDoc(F.Doc);
  if Why = '' then PJConfirmDoc(F.Doc, 'Marcelo', Why);
  if (Why = '') and (F.Doc.ApprovalLock <> '') then PJWaiveApproval(F.Doc, Why);
  if Why <> '' then Writeln('documentacao: ', Why);
  F.RefreshAll;
end;

procedure Pump;
var I: Integer;
begin
  for I := 1 to 5 do
  begin
    Application.ProcessMessages;
    Sleep(10);
  end;
end;

procedure Shot(const AName: string);
var Output: string;
begin
  if ShotPrefix = '' then Exit;
  Pump;
  F.Repaint;
  Pump;
  RunCommand('import', ['-window', 'root', ShotPrefix + AName + '.png'], Output);
end;

function GanttRowOf(const AId: string): Integer;
begin
  Result := F.Gantt.IndexOfId(AId);
end;

procedure TestExample;
begin
  F.LoadExample;
  Pump;
  Check(F.Gantt.RowCount = 17, Format('Gantt com as 17 tarefas: %d', [F.Gantt.RowCount]));
  Check(F.Network.NodeCount = 15, Format('Rede com as 15 folhas: %d', [F.Network.NodeCount]));
  Check(F.Board.CardCount = 15, Format('Quadro com 15 cartoes: %d', [F.Board.CardCount]));
  Check(F.Gantt.Row(GanttRowOf('T-0005')).Critical, 'driver critico no Gantt');
  Check(not F.Gantt.Row(GanttRowOf('T-0002')).Critical, 'carcaca nao critica');
  Check(F.Gantt.Row(GanttRowOf('T-0001')).Kind = agbSummary, 'resumo Projeto');
  Check(F.Gantt.Row(GanttRowOf('M-0017')).Kind = agbMilestone, 'marco final');
  Check(F.Gantt.Row(GanttRowOf('T-0006')).Cells[GC_PRED] = 'T-0002;T-0003;T-0004;T-0005', 'coluna de predecessoras');
  Check(Pos('03/11/2026 10:00', F.InfoLabel.Caption) > 0, 'rodape com o termino previsto: ' + F.InfoLabel.Caption);
  Check(F.ChainList.Items.Count = 1, 'lista de cadeias');
  Shot('01_gantt');
end;

procedure TestSelectionAndTaskPage;
begin
  F.SelectTask('T-0002');
  Pump;
  Check(F.Gantt.Row(F.Gantt.Selected).Id = 'T-0002', 'selecao no Gantt');
  Check(F.Network.Node(F.Network.Selected).Id = 'T-0002', 'selecao sincronizada na rede');
  Check(F.Board.Card(F.Board.Selected).Id = 'T-0002', 'selecao sincronizada no quadro');
  Check(Pos('em paralelo com', F.InfoLabel.Caption) > 0, 'rodape mostra cadeia x paralelo');
  Check(F.OpenToolButton.Caption = 'Abrir no MultiCAD', 'botao com o nome da ferramenta: ' + F.OpenToolButton.Caption);
  F.ShowStep(PAGE_TASK);
  Pump;
  Check(F.TName.Text = 'Carcaça do estator', 'pagina da tarefa: nome');
  Check(F.TShort.Text = 'Carcaça que fixa os ímãs', 'pagina da tarefa: descricao curta');
  Check(F.TTechGrid.Cells[0, 1] = 'material', 'pagina da tarefa: especificacao tecnica');
  Check(F.TFuncGrid.Cells[0, 1] = 'Suporta 60 C sem deformar', 'pagina da tarefa: criterio de aceite');
  Check(F.TDuration.Text = '1d', 'pagina da tarefa: duracao');
  Shot('02_tarefa');
  { aplicar pela pagina: muda o nome e a duracao num passo de desfazer }
  F.TName.Text := 'Carcaca do estator v2';
  F.TDuration.Text := '2d';
  F.TConstraint.ItemIndex := 2;   // SNET sem data
  F.TConstraintDate.Text := '';
  F.TaskApplyForTest;
  Check(Pos('precisa de data', F.StatusText) > 0, 'restricao sem data recusada: ' + F.StatusText);
  F.TConstraint.ItemIndex := 0;
  F.TaskApplyForTest;
  Check((F.Doc.FindTask('T-0002').Name = 'Carcaca do estator v2') and (F.Doc.FindTask('T-0002').Duration.Minutes = 960),
    'aplicar a pagina da tarefa');
  Check(F.Doc.UndoDescription = 'Editar tarefa', 'aplicar e um passo de desfazer');
  F.Doc.Undo;
  F.RefreshAll;
  F.ShowStep(1);
end;

procedure TestGanttEditing;
var R: Integer;
begin
  R := GanttRowOf('T-0005');
  F.Gantt.EditCell(R, GC_DUR);
  Check(F.Gantt.Editing, 'editor da duracao aberto');
  F.Gantt.Editor.Text := '3 d';
  F.Gantt.FinishEdit(True);
  Pump;
  Check(F.Doc.FindTask('T-0005').Duration.Minutes = 3 * 480, 'duracao editada na tabela');
  Check(Pos('04/11/2026', F.InfoLabel.Caption) > 0, 'cronograma recalculado depois da edicao: ' + F.InfoLabel.Caption);
  R := GanttRowOf('T-0005');
  Check(F.Gantt.Row(R).Cells[GC_DUR] = '3d', 'celula normalizada');
  F.Gantt.EditCell(R, GC_DUR);
  F.Gantt.Editor.Text := '3x';
  F.Gantt.FinishEdit(True);
  Pump;
  Check((F.Doc.FindTask('T-0005').Duration.Minutes = 3 * 480) and (Pos('T-0005', F.StatusText) > 0),
    'duracao invalida recusada com a mensagem: ' + F.StatusText);
  R := GanttRowOf('T-0002');
  F.Gantt.EditCell(R, GC_PRED);
  F.Gantt.Editor.Text := 'T-0016';
  F.Gantt.FinishEdit(True);
  Pump;
  Check(Pos('ciclo', F.StatusText) > 0, 'predecessora que fecha ciclo recusada: ' + F.StatusText);
  F.Doc.Undo;
  F.RefreshAll;
  Check(F.Doc.FindTask('T-0005').Duration.Minutes = 960, 'desfazer a duracao');
end;

procedure TestCommands;
var N: Integer; Id: string;
begin
  N := F.Doc.Count;
  F.SelectTask('T-0004');
  F.KindCombo.ItemIndex := F.KindCombo.Items.IndexOf(KindCaption(tkElectronics));
  F.InsertClickForTest;
  Check(F.Doc.Count = N + 1, 'inserir tarefa');
  Id := F.SelectedTask.Id;
  Check((F.Doc.IndexOfId(Id) = F.Doc.IndexOfId('T-0004') + 1) and (F.SelectedTask.Kind = tkElectronics),
    'nova tarefa abaixo da selecionada, do tipo escolhido');
  Check(F.Doc.FindTask(Id).Level = 2, 'nova tarefa no nivel da selecionada');
  F.IndentClickForTest;
  Check(F.Doc.FindTask(Id).Level = 3, 'recuar pela tela');
  F.UndoClickForTest;
  F.UndoClickForTest;
  Check(F.Doc.Count = N, 'desfazer a insercao');
end;

procedure TestNetworkAndBoard;
var A, B, C: Integer; Accept: Boolean; Reason: string;
begin
  F.ShowView(VIEW_NETWORK);
  Pump;
  Shot('03_rede');
  A := F.Network.IndexOfId('T-0002');
  B := F.Network.IndexOfId('T-0010');
  F.Network.OnCreateLink(F.Network, A, B, False);
  Pump;
  Check(F.Doc.IndexOfLink('T-0002', 'T-0010') >= 0, 'vinculo criado arrastando na rede');
  A := F.Network.IndexOfId('T-0016');
  B := F.Network.IndexOfId('T-0002');
  F.Network.OnCreateLink(F.Network, A, B, False);
  Pump;
  Check(Pos('ciclo', F.StatusText) > 0, 'ciclo recusado na rede: ' + F.StatusText);
  F.Doc.Undo;
  F.RefreshAll;
  F.ShowView(VIEW_BOARD);
  Pump;
  Shot('04_quadro');
  C := F.Board.IndexOfId('T-0006');
  Check(not F.Board.TryMoveCard(C, 4, Reason) and (Pos('espera', Reason) > 0), 'quadro recusa concluir com predecessora aberta: ' + Reason);
  C := F.Board.IndexOfId('T-0003');
  Accept := F.Board.TryMoveCard(C, 2, Reason);
  Pump;
  Check(Accept and (F.Doc.FindTask('T-0003').State = tsInProgress), 'quadro move para em andamento');
  F.Doc.Undo;
  F.RefreshAll;
  F.ShowView(VIEW_GANTT);
end;

procedure TestFilters;
var I, Crit: Integer;
begin
  F.FilterCombo.ItemIndex := 1;
  F.FilterCombo.OnChange(F.FilterCombo);
  Pump;
  Crit := 0;
  for I := 0 to F.Gantt.RowCount - 1 do
    if F.Gantt.Row(I).Critical then Inc(Crit);
  Check((Crit = 9) and (F.Gantt.RowCount = 11), Format('filtro criticas: %d linhas, %d criticas', [F.Gantt.RowCount, Crit]));
  F.FilterCombo.ItemIndex := 0;
  F.GroupCombo.ItemIndex := 1;
  F.FilterCombo.OnChange(F.FilterCombo);
  Pump;
  Check(F.Gantt.Row(0).Id = '', 'agrupar por tipo cria linha de grupo');
  Check(F.Gantt.RowCount > 15, 'grupos + tarefas');
  F.GroupCombo.ItemIndex := 0;
  F.FilterCombo.OnChange(F.FilterCombo);
  Pump;
  Check(F.Gantt.RowCount = 17, 'volta ao EAP');
end;

procedure TestResources;
var R, B, Row: Integer; Reason: string; I: Integer; Found: Boolean;
begin
  F.LoadExample;
  Pump;
  Check(Pos('Superalocação:', F.InfoLabel.Caption) > 0, 'rodape mostra a superalocacao: ' + F.InfoLabel.Caption);
  R := GanttRowOf('T-0003');
  Check(Pos('Ana', F.Gantt.Row(R).Cells[GC_RES]) = 1, 'coluna Recursos: ' + F.Gantt.Row(R).Cells[GC_RES]);
  Check(Pos('(!)', F.Gantt.Row(R).Cells[GC_RES]) > 0, 'coluna Recursos marca o conflito');
  Check(Pos('(!)', F.Gantt.Row(GanttRowOf('T-0005')).Cells[GC_RES]) = 0, 'sem marca sem conflito');
  { etapa 4 abre a vista Equipe }
  F.ShowStep(3);
  Pump;
  Check((F.CurrentView = VIEW_TEAM) and F.Team.Visible, 'etapa Recursos abre a vista Equipe');
  Check(F.Team.RowCount = 8, Format('Equipe: 7 recursos + sem recurso (%d)', [F.Team.RowCount]));
  Check(F.Team.Row(0).Overallocated and (F.Team.Row(0).Title = 'Ana'), 'Ana em vermelho');
  Check(not F.Team.Row(F.Team.IndexOfRow('R-002')).Overallocated, 'Bruno sem conflito');
  Check(F.Team.OverloadBandCount >= 3, Format('faixas de conflito (%d)', [F.Team.OverloadBandCount]));
  Check(F.Team.LanesOf(0) = 3, Format('tres tarefas da Ana empilhadas (%d)', [F.Team.LanesOf(0)]));
  Found := False;
  for I := 0 to F.Team.BarCount - 1 do
    if (F.Team.Bar(I).Id = 'T-0003') and F.Team.Bar(I).Overloaded then Found := True;
  Check(Found, 'barra em conflito marcada');
  Check(F.ResList.Items.Count = 8, 'planilha com 8 recursos');
  F.ResList.ItemIndex := 0;
  F.ResList.OnClick(F.ResList);
  Check(F.RName.Text = 'Ana', 'recurso selecionado na pagina');
  Check(Pos('Superalocado', F.ResInfo.Caption) > 0, 'pagina mostra o conflito: ' + F.ResInfo.Caption);
  Shot('06_equipe');
  { reatribuir arrastando: aceito para outra pessoa, recusado para maquina errada }
  B := -1;
  for I := 0 to F.Team.BarCount - 1 do
    if F.Team.Bar(I).Id = 'T-0004' then B := I;
  Row := F.Team.IndexOfRow('R-003');
  Check(F.Team.TryReassign(B, Row, Reason), 'reatribuir T-0004 para Carla: ' + Reason);
  Pump;
  Check(F.Doc.ResourcesText('T-0004') = 'Carla', 'documento reatribuido: ' + F.Doc.ResourcesText('T-0004'));
  Check(SameText(F.Doc.UndoDescription, 'Reatribuir recurso'), 'reatribuir e um passo');
  B := -1;
  for I := 0 to F.Team.BarCount - 1 do
    if F.Team.Bar(I).Id = 'T-0010' then B := I;
  Check(not F.Team.TryReassign(B, F.Team.IndexOfRow('R-005'), Reason) and (Pos('Impressora 3D', Reason) > 0),
    'maquina incompativel recusada: ' + Reason);
  Check(StringReplace(F.Doc.ResourcesText('T-0010'), ',', '.', [rfReplaceAll]) = 'Ender-3; PETG[0.12 kg]', 'recusa nao altera');
  F.Doc.Undo;
  F.RefreshAll;
  { pagina da tarefa: recursos e conflito }
  F.SelectTask('T-0012');
  F.ShowStep(PAGE_TASK);
  Pump;
  Check(F.TResEdit.Text = 'Laser 10 W; Carla', 'recursos na pagina da tarefa: ' + F.TResEdit.Text);
  Check(Pos('Conflito', F.TResInfo.Caption) > 0, 'pagina da tarefa avisa o conflito: ' + F.TResInfo.Caption);
  Found := False;
  for I := 0 to F.TResCombo.Items.Count - 1 do
    if Pos('Ender-3', F.TResCombo.Items[I]) = 1 then Found := True;
  Check(not Found and (F.TResCombo.Items.Count > 0), 'combo so com recursos compativeis (sem impressora no corte)');
  F.TResEdit.Text := 'Laser 10 W; Zeca';
  F.TaskResApplyForTest;
  Check((Pos('Zeca', F.StatusText) > 0) and (F.Doc.ResourcesText('T-0012') = 'Laser 10 W; Carla'),
    'nome desconhecido recusado: ' + F.StatusText);
  F.TResEdit.Text := 'Laser 10 W; Ana[50%]';
  F.TaskResApplyForTest;
  Check(F.Doc.ResourcesText('T-0012') = 'Laser 10 W; Ana[50%]', 'recursos aplicados pela pagina');
  F.Doc.Undo;
  F.RefreshAll;
  { editar a coluna Recursos no Gantt }
  F.ShowStep(1);
  R := GanttRowOf('T-0003');
  F.Gantt.EditCell(R, GC_RES);
  F.Gantt.Editor.Text := F.Gantt.Row(R).Cells[GC_RES] + '; Bruno[25%]';
  F.Gantt.FinishEdit(True);
  Pump;
  Check(F.Doc.ResourcesText('T-0003') = 'Ana; Bruno[25%]', 'coluna Recursos editada (marca ignorada): ' +
    F.Doc.ResourcesText('T-0003'));
  F.Doc.Undo;
  F.RefreshAll;
  { nivelar e limpar }
  F.ShowStep(4);
  F.LevelForTest(False);
  Pump;
  Check(F.Sched.OverloadCount = 0, 'nivelar resolve os conflitos');
  Check(Pos('sem superalocação', F.StatusText) > 0, 'status do nivelamento: ' + F.StatusText);
  Check(Pos('Superalocação', F.InfoLabel.Caption) = 0, 'rodape sem superalocacao');
  F.ShowView(VIEW_TEAM);
  Pump;
  Check(F.Team.OverloadBandCount = 0, 'Equipe sem faixas de conflito');
  Shot('07_nivelado');
  F.ClearLevelForTest;
  Pump;
  Check(F.Sched.OverloadCount > 0, 'limpar o nivelamento traz os conflitos de volta');
  { editar recurso pela planilha }
  F.ShowStep(3);
  for I := 0 to F.ResList.Items.Count - 1 do
    if Pos('Ana  -', F.ResList.Items[I]) > 0 then F.ResList.ItemIndex := I;
  F.ResList.OnClick(F.ResList);
  F.RUnits.Text := '300';
  F.ResApplyForTest;
  Check(Abs(F.Doc.FindResource('Ana').MaxUnits - 3) < 1E-6, 'unidades maximas editadas');
  Check(not F.Sched.ResourceOverallocated('Ana'), 'Ana com 300% sem conflito');
  F.RUnits.Text := 'muito';
  F.ResApplyForTest;
  Check(Pos('Unidades', F.StatusText) > 0, 'unidades invalidas recusadas');
  Shot('08_recursos');
  F.Doc.Undo;
  F.RefreshAll;
  F.ShowStep(1);
end;

procedure TestCostsAndWork;
var R, I: Integer; T: TPJTask;
begin
  F.LoadExample;
  Pump;
  F.ShowStep(1);
  F.ShowView(VIEW_GANTT);
  Pump;
  { colunas Trabalho e Custo }
  R := GanttRowOf('T-0002');
  Check(F.Gantt.Row(R).Cells[GC_WORK] = '8h', 'coluna Trabalho: ' + F.Gantt.Row(R).Cells[GC_WORK]);
  Check(F.Gantt.Row(R).Cells[GC_COST] = 'R$ 720,00', 'coluna Custo: ' + F.Gantt.Row(R).Cells[GC_COST]);
  Check(F.Gantt.Row(GanttRowOf('T-0010')).Cells[GC_COST] = 'R$ 61,40', 'custo da impressao: ' +
    F.Gantt.Row(GanttRowOf('T-0010')).Cells[GC_COST]);
  Check(Pos('Custo R$', F.InfoLabel.Caption) > 0, 'rodape com o custo: ' + F.InfoLabel.Caption);
  { trabalho editado na tabela: trabalho fixo muda a duracao }
  F.Gantt.EditCell(R, GC_WORK);
  F.Gantt.Editor.Text := '16h';
  F.Gantt.FinishEdit(True);
  Pump;
  Check(F.Doc.FindTask('T-0002').Duration.Minutes = 960, 'trabalho 16h: carcaca passa a 2 dias');
  Check(F.Gantt.Row(GanttRowOf('T-0002')).Cells[GC_COST] = 'R$ 1.440,00', 'custo acompanha o trabalho');
  F.Doc.Undo;
  F.RefreshAll;
  Pump;
  { custo nao se edita na tabela }
  R := GanttRowOf('T-0002');
  F.Gantt.EditCell(R, GC_COST);
  Check((F.Gantt.Editor = nil) or not F.Gantt.Editor.Visible or (F.Doc.FindTask('T-0002').FixedCost = 0),
    'custo e calculado');
  F.Gantt.FinishEdit(False);
  { pagina da tarefa: tipo, trabalho, custo fixo }
  F.SelectTask('T-0014');
  F.ShowStep(PAGE_TASK);
  Pump;
  Check(Pos('Total R$', F.TCostLabel.Caption) = 1, 'resumo de custo na pagina: ' + F.TCostLabel.Caption);
  Check(F.TTaskType.ItemIndex = 0, 'tipo automatico');
  Check(F.EstimateButton.Enabled, 'placa pode ser estimada pelo G-code');
  Check(not F.BOMButton.Visible, 'lista de materiais so na compra');
  F.TFixedCost.Text := '180,50';
  F.TAccrual.ItemIndex := Ord(acaEnd);
  F.TaskApplyForTest;
  T := F.Doc.FindTask('T-0014');
  Check((Abs(T.FixedCost - 180.5) < 0.001) and (T.FixedCostAccrual = acaEnd), 'custo fixo aplicado: ' + F.StatusText);
  F.TFixedCost.Text := 'caro';
  F.TaskApplyForTest;
  Check(Pos('Custo fixo', F.StatusText) > 0, 'custo fixo invalido recusado');
  F.Doc.Undo;
  F.SelectTask('T-0002');
  F.ShowStep(PAGE_TASK);
  Pump;
  Check(F.TWork.Text = '8h', 'trabalho na pagina: ' + F.TWork.Text);
  F.TTaskType.ItemIndex := Ord(attFixedDuration) + 1;
  F.TWork.Text := '4h';
  F.TaskApplyForTest;
  T := F.Doc.FindTask('T-0002');
  Check(not T.TaskTypeAuto and (T.TaskType = attFixedDuration), 'tipo duracao fixa aplicado');
  Check((T.Duration.Minutes = 480) and (Pos('Ana[50%]', F.Doc.ResourcesText('T-0002')) = 1),
    'duracao fixa: Ana cai para 50%: ' + F.Doc.ResourcesText('T-0002'));
  F.Doc.Undo;
  F.RefreshAll;
  { taxa do recurso }
  F.ShowStep(3);
  for I := 0 to F.ResList.Items.Count - 1 do
    if Pos('Ana  -', F.ResList.Items[I]) > 0 then F.ResList.ItemIndex := I;
  F.ResList.OnClick(F.ResList);
  Check(F.RRate.Text = '90,00', 'taxa da Ana: ' + F.RRate.Text);
  Check(not F.RUnitCost.Enabled, 'pessoa sem custo unitario');
  F.RRate.Text := 'R$ 100';
  F.ResApplyForTest;
  Check(Abs(F.Doc.FindResource('Ana').Rate - 100) < 0.001, 'taxa editada');
  Check(F.Gantt.Row(GanttRowOf('T-0002')).Cells[GC_COST] = 'R$ 800,00', 'custo com a taxa nova');
  F.RRate.Text := 'cem';
  F.ResApplyForTest;
  Check(Pos('Taxa por hora', F.StatusText) > 0, 'taxa invalida recusada');
  F.Doc.Undo;
  F.RefreshAll;
  Shot('09_custos');
end;

procedure TestFile;
var FN: string;
begin
  FN := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'multiproject_ui_test.mproj';
  F.SaveFile(FN);
  Check(FileExists(FN) and not F.Doc.Modified, 'salvar');
  F.NewProject;
  Check(F.Doc.Count = 0, 'novo projeto vazio');
  F.OpenFile(FN);
  Check((F.Doc.Count = 17) and (F.Doc.LinkCount = 17), 'abrir o arquivo salvo');
  DeleteFile(FN);
end;

procedure TestDocumentStore;
var P, Q: TPJProject; A, B: TPJTask; ID: TGUID; Root, Anchor, Source, First, Second: string;
    L: TStringList; O: TJSONObject; Pending: Integer;
begin
  if CreateGUID(ID) <> 0 then raise Exception.Create('GUID de teste');
  Root := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'mp-doc-' + GUIDToString(ID);
  ForceDirectories(Root);
  P := TPJProject.Create; Q := TPJProject.Create; L := TStringList.Create;
  try
    P.Name := 'Projeto teste'; Anchor := Root + PathDelim + 'projeto.mproj';
    Source := Root + PathDelim + 'manual.txt';
    L.Text := 'manual'; L.SaveToFile(Source);
    A := P.AddTask('',tkPart,'Carcaca','Carcaca');
    B := P.AddTask('',tkElectronics,'Placa','Placa');
    First := PJStoreTaskDocument(P,A,Anchor,Source);
    Check(FileExists(First) and FileExists(Source), 'componente armazena copia, preservando original');
    Check(ExtractFileName(ExtractFileDir(First)) = A.Id, 'subgrupo e ID da tarefa');
    Check(PJStoreTaskDocument(P,A,Anchor,Source) = First, 'documento repetido nao duplica');
    L.Text := 'nova revisao'; L.SaveToFile(Source);
    Second := PJStoreTaskDocument(P,A,Anchor,Source);
    Check((Second <> First) and FileExists(First), 'arquivo de mesmo nome nao sobrescreve');
    PJAddTaskDocument(P,B,Anchor,Source);
    Check(PJOrganizeTaskDocuments(P,B,Anchor,Pending)=1, 'migra referencia antiga para subgrupo');
    Check(Pending=0, 'sem documentos indisponiveis');
    ProjectFromJSONText(Q,ProjectToJSONText(P));
    O := PJTaskContext(Q,Q.FindTask(B.Id),Anchor,Root+PathDelim+'placa.mpcb');
    try Check(O.Arrays['references'].Objects[0].Get('available',False),'referencia organizada persiste');
    finally O.Free; end;
    Check(Q.Raw.Get('document_group','') = P.Raw.Get('document_group',''), 'grupo persiste');
  finally L.Free; Q.Free; P.Free; DeleteDirectory(Root,False); end;
end;

procedure TModeAnswer.Tick(Sender: TObject);
var D: TPJNewProjectDialog; I: Integer; B: TSuiteButton;
begin
  for I := 0 to Screen.FormCount - 1 do
    if Screen.Forms[I] is TPJNewProjectDialog then
    begin
      TTimer(Sender).Enabled := False;
      D := TPJNewProjectDialog(Screen.Forms[I]);
      if D.ModalResult <> mrNone then Exit;
      Seen := True;
      if (ShotPrefix <> '') and (Which = 0) then Shot('06_novo');
      case Which of
        0: B := D.ManualButton;
        1: B := D.AssistedButton;
      else B := D.CancelButton;
      end;
      B.Click;
      Exit;
    end;
end;

procedure AnswerNew(AWhich: Integer);
var A: TModeAnswer; T: TTimer;
begin
  A := TModeAnswer.Create; T := TTimer.Create(nil);
  try
    A.Which := AWhich;
    T.Interval := 150; T.OnTimer := @A.Tick; T.Enabled := True;
    F.NewClickForTest;
    Check(A.Seen, Format('Novo pergunta o modo (resposta %d)', [AWhich]));
  finally T.Free; A.Free; end;
  Pump;
  Check(F.Chat.Visible = (AWhich = 1), 'so o assistido abre a conversa');
end;

type
  { escolhe na janela de busca }
  TFindAnswer = class
    Text: string;
    Found: Integer;
    procedure Tick(Sender: TObject);
  end;

procedure TFindAnswer.Tick(Sender: TObject);
var I: Integer; D: TPJFindDialog;
begin
  for I := 0 to Screen.FormCount - 1 do
    if Screen.Forms[I] is TPJFindDialog then
    begin
      TTimer(Sender).Enabled := False;
      D := TPJFindDialog(Screen.Forms[I]);
      D.Input.Text := Text; Found := D.List.Items.Count;
      if Text <> 'nao existe' then Shot('08_buscar');
      if Found > 0 then D.GoButton.Click else D.CancelButton.Click;
      Exit;
    end;
end;

{ caminho no menu, pelos textos em portugues e sem o & }
function MenuAt(const APath: array of string; AFrom: TMenuItem = nil): TMenuItem;
var K, I: Integer; Next: TMenuItem;
begin
  Result := AFrom; if Result = nil then Result := F.Menu.Items;
  for K := 0 to High(APath) do
  begin
    Next := nil;
    for I := 0 to Result.Count - 1 do
      if StringReplace(Result[I].Caption, '&', '', [rfReplaceAll]) = APath[K] then Next := Result[I];
    Result := Next;
    if Result = nil then Exit;
  end;
end;

procedure TestMenu;
var I: Integer; S, FN: string; A: TFindAnswer; T: TTimer;

  procedure Find(const AText: string; AFound: Integer; const AId, What: string);
  begin
    A.Text := AText; A.Found := -1; T.Enabled := True;
    MenuAt(['Tarefas', 'Buscar...']).Click; Pump;
    Check(A.Found = AFound, Format('busca "%s": %d', [AText, A.Found]));
    Check((F.SelectedTask <> nil) and (F.SelectedTask.Id = AId), What);
  end;

  procedure Need(const APath: array of string);
  begin
    Check((MenuAt(APath) <> nil) and Assigned(MenuAt(APath).OnClick), 'menu: ' + APath[High(APath)]);
  end;

begin
  F.LoadExample; F.Doc.Modified := False;
  S := '';
  for I := 0 to F.Menu.Items.Count - 1 do S := S + StringReplace(F.Menu.Items[I].Caption, '&', '', []) + ' ';
  Check(S = 'Projetos Tarefas Sobre Sair ', 'a barra de menus: ' + S);
  S := '';
  for I := 0 to 3 do S := S + MenuAt(['Projetos'])[I].Caption + ' ';
  Check(S = 'Novo Abrir... Salvar Salvar como... ', 'Projetos: ' + S);
  Check((MenuAt(['Tarefas'])[0].Caption = 'Buscar...') and (MenuAt(['Tarefas'])[1].Caption = 'Nova'), 'Tarefas: Buscar e Nova');
  Check((MenuAt(['Projetos', 'Novo']).Count = 2) and (F.NewMenu.Items.Count = 2) and (F.NewMenu.Items[0].Caption = 'Assistido por IA') and (F.NewMenu.Items[1].Caption = 'Tradicional'), 'Novo tem as duas opcoes, no menu e no botao');
  { o que ja existia continua alcancavel }
  Need(['Projetos', 'Novo a partir de modelo...']); Need(['Projetos', 'Salvar cópia em arquivo...']);
  Need(['Projetos', 'Nuvem (opcional)', 'Abrir na nuvem...']); Need(['Projetos', 'Nuvem (opcional)', 'Salvar na nuvem...']);
  Need(['Projetos', 'Nuvem (opcional)', 'Definir pasta de artefatos...']); Need(['Projetos', 'Nuvem (opcional)', 'Excluir da nuvem...']);
  Need(['Projetos', 'Configurar IA...']); Need(['Tarefas', 'Gerar tarefas com IA...']); Need(['Tarefas', 'O que faço agora?']);
  Need(['Sobre']); Need(['Sair']);
  MenuAt(['Tarefas', 'Exibir', 'Quadro']).Click; Check(F.CurrentView = VIEW_BOARD, 'Exibir > Quadro');
  Check(Pos(PJ_APP_VERSION, F.AboutText) > 0, 'Sobre mostra a versao');
  { buscar }
  A := TFindAnswer.Create; T := TTimer.Create(nil);
  try
    T.Interval := 150; T.OnTimer := @A.Tick;
    F.ShowView(VIEW_GANTT); F.FilterCombo.ItemIndex := 3; F.FilterCombo.OnChange(nil);
    Check(F.Gantt.IndexOfId('T-0009') < 0, 'o filtro esconde a tarefa');
    Find('t-0009', 1, 'T-0009', 'acha pelo codigo');
    Check((F.Gantt.IndexOfId('T-0009') >= 0) and (F.CurrentStep = PAGE_TASK) and (F.TName.Text = F.SelectedTask.Name), 'e mostra, mesmo escondida pelo filtro');
    Find('nao existe', 0, 'T-0009', 'sem achado, fica onde estava');
    Check(PJTaskMatches(F.Doc[1], AnsiUpperCase(F.Doc[1].Name)) and PJTaskMatches(F.Doc[1], '') and not PJTaskMatches(F.Doc[1], F.Doc[1].Name + ' zzz'), 'maiuscula nao importa e todas as palavras valem');
  finally T.Free; A.Free; end;
  { nova }
  I := F.Doc.Count; MenuAt(['Tarefas', 'Nova']).Click; Pump;
  Check((F.Doc.Count = I + 1) and (F.SelectedTask <> nil) and (F.CurrentStep = PAGE_TASK), 'Nova insere e abre a tarefa');
  { novo pelas duas opcoes, e salvar no arquivo aberto }
  F.Doc.Modified := False; F.NewMenu.Items[0].Click; Pump;
  Check((F.Doc.Mode = pmAssisted) and F.Chat.Visible, 'Assistido por IA abre a conversa');
  F.Doc.Modified := False; MenuAt(['Projetos', 'Novo', 'Tradicional']).Click; Pump;
  Check((F.Doc.Mode = pmManual) and not F.Chat.Visible, 'Tradicional abre sem a conversa');
  FN := GetTempFileName('', 'pjs') + '.mproj'; F.SaveFile(FN); F.Doc.Name := 'Outro nome'; F.Doc.Modified := True;
  MenuAt(['Projetos', 'Salvar']).Click; F.OpenFile(FN); Check(F.Doc.Name = 'Outro nome', 'Salvar grava no arquivo aberto'); DeleteFile(FN);
end;

procedure TestNewProjectMode;
var FN: string;
begin
  F.LoadExample; F.Doc.Modified := False;
  AnswerNew(2);
  Check(F.Doc.Count = 17, 'cancelar mantem o projeto aberto');
  AnswerNew(1);
  Check((F.Doc.Count = 0) and (F.Doc.Mode = pmAssisted), 'Assistido cria projeto assistido');
  Check(Pos('checagem de viabilidade', F.StatusText) > 0, 'assistido avisa o que falta');
  FN := GetTempFileName('', 'pjm') + '.mproj';
  F.SaveFile(FN);
  AnswerNew(0);
  Check((F.Doc.Count = 0) and (F.Doc.Mode = pmManual), 'Tradicional cria projeto sem o assistente');
  F.OpenFile(FN);
  Check(F.Doc.Mode = pmAssisted, 'modo volta ao abrir o arquivo');
  DeleteFile(FN);
end;

type
  { preenche a tela de duvida: primeiro grava vazio, depois completo }
  TDecisionAnswer = class
    What: Integer;       // 0 duvida, 1 resposta
    Refused: Boolean;
    Step: Integer;
    procedure Tick(Sender: TObject);
  end;

procedure TDecisionAnswer.Tick(Sender: TObject);
var D: TPJDecisionDialog; I: Integer;
begin
  for I := 0 to Screen.FormCount - 1 do
    if Screen.Forms[I] is TPJDecisionDialog then
    begin
      D := TPJDecisionDialog(Screen.Forms[I]);
      Inc(Step);
      if Step = 1 then
      begin
        D.SaveButton.Click;
        Refused := (D.ModalResult = mrNone) and (D.ErrorLabel.Caption <> '');
        Exit;
      end;
      if Step > 2 then Exit;
      TTimer(Sender).Enabled := False;
      case What of
        0: begin D.MainText.Text := 'Qual a temperatura máxima da carcaça?'; D.Origin.Text := 'Marcelo'; end;
        1: begin D.MainText.Text := '60 °C'; D.Evidence.Text := 'Ficha do PETG'; D.ApprovedBy.Text := 'Marcelo'; end;
      end;
      if ShotPrefix <> '' then Shot('1' + IntToStr(What) + '_tela');
      D.SaveButton.Click;
      Exit;
    end;
end;

procedure AnswerDecision(AWhat: Integer);
var A: TDecisionAnswer; T: TTimer;
begin
  if (F.Doc.Mode = pmAssisted) and (AWhat <= 1) then
  begin
    { no assistido, duvida e resposta sao da conversa }
    if AWhat = 0 then F.DecisionAddClick(nil) else F.DecisionResolveClick(nil);
    Pump;
    F.Chat.Send;
    Check(F.Chat.Editing <> '', 'campo vazio nao grava');
    if AWhat = 0 then F.Chat.Input.Text := 'Qual a temperatura máxima da carcaça?' else F.Chat.Input.Text := '60 °C';
    F.Chat.Send; Pump;
    if AWhat = 1 then F.Chat.View.PressButton(F.Chat.View.IndexOfId('duvida'), 0);
    F.ShowStep(5); F.ChatTab := False; F.ShowView(F.CurrentView); Pump;
    Exit;
  end;
  A := TDecisionAnswer.Create; T := TTimer.Create(nil);
  try
    A.What := AWhat;
    T.Interval := 150; T.OnTimer := @A.Tick; T.Enabled := True;
    case AWhat of
      0: F.DecisionAddClick(nil);
      1: F.DecisionResolveClick(nil);
    end;
    Check(A.Refused, 'campo vazio avisa sem fechar a tela');
  finally T.Free; A.Free; end;
  Pump;
end;

procedure FillSurvey;
var I: Integer; Why: string;
begin
  for I := 0 to F.Doc.Survey.Count - 1 do F.Doc.Survey.SetItem(F.Doc.Survey[I].Id, assAnswered, 'x', '', 'x', -1, Now, Why);
  Check(F.Doc.Survey.Confirm(Now, Why), 'entendimento pronto: ' + Why);
end;

procedure TestFeasibilityUI;
var Why: string; Draft: TPJFeasibilityDraft;
begin
  F.LoadExample; F.Doc.Mode := pmAssisted; FillSurvey; F.ShowStep(0); Pump;
  Check(F.FeasibilityButton.Enabled and (Pos('falta', F.FeasibilityLabel.Caption) > 0), 'etapa 1 pede a checagem');
  F.FeasibilityClick(nil); Pump;
  Check((F.Chat.Parent <> F.RightPanel) and (F.Chat.View.IndexOfId('avaliar') >= 0), 'o botao da etapa 1 leva ao cartao');
  { a IA nao sabe: as perguntas viram duvidas com o clique, num passo de desfazer }
  Check(PJParseFeasibility('{"format":"MultiProject.AIFeasibility","schema_version":1,"verdict":"undetermined",' +
    '"reasons":"Falta a tensão de alimentação.","questions":["Qual a tensão?","Qual a rotação?"]}', Draft, Why), 'contrato: ' + Why);
  F.Chat.ShowDraft(Draft); Pump;
  Check(F.Doc.Decisions.Count = 0, 'nada entra sozinho');
  F.Chat.View.PressButton(F.Chat.View.IndexOfId('duvidas'), 0); Pump;
  Check(F.Doc.Decisions.OpenCount = 2, 'perguntas da IA viram duvidas');
  F.Doc.Undo; Check(F.Doc.Decisions.Count = 0, 'num passo de desfazer');
  F.Doc.Redo; F.RefreshAll;
  F.Doc.ResolveDecision('D-0001', '24 V', '', 'Marcelo', Why); F.Doc.ResolveDecision('D-0002', '3000 rpm', '', 'Marcelo', Why);
  Draft := Default(TPJFeasibilityDraft); Draft.Opinion.Verdict := afvViable; Draft.Opinion.Reasons := 'Motor DC comum, peças disponíveis.';
  F.Chat.ShowDraft(Draft); Pump;
  Check(F.Doc.Feasibility.Count = 0, 'rascunho da IA nao aceita pelo usuario');
  F.Chat.View.PressButton(F.Chat.View.IndexOfId('parecer'), 0); Pump;
  Check((F.Doc.FeasibilityLock = '') and (F.Doc.Feasibility[0].AssessedBy = 'IA') and (F.Doc.Feasibility[0].AcceptedBy <> ''), 'viavel aceito, com quem avaliou e quem aceitou');
  F.ShowStep(0); F.ChatTab := False; F.ShowView(F.CurrentView); Pump;
  Check(Pos('V-0001', F.FeasibilityLabel.Caption) > 0, 'etapa 1 mostra o parecer');
  F.PagesScrollForTest(0); Shot('23_etapa1');
  F.OScope.Text := 'Outro escopo'; F.ObjectiveApplyForTest; Pump;
  Check(Pos('mudou', F.StatusText) > 0, 'mudar o escopo avisa: ' + F.StatusText);
end;

type
  { respostas prontas do analista }
  TAnalystAnswer = class
    Fail: Boolean;
    function Send(const AText: string; out AReply: TPJAnalystReply; out AReason: string): Boolean;
  end;

function TAnalystAnswer.Send(const AText: string; out AReply: TPJAnalystReply; out AReason: string): Boolean;
begin
  if Fail then begin AReply := Default(TPJAnalystReply); AReason := 'IA fora do ar'; Exit(False); end;
  Result := PJParseAnalyst('{"format":"MultiProject.AIAnalyst","schema_version":1,"message":"Entendi: uma bomba de água. Proponho o objetivo abaixo. ' +
    'Ela vai trabalhar com água limpa?","objective":{"short":"Bomba de água de 24 V","long":"Bomba pequena para irrigação.",' +
    '"scope":"Uma unidade","success":["10 L/min a 1 m de altura"]},"doubts":["A água é limpa ou suja?"]}', AReply, AReason);
end;

procedure TestAnalystUI;
var A: TAnalystAnswer; Key: Word; I, Y: Integer; Draft: string;

  function ItemText(const AId: string): string;
  var K: Integer;
  begin
    K := F.Chat.View.IndexOfId(AId);
    if K < 0 then Result := '' else Result := F.Chat.View.Item(K).Title + ' ' + F.Chat.View.Item(K).Text;
  end;

  procedure PressCard(const AId: string; AButton: Integer);
  begin
    F.Chat.View.PressButton(F.Chat.View.IndexOfId(AId), AButton);
    Pump;
  end;

begin
  F.NewProject(pmAssisted); F.ShowStep(0);
  A := TAnalystAnswer.Create;
  try
    F.Chat.OnReply := @A.Send; F.Chat.Rebuild;
    F.AnalystButton.Click; Pump;
    Check(F.Chat.Visible and (F.Chat.Parent <> F.RightPanel) and not F.Gantt.Visible, 'conversa no centro');
    Check(F.StepBar.Visible and F.ChatButton.Visible and (F.StepBar.Step(0).State = assCurrent), 'barra de fases em Entender');
    Check(Pos('Conte o que', ItemText('ola')) > 0, 'saudacao');
    Check((F.Chat.QuickCaption(0) = 'Um suporte para…') and (F.Chat.QuickCaption(2) <> '') and (F.Chat.QuickCaption(3) = ''), 'tres exemplos');
    F.Chat.QuickPress(0); Pump;
    Check((F.Chat.Input.Text = 'Um suporte para ') and (F.Doc.Conversation.Count = 0), 'exemplo preenche sem enviar');
    F.Chat.Input.Text := '';
    F.Chat.SendButton.Click;
    Check(F.Doc.Conversation.Count = 0, 'mensagem vazia nao vai');
    Check(F.Chat.View.IndexOfId('objetivo') < 0, 'sem proposta, sem cartao');
    A.Fail := True;
    F.Chat.Input.Text := 'Quero uma bomba de água';
    F.Chat.SendButton.Click; Pump;
    Check((F.Chat.View.IndexOfId('falha') >= 0) and (F.Chat.Input.Text = 'Quero uma bomba de água') and (F.Doc.Conversation.Count = 0),
      'falha da IA mantem o texto digitado');
    A.Fail := False;
    Key := VK_RETURN; F.Chat.Input.OnKeyDown(F.Chat.Input, Key, []); Pump;
    Check((Key = 0) and (Trim(F.Chat.Input.Text) = '') and (F.Doc.Conversation.Count = 2) and (Pos('Entendi', ItemText('f1')) > 0), 'Enter envia e a resposta aparece');
    Check(F.Chat.View.IndexOfId('falha') < 0, 'a falha antiga some');
    Check(F.Chat.QuickCaption(0) = 'Não sei', 'com pergunta, ha a saida Nao sei');
    Check(F.Doc.ObjectiveShort = '', 'proposta nao entra sozinha');
    Shot('30_analista');
    PressCard('objetivo', 0);
    Check((F.Doc.ObjectiveShort = 'Bomba de água de 24 V') and (F.OShort.Text = F.Doc.ObjectiveShort) and
      F.Chat.View.Item(F.Chat.View.IndexOfId('objetivo')).Closed, 'usar no objetivo');
    Check(F.Doc.Decisions.Count = 0, 'duvida tambem espera o clique');
    PressCard('duvidas', 0);
    Check(F.Doc.Decisions.OpenCount = 1, 'registrar as duvidas');
    { ao lado: a mesma conversa }
    for I := 1 to 12 do F.Doc.Conversation.Add(TAIChatRole(I mod 2), 'Fala ' + IntToStr(I) + ' com texto para encher a conversa e obrigar a rolagem do painel.', Now);
    F.Chat.Rebuild; F.Chat.View.ScrollToItem(3); Pump;
    Draft := 'rascunho' + LineEnding + 'segunda linha';
    F.Chat.Input.Text := Draft;
    F.ShowStep(1); F.ChatTab := True; F.ShowView(F.CurrentView); Pump;
    Check((F.Chat.Parent = F.RightPanel) and F.Chat.Visible and not F.Pages.Visible and F.Gantt.Visible, 'Gantt no centro e conversa ao lado, juntos');
    F.Chat.View.ScrollToItem(4); Y := F.Chat.View.ScrollY;
    for I := 1 to 5 do begin F.ShowStep(I); Pump; end;
    Check((TrimRight(F.Chat.Input.Text) = Draft) and (Abs(F.Chat.View.ScrollY - Y) <= 1), Format('cinco etapas mantem rascunho e rolagem: %d e %d', [Y, F.Chat.View.ScrollY]));
    F.RefreshAll;
    Check((TrimRight(F.Chat.Input.Text) = Draft) and (Abs(F.Chat.View.ScrollY - Y) <= 1), 'atualizar o projeto nao mexe na leitura');
    Shot('31_conversa_ao_lado');
    F.TabProps.Click; Pump;
    Check(F.Pages.Visible and not F.Chat.Visible and F.ChatDot.Visible, 'aba Propriedades, com o ponto laranja na Conversa');
    F.TabChat.Click; Pump;
    Check(F.Chat.Visible and not F.ChatDot.Visible, 'aba Conversa');
    F.TabWide.Click; Pump;
    Check((F.Chat.Parent <> F.RightPanel) and (TrimRight(F.Chat.Input.Text) = Draft), 'volta ao centro com o rascunho');
  finally F.Chat.OnReply := nil; A.Free; end;
  F.NewProject; F.ShowStep(0); Pump;
  Check(not F.AnalystButton.Enabled and not F.Chat.Visible and not F.StepBar.Visible and not F.ChatButton.Visible and not F.TabStrip.Visible,
    'manual nao tem analista nem barra de fases');
  Check(F.AIProjectButton.IsVisible and (F.AIProjectButton.Top < F.Nav[0].Top), 'manual: a entrada do projeto com IA esta a vista, antes das etapas');
  Shot('24_manual_com_convite');
  F.AIProjectButton.Click; Pump;
  Check((F.Doc.Mode = pmAssisted) and F.Chat.Visible and (F.Chat.Parent <> F.RightPanel) and (F.ActiveControl = F.Chat.Input) and
    F.ChatButton.IsVisible and not F.AIProjectButton.IsVisible, 'um clique abre a conversa, com o cursor no campo');
  F.NewProject; F.ShowStep(0); Pump;
end;

type
  { IA de mentira que segue o contrato v2 }
  TSurveyAnswer = class
    Json: string;
    function Send(const AText: string; out AReply: TPJAnalystReply; out AReason: string): Boolean;
  end;

function TSurveyAnswer.Send(const AText: string; out AReply: TPJAnalystReply; out AReason: string): Boolean;
begin
  Result := PJParseAnalyst('{"format":"MultiProject.AIAnalyst","schema_version":2,' + Json + '}', AReply, AReason, PJAnalystContext(F.Doc, AText));
end;

{ levantamento na conversa: anotar, corrigir, trocar, estimar e confirmar }
procedure TestSurveyUI;
var A: TSurveyAnswer; I: Integer; U, S: string; Key: Word;

  procedure Say(const AText, AJson: string);
  begin
    A.Json := AJson; F.Chat.Input.Text := AText; F.Chat.SendButton.Click; Pump;
    Check(F.Chat.View.IndexOfId('falha') < 0, 'resposta aceita: ' + F.Chat.State.Text);
  end;

  function ItemText(const AId: string): string;
  var K: Integer;
  begin
    K := F.Chat.View.IndexOfId(AId);
    if K < 0 then Result := '' else Result := F.Chat.View.Item(K).Title + ' ' + F.Chat.View.Item(K).Text;
  end;

  procedure Press(const AId: string; AButton: Integer);
  begin F.Chat.View.PressButton(F.Chat.View.IndexOfId(AId), AButton); Pump; end;

  function Value(const AId: string): string;
  begin Result := F.Doc.Survey[F.Doc.Survey.IndexOf(AId)].Value; end;

begin
  F.NewProject(pmAssisted); F.ShowChat;
  A := TSurveyAnswer.Create;
  try
    F.Chat.OnReply := @A.Send; F.Chat.Rebuild;
    Say('Quero um braço para pegar tampinhas, com 200 mm de alcance',
      '"message":"Certo. Quem vai usar?","survey_updates":[{"item":"purpose","state":"answered","value":"Pegar tampinhas","quote":"pegar tampinhas"},' +
      '{"item":"sizes","state":"answered","value":"200 mm","quote":"200 mm de alcance"}],"requirements":[{"text":"Alcança 200 mm","item":"sizes"}],"asking":["users"],"quick_replies":["Só eu"]');
    Check(Pos('200 mm', ItemText('an-sizes')) > 0, 'a linha anotada aparece: ' + ItemText('an-sizes'));
    Check((F.Chat.QuickCaption(0) = 'Só eu') and (F.Chat.QuickCaption(1) = 'Não sei'), 'respostas prontas e a saida');
    Check(F.Known.Visible and not F.Pages.Visible and (F.Known.CountText = '2 de 23') and not F.Known.SeeButton.Enabled, 'painel do que ja sabemos: ' + F.Known.CountText);
    Check(Pos('Faltam 21', F.Known.HelpText) = 1, 'diz quantos faltam: ' + F.Known.HelpText);
    Check((F.Known.List.RowCount = 28) and (F.Known.List.RowText(2) = 'Para que serve' + LineEnding + 'Pegar tampinhas') and
      (F.Known.List.RowText(3) = 'Quem usa' + LineEnding + 'Perguntando agora') and F.Known.List.Lit('purpose'), 'linhas, a pergunta da vez e o recem-anotado aceso');
    Shot('40_anotado');
    { pelo teclado: assunto respondido abre a resposta, com a origem }
    Key := VK_F6; F.Chat.Input.SetFocus; F.OnKeyDown(F, Key, []);
    Check(F.ActiveControl = F.Known.List, 'F6 chega na lista');
    F.Known.List.OnItem(F.Known.List, 'sizes'); Pump;
    Check(Pos('200 mm', ItemText('assunto')) > 0, 'clicar num assunto abre a resposta: ' + ItemText('assunto'));
    Shot('44_assunto');
    Press('assunto', 1);
    Check(F.Chat.View.ScrollY <= 200, 'de onde veio rola ate a fala');
    F.Known.List.OnItem(F.Known.List, 'users');
    Check(Pos('Sem resposta', ItemText('assunto')) > 0, 'assunto aberto');
    Press('assunto', 1);
    Check(F.Chat.Editing = 'users', 'escrever a propria resposta, sem IA');
    F.Chat.CancelEdit;
    { corrigir ali mesmo, sem perder o rascunho }
    F.Chat.Input.Text := 'rascunho';
    F.Chat.View.OnLink(F.Chat.View, F.Chat.View.IndexOfId('an-sizes'));
    Check((TrimRight(F.Chat.Input.Text) = '200 mm') and (F.Chat.SendButton.Caption = 'Anotar'), 'corrigir abre o valor');
    Shot('41_corrigir');
    F.Chat.Input.Text := '250 mm'; F.Chat.SendButton.Click; Pump;
    Check((Value('sizes') = '250 mm') and (Pos('250 mm', ItemText('an-sizes')) > 0) and (TrimRight(F.Chat.Input.Text) = 'rascunho'), 'corrigido na linha, no item e com o rascunho de volta');
    Check(F.Doc.Survey.Requirements[1].Text = 'Alcança 250 mm', 'requisito corrigido');
    F.Doc.Undo; F.RefreshAll; F.Chat.Rebuild; Pump;
    Check((Value('sizes') = '200 mm') and (Pos('200 mm', ItemText('an-sizes')) > 0), 'um desfazer volta tudo');
    { a pessoa muda de ideia: vale, sem perguntar se e para usar }
    Say('Melhor 260 mm', '"message":"Anotei.","survey_updates":[{"item":"sizes","state":"answered","value":"260 mm","quote":"260 mm"}]');
    Check((Value('sizes') = '260 mm') and (F.Chat.View.IndexOfId('espera-sizes') < 0), 'o que ela acabou de dizer vale');
    F.Doc.Undo; F.RefreshAll; F.Chat.Rebuild; Pump;
    { o analista troca por conta dele: espera o sim }
    Say('Hum', '"message":"Anotei?","survey_updates":[{"item":"sizes","state":"answered","value":"300 mm","quote":"200 mm"}]');
    Check((Value('sizes') = '200 mm') and (Pos('Isso muda', ItemText('espera-sizes')) = 1), 'troca pergunta antes');
    Shot('42_troca');
    Press('espera-sizes', 0);
    Check((Value('sizes') = '300 mm') and (F.Chat.View.IndexOfId('espera-sizes') < 0), 'usar o novo');
    { nao sei: tres saidas; valor sugerido so com o aceite }
    Say('Não sei', '"message":"Quer ajuda com o peso?","asking":["load"]');
    Check((F.Chat.QuickCaption(0) = 'Me ajude a medir') and (F.Chat.QuickCaption(2) = 'Volto nisso depois'), 'tres saidas para quem nao sabe');
    Say('Sugira um valor', '"message":"Sugiro 3 g.","survey_updates":[{"item":"load","state":"estimated","value":"3 g","basis":"tampinha comum"}],"asking":["place"]');
    Check((F.Doc.Survey[F.Doc.Survey.IndexOf('load')].State = assEstimated) and (Pos('Escolhi:', ItemText('an-load')) > 0) and (F.Chat.View.IndexOfId('espera-load') < 0), 'escolha do analista aparece como dele, sem outro clique: ' + ItemText('an-load'));
    Say('Sim', '"message":"Qual a cor?","asking":["looks"]');
    Check(F.Chat.QuickCaption(1) = 'Decida o resto por mim', 'da para encerrar as perguntas: ' + F.Chat.QuickCaption(1));
    Check(F.Chat.View.AtEnd, 'os botoes nao tapam a pergunta'); Shot('45_encerrar');
    U := '';
    for I := 0 to F.Doc.Survey.Count - 1 do
      if not F.Doc.Survey.Resolved(I) then
      begin
        if U <> '' then U := U + ',';
        if F.Doc.Survey[I].Id = 'result' then S := 'Braço que pega tampinhas a 300 mm' else S := 'já resolvido';
        U := U + '{"item":"' + F.Doc.Survey[I].Id + '","state":"answered","value":"' + S + '","quote":"o resto está resolvido"}';
      end;
    Say('O resto está resolvido', '"message":"Não tenho mais dúvidas.","survey_updates":[' + U + ']');
    Check((Pos('Confira se entendi', ItemText('entendimento')) > 0) and (Pos('estimativa: tampinha', ItemText('entendimento')) > Pos('Escolhi por você', ItemText('entendimento'))) and (Pos('**Braço que pega', ItemText('entendimento')) > 0), 'o resumo mostra tudo e destaca a estimativa');
    Check(F.Doc.SurveyLock <> '', 'ainda parado ate a pessoa confirmar');
    F.Chat.GoToLock; Pump; Shot('43_entendimento');
    Check(F.Known.SeeButton.Enabled and (F.Known.CountText = '23 de 23'), 'ver o entendimento acende');
    F.Known.SeeButton.Click; Pump;
    Press('entendimento', 0);
    Check(F.Doc.Survey.Confirmed and (F.Doc.ObjectiveShort = 'Braço que pega tampinhas a 300 mm') and (F.OShort.Text = F.Doc.ObjectiveShort), 'esta certo fecha e escreve o objetivo');
    Check((F.Chat.View.IndexOfId('fechado') > 0) and (Pos('viabilidade', ItemText('avaliar')) > 0), 'diz o proximo passo: ' + ItemText('avaliar'));
    F.Chat.EditItem('sizes'); F.Chat.Input.Text := '310 mm'; F.Chat.SendButton.Click; Pump;
    Check(not F.Doc.Survey.Confirmed and (F.Chat.View.IndexOfId('entendimento') > 0), 'mudar depois reabre e pede para conferir');
  finally
    F.Chat.OnReply := nil; A.Free;
  end;
end;

{ duvidas e viabilidade na conversa (MA04) }
procedure TestDoubtCards;
var Why: string; D: TPJFeasibilityDraft; N: Integer; Opt: TAIDecisionOptions;

  function ItemText(const AId: string): string;
  var K: Integer;
  begin
    K := F.Chat.View.IndexOfId(AId);
    if K < 0 then Exit('');
    with F.Chat.View.Item(K) do Result := Badge + ' ' + Title + ' ' + Text + ' ' + Detail;
  end;

  procedure Press(const AId: string; AButton: Integer);
  begin F.Chat.View.PressButton(F.Chat.View.IndexOfId(AId), AButton); Pump; end;

begin
  F.LoadExample; F.Doc.Mode := pmAssisted; F.Doc.Author := 'Marcelo'; FillSurvey;
  F.Doc.AddDecision('Usamos o servo comprado?', 'x', 'T-0003', Why);
  F.Doc.AddDecision('Qual a cor?', 'x', '', Why);
  F.ShowStep(1); F.RefreshAll; Pump;
  Check(F.NextButton.Visible and not F.LockButton.Visible and (Pos('Falta a sua escolha', F.InfoLabel.Caption) > 0), 'o rodape diz o que falta: ' + F.InfoLabel.Caption);
  F.LockButton.Click; Pump;
  Check((F.Chat.Parent <> F.RightPanel) and (Pos('Usamos o servo', ItemText('duvida')) > 0) and (Pos('T-0003', ItemText('duvida')) > 0), 'Responder leva ao cartao da mais antiga');
  Check((Pos('E mais 1', ItemText('duvida')) > 0) and (Pos('Qual a cor', ItemText('duvida')) = 0), 'uma por vez, dizendo quantas faltam');
  Check(F.Chat.StripButton.IsVisible, 'a mais antiga fica presa no topo');
  Shot('50_duvida');
  Press('duvida', 0);
  Check(F.Chat.Editing = 'D-0001', 'responder no proprio campo');
  F.Chat.Input.Text := 'Sim, alargando as peças'; F.Chat.Send; Pump;
  Check((F.Doc.Decisions[0].State = adsOpen) and (Pos('Vou registrar: Sim, alargando', ItemText('duvida')) > 0), 'mostra antes de gravar: ' + ItemText('duvida'));
  Shot('51_registrar');
  Press('duvida', 1);
  Check(TrimRight(F.Chat.Input.Text) = 'Sim, alargando as peças', 'mudar o texto volta ao campo');
  F.Chat.Send; Pump; Press('duvida', 0);
  Check((F.Doc.Decisions[0].State = adsResolved) and (F.Doc.Decisions[0].ApprovedBy = 'Marcelo') and (F.Doc.Decisions[0].Answer = 'Sim, alargando as peças'), 'registrada, no nome do dono do projeto');
  Check((F.Chat.View.IndexOfId('resp-D-0001') > 0) and (Pos('Qual a cor', ItemText('duvida')) > 0), 'encolhe, e vem a proxima');
  F.Doc.Undo; F.RefreshAll; F.Chat.Rebuild; Pump;
  Check((F.Doc.Decisions[0].State = adsOpen) and (Pos('Usamos o servo', ItemText('duvida')) > 0), 'desfazer reabre o cartao');
  F.Doc.Redo; F.RefreshAll; F.Chat.Rebuild; Pump;
  F.Chat.View.OnLink(F.Chat.View, F.Chat.View.IndexOfId('resp-D-0001')); Pump;
  Check((F.Doc.Decisions.Count = 3) and (F.Doc.Decisions[0].State = adsResolved) and (Pos('D-0001', F.Doc.Decisions[2].Origin) > 0), 'mudar abre outra, sem apagar a resposta');
  { saidas com a consequencia de cada uma }
  F.NewProject(pmAssisted); F.Doc.AddDecision('Alargar ou trocar?', 'x', '', Why);
  SetLength(Opt, 2); Opt[0].Answer := 'Alargar as peças'; Opt[0].Effect := 'refaz 1 peça'; Opt[1].Answer := 'Trocar o servo'; Opt[1].Effect := 'atrasa até chegar';
  F.Doc.Decisions.SetOptions('D-0001', Opt); F.ShowChat; F.Chat.GoToLock; Pump;
  Check((Pos('Trocar o servo: atrasa', ItemText('duvida')) > 0) and (Length(F.Chat.View.Item(F.Chat.View.IndexOfId('duvida')).Buttons) = 4), 'cada saida com o que muda');
  Shot('54_saidas');
  Press('duvida', 1);
  Check((F.Doc.Decisions.OpenCount = 0) and (F.Doc.Decisions[0].Answer = 'Trocar o servo'), 'a saida ja diz o que muda: um clique grava');
  { viabilidade }
  F.NewProject(pmAssisted); F.Doc.ObjectiveShort := 'Braço'; F.Doc.Author := 'Marcelo'; FillSurvey; F.ShowChat; F.Chat.Rebuild; Pump;
  Check((F.Chat.View.IndexOfId('avaliar') > 0) and not F.Chat.StripButton.IsVisible, 'falta ver se da para fazer');
  D := Default(TPJFeasibilityDraft); D.Opinion.Verdict := afvUnviable; D.Opinion.Reasons := 'O servo não levanta 2 kg.'; D.Opinion.Alternatives := 'Trocar o servo' + LineEnding + 'Reduzir a carga';
  F.Chat.ShowDraft(D); Pump;
  Check((Pos('ainda não dá', ItemText('parecer')) > 0) and (Pos('2. Reduzir', ItemText('parecer')) > 0) and (Pos('Confira antes', ItemText('parecer')) > 0) and
    (F.Doc.Feasibility.Count = 0), 'inviavel mostra as alternativas e nada foi gravado');
  Shot('52_inviavel');
  Press('parecer', 1);
  Check((F.Doc.Feasibility.Count = 1) and (Pos('Reduzir a carga', F.Chat.Input.Text) > 0), 'a alternativa vira conversa: ' + F.Chat.Input.Text);
  F.Chat.Input.Text := '';
  D := Default(TPJFeasibilityDraft); D.Opinion.Verdict := afvUndetermined; SetLength(D.Questions, 1); D.Questions[0] := 'Qual o torque?';
  F.Chat.ShowDraft(D); Pump;
  Check((F.Chat.View.IndexOfId('parecer') < 0) and (Pos('Qual o torque', ItemText('duvidas')) > 0) and (F.Doc.Decisions.Count = 0), 'indeterminado vira pergunta, com o clique');
  F.Doc.ObjectiveScope := 'Carga menor';
  D := Default(TPJFeasibilityDraft); D.Opinion.Verdict := afvViable; D.Opinion.Reasons := 'Peças pequenas e servo comum.'; D.Opinion.Limits := 'Até 100 g.';
  F.Chat.ShowDraft(D); Pump; Shot('53_viavel');
  F.Doc.ObjectiveScope := 'Outro'; F.Chat.Rebuild;
  Check(F.Chat.View.IndexOfId('parecer') < 0, 'escopo mudou: o parecer nao vale mais');
  F.Doc.ObjectiveScope := 'Carga menor'; F.Chat.Rebuild;
  N := F.Doc.Feasibility.Count;
  Press('parecer', 0);
  Check((F.Doc.Feasibility.Count = N + 1) and (F.Doc.FeasibilityLock = '') and (F.Doc.DecisionLock = F.Doc.DocumentLock) and (F.Chat.View.IndexOfId('documentar') > 0), 'aceitar passa para a documentacao: ' + F.Doc.DecisionLock);
  { sem IA a pessoa mesma avalia }
  F.Doc.Undo; F.RefreshAll; F.Chat.Rebuild; Pump;
  Press('avaliar', 0);
  F.Chat.Input.Text := 'Já fiz um igual'; F.Chat.Send; Pump;
  Check((F.Doc.FeasibilityLock = '') and (F.Doc.Feasibility[N].Reasons = 'Já fiz um igual') and (F.Doc.Feasibility[N].AcceptedBy = 'Marcelo'), 'parecer da propria pessoa');
end;

{ imagem anexada, colada e solta; o que vale nela; opcoes; galeria; arquivo que sumiu }
procedure TestReferences;
var Dir, A, B, C: string; U: TPJSurveyUpdates; R: TPJAnalystReply; Bmp: TBitmap; L: TStringList; K: Word;

  function Picture(const AName: string; AColor: TColor; W, H: Integer): string;
  var P: TPortableNetworkGraphic; X: TBitmap;
  begin
    Result := Dir + AName;
    X := TBitmap.Create; P := TPortableNetworkGraphic.Create;
    try
      X.SetSize(W, H); X.Canvas.Brush.Color := clWhite; X.Canvas.FillRect(0, 0, W, H);
      X.Canvas.Brush.Color := AColor; X.Canvas.RoundRect(W div 6, H div 6, W - W div 6, H - H div 6, 40, 40);
      P.Assign(X); P.SaveToFile(Result);
    finally
      X.Free; P.Free;
    end;
  end;

  function ItemText(const AId: string): string;
  var K: Integer;
  begin
    K := F.Chat.View.IndexOfId(AId);
    if K < 0 then Exit('');
    with F.Chat.View.Item(K) do Result := Badge + ' ' + Title + ' ' + Text + ' ' + Detail;
  end;

  function Images(const AId: string): Integer;
  var K: Integer;
  begin
    K := F.Chat.View.IndexOfId(AId);
    if K < 0 then Exit(-1);
    Result := 0;
    with F.Chat.View.Item(K) do for K := 0 to High(Images) do if Images[K].Picture <> nil then Inc(Result);
  end;

  procedure Press(const AId: string; AButton: Integer);
  begin F.Chat.View.PressButton(F.Chat.View.IndexOfId(AId), AButton); Pump; end;

  procedure Say(const S: string);
  begin F.Chat.Input.Text := S; F.Chat.Send; Pump; end;

  procedure Drop(const ATitle: string);
  var K: Integer;
  begin
    for K := 0 to F.Chat.ComponentCount - 1 do
      if (F.Chat.Components[K] is TSuiteButton) and (TSuiteButton(F.Chat.Components[K]).Hint = 'Tirar ' + ATitle) then
      begin TSuiteButton(F.Chat.Components[K]).Click; Pump; Exit; end;
  end;

  function Options(const A1, D1, A2, D2: string): TPJAnalystReply;
  begin
    Result := Default(TPJAnalystReply); Result.Message := 'Qual forma?'; SetLength(Result.Choices, 2);
    Result.Choices[0].Title := A1; Result.Choices[0].Detail := D1; Result.Choices[1].Title := A2; Result.Choices[1].Detail := D2;
  end;

begin
  Dir := IncludeTrailingPathDelimiter(GetTempDir) + Format('mp_refs_%d_%d', [GetProcessID, GetTickCount64]) + PathDelim;
  ForceDirectories(Dir + 'projeto');
  A := Picture('garra azul.png', $C08040, 640, 420); B := Picture('garra verde.png', $50A050, 400, 700); C := Picture('base.png', $4060D0, 500, 500);
  F.NewProject(pmAssisted); F.Doc.Author := 'Marcelo'; F.ShowChat; F.Chat.Rebuild; Pump;
  Check(F.Chat.AttachButton.IsVisible and not F.Chat.GalleryButton.IsVisible, 'da para anexar, e a galeria so aparece quando ha o que ver');
  { solta na janela }
  F.OnDropFiles(F, [A, B, C, A]); Pump;
  Check((F.Chat.AttachCount = 3) and (Pos('3', F.Chat.State.Text) > 0), 'ate tres por mensagem: ' + F.Chat.State.Text);
  Check((F.Doc.Refs.Count = 0) and (F.Doc.Conversation.Count = 0), 'anexar ainda nao muda o projeto');
  Shot('60_anexos');
  Drop('base'); Drop('garra verde');
  Check(F.Chat.AttachCount = 1, 'tira a que nao quer: ' + IntToStr(F.Chat.AttachCount));
  { arquivo que nao e imagem }
  L := TStringList.Create; L.Text := 'nada'; L.SaveToFile(Dir + 'falsa.png'); L.Free;
  Check(not F.Chat.Attach(Dir + 'falsa.png', 'falsa') and (Pos('PNG', F.Chat.State.Text) > 0), 'texto com nome de imagem nao entra: ' + F.Chat.State.Text);
  { com comentario }
  Say('a garra aberta assim');
  Check((F.Doc.Refs.Count = 1) and (F.Doc.Refs[0].State = arsShown) and (F.Chat.AttachCount = 0), 'fala e imagem entram');
  F.Doc.Undo; Check((F.Doc.Refs.Count = 0) and (F.Doc.Conversation.Count = 0), 'num passo so'); F.Doc.Redo; F.Chat.Rebuild; Pump;
  Check((Images('f0') = 1) and (Pos('Vou guardar: a garra aberta assim', ItemText('referencia')) > 0) and (Pos('não enxerga', ItemText('referencia')) > 0), 'pergunta antes de valer: ' + ItemText('referencia'));
  Check(F.Doc.Conversation.Count = 1, 'a imagem nao foi para a IA');
  Shot('61_imagem');
  Press('referencia', 0);
  Check((F.Doc.Refs[0].State = arsConfirmed) and (F.Doc.Refs[0].Note = 'a garra aberta assim') and
    (F.Chat.View.IndexOfId('refd-RF-01') > 0) and (F.Chat.View.IndexOfId('referencia') < 0), 'confirmada, o cartao encolhe');
  Check(Pos('a garra aberta assim', PJRefsText(F.Doc)) > 0, 'aparece no que ja sabemos');
  { botao pronto, desfazer e mudar }
  F.Chat.DropFiles([B]); Say('');
  Check((F.Doc.Refs.Count = 2) and (Length(F.Chat.View.Item(F.Chat.View.IndexOfId('referencia')).Buttons) = 5), 'sem texto, pergunta o que vale');
  Press('referencia', 1);
  Check(F.Doc.Refs[1].Note = 'A cor', 'um toque responde');
  F.Doc.Undo; F.RefreshAll; F.Chat.Rebuild; Pump;
  Check((F.Doc.Refs[1].State = arsShown) and (F.Chat.View.IndexOfId('referencia') > 0), 'desfazer pergunta de novo');
  Press('referencia', 3); Check(F.Chat.Editing = 'RF-02', 'outra coisa abre o campo');
  F.Chat.CancelWait; Pump; Check((F.Chat.Editing = '') and (F.Doc.Refs[1].State = arsShown), 'Esc desiste sem gravar');
  Press('referencia', 3); Say('os dentes');
  Check((F.Doc.Refs[1].Note = 'os dentes') and (F.Chat.Input.Text = ''), 'texto proprio');
  F.Chat.View.OnLink(F.Chat.View, F.Chat.View.IndexOfId('refd-RF-02')); Pump;
  Check(F.Doc.Refs[1].State = arsShown, 'mudar volta a perguntar');
  Press('referencia', 4);
  Check((F.Doc.Refs[1].State = arsRejected) and (Pos('descartada', ItemText('refd-RF-02')) > 0), 'nao usar fica registrado');
  { colada }
  Bmp := TBitmap.Create; Bmp.SetSize(120, 80); Bmp.Canvas.Brush.Color := clRed; Bmp.Canvas.FillRect(0, 0, 120, 80);
  Clipboard.Clear; Clipboard.Assign(Bmp); Pump; Bmp.Free;
  K := VK_V; F.Chat.Input.OnKeyDown(F.Chat.Input, K, [ssCtrl]); Pump;
  Check((K = 0) and (F.Chat.AttachCount = 1), 'Ctrl+V anexa a imagem copiada');
  Clipboard.AsText := 'texto'; K := VK_V; F.Chat.Input.OnKeyDown(F.Chat.Input, K, [ssCtrl]);
  Check((K = VK_V) and (F.Chat.AttachCount = 1), 'texto continua colando como texto');
  Say('vermelha'); Press('referencia', 0);
  { endereco }
  Say('https://exemplo.com/garra gostei da base');
  Check((F.Doc.Refs.Count = 4) and (F.Doc.Refs[3].Kind = arkLink) and (Pos('exemplo.com', ItemText('referencia')) > 0) and (Pos('gostei da base', ItemText('referencia')) > 0), 'endereco vira referencia: ' + ItemText('referencia'));
  Shot('62_endereco');
  Press('referencia', 0);
  { opcoes do analista }
  R := Options('Garra em pinça', 'dois dedos, simples', 'Garra em concha', 'segura peça solta');
  PJApplyAnalystTurn(F.Doc, 'e agora?', R, U); F.Chat.Rebuild; F.Chat.View.ScrollToEnd; Pump;
  Check((Pos('**2. Garra em concha**: segura', ItemText('escolha')) > 0) and (Length(F.Chat.View.Item(F.Chat.View.IndexOfId('escolha')).Buttons) = 4) and F.Chat.WaitsPerson, 'numeradas, com a diferenca: ' + ItemText('escolha'));
  Shot('63_escolha');
  Press('escolha', 2);
  Check(Pos('Parecido com o 1', F.Chat.Input.Text) > 0, 'parecido prepara a frase');
  Say('Parecido com o 2, mas mais baixo');
  Check((F.Doc.Refs[5].State = arsChanged) and (Pos('mais baixo', F.Doc.Refs[5].Note) > 0) and (F.Doc.Refs[4].State = arsRejected), 'fica a segunda, com a mudanca');
  F.Doc.Undo; F.RefreshAll; F.Chat.Rebuild; Pump;
  Say('o primeiro');
  Check((F.Doc.Refs[4].State = arsConfirmed) and (F.Doc.Refs[5].State = arsRejected) and (F.Chat.View.IndexOfId('escolha') < 0), 'escrever qual tambem escolhe');
  R := Options('Quadrada', '', 'Redonda', '');
  PJApplyAnalystTurn(F.Doc, 'e a base?', R, U); F.Chat.Rebuild; Pump;
  Press('escolha', 3);
  Check((F.Doc.Refs[6].State = arsRejected) and (F.Doc.Refs[7].State = arsRejected) and (Pos('Quadrada, Redonda', ItemText('refd-RF-07')) > 0) and (F.Chat.View.IndexOfId('refd-RF-08') < 0), 'nenhum destes: uma linha para o grupo: ' + ItemText('refd-RF-07'));
  { galeria e ampliar }
  F.Chat.GalleryButton.Click; Pump;
  Check((Images('galeria') = 2) and (Pos('Descartadas (4)', ItemText('galeria')) > 0), 'galeria separa as descartadas: ' + ItemText('galeria'));
  Shot('64_galeria');
  F.Chat.View.OnImage(F.Chat.View, F.Chat.View.IndexOfId('galeria'), 0); Pump;
  Check(F.Chat.Viewer.IsVisible, 'clicar amplia');
  Shot('65_ampliada');
  F.Chat.CancelWait; Pump;
  Check(not F.Chat.Viewer.Visible, 'Esc fecha');
  F.Chat.GalleryButton.Click; Pump;
  { salvar leva as imagens; abrir de novo mostra tudo }
  F.SaveFile(Dir + 'projeto' + PathDelim + 'garra.mproj');
  Check(FileExists(PJRefFile(F.Doc, Dir + 'projeto' + PathDelim + 'garra.mproj', 0)), 'salvar guarda a imagem ao lado do projeto');
  F.OpenFile(Dir + 'projeto' + PathDelim + 'garra.mproj'); F.ShowChat; Pump;
  Check((F.Doc.Refs.Count = 8) and (F.Chat.View.IndexOfId('quebrada') < 0) and (Images('f0') = 1), 'abrir traz as imagens de volta');
  DeleteFile(PJRefFile(F.Doc, F.FileName, 0)); F.Chat.ForgetPictures; Pump;
  Check(Pos('foi movida', ItemText('quebrada')) > 0, 'arquivo que sumiu avisa: ' + ItemText('quebrada'));
  Shot('66_movida');
  Press('quebrada', 1);
  Check((F.Doc.Refs[0].State = arsRejected) and (F.Chat.View.IndexOfId('quebrada') < 0), 'nao usar mais resolve');
  { manual nao muda }
  F.LoadExample; F.Doc.Mode := pmManual; F.RefreshAll; Pump;
  F.OnDropFiles(F, [A]); Pump;
  Check((F.Chat.AttachCount = 0) and (F.Doc.Refs.Count = 0), 'projeto manual nao recebe imagem');
end;

{ sem mouse, voltar no outro dia, so leitura, conversa muito longa }
{ o que nao combina (MA06): um cartao, as saidas e o entendimento parado }
procedure TestConflicts;
var I: Integer; Why: string; C: TPJChatPanel;

  function Card: string;
  var K: Integer;
  begin
    K := C.View.IndexOfId('conflito');
    if K < 0 then Result := '' else Result := C.View.Item(K).Title + ' ' + C.View.Item(K).Text + ' ' + C.View.Item(K).Detail;
  end;
  procedure Press(N: Integer);
  begin C.View.PressButton(C.View.IndexOfId('conflito'), N); Pump; end;

begin
  F.NewProject(pmAssisted); F.ShowChat; C := F.Chat;
  for I := 0 to F.Doc.Survey.Count - 1 do F.Doc.Survey.SetItem(F.Doc.Survey[I].Id, assAnswered, 'já resolvido', '', 'x', -1, Now, Why);
  F.Doc.Survey.SetItem('sizes', assAnswered, 'Gabinete com no máximo 300 mm', '', 'x', -1, Now, Why);
  F.Doc.Survey.AddRequirement('Gabinete com no máximo 300 mm', '', 'sizes', Now);
  F.Doc.Survey.AddRequirement('Conjunto interno de 380 mm', '', 'materials', Now);
  F.Doc.Survey.AddRequirement('Largura de 300 mm', '', 'place', Now);
  F.Doc.Survey.AddRequirement('Largura de 350 mm', '', 'place', Now);
  PJCheckConflicts(F.Doc); F.RefreshAll; C.Rebuild; C.View.ScrollToEnd; Pump;
  Check((Pos('Isto não combina.', Card) = 1) and (Pos('faltam 80 mm', Card) > 0) and (Pos('E mais 1', Card) > 0), 'o cartao mostra a conta: ' + Card);
  Check((C.View.IndexOfId('entendimento') < 0) and (Pos('CF-01', F.LockButton.Hint + F.Doc.DecisionLock) > 0), 'o entendimento nao fecha: ' + F.Doc.DecisionLock);
  Shot('47_conflito');
  C.View.ScrollToItem(0); C.GoToLock; Pump;
  Check(C.View.ScrollY > 0, 'responder leva ao cartao que trava');
  C.View.ScrollToItem(0); F.Known.SeeButton.Click; Pump;
  Check(C.View.ScrollY > 0, 'ver o entendimento leva ao que esta parando');
  Press(0);
  Check((F.Doc.Conflicts[0].State = acsResolved) and (F.Doc.Survey[F.Doc.Survey.IndexOf('sizes')].Value = 'Gabinete com no máximo 380 mm') and
    (C.View.IndexOfId('fim-CF-01') >= 0) and (Pos('E mais', Card) = 0) and (Card <> ''), 'a saida escolhida vale, e vem a proxima');
  F.Doc.Undo; F.RefreshAll; C.Rebuild; Pump;
  Check((F.Doc.Conflicts[0].State = acsOpen) and (Pos('faltam 80 mm', Card) > 0), 'um desfazer traz de volta');
  F.Doc.Redo; F.RefreshAll; C.Rebuild; Pump;
  C.Input.Text := 'rascunho';
  I := C.View.IndexOfId('conflito'); Press(High(C.View.Item(I).Buttons));
  Check((C.Editing = 'CF-02') and (Trim(C.Input.Text) = ''), 'pede o motivo');
  Shot('48_motivo');
  C.Input.Text := 'uma é da base, outra da tampa'; C.SendButton.Click; Pump;
  Check((F.Doc.Conflicts[1].State = acsDismissed) and (TrimRight(C.Input.Text) = 'rascunho') and (Card = '') and (C.View.IndexOfId('fim-CF-02') >= 0), 'descartada com o motivo');
  I := C.View.IndexOfId('entendimento');
  Check((I >= 0) and (Pos('nada em conflito', C.View.Item(I).Detail) > 0), 'diz que conferiu');
  Shot('49_conferido');
  C.View.PressButton(I, 0); Pump;
  Check(F.Doc.Survey.Confirmed, 'agora fecha');
  C.Input.Text := '';
end;

procedure TestChatLife;
var FN: string; I, H, Way: Integer; Key: Word; T: QWord;

  procedure Press(AKey: Word; AShift: TShiftState);
  begin
    Key := AKey; F.OnKeyDown(F, Key, AShift); Pump;
  end;

  procedure States(const AName: string);
  begin
    F.Chat.Rebuild; Pump;
    Check(F.Chat.View.Height > 100, Format('%s: sobra altura para ler (%d)', [AName, F.Chat.View.Height]));
    Check((not F.Chat.SendButton.Visible or (F.Chat.SendButton.Left + F.Chat.SendButton.Width <= F.Chat.ClientWidth)) and (F.Chat.Left + F.Chat.Width <= F.Chat.Parent.ClientWidth), AName + ': o envio cabe');
    Shot('ma02_' + AName);
  end;

begin
  F.NewProject(pmAssisted); F.ShowStep(1); Pump;
  Press(VK_J, [ssCtrl]);
  Check((F.Chat.Parent <> F.RightPanel) and F.Chat.Visible and (Key = 0), 'Ctrl+J leva a conversa ao centro');
  Check(F.ActiveControl = F.Chat.Input, 'Ctrl+J poe o cursor no campo');
  Press(VK_F6, []);
  Check((Key = 0) and (F.ActiveControl <> nil) and (F.ActiveControl <> F.Chat.Input), 'F6 vai para a proxima area');
  for I := 1 to 4 do if F.ActiveControl <> F.Chat.Input then Press(VK_F6, []);
  Check(F.ActiveControl = F.Chat.Input, 'F6 volta a conversa');
  { voltar no outro dia }
  F.Doc.Conversation.Add(acrUser, 'Quero um suporte', Now - 1);
  F.Doc.Conversation.Add(acrAssistant, 'Para qual aparelho?', Now - 1);
  FN := GetTempFileName('', 'pjc') + '.mproj';
  F.SaveFile(FN); F.NewProject; F.OpenFile(FN); Pump;
  I := F.Chat.View.IndexOfId('volta');
  Check((I > 0) and (Pos('Paramos aqui.', F.Chat.View.Item(I).Text) = 1), 'a retomada diz onde parou');
  Check((F.Chat.Parent <> F.RightPanel) and F.Chat.Visible and F.Chat.View.AtEnd, 'abre na conversa, no fim');
  Check(F.Chat.View.Item(F.Chat.View.IndexOfId('f1')).Accent <> clNone, 'a pergunta sem resposta fica destacada');
  Check((F.Chat.ReadOnlyReason <> '') = FileIsReadOnly(FN), 'so leitura conforme o arquivo');
  DeleteFile(FN);
  F.Chat.ReadOnlyReason := 'Este arquivo é só para leitura. Salve uma cópia para conversar.';
  Check(not F.Chat.Input.Visible and not F.Chat.SendButton.Visible, 'so leitura nao tem campo');
  F.Chat.Send;
  Check(F.Doc.Conversation.Count = 2, 'so leitura nao envia');
  F.Chat.ReadOnlyReason := '';
  Check(F.Chat.Input.Visible, 'o campo volta');
  { muito longa }
  for I := 1 to 2000 do F.Doc.Conversation.Add(TAIChatRole(I mod 2), 'Fala ' + IntToStr(I) + ' da conversa.', Now);
  T := GetTickCount64;
  F.Chat.ProjectOpened; Pump;
  Check(GetTickCount64 - T < 1000, Format('conversa de 2.000 falas abre em %d ms', [GetTickCount64 - T]));
  Check((F.Chat.View.Item(0).Id = 'antes') and (F.Chat.View.Count < 100), 'as antigas ficam atras do link');
  I := F.Chat.View.Count;
  F.Chat.View.OnLink(F.Chat.View, 0);
  Check(F.Chat.View.Count > I + 200, 'mostrar mensagens anteriores');
  { nos dois tamanhos de tela e nos dois lugares }
  for Way := 0 to 1 do
  begin
    if Way = 0 then begin F.SetBounds(0, 0, 1024, 768); H := 1024; end else begin F.SetBounds(0, 0, 1360, 820); H := 1360; end;
    F.NewProject(pmAssisted); Pump;
    States(Format('%d_centro_vazia', [H]));
    F.ShowStep(1); F.ChatTab := True; F.ShowView(F.CurrentView); Pump;
    Check(F.Gantt.Visible and (F.Gantt.Width >= 380), Format('%d: Gantt e conversa lado a lado (Gantt com %d)', [H, F.Gantt.Width]));
    States(Format('%d_lado_vazia', [H]));
    for I := 1 to 40 do F.Doc.Conversation.Add(TAIChatRole((I + 1) mod 2), 'Uma fala de tamanho comum, com uma frase inteira para ler. Quanto ele precisa aguentar?', Now - 1);
    States(Format('%d_lado_conversa', [H]));
    F.ShowChat; States(Format('%d_centro_conversa', [H]));
    for I := 1 to 80 do F.Doc.Conversation.Add(TAIChatRole((I + 1) mod 2), 'Outra fala.', Now);
    F.Chat.View.ScrollToItem(0); States(Format('%d_centro_longa', [H]));
    F.Chat.ReadOnlyReason := 'Este arquivo é só para leitura. Salve uma cópia para conversar.';
    States(Format('%d_centro_leitura', [H]));
    F.ShowStep(1); States(Format('%d_lado_leitura', [H]));
    F.Chat.ReadOnlyReason := '';
  end;
  F.NewProject; F.ShowStep(0); Pump;
end;

{ MA07: escrever, ler, falar sobre um trecho, confirmar, envelhecer, comparar, salvar }
type
  TSaver = class
    FileName: string;
    function Pick(var AFile: string): Boolean;
    function Proof(out AFile: string): Boolean;
  end;

function TSaver.Pick(var AFile: string): Boolean;
begin
  FileName := GetTempDir(False) + AFile; AFile := FileName; Result := True;
end;

function TSaver.Proof(out AFile: string): Boolean;
begin
  AFile := FileName; Result := True;
end;

procedure TestDocument;
var I, N: Integer; Why, S: string; C: TPJChatPanel; D: TPJDocPanel; Op: TAIFeasibilityOpinion; Bmp: TBitmap; Png: TPortableNetworkGraphic; Saver: TSaver; K: Word;

  procedure Answer(const AItem, AValue: string);
  begin
    F.Doc.Conversation.Add(acrUser, AValue, Now);
    F.Doc.Survey.SetItem(AItem, assAnswered, AValue, '', AValue, F.Doc.Conversation.Count - 1, Now, Why);
  end;
  procedure Accept;
  begin
    Op := Default(TAIFeasibilityOpinion); Op.Verdict := afvViable; Op.Reasons := 'Servo pequeno levanta 5 g com folga.'; Op.Limits := 'A garra pode escorregar em tampa molhada.';
    Op.AssessedBy := 'IA'; Op.AcceptedBy := 'Marcelo'; F.Doc.AddFeasibility(Op, Why);
  end;
  function Find(const ARef: string): Integer;
  begin
    for Result := 0 to D.View.PieceCount - 1 do if D.View.PieceRef(Result) = ARef then Exit;
    Result := -1;
  end;
  function Marks: Integer;
  var J: Integer;
  begin
    Result := 0;
    for J := 0 to D.View.PieceCount - 1 do if D.View.PieceMark(J) <> admSame then Inc(Result);
  end;

begin
  F.NewProject(pmAssisted); F.ShowChat; C := F.Chat; D := F.DocPanel; Saver := TSaver.Create;
  F.Doc.Name := 'Braço para tampinhas'; F.Doc.Author := 'Marcelo';
  for I := 0 to F.Doc.Survey.Count - 1 do F.Doc.Survey.SetItem(F.Doc.Survey[I].Id, assAnswered, 'sem preferência', '', 'x', -1, Now, Why);
  Answer('purpose', 'Pegar tampinhas de uma esteira e soltar numa caixa, sem ajuda'); Answer('sequence', 'Espera a tampinha chegar, desce, fecha a garra, sobe, gira e solta na caixa');
  Answer('failure', 'Se não pegou, tenta mais uma vez; se falhar, para e acende o aviso'); Answer('sizes', 'Alcance de 200 mm'); Answer('cost', 'Até R$ 1.500'); Answer('done_when', '10 ciclos seguidos sem deixar cair');
  F.Doc.Survey.SetItem('load', assEstimated, '5 g', 'peso comum de uma tampinha', '', -1, Now, Why);
  F.Doc.Survey.AddRequirement('Alcance de 200 mm a partir da base', 'Régua, da base ao centro da garra', 'sizes', Now);
  F.Doc.Survey.AddRequirement('Tentar de novo uma vez e avisar se falhar', 'Tirar a tampinha e observar', 'failure', Now);
  Bmp := TBitmap.Create; Png := TPortableNetworkGraphic.Create;
  Bmp.SetSize(480, 300); Bmp.Canvas.Brush.Color := RGBToColor(219, 234, 254); Bmp.Canvas.FillRect(0, 0, 480, 300);
  Bmp.Canvas.Brush.Color := clSuitePrimary; Bmp.Canvas.RoundRect(60, 200, 200, 270, 20, 20); Bmp.Canvas.Rectangle(118, 90, 142, 200); Bmp.Canvas.Rectangle(118, 80, 360, 104); Bmp.Canvas.Rectangle(340, 104, 360, 170);
  S := GetTempDir(False) + 'braço de referência.png'; Png.Assign(Bmp); Png.SaveToFile(S); Bmp.Free; Png.Free;
  Check(PJAddImage(F.Doc, '', S, 'Braço de mesa', -1, Why) = 'RF-01', 'imagem: ' + Why); F.Doc.Refs.Decide('RF-01', arsConfirmed, 'a forma da garra', Now, Why);
  Check(PJConfirmUnderstanding(F.Doc, Why), 'entendimento: ' + Why); Accept;
  F.RefreshAll; C.Rebuild; C.GoToLock; Pump;
  I := C.View.IndexOfId('documentar');
  Check((I >= 0) and (Pos('12 capítulos', C.View.Item(I).Text) > 0) and (Length(C.View.Item(I).Buttons) = 1) and (Pos('Escrever sem a IA', F.InfoLabel.Caption) > 0), 'a conversa oferece escrever; sem IA, so o programa');
  if I < 0 then Exit;
  Shot('80_documentar');
  C.View.PressButton(I, 0); Pump;
  Check(D.IsVisible and D.Side.IsVisible and not F.Gantt.IsVisible and not C.IsVisible and (F.Doc.Docs.Count = 1) and (D.View.PieceCount > 30), 'a folha abre no centro com os capitulos');
  Check((Pos('Rascunho', D.Side.StateText) > 0) and D.Side.Button(daConfirm).IsVisible and D.Side.Button(daWord).IsVisible and not D.Side.Button(daCompare).IsVisible and
    (Pos('não é a aprovação', D.Side.NoteText) > 0) and (F.StepBar.Step(Ord(phDocument)).State = aistepbar.assCurrent), 'coluna: ' + D.Side.StateText);
  Shot('81_documento');
  D.View.ScrollToChapter('references'); Shot('82_documento_imagem');
  Check((Find('RQ-01') > 0) and (Pos('Régua', D.View.PieceText(Find('RQ-01'))) > 0), 'requisito com como conferir');
  { origem e falar sobre isto: a conversa abre ao lado e a folha fica }
  D.View.PressOrigin(Find('RQ-01')); Pump;
  Check(C.IsVisible and (C.Parent = F.RightPanel) and D.IsVisible and not D.Side.IsVisible, 'a origem abre a conversa ao lado');
  C.Input.Text := '';
  D.View.PressTalk(Find('RQ-02')); Pump;
  Check((Pos('Sobre este trecho', C.Input.Text) = 1) and (Pos('Tentar de novo uma vez', C.Input.Text) > 0), 'o trecho vai citado: ' + C.Input.Text);
  Shot('83_falar_sobre'); C.Input.Text := '';
  F.TabProps.Click; Pump;
  Check(D.Side.IsVisible and (F.TabProps.Caption = 'Documentação'), 'a aba volta para a situacao');
  { salvar em Word }
  F.OnDocSaveAs := @Saver.Pick; D.Side.Button(daWord).Click; Pump; F.OnDocSaveAs := nil;
  Check(FileExists(Saver.FileName) and (Pos('Documento salvo', D.Side.NoteText) > 0) and (Pos('ficaram de fora', D.Side.NoteText) = 0), 'salva em Word, com a imagem: ' + D.Side.NoteText);
  { confirmar }
  D.Side.Button(daConfirm).Click; Pump;
  Check((F.Doc.Docs[0].State = adsConfirmed) and (F.Doc.Docs[0].ConfirmedBy = 'Marcelo') and (F.Doc.DecisionLock = F.Doc.ApprovalLock) and D.Side.Button(daApproval).IsVisible and not D.Side.Button(daConfirm).Visible and
    (F.StepBar.Step(Ord(phDocument)).State = aistepbar.assDone), 'confirmada: ' + F.Doc.DecisionLock);
  Shot('84_confirmada');
  { mudou uma medida: desatualizada na hora }
  PJCorrectItem(F.Doc, 'sizes', 'Alcance de 210 mm', Why); F.Doc.Survey.SwapRequirement('RQ-01', 'Alcance de 210 mm a partir da base', Now); F.RefreshAll; Pump;
  Check((Pos('desatualizada', D.Side.StateText) > 0) and not D.Side.Button(daWrite).Visible and F.NextButton.Enabled, 'envelhece na hora; antes de escrever, falta conferir o resto');
  PJConfirmUnderstanding(F.Doc, Why); if F.Doc.FeasibilityLock <> '' then Accept; F.RefreshAll; Pump;
  Check(D.Side.Button(daWrite).IsVisible and (Pos('versão 2', D.Side.BodyText) > 0), 'oferece a versao 2: ' + D.Side.BodyText);
  Shot('85_desatualizada');
  D.Side.Button(daWrite).Click; Pump;
  Check((F.Doc.Docs.Count = 2) and D.Side.Button(daCompare).IsVisible, 'versao 2');
  D.Side.Button(daCompare).Click; Pump; D.View.ScrollToChapter('requirements');
  Check(D.Comparing and (Marks > 0) and (D.Side.Button(daCompare).Caption = 'Voltar à leitura'), 'comparar marca as mudancas');
  Shot('86_comparar');
  D.Side.Button(daCompare).Click; Pump; Check(Marks = 0, 'volta a leitura');
  { desfazer tira a versao inteira }
  F.Doc.Undo; F.RefreshAll; Pump; Check((F.Doc.Docs.Count = 1) and (Pos('desatualizada', D.Side.StateText) > 0), 'um desfazer'); F.Doc.Redo; F.RefreshAll; Pump;
  { barra de fases e Responder levam a folha }
  F.ShowChat; Pump; Check(not D.IsVisible and C.IsVisible and (C.View.IndexOfId('documento') >= 0), 'a conversa volta ao centro');
  F.LockButton.Click; Pump; Check(D.IsVisible, 'responder leva a folha');
  F.ShowView(0); Pump; Check(F.Gantt.IsVisible and not D.IsVisible and (F.TabProps.Caption = 'Propriedades'), 'as vistas continuam');
  F.StepBar.OnStep(F.StepBar, Ord(phDocument)); Pump; Check(D.IsVisible, 'a fase abre a folha');
  { 1024x768 }
  N := F.Width; I := F.Height; F.SetBounds(0, 0, 1024, 768); Pump;
  Check((D.View.Width > 380) and D.Side.Button(daConfirm).IsVisible and (D.Side.Button(daConfirm).Width <= D.Side.Width), 'cabe em 1024');
  Shot('87_documento_1024'); F.SetBounds(0, 0, N, I); Pump;
  { so leitura }
  D.ReadOnly := True; Pump; Check(not D.Side.Button(daConfirm).Visible and D.Side.Button(daWord).Visible, 'so leitura le e salva, nao confirma'); D.ReadOnly := False;
  K := VK_ESCAPE; F.OnKeyDown(F, K, []);
  { outro projeto: nada fica do anterior }
  F.NewProject(pmAssisted); Pump; Check(not D.IsVisible and (F.Doc.Docs.Count = 0), 'projeto novo nao herda a folha');
  F.NewProject; Pump; Check(not D.IsVisible and (F.TabProps.Caption = 'Propriedades'), 'manual sem documentacao');
  Saver.Free;
end;

{ MA08: pedir, esperar, ouvir a resposta e soltar; tudo pelos cartoes }
procedure TestApproval;
var C: TPJChatPanel; D: TPJDocPanel; Why, S, Arq: string; I: Integer; Op: TAIFeasibilityOpinion; Saver: TSaver;

  function Has(const AId: string): Boolean;
  begin Result := C.View.IndexOfId(AId) >= 0; end;
  procedure Press(const AId: string; AButton: Integer);
  begin
    Check(Has(AId), 'cartao ' + AId);
    if Has(AId) then C.View.PressButton(C.View.IndexOfId(AId), AButton);
    Pump;
  end;
  function Card(const AId: string): string;
  var K: Integer;
  begin
    K := C.View.IndexOfId(AId); if K < 0 then Exit('(sem ' + AId + ')');
    Result := C.View.Item(K).Title + '|' + C.View.Item(K).Text + '|' + C.View.Item(K).Detail + '|' + string.Join(' / ', C.View.Item(K).Buttons);
  end;
  procedure Say(const AText: string);
  begin C.Input.Text := AText; C.Send; Pump; end;
  procedure Ready;
  begin
    if not F.Doc.Survey.Confirmed then PJConfirmUnderstanding(F.Doc, Why);
    if F.Doc.FeasibilityLock <> '' then
    begin
      Op := Default(TAIFeasibilityOpinion); Op.Verdict := afvViable; Op.Reasons := 'Peças comuns.'; Op.AssessedBy := 'IA'; Op.AcceptedBy := 'Marcelo'; F.Doc.AddFeasibility(Op, Why);
    end;
    Why := PJWriteDoc(F.Doc); if Why = '' then PJConfirmDoc(F.Doc, 'Marcelo', Why); Check(Why = '', 'versao confirmada: ' + Why);
    F.RefreshAll; F.ShowChat; C.Rebuild; Pump;
  end;

begin
  F.NewProject(pmAssisted); C := F.Chat; D := F.DocPanel; Saver := TSaver.Create;
  F.Doc.Name := 'Braço para tampinhas'; F.Doc.Author := 'Marcelo'; F.Doc.ObjectiveShort := 'Pegar tampinhas e soltar numa caixa.';
  for I := 0 to F.Doc.Survey.Count - 1 do F.Doc.Survey.SetItem(F.Doc.Survey[I].Id, assAnswered, 'sem preferência', '', 'x', -1, Now, Why);
  F.Doc.Survey.SetItem('sizes', assAnswered, 'Alcance de 200 mm', '', 'x', -1, Now, Why);
  F.Doc.Survey.AddRequirement('Alcance de 200 mm a partir da base', 'Régua', 'sizes', Now);
  Ready;
  { precisa ou nao: decisao da pessoa, nenhum botao em destaque }
  Check(Has('aprovar') and not C.View.Item(C.View.IndexOfId('aprovar')).MainButton and (Pos('Falta a sua escolha', F.InfoLabel.Caption) > 0) and (F.StepBar.Step(Ord(phApprove)).State = aistepbar.assCurrent), 'pergunta sem sugerir: ' + Card('aprovar'));
  Shot('90_precisa_aprovar');
  { nao precisa: libera e diz quem dispensou; da para voltar atras }
  Press('aprovar', 0);
  Check((F.Doc.DecisionLock = '') and not F.LockButton.Visible and Has('preparar') and (Pos('dispensada por Marcelo', Card('preparar')) > 0), 'dispensada: ' + Card('preparar'));
  Press('preparar', 2); Check((C.EditingLabel <> '') and (F.Doc.DecisionLock <> ''), 'precisa, sim: volta a travar e pergunta quem');
  C.CancelEdit; Pump; Check(Has('quemaprova'), 'sem lista, o cartao continua pedindo quem'); Press('quemaprova', 0);
  Say('Carla Souza (carla@exemplo.com), Bruno Lima');
  Check((Length(F.Doc.Approval.Rules.Approvers) = 2) and Has('pedido') and (Pos('carla@exemplo.com', Card('pedido')) > 0) and (Pos('Todos precisam aprovar', Card('pedido')) > 0), 'quem aprova: ' + Card('pedido'));
  Shot('91_pedido');
  { antes de enviar nao ha resposta; a fala nao libera }
  F.OnDocSaveAs := @Saver.Pick; Press('pedido', 0); F.OnDocSaveAs := nil;
  Check(FileExists(Saver.FileName) and Has('pedido'), 'o Word sai daqui, e nada foi marcado como enviado'); DeleteFile(Saver.FileName);
  Press('pedido', 1); Check((Pos('Peço a sua aprovação da versão 1', Clipboard.AsText) > 0) and (F.Doc.Approval.RequestCount = 0), 'texto copiado: ' + Clipboard.AsText);
  Press('pedido', 2);
  Check(Has('aguarda') and (F.Doc.Approval.RequestCount = 1) and not C.WaitsPerson and F.NextButton.Visible and (Pos('Carla Souza, Bruno Lima', F.Doc.ApprovalLock) > 0), 'esperando: ' + Card('aguarda'));
  Shot('92_aguardando');
  { nada e produzido }
  Check((PJPhase(F.Doc) = phApprove) and not (F.StepBar.Step(Ord(phProduce)).State in [aistepbar.assDone, aistepbar.assCurrent]), 'produzir continua fechado');
  { a folha mostra a mesma espera }
  F.StepBar.OnStep(F.StepBar, Ord(phDocument)); Pump;
  Check(D.Side.Button(daInform).IsVisible and D.Side.Button(daRemind).IsVisible and (Pos('aguardando', LowerCase(D.Side.StateText + D.Side.BodyText)) > 0) and (Pos('Carla Souza', D.Side.ApprovalText) > 0) and (Pos('PA-01', D.Side.ApprovalText) > 0), 'situacao na folha: ' + D.Side.StateText + '/' + D.Side.ApprovalText);
  Shot('93_folha_aguardando');
  D.Side.Button(daRemind).Click; Pump; Check(Pos('Lembrete', Clipboard.AsText) = 1, 'lembrete: ' + Clipboard.AsText);
  { palpite nao vale }
  I := F.Doc.Conversation.Count; Say('acho que a Carla aprovou');
  Check(Has('certeza') and (F.Doc.Approval.AnswerCount = 0) and (F.Doc.DecisionLock <> '') and (F.Doc.Conversation.Count = I + 2) and not F.Asker.Busy, 'palpite vira pergunta, sem IA: ' + Card('certeza'));
  Shot('94_palpite'); Press('certeza', 1); Check(not Has('certeza') and (F.Doc.Approval.AnswerCount = 0) and Has('aguarda'), 'ainda nao: segue esperando');
  { nome de fora }
  Say('o Pedro aprovou'); Check(Has('desconhecido') and (Pos('Pedro', Card('desconhecido')) > 0) and (F.Doc.Approval.AnswerCount = 0), 'quem nao esta na lista: ' + Card('desconhecido'));
  Press('desconhecido', 1); Check(Has('quem') and (Pos('Carla Souza / Bruno Lima', Card('quem')) > 0), 'pergunta quem: ' + Card('quem')); Press('quem', 2);
  Check(Has('aguarda') and (F.Doc.Approval.AnswerCount = 0), 'cancelar nao grava');
  { a resposta, com comprovante }
  Say('a Carla aprovou ontem por whatsapp');
  Check(Has('resposta') and (Pos('Carla Souza aprovou a versão 1, ontem, por mensagem', Card('resposta')) > 0) and (Pos('informado por Marcelo', Card('resposta')) > 0) and (F.Doc.Approval.AnswerCount = 0), 'confere antes de gravar: ' + Card('resposta'));
  Shot('95_registro_assim');
  Arq := GetTempDir(False) + 'comprovante.txt'; with TStringList.Create do try Text := 'ok'; SaveToFile(Arq); finally Free; end;
  Saver.FileName := Arq; C.OnProof := @Saver.Proof; Press('resposta', 2); C.OnProof := nil; Check(Pos('comprovante.txt', Card('resposta')) > 0, 'comprovante: ' + Card('resposta'));
  Press('resposta', 0);
  Check((F.Doc.Approval.AnswerCount = 1) and (F.Doc.Approval.Answers[0].ProofHash <> '') and Has('aguarda') and (Pos('Aguardando a aprovação de Bruno Lima', F.Doc.DecisionLock) > 0), 'falta o Bruno: ' + F.Doc.DecisionLock);
  { recusa pede motivo }
  Say('o Bruno recusou'); Check(Pos('Escrever o motivo', Card('resposta')) > 0, 'sem motivo nao registra: ' + Card('resposta'));
  Press('resposta', 0); Say('O alcance tem de ser 210 mm'); Press('resposta', 0);
  Check(Has('recusa') and (Pos('210 mm', Card('recusa')) > 0) and (F.Doc.DecisionLock <> ''), 'recusa com o motivo: ' + Card('recusa'));
  F.RefreshAll; Shot('96_recusa');
  { salvar e abrir no meio }
  S := ProjectToJSONText(F.Doc); ProjectFromJSONText(F.Doc, S); F.RefreshAll; C.Rebuild; Pump; Check(Has('recusa') and (ProjectToJSONText(F.Doc) = S), 'abre no mesmo ponto');
  { a versao nova pede de novo, com o que mudou }
  PJCorrectItem(F.Doc, 'sizes', 'Alcance de 210 mm', Why); F.Doc.Survey.SwapRequirement('RQ-01', 'Alcance de 210 mm a partir da base', Now); Ready;
  Check(Has('pedido') and (Pos('versão 2', F.Doc.DecisionLock) > 0) and (Pos('O que mudou desde a versão 1', Card('pedido')) > 0), 'versao 2 volta: ' + Card('pedido'));
  Shot('97_versao_2');
  { regras: nada muda antes de Guardar }
  Press('pedido', 3); Press('regras', 2); Press('regras', 3); Check((F.Doc.Approval.Rules.Quorum = 0) and (Pos('Basta um aprovar', Card('regras')) > 0), 'regras em rascunho: ' + Card('regras'));
  Press('regras', 5); Say('x'); Check(C.EditingLabel <> '', 'prazo pede numero'); Say('3'); Shot('98_regras'); Press('regras', 0);
  Check((F.Doc.Approval.Rules.Quorum = 1) and (F.Doc.Approval.Rules.Days = 3) and Has('pedido'), 'regras guardadas');
  Press('pedido', 2);
  { a pergunta do painel, sem escrever nada }
  F.StepBar.OnStep(F.StepBar, Ord(phDocument)); Pump; D.Side.Button(daInform).Click; Pump;
  Press('quem', 1); Press('oque', 0); Press('resposta', 0);
  Check((F.Doc.DecisionLock = '') and Has('preparar') and (Pos('Versão 2 aprovada: Bruno Lima, informado por Marcelo', Card('preparar')) > 0) and not F.LockButton.Visible, 'aprovada, e diz de que forma: ' + Card('preparar'));
  Shot('99_aprovada');
  F.StepBar.OnStep(F.StepBar, Ord(phDocument)); Pump; Check(Pos('informado por Marcelo', D.Side.StateText) > 0, 'a etiqueta diz a forma: ' + D.Side.StateText);
  Shot('99b_folha_aprovada');
  { desfazer nao mexe em quem aprovou }
  F.Doc.Undo; F.Doc.Redo; Check((F.Doc.Approval.AnswerCount = 3) and (F.Doc.DecisionLock = ''), 'desfazer nao apaga a resposta');
  F.ShowChat; C.Rebuild; Pump; Press('preparar', 0); Check(F.Gantt.IsVisible or F.Asker.Busy, 'preparar leva as tarefas');
  { no Tradicional nada disto aparece }
  F.NewProject; Pump; Check((F.Doc.ApprovalLock = '') and not Has('aprovar') and (Trim(D.Side.ApprovalText) = ''), 'tradicional nao pergunta nada');
  DeleteFile(Arq); Saver.Free;
end;

procedure TestDecisions;
var N: Integer; Why: string; Op: TAIFeasibilityOpinion;
begin
  F.LoadExample; F.Doc.Mode := pmAssisted; FillSurvey;
  Op := Default(TAIFeasibilityOpinion); Op.Verdict := afvViable; Op.Reasons := 'x'; Op.AssessedBy := 'M'; Op.AcceptedBy := 'M';
  F.Doc.AddFeasibility(Op, Why);
  F.SelectTask('T-0002'); F.ShowStep(5); Pump;
  AnswerDecision(0);
  Check((F.Doc.Decisions.Count = 1) and (F.Doc.Decisions[0].Ref = 'T-0002'), 'duvida ligada a tarefa selecionada');
  Check(F.Doc.Decisions[0].Question = 'Qual a temperatura máxima da carcaça?', 'acentos preservados');
  Check(F.DecisionList.Items.Count = 1, 'duvida aparece na lista');
  Check(F.NextButton.Visible and (Pos('Falta a sua escolha', F.InfoLabel.Caption) > 0), 'rodape diz que parou: ' + F.InfoLabel.Caption);
  Shot('12_parado');
  F.DecisionList.ItemIndex := 0;
  AnswerDecision(1);
  Check((F.Doc.Decisions.OpenCount = 0) and (F.Doc.Reviews.ActiveIndex = 0), 'resposta abre a revisao');
  F.DecisionList.ItemIndex := 0; F.DecisionList.OnClick(nil);
  Check(Pos('60 °C', F.DecisionMemo.Text) > 0, 'resposta visivel na lista: ' + F.DecisionMemo.Text);
  F.DecisionGo(nil); Pump;
  Check((F.Chat.Parent <> F.RightPanel) and (F.Chat.View.IndexOfId('resp-D-0001') >= 0), 'duplo clique leva ao ponto da conversa');
  F.ShowStep(5); F.ChatTab := False; F.ShowView(F.CurrentView); Pump;
  Check(not F.DecisionResolveButton.Enabled, 'resolvida nao pode ser respondida de novo');
  N := Length(PJReviewPending(F.Doc));
  F.ReviewCheckButton.Click; Pump;
  Check(F.ReviewPanel.IsVisible and (F.ReviewPanel.Current = PJReviewPending(F.Doc)[0]), 'o botao da etapa 6 abre a revisao no centro');
  F.ReviewPanel.Button(raNone).Click; Pump; F.Chat.Input.Text := 'Não depende da temperatura'; F.Chat.Send; Pump;
  Check(Length(PJReviewPending(F.Doc)) = N - 1, 'sem IA, a pessoa diz por que nao muda: ' + F.StatusText);
  F.ShowStep(5); F.ChatTab := False; F.ShowView(F.CurrentView); Pump;
  Check(F.ReviewSnapshotButton.Enabled and (Pos('Revisão A', F.ReviewCombo.Text) = 1), 'versao anterior oferecida: ' + F.ReviewCombo.Text);
  Check(not F.ReviewApproveButton.Enabled, 'aprovar apagado enquanto falta conferir');
  F.PagesScrollForTest(5);
  Shot('14_revisao');
  while Length(PJReviewPending(F.Doc)) > 0 do
    if not PJReviewCheck(F.Doc, PJReviewPending(F.Doc)[0], ariNone, 'conferida', Why) then Break;
  F.RefreshAll; Pump;
  Check(F.ReviewApproveButton.Enabled and not F.ReviewCheckButton.Enabled, 'tudo conferido acende o aprovar');
  F.Doc.Author := 'Marcelo'; F.ReviewApproveButton.Click; Pump;
  Check(F.Doc.DecisionLock = F.Doc.DocumentLock, 'depois da revisao, so falta a documentacao'); Document;
  Check((F.Doc.DecisionLock = '') and (F.Doc.Revision = 'B'), 'aprovacao libera na revisao B: ' + F.StatusText);
  { no manual, as janelas da etapa 6 continuam }
  F.LoadExample; F.SelectTask('T-0002'); F.ShowStep(5); Pump;
  AnswerDecision(0);
  Check((F.Doc.Decisions.Count = 1) and (F.Doc.Decisions[0].Origin = 'Marcelo') and not F.LockButton.Visible, 'manual: duvida pela janela, sem parar');
  F.DecisionList.ItemIndex := 0;
  AnswerDecision(1);
  Check(Pos('Ficha do PETG', F.DecisionMemo.Text) > 0, 'manual: resposta e evidencia');
end;

type
  { a tela Mudar..., respondida pelo teste }
  TChanger = class
    Seen: string;
    Bad: Boolean;
    function Edit(var AItem: TAIReviewItem; const AError: string): Boolean;
  end;

function TChanger.Edit(var AItem: TAIReviewItem; const AError: string): Boolean;
var D: TPJRepactDialog;
begin
  D := TPJRepactDialog.CreateFor(F, F.Doc, AItem, AError);
  try
    D.Show; Pump;
    Seen := D.Grid.Cells[1, D.RowOf('spec', 'Largura')] + '|' + D.Grid.Cells[2, D.RowOf('spec', 'Largura')];
    D.Note.Text := ''; D.SaveButton.Click; Bad := (D.ModalResult = mrNone) and (D.ErrorLabel.Caption <> '');
    D.Note.Text := 'Folga de 1 mm para colar.'; D.Grid.Cells[2, D.RowOf('spec', 'Largura')] := '21 mm';
    if ShotPrefix <> '' then Shot('105_mudar');
    AItem := D.Collect; Result := True;
  finally D.Free; end;
end;

procedure TestReview;
var R: TPJReviewPanel; K, N: Integer; S: string; Ch: TChanger; Op: TAIFeasibilityOpinion;

  function Card: string;
  begin
    F.Chat.Rebuild; K := F.Chat.View.IndexOfId('revisao');
    if K < 0 then Exit('');
    Result := F.Chat.View.Item(K).Title + LineEnding + F.Chat.View.Item(K).Text; N := Length(F.Chat.View.Item(K).Buttons);
  end;

  procedure Key(AKey: Word);
  begin
    R.Table.Press(AKey, []); Pump;
  end;

  function Now_: string;
  var I: Integer;
  begin
    Result := '';
    for I := 0 to R.RowCount - 1 do if R.Row(I).Kind = rkNow then Result := R.RowText(I);
  end;

  function Fit: Boolean;
  var A: TPJReviewAct; B: TPJReviewSideAct;
  begin
    Result := True;
    for A := Low(A) to High(A) do
      if R.Button(A).IsVisible and ((PJButtonNeeds(R.Button(A), False) > R.Button(A).Width + 10) or (R.Button(A).Left + R.Button(A).Width > R.Table.Width) or (R.Button(A).Top + R.Button(A).Height > R.Table.NowBottom)) then Result := False;
    for B := Low(B) to High(B) do
      if R.Side.Button(B).IsVisible and (PJButtonNeeds(R.Side.Button(B), False) > R.Side.Button(B).Width + 10) then Result := False;
  end;

begin
  R := F.ReviewPanel; Ch := TChanger.Create;
  F.Doc.Modified := False; F.NewProject(pmAssisted); BuildServoArm(F.Doc); FillSurvey;
  Op := Default(TAIFeasibilityOpinion); Op.Verdict := afvViable; Op.Reasons := 'x'; Op.AssessedBy := 'M'; Op.AcceptedBy := 'M'; F.Doc.AddFeasibility(Op, S);
  AnswerServo(F.Doc); F.RefreshAll; F.ShowChat; Pump;
  Check((Pos('São 9 atividades', Card) > 0) and (N = 2), 'antes de propor: ' + Card); Shot('100_revisao_comeco');
  ProposeServo(F.Doc); F.RefreshAll; Pump;
  Check(Pos('Isso atinge 3 de 9 atividades. Vamos conferir?', Card) > 0, 'cartao diz quantas: ' + Card); Shot('101_revisao_cartao');
  F.Chat.View.PressButton(K, 0); Pump;
  Check(R.IsVisible and R.Side.IsVisible and not F.Gantt.IsVisible and (R.RowCount = 9) and (R.Current = 'T-0001'), 'abre no centro');
  Check((R.Button(raAccept).Caption = 'Conferi') and Fit, 'a que nao muda so se confere: ' + Now_); Shot('102_revisao_primeira');
  { tarefa nao muda por fora }
  S := F.Doc[3].Name; F.SelectTask('T-0004'); K := F.Doc.Count; F.InsertClickForTest; F.IndentClickForTest; F.TName.Text := 'x'; F.TaskApplyForTest; Pump;
  Check((F.Doc.Count = K) and (F.Doc[3].Name = S) and (Pos('revisão aberta', F.StatusText) > 0), 'tarefa nao muda por fora da revisao: ' + F.StatusText);
  R.Open; Pump;
  R.Button(raAccept).Click; Pump;
  Check((R.Current = 'T-0002') and (Pos('Faltam 8', F.StatusText) > 0), 'passa para a proxima: ' + F.StatusText);
  Check((Pos('~12,4~ *14,4 mm*', Now_) > 0) and (Pos('~4h~ *5h*', Now_) > 0), 'antes riscado, depois em negrito: ' + Now_);
  Shot('103_revisao_ajuste'); R.Button(raAccept).Click; Pump;
  Check((R.Current = 'T-0003') and (F.Doc.FindTask('T-0002').TechValue('Alojamento') = '12,4'), 'o projeto ainda nao mudou');
  Check(not R.Button(raAccept).Visible and R.Button(raProject).Visible and R.Button(raOther).Visible and Fit, 'pronta e paga: pergunta quem paga: ' + Now_); Shot('104_revisao_quem_paga');
  Key(VK_RETURN); Check(R.Current = 'T-0003', 'Enter nao escolhe quem paga');
  { discordar: o motivo, e depois a escolha }
  R.Button(raDisagree).Click; Pump; Check(F.Chat.IsVisible and R.IsVisible, 'o motivo se escreve ao lado');
  F.Chat.Input.Text := 'A antiga ainda serve.'; F.Chat.Send; Pump;
  Check((R.Current = 'T-0003') and R.Button(raKeep).Visible and not R.Button(raRedo).Visible and (Pos('A antiga ainda serve', Now_) > 0) and Fit, 'sem IA: deixar ou mudar: ' + Now_); Shot('106_revisao_discordo');
  { mudar }
  R.OnEdit := @Ch.Edit; R.Button(raChange).Click; Pump;
  Check(Ch.Bad and (Ch.Seen = '18 mm|20 mm'), 'mostra hoje e a proposta: ' + Ch.Seen);
  Check((R.Current = 'T-0003') and (Pos('*21 mm*', Now_) > 0) and R.Button(raProject).Visible, 'mudada, falta quem paga: ' + F.StatusText);
  R.Button(raProject).Click; Pump;
  Check((R.Current = 'T-0004') and (Pos('*21 mm*', R.RowText(2)) > 0) and (Pos('mudada', R.RowText(2)) > 0), 'mudada pela pessoa: ' + R.RowText(2));
  { voltar uma, pela seta }
  R.Table.SetFocus; Key(VK_UP); Check(R.Current = 'T-0003', 'seta para cima volta: ' + R.Current);
  Check(Pos('21 mm', Now_) > 0, 'e guarda o que foi decidido: ' + Now_);
  R.Button(raProject).Click; Pump; Key(VK_RETURN); Check(R.Current = 'T-0005', 'Enter aceita');
  { as que nao mudam, juntas, cada motivo a vista; depois de voltar, uma por uma }
  Check((R.Current = 'T-0005') and R.Button(raAccept).Visible, 'depois de voltar, uma por uma');
  R.ProjectOpened; Pump;
  Check(R.Button(raSame).Visible and (R.Button(raSame).Caption = 'Conferi as 5') and (Pos('mesma', Now_) > 0) and (Pos('conector', Now_) > 0), 'cinco seguidas, com os motivos: ' + Now_); Shot('107_revisao_juntas');
  { duvida nova no meio }
  F.Doc.AddDecision('O parafuso serve?', 'Marcelo', 'T-0005', S); F.RefreshAll; Pump;
  Check(not R.Button(raSame).Visible and not R.Side.Button(sdApprove).Visible and (Pos('recomeça', R.Side.BodyText) > 0), 'duvida nova para: ' + R.Side.BodyText);
  F.Doc.ResolveDecision(F.Doc.Decisions[1].Id, 'Serve', '', 'Marcelo', S); F.RefreshAll; Pump;
  Check((R.Current = 'T-0001') and (Pos('você tinha aceitado', Now_) > 0) and (Pos('O parafuso serve?', R.QuestionText) > 0), 'recomeca com o que ja foi decidido: ' + Now_); Shot('108_revisao_recomeca');
  while R.Current <> '' do
  begin
    S := R.Current;
    { as que nao tinham sido decididas pedem proposta nova: a resposta mudou }
    if R.Button(raNone).Visible then begin ProposeServo(F.Doc); F.RefreshAll; Pump; end;
    if R.Button(raSame).Visible then R.Button(raSame).Click else if R.Button(raAccept).Visible then R.Button(raAccept).Click else R.Button(raProject).Click;
    Pump; if R.Current = S then Break;
  end;
  Check((R.Current = '') and R.Side.Button(sdApprove).Enabled and (Pos('15/01/2029', R.Side.CellText(1, 1)) > 0) and (R.Side.CellText(3, 2) = '1'), 'terminada: ' + R.Side.CellText(1, 1) + ' ' + R.Side.CellText(1, 2) + ' ' + R.Side.CellText(2, 2) + F.StatusText);
  Shot('109_revisao_pronta'); F.SetBounds(0, 0, PJPx(1024), PJPx(700)); Pump; Shot('110_revisao_1024'); F.SetBounds(0, 0, PJPx(1360), PJPx(860));
  F.ShowChat; Pump; Check((Pos('Tudo conferido', Card) > 0) and (Pos('Custo: de', Card) > 0), 'cartao com antes e depois: ' + Card); Shot('111_revisao_cartao_pronta');
  F.Chat.View.PressButton(K, 0); Pump;
  Check((F.Doc.Reviews.ActiveIndex < 0) and (F.Doc.FindTask('T-0002').TechValue('Alojamento') = '14,4') and (F.Doc.FindTask('T-0003').TechValue('Largura') = '21'), 'aprovar aplica: ' + F.StatusText);
  Check((F.Doc.FindTask('T-0003').State = tsOutdated) and (Pos('Continuo de onde parei: T-0003', Card) > 0) and F.Chat.IsVisible, 'diz de onde continua: ' + Card); Shot('112_revisao_aprovada');
  F.Doc.Undo; Check(F.Doc.Reviews.ActiveIndex >= 0, 'um desfazer volta tudo'); F.Doc.Redo;
  F.Doc.Modified := False; F.NewProject(pmManual); Pump; Check(not R.IsVisible and not R.Side.IsVisible, 'Tradicional nao mostra a revisao');
  R.OnEdit := nil; Ch.Free;
end;

procedure TestLayout;
begin
  F.SetBounds(0, 0, PJPx(1024), PJPx(768));
  Pump;
  Check(F.Width >= 1000, 'janela aceita 1024 x 768');
  Check((F.OpenToolButton.Left + F.OpenToolButton.Width <= F.FooterPanel.ClientWidth) and
    (F.ValidateButton.Left > F.StatusLabel.Left), 'botoes do rodape visiveis em 1024 x 768');
  Check(F.Pages.Width = PJPx(336), 'painel de propriedades com 336 px');
  Check(F.Gantt.Width > 300, Format('area central utilizavel: %d px', [F.Gantt.Width]));
  Shot('05_1024');
end;

{ nenhum botao com o texto cortado, em todas as etapas, em tres janelas (a ultima e a minima) }
type
  { no lugar do MultiCAD: o teste manda no tempo }
  TAgentHost = class
    A: TFakeAgent;
    Exe, Err, ATask: string;
    Follow: Boolean;               // outra tarefa abre outro agente
    function Program_(T: TPJTask): string;
    function Launch(T: TPJTask; const AArtifact: string; out AErr: string): Boolean;
  end;

function TAgentHost.Program_(T: TPJTask): string;
begin
  Result := Exe;
end;

function TAgentHost.Launch(T: TPJTask; const AArtifact: string; out AErr: string): Boolean;
begin
  AErr := Err; Result := Err = '';
  if Result and (A <> nil) and Follow and (ATask <> T.Id) then FreeAndNil(A);
  if Result and (A = nil) then begin A := TFakeAgent.Create(AArtifact, T.Id); ATask := T.Id; end;
end;

{ a imagem que o agente entrega }
procedure DrawPlate(const AFile: string);
var B: TBitmap; P: TPortableNetworkGraphic; I: Integer;
begin
  B := TBitmap.Create; P := TPortableNetworkGraphic.Create;
  try
    B.SetSize(400, 260); B.Canvas.Brush.Color := $00F4F0EC; B.Canvas.FillRect(0, 0, 400, 260);
    B.Canvas.Brush.Color := $00C8A878; B.Canvas.Rectangle(50, 40, 350, 220); B.Canvas.Brush.Color := $00F4F0EC;
    for I := 0 to 3 do B.Canvas.Ellipse(74 + 240 * (I mod 2), 64 + 120 * (I div 2), 86 + 240 * (I mod 2), 76 + 120 * (I div 2));
    P.Assign(B); P.SaveToFile(AFile);
  finally P.Free; B.Free; end;
end;

procedure TestAgents;
var H: TAgentHost; Base, Id, Why: string; Launch: TPJLaunchAgent; Prog: TPJAgentProgram; Parts: TAISheetParts; J: TPJAgentJob; K: Integer; L: TStringList; Ok: Boolean;

  { cartao cujo id comeca assim }
  function Card(const AId: string): string;
  var I: Integer; B: string;
  begin
    F.Chat.Rebuild; K := -1; Result := '';
    for I := 0 to F.Chat.View.Count - 1 do if Pos(AId, F.Chat.View.Item(I).Id) = 1 then K := I;
    if K < 0 then Exit;
    with F.Chat.View.Item(K) do
    begin
      Result := Badge + ' | ' + Title + ' | ' + Text + ' | ' + Detail + ' | ' + Link;
      for B in Rows do Result := Result + ' | ' + StringReplace(B, #9, ' ; ', [rfReplaceAll]);
      for B in Buttons do Result := Result + ' [' + B + ']';
    end;
  end;

  procedure Press(const AId, ACaption: string);
  var I: Integer;
  begin
    if Card(AId) = '' then begin Check(False, 'sem o cartao ' + AId); Exit; end;
    for I := 0 to High(F.Chat.View.Item(K).Buttons) do
      if F.Chat.View.Item(K).Buttons[I] = ACaption then begin F.Chat.View.PressButton(K, I); Pump; Exit; end;
    Check(False, 'sem o botao ' + ACaption + ': ' + Card(AId));
  end;

  procedure Run(N: Integer);
  begin
    while N > 0 do begin H.A.Tick; F.Agents.Look; Dec(N); end;
    Pump;
  end;

  procedure Show_(const AId, AShot: string);
  begin
    Card(AId); if K >= 0 then F.Chat.View.ScrollToItem(K); Pump; Shot(AShot);
  end;

  { segunda peca, com a ficha liberada }
  procedure AddLid;
  begin
  F.Doc.AddTask('', tkPart, 'Tampa', 'Tampa com quatro furos');
  Parts := PJSheetParts(F.Doc.FindTask('T-0001'));
  { as listas sao da T-0001: copiar antes de mudar }
  Parts[aspSpec].Items := Copy(Parts[aspSpec].Items); Parts[aspProcedure].Items := Copy(Parts[aspProcedure].Items); Parts[aspAcceptance].Items := Copy(Parts[aspAcceptance].Items);
  Parts[aspContext].Text := 'A tampa fecha a caixa do motor por cima.'; Parts[aspPurpose].Text := 'Impede que entre poeira no motor.'; Parts[aspRisks].Text := 'A tampa empena se for impressa em pé.'; Parts[aspLimits].Text := 'Não passar da borda da caixa.'; Parts[aspAsk].Text := 'Se a caixa mudar.';
  Parts[aspSpec].Items[0].Value := '90'; Parts[aspProcedure].Items[0].Text := 'Desenhar o contorno da tampa e extrudar.'; Parts[aspAcceptance].Items[0].Text := 'Comprimento de 90 mm, com tolerância de 0,3 mm';
  Check(PJSetSheet(F.Doc, F.Doc.FindTask('T-0003'), Parts, 'IA', Why), 'segunda ficha: ' + Why); PJSheetRead(F.Doc, F.Doc.FindTask('T-0003'), nil, 'IA');
  Check(PJReleaseSheet(F.Doc, F.Doc.FindTask('T-0003'), 'Marcelo', Why), 'liberada: ' + Why);
  end;

begin
  { sempre uma pasta nova: o numero do processo se repete, e as mensagens de um teste antigo contam }
  K := 0;
  repeat
    Inc(K); Base := IncludeTrailingPathDelimiter(GetTempDir) + 'mp_ui_agente_' + IntToStr(GetProcessID) + '_' + IntToStr(K) + DirectorySeparator;
  until not DirectoryExists(Base);
  ForceDirectories(Base + 'pecas'); DrawPlate(Base + 'pecas' + DirectorySeparator + 'placa.png');
  H := TAgentHost.Create; H.Exe := Base + 'multicad_antigo'; L := TStringList.Create;
  L.Text := 'um programa sem agente'; L.SaveToFile(Base + 'multicad_antigo');
  L.Text := 'um programa com ' + SUITE_AGENT_FORMAT; L.SaveToFile(Base + 'multicad_novo'); L.Free;
  Prog := F.Agents.OnProgram; Launch := F.Agents.Desk.OnLaunch;
  F.Doc.Modified := False; F.NewProject(pmAssisted); BuildPlate(F.Doc); SaveProjectFile(F.Doc, Base + 'suporte.mproj'); F.Doc.Modified := False;
  F.Agents.OnProgram := @H.Program_; F.Agents.Desk.OnLaunch := @H.Launch;
  F.OpenFile(Base + 'suporte.mproj'); F.ShowChat; F.Agents.Timer.Interval := 600000; Pump;
  Check((Pos('ainda não trabalha sozinho', Card('ago-')) > 0) and (Pos('Abrir no MultiCAD', Card('ago-')) > 0), 'versao antiga: ' + Card('ago-'));
  Check(Pos('[Abrir no MultiCAD]', Card('ago-')) > 0, 'e o botao abre a ferramenta'); Show_('ago-', '120_agente_antigo');
  H.Exe := ''; Check(Pos('não está instalado', Card('ago-')) > 0, 'sem o programa: ' + Card('ago-'));
  H.Exe := Base + 'multicad_novo';
  Check((Pos('O MultiCAD pode fazer a T-0001 Placa.', Card('ago-')) > 0) and (Pos('[Pedir ao MultiCAD] [Fazer eu mesmo]', Card('ago-')) > 0), 'oferta: ' + Card('ago-')); Show_('ago-', '121_agente_oferta');
  Press('ago-', 'Pedir ao MultiCAD');
  Check((F.Agents.Desk.Count = 1) and F.Agents.Timer.Enabled and (H.A <> nil), 'pedido feito: ' + F.StatusText);
  if H.A = nil then Exit;
  J := F.Agents.Desk[0];
  Check((Pos('Abrindo o MultiCAD', Card('ag-')) > 0) and (Card('ago-') = ''), 'abrindo: ' + Card('ag-'));
  H.A.Picture := 'placa.png'; H.A.AskAt := 5; H.A.Subject := 'Raio dos cantos externos'; H.A.Question := 'Qual é o raio dos cantos externos?';
  Run(4); Check(Pos('Passo 4 de 7: corte', Card('ag-')) > 0, 'andamento: ' + Card('ag-')); Show_('ag-', '122_agente_andamento');
  Run(1);
  Check((Pos('Já estava no projeto (RQ-02): **3 mm**', Card('agn-')) > 0) and (Pos('Corrigir', Card('agn-')) > 0) and (F.Doc.DecisionLock = ''), 'resposta do projeto: ' + Card('agn-')); Show_('agn-', '123_agente_resposta');
  { parar pergunta antes }
  Press('ag-', 'Parar'); Check((J.State = jsWorking) and (Pos('está no passo 4. O que ele fez até agora fica guardado.', Card('ag-')) > 0), 'parar avisa: ' + Card('ag-')); Show_('ag-', '124_agente_parar');
  Press('ag-', 'Deixar continuar'); Check(Pos('Passo 4 de 7', Card('ag-')) > 0, 'continua: ' + Card('ag-'));
  Press('ag-', 'Parar'); Press('ag-', 'Parar mesmo'); Check((J.State = jsStopped) and (Pos('parou no passo 4 de 7', Card('ag-')) > 0) and (Pos('Parado por você.', Card('ag-')) > 0), 'parou: ' + Card('ag-'));
  Show_('ag-', '125_agente_parado');
  { a pergunta que so a pessoa responde }
  H.A.AskAt := 3; H.A.Subject := 'Raio dos cantos internos'; H.A.Question := 'Qual é o raio dos cantos internos?';
  Press('ag-', 'Pedir de novo'); Run(3);
  Check((Pos('MultiCAD, T-0001, parado', Card('duvida')) > 0) and (Pos('Sem isso não fecho o contorno.', Card('duvida')) > 0) and (Pos('[2 mm] [5 mm]', Card('duvida')) > 0) and (Card('ag-') = ''), 'pergunta: ' + Card('duvida'));
  Check(Pos('Parado na T-0001', F.StatusText) > 0, 'rodape diz por que parou: ' + F.StatusText); Show_('duvida', '126_agente_pergunta');
  Press('duvida', '2 mm'); F.Agents.Look;
  Check((J.State = jsAnswered) and (Pos('assim que a revisão for aprovada', Card('ag-')) > 0), 'respondida, ainda nao liberada: ' + Card('ag-')); Show_('ag-', '127_agente_respondida');
  ApprovePlate(F.Doc); F.RefreshAll; F.Agents.Look; Run(7);
  Check((J.State = jsAccepted) and J.Auto and (F.Doc.FindTask('T-0001').State = tsDone) and (H.A.LastAnswer = '2 mm') and (Pos('T-0001 Placa pronta: a tarefa fechou sozinha.', Card('ag-')) > 0) and (Pos('Raio dos cantos internos ; 2 mm ; 2 mm ; certo', Card('ag-')) > 0) and (Pos('[Pedir ajuste…] [Abrir no MultiCAD]', Card('ag-')) > 0) and (Pos('Aceitar', Card('ag-')) = 0),
    'tudo certo, fechou sozinha: ' + Card('ag-'));
  Check(Pos('T-0001 Placa pronta', F.StatusText) = 1, 'rodape acompanha: ' + F.StatusText);
  Check(Length(F.Chat.View.Item(K).Images) = 1, 'com a imagem'); Show_('ag-', '128_agente_pronta');
  { ajuste, e volta diferente do pedido }
  Press('ag-', 'Pedir ajuste…'); Check(F.Chat.Input.Focused or F.Chat.Input.IsVisible, 'campo aberto para o ajuste');
  F.Chat.Input.Text := 'Arredonde as bordas'; F.Chat.Send; Pump;
  H.A.AskAt := 0; H.A.Wrong := 'Largura'; H.A.Difference := 'Filete de 2 mm não coube no canto do furo'; Run(8);
  Check((H.A.LastAdjust = 'Arredonde as bordas') and (Pos('diferente do pedido', Card('ag-')) > 0) and (Pos('✗ Largura: pedido 60 mm', Card('ag-')) > 0) and (Pos('Filete de 2 mm', Card('ag-')) > 0) and (Pos('; FORA', Card('ag-')) > 0) and
    (Pos('[Pedir ajuste…] [Aceitar assim mesmo…]', Card('ag-')) > 0), 'fora do pedido, escrito: ' + Card('ag-')); Show_('ag-', '129_agente_fora');
  Press('ag-', 'Aceitar assim mesmo…'); F.Chat.Input.Text := 'Cabe na bancada'; F.Chat.Send; Pump;
  Check((J.State = jsAccepted) and (F.Doc.FindTask('T-0001').State = tsReview) and (Pos('aceita. Falta conferir', Card('ag-')) > 0), 'aceita com motivo: ' + Card('ag-') + ' ' + F.StatusText); Show_('ag-', '130_agente_aceita');
  F.Doc.Undo; F.RefreshAll; F.Agents.Look; Check(J.State = jsDone, 'desfazer volta a esperar');
  { arquivo mexido depois: nao da para aceitar }
  H.A.BadHash := True; H.A.Wrong := ''; H.A.Difference := '';
  Press('ag-', 'Pedir ajuste…'); F.Chat.Input.Text := 'De novo'; F.Chat.Send; Pump; Run(8);
  Check((Pos('o arquivo não confere', Card('ag-')) > 0) and (Pos('Aceitar', Card('ag-')) = 0), 'nao confere: ' + Card('ag-')); Show_('ag-', '131_agente_nao_confere');
  { fechou no meio }
  Press('ag-', 'Pedir de novo'); Run(3); H.A.Close; F.Agents.Look;
  Check((Pos('fechou no passo 3 de 7', Card('ag-')) > 0) and (Pos('[Continuar] [Recomeçar] [Fazer eu mesmo]', Card('ag-')) > 0), 'fechou: ' + Card('ag-')); Show_('ag-', '132_agente_fechou');
  { estreito }
  F.SetBounds(0, 0, PJPx(1024), PJPx(700)); Pump; Show_('ag-', '133_agente_1024'); F.SetBounds(0, 0, PJPx(1360), PJPx(860)); Pump;
  F.Agents.ReadOnly := True; F.Chat.ReadOnlyReason := 'so leitura'; Check(Pos('[', Card('ag-')) = 0, 'so leitura nao tem botao: ' + Card('ag-')); F.Chat.ReadOnlyReason := ''; F.Agents.ReadOnly := False;
  { dois ao mesmo tempo: um quadro so }
  AddLid;
  Press('ag-', 'Recomeçar'); Press('ago-', 'Pedir ao MultiCAD'); Run(2);
  Check((Pos('Trabalhando agora', Card('ag-')) > 0) and (Pos('T-0001 Placa ; MultiCAD ; ', Card('ag-')) > 0) and (Pos('T-0003 Tampa ; MultiCAD ; abrindo', Card('ag-')) > 0) and (Pos('[Parar a T-0001] [Parar a T-0003]', Card('ag-')) > 0), 'quadro dos dois: ' + Card('ag-') + ' ' + F.StatusText);
  Show_('ag-', '134_agente_quadro');
  Press('ag-', 'Parar a T-0003'); Press('ag-T-0003', 'Parar mesmo'); Check((F.Agents.Desk.Find('T-0003').State = jsStopped) and F.Agents.Desk.Find('T-0001').Busy, 'para so aquele');
  { fechou uma, a proxima da lista comeca sem clique; so com tudo fechado o projeto termina }
  FreeAndNil(H.A); H.Follow := True; ForceDirectories(Base + 'fila'); F.Doc.Modified := False; F.NewProject(pmAssisted); BuildPlate(F.Doc); AddLid;
  SaveProjectFile(F.Doc, Base + 'fila' + DirectorySeparator + 'fila.mproj'); F.OpenFile(Base + 'fila' + DirectorySeparator + 'fila.mproj'); F.ShowChat; Pump;
  Check(F.Agents.Desk.CannotStart(F.Doc.FindTask('T-0001')) = '', 'a T-0001 pode comecar: ' + F.Agents.Desk.CannotStart(F.Doc.FindTask('T-0001')));
  Press('ago-', 'Pedir ao MultiCAD'); Run(7);
  Check((F.Doc.FindTask('T-0001').State = tsDone) and (H.ATask = 'T-0003') and (F.Agents.Desk.Find('T-0003') <> nil), 'fecha a T-0001 e abre a T-0003: ' + F.StatusText);
  Check((Pos('T-0001 Placa pronta', F.StatusText) = 1) and (Pos('T-0003', F.StatusText) > 0), 'o rodape conta as duas: ' + F.StatusText); Run(2);
  Show_('ag-T-0003', '137_proxima_sozinha');
  H.A.Wrong := 'Largura'; Run(7);
  Check((F.Agents.Desk.Find('T-0003').State = jsDone) and (F.Doc.FindTask('T-0003').State = tsInProgress) and (Pos('Aceitar assim mesmo', Card('ag-T-0003')) > 0), 'medida errada fica aberta e chama: ' + Card('ag-T-0003')); Show_('ag-T-0003', '138_nao_fechou');
  F.Doc.Modified := False; F.NewProject(pmManual); Pump; Check((Card('ag') = '') and not F.Agents.Timer.Enabled, 'Tradicional nao mostra nem olha pasta');
  { Tradicional: botao direito na tarefa, e o andamento numa janela }
  FreeAndNil(H.A); BuildPlate(F.Doc); F.Doc.Mode := pmManual; SaveProjectFile(F.Doc, Base + 'comum.mproj'); F.Doc.Modified := False; F.OpenFile(Base + 'comum.mproj'); F.ShowStep(1); Pump;
  F.TaskMenu.Tag := 1; Ok := False; F.SelectTask('T-0002'); F.SelectTask('T-0001');
  F.TaskContext(F.Gantt, Point(20, (F.Gantt.BarRect(F.Gantt.IndexOfId('T-0001')).Top + F.Gantt.BarRect(F.Gantt.IndexOfId('T-0001')).Bottom) div 2), Ok);
  Check(Ok and (F.TaskMenu.Items.Count >= 4) and (F.TaskMenu.Items[0].Caption = 'Gerar com IA') and F.TaskMenu.Items[0].Enabled, 'menu da tarefa do MultiCAD: ' + F.TaskMenu.Items[0].Caption + ' ' + F.TaskMenu.Items[1].Caption);
  F.TaskMenu.Items[0].Click; Pump;
  Check((H.A <> nil) and (F.AgentWindow <> nil) and F.AgentWindow.Visible and (F.AgentWindow.View.Count = 1), 'abre o andamento: ' + F.StatusText);
  if (H.A = nil) or (F.AgentWindow = nil) then Exit;
  H.A.Script := 'T-0001_placa.mcscript'; H.A.WaitFor := 'Falta permitir o envio da ficha'; Run(2);
  Check((Pos('espera você na janela dele', F.AgentWindow.View.Item(0).Title) > 0) and (Pos('Falta permitir', F.AgentWindow.View.Item(0).Text) > 0), 'diz que espera a pessoa: ' + F.AgentWindow.View.Item(0).Title);
  H.A.WaitFor := ''; Run(4);
  Check((Pos('Passo 4 de 7: corte', F.AgentWindow.View.Item(0).Text) > 0) and (Pos('Peça feita por script', F.AgentWindow.View.Item(0).Detail) > 0) and (F.AgentWindow.View.Item(0).Link = ''), 'cada passo aparece: ' + F.AgentWindow.View.Item(0).Text + F.AgentWindow.View.Item(0).Link);
  F.AgentWindow.BringToFront; Shot('135_andamento');
  F.TaskContext(F.Gantt, Point(-1, -1), Ok); Check(not F.TaskMenu.Items[0].Enabled and (Pos('já está fazendo', F.TaskMenu.Items[1].Caption) > 0), 'trabalhando, o menu diz por que nao: ' + F.TaskMenu.Items[1].Caption);
  { oito linhas cabem; a nona esconde a primeira, e o link mostra tudo }
  Run(1); Check((F.AgentWindow.View.Item(0).Link = 'Ver o registro inteiro') and (Pos('Pedido enviado', F.AgentWindow.View.Item(0).Text) = 0) and (Pos('Passo 5 de 7', F.AgentWindow.View.Item(0).Text) > 0), 'registro longo mostra o fim: ' + F.AgentWindow.View.Item(0).Text);
  Run(3); Check((F.Doc.FindTask('T-0001').State = tsDone) and (Pos('T-0001 Placa pronta: a tarefa fechou sozinha.', F.AgentWindow.View.Item(0).Title) > 0) and (F.Doc.FindTask('T-0001').Artifact.Script <> ''), 'pronta, com o script na tarefa: ' + F.AgentWindow.View.Item(0).Title);
  F.AgentWindow.BringToFront; Shot('136_andamento_pronto');
  F.TaskContext(F.Gantt, Point(-1, -1), Ok);
  Check((F.TaskMenu.Items[0].Caption = 'Gerar de novo com IA') and F.TaskMenu.Items[0].Enabled and (F.TaskMenu.Items[2].Caption = 'Ver o script'), 'e da para gerar de novo: ' + F.TaskMenu.Items[2].Caption);
  F.TaskMenu.Items[0].Click; Run(1); Check((F.Agents.Desk.Find('T-0001').State = jsWorking) and (H.A.Runs = 2), 'refazendo');
  Run(8); Check((F.Doc.FindTask('T-0001').State = tsDone) and (Pos('fechou sozinha', F.AgentWindow.View.Item(0).Title) > 0), 'refeita, fecha de novo');
  F.TaskMenu.Tag := 0; F.Doc.Modified := False; F.NewProject(pmManual); Pump; Check(not F.AgentWindow.Visible, 'outro projeto fecha o andamento');
  F.Agents.OnProgram := Prog; F.Agents.Desk.OnLaunch := Launch; F.Agents.Timer.Interval := 1000;
  H.A.Free; H.Free;
end;

{ com um programa de verdade aberto ao lado: copie tests/fake_agent com o nome do
  MultiCAD para a pasta deste teste e use --agente-real }
procedure TestRealAgent;
var Base: string; J: TPJAgentJob; I, K: Integer; Until_: QWord;
begin
  Base := IncludeTrailingPathDelimiter(GetTempDir) + 'mp ui real ' + IntToStr(GetProcessID) + DirectorySeparator; ForceDirectories(Base);
  F.Doc.Modified := False; F.NewProject(pmAssisted); BuildPlate(F.Doc); SaveProjectFile(F.Doc, Base + 'suporte.mproj'); F.Doc.Modified := False;
  F.OpenFile(Base + 'suporte.mproj'); F.ShowChat; Pump; K := -1;
  for I := 0 to F.Chat.View.Count - 1 do if Pos('ago-', F.Chat.View.Item(I).Id) = 1 then K := I;
  if (K < 0) or (Length(F.Chat.View.Item(K).Buttons) = 0) then begin Check(False, 'sem oferta'); Exit; end;
  F.Chat.View.PressButton(K, 0); J := F.Agents.Desk.Find('T-0001');
  if J = nil then begin Check(False, 'nao pediu: ' + F.StatusText); Exit; end;
  Until_ := GetTickCount64 + 30000;
  while (GetTickCount64 < Until_) and not (J.State in [jsDone, jsFell, jsMute]) do Pump;
  Check((J.State = jsDone) and (J.Result.Problems = nil) and not F.Agents.Desk.Differs(J), 'o programa abriu, trabalhou e entregou: ' + F.StatusText);
  Check(FileExists(Base + 'pecas' + DirectorySeparator + 'T-0001_Placa.mcad'), 'com o arquivo da peca');
end;

procedure TestButtonTexts;
const Sizes: array[0..2, 0..1] of Integer = ((1360, 860), (1024, 768), (1024, 680));
var Z, N, I, Need: Integer; B: TSuiteButton; Cut: string; Icon: Boolean;
begin
  for Z := 0 to High(Sizes) do
  begin
    F.SetBounds(0, 0, PJPx(Sizes[Z, 0]), PJPx(Sizes[Z, 1]));
    Pump;
    for N := 0 to 7 do
    begin
      if N = 7 then F.SelectTask('T-0002');
      F.ShowStep(N);
      Pump;
      Cut := '';
      for I := 0 to F.ComponentCount - 1 do
        if F.Components[I] is TSuiteButton then
        begin
          B := TSuiteButton(F.Components[I]);
          if (B.Caption = '') or not B.IsVisible then Continue;
          Icon := F.ButtonShowsIcon(B);
          Need := PJButtonNeeds(B, Icon);
          if B.Width < 90 then Dec(Need, 10);   { Paint usa margem menor }
          if Need > B.Width then Cut := Cut + Format(' "%s" (%d de %d)', [B.Caption, B.Width, Need]);
        end;
      Check(Cut = '', Format('etapa %d em %d x %d: botoes com o texto inteiro%s', [N + 1, Sizes[Z, 0], Sizes[Z, 1], Cut]));
      Shot(Format('4%d_etapa%d_%d', [Z, N + 1, Sizes[Z, 1]]));
    end;
    Check((F.SideNowButton.Top + F.SideNowButton.Height <= F.ActionsPanel.Height) and
      (F.ActionsPanel.Top + F.ActionsPanel.Height <= F.SidebarBody.ClientHeight) and (F.SuggestList.Height >= PJPx(24)),
      Format('lateral cabe em %d de altura (sugestoes com %d px)', [Sizes[Z, 1], F.SuggestList.Height]));
  end;
end;

{ MA09: as fichas do motor DC, sem IA: ler, completar, aceitar, liberar }
procedure TestSheets;
var D: TPJSheetPanel; Saver: TSaver; I, K, N, R, L: Integer; T: TPJTask; S: string; Parts: TAISheetParts;

  function Press(const ACaption: string): Boolean;
  var B: Integer;
  begin
    Result := False; F.Chat.Rebuild; K := F.Chat.View.IndexOfId('fichas');
    if K < 0 then Exit;
    for B := 0 to High(F.Chat.View.Item(K).Buttons) do
      if F.Chat.View.Item(K).Buttons[B] = ACaption then begin F.Chat.View.PressButton(K, B); Pump; Exit(True); end;
  end;

  function Card: string;
  begin
    F.Chat.Rebuild; K := F.Chat.View.IndexOfId('fichas');
    if K < 0 then Result := '' else Result := F.Chat.View.Item(K).Title + LineEnding + F.Chat.View.Item(K).Text;
  end;

begin
  Saver := TSaver.Create; D := F.SheetPanel;
  F.Doc.Modified := False; F.OpenFile(ExpandFileName('../examples/motor_dc_assistido.mproj')); Pump;
  Check((F.Doc.Count = 14) and (F.Doc.DecisionLock = ''), 'exemplo aberto: ' + F.Doc.DecisionLock);
  F.ShowChat; Pump; Check(Pos('segunda leitura: 14', Card) > 0, 'cartao: ' + Card); Shot('90_ficha_cartao');
  Check(Press('Ver as fichas') and D.IsVisible and D.Side.IsVisible and (D.OpenTask = '') and not F.Gantt.IsVisible, 'abre a lista no centro');
  Check((D.View.PieceCount > 14) and not D.Side.Button(saWrite).Visible and not D.Side.Button(saPause).Visible and not F.PauseButton.Visible, 'sem IA nao oferece escrever'); Shot('91_ficha_lista');
  D.Open('T-0001'); Pump; Shot('92_ficha');
  Check((D.Side.CountText = '14 de 14') and D.Side.Parts.Visible and D.Side.Button(saRead).Visible and not D.ReleaseButton.Enabled and (D.BadgeText = 'Falta a segunda leitura'), 'completa, falta ler: ' + D.BadgeText);
  D.Side.Parts.OnPart(nil, 'acceptance'); Pump; Shot('93_ficha_fim');
  D.Side.Button(saRead).Click; Pump;
  Check(D.ReleaseButton.Enabled and (D.BadgeText = 'Ficha pronta'), 'lida pela pessoa');
  D.ReleaseButton.Click; Pump; PJSheetCount(F.Doc, N, R, L);
  Check((L = 1) and (N = 14) and (D.BadgeText = 'Liberada') and not D.ReleaseButton.Enabled, 'liberada'); Shot('94_ficha_liberada');
  { mudou depois: a liberacao cai }
  F.Doc[0].Name := F.Doc[0].Name + ' '; F.Doc[0].Name := Trim(F.Doc[0].Name);
  T := F.Doc.FindTask('T-0002'); Parts := PJSheetParts(T);
  Parts[aspRisks].Text := ''; Parts[aspRisks].Items := nil; Parts[aspLimits].Text := 'Deve ser leve.';
  Check(PJSetSheet(F.Doc, T, Parts, 'Marcelo', S), 'ficha com falhas: ' + S);
  D.Open('T-0002'); Pump; Check(D.View.CurrentChapter = Ord(aspLimits), 'abre no que falta'); Shot('95_ficha_falta');
  Check((D.BadgeText = 'Faltam 2 pontos') and (D.Side.CountText = '12 de 14') and (Pos('leve', D.View.NoteText('limits')) > 0) and (D.View.NoteText('risks') <> '') and not D.ReleaseButton.Enabled, 'aponta as duas: ' + D.BadgeText + ' ' + D.Side.CountText);
  { completar escrevendo, sem IA }
  D.View.PressNote('risks'); Pump; Check(F.Chat.IsVisible and D.IsVisible, 'pergunta ao lado, com a ficha no centro'); Shot('96_ficha_completar');
  F.Chat.Input.Text := 'Sem contraponto, o meio sai 0,1 mm mais grosso.'; F.Chat.Send; Pump;
  Check((Pos('contraponto', F.Doc.FindTask('T-0002').Sheet.Parts[aspRisks].Text) + Length(F.Doc.FindTask('T-0002').Sheet.Parts[aspRisks].Items) > 0) and (D.View.NoteText('risks') = ''), 'texto da pessoa entrou');
  { aceitar como esta pede o motivo }
  D.View.PressNote('limits'); Pump; Check(F.Chat.Input.Text = 'Deve ser leve.', 'a frase vem no campo'); F.Chat.Input.Text := 'Continua leve no eixo.'; F.Chat.Send; Pump;
  Check((Pos('leve no eixo', F.Doc.FindTask('T-0002').Sheet.Parts[aspLimits].Text) > 0) and (D.View.NoteText('limits') <> ''), 'frase trocada, e continua sem numero');
  D.View.PressNote('limits', True); Pump; F.Chat.Input.Text := 'O peso já está na especificação'; F.Chat.Send; Pump;
  Check(D.View.NoteText('limits') = '', 'aceita com motivo: ' + D.View.NoteText('limits'));
  D.Side.Button(saBack).Click; Pump; Check((D.OpenTask = '') and D.IsVisible, 'volta a lista');
  F.OnDocSaveAs := @Saver.Pick; D.Side.Button(saWord).Click; Pump; F.OnDocSaveAs := nil;
  Check(FileExists(Saver.FileName) and (Pos('Documento salvo', F.StatusLabel.Caption) > 0), 'todas em Word: ' + F.StatusLabel.Caption);
  if ShotPrefix <> '' then CopyFile(Saver.FileName, ShotPrefix + 'fichas.docx');
  { pelo botao da tarefa }
  F.ShowStep(1); F.SelectTask('T-0003'); Pump; Check(F.TaskSheetButton.IsVisible, 'botao na pagina de tarefas'); Shot('97_pagina_tarefas');
  F.TaskSheetButton.Click; Pump; Check((D.OpenTask = 'T-0003') and D.IsVisible, 'abre a ficha da tarefa escolhida');
  F.SetBounds(0, 0, PJPx(1024), PJPx(700)); Pump; Shot('98_ficha_1024'); F.SetBounds(0, 0, PJPx(1360), PJPx(860)); Pump;
  { no Tradicional nada disso aparece }
  F.Doc.Modified := False; F.NewProject(pmManual); Pump;
  Check(not D.IsVisible and not D.Side.IsVisible, 'Tradicional nao mostra fichas'); F.ShowStep(1); Pump;
  Check(not F.TaskSheetButton.Visible and F.Gantt.IsVisible, 'Tradicional como sempre');
  Saver.Free;
end;

var I: Integer;
begin
  Passed := 0; Failed := 0;
  ShotPrefix := '';
  for I := 1 to ParamCount - 1 do
    if ParamStr(I) = '--shot' then ShotPrefix := ParamStr(I + 1);
  for I := 1 to ParamCount do if ParamStr(I) = '--agentes' then Only := True else if ParamStr(I) = '--agente-real' then Real := True;
  PJAIConfigFile := '-';           { a IA configurada nesta maquina fica de fora }
  Application.Initialize;
  Application.OnException := @TFailFast(nil).OnException;
  Application.CreateForm(TMultiProjectForm, F);
  F.SetBounds(0, 0, PJPx(1360), PJPx(860));
  F.Show;
  Pump;
  if Real then TestRealAgent else if Only then TestAgents else begin
  TestExample;
  TestSelectionAndTaskPage;
  TestGanttEditing;
  TestCommands;
  TestNetworkAndBoard;
  TestFilters;
  TestResources;
  TestCostsAndWork;
  TestFile;
  TestDocumentStore;
  TestNewProjectMode;
  TestMenu;
  TestAnalystUI;
  TestSurveyUI;
  TestDoubtCards;
  TestReferences;
  TestConflicts;
  TestDocument;
  TestApproval;
  TestChatLife;
  TestSheets;
  TestFeasibilityUI;
  TestDecisions;
  TestReview;
  TestButtonTexts;
  TestLayout;
  TestAgents;
  end;
  { fechar a janela principal encerra o aplicativo }
  F.Doc.Modified := False;
  F.Close;
  Pump;
  Check(Application.Terminated, 'fechar a janela encerra o aplicativo');
  if Failed = 0 then
    Writeln(Format('PASS: %d checks (Gantt, rede, quadro, equipe, recursos, nivelamento, custos e trabalho, pagina da tarefa, edicao, filtros, arquivo, 1024x768)', [Passed]))
  else
  begin
    Writeln(Format('FAIL: %d de %d checks', [Failed, Passed + Failed]));
    Halt(1);
  end;
end.
