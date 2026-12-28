unit multicad_aiconfig;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses Classes, multicad_text3d, multicad_textai;

type
  { qual IA faz um trabalho: a mesma da aba de texto, outro servico, ou (so no
    esqueleto) um servidor proprio com endereco, modelo e chave separados }
  TCadAIUse = (cauSame, cauOther, cauOwn);
  TCadAIChoice = record
    Use: TCadAIUse;
    Provider: TCadTextAIProvider;
    Model: string;
  end;

  TCadAIConfig = record
    { IA de Desenho 3D (STL) }
    Provider: TCadAIProvider;
    Models, Keys: array[TCadAIProvider] of string;
    { IA de Texto (LLM) }
    TextProvider: TCadTextAIProvider;
    TextModels: array[TCadTextAIProvider] of string;
    TextKeys: array[TCadTextAIProvider] of string;
    TextEndpoints: array[TCadTextAIProvider] of string;
    { quem escreve o script da peca, e quem propoe o esqueleto. Chave e endereco sao os do servico, acima }
    Script, Rig: TCadAIChoice;
    { servidor proprio do esqueleto: chat compativel com OpenAI }
    RigEndpoint, RigModel, RigKey: string;
  end;

{ o servico, o modelo, a chave e o endereco de uma escolha. Nao vale para cauOwn }
procedure CadAIPick(const C: TCadAIConfig; const W: TCadAIChoice; out P: TCadTextAIProvider; out AModel, AKey, AEndpoint: string);

function LoadCadAIConfig: TCadAIConfig;
function LoadCadAIConfigFrom(const FileName: string): TCadAIConfig;
procedure SaveCadAIConfigTo(const FileName: string; const Config: TCadAIConfig);
function EditCadAIConfig(Owner: TComponent; var Config: TCadAIConfig): Boolean;

implementation

uses
  {$IFDEF WINDOWS}Windows, Base64,{$ELSE}BaseUnix,{$ENDIF}
  SysUtils, IniFiles, LazFileUtils, LazUTF8, Forms, Controls, StdCtrls,
  ComCtrls, multicad_i18n, multicad_log;

const
  RigDefaultEndpoint = 'http://127.0.0.1:8095/v1/chat/completions';
  ModelVariables: array[TCadAIProvider] of string = ('MESHY_3D_MODEL', 'TRIPO3D_MODEL');

  UseCodes: array[TCadAIUse] of string = ('texto', 'outro', 'proprio');

procedure CadAIPick(const C: TCadAIConfig; const W: TCadAIChoice; out P: TCadTextAIProvider; out AModel, AKey, AEndpoint: string);
begin
  if W.Use = cauOther then begin P := W.Provider; AModel := CadTextAINormalizeModel(P, W.Model); end
  else begin P := C.TextProvider; AModel := C.TextModels[P]; end;
  AKey := C.TextKeys[P]; AEndpoint := C.TextEndpoints[P];
end;

function LoadChoice(Ini: TMemIniFile; const Section: string; ADefault: TCadAIUse): TCadAIChoice;
var U: TCadAIUse; S: string;
begin
  Result.Use := ADefault; S := Ini.ReadString(Section, 'uso', '');
  for U := Low(TCadAIUse) to High(TCadAIUse) do if S = UseCodes[U] then Result.Use := U;
  if not CadTextAIProviderFromName(Ini.ReadString(Section, 'servico', ''), Result.Provider) then
  begin Result.Provider := ctapOpenAI; if Result.Use = cauOther then Result.Use := ADefault; end;
  Result.Model := CadTextAINormalizeModel(Result.Provider, Ini.ReadString(Section, 'modelo_servico', ''));
end;

procedure SaveChoice(Ini: TMemIniFile; const Section: string; const W: TCadAIChoice);
begin
  Ini.WriteString(Section, 'uso', UseCodes[W.Use]); Ini.WriteString(Section, 'servico', CadTextAIProviderIDs[W.Provider]);
  Ini.WriteString(Section, 'modelo_servico', W.Model);
end;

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
  if Result.RigModel <> '' then Result.Rig.Use := cauOwn;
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
    { arquivo de antes das escolhas: quem tinha servidor proprio continua com ele }
    if Trim(Result.RigModel) <> '' then Result.Rig := LoadChoice(Ini, 'Esqueleto.IA', cauOwn)
    else Result.Rig := LoadChoice(Ini, 'Esqueleto.IA', cauSame);
    Result.Script := LoadChoice(Ini, 'Script.IA', cauSame);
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
    SaveChoice(Ini, 'Script.IA', Config.Script); SaveChoice(Ini, 'Esqueleto.IA', Config.Rig);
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

const
  UseTabs: array[0..1] of string = ('IA do Script', 'IA do Esqueleto');
  UseNames: array[0..1] of string = ('AIScript', 'AIRig');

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
    { Abas Script (0) e Esqueleto (1) }
    FUse, FUseModel: array[0..1] of TComboBox;
    FUseEndpoint, FUseKey: array[0..1] of TEdit;
    FUseNote: array[0..1] of TLabel;
    FShowing: Boolean;
    FStatus: TLabel;
    FDraft: TCadAIConfig;
    procedure Remember3DFields;
    procedure Show3DFields;
    procedure Provider3DChanged(Sender: TObject);
    procedure RememberTextFields;
    procedure ShowTextFields;
    procedure ProviderTextChanged(Sender: TObject);
    procedure TextTyped(Sender: TObject);
    function Choice(I: Integer): TCadAIChoice;
    procedure SetChoice(I: Integer; const W: TCadAIChoice);
    procedure ShowChoice(I: Integer);
    procedure UseChanged(Sender: TObject);
    procedure UseTyped(Sender: TObject);
  public
    constructor Create(AOwner: TComponent; const Config: TCadAIConfig); reintroduce;
    function Edit(var Config: TCadAIConfig): Boolean;
  end;

constructor TCadAIConfigDialog.Create(AOwner: TComponent; const Config: TCadAIConfig);
var
  Provider3D: TCadAIProvider;
  ProviderText: TCadTextAIProvider;
  TabText, Tab3D: TTabSheet;
  TabUse: array[0..1] of TTabSheet;
  I: Integer;
  Button: TButton;

  function PutLabel(AParent: TWinControl; const Text: string; Y: Integer): TLabel;
  begin
    Result := TLabel.Create(Self);
    Result.Parent := AParent;
    Result.Left := 12;
    Result.Top := Y;
    Result.Caption := Text;
  end;

  function PutEdit(AParent: TWinControl; const AName: string; Y: Integer): TEdit;
  begin
    Result := TEdit.Create(Self);
    Result.Name := AName;
    Result.Parent := AParent;
    Result.SetBounds(12, Y, 432, 26);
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

  for I := 0 to 1 do
  begin
    TabUse[I] := TTabSheet.Create(FTabs);
    TabUse[I].PageControl := FTabs;
    TabUse[I].Caption := CadTr(UseTabs[I]);
  end;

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

  { ---- Abas IA do Script e IA do Esqueleto ---- }
  for I := 0 to 1 do
  begin
    PutLabel(TabUse[I], CadTr('Provedor'), 6);
    FUse[I] := TComboBox.Create(Self);
    FUse[I].Name := UseNames[I] + 'Use'; FUse[I].Parent := TabUse[I]; FUse[I].SetBounds(12, 24, 432, 26);
    FUse[I].Style := csDropDownList; FUse[I].DropDownCount := 18; FUse[I].Tag := I;
    FUse[I].Items.Add(CadTr('A mesma da IA de Texto'));
    for ProviderText := Low(TCadTextAIProvider) to High(TCadTextAIProvider) do
      FUse[I].Items.Add(CadTextAIProviderNames[ProviderText]);
    if I = 1 then FUse[I].Items.Add(CadTr('Servidor próprio (compatível com OpenAI ou Ollama)'));
    PutLabel(TabUse[I], CadTr('Modelo'), 54);
    FUseModel[I] := TComboBox.Create(Self);
    FUseModel[I].Name := UseNames[I] + 'Model'; FUseModel[I].Parent := TabUse[I]; FUseModel[I].SetBounds(12, 72, 432, 26); FUseModel[I].Tag := I;
    PutLabel(TabUse[I], 'Endpoint / CLI', 102);
    FUseEndpoint[I] := PutEdit(TabUse[I], UseNames[I] + 'Endpoint', 120); FUseEndpoint[I].Tag := I;
    PutLabel(TabUse[I], CadTr('Chave API'), 150);
    FUseKey[I] := PutEdit(TabUse[I], UseNames[I] + 'Key', 168); FUseKey[I].Tag := I; FUseKey[I].PasswordChar := '*';
    FUseNote[I] := PutLabel(TabUse[I], '', 200);
    FUseNote[I].AutoSize := False; FUseNote[I].WordWrap := True; FUseNote[I].SetBounds(12, 200, 432, 36);
  end;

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
  for I := 0 to 1 do
  begin
    ShowChoice(I);
    FUse[I].OnChange := @UseChanged; FUseModel[I].OnChange := @UseTyped;
    FUseEndpoint[I].OnChange := @UseTyped; FUseKey[I].OnChange := @UseTyped;
  end;
  FModelText.OnChange := @TextTyped; FEndpointText.OnChange := @TextTyped; FKeyText.OnChange := @TextTyped;
  FProvidersText.OnChange := @ProviderTextChanged;
  FProviders3D.OnChange := @Provider3DChanged;
  ActiveControl := FProvidersText;
end;

{ as abas mostram a mesma chave e o mesmo endereco de cada servico: o que se digita
  numa vale na hora para as outras }
procedure TCadAIConfigDialog.TextTyped(Sender: TObject);
begin
  if FShowing then Exit;
  RememberTextFields; ShowChoice(0); ShowChoice(1);
end;

function TCadAIConfigDialog.Choice(I: Integer): TCadAIChoice;
begin
  if I = 0 then Result := FDraft.Script else Result := FDraft.Rig;
end;

procedure TCadAIConfigDialog.SetChoice(I: Integer; const W: TCadAIChoice);
begin
  if I = 0 then FDraft.Script := W else FDraft.Rig := W;
end;

procedure TCadAIConfigDialog.ShowChoice(I: Integer);
var W: TCadAIChoice; P: TCadTextAIProvider; M, K, E: string; N: Integer; Was: Boolean;
begin
  Was := FShowing; FShowing := True;
  try
    W := Choice(I); CadAIPick(FDraft, W, P, M, K, E);
    case W.Use of
      cauSame: FUse[I].ItemIndex := 0;
      cauOther: FUse[I].ItemIndex := 1 + Ord(P);
      cauOwn: begin FUse[I].ItemIndex := FUse[I].Items.Count - 1; M := FDraft.RigModel; K := FDraft.RigKey; E := FDraft.RigEndpoint; end;
    end;
    if (W.Use = cauOwn) or CadTextAIAllowsCustomModel[P] then FUseModel[I].Style := csDropDown else FUseModel[I].Style := csDropDownList;
    FUseModel[I].Items.Clear;
    if W.Use <> cauOwn then for N := 0 to CadTextAIModelCount(P) - 1 do FUseModel[I].Items.Add(CadTextAIModelAt(P, N));
    FUseModel[I].ItemIndex := FUseModel[I].Items.IndexOf(M);
    if FUseModel[I].Style = csDropDown then FUseModel[I].Text := M;
    FUseEndpoint[I].Text := E; FUseKey[I].Text := K;
    FUseModel[I].Enabled := W.Use <> cauSame; FUseEndpoint[I].Enabled := W.Use <> cauSame;
    FUseKey[I].Enabled := (W.Use = cauOwn) or ((W.Use = cauOther) and (P <> ctapAntigravity));
    case W.Use of
      cauSame: FUseNote[I].Caption := CadTr('Usa o que está na aba IA de Texto. Para trocar só aqui, escolha outro provedor.');
      cauOther: FUseNote[I].Caption := CadTr('A chave e o endereço são os mesmos desse provedor na aba IA de Texto.');
      cauOwn: FUseNote[I].Caption := CadTr('Endereço, modelo e chave só desta aba. Em servidor local a chave é opcional.');
    end;
  finally FShowing := Was; end;
end;

procedure TCadAIConfigDialog.UseChanged(Sender: TObject);
var W: TCadAIChoice; I, N: Integer;
begin
  if FShowing then Exit;
  I := TComponent(Sender).Tag; N := FUse[I].ItemIndex; if N < 0 then Exit;
  W := Choice(I);
  if N = 0 then W.Use := cauSame
  else if N > Ord(High(TCadTextAIProvider)) + 1 then W.Use := cauOwn
  else
  begin
    W.Use := cauOther; W.Provider := TCadTextAIProvider(N - 1);
    { comeca pelo modelo que este servico ja tem }
    W.Model := FDraft.TextModels[W.Provider];
  end;
  SetChoice(I, W); ShowChoice(I); FStatus.Caption := '';
end;

procedure TCadAIConfigDialog.UseTyped(Sender: TObject);
var W: TCadAIChoice; I: Integer;
begin
  if FShowing then Exit;
  I := TComponent(Sender).Tag; W := Choice(I);
  case W.Use of
    cauOther:
      begin
        W.Model := Trim(FUseModel[I].Text); SetChoice(I, W);
        FDraft.TextEndpoints[W.Provider] := CadTextAINormalizeEndpoint(W.Provider, FUseEndpoint[I].Text);
        FDraft.TextKeys[W.Provider] := Trim(FUseKey[I].Text);
        FShowing := True;
        try if FDraft.TextProvider = W.Provider then ShowTextFields; ShowChoice(1 - I);
        finally FShowing := False; end;
      end;
    cauOwn:
      begin
        FDraft.RigEndpoint := Trim(FUseEndpoint[I].Text); FDraft.RigModel := Trim(FUseModel[I].Text); FDraft.RigKey := Trim(FUseKey[I].Text);
      end;
  end;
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
  Was: Boolean;
begin
  Was := FShowing; FShowing := True;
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
  FShowing := Was;
end;

procedure TCadAIConfigDialog.ProviderTextChanged(Sender: TObject);
begin
  if FProvidersText.ItemIndex < 0 then Exit;
  RememberTextFields;
  FDraft.TextProvider := TCadTextAIProvider(FProvidersText.ItemIndex);
  ShowTextFields; ShowChoice(0); ShowChoice(1);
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
    FStatus.Caption := '';
    if (FDraft.Rig.Use = cauOwn) and (Trim(FDraft.RigModel) = '') then
      FStatus.Caption := CadTr('Informe o modelo do servidor próprio, na aba IA do Esqueleto.');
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
