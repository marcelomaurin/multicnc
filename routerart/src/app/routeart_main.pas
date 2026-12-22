unit routeart_main;

{ Tela principal do RouterArt (CNC Router em madeira), no padrao visual da suite:
  cabecalho, 6 etapas na lateral (1 Material, 2 Desenho, 3 Relevo, 4 Percursos,
  5 Simular, 6 Saida), vista central (2D / Relevo / Simulacao 3D) e painel
  direito com parametros.

  O RouterArt apenas prepara a peca e gera o G-code; quem usina e o MultiCNC. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, StrUtils, Forms, Controls, Graphics, Dialogs, StdCtrls,
  ExtCtrls, ComCtrls, Spin, CheckLst, LCLType, IntfGraphics, FPImage,
  multisuite_numfmt, multisuite_icons, multisuite_controls, multisuite_types,
  multisuite_registry, multisuite_launcher, multisuite_context, multisuite_i18n, multisuite_gcode_writer,
  laserart_model, laserart_geom, laserart_imaging, laserart_svgimport, laserart_editor,
  laserpcb_geom,
  makerouter_types, makerouter_project, makerouter_import, makerouter_cam,
  makerouter_sim, makerouter_gcode,
  routeart_project, routeart_relief, routeart_reliefcam, routeart_i18n;

type
  TRouterArtForm = class(TForm)
  private
    FProj: TRAProject;
    FHeightMap: TRAHeightMap;
    FStock: TMRStock;
    FUndo, FRedo: TStringList;
    FModified: Boolean;
    FUpdating: Boolean;
    FInternal: Boolean;
    FCancelCalc: Boolean;
    FCalculating: Boolean;
    FExportedFile: string;
    FRoughId, FFinishId: Integer;
    FReliefImageFile: string;
    FCurrentStep: Integer;

    { cabecalho e estrutura }
    Header: TSuiteHeader;
    StateBadge: TSuiteBadge;
    NavBtns: array[0..5] of TSuiteButton;
    Pages: TPageControl;
    CenterPanel: TPanel;
    Editor: TLAEditor;
    ReliefViewPanel, SimViewPanel: TPanel;
    ImgOriginal, ImgRelief, ImgSim: TImage;
    LblReliefViewOrig, LblReliefViewRes, LblSimWarn: TLabel;
    StatusLbl, CoordsLbl: TLabel;

    { barra de ferramentas superior }
    BtnNew, BtnOpen, BtnSave, BtnUndo, BtnRedo, BtnZoomIn, BtnZoomOut, BtnZoomFit: TSuiteButton;

    { 1. Material }
    EdMatW, EdMatH, EdMatT, EdSafeZ, EdTravelZ: TFloatSpinEdit;
    CbWood, CbDatumXY, CbDatumZ: TComboBox;
    BtnApplyMat: TSuiteButton;

    { 2. Desenho }
    DrawToolBtns: array[0..7] of TSuiteButton;
    BtnImportArt, BtnDeleteObj, BtnCenterObj: TSuiteButton;
    CbObjLayer: TComboBox;
    PnlLayerSwatch: TPanel;
    EdObjX, EdObjY, EdObjW, EdObjH, EdObjRot: TFloatSpinEdit;
    MemoText: TMemo;
    CbFont: TComboBox;
    ChkBold, ChkItalic: TCheckBox;
    LblTextHint, LblDesignSel: TLabel;
    PnlTextBox: TPanel;

    { 3. Relevo }
    LblReliefInfo: TLabel;
    CbReliefPreset, CbRelBg: TComboBox;
    EdRelDepth, EdRelBase, EdRelCell, EdRelSmooth, EdRelBorder, EdRelGamma: TFloatSpinEdit;
    EdRelBright, EdRelContrast, EdRelThresh: TSpinEdit;
    ChkRelAuto, ChkRelInvert: TCheckBox;
    LbRelComps: TListBox;
    CbCompProfile, CbCompCombine: TComboBox;
    EdCompH, EdCompBase: TFloatSpinEdit;
    BtnAddRelComp, BtnDelRelComp: TSuiteButton;
    BtnMakeRelief: TSuiteButton;
    LblReliefStatus: TLabel;

    { 4. Percursos }
    LbToolpaths: TCheckListBox;
    CbRoughTool, CbFinishTool, CbScanDir: TComboBox;
    EdRoughAllow, EdRoughStep, EdFinStep: TFloatSpinEdit;
    CbOpKind, CbOpTool: TComboBox;
    EdOpDepth: TFloatSpinEdit;
    EdOpTabs: TSpinEdit;
    ChkVCarveClear: TCheckBox;
    BtnAddOp, BtnDelOp: TSuiteButton;
    BtnCalcPaths, BtnCancelCalc: TSuiteButton;
    PbCalc: TProgressBar;
    LblCalcInfo: TLabel;

    { 5. Simular }
    BtnSimulate: TSuiteButton;
    LblSimSummary: TLabel;

    { 6. Saida }
    ChkSingleFile: TCheckBox;
    BtnValidate, BtnSaveGCode, BtnSendMakeRouter, BtnSendMultiCNC: TSuiteButton;
    MemoOutLog: TMemo;

    procedure BuildHeader;
    procedure BuildToolbar;
    procedure BuildLeftNav;
    procedure BuildCenter;
    procedure BuildRightPanel;
    procedure BuildMaterialPage(AParent: TWinControl);
    procedure BuildDesignPage(AParent: TWinControl);
    procedure BuildReliefPage(AParent: TWinControl);
    procedure BuildPathsPage(AParent: TWinControl);
    procedure BuildSimPage(AParent: TWinControl);
    procedure BuildOutputPage(AParent: TWinControl);
    procedure BuildBottom;

    function NewPanel(AParent: TWinControl; AAlign: TAlign; ASize: Integer; AColor: TColor): TPanel;
    function NewButton(AParent: TWinControl; const ACaption, AHint: string; X, Y, W, H: Integer;
      AStyle: TSuiteButtonStyle; AAccent: TColor; AIcon: TSuiteIconKind; AHandler: TNotifyEvent;
      AHasIcon: Boolean = True): TSuiteButton;
    function NewLabel(AParent: TWinControl; const AText: string; X, Y: Integer; AW: Integer = 0): TLabel;
    function NewFloat(AParent: TWinControl; X, Y, W: Integer; AMin, AMax: Double; ADec: Integer;
      AHandler: TNotifyEvent): TFloatSpinEdit;

    procedure HeaderResize(Sender: TObject);
    procedure LangChanged(Sender: TObject);
    procedure NavClick(Sender: TObject);
    procedure NewClick(Sender: TObject);
    procedure OpenClick(Sender: TObject);
    procedure SaveClick(Sender: TObject);
    procedure UndoClick(Sender: TObject);
    procedure RedoClick(Sender: TObject);
    procedure ZoomInClick(Sender: TObject);
    procedure ZoomOutClick(Sender: TObject);
    procedure ZoomFitClick(Sender: TObject);
    procedure ApplyMaterialClick(Sender: TObject);
    procedure DrawToolClick(Sender: TObject);
    procedure ImportArtClick(Sender: TObject);
    procedure DeleteObjClick(Sender: TObject);
    procedure CenterObjClick(Sender: TObject);
    procedure ObjLayerChange(Sender: TObject);
    procedure ObjPropChange(Sender: TObject);
    procedure ObjTextChange(Sender: TObject);
    procedure ReliefPresetChange(Sender: TObject);
    procedure AddRelCompClick(Sender: TObject);
    procedure DelRelCompClick(Sender: TObject);
    procedure MakeReliefClick(Sender: TObject);
    procedure AddOpClick(Sender: TObject);
    procedure DelOpClick(Sender: TObject);
    procedure CalcPathsClick(Sender: TObject);
    procedure CancelCalcClick(Sender: TObject);
    procedure PathCheckClick(Sender: TObject);
    procedure ToolChoiceChange(Sender: TObject);
    procedure SimulateClick(Sender: TObject);
    procedure ValidateClick(Sender: TObject);
    procedure SaveGCodeClick(Sender: TObject);
    procedure SendMakeRouterClick(Sender: TObject);
    procedure SendMultiCNCClick(Sender: TObject);
    procedure EditorBeforeChange(Sender: TObject);
    procedure EditorChange(Sender: TObject);
    procedure EditorSelection(Sender: TObject);
    procedure EditorCursor(Sender: TObject; X, Y: Double);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);

    procedure PushUndo;
    procedure RestoreSnapshot(const S: string);
    procedure SetModified(V: Boolean);
    procedure UpdateTitle;
    procedure RefreshAll;
    procedure RefreshMaterialUI;
    procedure RefreshDesignUI;
    procedure RefreshToolCombos;
    procedure RefreshToolpathsUI;
    procedure RefreshRelCompsUI;
    procedure MarkReliefDirty;
    procedure RenderReliefPreview;
    procedure RenderStockPreview;
    function SelectedOrFirstImage: TLAShape;
    function FindReliefToolpath(AMode: TRAReliefCamMode): TMRToolpath;
    function ConfirmDiscard: Boolean;
    function ValidateOutputs(out EstMsg: string): Boolean;
    procedure SetStatus(const S: string);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure GoToStep(AStep: Integer);
    procedure OpenFile(const FN: string);
    procedure ImportFile(const FN: string);
    procedure RefreshLanguage;
    function SaveGCodeToFolder(const Folder: string): TStringList;
    property Project: TRAProject read FProj;
    property HeightMap: TRAHeightMap read FHeightMap;
    property Stock: TMRStock read FStock;
    property DrawEditor: TLAEditor read Editor;
  end;

var
  RouterArtForm: TRouterArtForm;

implementation

const
  RA_ACCENT = $00286AA8; { tom madeira/ambar }

procedure PixelsToImage(const Pixels: TMRPixels; W, H: Integer; Img: TImage);
var
  Bmp: TBitmap;
  Intf: TLazIntfImage;
  X, Y: Integer;
  C: LongWord;
  FP: TFPColor;
begin
  if (W <= 0) or (H <= 0) or (Length(Pixels) < W * H) then Exit;
  Bmp := TBitmap.Create;
  try
    Bmp.PixelFormat := pf24bit;
    Bmp.SetSize(W, H);
    Intf := Bmp.CreateIntfImage;
    try
      for Y := 0 to H - 1 do
        for X := 0 to W - 1 do
        begin
          C := Pixels[Y * W + X];
          FP.Red := ((C shr 16) and $FF) * 257;
          FP.Green := ((C shr 8) and $FF) * 257;
          FP.Blue := (C and $FF) * 257;
          FP.Alpha := $FFFF;
          Intf.Colors[X, Y] := FP;
        end;
      Bmp.LoadFromIntfImage(Intf);
    finally
      Intf.Free;
    end;
    Img.Picture.Bitmap.Assign(Bmp);
  finally
    Bmp.Free;
  end;
end;

procedure HeightMapToPreview(HM: TRAHeightMap; Img: TImage);
var
  W, H, X, Y, Col, Row: Integer;
  Z0, ZL, ZR, ZU, ZD, NX, NY, NZ, Len, Shade, Depth: Double;
  Pix: TMRPixels;
  R, G, B: Byte;
begin
  if (HM = nil) or (HM.Cols <= 0) or (HM.Rows <= 0) then Exit;
  W := Min(360, HM.Cols);
  H := Max(1, Round(W * HM.Rows / HM.Cols));
  if H > 360 then
  begin
    H := 360;
    W := Max(1, Round(H * HM.Cols / HM.Rows));
  end;
  Depth := Max(0.1, HM.DepthMm);
  SetLength(Pix, W * H);
  for Y := 0 to H - 1 do
  begin
    Row := EnsureRange(Round((H - 1 - Y) * (HM.Rows - 1) / Max(1, H - 1)), 0, HM.Rows - 1);
    for X := 0 to W - 1 do
    begin
      Col := EnsureRange(Round(X * (HM.Cols - 1) / Max(1, W - 1)), 0, HM.Cols - 1);
      Z0 := HM.HeightAt(Col, Row);
      ZL := HM.HeightAt(Max(0, Col - 1), Row);
      ZR := HM.HeightAt(Min(HM.Cols - 1, Col + 1), Row);
      ZD := HM.HeightAt(Col, Max(0, Row - 1));
      ZU := HM.HeightAt(Col, Min(HM.Rows - 1, Row + 1));
      NX := (ZL - ZR) / (2.0 * HM.CellSize);
      NY := (ZD - ZU) / (2.0 * HM.CellSize);
      NZ := 1.0;
      Len := Sqrt(NX * NX + NY * NY + NZ * NZ);
      Shade := EnsureRange((NX * (-0.55) + NY * 0.55 + NZ * 0.63) / Len, 0.25, 1.15);
      Shade := Shade * (0.65 + 0.35 * (1.0 + Z0 / Depth));
      R := EnsureRange(Round(218 * Shade), 20, 255);
      G := EnsureRange(Round(168 * Shade), 15, 235);
      B := EnsureRange(Round(108 * Shade), 10, 190);
      Pix[Y * W + X] := (LongWord(R) shl 16) or (LongWord(G) shl 8) or LongWord(B);
    end;
  end;
  PixelsToImage(Pix, W, H, Img);
end;

{ TRouterArtForm }

constructor TRouterArtForm.Create(AOwner: TComponent);
begin
  inherited CreateNew(AOwner);
  FProj := TRAProject.Create;
  FHeightMap := TRAHeightMap.Create;
  FStock := TMRStock.Create;
  FUndo := TStringList.Create;
  FRedo := TStringList.Create;
  FRoughId := 0;
  FFinishId := 0;

  Caption := 'RouterArt';
  SetBounds(60, 40, 1280, 820);
  Color := clSuiteSurface;
  OnCloseQuery := @FormCloseQuery;

  BuildHeader;
  BuildToolbar;
  BuildBottom;
  BuildLeftNav;
  BuildRightPanel;
  BuildCenter;

  RefreshLanguage;
  RefreshAll;
  GoToStep(0);
end;

destructor TRouterArtForm.Destroy;
begin
  FRedo.Free;
  FUndo.Free;
  FStock.Free;
  FHeightMap.Free;
  FProj.Free;
  inherited Destroy;
end;

function TRouterArtForm.NewPanel(AParent: TWinControl; AAlign: TAlign; ASize: Integer;
  AColor: TColor): TPanel;
begin
  Result := TPanel.Create(Self);
  Result.Parent := AParent;
  Result.Align := AAlign;
  if AAlign in [alLeft, alRight] then Result.Width := ASize
  else if AAlign in [alTop, alBottom] then Result.Height := ASize;
  Result.BevelOuter := bvNone;
  Result.Color := AColor;
  Result.ParentBackground := False;
end;

function TRouterArtForm.NewButton(AParent: TWinControl; const ACaption, AHint: string;
  X, Y, W, H: Integer; AStyle: TSuiteButtonStyle; AAccent: TColor; AIcon: TSuiteIconKind;
  AHandler: TNotifyEvent; AHasIcon: Boolean): TSuiteButton;
begin
  Result := TSuiteButton.Create(Self);
  Result.Parent := AParent;
  Result.SetBounds(X, Y, W, H);
  Result.Caption := ACaption;
  Result.Hint := AHint;
  Result.ShowHint := AHint <> '';
  if AHasIcon then Result.SetLook(AStyle, AAccent, AIcon)
  else Result.SetLook(AStyle, AAccent);
  Result.OnClick := AHandler;
end;

function TRouterArtForm.NewLabel(AParent: TWinControl; const AText: string;
  X, Y: Integer; AW: Integer): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := AParent;
  Result.Caption := AText;
  Result.Left := X;
  Result.Top := Y;
  if AW > 0 then
  begin
    Result.AutoSize := False;
    Result.Width := AW;
  end;
  Result.Font.Color := clSuiteText;
end;

function TRouterArtForm.NewFloat(AParent: TWinControl; X, Y, W: Integer;
  AMin, AMax: Double; ADec: Integer; AHandler: TNotifyEvent): TFloatSpinEdit;
begin
  Result := TFloatSpinEdit.Create(Self);
  Result.Parent := AParent;
  Result.SetBounds(X, Y, W, 26);
  Result.MinValue := AMin;
  Result.MaxValue := AMax;
  Result.DecimalPlaces := ADec;
  if ADec = 0 then Result.Increment := 1 else Result.Increment := 0.25;
  Result.OnChange := AHandler;
end;

procedure TRouterArtForm.BuildHeader;
begin
  Header := TSuiteHeader.Create(Self);
  Header.Parent := Self;
  Header.Align := alTop;
  Header.Height := 64;
  Header.Setup('RouterArt', 'Pecas em madeira e relevo 3D para CNC Router', sikRouterArt);
  Header.OnResize := @HeaderResize;
  Header.OnLangChange := @LangChanged;

  StateBadge := TSuiteBadge.Create(Self);
  StateBadge.Parent := Header;
  StateBadge.SetBounds(880, 17, 220, 30);
  StateBadge.Caption := 'Nova peca';
end;

procedure TRouterArtForm.HeaderResize(Sender: TObject);
begin
  if StateBadge = nil then Exit;
  StateBadge.AnchorRight := Header.RightEdge - 20;
  StateBadge.AutoFit;
end;

procedure TRouterArtForm.BuildToolbar;
var
  P: TPanel;
  X: Integer;
begin
  P := NewPanel(Self, alTop, 46, clSuiteCard);
  P.Top := Header.Top + Header.Height;
  X := 10;
  BtnNew := NewButton(P, 'Novo', '', X, 7, 78, 32, sbsOutline, clSuitePrimary, sikNew, @NewClick); Inc(X, 84);
  BtnOpen := NewButton(P, 'Abrir', '', X, 7, 82, 32, sbsOutline, clSuitePrimary, sikFolder, @OpenClick); Inc(X, 88);
  BtnSave := NewButton(P, 'Salvar', '', X, 7, 86, 32, sbsOutline, clSuitePrimary, sikSave, @SaveClick); Inc(X, 98);
  BtnUndo := NewButton(P, 'Desfazer', '', X, 7, 98, 32, sbsOutline, clSuitePrimary, sikUndo, @UndoClick); Inc(X, 104);
  BtnRedo := NewButton(P, 'Refazer', '', X, 7, 92, 32, sbsOutline, clSuitePrimary, sikRedo, @RedoClick); Inc(X, 104);
  BtnZoomIn := NewButton(P, '', 'Aproximar', X, 7, 34, 32, sbsOutline, clSuiteMuted, sikZoomIn, @ZoomInClick); Inc(X, 40);
  BtnZoomOut := NewButton(P, '', 'Afastar', X, 7, 34, 32, sbsOutline, clSuiteMuted, sikZoomOut, @ZoomOutClick); Inc(X, 40);
  BtnZoomFit := NewButton(P, '', 'Ajustar na tela', X, 7, 34, 32, sbsOutline, clSuiteMuted, sikFit, @ZoomFitClick);
end;

procedure TRouterArtForm.BuildBottom;
var
  P: TPanel;
begin
  P := NewPanel(Self, alBottom, 28, RGBToColor(248, 250, 252));
  StatusLbl := NewLabel(P, 'Pronto.', 12, 6, 800);
  CoordsLbl := NewLabel(P, 'X 0.00  Y 0.00 mm', 840, 6, 300);
  CoordsLbl.Alignment := taRightJustify;
  CoordsLbl.Anchors := [akTop, akRight];
end;

procedure TRouterArtForm.BuildLeftNav;
var
  P: TPanel;
  I: Integer;
const
  NavIcons: array[0..5] of TSuiteIconKind = (sikLayers, sikPen, sikImage, sikGear, sikEye, sikExport);
begin
  P := NewPanel(Self, alLeft, 184, clSuiteCard);
  for I := 0 to 5 do
  begin
    NavBtns[I] := NewButton(P, '', '', 10, 12 + I * 44, 164, 36, sbsOutline, RA_ACCENT, NavIcons[I], @NavClick);
    NavBtns[I].Tag := I;
  end;
end;

procedure TRouterArtForm.BuildCenter;
var
  Split: TPanel;
begin
  CenterPanel := NewPanel(Self, alClient, 0, RGBToColor(226, 230, 236));

  Editor := TLAEditor.Create(Self);
  Editor.Parent := CenterPanel;
  Editor.Align := alClient;
  Editor.Document := FProj.Drawing;
  Editor.OnBeforeChange := @EditorBeforeChange;
  Editor.OnChange := @EditorChange;
  Editor.OnSelectionChange := @EditorSelection;
  Editor.OnCursor := @EditorCursor;

  { Vista de relevo (original ao lado da previa sombreada) }
  ReliefViewPanel := NewPanel(CenterPanel, alClient, 0, clSuiteSurface);
  ReliefViewPanel.Visible := False;
  Split := NewPanel(ReliefViewPanel, alLeft, 400, clSuiteCard);
  Split.BorderSpacing.Around := 8;
  LblReliefViewOrig := NewLabel(Split, 'Imagem original', 10, 8, 360);
  LblReliefViewOrig.Font.Style := [fsBold];
  ImgOriginal := TImage.Create(Self);
  ImgOriginal.Parent := Split;
  ImgOriginal.SetBounds(10, 32, 360, 360);
  ImgOriginal.Proportional := True;
  ImgOriginal.Center := True;

  Split := NewPanel(ReliefViewPanel, alClient, 0, clSuiteCard);
  Split.BorderSpacing.Around := 8;
  LblReliefViewRes := NewLabel(Split, 'Previa sombreada do relevo', 10, 8, 360);
  LblReliefViewRes.Font.Style := [fsBold];
  ImgRelief := TImage.Create(Self);
  ImgRelief.Parent := Split;
  ImgRelief.SetBounds(10, 32, 360, 360);
  ImgRelief.Proportional := True;
  ImgRelief.Center := True;

  { Vista de simulacao }
  SimViewPanel := NewPanel(CenterPanel, alClient, 0, clSuiteSurface);
  SimViewPanel.Visible := False;
  LblSimWarn := NewLabel(SimViewPanel, '', 12, 10, 680);
  LblSimWarn.Font.Style := [fsBold];
  LblSimWarn.Font.Color := clSuiteDanger;
  ImgSim := TImage.Create(Self);
  ImgSim.Parent := SimViewPanel;
  ImgSim.SetBounds(12, 36, 680, 520);
  ImgSim.Anchors := [akLeft, akTop, akRight, akBottom];
  ImgSim.Proportional := True;
  ImgSim.Center := True;
end;

procedure TRouterArtForm.BuildRightPanel;
var
  R, Sc: TPanel;
  T: TTabSheet;
  I: Integer;
begin
  R := NewPanel(Self, alRight, 380, clSuiteCard);
  Pages := TPageControl.Create(Self);
  Pages.Parent := R;
  Pages.Align := alClient;
  Pages.ShowTabs := False;
  for I := 0 to 5 do
  begin
    T := TTabSheet.Create(Self);
    T.PageControl := Pages;
    Sc := NewPanel(T, alClient, 0, clSuiteCard);
    case I of
      0: BuildMaterialPage(Sc);
      1: BuildDesignPage(Sc);
      2: BuildReliefPage(Sc);
      3: BuildPathsPage(Sc);
      4: BuildSimPage(Sc);
      5: BuildOutputPage(Sc);
    end;
  end;
end;

procedure TRouterArtForm.BuildMaterialPage(AParent: TWinControl);
var
  Y: Integer;
begin
  with TSuiteSectionTitle.CreateTitle(Self, 'MATERIAL (MADEIRA)', sikLayers, RA_ACCENT) do
  begin
    Parent := AParent; SetBounds(12, 10, 340, 22);
  end;
  Y := 40;
  NewLabel(AParent, 'Largura (mm)', 12, Y, 110);
  EdMatW := NewFloat(AParent, 12, Y + 18, 110, 10, 5000, 1, nil);
  NewLabel(AParent, 'Altura (mm)', 132, Y, 110);
  EdMatH := NewFloat(AParent, 132, Y + 18, 110, 10, 5000, 1, nil);
  NewLabel(AParent, 'Espessura (mm)', 252, Y, 110);
  EdMatT := NewFloat(AParent, 252, Y + 18, 110, 1, 200, 1, nil);
  Inc(Y, 54);
  NewLabel(AParent, 'Madeira', 12, Y, 168);
  CbWood := TComboBox.Create(Self);
  CbWood.Parent := AParent; CbWood.Style := csDropDownList;
  CbWood.SetBounds(12, Y + 18, 168, 26);
  NewLabel(AParent, 'Zero Z', 190, Y, 172);
  CbDatumZ := TComboBox.Create(Self);
  CbDatumZ.Parent := AParent; CbDatumZ.Style := csDropDownList;
  CbDatumZ.SetBounds(190, Y + 18, 172, 26);
  Inc(Y, 54);
  NewLabel(AParent, 'Ponto de zero XY', 12, Y, 350);
  CbDatumXY := TComboBox.Create(Self);
  CbDatumXY.Parent := AParent; CbDatumXY.Style := csDropDownList;
  CbDatumXY.SetBounds(12, Y + 18, 350, 26);
  Inc(Y, 54);
  NewLabel(AParent, 'Z seguro (mm)', 12, Y, 168);
  EdSafeZ := NewFloat(AParent, 12, Y + 18, 168, 1, 100, 1, nil);
  NewLabel(AParent, 'Z deslocamento (mm)', 190, Y, 172);
  EdTravelZ := NewFloat(AParent, 190, Y + 18, 172, 1, 100, 1, nil);
  Inc(Y, 58);
  BtnApplyMat := NewButton(AParent, 'Aplicar material', '', 12, Y, 350, 32, sbsSolid, RA_ACCENT, sikLayers, @ApplyMaterialClick, False);
end;

procedure TRouterArtForm.BuildDesignPage(AParent: TWinControl);
var
  Y, I: Integer;
const
  ToolIcons: array[0..7] of TSuiteIconKind = (sikPointer, sikRect, sikCircle, sikPolygon, sikStar, sikNew, sikPen, sikText);
begin
  with TSuiteSectionTitle.CreateTitle(Self, 'DESENHO', sikPen, RA_ACCENT) do
  begin
    Parent := AParent; SetBounds(12, 10, 340, 22);
  end;
  Y := 38;
  for I := 0 to 7 do
  begin
    DrawToolBtns[I] := NewButton(AParent, '', '', 12 + (I mod 4) * 88, Y + (I div 4) * 34, 84, 30,
      sbsOutline, RA_ACCENT, ToolIcons[I], @DrawToolClick);
    DrawToolBtns[I].Tag := I;
  end;
  Inc(Y, 74);
  BtnImportArt := NewButton(AParent, 'Importar SVG / DXF / Imagem...', '', 12, Y, 350, 30, sbsSoft, RA_ACCENT, sikImport, @ImportArtClick);
  Inc(Y, 36);
  BtnCenterObj := NewButton(AParent, 'Centralizar', '', 12, Y, 170, 28, sbsOutline, clSuitePrimary, sikFit, @CenterObjClick);
  BtnDeleteObj := NewButton(AParent, 'Excluir', '', 192, Y, 170, 28, sbsOutline, clSuiteDanger, sikTrash, @DeleteObjClick);
  Inc(Y, 36);
  LblDesignSel := NewLabel(AParent, 'Nada selecionado', 12, Y, 350);
  Inc(Y, 22);
  NewLabel(AParent, 'Camada', 12, Y, 100);
  PnlLayerSwatch := NewPanel(AParent, alNone, 0, clBlack);
  PnlLayerSwatch.Parent := AParent;
  PnlLayerSwatch.SetBounds(12, Y + 18, 24, 26);
  PnlLayerSwatch.BorderStyle := bsSingle;
  CbObjLayer := TComboBox.Create(Self);
  CbObjLayer.Parent := AParent; CbObjLayer.Style := csDropDownList;
  CbObjLayer.SetBounds(42, Y + 18, 320, 26);
  CbObjLayer.OnChange := @ObjLayerChange;
  Inc(Y, 52);
  NewLabel(AParent, 'X (mm)', 12, Y, 82);
  EdObjX := NewFloat(AParent, 12, Y + 18, 82, -5000, 5000, 2, @ObjPropChange);
  NewLabel(AParent, 'Y (mm)', 100, Y, 82);
  EdObjY := NewFloat(AParent, 100, Y + 18, 82, -5000, 5000, 2, @ObjPropChange);
  NewLabel(AParent, 'Largura', 188, Y, 84);
  EdObjW := NewFloat(AParent, 188, Y + 18, 84, 0.1, 5000, 2, @ObjPropChange);
  NewLabel(AParent, 'Altura', 278, Y, 84);
  EdObjH := NewFloat(AParent, 278, Y + 18, 84, 0.1, 5000, 2, @ObjPropChange);
  Inc(Y, 50);
  NewLabel(AParent, 'Rotacao (graus)', 12, Y, 120);
  EdObjRot := NewFloat(AParent, 12, Y + 18, 120, -360, 360, 1, @ObjPropChange);
  Inc(Y, 52);

  PnlTextBox := NewPanel(AParent, alNone, 0, clSuiteCard);
  PnlTextBox.Parent := AParent;
  PnlTextBox.SetBounds(12, Y, 350, 170);
  PnlTextBox.Visible := False;
  LblTextHint := NewLabel(PnlTextBox, 'Texto', 0, 0, 350);
  MemoText := TMemo.Create(Self);
  MemoText.Parent := PnlTextBox;
  MemoText.SetBounds(0, 18, 350, 62);
  MemoText.OnChange := @ObjTextChange;
  CbFont := TComboBox.Create(Self);
  CbFont.Parent := PnlTextBox; CbFont.Style := csDropDownList;
  CbFont.Items.Assign(Screen.Fonts); CbFont.Sorted := True;
  CbFont.SetBounds(0, 86, 350, 26);
  CbFont.OnChange := @ObjTextChange;
  ChkBold := TCheckBox.Create(Self); ChkBold.Parent := PnlTextBox; ChkBold.Caption := 'Negrito';
  ChkBold.SetBounds(0, 118, 110, 24); ChkBold.OnChange := @ObjTextChange;
  ChkItalic := TCheckBox.Create(Self); ChkItalic.Parent := PnlTextBox; ChkItalic.Caption := 'Italico';
  ChkItalic.SetBounds(120, 118, 110, 24); ChkItalic.OnChange := @ObjTextChange;
end;

procedure TRouterArtForm.BuildReliefPage(AParent: TWinControl);
var
  Y: Integer;
begin
  with TSuiteSectionTitle.CreateTitle(Self, 'RELEVO 3D', sikImage, RA_ACCENT) do
  begin
    Parent := AParent; SetBounds(12, 10, 340, 22);
  end;
  LblReliefInfo := NewLabel(AParent,
    'O relevo vem do claro e escuro da imagem; uma foto comum nao tem profundidade real. Desenhos em tons de cinza feitos como mapa de alturas dao o melhor resultado.',
    12, 36, 350);
  LblReliefInfo.Height := 54;
  LblReliefInfo.WordWrap := True;
  LblReliefInfo.Font.Size := 8;

  Y := 96;
  NewLabel(AParent, 'Ajuste pronto', 12, Y, 170);
  CbReliefPreset := TComboBox.Create(Self);
  CbReliefPreset.Parent := AParent; CbReliefPreset.Style := csDropDownList;
  CbReliefPreset.SetBounds(12, Y + 18, 170, 26);
  CbReliefPreset.OnChange := @ReliefPresetChange;

  NewLabel(AParent, 'Fundo', 192, Y, 170);
  CbRelBg := TComboBox.Create(Self);
  CbRelBg.Parent := AParent; CbRelBg.Style := csDropDownList;
  CbRelBg.SetBounds(192, Y + 18, 170, 26);
  Inc(Y, 50);

  NewLabel(AParent, 'Profundidade (mm)', 12, Y, 110);
  EdRelDepth := NewFloat(AParent, 12, Y + 18, 110, 0.2, 150, 2, nil); EdRelDepth.Value := 5.0;
  NewLabel(AParent, 'Base min. (mm)', 132, Y, 110);
  EdRelBase := NewFloat(AParent, 132, Y + 18, 110, 0, 100, 1, nil); EdRelBase.Value := 3.0;
  NewLabel(AParent, 'Celula (mm)', 252, Y, 110);
  EdRelCell := NewFloat(AParent, 252, Y + 18, 110, 0.05, 5, 2, nil); EdRelCell.Value := 0.25;
  Inc(Y, 50);

  NewLabel(AParent, 'Suavizacao (mm)', 12, Y, 110);
  EdRelSmooth := NewFloat(AParent, 12, Y + 18, 110, 0, 20, 2, nil); EdRelSmooth.Value := 0.0;
  NewLabel(AParent, 'Borda (mm)', 132, Y, 110);
  EdRelBorder := NewFloat(AParent, 132, Y + 18, 110, 0, 50, 1, nil); EdRelBorder.Value := 0.0;
  NewLabel(AParent, 'Gama', 252, Y, 110);
  EdRelGamma := NewFloat(AParent, 252, Y + 18, 110, 0.1, 5, 2, nil); EdRelGamma.Value := 1.0;
  Inc(Y, 50);

  NewLabel(AParent, 'Brilho', 12, Y, 110);
  EdRelBright := TSpinEdit.Create(Self); EdRelBright.Parent := AParent;
  EdRelBright.SetBounds(12, Y + 18, 110, 26); EdRelBright.MinValue := -100; EdRelBright.MaxValue := 100;
  NewLabel(AParent, 'Contraste', 132, Y, 110);
  EdRelContrast := TSpinEdit.Create(Self); EdRelContrast.Parent := AParent;
  EdRelContrast.SetBounds(132, Y + 18, 110, 26); EdRelContrast.MinValue := -100; EdRelContrast.MaxValue := 100;
  NewLabel(AParent, 'Limiar fundo', 252, Y, 110);
  EdRelThresh := TSpinEdit.Create(Self); EdRelThresh.Parent := AParent;
  EdRelThresh.SetBounds(252, Y + 18, 110, 26); EdRelThresh.MinValue := 0; EdRelThresh.MaxValue := 255; EdRelThresh.Value := 12;
  Inc(Y, 52);

  ChkRelAuto := TCheckBox.Create(Self); ChkRelAuto.Parent := AParent;
  ChkRelAuto.Caption := 'Niveis automaticos'; ChkRelAuto.SetBounds(12, Y, 170, 24);
  ChkRelInvert := TCheckBox.Create(Self); ChkRelInvert.Parent := AParent;
  ChkRelInvert.Caption := 'Inverter relevo'; ChkRelInvert.SetBounds(192, Y, 170, 24);
  Inc(Y, 32);

  BtnMakeRelief := NewButton(AParent, 'Transformar em relevo', '', 12, Y, 350, 34, sbsSolid, RA_ACCENT, sikWand, @MakeReliefClick);
  Inc(Y, 40);
  LblReliefStatus := NewLabel(AParent, '', 12, Y, 350);
  LblReliefStatus.Height := 34;
  LblReliefStatus.WordWrap := True;
  Inc(Y, 38);

  NewLabel(AParent, 'Componentes (figuras / textos)', 12, Y, 350);
  Inc(Y, 18);
  LbRelComps := TListBox.Create(Self); LbRelComps.Parent := AParent;
  LbRelComps.SetBounds(12, Y, 350, 68);
  Inc(Y, 74);
  CbCompProfile := TComboBox.Create(Self); CbCompProfile.Parent := AParent; CbCompProfile.Style := csDropDownList;
  CbCompProfile.SetBounds(12, Y, 110, 26);
  CbCompCombine := TComboBox.Create(Self); CbCompCombine.Parent := AParent; CbCompCombine.Style := csDropDownList;
  CbCompCombine.SetBounds(128, Y, 110, 26);
  EdCompH := NewFloat(AParent, 244, Y, 56, 0.1, 100, 1, nil); EdCompH.Value := 2.0;
  EdCompBase := NewFloat(AParent, 306, Y, 56, 0, 100, 1, nil); EdCompBase.Value := 0.0;
  Inc(Y, 32);
  BtnAddRelComp := NewButton(AParent, 'Adicionar ao relevo', '', 12, Y, 224, 28, sbsSoft, RA_ACCENT, sikNew, @AddRelCompClick);
  BtnDelRelComp := NewButton(AParent, 'Remover', '', 244, Y, 118, 28, sbsOutline, clSuiteDanger, sikTrash, @DelRelCompClick);
end;

procedure TRouterArtForm.BuildPathsPage(AParent: TWinControl);
var
  Y: Integer;
begin
  with TSuiteSectionTitle.CreateTitle(Self, 'PERCURSOS DO RELEVO', sikGear, RA_ACCENT) do
  begin
    Parent := AParent; SetBounds(12, 10, 340, 22);
  end;
  LbToolpaths := TCheckListBox.Create(Self);
  LbToolpaths.Parent := AParent;
  LbToolpaths.SetBounds(12, 36, 350, 110);
  LbToolpaths.OnClickCheck := @PathCheckClick;

  Y := 152;
  NewLabel(AParent, 'Nova operacao (camada/selecao)', 12, Y, 210);
  CbOpKind := TComboBox.Create(Self); CbOpKind.Parent := AParent; CbOpKind.Style := csDropDownList;
  CbOpKind.SetBounds(12, Y + 18, 170, 26);
  NewLabel(AParent, 'Fresa da operacao', 192, Y, 170);
  CbOpTool := TComboBox.Create(Self); CbOpTool.Parent := AParent; CbOpTool.Style := csDropDownList;
  CbOpTool.SetBounds(192, Y + 18, 170, 26);
  Inc(Y, 48);

  NewLabel(AParent, 'Profundidade (mm)', 12, Y, 110);
  EdOpDepth := NewFloat(AParent, 12, Y + 18, 110, 0.1, 150, 2, nil); EdOpDepth.Value := 3.0;
  NewLabel(AParent, 'Pontes (recorte)', 132, Y, 110);
  EdOpTabs := TSpinEdit.Create(Self); EdOpTabs.Parent := AParent;
  EdOpTabs.SetBounds(132, Y + 18, 110, 26); EdOpTabs.MinValue := 0; EdOpTabs.MaxValue := 20;
  ChkVCarveClear := TCheckBox.Create(Self); ChkVCarveClear.Parent := AParent;
  ChkVCarveClear.Caption := 'Limpar fundo'; ChkVCarveClear.SetBounds(252, Y + 18, 112, 24);
  Inc(Y, 50);

  BtnAddOp := NewButton(AParent, 'Adicionar operacao', '', 12, Y, 224, 30, sbsSoft, RA_ACCENT, sikNew, @AddOpClick);
  BtnDelOp := NewButton(AParent, 'Excluir', '', 244, Y, 118, 30, sbsOutline, clSuiteDanger, sikTrash, @DelOpClick);
  Inc(Y, 38);

  NewLabel(AParent, 'Fresa de desbaste', 12, Y, 170);
  CbRoughTool := TComboBox.Create(Self); CbRoughTool.Parent := AParent; CbRoughTool.Style := csDropDownList;
  CbRoughTool.SetBounds(12, Y + 18, 170, 26); CbRoughTool.OnChange := @ToolChoiceChange;
  NewLabel(AParent, 'Fresa de acabamento', 192, Y, 170);
  CbFinishTool := TComboBox.Create(Self); CbFinishTool.Parent := AParent; CbFinishTool.Style := csDropDownList;
  CbFinishTool.SetBounds(192, Y + 18, 170, 26); CbFinishTool.OnChange := @ToolChoiceChange;
  Inc(Y, 48);

  NewLabel(AParent, 'Sobremetal desb. (mm)', 12, Y, 110);
  EdRoughAllow := NewFloat(AParent, 12, Y + 18, 110, 0, 5, 2, @ToolChoiceChange); EdRoughAllow.Value := 0.5;
  NewLabel(AParent, 'Passo desb. (%)', 132, Y, 110);
  EdRoughStep := NewFloat(AParent, 132, Y + 18, 110, 5, 95, 0, @ToolChoiceChange); EdRoughStep.Value := 40;
  NewLabel(AParent, 'Passo acab. (%)', 252, Y, 110);
  EdFinStep := NewFloat(AParent, 252, Y + 18, 110, 2, 90, 0, @ToolChoiceChange); EdFinStep.Value := 10;
  Inc(Y, 48);

  NewLabel(AParent, 'Direcao acabamento', 12, Y, 170);
  CbScanDir := TComboBox.Create(Self); CbScanDir.Parent := AParent; CbScanDir.Style := csDropDownList;
  CbScanDir.SetBounds(12, Y + 18, 170, 26); CbScanDir.OnChange := @ToolChoiceChange;
  Inc(Y, 50);

  BtnCalcPaths := NewButton(AParent, 'Calcular percursos', '', 12, Y, 224, 34, sbsSolid, RA_ACCENT, sikPlay, @CalcPathsClick);
  BtnCancelCalc := NewButton(AParent, 'Cancelar', '', 244, Y, 118, 34, sbsOutline, clSuiteDanger, sikStop, @CancelCalcClick);
  BtnCancelCalc.Enabled := False;
  Inc(Y, 40);
  PbCalc := TProgressBar.Create(Self); PbCalc.Parent := AParent;
  PbCalc.SetBounds(12, Y, 350, 14);
  Inc(Y, 20);
  LblCalcInfo := NewLabel(AParent, '', 12, Y, 350);
  LblCalcInfo.Height := 48; LblCalcInfo.WordWrap := True;
end;

procedure TRouterArtForm.BuildSimPage(AParent: TWinControl);
begin
  with TSuiteSectionTitle.CreateTitle(Self, 'SIMULACAO', sikEye, RA_ACCENT) do
  begin
    Parent := AParent; SetBounds(12, 10, 340, 22);
  end;
  BtnSimulate := NewButton(AParent, 'Simular desgaste', '', 12, 42, 350, 34, sbsSolid, RA_ACCENT, sikEye, @SimulateClick);
  LblSimSummary := NewLabel(AParent, '', 12, 88, 350);
  LblSimSummary.Height := 90;
  LblSimSummary.WordWrap := True;
end;

procedure TRouterArtForm.BuildOutputPage(AParent: TWinControl);
begin
  with TSuiteSectionTitle.CreateTitle(Self, 'SAIDA G-CODE', sikExport, RA_ACCENT) do
  begin
    Parent := AParent; SetBounds(12, 10, 340, 22);
  end;
  ChkSingleFile := TCheckBox.Create(Self); ChkSingleFile.Parent := AParent;
  ChkSingleFile.Caption := 'Arquivo unico com troca de fresa';
  ChkSingleFile.SetBounds(12, 38, 350, 24);

  BtnValidate := NewButton(AParent, 'Validar', '', 12, 70, 350, 32, sbsOutline, clSuitePrimary, sikExport, @ValidateClick, False);
  BtnSaveGCode := NewButton(AParent, 'Salvar G-code...', '', 12, 110, 350, 34, sbsSolid, RA_ACCENT, sikSave, @SaveGCodeClick);
  BtnSendMakeRouter := NewButton(AParent, 'Abrir no MakeRouter', '', 12, 152, 350, 34, sbsSoft, clSuitePrimary, sikMakeRouter, @SendMakeRouterClick);
  BtnSendMultiCNC := NewButton(AParent, 'Abrir no MultiCNC', '', 12, 194, 350, 34, sbsSoft, clSuitePrimary, sikSend, @SendMultiCNCClick);
  BtnSendMultiCNC.Enabled := False;

  MemoOutLog := TMemo.Create(Self);
  MemoOutLog.Parent := AParent;
  MemoOutLog.SetBounds(12, 240, 350, 280);
  MemoOutLog.ReadOnly := True;
  MemoOutLog.ScrollBars := ssAutoVertical;
end;

procedure TRouterArtForm.RefreshLanguage;
var
  OldWood, OldDZ, OldDXY, OldPreset, OldBg, OldScan, OldOpKind, OldProf, OldComb: Integer;
  I: Integer;
begin
  FUpdating := True;
  try
    Header.Setup('RouterArt', SuiteTr('Pecas em madeira e relevo 3D para CNC Router'), sikRouterArt);
    BtnNew.Caption := SuiteTr('Novo');
    BtnOpen.Caption := SuiteTr('Abrir');
    BtnSave.Caption := SuiteTr('Salvar');
    BtnUndo.Caption := SuiteTr('Desfazer');
    BtnRedo.Caption := SuiteTr('Refazer');
    BtnZoomIn.Hint := SuiteTr('Aproximar');
    BtnZoomOut.Hint := SuiteTr('Afastar');
    BtnZoomFit.Hint := SuiteTr('Ajustar na tela');

    NavBtns[0].Caption := SuiteTr('1. Material');
    NavBtns[1].Caption := SuiteTr('2. Desenho');
    NavBtns[2].Caption := SuiteTr('3. Relevo');
    NavBtns[3].Caption := SuiteTr('4. Percursos');
    NavBtns[4].Caption := SuiteTr('5. Simular');
    NavBtns[5].Caption := SuiteTr('6. Saida');

    BtnApplyMat.Caption := SuiteTr('Aplicar material');
    BtnImportArt.Caption := SuiteTr('Importar SVG / DXF / Imagem...');
    BtnCenterObj.Caption := SuiteTr('Centralizar');
    BtnDeleteObj.Caption := SuiteTr('Excluir');
    ChkBold.Caption := SuiteTr('Negrito');
    ChkItalic.Caption := SuiteTr('Italico');
    LblTextHint.Caption := SuiteTr('Texto');

    LblReliefInfo.Caption := SuiteTr(
      'O relevo vem do claro e escuro da imagem; uma foto comum nao tem profundidade real. Desenhos em tons de cinza feitos como mapa de alturas dao o melhor resultado.');
    LblReliefViewOrig.Caption := SuiteTr('Imagem original');
    LblReliefViewRes.Caption := SuiteTr('Previa sombreada do relevo');
    ChkRelAuto.Caption := SuiteTr('Niveis automaticos');
    ChkRelInvert.Caption := SuiteTr('Inverter relevo');
    BtnMakeRelief.Caption := SuiteTr('Transformar em relevo');
    BtnAddRelComp.Caption := SuiteTr('Adicionar ao relevo');
    BtnDelRelComp.Caption := SuiteTr('Remover');

    BtnAddOp.Caption := SuiteTr('Adicionar operacao');
    BtnDelOp.Caption := SuiteTr('Excluir');
    ChkVCarveClear.Caption := SuiteTr('Limpar fundo');
    BtnCalcPaths.Caption := SuiteTr('Calcular percursos');
    BtnCancelCalc.Caption := SuiteTr('Cancelar');
    BtnSimulate.Caption := SuiteTr('Simular desgaste');
    ChkSingleFile.Caption := SuiteTr('Arquivo unico com troca de fresa');
    BtnValidate.Caption := SuiteTr('Validar');
    BtnSaveGCode.Caption := SuiteTr('Salvar G-code...');
    BtnSendMakeRouter.Caption := SuiteTr('Abrir no MakeRouter');
    BtnSendMultiCNC.Caption := SuiteTr('Abrir no MultiCNC');

    OldWood := Max(0, CbWood.ItemIndex);
    CbWood.Items.Clear;
    for I := Low(MR_WOODS) to High(MR_WOODS) do CbWood.Items.Add(SuiteTr(MR_WOODS[I]));
    CbWood.ItemIndex := EnsureRange(OldWood, 0, CbWood.Items.Count - 1);

    OldDZ := Max(0, CbDatumZ.ItemIndex);
    CbDatumZ.Items.Clear;
    CbDatumZ.Items.Add(SuiteTr('Topo do material'));
    CbDatumZ.Items.Add(SuiteTr('Mesa (base do material)'));
    CbDatumZ.ItemIndex := EnsureRange(OldDZ, 0, 1);

    OldDXY := Max(0, CbDatumXY.ItemIndex);
    CbDatumXY.Items.Clear;
    for I := Ord(Low(TMRDatumXY)) to Ord(High(TMRDatumXY)) do
      CbDatumXY.Items.Add(SuiteTr(MR_DATUM_NAMES[TMRDatumXY(I)]));
    CbDatumXY.ItemIndex := EnsureRange(OldDXY, 0, CbDatumXY.Items.Count - 1);

    OldPreset := Max(0, CbReliefPreset.ItemIndex);
    CbReliefPreset.Items.Clear;
    CbReliefPreset.Items.Add(SuiteTr('Mapa de alturas'));
    CbReliefPreset.Items.Add(SuiteTr('Foto'));
    CbReliefPreset.ItemIndex := EnsureRange(OldPreset, 0, 1);

    OldBg := Max(0, CbRelBg.ItemIndex);
    CbRelBg.Items.Clear;
    CbRelBg.Items.Add(SuiteTr('Nenhum'));
    CbRelBg.Items.Add(SuiteTr('Plano no topo'));
    CbRelBg.Items.Add(SuiteTr('Plano no fundo'));
    CbRelBg.ItemIndex := EnsureRange(OldBg, 0, 2);

    OldScan := Max(0, CbScanDir.ItemIndex);
    CbScanDir.Items.Clear;
    CbScanDir.Items.Add(SuiteTr('Horizontal (0 graus)'));
    CbScanDir.Items.Add(SuiteTr('Vertical (90 graus)'));
    CbScanDir.ItemIndex := EnsureRange(OldScan, 0, 1);

    OldOpKind := Max(0, CbOpKind.ItemIndex);
    CbOpKind.Items.Clear;
    CbOpKind.Items.Add(SuiteTr('Recorte (por fora)'));
    CbOpKind.Items.Add(SuiteTr('Recorte (por dentro)'));
    CbOpKind.Items.Add(SuiteTr('Recorte (na linha)'));
    CbOpKind.Items.Add(SuiteTr('Rebaixo'));
    CbOpKind.Items.Add(SuiteTr('V-Carve'));
    CbOpKind.Items.Add(SuiteTr('Gravacao'));
    CbOpKind.Items.Add(SuiteTr('Furacao'));
    CbOpKind.ItemIndex := EnsureRange(OldOpKind, 0, 6);

    OldProf := Max(0, CbCompProfile.ItemIndex);
    CbCompProfile.Items.Clear;
    CbCompProfile.Items.Add(SuiteTr('Plano'));
    CbCompProfile.Items.Add(SuiteTr('Arredondado'));
    CbCompProfile.Items.Add(SuiteTr('Chanfrado'));
    CbCompProfile.ItemIndex := EnsureRange(OldProf, 0, 2);

    OldComb := Max(0, CbCompCombine.ItemIndex);
    CbCompCombine.Items.Clear;
    CbCompCombine.Items.Add(SuiteTr('Somar'));
    CbCompCombine.Items.Add(SuiteTr('Subtrair'));
    CbCompCombine.Items.Add(SuiteTr('Mais alto'));
    CbCompCombine.Items.Add(SuiteTr('Mais baixo'));
    CbCompCombine.ItemIndex := EnsureRange(OldComb, 0, 3);

    SuiteTranslateForm(Self);
  finally
    FUpdating := False;
  end;
  UpdateTitle;
  RefreshToolpathsUI;
end;

procedure TRouterArtForm.LangChanged(Sender: TObject);
begin
  RefreshLanguage;
end;

procedure TRouterArtForm.GoToStep(AStep: Integer);
var
  I: Integer;
begin
  FCurrentStep := EnsureRange(AStep, 0, 5);
  Pages.ActivePageIndex := FCurrentStep;
  for I := 0 to 5 do
    if I = FCurrentStep then NavBtns[I].SetLook(sbsSolid, RA_ACCENT)
    else NavBtns[I].SetLook(sbsOutline, RA_ACCENT);
  Editor.Visible := not (FCurrentStep in [2, 4]);
  ReliefViewPanel.Visible := FCurrentStep = 2;
  SimViewPanel.Visible := FCurrentStep = 4;
  if FCurrentStep = 2 then RenderReliefPreview;
  if FCurrentStep = 3 then RefreshToolpathsUI;
  if FCurrentStep = 4 then RenderStockPreview;
end;

procedure TRouterArtForm.NavClick(Sender: TObject);
begin
  GoToStep(TControl(Sender).Tag);
end;

procedure TRouterArtForm.SetStatus(const S: string);
begin
  StatusLbl.Caption := S;
end;

procedure TRouterArtForm.UpdateTitle;
var
  N: string;
begin
  N := IfThen(FProj.Name <> '', FProj.Name, SuiteTr('Nova peca'));
  Caption := 'RouterArt - ' + N + IfThen(FModified, ' *', '');
  StateBadge.Caption := N + IfThen(FModified, ' *', '');
  if FModified then StateBadge.DotColor := clSuiteWarning else StateBadge.DotColor := clSuiteSuccess;
  HeaderResize(nil);
end;

procedure TRouterArtForm.SetModified(V: Boolean);
begin
  FModified := V;
  UpdateTitle;
end;

procedure TRouterArtForm.PushUndo;
begin
  if FInternal then Exit;
  FUndo.Add(FProj.ToJSON);
  if FUndo.Count > 30 then FUndo.Delete(0);
  FRedo.Clear;
end;

procedure TRouterArtForm.RestoreSnapshot(const S: string);
begin
  FInternal := True;
  try
    Editor.ClearSelection;
    FProj.FromJSON(S);
    Editor.Document := FProj.Drawing;
    Editor.ZoomFit;
  finally
    FInternal := False;
  end;
  RefreshAll;
end;

procedure TRouterArtForm.UndoClick(Sender: TObject);
begin
  if FUndo.Count = 0 then Exit;
  FRedo.Add(FProj.ToJSON);
  RestoreSnapshot(FUndo[FUndo.Count - 1]);
  FUndo.Delete(FUndo.Count - 1);
  SetModified(True);
end;

procedure TRouterArtForm.RedoClick(Sender: TObject);
begin
  if FRedo.Count = 0 then Exit;
  FUndo.Add(FProj.ToJSON);
  RestoreSnapshot(FRedo[FRedo.Count - 1]);
  FRedo.Delete(FRedo.Count - 1);
  SetModified(True);
end;

procedure TRouterArtForm.ZoomInClick(Sender: TObject);
begin
  Editor.ZoomBy(1.25);
end;

procedure TRouterArtForm.ZoomOutClick(Sender: TObject);
begin
  Editor.ZoomBy(1 / 1.25);
end;

procedure TRouterArtForm.ZoomFitClick(Sender: TObject);
begin
  Editor.ZoomFit;
end;

procedure TRouterArtForm.RefreshMaterialUI;
begin
  FUpdating := True;
  try
    EdMatW.Value := FProj.Cam.Material.Width;
    EdMatH.Value := FProj.Cam.Material.Height;
    EdMatT.Value := FProj.Cam.Material.Thickness;
    EdSafeZ.Value := FProj.Cam.Material.SafeZ;
    EdTravelZ.Value := FProj.Cam.Material.TravelZ;
    CbWood.ItemIndex := EnsureRange(FProj.Cam.Material.Visual, 0, CbWood.Items.Count - 1);
    CbDatumXY.ItemIndex := Ord(FProj.Cam.Material.DatumXY);
    CbDatumZ.ItemIndex := Ord(FProj.Cam.Material.DatumZ);
  finally
    FUpdating := False;
  end;
end;

procedure TRouterArtForm.RefreshDesignUI;
var
  I: Integer;
  Sel: TList;
  S: TLAShape;
  B: TLABox;
  T: TLATool;
const
  MapTools: array[0..7] of TLATool = (ltSelect, ltRect, ltEllipse, ltPolygon, ltStar, ltLine, ltPen, ltText);
begin
  FUpdating := True;
  try
    for I := 0 to 7 do
    begin
      T := MapTools[I];
      if Editor.Tool = T then DrawToolBtns[I].SetLook(sbsSolid, RA_ACCENT)
      else DrawToolBtns[I].SetLook(sbsOutline, RA_ACCENT);
    end;
    CbObjLayer.Items.BeginUpdate;
    try
      CbObjLayer.Items.Clear;
      for I := 0 to LA_LAYER_COUNT - 1 do
        CbObjLayer.Items.Add(Format('C%.2d', [I]));
    finally
      CbObjLayer.Items.EndUpdate;
    end;
    Sel := Editor.Selection;
    if Sel.Count = 0 then
    begin
      LblDesignSel.Caption := SuiteTr('Nada selecionado');
      CbObjLayer.Enabled := False; CbObjLayer.ItemIndex := -1;
      PnlLayerSwatch.Color := clSuiteCard;
      EdObjX.Enabled := False; EdObjY.Enabled := False;
      EdObjW.Enabled := False; EdObjH.Enabled := False; EdObjRot.Enabled := False;
      PnlTextBox.Visible := False;
      Exit;
    end;
    S := TLAShape(Sel[0]);
    CbObjLayer.Enabled := True;
    CbObjLayer.ItemIndex := EnsureRange(S.Layer, 0, LA_LAYER_COUNT - 1);
    PnlLayerSwatch.Color := LayerColor(S.Layer);
    B := Editor.SelectionBox;
    EdObjX.Enabled := True; EdObjY.Enabled := True;
    EdObjW.Enabled := True; EdObjH.Enabled := True; EdObjRot.Enabled := Sel.Count = 1;
    EdObjX.Value := B.X1; EdObjY.Value := B.Y1;
    EdObjW.Value := Max(0.1, B.X2 - B.X1); EdObjH.Value := Max(0.1, B.Y2 - B.Y1);
    if Sel.Count = 1 then
    begin
      EdObjRot.Value := S.Angle;
      LblDesignSel.Caption := Format('%s (C%.2d)', [SuiteTr(S.KindName), S.Layer]);
    end
    else
      LblDesignSel.Caption := Format('%d ' + SuiteTr('objetos'), [Sel.Count]);
    PnlTextBox.Visible := (Sel.Count = 1) and (S.Kind = laserart_model.skText);
    if PnlTextBox.Visible then
    begin
      if MemoText.Text <> S.Text then MemoText.Text := S.Text;
      CbFont.ItemIndex := CbFont.Items.IndexOf(S.FontName);
      ChkBold.Checked := S.Bold;
      ChkItalic.Checked := S.Italic;
    end;
  finally
    FUpdating := False;
  end;
end;

procedure TRouterArtForm.RefreshToolCombos;
var
  I, RIdx, FIdx, OIdx: Integer;
begin
  FUpdating := True;
  try
    RIdx := CbRoughTool.ItemIndex;
    FIdx := CbFinishTool.ItemIndex;
    OIdx := CbOpTool.ItemIndex;
    CbRoughTool.Items.Clear;
    CbFinishTool.Items.Clear;
    CbOpTool.Items.Clear;
    for I := 0 to High(FProj.Cam.Tools) do
    begin
      CbRoughTool.Items.Add(FProj.Cam.Tools[I].Name);
      CbFinishTool.Items.Add(FProj.Cam.Tools[I].Name);
      CbOpTool.Items.Add(FProj.Cam.Tools[I].Name);
    end;
    if (RIdx < 0) or (RIdx >= CbRoughTool.Items.Count) then
      RIdx := Max(0, FProj.Cam.ToolIndexByKind(tkEndMill));
    if (FIdx < 0) or (FIdx >= CbFinishTool.Items.Count) then
      FIdx := Max(0, FProj.Cam.ToolIndexByKind(tkBallNose));
    if (OIdx < 0) or (OIdx >= CbOpTool.Items.Count) then
      OIdx := Max(0, FProj.Cam.ToolIndexByKind(tkEndMill));
    if CbRoughTool.Items.Count > 0 then CbRoughTool.ItemIndex := RIdx;
    if CbFinishTool.Items.Count > 0 then CbFinishTool.ItemIndex := FIdx;
    if CbOpTool.Items.Count > 0 then CbOpTool.ItemIndex := OIdx;
  finally
    FUpdating := False;
  end;
end;

procedure TRouterArtForm.RefreshToolpathsUI;
var
  I: Integer;
  T: TMRToolpath;
  TN, TagStr: string;
begin
  FUpdating := True;
  try
    LbToolpaths.Items.Clear;
    for I := 0 to FProj.Cam.ToolpathCount - 1 do
    begin
      T := FProj.Cam.Toolpaths[I];
      if (T.Tool >= 0) and (T.Tool <= High(FProj.Cam.Tools)) then
        TN := FProj.Cam.Tools[T.Tool].Name
      else
        TN := SuiteTr('Sem ferramenta');
      if T.Dirty or (Length(T.Moves) = 0) then
        TagStr := ' [' + SuiteTr('desatualizado') + ']'
      else
        TagStr := '';
      LbToolpaths.Items.Add(Format('%s - %s%s', [T.Name, TN, TagStr]));
      LbToolpaths.Checked[I] := T.Enabled;
    end;
  finally
    FUpdating := False;
  end;
end;

procedure TRouterArtForm.RefreshRelCompsUI;
var
  I: Integer;
begin
  if LbRelComps = nil then Exit;
  LbRelComps.Items.Clear;
  for I := 0 to High(FProj.ReliefComps) do
    LbRelComps.Items.Add(Format('%s (%.1f mm)', [FProj.ReliefComps[I].Name, FProj.ReliefComps[I].HeightMm], InvariantFS));
end;

procedure TRouterArtForm.RefreshAll;
begin
  FProj.Drawing.BedW := FProj.Cam.Material.Width;
  FProj.Drawing.BedH := FProj.Cam.Material.Height;
  RefreshMaterialUI;
  RefreshDesignUI;
  RefreshToolCombos;
  RefreshToolpathsUI;
  RefreshRelCompsUI;
  UpdateTitle;
  Editor.Invalidate;
end;

procedure TRouterArtForm.MarkReliefDirty;
var
  I: Integer;
  T: TMRToolpath;
begin
  for I := 0 to FProj.Cam.ToolpathCount - 1 do
  begin
    T := FProj.Cam.Toolpaths[I];
    if T.Kind = tpRelief then
      T.Dirty := True;
  end;
  RefreshToolpathsUI;
end;

procedure TRouterArtForm.ApplyMaterialClick(Sender: TObject);
begin
  PushUndo;
  FProj.Cam.Material.Width := EdMatW.Value;
  FProj.Cam.Material.Height := EdMatH.Value;
  FProj.Cam.Material.Thickness := EdMatT.Value;
  FProj.Cam.Material.SafeZ := EdSafeZ.Value;
  FProj.Cam.Material.TravelZ := EdTravelZ.Value;
  FProj.Cam.Material.Visual := Max(0, CbWood.ItemIndex);
  FProj.Cam.Material.DatumXY := TMRDatumXY(EnsureRange(CbDatumXY.ItemIndex, 0, Ord(High(TMRDatumXY))));
  FProj.Cam.Material.DatumZ := TMRDatumZ(EnsureRange(CbDatumZ.ItemIndex, 0, 1));
  FProj.Drawing.BedW := FProj.Cam.Material.Width;
  FProj.Drawing.BedH := FProj.Cam.Material.Height;
  MarkReliefDirty;
  SetModified(True);
  Editor.ZoomFit;
  SetStatus(SuiteTr('Material atualizado; percursos marcados para recalculo.'));
end;

procedure TRouterArtForm.DrawToolClick(Sender: TObject);
const
  MapTools: array[0..7] of TLATool = (ltSelect, ltRect, ltEllipse, ltPolygon, ltStar, ltLine, ltPen, ltText);
begin
  Editor.Tool := MapTools[TControl(Sender).Tag];
  RefreshDesignUI;
end;

procedure TRouterArtForm.ImportFile(const FN: string);
var
  Ext: string;
  S: TLAShape;
  Imp: TMRImportResult;
  I, J: Integer;
  Bmp: TPicture;
begin
  if not FileExists(FN) then Exit;
  Ext := LowerCase(ExtractFileExt(FN));
  PushUndo;
  if Ext = '.svg' then
    ImportSVGFile(FProj.Drawing, FN, Editor.CurrentLayer)
  else if Ext = '.dxf' then
  begin
    Imp := MRImportFile(FN);
    for I := 0 to High(Imp.Paths) do
    begin
      if Length(Imp.Paths[I]) < 2 then Continue;
      S := TLAShape.Create(laserart_model.skPath);
      S.Layer := Editor.CurrentLayer;
      S.Name := ExtractFileName(FN);
      SetLength(S.Local, 1);
      S.Local[0].Closed := (I <= High(Imp.Closed)) and Imp.Closed[I];
      SetLength(S.Local[0].Pts, Length(Imp.Paths[I]));
      for J := 0 to High(Imp.Paths[I]) do
        S.Local[0].Pts[J] := LAPoint(Imp.Paths[I][J].X, Imp.Paths[I][J].Y);
      NormalizePaths(S.Local, S.LocalW, S.LocalH);
      S.LocalW := Max(0.01, S.LocalW); S.LocalH := Max(0.01, S.LocalH);
      S.W := S.LocalW; S.H := S.LocalH; S.X := 10; S.Y := 10;
      FProj.Drawing.Add(S);
    end;
  end
  else
  begin
    Bmp := TPicture.Create;
    try
      Bmp.LoadFromFile(FN);
      S := TLAShape.Create(laserart_model.skImage);
      S.Layer := Editor.CurrentLayer;
      S.Name := ExtractFileName(FN);
      S.ImageFile := FN;
      S.W := Min(FProj.Cam.Material.Width * 0.8, Max(20, Bmp.Width * 0.25));
      S.H := S.W * Max(1, Bmp.Height) / Max(1, Bmp.Width);
      S.X := Max(0, (FProj.Cam.Material.Width - S.W) / 2);
      S.Y := Max(0, (FProj.Cam.Material.Height - S.H) / 2);
      FProj.Drawing.Add(S);
      Editor.SelectShape(S);
    finally
      Bmp.Free;
    end;
  end;
  SetModified(True);
  RefreshDesignUI;
  Editor.Invalidate;
end;

procedure TRouterArtForm.ImportArtClick(Sender: TObject);
var
  D: TOpenDialog;
begin
  D := TOpenDialog.Create(Self);
  try
    D.Filter := SuiteTr('Arquivos compativeis') + '|*.svg;*.dxf;*.png;*.jpg;*.jpeg;*.bmp|' +
      SuiteTr('Todos os arquivos') + '|*.*';
    if D.Execute then ImportFile(D.FileName);
  finally
    D.Free;
  end;
end;

procedure TRouterArtForm.DeleteObjClick(Sender: TObject);
begin
  if Editor.Selection.Count = 0 then Exit;
  Editor.DeleteSelection;
  MarkReliefDirty;
  SetModified(True);
  RefreshDesignUI;
end;

procedure TRouterArtForm.CenterObjClick(Sender: TObject);
var
  B: TLABox;
  DX, DY: Double;
begin
  if Editor.Selection.Count = 0 then Exit;
  B := Editor.SelectionBox;
  if not B.Valid then Exit;
  DX := FProj.Cam.Material.Width / 2 - (B.X1 + B.X2) / 2;
  DY := FProj.Cam.Material.Height / 2 - (B.Y1 + B.Y2) / 2;
  Editor.MoveSelection(DX, DY);
end;

procedure TRouterArtForm.ObjLayerChange(Sender: TObject);
begin
  if FUpdating or (Editor.Selection.Count = 0) or (CbObjLayer.ItemIndex < 0) then Exit;
  Editor.SetSelectionLayer(CbObjLayer.ItemIndex);
  Editor.CurrentLayer := CbObjLayer.ItemIndex;
  RefreshDesignUI;
end;

procedure TRouterArtForm.ObjPropChange(Sender: TObject);
begin
  if FUpdating or (Editor.Selection.Count = 0) then Exit;
  PushUndo;
  if Sender = EdObjRot then
    Editor.SetSelectionAngle(EdObjRot.Value)
  else
    Editor.SetSelectionBounds(EdObjX.Value, EdObjY.Value, EdObjW.Value, EdObjH.Value);
  MarkReliefDirty;
  RefreshDesignUI;
end;

procedure TRouterArtForm.ObjTextChange(Sender: TObject);
var
  S: TLAShape;
begin
  if FUpdating or (Editor.Selection.Count <> 1) then Exit;
  S := TLAShape(Editor.Selection[0]);
  if S.Kind <> laserart_model.skText then Exit;
  PushUndo;
  S.Text := MemoText.Text;
  if CbFont.ItemIndex >= 0 then S.FontName := CbFont.Text;
  S.Bold := ChkBold.Checked;
  S.Italic := ChkItalic.Checked;
  RebuildTextShape(S);
  SetModified(True);
  Editor.Invalidate;
end;

procedure TRouterArtForm.ReliefPresetChange(Sender: TObject);
var
  P: TRAReliefParams;
begin
  if FUpdating then Exit;
  if CbReliefPreset.ItemIndex = 1 then P := RADefaultReliefParams(rpPhoto)
  else P := RADefaultReliefParams(rpHeightmap);
  FUpdating := True;
  try
    EdRelSmooth.Value := P.SmoothMm;
    EdRelBorder.Value := P.BorderFadeMm;
    EdRelGamma.Value := P.Gamma;
    ChkRelAuto.Checked := P.AutoLevels;
  finally
    FUpdating := False;
  end;
end;

function TRouterArtForm.SelectedOrFirstImage: TLAShape;
var
  I: Integer;
begin
  Result := nil;
  if (Editor.Selection.Count > 0) and (TLAShape(Editor.Selection[0]).Kind = laserart_model.skImage) then
    Exit(TLAShape(Editor.Selection[0]));
  for I := 0 to FProj.Drawing.Count - 1 do
    if FProj.Drawing.Shape(I).Kind = laserart_model.skImage then
      Exit(FProj.Drawing.Shape(I));
end;

function TRouterArtForm.FindReliefToolpath(AMode: TRAReliefCamMode): TMRToolpath;
var
  Id: Integer;
begin
  if AMode = rcmRoughing then Id := FRoughId else Id := FFinishId;
  Result := FProj.Cam.ToolpathById(Id);
  if (Result <> nil) and (Result.Kind = tpRelief) then Exit;
  Result := TMRToolpath.Create(tpRelief);
  if AMode = rcmRoughing then
  begin
    Result.Name := SuiteTr('Desbaste do relevo');
    Result.Tool := Max(0, CbRoughTool.ItemIndex);
  end
  else
  begin
    Result.Name := SuiteTr('Acabamento do relevo');
    Result.Tool := Max(0, CbFinishTool.ItemIndex);
  end;
  Result.Depth := Max(0.2, FHeightMap.DepthMm);
  FProj.Cam.AddToolpath(Result);
  if AMode = rcmRoughing then FRoughId := Result.Id else FFinishId := Result.Id;
end;

procedure TRouterArtForm.RenderReliefPreview;
var
  Img: TLAShape;
begin
  Img := SelectedOrFirstImage;
  if (Img <> nil) and FileExists(Img.ImageFile) then
  begin
    try
      ImgOriginal.Picture.LoadFromFile(Img.ImageFile);
    except
    end;
  end
  else
    ImgOriginal.Picture.Clear;
  if (FHeightMap.Cols > 0) and (FHeightMap.Rows > 0) then
    HeightMapToPreview(FHeightMap, ImgRelief)
  else
    ImgRelief.Picture.Clear;
end;

procedure TRouterArtForm.AddRelCompClick(Sender: TObject);
var
  S: TLAShape;
  N: Integer;
  WP: TLAPaths;
begin
  if (Editor.Selection.Count = 0) or (TLAShape(Editor.Selection[0]).Kind = laserart_model.skImage) then
  begin
    MessageDlg(SuiteTr('Relevo'), SuiteTr('Selecione uma figura ou texto fechado no desenho.'), mtInformation, [mbOK], 0);
    Exit;
  end;
  S := TLAShape(Editor.Selection[0]);
  WP := ShapeWorldPaths(S);
  N := Length(FProj.ReliefComps);
  SetLength(FProj.ReliefComps, N + 1);
  FProj.ReliefComps[N].Name := IfThen(S.Name <> '', S.Name, S.KindName);
  FProj.ReliefComps[N].Profile := TRAReliefProfile(EnsureRange(CbCompProfile.ItemIndex, 0, 2));
  FProj.ReliefComps[N].Combine := TRAReliefCombine(EnsureRange(CbCompCombine.ItemIndex, 0, 3));
  FProj.ReliefComps[N].HeightMm := EdCompH.Value;
  FProj.ReliefComps[N].BaseMm := EdCompBase.Value;
  FProj.ReliefComps[N].AngleDeg := 45.0;
  FProj.ReliefComps[N].Paths := WP;
  LbRelComps.Items.Add(Format('%s (%s, %.1f mm)', [FProj.ReliefComps[N].Name, CbCompProfile.Text, EdCompH.Value], InvariantFS));
  SetModified(True);
end;

procedure TRouterArtForm.DelRelCompClick(Sender: TObject);
var
  Idx, I: Integer;
begin
  Idx := LbRelComps.ItemIndex;
  if (Idx < 0) or (Idx >= Length(FProj.ReliefComps)) then Exit;
  for I := Idx to High(FProj.ReliefComps) - 1 do
    FProj.ReliefComps[I] := FProj.ReliefComps[I + 1];
  SetLength(FProj.ReliefComps, Length(FProj.ReliefComps) - 1);
  LbRelComps.Items.Delete(Idx);
  SetModified(True);
end;

procedure TRouterArtForm.MakeReliefClick(Sender: TObject);
var
  Img: TLAShape;
  Params: TRAReliefParams;
  TR, TF: TMRToolpath;
begin
  Img := SelectedOrFirstImage;
  if (Img = nil) and (Length(FProj.ReliefComps) = 0) then
  begin
    MessageDlg(SuiteTr('Relevo'), SuiteTr('Importe ou selecione uma imagem primeiro.'), mtInformation, [mbOK], 0);
    Exit;
  end;
  Params := RADefaultReliefParams(TRAReliefPreset(EnsureRange(CbReliefPreset.ItemIndex, 0, 1)));
  Params.DepthMm := EdRelDepth.Value;
  Params.MinBaseMm := EdRelBase.Value;
  Params.CellSizeMm := EdRelCell.Value;
  Params.SmoothMm := EdRelSmooth.Value;
  Params.BorderFadeMm := EdRelBorder.Value;
  Params.Gamma := EdRelGamma.Value;
  Params.Brightness := EdRelBright.Value;
  Params.Contrast := EdRelContrast.Value;
  Params.AutoLevels := ChkRelAuto.Checked;
  Params.Invert := ChkRelInvert.Checked;
  Params.BackgroundMode := TRABackgroundMode(EnsureRange(CbRelBg.ItemIndex, 0, 2));
  Params.BackgroundThreshold := EdRelThresh.Value;

  try
    if Img <> nil then
    begin
      FHeightMap.BuildFromImage(Img.ImageFile, Img.X, Img.Y, Img.W, Img.H,
        FProj.Cam.Material.Thickness, Params);
      FReliefImageFile := Img.ImageFile;
    end
    else
      FHeightMap.InitBlank(0, 0, FProj.Cam.Material.Width, FProj.Cam.Material.Height, Params.CellSizeMm);
    if Length(FProj.ReliefComps) > 0 then
      FHeightMap.ApplyComponents(FProj.ReliefComps, FProj.Cam.Material.Thickness, Params.MinBaseMm);
    TR := FindReliefToolpath(rcmRoughing);
    TR.Depth := Max(0.2, FHeightMap.DepthMm);
    TR.Dirty := True;
    TF := FindReliefToolpath(rcmFinishing);
    TF.Depth := Max(0.2, FHeightMap.DepthMm);
    TF.Dirty := True;
    RenderReliefPreview;
    RefreshToolpathsUI;
    SetModified(True);
    if FHeightMap.Warning <> '' then
      LblReliefStatus.Caption := FHeightMap.Warning
    else
      LblReliefStatus.Caption := Format(SuiteTr('Relevo gerado: %d x %d celulas (%.2f mm).'),
        [FHeightMap.Cols, FHeightMap.Rows, FHeightMap.CellSize], InvariantFS);
    SetStatus(LblReliefStatus.Caption);
  except
    on E: Exception do
    begin
      LblReliefStatus.Caption := E.Message;
      MessageDlg(SuiteTr('Erro no relevo'), E.Message, mtError, [mbOK], 0);
    end;
  end;
end;

procedure TRouterArtForm.ToolChoiceChange(Sender: TObject);
var
  TR, TF: TMRToolpath;
begin
  if FUpdating then Exit;
  TR := FProj.Cam.ToolpathById(FRoughId);
  if TR <> nil then
  begin
    TR.Tool := Max(0, CbRoughTool.ItemIndex);
    TR.Dirty := True;
  end;
  TF := FProj.Cam.ToolpathById(FFinishId);
  if TF <> nil then
  begin
    TF.Tool := Max(0, CbFinishTool.ItemIndex);
    TF.Dirty := True;
  end;
  RefreshToolpathsUI;
end;

procedure TRouterArtForm.PathCheckClick(Sender: TObject);
var
  I: Integer;
begin
  if FUpdating then Exit;
  for I := 0 to Min(LbToolpaths.Items.Count, FProj.Cam.ToolpathCount) - 1 do
    FProj.Cam.Toolpaths[I].Enabled := LbToolpaths.Checked[I];
  SetModified(True);
end;

procedure TRouterArtForm.CancelCalcClick(Sender: TObject);
begin
  FCancelCalc := True;
end;

procedure TRouterArtForm.AddOpClick(Sender: TObject);
var
  LayerIdx, ToolIdx: Integer;
  T, ClearT: TMRToolpath;
  K: TMRToolpathKind;
  Side: TMRProfileSide;
begin
  if Editor.Selection.Count > 0 then
    LayerIdx := TLAShape(Editor.Selection[0]).Layer
  else
    LayerIdx := Editor.CurrentLayer;
  ToolIdx := Max(0, CbOpTool.ItemIndex);
  Side := psOutside;
  case CbOpKind.ItemIndex of
    0: begin K := tpProfile; Side := psOutside; end;
    1: begin K := tpProfile; Side := psInside; end;
    2: begin K := tpProfile; Side := psOn; end;
    3: K := tpPocket;
    4: K := tpVCarve;
    5: K := tpEngrave;
  else
    K := tpDrill;
  end;
  T := TMRToolpath.Create(K);
  T.Name := Format('%s (C%.2d)', [CbOpKind.Text, LayerIdx]);
  T.Tool := ToolIdx;
  T.Depth := EdOpDepth.Value;
  T.Side := Side;
  if K = tpProfile then
  begin
    T.Tabs := EdOpTabs.Value;
    T.TabWidth := 4.0;
    T.TabHeight := Min(2.0, T.Depth * 0.5);
  end;
  FProj.Cam.AddToolpath(T);
  FProj.AddOp(LayerIdx, T.Id);
  if (K = tpVCarve) and ChkVCarveClear.Checked then
  begin
    ClearT := TMRToolpath.Create(tpPocket);
    ClearT.Name := Format('%s - %s (C%.2d)', [SuiteTr('Limpar fundo'), CbOpKind.Text, LayerIdx]);
    ClearT.Tool := Max(0, FProj.Cam.ToolIndexByKind(tkEndMill));
    ClearT.Depth := T.Depth;
    ClearT.VCarveOf := T.Id;
    FProj.Cam.AddToolpath(ClearT);
    FProj.AddOp(LayerIdx, ClearT.Id);
  end;
  FProj.SortToolpathsForOutput;
  RefreshToolpathsUI;
  SetModified(True);
end;

procedure TRouterArtForm.DelOpClick(Sender: TObject);
var
  Idx, OpIdx, Id: Integer;
begin
  Idx := LbToolpaths.ItemIndex;
  if (Idx < 0) or (Idx >= FProj.Cam.ToolpathCount) then Exit;
  Id := FProj.Cam.Toolpaths[Idx].Id;
  OpIdx := FProj.FindOpByToolpath(Id);
  if OpIdx >= 0 then FProj.RemoveOp(OpIdx);
  FProj.Cam.DeleteToolpath(Idx);
  RefreshToolpathsUI;
  SetModified(True);
end;

procedure TRouterArtForm.CalcPathsClick(Sender: TObject);
var
  TR, TF: TMRToolpath;
  Opts: TRAReliefCamOptions;
  EstR, EstF: TRAReliefEstimate;
  Errs: TStringList;
  HasRelief: Boolean;
begin
  if FCalculating then Exit;
  HasRelief := (FHeightMap.Cols > 0) and (FHeightMap.Rows > 0);
  if (not HasRelief) and (FProj.OpCount = 0) then
  begin
    MessageDlg(SuiteTr('Percursos'), SuiteTr('Transforme uma imagem em relevo ou adicione uma operacao primeiro.'),
      mtInformation, [mbOK], 0);
    Exit;
  end;
  FCalculating := True;
  FCancelCalc := False;
  BtnCalcPaths.Enabled := False;
  BtnCancelCalc.Enabled := True;
  PbCalc.Position := 10;
  Application.ProcessMessages;
  try
    try
      EstR := Default(TRAReliefEstimate);
      EstF := Default(TRAReliefEstimate);
      if HasRelief then
      begin
        TR := FindReliefToolpath(rcmRoughing);
        TR.Tool := Max(0, CbRoughTool.ItemIndex);
        if TR.Enabled then
        begin
          Opts := RADefaultReliefCamOptions(rcmRoughing);
          Opts.AllowanceMm := EdRoughAllow.Value;
          Opts.StepOverPct := EdRoughStep.Value;
          EstR := RAGenerateReliefToolpath(FProj.Cam, FHeightMap, TR, Opts);
        end;
        PbCalc.Position := 40;
        Application.ProcessMessages;
        if FCancelCalc then
        begin
          MarkReliefDirty;
          SetStatus(SuiteTr('Calculo cancelado.'));
          Exit;
        end;

        TF := FindReliefToolpath(rcmFinishing);
        TF.Tool := Max(0, CbFinishTool.ItemIndex);
        if TF.Enabled then
        begin
          Opts := RADefaultReliefCamOptions(rcmFinishing);
          Opts.StepOverPct := EdFinStep.Value;
          if CbScanDir.ItemIndex = 1 then Opts.ScanDir := rsdY else Opts.ScanDir := rsdX;
          EstF := RAGenerateReliefToolpath(FProj.Cam, FHeightMap, TF, Opts);
        end;
      end;

      PbCalc.Position := 75;
      Application.ProcessMessages;
      FProj.SyncShapes;
      FProj.SortToolpathsForOutput;
      Errs := TStringList.Create;
      try
        if MRGenerateAll(FProj.Cam, Errs) > 0 then
          raise Exception.Create(Errs[0]);
      finally
        Errs.Free;
      end;

      PbCalc.Position := 100;
      LblCalcInfo.Caption := Format(SuiteTr('Tempo estimado: %s  |  Tamanho aprox.: %d KB'),
        [MRFormatTime(EstR.EstimatedSeconds + EstF.EstimatedSeconds),
         (EstR.EstimatedBytes + EstF.EstimatedBytes) div 1024]);
      RefreshToolpathsUI;
      SetModified(True);
      SetStatus(SuiteTr('Percursos calculados.'));
    except
      on E: Exception do
        MessageDlg(SuiteTr('Erro ao calcular'), E.Message, mtError, [mbOK], 0);
    end;
  finally
    FCalculating := False;
    BtnCalcPaths.Enabled := True;
    BtnCancelCalc.Enabled := False;
  end;
end;

procedure TRouterArtForm.RenderStockPreview;
var
  Pix: TMRPixels;
  W, H: Integer;
begin
  if (FStock.Cols <= 0) or (FStock.Rows <= 0) then Exit;
  W := 640;
  H := Max(80, Round(W * FProj.Cam.Material.Height / Max(1, FProj.Cam.Material.Width)));
  if H > 480 then
  begin
    H := 480;
    W := Max(80, Round(H * FProj.Cam.Material.Width / Max(1, FProj.Cam.Material.Height)));
  end;
  Pix := FStock.Render(W, H, FProj.Cam.Material.Visual);
  PixelsToImage(Pix, W, H, ImgSim);
end;

procedure TRouterArtForm.SimulateClick(Sender: TObject);
var
  I: Integer;
  T: TMRToolpath;
begin
  FStock.Init(FProj.Cam.Material);
  for I := 0 to FProj.Cam.ToolpathCount - 1 do
  begin
    T := FProj.Cam.Toolpaths[I];
    if T.Enabled and not T.Dirty and (Length(T.Moves) > 0) and
       (T.Tool >= 0) and (T.Tool <= High(FProj.Cam.Tools)) then
      FStock.Apply(T.Moves, FProj.Cam.Tools[T.Tool]);
  end;
  RenderStockPreview;
  if FStock.BelowBase > 0 then
    LblSimWarn.Caption := Format(SuiteTr('Atencao: %d celula(s) cortam abaixo da base do material!'), [FStock.BelowBase])
  else
    LblSimSummary.Caption := Format(SuiteTr('Volume removido: %.1f mm3'), [FStock.RemovedVolume], InvariantFS);
  if FStock.BelowBase > 0 then
    LblSimSummary.Caption := LblSimWarn.Caption
  else
    LblSimWarn.Caption := '';
  SetStatus(SuiteTr('Simulacao concluida.'));
end;

function TRouterArtForm.ValidateOutputs(out EstMsg: string): Boolean;
var
  Progs: TMRPrograms;
  I: Integer;
  Pr: TMRProgram;
begin
  Result := False;
  EstMsg := '';
  MemoOutLog.Clear;
  try
    Progs := FProj.BuildPrograms(ChkSingleFile.Checked);
    try
      EstMsg := Format(SuiteTr('%d programa(s), tempo %s'), [Progs.Count, MRFormatTime(Progs.TotalSeconds)]);
      MemoOutLog.Lines.Add(EstMsg);
      for I := 0 to Progs.Count - 1 do
      begin
        Pr := Progs.Item(I);
        MemoOutLog.Lines.Add(Format('%d) %s (%s)', [I + 1, Pr.Title, MRFormatTime(Pr.Seconds)]));
      end;
      StateBadge.Caption := SuiteTr('Trabalho valido');
      StateBadge.DotColor := clSuiteSuccess;
      Result := True;
    finally
      Progs.Free;
    end;
  except
    on E: Exception do
    begin
      EstMsg := E.Message;
      MemoOutLog.Lines.Add(E.Message);
      StateBadge.Caption := SuiteTr('Corrigir antes de gerar');
      StateBadge.DotColor := clSuiteDanger;
    end;
  end;
end;

procedure TRouterArtForm.ValidateClick(Sender: TObject);
var
  Msg: string;
begin
  GoToStep(5);
  ValidateOutputs(Msg);
  SetStatus(Msg);
end;

function TRouterArtForm.SaveGCodeToFolder(const Folder: string): TStringList;
var
  Progs: TMRPrograms;
begin
  Progs := FProj.BuildPrograms(ChkSingleFile.Checked);
  try
    Result := FProj.SavePrograms(Progs, Folder, IfThen(FProj.Name <> '', FProj.Name, 'routerart'));
  finally
    Progs.Free;
  end;
  if Result.Count > 0 then
  begin
    FExportedFile := ExpandFileName(Result[0]);
    BtnSendMultiCNC.Enabled := True;
    MemoOutLog.Lines.AddStrings(Result);
  end;
end;

procedure TRouterArtForm.SaveGCodeClick(Sender: TObject);
var
  D: TSelectDirectoryDialog;
  Files: TStringList;
  Msg: string;
begin
  GoToStep(5);
  if not ValidateOutputs(Msg) then
  begin
    MessageDlg(SuiteTr('Validacao'), Msg, mtError, [mbOK], 0);
    Exit;
  end;
  D := TSelectDirectoryDialog.Create(Self);
  try
    D.Title := SuiteTr('Pasta para os programas G-code');
    if FProj.FileName <> '' then D.InitialDir := ExtractFilePath(FProj.FileName);
    if not D.Execute then Exit;
    try
      Files := SaveGCodeToFolder(D.FileName);
      Files.Free;
      SetStatus(SuiteTr('G-code salvo com sucesso.'));
    except
      on E: Exception do
        MessageDlg(SuiteTr('Erro ao salvar'), E.Message, mtError, [mbOK], 0);
    end;
  finally
    D.Free;
  end;
end;

procedure TRouterArtForm.SendMakeRouterClick(Sender: TObject);
var
  Reg: TSuiteRegistry;
  Root, Err, Cand, TargetRart: string;
  C: TSuiteContext;
  I: Integer;
begin
  if FProj.FileName = '' then
  begin
    SaveClick(nil);
    if FProj.FileName = '' then Exit;
  end
  else if FProj.Modified then
    FProj.SaveToFile(FProj.FileName);
  TargetRart := ExpandFileName(FProj.FileName);
  Reg := TSuiteRegistry.Create;
  try
    try
      C := ReadSuiteContext;
      Root := ExtractFilePath(ParamStr(0));
      Cand := Root;
      for I := 0 to 5 do
      begin
        if DirectoryExists(IncludeTrailingPathDelimiter(Cand) + 'multisuite') then
        begin
          Root := Cand; Break;
        end;
        Cand := ExtractFileDir(ExcludeTrailingPathDelimiter(Cand));
      end;
      if not TSuiteLauncher.LaunchArtifact(Reg.Tool(Reg.Find(stiMakeRouter)), Root,
        C.ProjectRoot, TargetRart, Err) then
        raise Exception.Create(Err);
      SetStatus(SuiteTr('Arte aberta no MakeRouter para calculo de rotas.'));
    except
      on E: Exception do
        MessageDlg(SuiteTr('MakeRouter'), E.Message, mtError, [mbOK], 0);
    end;
  finally
    Reg.Free;
  end;
end;

procedure TRouterArtForm.SendMultiCNCClick(Sender: TObject);
var
  Reg: TSuiteRegistry;
  Root, Err, Cand: string;
  C: TSuiteContext;
  I: Integer;
begin
  if (FExportedFile = '') or not FileExists(FExportedFile) then Exit;
  Reg := TSuiteRegistry.Create;
  try
    try
      C := ReadSuiteContext;
      Root := ExtractFilePath(ParamStr(0));
      Cand := Root;
      for I := 0 to 5 do
      begin
        if DirectoryExists(IncludeTrailingPathDelimiter(Cand) + 'multisuite') then
        begin
          Root := Cand; Break;
        end;
        Cand := ExtractFileDir(ExcludeTrailingPathDelimiter(Cand));
      end;
      if not TSuiteLauncher.LaunchArtifact(Reg.Tool(Reg.Find(stiMultiCNC)), Root,
        C.ProjectRoot, FExportedFile, Err) then
        raise Exception.Create(Err);
      SetStatus(SuiteTr('Programa aberto no MultiCNC.'));
    except
      on E: Exception do
        MessageDlg(SuiteTr('MultiCNC'), E.Message, mtError, [mbOK], 0);
    end;
  finally
    Reg.Free;
  end;
end;

function TRouterArtForm.ConfirmDiscard: Boolean;
begin
  Result := True;
  if not FModified then Exit;
  case MessageDlg('RouterArt', SuiteTr('Salvar as alteracoes antes de sair?'),
    mtConfirmation, [mbYes, mbNo, mbCancel], 0) of
    mrYes:
      begin
        SaveClick(nil);
        Result := not FModified;
      end;
    mrNo: Result := True;
  else
    Result := False;
  end;
end;

procedure TRouterArtForm.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  CanClose := ConfirmDiscard;
end;

procedure TRouterArtForm.NewClick(Sender: TObject);
begin
  if not ConfirmDiscard then Exit;
  FProj.Clear;
  FHeightMap.Clear;
  FStock.Reset;
  FUndo.Clear; FRedo.Clear;
  FRoughId := 0; FFinishId := 0;
  FExportedFile := '';
  BtnSendMultiCNC.Enabled := False;
  Editor.DocumentReplaced;
  Editor.ZoomFit;
  SetModified(False);
  RefreshAll;
end;

procedure TRouterArtForm.OpenFile(const FN: string);
var
  Ext: string;
begin
  Ext := LowerCase(ExtractFileExt(FN));
  if (Ext = RA_FILE_EXT) or (Ext = '.lart') then
  begin
    try
      FProj.LoadFromFile(FN);
      Editor.Document := FProj.Drawing;
      Editor.ZoomFit;
      SetModified(False);
      RefreshAll;
    except
      on E: Exception do
        MessageDlg(SuiteTr('Abrir'), E.Message, mtError, [mbOK], 0);
    end;
  end
  else
    ImportFile(FN);
end;

procedure TRouterArtForm.OpenClick(Sender: TObject);
var
  D: TOpenDialog;
begin
  if not ConfirmDiscard then Exit;
  D := TOpenDialog.Create(Self);
  try
    D.Filter := 'RouterArt (*.rart)|*.rart|LaserArt (*.lart)|*.lart';
    if D.Execute then OpenFile(D.FileName);
  finally
    D.Free;
  end;
end;

procedure TRouterArtForm.SaveClick(Sender: TObject);
var
  D: TSaveDialog;
begin
  D := TSaveDialog.Create(Self);
  try
    D.Filter := 'RouterArt (*.rart)|*.rart';
    D.DefaultExt := 'rart';
    D.Options := D.Options + [ofOverwritePrompt];
    if FProj.FileName <> '' then D.FileName := FProj.FileName;
    if D.Execute then
    begin
      FProj.SaveToFile(D.FileName);
      SetModified(False);
      SetStatus(SuiteTr('Projeto salvo.'));
    end;
  finally
    D.Free;
  end;
end;

procedure TRouterArtForm.EditorBeforeChange(Sender: TObject);
begin
  if not FInternal then PushUndo;
end;

procedure TRouterArtForm.EditorChange(Sender: TObject);
begin
  SetModified(True);
  MarkReliefDirty;
end;

procedure TRouterArtForm.EditorSelection(Sender: TObject);
begin
  RefreshDesignUI;
end;

procedure TRouterArtForm.EditorCursor(Sender: TObject; X, Y: Double);
begin
  CoordsLbl.Caption := Format('X %.2f  Y %.2f mm', [X, Y], InvariantFS);
end;

end.
