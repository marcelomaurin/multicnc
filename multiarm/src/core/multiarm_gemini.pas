unit multiarm_gemini;

{ MultiArm - localiza pontos do braco numa foto com a API do Google (Gemini).

  A IA so aponta ONDE estao as articulacoes; o angulo e calculado aqui no
  programa (multiarm_servocal). Formato da API: pontos [y, x] de 0 a 1000.
  A chave vai no cabecalho x-goog-api-key, nunca no endereco.

  O pedido leva segundos: TMAGeminiJob roda em outra linha de execucao e a
  tela pergunta Done. MAGeminiPost troca o envio nos testes (sem internet). }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, base64, fpjson, jsonparser,
  FPImage, FPWriteJPEG, airobot_objects,
  aiunifiedllm, aillmproviders;

const
  MA_GEMINI_URL = 'https://generativelanguage.googleapis.com/v1beta/models/';
  MA_GEMINI_MODELS: array[0..1] of string = ('gemini-robotics-er-2-preview', 'gemini-2.5-flash');
  MA_VISION_MODELS: array[0..4] of string = (
    'gpt-4o-mini',
    'gpt-4o',
    'gemini-2.5-flash',
    'gemini-robotics-er-2-preview',
    'claude-sonnet-4-5'
  );
  MA_GEMINI_TIMEOUT_MS = 60000;

type
  TMAImagePoint = record
    Found: Boolean;
    X, Y: Double;          // pixels da foto, Y para baixo
  end;
  TMAImagePoints = array of TMAImagePoint;

  TMALabelText = record
    Name, Text: string;    // rotulo pedido e descricao em ingles
  end;
  TMALabelTexts = array of TMALabelText;

  { gfNone = ok; gfRetry = vale tentar de novo; gfFatal = chave, modelo ou cota }
  TMAGeminiFailure = (gfNone, gfRetry, gfFatal);

  TMAGeminiPostFunc = function(const AURL, AKey: string; const ABody: RawByteString;
    out AResponse: RawByteString; out AStatus: Integer; out AError: string): Boolean;

  { usado por quem pediu e pela linha de execucao: o ultimo a largar destroi }
  TMAGeminiJob = class
  private
    FRefs, FDone: LongInt;
    FFailure: TMAGeminiFailure;
    FError: string;
    FPoints: TMAImagePoints;
  public
    function Done: Boolean;
    procedure Release;
    { so depois de Done }
    property Failure: TMAGeminiFailure read FFailure;
    property Error: string read FError;
    property Points: TMAImagePoints read FPoints;
  end;

var
  MAGeminiPost: TMAGeminiPostFunc = nil;

function ImageToJPEG(AImage: TAIVisionImage; AQuality: Integer = 90): RawByteString;
function ChatGPTVisionPrompt(const ALabels: TMALabelTexts): string;
function ChatGPTParsePoints(const AText: string; const ALabels: TMALabelTexts;
  AWidth, AHeight: Integer; out APoints: TMAImagePoints; out AError: string): Boolean;
function ChatGPTValidModel(const AModel: string): Boolean;
function ChatGPTConfigReady(out AProviderName, AModelName: string): Boolean;
function GeminiRequestBody(const AJPEG: RawByteString; const ALabels: TMALabelTexts): RawByteString;
{ resposta da API -> um ponto por rotulo, na ordem de ALabels }
function GeminiParsePoints(const AResponse: RawByteString; const ALabels: TMALabelTexts;
  AWidth, AHeight: Integer; out APoints: TMAImagePoints; out AError: string): Boolean;
function GeminiValidModel(const AModel: string): Boolean;
{ os pontos voltam na escala APointW x APointH; 0 = a da propria foto }
function StartGeminiJob(const AKey, AModel: string; AImage: TAIVisionImage;
  const ALabels: TMALabelTexts; APointW: Integer = 0; APointH: Integer = 0): TMAGeminiJob;
function StartChatGPTVisionJob(const AKey, AModel: string; AProviderKind: Integer;
  AImage: TAIVisionImage; const ALabels: TMALabelTexts;
  APointW: Integer = 0; APointH: Integer = 0): TMAGeminiJob;

implementation

uses
  {$IFDEF WINDOWS}Windows, WinHttp{$ELSE}fphttpclient, opensslsockets{$ENDIF};

const
  RESPONSE_LIMIT = 4 * 1024 * 1024;

type
  TMAGeminiThread = class(TThread)
  private
    FResult: TMAGeminiJob;
    FURL, FKey, FModel: string;
    FProviderKind: Integer;
    FBody: RawByteString;
    FImageBase64: string;
    FLabels: TMALabelTexts;
    FW, FH: Integer;
  protected
    procedure Execute; override;
  end;

function TMAGeminiJob.Done: Boolean;
begin
  Result := InterlockedCompareExchange(FDone, 0, 0) <> 0;
end;

procedure TMAGeminiJob.Release;
begin
  if InterlockedDecrement(FRefs) = 0 then Free;
end;

function ImageToJPEG(AImage: TAIVisionImage; AQuality: Integer): RawByteString;
var
  Img: TFPMemoryImage; W: TFPWriterJPEG; M: TMemoryStream; X, Y, P: Integer; C: TFPColor;
begin
  Result := '';
  if (AImage = nil) or (AImage.Width <= 0) or (AImage.Height <= 0) then Exit;
  Img := TFPMemoryImage.Create(AImage.Width, AImage.Height);
  W := TFPWriterJPEG.Create;
  M := TMemoryStream.Create;
  try
    C.Alpha := alphaOpaque;
    P := 0;
    for Y := 0 to AImage.Height - 1 do
      for X := 0 to AImage.Width - 1 do
      begin
        C.Red := AImage.Data[P] * 257;
        C.Green := AImage.Data[P + 1] * 257;
        C.Blue := AImage.Data[P + 2] * 257;
        Img.Colors[X, Y] := C;
        Inc(P, 3);
      end;
    W.CompressionQuality := EnsureRange(AQuality, 1, 100);
    Img.SaveToStream(M, W);
    SetLength(Result, M.Size);
    if M.Size > 0 then Move(M.Memory^, Result[1], M.Size);
  finally M.Free; W.Free; Img.Free; end;
end;

function GeminiValidModel(const AModel: string): Boolean;
var I: Integer;
begin
  Result := (AModel <> '') and (Length(AModel) <= 80);
  for I := 1 to Length(AModel) do
    if not (AModel[I] in ['a'..'z', 'A'..'Z', '0'..'9', '.', '-', '_']) then Exit(False);
end;

function ChatGPTValidModel(const AModel: string): Boolean;
var I: Integer;
begin
  Result := (AModel <> '') and (Length(AModel) <= 120);
  for I := 1 to Length(AModel) do
    if not (AModel[I] in ['a'..'z', 'A'..'Z', '0'..'9', '.', '-', '_', '/', ':']) then Exit(False);
end;

function ChatGPTConfigReady(out AProviderName, AModelName: string): Boolean;
var LLM: TAIUnifiedLLM; Loaded: Boolean;
begin
  Result := False;
  AProviderName := '';
  AModelName := '';
  LLM := TAIUnifiedLLM.Create(nil);
  try
    Loaded := LLM.LoadConfigFromAppData('MultiArm');
    if not Loaded then Loaded := LLM.LoadConfigFromAppData('ChatGPT');
    if not Loaded then Exit;
    if (LLM.ProviderKind in [llmAntigravity, llmCodex]) then Exit;
    if (AILLMProviderAccess(LLM.ProviderKind) = paKey) and (Trim(LLM.Token) = '') then Exit;
    AProviderName := AILLMProviderKindName(LLM.ProviderKind);
    AModelName := Trim(LLM.Model);
    Result := True;
  finally
    LLM.Free;
  end;
end;

function ChatGPTVisionPrompt(const ALabels: TMALabelTexts): string;
var I: Integer;
begin
  Result := 'The photo shows a small robot arm. Point to these places on the arm:' + LineEnding;
  for I := 0 to High(ALabels) do
    Result := Result + '- "' + ALabels[I].Name + '": ' + ALabels[I].Text + LineEnding;
  Result := Result +
    'Be as precise as possible: the points are used to measure joint angles. Use each label at most once. ' +
    'If a place is hidden or you are not sure, leave it out; never guess. ' +
    'Answer ONLY with a JSON array in this exact format: [{"point": [y, x], "label": "<label>"}]. ' +
    'The coordinates [y, x] must be normalized integers from 0 to 1000 (y=0 top, y=1000 bottom, x=0 left, x=1000 right).';
end;

function GeminiRequestBody(const AJPEG: RawByteString; const ALabels: TMALabelTexts): RawByteString;
var
  Root, Content, Part, Data: TJSONObject; Contents, Parts: TJSONArray; Prompt: string;
begin
  Prompt := ChatGPTVisionPrompt(ALabels);
  Root := TJSONObject.Create;
  try
    Contents := TJSONArray.Create; Root.Add('contents', Contents);
    Content := TJSONObject.Create; Contents.Add(Content);
    Parts := TJSONArray.Create; Content.Add('parts', Parts);
    Data := TJSONObject.Create;
    Data.Add('mimeType', 'image/jpeg');
    Data.Add('data', EncodeStringBase64(AJPEG));
    Part := TJSONObject.Create; Part.Add('inlineData', Data); Parts.Add(Part);
    Part := TJSONObject.Create; Part.Add('text', Prompt); Parts.Add(Part);
    Data := TJSONObject.Create;
    Data.Add('responseMimeType', 'application/json');
    Root.Add('generationConfig', Data);
    Result := Root.AsJSON;
  finally Root.Free; end;
end;

function ParseJSON(const S: string): TJSONData;
begin
  Result := nil;
  try Result := GetJSON(S); except FreeAndNil(Result); end;
end;

function ChatGPTParsePoints(const AText: string; const ALabels: TMALabelTexts;
  AWidth, AHeight: Integer; out APoints: TMAImagePoints; out AError: string): Boolean;
var
  Arr, Pt: TJSONData; I, J, A, B: Integer; L: string; O: TJSONObject; X, Y: Double;
begin
  Result := False;
  AError := '';
  APoints := nil;
  SetLength(APoints, Length(ALabels));
  { alguns modelos embrulham a lista em ```json }
  A := Pos('[', AText);
  B := 0;
  for I := Length(AText) downto 1 do if AText[I] = ']' then begin B := I; Break; end;
  if (A = 0) or (B < A) then
  begin
    AError := 'A IA respondeu sem os pontos do braco.';
    Exit;
  end;
  Arr := ParseJSON(Copy(AText, A, B - A + 1));
  try
    if not (Arr is TJSONArray) then
    begin
      AError := 'A IA respondeu sem os pontos do braco.';
      Exit;
    end;
    for I := 0 to Arr.Count - 1 do
    begin
      if not (Arr.Items[I] is TJSONObject) then Continue;
      O := TJSONObject(Arr.Items[I]);
      L := LowerCase(Trim(O.Get('label', '')));
      Pt := O.Find('point');
      if not (Pt is TJSONArray) or (Pt.Count <> 2) or
        (Pt.Items[0].JSONType <> jtNumber) or (Pt.Items[1].JSONType <> jtNumber) then Continue;
      Y := Pt.Items[0].AsFloat; X := Pt.Items[1].AsFloat;
      if (X < 0) or (X > 1000) or (Y < 0) or (Y > 1000) then Continue;
      for J := 0 to High(ALabels) do
        if (L = LowerCase(ALabels[J].Name)) and not APoints[J].Found then
        begin
          APoints[J].Found := True;
          APoints[J].X := X / 1000 * AWidth;
          APoints[J].Y := Y / 1000 * AHeight;
        end;
    end;
    Result := True;
  finally Arr.Free; end;
end;

function GeminiParsePoints(const AResponse: RawByteString; const ALabels: TMALabelTexts;
  AWidth, AHeight: Integer; out APoints: TMAImagePoints; out AError: string): Boolean;
var
  D, Parts: TJSONData; I: Integer; Txt: string;
begin
  Result := False;
  AError := '';
  APoints := nil;
  SetLength(APoints, Length(ALabels));
  Txt := '';
  D := ParseJSON(AResponse);
  try
    if D <> nil then
    begin
      Parts := D.FindPath('candidates[0].content.parts');
      if Parts is TJSONArray then
        for I := 0 to Parts.Count - 1 do
          if (Parts.Items[I] is TJSONObject) and not TJSONObject(Parts.Items[I]).Get('thought', False) then
            Txt := Txt + TJSONObject(Parts.Items[I]).Get('text', '');
    end;
  finally D.Free; end;
  Result := ChatGPTParsePoints(Txt, ALabels, AWidth, AHeight, APoints, AError);
end;

function ErrorText(const AResponse: RawByteString): string;
var D, E: TJSONData;
begin
  Result := '';
  D := ParseJSON(AResponse);
  try
    if D <> nil then
    begin
      E := D.FindPath('error.message');
      if (E <> nil) and (E.JSONType = jtString) then Result := E.AsString;
    end;
  finally D.Free; end;
  Result := Copy(Trim(Result), 1, 300);
end;

{$IFDEF WINDOWS}
function SetTimeouts(Session: HINTERNET; Resolve, Connect, Send, Receive: LongInt): BOOL; stdcall;
  external 'winhttp.dll' name 'WinHttpSetTimeouts';

function DefaultPost(const AURL, AKey: string; const ABody: RawByteString;
  out AResponse: RawByteString; out AStatus: Integer; out AError: string): Boolean;
var
  Ses, Con, Req: HINTERNET; Host, Path, Head: UnicodeString; Rest: string; P: Integer;
  Code, Size, Got: DWORD; Buf: array[0..16383] of Byte;
begin
  Result := False; AResponse := ''; AStatus := 0; AError := '';
  Rest := Copy(AURL, Length('https://') + 1, MaxInt);
  P := Pos('/', Rest);
  Host := UTF8Decode(Copy(Rest, 1, P - 1));
  Path := UTF8Decode(Copy(Rest, P, MaxInt));
  Head := UTF8Decode('Content-Type: application/json'#13#10 + 'x-goog-api-key: ' + AKey + #13#10);
  Con := nil; Req := nil;
  Ses := WinHttpOpen('MultiArm', WINHTTP_ACCESS_TYPE_DEFAULT_PROXY, nil, nil, 0);
  try
    if Ses <> nil then
    begin
      SetTimeouts(Ses, 15000, 15000, MA_GEMINI_TIMEOUT_MS, MA_GEMINI_TIMEOUT_MS);
      Con := WinHttpConnect(Ses, PWideChar(Host), 443, 0);
    end;
    if Con <> nil then
      Req := WinHttpOpenRequest(Con, 'POST', PWideChar(Path), nil, nil, nil, WINHTTP_FLAG_SECURE);
    Size := SizeOf(Code); Code := 0;
    if (Req = nil) or
      not WinHttpSendRequest(Req, PWideChar(Head), Length(Head), Pointer(ABody), Length(ABody), Length(ABody), 0) or
      not WinHttpReceiveResponse(Req, nil) or
      not WinHttpQueryHeaders(Req, WINHTTP_QUERY_STATUS_CODE or WINHTTP_QUERY_FLAG_NUMBER, nil, @Code, @Size, nil) then
    begin
      AError := Format('Sem resposta do Google (erro %d). Confira a internet.', [GetLastError]);
      Exit;
    end;
    AStatus := Code;
    repeat
      Got := 0;
      if not WinHttpReadData(Req, @Buf, SizeOf(Buf), @Got) then
      begin
        AError := Format('Sem resposta do Google (erro %d). Confira a internet.', [GetLastError]);
        Exit;
      end;
      if Got = 0 then Break;
      P := Length(AResponse);
      if P + Integer(Got) > RESPONSE_LIMIT then begin AError := 'Resposta do Google grande demais.'; Exit; end;
      SetLength(AResponse, P + Integer(Got));
      Move(Buf, AResponse[P + 1], Got);
    until False;
    Result := True;
  finally
    if Req <> nil then WinHttpCloseHandle(Req);
    if Con <> nil then WinHttpCloseHandle(Con);
    if Ses <> nil then WinHttpCloseHandle(Ses);
  end;
end;
{$ELSE}
function DefaultPost(const AURL, AKey: string; const ABody: RawByteString;
  out AResponse: RawByteString; out AStatus: Integer; out AError: string): Boolean;
var H: TFPHTTPClient; Src, Dst: TStringStream;
begin
  Result := False; AResponse := ''; AStatus := 0; AError := '';
  H := TFPHTTPClient.Create(nil);
  Src := TStringStream.Create(ABody);
  Dst := TStringStream.Create('');
  try
    H.ConnectTimeout := 15000; H.IOTimeout := MA_GEMINI_TIMEOUT_MS;
    H.AddHeader('Content-Type', 'application/json');
    H.AddHeader('x-goog-api-key', AKey);
    H.RequestBody := Src;
    try
      H.HTTPMethod('POST', AURL, Dst, []);
      AStatus := H.ResponseStatusCode;
      AResponse := Dst.DataString;
      Result := Length(AResponse) <= RESPONSE_LIMIT;
    except
      on E: Exception do AError := 'Sem resposta do Google: ' + E.Message;
    end;
  finally Dst.Free; Src.Free; H.Free; end;
end;
{$ENDIF}

function InferProviderFromModelOrKey(const AModel, AKey: string;
  ADefault: TAILLMProviderKind): TAILLMProviderKind;
var M, K: string;
begin
  Result := ADefault;
  M := LowerCase(Trim(AModel));
  K := Trim(AKey);
  if Pos('gemini', M) > 0 then Result := llmGemini
  else if Pos('claude', M) > 0 then Result := llmClaude
  else if (Pos('gpt-', M) = 1) or (Pos('o1', M) = 1) or (Pos('o3', M) = 1) or (Pos('o4', M) = 1) then
    Result := llmOpenAI
  else if Pos('/', M) > 0 then Result := llmOpenRouter
  else if Pos('AIza', K) = 1 then Result := llmGemini
  else if Pos('sk-ant-', K) = 1 then Result := llmClaude
  else if Pos('sk-or-', K) = 1 then Result := llmOpenRouter
  else if Pos('sk-', K) = 1 then Result := llmOpenAI;
end;

procedure TMAGeminiThread.Execute;
var
  Resp: RawByteString;
  Status: Integer;
  Err, LToken, LowErr: string;
  Ok, Loaded: Boolean;
  LLM: TAIUnifiedLLM;
begin
  Err := '';
  LToken := '';
  try
    if Assigned(MAGeminiPost) then
    begin
      Ok := MAGeminiPost(FURL, FKey, FBody, Resp, Status, Err);
      if not Ok then FResult.FFailure := gfRetry
      else if Status <> 200 then
      begin
        Err := Trim(Format('O Google recusou o pedido (%d). %s', [Status, ErrorText(Resp)]));
        if (Status = 429) or (Status >= 500) then FResult.FFailure := gfRetry
        else FResult.FFailure := gfFatal;
      end
      else if not GeminiParsePoints(Resp, FLabels, FW, FH, FResult.FPoints, Err) then
        FResult.FFailure := gfRetry;
    end
    else
    begin
      LLM := TAIUnifiedLLM.Create(nil);
      try
        Loaded := LLM.LoadConfigFromAppData('MultiArm');
        if not Loaded then Loaded := LLM.LoadConfigFromAppData('ChatGPT');
        if FProviderKind >= 0 then
          LLM.ProviderKind := TAILLMProviderKind(FProviderKind)
        else if not Loaded or (Trim(FKey) <> '') then
          LLM.ProviderKind := InferProviderFromModelOrKey(FModel, FKey, LLM.ProviderKind);
        if Trim(FModel) <> '' then LLM.Model := Trim(FModel);
        if Trim(FKey) <> '' then LLM.Token := Trim(FKey);
        LToken := LLM.Token;
        if LLM.ProviderKind in [llmAntigravity, llmCodex] then
        begin
          FResult.FFailure := gfFatal;
          Err := 'O provedor ' + AILLMProviderKindName(LLM.ProviderKind) +
            ' nao suporta envio de imagem. Selecione OpenAI, Gemini, Claude, OpenRouter ou Ollama.';
        end
        else if (AILLMProviderAccess(LLM.ProviderKind) = paKey) and (Trim(LLM.Token) = '') then
        begin
          FResult.FFailure := gfFatal;
          Err := 'Chave da API nao configurada no CHATGPT.';
        end
        else
        begin
          LLM.Timeout := MA_GEMINI_TIMEOUT_MS;
          LLM.Temperature := 0.1;
          LLM.MaxTokens := 1024;
          LLM.Stream := False;
          if not LLM.AskWithImage(ChatGPTVisionPrompt(FLabels), FImageBase64, 'image/jpeg') then
          begin
            Err := LLM.LastError;
            LowErr := LowerCase(Err);
            if (Pos('401', LowErr) > 0) or (Pos('403', LowErr) > 0) or
               (Pos('400', LowErr) > 0) or (Pos('404', LowErr) > 0) or
               (Pos('api key', LowErr) > 0) or (Pos('unauthorized', LowErr) > 0) or
               (Pos('invalid', LowErr) > 0) then
              FResult.FFailure := gfFatal
            else
              FResult.FFailure := gfRetry;
          end
          else if not ChatGPTParsePoints(LLM.LastResult, FLabels, FW, FH, FResult.FPoints, Err) then
            FResult.FFailure := gfRetry;
        end;
      finally
        LLM.Free;
      end;
    end;
  except
    on E: Exception do begin FResult.FFailure := gfRetry; Err := E.Message; end;
  end;
  { a chave nunca aparece numa mensagem }
  if FKey <> '' then Err := StringReplace(Err, FKey, '***', [rfReplaceAll]);
  if (LToken <> '') and (LToken <> FKey) then Err := StringReplace(Err, LToken, '***', [rfReplaceAll]);
  FResult.FError := Err;
  UniqueString(FResult.FError);
  InterlockedExchange(FResult.FDone, 1);
  FResult.Release;
end;

function StartChatGPTVisionJob(const AKey, AModel: string; AProviderKind: Integer;
  AImage: TAIVisionImage; const ALabels: TMALabelTexts;
  APointW, APointH: Integer): TMAGeminiJob;
var T: TMAGeminiThread; JPEG: RawByteString;
begin
  Result := TMAGeminiJob.Create;
  Result.FRefs := 2;
  T := TMAGeminiThread.Create(True);
  T.FreeOnTerminate := True;
  T.FResult := Result;
  T.FURL := MA_GEMINI_URL + AModel + ':generateContent';
  T.FKey := AKey;
  UniqueString(T.FKey);
  T.FModel := AModel;
  UniqueString(T.FModel);
  T.FProviderKind := AProviderKind;
  T.FLabels := Copy(ALabels);
  T.FW := AImage.Width; T.FH := AImage.Height;
  if (APointW > 0) and (APointH > 0) then begin T.FW := APointW; T.FH := APointH; end;
  JPEG := ImageToJPEG(AImage);
  if Assigned(MAGeminiPost) then
    T.FBody := GeminiRequestBody(JPEG, ALabels)
  else
    T.FImageBase64 := EncodeStringBase64(JPEG);
  T.Start;
end;

function StartGeminiJob(const AKey, AModel: string; AImage: TAIVisionImage;
  const ALabels: TMALabelTexts; APointW, APointH: Integer): TMAGeminiJob;
begin
  Result := StartChatGPTVisionJob(AKey, AModel, -1, AImage, ALabels, APointW, APointH);
end;

end.
