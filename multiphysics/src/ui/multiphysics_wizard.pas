unit multiphysics_wizard;

{ Tela inicial e assistente Novo teste. O programa abre so com Novo teste e
  Abrir teste. Novo teste mostra os tipos; depois vem data, descricao e
  arquivos. Tudo dentro da janela, sem dialogo modal. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Types, Forms, Controls, Graphics, Dialogs, StdCtrls, ExtCtrls, EditBtn, LCLType,
  multisuite_controls, multisuite_icons, multisuite_i18n, multiphysics_tests;

type
  TKindCard = class(TCustomControl)
  private
    FHover: Boolean;
  protected
    procedure Paint; override;
    procedure MouseEnter; override;
    procedure MouseLeave; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure DoEnter; override;
    procedure DoExit; override;
  public
    Kind: TTestKind;
    constructor Create(AOwner: TComponent); override;
    procedure Click; override;
    property OnClick;
  end;

  TWizardPage = (wpHome, wpKinds, wpData);

  TTestWizard = class(TPanel)
  private
    FPage: TWizardPage;
    FKind: TTestKind;
    Home, Kinds, Data: TScrollBox;
    Cards: array[TTestKind] of TKindCard;
    Groups: array[0..2] of TLabel;
    HomeTitle, HomeText, KindsTitle, DataTitle, DataText, LbFiles, LbError: TLabel;
    BtNew, BtOpen, BtBack1, BtBack2, BtStart, BtAdd, BtRemove: TSuiteButton;
    EdDate: TDateEdit;
    MmDesc: TMemo;
    LsFiles: TListBox;
    CkExample: TCheckBox;
    FOnStart, FOnOpen, FOnCancel: TNotifyEvent;
    function Box: TScrollBox;
    function Lbl(AParent: TWinControl; const S: string; X, Y, W, H, Size: Integer; Bold: Boolean): TLabel;
    function Btn(AParent: TWinControl; const AName, S: string; X, Y, W, H: Integer; Icon: TSuiteIconKind; Handler: TNotifyEvent): TSuiteButton;
    procedure SetPage(V: TWizardPage);
    procedure CardClick(Sender: TObject);
    procedure NewClick(Sender: TObject);
    procedure OpenClick(Sender: TObject);
    procedure BackClick(Sender: TObject);
    procedure AddClick(Sender: TObject);
    procedure RemoveClick(Sender: TObject);
    procedure StartClick(Sender: TObject);
    procedure LayoutPages(Sender: TObject);
    function GetDate: TDateTime;
    procedure SetDate(V: TDateTime);
    function GetDescription: string;
    procedure SetDescription(const V: string);
  public
    Files: TStringList;
    BoardExample: Boolean;        { ha placa de exemplo nesta instalacao }
    CanCancel: Boolean;           { ja ha um teste aberto: Voltar retorna a ele }
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure ShowHome;
    { FileList: arquivos ja escolhidos; so aparecem os tipos que os aceitam }
    procedure ShowKinds(FileList: TStrings = nil);
    procedure ShowData(AKind: TTestKind);
    procedure RefreshFiles;
    procedure ShowError(const S: string);
    function UseExample: Boolean;
    property Page: TWizardPage read FPage;
    property Kind: TTestKind read FKind;
    property TestDate: TDateTime read GetDate write SetDate;
    property Description: string read GetDescription write SetDescription;
    property OnStart: TNotifyEvent read FOnStart write FOnStart;
    property OnOpen: TNotifyEvent read FOnOpen write FOnOpen;
    property OnCancel: TNotifyEvent read FOnCancel write FOnCancel;
  end;

function KindIcon(K: TTestKind): TSuiteIconKind;

implementation

const
  GROUP_NAMES: array[0..2] of string = ('Peças e montagens', 'Ar e água', 'Máquinas e eletrônica');
  GROUP_KINDS: array[0..2] of set of TTestKind = (
    [tkStatic, tkContact, tkThermal, tkThermoMech, tkModal, tkLife], [tkCFD, tkDrag, tkFloat],
    [tkMotor, tkCNC, tkBoard, tkNetlist, tkVirtualAxis]);

function KindIcon(K: TTestKind): TSuiteIconKind;
begin
  case K of
    tkContact: Result := sikAssembly;
    tkThermal: Result := sikThermo;
    tkThermoMech: Result := sikFlame;
    tkModal: Result := sikPulse;
    tkLife: Result := sikGauge;
    tkCFD: Result := sikSend;
    tkDrag: Result := sikArrowRight;
    tkFloat: Result := sikArrowUp;
    tkMotor: Result := sikPower;
    tkCNC, tkVirtualAxis: Result := sikCNC;
    tkBoard: Result := sikPCB;
    tkNetlist: Result := sikPlug;
    else Result := sikTarget;
  end;
end;

{ ---------------- cartao ---------------- }

constructor TKindCard.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  DoubleBuffered := True;
  TabStop := True;
  Cursor := crHandPoint;
end;

procedure TKindCard.Paint;
var
  B: TBitmap;
  R: TRect;
  St: TTextStyle;
  Edge: TColor;
begin
  Canvas.Brush.Color := clSuiteSurface;
  Canvas.FillRect(ClientRect);
  if FHover or Focused then Edge := clSuitePrimary else Edge := clSuiteBorder;
  B := RenderRoundRect(Width, Height, 10, clSuiteCard, Edge, 1);
  Canvas.Draw(0, 0, B); B.Free;
  B := RenderSuiteIcon(KindIcon(Kind), 30, clSuitePrimary);
  Canvas.Draw(16, (Height - 30) div 2, B); B.Free;
  Canvas.Brush.Style := bsClear;
  Canvas.Font.Name := SUITE_FONT;
  Canvas.Font.Size := 11; Canvas.Font.Style := [fsBold]; Canvas.Font.Color := clSuiteText;
  Canvas.TextOut(60, 12, SuiteTr(TEST_INFO[Kind].Title));
  Canvas.Font.Size := 9; Canvas.Font.Style := []; Canvas.Font.Color := clSuiteMuted;
  FillChar(St, SizeOf(St), 0);
  St.Wordbreak := True; St.SingleLine := False;
  R := Rect(60, 36, Width - 12, Height - 6);
  Canvas.TextRect(R, R.Left, R.Top, SuiteTr(TEST_INFO[Kind].Description), St);
end;

procedure TKindCard.MouseEnter; begin inherited; FHover := True; Invalidate; end;
procedure TKindCard.MouseLeave; begin inherited; FHover := False; Invalidate; end;
procedure TKindCard.DoEnter; begin inherited; Invalidate; end;
procedure TKindCard.DoExit; begin inherited; Invalidate; end;
procedure TKindCard.Click; begin inherited Click; end;

procedure TKindCard.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited KeyDown(Key, Shift);
  if Key in [VK_RETURN, VK_SPACE] then begin Key := 0; Click; end;
end;

{ ---------------- assistente ---------------- }

function TTestWizard.Box: TScrollBox;
begin
  Result := TScrollBox.Create(Owner);
  Result.Parent := Self;
  Result.Align := alClient;
  Result.BorderStyle := bsNone;
  Result.Color := clSuiteSurface;
  Result.Visible := False;
  Result.HorzScrollBar.Visible := False;
end;

function TTestWizard.Lbl(AParent: TWinControl; const S: string; X, Y, W, H, Size: Integer; Bold: Boolean): TLabel;
begin
  Result := TLabel.Create(Owner);
  Result.Parent := AParent;
  Result.AutoSize := False;
  Result.WordWrap := True;
  Result.ShowAccelChar := False;
  Result.SetBounds(X, Y, W, H);
  Result.Caption := S;
  Result.Font.Size := Size;
  if Bold then begin Result.Font.Style := [fsBold]; Result.Font.Color := clSuiteText; end
  else Result.Font.Color := clSuiteMuted;
end;

function TTestWizard.Btn(AParent: TWinControl; const AName, S: string; X, Y, W, H: Integer; Icon: TSuiteIconKind;
  Handler: TNotifyEvent): TSuiteButton;
begin
  Result := TSuiteButton.Create(Owner);
  Result.Name := AName;
  Result.Parent := AParent;
  Result.SetBounds(X, Y, W, H);
  Result.Caption := S;
  Result.SetLook(sbsSoft, clSuitePrimary, Icon);
  Result.OnClick := Handler;
end;

constructor TTestWizard.Create(AOwner: TComponent);
var
  K: TTestKind;
  I: Integer;
begin
  inherited Create(AOwner);
  BevelOuter := bvNone;
  Color := clSuiteSurface;
  Files := TStringList.Create;

  Home := Box;
  HomeTitle := Lbl(Home, 'O que você quer testar?', 0, 0, 560, 40, 20, True);
  HomeTitle.Alignment := taCenter;
  HomeText := Lbl(Home, 'Comece um teste novo ou abra um que já foi salvo.', 0, 0, 560, 26, 11, False);
  HomeText.Alignment := taCenter;
  BtNew := Btn(Home, 'WizNew', 'Novo teste', 0, 0, 240, 56, sikNew, @NewClick);
  BtNew.SetLook(sbsSolid, clSuitePrimary, sikNew);
  BtOpen := Btn(Home, 'WizOpen', 'Abrir teste', 0, 0, 240, 56, sikFolder, @OpenClick);

  Kinds := Box;
  BtBack1 := Btn(Kinds, 'WizKindBack', 'Voltar', 24, 22, 100, 34, sikArrowLeft, @BackClick);
  KindsTitle := Lbl(Kinds, 'Escolha o tipo de teste', 140, 22, 600, 34, 16, True);
  for I := 0 to High(GROUP_NAMES) do Groups[I] := Lbl(Kinds, GROUP_NAMES[I], 24, 0, 500, 22, 10, True);
  for K := Succ(tkNone) to High(TTestKind) do
  begin
    Cards[K] := TKindCard.Create(AOwner);
    Cards[K].Name := 'WizKind_' + TEST_INFO[K].Code;
    Cards[K].Kind := K;
    Cards[K].Parent := Kinds;
    Cards[K].OnClick := @CardClick;
  end;

  Data := Box;
  BtBack2 := Btn(Data, 'WizBack', 'Voltar', 24, 22, 100, 34, sikArrowLeft, @BackClick);
  DataTitle := Lbl(Data, '', 140, 22, 700, 34, 16, True);
  DataText := Lbl(Data, '', 140, 58, 700, 24, 10, False);
  Lbl(Data, 'Data do teste', 140, 98, 200, 20, 10, True);
  EdDate := TDateEdit.Create(AOwner);
  EdDate.Name := 'WizDate';
  EdDate.Parent := Data;
  EdDate.SetBounds(140, 120, 160, 28);
  Lbl(Data, 'Descrição do teste', 140, 160, 300, 20, 10, True);
  MmDesc := TMemo.Create(AOwner);
  MmDesc.Name := 'WizDesc';
  MmDesc.Clear;
  MmDesc.Parent := Data;
  MmDesc.SetBounds(140, 182, 640, 84);
  MmDesc.ScrollBars := ssAutoVertical;
  LbFiles := Lbl(Data, '', 140, 280, 640, 20, 10, True);
  LsFiles := TListBox.Create(AOwner);
  LsFiles.Name := 'WizFiles';
  LsFiles.Parent := Data;
  LsFiles.SetBounds(140, 302, 640, 96);
  BtAdd := Btn(Data, 'WizAddFile', 'Adicionar arquivo...', 140, 406, 180, 32, sikFolder, @AddClick);
  BtRemove := Btn(Data, 'WizRemoveFile', 'Retirar', 330, 406, 110, 32, sikTrash, @RemoveClick);
  CkExample := TCheckBox.Create(AOwner);
  CkExample.Name := 'WizExample';
  CkExample.Parent := Data;
  CkExample.Caption := 'Começar com o exemplo pronto';
  CkExample.SetBounds(140, 452, 500, 24);
  LbError := Lbl(Data, '', 140, 482, 640, 40, 10, True);
  LbError.Name := 'WizError';
  LbError.Caption := '';
  LbError.Font.Color := clSuiteDanger;
  BtStart := Btn(Data, 'WizStart', 'Iniciar teste', 140, 526, 200, 42, sikPlay, @StartClick);
  BtStart.SetLook(sbsSolid, clSuitePrimary, sikPlay);
  OnResize := @LayoutPages;
  ShowHome;
end;

destructor TTestWizard.Destroy;
begin
  Files.Free;
  inherited Destroy;
end;

procedure TTestWizard.LayoutPages(Sender: TObject);
const
  CH = 84;
var
  W, H, Cols, CW, X, Y, I, N: Integer;
  K: TTestKind;
begin
  W := ClientWidth; H := ClientHeight;
  Y := Max(20, H div 2 - 130);
  HomeTitle.SetBounds((W - 560) div 2, Y, 560, 44);
  HomeText.SetBounds((W - 560) div 2, Y + 50, 560, 28);
  BtNew.SetBounds(W div 2 - 250, Y + 110, 240, 56);
  BtOpen.SetBounds(W div 2 + 10, Y + 110, 240, 56);
  Cols := EnsureRange((W - 48) div 300, 2, 4);
  CW := Min(360, (W - 60 - 12 * (Cols - 1)) div Cols);
  Y := 72;
  for I := 0 to High(GROUP_KINDS) do
  begin
    N := 0;
    for K := Succ(tkNone) to High(TTestKind) do
      if (K in GROUP_KINDS[I]) and Cards[K].Visible then
      begin
        X := 24 + (N mod Cols) * (CW + 12);
        Cards[K].SetBounds(X, Y + 28 + (N div Cols) * (CH + 10), CW, CH);
        Inc(N);
      end;
    Groups[I].Visible := N > 0;
    if N = 0 then Continue;
    Groups[I].SetBounds(24, Y, 500, 22);
    Inc(Y, 28 + ((N + Cols - 1) div Cols) * (CH + 10) + 12);
  end;
end;

procedure TTestWizard.SetPage(V: TWizardPage);
begin
  FPage := V;
  Home.Visible := V = wpHome;
  Kinds.Visible := V = wpKinds;
  Data.Visible := V = wpData;
  LayoutPages(nil);
end;

procedure TTestWizard.ShowHome;
begin
  FKind := tkNone;
  SetPage(wpHome);
end;

procedure TTestWizard.ShowKinds(FileList: TStrings);
var
  K: TTestKind;
  I: Integer;
  Ok: Boolean;
begin
  if FileList <> nil then Files.Assign(FileList);
  for K := Succ(tkNone) to High(TTestKind) do
  begin
    Ok := True;
    if FileList <> nil then
      for I := 0 to FileList.Count - 1 do Ok := Ok and AcceptsFile(K, FileList[I]);
    Cards[K].Visible := Ok;
  end;
  SetPage(wpKinds);
end;

procedure TTestWizard.ShowData(AKind: TTestKind);
var
  I: Integer;
  F: Boolean;
begin
  FKind := AKind;
  for I := Files.Count - 1 downto 0 do if not AcceptsFile(AKind, Files[I]) then Files.Delete(I);
  DataTitle.Caption := TEST_INFO[AKind].Title;
  DataText.Caption := TEST_INFO[AKind].Description;
  F := TEST_INFO[AKind].Files <> '';
  LbFiles.Caption := TEST_INFO[AKind].FilesHint;
  LsFiles.Visible := F; BtAdd.Visible := F; BtRemove.Visible := F;
  CkExample.Visible := (F or (AKind = tkVirtualAxis)) and ((AKind <> tkBoard) or BoardExample);
  CkExample.Checked := False;
  EdDate.Date := Date;
  ShowError('');
  RefreshFiles;
  SetPage(wpData);
  SuiteTranslateForm(Data);
  if MmDesc.CanFocus then MmDesc.SetFocus;
end;

procedure TTestWizard.RefreshFiles;
begin
  LsFiles.Items.Assign(Files);
  CkExample.Enabled := Files.Count = 0;
  if Files.Count > 0 then CkExample.Checked := False;
end;

procedure TTestWizard.ShowError(const S: string);
begin
  LbError.Caption := SuiteTr(S);
end;

function TTestWizard.UseExample: Boolean;
begin
  Result := CkExample.Visible and CkExample.Checked;
end;

function TTestWizard.GetDate: TDateTime; begin Result := EdDate.Date; end;
procedure TTestWizard.SetDate(V: TDateTime); begin EdDate.Date := V; end;
function TTestWizard.GetDescription: string; begin Result := Trim(MmDesc.Text); end;
procedure TTestWizard.SetDescription(const V: string); begin MmDesc.Text := V; end;

procedure TTestWizard.CardClick(Sender: TObject);
begin
  ShowData(TKindCard(Sender).Kind);
end;

procedure TTestWizard.NewClick(Sender: TObject);
begin
  Files.Clear;
  MmDesc.Clear;
  ShowKinds;
end;

procedure TTestWizard.OpenClick(Sender: TObject);
begin
  if Assigned(FOnOpen) then FOnOpen(Self);
end;

procedure TTestWizard.BackClick(Sender: TObject);
begin
  if FPage = wpData then SetPage(wpKinds)
  else if CanCancel and Assigned(FOnCancel) then FOnCancel(Self)
  else ShowHome;
end;

procedure TTestWizard.AddClick(Sender: TObject);
var
  D: TOpenDialog;
  Mask: string;
  I: Integer;
begin
  D := TOpenDialog.Create(nil);
  try
    Mask := '*' + StringReplace(TEST_INFO[FKind].Files, ';.', ';*.', [rfReplaceAll]);
    D.Filter := SuiteTr(TEST_INFO[FKind].Title) + ' (' + Mask + ')|' + Mask;
    D.Options := D.Options + [ofAllowMultiSelect, ofFileMustExist];
    if not D.Execute then Exit;
    for I := 0 to D.Files.Count - 1 do
      if Files.IndexOf(D.Files[I]) < 0 then Files.Add(D.Files[I]);
  finally
    D.Free;
  end;
  RefreshFiles;
end;

procedure TTestWizard.RemoveClick(Sender: TObject);
begin
  if LsFiles.ItemIndex < 0 then Exit;
  Files.Delete(LsFiles.ItemIndex);
  RefreshFiles;
end;

procedure TTestWizard.StartClick(Sender: TObject);
var
  I, Boards: Integer;
begin
  ShowError('');
  if (EdDate.Date <= 0) or (Trim(EdDate.Text) = '') then begin ShowError('Informe a data do teste.'); Exit; end;
  if Description = '' then begin ShowError('Escreva a descrição do teste.'); Exit; end;
  Boards := 0;
  for I := 0 to Files.Count - 1 do
  begin
    if not FileExists(Files[I]) then begin ShowError('Arquivo não encontrado: ' + Files[I]); Exit; end;
    if SameText(ExtractFileExt(Files[I]), '.mpcb') or SameText(ExtractFileExt(Files[I]), '.lpcb') or
      SameText(ExtractFileExt(Files[I]), '.json') then Inc(Boards);
  end;
  if (FKind = tkBoard) and (Boards = 0) and not UseExample then
  begin
    ShowError('Adicione a placa (.mpcb ou .lpcb).');
    Exit;
  end;
  if (FKind <> tkBoard) and (Files.Count > 1) then begin ShowError('Este teste usa um arquivo so.'); Exit; end;
  if Assigned(FOnStart) then FOnStart(Self);
end;

end.
