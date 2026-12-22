unit makepcb_view3d;

{ Vista 3D da placa: controle que desenha a cena de makepcb_board3d com o
  renderizador por software do MultiCAD, e a janela "Vista 3D da placa"
  usada pelo MakePCB e pelo LaserPCB.

  Mouse: arrastar com o botao esquerdo gira; botao direito ou do meio (ou
  Shift + esquerdo) desloca; roda aproxima/afasta no ponto do cursor;
  duplo clique enquadra a placa. Durante o arraste o quadro e desenhado
  em meia resolucao para ficar fluido. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Types, Controls, Graphics, GraphType, IntfGraphics, LCLType,
  Forms, StdCtrls, ExtCtrls, Dialogs,
  multicad_types, multicad_mesh, multicad_camera, multicad_softrender,
  makepcb_model, makepcb_board3d;

type
  TMPBoard3DView = class(TCustomControl)
  private
    FScene: TMPBoard3DScene;
    FCaches: array of TCadMeshCache;
    FCam: TCadCamera;
    FRaster: TCadRaster;
    FBmp: TBitmap;
    FImg: TLazIntfImage;
    FDirty: Boolean;
    FDragMode: Integer;      { 0 nada, 1 girar, 2 deslocar }
    FLast: TPoint;
    FFactor: Integer;
    FShowSilk: Boolean;
    procedure FreeCaches;
    procedure RenderFrame(AFactor: Integer);
    procedure Blit;
    procedure SetShowSilk(AValue: Boolean);
    function GetPerspective: Boolean;
    procedure SetPerspective(AValue: Boolean);
  protected
    procedure Paint; override;
    procedure Resize; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
    procedure DblClick; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure LoadDocument(Doc: TMPDocument; Finish: TMPBoardFinish);
    { vista inicial: de frente e de cima, como uma foto da placa na bancada }
    procedure HomeView;
    procedure StdView(V: TCadStdView);
    procedure FitView;
    procedure ZoomBy(Factor: Double);
    procedure Redraw;
    { quadro na resolucao da tela, para salvar como imagem }
    procedure RenderTo(B: TBitmap);
    property Camera: TCadCamera read FCam;
    property Scene: TMPBoard3DScene read FScene;
    property ShowSilk: Boolean read FShowSilk write SetShowSilk;
    property Perspective: Boolean read GetPerspective write SetPerspective;
  end;

  TMPBoard3DForm = class(TForm)
  private
    FDoc: TMPDocument;
    FView: TMPBoard3DView;
    FFinish: TComboBox;
    FInfo: TLabel;
    procedure ViewClick(Sender: TObject);
    procedure FinishChange(Sender: TObject);
    procedure SilkClick(Sender: TObject);
    procedure PerspClick(Sender: TObject);
    procedure SaveClick(Sender: TObject);
    procedure ExportClick(Sender: TObject);
    procedure CloseClick(Sender: TObject);
    procedure FormKey(Sender: TObject; var Key: Word; Shift: TShiftState);
  public
    { Doc continua sendo do chamador; a janela so le }
    constructor CreateFor(AOwner: TComponent; Doc: TMPDocument; const ASubtitle: string;
      AFinish: TMPBoardFinish = bfGreen);
    property View: TMPBoard3DView read FView;
  end;

{ abre a janela modal da vista 3D }
procedure MPShowBoard3D(AOwner: TComponent; Doc: TMPDocument; const ASubtitle: string;
  AFinish: TMPBoardFinish = bfGreen);

{ pergunta formato e nome e grava o modelo 3D; devolve o arquivo ou vazio }
function MPExport3DDialog(AOwner: TComponent; Doc: TMPDocument; AFinish: TMPBoardFinish): string;

implementation

uses multisuite_controls, multisuite_icons, multisuite_i18n, makepcb_export3d;

function MPExport3DDialog(AOwner: TComponent; Doc: TMPDocument; AFinish: TMPBoardFinish): string;
var
  D: TSaveDialog;
  F, Fmt: TMP3DFormat;
  M: TMP3DModel;
  FN, Old: string;
begin
  Result := '';
  D := TSaveDialog.Create(AOwner);
  try
    D.Title := SuiteTr('Exportar modelo 3D');
    for F := Low(F) to High(F) do
      D.Filter := D.Filter + SuiteTr(MP_3D_NAMES[F]) + '|*' + MP_3D_EXT[F] + '|';
    D.Filter := Copy(D.Filter, 1, Length(D.Filter) - 1);
    D.FilterIndex := 1;
    D.FileName := ChangeFileExt(ExtractFileName(Doc.Name), '');
    if D.FileName = '' then D.FileName := 'placa';
    D.Options := D.Options + [ofOverwritePrompt, ofPathMustExist];
    if not D.Execute then Exit;
    FN := D.FileName;
    { a extensao digitada vale mais que o tipo escolhido na lista }
    Fmt := TMP3DFormat(EnsureRange(D.FilterIndex - 1, 0, Ord(High(TMP3DFormat))));
    for F := Low(F) to High(F) do if SameText(ExtractFileExt(FN), MP_3D_EXT[F]) then Fmt := F;
    if not SameText(ExtractFileExt(FN), MP_3D_EXT[Fmt]) then FN := FN + MP_3D_EXT[Fmt];
    { nomes que a janela de salvar nao chegou a perguntar }
    Old := '';
    if (FN <> D.FileName) and FileExists(FN) then Old := FN;
    if (Fmt = m3MultiCAD) and FileExists(MP3DSideStep(FN)) then Old := MP3DSideStep(FN);
    if (Old <> '') and (MessageDlg(SuiteTr('Exportar modelo 3D'), Format(SuiteTr('Substituir %s?'), [ExtractFileName(Old)]),
      mtConfirmation, [mbYes, mbNo], 0) <> mrYes) then Exit;
    Screen.Cursor := crHourGlass;
    try
      M := TMP3DModel.Create(Doc, AFinish);
      try
        M.SaveTo(FN, Fmt);
      finally
        M.Free;
      end;
    finally
      Screen.Cursor := crDefault;
    end;
    Result := FN;
    if Fmt = m3MultiCAD then
      MessageDlg(SuiteTr('Exportar modelo 3D'), Format(SuiteTr('Mantenha juntos na mesma pasta: %s e %s.'),
        [ExtractFileName(FN), ExtractFileName(MP3DSideStep(FN))]), mtInformation, [mbOK], 0);
  finally
    D.Free;
  end;
end;

{ ---------------- controle ---------------- }

constructor TMPBoard3DView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FScene := TMPBoard3DScene.Create;
  FCam := TCadCamera.Create;
  FRaster := TCadRaster.Create;
  FRaster.Style := dsShaded;
  FRaster.Background1 := $8A95A5;
  FRaster.Background2 := $EEF1F5;
  FBmp := TBitmap.Create;
  FFactor := 1;
  FShowSilk := True;
  FDirty := True;
  DoubleBuffered := True;
  Color := clBlack;
  TabStop := True;
end;

destructor TMPBoard3DView.Destroy;
begin
  FreeCaches;
  FImg.Free;
  FBmp.Free;
  FRaster.Free;
  FCam.Free;
  FScene.Free;
  inherited Destroy;
end;

procedure TMPBoard3DView.FreeCaches;
var
  I: Integer;
begin
  for I := 0 to High(FCaches) do FCaches[I].Free;
  FCaches := nil;
end;

procedure TMPBoard3DView.LoadDocument(Doc: TMPDocument; Finish: TMPBoardFinish);
var
  I: Integer;
begin
  FreeCaches;
  FScene.Build(Doc, Finish);
  SetLength(FCaches, FScene.PartCount);
  for I := 0 to FScene.PartCount - 1 do
    FCaches[I] := TCadMeshCache.Create(FScene.Part(I).Mesh);
  Redraw;
end;

procedure TMPBoard3DView.HomeView;
begin
  FCam.SetViewport(Max(1, ClientWidth), Max(1, ClientHeight));
  FCam.SetOrientation(VNorm(V3(-0.35, 0.95, 0.85)), V3(0, 1, 0));
  FitView;
end;

procedure TMPBoard3DView.StdView(V: TCadStdView);
begin
  FCam.SetViewport(Max(1, ClientWidth), Max(1, ClientHeight));
  FCam.StdView(V);
  FitView;
end;

procedure TMPBoard3DView.FitView;
begin
  FCam.SetViewport(Max(1, ClientWidth), Max(1, ClientHeight));
  if not FScene.Bounds.Empty then FCam.Fit(FScene.Bounds);
  Redraw;
end;

procedure TMPBoard3DView.ZoomBy(Factor: Double);
begin
  FCam.SetViewport(Max(1, ClientWidth), Max(1, ClientHeight));
  FCam.ZoomAt(Factor, ClientWidth / 2, ClientHeight / 2);
  Redraw;
end;

procedure TMPBoard3DView.Redraw;
begin
  FDirty := True;
  Invalidate;
end;

procedure TMPBoard3DView.SetShowSilk(AValue: Boolean);
begin
  if FShowSilk = AValue then Exit;
  FShowSilk := AValue;
  Redraw;
end;

function TMPBoard3DView.GetPerspective: Boolean;
begin
  Result := FCam.Perspective;
end;

procedure TMPBoard3DView.SetPerspective(AValue: Boolean);
begin
  FCam.Perspective := AValue;
  Redraw;
end;

procedure TMPBoard3DView.RenderFrame(AFactor: Integer);
var
  I: Integer;
  Opt: TCadDrawOptions;
  SavedScale: Double;
begin
  AFactor := Max(1, AFactor);
  SavedScale := FCam.Scale;
  FRaster.SetSize(Max(1, ClientWidth div AFactor), Max(1, ClientHeight div AFactor));
  FCam.SetViewport(FRaster.Width, FRaster.Height);
  FCam.Scale := SavedScale / AFactor;
  try
    FRaster.BeginFrame(FCam);
    for I := 0 to High(FCaches) do
    begin
      Opt := CadDrawOptions(FScene.Part(I).Color, I + 1);
      Opt.Alpha := FScene.Part(I).Alpha;
      FRaster.DrawMesh(FCaches[I], Opt);
    end;
    if FShowSilk then
      for I := 0 to High(FScene.Lines) do
        FRaster.DrawLine3D(FScene.Lines[I].A, FScene.Lines[I].B, FScene.Lines[I].Color, 1, True);
  finally
    FCam.Scale := SavedScale;
    FCam.SetViewport(Max(1, ClientWidth), Max(1, ClientHeight));
  end;
  Blit;
  FFactor := AFactor;
  FDirty := False;
end;

procedure TMPBoard3DView.Blit;
var
  W, H, Y: Integer;
  Desc: TRawImageDescription;
  Direct: Boolean;
begin
  W := FRaster.Width;
  H := FRaster.Height;
  if (FBmp.Width <> W) or (FBmp.Height <> H) or (FBmp.PixelFormat <> pf32bit) then
  begin
    FBmp.PixelFormat := pf32bit;
    FBmp.SetSize(W, H);
  end;
  Desc := FBmp.RawImage.Description;
  { raster $00RRGGBB = bytes B,G,R,0: no Windows copia direto no bitmap }
  Direct := {$IFDEF WINDOWS} (Desc.BitsPerPixel = 32) and (Desc.RedShift = 16) and
    (Desc.GreenShift = 8) and (Desc.BlueShift = 0) and (Desc.LineOrder = riloTopToBottom) and
    (Desc.BitOrder = riboBitsInOrder) and (Desc.ByteOrder = riboLSBFirst) {$ELSE} False {$ENDIF};
  if Direct then
  begin
    FBmp.BeginUpdate(False);
    try
      for Y := 0 to H - 1 do
        Move(FRaster.Color[Y * W], FBmp.RawImage.GetLineStart(Y)^, W * 4);
    finally
      FBmp.EndUpdate(False);
    end;
    Exit;
  end;
  if (FImg = nil) or (FImg.Width <> W) or (FImg.Height <> H) then
  begin
    FreeAndNil(FImg);
    Desc.Init_BPP32_B8G8R8_BIO_TTB(W, H);
    FImg := TLazIntfImage.Create(0, 0);
    FImg.DataDescription := Desc;
  end;
  for Y := 0 to H - 1 do
    Move(FRaster.Color[Y * W], FImg.GetDataLineStart(Y)^, W * 4);
  FBmp.LoadFromIntfImage(FImg);
end;

procedure TMPBoard3DView.RenderTo(B: TBitmap);
begin
  RenderFrame(1);
  B.Assign(FBmp);
end;

procedure TMPBoard3DView.Paint;
var
  F: Integer;
begin
  if FDragMode <> 0 then F := 2 else F := 1;
  if FDirty or (F <> FFactor) or (FBmp.Width <> Max(1, ClientWidth div F)) or
    (FBmp.Height <> Max(1, ClientHeight div F)) then
    RenderFrame(F);
  if FFactor = 1 then Canvas.Draw(0, 0, FBmp)
  else Canvas.StretchDraw(ClientRect, FBmp);
end;

procedure TMPBoard3DView.Resize;
begin
  inherited Resize;
  FCam.SetViewport(Max(1, ClientWidth), Max(1, ClientHeight));
  Redraw;
end;

procedure TMPBoard3DView.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  if CanFocus then SetFocus;
  if (Button = mbLeft) and not (ssShift in Shift) then FDragMode := 1
  else FDragMode := 2;
  FLast := Point(X, Y);
  MouseCapture := True;
end;

procedure TMPBoard3DView.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseMove(Shift, X, Y);
  if FDragMode = 0 then Exit;
  if FDragMode = 1 then FCam.Orbit(X - FLast.X, Y - FLast.Y)
  else FCam.Pan(X - FLast.X, Y - FLast.Y);
  FLast := Point(X, Y);
  Redraw;
end;

procedure TMPBoard3DView.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseUp(Button, Shift, X, Y);
  FDragMode := 0;
  MouseCapture := False;
  Redraw;   { quadro final em resolucao cheia }
end;

function TMPBoard3DView.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
begin
  FCam.SetViewport(Max(1, ClientWidth), Max(1, ClientHeight));
  if WheelDelta > 0 then FCam.ZoomAt(1.15, MousePos.X, MousePos.Y)
  else FCam.ZoomAt(1 / 1.15, MousePos.X, MousePos.Y);
  Redraw;
  Result := True;
end;

procedure TMPBoard3DView.DblClick;
begin
  inherited DblClick;
  FitView;
end;

{ ---------------- janela ---------------- }

const
  TAG_HOME = 100;
  TAG_FIT = 101;
  TAG_ZIN = 102;
  TAG_ZOUT = 103;

constructor TMPBoard3DForm.CreateFor(AOwner: TComponent; Doc: TMPDocument; const ASubtitle: string;
  AFinish: TMPBoardFinish);
var
  Header: TSuiteHeader;
  Bar: TPanel;
  X: Integer;
  F: TMPBoardFinish;
  CB: TCheckBox;
  Foot: TPanel;
  B: TSuiteButton;

  function Btn(const ACaption: string; W, ATag: Integer; AIcon: TSuiteIconKind): TSuiteButton;
  begin
    Result := TSuiteButton.Create(Self);
    Result.Parent := Bar;
    Result.SetBounds(X, 10, W, 34);
    Result.Caption := ACaption;
    Result.Tag := ATag;
    Result.SetLook(sbsSoft, clSuitePrimary, AIcon);
    Result.OnClick := @ViewClick;
    Inc(X, W + 6);
  end;

begin
  inherited CreateNew(AOwner, 1);
  FDoc := Doc;
  Caption := 'Vista 3D da placa';
  Width := 1270;
  Height := 800;
  Constraints.MinWidth := 900;
  Constraints.MinHeight := 560;
  Position := poOwnerFormCenter;
  Font.Name := SUITE_FONT;
  Font.Size := 10;
  Color := clSuiteSurface;
  KeyPreview := True;
  OnKeyDown := @FormKey;

  Header := TSuiteHeader.Create(Self);
  Header.Parent := Self;
  Header.Align := alTop;
  Header.Height := 72;
  Header.Setup('Vista 3D da placa', ASubtitle, sikPCB);

  Bar := TPanel.Create(Self);
  Bar.Parent := Self;
  Bar.Top := Header.Height;   { abaixo do cabecalho }
  Bar.Align := alTop;
  Bar.Height := 54;
  Bar.BevelOuter := bvNone;
  Bar.Color := clSuiteCard;
  X := 12;
  Btn('Inicial', 92, TAG_HOME, sikHome);
  Btn('Isometrica', 104, Ord(svIso), sikPCB);
  Btn('Superior', 96, Ord(svTop), sikArrowDown);
  Btn('Inferior', 96, Ord(svBottom), sikArrowUp);
  Btn('Frontal', 90, Ord(svFront), sikArrowRight);
  Btn('Lateral', 90, Ord(svRight), sikArrowLeft);
  Btn('Enquadrar', 110, TAG_FIT, sikFit);
  Btn('', 40, TAG_ZIN, sikZoomIn).Hint := 'Aproximar';
  Btn('', 40, TAG_ZOUT, sikZoomOut).Hint := 'Afastar';

  FFinish := TComboBox.Create(Self);
  FFinish.Parent := Bar;
  FFinish.Style := csDropDownList;
  FFinish.SetBounds(X + 6, 14, 210, 28);
  FFinish.Hint := 'Acabamento da placa';
  FFinish.ShowHint := True;
  for F := Low(TMPBoardFinish) to High(TMPBoardFinish) do FFinish.Items.Add(MP_FINISH_NAMES[F]);
  FFinish.ItemIndex := Ord(AFinish);
  FFinish.OnChange := @FinishChange;
  Inc(X, 226);

  CB := TCheckBox.Create(Self);
  CB.Parent := Bar;
  CB.Caption := 'Serigrafia';
  CB.Checked := True;
  CB.SetBounds(X, 18, 96, 22);
  CB.OnClick := @SilkClick;
  Inc(X, 100);
  CB := TCheckBox.Create(Self);
  CB.Parent := Bar;
  CB.Caption := 'Perspectiva';
  CB.SetBounds(X, 18, 110, 22);
  CB.OnClick := @PerspClick;

  Foot := TPanel.Create(Self);
  Foot.Parent := Self;
  { largura final antes dos botoes: a ancora a direita parte dela }
  Foot.SetBounds(0, Height - 54, Width, 54);
  Foot.Align := alBottom;
  Foot.BevelOuter := bvNone;
  Foot.Color := clSuiteSurface;
  FInfo := TLabel.Create(Self);
  FInfo.Parent := Foot;
  FInfo.AutoSize := False;
  FInfo.SetBounds(16, 18, Width - 560, 22);
  FInfo.Anchors := [akLeft, akTop, akRight];
  FInfo.Font.Color := clSuiteMuted;
  B := TSuiteButton.Create(Self);
  B.Parent := Foot;
  B.Caption := 'Fechar';
  B.SetBounds(Width - 150, 10, 130, 34);
  B.Anchors := [akTop, akRight];
  B.SetLook(sbsSolid, clSuitePrimary, sikClose);
  B.OnClick := @CloseClick;
  B := TSuiteButton.Create(Self);
  B.Parent := Foot;
  B.Caption := 'Salvar imagem...';
  B.SetBounds(Width - 340, 10, 180, 34);
  B.Anchors := [akTop, akRight];
  B.SetLook(sbsSoft, clSuitePrimary, sikImage);
  B.OnClick := @SaveClick;
  B := TSuiteButton.Create(Self);
  B.Parent := Foot;
  B.Caption := 'Exportar 3D...';
  B.SetBounds(Width - 530, 10, 180, 34);
  B.Anchors := [akTop, akRight];
  B.SetLook(sbsSoft, clSuitePrimary, sikExport);
  B.OnClick := @ExportClick;

  FView := TMPBoard3DView.Create(Self);
  FView.Parent := Self;
  FView.Align := alClient;
  FView.SetBounds(0, 126, Width, Height - 180);
  FView.LoadDocument(Doc, AFinish);
  FView.HomeView;
  FInfo.Caption := SuiteTr('Arraste: girar  |  Botao direito ou Shift: mover  |  Roda: zoom  |  Duplo clique: enquadrar') +
    Format('   (%.0f x %.0f mm, %d %s)', [Doc.BoardW, Doc.BoardH, Doc.ComponentCount, SuiteTr('componentes')]);
  SuiteTranslateForm(Self);
end;

procedure TMPBoard3DForm.ViewClick(Sender: TObject);
var
  T: Integer;
begin
  T := TComponent(Sender).Tag;
  case T of
    TAG_HOME: FView.HomeView;
    TAG_FIT: FView.FitView;
    TAG_ZIN: FView.ZoomBy(1.25);
    TAG_ZOUT: FView.ZoomBy(1 / 1.25);
  else
    if (T >= Ord(Low(TCadStdView))) and (T <= Ord(High(TCadStdView))) then
      FView.StdView(TCadStdView(T));
  end;
end;

procedure TMPBoard3DForm.FinishChange(Sender: TObject);
begin
  FView.LoadDocument(FDoc, TMPBoardFinish(Max(0, FFinish.ItemIndex)));
end;

procedure TMPBoard3DForm.SilkClick(Sender: TObject);
begin
  FView.ShowSilk := TCheckBox(Sender).Checked;
end;

procedure TMPBoard3DForm.PerspClick(Sender: TObject);
begin
  FView.Perspective := TCheckBox(Sender).Checked;
end;

procedure TMPBoard3DForm.ExportClick(Sender: TObject);
var
  FN: string;
begin
  try
    FN := MPExport3DDialog(Self, FDoc, TMPBoardFinish(Max(0, FFinish.ItemIndex)));
    if FN <> '' then FInfo.Caption := SuiteTr('Modelo 3D exportado:') + ' ' + ExtractFileName(FN);
  except
    on E: Exception do MessageDlg(SuiteTr('Exportar modelo 3D'), E.Message, mtError, [mbOK], 0);
  end;
end;

procedure TMPBoard3DForm.SaveClick(Sender: TObject);
var
  D: TSaveDialog;
  B: TBitmap;
  P: TPortableNetworkGraphic;
begin
  D := TSaveDialog.Create(Self);
  try
    D.Filter := 'PNG|*.png';
    D.DefaultExt := 'png';
    D.Options := D.Options + [ofOverwritePrompt];
    if not D.Execute then Exit;
    B := TBitmap.Create;
    P := TPortableNetworkGraphic.Create;
    try
      FView.RenderTo(B);
      P.Assign(B);
      P.SaveToFile(D.FileName);
    finally
      P.Free;
      B.Free;
    end;
  finally
    D.Free;
  end;
end;

procedure TMPBoard3DForm.CloseClick(Sender: TObject);
begin
  ModalResult := mrOK;
end;

procedure TMPBoard3DForm.FormKey(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  case Key of
    VK_ESCAPE: ModalResult := mrOK;
    VK_F: FView.FitView;
    VK_HOME: FView.HomeView;
    VK_ADD, VK_OEM_PLUS: FView.ZoomBy(1.25);
    VK_SUBTRACT, VK_OEM_MINUS: FView.ZoomBy(1 / 1.25);
  end;
end;

procedure MPShowBoard3D(AOwner: TComponent; Doc: TMPDocument; const ASubtitle: string;
  AFinish: TMPBoardFinish);
var
  F: TMPBoard3DForm;
begin
  F := TMPBoard3DForm.CreateFor(AOwner, Doc, ASubtitle, AFinish);
  try
    F.ShowModal;
  finally
    F.Free;
  end;
end;

end.
