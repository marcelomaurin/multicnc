unit multislicer_resin_page;

{ Etapa "Resina (MSLA)" do MultiSlicer: escolhe a impressora de resina do
  catalogo (multisuite_resin_catalog), a resina, exposicao, elevacao,
  suavizacao e hastes; mostra a camada rasterizada e grava o pacote ZIP
  (PNG + run.gcode) numa thread, com progresso e cancelamento.

  A tela principal entrega a malha da mesa (OnGetMesh) e recebe a nova area
  da tela LCD (OnBedChanged) para a vista 3D e o posicionamento. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, StrUtils, Forms, Controls, StdCtrls, ExtCtrls, ComCtrls, Spin, Dialogs,
  Graphics, IntfGraphics, FPImage, GraphType,
  multislicer_mesh, multislicer_resin, multisuite_resin_catalog, multislicer_ctb,
  multisuite_controls, multisuite_icons;

type
  TResinGetMesh = function: TMesh of object;
  TResinBedEvent = procedure(X, Y, Z: Double) of object;
  TResinTextEvent = procedure(const Msg: string) of object;

  TResinSliceThread = class(TThread)
  public
    Engine: TResinSlicer;
    Mesh: TMesh;
    Settings: TResinSettings;
    FileName, ErrorText: string;
    Report: TResinReport;
    Canceled: Boolean;
    procedure Execute; override;
  end;

  TResinPage = class(TComponent)
  private
    FParent: TWinControl;
    FUpdating: Boolean;
    FModel: Integer;
    FPreview: TResinSlicer;
    FPreviewKey: string;
    FThread: TResinSliceThread;
    FTimer: TTimer;
    FLastFile: string;
    FReport: TResinReport;
    FReady: Boolean;
    FImg: TBytes;
    FCtb: TCtbFile;              { arquivo fatiado aberto (CTB/CBDDLP), so para ver }
    BrandBox, ModelBox, ResinBox, AABox: TComboBox;
    Info, Summary, SupportInfo: TLabel;
    LayerH, Expo, BottomExpo, LightOff, Lift, LiftSpd, RetractSpd: TFloatSpinEdit;
    BottomLayers: TSpinEdit;
    SupportsBox: TCheckBox;
    ModelLift, Spacing, Angle, PillarDia, TipDia, RaftH: TFloatSpinEdit;
    PreviewBtn, ExportBtn, CancelBtn: TSuiteButton;
    Progress: TProgressBar;
    LayerTrack: TTrackBar;
    LayerLabel: TLabel;
    Image: TImage;
    function L(const AText: string; Y: Integer; H: Integer = 18): TLabel;
    function F(const AText, AName: string; V, AMin, AMax, AStep: Double; Dec, Y: Integer): TFloatSpinEdit;
    function C(const AText: string; Y: Integer): TComboBox;
    procedure BrandChange(Sender: TObject);
    procedure ModelChange(Sender: TObject);
    procedure ResinChange(Sender: TObject);
    procedure Changed(Sender: TObject);
    procedure PreviewClick(Sender: TObject);
    procedure ExportClick(Sender: TObject);
    procedure CancelClick(Sender: TObject);
    procedure TrackChange(Sender: TObject);
    procedure TimerTick(Sender: TObject);
    procedure ApplyCatalogDefaults;
    procedure ShowLayer(Index: Integer);
    procedure Status(const Msg: string);
  public
    OnGetMesh: TResinGetMesh;
    OnBedChanged: TResinBedEvent;
    OnStatus: TResinTextEvent;
    OnExported: TResinTextEvent;
    constructor Create(AOwner: TComponent; AParent: TWinControl; Top: Integer); reintroduce;
    destructor Destroy; override;
    function Settings: TResinSettings;
    function CurrentModel: TResinModel;
    { marca + modelo vindos do cadastro do MultiCNC; False se fora do catalogo }
    function SelectModel(const ABrand, AModel: string): Boolean;
    procedure Validate;
    procedure UpdatePreview;
    { grava o ZIP; sincrono quando Wait (linha de comando e testes) }
    procedure ExportTo(const AFile: string; Wait: Boolean);
    procedure Cancel;
    { abre um .ctb/.cbddlp ja fatiado e mostra as camadas }
    procedure OpenSliced(const AFile: string);
    procedure CloseSliced;
    function SlicedFile: TCtbFile;
    procedure Invalidate;
    procedure SyncBed;
    function Busy: Boolean;
    property LastFile: string read FLastFile;
    property Ready: Boolean read FReady;
    property Report: TResinReport read FReport;
    property ModelIndex: Integer read FModel;
  end;

implementation

{ ---------------- thread ---------------- }

procedure TResinSliceThread.Execute;
begin
  try
    Report := Engine.SliceToZip(Mesh, Settings, FileName);
  except
    on E: EResinCanceled do Canceled := True;
    on E: Exception do ErrorText := E.Message;
  end;
end;

{ ---------------- construcao ---------------- }

function TResinPage.L(const AText: string; Y: Integer; H: Integer): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := FParent;
  Result.AutoSize := False;
  Result.WordWrap := True;
  Result.SetBounds(16, Y, 290, H);
  Result.Caption := AText;
  Result.Font.Color := clSuiteMuted;
end;

function TResinPage.F(const AText, AName: string; V, AMin, AMax, AStep: Double; Dec, Y: Integer): TFloatSpinEdit;
begin
  L(AText, Y);
  Result := TFloatSpinEdit.Create(Self);
  Result.Parent := FParent;
  Result.Name := AName;
  Result.SetBounds(16, Y + 20, 290, 28);
  Result.DecimalPlaces := Dec;
  Result.MinValue := AMin; Result.MaxValue := AMax; Result.Increment := AStep;
  Result.Value := V;
  Result.OnChange := @Changed;
end;

function TResinPage.C(const AText: string; Y: Integer): TComboBox;
begin
  L(AText, Y);
  Result := TComboBox.Create(Self);
  Result.Parent := FParent;
  Result.SetBounds(16, Y + 20, 290, 30);
  Result.Style := csDropDownList;
end;

constructor TResinPage.Create(AOwner: TComponent; AParent: TWinControl; Top: Integer);
var Y: Integer; Sec: TLabel;

  procedure Section(const T: string);
  begin
    Sec := L(T, Y);
    Sec.Font.Style := [fsBold];
    Inc(Y, 24);
  end;

begin
  inherited Create(AOwner);
  FParent := AParent;
  FPreview := TResinSlicer.Create;
  FUpdating := True;
  Y := Top;
  L('Impressora de resina (MSLA): a peca e curada camada a camada por uma tela LCD. ' +
    'O resultado e um pacote ZIP com as camadas PNG e o run.gcode.', Y, 54);
  Inc(Y, 60);
  Section('IMPRESSORA');
  BrandBox := C('Marca', Y); BrandBox.Name := 'ResinBrand'; BrandBox.OnChange := @BrandChange; Inc(Y, 56);
  ModelBox := C('Modelo', Y); ModelBox.Name := 'ResinModel'; ModelBox.OnChange := @ModelChange; Inc(Y, 56);
  Info := L('', Y, 92); Inc(Y, 98);
  Section('RESINA');
  ResinBox := C('Tipo de resina', Y); ResinBox.Name := 'ResinMaterial'; ResinBox.OnChange := @ResinChange; Inc(Y, 56);
  L('Valores de partida: calibre cada resina com um teste de exposicao.', Y, 34); Inc(Y, 38);
  Section('CAMADAS E EXPOSICAO');
  LayerH := F('Altura de camada (mm)', 'ResinLayer', 0.05, 0.01, 0.3, 0.01, 3, Y); Inc(Y, 56);
  Expo := F('Exposicao normal (s)', 'ResinExposure', 2.5, 0.1, 120, 0.1, 1, Y); Inc(Y, 56);
  BottomLayers := TSpinEdit.Create(Self);
  L('Camadas de base', Y);
  BottomLayers.Parent := FParent; BottomLayers.Name := 'ResinBottomLayers';
  BottomLayers.SetBounds(16, Y + 20, 290, 28);
  BottomLayers.MinValue := 0; BottomLayers.MaxValue := 100; BottomLayers.Value := 4;
  BottomLayers.OnChange := @Changed; Inc(Y, 56);
  BottomExpo := F('Exposicao das camadas de base (s)', 'ResinBottomExposure', 30, 1, 300, 1, 1, Y); Inc(Y, 56);
  LightOff := F('Espera com luz apagada (s)', 'ResinLightOff', 1, 0, 30, 0.5, 1, Y); Inc(Y, 56);
  Section('ELEVACAO');
  Lift := F('Altura de elevacao (mm)', 'ResinLift', 6, 0.5, 50, 0.5, 1, Y); Inc(Y, 56);
  LiftSpd := F('Velocidade de subida (mm/min)', 'ResinLiftSpeed', 60, 1, 1000, 5, 0, Y); Inc(Y, 56);
  RetractSpd := F('Velocidade de descida (mm/min)', 'ResinRetractSpeed', 150, 1, 1000, 5, 0, Y); Inc(Y, 56);
  AABox := C('Suavizacao das bordas (anti-aliasing)', Y); AABox.Name := 'ResinAA';
  AABox.Items.Add('Desligada (1x)'); AABox.Items.Add('2x'); AABox.Items.Add('4x'); AABox.Items.Add('8x');
  AABox.ItemIndex := 1; AABox.OnChange := @Changed; Inc(Y, 60);
  Section('SUPORTES');
  SupportsBox := TCheckBox.Create(Self);
  SupportsBox.Parent := FParent; SupportsBox.Name := 'ResinSupports';
  SupportsBox.SetBounds(16, Y, 290, 24);
  SupportsBox.Caption := 'Gerar hastes e jangada automaticamente';
  SupportsBox.Checked := True; SupportsBox.OnChange := @Changed; Inc(Y, 30);
  ModelLift := F('Elevacao da peca (mm)', 'ResinModelLift', 5, 1, 50, 0.5, 1, Y); Inc(Y, 56);
  Spacing := F('Espacamento das hastes (mm)', 'ResinSpacing', 3, 0.5, 30, 0.5, 1, Y); Inc(Y, 56);
  Angle := F('Apoiar faces ate (graus da horizontal)', 'ResinAngle', 45, 0, 89, 5, 0, Y); Inc(Y, 56);
  PillarDia := F('Diametro da haste (mm)', 'ResinPillarDia', 0.8, 0.2, 5, 0.1, 2, Y); Inc(Y, 56);
  TipDia := F('Diametro da ponta (mm)', 'ResinTipDia', 0.3, 0.05, 5, 0.05, 2, Y); Inc(Y, 56);
  RaftH := F('Espessura da jangada (mm)', 'ResinRaft', 0.8, 0, 5, 0.1, 2, Y); Inc(Y, 56);
  SupportInfo := L('', Y, 36); Inc(Y, 40);
  Section('PREVIA E SAIDA');
  PreviewBtn := TSuiteButton.Create(Self);
  PreviewBtn.Parent := FParent; PreviewBtn.Name := 'ResinPreview';
  PreviewBtn.SetBounds(16, Y, 140, 34); PreviewBtn.Caption := 'Ver camadas';
  PreviewBtn.SetLook(sbsSoft, clSuitePrimary, sikLayers); PreviewBtn.OnClick := @PreviewClick;
  ExportBtn := TSuiteButton.Create(Self);
  ExportBtn.Parent := FParent; ExportBtn.Name := 'ResinExport';
  ExportBtn.SetBounds(166, Y, 140, 34); ExportBtn.Caption := 'Gerar ZIP';
  ExportBtn.SetLook(sbsSolid, clSuitePrimary, sikExport); ExportBtn.OnClick := @ExportClick;
  Inc(Y, 42);
  Progress := TProgressBar.Create(Self);
  Progress.Parent := FParent; Progress.SetBounds(16, Y, 190, 20);
  Progress.Min := 0; Progress.Max := 1000; Progress.Visible := False;
  CancelBtn := TSuiteButton.Create(Self);
  CancelBtn.Parent := FParent; CancelBtn.SetBounds(212, Y - 6, 94, 32); CancelBtn.Caption := 'Cancelar';
  CancelBtn.SetLook(sbsSolid, clSuiteDanger, sikClose); CancelBtn.OnClick := @CancelClick;
  CancelBtn.Visible := False;
  Inc(Y, 32);
  LayerLabel := L('Camada', Y); Inc(Y, 20);
  LayerTrack := TTrackBar.Create(Self);
  LayerTrack.Parent := FParent; LayerTrack.SetBounds(16, Y, 290, 30);
  LayerTrack.Min := 0; LayerTrack.Max := 0; LayerTrack.TickStyle := tsNone;
  LayerTrack.OnChange := @TrackChange; Inc(Y, 34);
  Image := TImage.Create(Self);
  Image.Parent := FParent; Image.SetBounds(16, Y, 290, 184);
  Image.Stretch := False; Image.Center := True;
  Inc(Y, 190);
  Summary := L('', Y, 110);
  FTimer := TTimer.Create(Self);
  FTimer.Enabled := False; FTimer.Interval := 200; FTimer.OnTimer := @TimerTick;

  GetResinBrands(BrandBox.Items);
  GetResinMaterials(ResinBox.Items);
  BrandBox.ItemIndex := BrandBox.Items.IndexOf('Creality');
  if BrandBox.ItemIndex < 0 then BrandBox.ItemIndex := 0;
  GetResinModels(BrandBox.Text, ModelBox.Items);
  ModelBox.ItemIndex := ModelBox.Items.IndexOf('HALOT-R6');
  if ModelBox.ItemIndex < 0 then ModelBox.ItemIndex := 0;
  ResinBox.ItemIndex := 0;
  FUpdating := False;
  FModel := -1;
  ModelChange(nil);
end;

destructor TResinPage.Destroy;
begin
  Cancel;
  if FThread <> nil then
  begin
    FThread.WaitFor;
    FThread.Mesh.Free;
    FThread.Engine.Free;
    FreeAndNil(FThread);
  end;
  FPreview.Free;
  FCtb.Free;
  inherited Destroy;
end;

procedure TResinPage.Status(const Msg: string);
begin
  if Assigned(OnStatus) then OnStatus(Msg);
end;

{ ---------------- configuracao ---------------- }

function TResinPage.CurrentModel: TResinModel;
begin
  if (FModel < 0) or (FModel >= RESIN_MODEL_COUNT) then Result := RESIN_MODELS[0]
  else Result := RESIN_MODELS[FModel];
end;

procedure TResinPage.ApplyCatalogDefaults;
var S: TResinSettings; K: Integer;
begin
  K := Max(0, ResinBox.ItemIndex);
  S := ResinSettingsFor(CurrentModel, RESIN_MATERIALS[K]);
  FUpdating := True;
  try
    Expo.Value := S.Exposure;
    BottomExpo.Value := S.BottomExposure;
    BottomLayers.Value := S.BottomLayers;
    LightOff.Value := S.LightOffDelay;
    Lift.Value := S.LiftHeight;
    LiftSpd.Value := S.LiftSpeed;
    RetractSpd.Value := S.RetractSpeed;
    LayerH.MinValue := CurrentModel.MinLayer;
    LayerH.MaxValue := CurrentModel.MaxLayer;
    LayerH.Value := EnsureRange(LayerH.Value, LayerH.MinValue, LayerH.MaxValue);
  finally
    FUpdating := False;
  end;
end;

procedure TResinPage.BrandChange(Sender: TObject);
begin
  if FUpdating then Exit;
  GetResinModels(BrandBox.Text, ModelBox.Items);
  ModelBox.ItemIndex := 0;
  ModelChange(Sender);
end;

procedure TResinPage.ModelChange(Sender: TObject);
var M: TResinModel;
begin
  if FUpdating then Exit;
  FModel := FindResinModel(BrandBox.Text, ModelBox.Text);
  M := CurrentModel;
  Info.Caption := ResinModelSummary(M) + ' Fonte: ' + M.SourceURL;
  Info.Hint := M.Notes; Info.ShowHint := True;
  ApplyCatalogDefaults;
  Invalidate;
  SyncBed;
end;

procedure TResinPage.ResinChange(Sender: TObject);
begin
  if FUpdating then Exit;
  ApplyCatalogDefaults;
  Invalidate;
end;

procedure TResinPage.Changed(Sender: TObject);
begin
  if FUpdating then Exit;
  Invalidate;
end;

procedure TResinPage.Invalidate;
begin
  FReady := False;
  FPreviewKey := '';
  if Summary <> nil then Summary.Caption := 'Configuracao alterada. Clique em Ver camadas ou Gerar ZIP.';
end;

procedure TResinPage.SyncBed;
var M: TResinModel;
begin
  M := CurrentModel;
  if Assigned(OnBedChanged) then OnBedChanged(M.X, M.Y, M.Z);
end;

function TResinPage.SelectModel(const ABrand, AModel: string): Boolean;
var K: Integer;
begin
  K := FindResinModel(ABrand, AModel);
  Result := K >= 0;
  if not Result then Exit;
  FUpdating := True;
  try
    BrandBox.ItemIndex := BrandBox.Items.IndexOf(RESIN_MODELS[K].Brand);
    GetResinModels(BrandBox.Text, ModelBox.Items);
    ModelBox.ItemIndex := ModelBox.Items.IndexOf(RESIN_MODELS[K].Model);
  finally
    FUpdating := False;
  end;
  ModelChange(nil);
end;

function TResinPage.Settings: TResinSettings;
var K: Integer;
begin
  K := Max(0, ResinBox.ItemIndex);
  Result := ResinSettingsFor(CurrentModel, RESIN_MATERIALS[K]);
  Result.LayerHeight := LayerH.Value;
  Result.Exposure := Expo.Value;
  Result.BottomExposure := BottomExpo.Value;
  Result.BottomLayers := BottomLayers.Value;
  Result.LightOffDelay := LightOff.Value;
  Result.BottomLightOffDelay := LightOff.Value;
  Result.LiftHeight := Lift.Value;
  Result.BottomLiftHeight := Lift.Value;
  Result.LiftSpeed := LiftSpd.Value;
  Result.BottomLiftSpeed := LiftSpd.Value;
  Result.RetractSpeed := RetractSpd.Value;
  case AABox.ItemIndex of
    0: Result.AntiAlias := 1;
    2: Result.AntiAlias := 4;
    3: Result.AntiAlias := 8;
  else Result.AntiAlias := 2;
  end;
  Result.Supports := SupportsBox.Checked;
  Result.ModelLift := ModelLift.Value;
  Result.SupportSpacing := Spacing.Value;
  Result.SupportAngle := Angle.Value;
  Result.SupportDiameter := PillarDia.Value;
  Result.TipDiameter := TipDia.Value;
  Result.RaftHeight := RaftH.Value;
end;

procedure TResinPage.Validate;
var M: TMesh; S: TResinSettings; MinX, MinY, MaxX, MaxY, MaxZ, Lift0: Double; I: Integer;
begin
  S := Settings;
  ValidateResinSettings(S);
  if not Assigned(OnGetMesh) then raise Exception.Create('Sem modelo.');
  M := OnGetMesh();
  if (M = nil) or (M.Count = 0) then raise Exception.Create('Abra um modelo STL ou 3MF antes de fatiar.');
  MinX := MaxDouble; MinY := MaxDouble; MaxX := -MaxDouble; MaxY := -MaxDouble;
  for I := 0 to M.Count - 1 do
    with M.Triangle(I) do
    begin
      MinX := Min(MinX, Min(A.X, Min(B.X, C.X))); MaxX := Max(MaxX, Max(A.X, Max(B.X, C.X)));
      MinY := Min(MinY, Min(A.Y, Min(B.Y, C.Y))); MaxY := Max(MaxY, Max(A.Y, Max(B.Y, C.Y)));
    end;
  if (MinX < -0.01) or (MinY < -0.01) or (MaxX > S.BedX + 0.01) or (MaxY > S.BedY + 0.01) then
    raise Exception.CreateFmt('A peca sai da tela da %s (%.1f x %.1f mm). Posicione ou reduza na etapa Modelo.',
      [S.PrinterName, S.BedX, S.BedY]);
  if S.Supports then Lift0 := S.ModelLift else Lift0 := 0;
  MaxZ := M.MaxZ - M.MinZ + Lift0;
  if MaxZ > S.BedZ then
    raise Exception.CreateFmt('A peca com a elevacao tem %.1f mm e o curso Z da impressora e %.0f mm.', [MaxZ, S.BedZ]);
end;

{ ---------------- previa ---------------- }

procedure TResinPage.OpenSliced(const AFile: string);
var Ctb: TCtbFile;
begin
  Ctb := TCtbFile.Create;
  try
    Ctb.LoadFromFile(AFile);
  except
    Ctb.Free;
    raise;
  end;
  FCtb.Free;
  FCtb := Ctb;
  FUpdating := True;
  try
    LayerTrack.Max := Max(0, FCtb.LayerCount - 1);
    LayerTrack.Position := LayerTrack.Max;
  finally
    FUpdating := False;
  end;
  Summary.Caption := Format('%s: %s'#10'%d camadas de %.3f mm, %.2f mm de altura.'#10 +
    'Tela %d x %d px, mesa %.1f x %.1f mm.'#10'Exposicao %.1f s, base %.1f s (%d camadas).'#10 +
    'Tempo informado: %s. Somente leitura: para mudar, fatie o modelo de novo.',
    [FCtb.FormatName, ExtractFileName(AFile), FCtb.LayerCount, FCtb.LayerHeight, FCtb.TotalHeight,
     FCtb.ResX, FCtb.ResY, FCtb.BedX, FCtb.BedY, FCtb.Exposure, FCtb.BottomExposure, FCtb.BottomLayers,
     FormatDateTime('hh"h"nn"min"', FCtb.PrintSeconds / 86400)]);
  ShowLayer(LayerTrack.Position);
  if Assigned(OnBedChanged) and (FCtb.BedX > 0) and (FCtb.BedY > 0) then
    OnBedChanged(FCtb.BedX, FCtb.BedY, Max(FCtb.BedZ, FCtb.TotalHeight));
end;

procedure TResinPage.CloseSliced;
begin
  FreeAndNil(FCtb);
end;

function TResinPage.SlicedFile: TCtbFile;
begin
  Result := FCtb;
end;

procedure TResinPage.UpdatePreview;
var S: TResinSettings; Key: string; Est: TResinReport;
begin
  { arquivo fatiado aberto e mesa vazia: so mostra as camadas dele }
  if (FCtb <> nil) and (OnGetMesh().Count = 0) then
  begin
    ShowLayer(LayerTrack.Position);
    Exit;
  end;
  if FCtb <> nil then
  begin
    FreeAndNil(FCtb);
    FPreviewKey := '';
    SyncBed;
  end;
  Validate;
  S := Settings;
  Key := Format('%d|%g|%g|%d|%d|%g|%g|%g|%g|%g|%g|%d', [FModel, S.LayerHeight, S.ModelLift,
    Ord(S.Supports), S.AntiAlias, S.SupportSpacing, S.SupportAngle, S.SupportDiameter, S.TipDiameter,
    S.RaftHeight, S.Exposure, OnGetMesh().Count]);
  if Key <> FPreviewKey then
  begin
    FPreview.Prepare(OnGetMesh(), S);
    FPreviewKey := Key;
    LayerTrack.Max := Max(0, FPreview.LayerCount - 1);
    LayerTrack.Position := Min(LayerTrack.Position, LayerTrack.Max);
    Est := FPreview.Estimate;
    SupportInfo.Caption := Format('%d hastes geradas.', [Est.Pillars]);
    Summary.Caption := Format('%d camadas de %.3f mm, %.1f mm de altura. Tempo estimado: %s. ' +
      'Volume e custo saem ao gerar o ZIP.', [Est.Layers, S.LayerHeight, Est.MaxZ,
      FormatDateTime('hh"h"nn"min"', Est.Seconds / 86400)]);
  end;
  ShowLayer(LayerTrack.Position);
end;

procedure TResinPage.ShowLayer(Index: Integer);
var
  S: TResinSettings; W, H, X, Y, SX, SY, SX0, SX1, SY0, SY1, G, V: Integer;
  Intf: TLazIntfImage; Bmp: TBitmap; Col: TFPColor; Scale: Double;
begin
  if FCtb <> nil then
  begin
    S := FPreview.Settings;
    S.ResX := FCtb.ResX; S.ResY := FCtb.ResY;
    Index := EnsureRange(Index, 0, FCtb.LayerCount - 1);
    FCtb.DecodeLayer(Index, FImg);
  end
  else
  begin
    if FPreviewKey = '' then Exit;
    S := FPreview.Settings;
    Index := EnsureRange(Index, 0, FPreview.LayerCount - 1);
    FPreview.RenderLayer(Index, FImg);
  end;
  Scale := Min(Image.Width / S.ResX, Image.Height / S.ResY);
  W := Max(1, Round(S.ResX * Scale)); H := Max(1, Round(S.ResY * Scale));
  Intf := TLazIntfImage.Create(0, 0);
  Bmp := TBitmap.Create;
  try
    Intf.DataDescription := GetDescriptionFromDevice(0, W, H);
    for Y := 0 to H - 1 do
    begin
      SY0 := Y * S.ResY div H; SY1 := Max(SY0, (Y + 1) * S.ResY div H - 1);
      for X := 0 to W - 1 do
      begin
        SX0 := X * S.ResX div W; SX1 := Max(SX0, (X + 1) * S.ResX div W - 1);
        { maior valor do bloco: detalhes finos (hastes) nao somem na reducao }
        G := 0;
        SY := SY0;
        while SY <= SY1 do
        begin
          SX := SX0;
          while SX <= SX1 do
          begin
            V := FImg[SY * S.ResX + SX];
            if V > G then G := V;
            Inc(SX, Max(1, (SX1 - SX0) div 4));
          end;
          Inc(SY, Max(1, (SY1 - SY0) div 4));
        end;
        Col.Red := (20 + G * 200 div 255) * 257;
        Col.Green := (24 + G * 220 div 255) * 257;
        Col.Blue := (40 + G * 180 div 255) * 257;
        Col.Alpha := alphaOpaque;
        Intf.Colors[X, Y] := Col;
      end;
    end;
    Bmp.LoadFromIntfImage(Intf);
    Image.Picture.Assign(Bmp);
  finally
    Bmp.Free;
    Intf.Free;
  end;
  if FCtb <> nil then
    LayerLabel.Caption := Format('Camada %d de %d  (Z %.3f mm, %.1f s%s)', [Index + 1, FCtb.LayerCount,
      FCtb.LayerZ(Index), FCtb.LayerExposure(Index), IfThen(Index < FCtb.BottomLayers, ', base', '')])
  else
    LayerLabel.Caption := Format('Camada %d de %d  (Z %.3f mm%s)', [Index + 1, FPreview.LayerCount,
      FPreview.LayerZ(Index), IfThen(FPreview.IsBottomLayer(Index), ', base', '')]);
end;

procedure TResinPage.TrackChange(Sender: TObject);
begin
  if FUpdating then Exit;
  try
    ShowLayer(LayerTrack.Position);
  except
    on E: Exception do Status(E.Message);
  end;
end;

procedure TResinPage.PreviewClick(Sender: TObject);
begin
  try
    UpdatePreview;
    Status('Previa das camadas de resina pronta.');
  except
    on E: Exception do Status(E.Message);
  end;
end;

{ ---------------- saida ---------------- }

function TResinPage.Busy: Boolean;
begin
  Result := FThread <> nil;
end;

procedure TResinPage.ExportTo(const AFile: string; Wait: Boolean);
var MeshCopy, Src: TMesh; I: Integer;
begin
  if Busy then raise Exception.Create('Ja existe um fatiamento de resina em andamento.');
  Validate;
  Src := OnGetMesh();
  MeshCopy := TMesh.Create;
  MeshCopy.Capacity := Src.Count;
  for I := 0 to Src.Count - 1 do MeshCopy.Add(Src.Triangle(I));
  FReady := False;
  FThread := TResinSliceThread.Create(True);
  FThread.FreeOnTerminate := False;
  FThread.Engine := TResinSlicer.Create;
  FThread.Mesh := MeshCopy;
  FThread.Settings := Settings;
  FThread.Settings.JobName := ChangeFileExt(ExtractFileName(AFile), '');
  FThread.FileName := AFile;
  Progress.Position := 0; Progress.Visible := True;
  CancelBtn.Visible := True;
  ExportBtn.Enabled := False; PreviewBtn.Enabled := False;
  Status('Fatiando para resina...');
  FThread.Start;
  if Wait then
  begin
    FThread.WaitFor;
    TimerTick(nil);
  end
  else FTimer.Enabled := True;
end;

procedure TResinPage.TimerTick(Sender: TObject);
var T: TResinSliceThread; S: TResinSettings;
begin
  if FThread = nil then begin FTimer.Enabled := False; Exit; end;
  Progress.Position := Round(FThread.Engine.Progress * 1000);
  if not FThread.Finished then Exit;
  FTimer.Enabled := False;
  T := FThread;
  FThread := nil;
  T.WaitFor;
  Progress.Visible := False; CancelBtn.Visible := False;
  ExportBtn.Enabled := True; PreviewBtn.Enabled := True;
  try
    if T.Canceled then Status('Fatiamento de resina cancelado.')
    else if T.ErrorText <> '' then Status('Erro no fatiamento de resina: ' + T.ErrorText)
    else
    begin
      FReport := T.Report;
      FLastFile := T.FileName;
      FReady := True;
      S := T.Settings;
      Summary.Caption := Format('%d camadas, %d hastes. Tempo: %s. Resina: %.2f ml (%.1f g), custo ~R$ %.2f. ' +
        'Para a %s: abra o ZIP no %s (ou no UVtools) e exporte .%s para o pendrive.%s',
        [FReport.Layers, FReport.Pillars, FormatDateTime('hh"h"nn"min"', FReport.Seconds / 86400),
         FReport.VolumeML, FReport.Grams, FReport.Cost, S.PrinterName, CurrentModel.Workflow, S.NativeFormat,
         IfThen(FReport.Warnings <> '', ' Atencao: ' + FReport.Warnings, '')]);
      Status('Pacote de resina salvo em ' + FLastFile);
      if Assigned(OnExported) then OnExported(FLastFile);
    end;
  finally
    T.Mesh.Free;
    T.Engine.Free;
    T.Free;
  end;
end;

procedure TResinPage.ExportClick(Sender: TObject);
var D: TSaveDialog;
begin
  D := TSaveDialog.Create(nil);
  try
    D.Title := 'Salvar pacote de resina';
    D.Filter := 'Pacote de resina ZIP (PNG + run.gcode)|*.zip';
    D.DefaultExt := 'zip';
    D.Options := D.Options + [ofOverwritePrompt];
    if FLastFile <> '' then D.FileName := FLastFile else D.FileName := 'peca_resina.zip';
    try
      if D.Execute then ExportTo(D.FileName, False);
    except
      on E: Exception do Status(E.Message);
    end;
  finally
    D.Free;
  end;
end;

procedure TResinPage.Cancel;
begin
  if (FThread <> nil) and (FThread.Engine <> nil) then FThread.Engine.CancelRequested := True;
end;

procedure TResinPage.CancelClick(Sender: TObject);
begin
  Cancel;
end;

end.
