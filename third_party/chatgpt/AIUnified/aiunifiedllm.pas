unit aiunifiedllm;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, IniFiles, LResources, aibase, aillmproviders, aicapabilities,
  aimodelrouter;

type
  TAIUnifiedLLM = class(TAIBaseComponent)
  private
    FProviderKind: TAILLMProviderKind;
    FEndpoint: string;
    FToken: string;
    FModel: string;
    FWorkingDir: string;
    FAgentMode: string;
    FSystemPrompt: string;
    FTimeout: Integer;
    FMaxTokens: Integer;
    FTemperature: Double;
    FStream: Boolean;
    FAutoRoute: Boolean;
    FPreferLocal: Boolean;
    FRequiredCapabilities: TAICapabilities;
    FRouter: TAIModelRouter;
    FOnStreamData: TAILLMStreamDataEvent;
    FProvider: IAILLMProvider;
    FImageBase64: string;
    FImageMimeType: string;
    procedure ApplyRouter;
    procedure SetRouter(AValue: TAIModelRouter);
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    procedure Cancel;
    procedure SetImageBase64(const ABase64: string; const AMimeType: string = 'image/jpeg');
    procedure ClearImage;
    function Ask(const AUserPrompt: string): Boolean;
    function AskWithImage(const AUserPrompt, ABase64: string; const AMimeType: string = 'image/jpeg'): Boolean;
    function AskText(const AUserPrompt: string): string;
    function ProviderCapabilities: TAICapabilities;
    function Supports(ACapability: TAICapability): Boolean;
    function LoadFromIni(const AFileName: string): Boolean;
    function SaveToIni(const AFileName: string): Boolean;
    function LoadConfigFromAppData(const AAppName: string = 'ChatGPT'): Boolean;
    function SaveConfigToAppData(const AAppName: string = 'ChatGPT'): Boolean;
    property RequiredCapabilities: TAICapabilities read FRequiredCapabilities write FRequiredCapabilities;
  published
    property ProviderKind: TAILLMProviderKind read FProviderKind write FProviderKind default llmOpenAICompatible;
    property Endpoint: string read FEndpoint write FEndpoint;
    property Token: string read FToken write FToken stored False;
    property Model: string read FModel write FModel;
    { so os provedores de conta: pasta que o programa oficial usa e, no Antigravity, o modo }
    property WorkingDir: string read FWorkingDir write FWorkingDir;
    property AgentMode: string read FAgentMode write FAgentMode;
    property SystemPrompt: string read FSystemPrompt write FSystemPrompt;
    property Timeout: Integer read FTimeout write FTimeout default 120000;
    property MaxTokens: Integer read FMaxTokens write FMaxTokens default 1000;
    property Temperature: Double read FTemperature write FTemperature;
    property Stream: Boolean read FStream write FStream default False;
    property AutoRoute: Boolean read FAutoRoute write FAutoRoute default False;
    property PreferLocal: Boolean read FPreferLocal write FPreferLocal default True;
    property Router: TAIModelRouter read FRouter write SetRouter;
    property OnStreamData: TAILLMStreamDataEvent read FOnStreamData write FOnStreamData;
  end;

procedure Register;

implementation

{$IFDEF WINDOWS}
uses
  Windows, Base64;
{$ELSE}
{$IFDEF UNIX}
uses
  BaseUnix;
{$ENDIF}
{$ENDIF}

const
  DPAPI_TOKEN_PREFIX = 'dpapi:';

{$IFDEF WINDOWS}
type
  TAIDataBlob = record
    cbData: DWORD;
    pbData: PByte;
  end;

function CryptProtectData(var pDataIn: TAIDataBlob; szDataDescr: PWideChar;
  pOptionalEntropy, pvReserved, pPromptStruct: Pointer; dwFlags: DWORD;
  var pDataOut: TAIDataBlob): BOOL; stdcall; external 'crypt32.dll';
function CryptUnprotectData(var pDataIn: TAIDataBlob; ppszDataDescr,
  pOptionalEntropy, pvReserved, pPromptStruct: Pointer; dwFlags: DWORD;
  var pDataOut: TAIDataBlob): BOOL; stdcall; external 'crypt32.dll';

function ProtectTokenForIni(const APlainToken: string): string;
var
  LIn, LOut: TAIDataBlob;
  LRaw: RawByteString;
begin
  if APlainToken = '' then
    Exit('');
  LRaw := APlainToken;
  LIn.cbData := Length(LRaw);
  LIn.pbData := PByte(Pointer(LRaw));
  FillChar(LOut, SizeOf(LOut), 0);
  if not CryptProtectData(LIn, 'AIUnifiedLLM', nil, nil, nil, 1 {CRYPTPROTECT_UI_FORBIDDEN}, LOut) then
    raise Exception.Create('Failed to protect API token with Windows DPAPI.');
  try
    SetString(LRaw, PAnsiChar(LOut.pbData), LOut.cbData);
    Result := DPAPI_TOKEN_PREFIX + EncodeStringBase64(LRaw);
  finally
    if LOut.pbData <> nil then
      LocalFree(HLOCAL(LOut.pbData));
  end;
end;

function UnprotectTokenFromIni(const AStoredToken: string; out APlainToken: string): Boolean;
var
  LIn, LOut: TAIDataBlob;
  LEncoded: string;
  LRaw: RawByteString;
begin
  APlainToken := '';
  if AStoredToken = '' then
    Exit(True);
  if Pos(DPAPI_TOKEN_PREFIX, AStoredToken) <> 1 then
  begin
    { Legacy plaintext token compatibility }
    APlainToken := AStoredToken;
    Exit(True);
  end;
  LEncoded := Copy(AStoredToken, Length(DPAPI_TOKEN_PREFIX) + 1, MaxInt);
  try
    LRaw := DecodeStringBase64(LEncoded, True);
  except
    Exit(False);
  end;
  if LRaw = '' then
    Exit(False);
  LIn.cbData := Length(LRaw);
  LIn.pbData := PByte(Pointer(LRaw));
  FillChar(LOut, SizeOf(LOut), 0);
  if not CryptUnprotectData(LIn, nil, nil, nil, nil, 1 {CRYPTPROTECT_UI_FORBIDDEN}, LOut) then
    Exit(False);
  try
    SetString(APlainToken, PAnsiChar(LOut.pbData), LOut.cbData);
    Result := True;
  finally
    if LOut.pbData <> nil then
    begin
      if LOut.cbData > 0 then
        FillChar(LOut.pbData^, LOut.cbData, 0);
      LocalFree(HLOCAL(LOut.pbData));
    end;
  end;
end;
{$ELSE}
function ProtectTokenForIni(const APlainToken: string): string;
begin
  Result := APlainToken;
end;

function UnprotectTokenFromIni(const AStoredToken: string; out APlainToken: string): Boolean;
begin
  if Pos(DPAPI_TOKEN_PREFIX, AStoredToken) = 1 then
  begin
    APlainToken := '';
    Exit(False);
  end;
  APlainToken := AStoredToken;
  Result := True;
end;
{$ENDIF}

procedure Register;
begin
  RegisterComponents('AI Core', [TAIUnifiedLLM]);
end;

constructor TAIUnifiedLLM.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FCategory := ccModel;
  FProviderKind := llmOpenAICompatible;
  FTimeout := 120000;
  FMaxTokens := 1000;
  FTemperature := 0.7;
  FStream := False;
  FAutoRoute := False;
  FPreferLocal := True;
  FRequiredCapabilities := [aicChat];
end;

procedure TAIUnifiedLLM.SetRouter(AValue: TAIModelRouter);
begin
  if FRouter = AValue then
    Exit;
  if Assigned(FRouter) then
    FRouter.RemoveFreeNotification(Self);
  FRouter := AValue;
  if Assigned(FRouter) then
    FRouter.FreeNotification(Self);
end;

procedure TAIUnifiedLLM.Notification(AComponent: TComponent;
  Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FRouter) then
    FRouter := nil;
end;

procedure TAIUnifiedLLM.ApplyRouter;
var
  R: TAIModelRoute;
begin
  if not FAutoRoute then
    Exit;
  if FRouter = nil then
    raise Exception.Create('AutoRoute ativo sem TAIModelRouter configurado.');

  FRouter.PreferLocal := FPreferLocal;
  R := FRouter.Select(FRequiredCapabilities);
  if R = nil then
    raise Exception.Create(FRouter.LastError);

  FProviderKind := R.ProviderKind;
  FModel := R.Model;
  FEndpoint := R.Endpoint;
  FToken := R.Token;
end;

function TAIUnifiedLLM.Ask(const AUserPrompt: string): Boolean;
var
  Cfg: TAILLMProviderConfig;
  Answer: string;
begin
  ClearError;
  FLastResult := '';
  Result := False;

  try
    ApplyRouter;
    FProvider := TAILLMProviderFactory.CreateProvider(FProviderKind);
    if FProvider = nil then
      raise Exception.Create('Nao foi possivel criar provider LLM.');

    InitAILLMProviderConfig(Cfg);
    Cfg.Endpoint := FEndpoint;
    Cfg.Token := FToken;
    Cfg.Model := FModel;
    Cfg.SystemPrompt := FSystemPrompt;
    Cfg.UserPrompt := AUserPrompt;
    Cfg.Timeout := FTimeout;
    Cfg.MaxTokens := FMaxTokens;
    Cfg.Temperature := FTemperature;
    Cfg.Stream := FStream;
    Cfg.WorkingDir := FWorkingDir;
    Cfg.AgentMode := FAgentMode;
    Cfg.ImageBase64 := FImageBase64;
    Cfg.ImageMimeType := FImageMimeType;

    Result := FProvider.Send(Cfg, FOnStreamData, Answer);
    if Result then
    begin
      FLastResult := Answer;
      FLastSuccess := True;
    end
    else
      SetError(FProvider.GetLastError);
  except
    on E: Exception do
      SetError(E.Message);
  end;
end;

function TAIUnifiedLLM.AskText(const AUserPrompt: string): string;
begin
  if Ask(AUserPrompt) then
    Result := FLastResult
  else
    Result := '';
end;

procedure TAIUnifiedLLM.SetImageBase64(const ABase64: string; const AMimeType: string);
begin
  FImageBase64 := ABase64;
  FImageMimeType := AMimeType;
end;

procedure TAIUnifiedLLM.ClearImage;
begin
  FImageBase64 := '';
  FImageMimeType := '';
end;

function TAIUnifiedLLM.AskWithImage(const AUserPrompt, ABase64: string;
  const AMimeType: string): Boolean;
begin
  SetImageBase64(ABase64, AMimeType);
  try
    Result := Ask(AUserPrompt);
  finally
    ClearImage;
  end;
end;

procedure TAIUnifiedLLM.Cancel;
begin
  if FProvider <> nil then
    FProvider.Cancel;
end;

function TAIUnifiedLLM.ProviderCapabilities: TAICapabilities;
var
  Registry: TAICapabilityRegistry;
begin
  Registry := TAICapabilityRegistry.Create(nil);
  try
    Result := Registry.CapabilitiesOf(FProviderKind);
  finally
    Registry.Free;
  end;
end;

function TAIUnifiedLLM.Supports(ACapability: TAICapability): Boolean;
begin
  Result := ACapability in ProviderCapabilities;
end;

function TAIUnifiedLLM.LoadFromIni(const AFileName: string): Boolean;
var
  Ini: TIniFile;
  LProvStr, LStoredToken, LDecodedToken: string;
begin
  Result := False;
  if not FileExists(AFileName) then
    Exit;
  Ini := TIniFile.Create(AFileName);
  try
    LProvStr := Ini.ReadString('LLM', 'Provider', '');
    if LProvStr <> '' then
      FProviderKind := TAILLMProviderFactory.KindFromName(LProvStr);
    FModel := Ini.ReadString('LLM', 'Model', FModel);
    LStoredToken := Ini.ReadString('LLM', 'Token', Ini.ReadString('LLM', 'APIKey', ''));
    if LStoredToken <> '' then
    begin
      if UnprotectTokenFromIni(LStoredToken, LDecodedToken) then
        FToken := LDecodedToken
      else
      begin
        FToken := '';
        SetError('Nao foi possivel descriptografar o token salvo em ' + AFileName);
      end;
    end
    else if Ini.ValueExists('LLM', 'Token') or Ini.ValueExists('LLM', 'APIKey') then
      FToken := '';
    FEndpoint := Ini.ReadString('LLM', 'URL', Ini.ReadString('LLM', 'Endpoint', FEndpoint));
    FTemperature := Ini.ReadFloat('LLM', 'Temperature', FTemperature);
    FMaxTokens := Ini.ReadInteger('LLM', 'MaxTokens', FMaxTokens);
    FTimeout := Ini.ReadInteger('LLM', 'Timeout', FTimeout);
    FStream := Ini.ReadBool('LLM', 'Streaming', FStream);
    Result := True;
  finally
    Ini.Free;
  end;
end;

function TAIUnifiedLLM.SaveToIni(const AFileName: string): Boolean;
var
  Ini: TIniFile;
  Dir, LStoredToken: string;
begin
  Result := False;
  Dir := ExtractFilePath(AFileName);
  if (Dir <> '') and not DirectoryExists(Dir) then
  begin
    ForceDirectories(Dir);
    {$IFDEF UNIX}
    fpChmod(ExcludeTrailingPathDelimiter(Dir), &700);
    {$ENDIF}
  end;
  LStoredToken := ProtectTokenForIni(FToken);
  Ini := TIniFile.Create(AFileName);
  try
    Ini.WriteString('LLM', 'Provider', AILLMProviderKindName(FProviderKind));
    Ini.WriteString('LLM', 'Model', FModel);
    Ini.WriteString('LLM', 'Token', LStoredToken);
    Ini.WriteString('LLM', 'URL', FEndpoint);
    Ini.WriteFloat('LLM', 'Temperature', FTemperature);
    Ini.WriteInteger('LLM', 'MaxTokens', FMaxTokens);
    Ini.WriteInteger('LLM', 'Timeout', FTimeout);
    Ini.WriteBool('LLM', 'Streaming', FStream);
    Result := True;
  finally
    Ini.Free;
  end;
  {$IFDEF UNIX}
  if Result and FileExists(AFileName) then
    fpChmod(AFileName, &600);
  {$ENDIF}
end;

function TAIUnifiedLLM.LoadConfigFromAppData(const AAppName: string): Boolean;
var
  CfgDir, CfgFile: string;
begin
  CfgDir := IncludeTrailingPathDelimiter(GetAppConfigDir(False));
  if AAppName <> '' then
    CfgDir := IncludeTrailingPathDelimiter(ExtractFilePath(ExcludeTrailingPathDelimiter(CfgDir))) + AAppName + DirectorySeparator;
  CfgFile := CfgDir + 'chatgpt.ini';
  Result := LoadFromIni(CfgFile);
end;

function TAIUnifiedLLM.SaveConfigToAppData(const AAppName: string): Boolean;
var
  CfgDir, CfgFile: string;
begin
  CfgDir := IncludeTrailingPathDelimiter(GetAppConfigDir(False));
  if AAppName <> '' then
    CfgDir := IncludeTrailingPathDelimiter(ExtractFilePath(ExcludeTrailingPathDelimiter(CfgDir))) + AAppName + DirectorySeparator;
  CfgFile := CfgDir + 'chatgpt.ini';
  Result := SaveToIni(CfgFile);
end;

initialization
  {$I aiunifiedllm_icon.lrs}

end.
