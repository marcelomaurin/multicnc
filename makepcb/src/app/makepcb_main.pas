unit makepcb_main;

{ Tela principal do MakePCB, no padrao visual da suite (igual ao LaserPCB):
  cabecalho, etapas a esquerda, area de desenho no centro com barra de
  ferramentas, painel da etapa a direita e rodape com as acoes finais.

  Etapas: 1 Placa, 2 Componentes (galeria), 3 Ligacoes, 4 Trilhas
  (manual, autoroteamento e DRC), 5 Fabricar (lista de materiais,
  Gerber + Excellon para o LaserPCB). Vistas como as abas do PCB Wizard:
  Normal, Mundo real, Sem componentes e Arte final. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Forms, Controls, StdCtrls, ExtCtrls, ComCtrls, Grids,
  Dialogs, Graphics, Menus, LCLType, makepcb_model, makepcb_library, makepcb_render,
  makepcb_editor, makepcb_gallery, makepcb_select, makepcb_fpeditor, makepcb_schematic,
  makepcb_schedit, makepcb_print, multisuite_controls, multisuite_icons, multisuite_types;

type
  TMakePCBForm = class(TForm)
  private
    Doc: TMPDocument;
    Lib: TMPLibrary;
    Editor: TMPEditor;
    Sch: TMPSchematic;
    SchEditor: TMPSchematicEditor;
    SchPanel, BoardBar: TPanel;
    SchTools: array[TMPSchTool] of TSuiteButton;
    SymGallery: TMPSymbolGallery;
    SymBox: TScrollBox;
    SymCatBox: TComboBox;
    PartTitle: TLabel;
    PartRef, PartValue: TEdit;
    PartFP: TComboBox;
    SchLog: TMemo;
    Gallery: TMPGallery;
    GalleryBox: TScrollBox;
    Pages: TPageControl;
    Nav: array[0..4] of TSuiteButton;
    Views: array[TMPViewMode] of TSuiteButton;
    Tools: array[TMPTool] of TSuiteButton;
    FooterPanel: TPanel;
    Status, Coords, Info, SelTitle, NetSummary, FabSummary: TLabel;
    State: TSuiteBadge;
    BoardName, BoardW, BoardH, TrackW, Clearance, CompRef, CompValue, CompX, CompY,
    SearchBox: TEdit;
    SidesBox, GridBox, CategoryBox, LayerBox, BarLayerBox: TComboBox;
    RouteLog: TMemo;
    BOMGrid: TStringGrid;
    OptSilk, OptMask, OptTop, MirrorBox: TCheckBox;
    CheckButton, ExportButton, OpenLaserButton, OpenRouterButton, View3DButton: TSuiteButton;
    FFileName, FExportDir: string;
    FUpdating: Boolean;
    FFocusReason: string;
    procedure SchToolClick(Sender: TObject);
    procedure SchUndoClick(Sender: TObject);
    procedure SchRedoClick(Sender: TObject);
    procedure SchRotateClick(Sender: TObject);
    procedure SchDeleteClick(Sender: TObject);
    procedure SchFitClick(Sender: TObject);
    procedure SchZoomInClick(Sender: TObject);
    procedure SchZoomOutClick(Sender: TObject);
    procedure SchChanged(Sender: TObject);
    procedure SchSelect(Sender: TObject);
    procedure SymCategoryChanged(Sender: TObject);
    procedure SymbolPick(Sender: TObject; S: TMPSymbol);
    procedure ApplyPartClick(Sender: TObject);
    procedure ConvertClick(Sender: TObject);
    procedure PadWireClick(Sender: TObject);
    procedure SyncSchTools;
    procedure LoadSchematicFromDoc;
    procedure StoreSchematic;
    function Button(ParentControl: TWinControl; const AText: string; X, Y, W: Integer;
      AIcon: TSuiteIconKind; Handler: TNotifyEvent): TSuiteButton;
    function LabelAt(ParentControl: TWinControl; const AText: string; X, Y, W, H: Integer): TLabel;
    function Field(ParentControl: TWinControl; const AText, Value: string; Y: Integer): TEdit;
    function Combo(ParentControl: TWinControl; const AText: string; Y: Integer): TComboBox;
    function Num(E: TEdit; const What: string; MinV, MaxV: Double): Double;
    procedure BuildUI;
    procedure FocusPage(N: Integer);
    procedure NavClick(Sender: TObject);
    procedure ViewClick(Sender: TObject);
    procedure ToolClick(Sender: TObject);
    procedure SetViewMode(M: TMPViewMode);
    procedure SyncTools;
    procedure RefreshAll;
    procedure RefreshBoardFields;
    procedure RefreshSelection(Sender: TObject);
    procedure RefreshInfo;
    procedure RefreshBOM;
    procedure AppActivated(Sender: TObject);
    procedure DocChanged(Sender: TObject);
    procedure FabOptionChanged(Sender: TObject);
    procedure EditorStatus(Sender: TObject; const S: string);
    procedure GalleryPick(Sender: TObject; FP: TMPFootprint);
    procedure CategoryChanged(Sender: TObject);
    procedure LayerChanged(Sender: TObject);
    procedure MirrorChanged(Sender: TObject);
    procedure ApplyBoardClick(Sender: TObject);
    procedure ApplyCompClick(Sender: TObject);
    procedure RotateClick(Sender: TObject);
    procedure FlipClick(Sender: TObject);
    procedure NewFootprintClick(Sender: TObject);
    procedure EditFootprintClick(Sender: TObject);
    procedure DeleteFootprintClick(Sender: TObject);
    procedure RunFootprintEditor(Template: TMPFootprint);
    procedure RefreshCategories;
    procedure CopyClick(Sender: TObject);
    procedure PasteClick(Sender: TObject);
    procedure DeleteClick(Sender: TObject);
    procedure UndoClick(Sender: TObject);
    procedure RedoClick(Sender: TObject);
    procedure FitClick(Sender: TObject);
    procedure ZoomInClick(Sender: TObject);
    procedure ZoomOutClick(Sender: TObject);
    procedure NewClick(Sender: TObject);
    procedure OpenClick(Sender: TObject);
    procedure SaveClick(Sender: TObject);
    procedure SaveAsClick(Sender: TObject);
    procedure ExampleClick(Sender: TObject);
    procedure RouteClick(Sender: TObject);
    procedure RipUpClick(Sender: TObject);
    procedure ClearWiresClick(Sender: TObject);
    procedure CheckClick(Sender: TObject);
    procedure ExportClick(Sender: TObject);
    procedure OpenLaserClick(Sender: TObject);
    procedure OpenRouterClick(Sender: TObject);
    { exporta se preciso e abre a pasta Gerber na ferramenta da suite }
    procedure OpenInTool(AID: TSuiteToolID; const AName: string);
    procedure LaunchFile(AID: TSuiteToolID; const AName, Artifact: string);
    procedure BuildMenu;
    procedure PhysicsClick(Sender: TObject);
    procedure ExportRouterClick(Sender: TObject);
    procedure AboutClick(Sender: TObject);
    procedure ExitClick(Sender: TObject);
    function EnsureSaved: Boolean;
    function EnsureExported: Boolean;
    procedure SaveBOMClick(Sender: TObject);
    procedure SaveArtworkClick(Sender: TObject);
    procedure PrintClick(Sender: TObject);
    procedure View3DClick(Sender: TObject);
    function ConfirmDiscard: Boolean;
    function BaseName: string;
    procedure ShowError(E: Exception);
    procedure ResizeUI(Sender: TObject);
    procedure FormKey(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure OpenFile(const FN: string);
    procedure SetNewTarget(const FN: string);
    { exporta para Folder; devolve a lista de arquivos }
    procedure ExportTo(const Folder: string; Files: TStrings);
    { pasta da ultima exportacao; vazia quando a placa mudou depois dela }
    property ExportDir: string read FExportDir;
    { o que a ferramenta recebe: o LaserPCB, o projeto .mpcb (editavel); as
      outras, a pasta Gerber/Excellon. Vazio = o usuario cancelou }
    function ArtifactFor(AID: TSuiteToolID): string;
    { acoes usadas pelos testes e pela linha de comando }
    procedure LoadExample;
    procedure AutoRoute;
    procedure RunDRC;
    procedure ShowStep(N: Integer);
    procedure ShowView(M: TMPViewMode);
    procedure ConvertSchematic;
    property Schematic: TMPSchematic read Sch;
    property SchematicEditor: TMPSchematicEditor read SchEditor;
    property Document: TMPDocument read Doc;
    property EditorControl: TMPEditor read Editor;
  end;

implementation

uses fileinfo, versiontypes, makepcb_outlinedxf, makepcb_gerber, makepcb_route, makepcb_drc, makepcb_bom, makepcb_board3d, makepcb_view3d, multisuite_numfmt,
  multisuite_registry, multisuite_launcher, multisuite_context;

function FmtNum(V: Double; D: Integer): string;
var
  FS: TFormatSettings;
begin
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := ',';
  FS.ThousandSeparator := #0;
  Result := FormatFloat('0.' + StringOfChar('#', Max(1, D)), V, FS);
end;

function SidesText(Double_: Boolean): string;
begin
  if Double_ then Result := 'dupla face' else Result := 'face simples';
end;

const
  STEP_NAMES: array[0..4] of string = ('1  Placa', '2  Esquema', '3  Componentes', '4  Trilhas', '5  Fabricar');
  STEP_ICONS: array[0..4] of TSuiteIconKind = (sikFrame, sikPlug, sikLayers, sikPen, sikExport);
  STEP_SCHEMATIC = 1;
  SCH_TOOL_ICONS: array[TMPSchTool] of TSuiteIconKind = (sikPointer, sikImport, sikPen, sikText);
  SCH_TOOL_NAMES: array[TMPSchTool] of string = ('Selecionar', 'Colocar', 'Fio', 'Rotulo de rede');
  VIEW_ICONS: array[TMPViewMode] of TSuiteIconKind = (sikPCB, sikEye, sikRect, sikImage);
  TOOL_ICONS: array[TMPTool] of TSuiteIconKind = (sikPointer, sikImport, sikPen, sikPlug, sikText, sikPolygon);
  GRID_MM: array[0..4] of Double = (1.27, 2.54, 0.635, 1.0, 0.5);

{ ---------------- auxiliares de layout ---------------- }

function TMakePCBForm.Button(ParentControl: TWinControl; const AText: string;
  X, Y, W: Integer; AIcon: TSuiteIconKind; Handler: TNotifyEvent): TSuiteButton;
begin
  Result := TSuiteButton.Create(Self);
  Result.Parent := ParentControl;
  Result.SetBounds(X, Y, W, 34);
  Result.Caption := AText;
  Result.SetLook(sbsSoft, clSuitePrimary, AIcon);
  Result.OnClick := Handler;
end;

function TMakePCBForm.LabelAt(ParentControl: TWinControl; const AText: string;
  X, Y, W, H: Integer): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := ParentControl;
  Result.AutoSize := False;
  Result.SetBounds(X, Y, W, H);
  Result.WordWrap := True;
  Result.Caption := AText;
  Result.Font.Color := clSuiteMuted;
end;

function TMakePCBForm.Field(ParentControl: TWinControl; const AText, Value: string; Y: Integer): TEdit;
begin
  LabelAt(ParentControl, AText, 16, Y, 290, 18);
  Result := TEdit.Create(Self);
  Result.Parent := ParentControl;
  Result.SetBounds(16, Y + 20, 290, 28);
  Result.Text := Value;
end;

function TMakePCBForm.Combo(ParentControl: TWinControl; const AText: string; Y: Integer): TComboBox;
begin
  LabelAt(ParentControl, AText, 16, Y, 290, 18);
  Result := TComboBox.Create(Self);
  Result.Parent := ParentControl;
  Result.SetBounds(16, Y + 20, 290, 30);
  Result.Style := csDropDownList;
end;

function TMakePCBForm.Num(E: TEdit; const What: string; MinV, MaxV: Double): Double;
begin
  if not TryParseFloat(E.Text, Result) or (Result < MinV) or (Result > MaxV) then
  begin
    E.SetFocus;
    raise Exception.CreateFmt('%s: informe um numero entre %s e %s.',
      [What, FmtNum(MinV, 2), FmtNum(MaxV, 2)]);
  end;
end;

{ ---------------- construcao ---------------- }

constructor TMakePCBForm.Create(AOwner: TComponent);
begin
  inherited CreateNew(AOwner, 1);
  Caption := 'MakePCB • MultiSuite';
  Width := 1320; Height := 880;
  Constraints.MinWidth := 1080; Constraints.MinHeight := 700;
  Position := poScreenCenter;
  Font.Name := SUITE_FONT; Font.Size := 10;
  Color := clSuiteSurface;
  KeyPreview := True;
  Lib := MakePCBLibrary;
  try
    Lib.SyncUserFile(MPUserLibraryFile);
  except
    { biblioteca pessoal corrompida nao impede abrir o programa }
  end;
  Doc := TMPDocument.Create;
  Sch := TMPSchematic.Create;
  FUpdating := True;
  BuildUI;
  Application.AddOnActivateHandler(@AppActivated);
  Editor.Doc := Doc;
  FUpdating := False;
  RefreshAll;
  OnResize := @ResizeUI;
  OnKeyDown := @FormKey;
  OnCloseQuery := @FormCloseQuery;
end;

{ ao voltar para o programa: componentes criados ou apagados no LaserPCB }
procedure TMakePCBForm.AppActivated(Sender: TObject);
begin
  if not Lib.UserFileChanged(MPUserLibraryFile) then Exit;
  try
    Lib.SyncUserFile(MPUserLibraryFile);
  except
    Exit;   { o outro programa pode estar gravando: tenta na proxima vez }
  end;
  RefreshCategories;
  CategoryChanged(nil);
  Gallery.Reload;
end;

destructor TMakePCBForm.Destroy;
begin
  Application.RemoveOnActivateHandler(@AppActivated);
  if Editor <> nil then Editor.Doc := nil;
  if SchEditor <> nil then SchEditor.SetSchematic(nil);
  Sch.Free;
  Doc.Free;
  inherited Destroy;
end;

{ barra: Arquivo, Exportar, Sobre e Sair }
procedure TMakePCBForm.BuildMenu;
var
  Main: TMainMenu;
  Root: TMenuItem;

  function Item(AParent: TMenuItem; const ACaption: string; Handler: TNotifyEvent;
    Key: TShortCut = 0): TMenuItem;
  begin
    Result := TMenuItem.Create(Main);
    Result.Caption := ACaption;
    Result.OnClick := Handler;
    Result.ShortCut := Key;
    if AParent = nil then Main.Items.Add(Result) else AParent.Add(Result);
  end;

begin
  Main := TMainMenu.Create(Self);
  Root := Item(nil, 'Arquivo', nil);
  Item(Root, 'Novo', @NewClick, ShortCut(VK_N, [ssCtrl]));
  Item(Root, 'Abrir...', @OpenClick, ShortCut(VK_O, [ssCtrl]));
  Item(Root, 'Salvar', @SaveClick, ShortCut(VK_S, [ssCtrl]));
  Item(Root, 'Salvar como...', @SaveAsClick, ShortCut(VK_S, [ssCtrl, ssShift]));
  Root := Item(nil, 'Exportar', nil);
  Item(Root, 'MultiPhysics', @PhysicsClick);
  Item(Root, 'MakeRouter', @ExportRouterClick);
  { desligado ate o MNote2 da suite saber receber a placa }
  Item(Root, 'MNote2', nil).Enabled := False;
  Item(nil, 'Sobre', @AboutClick);
  Item(nil, 'Sair', @ExitClick);
  Menu := Main;
end;

{ analise das ligacoes e programa rodando na placa }
procedure TMakePCBForm.PhysicsClick(Sender: TObject);
begin
  OpenInTool(stiMultiPhysics, 'MultiPhysics');
end;

{ contorno e furos em DXF, abertos no MakeRouter }
procedure TMakePCBForm.ExportRouterClick(Sender: TObject);
var
  D: TSaveDialog;
  S: TStringList;
begin
  D := TSaveDialog.Create(Self);
  S := TStringList.Create;
  try
    D.Filter := 'Contorno e furos (*.dxf)|*.dxf';
    D.DefaultExt := 'dxf';
    D.FileName := BaseName + '-contorno.dxf';
    D.Options := D.Options + [ofOverwritePrompt];
    if not D.Execute then Exit;
    try
      S.Text := MPDocumentDXF(Doc);
      S.SaveToFile(D.FileName);
      LaunchFile(stiMakeRouter, 'MakeRouter', ExpandFileName(D.FileName));
    except
      on E: Exception do ShowError(E);
    end;
  finally
    S.Free;
    D.Free;
  end;
end;

procedure TMakePCBForm.AboutClick(Sender: TObject);
var
  V: TVersionQuad;
  Version: string;
begin
  Version := '';
  try
    if GetProgramVersion(V) then Version := VersionQuadToStr(V);
  except
  end;
  MessageDlg('Sobre o MakePCB', 'MakePCB - Maurinsoft / MultiSuite' + LineEnding +
    'Projeto de placas de circuito impresso.' + LineEnding + LineEnding +
    'Versao: ' + Version + LineEnding + 'Compilacao: ' + {$I %DATE%} + ' ' + {$I %TIME%} + LineEnding +
    'Executavel: ' + ParamStr(0), mtInformation, [mbOK], 0);
end;

procedure TMakePCBForm.ExitClick(Sender: TObject);
begin
  Close;
end;

procedure TMakePCBForm.BuildUI;
var
  Header: TSuiteHeader;
  Sidebar, Work, Bar, Footer: TPanel;
  ST: TMPSchTool;
  Page: TTabSheet;
  Scroll: TScrollBox;
  I, X: Integer;
  M: TMPViewMode;
  T: TMPTool;
  B: TSuiteButton;
begin
  Header := TSuiteHeader.Create(Self);
  Header.Parent := Self; Header.Align := alTop; Header.Height := 72;
  Header.Setup('MakePCB', 'Projeto de placas do zero  /  MultiSuite', sikMakePCB);
  BuildMenu;

  { rodape }
  Footer := TPanel.Create(Self);
  Footer.Parent := Self; Footer.Align := alBottom; Footer.Height := 66;
  Footer.BevelOuter := bvNone; Footer.Color := clSuiteCard;
  FooterPanel := Footer;
  Status := LabelAt(Footer, 'Comece pela placa ou abra o exemplo do 555.', 18, 10, 420, 24);
  Status.Font.Color := clSuiteText;
  Coords := LabelAt(Footer, '', 18, 36, 420, 20);
  View3DButton := Button(Footer, 'Vista 3D', 0, 15, 130, sikPCB, @View3DClick);
  CheckButton := Button(Footer, 'Verificar (DRC)', 0, 15, 160, sikTests, @CheckClick);
  ExportButton := Button(Footer, 'Exportar Gerber', 0, 15, 180, sikExport, @ExportClick);
  ExportButton.SetLook(sbsSolid, clSuitePrimary, sikExport);
  OpenLaserButton := Button(Footer, 'Abrir no LaserPCB', 0, 15, 200, sikLaserPCB, @OpenLaserClick);
  OpenLaserButton.Hint := 'Envia o projeto da placa (.mpcb), que continua editavel no LaserPCB'; OpenLaserButton.ShowHint := True;
  OpenRouterButton := Button(Footer, 'Abrir no RouterPCB', 0, 15, 210, sikRouterPCB, @OpenRouterClick);
  OpenRouterButton.Enabled := False;

  { etapas e vistas }
  Sidebar := TPanel.Create(Self);
  Sidebar.Parent := Self; Sidebar.Align := alLeft; Sidebar.Width := 214;
  Sidebar.BevelOuter := bvNone; Sidebar.Color := clSuiteCard;
  for I := 0 to 4 do
  begin
    Nav[I] := Button(Sidebar, STEP_NAMES[I], 12, 16 + I * 44, 190, STEP_ICONS[I], @NavClick);
    Nav[I].Tag := I;
  end;
  Button(Sidebar, 'Novo', 12, 252, 92, sikNew, @NewClick);
  Button(Sidebar, 'Abrir', 110, 252, 92, sikFolder, @OpenClick);
  Button(Sidebar, 'Salvar', 12, 292, 92, sikSave, @SaveClick);
  Button(Sidebar, '555', 110, 292, 92, sikWand, @ExampleClick).Hint := 'Pisca-pisca com 555 (astavel)';
  LabelAt(Sidebar, 'VISTAS', 16, 344, 180, 20).Font.Style := [fsBold];
  I := 0;
  for M := Low(TMPViewMode) to High(TMPViewMode) do
  begin
    Views[M] := Button(Sidebar, ViewModeName(M), 12, 368 + I * 40, 190, VIEW_ICONS[M], @ViewClick);
    Views[M].Tag := Ord(M);
    Inc(I);
  end;
  Info := LabelAt(Sidebar, '', 16, 0, 184, 96);
  Info.Align := alBottom; Info.BorderSpacing.Around := 12;
  Info.WordWrap := False;   { linhas explicitas; o word wrap do GTK2 trava com #10 }

  { painel da etapa }
  Pages := TPageControl.Create(Self);
  Pages.Parent := Self; Pages.Align := alRight; Pages.Width := 336; Pages.ShowTabs := False;
  for I := 0 to 4 do
  begin
    Page := TTabSheet.Create(Self);
    Page.PageControl := Pages;
    Page.Caption := STEP_NAMES[I];
    Scroll := TScrollBox.Create(Self);
    Scroll.Parent := Page; Scroll.Align := alClient;
    Scroll.BorderStyle := bsNone; Scroll.Color := clSuiteCard;
    Scroll.HorzScrollBar.Visible := False;
    LabelAt(Scroll, STEP_NAMES[I], 16, 16, 260, 30).Font.Style := [fsBold];
    case I of
      0:
        begin
          BoardName := Field(Scroll, 'Nome da placa', '', 56);
          BoardW := Field(Scroll, 'Largura (mm)', '', 112);
          BoardH := Field(Scroll, 'Altura (mm)', '', 168);
          SidesBox := Combo(Scroll, 'Faces de cobre', 224);
          SidesBox.Items.Add('Face simples (cobre embaixo)');
          SidesBox.Items.Add('Dupla face');
          TrackW := Field(Scroll, 'Largura padrao da trilha (mm)', '', 282);
          Clearance := Field(Scroll, 'Folga minima entre cobres (mm)', '', 338);
          GridBox := Combo(Scroll, 'Grade', 394);
          GridBox.Items.Add('0,05 pol (1,27 mm)');
          GridBox.Items.Add('0,1 pol (2,54 mm)');
          GridBox.Items.Add('0,025 pol (0,635 mm)');
          GridBox.Items.Add('1 mm');
          GridBox.Items.Add('0,5 mm');
          Button(Scroll, 'Aplicar', 16, 456, 290, sikTarget, @ApplyBoardClick).SetLook(sbsSolid, clSuitePrimary, sikTarget);
          LabelAt(Scroll, 'Para LaserPCB ou RouterPCB, prefira trilhas de 0,6 a 1,0 mm e folga de 0,4 mm ou mais: a isolacao (laser ou fresa V) precisa de espaco entre os cobres.',
            16, 504, 290, 72);
          LabelAt(Scroll, 'Na face simples o cobre fica embaixo (lado da solda) e os componentes em cima, como no PCB Wizard.',
            16, 580, 290, 56);
        end;
      1:
        begin
          SymCatBox := Combo(Scroll, 'Simbolos', 52);
          SymCatBox.Items.Add('Todos');
          for X := 0 to MPSymbols.Categories.Count - 1 do SymCatBox.Items.Add(MPSymbols.Categories[X]);
          SymCatBox.ItemIndex := 0;
          SymCatBox.OnChange := @SymCategoryChanged;
          SymBox := TScrollBox.Create(Self);
          SymBox.Parent := Scroll; SymBox.SetBounds(12, 110, 298, 300);
          SymBox.BorderStyle := bsNone; SymBox.Color := clSuiteCard;
          SymBox.HorzScrollBar.Visible := False;
          SymBox.VertScrollBar.Increment := 40;
          SymGallery := TMPSymbolGallery.Create(Self);
          SymGallery.Parent := SymBox; SymGallery.Left := 0; SymGallery.Top := 0;
          SymGallery.Width := 280;
          SymGallery.OnPick := @SymbolPick;
          PartTitle := LabelAt(Scroll, 'PARTE SELECIONADA', 16, 420, 290, 18);
          PartTitle.Font.Style := [fsBold];
          PartRef := Field(Scroll, 'Referencia', '', 442);
          PartValue := Field(Scroll, 'Valor', '', 498);
          PartFP := Combo(Scroll, 'Footprint na placa', 554);
          PartFP.Style := csDropDown;
          Button(Scroll, 'Aplicar', 16, 610, 290, sikTarget, @ApplyPartClick);
          B := Button(Scroll, 'Converter para a placa', 16, 660, 290, sikPCB, @ConvertClick);
          B.SetLook(sbsSolid, clSuitePrimary, sikPCB);
          SchLog := TMemo.Create(Self);
          SchLog.Parent := Scroll; SchLog.SetBounds(16, 702, 290, 110);
          SchLog.ReadOnly := True; SchLog.ScrollBars := ssAutoVertical;
          LabelAt(Scroll, 'SEM ESQUEMA', 16, 826, 290, 18).Font.Style := [fsBold];
          LabelAt(Scroll, 'Tambem da para ligar pad a pad direto na placa (as ligacoes ficam tracejadas ate virarem trilhas).',
            16, 848, 290, 54);
          Button(Scroll, 'Ligacao pad a pad', 16, 906, 290, sikPlug, @PadWireClick);
          Button(Scroll, 'Apagar todas as ligacoes', 16, 948, 290, sikTrash, @ClearWiresClick);
          NetSummary := LabelAt(Scroll, '', 16, 994, 290, 70);
          NetSummary.WordWrap := False;
        end;
      2:
        begin
          CategoryBox := Combo(Scroll, 'Galeria de componentes', 52);
          CategoryBox.Items.Add('Todos');
          for X := 0 to Lib.Categories.Count - 1 do CategoryBox.Items.Add(Lib.Categories[X]);
          CategoryBox.ItemIndex := 0;
          CategoryBox.OnChange := @CategoryChanged;
          SearchBox := TEdit.Create(Self);
          SearchBox.Parent := Scroll; SearchBox.SetBounds(16, 112, 290, 28);
          SearchBox.TextHint := 'Buscar (ex.: DIL, LED, 555, borne)';
          SearchBox.OnChange := @CategoryChanged;
          GalleryBox := TScrollBox.Create(Self);
          GalleryBox.Parent := Scroll; GalleryBox.SetBounds(12, 148, 298, 400);
          GalleryBox.BorderStyle := bsNone; GalleryBox.Color := clSuiteCard;
          GalleryBox.HorzScrollBar.Visible := False;
          GalleryBox.VertScrollBar.Increment := 40;
          Gallery := TMPGallery.Create(Self);
          Gallery.Parent := GalleryBox; Gallery.Left := 0; Gallery.Top := 0;
          Gallery.Width := 280;
          Gallery.Lib := Lib;
          Gallery.OnPick := @GalleryPick;
          Gallery.ShowHint := True;
          B := Button(Scroll, 'Novo', 16, 554, 92, sikNew, @NewFootprintClick);
          B.Hint := 'Criar um componente (editor de componentes)'; B.ShowHint := True;
          B := Button(Scroll, 'Editar', 115, 554, 92, sikPen, @EditFootprintClick);
          B.Hint := 'Editar o componente escolhido na galeria (os da biblioteca viram uma copia sua)'; B.ShowHint := True;
          B := Button(Scroll, 'Apagar', 214, 554, 92, sikTrash, @DeleteFootprintClick);
          B.Hint := 'Apagar um componente de "Meus componentes"'; B.ShowHint := True;
          SelTitle := LabelAt(Scroll, 'COMPONENTE SELECIONADO', 16, 604, 290, 18);
          SelTitle.Font.Style := [fsBold];
          CompRef := Field(Scroll, 'Referencia', '', 626);
          CompValue := Field(Scroll, 'Valor', '', 682);
          CompX := Field(Scroll, 'X (mm)', '', 738);
          CompY := Field(Scroll, 'Y (mm)', '', 794);
          Button(Scroll, 'Aplicar', 16, 854, 290, sikTarget, @ApplyCompClick);
          Button(Scroll, 'Girar', 16, 896, 92, sikMove, @RotateClick).Hint := 'Girar 90 graus (R)';
          B := Button(Scroll, 'Virar', 115, 896, 92, sikMirrorH, @FlipClick);
          B.Hint := 'Montar embaixo/em cima (F) - SMD em face simples vai embaixo'; B.ShowHint := True;
          Button(Scroll, 'Excluir', 214, 896, 92, sikTrash, @DeleteClick);
        end;
      3:
        begin
          LayerBox := Combo(Scroll, 'Face ativa', 52);
          LayerBox.Items.Add('Bottom (lado da solda)');
          LayerBox.Items.Add('Top (lado dos componentes)');
          LayerBox.Items.Add('Serigrafia (texto)');
          LayerBox.ItemIndex := 0;
          LayerBox.OnChange := @LayerChanged;
          Button(Scroll, 'Trilha', 16, 112, 140, sikPen, @ToolClick).Tag := Ord(etTrack);
          Button(Scroll, 'Area de cobre', 166, 112, 140, sikPolygon, @ToolClick).Tag := Ord(etArea);
          Button(Scroll, 'Texto', 16, 152, 140, sikText, @ToolClick).Tag := Ord(etText);
          Button(Scroll, 'Selecionar', 166, 152, 140, sikPointer, @ToolClick).Tag := Ord(etSelect);
          LabelAt(Scroll, 'ROTEAMENTO AUTOMATICO', 16, 204, 290, 18).Font.Style := [fsBold];
          B := Button(Scroll, 'Rotear automaticamente', 16, 228, 290, sikWand, @RouteClick);
          B.SetLook(sbsSolid, clSuitePrimary, sikWand);
          Button(Scroll, 'Apagar trilhas (rip-up)', 16, 270, 290, sikTrash, @RipUpClick);
          Button(Scroll, 'Verificar (DRC)', 16, 312, 290, sikTests, @CheckClick);
          State := TSuiteBadge.Create(Self);
          State.Parent := Scroll; State.SetBounds(16, 360, 290, 32);
          State.Caption := 'Nao verificado'; State.DotColor := clSuiteWarning;
          RouteLog := TMemo.Create(Self);
          RouteLog.Parent := Scroll; RouteLog.SetBounds(16, 400, 290, 220);
          RouteLog.ReadOnly := True; RouteLog.ScrollBars := ssAutoVertical;
          LabelAt(Scroll, 'O roteador usa a grade, curvas de 45 graus e, em dupla face, vias. Mantem as trilhas ja desenhadas.',
            16, 628, 290, 56);
        end;
      4:
        begin
          LabelAt(Scroll, 'LISTA DE MATERIAIS', 16, 52, 290, 18).Font.Style := [fsBold];
          BOMGrid := TStringGrid.Create(Self);
          BOMGrid.Parent := Scroll; BOMGrid.SetBounds(12, 74, 298, 220);
          BOMGrid.ColCount := 3; BOMGrid.FixedCols := 0; BOMGrid.RowCount := 1;
          BOMGrid.Cells[0, 0] := 'Qtd'; BOMGrid.Cells[1, 0] := 'Valor'; BOMGrid.Cells[2, 0] := 'Referencias';
          BOMGrid.ColWidths[0] := 40; BOMGrid.ColWidths[1] := 92; BOMGrid.ColWidths[2] := 150;
          BOMGrid.Options := BOMGrid.Options - [goEditing, goRangeSelect] + [goRowSelect];
          BOMGrid.ScrollBars := ssAutoVertical;
          Button(Scroll, 'Salvar lista (CSV)', 16, 302, 290, sikSave, @SaveBOMClick);
          LabelAt(Scroll, 'ARQUIVOS PARA ROUTERPCB / FABRICA', 16, 352, 290, 18).Font.Style := [fsBold];
          OptSilk := TCheckBox.Create(Self); OptSilk.Parent := Scroll;
          OptSilk.SetBounds(16, 376, 290, 24); OptSilk.Caption := 'Serigrafia (F_Silkscreen)'; OptSilk.Checked := True;
          OptMask := TCheckBox.Create(Self); OptMask.Parent := Scroll;
          OptMask.SetBounds(16, 402, 290, 24); OptMask.Caption := 'Mascara de solda (F/B_Mask)'; OptMask.Checked := True;
          OptTop := TCheckBox.Create(Self); OptTop.Parent := Scroll;
          OptTop.SetBounds(16, 428, 290, 24); OptTop.Caption := 'Cobre superior mesmo em face simples';
          OptSilk.OnChange := @FabOptionChanged; OptMask.OnChange := @FabOptionChanged;
          OptTop.OnChange := @FabOptionChanged;
          LabelAt(Scroll, 'Gerber RS-274X (X2) + Excellon (PTH/NPTH), nomes no padrao KiCad: LaserPCB e RouterPCB reconhecem cada camada sozinhos.',
            16, 458, 290, 56);
          B := Button(Scroll, 'Exportar Gerber + Excellon', 16, 518, 290, sikExport, @ExportClick);
          B.SetLook(sbsSolid, clSuitePrimary, sikExport);
          Button(Scroll, 'Abrir no LaserPCB (laser)', 16, 560, 290, sikLaserPCB, @OpenLaserClick);
          Button(Scroll, 'Abrir no RouterPCB (fresa)', 16, 602, 290, sikRouterPCB, @OpenRouterClick);
          Button(Scroll, 'Imprimir arte final (1:1)...', 16, 644, 290, sikImage, @PrintClick);
          Button(Scroll, 'Salvar arte final (PNG 600 dpi)', 16, 686, 290, sikSave, @SaveArtworkClick);
          FabSummary := LabelAt(Scroll, '', 16, 732, 290, 140);
          FabSummary.WordWrap := False;
        end;
    end;
  end;

  { area de desenho }
  Work := TPanel.Create(Self);
  Work.Parent := Self; Work.Align := alClient; Work.BevelOuter := bvNone; Work.Color := clSuiteSurface;
  Bar := TPanel.Create(Self);
  Bar.Parent := Work; Bar.Align := alTop; Bar.Height := 52; Bar.BevelOuter := bvNone; Bar.Color := clSuiteSurface;
  X := 10;
  for T := Low(TMPTool) to High(TMPTool) do
  begin
    if T = etPlace then Continue;
    Tools[T] := Button(Bar, '', X, 9, 36, TOOL_ICONS[T], @ToolClick);
    Tools[T].Tag := Ord(T);
    Tools[T].Hint := ToolName(T);
    Tools[T].ShowHint := True;
    Inc(X, 40);
  end;
  Inc(X, 8);
  BarLayerBox := TComboBox.Create(Self);
  BarLayerBox.Parent := Bar; BarLayerBox.SetBounds(X, 12, 104, 30);
  BarLayerBox.Style := csDropDownList;
  BarLayerBox.Items.Add('Bottom'); BarLayerBox.Items.Add('Top'); BarLayerBox.Items.Add('Serigrafia');
  BarLayerBox.ItemIndex := 0; BarLayerBox.OnChange := @LayerChanged;
  BarLayerBox.Hint := 'Face ativa (trilhas, areas e textos)'; BarLayerBox.ShowHint := True;
  Inc(X, 112);
  B := Button(Bar, '', X, 9, 36, sikUndo, @UndoClick); B.Hint := 'Desfazer (Ctrl+Z)'; B.ShowHint := True; Inc(X, 40);
  B := Button(Bar, '', X, 9, 36, sikRedo, @RedoClick); B.Hint := 'Refazer (Ctrl+Y)'; B.ShowHint := True; Inc(X, 48);
  B := Button(Bar, '', X, 9, 36, sikCopy, @CopyClick); B.Hint := 'Copiar (Ctrl+C)'; B.ShowHint := True; Inc(X, 40);
  B := Button(Bar, '', X, 9, 36, sikImport, @PasteClick); B.Hint := 'Colar (Ctrl+V)'; B.ShowHint := True; Inc(X, 40);
  B := Button(Bar, '', X, 9, 36, sikMove, @RotateClick); B.Hint := 'Girar 90 graus (R)'; B.ShowHint := True; Inc(X, 40);
  B := Button(Bar, '', X, 9, 36, sikTrash, @DeleteClick); B.Hint := 'Excluir (Del)'; B.ShowHint := True; Inc(X, 48);
  B := Button(Bar, '', X, 9, 36, sikFit, @FitClick); B.Hint := 'Ver a placa inteira'; B.ShowHint := True; Inc(X, 40);
  B := Button(Bar, '', X, 9, 36, sikZoomIn, @ZoomInClick); B.Hint := 'Ampliar'; B.ShowHint := True; Inc(X, 40);
  B := Button(Bar, '', X, 9, 36, sikZoomOut, @ZoomOutClick); B.Hint := 'Reduzir'; B.ShowHint := True; Inc(X, 48);
  B := Button(Bar, '3D', X, 9, 60, sikPCB, @View3DClick); B.Hint := 'Vista 3D da placa (girar e aproximar)'; B.ShowHint := True;
  MirrorBox := TCheckBox.Create(Self);
  MirrorBox.Parent := Sidebar; MirrorBox.SetBounds(16, 532, 186, 24);
  MirrorBox.Caption := 'Espelhar a arte final';
  MirrorBox.Hint := 'Arte final espelhada (transferencia termica da face de cima)';
  MirrorBox.ShowHint := True;
  MirrorBox.OnChange := @MirrorChanged;
  BoardBar := Bar;
  { esquema: barra propria e editor no lugar da placa }
  SchPanel := TPanel.Create(Self);
  SchPanel.Parent := Work; SchPanel.Align := alClient; SchPanel.BevelOuter := bvNone;
  SchPanel.Color := clSuiteSurface; SchPanel.Visible := False;
  Bar := TPanel.Create(Self);
  Bar.Parent := SchPanel; Bar.Align := alTop; Bar.Height := 52; Bar.BevelOuter := bvNone; Bar.Color := clSuiteSurface;
  X := 10;
  for ST := Low(TMPSchTool) to High(TMPSchTool) do
  begin
    if ST = stPlace then Continue;
    SchTools[ST] := Button(Bar, '', X, 9, 36, SCH_TOOL_ICONS[ST], @SchToolClick);
    SchTools[ST].Tag := Ord(ST);
    SchTools[ST].Hint := SCH_TOOL_NAMES[ST];
    SchTools[ST].ShowHint := True;
    Inc(X, 40);
  end;
  Inc(X, 8);
  B := Button(Bar, '', X, 9, 36, sikUndo, @SchUndoClick); B.Hint := 'Desfazer (Ctrl+Z)'; B.ShowHint := True; Inc(X, 40);
  B := Button(Bar, '', X, 9, 36, sikRedo, @SchRedoClick); B.Hint := 'Refazer (Ctrl+Y)'; B.ShowHint := True; Inc(X, 48);
  B := Button(Bar, '', X, 9, 36, sikMove, @SchRotateClick); B.Hint := 'Girar 90 graus (R)'; B.ShowHint := True; Inc(X, 40);
  B := Button(Bar, '', X, 9, 36, sikTrash, @SchDeleteClick); B.Hint := 'Excluir (Del)'; B.ShowHint := True; Inc(X, 48);
  B := Button(Bar, '', X, 9, 36, sikFit, @SchFitClick); B.Hint := 'Ver o esquema inteiro'; B.ShowHint := True; Inc(X, 40);
  B := Button(Bar, '', X, 9, 36, sikZoomIn, @SchZoomInClick); B.Hint := 'Ampliar'; B.ShowHint := True; Inc(X, 40);
  B := Button(Bar, '', X, 9, 36, sikZoomOut, @SchZoomOutClick); B.Hint := 'Reduzir'; B.ShowHint := True; Inc(X, 48);
  B := Button(Bar, 'Converter', X, 9, 130, sikPCB, @ConvertClick);
  B.SetLook(sbsSolid, clSuitePrimary, sikPCB); B.Hint := 'Converter o esquema para a placa'; B.ShowHint := True;
  SchEditor := TMPSchematicEditor.Create(Self);
  SchEditor.Parent := SchPanel; SchEditor.Align := alClient;
  SchEditor.OnChange := @SchChanged;
  SchEditor.OnSelect := @SchSelect;
  SchEditor.OnStatus := @EditorStatus;
  SchEditor.SetSchematic(Sch);
  Editor := TMPEditor.Create(Self);
  Editor.Parent := Work; Editor.Align := alClient;
  Editor.Lib := Lib;
  Editor.OnChange := @DocChanged;
  Editor.OnSelect := @RefreshSelection;
  Editor.OnStatus := @EditorStatus;
  Pages.ActivePageIndex := 0;
  FocusPage(0);
  SetViewMode(vmNormal);
  SyncTools;
  ResizeUI(nil);
end;

procedure TMakePCBForm.ResizeUI(Sender: TObject);
begin
  if FooterPanel = nil then Exit;
  OpenLaserButton.Left := FooterPanel.ClientWidth - OpenLaserButton.Width - 18;
  OpenRouterButton.Left := OpenLaserButton.Left - OpenRouterButton.Width - 10;
  ExportButton.Left := OpenRouterButton.Left - ExportButton.Width - 10;
  CheckButton.Left := ExportButton.Left - CheckButton.Width - 10;
  View3DButton.Left := CheckButton.Left - View3DButton.Width - 10;
  Status.Width := Max(120, View3DButton.Left - 30);
  Coords.Width := Status.Width;
  if (Gallery <> nil) and (GalleryBox <> nil) then
    Gallery.Width := GalleryBox.ClientWidth;
end;

{ ---------------- etapas, vistas e ferramentas ---------------- }

procedure TMakePCBForm.FocusPage(N: Integer);
var
  I: Integer;
  Sender_: string;
begin
  Sender_ := FFocusReason;
  FFocusReason := '';
  Pages.ActivePageIndex := N;
  for I := 0 to 4 do
    if I = N then Nav[I].SetLook(sbsSolid, clSuitePrimary, STEP_ICONS[I])
    else Nav[I].SetLook(sbsSoft, clSuitePrimary, STEP_ICONS[I]);
  { o esquema ocupa o lugar da placa }
  SchPanel.Visible := N = STEP_SCHEMATIC;
  Editor.Visible := N <> STEP_SCHEMATIC;
  BoardBar.Visible := N <> STEP_SCHEMATIC;
  case N of
    STEP_SCHEMATIC: SyncSchTools;
    2: if Editor.ViewMode = vmArtwork then SetViewMode(vmNormal);
    4: RefreshBOM;
  end;
  if (N <> STEP_SCHEMATIC) and (Editor.Tool = etWire) and (Sender_ <> 'wire') then Editor.Tool := etSelect;
  SyncTools;
end;

procedure TMakePCBForm.NavClick(Sender: TObject);
begin
  FocusPage(TComponent(Sender).Tag);
end;

procedure TMakePCBForm.SetViewMode(M: TMPViewMode);
var
  V: TMPViewMode;
begin
  Editor.ViewMode := M;
  for V := Low(TMPViewMode) to High(TMPViewMode) do
    if V = M then Views[V].SetLook(sbsSolid, clSuiteNavy, VIEW_ICONS[V])
    else Views[V].SetLook(sbsOutline, clSuiteNavy, VIEW_ICONS[V]);
  MirrorBox.Enabled := M = vmArtwork;
  if M = vmArtwork then
  begin
    if Doc.DoubleSided and (Editor.ActiveLayer = mlTopCopper) then Editor.Renderer.ArtworkLayer := mlTopCopper
    else Editor.Renderer.ArtworkLayer := mlBottomCopper;
    Status.Caption := 'Arte final: ' + LayerName(Editor.Renderer.ArtworkLayer) + ', vista de cima.';
  end;
end;

procedure TMakePCBForm.ViewClick(Sender: TObject);
begin
  if Pages.ActivePageIndex = STEP_SCHEMATIC then FocusPage(2);
  SetViewMode(TMPViewMode(TComponent(Sender).Tag));
end;

procedure TMakePCBForm.ToolClick(Sender: TObject);
var
  T: TMPTool;
begin
  T := TMPTool(TComponent(Sender).Tag);
  if Editor.ViewMode <> vmNormal then SetViewMode(vmNormal);
  Editor.Tool := T;
  if T <> etPlace then Gallery.ClearSelection;
  SyncTools;
  Editor.SetFocus;
end;

procedure TMakePCBForm.SyncTools;
var
  T: TMPTool;
begin
  for T := Low(TMPTool) to High(TMPTool) do
    if Tools[T] <> nil then
      if T = Editor.Tool then Tools[T].SetLook(sbsSolid, clSuitePrimary, TOOL_ICONS[T])
      else Tools[T].SetLook(sbsSoft, clSuitePrimary, TOOL_ICONS[T]);
end;

procedure TMakePCBForm.LayerChanged(Sender: TObject);
var
  I: Integer;
begin
  if FUpdating then Exit;
  I := TComboBox(Sender).ItemIndex;
  FUpdating := True;
  try
    LayerBox.ItemIndex := I;
    BarLayerBox.ItemIndex := I;
  finally
    FUpdating := False;
  end;
  case I of
    1: Editor.ActiveLayer := mlTopCopper;
    2: Editor.ActiveLayer := mlTopSilk;
  else Editor.ActiveLayer := mlBottomCopper;
  end;
  if (Editor.ActiveLayer = mlTopCopper) and not Doc.DoubleSided then
    Status.Caption := 'Placa de face simples: trilhas em Top so valem em dupla face (etapa 1).';
  if Editor.ViewMode = vmArtwork then SetViewMode(vmArtwork);
  Editor.Invalidate;
end;

procedure TMakePCBForm.MirrorChanged(Sender: TObject);
begin
  Editor.Renderer.ArtworkMirror := MirrorBox.Checked;
  Editor.Invalidate;
end;

{ ---------------- atualizacao ---------------- }

procedure TMakePCBForm.RefreshAll;
begin
  RefreshBoardFields;
  RefreshSelection(nil);
  RefreshInfo;
  Editor.Invalidate;
end;

procedure TMakePCBForm.RefreshBoardFields;
var
  I: Integer;
begin
  FUpdating := True;
  try
    BoardName.Text := Doc.Name;
    BoardW.Text := FmtNum(Doc.BoardW, 2);
    BoardH.Text := FmtNum(Doc.BoardH, 2);
    SidesBox.ItemIndex := Ord(Doc.DoubleSided);
    TrackW.Text := FmtNum(Doc.TrackWidth, 2);
    Clearance.Text := FmtNum(Doc.Clearance, 2);
    GridBox.ItemIndex := 0;
    for I := 0 to High(GRID_MM) do
      if Abs(GRID_MM[I] - Doc.Grid) < 1e-6 then GridBox.ItemIndex := I;
  finally
    FUpdating := False;
  end;
end;

procedure TMakePCBForm.RefreshSelection(Sender: TObject);
var
  C: TMPComponent;
  On_: Boolean;
begin
  On_ := (Editor.SelKind = selComponent) and (Editor.SelIndex >= 0) and (Editor.SelIndex < Doc.ComponentCount);
  CompRef.Enabled := On_; CompValue.Enabled := On_; CompX.Enabled := On_; CompY.Enabled := On_;
  FUpdating := True;
  try
    if On_ then
    begin
      C := Doc.Component(Editor.SelIndex);
      SelTitle.Caption := 'SELECIONADO: ' + UpperCase(C.Footprint.Name);
      CompRef.Text := C.Ref;
      CompValue.Text := C.Value;
      CompX.Text := FmtNum(C.X, 3);
      CompY.Text := FmtNum(C.Y, 3);
    end
    else if Editor.Selection.Count > 1 then
    begin
      SelTitle.Caption := Format('%d ITENS SELECIONADOS', [Editor.Selection.Count]);
      CompRef.Text := ''; CompValue.Text := ''; CompX.Text := ''; CompY.Text := '';
      Status.Caption := Format('%d itens selecionados (%d componentes). Arraste, R gira, Del apaga, Ctrl+C copia, Ctrl+D duplica.',
        [Editor.Selection.Count, Editor.Selection.CountOf(ikComponent)]);
    end
    else
    begin
      SelTitle.Caption := 'COMPONENTE SELECIONADO';
      CompRef.Text := ''; CompValue.Text := ''; CompX.Text := ''; CompY.Text := '';
    end;
  finally
    FUpdating := False;
  end;
  case Editor.SelKind of
    selTrack: Status.Caption := Format('Trilha %s, %s mm de largura, %s mm de comprimento.',
      [LayerName(Doc.Track(Editor.SelIndex).Layer), FmtNum(Doc.Track(Editor.SelIndex).Width, 2),
       FmtNum(Doc.Track(Editor.SelIndex).Length, 1)]);
    selArea: Status.Caption := 'Area de cobre ' + LayerName(Doc.Area(Editor.SelIndex).Layer) + '.';
    selText: Status.Caption := 'Texto "' + Doc.Text(Editor.SelIndex).Text + '" em ' + LayerName(Doc.Text(Editor.SelIndex).Layer) + '.';
  end;
end;

procedure TMakePCBForm.RefreshInfo;
var
  Pend: TMPConnections;
begin
  Pend := MPPendingConnections(Doc);
  Info.Caption := Format('%s'#10'%s x %s mm, %s'#10'%d componentes, %d trilhas'#10'%d ligacoes pendentes',
    [Doc.Name, FmtNum(Doc.BoardW, 1), FmtNum(Doc.BoardH, 1),
     SidesText(Doc.DoubleSided),
     Doc.ComponentCount, Doc.TrackCount, Length(Pend)]);
  Doc.ComputeNets;
  NetSummary.Caption := Format('%d ligacoes desenhadas'#10'%d circuitos (redes)'#10'%d ligacoes ainda sem trilha',
    [Doc.WireCount, Doc.NetCount, Length(Pend)]);
  if FFileName <> '' then Caption := 'MakePCB • ' + ExtractFileName(FFileName)
  else Caption := 'MakePCB • MultiSuite';
  if Editor.Modified then Caption := Caption + ' *';
end;

procedure TMakePCBForm.RefreshBOM;
var
  B: TMPBOM;
  I, N: Integer;
begin
  B := MPBuildBOM(Doc);
  BOMGrid.RowCount := Length(B) + 1;
  N := 0;
  for I := 0 to High(B) do
  begin
    BOMGrid.Cells[0, I + 1] := IntToStr(B[I].Quantity);
    BOMGrid.Cells[1, I + 1] := B[I].Value;
    BOMGrid.Cells[2, I + 1] := B[I].Refs;
    Inc(N, B[I].Quantity);
  end;
  FabSummary.Caption := Format('%d itens, %d componentes.', [Length(B), N]);
  if FExportDir <> '' then
    FabSummary.Caption := FabSummary.Caption + #10'Ultima exportacao:'#10 + FExportDir;
end;

procedure TMakePCBForm.FabOptionChanged(Sender: TObject);
begin
  FExportDir := '';
  RefreshBOM;
end;

procedure TMakePCBForm.DocChanged(Sender: TObject);
begin
  { os Gerber exportados sao da versao anterior: OpenInTool exporta de novo }
  FExportDir := '';
  Editor.SetIssues(nil);
  State.Caption := 'Nao verificado'; State.DotColor := clSuiteWarning;
  RefreshSelection(nil);
  RefreshInfo;
  if Pages.ActivePageIndex = 4 then RefreshBOM;
end;

procedure TMakePCBForm.EditorStatus(Sender: TObject; const S: string);
begin
  if Pos('X ', S) = 1 then Coords.Caption := S
  else Status.Caption := S;
end;

procedure TMakePCBForm.ShowError(E: Exception);
begin
  Status.Caption := E.Message;
  MessageDlg('MakePCB', E.Message, mtError, [mbOK], 0);
end;

{ ---------------- galeria e componentes ---------------- }

procedure TMakePCBForm.CategoryChanged(Sender: TObject);
begin
  if CategoryBox.ItemIndex <= 0 then Gallery.Category := ''
  else Gallery.Category := CategoryBox.Items[CategoryBox.ItemIndex];
  Gallery.Filter := SearchBox.Text;
  GalleryBox.VertScrollBar.Position := 0;
end;

procedure TMakePCBForm.GalleryPick(Sender: TObject; FP: TMPFootprint);
begin
  if Editor.ViewMode in [vmArtwork, vmUnpopulated] then SetViewMode(vmNormal);
  Editor.SetPlaceFootprint(FP);
  SyncTools;
  Editor.SetFocus;
end;

procedure TMakePCBForm.ApplyCompClick(Sender: TObject);
var
  C: TMPComponent;
  X, Y: Double;
begin
  if (Editor.SelKind <> selComponent) or (Editor.SelIndex < 0) then Exit;
  try
    C := Doc.Component(Editor.SelIndex);
    X := Num(CompX, 'X', -1000, 1000);
    Y := Num(CompY, 'Y', -1000, 1000);
    if (Trim(CompRef.Text) <> C.Ref) and (Doc.FindComponent(Trim(CompRef.Text)) <> nil) then
      raise Exception.Create('Ja existe um componente ' + Trim(CompRef.Text) + '.');
    Editor.Snapshot;
    C.Ref := Trim(CompRef.Text);
    C.Value := Trim(CompValue.Text);
    C.X := X; C.Y := Y;
    Editor.Changed;
  except
    on E: Exception do ShowError(E);
  end;
end;

procedure TMakePCBForm.RotateClick(Sender: TObject);
begin
  Editor.RotateSelection;
end;

procedure TMakePCBForm.FlipClick(Sender: TObject);
begin
  Editor.FlipSelection;
end;

procedure TMakePCBForm.RefreshCategories;
var
  Cur: string;
  I: Integer;
begin
  Cur := CategoryBox.Text;
  CategoryBox.Items.Clear;
  CategoryBox.Items.Add('Todos');
  for I := 0 to Lib.Categories.Count - 1 do CategoryBox.Items.Add(Lib.Categories[I]);
  CategoryBox.ItemIndex := Max(0, CategoryBox.Items.IndexOf(Cur));
end;

procedure TMakePCBForm.RunFootprintEditor(Template: TMPFootprint);
var
  Ed: TMPFootprintEditor;
  FP: TMPFootprint;
  Name_: string;
begin
  Ed := TMPFootprintEditor.CreateFor(Self, Template);
  try
    FP := Ed.Execute;
  finally
    Ed.Free;
  end;
  if FP = nil then Exit;
  try
    Name_ := FP.Name;
    Lib.StoreUser(FP, MPUserLibraryFile);   { substitui no lugar se ja existir }
    RefreshCategories;
    CategoryBox.ItemIndex := Max(0, CategoryBox.Items.IndexOf(MP_USER_CATEGORY));
    CategoryChanged(nil);
    Gallery.Reload;
    Editor.Invalidate;
    Status.Caption := '"' + Name_ + '" salvo em Meus componentes. Clique nele na galeria para colocar.';
  except
    on E: Exception do ShowError(E);
  end;
end;

procedure TMakePCBForm.NewFootprintClick(Sender: TObject);
begin
  RunFootprintEditor(nil);
end;

procedure TMakePCBForm.EditFootprintClick(Sender: TObject);
begin
  if Gallery.SelectedFootprint = nil then
  begin
    Status.Caption := 'Escolha um componente na galeria para editar (ou use Novo).';
    Exit;
  end;
  RunFootprintEditor(Gallery.SelectedFootprint);
end;

procedure TMakePCBForm.DeleteFootprintClick(Sender: TObject);
var
  FP: TMPFootprint;
  I: Integer;
begin
  FP := Gallery.SelectedFootprint;
  if (FP = nil) or not FP.UserDefined then
  begin
    Status.Caption := 'So componentes de "Meus componentes" podem ser apagados.';
    Exit;
  end;
  for I := 0 to Doc.ComponentCount - 1 do
    if Doc.Component(I).Footprint = FP then
    begin
      Status.Caption := '"' + FP.Name + '" esta em uso na placa (' + Doc.Component(I).Ref + '). Apague da placa primeiro.';
      Exit;
    end;
  if MessageDlg('MakePCB', 'Apagar "' + FP.Name + '" de Meus componentes?', mtConfirmation, [mbYes, mbNo], 0) <> mrYes then Exit;
  Editor.SetPlaceFootprint(nil);
  Editor.Tool := etSelect;
  Lib.DeleteUser(FP.Name, MPUserLibraryFile);
  Gallery.Reload;
  SyncTools;
end;

procedure TMakePCBForm.CopyClick(Sender: TObject);
begin
  Editor.CopySelection;
end;

procedure TMakePCBForm.PasteClick(Sender: TObject);
begin
  if Editor.ViewMode <> vmNormal then SetViewMode(vmNormal);
  Editor.Tool := etSelect;
  SyncTools;
  Editor.PasteClipboard;
end;

procedure TMakePCBForm.DeleteClick(Sender: TObject);
begin
  Editor.DeleteSelection;
end;

procedure TMakePCBForm.UndoClick(Sender: TObject);
begin
  Editor.Undo;
  RefreshBoardFields;
end;

procedure TMakePCBForm.RedoClick(Sender: TObject);
begin
  Editor.Redo;
  RefreshBoardFields;
end;

procedure TMakePCBForm.View3DClick(Sender: TObject);
begin
  if (Doc.BoardW <= 0) or (Doc.BoardH <= 0) then
  begin
    Status.Caption := 'Defina o tamanho da placa antes da vista 3D.';
    Exit;
  end;
  MPShowBoard3D(Self, Doc, Format('%s  /  %.1f x %.1f mm  /  MakePCB',
    [ExtractFileName(Doc.Name) + Copy('Placa', 1, 5 * Ord(Doc.Name = '')), Doc.BoardW, Doc.BoardH]), bfGreen);
end;

procedure TMakePCBForm.FitClick(Sender: TObject);
begin
  Editor.ZoomToBoard;
end;

procedure TMakePCBForm.ZoomInClick(Sender: TObject);
begin
  Editor.ZoomBy(1.25);
end;

procedure TMakePCBForm.ZoomOutClick(Sender: TObject);
begin
  Editor.ZoomBy(0.8);
end;

{ ---------------- placa ---------------- }

procedure TMakePCBForm.ApplyBoardClick(Sender: TObject);
var
  W, H, TW, CL: Double;
  B: TMPRect;
begin
  try
    W := Num(BoardW, 'Largura', 5, 500);
    H := Num(BoardH, 'Altura', 5, 500);
    TW := Num(TrackW, 'Largura da trilha', 0.15, 5);
    CL := Num(Clearance, 'Folga', 0.1, 5);
    B := Doc.Bounds;
    if B.Valid and (Doc.ComponentCount > 0) and ((B.MaxX > W + 1e-6) or (B.MaxY > H + 1e-6)) then
      if MessageDlg('MakePCB', 'Ha componentes ou trilhas fora da nova placa. Aplicar assim mesmo?',
        mtConfirmation, [mbYes, mbNo], 0) <> mrYes then Exit;
    Editor.Snapshot;
    Doc.Name := Trim(BoardName.Text);
    if Doc.Name = '' then Doc.Name := 'Nova placa';
    Doc.BoardW := W; Doc.BoardH := H;
    Doc.DoubleSided := SidesBox.ItemIndex = 1;
    Doc.TrackWidth := TW; Doc.Clearance := CL;
    if GridBox.ItemIndex >= 0 then Doc.Grid := GRID_MM[GridBox.ItemIndex];
    Editor.Changed;
    Editor.ZoomToBoard;
    Status.Caption := 'Placa atualizada.';
  except
    on E: Exception do ShowError(E);
  end;
end;

{ ---------------- arquivo ---------------- }

function TMakePCBForm.ConfirmDiscard: Boolean;
var
  R: Integer;
begin
  Result := True;
  if not (Editor.Modified or SchEditor.Modified) then Exit;
  R := MessageDlg('MakePCB', 'Salvar as alteracoes de "' + Doc.Name + '"?', mtConfirmation,
    [mbYes, mbNo, mbCancel], 0);
  if R = mrCancel then Exit(False);
  if R = mrYes then
  begin
    SaveClick(nil);
    Result := not Editor.Modified;
  end;
end;

procedure TMakePCBForm.NewClick(Sender: TObject);
begin
  if not ConfirmDiscard then Exit;
  Doc.Clear;
  FFileName := ''; FExportDir := '';
  OpenRouterButton.Enabled := False;
  Editor.ClearHistory;
  Editor.Select(selNone, -1);
  Editor.Modified := False;
  Editor.ZoomToBoard;
  LoadSchematicFromDoc;
  RefreshAll;
  FocusPage(0);
  Status.Caption := 'Nova placa. Ajuste o tamanho e passe para os componentes.';
end;

procedure TMakePCBForm.ExampleClick(Sender: TObject);
begin
  if not ConfirmDiscard then Exit;
  MPAstableExample(Doc, Lib);
  MPAstableSchematic(Sch);
  Doc.SchematicJSON := Sch.ToJSON;
  FFileName := ''; FExportDir := '';
  OpenRouterButton.Enabled := False;
  Editor.ClearHistory;
  Editor.Select(selNone, -1);
  Editor.Modified := True;
  Editor.ZoomToBoard;
  LoadSchematicFromDoc;
  RefreshAll;
  FocusPage(3);
  Status.Caption := 'Exemplo 555 (esquema e placa) carregado. Clique em "Rotear automaticamente".';
end;

procedure TMakePCBForm.OpenFile(const FN: string);
begin
  try
    Doc.LoadFromFile(FN, @Lib.Resolve);
    FFileName := FN; FExportDir := '';
    OpenRouterButton.Enabled := False;
    Editor.ClearHistory;
    Editor.Select(selNone, -1);
    Editor.Modified := False;
    Editor.Doc := Doc;
    Editor.ZoomToBoard;
    LoadSchematicFromDoc;
    RefreshAll;
    Status.Caption := 'Aberto: ' + FN;
  except
    on E: Exception do ShowError(E);
  end;
end;

procedure TMakePCBForm.OpenClick(Sender: TObject);
var
  D: TOpenDialog;
begin
  if not ConfirmDiscard then Exit;
  D := TOpenDialog.Create(Self);
  try
    D.Filter := 'Placa MakePCB (*.mpcb)|*.mpcb|Todos os arquivos|*';
    D.Options := D.Options + [ofFileMustExist];
    if D.Execute then OpenFile(D.FileName);
  finally
    D.Free;
  end;
end;

procedure TMakePCBForm.SetNewTarget(const FN: string);
begin
  if FileExists(FN) then raise Exception.Create('Arquivo ja existe: ' + FN);
  if not SameText(ExtractFileExt(FN), '.mpcb') then raise Exception.Create('Esperado arquivo .mpcb');
  FFileName := ExpandFileName(FN);
  RefreshInfo;
end;

procedure TMakePCBForm.SaveAsClick(Sender: TObject);
var
  D: TSaveDialog;
begin
  D := TSaveDialog.Create(Self);
  try
    D.Filter := 'Placa MakePCB (*.mpcb)|*.mpcb';
    D.DefaultExt := 'mpcb';
    D.FileName := BaseName + '.mpcb';
    D.Options := D.Options + [ofOverwritePrompt];
    if D.Execute then
    begin
      FFileName := D.FileName;
      SaveClick(nil);
    end;
  finally
    D.Free;
  end;
end;

procedure TMakePCBForm.SaveClick(Sender: TObject);
begin
  if FFileName = '' then
  begin
    SaveAsClick(nil);
    Exit;
  end;
  try
    StoreSchematic;
    Doc.SaveToFile(FFileName);
    Editor.Modified := False;
    SchEditor.Modified := False;
    RefreshInfo;
    Status.Caption := 'Salvo: ' + FFileName;
  except
    on E: Exception do ShowError(E);
  end;
end;

function TMakePCBForm.BaseName: string;
var
  I: Integer;
begin
  Result := Trim(Doc.Name);
  for I := 1 to Length(Result) do
    if not (Result[I] in ['A'..'Z', 'a'..'z', '0'..'9', '-', '_']) then Result[I] := '_';
  if Result = '' then Result := 'placa';
end;

{ ---------------- trilhas ---------------- }

procedure TMakePCBForm.RouteClick(Sender: TObject);
var
  R: TMPRouter;
  Res: TMPRouteResult;
  Failed: TStringList;
begin
  if Length(MPPendingConnections(Doc)) = 0 then
  begin
    Status.Caption := 'Nao ha ligacoes pendentes para rotear.';
    Exit;
  end;
  Screen.Cursor := crHourGlass;
  Failed := TStringList.Create;
  R := TMPRouter.Create(Doc, Doc.TrackWidth, Doc.Clearance);
  try
    Editor.Snapshot;
    Res := R.RouteAll(-1, Failed);
    RouteLog.Lines.Clear;
    RouteLog.Lines.Add(Format('Roteadas: %d   Falhas: %d', [Res.Routed, Res.Failed]));
    RouteLog.Lines.Add(Format('Trilhas novas: %d   Vias: %d', [Res.Tracks, Res.Vias]));
    if Failed.Count > 0 then
    begin
      RouteLog.Lines.Add('Sem caminho:');
      RouteLog.Lines.AddStrings(Failed);
      RouteLog.Lines.Add('Afaste os componentes, use dupla face ou desenhe essas trilhas a mao.');
    end;
    Editor.Changed;
    if Res.Failed = 0 then Status.Caption := 'Roteamento completo. Rode o DRC antes de exportar.'
    else Status.Caption := Format('%d ligacoes ficaram sem trilha.', [Res.Failed]);
  finally
    R.Free;
    Failed.Free;
    Screen.Cursor := crDefault;
  end;
end;

procedure TMakePCBForm.RipUpClick(Sender: TObject);
begin
  if Doc.TrackCount = 0 then Exit;
  if MessageDlg('MakePCB', 'Apagar todas as trilhas e vias? As ligacoes continuam.',
    mtConfirmation, [mbYes, mbNo], 0) <> mrYes then Exit;
  Editor.Snapshot;
  MPRipUp(Doc);
  Editor.Select(selNone, -1);
  Editor.Changed;
  Status.Caption := 'Trilhas apagadas.';
end;

procedure TMakePCBForm.ClearWiresClick(Sender: TObject);
begin
  if Doc.WireCount = 0 then Exit;
  if MessageDlg('MakePCB', 'Apagar todas as ligacoes (ratsnest)?', mtConfirmation, [mbYes, mbNo], 0) <> mrYes then Exit;
  Editor.Snapshot;
  SetLength(Doc.Wires, 0);
  Editor.Changed;
end;

procedure TMakePCBForm.CheckClick(Sender: TObject);
var
  Issues: TMPDrcIssues;
  Errors: TStringList;
  I: Integer;
  Ok: Boolean;
const
  KIND_NAMES: array[TMPDrcKind] of string = ('Folga', 'Curto', 'Sem trilha', 'Placa', 'Largura');
begin
  Errors := TStringList.Create;
  try
    Ok := Doc.ValidateBoard(Errors);
    Issues := MPCheckDesign(Doc);
    Editor.SetIssues(Issues);
    RouteLog.Lines.Clear;
    RouteLog.Lines.AddStrings(Errors);
    for I := 0 to High(Issues) do
      RouteLog.Lines.Add(KIND_NAMES[Issues[I].Kind] + ': ' + Issues[I].Text);
    if Ok and (Length(Issues) = 0) then
    begin
      State.Caption := 'DRC sem problemas'; State.DotColor := clSuiteSuccess;
      RouteLog.Lines.Add('Nenhum problema encontrado.');
      Status.Caption := 'DRC sem problemas: pronto para exportar.';
    end
    else
    begin
      State.Caption := Format('%d problemas', [Length(Issues) + Errors.Count]); State.DotColor := clSuiteDanger;
      Status.Caption := Format('DRC: %d problemas (marcados em vermelho na placa).', [Length(Issues) + Errors.Count]);
    end;
    if Pages.ActivePageIndex <> 3 then FocusPage(3);
    if Editor.ViewMode <> vmNormal then SetViewMode(vmNormal);
  finally
    Errors.Free;
  end;
end;

{ ---------------- fabricacao ---------------- }

procedure TMakePCBForm.ExportTo(const Folder: string; Files: TStrings);
var
  O: TMPFabOptions;
begin
  FExportDir := '';   { se a exportacao falhar no meio, a pasta nao vale }
  O := MPDefaultFabOptions(Folder, BaseName);
  O.Silkscreen := OptSilk.Checked;
  O.SolderMask := OptMask.Checked;
  O.TopCopper := OptTop.Checked;
  ForceDirectories(Folder);
  MPExportFabrication(Doc, O, Files);
  FExportDir := Folder;
end;

procedure TMakePCBForm.ExportClick(Sender: TObject);
var
  Folder: string;
  Files: TStringList;
  Pend: Integer;
  D: TSelectDirectoryDialog;
begin
  try
    Pend := Length(MPPendingConnections(Doc));
    if Pend > 0 then
      if MessageDlg('MakePCB', Format('Ainda ha %d ligacoes sem trilha. Exportar assim mesmo?', [Pend]),
        mtWarning, [mbYes, mbNo], 0) <> mrYes then Exit;
    if FFileName <> '' then
      Folder := ExtractFilePath(FFileName) + BaseName + '_gerber'
    else
    begin
      D := TSelectDirectoryDialog.Create(Self);
      try
        D.Title := 'Pasta para os arquivos Gerber/Excellon';
        if not D.Execute then Exit;
        Folder := IncludeTrailingPathDelimiter(D.FileName) + BaseName + '_gerber';
      finally
        D.Free;
      end;
    end;
    Files := TStringList.Create;
    try
      ExportTo(Folder, Files);
      OpenRouterButton.Enabled := True;
      Status.Caption := Format('%d arquivos em %s', [Files.Count, Folder]);
      RefreshBOM;
      FabSummary.Caption := FabSummary.Caption + #10#10 + ExtractFileName(Files[0]);
      if Files.Count > 1 then
        FabSummary.Caption := FabSummary.Caption + #10'... e mais ' + IntToStr(Files.Count - 1);
    finally
      Files.Free;
    end;
  except
    on E: Exception do ShowError(E);
  end;
end;

procedure TMakePCBForm.OpenLaserClick(Sender: TObject);
begin
  OpenInTool(stiLaserPCB, 'LaserPCB');
end;

procedure TMakePCBForm.OpenRouterClick(Sender: TObject);
begin
  OpenInTool(stiRouterPCB, 'RouterPCB');
end;

function TMakePCBForm.EnsureSaved: Boolean;
begin
  if (FFileName <> '') and FileExists(FFileName) then
  begin
    if not (Editor.Modified or SchEditor.Modified) then Exit(True);
    if MessageDlg('MakePCB', 'A placa tem alteracoes. Salvar para continuar?',
      mtConfirmation, [mbYes, mbCancel], 0) <> mrYes then Exit(False);
  end;
  SaveClick(nil);
  Result := (FFileName <> '') and FileExists(FFileName) and not (Editor.Modified or SchEditor.Modified);
end;

function TMakePCBForm.EnsureExported: Boolean;
begin
  if (FExportDir = '') or not DirectoryExists(FExportDir) then ExportClick(nil);
  Result := (FExportDir <> '') and DirectoryExists(FExportDir);
end;

function TMakePCBForm.ArtifactFor(AID: TSuiteToolID): string;
begin
  Result := '';
  if AID in [stiLaserPCB, stiMultiPhysics] then
  begin
    if EnsureSaved then Result := ExpandFileName(FFileName);
  end
  else if EnsureExported then Result := FExportDir;
end;

procedure TMakePCBForm.OpenInTool(AID: TSuiteToolID; const AName: string);
var
  Artifact: string;
begin
  Artifact := ArtifactFor(AID);
  if Artifact <> '' then LaunchFile(AID, AName, Artifact);
end;

procedure TMakePCBForm.LaunchFile(AID: TSuiteToolID; const AName, Artifact: string);
var
  Registry: TSuiteRegistry;
  Root, Err, Candidate: string;
  C: TSuiteContext;
  I: Integer;
begin
  Registry := TSuiteRegistry.Create;
  try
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
      if not TSuiteLauncher.LaunchArtifact(Registry.Tool(Registry.Find(AID)), Root,
        C.ProjectRoot, Artifact, Err) then
        raise Exception.Create(Err);
      Status.Caption := 'Placa aberta no ' + AName + '.';
    except
      on E: Exception do ShowError(E);
    end;
  finally
    Registry.Free;
  end;
end;

procedure TMakePCBForm.SaveBOMClick(Sender: TObject);
var
  D: TSaveDialog;
  S: TStringList;
begin
  D := TSaveDialog.Create(Self);
  S := TStringList.Create;
  try
    D.Filter := 'CSV (*.csv)|*.csv';
    D.DefaultExt := 'csv';
    D.FileName := BaseName + '-BOM.csv';
    D.Options := D.Options + [ofOverwritePrompt];
    if D.Execute then
    begin
      S.Text := MPBOMToCSV(MPBuildBOM(Doc));
      S.SaveToFile(D.FileName);
      Status.Caption := 'Lista de materiais salva.';
    end;
  finally
    S.Free;
    D.Free;
  end;
end;

procedure TMakePCBForm.PrintClick(Sender: TObject);
var
  F: TMPPrintForm;
begin
  F := TMPPrintForm.CreateFor(Self, Doc, Editor.Renderer.ArtworkLayer, MirrorBox.Checked);
  try
    F.ShowModal;
  finally
    F.Free;
  end;
end;

procedure TMakePCBForm.SaveArtworkClick(Sender: TObject);
const
  DPI = 600;
var
  D: TSaveDialog;
  Bmp: TBitmap;
  Png: TPortableNetworkGraphic;
  R: TMPRenderer;
  V: TMPViewport;
  M: Integer;
begin
  D := TSaveDialog.Create(Self);
  try
    D.Filter := 'PNG (*.png)|*.png';
    D.DefaultExt := 'png';
    D.FileName := BaseName + '-arte.png';
    D.Options := D.Options + [ofOverwritePrompt];
    if not D.Execute then Exit;
    Bmp := TBitmap.Create;
    Png := TPortableNetworkGraphic.Create;
    R := TMPRenderer.Create;
    try
      R.Doc := Doc;
      R.Mode := vmArtwork;
      R.ArtworkLayer := Editor.Renderer.ArtworkLayer;
      R.ArtworkMirror := MirrorBox.Checked;
      V.Scale := DPI / MP_INCH;
      M := Round(2 * V.Scale);   { 2 mm de margem }
      Bmp.SetSize(Round(Doc.BoardW * V.Scale) + 2 * M, Round(Doc.BoardH * V.Scale) + 2 * M);
      V.OX := M; V.OY := Bmp.Height - M;
      R.Paint(Bmp.Canvas, V, Rect(0, 0, Bmp.Width, Bmp.Height));
      Png.Assign(Bmp);
      Png.SaveToFile(D.FileName);
      Status.Caption := Format('Arte final salva (%d dpi, escala 1:1): %s', [DPI, D.FileName]);
    finally
      R.Free;
      Png.Free;
      Bmp.Free;
    end;
  finally
    D.Free;
  end;
end;

procedure TMakePCBForm.LoadExample;
begin
  Editor.Modified := False;
  ExampleClick(nil);
end;

procedure TMakePCBForm.AutoRoute;
begin
  RouteClick(nil);
end;

procedure TMakePCBForm.RunDRC;
begin
  CheckClick(nil);
end;

procedure TMakePCBForm.ShowStep(N: Integer);
begin
  FocusPage(N);
end;

procedure TMakePCBForm.ConvertSchematic;
begin
  ConvertClick(nil);
end;

procedure TMakePCBForm.ShowView(M: TMPViewMode);
begin
  SetViewMode(M);
end;

{ ---------------- esquema ---------------- }

procedure TMakePCBForm.LoadSchematicFromDoc;
begin
  try
    Sch.FromJSON(Doc.SchematicJSON);
  except
    on E: Exception do
    begin
      Sch.Clear;
      Status.Caption := 'Esquema ilegivel no arquivo: ' + E.Message;
    end;
  end;
  SchEditor.ClearHistory;
  SchEditor.Modified := False;
  SchEditor.SetSchematic(Sch);
  SchLog.Lines.Clear;
  SchSelect(nil);
end;

procedure TMakePCBForm.StoreSchematic;
begin
  if Sch.IsEmpty then Doc.SchematicJSON := ''
  else Doc.SchematicJSON := Sch.ToJSON;
end;

procedure TMakePCBForm.SyncSchTools;
var
  T: TMPSchTool;
begin
  for T := Low(TMPSchTool) to High(TMPSchTool) do
    if SchTools[T] <> nil then
      if T = SchEditor.Tool then SchTools[T].SetLook(sbsSolid, clSuitePrimary, SCH_TOOL_ICONS[T])
      else SchTools[T].SetLook(sbsSoft, clSuitePrimary, SCH_TOOL_ICONS[T]);
end;

procedure TMakePCBForm.SchToolClick(Sender: TObject);
begin
  SchEditor.SetTool(TMPSchTool(TComponent(Sender).Tag));
  SymGallery.ClearSelection;
  SyncSchTools;
  SchEditor.SetFocus;
end;

procedure TMakePCBForm.SchUndoClick(Sender: TObject); begin SchEditor.Undo; end;
procedure TMakePCBForm.SchRedoClick(Sender: TObject); begin SchEditor.Redo; end;
procedure TMakePCBForm.SchRotateClick(Sender: TObject); begin SchEditor.RotateSelection; end;
procedure TMakePCBForm.SchDeleteClick(Sender: TObject); begin SchEditor.DeleteSelection; end;
procedure TMakePCBForm.SchFitClick(Sender: TObject); begin SchEditor.ZoomToFit; end;
procedure TMakePCBForm.SchZoomInClick(Sender: TObject); begin SchEditor.ZoomBy(1.25); end;
procedure TMakePCBForm.SchZoomOutClick(Sender: TObject); begin SchEditor.ZoomBy(0.8); end;

procedure TMakePCBForm.SchChanged(Sender: TObject);
var
  N: Integer;
begin
  SyncSchTools;
  SchSelect(nil);
  N := MPSchUnconnected(Sch);
  if N > 0 then
    Coords.Caption := Format('Esquema: %d partes, %d redes, %d pinos sem ligacao',
      [Sch.PartCount, Length(MPSchNets(Sch)), N])
  else
    Coords.Caption := Format('Esquema: %d partes, %d redes', [Sch.PartCount, Length(MPSchNets(Sch))]);
  RefreshInfo;
end;

procedure TMakePCBForm.SchSelect(Sender: TObject);
var
  P: TMPPart;
  I: Integer;
  On_: Boolean;
begin
  On_ := (SchEditor.SelKind = ssPart) and (SchEditor.SelIndex >= 0) and (SchEditor.SelIndex < Sch.PartCount);
  PartRef.Enabled := On_; PartValue.Enabled := On_; PartFP.Enabled := On_;
  FUpdating := True;
  try
    if On_ then
    begin
      P := Sch.Part(SchEditor.SelIndex);
      PartTitle.Caption := 'PARTE: ' + UpperCase(P.Symbol.Name);
      PartRef.Text := P.Ref;
      PartValue.Text := P.Value;
      PartFP.Items.BeginUpdate;
      try
        PartFP.Items.Clear;
        { footprints com pads suficientes para os pinos do simbolo }
        for I := 0 to Lib.Count - 1 do
          if Length(Lib.Item(I).Pads) >= Length(P.Symbol.Pins) then PartFP.Items.Add(Lib.Item(I).Name);
      finally
        PartFP.Items.EndUpdate;
      end;
      PartFP.Text := P.Footprint;
    end
    else
    begin
      PartTitle.Caption := 'PARTE SELECIONADA';
      PartRef.Text := ''; PartValue.Text := ''; PartFP.Text := '';
    end;
  finally
    FUpdating := False;
  end;
end;

procedure TMakePCBForm.SymCategoryChanged(Sender: TObject);
begin
  if SymCatBox.ItemIndex <= 0 then SymGallery.Category := ''
  else SymGallery.Category := SymCatBox.Items[SymCatBox.ItemIndex];
  SymBox.VertScrollBar.Position := 0;
end;

procedure TMakePCBForm.SymbolPick(Sender: TObject; S: TMPSymbol);
begin
  SchEditor.SetPlaceSymbol(S);
  SyncSchTools;
  SchEditor.SetFocus;
end;

procedure TMakePCBForm.ApplyPartClick(Sender: TObject);
var
  P: TMPPart;
  FP: TMPFootprint;
begin
  if (SchEditor.SelKind <> ssPart) or (SchEditor.SelIndex < 0) then Exit;
  P := Sch.Part(SchEditor.SelIndex);
  if (Trim(PartRef.Text) <> P.Ref) and (Sch.FindPart(Trim(PartRef.Text)) <> nil) then
  begin
    ShowError(Exception.Create('Ja existe uma parte ' + Trim(PartRef.Text) + ' no esquema.'));
    Exit;
  end;
  FP := Lib.Find(Trim(PartFP.Text));
  if FP = nil then
  begin
    ShowError(Exception.Create('Footprint "' + PartFP.Text + '" nao existe na biblioteca.'));
    Exit;
  end;
  if Length(FP.Pads) < Length(P.Symbol.Pins) then
  begin
    ShowError(Exception.CreateFmt('%s tem %d pads; o simbolo precisa de %d.',
      [FP.Name, Length(FP.Pads), Length(P.Symbol.Pins)]));
    Exit;
  end;
  SchEditor.Snapshot;
  P.Ref := UpperCase(Trim(PartRef.Text));
  P.Value := Trim(PartValue.Text);
  P.Footprint := FP.Name;
  SchEditor.Changed;
end;

procedure TMakePCBForm.ConvertClick(Sender: TObject);
var
  Ok: Boolean;
begin
  if Sch.PartCount = 0 then
  begin
    Status.Caption := 'Desenhe o esquema primeiro (simbolos da galeria e fios).';
    Exit;
  end;
  SchLog.Lines.Clear;
  Editor.Snapshot;
  Ok := MPConvertToPCB(Sch, Doc, Lib, SchLog.Lines);
  StoreSchematic;
  Editor.Changed;
  if Ok then
  begin
    FocusPage(2);
    Editor.ZoomToBoard;
    Status.Caption := 'Esquema convertido: posicione os componentes na placa e depois roteie (etapa 4).';
  end
  else
    Status.Caption := 'Conversao com avisos: veja a lista na etapa Esquema.';
end;

procedure TMakePCBForm.PadWireClick(Sender: TObject);
begin
  FFocusReason := 'wire';
  FocusPage(2);
  Editor.Tool := etWire;
  SyncTools;
  Editor.SetFocus;
end;

{ ---------------- teclado / fechar ---------------- }

procedure TMakePCBForm.FormKey(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (ssCtrl in Shift) and (ActiveControl = SchEditor) then
    case Key of
      VK_Z: begin SchEditor.Undo; Key := 0; Exit; end;
      VK_Y: begin SchEditor.Redo; Key := 0; Exit; end;
    end;
  { copiar/colar so quando o foco esta na placa (nos campos e texto normal) }
  if (ssCtrl in Shift) and (ActiveControl = Editor) then
    case Key of
      VK_C: begin Editor.CopySelection; Key := 0; Exit; end;
      VK_X: begin Editor.CutSelection; Key := 0; Exit; end;
      VK_V: begin PasteClick(nil); Key := 0; Exit; end;
      VK_D: begin Editor.DuplicateSelection; Key := 0; Exit; end;
      VK_A: begin Editor.SelectAll; Key := 0; Exit; end;
    end;
  if ssCtrl in Shift then
    case Key of
      VK_Z: begin UndoClick(nil); Key := 0; end;
      VK_Y: begin RedoClick(nil); Key := 0; end;
    end;
end;

procedure TMakePCBForm.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  CanClose := ConfirmDiscard;
end;

end.
