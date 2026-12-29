unit multicad_main;

{ MultiCAD - janela principal (fase 3B), no padrao visual da MultiSuite e
  com a organizacao do SolidWorks:

  - cabecalho da suite e CommandManager com abas Operações, Esboço,
    Avaliar e Exibir (Novo / Abrir / Salvar a direita);
  - a esquerda a arvore de operacoes (FeatureManager): esbocos aninhados
    na operacao que os usa, cores de estado (vermelho = erro, laranja =
    aviso, cinza = suprimida ou abaixo da barra de retrocesso), menu de
    contexto (editar, editar esboco, suprimir, ocultar, renomear, excluir,
    retroceder) e a barra de retrocesso;
  - no mesmo lugar o PropertyManager quando uma operacao esta em edicao
    (previa ao vivo: a peca e reconstruida a cada mudanca e as faces da
    operacao aparecem em amarelo);
  - no centro a vista 3D; embaixo a barra de estado (selecao, estado do
    esboco ou massa, unidades MMGS). }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Forms, Controls, StdCtrls, ExtCtrls, ComCtrls,
  Graphics, Dialogs, Menus, LCLType, LCLIntf, Clipbrd, multicad_log, multicad_diagnostics, multicad_commandmanager, fpjson, jsonparser, multisuite_controls,
  multisuite_icons, multicad_types, multicad_i18n, multicad_units, multicad_materials,
  multicad_document, multicad_feature, multicad_refgeom, multicad_sketch, multicad_mesh,
  multicad_solver, multicad_extrude, multicad_revolve, multicad_rebuild,
  multicad_camera, multicad_softrender, multicad_view3d, multicad_sketchtools, multicad_extrudeedit,
  multicad_sketchedit, multicad_propman, multicad_undo, multicad_equationsdlg, multicad_loft, multicad_hole, multicad_pattern, multicad_blend, multicad_occt, multicad_import, multicad_dxfimport, multicad_draft, multicad_rib, multicad_drawing, multicad_hlr, multicad_sheet, multicad_sheetview, multicad_tol, multicad_materialdlg, multicad_textures, multicad_export, multicad_measure,
  multisuite_types, multisuite_registry, multisuite_launcher, multisuite_context, multisuite_taskresult,
  multicad_sketchpattern, multicad_sketchpatterndlg, multicad_sketchtext, multicad_sketchaidlg,
  multicad_sketchtextdlg, multicad_threadop, multicad_gear, multicad_generatedmesh, multicad_aiconfig, multicad_script_ui, multicad_text3ddlg,
  multicad_sweepop, multicad_profile, multicad_scale, multicad_scaleedit,
  multicad_rigeditor, multicad_avatar, multicad_avatarmesh, multicad_avatarimport, multicad_avatardlg, multicad_rig,
  multicad_aireview, multicad_aireviewdlg, multicad_modelscript, multicad_sketchscript;

type
  TCadTab = (ctFeatures, ctSketch, ctEvaluate, ctView, ctExport, ctAbout);

  TMainForm = class(TForm)
  private
    Doc: TCadDocument;
    RB: TCadRebuilder;
    Header: TSuiteHeader;
    TabBar, Ribbon, LeftPane: TPanel;
    TabButtons: array[TCadTab] of TSuiteButton;
    FileButtons: TPanel;
    FBtnUndo, FBtnRedo, FBtnNew, FBtnOpen, FBtnSave, FBtnSaveAs: TSuiteButton;
    MainMenuBar: TMainMenu;
    Tree: TTreeView;
    TreeMenu, MatMenu, PartMenu: TPopupMenu;
    RelMenu: TPopupMenu;
    PM: TCadPropManager;
    View: TCadView3D;
    Status: TStatusBar;
    Splitter: TSplitter;
    FTab: TCadTab;
    FAIConfig: TCadAIConfig;
    FAIConfigLoaded: Boolean;
    FEditor: TCadSketchEditor;
    FExtrudeEditor: TCadExtrudeEditor;
    FScaleEditor: TCadScaleEditor;
    FSnapshot: TJSONObject;     { parametros antes de editar (Cancelar) }
    FSnapName: string;
    FPendingSketch: Boolean;    { esperando escolher plano/face para o esboco }
    FLastSketchId: Integer;     { ultimo esboco finalizado; prioridade para a proxima operacao }
    FNormalFlip: Boolean;
    FToolButtons: array[TCadSketchToolKind] of TSuiteButton;
    FRibX, FRibY: Integer;
    FGridBtn, FGridSnapBtn, FWheelBtn: TSuiteButton;
    SketchPanel: TPanel;
    SketchTitle, SketchSel, SketchHint: TLabel;
    LineKind: TRadioGroup;
    FUpdatingPanel: Boolean;
    FUndo: TCadUndoStack;
    FAutoSketchId: Integer;   { esboco criado pelo comando Furo (Cancelar apaga) }
    FBlendEdit: Boolean;      { editando filete/chanfro: modelo antes dele + previa }
    FSavedRollback: Integer;
    FBlendPreview: TCadMesh;
    FRefreshingTree: Boolean;
    { desenho 2D na tela (CAD1) }
    FDrawingMode: Boolean;
    FDrawing: TCadDrawing;
    FDrawCache: TCadDrawingCache;
    FSheetCanvas: TCadSheetCanvas;
    DrawRibbon, DrawBanner, DrawLeftPane, DrawRightPane: TPanel;
    DrawViewList: TListBox;
    DrawBannerLbl: TLabel;
    DrawUseScaleBtn, DrawUseSizeBtn: TSuiteButton;
    DrawViewTitle: TLabel;
    DrawScaleCombo, DrawStyleCombo: TComboBox;
    DrawHiddenCheck: TCheckBox;
    DrawFlipSecBtn, DrawMoveSecBtn: TSuiteButton;
    DrawRemoveBtn: TSuiteButton;
    DrawAnnLabel: TLabel;
    DrawDimBtn, DrawFitBtn, DrawGeomBtn, DrawFinishBtn, DrawAuditBtn, DrawRemoveAnnBtn: TSuiteButton;
    AddViewMenu: TPopupMenu;
    FUpdatingDrawPanel: Boolean;
    procedure BuildDrawingUI;
    procedure EnterDrawingMode;
    procedure ExitDrawingMode(Sender: TObject);
    procedure RebuildDrawingSheet(AFit: Boolean = False);
    procedure RefreshDrawPanels;
    procedure DrawAddViewClick(Sender: TObject);
    procedure DrawAddViewItemClick(Sender: TObject);
    procedure DrawSheetPlaceView(Sender: TObject; SX, SY: Double);
    procedure DrawSheetSelectView(Sender: TObject; ViewId: Integer);
    procedure DrawSheetDragMove(Sender: TObject);
    procedure DrawSheetChanged(Sender: TObject);
    procedure DrawBannerFixScaleClick(Sender: TObject);
    procedure DrawBannerFixSizeClick(Sender: TObject);
    procedure DrawSizeScaleClick(Sender: TObject);
    procedure DrawTitleBlockClick(Sender: TObject);
    procedure DrawExportClick(Sender: TObject);
    procedure DrawViewListClick(Sender: TObject);
    procedure DrawPropChange(Sender: TObject);
    procedure DrawFlipSectionClick(Sender: TObject);
    procedure DrawMoveSectionClick(Sender: TObject);
    procedure DrawRemoveViewClick(Sender: TObject);
    procedure DrawSectionClick(Sender: TObject);
    procedure DrawDetailClick(Sender: TObject);
    procedure DrawAnnotationClick(Sender: TObject);
    procedure DrawAnnotationSelected(Sender: TObject);
    procedure DrawDimCreate(Sender: TObject; ViewId: Integer; X1,Y1,X2,Y2,OffsetMM: Double);
    procedure DrawGeomCreate(Sender: TObject; ViewId: Integer; SX,SY: Double);
    procedure DrawFinishCreate(Sender: TObject; ViewId: Integer; SX,SY: Double);
    function DrawViewPoint(ViewId: Integer; SX,SY: Double; out X,Y,Sc:Double):Boolean;
    procedure DrawSheetSectionCreate(Sender: TObject; ViewId: Integer;
      X1, Y1, X2, Y2, TargetX, TargetY: Double);
    procedure DrawSheetDetailCreate(Sender: TObject; ViewId: Integer;
      CX, CY, Radius, TargetX, TargetY: Double);
    procedure DrawSheetToolStatus(Sender: TObject);
    procedure UpdateSketchPanel;
    procedure ResetUndo;
    procedure RestoreState(const AState: string);
    procedure UndoClick(Sender: TObject);
    procedure RedoClick(Sender: TObject);
    procedure HoleClick(Sender: TObject);
    procedure ThreadClick(Sender: TObject);
    procedure GearClick(Sender: TObject);
    procedure LinearPatternClick(Sender: TObject);
    procedure CircularPatternClick(Sender: TObject);
    procedure SketchPatternClick(Sender: TObject);
    procedure SketchOffsetClick(Sender: TObject);
    procedure SketchMirrorClick(Sender: TObject);
    procedure SketchConvertClick(Sender: TObject);
    procedure SketchTextClick(Sender: TObject);
    procedure MirrorClick(Sender: TObject);
    procedure ScaleClick(Sender: TObject);
    procedure BlendClick(Sender: TObject);
    procedure StopBlendEdit;
    procedure UpdateBlendPreview;
    function PatternSeeds: TCadIdArray;
    function SelectedFaceRef: string;
    procedure LineKindClick(Sender: TObject);
    procedure BuildUI;
    procedure ShowTab(T: TCadTab);
    function RibbonButton(const ACaption: string; AIcon: TSuiteIconKind;
      AHandler: TNotifyEvent; ATag: Integer = 0; AWidth: Integer = 0): TSuiteButton;
    procedure RibbonSep;
    procedure TabClick(Sender: TObject);
    procedure LayoutCommandManager(Sender: TObject);
    procedure BuildMainMenu;
    procedure CloseClick(Sender: TObject);
    { arquivo }
    procedure AboutClick(Sender: TObject);
    procedure LogClick(Sender: TObject);
    procedure ApplicationError(Sender: TObject; E: Exception);
    procedure NewClick(Sender: TObject);
    procedure OpenClick(Sender: TObject);
    procedure SaveAsClick(Sender: TObject);
    function ConfirmDiscard: Boolean;
    procedure UpdateCaption;
    { modelo }
    procedure RebuildModel;
    procedure Modified;
    procedure RefreshTree;
    function NodeFeature(N: TTreeNode): TCadFeature;
    function SelectedFeature: TCadFeature;
    function FindSketchForFeature: TCadSketch;
    function SelectedPlaneRef: string;
    procedure SyncSelectionFromTree;
    { arvore }
    procedure TreeSelect(Sender: TObject; Node: TTreeNode);
    procedure TreeDblClick(Sender: TObject);
    procedure TreeCustomDraw(Sender: TCustomTreeView; Node: TTreeNode;
      State: TCustomDrawState; var DefaultDraw: Boolean);
    procedure TreeEditing(Sender: TObject; Node: TTreeNode; var AllowEdit: Boolean);
    procedure TreeEdited(Sender: TObject; Node: TTreeNode; var S: string);
    procedure TreeMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure MenuPopup(Sender: TObject);
    procedure MenuEdit(Sender: TObject);
    procedure MenuEditSketch(Sender: TObject);
    procedure MenuSketchAI(Sender: TObject);
    procedure SketchAIClick(Sender: TObject);
    procedure SketchWithAI(const APlaneRef: string; S: TCadSketch);
    procedure MenuSuppress(Sender: TObject);
    procedure MenuHide(Sender: TObject);
    procedure MenuRename(Sender: TObject);
    procedure MenuDelete(Sender: TObject);
    procedure MenuRollHere(Sender: TObject);
    procedure MenuRollEnd(Sender: TObject);
    procedure MenuNormalTo(Sender: TObject);
    procedure RenameFeature(F: TCadFeature; const ANew: string);
    procedure ChooseMaterial;
    procedure MaterialMenuEdit(Sender: TObject);
    procedure MaterialMenuDefault(Sender: TObject);
    procedure PartMenuRename(Sender: TObject);
    procedure PartMenuVolume(Sender: TObject);
    procedure PartMenuWeight(Sender: TObject);
    procedure LangComboChange(Sender: TObject);
    procedure ApplyLanguage;
    procedure MenuSketchOnPlane(Sender: TObject);
    procedure TreeContextPopup(Sender: TObject; MousePos: TPoint; var Handled: Boolean);
    procedure ChoosePlaneForSketch;
    { operacoes }
    procedure SketchClick(Sender: TObject);
    procedure StartSketch(const APlaneRef: string);
    procedure EditSketch(S: TCadSketch);
    procedure ExitSketch(Sender: TObject);
    procedure ToolClick(Sender: TObject);
    procedure RelationClick(Sender: TObject);
    procedure RelationMenuClick(Sender: TObject);
    procedure DeleteSketchClick(Sender: TObject);
    procedure GridClick(Sender: TObject);
    procedure GridSnapClick(Sender: TObject);
    procedure PrevViewClick(Sender: TObject);
    procedure WheelClick(Sender: TObject);
    procedure FormKeyPress(Sender: TObject; var Key: Char);
    procedure LoadSettings;
    procedure SaveSettings;
    procedure EditorChanged(Sender: TObject);
    procedure EditorStatus(Sender: TObject);
    procedure ExtrudeClick(Sender: TObject);
    procedure CutClick(Sender: TObject);
    procedure RevolveClick(Sender: TObject);
    procedure RevolveCutClick(Sender: TObject);
    procedure SweepClick(Sender: TObject);
    procedure LoftClick(Sender: TObject);
    procedure SweepCutClick(Sender: TObject);
    procedure PlaneClick(Sender: TObject);
    procedure AxisClick(Sender: TObject);
    procedure BeginEdit(F: TCadFeature; AIsNew: Boolean);
    procedure EndEdit(Accept: Boolean);
    procedure PMChange(Sender: TObject);
    procedure PMOK(Sender: TObject);
    procedure PMCancel(Sender: TObject);
    { avaliar / exibir }
    procedure MassClick(Sender: TObject);
    procedure EquationsClick(Sender: TObject);
    procedure MeasureClick(Sender: TObject);
    procedure ExportSTLClick(Sender: TObject);
    procedure ExportDXFClick(Sender: TObject);
    procedure ExportSTEPClick(Sender: TObject);
    procedure ExportIGESClick(Sender: TObject);
    procedure ExportExact(AsIGES: Boolean);
    procedure ImportSTEPClick(Sender: TObject);
    procedure ImportDXFClick(Sender: TObject);
    procedure DraftClick(Sender: TObject);
    procedure RibClick(Sender: TObject);
    procedure Drawing2DClick(Sender: TObject);
    procedure GenerateText3DClick(Sender: TObject);
    procedure RigEditorClick(Sender: TObject);
    procedure CreateAvatarClick(Sender: TObject);
    procedure ImportAvatarClick(Sender: TObject);
    procedure SizeAvatarClick(Sender:TObject);
    procedure InstallAvatar(var Avatar: TCadAvatarMesh; Rig: TCadRig);
    procedure ConfigureAIClick(Sender: TObject);
    procedure CopyAIDiagnosticClick(Sender: TObject);
    procedure ReviewAIModelClick(Sender: TObject);
    procedure EnsureAIConfig;
    function KernelText: string;
    procedure KernelClick(Sender: TObject);
    procedure OpenSlicerClick(Sender: TObject);
    function AskStlOptions(out ABinary: Boolean; out AOrient: TCadStlOrient): Boolean;
    function ExportSTLTo(const AFile: string; ABinary: Boolean; AOrient: TCadStlOrient): Boolean;
    function SelectedFaceNormal(out N: TCadVec3): Boolean;
    procedure SectionClick(Sender: TObject);
    procedure RebuildClick(Sender: TObject);
    procedure StyleClick(Sender: TObject);
    procedure ViewClick(Sender: TObject);
    procedure NormalToClick(Sender: TObject);
    procedure NormalToRef(const ARef: string);
    procedure PerspectiveClick(Sender: TObject);
    procedure PlanesClick(Sender: TObject);
    { vista }
    procedure ViewPick(Sender: TObject; const ARef: string; Shift: TShiftState);
    procedure ViewHover(Sender: TObject);
    procedure ViewNormalTo(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure SetStatus(I: Integer; const S: string);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    function OpenFile(const AFile: string): Boolean;
    function BuildAIDiagnostic: string;
    procedure SetNewTarget(const AFile: string);
  public
    { para a faixa da peca feita por IA (multicad_agentbar): a pessoa mudou a
      peca, e a pessoa trocou de arquivo }
    OnUserEdit, OnOtherFile, OnSaved: TNotifyEvent;
    { teste: a IA do esboco de mentira }
    SketchAsk: TCadSketchAsk;
    SavingAs: Boolean;          { durante Salvar como: a peca e a mesma }
    EmptyHint: string;          { como comecar, na barra de baixo; vazio = o texto de sempre }
    procedure UpdatePartStatus;
    procedure SaveClick(Sender: TObject);
    function SaveTo(const AFile: string): Boolean;
    { ha um esboco ou uma operacao aberta para edicao }
    function Editing: Boolean;
    { o agente mudou a peca: refaz a vista e guarda um passo de desfazer }
    procedure AgentChanged;
    procedure ConfigureAI;
    function AIConfig: TCadAIConfig;
    { acesso para o teste de interface }
    property Document: TCadDocument read Doc;
    property Rebuilder: TCadRebuilder read RB;
    property View3D: TCadView3D read View;
    property FeatureTree: TTreeView read Tree;
    property CommandRibbon: TPanel read Ribbon;
    property CommandTabs: TPanel read TabBar;
    property SketchEditor: TCadSketchEditor read FEditor;
    property ExtrudeEditor: TCadExtrudeEditor read FExtrudeEditor;
    procedure EditSketchById(AId: Integer);
    procedure EditFeatureById(AId: Integer);
    procedure CancelEdit;
    procedure ExitSketchMode;
    procedure ApplyMaterial(const AName: string; AColor: Integer);
    { para o teste de interface }
    procedure RefreshModel;
    procedure MarkModified;
    procedure DoUndo;
    procedure DoRedo;
    { filete (0), chanfro (1) ou casca (2) com a selecao atual }
    procedure StartBlend(AKind: Integer);
    procedure AcceptEdit;
    procedure PreviewChanged;
    property PropManager: TCadPropManager read PM;
    property SheetCanvas: TCadSheetCanvas read FSheetCanvas;
    property Drawing: TCadDrawing read FDrawing;
    procedure OpenDrawingMode;
    procedure CloseDrawingMode;
    procedure TestSectionCreate(ViewId: Integer; X1, Y1, X2, Y2, TX, TY: Double);
  end;

implementation

const
  TAB_NAMES: array[TCadTab] of string = ('Operações', 'Esboço', 'Avaliar', 'Exibir', 'Exportar', 'Sobre');
  NODE_PART = -100;
  NODE_MATERIAL = -101;
  NODE_ROLLBACK = -102;

{ ---------- criacao ---------- }

constructor TMainForm.Create(AOwner: TComponent);
begin
  inherited CreateNew(AOwner, 0);
  Caption := 'MultiCAD';
  Width := 1360;
  Height := 860;
  Position := poScreenCenter;
  KeyPreview := True;
  OnKeyDown := @FormKeyDown;
  OnCloseQuery := @FormCloseQuery;
  OnKeyPress := @FormKeyPress;
  Color := clSuiteSurface;
  Font.Name := SUITE_FONT;
  Doc := TCadDocument.Create;
  Doc.NewPart;
  RB := TCadRebuilder.Create(Doc);
  FUndo := TCadUndoStack.Create(100);
  BuildUI;
  BuildMainMenu;
  OnResize:=@LayoutCommandManager;
  LoadSettings;
  Application.AddOnExceptionHandler(@ApplicationError);
  CadLog('WINDOW.OPEN','version='+CadExecutableVersion);
  RebuildModel;
  View.SetView(svIso);
  UpdateCaption;
  ResetUndo;
end;

destructor TMainForm.Destroy;
begin
  Application.RemoveOnExceptionHandler(@ApplicationError);
  CadLog('WINDOW.CLOSE',Caption);
  FreeAndNil(FExtrudeEditor);
  FreeAndNil(FScaleEditor);
  FreeAndNil(FEditor);
  FSnapshot.Free;
  View.SetPreview(nil, False);
  FreeAndNil(FBlendPreview);
  FreeAndNil(FDrawing);
  FreeAndNil(FDrawCache);
  RB.Free;
  Doc.Free;
  FUndo.Free;
  inherited Destroy;
end;

procedure TMainForm.BuildUI;
var
  T: TCadTab;
  B: TSuiteButton;
  MI: TMenuItem;
  K: TConstraintKind;

  function FileBtn(const S: string; AIcon: TSuiteIconKind; H: TNotifyEvent): TSuiteButton;
  begin
    Result := TCadLoggedButton.Create(Self);
    Result.Parent := FileButtons;
    Result.Align := alLeft;
    Result.BorderSpacing.Around := 3;
    Result.Width := 108;
    Result.Caption := S;
    Result.SetLook(sbsSoft, clSuitePrimary, AIcon);
    Result.OnClick := H;
  end;

  procedure AddMenu(const S: string; H: TNotifyEvent; ATag: Integer = 0);
  begin
    MI := TCadLoggedMenuItem.Create(TreeMenu);
    MI.Caption := S;
    MI.OnClick := H;
    MI.Tag := ATag;
    TreeMenu.Items.Add(MI);
  end;

begin
  Header := TSuiteHeader.Create(Self);
  Header.Parent := Self;
  Header.Align := alTop;
  Header.Height := 60;
  Header.Setup('MultiCAD', 'Modelagem paramétrica de peças  /  MultiSuite', sikCAD);
  Header.OnLangChange := @LangComboChange;

  TabBar := TPanel.Create(Self);
  TabBar.Parent := Self;
  TabBar.Align := alTop;
  TabBar.Top := 200;
  TabBar.Height := 30;
  TabBar.BevelOuter := bvNone;
  TabBar.Color := clSuiteCard;
  for T := Low(TCadTab) to High(TCadTab) do
  begin
    B := TCadCommandTab.Create(Self);
    B.Parent := TabBar;
    B.SetBounds(8 + Ord(T) * 112, 0, 112, 30);
    B.Caption := TAB_NAMES[T];
    B.Tag := Ord(T);
    B.OnClick := @TabClick;
    TabButtons[T] := B;
  end;
  FileButtons := TPanel.Create(Self);
  FileButtons.Parent := Header;
  FileButtons.Align := alRight;
  FileButtons.BorderSpacing.Top:=12;
  FileButtons.BorderSpacing.Bottom:=12;
  FileButtons.Width := 6 * 114 + 28;
  FileButtons.BevelOuter := bvNone;
  FileButtons.Color := clSuiteCard;
  FBtnSaveAs := FileBtn('Salvar como', sikSave, @SaveAsClick);
  FBtnSaveAs.Width := 128;
  FBtnSave := FileBtn('Salvar', sikSave, @SaveClick);
  FBtnOpen := FileBtn('Abrir', sikFolder, @OpenClick);
  FBtnNew := FileBtn('Novo', sikNew, @NewClick);
  FBtnRedo := FileBtn('Refazer', sikRedo, @RedoClick);
  FBtnRedo.Hint := 'Refazer (Ctrl+Y)';
  FBtnUndo := FileBtn('Desfazer', sikUndo, @UndoClick);
  FBtnUndo.Hint := 'Desfazer (Ctrl+Z)';

  Ribbon := TPanel.Create(Self);
  Ribbon.Parent := Self;
  Ribbon.Align := alTop;
  Ribbon.Top := 100;
  Ribbon.Height := 50;
  Ribbon.BevelOuter := bvNone;
  Ribbon.Color := clSuiteSurface;
  Ribbon.BorderSpacing.Bottom := 2;

  Status := TStatusBar.Create(Self);
  Status.Parent := Self;
  Status.SimplePanel := False;
  with Status.Panels.Add do Width := 420;
  with Status.Panels.Add do Width := 520;
  with Status.Panels.Add do Width := 120;
  Status.Panels[2].Text := 'MMGS (mm, g, s)';

  LeftPane := TPanel.Create(Self);
  LeftPane.Parent := Self;
  LeftPane.Align := alLeft;
  LeftPane.Width := 270;
  LeftPane.BevelOuter := bvNone;
  LeftPane.Color := clSuiteSurface;

  Splitter := TSplitter.Create(Self);
  Splitter.Parent := Self;
  Splitter.Align := alLeft;
  Splitter.Left := 300;

  TreeMenu := TPopupMenu.Create(Self);
  TreeMenu.OnPopup := @MenuPopup;
  AddMenu('Editar operação', @MenuEdit);
  AddMenu('Editar esboço', @MenuEditSketch);
  AddMenu('Editar esboço com IA', @MenuSketchAI);
  AddMenu('-', nil);
  AddMenu('Suprimir', @MenuSuppress);
  AddMenu('Ocultar', @MenuHide);
  AddMenu('Renomear', @MenuRename);
  AddMenu('Excluir', @MenuDelete);
  AddMenu('-', nil);
  AddMenu('Retroceder até aqui', @MenuRollHere);
  AddMenu('Retroceder até o fim', @MenuRollEnd);
  AddMenu('Vista (normal ao plano)', @MenuNormalTo);
  AddMenu('-', nil);
  AddMenu('Novo esboço neste plano', @MenuSketchOnPlane);
  MatMenu := TPopupMenu.Create(Self);
  MI := TCadLoggedMenuItem.Create(MatMenu);
  MI.Caption := 'Editar material...';
  MI.OnClick := @MaterialMenuEdit;
  MatMenu.Items.Add(MI);
  MI := TCadLoggedMenuItem.Create(MatMenu);
  MI.Caption := 'Material padrão (' + CAD_DEFAULT_MATERIAL + ')';
  MI.OnClick := @MaterialMenuDefault;
  MatMenu.Items.Add(MI);
  PartMenu := TPopupMenu.Create(Self);
  MI := TCadLoggedMenuItem.Create(PartMenu);
  MI.Caption := 'Renomear';
  MI.OnClick := @PartMenuRename;
  PartMenu.Items.Add(MI);
  MI := TCadLoggedMenuItem.Create(PartMenu);
  MI.Caption := '-';
  PartMenu.Items.Add(MI);
  MI := TCadLoggedMenuItem.Create(PartMenu);
  MI.Caption := 'Mostrar volume';
  MI.OnClick := @PartMenuVolume;
  PartMenu.Items.Add(MI);
  MI := TCadLoggedMenuItem.Create(PartMenu);
  MI.Caption := 'Mostrar peso';
  MI.OnClick := @PartMenuWeight;
  PartMenu.Items.Add(MI);
  MI := TCadLoggedMenuItem.Create(PartMenu);
  MI.Caption := 'Volume e peso...';
  MI.OnClick := @MassClick;
  PartMenu.Items.Add(MI);

  RelMenu := TPopupMenu.Create(Self);
  for K := Low(TConstraintKind) to High(TConstraintKind) do
    if not IsDimensionKind(K) then
    begin
      MI := TCadLoggedMenuItem.Create(RelMenu);
      MI.Caption := CadConstraintName(K);
      MI.Tag := Ord(K);
      MI.OnClick := @RelationClick;
      RelMenu.Items.Add(MI);
    end;

  { painel do esboco: o que esta selecionado e linha normal / de apoio }
  SketchPanel := TPanel.Create(Self);
  SketchPanel.Parent := LeftPane;
  SketchPanel.Align := alTop;
  SketchPanel.Height := 182;
  SketchPanel.BevelOuter := bvNone;
  SketchPanel.Color := clSuiteCard;
  SketchPanel.Visible := False;
  SketchTitle := TLabel.Create(Self);
  SketchTitle.Parent := SketchPanel;
  SketchTitle.SetBounds(10, 6, 250, 18);
  SketchTitle.Font.Style := [fsBold];
  SketchSel := TLabel.Create(Self);
  SketchSel.Name := 'SketchToolSummary';
  SketchSel.Parent := SketchPanel;
  SketchSel.SetBounds(10, 28, Max(1, SketchPanel.ClientWidth-20), 34);
  SketchSel.WordWrap := True;
  SketchSel.AutoSize := False;
  SketchSel.Anchors := [akLeft, akTop, akRight];
  LineKind := TRadioGroup.Create(Self);
  LineKind.Name := 'SketchLineKind';
  LineKind.Parent := SketchPanel;
  LineKind.SetBounds(8, 66, Max(1, SketchPanel.ClientWidth-16), 70);
  LineKind.Caption := 'Tipo de linha';
  LineKind.Anchors := [akLeft, akTop, akRight];
  LineKind.Items.Add('Linha normal (contorno da peça)');
  LineKind.Items.Add('Linha de apoio (tracejada)');
  LineKind.ItemIndex := 0;
  LineKind.OnClick := @LineKindClick;
  SketchHint := TLabel.Create(Self);
  SketchHint.Name := 'SketchToolHint';
  with SketchHint do
  begin
    Parent := SketchPanel;
    SetBounds(10, 140, 250, 36);
    AutoSize := False;
    WordWrap := True;
    BorderSpacing.Left := 10;
    BorderSpacing.Right := 10;
    BorderSpacing.Bottom := 6;
    Align := alBottom;
    Font.Color := clSuiteMuted;
    Caption := 'Sem seleção, a escolha vale para as próximas linhas.';
  end;

  Tree := TTreeView.Create(Self);
  Tree.Parent := LeftPane;
  Tree.Align := alClient;
  Tree.ReadOnly := False;
  Tree.HideSelection := False;
  Tree.RightClickSelect := True;
  Tree.PopupMenu := TreeMenu;
  Tree.OnChange := @TreeSelect;
  Tree.OnDblClick := @TreeDblClick;
  Tree.OnCustomDrawItem := @TreeCustomDraw;
  Tree.OnEditing := @TreeEditing;
  Tree.OnEdited := @TreeEdited;
  Tree.OnMouseDown := @TreeMouseDown;
  Tree.OnContextPopup := @TreeContextPopup;
  Tree.BorderStyle := bsNone;

  PM := TCadPropManager.Create(Self);
  PM.Parent := LeftPane;
  PM.Align := alClient;
  PM.Visible := False;
  PM.OnChange := @PMChange;
  PM.OnOK := @PMOK;
  PM.OnCancel := @PMCancel;

  View := TCadView3D.Create(Self);
  View.Parent := Self;
  View.Align := alClient;
  View.SetModel(Doc, RB);
  View.OnPick := @ViewPick;
  View.OnHoverChange := @ViewHover;
  View.OnNormalTo := @ViewNormalTo;

  BuildDrawingUI;
  ShowTab(ctFeatures);
end;

function TMainForm.RibbonButton(const ACaption: string; AIcon: TSuiteIconKind;
  AHandler: TNotifyEvent; ATag: Integer; AWidth: Integer): TSuiteButton;
begin
  Result := TCadCommandButton.Create(Ribbon);
  Result.Parent := Ribbon;
  if AWidth = 0 then
    AWidth := EnsureRange(Round(Result.Canvas.TextWidth(ACaption) * 0.65) + 14, 78, 124);
  { quebra de linha quando nao cabe (aba Esboco tem duas linhas) }
  if (FRibX > 8) and (FRibX + AWidth > Max(Ribbon.ClientWidth, ClientWidth) - 8) then
  begin
    FRibX := 8;
    Inc(FRibY, 86);
  end;
  Result.SetBounds(FRibX, FRibY, AWidth, 80);
  Inc(FRibX, AWidth + 6);
  Result.Caption := CadTr(ACaption);
  Result.Tag := ATag;
  Result.SetLook(sbsSoft, clSuitePrimary, AIcon);
  TCadCommandButton(Result).SetCommandIcon(AIcon);
  Result.Hint := CadTr(ACaption);
  Result.ShowHint := True;
  Result.OnClick := AHandler;
end;

procedure TMainForm.RibbonSep;
var
  B: TBevel;
begin
  if FRibX <= 8 then
    Exit;
  B := TBevel.Create(Ribbon);
  B.Parent := Ribbon;
  B.Shape := bsLeftLine;
  B.SetBounds(FRibX, FRibY + 2, 4, 76);
  Inc(FRibX, 8);
end;

procedure TMainForm.ShowTab(T: TCadTab);
var
  I: Integer;
  TT: TCadTab;
  K: TCadSketchToolKind;
  InSketch: Boolean;
begin
  CadLog('TAB',TAB_NAMES[T]);
  FTab := T;
  for TT := Low(TCadTab) to High(TCadTab) do
    if TT = T then
      TabButtons[TT].SetLook(sbsSolid, clSuitePrimary)
    else
      TabButtons[TT].SetLook(sbsSoft, clSuitePrimary);
  for I := Ribbon.ControlCount - 1 downto 0 do
  begin
    { Click is called before WMLButtonUp finishes using the control.
      Hide now, release after dispatch so switching tools/tabs is safe. }
    Ribbon.Controls[I].Visible:=False;
    Application.ReleaseComponent(Ribbon.Controls[I]);
  end;
  FRibX := 8;
  FRibY := 8;
  FGridBtn := nil;
  FGridSnapBtn := nil;
  FWheelBtn := nil;
  for K := Low(TCadSketchToolKind) to High(TCadSketchToolKind) do
    FToolButtons[K] := nil;
  InSketch := Assigned(FEditor);
  case T of
    ctFeatures:
      begin
        RibbonButton('Ressalto extrudado', sikMove, @ExtrudeClick);
        RibbonButton('Ressalto revolucionado', sikRevolve, @RevolveClick);
        RibbonButton('Ressalto varrido', sikSweep, @SweepClick);
        RibbonButton('Ressalto por loft', sikLayers, @LoftClick);
        RibbonSep;
        RibbonButton('Corte extrudado', sikTrash, @CutClick);
        RibbonButton('Corte revolucionado', sikRevolve, @RevolveCutClick);
        RibbonButton('Corte varrido', sikSweep, @SweepCutClick);
        RibbonSep;
        RibbonButton('Plano', sikLayers, @PlaneClick);
        RibbonButton('Eixo', sikMirrorV, @AxisClick);
        RibbonSep;
        RibbonButton('Furo', sikTarget, @HoleClick);
        RibbonButton('Rosca', sikThread, @ThreadClick);
        RibbonButton('Engrenagem', sikGear, @GearClick, 0, 92);
        RibbonButton('Padrão linear', sikCopy, @LinearPatternClick);
        RibbonButton('Padrão circular', sikRedo, @CircularPatternClick);
        RibbonButton('Espelhar', sikMirrorH, @MirrorClick);
        RibbonSep;
        RibbonButton('Filete', sikCircle, @BlendClick, 0);
        RibbonButton('Chanfro', sikRect, @BlendClick, 1);
        RibbonButton('Casca', sikFrame, @BlendClick, 2);
        RibbonButton('Inclinação', sikMove, @DraftClick);
        RibbonButton('Nervura', sikPen, @RibClick);
        RibbonSep;
        RibbonButton('Redimensionar', sikFrame, @ScaleClick);
      end;
    ctSketch:
      begin
        if InSketch then
          RibbonButton('Sair do esboço', sikFlag, @ExitSketch).SetLook(sbsSolid, clSuiteSuccess, sikFlag)
        else
          RibbonButton('Esboço', sikPen, @SketchClick).SetLook(sbsSolid, clSuitePrimary, sikPen);
        RibbonButton('Assistente de IA', sikPulse, @SketchAIClick).Enabled := InSketch;
        RibbonSep;
        FToolButtons[tkSelect] := RibbonButton('Selecionar', sikPointer, @ToolClick, Ord(tkSelect));
        FToolButtons[tkPen] := RibbonButton('Caneta', sikPen, @ToolClick, Ord(tkPen));
        FToolButtons[tkLine] := RibbonButton('Linha', sikPen, @ToolClick, Ord(tkLine));
        FToolButtons[tkRectangle] := RibbonButton('Retângulo', sikRect, @ToolClick, Ord(tkRectangle));
        FToolButtons[tkCircle] := RibbonButton('Círculo', sikCircle, @ToolClick, Ord(tkCircle));
        FToolButtons[tkArcCenter] := RibbonButton('Arco pelo centro', sikRedo, @ToolClick, Ord(tkArcCenter));
        FToolButtons[tkArcTangent] := RibbonButton('Arco tangente', sikRedo, @ToolClick, Ord(tkArcTangent));
        FToolButtons[tkArc3P] := RibbonButton('Arco 3 pontos', sikRedo, @ToolClick, Ord(tkArc3P));
        FToolButtons[tkCenterline] := RibbonButton('Linha de centro', sikMirrorV, @ToolClick, Ord(tkCenterline));
        FToolButtons[tkPoint] := RibbonButton('Ponto', sikTarget, @ToolClick, Ord(tkPoint));
        FToolButtons[tkPolygon] := RibbonButton('Polígono', sikPolygon, @ToolClick, Ord(tkPolygon));
        FToolButtons[tkSlot] := RibbonButton('Rasgo', sikRect, @ToolClick, Ord(tkSlot));
        FToolButtons[tkEllipse] := RibbonButton('Elipse', sikCircle, @ToolClick, Ord(tkEllipse));
        FToolButtons[tkSpline] := RibbonButton('Spline', sikPen, @ToolClick, Ord(tkSpline));
        RibbonButton('Texto', sikText, @SketchTextClick).Enabled := InSketch;
        RibbonSep;
        FToolButtons[tkTrim] := RibbonButton('Aparar (Trim)', sikTrim, @ToolClick, Ord(tkTrim));
        FToolButtons[tkExtend] := RibbonButton('Estender', sikArrowRight, @ToolClick, Ord(tkExtend));
        FToolButtons[tkFillet] := RibbonButton('Filete de esboço', sikCircle, @ToolClick, Ord(tkFillet));
        FToolButtons[tkChamfer] := RibbonButton('Chanfro', sikRect, @ToolClick, Ord(tkChamfer));
        RibbonButton('Deslocar entidades', sikCopy, @SketchOffsetClick).Enabled := InSketch;
        RibbonButton('Espelhar entidades', sikMirrorH, @SketchMirrorClick).Enabled := InSketch;
        RibbonButton('Converter entidades', sikImport, @SketchConvertClick).Enabled := InSketch;
        RibbonSep;
        FToolButtons[tkDimension] := RibbonButton('Cota inteligente', sikGauge, @ToolClick, Ord(tkDimension));
        RibbonButton('Adicionar relação', sikLayers, @RelationMenuClick).Enabled := InSketch;
        RibbonButton('Apagar', sikTrash, @DeleteSketchClick, 0, 90).Enabled := InSketch;
        RibbonButton('Padrão linear', sikCopy, @SketchPatternClick, Ord(skpLinear)).Enabled := InSketch;
        RibbonButton('Padrão circular', sikRedo, @SketchPatternClick, Ord(skpCircular)).Enabled := InSketch;
        RibbonSep;
        FGridBtn := RibbonButton('Grade', sikFrame, @GridClick, 0);
        FGridSnapBtn := RibbonButton('Capturar na grade', sikTarget, @GridSnapClick, 0);
        FGridBtn.Enabled := InSketch;
        FGridSnapBtn.Enabled := InSketch;
        if InSketch and FEditor.Grid then
          FGridBtn.SetLook(sbsSolid, clSuitePrimary, sikFrame);
        if InSketch and FEditor.Session.GridSnap then
          FGridSnapBtn.SetLook(sbsSolid, clSuitePrimary, sikTarget);
        for K := Low(TCadSketchToolKind) to High(TCadSketchToolKind) do
          if Assigned(FToolButtons[K]) then
          begin
            FToolButtons[K].Enabled := InSketch;
            if InSketch and (FEditor.Session.Tool = K) then
              FToolButtons[K].SetLook(sbsSolid, clSuitePrimary);
          end;
      end;
    ctEvaluate:
      begin
        RibbonButton('Propriedades de massa', sikGauge, @MassClick);
        RibbonButton('Equações e variáveis', sikText, @EquationsClick);
        RibbonButton('Medir', sikTarget, @MeasureClick);
        RibbonButton('Vista de seção', sikLayers, @SectionClick);
        RibbonButton('Reconstruir (Ctrl+B)', sikPulse, @RebuildClick);
      end;
    ctView:
      begin
        RibbonButton('Sombreado com arestas', sikFrame, @StyleClick, Ord(dsShadedEdges));
        RibbonButton('Sombreado', sikFrame, @StyleClick, Ord(dsShaded));
        RibbonButton('Linhas ocultas removidas', sikFrame, @StyleClick, Ord(dsHiddenRemoved));
        RibbonButton('Linhas ocultas visíveis', sikFrame, @StyleClick, Ord(dsHiddenVisible));
        RibbonButton('Arame', sikFrame, @StyleClick, Ord(dsWireframe));
        RibbonSep;
        RibbonButton('Frontal', sikEye, @ViewClick, Ord(svFront), 80);
        RibbonButton('Superior', sikEye, @ViewClick, Ord(svTop), 84);
        RibbonButton('Direita', sikEye, @ViewClick, Ord(svRight), 80);
        RibbonButton('Isométrica', sikEye, @ViewClick, Ord(svIso), 96);
        RibbonButton('Normal a', sikTarget, @NormalToClick, 0, 88);
        RibbonButton('Enquadrar (F)', sikFit, @ViewClick, -1, 110);
        RibbonSep;
        RibbonButton('Perspectiva', sikEye, @PerspectiveClick);
        RibbonButton('Planos padrão', sikLayers, @PlanesClick);
        RibbonButton('Vista anterior', sikUndo, @PrevViewClick);
        FWheelBtn := RibbonButton('Inverter zoom da roda', sikZoomIn, @WheelClick);
        if View.ReverseWheel then
          FWheelBtn.SetLook(sbsSolid, clSuitePrimary, sikZoomIn);
      end;
    ctAbout:
      begin
        RibbonButton('Sobre o MultiCAD', sikHome, @AboutClick);
        RibbonButton('Abrir log', sikFolder, @LogClick);
      end;
    ctExport:
      begin
        RibbonButton('STL para impressão 3D...', sikExport, @ExportSTLClick);
        RibbonButton('DXF do esboço ou face...', sikExport, @ExportDXFClick);
        RibbonButton('STEP (outros CADs)...', sikExport, @ExportSTEPClick);
        with RibbonButton('Desenho 2D...', sikFile, @Drawing2DClick) do
          if RB.BodyCount = 0 then
          begin
            Enabled := False;
            Hint := CadTr('Crie um corpo antes de desenhar');
          end;
        RibbonButton('IGES (outros CADs)...', sikExport, @ExportIGESClick);
        RibbonButton('Importar CAD...', sikImport, @ImportSTEPClick);
        RibbonButton('Importar DXF em esboço...', sikImport, @ImportDXFClick);
        RibbonButton('Gerar 3D por texto...', sikImport, @GenerateText3DClick);
        RibbonButton('Criar avatar...', sikImport, @CreateAvatarClick);
        RibbonButton('Importar avatar...', sikImport, @ImportAvatarClick);
        RibbonSep;
        RibbonButton('Abrir no MultiSlicer', sikSlicer, @OpenSlicerClick).SetLook(sbsSolid,
          clSuitePrimary, sikSlicer);
      end;
  end;
  Ribbon.Height := FRibY + 80 + 8;
end;

procedure TMainForm.LayoutCommandManager(Sender: TObject);
begin
  if Assigned(Ribbon) and Assigned(TabButtons[ctFeatures]) then ShowTab(FTab);
end;

procedure TMainForm.CloseClick(Sender: TObject);
begin Close;end;

procedure TMainForm.BuildMainMenu;
var Root,Item:TMenuItem;
  function Category(const Caption:string):TMenuItem;
  begin
    Result:=TCadLoggedMenuItem.Create(MainMenuBar);Result.Caption:=CadTr(Caption);
    MainMenuBar.Items.Add(Result);
  end;
  procedure Command(const Caption:string;Handler:TNotifyEvent;Tag:Integer=0);
  begin
    Item:=TCadLoggedMenuItem.Create(MainMenuBar);
    if Caption='-' then Item.Caption:='-' else Item.Caption:=CadTr(Caption);
    Item.Tag:=Tag;Item.OnClick:=Handler;Root.Add(Item);
  end;
begin
  FreeAndNil(MainMenuBar);
  MainMenuBar:=TMainMenu.Create(Self);Menu:=MainMenuBar;
  Root:=Category('Arquivo');
  Command('Novo',@NewClick);Command('Abrir...',@OpenClick);
  Command('Salvar',@SaveClick);Command('Salvar como...',@SaveAsClick);
  Command('-',nil);Command('Sair',@CloseClick);
  Root:=Category('Editar');
  Command('Editar operação',@MenuEdit);Command('Editar esboço',@MenuEditSketch);Command('Editar esboço com IA',@MenuSketchAI);
  Command('Renomear',@MenuRename);Command('Excluir',@MenuDelete);
  Root:=Category('Exibir');
  Command('Frontal',@ViewClick,Ord(svFront));Command('Superior',@ViewClick,Ord(svTop));
  Command('Direita',@ViewClick,Ord(svRight));Command('Isométrica',@ViewClick,Ord(svIso));
  Command('Normal a',@NormalToClick);Command('Enquadrar',@ViewClick,-1);
  Command('Perspectiva',@PerspectiveClick);Command('Planos padrão',@PlanesClick);
  Root:=Category('Inserir');
  Command('Esboço',@SketchClick);Command('Plano',@PlaneClick);
  Command('-',nil);Command('Ressalto extrudado',@ExtrudeClick);Command('Corte extrudado',@CutClick);
  Command('Ressalto revolucionado',@RevolveClick);Command('Corte revolucionado',@RevolveCutClick);
  Command('Ressalto varrido',@SweepClick);Command('Corte varrido',@SweepCutClick);
  Command('-',nil);Command('Furo',@HoleClick);Command('Rosca',@ThreadClick);
  Command('Engrenagem',@GearClick);
  Command('Redimensionar',@ScaleClick);
  Command('Modelar peça por IA...',@GenerateText3DClick);
  Root:=Category('Ferramentas');
  Command('Reconstruir',@RebuildClick);Command('Propriedades de massa',@MassClick);
  Command('Medir',@MeasureClick);Command('Exportar STL...',@ExportSTLClick);
  Command('Exportar DXF...',@ExportDXFClick);
  Command('Exportar STEP...',@ExportSTEPClick);Command('Exportar IGES...',@ExportIGESClick);
  Command('Importar CAD (STEP, IGES, STL, OBJ, 3MF...)...',@ImportSTEPClick);Command('Importar DXF em esboço...',@ImportDXFClick);
  Command('Configuração da IA...',@ConfigureAIClick);
  Command('Esqueleto e movimentos...',@RigEditorClick);
  Command('Copiar diagnóstico para IA',@CopyAIDiagnosticClick);
  Command('Revisar peça com IA local...',@ReviewAIModelClick);
  Command('Núcleo OpenCascade / Pascal',@KernelClick);
  Root:=Category('Avatar');
  Command('Criar humanoide articulado...',@CreateAvatarClick);
  Command('Importar avatar do Assistente / glTF...',@ImportAvatarClick);
  Command('Esqueleto e movimentos...',@RigEditorClick);
  Command('Ajustar altura do avatar...',@SizeAvatarClick);
  AddCadScriptMenu(MainMenuBar);
  Root:=Category('Sobre');
  Command('Sobre o MultiCAD',@AboutClick);Command('Abrir log',@LogClick);
end;

procedure TMainForm.TabClick(Sender: TObject);
begin
  ShowTab(TCadTab(TComponent(Sender).Tag));
end;

{ ---------- estado ---------- }

procedure TMainForm.SetStatus(I: Integer; const S: string);
begin
  { so repinta a barra de status quando o texto muda de fato }
  if Status.Panels[I].Text <> S then
    Status.Panels[I].Text := S;
end;

procedure TMainForm.UpdatePartStatus;
var
  M: TCadMaterial;
begin
  if Assigned(FEditor) then
    SetStatus(1, FEditor.StatusText)
  else if RB.BodyCount > 0 then
  begin
    if not CadFindMaterial(Doc.Material, M) then
      M := CadMaterial(0);
    SetStatus(1, Format('%d corpo(s)  |  volume %s mm³  |  %s: %s kg',
      [RB.BodyCount, CadFmt(RB.TotalVolume, 1), M.Name, CadFmt(RB.MassKg, 3)]));
  end
  else if EmptyHint <> '' then
    SetStatus(1, EmptyHint)
  else
    SetStatus(1, 'Peça vazia: comece por um esboço (aba Esboço)');
end;

procedure TMainForm.UpdateCaption;
var
  N: string;
begin
  if Doc.FileName <> '' then
    N := ExtractFileName(Doc.FileName)
  else
    N := Doc.Name;
  if Doc.Modified then
    N := N + ' *';
  Caption := 'MultiCAD - ' + N;
end;

procedure TMainForm.RebuildModel;
begin
  RB.Rebuild;
  View.SetAppearance(Doc.AppearanceColor, CadTextureIndex(Doc.MaterialData.Texture));
  View.ModelChanged;
  RefreshTree;
  UpdatePartStatus;
  if Assigned(FDrawCache) then FDrawCache.Invalidate;
  if FDrawingMode then
  begin
    RebuildDrawingSheet(False);
    SetStatus(0, CadTr('Atualizado com a peça'));
  end;
end;

procedure TMainForm.Modified;
begin
  Doc.Modified := True;
  if Assigned(OnUserEdit) then OnUserEdit(Self);
  UpdateCaption;
  { historia para desfazer (estado depois da alteracao) }
  if Assigned(FUndo) and not PM.Visible then
    FUndo.Push(Doc.ToJSON);
end;

procedure TMainForm.ResetUndo;
begin
  FUndo.Reset(Doc.ToJSON);
end;

procedure TMainForm.RestoreState(const AState: string);
var
  SketchId, I: Integer;
  T: TCadSketchToolKind;
  Err, Fn: string;
  F: TCadFeature;
begin
  if AState = '' then
    Exit;
  SketchId := 0;
  T := tkSelect;
  if Assigned(FEditor) then
  begin
    SketchId := FEditor.Sketch.Id;
    T := FEditor.Session.Tool;
    FreeAndNil(FEditor);
  end;
  Fn := Doc.FileName;
  if Assigned(OnUserEdit) then OnUserEdit(Self);
  if not Doc.LoadFromJSON(AState, Err) then
  begin
    MessageDlg('Não foi possível desfazer: ' + Err, mtError, [mbOK], 0);
    Exit;
  end;
  Doc.FileName := Fn;
  Doc.Modified := True;
  View.Selected.Clear;
  View.HighlightPrefix := '';
  RebuildModel;
  UpdateCaption;
  if FDrawingMode then
    RebuildDrawingSheet(False);
  if SketchId > 0 then
  begin
    F := Doc.FindById(SketchId);
    if F is TCadSketch then
    begin
      FEditor := TCadSketchEditor.Create(View, Doc, RB, TCadSketch(F));
      FEditor.OnChanged := @EditorChanged;
      FEditor.OnStatus := @EditorStatus;
      FEditor.SetTool(T);
      ShowTab(ctSketch);
      EditorStatus(nil);
    end
    else
      ShowTab(ctFeatures);
    UpdateSketchPanel;
  end;
  I := 0;
  if I = 0 then;
end;

procedure TMainForm.UndoClick(Sender: TObject);
begin
  if PM.Visible then
  begin
    SetStatus(1, 'Termine (OK) ou cancele a operação antes de desfazer');
    Exit;
  end;
  if FUndo.CanUndo then
  begin
    RestoreState(FUndo.Undo);
    SetStatus(0, 'Desfeito');
  end
  else
    SetStatus(0, 'Nada para desfazer');
end;

procedure TMainForm.RedoClick(Sender: TObject);
begin
  if PM.Visible then
    Exit;
  if FUndo.CanRedo then
  begin
    RestoreState(FUndo.Redo);
    SetStatus(0, 'Refeito');
  end
  else
    SetStatus(0, 'Nada para refazer');
end;

{ ---------- arvore ---------- }

function ConsumerIndex(D: TCadDocument; SketchId: Integer): Integer;
var
  I, K: Integer;
  Deps: TCadIdArray;
begin
  Result := -1;
  for I := 0 to D.Count - 1 do
  begin
    if D.Feature(I).Kind in [cfSketch, cfPlane, cfAxis, cfOrigin] then
      Continue;
    Deps := D.Feature(I).Dependencies;
    for K := 0 to High(Deps) do
      if Deps[K] = SketchId then
        Exit(I);
  end;
end;

procedure TMainForm.RefreshTree;
var
  Root, N, Sub: TTreeNode;
  I, K, Sel, Roll: Integer;
  F, G: TCadFeature;
  Deps: TCadIdArray;
  RollAdded: Boolean;

  procedure AddRollback;
  begin
    if RollAdded then
      Exit;
    RollAdded := True;
    Tree.Items.AddChildObject(Root, '── Barra de retrocesso ──', Pointer(PtrInt(NODE_ROLLBACK)));
  end;

begin
  FRefreshingTree := True;
  Tree.Items.BeginUpdate;
  try
    Sel := 0;
    F := SelectedFeature;
    if Assigned(F) then
      Sel := F.Id;
    Tree.Items.Clear;
    Root := Tree.Items.AddObject(nil, Doc.Name, Pointer(PtrInt(NODE_PART)));
    if Doc.Material <> '' then
      Tree.Items.AddChildObject(Root, 'Material <' + Doc.Material + '>', Pointer(PtrInt(NODE_MATERIAL)))
    else
      Tree.Items.AddChildObject(Root, 'Material <não especificado>', Pointer(PtrInt(NODE_MATERIAL)));
    Roll := Doc.RollbackIndex;
    RollAdded := False;
    for I := 0 to Doc.Count - 1 do
    begin
      if (Roll >= 0) and (I = Roll) then
        AddRollback;
      F := Doc.Feature(I);
      { esboco usado por uma operacao aparece dentro dela }
      if (F is TCadSketch) and (ConsumerIndex(Doc, F.Id) > I) then
        Continue;
      N := Tree.Items.AddChildObject(Root, F.Name, Pointer(PtrInt(F.Id)));
      if not (F.Kind in [cfSketch, cfPlane, cfAxis, cfOrigin]) then
      begin
        Deps := F.Dependencies;
        for K := 0 to High(Deps) do
        begin
          G := Doc.FindById(Deps[K]);
          if (G is TCadSketch) and (ConsumerIndex(Doc, G.Id) = I) then
          begin
            Sub := Tree.Items.AddChildObject(N, G.Name, Pointer(PtrInt(G.Id)));
            if G.Id = Sel then
              Sub.Selected := True;
          end;
        end;
      end;
      if F.Id = Sel then
        N.Selected := True;
    end;
    AddRollback;
    Root.Expand(False);
  finally
    Tree.Items.EndUpdate;
    FRefreshingTree := False;
  end;
end;

function TMainForm.NodeFeature(N: TTreeNode): TCadFeature;
var
  V: PtrInt;
begin
  Result := nil;
  if N = nil then
    Exit;
  V := PtrInt(N.Data);
  if V > 0 then
    Result := Doc.FindById(V);
end;

function TMainForm.SelectedFeature: TCadFeature;
begin
  Result := NodeFeature(Tree.Selected);
end;

procedure TMainForm.TreeCustomDraw(Sender: TCustomTreeView; Node: TTreeNode;
  State: TCustomDrawState; var DefaultDraw: Boolean);
var
  F: TCadFeature;
  I: Integer;
begin
  DefaultDraw := True;
  if PtrInt(Node.Data) = NODE_ROLLBACK then
  begin
    Sender.Canvas.Font.Color := clSuitePrimary;
    Sender.Canvas.Font.Style := [fsBold];
    Exit;
  end;
  Sender.Canvas.Font.Style := [];
  F := NodeFeature(Node);
  if F = nil then
    Exit;
  I := Doc.IndexOfId(F.Id);
  if F.Suppressed or ((Doc.RollbackIndex >= 0) and (I >= Doc.RollbackIndex)) then
    Sender.Canvas.Font.Color := clSuiteFaint
  else if F.State = fsError then
    Sender.Canvas.Font.Color := clSuiteDanger
  else if F.State = fsWarning then
    Sender.Canvas.Font.Color := clSuiteWarning
  else if (F is TCadSketch) and View.IsHidden(F.Id) then
    Sender.Canvas.Font.Color := clSuiteMuted;
end;

procedure TMainForm.SyncSelectionFromTree;
var
  F: TCadFeature;
begin
  View.Selected.Clear;
  F := SelectedFeature;
  CadLogFeature('SELECT.TREE',F);
  if F = nil then
  begin
    View.HighlightPrefix := '';
    View.Redraw;
    Exit;
  end;
  View.HighlightPrefix := '';
  case F.Kind of
    cfPlane:
      begin
        View.Selected.Add('plane:' + IntToStr(F.Id));
        { Plano selecionado deve ficar visivel na vista 3D, inclusive os
          planos padrao que normalmente ficam ocultos. }
        if (F is TCadPlane) and (TCadPlane(F).PlaneType = ptStandard) then
          View.ShowStdPlane(F.Id, True)
        else
          View.SetHidden(F.Id, False);
      end;
    cfAxis: View.Selected.Add('axis:' + IntToStr(F.Id));
    cfSketch: View.Selected.Add('sketch:' + IntToStr(F.Id));
    cfOrigin: View.Selected.Add('origin');
  else
    View.HighlightPrefix := F.Name + '/';
  end;
  View.Redraw;
  if F.Message <> '' then
    SetStatus(0, F.Name + ': ' + F.Message)
  else
    SetStatus(0, F.Name);
end;

procedure TMainForm.TreeSelect(Sender: TObject; Node: TTreeNode);
begin
  if FRefreshingTree or PM.Visible then
    Exit;
  SyncSelectionFromTree;
  if Assigned(Node) and (PtrInt(Node.Data) = NODE_PART) then
    UpdatePartStatus;
end;

procedure TMainForm.TreeDblClick(Sender: TObject);
var
  F: TCadFeature;
begin
  if Tree.Selected = nil then
    Exit;
  if PtrInt(Tree.Selected.Data) = NODE_MATERIAL then
  begin
    ChooseMaterial;
    Exit;
  end;
  F := SelectedFeature;
  if F = nil then
    Exit;
  if F is TCadPlane then
  begin
    { Duplo clique em qualquer plano orienta a camera normal a ele. A edicao
      de plano criado continua disponivel pelo menu "Editar operacao". }
    View.Selected.Clear;
    View.Selected.Add('plane:' + IntToStr(F.Id));
    if TCadPlane(F).PlaneType = ptStandard then
      View.ShowStdPlane(F.Id, True)
    else
      View.SetHidden(F.Id, False);
    NormalToRef('plane:' + IntToStr(F.Id));
  end
  else if F is TCadSketch then
    EditSketch(TCadSketch(F))
  else if (F is TCadExtrude) or (F is TCadRevolve) or (F is TCadSweep) or (F is TCadHole) or
    (F is TCadPatternBase) or (F is TCadModelThread) or (F is TCadGear) or (F is TCadLoft) or (F is TCadDraft) or (F is TCadRib) then
    BeginEdit(F, False);
end;

procedure TMainForm.TreeEditing(Sender: TObject; Node: TTreeNode; var AllowEdit: Boolean);
var
  F: TCadFeature;
begin
  F := NodeFeature(Node);
  AllowEdit := Assigned(F) and (F.Kind <> cfOrigin) and not PM.Visible and not Assigned(FEditor);
  if PtrInt(Node.Data) = NODE_PART then
    AllowEdit := True;
end;

procedure TMainForm.TreeEdited(Sender: TObject; Node: TTreeNode; var S: string);
var
  F: TCadFeature;
begin
  S := Trim(S);
  if PtrInt(Node.Data) = NODE_PART then
  begin
    if S <> '' then
    begin
      Doc.Name := S;
      Modified;
    end;
    Exit;
  end;
  F := NodeFeature(Node);
  if (F = nil) or (S = '') or (S = F.Name) then
  begin
    if Assigned(F) then
      S := F.Name;
    Exit;
  end;
  if Doc.FindByName(S) <> nil then
  begin
    CadMessageDlg('Já existe uma operação chamada "' + S + '"', mtWarning, [mbOK], 0);
    S := F.Name;
    Exit;
  end;
  RenameFeature(F, S);
  S := F.Name;
end;

procedure TMainForm.RenameFeature(F: TCadFeature; const ANew: string);
var
  Old, J, Err, OldJ, NewJ: string;
  Id: Integer;
begin
  { nomes de faces ("Extrude1/fim") e cotas ("D1@Esboço1") usam o nome:
    atualiza todas as referencias do documento }
  Old := F.Name;
  Id := F.Id;
  J := Doc.ToJSON;
  OldJ := StringToJSONString(Old);
  NewJ := StringToJSONString(ANew);
  J := StringReplace(J, '"' + OldJ + '"', '"' + NewJ + '"', [rfReplaceAll]);
  J := StringReplace(J, 'face:' + OldJ + '/', 'face:' + NewJ + '/', [rfReplaceAll]);
  J := StringReplace(J, '@' + OldJ, '@' + NewJ, [rfReplaceAll]);
  if Doc.LoadFromJSON(J, Err) then
  begin
    RB.Invalidate;
    Modified;
    RebuildModel;
    F := Doc.FindById(Id);
  end
  else
    CadMessageDlg('Não foi possível renomear: ' + Err, mtError, [mbOK], 0);
end;

procedure TMainForm.TreeMouseDown(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
var
  N: TTreeNode;
begin
  if Button = mbRight then
  begin
    N := Tree.GetNodeAt(X, Y);
    if Assigned(N) then
      N.Selected := True;
  end;
end;

procedure TMainForm.MenuPopup(Sender: TObject);
var
  F: TCadFeature;
  I: Integer;
  IsRoll: Boolean;
begin
  F := SelectedFeature;
  IsRoll := Assigned(Tree.Selected) and (PtrInt(Tree.Selected.Data) = NODE_ROLLBACK);
  for I := 0 to TreeMenu.Items.Count - 1 do
    TreeMenu.Items[I].Enabled := Assigned(F) and not PM.Visible and not Assigned(FEditor);
  TreeMenu.Items[0].Enabled := TreeMenu.Items[0].Enabled and
    ((F is TCadExtrude) or (F is TCadRevolve) or (F is TCadSweep) or (F is TCadHole) or
    (F is TCadPatternBase) or (F is TCadModelThread) or (F is TCadGear) or (F is TCadLoft) or (F is TCadDraft) or (F is TCadRib) or
    ((F is TCadPlane) and (TCadPlane(F).PlaneType <> ptStandard)));
  TreeMenu.Items[1].Enabled := Assigned(F) and not PM.Visible and
    ((F is TCadSketch) or (F is TCadPlane));
  TreeMenu.Items[2].Enabled := TreeMenu.Items[1].Enabled;
  if Assigned(F) and F.Suppressed then
    TreeMenu.Items[4].Caption := 'Cancelar supressão'
  else
    TreeMenu.Items[4].Caption := 'Suprimir';
  if Assigned(F) and View.IsHidden(F.Id) then
    TreeMenu.Items[5].Caption := 'Mostrar'
  else
    TreeMenu.Items[5].Caption := 'Ocultar';
  TreeMenu.Items[5].Enabled := TreeMenu.Items[5].Enabled and not (F.Kind in [cfOrigin]);
  TreeMenu.Items[4].Enabled := TreeMenu.Items[4].Enabled and not (F.Kind in [cfOrigin]) and
    not ((F is TCadPlane) and (TCadPlane(F).PlaneType = ptStandard));
  TreeMenu.Items[10].Enabled := (Doc.RollbackIndex >= 0) or IsRoll;
  TreeMenu.Items[11].Enabled := Assigned(F) and ((F is TCadSketch) or (F is TCadPlane)) and
    not PM.Visible;
  TreeMenu.Items[13].Enabled := (F is TCadPlane) and not PM.Visible;
end;

procedure TMainForm.MenuEdit(Sender: TObject);
var
  F: TCadFeature;
begin
  F := SelectedFeature;
  if Assigned(F) then
    BeginEdit(F, False);
end;

procedure TMainForm.MenuEditSketch(Sender: TObject);
var
  F: TCadFeature;
begin
  if PM.Visible then Exit;
  F := SelectedFeature;
  if F is TCadSketch then
  begin
    if Assigned(FEditor) then
    begin
      if FEditor.Sketch = F then Exit;
      ExitSketch(nil);
    end;
    EditSketch(TCadSketch(F));
  end
  else if F is TCadPlane then
  begin
    if Assigned(FEditor) then
      ExitSketch(nil);
    StartSketch('plane:' + IntToStr(F.Id));
  end;
end;

{ a IA do esboco: so figuras 2D, no plano (ou no esboco) clicado. A IA que faz a
  peca e outra coisa, no painel do script }
procedure TMainForm.MenuSketchAI(Sender: TObject);
var F: TCadFeature;
begin
  if PM.Visible then Exit;
  F := SelectedFeature;
  if F is TCadSketch then SketchWithAI('', TCadSketch(F))
  else if F is TCadPlane then SketchWithAI('plane:' + IntToStr(F.Id), nil);
end;

procedure TMainForm.SketchAIClick(Sender: TObject);
begin
  if Assigned(FEditor) and not PM.Visible then SketchWithAI('', FEditor.Sketch);
end;

procedure TMainForm.SketchWithAI(const APlaneRef: string; S: TCadSketch);
var D: TCadSketchAIDialog; R: TCadScriptResult; Ids: TCadIdArray; Ref, Err, Where: string; Fr: TCadFrame; I: Integer; P: TCadFeature;
begin
  if S <> nil then Ref := S.PlaneRef else Ref := APlaneRef;
  if not RB.ResolvePlane(Ref, Fr, Err) then
  begin CadMessageDlg('Não dá para esboçar em "' + Ref + '": ' + Err, mtWarning, [mbOK], 0); Exit; end;
  P := nil; if Pos('plane:', Ref) = 1 then P := Doc.FindById(StrToIntDef(Copy(Ref, 7, MaxInt), 0));
  if P <> nil then Where := P.Name else Where := CadTr('face da peça');
  D := TCadSketchAIDialog.CreateFor(Self, Where, S, @AIConfig, @ConfigureAI, SketchAsk);
  try
    CadLog('SKETCH.AI.OPEN', Ref);
    if D.ShowModal <> mrOK then Exit;
    if S = nil then
    begin
      if Assigned(FEditor) then ExitSketch(nil);
      StartSketch(APlaneRef);
    end
    else if not Assigned(FEditor) or (FEditor.Sketch <> S) then
    begin
      if Assigned(FEditor) then ExitSketch(nil);
      EditSketch(S);
    end;
    if not Assigned(FEditor) then Exit;
    R := CadRunSketchScript(D.Script, FEditor.Sketch, nil, Ids);
    if not R.Ok then begin CadMessageDlg(R.Error, mtWarning, [mbOK], 0); Exit; end;
    FEditor.SetTool(tkSelect); FEditor.Session.ClearSelection; SetLength(FEditor.Session.Selection, Length(Ids));
    for I := 0 to High(Ids) do FEditor.Session.Selection[I] := PickItem(Ids[I], 0);
    FEditor.Session.Solve; FEditor.NormalTo; FEditor.View3DChanged; ShowTab(ctSketch);
    SetStatus(1, CadTr('Figuras da IA inseridas. Ctrl+Z desfaz.'));
    CadLog('SKETCH.AI.INSERT', Format('plane=%s figures=%d', [Ref, Length(Ids)]));
  finally D.Free; end;
end;

procedure TMainForm.MenuSuppress(Sender: TObject);
var
  F: TCadFeature;
begin
  F := SelectedFeature;
  if F = nil then
    Exit;
  F.Suppressed := not F.Suppressed;
  Modified;
  RebuildModel;
end;

procedure TMainForm.MenuHide(Sender: TObject);
var
  F: TCadFeature;
begin
  F := SelectedFeature;
  if F = nil then
    Exit;
  View.SetHidden(F.Id, not View.IsHidden(F.Id));
  if (F is TCadPlane) and (TCadPlane(F).PlaneType = ptStandard) then
    View.ShowStdPlane(F.Id, View.IsHidden(F.Id) = False);
  Tree.Invalidate;
end;

procedure TMainForm.MenuRename(Sender: TObject);
begin
  if Assigned(Tree.Selected) then
    Tree.Selected.EditText;
end;

procedure TMainForm.MenuDelete(Sender: TObject);
var
  F: TCadFeature;
  Err: string;
begin
  F := SelectedFeature;
  if F = nil then
    Exit;
  if CadMessageDlg('Excluir "' + F.Name + '"?', mtConfirmation, [mbYes, mbNo], 0) <> mrYes then
    Exit;
  if not Doc.DeleteFeature(F.Id, Err) then
  begin
    CadMessageDlg(Err, mtWarning, [mbOK], 0);
    Exit;
  end;
  View.Selected.Clear;
  View.HighlightPrefix := '';
  Modified;
  RebuildModel;
end;

procedure TMainForm.MenuRollHere(Sender: TObject);
var
  F: TCadFeature;
begin
  F := SelectedFeature;
  if F = nil then
    Exit;
  Doc.RollbackIndex := Doc.IndexOfId(F.Id);
  Modified;
  RebuildModel;
end;

procedure TMainForm.MenuRollEnd(Sender: TObject);
begin
  Doc.RollbackIndex := -1;
  Modified;
  RebuildModel;
end;

procedure TMainForm.MenuNormalTo(Sender: TObject);
begin
  SyncSelectionFromTree;
  NormalToClick(nil);
end;

procedure TMainForm.ChooseMaterial;
var
  M: string;
  C: Integer;
begin
  M := Doc.Material;
  C := Doc.MaterialColor;
  if not CadChooseMaterial(Self, M, C) then
    Exit;
  Doc.Material := M;
  Doc.MaterialColor := C;
  Modified;
  View.SetAppearance(Doc.AppearanceColor, CadTextureIndex(Doc.MaterialData.Texture));
  RefreshTree;
  UpdatePartStatus;
  if Assigned(FDrawCache) then FDrawCache.Invalidate;
  if FDrawingMode then
  begin
    RebuildDrawingSheet(False);
    SetStatus(0, CadTr('Atualizado com a peça'));
  end;
end;

procedure TMainForm.RefreshModel;
begin
  RebuildModel;
end;

procedure TMainForm.MarkModified;
begin
  Modified;
end;

procedure TMainForm.DoUndo;
begin
  UndoClick(nil);
end;

procedure TMainForm.DoRedo;
begin
  RedoClick(nil);
end;

procedure TMainForm.ApplyMaterial(const AName: string; AColor: Integer);
begin
  Doc.Material := AName;
  Doc.MaterialColor := AColor;
  Modified;
  View.SetAppearance(Doc.AppearanceColor, CadTextureIndex(Doc.MaterialData.Texture));
  RefreshTree;
  UpdatePartStatus;
  if Assigned(FDrawCache) then FDrawCache.Invalidate;
  if FDrawingMode then
  begin
    RebuildDrawingSheet(False);
    SetStatus(0, CadTr('Atualizado com a peça'));
  end;
end;

procedure TMainForm.MaterialMenuEdit(Sender: TObject);
begin
  ChooseMaterial;
end;

procedure TMainForm.MaterialMenuDefault(Sender: TObject);
begin
  Doc.Material := CAD_DEFAULT_MATERIAL;
  Doc.MaterialColor := -1;
  Modified;
  View.SetAppearance(Doc.AppearanceColor, CadTextureIndex(Doc.MaterialData.Texture));
  RefreshTree;
  UpdatePartStatus;
  if Assigned(FDrawCache) then FDrawCache.Invalidate;
  if FDrawingMode then
  begin
    RebuildDrawingSheet(False);
    SetStatus(0, CadTr('Atualizado com a peça'));
  end;
end;

procedure TMainForm.PartMenuRename(Sender: TObject);
begin
  if Assigned(Tree.Items.GetFirstNode) then
    Tree.Items.GetFirstNode.EditText;
end;

procedure TMainForm.PartMenuVolume(Sender: TObject);
var
  Vol: Double;
begin
  if RB.BodyCount = 0 then
  begin
    CadMessageDlg('A peça ainda não tem corpos sólidos.', mtInformation, [mbOK], 0);
    Exit;
  end;
  Vol := RB.TotalVolume;
  UpdatePartStatus;
  CadMessageDlg(Format('Volume total: %s mm³ (%s cm³)',
    [CadFmt(Vol, 2), CadFmt(Vol / 1000.0, 3)]), mtInformation, [mbOK], 0);
end;

procedure TMainForm.PartMenuWeight(Sender: TObject);
var
  M: TCadMaterial;
  Mass: Double;
begin
  if RB.BodyCount = 0 then
  begin
    CadMessageDlg('A peça ainda não tem corpos sólidos.', mtInformation, [mbOK], 0);
    Exit;
  end;
  if not CadFindMaterial(Doc.Material, M) then
    M := CadMaterial(0);
  Mass := RB.MassKg;
  UpdatePartStatus;
  CadMessageDlg(Format('Peso (%s): %s kg (%s g)',
    [M.Name, CadFmt(Mass, 4), CadFmt(Mass * 1000.0, 2)]), mtInformation, [mbOK], 0);
end;

procedure TMainForm.LangComboChange(Sender: TObject);
begin
  ApplyLanguage;
  SaveSettings;
end;

procedure TMainForm.ApplyLanguage;
var
  T: TCadTab;
begin
  Header.Setup('MultiCAD', CadTr('Modelagem paramétrica de peças  /  MultiSuite'), sikCAD);
  if FBtnUndo <> nil then FBtnUndo.Caption := CadTr('Desfazer');
  if FBtnRedo <> nil then FBtnRedo.Caption := CadTr('Refazer');
  if FBtnNew <> nil then FBtnNew.Caption := CadTr('Novo');
  if FBtnOpen <> nil then FBtnOpen.Caption := CadTr('Abrir');
  if FBtnSave <> nil then FBtnSave.Caption := CadTr('Salvar');
  if FBtnSaveAs <> nil then FBtnSaveAs.Caption := CadTr('Salvar como');
  for T := Low(TCadTab) to High(TCadTab) do
    if TabButtons[T] <> nil then
      TabButtons[T].Caption := CadTr(TAB_NAMES[T]);
  if PartMenu <> nil then
  begin
    if PartMenu.Items.Count >= 5 then
    begin
      PartMenu.Items[0].Caption := CadTr('Renomear');
      PartMenu.Items[2].Caption := CadTr('Mostrar volume');
      PartMenu.Items[3].Caption := CadTr('Mostrar peso');
      PartMenu.Items[4].Caption := CadTr('Volume e peso...');
    end;
  end;
  if TreeMenu <> nil then
  begin
    if TreeMenu.Items.Count >= 14 then
    begin
      TreeMenu.Items[0].Caption := CadTr('Editar operação');
      TreeMenu.Items[1].Caption := CadTr('Editar esboço');
      TreeMenu.Items[2].Caption := CadTr('Editar esboço com IA');
      TreeMenu.Items[6].Caption := CadTr('Renomear');
      TreeMenu.Items[7].Caption := CadTr('Excluir');
      TreeMenu.Items[9].Caption := CadTr('Retroceder até aqui');
      TreeMenu.Items[10].Caption := CadTr('Retroceder até o fim');
      TreeMenu.Items[11].Caption := CadTr('Vista (normal ao plano)');
      TreeMenu.Items[13].Caption := CadTr('Novo esboço neste plano');
    end;
  end;
  BuildMainMenu;
  ShowTab(FTab);
  UpdatePartStatus;
end;

procedure TMainForm.MenuSketchOnPlane(Sender: TObject);
var
  F: TCadFeature;
begin
  if PM.Visible then Exit;
  F := SelectedFeature;
  if F is TCadPlane then
  begin
    if Assigned(FEditor) then
      ExitSketch(nil);
    StartSketch('plane:' + IntToStr(F.Id));
  end;
end;

procedure TMainForm.TreeContextPopup(Sender: TObject; MousePos: TPoint; var Handled: Boolean);
var
  N: TTreeNode;
  P: TPoint;
begin
  N := Tree.GetNodeAt(MousePos.X, MousePos.Y);
  if N = nil then
    Exit;
  N.Selected := True;
  P := Tree.ClientToScreen(MousePos);
  case PtrInt(N.Data) of
    NODE_MATERIAL:
      begin
        MatMenu.PopUp(P.X, P.Y);
        Handled := True;
      end;
    NODE_PART:
      begin
        PartMenu.PopUp(P.X, P.Y);
        Handled := True;
      end;
  end;
end;

{ ---------- arquivo ---------- }

function TMainForm.ConfirmDiscard: Boolean;
begin
  if Assigned(FEditor) then
    ExitSketch(nil);
  if PM.Visible then
    EndEdit(False);
  Result := True;
  if not Doc.Modified then
    Exit;
  case CadMessageDlg('Salvar as alterações em "' + Doc.Name + '"?', mtConfirmation,
    [mbYes, mbNo, mbCancel], 0) of
    mrYes:
      begin
        SaveClick(nil);
        Result := not Doc.Modified;
      end;
    mrNo: Result := True;
  else
    Result := False;
  end;
end;

procedure TMainForm.ApplicationError(Sender: TObject; E: Exception);
begin
  CadLogException('Application',E);
  Application.ShowException(E);
end;

procedure TMainForm.AboutClick(Sender: TObject);
var S: string;
begin
  S:='MultiCAD - Maurinsoft / MultiSuite'+LineEnding+
    'Modelagem paramétrica de peças: esboços, extrusões, cortes e revoluções.'+LineEnding+LineEnding+
    'Versão do executável: '+CadExecutableVersion+LineEnding+
    'Compilação: '+{$I %DATE%}+' '+{$I %TIME%}+LineEnding+
    'Executável: '+ParamStr(0)+LineEnding+'Log: '+CadLogPath+LineEnding+
    'Núcleo geométrico: '+KernelText;
  if CadLogError<>'' then S:=S+LineEnding+'Falha no log: '+CadLogError;
  CadMessageDlg('Sobre o MultiCAD',S,mtInformation,[mbOK],0);
end;

function TMainForm.BuildAIDiagnostic: string;
const StateText: array[TCadFeatureState] of string = ('OK', 'AVISO', 'ERRO');
var Lines: TStringList; F: TCadFeature; I, K, Problems: Integer; Deps: TCadIdArray;
    Info, DependencyText: string;
begin
  Lines := TStringList.Create;
  try
    Lines.Add('Diagnóstico MultiCAD para revisão assistida por IA');
    Lines.Add('Analise as operações e dependências abaixo. Identifique a causa provável,');
    Lines.Add('sugira passos de reprodução e correções verificáveis. Não presuma que');
    Lines.Add('uma operação sem erro produz a geometria correta. Não altere a peça sem autorização.');
    Lines.Add('Versão: ' + CadExecutableVersion);
    Lines.Add('Núcleo: ' + KernelText);
    Lines.Add(Format('Operações: %d; corpos: %d; volume: %s mm3; retrocesso: %d',
      [Doc.Count, RB.BodyCount, CadFmt(RB.TotalVolume, 3), Doc.RollbackIndex]));
    Lines.Add('Edição de esboço: ' + BoolToStr(Assigned(FEditor), True));
    Lines.Add('Edição de operação: ' + BoolToStr(PM.Visible, True));
    Problems := 0;
    for I := 0 to Doc.Count - 1 do
    begin
      F := Doc.Feature(I);
      Deps := F.Dependencies;
      DependencyText := '';
      for K := 0 to High(Deps) do
      begin
        if K > 0 then DependencyText := DependencyText + ',';
        DependencyText := DependencyText + IntToStr(Deps[K]);
        if Doc.FindById(Deps[K]) = nil then DependencyText := DependencyText + '(ausente)';
      end;
      Info := Format('id=%d tipo=%s estado=%s suprimida=%s deps=[%s]',
        [F.Id, F.ClassName, StateText[F.State], BoolToStr(F.Suppressed, True), DependencyText]);
      if F.Message <> '' then Info := Info + ' mensagem=' + F.Message;
      if (F.State <> fsOk) and not F.Suppressed then Inc(Problems);
      Lines.Add(Info);
    end;
    F := SelectedFeature;
    if Assigned(F) then Lines.Add('Operação selecionada: ' + IntToStr(F.Id));
    Lines.Add('Avisos/erros ativos reportados: ' + IntToStr(Problems));
    Lines.Add('Descreva o comando, o resultado esperado e o resultado observado:');
    Result := Lines.Text;
  finally
    Lines.Free;
  end;
end;

procedure TMainForm.CopyAIDiagnosticClick(Sender: TObject);
begin
  Clipboard.AsText := BuildAIDiagnostic;
  SetStatus(0, 'Diagnóstico copiado. Revise o conteúdo antes de compartilhar com uma IA.');
end;

procedure TMainForm.ReviewAIModelClick(Sender: TObject);
var Question, Model, PortText, Reply, Err, Snapshot, Candidate, Summary, Fn: string;
    Port: Integer; P: TCadAIProposal; WasModified: Boolean;
begin
  if PM.Visible or Assigned(FEditor) or FPendingSketch then
  begin
    CadMessageDlg('Conclua ou cancele a edição atual antes da revisão por IA.', mtInformation, [mbOK], 0);
    Exit;
  end;
  Question := '';
  if not InputQuery('Revisão por IA', 'Qual operação está errada? Informe o resultado esperado.', Question) then Exit;
  if Trim(Question) = '' then Exit;
  PortText := GetEnvironmentVariable('MULTICAD_AI_PORT');
  if PortText = '' then PortText := '11434';
  if not InputQuery('Servidor local', 'Porta HTTP local (Ollama ou llama.cpp):', PortText) then Exit;
  Port := StrToIntDef(PortText, 0);
  if (Port < 1) or (Port > 65535) then
  begin
    CadMessageDlg('Porta inválida.', mtError, [mbOK], 0); Exit;
  end;
  Model := GetEnvironmentVariable('MULTICAD_AI_MODEL');
  if not InputQuery('Modelo local', 'Nome exato do modelo servido pela API:', Model) then Exit;
  if Trim(Model) = '' then Exit;
  if CadMessageDlg('Enviar a descrição e o diagnóstico da peça somente ao servidor local 127.0.0.1:'+
    IntToStr(Port)+'? A IA não receberá o arquivo .mcad completo e não poderá alterar a peça diretamente.',
    mtConfirmation, [mbYes, mbNo], 0) <> mrYes then Exit;
  Snapshot := Doc.ToJSON;
  if not RequestCadReview(Self, Port, Model, Question,
    BuildAIDiagnostic + LineEnding + CadAIEditableParameters(Doc), Reply, Err) then
  begin
    CadMessageDlg('Falha no servidor de IA local: '+Err, mtError, [mbOK], 0); Exit;
  end;
  if not CadAIParseProposal(Reply, P, Err) then
  begin
    CadMessageDlg('A resposta não contém uma proposta válida. Nenhuma alteração foi aplicada.'+
      LineEnding+Err+LineEnding+Copy(Reply,1,3000), mtWarning, [mbOK], 0); Exit;
  end;
  if P.FeatureId = 0 then
  begin
    CadMessageDlg('Análise da IA (sem alteração automática):'+LineEnding+P.Analysis,
      mtInformation, [mbOK], 0); Exit;
  end;
  if Doc.ToJSON <> Snapshot then
  begin
    CadMessageDlg('A peça foi modificada durante a análise. Solicite nova revisão.', mtWarning, [mbOK], 0); Exit;
  end;
  if not CadAIPreview(Snapshot, P, RB.UseOcct, RB.ChordTol, Candidate, Summary, Err) then
  begin
    CadMessageDlg('Análise da IA:'+LineEnding+P.Analysis+LineEnding+LineEnding+
      'Proposta rejeitada pelo MultiCAD: '+Err, mtWarning, [mbOK], 0); Exit;
  end;
  if CadMessageDlg('Análise da IA:'+LineEnding+P.Analysis+LineEnding+LineEnding+
    'Resultado da validação geométrica:'+LineEnding+Summary+LineEnding+LineEnding+
    'Aplicar somente esta alteração? Você poderá desfazer.', mtConfirmation, [mbYes, mbNo], 0) <> mrYes then Exit;
  if Doc.ToJSON <> Snapshot then Exit;
  Fn := Doc.FileName; WasModified := Doc.Modified;
  try
    if not Doc.LoadFromJSON(Candidate, Err) then raise Exception.Create(Err);
    Doc.FileName := Fn;
    View.Selected.Clear; View.HighlightPrefix := '';
    Tree.Selected := nil;
    RB.Invalidate; RebuildModel;
    if RB.Rebuild <> 0 then raise Exception.Create('A reconstrução final falhou.');
    Modified;
    SetStatus(0, 'Alteração da IA aplicada após validação. Use Desfazer para reverter.');
  except
    on E: Exception do
    begin
      if Doc.LoadFromJSON(Snapshot, Err) then
      begin
        Doc.FileName := Fn; Doc.Modified := WasModified;
        RB.Invalidate; RebuildModel; UpdateCaption;
      end
      else CadMessageDlg('Falha ao recuperar a peça: '+Err, mtError, [mbOK], 0);
      CadMessageDlg('Não foi possível aplicar a proposta: '+E.Message, mtError, [mbOK], 0);
    end;
  end;
end;

procedure TMainForm.LogClick(Sender: TObject);
begin
  if (CadLogPath='') or not FileExists(CadLogPath) then
    CadMessageDlg('Log indisponivel: '+CadLogError,mtWarning,[mbOK],0)
  else if not OpenDocument(CadLogPath) then
    CadMessageDlg('Nao foi possivel abrir o log: '+CadLogPath,mtWarning,[mbOK],0);
end;

procedure TMainForm.NewClick(Sender: TObject);
begin
  if not ConfirmDiscard then
    Exit;
  if Assigned(OnOtherFile) then OnOtherFile(Self);
  CadLog('DOCUMENT.NEW','nova peca');
  FLastSketchId:=0;FPendingSketch:=False;
  Tree.Selected:=nil;
  Doc.NewPart;
  RB.Invalidate;
  View.Selected.Clear;
  RebuildModel;
  View.SetView(svIso);
  UpdateCaption;
  ResetUndo;
end;

function TMainForm.OpenFile(const AFile: string): Boolean;
var
  Err: string;
begin
  if PM.Visible then EndEdit(False);
  if Assigned(FEditor) then ExitSketch(nil);
  if Assigned(OnOtherFile) then OnOtherFile(Self);
  CadLog('DOCUMENT.OPEN',AFile);
  Result := Doc.LoadFromFile(AFile, Err);
  if not Result then
  begin
    CadLog('ERROR.FILE',AFile+': '+Err);
    CadMessageDlg('Não foi possível abrir "' + AFile + '":' + LineEnding + Err, mtError, [mbOK], 0);
    Exit;
  end;
  FLastSketchId:=0;FPendingSketch:=False;
  Tree.Selected:=nil;
  RB.Invalidate;
  View.Selected.Clear;
  RebuildModel;
  View.SetView(svIso);
  UpdateCaption;
  ResetUndo;
end;

procedure TMainForm.OpenClick(Sender: TObject);
var
  D: TOpenDialog;
begin
  if not ConfirmDiscard then
    Exit;
  D := TOpenDialog.Create(Self);
  try
    D.Filter := 'Peça MultiCAD (*.mcad)|*.mcad|Todos os arquivos|*.*';
    if D.Execute then
      OpenFile(D.FileName);
  finally
    D.Free;
  end;
end;

procedure TMainForm.SetNewTarget(const AFile: string);
begin
  if FileExists(AFile) then raise Exception.Create('Arquivo ja existe: ' + AFile);
  if not SameText(ExtractFileExt(AFile), '.mcad') then raise Exception.Create('Esperado arquivo .mcad');
  Doc.FileName := ExpandFileName(AFile);
  UpdateCaption;
end;

function TMainForm.SaveTo(const AFile: string): Boolean;
var
  Err: string;
begin
  SavingAs := True;
  try
    if Assigned(OnOtherFile) and not SameFileName(ExpandFileName(AFile), ExpandFileName(Doc.FileName)) then OnOtherFile(Self);
  finally SavingAs := False; end;
  CadLog('DOCUMENT.SAVE',AFile);
  Result := Doc.SaveToFile(AFile, Err);
  if not Result then
  begin
    CadLog('ERROR.FILE',AFile+': '+Err);
    CadMessageDlg('Não foi possível salvar:' + LineEnding + Err, mtError, [mbOK], 0);
  end
  else if Assigned(OnSaved) then OnSaved(Self);
  UpdateCaption;
end;

procedure TMainForm.SaveClick(Sender: TObject);
begin
  if Doc.FileName = '' then
    SaveAsClick(Sender)
  else
    SaveTo(Doc.FileName);
end;

procedure TMainForm.SaveAsClick(Sender: TObject);
var
  D: TSaveDialog;
begin
  D := TSaveDialog.Create(Self);
  try
    D.Filter := 'Peça MultiCAD (*.mcad)|*.mcad';
    D.DefaultExt := 'mcad';
    D.FileName := Doc.Name + MCAD_EXT;
    D.Options := D.Options + [ofOverwritePrompt];
    if D.Execute then
      SaveTo(D.FileName);
  finally
    D.Free;
  end;
end;

procedure TMainForm.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  CadLog('WINDOW.CLOSE_REQUEST',Caption);
  CanClose := ConfirmDiscard;
  CadLog('WINDOW.CLOSE_ALLOWED',BoolToStr(CanClose,True));
end;

{ ---------- esboco ---------- }

function TMainForm.SelectedPlaneRef: string;
var
  I: Integer;
  S: string;
begin
  Result := '';
  for I := 0 to View.Selected.Count - 1 do
  begin
    S := View.Selected[I];
    if (Pos('plane:', S) = 1) or (Pos('face:', S) = 1) then
      Exit(S);
  end;
end;

procedure TMainForm.SketchClick(Sender: TObject);
var
  R: string;
begin
  if Assigned(FEditor) or PM.Visible then
    Exit;
  { o plano marcado (na arvore ou na vista) e o plano do esboco }
  R := SelectedPlaneRef;
  if (R = '') and (SelectedFeature is TCadPlane) then
    R := 'plane:' + IntToStr(SelectedFeature.Id);
  if R <> '' then
  begin
    StartSketch(R);
    Exit;
  end;
  ChoosePlaneForSketch;
end;

procedure TMainForm.ChoosePlaneForSketch;
var
  F: TForm;
  L: TListBox;
  B: TButton;
  Lb: TLabel;
  I: Integer;
  Ids: array of Integer;
  R: TModalResult;
begin
  { nada marcado: escolher o plano (ou clicar numa face plana na vista) }
  F := TForm.CreateNew(Self);
  try
    F.Caption := 'Plano do esboço';
    F.BorderStyle := bsDialog;
    F.Position := poOwnerFormCenter;
    F.Width := 340;
    F.Height := 320;
    Lb := TLabel.Create(F);
    Lb.Parent := F;
    Lb.SetBounds(12, 10, 316, 18);
    Lb.Caption := 'Escolha o plano onde desenhar:';
    L := TListBox.Create(F);
    L.Parent := F;
    L.SetBounds(12, 32, 316, 190);
    SetLength(Ids, 0);
    for I := 0 to Doc.Count - 1 do
      if (Doc.Feature(I) is TCadPlane) and not Doc.Feature(I).Suppressed then
      begin
        L.Items.Add(Doc.Feature(I).Name);
        SetLength(Ids, Length(Ids) + 1);
        Ids[High(Ids)] := Doc.Feature(I).Id;
      end;
    L.ItemIndex := 0;
    B := TButton.Create(F);
    B.Parent := F;
    B.SetBounds(12, 234, 316, 30);
    B.Caption := 'Clicar numa face plana da peça...';
    B.ModalResult := mrRetry;
    B := TButton.Create(F);
    B.Parent := F;
    B.SetBounds(150, 270, 86, 30);
    B.Caption := 'Esboçar';
    B.Default := True;
    B.ModalResult := mrOK;
    B := TButton.Create(F);
    B.Parent := F;
    B.SetBounds(242, 270, 86, 30);
    B.Caption := 'Cancelar';
    B.Cancel := True;
    B.ModalResult := mrCancel;
    L.OnDblClick := nil;
    R := F.ShowModal;
    if (R = mrOK) and (L.ItemIndex >= 0) then
    begin
      StartSketch('plane:' + IntToStr(Ids[L.ItemIndex]));
      Exit;
    end;
    if R <> mrRetry then
      Exit;
  finally
    F.Free;
  end;
  { escolher na vista: mostra os planos padrao e espera o clique }
  FPendingSketch := True;
  View.PickEdges := False;
  View.ShowStdPlane(MCAD_ID_FRONTAL, True);
  View.ShowStdPlane(MCAD_ID_SUPERIOR, True);
  View.ShowStdPlane(MCAD_ID_LATERAL, True);
  View.Selected.Clear;
  SetStatus(1, 'Selecione um plano ou uma face plana para o esboço (Esc cancela)');
end;

procedure TMainForm.StartSketch(const APlaneRef: string);
var
  S: TCadSketch;
  Fr: TCadFrame;
  Err: string;
begin
  CadLog('SKETCH.CREATE',APlaneRef);
  FPendingSketch := False;
  View.PickEdges := True;
  View.ShowStdPlane(MCAD_ID_FRONTAL, False);
  View.ShowStdPlane(MCAD_ID_SUPERIOR, False);
  View.ShowStdPlane(MCAD_ID_LATERAL, False);
  if not RB.ResolvePlane(APlaneRef, Fr, Err) then
  begin
    CadMessageDlg('Não dá para esboçar em "' + APlaneRef + '": ' + Err, mtWarning, [mbOK], 0);
    Exit;
  end;
  S := Doc.AddSketch(APlaneRef);
  Modified;
  RebuildModel;
  EditSketch(S);
end;

procedure TMainForm.EditSketch(S: TCadSketch);
begin
  CadLogFeature('SKETCH.EDIT',S);
  if PM.Visible then
    EndEdit(False);
  FreeAndNil(FEditor);
  View.Selected.Clear;
  View.HighlightPrefix := '';
  FEditor := TCadSketchEditor.Create(View, Doc, RB, S);
  FEditor.OnChanged := @EditorChanged;
  FEditor.OnStatus := @EditorStatus;
  FEditor.NormalTo;
  FEditor.SetTool(tkLine);
  ShowTab(ctSketch);
  EditorStatus(nil);
  UpdateSketchPanel;
end;

procedure TMainForm.ExitSketch(Sender: TObject);
var
  S: TCadSketch;
  I: Integer;
begin
  if FEditor = nil then
    Exit;
  S := FEditor.Sketch;
  CadLogFeature('SKETCH.EXIT',S);
  if Assigned(S) then
    FLastSketchId := S.Id;
  FreeAndNil(FEditor);
  View.Selected.Clear;
  if FLastSketchId > 0 then
    View.Selected.Add('sketch:' + IntToStr(FLastSketchId));
  SetStatus(0, '');
  UpdateSketchPanel;
  RebuildModel;
  { The tree and viewport must point to the sketch just completed. }
  for I:=0 to Tree.Items.Count-1 do
    if PtrInt(Tree.Items[I].Data)=FLastSketchId then
    begin Tree.Selected:=Tree.Items[I];Tree.Items[I].MakeVisible;Break;end;
  ShowTab(ctFeatures);
end;

procedure TMainForm.ToolClick(Sender: TObject);
var
  T: TCadSketchToolKind;
  P: TCadVec2;
  Txt, Err: string;
  D1, D2: Double;
  K: Integer;
begin
  if FEditor = nil then
    Exit;
  T := TCadSketchToolKind(TComponent(Sender).Tag);
  { chanfro com duas linhas (ou o ponto do canto) ja selecionadas:
    aplica direto, como no SolidWorks }
  { filete com o canto ja selecionado: aplica direto, como o chanfro }
  if (T = tkFillet) and FEditor.Session.CornerFromSelection(P) then
  begin
    Txt := FormatFloat('0.###', FEditor.Session.FilletRadius);
    if InputQuery('Filete de esboço', 'Raio (mm):', Txt) and Doc.Eval(Txt, D1, Err) then
      if not FEditor.Session.FilletCorner(P, D1) then
        SetStatus(1, FEditor.Session.LastMessage)
      else
        FEditor.Session.FilletRadius := D1;
    FEditor.Session.ClearSelection;
    FEditor.View3DChanged;
  end;
  if (T = tkChamfer) and FEditor.Session.CornerFromSelection(P) then
  begin
    Txt := FormatFloat('0.###', FEditor.Session.ChamferD1);
    if InputQuery('Chanfro', 'Distância ou "d1 x d2" (mm):', Txt) then
    begin
      Txt := StringReplace(LowerCase(Trim(Txt)), '×', 'x', [rfReplaceAll]);
      K := Pos('x', Txt);
      if K > 0 then
      begin
        if Doc.Eval(Copy(Txt, 1, K - 1), D1, Err) and Doc.Eval(Copy(Txt, K + 1, MaxInt), D2, Err) then
          FEditor.Session.ChamferCorner(P, D1, D2);
      end
      else if Doc.Eval(Txt, D1, Err) then
        FEditor.Session.ChamferCorner(P, D1, D1);
    end;
    FEditor.Session.ClearSelection;
    FEditor.View3DChanged;
  end;
  FEditor.SetTool(T);
  ShowTab(ctSketch);
end;

procedure TMainForm.RelationClick(Sender: TObject);
begin
  if FEditor = nil then
    Exit;
  FEditor.AddRelation(TConstraintKind(TComponent(Sender).Tag));
end;

procedure TMainForm.RelationMenuClick(Sender: TObject);
var
  P: TPoint;
begin
  if FEditor = nil then
    Exit;
  P := TControl(Sender).ClientToScreen(Point(0, TControl(Sender).Height));
  RelMenu.PopUp(P.X, P.Y);
end;

procedure TMainForm.GridClick(Sender: TObject);
begin
  if Assigned(FEditor) then
  begin
    FEditor.SetGrid(not FEditor.Grid, FEditor.Session.GridSnap);
    ShowTab(ctSketch);
  end;
end;

procedure TMainForm.GridSnapClick(Sender: TObject);
begin
  if Assigned(FEditor) then
  begin
    FEditor.SetGrid(True, not FEditor.Session.GridSnap);
    ShowTab(ctSketch);
  end;
end;

procedure TMainForm.PrevViewClick(Sender: TObject);
begin
  View.PreviousView;
end;

procedure TMainForm.WheelClick(Sender: TObject);
begin
  View.ReverseWheel := not View.ReverseWheel;
  SaveSettings;
  ShowTab(ctView);
end;

function SettingsFile: string;
begin
  Result := IncludeTrailingPathDelimiter(GetAppConfigDir(False)) + 'multicad.ini';
end;

procedure TMainForm.LoadSettings;
var
  L: TStringList;
begin
  if not FileExists(SettingsFile) then
    Exit;
  L := TStringList.Create;
  try
    try
      L.LoadFromFile(SettingsFile);
      View.ReverseWheel := L.Values['reverse_wheel'] = '1';
      RB.UseOcct := L.Values['kernel'] <> 'pascal';
      if L.Values['lang'] <> '' then
      begin
        CadSetLang(CadLangFromCode(L.Values['lang']));
        Header.SyncLanguage;
        ApplyLanguage;
      end;
    except
      on E:Exception do CadLogException('ler configuracao '+SettingsFile,E);
    end;
  finally
    L.Free;
  end;
end;

procedure TMainForm.SaveSettings;
var
  L: TStringList;
begin
  L := TStringList.Create;
  try
    try
      ForceDirectories(ExtractFilePath(SettingsFile));
      if View.ReverseWheel then
        L.Values['reverse_wheel'] := '1'
      else
        L.Values['reverse_wheel'] := '0';
      if RB.UseOcct then
        L.Values['kernel'] := 'occt'
      else
        L.Values['kernel'] := 'pascal';
      L.Values['lang'] := CAD_LANG_CODES[CadCurrentLang];
      L.SaveToFile(SettingsFile);
    except
      on E:Exception do CadLogException('salvar configuracao '+SettingsFile,E);
    end;
  finally
    L.Free;
  end;
end;

procedure TMainForm.FormKeyPress(Sender: TObject; var Key: Char);
begin
  { com a ferramenta no meio (1 clique), digitar um numero abre a caixa da
    medida, como no SolidWorks }
  if Assigned(FEditor) and not FEditor.Typing and not (ActiveControl is TCustomEdit) and
    (Key in ['0'..'9', '.', ',']) and FEditor.Session.CanType then
  begin
    if FEditor.BeginTyping(Key) then
      Key := #0;
  end;
end;

procedure TMainForm.DeleteSketchClick(Sender: TObject);
begin
  if Assigned(FEditor) then
    FEditor.DeleteSelection;
end;

procedure TMainForm.EditorChanged(Sender: TObject);
begin
  if FEditor<>nil then CadLogFeature('SKETCH.CHANGE',FEditor.Sketch);
  Modified;
  UpdateSketchPanel;
end;

procedure TMainForm.UpdateSketchPanel;
var
  St: Integer;
  T, HintText: string;
  Tool, K: TCadSketchToolKind;
  DrawGeometry: Boolean;
begin
  SketchPanel.Visible := Assigned(FEditor);
  if FEditor = nil then
    Exit;
  FUpdatingPanel := True;
  try
    SketchTitle.Caption := 'Esboço: ' + FEditor.Sketch.Name;
    Tool := FEditor.Session.Tool;
    T := FEditor.Session.SelectionText;
    St := FEditor.Session.SelectionConstructionState;
    if T = '' then T := 'Nada selecionado.';
    SketchSel.Caption := CAD_TOOL_NAMES[Tool] + LineEnding + T;
    DrawGeometry := Tool in [tkLine, tkRectangle, tkCircle, tkArc3P,
      tkCenterline, tkPoint, tkArcCenter, tkArcTangent, tkPen];
    LineKind.Visible := DrawGeometry or ((Tool=tkSelect) and (St<>0));
    if Tool in [tkLine, tkCenterline] then begin
      LineKind.Caption := 'Tipo de linha';
      if LineKind.Items[0]<>'Linha normal (contorno da peça)' then begin
        LineKind.Items[0] := 'Linha normal (contorno da peça)';
        LineKind.Items[1] := 'Linha de apoio (tracejada)';
      end;
    end else begin
      LineKind.Caption := 'Tipo de geometria';
      if LineKind.Items[0]<>'Contorno da peça' then begin
        LineKind.Items[0] := 'Contorno da peça';
        LineKind.Items[1] := 'Geometria de apoio (tracejada)';
      end;
    end;
    { a caneta explica mais: o painel cresce so para ela }
    if Tool = tkPen then SketchPanel.Height := 292 else SketchPanel.Height := 182;
    if LineKind.Visible then begin
      SketchHint.Height := SketchPanel.Height - 146;
      if (Tool=tkSelect) and (St<>0) then
        HintText := 'A escolha altera a geometria selecionada.'
      else if Tool=tkPen then begin
        HintText := CadTr('Desenhe à mão livre, com a caneta da mesa digitalizadora ou o mouse. O traço vira linhas, arcos ou círculo. Termine perto do começo para fechar o contorno. Depois use Cota inteligente para acertar as medidas.');
      end
      else HintText := 'A escolha vale para a próxima geometria desenhada.';
    end else begin
      SketchHint.Height := 110;
      case Tool of
        tkDimension: HintText := 'Selecione uma reta, círculo ou dois pontos. Mova o mouse para escolher X, Y ou comprimento real e clique para confirmar. Também aceita pontos de esboços anteriores visíveis.';
        tkTrim: HintText := 'Clique no trecho de reta que deseja remover, entre as interseções mais próximas. Sem interseções, remove a reta inteira. Esc termina; Ctrl+Z desfaz.';
        tkChamfer: HintText := 'Clique perto do encontro de duas retas para aplicar o chanfro. Digite as distâncias durante a operação.';
        tkFillet: HintText := 'Clique perto do encontro de duas retas para arredondar o canto. Digite o raio durante a operação.';
        tkPolygon: HintText := 'Clique o centro e depois um vértice. Digite o número de lados.';
        tkSlot: HintText := 'Clique os dois centros do rasgo e depois um ponto que dá a largura.';
        tkExtend: HintText := 'Clique perto da ponta solta de uma reta para prolongá-la até a próxima entidade.';
        tkEllipse: HintText := 'Clique o centro, o fim do eixo maior e um ponto que dá o semieixo menor.';
        tkSpline: HintText := 'Clique os pontos por onde a curva passa. Esc ou duplo clique termina; clicar no primeiro ponto fecha a curva.';
      else
        HintText := 'Clique na geometria para selecioná-la. Selecione uma linha ou curva para consultar suas propriedades e trocar o tipo.';
      end;
    end;
    SketchHint.Caption := HintText;
    for K := Low(TCadSketchToolKind) to High(TCadSketchToolKind) do
      if Assigned(FToolButtons[K]) then
        if K=Tool then FToolButtons[K].SetLook(sbsSolid, clSuitePrimary)
        else FToolButtons[K].SetLook(sbsSoft, clSuitePrimary);
    case St of
      1: LineKind.ItemIndex := 0;
      2: LineKind.ItemIndex := 1;
      3: LineKind.ItemIndex := -1;
    else
      if FEditor.Session.ConstructionMode then
        LineKind.ItemIndex := 1
      else
        LineKind.ItemIndex := 0;
    end;
  finally
    FUpdatingPanel := False;
  end;
end;

procedure TMainForm.LineKindClick(Sender: TObject);
begin
  if FUpdatingPanel or (FEditor = nil) or (LineKind.ItemIndex < 0) then
    Exit;
  if FEditor.Session.SelectionConstructionState <> 0 then
    FEditor.Session.SetSelectionConstruction(LineKind.ItemIndex = 1)
  else
    FEditor.Session.ConstructionMode := LineKind.ItemIndex = 1;
  FEditor.View3DChanged;
  Modified;
  UpdateSketchPanel;
end;

procedure TMainForm.EditorStatus(Sender: TObject);
begin
  if Assigned(FEditor) then
  begin
    SetStatus(1, FEditor.StatusText);
    SetStatus(0, CAD_TOOL_NAMES[FEditor.Session.Tool] + '   |   ' + FEditor.CursorText);
  end;
end;

{ ---------- operacoes ---------- }

function TMainForm.FindSketchForFeature: TCadSketch;
var
  I, Id: Integer;
  F: TCadFeature;
begin
  Result := nil;
  if Assigned(FEditor) then
  begin
    Result := FEditor.Sketch;
    ExitSketch(nil);
    Exit;
  end;
  for I := 0 to View.Selected.Count - 1 do
    if Pos('sketch:', View.Selected[I]) = 1 then
    begin
      Id := StrToIntDef(Copy(View.Selected[I], 8, MaxInt), 0);
      F := Doc.FindById(Id);
      if F is TCadSketch then Exit(TCadSketch(F));
    end;
  F := SelectedFeature;
  if F is TCadSketch then Exit(TCadSketch(F));
  if FLastSketchId > 0 then
  begin
    F := Doc.FindById(FLastSketchId);
    if (F is TCadSketch) and (ConsumerIndex(Doc, FLastSketchId) < 0) and
      (TCadSketch(F).EntityCount > 0) then Exit(TCadSketch(F));
    FLastSketchId := 0;
  end;
  { o ultimo esboco ainda nao usado }
  for I := Doc.Count - 1 downto 0 do
    if (Doc.Feature(I) is TCadSketch) and (ConsumerIndex(Doc, Doc.Feature(I).Id) < 0) and
      (TCadSketch(Doc.Feature(I)).EntityCount > 0) then
      Exit(TCadSketch(Doc.Feature(I)));
end;

procedure TMainForm.ExtrudeClick(Sender: TObject);
var
  S: TCadSketch;
  X: TCadExtrude;
  IsCut: Boolean;
begin
  if PM.Visible then
  begin
    CadLog('COMMAND.BLOCKED','extrusao: confirme ou cancele a operacao aberta');
    SetStatus(0,'Confirme (OK) ou cancele a operação aberta antes de criar outro corte ou ressalto.');
    Exit;
  end;
  IsCut := Sender = nil;
  S := FindSketchForFeature;
  if S = nil then
  begin
    CadLog('ERROR.SELECTION','extrusao: nenhum esboco disponivel; view='+View.Selected.CommaText);
    CadMessageDlg('Selecione um esboço (ou crie um na aba Esboço).', mtInformation, [mbOK], 0);
    Exit;
  end;
  CadLogFeature('EXTRUDE.SKETCH cut='+BoolToStr(IsCut,True),S);
  X := Doc.AddExtrude(S.Id, 10, IsCut);
  BeginEdit(X, True);
end;

procedure TMainForm.CutClick(Sender: TObject);
begin
  ExtrudeClick(nil);
end;

procedure TMainForm.RevolveClick(Sender: TObject);
var
  S: TCadSketch;
  R: TCadRevolve;
begin
  if PM.Visible then
    Exit;
  S := FindSketchForFeature;
  if S = nil then
  begin
    CadMessageDlg('Selecione um esboço com uma linha de centro.', mtInformation, [mbOK], 0);
    Exit;
  end;
  R := Doc.AddRevolve(S.Id, 360, Sender = nil);
  BeginEdit(R, True);
end;

procedure TMainForm.RevolveCutClick(Sender: TObject);
begin
  RevolveClick(nil);
end;

{ Esboco que serve de caminho: um so contorno aberto de linhas e arcos. }
function IsSweepPath(S: TCadSketch): Boolean;
var
  L: TCadLoop;
  E: string;
begin
  Result := Assigned(S) and CadSketchOpenChain(S, L, E);
end;

{ Esboco que serve de perfil: ao menos uma regiao fechada. }
function IsSweepProfile(S: TCadSketch): Boolean;
var
  P: TCadProfileResult;
begin
  Result := False;
  if not Assigned(S) then
    Exit;
  P := CadSketchProfiles(S);
  Result := P.Ok and (Length(P.Regions) > 0);
end;

function IdsText(const A: TCadIdArray): string;
var I: Integer;
begin
  Result := '';
  for I := 0 to High(A) do
  begin
    if I > 0 then Result := Result + ',';
    Result := Result + IntToStr(A[I]);
  end;
end;

procedure TMainForm.LoftClick(Sender: TObject);
var
  L: TCadLoft;
  I, K: Integer;
  F: TCadFeature;
  Ids: array of Integer;
  Used: Boolean;
begin
  if PM.Visible or Assigned(FEditor) then
    Exit;
  Ids := nil;
  { os esbocos selecionados, na ordem em que foram clicados }
  for I := 0 to View.Selected.Count - 1 do
    if Pos('sketch:', View.Selected[I]) = 1 then
    begin
      F := Doc.FindById(StrToIntDef(Copy(View.Selected[I], 8, MaxInt), 0));
      if (F is TCadSketch) and IsSweepProfile(TCadSketch(F)) then
        Insert(F.Id, Ids, Length(Ids));
    end;
  { sem selecao: os dois ultimos esbocos fechados que nenhuma operacao usa }
  if Length(Ids) < 2 then
  begin
    Ids := nil;
    for I := Doc.Count - 1 downto 0 do
    begin
      F := Doc[I];
      if not (F is TCadSketch) or not IsSweepProfile(TCadSketch(F)) then Continue;
      Used := False;
      for K := 0 to Doc.Count - 1 do
        if (Doc[K] <> F) and not (Doc[K] is TCadSketch) and
           (Pos(',' + IntToStr(F.Id) + ',', ',' + IdsText(Doc[K].Dependencies) + ',') > 0) then
          Used := True;
      if not Used then Insert(F.Id, Ids, 0);
      if Length(Ids) = 2 then Break;
    end;
  end;
  if Length(Ids) < 2 then
  begin
    CadMessageDlg('Desenhe dois ou mais esboços fechados (em planos diferentes) e selecione-os na ordem ' +
      'com Ctrl antes de clicar em Ressalto por loft.', mtInformation, [mbOK], 0);
    Exit;
  end;
  L := TCadLoft.Create;
  L.Sections := Ids;
  Doc.AddFeature(L);
  BeginEdit(L, True);
end;

procedure TMainForm.SweepClick(Sender: TObject);
var
  S, Other: TCadSketch;
  W: TCadSweep;
  I, Id: Integer;
  F: TCadFeature;
  IsCut: Boolean;

  { o esboco nao usado mais recente (diferente de S) que passa no teste }
  function FreeSketch(WantPath: Boolean): TCadSketch;
  var
    K: Integer;
    G: TCadFeature;
  begin
    Result := nil;
    { primeiro os esbocos selecionados }
    for K := 0 to View.Selected.Count - 1 do
      if Pos('sketch:', View.Selected[K]) = 1 then
      begin
        G := Doc.FindById(StrToIntDef(Copy(View.Selected[K], 8, MaxInt), 0));
        if (G is TCadSketch) and (G <> S) and
          ((WantPath and IsSweepPath(TCadSketch(G))) or
          (not WantPath and IsSweepProfile(TCadSketch(G)))) then
          Exit(TCadSketch(G));
      end;
    for K := Doc.Count - 1 downto 0 do
    begin
      G := Doc.Feature(K);
      if (G is TCadSketch) and (G <> S) and (ConsumerIndex(Doc, G.Id) < 0) and
        ((WantPath and IsSweepPath(TCadSketch(G))) or
        (not WantPath and IsSweepProfile(TCadSketch(G)))) then
        Exit(TCadSketch(G));
    end;
  end;

begin
  if PM.Visible then
  begin
    SetStatus(0,'Confirme (OK) ou cancele a operação aberta antes de criar outra.');
    Exit;
  end;
  IsCut := Sender = nil;
  { esboco escolhido (selecao, em edicao ou o ultimo nao usado) }
  S := nil;
  for I := 0 to View.Selected.Count - 1 do
    if Pos('sketch:', View.Selected[I]) = 1 then
    begin
      Id := StrToIntDef(Copy(View.Selected[I], 8, MaxInt), 0);
      F := Doc.FindById(Id);
      if F is TCadSketch then
      begin
        S := TCadSketch(F);
        Break;
      end;
    end;
  if S = nil then
    S := FindSketchForFeature;
  if S = nil then
  begin
    CadMessageDlg('Desenhe o caminho (linhas e arcos) num esboço. O perfil pode ser ' +
      'um círculo em outro esboço ou o "Perfil circular" da varredura.', mtInformation, [mbOK], 0);
    Exit;
  end;
  if IsCut then
    W := TCadSweepCut.Create
  else
    W := TCadSweep.Create;
  if IsSweepPath(S) then
  begin
    W.PathSketchId := S.Id;
    Other := FreeSketch(False);
    if Assigned(Other) then
      W.SketchId := Other.Id
    else
      W.Circular := True;
  end
  else
  begin
    W.SketchId := S.Id;
    Other := FreeSketch(True);
    if Assigned(Other) then
      W.PathSketchId := Other.Id;
  end;
  CadLogFeature('SWEEP.SKETCH cut='+BoolToStr(IsCut,True),S);
  Doc.AddFeature(W);
  BeginEdit(W, True);
end;

procedure TMainForm.SweepCutClick(Sender: TObject);
begin
  SweepClick(nil);
end;

procedure TMainForm.PlaneClick(Sender: TObject);
var
  R: string;
  P: TCadPlane;
begin
  if PM.Visible or Assigned(FEditor) then
    Exit;
  R := SelectedPlaneRef;
  if R = '' then
    R := 'plane:' + IntToStr(MCAD_ID_FRONTAL);
  P := Doc.AddPlane(ptOffset, [R], 10);
  BeginEdit(P, True);
end;

procedure TMainForm.AxisClick(Sender: TObject);
var
  A: TCadAxis;
  I: Integer;
  S: string;
  Planes, Lines, Faces: TStringList;
begin
  if PM.Visible or Assigned(FEditor) then
    Exit;
  Planes := TStringList.Create; Lines := TStringList.Create; Faces := TStringList.Create;
  try
    for I := 0 to View.Selected.Count - 1 do
    begin
      S := View.Selected[I];
      if Pos('plane:', S) = 1 then Planes.Add(S)
      else if Pos('face:', S) = 1 then Faces.Add(S)
      else if (Pos('edge:', S) = 1) or (Pos('sketch:', S) = 1) or (Pos('axis:', S) = 1) then Lines.Add(S);
    end;
    { como no SolidWorks: o tipo sai do que esta selecionado }
    A := TCadAxis.Create;
    if Lines.Count > 0 then
    begin
      A.AxisType := atEdge;
      SetLength(A.Refs, 1); A.Refs[0] := Lines[0];
    end
    else if Planes.Count + Faces.Count >= 2 then
    begin
      A.AxisType := atTwoPlanes;
      Planes.AddStrings(Faces);
      SetLength(A.Refs, 2); A.Refs[0] := Planes[0]; A.Refs[1] := Planes[1];
    end
    else if Faces.Count = 1 then
    begin
      A.AxisType := atCylinder;
      SetLength(A.Refs, 1); A.Refs[0] := Faces[0];
    end
    else
    begin
      { sem selecao: eixo Y (Frontal x Lateral), editavel no PropertyManager }
      A.AxisType := atTwoPlanes;
      SetLength(A.Refs, 2);
      A.Refs[0] := 'plane:' + IntToStr(MCAD_ID_FRONTAL);
      A.Refs[1] := 'plane:' + IntToStr(MCAD_ID_LATERAL);
    end;
  finally
    Planes.Free; Lines.Free; Faces.Free;
  end;
  Doc.AddFeature(A);
  BeginEdit(A, True);
end;

function TMainForm.SelectedFaceRef: string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to View.Selected.Count - 1 do
    if Pos('face:', View.Selected[I]) = 1 then
      Exit(View.Selected[I]);
end;

function FaceCentroid(M: TCadMesh; AFace: Integer): TCadVec3;
var
  I: Integer;
  T: TCadTri;
  A, W: Double;
  C: TCadVec3;
begin
  C := V3(0, 0, 0);
  W := 0;
  for I := 0 to M.TriCount - 1 do
  begin
    T := M.Tris[I];
    if T.Face <> AFace then
      Continue;
    A := M.TriArea(I);
    C := VAdd(C, VScale(VAdd(VAdd(M.Verts[T.A], M.Verts[T.B]), M.Verts[T.C]), A / 3));
    W := W + A;
  end;
  if W > 0 then
    Result := VScale(C, 1 / W)
  else
    Result := C;
end;

procedure TMainForm.ThreadClick(Sender: TObject);
var
  T: TCadModelThread;
  R: string;
begin
  if PM.Visible then
    Exit;
  if Assigned(FEditor) then
    ExitSketch(nil);
  { face cilindrica selecionada (eixo ou furo); sem ela o campo fica ativo }
  R := SelectedFaceRef;
  T := TCadModelThread.Create;
  T.FaceRef := R;
  Doc.AddFeature(T);
  BeginEdit(T, True);
end;

procedure TMainForm.GearClick(Sender: TObject);
var
  G: TCadGear;
  F: TCadFeature;
  R: string;
begin
  if PM.Visible then
    Exit;
  if Assigned(FEditor) then
    ExitSketch(nil);
  G := TCadGear.Create;
  { plano marcado na arvore ou face plana selecionada: base da engrenagem }
  F := SelectedFeature;
  R := SelectedFaceRef;
  if F is TCadPlane then
    G.PlaneRef := 'plane:' + IntToStr(F.Id)
  else if (R <> '') then
    G.PlaneRef := R;
  Doc.AddFeature(G);
  BeginEdit(G, True);
end;

procedure TMainForm.HoleClick(Sender: TObject);
var
  S: TCadSketch;
  F: TCadFeature;
  R, Err: string;
  B: TCadBody;
  Fi, I, NPts: Integer;
  Fr: TCadFrame;
  P: TCadVec2;
  H: TCadHole;
begin
  if PM.Visible then
    Exit;
  S := nil;
  { esboco com pontos selecionado (ou em edicao) }
  if Assigned(FEditor) then
  begin
    S := FEditor.Sketch;
    ExitSketch(nil);
  end
  else
  begin
    F := SelectedFeature;
    if F is TCadSketch then
      S := TCadSketch(F);
  end;
  if Assigned(S) then
  begin
    NPts := 0;
    for I := 0 to S.EntityCount - 1 do
      if S.Entity(I).Kind in [sePoint, seCircle] then
        Inc(NPts);
    if NPts = 0 then
      S := nil;
  end;
  if S = nil then
  begin
    { face plana selecionada: esboco nela com um ponto no centro da face }
    R := SelectedFaceRef;
    if (R = '') or not RB.ResolvePlane(R, Fr, Err) then
    begin
      MessageDlg('Selecione a face plana onde vai o furo (ou um esboço com pontos).',
        mtInformation, [mbOK], 0);
      Exit;
    end;
    S := Doc.AddSketch(R);
    if RB.FindFace(Copy(R, 6, MaxInt), B, Fi) then
      P := FrameToLocal(Fr, FaceCentroid(B.Mesh, Fi))
    else
      P := V2(0, 0);
    S.AddPoint(P.X, P.Y);
    NPts := S.Id;
  end
  else
    NPts := 0;
  H := TCadHole.Create;
  H.SketchId := S.Id;
  Doc.AddFeature(H);
  BeginEdit(H, True);
  FAutoSketchId := NPts;
  SetStatus(1, 'Furo: para mudar a posição, edite o esboço ' + S.Name + ' (cotas no ponto)');
end;

function TMainForm.PatternSeeds: TCadIdArray;
var
  F: TCadFeature;
  I: Integer;
begin
  Result := nil;
  F := SelectedFeature;
  if Assigned(F) and not (F.Kind in [cfSketch, cfPlane, cfAxis, cfOrigin]) then
  begin
    SetLength(Result, 1);
    Result[0] := F.Id;
    Exit;
  end;
  { ultima operacao de solido }
  for I := Doc.Count - 1 downto 0 do
    if not (Doc.Feature(I).Kind in [cfSketch, cfPlane, cfAxis, cfOrigin]) and
      not Doc.Feature(I).Suppressed then
    begin
      SetLength(Result, 1);
      Result[0] := Doc.Feature(I).Id;
      Exit;
    end;
end;

procedure TMainForm.SketchTextClick(Sender: TObject);
var D:TCadSketchTextDialog;Ids:TCadIdArray;Error:string;I:Integer;
begin
  if not Assigned(FEditor) or PM.Visible then Exit;
  D:=TCadSketchTextDialog.CreateText(Self,Doc,FEditor.Session.Cursor.P);
  try
    if D.ShowModal<>mrOK then Exit;
    if not CadInsertSketchText(FEditor.Sketch,D.Contours,Ids,Error) then begin
      CadMessageDlg(Error,mtWarning,[mbOK],0);Exit;
    end;
    FEditor.SetTool(tkSelect);FEditor.Session.ClearSelection;
    SetLength(FEditor.Session.Selection,Length(Ids));
    for I:=0 to High(Ids) do FEditor.Session.Selection[I]:=PickItem(Ids[I],0);
    FEditor.Session.Solve;
    FEditor.View3DChanged;ShowTab(ctSketch);
    SetStatus(1,'Texto convertido em contornos vetoriais. Saia do esboço para criar uma extrusão ou corte. Ctrl+Z desfaz a inserção.');
    CadLog('SKETCH.TEXT',Format('font=%s height=%g segments=%d',[D.Settings.FontName,D.Settings.Height,Length(Ids)]));
  finally D.Free;end;
end;

procedure TMainForm.SketchPatternClick(Sender: TObject);
var D: TCadSketchPatternDialog; Kind: TCadSketchPatternKind;
begin
  if not Assigned(FEditor) or PM.Visible then Exit;
  if Length(FEditor.Session.Selection)=0 then begin
    FEditor.SetTool(tkSelect);ShowTab(ctSketch);
    SetStatus(1,'Selecione as entidades a repetir (Ctrl para somar) e clique no padrão.');
    Exit;
  end;
  Kind:=TCadSketchPatternKind(TComponent(Sender).Tag);
  D:=TCadSketchPatternDialog.CreatePattern(Self,Doc,Kind,Length(FEditor.Session.Selection));
  try
    if D.ShowModal<>mrOK then begin CadLog('SKETCH.PATTERN.CANCEL',D.Caption);Exit;end;
    if not FEditor.Session.ApplyPattern(D.Settings) then begin
      CadLog('SKETCH.PATTERN.ERROR',FEditor.Session.LastMessage);
      CadMessageDlg(FEditor.Session.LastMessage,mtWarning,[mbOK],0);Exit;
    end;
    CadLog('SKETCH.PATTERN',Format('kind=%d countX=%d countY=%d spacingX=%g spacingY=%g centerX=%g centerY=%g angle=%g',
      [Ord(Kind),D.Settings.CountX,D.Settings.CountY,D.Settings.SpacingX,D.Settings.SpacingY,
       D.Settings.Center.X,D.Settings.Center.Y,D.Settings.Angle]));
    FEditor.View3DChanged;ShowTab(ctSketch);
  finally D.Free;end;
end;

procedure TMainForm.SketchOffsetClick(Sender: TObject);
var Txt, Err: string; D: Double;
begin
  if not Assigned(FEditor) or PM.Visible then Exit;
  if Length(FEditor.Session.Selection) = 0 then
  begin
    FEditor.SetTool(tkSelect); ShowTab(ctSketch);
    SetStatus(1, 'Selecione as retas, arcos ou círculos a deslocar (Ctrl para somar) e clique em Deslocar entidades.');
    Exit;
  end;
  Txt := FormatFloat('0.###', FEditor.Session.OffsetDistance);
  if not InputQuery('Deslocar entidades', 'Distância (mm; negativo = para o outro lado):', Txt) then Exit;
  if not Doc.Eval(Txt, D, Err) then begin CadMessageDlg('Valor inválido: ' + Err, mtWarning, [mbOK], 0); Exit; end;
  if not FEditor.Session.OffsetSelection(D) then
  begin
    CadMessageDlg(FEditor.Session.LastMessage, mtWarning, [mbOK], 0);
    Exit;
  end;
  CadLog('SKETCH.OFFSET', Format('d=%g', [D]));
  FEditor.View3DChanged; ShowTab(ctSketch);
end;

procedure TMainForm.SketchMirrorClick(Sender: TObject);
begin
  if not Assigned(FEditor) or PM.Visible then Exit;
  if Length(FEditor.Session.Selection) < 2 then
  begin
    FEditor.SetTool(tkSelect); ShowTab(ctSketch);
    SetStatus(1, 'Selecione as entidades e, por último, a linha de centro do espelho (Ctrl para somar).');
    Exit;
  end;
  if not FEditor.Session.MirrorSelection then
  begin
    CadMessageDlg(FEditor.Session.LastMessage, mtWarning, [mbOK], 0);
    Exit;
  end;
  CadLog('SKETCH.MIRROR', '');
  FEditor.View3DChanged; ShowTab(ctSketch);
end;

procedure TMainForm.SketchConvertClick(Sender: TObject);
var I, N, Pick: Integer; Names: TStringList; F: TCadFeature; Txt: string;
begin
  if not Assigned(FEditor) or PM.Visible then Exit;
  Names := TStringList.Create;
  try
    for I := 0 to Doc.Count - 1 do
    begin
      F := Doc[I];
      if (F is TCadSketch) and (F <> FEditor.Session.Sketch) and
         (TCadSketch(F).PlaneRef = FEditor.Session.Sketch.PlaneRef) then
        Names.AddObject(F.Name, F);
    end;
    if Names.Count = 0 then
    begin
      CadMessageDlg('Não há outro esboço neste plano para converter.', mtInformation, [mbOK], 0);
      Exit;
    end;
    Pick := 0;
    if Names.Count > 1 then
    begin
      Txt := Names[Names.Count - 1];
      if not InputQuery('Converter entidades', 'Copiar as entidades do esboço (' +
        StringReplace(Names.CommaText, ',', ', ', [rfReplaceAll]) + '):', Txt) then Exit;
      Pick := Names.IndexOf(Trim(Txt));
      if Pick < 0 then begin CadMessageDlg('Esboço não encontrado: ' + Txt, mtWarning, [mbOK], 0); Exit; end;
    end;
    N := FEditor.Session.ConvertFrom(TCadSketch(Names.Objects[Pick]), []);
    if N = 0 then begin CadMessageDlg(FEditor.Session.LastMessage, mtWarning, [mbOK], 0); Exit; end;
    CadLog('SKETCH.CONVERT', Format('from=%s n=%d', [Names[Pick], N]));
    SetStatus(1, Format('%d entidades copiadas de %s (fixas no lugar).', [N, Names[Pick]]));
    FEditor.View3DChanged; ShowTab(ctSketch);
  finally
    Names.Free;
  end;
end;

procedure TMainForm.LinearPatternClick(Sender: TObject);
var
  P: TCadLinearPattern;
begin
  if PM.Visible or Assigned(FEditor) then
    Exit;
  P := TCadLinearPattern.Create;
  P.Seeds := PatternSeeds;
  Doc.AddFeature(P);
  BeginEdit(P, True);
end;

procedure TMainForm.CircularPatternClick(Sender: TObject);
var
  P: TCadCircularPattern;
begin
  if PM.Visible or Assigned(FEditor) then
    Exit;
  P := TCadCircularPattern.Create;
  P.Seeds := PatternSeeds;
  Doc.AddFeature(P);
  BeginEdit(P, True);
end;

procedure TMainForm.MirrorClick(Sender: TObject);
var
  P: TCadMirror;
  R: string;
begin
  if PM.Visible or Assigned(FEditor) then
    Exit;
  P := TCadMirror.Create;
  P.Seeds := PatternSeeds;
  R := SelectedPlaneRef;
  if R <> '' then
    P.PlaneRef := R;
  Doc.AddFeature(P);
  BeginEdit(P, True);
end;

procedure TMainForm.ScaleClick(Sender: TObject);
var
  S: TCadScale;
  TargetRef: string;
begin
  if PM.Visible or Assigned(FEditor) then
    Exit;
  if RB.BodyCount = 0 then
  begin
    SetStatus(0, 'Crie ou importe um sólido antes de redimensionar.');
    Exit;
  end;
  TargetRef := '';
  if View.Selected.Count > 0 then
    TargetRef := View.Selected[0];
  if (Pos('body:', TargetRef) <> 1) and (Pos('face:', TargetRef) <> 1) then
    TargetRef := 'body:' + RB.Body(0).Name;
  S := TCadScale.Create;
  S.TargetBody := TargetRef;
  Doc.AddFeature(S);
  BeginEdit(S, True);
end;

procedure TMainForm.BlendClick(Sender: TObject);
var
  F: TCadFeature;
  Refs: TCadStrArray;
  I: Integer;
  R: string;
begin
  if PM.Visible or Assigned(FEditor) then
    Exit;
  { o que ja estava selecionado entra na lista, como no SolidWorks }
  Refs := nil;
  for I := 0 to View.Selected.Count - 1 do
  begin
    R := View.Selected[I];
    if (Pos('face:', R) = 1) or ((Pos('edge:', R) = 1) and (TComponent(Sender).Tag <> 2)) then
    begin
      SetLength(Refs, Length(Refs) + 1);
      Refs[High(Refs)] := R;
    end;
  end;
  case TComponent(Sender).Tag of
    0:
      begin
        F := TCadFillet3D.Create;
        TCadFillet3D(F).Edges := Refs;
      end;
    1:
      begin
        F := TCadChamfer3D.Create;
        TCadChamfer3D(F).Edges := Refs;
      end;
  else
    begin
      F := TCadShell.Create;
      TCadShell(F).Faces := Refs;
    end;
  end;
  Doc.AddFeature(F);
  BeginEdit(F, True);
  if TComponent(Sender).Tag = 2 then
    SetStatus(1, 'Casca: clique nas faces que ficam abertas')
  else
    SetStatus(1, CAD_FEATURE_NAMES[F.Kind] + ': clique nas arestas (ou faces) da peça');
end;

procedure TMainForm.BuildDrawingUI;
var
  X: Integer;
  K: TCadDrawViewKind;
  MI: TMenuItem;
  Lbl: TLabel;

  function DrawBtn(const ACap: string; AIcon: TSuiteIconKind; H: TNotifyEvent; W: Integer = 110): TSuiteButton;
  begin
    Result := TCadCommandButton.Create(DrawRibbon);
    Result.Parent := DrawRibbon;
    Result.SetBounds(X, 8, W, 80);
    Inc(X, W + 6);
    Result.Caption := CadTr(ACap);
    Result.SetLook(sbsSoft, clSuitePrimary, AIcon);
    TCadCommandButton(Result).SetCommandIcon(AIcon);
    Result.OnClick := H;
  end;

begin
  DrawRibbon := TPanel.Create(Self);
  DrawRibbon.Parent := Self;
  DrawRibbon.Align := alTop;
  DrawRibbon.Top := 200;
  DrawRibbon.Height := 96;
  DrawRibbon.BevelOuter := bvNone;
  DrawRibbon.Color := clSuiteSurface;
  DrawRibbon.Visible := False;
  X := 8;
  DrawBtn('Adicionar vista', sikLayers, @DrawAddViewClick, 118);
  DrawBtn('Corte', sikTrim, @DrawSectionClick, 86);
  DrawBtn('Detalhe', sikZoomIn, @DrawDetailClick, 92);
  DrawBtn('Tamanho e escala', sikFit, @DrawSizeScaleClick, 128);
  DrawBtn('Carimbo', sikFile, @DrawTitleBlockClick, 100);
  DrawBtn('DXF / SVG', sikExport, @DrawExportClick, 106).SetLook(sbsSolid, clSuitePrimary, sikExport);
  with DrawBtn('Voltar à peça', sikUndo, @ExitDrawingMode, 118) do
  begin
    Align := alRight;
    BorderSpacing.Around := 8;
  end;

  AddViewMenu := TPopupMenu.Create(Self);
  for K := Low(TCadDrawViewKind) to High(TCadDrawViewKind) do
  begin
    MI := TMenuItem.Create(AddViewMenu);
    MI.Caption := CAD_VIEW_KIND_NAMES[K];
    MI.Tag := Ord(K);
    MI.OnClick := @DrawAddViewItemClick;
    AddViewMenu.Items.Add(MI);
  end;

  DrawBanner := TPanel.Create(Self);
  DrawBanner.Parent := Self;
  DrawBanner.Align := alTop;
  DrawBanner.Top := 300;
  DrawBanner.Height := 36;
  DrawBanner.BevelOuter := bvNone;
  DrawBanner.Color := $00D8ECFF;
  DrawBanner.Visible := False;

  DrawBannerLbl := TLabel.Create(DrawBanner);
  DrawBannerLbl.Parent := DrawBanner;
  DrawBannerLbl.Align := alClient;
  DrawBannerLbl.Layout := tlCenter;
  DrawBannerLbl.BorderSpacing.Left := 12;
  DrawBannerLbl.Font.Color := $00104080;

  DrawUseSizeBtn := TSuiteButton.Create(DrawBanner);
  DrawUseSizeBtn.Parent := DrawBanner;
  DrawUseSizeBtn.Align := alRight;
  DrawUseSizeBtn.Width := 96;
  DrawUseSizeBtn.BorderSpacing.Around := 4;
  DrawUseSizeBtn.SetLook(sbsSoft, clSuitePrimary, sikFit);
  DrawUseSizeBtn.OnClick := @DrawBannerFixSizeClick;

  DrawUseScaleBtn := TSuiteButton.Create(DrawBanner);
  DrawUseScaleBtn.Parent := DrawBanner;
  DrawUseScaleBtn.Align := alRight;
  DrawUseScaleBtn.Width := 96;
  DrawUseScaleBtn.BorderSpacing.Around := 4;
  DrawUseScaleBtn.SetLook(sbsSolid, clSuitePrimary, sikZoomOut);
  DrawUseScaleBtn.OnClick := @DrawBannerFixScaleClick;

  DrawLeftPane := TPanel.Create(LeftPane);
  DrawLeftPane.Parent := LeftPane;
  DrawLeftPane.Align := alClient;
  DrawLeftPane.BevelOuter := bvNone;
  DrawLeftPane.Color := clSuiteCard;
  DrawLeftPane.Visible := False;

  Lbl := TLabel.Create(DrawLeftPane);
  Lbl.Parent := DrawLeftPane;
  Lbl.Align := alTop;
  Lbl.Height := 28;
  Lbl.Layout := tlCenter;
  Lbl.BorderSpacing.Left := 10;
  Lbl.Font.Style := [fsBold];
  Lbl.Caption := CadTr('VISTAS');

  DrawViewList := TListBox.Create(DrawLeftPane);
  DrawViewList.Parent := DrawLeftPane;
  DrawViewList.Align := alClient;
  DrawViewList.BorderStyle := bsNone;
  DrawViewList.OnClick := @DrawViewListClick;

  DrawRightPane := TPanel.Create(Self);
  DrawRightPane.Parent := Self;
  DrawRightPane.Align := alRight;
  DrawRightPane.Width := 250;
  DrawRightPane.BevelOuter := bvNone;
  DrawRightPane.Color := clSuiteCard;
  DrawRightPane.Visible := False;

  DrawViewTitle := TLabel.Create(DrawRightPane);
  DrawViewTitle.Parent := DrawRightPane;
  DrawViewTitle.SetBounds(12, 12, 226, 24);
  DrawViewTitle.Font.Style := [fsBold];
  DrawViewTitle.Caption := CadTr('Nenhuma vista selecionada');

  Lbl := TLabel.Create(DrawRightPane);
  Lbl.Parent := DrawRightPane;
  Lbl.SetBounds(12, 46, 226, 18);
  Lbl.Caption := CadTr('Escala da vista');

  DrawScaleCombo := TComboBox.Create(DrawRightPane);
  DrawScaleCombo.Parent := DrawRightPane;
  DrawScaleCombo.SetBounds(12, 66, 226, 26);
  DrawScaleCombo.Items.Add(CadTr('Folha'));
  DrawScaleCombo.Items.Add('2:1');
  DrawScaleCombo.Items.Add('1:1');
  DrawScaleCombo.Items.Add('1:2');
  DrawScaleCombo.Items.Add('1:5');
  DrawScaleCombo.Items.Add('1:10');
  DrawScaleCombo.OnChange := @DrawPropChange;

  Lbl := TLabel.Create(DrawRightPane);
  Lbl.Parent := DrawRightPane;
  Lbl.SetBounds(12, 102, 226, 18);
  Lbl.Caption := CadTr('Estilo');

  DrawStyleCombo := TComboBox.Create(DrawRightPane);
  DrawStyleCombo.Parent := DrawRightPane;
  DrawStyleCombo.SetBounds(12, 122, 226, 26);
  DrawStyleCombo.Style := csDropDownList;
  DrawStyleCombo.Items.Add(CadTr('Linhas'));
  DrawStyleCombo.OnChange := @DrawPropChange;

  DrawHiddenCheck := TCheckBox.Create(DrawRightPane);
  DrawHiddenCheck.Parent := DrawRightPane;
  DrawHiddenCheck.SetBounds(12, 160, 226, 22);
  DrawHiddenCheck.Caption := CadTr('Mostrar linhas ocultas');
  DrawHiddenCheck.OnChange := @DrawPropChange;

  DrawFlipSecBtn := TSuiteButton.Create(DrawRightPane);
  DrawFlipSecBtn.Parent := DrawRightPane;
  DrawFlipSecBtn.SetBounds(12, 196, 226, 30);
  DrawFlipSecBtn.Caption := CadTr('Inverter setas do corte');
  DrawFlipSecBtn.SetLook(sbsSoft, clSuitePrimary, sikUndo);
  DrawFlipSecBtn.OnClick := @DrawFlipSectionClick;
  DrawFlipSecBtn.Visible := False;

  DrawMoveSecBtn := TSuiteButton.Create(DrawRightPane);
  DrawMoveSecBtn.Parent := DrawRightPane;
  DrawMoveSecBtn.SetBounds(12, 232, 226, 30);
  DrawMoveSecBtn.Caption := CadTr('Mover linha do corte...');
  DrawMoveSecBtn.SetLook(sbsSoft, clSuitePrimary, sikMove);
  DrawMoveSecBtn.OnClick := @DrawMoveSectionClick;
  DrawMoveSecBtn.Visible := False;

  DrawRemoveBtn := TSuiteButton.Create(DrawRightPane);
  DrawRemoveBtn.Parent := DrawRightPane;
  DrawRemoveBtn.SetBounds(12, 270, 226, 32);
  DrawRemoveBtn.Caption := CadTr('Remover vista');
  DrawRemoveBtn.SetLook(sbsSoft, clSuiteDanger, sikTrash);
  DrawRemoveBtn.OnClick := @DrawRemoveViewClick;

  DrawAnnLabel := TLabel.Create(DrawRightPane);
  DrawAnnLabel.Parent := DrawRightPane;
  DrawAnnLabel.SetBounds(12,310,226,36);
  DrawAnnLabel.AutoSize:=False; DrawAnnLabel.WordWrap:=True;
  DrawAnnLabel.Caption:=CadTr('Cotas e anotações');

  DrawDimBtn:=TSuiteButton.Create(DrawRightPane); DrawDimBtn.Parent:=DrawRightPane;
  DrawDimBtn.SetBounds(12,350,108,30); DrawDimBtn.Caption:=CadTr('Cota');
  DrawDimBtn.OnClick:=@DrawAnnotationClick;
  DrawFitBtn:=TSuiteButton.Create(DrawRightPane); DrawFitBtn.Parent:=DrawRightPane;
  DrawFitBtn.SetBounds(130,350,108,30); DrawFitBtn.Caption:=CadTr('Tolerância');
  DrawFitBtn.OnClick:=@DrawAnnotationClick;
  DrawGeomBtn:=TSuiteButton.Create(DrawRightPane); DrawGeomBtn.Parent:=DrawRightPane;
  DrawGeomBtn.SetBounds(12,386,108,30); DrawGeomBtn.Caption:=CadTr('Geométrica');
  DrawGeomBtn.OnClick:=@DrawAnnotationClick;
  DrawFinishBtn:=TSuiteButton.Create(DrawRightPane); DrawFinishBtn.Parent:=DrawRightPane;
  DrawFinishBtn.SetBounds(130,386,108,30); DrawFinishBtn.Caption:=CadTr('Acabamento');
  DrawFinishBtn.OnClick:=@DrawAnnotationClick;
  DrawAuditBtn:=TSuiteButton.Create(DrawRightPane); DrawAuditBtn.Parent:=DrawRightPane;
  DrawAuditBtn.SetBounds(12,422,108,30); DrawAuditBtn.Caption:=CadTr('Conferência');
  DrawAuditBtn.OnClick:=@DrawAnnotationClick;
  DrawRemoveAnnBtn:=TSuiteButton.Create(DrawRightPane); DrawRemoveAnnBtn.Parent:=DrawRightPane;
  DrawRemoveAnnBtn.SetBounds(130,422,108,30); DrawRemoveAnnBtn.Caption:=CadTr('Apagar');
  DrawRemoveAnnBtn.OnClick:=@DrawAnnotationClick;

  FSheetCanvas := TCadSheetCanvas.Create(Self);
  FSheetCanvas.Parent := Self;
  FSheetCanvas.Align := alClient;
  FSheetCanvas.Visible := False;
  FSheetCanvas.OnSelectView := @DrawSheetSelectView;
  FSheetCanvas.OnDragMove := @DrawSheetDragMove;
  FSheetCanvas.OnChanged := @DrawSheetChanged;
  FSheetCanvas.OnPlaceView := @DrawSheetPlaceView;
  FSheetCanvas.OnSectionCreate := @DrawSheetSectionCreate;
  FSheetCanvas.OnDetailCreate := @DrawSheetDetailCreate;
  FSheetCanvas.OnDimCreate:=@DrawDimCreate;
  FSheetCanvas.OnGeomTolCreate:=@DrawGeomCreate;
  FSheetCanvas.OnFinishCreate:=@DrawFinishCreate;
  FSheetCanvas.OnSelectAnnotation:=@DrawAnnotationSelected;
  FSheetCanvas.OnToolStatus := @DrawSheetToolStatus;
end;

procedure TMainForm.EnterDrawingMode;
var
  Ms: array of TCadMesh;
  I: Integer;
  Title: string;
begin
  if RB.BodyCount = 0 then
  begin
    SetStatus(1, 'Crie um corpo antes de desenhar.');
    Exit;
  end;
  if Doc.SheetCount = 0 then
  begin
    SetLength(Ms, RB.BodyCount);
    for I := 0 to RB.BodyCount - 1 do Ms[I] := RB.Body(I).Mesh;
    if Doc.FileName <> '' then Title := ChangeFileExt(ExtractFileName(Doc.FileName), '')
    else Title := Doc.Name;
    Doc.AddSheet('Folha 1');
    CadInitDefaultSheet(Ms, Doc.Sheet(0), Title, Doc.MaterialData.Name);
    Modified;
  end;
  FDrawingMode := True;
  TabBar.Visible := False;
  Ribbon.Visible := False;
  Tree.Visible := False;
  PM.Visible := False;
  View.Visible := False;
  DrawRibbon.Visible := True;
  DrawLeftPane.Visible := True;
  DrawRightPane.Visible := True;
  FSheetCanvas.Visible := True;
  RebuildDrawingSheet(True);
  FSheetCanvas.SetFocus;
end;

procedure TMainForm.ExitDrawingMode(Sender: TObject);
begin
  if not FDrawingMode then Exit;
  FSheetCanvas.CancelPlaceView;
  FDrawingMode := False;
  DrawRibbon.Visible := False;
  DrawBanner.Visible := False;
  DrawLeftPane.Visible := False;
  DrawRightPane.Visible := False;
  FSheetCanvas.Visible := False;
  TabBar.Visible := True;
  Ribbon.Visible := True;
  Tree.Visible := True;
  View.Visible := True;
  ShowTab(FTab);
  UpdatePartStatus;
end;

procedure TMainForm.OpenDrawingMode;
begin
  EnterDrawingMode;
end;

procedure TMainForm.CloseDrawingMode;
begin
  ExitDrawingMode(nil);
end;

procedure TMainForm.TestSectionCreate(ViewId: Integer; X1, Y1, X2, Y2, TX, TY: Double);
begin
  DrawSheetSectionCreate(FSheetCanvas, ViewId, X1, Y1, X2, Y2, TX, TY);
end;

procedure TMainForm.RebuildDrawingSheet(AFit: Boolean);
var
  Ms: array of TCadMesh;
  I: Integer;
  Sh: TCadSheet;
  NewDw: TCadDrawing;
  ErrOp: string;
  F: TCadFeature;
begin
  if Doc.SheetCount = 0 then Exit;
  Sh := Doc.Sheet(0);
  Sh.TitleBlock.Material := Doc.MaterialData.Name;
  ErrOp := '';
  for I := 0 to Doc.Count - 1 do
  begin
    F := Doc.Feature(I);
    if F.State = fsError then
    begin
      ErrOp := F.Name;
      Break;
    end;
  end;
  if (ErrOp = '') and (RB.BodyCount > 0) then
  begin
    if FDrawCache = nil then FDrawCache := TCadDrawingCache.Create;
    SetLength(Ms, RB.BodyCount);
    for I := 0 to RB.BodyCount - 1 do Ms[I] := RB.Body(I).Mesh;
    NewDw := CadMakeDrawing(Ms, Sh, FDrawCache);
    FDrawing.Free;
    FDrawing := NewDw;
    FSheetCanvas.SetData(Sh, FDrawing);
    if AFit then FSheetCanvas.FitToView;
  end
  else
    FSheetCanvas.SetData(Sh, FDrawing);

  DrawBanner.Visible := False;
  DrawUseScaleBtn.Visible := False;
  DrawUseSizeBtn.Visible := False;
  if ErrOp <> '' then
  begin
    DrawBanner.Color := $00B8DCFF;
    DrawBannerLbl.Caption := Format(CadTr('Erro na peça (%s): mantendo última folha válida.'), [ErrOp]);
    DrawBanner.Visible := True;
  end
  else if (FDrawing <> nil) and FDrawing.HasOpenMesh then
  begin
    DrawBanner.Color := $00B8DCFF;
    DrawBannerLbl.Caption := CadTr('Esta peça importada não é fechada; o corte pode sair incompleto.');
    DrawBanner.Visible := True;
  end
  else if (FDrawing <> nil) and not FDrawing.FitsSheet then
  begin
    DrawBanner.Color := $00D8ECFF;
    DrawBannerLbl.Caption := Format(CadTr('Não cabe em %s na escala %s.'), [
      CAD_SHEET_SIZE_NAMES[Sh.Size], CadFormatScale(Sh.Scale)]);
    DrawUseScaleBtn.Caption := CadTr('Usar') + ' ' + CadFormatScale(FDrawing.SuggestedScale);
    DrawUseScaleBtn.Visible := FDrawing.SuggestedScale < Sh.Scale - 1e-6;
    DrawUseSizeBtn.Caption := CadTr('Usar') + ' ' + CAD_SHEET_SIZE_NAMES[FDrawing.SuggestedSize];
    DrawUseSizeBtn.Visible := FDrawing.SuggestedSize > Sh.Size;
    DrawBanner.Visible := True;
  end
  else if not CadIsStandardScale(Sh.Scale) then
  begin
    DrawBanner.Color := $00D8ECFF;
    DrawBannerLbl.Caption := Format(CadTr('Escala %s fora da lista da norma.'), [CadFormatScale(Sh.Scale)]);
    DrawBanner.Visible := True;
  end;
  RefreshDrawPanels;
end;

procedure TMainForm.RefreshDrawPanels;
var
  Sh: TCadSheet;
  I, SelIdx: Integer;
  V: TCadSheetView;
  Sec: TCadSheetSection;
  Det: TCadSheetDetail;
  S: string;
begin
  if Doc.SheetCount = 0 then Exit;
  Sh := Doc.Sheet(0);
  FUpdatingDrawPanel := True;
  try
    DrawViewList.Items.BeginUpdate;
    try
      DrawViewList.Items.Clear;
      SelIdx := -1;
      for I := 0 to Sh.ViewCount - 1 do
      begin
        V := Sh.View(I);
        S := CadTr(CAD_VIEW_KIND_NAMES[V.Kind]);
        if V.FaceLost then S := S + ' (' + CadTr('face perdida') + ')'
        else if V.AlignToId > 0 then S := S + ' (' + CadTr('alinhada') + ')'
        else S := S + ' (' + CadFormatScale(Sh.EffectiveViewScale(V)) + ')';
        DrawViewList.Items.AddObject(S, TObject(PtrInt(V.Id)));
        if V.Id = FSheetCanvas.SelectedViewId then SelIdx := DrawViewList.Items.Count - 1;
      end;
      for I := 0 to Sh.SectionCount - 1 do
      begin
        Sec := Sh.Section(I);
        DrawViewList.Items.AddObject(Format('%s %s-%s', [CadTr('Corte'), Sec.Name, Sec.Name]), TObject(PtrInt(Sec.Id)));
        if Sec.Id = FSheetCanvas.SelectedViewId then SelIdx := DrawViewList.Items.Count - 1;
      end;
      for I := 0 to Sh.DetailCount - 1 do
      begin
        Det := Sh.Detail(I);
        DrawViewList.Items.AddObject(Format('%s %s', [CadTr('Detalhe'), Det.Name]), TObject(PtrInt(Det.Id)));
        if Det.Id = FSheetCanvas.SelectedViewId then SelIdx := DrawViewList.Items.Count - 1;
      end;
      DrawViewList.ItemIndex := SelIdx;
    finally
      DrawViewList.Items.EndUpdate;
    end;

    DrawFlipSecBtn.Visible := False;
    DrawMoveSecBtn.Visible := False;
    V := Sh.FindViewById(FSheetCanvas.SelectedViewId);
    Sec := Sh.FindSectionById(FSheetCanvas.SelectedViewId);
    Det := Sh.FindDetailById(FSheetCanvas.SelectedViewId);
    if V <> nil then
    begin
      DrawViewTitle.Caption := CadTr(CAD_VIEW_KIND_NAMES[V.Kind]);
      DrawScaleCombo.Enabled := True;
      DrawStyleCombo.Enabled := True;
      DrawHiddenCheck.Enabled := True;
      DrawHiddenCheck.Caption := CadTr('Mostrar linhas ocultas');
      DrawRemoveBtn.Caption := CadTr('Remover vista');
      DrawRemoveBtn.Enabled := Sh.ViewCount > 1;
      if V.Scale <= 0 then DrawScaleCombo.Text := CadTr('Folha')
      else DrawScaleCombo.Text := CadFormatScale(V.Scale);
      DrawStyleCombo.ItemIndex := 0;
      DrawHiddenCheck.Checked := V.ShowHidden;
    end
    else if Sec <> nil then
    begin
      DrawViewTitle.Caption := Format('%s %s-%s', [CadTr('Corte'), Sec.Name, Sec.Name]);
      DrawScaleCombo.Enabled := True;
      DrawStyleCombo.Enabled := False;
      DrawHiddenCheck.Enabled := True;
      DrawHiddenCheck.Caption := CadTr('Sem hachura');
      DrawHiddenCheck.Checked := Sec.NoHatch;
      DrawFlipSecBtn.Visible := True;
      DrawMoveSecBtn.Visible := True;
      DrawRemoveBtn.Caption := CadTr('Remover corte');
      DrawRemoveBtn.Enabled := True;
      if Sec.Scale <= 0 then DrawScaleCombo.Text := CadTr('Folha')
      else DrawScaleCombo.Text := CadFormatScale(Sec.Scale);
    end
    else if Det <> nil then
    begin
      DrawViewTitle.Caption := Format('%s %s', [CadTr('Detalhe'), Det.Name]);
      DrawScaleCombo.Enabled := True;
      DrawStyleCombo.Enabled := False;
      DrawHiddenCheck.Enabled := False;
      DrawRemoveBtn.Caption := CadTr('Remover detalhe');
      DrawRemoveBtn.Enabled := True;
      DrawScaleCombo.Text := CadFormatScale(Det.Scale);
    end
    else
    begin
      DrawViewTitle.Caption := CadTr('Nenhuma vista selecionada');
      DrawScaleCombo.Enabled := False;
      DrawStyleCombo.Enabled := False;
      DrawHiddenCheck.Enabled := False;
      DrawRemoveBtn.Enabled := False;
    end;
  finally
    FUpdatingDrawPanel := False;
  end;
end;

procedure TMainForm.DrawAddViewClick(Sender: TObject);
var
  P: TPoint;
begin
  P := DrawRibbon.ClientToScreen(Point(8, 88));
  AddViewMenu.PopUp(P.X, P.Y);
end;

procedure TMainForm.DrawAddViewItemClick(Sender: TObject);
begin
  if Sender is TMenuItem then
  begin
    FSheetCanvas.BeginPlaceView(TCadDrawViewKind(TMenuItem(Sender).Tag));
    SetStatus(0, 'Clique na folha para posicionar a vista (Esc cancela).');
  end;
end;

procedure TMainForm.DrawSheetPlaceView(Sender: TObject; SX, SY: Double);
var
  Sh: TCadSheet;
  V: TCadSheetView;
begin
  if Doc.SheetCount = 0 then Exit;
  Sh := Doc.Sheet(0);
  V := Sh.AddView(FSheetCanvas.PlacingKind, SX, SY, 0);
  FSheetCanvas.SelectedViewId := V.Id;
  Modified;
  RebuildDrawingSheet(False);
end;

procedure TMainForm.DrawSheetSelectView(Sender: TObject; ViewId: Integer);
begin
  RefreshDrawPanels;
end;

procedure TMainForm.DrawSheetDragMove(Sender: TObject);
begin
  RebuildDrawingSheet(False);
end;

procedure TMainForm.DrawSheetChanged(Sender: TObject);
begin
  Modified;
  RebuildDrawingSheet(False);
end;

procedure TMainForm.DrawBannerFixScaleClick(Sender: TObject);
begin
  if (Doc.SheetCount = 0) or (FDrawing = nil) then Exit;
  Doc.Sheet(0).Scale := FDrawing.SuggestedScale;
  Modified;
  RebuildDrawingSheet(False);
end;

procedure TMainForm.DrawBannerFixSizeClick(Sender: TObject);
begin
  if (Doc.SheetCount = 0) or (FDrawing = nil) then Exit;
  Doc.Sheet(0).Size := FDrawing.SuggestedSize;
  Modified;
  RebuildDrawingSheet(True);
end;

procedure TMainForm.DrawSizeScaleClick(Sender: TObject);
var
  F: TForm;
  CbSz, CbOr, CbDi, CbSc: TComboBox;
  B: TButton;
  Sh: TCadSheet;
  K: TCadSheetSize;
  Sc: Double;
begin
  if Doc.SheetCount = 0 then Exit;
  Sh := Doc.Sheet(0);
  F := TForm.CreateNew(Self);
  try
    F.Caption := 'Tamanho e escala da folha';
    F.Position := poMainFormCenter;
    F.BorderStyle := bsDialog;
    F.ClientWidth := 300;
    F.ClientHeight := 215;

    with TLabel.Create(F) do begin Parent := F; SetBounds(14, 14, 80, 20); Caption := 'Tamanho:'; end;
    CbSz := TComboBox.Create(F); CbSz.Parent := F; CbSz.SetBounds(110, 10, 170, 26); CbSz.Style := csDropDownList;
    for K := Low(TCadSheetSize) to High(TCadSheetSize) do CbSz.Items.Add(CAD_SHEET_SIZE_NAMES[K]);
    CbSz.ItemIndex := Ord(Sh.Size);

    with TLabel.Create(F) do begin Parent := F; SetBounds(14, 50, 80, 20); Caption := 'Sentido:'; end;
    CbOr := TComboBox.Create(F); CbOr.Parent := F; CbOr.SetBounds(110, 46, 170, 26); CbOr.Style := csDropDownList;
    CbOr.Items.Add('Deitada'); CbOr.Items.Add('Em pé');
    CbOr.ItemIndex := Ord(Sh.Orient);

    with TLabel.Create(F) do begin Parent := F; SetBounds(14, 86, 80, 20); Caption := 'Diedro:'; end;
    CbDi := TComboBox.Create(F); CbDi.Parent := F; CbDi.SetBounds(110, 82, 170, 26); CbDi.Style := csDropDownList;
    CbDi.Items.Add('1º diedro'); CbDi.Items.Add('3º diedro');
    CbDi.ItemIndex := Ord(Sh.Diedro);

    with TLabel.Create(F) do begin Parent := F; SetBounds(14, 122, 80, 20); Caption := 'Escala:'; end;
    CbSc := TComboBox.Create(F); CbSc.Parent := F; CbSc.SetBounds(110, 118, 170, 26);
    CbSc.Items.Add('2:1'); CbSc.Items.Add('1:1'); CbSc.Items.Add('1:2'); CbSc.Items.Add('1:5'); CbSc.Items.Add('1:10');
    CbSc.Text := CadFormatScale(Sh.Scale);

    B := TButton.Create(F); B.Parent := F; B.SetBounds(110, 166, 80, 30); B.Caption := 'OK'; B.ModalResult := mrOK; B.Default := True;
    with TButton.Create(F) do begin Parent := F; SetBounds(200, 166, 80, 30); Caption := 'Cancelar'; ModalResult := mrCancel; Cancel := True; end;

    if F.ShowModal = mrOK then
    begin
      Sh.Size := TCadSheetSize(CbSz.ItemIndex);
      Sh.Orient := TCadSheetOrient(CbOr.ItemIndex);
      Sh.Diedro := TCadDiedro(CbDi.ItemIndex);
      if CadParseScale(CbSc.Text, Sc) then Sh.Scale := Sc;
      Modified;
      RebuildDrawingSheet(True);
    end;
  finally
    F.Free;
  end;
end;

procedure TMainForm.DrawTitleBlockClick(Sender: TObject);
var
  Sh: TCadSheet;
  T, A: string;
begin
  if Doc.SheetCount = 0 then Exit;
  Sh := Doc.Sheet(0);
  T := Sh.TitleBlock.Title;
  if InputQuery('Carimbo', 'Título da peça:', T) then
  begin
    A := Sh.TitleBlock.Author;
    InputQuery('Carimbo', 'Autor:', A);
    Sh.TitleBlock.Title := T;
    Sh.TitleBlock.Author := A;
    Modified;
    RebuildDrawingSheet(False);
  end;
end;

procedure TMainForm.DrawExportClick(Sender: TObject);
var
  D: TSaveDialog;
  Ok: Boolean;
  Err: string;
begin
  if FDrawing = nil then Exit;
  D := TSaveDialog.Create(Self);
  try
    D.Title := 'Exportar folha de desenho';
    D.Filter := 'SVG (*.svg)|*.svg|DXF (*.dxf)|*.dxf';
    D.DefaultExt := 'svg';
    D.Options := D.Options + [ofOverwritePrompt];
    if Doc.FileName <> '' then
    begin
      D.InitialDir := ExtractFilePath(Doc.FileName);
      D.FileName := ChangeFileExt(ExtractFileName(Doc.FileName), '') + '_desenho';
    end;
    if not D.Execute then Exit;
    if (D.FilterIndex = 2) or SameText(ExtractFileExt(D.FileName), '.dxf') then
      Ok := FDrawing.SaveDXF(ChangeFileExt(D.FileName, '.dxf'), Err)
    else
      Ok := FDrawing.SaveSVG(ChangeFileExt(D.FileName, '.svg'), Err);
    if Ok then SetStatus(0, 'Desenho gravado: ' + D.FileName)
    else CadMessageDlg('Não foi possível gravar o desenho: ' + Err, mtWarning, [mbOK], 0);
  finally
    D.Free;
  end;
end;

procedure TMainForm.DrawViewListClick(Sender: TObject);
var
  I, Id: Integer;
begin
  I := DrawViewList.ItemIndex;
  if (I >= 0) and (I < DrawViewList.Items.Count) then
  begin
    Id := PtrInt(DrawViewList.Items.Objects[I]);
    FSheetCanvas.SelectedViewId := Id;
    RefreshDrawPanels;
  end;
end;

procedure TMainForm.DrawPropChange(Sender: TObject);
var
  Sh: TCadSheet;
  V: TCadSheetView;
  Sec: TCadSheetSection;
  Det: TCadSheetDetail;
  Sc: Double;
begin
  if FUpdatingDrawPanel or (Doc.SheetCount = 0) then Exit;
  Sh := Doc.Sheet(0);
  V := Sh.FindViewById(FSheetCanvas.SelectedViewId);
  if V <> nil then
  begin
    if SameText(Trim(DrawScaleCombo.Text), CadTr('Folha')) or SameText(Trim(DrawScaleCombo.Text), 'Folha') then V.Scale := 0
    else if CadParseScale(DrawScaleCombo.Text, Sc) then V.Scale := Sc;
    V.Style := vsLines;
    V.ShowHidden := DrawHiddenCheck.Checked;
    Modified;
    RebuildDrawingSheet(False);
    Exit;
  end;
  Sec := Sh.FindSectionById(FSheetCanvas.SelectedViewId);
  if Sec <> nil then
  begin
    if SameText(Trim(DrawScaleCombo.Text), CadTr('Folha')) or SameText(Trim(DrawScaleCombo.Text), 'Folha') then Sec.Scale := 0
    else if CadParseScale(DrawScaleCombo.Text, Sc) then Sec.Scale := Sc;
    Sec.NoHatch := DrawHiddenCheck.Checked;
    Modified;
    RebuildDrawingSheet(False);
    Exit;
  end;
  Det := Sh.FindDetailById(FSheetCanvas.SelectedViewId);
  if Det <> nil then
  begin
    if CadParseScale(DrawScaleCombo.Text, Sc) then Det.Scale := Sc;
    Modified;
    RebuildDrawingSheet(False);
  end;
end;

procedure TMainForm.DrawFlipSectionClick(Sender: TObject);
var
  Sec: TCadSheetSection;
begin
  if Doc.SheetCount = 0 then Exit;
  Sec := Doc.Sheet(0).FindSectionById(FSheetCanvas.SelectedViewId);
  if Sec <> nil then
  begin
    Sec.FlipSide := not Sec.FlipSide;
    Modified;
    RebuildDrawingSheet(False);
  end;
end;

procedure TMainForm.DrawMoveSectionClick(Sender: TObject);
var
  Sec: TCadSheetSection;
  SVal: string;
  DVal, DX, DY, LLen, NX, NY: Double;
begin
  if Doc.SheetCount = 0 then Exit;
  Sec := Doc.Sheet(0).FindSectionById(FSheetCanvas.SelectedViewId);
  if Sec = nil then Exit;
  SVal := '5';
  if InputQuery(CadTr('Mover linha do corte'), CadTr('Deslocamento perpendicular (mm):'), SVal) and
     TryStrToFloat(StringReplace(Trim(SVal), ',', '.', [rfReplaceAll]), DVal) then
  begin
    LLen := Hypot(Sec.X2 - Sec.X1, Sec.Y2 - Sec.Y1);
    if LLen > 1e-4 then
    begin
      DX := (Sec.X2 - Sec.X1) / LLen; DY := (Sec.Y2 - Sec.Y1) / LLen;
      NX := -DY * DVal; NY := DX * DVal;
      Sec.X1 := Sec.X1 + NX; Sec.Y1 := Sec.Y1 + NY;
      Sec.X2 := Sec.X2 + NX; Sec.Y2 := Sec.Y2 + NY;
      Modified;
      RebuildDrawingSheet(False);
    end;
  end;
end;

procedure TMainForm.DrawRemoveViewClick(Sender: TObject);
var
  Sh: TCadSheet;
  SelId: Integer;
begin
  if Doc.SheetCount = 0 then Exit;
  Sh := Doc.Sheet(0);
  SelId := FSheetCanvas.SelectedViewId;
  if ((Sh.ViewCount > 1) and Sh.RemoveView(SelId)) or
     Sh.RemoveSection(SelId) or
     Sh.RemoveDetail(SelId) then
  begin
    FSheetCanvas.SelectedViewId := 0;
    Modified;
    RebuildDrawingSheet(False);
  end;
end;

procedure TMainForm.DrawSectionClick(Sender: TObject);
begin
  FSheetCanvas.BeginSectionTool;
end;

procedure TMainForm.DrawDetailClick(Sender: TObject);
begin
  FSheetCanvas.BeginDetailTool;
end;

function TMainForm.DrawViewPoint(ViewId:Integer; SX,SY:Double; out X,Y,Sc:Double):Boolean;
var V:TCadSheetView; VB:TCadViewBounds; Sh:TCadSheet;
begin
  Result:=False;
  if (Doc.SheetCount=0) or (FDrawing=nil) then Exit;
  Sh:=Doc.Sheet(0); V:=Sh.FindViewById(ViewId);
  if (V=nil) or (V.Kind=dvkIso) or not FDrawing.FindViewBounds(ViewId,VB) then begin
    SetStatus(1,CadTr('Selecione uma vista ortogonal.')); Exit;
  end;
  Sc:=Sh.EffectiveViewScale(V);
  if Sc<=0 then Exit;
  X:=VB.OrigMinX+(SX-VB.MinX)/Sc;
  Y:=VB.OrigMinY+(SY-VB.MinY)/Sc;
  Result:=True;
end;

procedure TMainForm.DrawDimCreate(Sender:TObject; ViewId:Integer; X1,Y1,X2,Y2,OffsetMM:Double);
var AX,AY,BX,BY,Sc,Val:Double; K:TCadSheetDimKind; D:TCadSheetDim;
begin
  if not DrawViewPoint(ViewId,X1,Y1,AX,AY,Sc) or
     not DrawViewPoint(ViewId,X2,Y2,BX,BY,Sc) then Exit;
  if Abs(BX-AX)>=Abs(BY-AY) then begin K:=sdkLinearH; Val:=Abs(BX-AX); end
  else begin K:=sdkLinearV; Val:=Abs(BY-AY); end;
  if Val<0.000001 then Exit;
  D:=Doc.Sheet(0).AddDim(ViewId,K,AX,AY,BX,BY,Val);
  D.OffsetMM:=OffsetMM;
  FSheetCanvas.ClearAnnotationSelection;
  FSheetCanvas.SelectedDimId:=D.Id;
  Modified; RebuildDrawingSheet(False); DrawAnnotationSelected(Self);
end;

function DrawParseNumber(const S:string; out V:Double):Boolean;
var FS:TFormatSettings;
begin
  FS:=DefaultFormatSettings; FS.DecimalSeparator:='.';
  Result:=TryStrToFloat(StringReplace(Trim(S),',','.',[rfReplaceAll]),V,FS);
  if Result then Result:=not IsNan(V) and not IsInfinite(V);
end;

procedure TMainForm.DrawAnnotationSelected(Sender:TObject);
var D:TCadSheetDim;
begin
  if Doc.SheetCount=0 then Exit;
  D:=Doc.Sheet(0).FindDimById(FSheetCanvas.SelectedDimId);
  DrawFitBtn.Enabled:=D<>nil;
  DrawRemoveAnnBtn.Enabled:=(D<>nil) or (FSheetCanvas.SelectedGeomTolId>0) or (FSheetCanvas.SelectedFinishId>0);
  if D<>nil then begin
    DrawAnnLabel.Caption:=D.FormatLabel;
    if D.FeatureId>0 then DrawAnnLabel.Caption:=DrawAnnLabel.Caption+' — '+CadTr('Veio da peça');
  end else DrawAnnLabel.Caption:=CadTr('Cotas e anotações');
end;

procedure TMainForm.DrawAnnotationClick(Sender:TObject);
var Sh:TCadSheet; D:TCadSheetDim; S,Err:string; Up,Lo:Double; Findings:TStringList;
begin
  if Doc.SheetCount=0 then Exit;
  Sh:=Doc.Sheet(0);
  if Sender=DrawDimBtn then FSheetCanvas.BeginDimTool
  else if Sender=DrawGeomBtn then FSheetCanvas.BeginGeomTolTool
  else if Sender=DrawFinishBtn then FSheetCanvas.BeginFinishTool
  else if Sender=DrawAuditBtn then begin
    Findings:=TStringList.Create;
    try CadAuditDrawing(Sh,FDrawing,Findings); ShowMessage(Findings.Text);
    finally Findings.Free; end;
  end else if Sender=DrawRemoveAnnBtn then begin
    if Sh.RemoveDim(FSheetCanvas.SelectedDimId) or
       Sh.RemoveGeomTol(FSheetCanvas.SelectedGeomTolId) or
       Sh.RemoveFinish(FSheetCanvas.SelectedFinishId) then begin
      FSheetCanvas.ClearAnnotationSelection; Modified; RebuildDrawingSheet(False);
    end;
  end else if Sender=DrawFitBtn then begin
    D:=Sh.FindDimById(FSheetCanvas.SelectedDimId);
    if D=nil then Exit;
    S:=D.FitCode;
    if not InputQuery(CadTr('Tolerância'),CadTr('Ajuste ISO 286 (ex.: H7, g6); vazio remove:'),S) then Exit;
    S:=Trim(S);
    if S='' then begin D.TolKind:=tkNone; D.FitCode:=''; D.TolPlus:=0; D.TolMinus:=0; end
    else begin
      if not CadIso286Lookup(D.Value,S,Up,Lo,Err) then begin ShowMessage(Err); Exit; end;
      if MessageDlg(CadTr('Tolerância'),CadIso286FitSummary(D.Value,S),mtConfirmation,[mbOK,mbCancel],0)<>mrOK then Exit;
      D.TolKind:=tkFit; D.FitCode:=S; D.TolPlus:=Up; D.TolMinus:=Lo; D.ShowLimits:=True;
    end;
    Modified; RebuildDrawingSheet(False);
  end;
  DrawAnnotationSelected(Self);
end;

procedure TMainForm.DrawGeomCreate(Sender:TObject; ViewId:Integer; SX,SY:Double);
var X,Y,Sc,V:Double; S,Datum:string; K:Integer;
begin
  if not DrawViewPoint(ViewId,SX,SY,X,Y,Sc) then Exit;
  S:='1';
  if not InputQuery(CadTr('Tolerância geométrica'),CadTr('1 Planeza; 2 Perpendicularismo; 3 Paralelismo; 4 Posição; 5 Concentricidade'),S) then Exit;
  if not TryStrToInt(S,K) or (K<1) or (K>5) then Exit;
  S:='0,05';
  if not InputQuery(CadTr('Tolerância geométrica'),CadTr('Valor em mm:'),S) then Exit;
  if not DrawParseNumber(S,V) or (V<=0) then Exit;
  Datum:='';
  if K<>1 then begin
    Datum:='A';
    if not InputQuery(CadTr('Tolerância geométrica'),CadTr('Referência (A, B ou C):'),Datum) then Exit;
    Datum:=UpperCase(Trim(Datum));
    if (Datum<>'A') and (Datum<>'B') and (Datum<>'C') then Exit;
  end;
  Doc.Sheet(0).AddGeomTol(ViewId,TCadGeomTolKind(K),V,Datum,X,Y);
  Modified; RebuildDrawingSheet(False);
end;

procedure TMainForm.DrawFinishCreate(Sender:TObject; ViewId:Integer; SX,SY:Double);
var X,Y,Sc,V:Double; S:string;
begin
  if not DrawViewPoint(ViewId,SX,SY,X,Y,Sc) then Exit;
  S:='1,6';
  if not InputQuery(CadTr('Acabamento'),CadTr('Ra em micrômetros:'),S) then Exit;
  if not DrawParseNumber(S,V) or (V<=0) then Exit;
  Doc.Sheet(0).AddFinish(ViewId,V,X,Y);
  Modified; RebuildDrawingSheet(False);
end;

procedure TMainForm.DrawSheetToolStatus(Sender: TObject);
begin
  case FSheetCanvas.ToolMode of
    stmSectionStart: SetStatus(0, 'Corte: clique no início da linha de corte numa vista (Esc cancela).');
    stmSectionEnd: SetStatus(0, 'Clique no fim da linha de corte.');
    stmSectionPlace: SetStatus(0, 'Clique na folha para posicionar a vista de corte.');
    stmDetailCenter: SetStatus(0, 'Detalhe: clique no centro da região numa vista (Esc cancela).');
    stmDetailRadius: SetStatus(0, 'Clique para definir o raio do detalhe.');
    stmDetailPlace: SetStatus(0, 'Clique na folha para posicionar o detalhe.');
    stmDimP1: SetStatus(0, CadTr('Selecione o primeiro ponto da cota.'));
    stmDimP2: SetStatus(0, CadTr('Selecione o segundo ponto na mesma vista.'));
    stmDimOffset: SetStatus(0, CadTr('Posicione a linha de cota.'));
    stmGeomTol: SetStatus(0, CadTr('Selecione uma vista para a tolerância geométrica.'));
    stmFinish: SetStatus(0, CadTr('Selecione uma vista para o acabamento.'));
  else
    SetStatus(0, 'Pronto');
  end;
end;

function NextSheetLetter(Sh: TCadSheet): string;
var
  C: Char;
  I: Integer;
  Used: Boolean;
begin
  for C := 'A' to 'Z' do
  begin
    Used := False;
    for I := 0 to Sh.SectionCount - 1 do
      if SameText(Sh.Section(I).Name, C) then begin Used := True; Break; end;
    if not Used then
      for I := 0 to Sh.DetailCount - 1 do
        if SameText(Sh.Detail(I).Name, C) then begin Used := True; Break; end;
    if not Used then Exit(C);
  end;
  Result := 'A';
end;

procedure TMainForm.DrawSheetSectionCreate(Sender: TObject; ViewId: Integer;
  X1, Y1, X2, Y2, TargetX, TargetY: Double);
var
  Sh: TCadSheet;
  VB: TCadViewBounds;
  V: TCadSheetView;
  Sc, VX1, VY1, VX2, VY2, HArea, M1, M2, M3, M4: Double;
  Nm: string;
  Ms: array of TCadMesh;
  TestSegs: THlrSegs;
  I: Integer;
  Sec: TCadSheetSection;
begin
  if (Doc.SheetCount = 0) or (FDrawing = nil) then Exit;
  Sh := Doc.Sheet(0);
  V := Sh.FindViewById(ViewId);
  if (V = nil) or not FDrawing.FindViewBounds(ViewId, VB) then Exit;
  Sc := Sh.EffectiveViewScale(V);
  if Sc <= 0 then Sc := 1.0;
  { converte coordenadas da folha para coordenadas locais da vista }
  VX1 := VB.OrigMinX + (X1 - VB.MinX) / Sc; VY1 := VB.OrigMinY + (Y1 - VB.MinY) / Sc;
  VX2 := VB.OrigMinX + (X2 - VB.MinX) / Sc; VY2 := VB.OrigMinY + (Y2 - VB.MinY) / Sc;
  SetLength(Ms, RB.BodyCount);
  for I := 0 to RB.BodyCount - 1 do Ms[I] := RB.Body(I).Mesh;
  CadComputeSectionCut(Ms, V.Kind, VX1, VY1, VX2, VY2, False, True, TestSegs, HArea, M1, M2, M3, M4);
  if Length(TestSegs) = 0 then
  begin
    SetStatus(1, CadTr('A linha não passa pela peça.'));
    Exit;
  end;
  Nm := NextSheetLetter(Sh);
  Sec := Sh.AddSection(ViewId, Nm, VX1, VY1, VX2, VY2, TargetX, TargetY);
  FSheetCanvas.SelectedViewId := Sec.Id;
  Modified;
  RebuildDrawingSheet(False);
end;

procedure TMainForm.DrawSheetDetailCreate(Sender: TObject; ViewId: Integer;
  CX, CY, Radius, TargetX, TargetY: Double);
var
  Sh: TCadSheet;
  VB: TCadViewBounds;
  V: TCadSheetView;
  Sc, VCX, VCY, VR: Double;
  Nm: string;
  Det: TCadSheetDetail;
begin
  if (Doc.SheetCount = 0) or (FDrawing = nil) then Exit;
  Sh := Doc.Sheet(0);
  V := Sh.FindViewById(ViewId);
  if (V = nil) or not FDrawing.FindViewBounds(ViewId, VB) then Exit;
  Sc := Sh.EffectiveViewScale(V);
  if Sc <= 0 then Sc := 1.0;
  VCX := VB.OrigMinX + (CX - VB.MinX) / Sc; VCY := VB.OrigMinY + (CY - VB.MinY) / Sc;
  VR := Radius / Sc;
  Nm := NextSheetLetter(Sh);
  Det := Sh.AddDetail(ViewId, Nm, VCX, VCY, VR, Sc * 2.0, TargetX, TargetY);
  FSheetCanvas.SelectedViewId := Det.Id;
  Modified;
  RebuildDrawingSheet(False);
end;

procedure TMainForm.Drawing2DClick(Sender: TObject);
begin
  if PM.Visible or Assigned(FEditor) then
    Exit;
  EnterDrawingMode;
end;

procedure TMainForm.RibClick(Sender: TObject);
var
  S: TCadSketch;
  F: TCadRib;
begin
  if PM.Visible or Assigned(FEditor) then
    Exit;
  S := FindSketchForFeature;
  if S = nil then
  begin
    CadMessageDlg('Selecione o esboço da nervura: uma linha aberta num plano que corta a peça.',
      mtInformation, [mbOK], 0);
    Exit;
  end;
  F := TCadRib.Create;
  F.SketchId := S.Id;
  Doc.AddFeature(F);
  BeginEdit(F, True);
  SetStatus(1, 'Nervura: ajuste a espessura; use Inverter sentido se ela não encontrar a peça');
end;

procedure TMainForm.DraftClick(Sender: TObject);
var
  F: TCadDraft;
  I: Integer;
  R: string;
begin
  if PM.Visible or Assigned(FEditor) then
    Exit;
  if not RB.OcctActive then
  begin
    CadMessageDlg('Inclinação precisa do núcleo OpenCascade.' + LineEnding + KernelText, mtWarning, [mbOK], 0);
    Exit;
  end;
  F := TCadDraft.Create;
  { faces ja selecionadas: a primeira e o plano neutro }
  for I := 0 to View.Selected.Count - 1 do
  begin
    R := View.Selected[I];
    if Pos('face:', R) <> 1 then
      Continue;
    if F.Neutral = '' then
      F.Neutral := R
    else
    begin
      SetLength(F.Faces, Length(F.Faces) + 1);
      F.Faces[High(F.Faces)] := R;
    end;
  end;
  Doc.AddFeature(F);
  BeginEdit(F, True);
  SetStatus(1, 'Inclinação: clique primeiro no plano neutro (face plana) e depois nas faces a inclinar');
end;

procedure TMainForm.StartBlend(AKind: Integer);
var
  C: TComponent;
begin
  C := TComponent.Create(nil);
  try
    C.Tag := AKind;
    BlendClick(C);
  finally
    C.Free;
  end;
end;

procedure TMainForm.AcceptEdit;
begin
  PMOK(nil);
end;

procedure TMainForm.PreviewChanged;
begin
  PMChange(nil);
end;

procedure TMainForm.StopBlendEdit;
begin
  if FBlendEdit then
  begin
    Doc.RollbackIndex := FSavedRollback;
    FBlendEdit := False;
  end;
  View.SetPreview(nil, False);
  FreeAndNil(FBlendPreview);
end;

procedure TMainForm.UpdateBlendPreview;
var
  F: TCadFeature;
  Cut: Boolean;
  Err: string;
  I: Integer;
  Refs: TCadStrArray;
begin
  F := PM.Feature;
  View.SetPreview(nil, False);
  FreeAndNil(FBlendPreview);
  Refs := PM.ItemRefs;
  View.Selected.Clear;
  for I := 0 to High(Refs) do
    View.Selected.Add(Refs[I]);
  if not (F is TCadBlendBase) or (Length(Refs) = 0) then
  begin
    PM.ShowMessageText('Selecione arestas ou faces na vista', False);
    Exit;
  end;
  if F.Validate <> '' then
  begin
    PM.ShowMessageText(F.Validate, True);
    Exit;
  end;
  FBlendPreview := RB.BlendPreview(TCadBlendBase(F), Cut, Err);
  if Assigned(FBlendPreview) then
  begin
    View.SetPreview(FBlendPreview, Cut);
    if Err <> '' then
      PM.ShowMessageText('Ignorada: ' + Err, False)
    else
      PM.ShowMessageText('', False);
  end
  else
    PM.ShowMessageText(Err, True);
end;

procedure TMainForm.BeginEdit(F: TCadFeature; AIsNew: Boolean);
var
  OrigB, CurB: TCadBox3;
  ScaleCenter: TCadVec3;
begin
  if Assigned(FEditor) then
    ExitSketch(nil);
  if PM.Visible then begin if PM.Feature=F then Exit;EndEdit(False);end;
  CadLogFeature('FEATURE.EDIT new='+BoolToStr(AIsNew,True),F);
  FreeAndNil(FSnapshot);
  FSnapshot := TJSONObject.Create;
  F.SaveAll(FSnapshot);
  FSnapName := F.Name;
  View.Selected.Clear;
  View.HighlightPrefix := F.Name + '/';
  if F is TCadExtrude then
    View.OperationSketchId:=TCadExtrude(F).SketchId
  else if F is TCadRevolve then
    View.OperationSketchId:=TCadRevolve(F).SketchId
  else if F is TCadSweep then
    View.OperationSketchId:=TCadSweep(F).SketchId
  else
    View.OperationSketchId:=0;
  Tree.Visible := False;
  PM.Visible := True;
  PM.Edit(Doc, F, AIsNew);
  View.PickEdges := (F is TCadBlendBase) or (F is TCadRevolve);
  { revolucao: eixo por linha do esboco; engrenagem: centro por ponto }
  View.PickSketchEntities := (F is TCadRevolve) or (F is TCadGear) or (F is TCadSweep);
  if F is TCadBlendBase then
  begin
    { como no SolidWorks: o modelo fica como antes da operacao (as arestas
      continuam clicaveis) e a previa mostra o material tirado/acrescentado }
    FSavedRollback := Doc.RollbackIndex;
    Doc.RollbackIndex := Doc.IndexOfId(F.Id);
    FBlendEdit := True;
    View.HighlightPrefix := '';
  end;
  RebuildModel;
  PMChange(nil);
  if F is TCadExtrude then
    FExtrudeEditor:=TCadExtrudeEditor.Create(View,RB,PM,TCadExtrude(F))
  else if F is TCadScale then
  begin
    if RB.ScaleSourceBounds(TCadScale(F), OrigB, CurB, ScaleCenter) then
      PM.SetScaleSourceSize(OrigB.Max.X - OrigB.Min.X,
        OrigB.Max.Y - OrigB.Min.Y, OrigB.Max.Z - OrigB.Min.Z);
    FScaleEditor := TCadScaleEditor.Create(View, RB, PM, TCadScale(F));
  end;
end;

procedure TMainForm.EndEdit(Accept: Boolean);
var
  F: TCadFeature;
  Err: string;
begin
  FreeAndNil(FExtrudeEditor);
  FreeAndNil(FScaleEditor);
  F := PM.Feature;
  View.OperationSketchId:=0;
  CadLogFeature('FEATURE.END accept='+BoolToStr(Accept,True),F);
  if (F <> nil) and not Accept then
  begin
    if PM.IsNew then
    begin
      Doc.DeleteFeature(F.Id, Err);
      { furo novo em face: apaga o esboco de posicao criado junto }
      if FAutoSketchId > 0 then
        Doc.DeleteFeature(FAutoSketchId, Err);
    end
    else if Assigned(FSnapshot) then
      F.LoadAll(FSnapshot);
  end;
  FreeAndNil(FSnapshot);
  FAutoSketchId := 0;
  StopBlendEdit;
  View.PickEdges := True;
  View.PickSketchEntities := False;
  View.Selected.Clear;
  PM.Visible := False;
  Tree.Visible := True;
  View.HighlightPrefix := '';
  SetStatus(0,'');
  if Accept then
    Modified;
  RebuildModel;
end;

procedure TMainForm.PMChange(Sender: TObject);
var
  F: TCadFeature;
  V: string;
begin
  F := PM.Feature;
  if F = nil then
    Exit;
  CadLogFeature('FEATURE.PARAMETERS',F);
  if FBlendEdit then
  begin
    RB.Rebuild;
    View.ModelChanged;
    UpdateBlendPreview;
    Exit;
  end;
  V := F.Validate;
  if V = '' then
  begin
    RB.Rebuild;
    View.ModelChanged;
    UpdatePartStatus;
    PM.RefreshInfo;
    if F.State = fsError then
      PM.ShowMessageText(F.Message, True)
    else if F.Message <> '' then
      PM.ShowMessageText(F.Message, False)
    else
      PM.ShowMessageText('', False);
  end
  else
  begin
    CadLog('ERROR.VALIDATION',F.Name+': '+V);
    PM.ShowMessageText(V, True);
  end;
end;

procedure TMainForm.PMOK(Sender: TObject);
var
  F: TCadFeature;
  V: string;
begin
  F := PM.Feature;
  if F = nil then
    Exit;
  V := F.Validate;
  if V <> '' then
  begin
    PM.ShowMessageText(V, True);
    Exit;
  end;
  StopBlendEdit;
  Screen.Cursor := crHourGlass;
  try
    RB.Rebuild;
  finally
    Screen.Cursor := crDefault;
  end;
  { Refresh borrowed meshes before the error dialog dispatches WM_PAINT. }
  View.ModelChanged;
  UpdatePartStatus;
  if F.State = fsError then
  begin
    { como no SolidWorks: aceita, mas fica marcada em vermelho na arvore }
    if CadMessageDlg(F.Message + LineEnding + 'Manter a operação com erro?', mtWarning,
      [mbYes, mbNo], 0) <> mrYes then
    begin
      if F is TCadBlendBase then
      begin
        FSavedRollback := Doc.RollbackIndex;
        Doc.RollbackIndex := Doc.IndexOfId(F.Id);
        FBlendEdit := True;
        PMChange(nil);
      end;
      Exit;
    end;
  end;
  EndEdit(True);
end;

procedure TMainForm.PMCancel(Sender: TObject);
begin
  EndEdit(False);
end;

{ ---------- avaliar / exibir ---------- }

procedure TMainForm.MassClick(Sender: TObject);
var
  I: Integer;
  Parts: array of TCadMassProps;
  Vol, Area, Rho: Double;
  C, PM3: TCadVec3;
  I3, Ax: TCadMat3x3;
  M: TCadMaterial;
  S: string;
begin
  if RB.BodyCount = 0 then
  begin
    CadMessageDlg('A peça ainda não tem corpos sólidos.', mtInformation, [mbOK], 0);
    Exit;
  end;
  Vol := 0;
  Area := 0;
  C := V3(0, 0, 0);
  SetLength(Parts, RB.BodyCount);
  for I := 0 to RB.BodyCount - 1 do
  begin
    Parts[I] := RB.Body(I).Mesh.MassProps;
    Vol := Vol + Parts[I].Volume;
    Area := Area + Parts[I].Area;
    C := VAdd(C, VScale(Parts[I].Centroid, Parts[I].Volume));
  end;
  if Vol > 0 then
    C := VScale(C, 1 / Vol);
  if not CadFindMaterial(Doc.Material, M) then
    M := CadMaterial(0);
  { densidade em g/mm3: os momentos saem em g.mm2 }
  if Vol > 0 then Rho := CadMassKg(M, Vol) * 1000 / Vol else Rho := 0;
  CadCombineInertia(Parts, C, I3);
  CadPrincipalMoments(I3, PM3, Ax);
  S := Format('Material: %s (%s kg/m³)' + LineEnding +
    'Volume: %s mm³' + LineEnding + 'Área de superfície: %s mm²' + LineEnding +
    'Massa: %s g' + LineEnding + 'Centro de massa (mm): X = %s  Y = %s  Z = %s' + LineEnding +
    'Corpos: %d' + LineEnding + LineEnding +
    'Momentos de inércia no centro de massa (g·mm²), eixos do modelo:' + LineEnding +
    '  Ixx = %s   Ixy = %s   Ixz = %s' + LineEnding +
    '  Iyx = %s   Iyy = %s   Iyz = %s' + LineEnding +
    '  Izx = %s   Izy = %s   Izz = %s' + LineEnding +
    'Momentos principais (g·mm²): Px = %s  Py = %s  Pz = %s' + LineEnding +
    'Eixos principais: Ix = (%s; %s; %s)  Iy = (%s; %s; %s)  Iz = (%s; %s; %s)',
    [M.Name, CadFmt(M.Density, 0), CadFmt(Vol, 2), CadFmt(Area, 2),
     CadFmt(CadMassKg(M, Vol) * 1000, 2), CadFmt(C.X, 3), CadFmt(C.Y, 3), CadFmt(C.Z, 3),
     RB.BodyCount,
     CadFmt(Rho * I3[0, 0], 2), CadFmt(Rho * I3[0, 1], 2), CadFmt(Rho * I3[0, 2], 2),
     CadFmt(Rho * I3[1, 0], 2), CadFmt(Rho * I3[1, 1], 2), CadFmt(Rho * I3[1, 2], 2),
     CadFmt(Rho * I3[2, 0], 2), CadFmt(Rho * I3[2, 1], 2), CadFmt(Rho * I3[2, 2], 2),
     CadFmt(Rho * PM3.X, 2), CadFmt(Rho * PM3.Y, 2), CadFmt(Rho * PM3.Z, 2),
     CadFmt(Ax[0, 0], 3), CadFmt(Ax[1, 0], 3), CadFmt(Ax[2, 0], 3),
     CadFmt(Ax[0, 1], 3), CadFmt(Ax[1, 1], 3), CadFmt(Ax[2, 1], 3),
     CadFmt(Ax[0, 2], 3), CadFmt(Ax[1, 2], 3), CadFmt(Ax[2, 2], 3)]);
  CadMessageDlg('Propriedades de massa - ' + Doc.Name, S, mtInformation, [mbOK], 0);
end;

procedure TMainForm.EquationsClick(Sender: TObject);
var
  D: TCadEquationsDialog;
begin
  if PM.Visible or Assigned(FEditor) then
    Exit;
  D := TCadEquationsDialog.CreateFor(Self, Doc);
  try
    if (D.ShowModal = mrOK) and (D.ChangedCount > 0) then
    begin
      CadLog('EQUATIONS', Format('changed=%d', [D.ChangedCount]));
      RB.Invalidate;
      RebuildModel;
      Modified;
    end;
  finally
    D.Free;
  end;
end;

procedure TMainForm.MeasureClick(Sender: TObject);
var
  R: TCadMeasureResult;
begin
  R := CadMeasure(RB, View.Selected);
  try
    CadMessageDlg('Medir', R.Lines.Text, mtInformation, [mbOK], 0);
  finally
    R.Lines.Free;
  end;
end;

function TMainForm.SelectedFaceNormal(out N: TCadVec3): Boolean;
var
  I, F: Integer;
  B: TCadBody;
begin
  Result := False;
  N := V3(0, 0, 0);
  for I := 0 to View.Selected.Count - 1 do
    if (Pos('face:', View.Selected[I]) = 1) and
      RB.FindFace(Copy(View.Selected[I], 6, MaxInt), B, F) and
      (B.Mesh.Faces[F].Surf = skPlane) then
    begin
      N := B.Mesh.Faces[F].Axis;
      Exit(True);
    end;
end;

function TMainForm.AskStlOptions(out ABinary: Boolean; out AOrient: TCadStlOrient): Boolean;
var
  F: TForm;
  RO, RF: TRadioGroup;
  O: TCadStlOrient;
  B: TButton;
  N: TCadVec3;
begin
  ABinary := True;
  AOrient := soYToZ;
  F := TForm.CreateNew(Self);
  try
    F.Caption := 'Exportar STL';
    F.Position := poOwnerFormCenter;
    F.BorderStyle := bsDialog;
    F.Width := 380;
    F.Height := 270;
    RO := TRadioGroup.Create(F);
    RO.Parent := F;
    RO.SetBounds(10, 8, 360, 110);
    RO.Caption := 'Orientação (o MultiSlicer usa Z para cima)';
    for O := Low(TCadStlOrient) to High(TCadStlOrient) do
      RO.Items.Add(CAD_STL_ORIENT_NAMES[O]);
    RO.ItemIndex := 0;
    if SelectedFaceNormal(N) then
      RO.ItemIndex := Ord(soFaceDown);
    RF := TRadioGroup.Create(F);
    RF.Parent := F;
    RF.SetBounds(10, 124, 360, 76);
    RF.Caption := 'Formato';
    RF.Items.Add('Binário (menor, recomendado)');
    RF.Items.Add('Texto (ASCII)');
    RF.ItemIndex := 0;
    B := TButton.Create(F);
    B.Parent := F;
    B.SetBounds(196, 210, 84, 30);
    B.Caption := 'Exportar';
    B.Default := True;
    B.ModalResult := mrOK;
    B := TButton.Create(F);
    B.Parent := F;
    B.SetBounds(286, 210, 84, 30);
    B.Caption := 'Cancelar';
    B.Cancel := True;
    B.ModalResult := mrCancel;
    Result := F.ShowModal = mrOK;
    if Result then
    begin
      AOrient := TCadStlOrient(RO.ItemIndex);
      ABinary := RF.ItemIndex = 0;
      if (AOrient = soFaceDown) and not SelectedFaceNormal(N) then
      begin
        CadMessageDlg('Selecione na vista a face plana que vai apoiada na mesa.', mtInformation, [mbOK], 0);
        Result := False;
      end;
    end;
  finally
    F.Free;
  end;
end;

function TMainForm.ExportSTLTo(const AFile: string; ABinary: Boolean; AOrient: TCadStlOrient): Boolean;
var
  Meshes: array of TCadMesh;
  I: Integer;
  N: TCadVec3;
  Err: string;
begin
  Result := False;
  if RB.BodyCount = 0 then
  begin
    CadMessageDlg('A peça ainda não tem corpos sólidos.', mtInformation, [mbOK], 0);
    Exit;
  end;
  SetLength(Meshes, RB.BodyCount);
  for I := 0 to RB.BodyCount - 1 do
    Meshes[I] := RB.Body(I).Mesh;
  SelectedFaceNormal(N);
  Result := CadExportSTL(Meshes, AFile, ABinary, AOrient, N, Doc.Name, Err);
  if Result then
    SetStatus(0, 'STL gravado: ' + AFile)
  else
    CadMessageDlg('Não foi possível exportar o STL:' + LineEnding + Err, mtError, [mbOK], 0);
end;

procedure TMainForm.ExportSTLClick(Sender: TObject);
var
  D: TSaveDialog;
  Bin: Boolean;
  O: TCadStlOrient;
begin
  if not AskStlOptions(Bin, O) then
    Exit;
  D := TSaveDialog.Create(Self);
  try
    D.Filter := 'STL (*.stl)|*.stl';
    D.DefaultExt := 'stl';
    D.FileName := Doc.Name + '.stl';
    if Doc.FileName <> '' then
      D.InitialDir := ExtractFilePath(Doc.FileName);
    D.Options := D.Options + [ofOverwritePrompt];
    if D.Execute then
      ExportSTLTo(D.FileName, Bin, O);
  finally
    D.Free;
  end;
end;

function TMainForm.KernelText: string;
begin
  if OcctAvailable then
  begin
    Result := 'OpenCascade ' + OcctVersion;
    if not RB.UseOcct then
      Result := Result + ' (desligado: usando o núcleo Pascal)';
  end
  else
    Result := 'Pascal (malha) — OpenCascade indisponível: ' + OcctLoadError;
end;

procedure TMainForm.KernelClick(Sender: TObject);
begin
  if PM.Visible or Assigned(FEditor) then
    Exit;
  if not OcctAvailable then
  begin
    CadMessageDlg('Núcleo geométrico: ' + KernelText, mtInformation, [mbOK], 0);
    Exit;
  end;
  RB.UseOcct := not RB.UseOcct;
  SaveSettings;
  RebuildModel;
  SetStatus(0, 'Núcleo geométrico: ' + KernelText);
end;

procedure TMainForm.ExportSTEPClick(Sender: TObject);
begin
  ExportExact(False);
end;

procedure TMainForm.ExportIGESClick(Sender: TObject);
begin
  ExportExact(True);
end;

procedure TMainForm.ExportExact(AsIGES: Boolean);
var
  D: TSaveDialog;
  Shapes: array of TOcctShape;
  I: Integer;
  Err, FormatName: string;
  Written: Boolean;
begin
  if AsIGES then FormatName := 'IGES' else FormatName := 'STEP';
  if not RB.OcctActive then
  begin
    CadMessageDlg(FormatName + ' precisa do núcleo OpenCascade.' + LineEnding + KernelText, mtWarning, [mbOK], 0);
    Exit;
  end;
  if AsIGES and not OcctHasIGES then
  begin
    CadMessageDlg('Atualize a ponte OpenCascade para exportar IGES.', mtWarning, [mbOK], 0);
    Exit;
  end;
  Shapes := nil;
  for I := 0 to RB.BodyCount - 1 do
    if RB.BodyShape(I) <> nil then
    begin
      SetLength(Shapes, Length(Shapes) + 1);
      Shapes[High(Shapes)] := RB.BodyShape(I);
    end;
  if Length(Shapes) = 0 then
  begin
    CadMessageDlg('A peça não tem sólido para exportar. Para malhas, use STL.', mtInformation, [mbOK], 0);
    Exit;
  end;
  if (Length(Shapes) <> RB.BodyCount) and
    (CadMessageDlg('Apenas os sólidos serão exportados. Deseja continuar?', mtConfirmation, [mbYes, mbNo], 0) <> mrYes) then
    Exit;
  D := TSaveDialog.Create(Self);
  try
    if AsIGES then
    begin
      D.Filter := 'IGES (*.igs;*.iges)|*.igs;*.iges';
      D.DefaultExt := 'igs';
    end
    else
    begin
      D.Filter := 'STEP (*.step;*.stp)|*.step;*.stp';
      D.DefaultExt := 'step';
    end;
    D.FileName := Doc.Name + '.' + D.DefaultExt;
    if Doc.FileName <> '' then
      D.InitialDir := ExtractFilePath(Doc.FileName);
    D.Options := D.Options + [ofOverwritePrompt];
    if not D.Execute then Exit;
    if AsIGES then Written := OcctIGESWrite(Shapes, D.FileName, Err)
    else Written := OcctStepWrite(Shapes, D.FileName, Err);
    if Written then SetStatus(0, FormatName + ' gravado: ' + D.FileName)
    else CadMessageDlg('Não foi possível gravar ' + FormatName + ': ' + Err, mtError, [mbOK], 0);
  finally
    D.Free;
  end;
end;

procedure TMainForm.EnsureAIConfig;
begin
  if FAIConfigLoaded then Exit;
  FAIConfig := LoadCadAIConfig;
  FAIConfigLoaded := True;
end;

function TMainForm.Editing: Boolean;
begin
  Result := PM.Visible or Assigned(FEditor) or FPendingSketch;
end;

procedure TMainForm.AgentChanged;
var Keep: TNotifyEvent;
begin
  { a peca pode ter sido refeita: o que estava selecionado nao existe mais }
  View.Selected.Clear; View.HighlightPrefix := ''; Tree.Selected := nil;
  Keep := OnUserEdit; OnUserEdit := nil;
  try
    RebuildModel; View.FitAll; Modified;
  finally OnUserEdit := Keep; end;
end;

procedure TMainForm.ConfigureAI;
begin
  ConfigureAIClick(nil);
end;

function TMainForm.AIConfig: TCadAIConfig;
begin
  EnsureAIConfig; Result := FAIConfig;
end;

procedure TMainForm.ConfigureAIClick(Sender: TObject);
begin
  EnsureAIConfig;
  EditCadAIConfig(Self, FAIConfig);
end;

procedure TMainForm.RigEditorClick(Sender: TObject);
begin
  if PM.Visible or Assigned(FEditor) then Exit;
  EnsureAIConfig;
  if EditCadRig(Self,Doc,RB,FAIConfig) then
  begin
    Modified;
    SetStatus(0,'Esqueleto e movimentos atualizados. Salve o projeto .mcad.');
  end;
end;

procedure TMainForm.InstallAvatar(var Avatar: TCadAvatarMesh; Rig: TCadRig);
begin
  if not ConfirmDiscard then Exit;
  FLastSketchId:=0;FPendingSketch:=False;Tree.Selected:=nil;Doc.NewPart;
  Doc.Name:='Avatar';Doc.AddFeature(Avatar);Avatar:=nil;Doc.Rig.Assign(Rig);
  RB.Invalidate;View.Selected.Clear;RebuildModel;View.SetView(svIso);View.FitAll;
  UpdateCaption;ResetUndo;Modified;
  RigEditorClick(nil);
end;

procedure TMainForm.CreateAvatarClick(Sender: TObject);
var Avatar:TCadAvatarMesh;Rig:TCadRig;
begin
  if PM.Visible or Assigned(FEditor) then Exit;
  Avatar:=nil;Rig:=nil;
  try
    if CreateCadAvatar(Self,Avatar,Rig) then InstallAvatar(Avatar,Rig);
  finally Avatar.Free;Rig.Free;end;
end;

procedure TMainForm.ImportAvatarClick(Sender: TObject);
var D:TOpenDialog;Avatar:TCadAvatarMesh;Rig:TCadRig;Path,Notes:string;OldCursor:TCursor;
begin
  if PM.Visible or Assigned(FEditor) then Exit;
  D:=TOpenDialog.Create(Self);
  try
    D.Filter:='Avatar Assistente / glTF|avatar.json;*.gltf;*.glb|Projeto do Assistente|avatar.json|glTF 2.0|*.gltf;*.glb';
    D.Options:=D.Options+[ofFileMustExist];if not D.Execute then Exit;Path:=D.FileName;
  finally D.Free;end;
  Avatar:=nil;Rig:=nil;OldCursor:=Screen.Cursor;Screen.Cursor:=crHourGlass;
  try
    try CadImportAvatar(Path,Avatar,Rig,Notes);
    finally Screen.Cursor:=OldCursor;end;
    if SizeCadAvatar(Self,Avatar,Rig) then InstallAvatar(Avatar,Rig);
    if Notes<>'' then SetStatus(0,Notes);
  finally Avatar.Free;Rig.Free;end;
end;

procedure TMainForm.SizeAvatarClick(Sender:TObject);
var I:Integer;
begin
 if PM.Visible or Assigned(FEditor) then Exit;
 for I:=0 to Doc.Count-1 do if Doc[I] is TCadAvatarMesh then begin
  if SizeCadAvatar(Self,TCadAvatarMesh(Doc[I]),Doc.Rig) then begin RB.Invalidate;RebuildModel;View.FitAll;Modified;end;
  Exit;
 end;
 SetStatus(0,'Crie ou importe um avatar antes de ajustar a altura.');
end;

procedure TMainForm.GenerateText3DClick(Sender: TObject);
var F: TCadGeneratedMesh;
begin
  if PM.Visible or Assigned(FEditor) then Exit;
  EnsureAIConfig;
  { aberto por uma tarefa do MultiProject: a especificacao da tarefa vira o texto inicial }
  F := GenerateCadMesh(Self, FAIConfig, SuiteTaskBrief(ReadSuiteContext.TaskFile));
  if F = nil then Exit;
  try
    Doc.AddFeature(F);
  except
    F.Free;
    raise;
  end;
  RebuildModel;
  Modified;
  View.FitAll;
  if F.State = fsOk then
    SetStatus(0, 'Malha gerada adicionada. Salve a peça para guardar o modelo.')
  else
    SetStatus(0, F.Message);
end;

procedure TMainForm.ImportSTEPClick(Sender: TObject);
var
  D: TOpenDialog;
  F: TCadImportStep;
  Fn, Fmt, Ext: string;
begin
  if PM.Visible or Assigned(FEditor) then
    Exit;
  D := TOpenDialog.Create(Self);
  try
    D.Title := 'Importar arquivo de outro CAD';
    D.Filter := CAD_IMPORT_FILTER + '|Todos os arquivos|*.*';
    if Doc.FileName <> '' then
      D.InitialDir := ExtractFilePath(Doc.FileName);
    if not D.Execute then
      Exit;
    Fn := D.FileName;
  finally
    D.Free;
  end;
  Ext := LowerCase(ExtractFileExt(Fn));
  if (Ext = '.sldprt') or (Ext = '.sldasm') or (Ext = '.slddrw') or (Ext = '.ipt') or (Ext = '.iam') or
     (Ext = '.prt') or (Ext = '.catpart') or (Ext = '.catproduct') or (Ext = '.x_t') or (Ext = '.x_b') or
     (Ext = '.f3d') or (Ext = '.3dm') or (Ext = '.dwg') then
  begin
    CadMessageDlg('O formato ' + Ext + ' é fechado (SolidWorks, Inventor, Creo/NX, CATIA, Parasolid, Fusion, ' +
      'Rhino ou AutoCAD DWG) e não pode ser lido diretamente.' + LineEnding + LineEnding +
      'No programa de origem (ou no visualizador gratuito dele, como o eDrawings do SolidWorks), use ' +
      '"Salvar como" STEP (.step) para peças e montagens, ou DXF para desenhos 2D, e importe esse arquivo.',
      mtInformation, [mbOK], 0);
    Exit;
  end;
  if Ext = '.dxf' then
  begin
    CadMessageDlg('DXF é desenho 2D: use "Importar DXF em esboço...".', mtInformation, [mbOK], 0);
    Exit;
  end;
  Fmt := CadImportFormat(Fn);
  if Fmt = '' then
  begin
    CadMessageDlg('Formato não suportado: ' + Ext, mtWarning, [mbOK], 0);
    Exit;
  end;
  if (Fmt <> 'mesh') and not RB.OcctActive then
  begin
    CadMessageDlg('Importar ' + UpperCase(Fmt) + ' precisa do núcleo OpenCascade.' + LineEnding + KernelText,
      mtWarning, [mbOK], 0);
    Exit;
  end;
  F := TCadImportStep.Create;
  if Doc.FileName <> '' then
    F.FileName := ExtractRelativePath(ExtractFilePath(Doc.FileName), Fn)
  else
    F.FileName := Fn;
  if Fmt = 'mesh' then
    F.ZUp := CadMessageDlg('A malha vem com Z para cima (padrão de impressoras 3D e da maioria dos CADs)?' +
      LineEnding + 'Sim: gira para o Y para cima do MultiCAD. Não: mantém como está.',
      mtConfirmation, [mbYes, mbNo], 0) = mrYes;
  Doc.AddFeature(F);
  RebuildModel;
  Modified;
  if F.State = fsError then
    CadMessageDlg(F.Message, mtWarning, [mbOK], 0)
  else if F.State = fsWarning then
  begin
    SetStatus(0, 'Importado com aviso: ' + Fn);
    CadMessageDlg(F.Message, mtInformation, [mbOK], 0);
  end
  else
    SetStatus(0, 'Importado: ' + Fn);
end;

procedure TMainForm.ImportDXFClick(Sender: TObject);
var
  D: TOpenDialog;
  Fn, R, Err: string;
  S: TCadSketch;
  Info: TCadDxfImportInfo;
  Fr: TCadFrame;
begin
  if PM.Visible or Assigned(FEditor) then
    Exit;
  D := TOpenDialog.Create(Self);
  try
    D.Title := 'Importar desenho DXF para um esboço';
    D.Filter := 'Desenho DXF (*.dxf)|*.dxf;*.DXF|Todos os arquivos|*.*';
    if Doc.FileName <> '' then
      D.InitialDir := ExtractFilePath(Doc.FileName);
    if not D.Execute then
      Exit;
    Fn := D.FileName;
  finally
    D.Free;
  end;
  { plano marcado (ou face plana); sem nada marcado, o plano Frontal }
  R := SelectedPlaneRef;
  if (R = '') and (SelectedFeature is TCadPlane) then
    R := 'plane:' + IntToStr(SelectedFeature.Id);
  if R = '' then
    R := 'plane:' + IntToStr(MCAD_ID_FRONTAL);
  if not RB.ResolvePlane(R, Fr, Err) then
  begin
    CadMessageDlg('Não dá para esboçar em "' + R + '": ' + Err, mtWarning, [mbOK], 0);
    Exit;
  end;
  S := Doc.AddSketch(R);
  try
    Info := CadImportDXF(Fn, S, False);
  except
    on E: Exception do
    begin
      Doc.DeleteFeature(S.Id, Err);
      CadMessageDlg('Não foi possível importar o DXF: ' + E.Message, mtWarning, [mbOK], 0);
      Exit;
    end;
  end;
  Modified;
  RebuildModel;
  SetStatus(0, Format('DXF importado: %d linhas, %d arcos, %d círculos (%.1f x %.1f mm).',
    [Info.Lines, Info.Arcs, Info.Circles, Info.MaxX - Info.MinX, Info.MaxY - Info.MinY]));
  if Info.Warning <> '' then
    CadMessageDlg('DXF importado. ' + Info.Warning, mtInformation, [mbOK], 0);
  EditSketch(S);
end;

procedure TMainForm.ExportDXFClick(Sender: TObject);
var
  D: TSaveDialog;
  S: TCadSketch;
  F: TCadFeature;
  I, Face, Loops: Integer;
  B: TCadBody;
  Err, FaceRef, Base: string;
  Ok: Boolean;
begin
  { face plana selecionada na vista, ou o esboco selecionado/em edicao }
  FaceRef := '';
  for I := 0 to View.Selected.Count - 1 do
    if Pos('face:', View.Selected[I]) = 1 then
    begin
      FaceRef := Copy(View.Selected[I], 6, MaxInt);
      Break;
    end;
  S := nil;
  if FaceRef = '' then
  begin
    if Assigned(FEditor) then
      S := FEditor.Sketch
    else
    begin
      F := SelectedFeature;
      if F is TCadSketch then
        S := TCadSketch(F);
      for I := 0 to View.Selected.Count - 1 do
        if Pos('sketch:', View.Selected[I]) = 1 then
        begin
          F := Doc.FindById(StrToIntDef(Copy(View.Selected[I], 8, MaxInt), 0));
          if F is TCadSketch then
            S := TCadSketch(F);
        end;
    end;
    if S = nil then
    begin
      CadMessageDlg('Selecione uma face plana na vista ou um esboço na árvore.', mtInformation, [mbOK], 0);
      Exit;
    end;
    Base := S.Name;
  end
  else
    Base := StringReplace(StringReplace(FaceRef, '/', '-', [rfReplaceAll]), ':', '', [rfReplaceAll]);
  D := TSaveDialog.Create(Self);
  try
    D.Filter := 'DXF (*.dxf)|*.dxf';
    D.DefaultExt := 'dxf';
    D.FileName := Doc.Name + '-' + Base + '.dxf';
    if Doc.FileName <> '' then
      D.InitialDir := ExtractFilePath(Doc.FileName);
    D.Options := D.Options + [ofOverwritePrompt];
    if not D.Execute then
      Exit;
    if FaceRef <> '' then
    begin
      Ok := RB.FindFace(FaceRef, B, Face) and
        CadExportFaceDXF(B.Mesh, Face, D.FileName, Loops, Err);
      if Ok then
        SetStatus(0, Format('DXF gravado (%d contorno(s)): %s', [Loops, D.FileName]));
    end
    else
    begin
      Ok := CadExportSketchDXF(S, D.FileName, Err);
      if Ok then
        SetStatus(0, 'DXF gravado: ' + D.FileName);
    end;
    if not Ok then
      CadMessageDlg('Não foi possível exportar o DXF:' + LineEnding + Err, mtError, [mbOK], 0);
  finally
    D.Free;
  end;
end;

procedure TMainForm.OpenSlicerClick(Sender: TObject);
var
  Registry: TSuiteRegistry;
  Root, Candidate, Err, Fn: string;
  C: TSuiteContext;
  I: Integer;
begin
  { STL em pe ao lado do .mcad (ou na pasta temporaria) e abre o MultiSlicer,
    como o "Abrir no ..." do MakePCB }
  if Doc.FileName <> '' then
    Fn := ChangeFileExt(Doc.FileName, '.stl')
  else
    Fn := GetTempDir + Doc.Name + '.stl';
  if not ExportSTLTo(Fn, True, soYToZ) then
    Exit;
  Registry := TSuiteRegistry.Create;
  try
    C := ReadSuiteContext;
    Root := ExtractFilePath(ParamStr(0));
    Candidate := Root;
    for I := 0 to 5 do
    begin
      if DirectoryExists(IncludeTrailingPathDelimiter(Candidate) + 'multisuite') then
      begin
        Root := Candidate;
        Break;
      end;
      Candidate := ExtractFileDir(ExcludeTrailingPathDelimiter(Candidate));
    end;
    if TSuiteLauncher.LaunchArtifact(Registry.Tool(Registry.Find(stiMultiSlicer)), Root,
      C.ProjectRoot, Fn, Err) then
      SetStatus(0, 'Peça aberta no MultiSlicer: ' + Fn)
    else
      CadMessageDlg('Não foi possível abrir o MultiSlicer:' + LineEnding + Err + LineEnding +
        'O STL foi gravado em ' + Fn, mtWarning, [mbOK], 0);
  finally
    Registry.Free;
  end;
end;

procedure TMainForm.SectionClick(Sender: TObject);
var
  R, Err: string;
  Fr: TCadFrame;
  B: TCadBox3;
begin
  if View.SectionOn then
  begin
    View.SetSection(False, Fr);
    Exit;
  end;
  R := SelectedPlaneRef;
  if (R = '') or not RB.ResolvePlane(R, Fr, Err) then
  begin
    Fr := StdFrame(spFrontal);
    B := View.ModelBox;
    if not B.Empty then
      Fr.Origin := V3(0, 0, (B.Min.Z + B.Max.Z) / 2);
  end;
  View.SetSection(True, Fr);
end;

procedure TMainForm.RebuildClick(Sender: TObject);
begin
  RB.Invalidate;
  RebuildModel;
end;

procedure TMainForm.StyleClick(Sender: TObject);
begin
  View.Style := TCadDisplayStyle(TComponent(Sender).Tag);
end;

procedure TMainForm.ViewClick(Sender: TObject);
begin
  if TComponent(Sender).Tag < 0 then
    View.FitAll
  else
    View.SetView(TCadStdView(TComponent(Sender).Tag));
end;

procedure TMainForm.NormalToClick(Sender: TObject);
var
  R: string;
  F: TCadFeature;
begin
  if Assigned(FEditor) then
  begin
    FEditor.NormalTo;
    Exit;
  end;
  R := SelectedPlaneRef;
  if R = '' then
  begin
    F := SelectedFeature;
    if F is TCadSketch then
      R := TCadSketch(F).PlaneRef;
  end;
  NormalToRef(R);
end;

procedure TMainForm.NormalToRef(const ARef: string);
var
  Fr: TCadFrame;
  Err: string;
begin
  if (ARef = '') or not RB.ResolvePlane(ARef, Fr, Err) then
  begin
    SetStatus(1, 'Normal a: selecione um plano, face plana ou esboço');
    Exit;
  end;
  { repetir vira para o outro lado }
  FNormalFlip := VDist(View.Camera.Back, Fr.Normal) < 1E-6;
  View.PushView;
  View.Camera.NormalTo(Fr, FNormalFlip);
  View.FitAll;
end;

procedure TMainForm.PerspectiveClick(Sender: TObject);
begin
  View.Camera.Perspective := not View.Camera.Perspective;
  View.Redraw;
end;

procedure TMainForm.PlanesClick(Sender: TObject);
var
  ShowIt: Boolean;
begin
  ShowIt := not View.IsHidden(-1);
  View.SetHidden(-1, ShowIt);
  View.ShowStdPlane(MCAD_ID_FRONTAL, ShowIt);
  View.ShowStdPlane(MCAD_ID_SUPERIOR, ShowIt);
  View.ShowStdPlane(MCAD_ID_LATERAL, ShowIt);
end;

procedure TMainForm.EditSketchById(AId: Integer);
begin
  if Doc.FindById(AId) is TCadSketch then
    EditSketch(TCadSketch(Doc.FindById(AId)));
end;

procedure TMainForm.EditFeatureById(AId: Integer);
begin
  if Assigned(Doc.FindById(AId)) then
    BeginEdit(Doc.FindById(AId), False);
end;

procedure TMainForm.CancelEdit;
begin
  if PM.Visible then
    EndEdit(False);
end;

procedure TMainForm.ExitSketchMode;
begin
  ExitSketch(nil);
end;

{ ---------- vista ---------- }

procedure TMainForm.ViewPick(Sender: TObject; const ARef: string; Shift: TShiftState);
var
  OrigB, CurB: TCadBox3;
  ScaleCenter: TCadVec3;
  I, Id: Integer;
  N: TTreeNode;
begin
  CadLog('SELECT.VIEW',ARef+' ctrl='+BoolToStr(ssCtrl in Shift,True));
  if PM.Visible then
  begin
    if PM.SetPickedRef(ARef) then
    begin
      if (PM.Feature is TCadScale) and
         RB.ScaleSourceBounds(TCadScale(PM.Feature), OrigB, CurB, ScaleCenter) then
        PM.SetScaleSourceSize(OrigB.Max.X - OrigB.Min.X,
          OrigB.Max.Y - OrigB.Min.Y, OrigB.Max.Z - OrigB.Min.Z);
      SetStatus(0, 'Referência: ' + ARef);
    end;
    Exit;
  end;
  if FPendingSketch then
  begin
    if (Pos('plane:', ARef) = 1) or (Pos('face:', ARef) = 1) then
      StartSketch(ARef);
    Exit;
  end;
  if not (ssCtrl in Shift) then
    View.Selected.Clear;
  View.HighlightPrefix := '';
  if ARef <> '' then
  begin
    I := View.Selected.IndexOf(ARef);
    if I >= 0 then
      View.Selected.Delete(I)
    else
      View.Selected.Add(ARef);
  end;
  { espelha na arvore }
  Id := 0;
  if (Pos('plane:', ARef) = 1) or (Pos('sketch:', ARef) = 1) or (Pos('axis:', ARef) = 1) then
    Id := StrToIntDef(Copy(ARef, Pos(':', ARef) + 1, MaxInt), 0);
  FRefreshingTree := True;
  try
    Tree.Selected := nil;
    if Id > 0 then
      for I := 0 to Tree.Items.Count - 1 do
      begin
        N := Tree.Items[I];
        if PtrInt(N.Data) = Id then
        begin
          N.Selected := True;
          Break;
        end;
      end;
  finally
    FRefreshingTree := False;
  end;
  if ARef <> '' then
    SetStatus(0, 'Selecionado: ' + ARef)
  else
    SetStatus(0, '');
  View.Redraw;
end;

procedure TMainForm.ViewHover(Sender: TObject);
begin
  if View.Hover <> '' then
    SetStatus(0, View.Hover)
  else if not Assigned(FEditor) then
    SetStatus(0, '');
end;

procedure TMainForm.ViewNormalTo(Sender: TObject);
begin
  NormalToClick(nil);
end;

procedure TMainForm.FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Key=VK_ESCAPE) and Assigned(FExtrudeEditor) and FExtrudeEditor.CancelDrag then
  begin Key:=0;Exit;end;
  if (Key=VK_ESCAPE) and Assigned(FScaleEditor) and FScaleEditor.CancelDrag then
  begin Key:=0;Exit;end;
  if Tree.IsEditing or (Assigned(FEditor) and FEditor.Typing) then
    Exit;
  if (ActiveControl is TCustomEdit) or (ActiveControl is TCustomComboBox) then
  begin
    if Key = VK_ESCAPE then
    begin
      if PM.Visible then
        EndEdit(False)
      else if Assigned(FEditor) then
        FEditor.Escape;
      Key := 0;
    end;
    Exit;
  end;
  case Key of
    VK_ESCAPE:
      begin
        if FDrawingMode then
        begin
          if FSheetCanvas.IsPlacing then FSheetCanvas.CancelPlaceView
          else ExitDrawingMode(nil);
        end
        else if FPendingSketch then
        begin
          FPendingSketch := False;
          View.PickEdges := True;
          View.ShowStdPlane(MCAD_ID_FRONTAL, False);
          View.ShowStdPlane(MCAD_ID_SUPERIOR, False);
          View.ShowStdPlane(MCAD_ID_LATERAL, False);
          UpdatePartStatus;
        end
        else if Assigned(FEditor) then
          FEditor.Escape
        else if PM.Visible then
          EndEdit(False)
        else
        begin
          View.Selected.Clear;
          View.HighlightPrefix := '';
          View.Redraw;
        end;
        Key := 0;
      end;
    VK_DELETE:
      begin
        if Assigned(FEditor) then
          FEditor.DeleteSelection
        else if Tree.Focused then
          MenuDelete(nil);
        Key := 0;
      end;
    VK_RETURN:
      if PM.Visible then
      begin
        PMOK(nil);
        Key := 0;
      end;
    VK_S:
      if ssCtrl in Shift then
      begin
        SaveClick(nil);
        Key := 0;
      end;
    VK_N:
      if ssCtrl in Shift then
      begin
        NewClick(nil);
        Key := 0;
      end;
    VK_O:
      if ssCtrl in Shift then
      begin
        OpenClick(nil);
        Key := 0;
      end;
    VK_B:
      if ssCtrl in Shift then
      begin
        RebuildClick(nil);
        Key := 0;
      end;
    VK_Z:
      if (ssCtrl in Shift) and not (ssShift in Shift) then
      begin
        UndoClick(nil);
        Key := 0;
      end
      else
        View.HandleKey(Key, Shift);
    VK_Y:
      if ssCtrl in Shift then
      begin
        RedoClick(nil);
        Key := 0;
      end;
    VK_1..VK_8, VK_F, VK_LEFT, VK_RIGHT, VK_UP, VK_DOWN:
      if FDrawingMode and (Key = VK_F) then
        FSheetCanvas.FitToView
      else if not Tree.Focused or (ssCtrl in Shift) then
        View.HandleKey(Key, Shift);
  end;
end;

end.

