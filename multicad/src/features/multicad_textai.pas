unit multicad_textai;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses Classes, SysUtils;

type
  TCadTextAIProvider = (
    ctapOpenAI,
    ctapOpenAICompatible,
    ctapLlamaCpp,
    ctapNeuralAPI,
    ctapGemini,
    ctapClaude,
    ctapDeepSeek,
    ctapOpenRouter,
    ctapCerebras,
    ctapOllama,
    ctapRunPod,
    ctapGroq,
    ctapMistral,
    ctapXAI,
    ctapQwen,
    ctapAntigravity
  );

const
  CadTextAIProviderIDs: array[TCadTextAIProvider] of string = (
    'openai',
    'openai-compatible',
    'llama.cpp',
    'neural-api',
    'gemini',
    'claude',
    'deepseek',
    'openrouter',
    'cerebras',
    'ollama',
    'runpod',
    'groq',
    'mistral',
    'xai',
    'qwen',
    'antigravity'
  );

  CadTextAIProviderNames: array[TCadTextAIProvider] of string = (
    'OpenAI',
    'OpenAI-compatible',
    'llama.cpp',
    'neural-api',
    'Google Gemini',
    'Anthropic Claude',
    'DeepSeek',
    'OpenRouter',
    'Cerebras',
    'Ollama',
    'RunPod',
    'Groq',
    'Mistral',
    'xAI',
    'Qwen',
    'Google Antigravity'
  );

  CadTextAIKeyVariables: array[TCadTextAIProvider] of string = (
    'OPENAI_API_KEY',
    'OPENAI_COMPAT_API_KEY',
    '',
    '',
    'GEMINI_API_KEY',
    'ANTHROPIC_API_KEY',
    'DEEPSEEK_API_KEY',
    'OPENROUTER_API_KEY',
    'CEREBRAS_API_KEY',
    '',
    'RUNPOD_API_KEY',
    'GROQ_API_KEY',
    'MISTRAL_API_KEY',
    'XAI_API_KEY',
    'DASHSCOPE_API_KEY',
    ''
  );

  CadTextAIDefaultEndpoints: array[TCadTextAIProvider] of string = (
    'https://api.openai.com/v1/chat/completions',
    'http://localhost:8000/v1/chat/completions',
    'http://localhost:8080/v1/chat/completions',
    'http://localhost:8000/v1/chat/completions',
    'https://generativelanguage.googleapis.com/v1beta/models/',
    'https://api.anthropic.com/v1/messages',
    'https://api.deepseek.com/v1/chat/completions',
    'https://openrouter.ai/api/v1/chat/completions',
    'https://api.cerebras.ai/v1/chat/completions',
    'http://localhost:11434/v1/chat/completions',
    'https://api.runpod.ai/v2/ENDPOINT_ID/openai/v1/chat/completions',
    'https://api.groq.com/openai/v1/chat/completions',
    'https://api.mistral.ai/v1/chat/completions',
    'https://api.x.ai/v1/chat/completions',
    'https://WORKSPACE_ID.ap-southeast-1.maas.aliyuncs.com/compatible-mode/v1/chat/completions',
    ''
  );

  CadTextAIRequiresKey: array[TCadTextAIProvider] of Boolean = (
    True,   // ctapOpenAI
    False,  // ctapOpenAICompatible
    False,  // ctapLlamaCpp
    False,  // ctapNeuralAPI
    True,   // ctapGemini
    True,   // ctapClaude
    True,   // ctapDeepSeek
    True,   // ctapOpenRouter
    True,   // ctapCerebras
    False,  // ctapOllama
    True,   // ctapRunPod
    True,   // ctapGroq
    True,   // ctapMistral
    True,   // ctapXAI
    True,   // ctapQwen
    False   // ctapAntigravity
  );

  CadTextAIAllowsCustomModel: array[TCadTextAIProvider] of Boolean = (
    False,  // ctapOpenAI
    True,   // ctapOpenAICompatible
    True,   // ctapLlamaCpp
    True,   // ctapNeuralAPI
    False,  // ctapGemini
    False,  // ctapClaude
    False,  // ctapDeepSeek
    True,   // ctapOpenRouter
    False,  // ctapCerebras
    True,   // ctapOllama
    True,   // ctapRunPod
    False,  // ctapGroq
    False,  // ctapMistral
    False,  // ctapXAI
    False,  // ctapQwen
    False   // ctapAntigravity
  );

function CadTextAIProviderFromName(const Name: string;
  out Provider: TCadTextAIProvider): Boolean;
function CadTextAIModelCount(Provider: TCadTextAIProvider): Integer;
function CadTextAIModelAt(Provider: TCadTextAIProvider; Index: Integer): string;
function CadTextAIDefaultModel(Provider: TCadTextAIProvider): string;
function CadTextAIModelCompatible(Provider: TCadTextAIProvider; const Model: string): Boolean;
function CadTextAINormalizeModel(Provider: TCadTextAIProvider; const Model: string): string;
function CadTextAINormalizeEndpoint(Provider: TCadTextAIProvider; const Endpoint: string): string;

function CadTextAISend(Provider: TCadTextAIProvider;
  const Model, Key, Endpoint, SystemPrompt, UserPrompt: string;
  out Answer, ErrorMsg: string; TimeoutMs: Integer = 120000; MaxTokens: Integer = 4096): Boolean;

implementation

uses
  {$IFDEF WINDOWS}Windows, WinHttp,{$ELSE}fphttpclient, opensslsockets,{$ENDIF}
  fpjson, jsonparser, URIParser, process, multicad_log;

const
  JSONResponseLimit = 4 * 1024 * 1024;

  OpenAIModels: array[0..9] of string = (
    'gpt-6.2-sol', 'gpt-6.2-astra', 'gpt-6.1-sol',
    'gpt-6-luna', 'gpt-6-sol', 'gpt-6-astra',
    'gpt-4.1', 'gpt-4.1-mini', 'gpt-4o', 'gpt-4o-mini'
  );
  OpenAICompatModels: array[0..8] of string = (
    'gpt-6-luna', 'gpt-6-sol', 'gpt-5.6-luna',
    'gpt-4o-mini', 'gpt-4o', 'gpt-3.5-turbo',
    'llama-3.2-3b-instruct', 'deepseek-chat', 'custom-model'
  );
  LlamaCppModels: array[0..3] of string = (
    'llama3.2:3b', 'qwen2.5:1.5b', 'deepseek-r1:1.5b', 'custom-model'
  );
  NeuralAPIModels: array[0..1] of string = (
    'default', 'custom-model'
  );
  GeminiModels: array[0..5] of string = (
    'gemini-3.8-flash', 'gemini-4-argon', 'gemini-3.5-flash-lite',
    'gemini-3.1-pro-preview', 'gemini-2.5-flash', 'gemini-2.5-pro'
  );
  ClaudeModels: array[0..5] of string = (
    'claude-sonnet-5-5', 'claude-opus-5-5', 'claude-haiku-5-5',
    'claude-fable-5-1', 'claude-3-7-sonnet-20250219', 'claude-3-5-sonnet-20241022'
  );
  DeepSeekModels: array[0..3] of string = (
    'deepseek-flash', 'deepseek-v4-pro', 'deepseek-chat', 'deepseek-reasoner'
  );
  OpenRouterModels: array[0..6] of string = (
    'openrouter/free', 'openrouter/auto',
    'meta-llama/llama-3.3-70b-instruct:free', 'meta-llama/llama-3-8b-instruct:free',
    'google/gemma-2-9b-it:free', 'deepseek/deepseek-r1:free',
    'meta-llama/llama-3.2-3b-instruct:free'
  );
  CerebrasModels: array[0..4] of string = (
    'gpt-oss-120b', 'qwen-3.8-27b', 'llama3.1-8b',
    'llama3.1-70b', 'qwen-3-235b-a22b-instruct-2507'
  );
  OllamaModels: array[0..13] of string = (
    'qwen3:8b', 'qwen3:4b', 'gemma3:4b', 'gemma3:12b', 'gpt-oss:20b',
    'llama3.2:3b', 'llama3.2:1b', 'llama3.3:70b',
    'qwen2.5:1.5b', 'qwen2.5:7b',
    'deepseek-r1:1.5b', 'deepseek-r1:8b', 'deepseek-r1:14b', 'deepseek-r1:70b'
  );
  RunPodModels: array[0..0] of string = (
    'custom-model'
  );
  GroqModels: array[0..3] of string = (
    'openai/gpt-oss-120b', 'openai/gpt-oss-20b',
    'llama-3.3-70b-versatile', 'llama-3.1-8b-instant'
  );
  MistralModels: array[0..2] of string = (
    'mistral-small-2603', 'mistral-medium-3-5', 'mistral-large-4'
  );
  XAIModels: array[0..0] of string = (
    'grok-4.7'
  );
  QwenModels: array[0..2] of string = (
    'qwen3.8-max', 'qwen3.7-plus', 'qwen3.8-flash'
  );
  AntigravityModels: array[0..19] of string = (
    'gemini-4-neon-medium', 'gemini-4-neon-low', 'gemini-4-neon-high', 'gemini-4-neon-xhigh',
    'gemini-4-carbon-low', 'gemini-4-carbon-medium', 'gemini-4-carbon-high',
    'gemini-4-hydrogen-low', 'gemini-4-hydrogen-medium', 'gemini-4-hydrogen-high', 'gemini-4-hydrogen-xhigh',
    'gemini-pro-orchestrator-neon', 'gemini-pro-orchestrator', 'gemini-pro-orchestrator-argon',
    'claude-opus-5-5-low', 'claude-opus-5-5-medium', 'claude-opus-5-5-high',
    'claude-sonnet-5-5-low', 'claude-sonnet-5-5-medium', 'claude-sonnet-5-5-high'
  );

function CadTextAIProviderFromName(const Name: string;
  out Provider: TCadTextAIProvider): Boolean;
var
  P: TCadTextAIProvider;
  Trimmed: string;
begin
  Trimmed := Trim(Name);
  for P := Low(TCadTextAIProvider) to High(TCadTextAIProvider) do
    if SameText(Trimmed, CadTextAIProviderIDs[P]) or
       SameText(Trimmed, CadTextAIProviderNames[P]) then
    begin
      Provider := P;
      Exit(True);
    end;
  if SameText(Trimmed, 'Local') then
  begin
    Provider := ctapOllama;
    Exit(True);
  end;
  if SameText(Trimmed, 'Gemini') then
  begin
    Provider := ctapGemini;
    Exit(True);
  end;
  if SameText(Trimmed, 'Claude') then
  begin
    Provider := ctapClaude;
    Exit(True);
  end;
  if SameText(Trimmed, 'Antigravity') then
  begin
    Provider := ctapAntigravity;
    Exit(True);
  end;
  Result := False;
end;

function CadTextAIModelCount(Provider: TCadTextAIProvider): Integer;
begin
  case Provider of
    ctapOpenAI: Result := Length(OpenAIModels);
    ctapOpenAICompatible: Result := Length(OpenAICompatModels);
    ctapLlamaCpp: Result := Length(LlamaCppModels);
    ctapNeuralAPI: Result := Length(NeuralAPIModels);
    ctapGemini: Result := Length(GeminiModels);
    ctapClaude: Result := Length(ClaudeModels);
    ctapDeepSeek: Result := Length(DeepSeekModels);
    ctapOpenRouter: Result := Length(OpenRouterModels);
    ctapCerebras: Result := Length(CerebrasModels);
    ctapOllama: Result := Length(OllamaModels);
    ctapRunPod: Result := Length(RunPodModels);
    ctapGroq: Result := Length(GroqModels);
    ctapMistral: Result := Length(MistralModels);
    ctapXAI: Result := Length(XAIModels);
    ctapQwen: Result := Length(QwenModels);
    ctapAntigravity: Result := Length(AntigravityModels);
  else
    Result := 0;
  end;
end;

function CadTextAIModelAt(Provider: TCadTextAIProvider; Index: Integer): string;
begin
  Result := '';
  if (Index < 0) or (Index >= CadTextAIModelCount(Provider)) then Exit;
  case Provider of
    ctapOpenAI: Result := OpenAIModels[Index];
    ctapOpenAICompatible: Result := OpenAICompatModels[Index];
    ctapLlamaCpp: Result := LlamaCppModels[Index];
    ctapNeuralAPI: Result := NeuralAPIModels[Index];
    ctapGemini: Result := GeminiModels[Index];
    ctapClaude: Result := ClaudeModels[Index];
    ctapDeepSeek: Result := DeepSeekModels[Index];
    ctapOpenRouter: Result := OpenRouterModels[Index];
    ctapCerebras: Result := CerebrasModels[Index];
    ctapOllama: Result := OllamaModels[Index];
    ctapRunPod: Result := RunPodModels[Index];
    ctapGroq: Result := GroqModels[Index];
    ctapMistral: Result := MistralModels[Index];
    ctapXAI: Result := XAIModels[Index];
    ctapQwen: Result := QwenModels[Index];
    ctapAntigravity: Result := AntigravityModels[Index];
  end;
end;

function CadTextAIDefaultModel(Provider: TCadTextAIProvider): string;
begin
  Result := CadTextAIModelAt(Provider, 0);
end;

function CadTextAIModelCompatible(Provider: TCadTextAIProvider; const Model: string): Boolean;
var
  I: Integer;
  Trimmed: string;
begin
  Trimmed := Trim(Model);
  if Trimmed = '' then Exit(False);
  for I := 0 to CadTextAIModelCount(Provider) - 1 do
    if SameText(Trimmed, CadTextAIModelAt(Provider, I)) then Exit(True);
  Result := CadTextAIAllowsCustomModel[Provider];
end;

function CadTextAINormalizeModel(Provider: TCadTextAIProvider; const Model: string): string;
var
  I: Integer;
  Trimmed: string;
begin
  Trimmed := Trim(Model);
  if Trimmed = '' then Exit(CadTextAIDefaultModel(Provider));
  for I := 0 to CadTextAIModelCount(Provider) - 1 do
    if SameText(Trimmed, CadTextAIModelAt(Provider, I)) then
      Exit(CadTextAIModelAt(Provider, I));
  if CadTextAIAllowsCustomModel[Provider] then
    Exit(Trimmed);
  Result := CadTextAIDefaultModel(Provider);
end;

function CadTextAINormalizeEndpoint(Provider: TCadTextAIProvider; const Endpoint: string): string;
begin
  Result := Trim(Endpoint);
  if Result = '' then
    Result := CadTextAIDefaultEndpoints[Provider];
end;

function EnsureRoute(const Endpoint, DefaultEndpoint, Route: string): string;
begin
  Result := Trim(Endpoint);
  if Result = '' then
    Result := DefaultEndpoint;
  if (Pos('/v1/chat/completions', LowerCase(Result)) > 0) or
     (Pos('/v1/messages', LowerCase(Result)) > 0) or
     (Pos(':generatecontent', LowerCase(Result)) > 0) then
    Exit;
  while (Result <> '') and (Result[Length(Result)] = '/') do
    Delete(Result, Length(Result), 1);
  if (Copy(Result, Length(Result) - 2, 3) = '/v1') and (Copy(Route, 1, 4) = '/v1/') then
    Result := Result + Copy(Route, 4, MaxInt)
  else
    Result := Result + Route;
end;

function BuildRequestURL(Provider: TCadTextAIProvider; const Endpoint, Model: string): string;
var
  Base: string;
begin
  if Provider = ctapGemini then
  begin
    Base := Trim(Endpoint);
    if Base = '' then Base := CadTextAIDefaultEndpoints[ctapGemini];
    if Pos(':generatecontent', LowerCase(Base)) = 0 then
    begin
      while (Base <> '') and (Base[Length(Base)] = '/') do
        Delete(Base, Length(Base), 1);
      if Pos('/models', LowerCase(Base)) = 0 then
        Base := Base + '/v1beta/models';
      Base := Base + '/' + Model + ':generateContent';
    end;
    { a chave vai no cabecalho x-goog-api-key: no endereco ela para em registros }
    Exit(Base);
  end;
  if Provider = ctapClaude then
    Exit(EnsureRoute(Endpoint, CadTextAIDefaultEndpoints[ctapClaude], '/v1/messages'));
  Result := EnsureRoute(Endpoint, CadTextAIDefaultEndpoints[Provider], '/v1/chat/completions');
end;

function BuildPayload(Provider: TCadTextAIProvider;
  const Model, SystemPrompt, UserPrompt: string; MaxTokens: Integer): RawByteString;
var
  Root, Msg, Content, Part, Gen, SysObj: TJSONObject;
  Messages, Contents, Parts, SysParts: TJSONArray;
  ReasoningOpenAI: Boolean;
begin
  Root := TJSONObject.Create;
  try
    if Provider = ctapGemini then
    begin
      Contents := TJSONArray.Create;
      Root.Add('contents', Contents);
      Content := TJSONObject.Create;
      Contents.Add(Content);
      Parts := TJSONArray.Create;
      Content.Add('parts', Parts);
      Part := TJSONObject.Create;
      Part.Add('text', UserPrompt);
      Parts.Add(Part);
      if Trim(SystemPrompt) <> '' then
      begin
        SysObj := TJSONObject.Create;
        Root.Add('system_instruction', SysObj);
        SysParts := TJSONArray.Create;
        SysObj.Add('parts', SysParts);
        Part := TJSONObject.Create;
        Part.Add('text', SystemPrompt);
        SysParts.Add(Part);
      end;
      Gen := TJSONObject.Create;
      Root.Add('generationConfig', Gen);
      Gen.Add('maxOutputTokens', MaxTokens);
      Gen.Add('temperature', 0.7);
    end
    else if Provider = ctapClaude then
    begin
      Root.Add('model', Model);
      Root.Add('max_tokens', MaxTokens);
      if Pos('claude-3-', Model) = 1 then
        Root.Add('temperature', 0.7);
      if Trim(SystemPrompt) <> '' then
        Root.Add('system', SystemPrompt);
      Messages := TJSONArray.Create;
      Root.Add('messages', Messages);
      Msg := TJSONObject.Create;
      Msg.Add('role', 'user');
      Msg.Add('content', UserPrompt);
      Messages.Add(Msg);
    end
    else
    begin
      ReasoningOpenAI := (Provider = ctapOpenAI) and
        ((Pos('gpt-5', LowerCase(Model)) = 1) or
         (Pos('gpt-6', LowerCase(Model)) = 1) or
         (Pos('o1', LowerCase(Model)) = 1) or
         (Pos('o3', LowerCase(Model)) = 1) or
         (Pos('o4', LowerCase(Model)) = 1));
      Root.Add('model', Model);
      if ReasoningOpenAI then
        Root.Add('max_completion_tokens', MaxTokens)
      else
      begin
        Root.Add('max_tokens', MaxTokens);
        Root.Add('temperature', 0.7);
      end;
      Messages := TJSONArray.Create;
      Root.Add('messages', Messages);
      if Trim(SystemPrompt) <> '' then
      begin
        Msg := TJSONObject.Create;
        Msg.Add('role', 'system');
        Msg.Add('content', SystemPrompt);
        Messages.Add(Msg);
      end;
      Msg := TJSONObject.Create;
      Msg.Add('role', 'user');
      Msg.Add('content', UserPrompt);
      Messages.Add(Msg);
    end;
    Result := Root.AsJSON;
  finally
    Root.Free;
  end;
end;

function ParseProviderAnswer(Provider: TCadTextAIProvider; const Raw: string): string;
var
  Data, Arr, Item: TJSONData;
  I: Integer;
begin
  Result := '';
  if Trim(Raw) = '' then Exit;
  Data := nil;
  try
    Data := GetJSON(Raw);
    if Provider = ctapGemini then
    begin
      Arr := Data.FindPath('candidates[0].content.parts');
      if (Arr <> nil) and (Arr.JSONType = jtArray) then
        for I := 0 to Arr.Count - 1 do
        begin
          Item := Arr.Items[I];
          if (Item.JSONType = jtObject) and not TJSONObject(Item).Get('thought', False) then
            Result := Result + TJSONObject(Item).Get('text', '');
        end;
    end
    else if Provider = ctapClaude then
    begin
      Arr := Data.FindPath('content');
      if (Arr <> nil) and (Arr.JSONType = jtArray) then
        for I := 0 to Arr.Count - 1 do
        begin
          Item := Arr.Items[I];
          if (Item.JSONType = jtObject) and (TJSONObject(Item).Get('type', '') = 'text') then
            Result := Result + TJSONObject(Item).Get('text', '');
        end;
    end
    else
    begin
      Item := Data.FindPath('choices[0].message.content');
      if (Item <> nil) and (Item.JSONType = jtString) then
        Result := Item.AsString;
    end;
  except
    Result := '';
  end;
  Data.Free;
end;

function ParseProviderError(const Raw: string): string;
var
  Data, Err: TJSONData;
begin
  Result := '';
  try
    Data := GetJSON(Raw);
    try
      Err := Data.FindPath('error.message');
      if (Err <> nil) and (Err.JSONType = jtString) then
        Result := Err.AsString;
    finally
      Data.Free;
    end;
  except
    Result := '';
  end;
  if Result = '' then
    Result := Copy(Trim(Raw), 1, 300);
end;

function FindAntigravityCLI(const CustomPath: string): string;
var
  Home, PathEnv: string;
begin
  Result := Trim(CustomPath);
  if (Result <> '') and FileExists(Result) then Exit;
  {$IFDEF WINDOWS}
  Home := SysUtils.GetEnvironmentVariable('USERPROFILE');
  {$ELSE}
  Home := SysUtils.GetEnvironmentVariable('HOME');
  {$ENDIF}
  if Home <> '' then
  begin
    Result := IncludeTrailingPathDelimiter(Home) + '.gemini' + PathDelim +
      'bin' + PathDelim + 'agy' {$IFDEF WINDOWS} + '.exe'{$ENDIF};
    if FileExists(Result) then Exit;
  end;
  PathEnv := SysUtils.GetEnvironmentVariable('PATH');
  {$IFDEF WINDOWS}
  Result := ExeSearch('agy.exe', PathEnv);
  if Result = '' then Result := ExeSearch('antigravity-cli.exe', PathEnv);
  {$ELSE}
  Result := ExeSearch('agy', PathEnv);
  if Result = '' then Result := ExeSearch('antigravity-cli', PathEnv);
  {$ENDIF}
end;

{ acrescenta exatamente N bytes: a resposta pode ter #0 e o bloco nao termina em #0 }
procedure AppendBytes(var S: string; const Buf: array of Byte; N: Integer);
var Old: Integer;
begin
  if N <= 0 then Exit;
  Old := Length(S);
  SetLength(S, Old + N);
  Move(Buf[0], S[Old + 1], N);
end;

function SendAntigravity(const Model, Endpoint, SystemPrompt, UserPrompt: string;
  out Answer, ErrorMsg: string; TimeoutMs: Integer): Boolean;
var
  CLI, Prompt, OutStr, ErrStr, StatusStr: string;
  Proc: TProcess;
  Buf: array[0..4095] of Byte;
  ReadBytes: Integer;
  Deadline: QWord;
  Data: TJSONData;
begin
  Result := False;
  Answer := '';
  ErrorMsg := '';
  CLI := FindAntigravityCLI(Endpoint);
  if (CLI = '') or not FileExists(CLI) then
  begin
    ErrorMsg := 'CLI do Antigravity (agy) não encontrado. Informe o caminho em Endpoint/CLI.';
    Exit;
  end;
  if TimeoutMs <= 0 then TimeoutMs := 120000;
  if Trim(SystemPrompt) <> '' then
    Prompt := SystemPrompt + LineEnding + LineEnding + UserPrompt
  else
    Prompt := UserPrompt;

  Proc := TProcess.Create(nil);
  try
    Proc.Executable := CLI;
    Proc.Parameters.Add('--print');
    Proc.Parameters.Add(Prompt);
    Proc.Parameters.Add('--output-format');
    Proc.Parameters.Add('json');
    Proc.Parameters.Add('--print-timeout');
    Proc.Parameters.Add(IntToStr(TimeoutMs div 1000) + 's');
    if Trim(Model) <> '' then
    begin
      Proc.Parameters.Add('--model');
      Proc.Parameters.Add(Trim(Model));
    end;
    Proc.Options := [poUsePipes, poNoConsole];
    Proc.Execute;
    OutStr := '';
    ErrStr := '';
    Deadline := GetTickCount64 + QWord(TimeoutMs) + 15000;
    while Proc.Running and (GetTickCount64 < Deadline) do
    begin
      while Proc.Output.NumBytesAvailable > 0 do
      begin
        ReadBytes := Proc.Output.Read(Buf, SizeOf(Buf));
        AppendBytes(OutStr, Buf, ReadBytes);
      end;
      while Proc.Stderr.NumBytesAvailable > 0 do
      begin
        ReadBytes := Proc.Stderr.Read(Buf, SizeOf(Buf));
        AppendBytes(ErrStr, Buf, ReadBytes);
      end;
      Sleep(20);
    end;
    if Proc.Running then
    begin
      Proc.Terminate(1);
      ErrorMsg := 'O Antigravity excedeu o tempo limite.';
      Exit;
    end;
    while Proc.Output.NumBytesAvailable > 0 do
    begin
      ReadBytes := Proc.Output.Read(Buf, SizeOf(Buf));
      AppendBytes(OutStr, Buf, ReadBytes);
    end;
    while Proc.Stderr.NumBytesAvailable > 0 do
    begin
      ReadBytes := Proc.Stderr.Read(Buf, SizeOf(Buf));
      AppendBytes(ErrStr, Buf, ReadBytes);
    end;
  finally
    Proc.Free;
  end;

  Data := nil;
  try
  try
    Data := GetJSON(Trim(OutStr));
    if (Data <> nil) and (Data.JSONType = jtObject) then
    begin
      StatusStr := TJSONObject(Data).Get('status', '');
      Answer := TrimRight(TJSONObject(Data).Get('response', ''));
      if SameText(StatusStr, 'SUCCESS') and (Answer <> '') then
        Exit(True);
      ErrorMsg := TJSONObject(Data).Get('error', '');
      if ErrorMsg = '' then ErrorMsg := TJSONObject(Data).Get('message', '');
    end;
  except
    on E: Exception do ErrorMsg := E.Message;
  end;
  finally Data.Free; end;
  if ErrorMsg = '' then ErrorMsg := Trim(ErrStr);
  if ErrorMsg = '' then ErrorMsg := 'Resposta inválida do Antigravity.';
end;

{$IFDEF WINDOWS}
function CadWinHttpTimeouts(Session: HINTERNET; Resolve, Connect, Send,
  Receive: LongInt): BOOL; stdcall; external 'winhttp.dll' name 'WinHttpSetTimeouts';
function CadWinHttpSetOption(H: HINTERNET; Option: DWORD; Buffer: Pointer;
  Size: DWORD): BOOL; stdcall; external 'winhttp.dll' name 'WinHttpSetOption';

function SendHTTPWindows(Provider: TCadTextAIProvider;
  const URL, Key: string; const Payload: RawByteString;
  out RawResp: RawByteString; out StatusCode: DWORD; TimeoutMs: Integer): Boolean;
var
  URI: TURI;
  Port: INTERNET_PORT;
  Flags: DWORD;
  Session, Connection, RequestHandle: HINTERNET;
  Path, Header: UnicodeString;
  HeaderSize, BytesRead, NoRedirect: DWORD;
  Chunk: array[0..32767] of Byte;
  Total: Integer;
begin
  Result := False;
  RawResp := '';
  StatusCode := 0;
  URI := ParseURI(URL, False);
  if (URI.Host = '') or (not SameText(URI.Protocol, 'https') and not SameText(URI.Protocol, 'http')) then
    raise Exception.Create('Endereço HTTP/HTTPS inválido.');
  if URI.Port <> 0 then
    Port := URI.Port
  else if SameText(URI.Protocol, 'https') then
    Port := 443
  else
    Port := 80;
  Flags := WINHTTP_FLAG_ESCAPE_DISABLE_QUERY;
  if SameText(URI.Protocol, 'https') then
    Flags := Flags or WINHTTP_FLAG_SECURE;

  Path := UTF8Decode(URI.Path + URI.Document);
  if (Path = '') or (Path[1] <> '/') then Path := '/' + Path;
  if URI.Params <> '' then Path := Path + '?' + UTF8Decode(URI.Params);

  Header := 'Content-Type: application/json' + #13#10 +
            'Accept: application/json' + #13#10;
  if Provider = ctapClaude then
  begin
    Header := Header + 'x-api-key: ' + UTF8Decode(Key) + #13#10 +
              'anthropic-version: 2023-06-01' + #13#10;
  end
  else if Provider = ctapGemini then
  begin
    if Trim(Key) <> '' then Header := Header + 'x-goog-api-key: ' + UTF8Decode(Key) + #13#10;
  end
  else if Trim(Key) <> '' then
    Header := Header + 'Authorization: Bearer ' + UTF8Decode(Key) + #13#10;

  if TimeoutMs <= 0 then TimeoutMs := 120000;
  Session := WinHttpOpen('MultiCAD', WINHTTP_ACCESS_TYPE_DEFAULT_PROXY, nil, nil, 0);
  if Session = nil then RaiseLastOSError;
  try
    CadWinHttpTimeouts(Session, 15000, 15000, TimeoutMs, TimeoutMs);
    Connection := WinHttpConnect(Session, PWideChar(UTF8Decode(URI.Host)), Port, 0);
    if Connection = nil then RaiseLastOSError;
    try
      RequestHandle := WinHttpOpenRequest(Connection, 'POST', PWideChar(Path),
        nil, nil, nil, Flags);
      if RequestHandle = nil then RaiseLastOSError;
      try
        { sem redirecionar: o outro endereco receberia a chave }
        NoRedirect := 2;   { WINHTTP_DISABLE_REDIRECTS }
        if not CadWinHttpSetOption(RequestHandle, 63 { WINHTTP_OPTION_DISABLE_FEATURE }, @NoRedirect, SizeOf(NoRedirect)) then
          RaiseLastOSError;
        if not WinHttpSendRequest(RequestHandle, PWideChar(Header), Length(Header),
             Pointer(Payload), Length(Payload), Length(Payload), 0) or
           not WinHttpReceiveResponse(RequestHandle, nil) then
          RaiseLastOSError;
        HeaderSize := SizeOf(StatusCode);
        if not WinHttpQueryHeaders(RequestHandle,
             WINHTTP_QUERY_STATUS_CODE or WINHTTP_QUERY_FLAG_NUMBER,
             nil, @StatusCode, @HeaderSize, nil) then
          RaiseLastOSError;
        repeat
          if not WinHttpReadData(RequestHandle, @Chunk, SizeOf(Chunk), @BytesRead) then
            RaiseLastOSError;
          Total := Length(RawResp);
          if Total + BytesRead > JSONResponseLimit then
            raise Exception.Create('A resposta excede o tamanho suportado.');
          if BytesRead > 0 then
          begin
            SetLength(RawResp, Total + BytesRead);
            Move(Chunk, RawResp[Total + 1], BytesRead);
          end;
        until BytesRead = 0;
        Result := True;
      finally
        WinHttpCloseHandle(RequestHandle);
      end;
    finally
      WinHttpCloseHandle(Connection);
    end;
  finally
    WinHttpCloseHandle(Session);
  end;
end;
{$ENDIF}

{$IFNDEF WINDOWS}
function SendHTTP(Provider: TCadTextAIProvider; const URL, Key: string;
  const Payload: RawByteString; out RawResp: RawByteString; out StatusCode: Integer; TimeoutMs: Integer): Boolean;
var C: TFPHTTPClient; Body: TStringStream; Reply: TMemoryStream;
begin
  C := TFPHTTPClient.Create(nil); Body := TStringStream.Create(Payload); Reply := TMemoryStream.Create;
  try
    if TimeoutMs <= 0 then TimeoutMs := 120000;
    C.AllowRedirect := False; C.ConnectTimeout := 15000; C.IOTimeout := TimeoutMs;
    C.AddHeader('Content-Type', 'application/json'); C.AddHeader('Accept', 'application/json');
    if Provider = ctapClaude then
    begin C.AddHeader('x-api-key', Key); C.AddHeader('anthropic-version', '2023-06-01'); end
    else if Provider = ctapGemini then begin if Trim(Key) <> '' then C.AddHeader('x-goog-api-key', Key); end
    else if Trim(Key) <> '' then C.AddHeader('Authorization', 'Bearer ' + Key);
    C.RequestBody := Body;
    C.HTTPMethod('POST', URL, Reply, []);
    if Reply.Size > JSONResponseLimit then raise Exception.Create('A resposta excede o tamanho suportado.');
    StatusCode := C.ResponseStatusCode; SetString(RawResp, PChar(Reply.Memory), Reply.Size);
    Result := True;
  finally Reply.Free; Body.Free; C.Free; end;
end;
{$ENDIF}

function CadTextAISend(Provider: TCadTextAIProvider;
  const Model, Key, Endpoint, SystemPrompt, UserPrompt: string;
  out Answer, ErrorMsg: string; TimeoutMs, MaxTokens: Integer): Boolean;
var
  NormModel, URL, ErrDetail: string;
  Payload, RawResp: RawByteString;
  StatusCode: {$IFDEF WINDOWS}DWORD{$ELSE}Integer{$ENDIF};
begin
  Result := False;
  Answer := '';
  ErrorMsg := '';
  NormModel := CadTextAINormalizeModel(Provider, Model);
  if Provider = ctapAntigravity then
    Exit(SendAntigravity(NormModel, Endpoint, SystemPrompt, UserPrompt, Answer, ErrorMsg, TimeoutMs));

  { quebra de linha na chave viraria outro cabecalho }
  if (Pos(#13, Trim(Key)) > 0) or (Pos(#10, Trim(Key)) > 0) then
  begin
    ErrorMsg := 'A chave API tem quebra de linha: copie de novo.';
    Exit;
  end;
  URL := BuildRequestURL(Provider, Endpoint, NormModel);
  if (Pos('WORKSPACE_ID', UpperCase(URL)) > 0) or (Pos('ENDPOINT_ID', UpperCase(URL)) > 0) then
  begin
    ErrorMsg := 'Configure o Endpoint com o identificador real do workspace/endpoint de ' +
      CadTextAIProviderNames[Provider] + '.';
    Exit;
  end;
  if CadTextAIRequiresKey[Provider] and (Trim(Key) = '') then
  begin
    ErrorMsg := 'Informe a chave API de ' + CadTextAIProviderNames[Provider] + '.';
    Exit;
  end;

  Payload := BuildPayload(Provider, NormModel, SystemPrompt, UserPrompt, MaxTokens);
  try
    if not {$IFDEF WINDOWS}SendHTTPWindows{$ELSE}SendHTTP{$ENDIF}(Provider, URL, Trim(Key), Payload, RawResp, StatusCode, TimeoutMs) then
    begin
      ErrorMsg := 'Falha na comunicação com ' + CadTextAIProviderNames[Provider] + '.';
      Exit;
    end;
  except
    on E: Exception do
    begin
      ErrorMsg := E.Message;
      CadLog('AI.TEXT.ERR', CadTextAIProviderIDs[Provider] + ': ' + ErrorMsg);
      Exit;
    end;
  end;

  if (StatusCode < 200) or (StatusCode > 299) then
  begin
    ErrDetail := ParseProviderError(RawResp);
    ErrorMsg := Format('%s retornou HTTP %d (%s).',
      [CadTextAIProviderNames[Provider], StatusCode, ErrDetail]);
    CadLog('AI.TEXT.HTTP', ErrorMsg);
    Exit;
  end;

  Answer := ParseProviderAnswer(Provider, RawResp);
  if Trim(Answer) = '' then
  begin
    ErrorMsg := 'O provedor retornou resposta vazia ou inesperada.';
    Exit;
  end;
  Result := True;
end;

end.
