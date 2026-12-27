unit multiproject_draw;

{ Desenho das opcoes por IA (MA05, parte 4), fora da linha principal.

  So existe quando a IA configurada tem chave da OpenAI ou do Gemini: usa a
  mesma chave e o mesmo lugar, e cobra por imagem. Por isso so comeca com um
  clique da pessoa. Vai o texto da opcao e o objetivo curto; nunca um arquivo. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, SyncObjs, aibackgroundask, aillmproviders, aiimageproviders, aiimagemodelcatalog,
  multiproject_types, multiproject_ask;

type
  TPJDrawWork = class(TAIBackgroundWork)
  private
    FLock: TCriticalSection;
    FProvider: IAIImageProvider;
  public
    Kind: TAIImageProviderKind;
    Config: TAIImageProviderConfig;
    Prompts, Ids, Files: TPJStrings;
    { leia so depois de terminar: quantos desenhos prontos, na ordem }
    Done: Integer;
    constructor Create(const ASpec: TPJAskSpec);
    destructor Destroy; override;
    function Run(out AAnswer, AReason: string; out ATries: Integer): Boolean; override;
    procedure Abort; override;
  end;

{ a IA configurada sabe desenhar? }
function PJCanDraw(const ASpec: TPJAskSpec): Boolean;
function PJDrawPrompt(const ATitle, ADetail, AObjective: string): string;

implementation

function PJCanDraw(const ASpec: TPJAskSpec): Boolean;
begin
  Result := (Trim(ASpec.Token) <> '') and
    ((ASpec.Provider = llmOpenAI) and ((Trim(ASpec.Endpoint) = '') or (Pos('/chat/completions', LowerCase(ASpec.Endpoint)) > 0)) or
    (ASpec.Provider = llmGemini) and ((Trim(ASpec.Endpoint) = '') or (Pos('generativelanguage.googleapis.com', LowerCase(ASpec.Endpoint)) > 0)));
end;

function PJDrawPrompt(const ATitle, ADetail, AObjective: string): string;
begin
  Result := 'Desenho conceitual simples de um objeto, em fundo branco, visto em perspectiva. Objeto: ' + ATitle + '.';
  if Trim(ADetail) <> '' then Result := Result + ' ' + ADetail + '.';
  if Trim(AObjective) <> '' then Result := Result + ' Serve para: ' + AObjective + '.';
  Result := Result + ' Sem marca, sem logotipo, sem texto, sem cotas e sem pessoas. Não copie produto comercial.';
end;

constructor TPJDrawWork.Create(const ASpec: TPJAskSpec);
var S: string;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  InitAIImageProviderConfig(Config);
  Config.Token := ASpec.Token; UniqueString(Config.Token);
  S := '';
  if ASpec.Provider = llmGemini then Kind := imgGemini
  else
  begin
    Kind := imgOpenAI;
    if Trim(ASpec.Endpoint) <> '' then S := StringReplace(ASpec.Endpoint, '/chat/completions', '/images/generations', [rfIgnoreCase]);
  end;
  Config.Endpoint := S;
  if Kind = imgGemini then Config.Model := GetAIImageDefaultModel('Gemini') else Config.Model := GetAIImageDefaultModel('OpenAI');
end;

destructor TPJDrawWork.Destroy;
begin
  FProvider := nil;
  FLock.Free;
  inherited Destroy;
end;

function TPJDrawWork.Run(out AAnswer, AReason: string; out ATries: Integer): Boolean;
var I: Integer; P: IAIImageProvider; F: string;
begin
  Result := False; AAnswer := ''; AReason := ''; ATries := 1;
  for I := 0 to High(Prompts) do
  begin
    if Cancelled then Exit;
    P := TAIImageProviderFactory.CreateProvider(Kind);
    FLock.Enter;
    try FProvider := P; finally FLock.Leave; end;
    Config.Prompt := Prompts[I]; Config.OutputFile := Files[I];
    if not P.Generate(Config, F) then
    begin
      { a chave nao pode aparecer: alguns servidores a repetem no erro }
      AReason := StringReplace(P.GetLastError, Config.Token, '***', [rfReplaceAll]);
      Break;
    end;
    Inc(Done);
  end;
  FLock.Enter;
  try FProvider := nil; finally FLock.Leave; end;
  Result := Done = Length(Prompts);
end;

procedure TPJDrawWork.Abort;
begin
  FLock.Enter;
  try
    if FProvider <> nil then FProvider.Cancel;
  finally
    FLock.Leave;
  end;
end;

end.
