unit mnote_output_panel;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Controls, ExtCtrls, ComCtrls, StdCtrls, Dialogs,
  mnote_output_model, mnote_firmware_build;

type
  { TMNoteOutputPanel }

  TMNoteOutputPanel = class(TComponent)
  private
    FModel: TMNoteOutputModel;
    FPages: TPageControl;
    FMemos: array[TMNoteOutputChannel] of TMemo;
    FClearButton: TButton;
    FFamilyCombo: TComboBox;
    FBoardCombo: TComboBox;
    FBuildButton: TButton;
    FCancelButton: TButton;
    FTargetLabel: TLabel;
    FCompilerLabel: TLabel;
    FCompilerEdit: TEdit;
    FCompilerBrowseBtn: TButton;
    FCompilerClearBtn: TButton;
    FUpdatingCompiler: Boolean;
    FOnFirmwareBuild: TNotifyEvent;
    FOnFirmwareCancel: TNotifyEvent;
    procedure ModelChanged(Sender: TObject; AChannel: TMNoteOutputChannel);
    procedure ClearClick(Sender: TObject);
    procedure FamilyChange(Sender: TObject);
    procedure BoardChange(Sender: TObject);
    procedure CompilerEditChange(Sender: TObject);
    procedure CompilerBrowseClick(Sender: TObject);
    procedure CompilerClearClick(Sender: TObject);
    procedure FirmwareBuildClick(Sender: TObject);
    procedure FirmwareCancelClick(Sender: TObject);
    procedure UpdateTargetLabel;
    function ActiveChannel: TMNoteOutputChannel;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure Initialize(AParent: TWinControl; AExistingBuildMemo: TMemo);
    procedure Add(AChannel: TMNoteOutputChannel; const AText: string);
    procedure SetText(AChannel: TMNoteOutputChannel; const AText: string);
    procedure Clear(AChannel: TMNoteOutputChannel);
    procedure Select(AChannel: TMNoteOutputChannel);
    function SelectedFamily: TMNoteFirmwareFamily;
    function SelectedBoard: string;
    function CustomCompilerPath: string;
    procedure SetBuildRunning(ARunning: Boolean);
    property Model: TMNoteOutputModel read FModel;
    property OnFirmwareBuild: TNotifyEvent read FOnFirmwareBuild
      write FOnFirmwareBuild;
    property OnFirmwareCancel: TNotifyEvent read FOnFirmwareCancel
      write FOnFirmwareCancel;
  end;

implementation

constructor TMNoteOutputPanel.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FModel := TMNoteOutputModel.Create;
  FModel.OnChanged := @ModelChanged;
end;

destructor TMNoteOutputPanel.Destroy;
begin
  FModel.OnChanged := nil;
  FModel.Free;
  inherited Destroy;
end;

procedure TMNoteOutputPanel.Initialize(AParent: TWinControl;
  AExistingBuildMemo: TMemo);
var
  Toolbar: TPanel;
  Page: TTabSheet;
  Channel: TMNoteOutputChannel;
begin
  Toolbar := TPanel.Create(Self);
  Toolbar.Parent := AParent;
  Toolbar.Align := alTop;
  Toolbar.BevelOuter := bvNone;
  Toolbar.Height := 60;

  FClearButton := TButton.Create(Self);
  FClearButton.Parent := Toolbar;
  FClearButton.Caption := 'Limpar canal';
  FClearButton.SetBounds(8, 4, 100, 24);
  FClearButton.OnClick := @ClearClick;

  FFamilyCombo := TComboBox.Create(Self);
  FFamilyCombo.Parent := Toolbar;
  FFamilyCombo.Style := csDropDownList;
  FFamilyCombo.SetBounds(116, 4, 115, 24);
  FFamilyCombo.Items.Add('AVR (Arduino)');
  FFamilyCombo.Items.Add('ESP32');
  FFamilyCombo.Items.Add('ARM');
  FFamilyCombo.Items.Add('PIC');
  FFamilyCombo.ItemIndex := 0;
  FFamilyCombo.OnChange := @FamilyChange;

  FBoardCombo := TComboBox.Create(Self);
  FBoardCombo.Parent := Toolbar;
  FBoardCombo.Style := csDropDown;
  FBoardCombo.SetBounds(237, 4, 170, 24);
  FBoardCombo.OnChange := @BoardChange;

  FBuildButton := TButton.Create(Self);
  FBuildButton.Parent := Toolbar;
  FBuildButton.Caption := 'Compilar';
  FBuildButton.SetBounds(413, 4, 82, 24);
  FBuildButton.OnClick := @FirmwareBuildClick;

  FCancelButton := TButton.Create(Self);
  FCancelButton.Parent := Toolbar;
  FCancelButton.Caption := 'Cancelar';
  FCancelButton.SetBounds(501, 4, 82, 24);
  FCancelButton.Enabled := False;
  FCancelButton.OnClick := @FirmwareCancelClick;

  FTargetLabel := TLabel.Create(Self);
  FTargetLabel.Parent := Toolbar;
  FTargetLabel.SetBounds(591, 8, 400, 18);

  FCompilerLabel := TLabel.Create(Self);
  FCompilerLabel.Parent := Toolbar;
  FCompilerLabel.Caption := 'Compilador:';
  FCompilerLabel.SetBounds(8, 36, 75, 18);

  FCompilerEdit := TEdit.Create(Self);
  FCompilerEdit.Parent := Toolbar;
  FCompilerEdit.SetBounds(88, 32, 340, 24);
  FCompilerEdit.TextHint := '(automático)';
  FCompilerEdit.OnChange := @CompilerEditChange;

  FCompilerBrowseBtn := TButton.Create(Self);
  FCompilerBrowseBtn.Parent := Toolbar;
  FCompilerBrowseBtn.Caption := 'Escolher...';
  FCompilerBrowseBtn.SetBounds(434, 32, 85, 24);
  FCompilerBrowseBtn.OnClick := @CompilerBrowseClick;

  FCompilerClearBtn := TButton.Create(Self);
  FCompilerClearBtn.Parent := Toolbar;
  FCompilerClearBtn.Caption := 'Auto';
  FCompilerClearBtn.SetBounds(525, 32, 58, 24);
  FCompilerClearBtn.OnClick := @CompilerClearClick;

  FamilyChange(Self);

  FPages := TPageControl.Create(Self);
  FPages.Parent := AParent;
  FPages.Align := alClient;
  for Channel := Low(TMNoteOutputChannel) to High(TMNoteOutputChannel) do
  begin
    Page := TTabSheet.Create(Self);
    Page.PageControl := FPages;
    Page.Caption := TMNoteOutputModel.ChannelName(Channel);
    if (Channel = mocBuild) and (AExistingBuildMemo <> nil) then
      FMemos[Channel] := AExistingBuildMemo
    else
      FMemos[Channel] := TMemo.Create(Self);
    FMemos[Channel].Parent := Page;
    FMemos[Channel].Align := alClient;
    FMemos[Channel].ReadOnly := True;
    FMemos[Channel].ScrollBars := ssAutoBoth;
    FMemos[Channel].WordWrap := False;
    FMemos[Channel].Visible := True;
  end;
  FPages.ActivePageIndex := Ord(mocBuild);
end;

procedure TMNoteOutputPanel.ModelChanged(Sender: TObject;
  AChannel: TMNoteOutputChannel);
begin
  if FMemos[AChannel] <> nil then
  begin
    FMemos[AChannel].Lines.Assign(FModel.LinesOf(AChannel));
    FMemos[AChannel].SelStart := Length(FMemos[AChannel].Text);
  end;
end;

function TMNoteOutputPanel.ActiveChannel: TMNoteOutputChannel;
begin
  Result := mocBuild;
  if (FPages <> nil) and (FPages.ActivePageIndex >= Ord(Low(TMNoteOutputChannel)))
    and (FPages.ActivePageIndex <= Ord(High(TMNoteOutputChannel))) then
    Result := TMNoteOutputChannel(FPages.ActivePageIndex);
end;

procedure TMNoteOutputPanel.ClearClick(Sender: TObject);
begin
  Clear(ActiveChannel);
end;

function TMNoteOutputPanel.SelectedFamily: TMNoteFirmwareFamily;
begin
  Result := ffAvr;
  if FFamilyCombo = nil then Exit;
  case FFamilyCombo.ItemIndex of
    1: Result := ffEsp32;
    2: Result := ffArm;
    3: Result := ffPic;
  else
    Result := ffAvr;
  end;
end;

function TMNoteOutputPanel.SelectedBoard: string;
begin
  if FBoardCombo <> nil then
    Result := Trim(FBoardCombo.Text)
  else
    Result := '';
  if Result = '' then
    Result := DefaultBoardForFamily(SelectedFamily);
end;

procedure TMNoteOutputPanel.UpdateTargetLabel;
var
  Info: string;
begin
  if FTargetLabel = nil then Exit;
  Info := 'Família: ' + FirmwareFamilyDisplayName(SelectedFamily) +
    ' | Placa: ' + SelectedBoard;
  if SelectedFamily = ffEsp32 then
    Info := Info + ' | Aviso: 1ª compilação ESP32 demora vários min';
  FTargetLabel.Caption := Info;
end;

function TMNoteOutputPanel.CustomCompilerPath: string;
begin
  if FCompilerEdit <> nil then
    Result := Trim(FCompilerEdit.Text)
  else
    Result := '';
end;

procedure TMNoteOutputPanel.FamilyChange(Sender: TObject);
begin
  if FBoardCombo <> nil then
  begin
    BoardsForFamily(SelectedFamily, FBoardCombo.Items);
    if FBoardCombo.Items.Count > 0 then
      FBoardCombo.ItemIndex := 0;
  end;
  if FCompilerEdit <> nil then
  begin
    FUpdatingCompiler := True;
    try
      FCompilerEdit.Text := LoadFirmwareCompilerPath(SelectedFamily);
    finally
      FUpdatingCompiler := False;
    end;
  end;
  UpdateTargetLabel;
end;

procedure TMNoteOutputPanel.BoardChange(Sender: TObject);
begin
  UpdateTargetLabel;
end;

procedure TMNoteOutputPanel.CompilerEditChange(Sender: TObject);
begin
  if FUpdatingCompiler then Exit;
  SaveFirmwareCompilerPath(SelectedFamily, CustomCompilerPath);
end;

procedure TMNoteOutputPanel.CompilerBrowseClick(Sender: TObject);
var
  Dlg: TOpenDialog;
begin
  Dlg := TOpenDialog.Create(Self);
  try
    Dlg.Title := 'Selecionar executável do compilador (' +
      FirmwareFamilyDisplayName(SelectedFamily) + ')';
    {$IFDEF WINDOWS}
    Dlg.Filter := 'Executáveis (*.exe)|*.exe|Todos (*.*)|*.*';
    {$ELSE}
    Dlg.Filter := 'Todos (*.*)|*.*';
    {$ENDIF}
    if (FCompilerEdit <> nil) and (Trim(FCompilerEdit.Text) <> '') then
      Dlg.FileName := Trim(FCompilerEdit.Text);
    if Dlg.Execute and (FCompilerEdit <> nil) then
      FCompilerEdit.Text := Dlg.FileName;
  finally
    Dlg.Free;
  end;
end;

procedure TMNoteOutputPanel.CompilerClearClick(Sender: TObject);
begin
  if FCompilerEdit <> nil then
    FCompilerEdit.Text := '';
end;

procedure TMNoteOutputPanel.FirmwareBuildClick(Sender: TObject);
begin
  if Assigned(FOnFirmwareBuild) then FOnFirmwareBuild(Self);
end;

procedure TMNoteOutputPanel.FirmwareCancelClick(Sender: TObject);
begin
  if Assigned(FOnFirmwareCancel) then FOnFirmwareCancel(Self);
end;

procedure TMNoteOutputPanel.SetBuildRunning(ARunning: Boolean);
begin
  if FBuildButton <> nil then FBuildButton.Enabled := not ARunning;
  if FCancelButton <> nil then FCancelButton.Enabled := ARunning;
end;

procedure TMNoteOutputPanel.Add(AChannel: TMNoteOutputChannel;
  const AText: string);
begin
  FModel.Add(AChannel, AText);
end;

procedure TMNoteOutputPanel.SetText(AChannel: TMNoteOutputChannel;
  const AText: string);
begin
  FModel.SetText(AChannel, AText);
end;

procedure TMNoteOutputPanel.Clear(AChannel: TMNoteOutputChannel);
begin
  FModel.Clear(AChannel);
end;

procedure TMNoteOutputPanel.Select(AChannel: TMNoteOutputChannel);
begin
  if FPages <> nil then FPages.ActivePageIndex := Ord(AChannel);
end;

end.
