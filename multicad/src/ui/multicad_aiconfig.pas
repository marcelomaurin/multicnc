unit multicad_aiconfig;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses Classes, multicad_text3d, multicad_textai;

type
  TCadAIConfig = record
    { IA de Desenho 3D (STL) }
    Provider: TCadAIProvider;
    Models, Keys: array[TCadAIProvider] of string;
    { IA de Texto (LLM) }
    TextProvider: TCadTextAIProvider;
    TextModels: array[TCadTextAIProvider] of string;
    TextKeys: array[TCadTextAIProvider] of string;
    TextEndpoints: array[TCadTextAIProvider] of string;
    { IA do esqueleto dos avatares: chat compativel com OpenAI }
    RigEndpoint, RigModel, RigKey: string;
  end;

function LoadCadAIConfig: TCadAIConfig;
function LoadCadAIConfigFrom(const FileName: string): TCadAIConfig;
procedure SaveCadAIConfigTo(const FileName: string; const Config: TCadAIConfig);
function EditCadAIConfig(Owner: TComponent; var Config: TCadAIConfig): Boolean;

implementation

uses
  {$IFDEF WINDOWS}Windows, Base64,{$ELSE}BaseUnix,{$ENDIF}
  SysUtils, IniFiles, LazFileUtils, LazUTF8, Forms, Controls, StdCtrls,
  ComCtrls, multicad_log;

const
  RigDefaultEndpoint = 'http://127.0.0.1:8095/v1/chat/completions';
  ModelVariables: array[TCadAIProvider] of string = ('MESHY_3D_MODEL', 'TRIPO3D_MODEL');

{$IFDEF WINDOWS}
type
  TDataBlob = record
    Size: DWORD;
    Data: PByte;
  end;

function CryptProtectData(var Input: TDataBlob; Description: PWideChar;
  Entropy, Reserved, Prompt: Pointer; Flags: DWORD; var Output: TDataBlob): BOOL;
  stdcall; external 'crypt32.dll';
function CryptUnprotectData(var Input: TDataBlob; Description, Entropy,
  Reserved, Prompt: Pointer; Flags: DWORD; var Output: TDataBlob): BOOL;
  stdcall; external 'crypt32.dll';

function ConvertKey(const Key: string; Protect: Boolean): string;
var
  Input, Output: TDataBlob;
  Data: RawByteString;
  OK: BOOL;
begin
  if Key = '' then Exit('');
  if Protect then Data := Key else Data := DecodeStringBase64(Key, True);
  Input.Size := Length(Data);
  Input.Data := PByte(Pointer(Data));
  Output := Default(TDataBlob);
  if Protect then
    OK := CryptProtectData(Input, 'MultiCAD', nil, nil, nil, 1, Output)
  else
    OK := CryptUnprotectData(Input, nil, nil, nil, nil, 1, Output);
  if not OK then raise Exception.Create('Não foi possível acessar a chave protegida no Windows.');
  try
    SetString(Result, PChar(Output.Data), Output.Size);
    if Protect then Result := EncodeStringBase64(Result);
  finally
    if not Protect and (Output.Size > 0) then FillChar(Output.Data^, Output.Size, 0);
    LocalFree(HLOCAL(Output.Data));
  end;
end;
{$ENDIF}

function ConfigPath: string;
var Dir: string;
begin
  {$IFDEF WINDOWS}
  Dir := GetEnvironmentVariableUTF8('LOCALAPPDATA');
  if Dir = '' then raise Exception.Create('O Windows não informou a pasta LocalAppData.');
  {$ELSE}
  Dir := GetEnvironmentVariableUTF8('XDG_CONFIG_HOME');
  if Dir = '' then Dir := IncludeTrailingPathDelimiter(GetUserDir) + '.config';
  {$ENDIF}
  Result := IncludeTrailingPathDelimiter(Dir) + 'MultiCAD' + PathDelim +
    'privado' + PathDelim + 'configuracao-ia.ini';
end;

function LoadCadAIConfigFrom(const FileName: string): TCadAIConfig;
var
  Ini: TMemIniFile;
  Section: string;
  Provider: TCadAIProvider;
  TextProv: TCadTextAIProvider;
begin
  Result := Default(TCadAIConfig);
  for Provider := Low(TCadAIProvider) to High(TCadAIProvider) do
  begin
    Result.Models[Provider] := CadAINormalizeModel(Provider,
      GetEnvironmentVariableUTF8(ModelVariables[Provider]));
  end;
  for TextProv := Low(TCadTextAIProvider) to High(TCadTextAIProvider) do
  begin
    Result.TextModels[TextProv] := CadTextAIDefaultModel(TextProv);
    Result.TextEndpoints[TextProv] := CadTextAIDefaultEndpoints[TextProv];
  end;
  Result.RigEndpoint := Trim(GetEnvironmentVariableUTF8('MULTICAD_RIG_ENDPOINT'));
  if Result.RigEndpoint = '' then Result.RigEndpoint := RigDefaultEndpoint;
  Result.RigModel := Trim(GetEnvironmentVariableUTF8('MULTICAD_RIG_MODEL'));
  Result.RigKey := Trim(GetEnvironmentVariableUTF8('MULTICAD_RIG_KEY'));
  if not FileExistsUTF8(FileName) then Exit;
  Ini := TMemIniFile.Create(FileName);
  try
    if SameText(Ini.ReadString('Geral', 'stl', 'Meshy'), 'Tripo') then
      Result.Provider := capTripo;
    if not CadTextAIProviderFromName(Ini.ReadString('Geral', 'texto', 'OpenAI'), Result.TextProvider) then
      Result.TextProvider := ctapOpenAI;

    for Provider := Low(TCadAIProvider) to High(TCadAIProvider) do
    begin
      Section := 'STL.' + CadAIProviderNames[Provider];
      Result.Models[Provider] := CadAINormalizeModel(Provider,
        Ini.ReadString(Section, 'modelo', Result.Models[Provider]));
      {$IFDEF WINDOWS}
      try
        Result.Keys[Provider] := ConvertKey(Ini.ReadString(Section, 'chave_dpapi', ''), False);
        while (Pos('AQAA', Result.Keys[Provider]) = 1) and (Length(Result.Keys[Provider]) > 64) do
          Result.Keys[Provider] := ConvertKey(Result.Keys[Provider], False);
      except
        on E: Exception do
        begin
          Result.Keys[Provider] := '';
          CadLog('AI.CONFIG.KEY_ERR', CadAIProviderNames[Provider] + ': ' + E.Message);
        end;
      end;
      {$ENDIF}
    end;

    for TextProv := Low(TCadTextAIProvider) to High(TCadTextAIProvider) do
    begin
      Section := 'Texto.' + CadTextAIProviderIDs[TextProv];
      Result.TextModels[TextProv] := CadTextAINormalizeModel(TextProv,
        Ini.ReadString(Section, 'modelo', Result.TextModels[TextProv]));
      Result.TextEndpoints[TextProv] := CadTextAINormalizeEndpoint(TextProv,
        Ini.ReadString(Section, 'endpoint', Result.TextEndpoints[TextProv]));
      {$IFDEF WINDOWS}
      try
        Result.TextKeys[TextProv] := ConvertKey(Ini.ReadString(Section, 'chave_dpapi', ''), False);
        while (Pos('AQAA', Result.TextKeys[TextProv]) = 1) and (Length(Result.TextKeys[TextProv]) > 64) do
          Result.TextKeys[TextProv] := ConvertKey(Result.TextKeys[TextProv], False);
      except
        on E: Exception do
        begin
          Result.TextKeys[TextProv] := '';
          CadLog('AI.TEXT.KEY_ERR', CadTextAIProviderIDs[TextProv] + ': ' + E.Message);
        end;
      end;
      {$ENDIF}
    end;

    Result.RigEndpoint := Ini.ReadString('Esqueleto.IA', 'endpoint', Result.RigEndpoint);
    Result.RigModel := Ini.ReadString('Esqueleto.IA', 'modelo', Result.RigModel);
    {$IFDEF WINDOWS}
    if Ini.ReadString('Esqueleto.IA', 'chave_dpapi', '') <> '' then
    try
      Result.RigKey := ConvertKey(Ini.ReadString('Esqueleto.IA', 'chave_dpapi', ''), False);
    except
      on E: Exception do
      begin
        Result.RigKey := '';
        CadLog('AI.RIG.KEY_ERR', E.Message);
      end;
    end;
    {$ENDIF}

    CadLog('AI.CONFIG.LOAD', Format('stl=%s texto=%s text_model=%s',
      [CadAIProviderNames[Result.Provider],
       CadTextAIProviderIDs[Result.TextProvider],
       Result.TextModels[Result.TextProvider]]));
  finally
    Ini.Free;
  end;
end;

function LoadCadAIConfig: TCadAIConfig;
begin
  Result := LoadCadAIConfigFrom(ConfigPath);
end;

procedure SaveCadAIConfigTo(const FileName: string; const Config: TCadAIConfig);
var
  Ini: TMemIniFile;
  Lines: TStringList;
  Temp, Section: string;
  Provider: TCadAIProvider;
  TextProv: TCadTextAIProvider;
  ID: TGUID;
begin
  if not ForceDirectoriesUTF8(ExtractFileDir(FileName)) then
    raise Exception.Create('Não foi possível criar a pasta privada do MultiCAD.');
  if CreateGUID(ID) <> 0 then raise Exception.Create('Falha ao criar o arquivo temporário.');
  Temp := FileName + GUIDToString(ID) + '.tmp';
  Ini := TMemIniFile.Create('');
  Lines := TStringList.Create;
  try
    Ini.WriteString('Geral', 'stl', CadAIProviderNames[Config.Provider]);
    Ini.WriteString('Geral', 'texto', CadTextAIProviderIDs[Config.TextProvider]);
    for Provider := Low(TCadAIProvider) to High(TCadAIProvider) do
    begin
      Section := 'STL.' + CadAIProviderNames[Provider];
      Ini.WriteString(Section, 'modelo', Config.Models[Provider]);
      {$IFDEF WINDOWS}
      Ini.WriteString(Section, 'chave_dpapi', ConvertKey(Config.Keys[Provider], True));
      {$ENDIF}
    end;
    for TextProv := Low(TCadTextAIProvider) to High(TCadTextAIProvider) do
    begin
      Section := 'Texto.' + CadTextAIProviderIDs[TextProv];
      Ini.WriteString(Section, 'modelo', Config.TextModels[TextProv]);
      Ini.WriteString(Section, 'endpoint', Config.TextEndpoints[TextProv]);
      {$IFDEF WINDOWS}
      Ini.WriteString(Section, 'chave_dpapi', ConvertKey(Config.TextKeys[TextProv], True));
      {$ENDIF}
    end;
    Ini.WriteString('Esqueleto.IA', 'endpoint', Config.RigEndpoint);
    Ini.WriteString('Esqueleto.IA', 'modelo', Config.RigModel);
    {$IFDEF WINDOWS}
    Ini.WriteString('Esqueleto.IA', 'chave_dpapi', ConvertKey(Config.RigKey, True));
    {$ENDIF}
    Ini.GetStrings(Lines);
    Lines.SaveToFile(Temp);
    {$IFDEF WINDOWS}
    if not MoveFileExW(PWideChar(UTF8Decode(Temp)), PWideChar(UTF8Decode(FileName)),
      MOVEFILE_REPLACE_EXISTING) then RaiseLastOSError;
    {$ELSE}
    if FpChmod(Temp, &600) <> 0 then RaiseLastOSError;
    if not RenameFileUTF8(Temp, FileName) then RaiseLastOSError;
    {$ENDIF}
    CadLog('AI.CONFIG.SAVE', Format('stl=%s texto=%s text_model=%s',
      [CadAIProviderNames[Config.Provider],
       CadTextAIProviderIDs[Config.TextProvider],
       Config.TextModels[Config.TextProvider]]));
  finally
    Lines.Free;
    Ini.Free;
    if FileExistsUTF8(Temp) then DeleteFileUTF8(Temp);
  end;
end;

procedure SaveCadAIConfig(const Config: TCadAIConfig);
begin
  SaveCadAIConfigTo(ConfigPath, Config);
end;

type
  TCadAIConfigDialog = class(TForm)
  private
    FTabs: TPageControl;
    { Aba 3D }
    FProviders3D, FModel3D: TComboBox;
    FKey3D: TEdit;
    FModelLabel3D, FKeyLabel3D: TLabel;
    { Aba Texto }
    FProvidersText, FModelText: TComboBox;
    FEndpointText, FKeyText: TEdit;
    FModelLabelText, FEndpointLabelText, FKeyLabelText: TLabel;
    { Aba Esqueleto }
    FRigEndpoint, FRigModel, FRigKey: TEdit;
    FStatus: TLabel;
    FDraft: TCadAIConfig;
    procedure Remember3DFields;
    procedure Show3DFields;
    procedure Provider3DChanged(Sender: TObject);
    procedure RememberTextFields;
    procedure ShowTextFields;
    procedure ProviderTextChanged(Sender: TObject);
  public
    constructor Create(AOwner: TComponent; const Config: TCadAIConfig); reintroduce;
    function Edit(var Config: TCadAIConfig): Boolean;
  end;

constructor TCadAIConfigDialog.Create(AOwner: TComponent; const Config: TCadAIConfig);
var
  Provider3D: TCadAIProvider;
  ProviderText: TCadTextAIProvider;
  TabText, Tab3D, TabRig: TTabSheet;
  Button: TButton;

  function PutLabel(AParent: TWinControl; const Text: string; Y: Integer): TLabel;
  begin
    Result := TLabel.Create(Self);
    Result.Parent := AParent;
    Result.Left := 12;
    Result.Top := Y;
    Result.Caption := Text;
  end;

  function PutEdit(AParent: TWinControl; const AName, AText: string; Y: Integer): TEdit;
  begin
    Result := TEdit.Create(Self);
    Result.Name := AName;
    Result.Parent := AParent;
    Result.SetBounds(12, Y, 432, 26);
    Result.Text := AText;
  end;

  function PutButton(const Text: string; X, Y, Value: Integer): TButton;
  begin
    Result := TButton.Create(Self);
    Result.Parent := Self;
    Result.SetBounds(X, Y, 100, 28);
    Result.Caption := Text;
    Result.ModalResult := Value;
  end;

begin
  inherited CreateNew(AOwner);
  FDraft := Config;
  Caption := 'MultiCAD · Configuração da IA';
  BorderStyle := bsDialog;
  Position := poOwnerFormCenter;
  ClientWidth := 488;
  ClientHeight := 378;

  FTabs := TPageControl.Create(Self);
  FTabs.Parent := Self;
  FTabs.SetBounds(12, 12, 464, 272);

  TabText := TTabSheet.Create(FTabs);
  TabText.PageControl := FTabs;
  TabText.Caption := 'IA de Texto';

  Tab3D := TTabSheet.Create(FTabs);
  Tab3D.PageControl := FTabs;
  Tab3D.Caption := 'IA de Desenho 3D';

  TabRig := TTabSheet.Create(FTabs);
  TabRig.PageControl := FTabs;
  TabRig.Caption := 'IA do Esqueleto';

  { ---- Aba IA de Texto ---- }
  PutLabel(TabText, 'Provedor padrão (Texto)', 10);
  FProvidersText := TComboBox.Create(Self);
  FProvidersText.Name := 'AITextProvider';
  FProvidersText.Parent := TabText;
  FProvidersText.SetBounds(12, 30, 432, 26);
  FProvidersText.Style := csDropDownList;
  for ProviderText := Low(TCadTextAIProvider) to High(TCadTextAIProvider) do
    FProvidersText.Items.Add(CadTextAIProviderNames[ProviderText]);
  FProvidersText.ItemIndex := Ord(FDraft.TextProvider);

  FModelLabelText := PutLabel(TabText, '', 64);
  FModelText := TComboBox.Create(Self);
  FModelText.Name := 'AITextModel';
  FModelText.Parent := TabText;
  FModelText.SetBounds(12, 84, 432, 26);

  FEndpointLabelText := PutLabel(TabText, 'Endpoint / CLI', 118);
  FEndpointText := TEdit.Create(Self);
  FEndpointText.Name := 'AITextEndpoint';
  FEndpointText.Parent := TabText;
  FEndpointText.SetBounds(12, 138, 432, 26);

  FKeyLabelText := PutLabel(TabText, '', 172);
  FKeyText := TEdit.Create(Self);
  FKeyText.Name := 'AITextKey';
  FKeyText.Parent := TabText;
  FKeyText.SetBounds(12, 192, 432, 26);
  FKeyText.PasswordChar := '*';

  { ---- Aba IA de Desenho 3D ---- }
  PutLabel(Tab3D, 'Provedor padrão (Desenho 3D)', 10);
  FProviders3D := TComboBox.Create(Self);
  FProviders3D.Name := 'AIProvider';
  FProviders3D.Parent := Tab3D;
  FProviders3D.SetBounds(12, 30, 432, 26);
  FProviders3D.Style := csDropDownList;
  for Provider3D := Low(TCadAIProvider) to High(TCadAIProvider) do
    FProviders3D.Items.Add(CadAIProviderNames[Provider3D]);
  FProviders3D.ItemIndex := Ord(FDraft.Provider);

  FModelLabel3D := PutLabel(Tab3D, '', 64);
  FModel3D := TComboBox.Create(Self);
  FModel3D.Name := 'AIModel';
  FModel3D.Parent := Tab3D;
  FModel3D.SetBounds(12, 84, 432, 26);
  FModel3D.Style := csDropDownList;

  FKeyLabel3D := PutLabel(Tab3D, '', 118);
  FKey3D := TEdit.Create(Self);
  FKey3D.Name := 'AIKey';
  FKey3D.Parent := Tab3D;
  FKey3D.SetBounds(12, 138, 432, 26);
  FKey3D.PasswordChar := '*';

  { ---- Aba IA do Esqueleto (avatares) ---- }
  PutLabel(TabRig, 'Endpoint de chat (compatível com OpenAI ou Ollama)', 10);
  FRigEndpoint := PutEdit(TabRig, 'AIRigEndpoint', FDraft.RigEndpoint, 30);
  PutLabel(TabRig, 'Modelo de linguagem', 64);
  FRigModel := PutEdit(TabRig, 'AIRigModel', FDraft.RigModel, 84);
  FRigModel.TextHint := 'Nome exato do modelo no servidor';
  PutLabel(TabRig, 'Chave API (opcional para servidor local)', 118);
  FRigKey := PutEdit(TabRig, 'AIRigKey', FDraft.RigKey, 138);
  FRigKey.PasswordChar := '*';

  {$IFDEF WINDOWS}
  PutLabel(Self, 'As chaves ficam protegidas no perfil do Windows.', 292);
  {$ELSE}
  PutLabel(Self, 'As chaves digitadas valem para esta sessão.', 292);
  {$ENDIF}
  FStatus := PutLabel(Self, '', 312);
  FStatus.AutoSize := False;
  FStatus.Width := 464;
  FStatus.Height := 24;
  FStatus.WordWrap := True;

  Button := PutButton('Cancelar', 270, 340, mrCancel);
  Button.Cancel := True;
  Button := PutButton('Salvar', 376, 340, mrOk);
  Button.Default := True;

  ShowTextFields;
  Show3DFields;
  FProvidersText.OnChange := @ProviderTextChanged;
  FProviders3D.OnChange := @Provider3DChanged;
  ActiveControl := FProvidersText;
end;

procedure TCadAIConfigDialog.Remember3DFields;
begin
  FDraft.Models[FDraft.Provider] := CadAINormalizeModel(FDraft.Provider, FModel3D.Text);
  FDraft.Keys[FDraft.Provider] := Trim(FKey3D.Text);
end;

procedure TCadAIConfigDialog.Show3DFields;
var
  I: Integer;
  ProviderName, SelectedModel: string;
begin
  ProviderName := CadAIProviderNames[FDraft.Provider];
  SelectedModel := CadAINormalizeModel(FDraft.Provider, FDraft.Models[FDraft.Provider]);
  FDraft.Models[FDraft.Provider] := SelectedModel;
  FModelLabel3D.Caption := 'Modelo ' + ProviderName;
  FModel3D.Items.BeginUpdate;
  try
    FModel3D.Items.Clear;
    for I := 0 to CadAIModelCount(FDraft.Provider) - 1 do
      FModel3D.Items.Add(CadAIModelAt(FDraft.Provider, I));
    FModel3D.ItemIndex := FModel3D.Items.IndexOf(SelectedModel);
    if (FModel3D.ItemIndex < 0) and (FModel3D.Items.Count > 0) then
      FModel3D.ItemIndex := 0;
  finally
    FModel3D.Items.EndUpdate;
  end;

  FKeyLabel3D.Caption := 'Chave API ' + ProviderName;
  FKey3D.Text := FDraft.Keys[FDraft.Provider];
  FKey3D.TextHint := CadAIKeyVariables[FDraft.Provider];
end;

procedure TCadAIConfigDialog.Provider3DChanged(Sender: TObject);
begin
  if FProviders3D.ItemIndex < 0 then Exit;
  Remember3DFields;
  FDraft.Provider := TCadAIProvider(FProviders3D.ItemIndex);
  Show3DFields;
  FStatus.Caption := '';
end;

procedure TCadAIConfigDialog.RememberTextFields;
begin
  FDraft.TextModels[FDraft.TextProvider] := CadTextAINormalizeModel(FDraft.TextProvider, FModelText.Text);
  FDraft.TextEndpoints[FDraft.TextProvider] := CadTextAINormalizeEndpoint(FDraft.TextProvider, FEndpointText.Text);
  FDraft.TextKeys[FDraft.TextProvider] := Trim(FKeyText.Text);
end;

procedure TCadAIConfigDialog.ShowTextFields;
var
  I: Integer;
  ProviderName, SelectedModel: string;
begin
  ProviderName := CadTextAIProviderNames[FDraft.TextProvider];
  SelectedModel := CadTextAINormalizeModel(FDraft.TextProvider, FDraft.TextModels[FDraft.TextProvider]);
  FDraft.TextModels[FDraft.TextProvider] := SelectedModel;
  FModelLabelText.Caption := 'Modelo ' + ProviderName;
  if CadTextAIAllowsCustomModel[FDraft.TextProvider] then
    FModelText.Style := csDropDown
  else
    FModelText.Style := csDropDownList;
  FModelText.Items.BeginUpdate;
  try
    FModelText.Items.Clear;
    for I := 0 to CadTextAIModelCount(FDraft.TextProvider) - 1 do
      FModelText.Items.Add(CadTextAIModelAt(FDraft.TextProvider, I));
    FModelText.ItemIndex := FModelText.Items.IndexOf(SelectedModel);
    if CadTextAIAllowsCustomModel[FDraft.TextProvider] then
      FModelText.Text := SelectedModel
    else if (FModelText.ItemIndex < 0) and (FModelText.Items.Count > 0) then
      FModelText.ItemIndex := 0;
  finally
    FModelText.Items.EndUpdate;
  end;

  if FDraft.TextProvider = ctapAntigravity then
  begin
    FEndpointLabelText.Caption := 'Caminho do CLI agy (vazio = detectar automaticamente)';
    FEndpointText.TextHint := 'agy.exe';
  end
  else
  begin
    FEndpointLabelText.Caption := 'Endpoint';
    FEndpointText.TextHint := CadTextAIDefaultEndpoints[FDraft.TextProvider];
  end;
  FEndpointText.Text := CadTextAINormalizeEndpoint(FDraft.TextProvider, FDraft.TextEndpoints[FDraft.TextProvider]);

  if CadTextAIRequiresKey[FDraft.TextProvider] then
  begin
    FKeyLabelText.Caption := 'Chave API ' + ProviderName;
    FKeyText.Enabled := True;
    FKeyText.TextHint := CadTextAIKeyVariables[FDraft.TextProvider];
  end
  else
  begin
    FKeyLabelText.Caption := 'Chave API ' + ProviderName + ' (opcional)';
    FKeyText.Enabled := FDraft.TextProvider <> ctapAntigravity;
    FKeyText.TextHint := 'Opcional para provedor local/CLI';
  end;
  FKeyText.Text := FDraft.TextKeys[FDraft.TextProvider];
end;

procedure TCadAIConfigDialog.ProviderTextChanged(Sender: TObject);
begin
  if FProvidersText.ItemIndex < 0 then Exit;
  RememberTextFields;
  FDraft.TextProvider := TCadTextAIProvider(FProvidersText.ItemIndex);
  ShowTextFields;
  FStatus.Caption := '';
end;

function TCadAIConfigDialog.Edit(var Config: TCadAIConfig): Boolean;
var
  Provider3D: TCadAIProvider;
  ProviderText: TCadTextAIProvider;
  Model, Key: string;
begin
  Result := False;
  while ShowModal = mrOk do
  begin
    RememberTextFields;
    Remember3DFields;
    FDraft.RigEndpoint := Trim(FRigEndpoint.Text);
    FDraft.RigModel := Trim(FRigModel.Text);
    FDraft.RigKey := Trim(FRigKey.Text);
    FStatus.Caption := '';
    if (Pos(#10, FDraft.RigKey) > 0) or (Pos(#13, FDraft.RigKey) > 0) or (Pos(#0, FDraft.RigKey) > 0) then
      FStatus.Caption := 'Confira a chave da IA do esqueleto.';
    if FStatus.Caption <> '' then Continue;
    for ProviderText := Low(TCadTextAIProvider) to High(TCadTextAIProvider) do
    begin
      Model := FDraft.TextModels[ProviderText];
      Key := FDraft.TextKeys[ProviderText];
      if not CadTextAIModelCompatible(ProviderText, Model) then
      begin
        FStatus.Caption := 'O modelo "' + Model + '" não é compatível com ' +
          CadTextAIProviderNames[ProviderText] + '.';
        Break;
      end;
      if (Pos(#10, Key) > 0) or (Pos(#13, Key) > 0) or (Pos(#0, Key) > 0) then
      begin
        FStatus.Caption := 'Confira a chave de ' + CadTextAIProviderNames[ProviderText] + '.';
        Break;
      end;
      if (Pos('AQAA', Key) = 1) and (Length(Key) > 64) then
      begin
        FStatus.Caption := 'Cole a chave API original de ' + CadTextAIProviderNames[ProviderText] +
          ', não o bloco criptografado (AQAA...).';
        Break;
      end;
    end;
    if FStatus.Caption <> '' then Continue;

    for Provider3D := Low(TCadAIProvider) to High(TCadAIProvider) do
    begin
      Model := FDraft.Models[Provider3D];
      Key := FDraft.Keys[Provider3D];
      if not CadAIModelCompatible(Provider3D, Model) then
      begin
        FStatus.Caption := 'O modelo "' + Model + '" não é compatível com ' +
          CadAIProviderNames[Provider3D] + '.';
        Break;
      end;
      if (Pos(#10, Key) > 0) or (Pos(#13, Key) > 0) or (Pos(#0, Key) > 0) then
      begin
        FStatus.Caption := 'Confira a chave de ' + CadAIProviderNames[Provider3D] + '.';
        Break;
      end;
      if (Pos('AQAA', Key) = 1) and (Length(Key) > 64) then
      begin
        FStatus.Caption := 'Cole a chave API original de ' + CadAIProviderNames[Provider3D] +
          ', não o bloco criptografado (AQAA...).';
        Break;
      end;
      if (Provider3D = capTripo) and (Pos('tcli_', Key) = 1) then
      begin
        FStatus.Caption := 'Na Tripo, use a chave secreta (tsk_...), não o client_id (tcli_...).';
        Break;
      end;
    end;
    if FStatus.Caption <> '' then Continue;
    try
      SaveCadAIConfig(FDraft);
      Config := FDraft;
      Exit(True);
    except
      on E: Exception do FStatus.Caption := E.Message;
    end;
  end;
end;

function EditCadAIConfig(Owner: TComponent; var Config: TCadAIConfig): Boolean;
var Dialog: TCadAIConfigDialog;
begin
  Dialog := TCadAIConfigDialog.Create(Owner, Config);
  try
    Result := Dialog.Edit(Config);
  finally
    Dialog.Free;
  end;
end;

end.
