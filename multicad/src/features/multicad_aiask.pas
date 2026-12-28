unit multicad_aiask;

{ MultiCAD - uma pergunta a IA de texto sem travar a janela, e a permissao para
  enviar. Usado pela faixa da peca (CAD6), pelo script e pelo esqueleto. }

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, SysUtils, multicad_textai;

type
  { a resposta da IA, que chega depois }
  ICadAIReply = interface
    ['{5B0C3A52-6E0B-4B0E-9E2B-7C1F0A6D4E11}']
    function Ready: Boolean;
    function Answer: string;
    function Error: string;
  end;

{ quem desistir de esperar so solta a resposta: o pedido acaba sozinho }
function CadAskAI(AProvider: TCadTextAIProvider; const AModel, AKey, AEndpoint, ASystem, AUser: string): ICadAIReply;

{ quem recebe o texto, para a permissao: servico e endereco. ALocal: neste computador }
function CadAIWho(AProvider: TCadTextAIProvider; const AEndpoint: string; out ALocal: Boolean): string;
function CadAIHasConsent(const AWho: string): Boolean;
procedure CadAISaveConsent(const AWho: string);

implementation

uses URIParser, multicad_log;

type
  { a resposta fica viva enquanto alguem precisar dela: a janela ou o pedido }
  TReply = class(TInterfacedObject, ICadAIReply)
  private
    FLock: TRTLCriticalSection;
    FReady: Boolean;
    FAnswer, FError: string;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Give(const AAnswer, AError: string);
    function Ready: Boolean;
    function Answer: string;
    function Error: string;
  end;

  TAskThread = class(TThread)
  private
    FReply: TReply;
    FHold: ICadAIReply;
    FProvider: TCadTextAIProvider;
    FModel, FKey, FEndpoint, FSystem, FUser: string;
  protected
    procedure Execute; override;
  end;

constructor TReply.Create;
begin
  inherited Create; InitCriticalSection(FLock);
end;

destructor TReply.Destroy;
begin
  DoneCriticalSection(FLock);
  inherited Destroy;
end;

procedure TReply.Give(const AAnswer, AError: string);
begin
  EnterCriticalSection(FLock);
  try FAnswer := AAnswer; FError := AError; FReady := True; finally LeaveCriticalSection(FLock); end;
end;

function TReply.Ready: Boolean;
begin
  EnterCriticalSection(FLock); Result := FReady; LeaveCriticalSection(FLock);
end;

function TReply.Answer: string;
begin
  Result := FAnswer;
end;

function TReply.Error: string;
begin
  Result := FError;
end;

procedure TAskThread.Execute;
var A, E: string; Tokens: Integer;
begin
  A := ''; E := '';
  { estes modelos recusam um limite de resposta maior }
  Tokens := 16000;
  if (Pos('claude-3-5', FModel) = 1) or (Pos('deepseek-chat', FModel) = 1) or (Pos('gpt-3.5', FModel) = 1) then Tokens := 4096;
  try
    if not CadTextAISend(FProvider, FModel, FKey, FEndpoint, FSystem, FUser, A, E, 300000, Tokens) and (E = '') then E := 'sem resposta';
  except
    on X: Exception do E := X.Message;
  end;
  if FKey <> '' then E := StringReplace(E, FKey, '[chave omitida]', [rfReplaceAll]);
  FReply.Give(A, E); FHold := nil;
end;

function CadAskAI(AProvider: TCadTextAIProvider; const AModel, AKey, AEndpoint, ASystem, AUser: string): ICadAIReply;
var T: TAskThread; R: TReply;
begin
  R := TReply.Create; Result := R;
  T := TAskThread.Create(True); T.FreeOnTerminate := True;
  T.FReply := R; T.FHold := R; T.FProvider := AProvider; T.FModel := AModel; T.FKey := AKey;
  T.FEndpoint := AEndpoint; T.FSystem := ASystem; T.FUser := AUser;
  UniqueString(T.FModel); UniqueString(T.FKey); UniqueString(T.FEndpoint); UniqueString(T.FSystem); UniqueString(T.FUser);
  T.Start;
end;

function CadAIWho(AProvider: TCadTextAIProvider; const AEndpoint: string; out ALocal: Boolean): string;
var U: TURI;
begin
  ALocal := False; Result := CadTextAIProviderIDs[AProvider];
  if AProvider = ctapAntigravity then Exit;
  U := ParseURI(CadTextAINormalizeEndpoint(AProvider, AEndpoint));
  ALocal := SameText(U.Host, 'localhost') or (U.Host = '127.0.0.1') or (U.Host = '[::1]') or (U.Host = '::1');
  Result := Result + ' ' + LowerCase(U.Host);
end;

function ConsentFile: string;
begin
  Result := IncludeTrailingPathDelimiter(GetAppConfigDir(False)) + 'envio_ia.txt';
end;

function CadAIHasConsent(const AWho: string): Boolean;
var L: TStringList;
begin
  Result := False;
  if not FileExists(ConsentFile) then Exit;
  L := TStringList.Create;
  try
    try L.LoadFromFile(ConsentFile); Result := L.IndexOf(AWho) >= 0;
    except on E: Exception do CadLogException('ler ' + ConsentFile, E); end;
  finally L.Free; end;
end;

procedure CadAISaveConsent(const AWho: string);
var L: TStringList;
begin
  L := TStringList.Create;
  try
    try
      if FileExists(ConsentFile) then L.LoadFromFile(ConsentFile);
      if L.IndexOf(AWho) < 0 then L.Add(AWho);
      ForceDirectories(ExtractFilePath(ConsentFile)); L.SaveToFile(ConsentFile);
    except on E: Exception do CadLogException('gravar ' + ConsentFile, E); end;
  finally L.Free; end;
end;

end.
