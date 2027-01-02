unit multicnc_resin_net;

{ MultiCNC - envio do arquivo da impressora de resina pela rede (Wi-Fi).

  Muitas impressoras de resina nao tem cabo USB para o computador: recebem o
  arquivo pelo pendrive ou pela rede Wi-Fi. Esta unidade envia o arquivo
  nativo da impressora (.cxdlp, .goo, .ctb, .sl1s...) pela rede local e, se
  pedido, inicia a impressao. Protocolos:

  - Creality HALOT (HALOT-R6, ONE PLUS, SKY, MAGE, MAGE PRO): WebSocket na
    porta 18188, comandos JSON e "token" = senha de rede da tela cifrada com
    DES (chave fixa). Envio: START_FILE, blocos de 1 MiB (comprimidos com
    zlib quando a impressora pede) confirmados por START_DATA e CHECK_DATA.
    Referencia: ResinDeck (MIT, testado na HALOT-R6), que se baseia no
    HalotMageProSharp (MIT) e no que o HALOT BOX 4.7 envia.
  - Elegoo SDCP por WebSocket (Saturn 4 Ultra, Mars 5 Ultra e posteriores):
    descoberta UDP "M99999" na porta 3000; envio por HTTP POST multipart em
    http://IP:3030/uploadFile/upload em blocos de 1 MiB (campos Check,
    S-File-MD5, Offset, Uuid, TotalSize, File); inicio da impressao pelo
    comando 128 em ws://IP:3030/websocket. Referencia: OrcaSlicer
    (ElegooLink.cpp), OpenCentauri (documentacao da API SDCP) e a integracao
    elegoo-homeassistant.
  - Prusa SL1S/SL1 (PrusaLink): POST multipart em /api/files/local (API
    compativel com OctoPrint), com cabecalho X-Api-Key ou HTTP Digest.
    Referencia: PrusaSlicer (PrintHostPrusaLink.cpp) e o manual do PrusaLink.

  Nada aqui depende da tela: a mesma unidade serve o MultiCNC e os testes. }

{$mode objfpc}{$H+}

interface

uses Classes, SysUtils, Math, StrUtils, DateUtils, ssockets, sockets,
  {$ifdef windows} winsock2, {$else} BaseUnix, {$endif}
  base64, md5, sha1, zstream, fpjson, jsonparser, multisuite_resin_catalog;

type
  EResinNet = class(Exception);
  { Done/Total em bytes; Stage descreve a etapa (texto para a barra de estado) }
  TResinNetProgress = procedure(const Done, Total: Int64; const Stage: string) of object;

  TResinNetSettings = record
    Link: TResinLink;
    Host: string;          { IP ou nome; aceita "ip:porta" }
    Password: string;      { HALOT: senha de rede da tela; PrusaLink: chave da API ou senha }
    User: string;          { PrusaLink com HTTP Digest; vazio = usar a chave da API }
    StartPrint: Boolean;   { iniciar a impressao depois de enviar }
    TimeoutMs: Integer;
  end;

  TResinFoundPrinter = record
    Host, Id, Name, Machine, Brand, MainboardID, Firmware, Protocol: string;
  end;
  TResinFoundPrinters = array of TResinFoundPrinter;

  TDesBlock = array[0..7] of Byte;

function DefaultResinNetSettings: TResinNetSettings;
function ResinLinkDefaultPort(L: TResinLink): Word;
{ True quando a impressora com este tipo de conexao le a extensao do arquivo }
function ResinLinkAcceptsFile(L: TResinLink; const FileName, NativeFormat: string): Boolean;
{ Filtro do dialogo "Abrir" com o formato nativo do modelo }
function ResinNativeFilter(const NativeFormat: string): string;

{ Envia o arquivo; devolve uma frase para o log. Levanta EResinNet com a causa. }
function ResinSendFile(const S: TResinNetSettings; const AFileName: string;
  Progress: TResinNetProgress = nil): string;
{ Confere se a impressora responde (e a senha, quando ha); devolve o que ela informou }
function ResinTestConnection(const S: TResinNetSettings): string;
{ Procura impressoras Elegoo/CHITU (SDCP) na rede: "M99999" por UDP na porta 3000 }
function ResinDiscoverSDCP(TimeoutMs: Integer; const Target: string = '255.255.255.255'): TResinFoundPrinters;

{ ---- partes expostas para os testes ---- }
function DesEncryptBlock(const Key, Plain: TDesBlock): TDesBlock;
function HalotToken(const Password: string; LowerKey: Boolean): string;
function HalotUploadKey(const Data: TBytes): string;
function QtCompress(const Data: TBytes; Offset, Count: Integer): TBytes;
function QtUncompress(const Data: TBytes): TBytes;
function BytesMD5Hex(const Data: TBytes): string;
function DigestAuthorization(const Challenge, User, Password, Method, Uri, CNonce: string): string;
procedure SplitHostPort(const Host: string; DefPort: Word; out Address: string; out Port: Word);

implementation

const
  HALOT_PORT = 18188;
  HALOT_CHUNK = 1 shl 20;
  SDCP_UDP_PORT = 3000;
  SDCP_PORT = 3030;
  SDCP_CHUNK = 1 shl 20;
  CRLF = #13#10;

{ ============================ utilitarios ============================ }

function DefaultResinNetSettings: TResinNetSettings;
begin
  Result := Default(TResinNetSettings);
  Result.Link := rlUSB;
  Result.TimeoutMs := 15000;
end;

function ResinLinkDefaultPort(L: TResinLink): Word;
begin
  case L of
    rlHalot: Result := HALOT_PORT;
    rlSdcpWS: Result := SDCP_PORT;
    rlPrusaLink: Result := 80;
  else
    Result := 0;
  end;
end;

function ResinLinkAcceptsFile(L: TResinLink; const FileName, NativeFormat: string): Boolean;
var E: string;
begin
  E := LowerCase(Copy(ExtractFileExt(FileName), 2, MaxInt));
  case L of
    rlHalot: Result := (E = 'cxdlp') or (E = 'cxdlpv4');
    rlSdcpWS: Result := (E = 'goo') or (E = 'ctb');
    rlPrusaLink: Result := (E = 'sl1s') or (E = 'sl1');
  else
    Result := False;
  end;
  if (not Result) and (L <> rlUSB) and (NativeFormat <> '') then
    Result := E = LowerCase(NativeFormat);
end;

function ResinNativeFilter(const NativeFormat: string): string;
var N: string;
begin
  N := LowerCase(NativeFormat);
  if N = 'cxdlp' then Result := 'Creality HALOT|*.cxdlp;*.cxdlpv4'
  else if (N = 'goo') or (N = 'ctb') then Result := 'Elegoo/CHITUBOX|*.goo;*.ctb'
  else if N = 'sl1s' then Result := 'Prusa SL1S|*.sl1s;*.sl1'
  else Result := Format('%s|*.%s', [UpperCase(N), N]);
  Result := Result + '|All files|*.*';
end;

procedure SplitHostPort(const Host: string; DefPort: Word; out Address: string; out Port: Word);
var P: Integer; H: string;
begin
  H := Trim(Host);
  if AnsiStartsText('http://', H) then Delete(H, 1, 7);
  if AnsiStartsText('ws://', H) then Delete(H, 1, 5);
  P := Pos('/', H);
  if P > 0 then H := Copy(H, 1, P - 1);
  P := RPos(':', H);
  if (P > 1) and (Pos(':', H) = P) then
  begin
    Address := Copy(H, 1, P - 1);
    Port := StrToIntDef(Copy(H, P + 1, MaxInt), DefPort);
  end
  else
  begin
    Address := H;
    Port := DefPort;
  end;
  if Address = '' then raise EResinNet.Create('Informe o IP da impressora.');
end;

function BytesOfString(const S: string): TBytes;
begin
  Result := nil;
  SetLength(Result, Length(S));
  if S <> '' then Move(S[1], Result[0], Length(S));
end;

function StringOfBytes(const B: TBytes): string;
begin
  SetLength(Result, Length(B));
  if Length(B) > 0 then Move(B[0], Result[1], Length(B));
end;

function LoadFileBytes(const FileName: string): TBytes;
var F: TFileStream;
begin
  Result := nil;
  F := TFileStream.Create(FileName, fmOpenRead or fmShareDenyWrite);
  try
    SetLength(Result, F.Size);
    if F.Size > 0 then F.ReadBuffer(Result[0], F.Size);
  finally
    F.Free;
  end;
end;

function BytesMD5Hex(const Data: TBytes): string;
var Ctx: TMD5Context; D: TMD5Digest;
begin
  MD5Init(Ctx);
  if Length(Data) > 0 then MD5Update(Ctx, Data[0], Length(Data));
  MD5Final(Ctx, D);
  Result := LowerCase(MD5Print(D));
end;

function TextMD5(const S: string): string;
begin
  Result := LowerCase(MD5Print(MD5String(S)));
end;

function RandomHex(Bytes: Integer): string;
var I: Integer;
begin
  Result := '';
  for I := 1 to Bytes do Result := Result + LowerCase(IntToHex(Random(256), 2));
end;

function NewUuid: string;
var G: TGUID;
begin
  CreateGUID(G);
  Result := LowerCase(Copy(GUIDToString(G), 2, 36));
end;

function JsonStr(O: TJSONObject; const Key: string; const Def: string = ''): string;
var D: TJSONData;
begin
  Result := Def;
  if O = nil then Exit;
  D := O.Find(Key);
  if (D <> nil) and not (D.JSONType in [jtNull, jtObject, jtArray]) then Result := D.AsString;
end;

function JsonInt(O: TJSONObject; const Key: string; Def: Int64 = 0): Int64;
var D: TJSONData;
begin
  Result := Def;
  if O = nil then Exit;
  D := O.Find(Key);
  if D = nil then Exit;
  case D.JSONType of
    jtNumber: Result := D.AsInt64;
    jtString: Result := StrToInt64Def(Trim(D.AsString), Def);
    jtBoolean: Result := Ord(D.AsBoolean);
  else
  end;
end;

function JsonObj(O: TJSONObject; const Key: string): TJSONObject;
var D: TJSONData;
begin
  Result := nil;
  if O = nil then Exit;
  D := O.Find(Key);
  if (D <> nil) and (D.JSONType = jtObject) then Result := TJSONObject(D);
end;

function ParseJsonObject(const S: string): TJSONObject;
var D: TJSONData;
begin
  Result := nil;
  try
    D := GetJSON(S);
  except
    Exit;
  end;
  if D is TJSONObject then Result := TJSONObject(D) else D.Free;
end;

{ espera ate ter dado para ler no socket (ou conexao pendente, no servidor) }
function WaitReadable(Handle: THandle; TimeoutMs: Integer): Boolean;
var
  FDS: TFDSet;
  TV: TTimeVal;
begin
  if TimeoutMs < 0 then TimeoutMs := 0;
  TV.tv_sec := TimeoutMs div 1000;
  TV.tv_usec := (TimeoutMs mod 1000) * 1000;
  {$ifdef windows}
  FD_ZERO(FDS);
  FD_SET(Handle, FDS);
  Result := select(0, @FDS, nil, nil, @TV) > 0;  { o 1o argumento nao e usado no Windows }
  {$else}
  if Handle >= 1024 then raise EResinNet.Create('Muitas conexoes abertas.');  { FD_SETSIZE }
  fpFD_ZERO(FDS);
  fpFD_SET(Handle, FDS);
  Result := fpSelect(Handle + 1, @FDS, nil, nil, @TV) > 0;
  {$endif}
end;

function Deadline(Ms: Integer): QWord;
begin
  Result := GetTickCount64 + QWord(Max(Ms, 1));
end;

function Remaining(DL: QWord): Integer;
var Now: QWord;
begin
  Now := GetTickCount64;
  if Now >= DL then Result := 0 else Result := DL - Now;
end;

{ ============================ conexao TCP ============================ }

type
  TTcpConn = class
  private
    FSock: TSocketStream;
    FPending: TBytes;      { lido do socket e ainda nao consumido }
    function FillMore(DL: QWord): Boolean;
  public
    constructor Connect(const Host: string; Port: Word; TimeoutMs: Integer);
    destructor Destroy; override;
    procedure WriteAll(const Data; Count: Integer);
    procedure WriteStr(const S: string);
    procedure ReadExact(var Buf; Count: Integer; DL: QWord);
    function ReadLine(DL: QWord): string;          { sem CRLF }
    function ReadToClose(DL: QWord): TBytes;
    function TryReadSome(DL: QWord): Boolean;      { False quando a conexao fechou }
  end;

constructor TTcpConn.Connect(const Host: string; Port: Word; TimeoutMs: Integer);
begin
  inherited Create;
  try
    FSock := TInetSocket.Create(Host, Port, TimeoutMs);
    {$IFDEF UNIX}
      {$IF DECLARED(MSG_NOSIGNAL)}
      FSock.WriteFlags := MSG_NOSIGNAL;
      {$ENDIF}
    {$ENDIF}
  except
    on E: Exception do
      raise EResinNet.CreateFmt('Nao foi possivel conectar em %s:%d (%s). Confira o IP, se a impressora ' +
        'esta ligada na mesma rede Wi-Fi e se o envio pela rede esta ativado na tela dela.', [Host, Port, E.Message]);
  end;
end;

destructor TTcpConn.Destroy;
begin
  FSock.Free;
  inherited Destroy;
end;

procedure TTcpConn.WriteAll(const Data; Count: Integer);
var P: PByte; N: Integer;
begin
  P := @Data;
  while Count > 0 do
  begin
    N := FSock.Write(P^, Min(Count, 65536));
    if N <= 0 then raise EResinNet.Create('A impressora fechou a conexao durante o envio.');
    Inc(P, N);
    Dec(Count, N);
  end;
end;

procedure TTcpConn.WriteStr(const S: string);
begin
  if S <> '' then WriteAll(S[1], Length(S));
end;

function TTcpConn.FillMore(DL: QWord): Boolean;
var Buf: array[0..65535] of Byte; N, Old: Integer;
begin
  Result := False;
  if not WaitReadable(FSock.Handle, Remaining(DL)) then
    raise EResinNet.Create('A impressora nao respondeu a tempo.');
  N := FSock.Read(Buf, SizeOf(Buf));
  if N <= 0 then Exit;
  Old := Length(FPending);
  SetLength(FPending, Old + N);
  Move(Buf[0], FPending[Old], N);
  Result := True;
end;

function TTcpConn.TryReadSome(DL: QWord): Boolean;
begin
  Result := FillMore(DL);
end;

procedure TTcpConn.ReadExact(var Buf; Count: Integer; DL: QWord);
begin
  while Length(FPending) < Count do
    if not FillMore(DL) then raise EResinNet.Create('A impressora fechou a conexao.');
  if Count > 0 then Move(FPending[0], Buf, Count);
  FPending := Copy(FPending, Count, MaxInt);
end;

function TTcpConn.ReadLine(DL: QWord): string;
var I: Integer;
begin
  repeat
    for I := 0 to Length(FPending) - 1 do
      if FPending[I] = 10 then
      begin
        SetLength(Result, I);
        if I > 0 then Move(FPending[0], Result[1], I);
        FPending := Copy(FPending, I + 1, MaxInt);
        if (Result <> '') and (Result[Length(Result)] = #13) then SetLength(Result, Length(Result) - 1);
        Exit;
      end;
    if not FillMore(DL) then
    begin
      Result := StringOfBytes(FPending);
      SetLength(FPending, 0);
      if Result = '' then raise EResinNet.Create('A impressora fechou a conexao.');
      Exit;
    end;
  until False;
end;

function TTcpConn.ReadToClose(DL: QWord): TBytes;
begin
  try
    while FillMore(DL) do ;
  except
    on EResinNet do if Length(FPending) = 0 then raise;
  end;
  Result := FPending;
  SetLength(FPending, 0);
end;

{ ============================ HTTP simples ============================ }

type
  THttpBody = record
    Prefix, Suffix: string;    { texto antes e depois do arquivo (multipart) }
    Data: TBytes;              { arquivo inteiro }
    Offset, Count: Integer;    { faixa do arquivo neste pedido }
  end;

  THttpReply = record
    Status: Integer;
    Headers: TStringList;      { "Nome: valor" }
    Body: string;
  end;

function HeaderValue(H: TStrings; const Name: string): string;
var I, P: Integer;
begin
  Result := '';
  if H = nil then Exit;
  for I := 0 to H.Count - 1 do
  begin
    P := Pos(':', H[I]);
    if (P > 0) and SameText(Trim(Copy(H[I], 1, P - 1)), Name) then Exit(Trim(Copy(H[I], P + 1, MaxInt)));
  end;
end;

function HttpRequest(const Host: string; Port: Word; const Method, Path, ExtraHeaders: string;
  const Body: THttpBody; TimeoutMs: Integer; Progress: TResinNetProgress; ProgressBase, ProgressTotal: Int64;
  const Stage: string): THttpReply;
var
  C: TTcpConn; Req, Line: string; Len: Int64; DL: QWord; Sent, Piece, ChunkLen: Integer;
  Raw: TBytes; Chunked: Boolean;

  procedure CheckSize(Total: Int64; Piece: Integer);
  begin
    if (Piece < 0) or (Total > 64 * 1024 * 1024) then
      raise EResinNet.Create('Resposta HTTP da impressora com tamanho invalido.');
  end;

begin
  Result := Default(THttpReply);
  Result.Headers := TStringList.Create;
  try
  C := TTcpConn.Connect(Host, Port, Min(TimeoutMs, 8000));
  try
    Len := Length(Body.Prefix) + Body.Count + Length(Body.Suffix);
    Req := Method + ' ' + Path + ' HTTP/1.1' + CRLF +
      'Host: ' + Host + IfThen(Port <> 80, ':' + IntToStr(Port), '') + CRLF +
      'User-Agent: MultiCNC' + CRLF +
      'Accept: application/json, */*' + CRLF +
      'Connection: close' + CRLF + ExtraHeaders;
    if (Len > 0) or (Method = 'POST') or (Method = 'PUT') then
      Req := Req + 'Content-Length: ' + IntToStr(Len) + CRLF;
    C.WriteStr(Req + CRLF);
    C.WriteStr(Body.Prefix);
    Sent := 0;
    while Sent < Body.Count do
    begin
      Piece := Min(65536, Body.Count - Sent);
      C.WriteAll(Body.Data[Body.Offset + Sent], Piece);
      Inc(Sent, Piece);
      if Assigned(Progress) then Progress(ProgressBase + Sent, ProgressTotal, Stage);
    end;
    C.WriteStr(Body.Suffix);
    DL := Deadline(TimeoutMs);
    Line := C.ReadLine(DL);
    if not AnsiStartsText('HTTP/', Line) then
      raise EResinNet.Create('Resposta HTTP invalida da impressora: ' + Copy(Line, 1, 80));
    Result.Status := StrToIntDef(ExtractWord(2, Line, [' ']), 0);
    repeat
      Line := C.ReadLine(DL);
      if Line <> '' then Result.Headers.Add(Line);
      if Result.Headers.Count > 500 then raise EResinNet.Create('Resposta HTTP invalida da impressora.');
    until Line = '';
    Chunked := Pos('chunked', LowerCase(HeaderValue(Result.Headers, 'Transfer-Encoding'))) > 0;
    if Chunked then
    begin
      Result.Body := '';
      repeat
        Line := C.ReadLine(DL);
        ChunkLen := StrToIntDef('$' + Trim(ExtractWord(1, Line, [';'])), -1);
        CheckSize(Int64(Length(Result.Body)) + ChunkLen, ChunkLen);
        if ChunkLen > 0 then
        begin
          SetLength(Raw, ChunkLen);
          C.ReadExact(Raw[0], ChunkLen, DL);
          Result.Body := Result.Body + StringOfBytes(Raw);
          C.ReadLine(DL);
        end;
      until ChunkLen = 0;
    end
    else if HeaderValue(Result.Headers, 'Content-Length') <> '' then
    begin
      ChunkLen := StrToIntDef(HeaderValue(Result.Headers, 'Content-Length'), -1);
      CheckSize(ChunkLen, ChunkLen);
      SetLength(Raw, ChunkLen);
      if ChunkLen > 0 then C.ReadExact(Raw[0], ChunkLen, DL);
      Result.Body := StringOfBytes(Raw);
    end
    else if not SameText(Method, 'HEAD') and (Result.Status <> 204) and (Result.Status <> 304) then
      Result.Body := StringOfBytes(C.ReadToClose(DL));
  finally
    C.Free;
  end;
  except
    { quem chamou nunca recebe o Headers deste pedido }
    FreeAndNil(Result.Headers);
    raise;
  end;
end;

function EmptyBody: THttpBody;
begin
  Result := Default(THttpBody);
end;

{ ---- HTTP Digest (RFC 7616 com MD5, qop=auth) ---- }

function DigestParam(const Challenge, Name: string): string;
var P, Q: Integer; L: string;
begin
  Result := '';
  L := LowerCase(Challenge);
  P := Pos(LowerCase(Name) + '=', L);
  while (P > 1) and not (L[P - 1] in [' ', ',', #9]) do
    P := PosEx(LowerCase(Name) + '=', L, P + 1);
  if P = 0 then Exit;
  Inc(P, Length(Name) + 1);
  if (P <= Length(Challenge)) and (Challenge[P] = '"') then
  begin
    Q := PosEx('"', Challenge, P + 1);
    if Q = 0 then Q := Length(Challenge) + 1;
    Result := Copy(Challenge, P + 1, Q - P - 1);
  end
  else
  begin
    Q := P;
    while (Q <= Length(Challenge)) and (Challenge[Q] <> ',') do Inc(Q);
    Result := Trim(Copy(Challenge, P, Q - P));
  end;
end;

function DigestAuthorization(const Challenge, User, Password, Method, Uri, CNonce: string): string;
var Realm, Nonce, Qop, Opaque, HA1, HA2, Resp, NC: string;
begin
  Realm := DigestParam(Challenge, 'realm');
  Nonce := DigestParam(Challenge, 'nonce');
  Qop := DigestParam(Challenge, 'qop');
  Opaque := DigestParam(Challenge, 'opaque');
  NC := '00000001';
  HA1 := TextMD5(User + ':' + Realm + ':' + Password);
  HA2 := TextMD5(Method + ':' + Uri);
  if Qop <> '' then
  begin
    Qop := 'auth';
    Resp := TextMD5(HA1 + ':' + Nonce + ':' + NC + ':' + CNonce + ':' + Qop + ':' + HA2);
  end
  else
    Resp := TextMD5(HA1 + ':' + Nonce + ':' + HA2);
  Result := Format('Digest username="%s", realm="%s", nonce="%s", uri="%s", algorithm=MD5, response="%s"',
    [User, Realm, Nonce, Uri, Resp]);
  if Qop <> '' then Result := Result + Format(', qop=%s, nc=%s, cnonce="%s"', [Qop, NC, CNonce]);
  if Opaque <> '' then Result := Result + Format(', opaque="%s"', [Opaque]);
end;

{ ============================ WebSocket (RFC 6455) ============================ }

type
  TWsClient = class
  private
    FConn: TTcpConn;
    procedure SendFrame(Opcode: Byte; const Data: TBytes);
  public
    constructor Connect(const Host: string; Port: Word; const Path: string; TimeoutMs: Integer);
    destructor Destroy; override;
    procedure SendText(const S: string);
    procedure SendBinary(const Data: TBytes);
    { proxima mensagem de texto; mensagens binarias sao descartadas }
    function ReceiveText(TimeoutMs: Integer): string;
  end;

constructor TWsClient.Connect(const Host: string; Port: Word; const Path: string; TimeoutMs: Integer);
var
  Key, Expected, Line, Status: string; DL: QWord; I: Integer; KeyBytes: TBytes; Headers: TStringList;
begin
  inherited Create;
  FConn := TTcpConn.Connect(Host, Port, Min(TimeoutMs, 8000));
  SetLength(KeyBytes, 16);
  for I := 0 to 15 do KeyBytes[I] := Random(256);
  Key := EncodeStringBase64(StringOfBytes(KeyBytes));
  FConn.WriteStr('GET ' + Path + ' HTTP/1.1' + CRLF +
    'Host: ' + Host + ':' + IntToStr(Port) + CRLF +
    'Upgrade: websocket' + CRLF +
    'Connection: Upgrade' + CRLF +
    'Sec-WebSocket-Key: ' + Key + CRLF +
    'Sec-WebSocket-Version: 13' + CRLF + CRLF);
  DL := Deadline(TimeoutMs);
  Status := FConn.ReadLine(DL);
  Headers := TStringList.Create;
  try
    repeat
      Line := FConn.ReadLine(DL);
      if Line <> '' then Headers.Add(Line);
    until Line = '';
    if ExtractWord(2, Status, [' ']) <> '101' then
      raise EResinNet.Create('A impressora recusou a conexao WebSocket: ' + Status);
    Expected := EncodeStringBase64(StringOfBytes(TBytes(
      SHA1String(Key + '258EAFA5-E914-47DA-95CA-C5AB0DC85B11'))));
    if (HeaderValue(Headers, 'Sec-WebSocket-Accept') <> '') and
       (HeaderValue(Headers, 'Sec-WebSocket-Accept') <> Expected) then
      raise EResinNet.Create('Resposta WebSocket invalida (Sec-WebSocket-Accept).');
  finally
    Headers.Free;
  end;
end;

destructor TWsClient.Destroy;
begin
  if FConn <> nil then
  try
    SendFrame($8, nil);
  except
  end;
  FConn.Free;
  inherited Destroy;
end;

procedure TWsClient.SendFrame(Opcode: Byte; const Data: TBytes);
var Head: TBytes; N, H, I: Integer; Mask: array[0..3] of Byte; Payload: TBytes;
begin
  N := Length(Data);
  if N < 126 then H := 2 else if N <= $FFFF then H := 4 else H := 10;
  SetLength(Head, H + 4);
  Head[0] := $80 or Opcode;
  if N < 126 then Head[1] := $80 or N
  else if N <= $FFFF then
  begin
    Head[1] := $80 or 126;
    Head[2] := (N shr 8) and $FF; Head[3] := N and $FF;
  end
  else
  begin
    Head[1] := $80 or 127;
    for I := 0 to 7 do Head[2 + I] := (Int64(N) shr (8 * (7 - I))) and $FF;
  end;
  for I := 0 to 3 do begin Mask[I] := Random(256); Head[H + I] := Mask[I]; end;
  SetLength(Payload, N);
  for I := 0 to N - 1 do Payload[I] := Data[I] xor Mask[I and 3];
  FConn.WriteAll(Head[0], Length(Head));
  if N > 0 then FConn.WriteAll(Payload[0], N);
end;

procedure TWsClient.SendText(const S: string);
begin
  SendFrame($1, BytesOfString(S));
end;

procedure TWsClient.SendBinary(const Data: TBytes);
begin
  SendFrame($2, Data);
end;

function TWsClient.ReceiveText(TimeoutMs: Integer): string;
var
  DL: QWord; B: array[0..7] of Byte; Op: Byte; Fin, Masked: Boolean; Len: Int64; I: Integer;
  Mask: array[0..3] of Byte; Payload, Msg: TBytes; MsgOp: Byte;
begin
  DL := Deadline(TimeoutMs);
  SetLength(Msg, 0); MsgOp := 0;
  repeat
    FConn.ReadExact(B[0], 2, DL);
    Fin := (B[0] and $80) <> 0;
    Op := B[0] and $0F;
    Masked := (B[1] and $80) <> 0;
    Len := B[1] and $7F;
    if Len = 126 then
    begin
      FConn.ReadExact(B[0], 2, DL);
      Len := (B[0] shl 8) or B[1];
    end
    else if Len = 127 then
    begin
      FConn.ReadExact(B[0], 8, DL);
      Len := 0;
      for I := 0 to 7 do Len := (Len shl 8) or B[I];
    end;
    { tamanho de 64 bits com o bit de sinal fica negativo; mensagem em pedacos soma }
    if (Len < 0) or (Len + Length(Msg) > 64 * 1024 * 1024) then raise EResinNet.Create('Mensagem WebSocket grande demais.');
    if Masked then FConn.ReadExact(Mask[0], 4, DL);
    SetLength(Payload, Len);
    if Len > 0 then FConn.ReadExact(Payload[0], Len, DL);
    if Masked then
      for I := 0 to Len - 1 do Payload[I] := Payload[I] xor Mask[I and 3];
    case Op of
      $8: raise EResinNet.Create('A impressora fechou a conexao WebSocket.');
      $9: SendFrame($A, Payload);
      $A: ;
      $0, $1, $2:
        begin
          if Op <> 0 then MsgOp := Op;
          I := Length(Msg);
          SetLength(Msg, I + Len);
          if Len > 0 then Move(Payload[0], Msg[I], Len);
          if Fin then
          begin
            if MsgOp = $1 then Exit(StringOfBytes(Msg));
            SetLength(Msg, 0);      { binario: a impressora nao usa }
          end;
        end;
    end;
  until False;
end;

{ ============================ DES (FIPS 46-3) ============================ }

const
  DES_IP: array[0..63] of Byte = (58,50,42,34,26,18,10,2,60,52,44,36,28,20,12,4,62,54,46,38,30,22,14,6,
    64,56,48,40,32,24,16,8,57,49,41,33,25,17,9,1,59,51,43,35,27,19,11,3,61,53,45,37,29,21,13,5,63,55,47,39,31,23,15,7);
  DES_FP: array[0..63] of Byte = (40,8,48,16,56,24,64,32,39,7,47,15,55,23,63,31,38,6,46,14,54,22,62,30,
    37,5,45,13,53,21,61,29,36,4,44,12,52,20,60,28,35,3,43,11,51,19,59,27,34,2,42,10,50,18,58,26,33,1,41,9,49,17,57,25);
  DES_E: array[0..47] of Byte = (32,1,2,3,4,5,4,5,6,7,8,9,8,9,10,11,12,13,12,13,14,15,16,17,
    16,17,18,19,20,21,20,21,22,23,24,25,24,25,26,27,28,29,28,29,30,31,32,1);
  DES_P: array[0..31] of Byte = (16,7,20,21,29,12,28,17,1,15,23,26,5,18,31,10,2,8,24,14,32,27,3,9,19,13,30,6,22,11,4,25);
  DES_PC1: array[0..55] of Byte = (57,49,41,33,25,17,9,1,58,50,42,34,26,18,10,2,59,51,43,35,27,19,11,3,
    60,52,44,36,63,55,47,39,31,23,15,7,62,54,46,38,30,22,14,6,61,53,45,37,29,21,13,5,28,20,12,4);
  DES_PC2: array[0..47] of Byte = (14,17,11,24,1,5,3,28,15,6,21,10,23,19,12,4,26,8,16,7,27,20,13,2,
    41,52,31,37,47,55,30,40,51,45,33,48,44,49,39,56,34,53,46,42,50,36,29,32);
  DES_SHIFTS: array[0..15] of Byte = (1,1,2,2,2,2,2,2,1,2,2,2,2,2,2,1);
  DES_S: array[0..7, 0..63] of Byte = (
    (14,4,13,1,2,15,11,8,3,10,6,12,5,9,0,7,0,15,7,4,14,2,13,1,10,6,12,11,9,5,3,8,
     4,1,14,8,13,6,2,11,15,12,9,7,3,10,5,0,15,12,8,2,4,9,1,7,5,11,3,14,10,0,6,13),
    (15,1,8,14,6,11,3,4,9,7,2,13,12,0,5,10,3,13,4,7,15,2,8,14,12,0,1,10,6,9,11,5,
     0,14,7,11,10,4,13,1,5,8,12,6,9,3,2,15,13,8,10,1,3,15,4,2,11,6,7,12,0,5,14,9),
    (10,0,9,14,6,3,15,5,1,13,12,7,11,4,2,8,13,7,0,9,3,4,6,10,2,8,5,14,12,11,15,1,
     13,6,4,9,8,15,3,0,11,1,2,12,5,10,14,7,1,10,13,0,6,9,8,7,4,15,14,3,11,5,2,12),
    (7,13,14,3,0,6,9,10,1,2,8,5,11,12,4,15,13,8,11,5,6,15,0,3,4,7,2,12,1,10,14,9,
     10,6,9,0,12,11,7,13,15,1,3,14,5,2,8,4,3,15,0,6,10,1,13,8,9,4,5,11,12,7,2,14),
    (2,12,4,1,7,10,11,6,8,5,3,15,13,0,14,9,14,11,2,12,4,7,13,1,5,0,15,10,3,9,8,6,
     4,2,1,11,10,13,7,8,15,9,12,5,6,3,0,14,11,8,12,7,1,14,2,13,6,15,0,9,10,4,5,3),
    (12,1,10,15,9,2,6,8,0,13,3,4,14,7,5,11,10,15,4,2,7,12,9,5,6,1,13,14,0,11,3,8,
     9,14,15,5,2,8,12,3,7,0,4,10,1,13,11,6,4,3,2,12,9,5,15,10,11,14,1,7,6,0,8,13),
    (4,11,2,14,15,0,8,13,3,12,9,7,5,10,6,1,13,0,11,7,4,9,1,10,14,3,5,12,2,15,8,6,
     1,4,11,13,12,3,7,14,10,15,6,8,0,5,9,2,6,11,13,8,1,4,10,7,9,5,0,15,14,2,3,12),
    (13,2,8,4,6,15,11,1,10,9,3,14,5,0,12,7,1,15,13,8,10,3,7,4,12,5,6,11,0,14,9,2,
     7,11,4,1,9,12,14,2,0,6,10,13,15,3,5,8,2,1,14,7,4,10,8,13,15,12,9,0,3,5,6,11));

{ saida bit i (do mais significativo) = bit Table[i] da entrada de InBits bits }
function DesPermute(V: QWord; const Table: array of Byte; InBits: Integer): QWord;
var I: Integer;
begin
  Result := 0;
  for I := 0 to High(Table) do
    Result := (Result shl 1) or ((V shr (InBits - Table[I])) and 1);
end;

function DesRot28(V: LongWord; N: Integer): LongWord;
begin
  Result := ((V shl N) or (V shr (28 - N))) and $0FFFFFFF;
end;

function DesFeistel(R: LongWord; SubKey: QWord): LongWord;
var X: QWord; S: LongWord; Box, Six, Row, Col: Integer;
begin
  X := DesPermute(R, DES_E, 32) xor SubKey;
  S := 0;
  for Box := 0 to 7 do
  begin
    Six := (X shr (42 - 6 * Box)) and $3F;
    Row := ((Six shr 4) and 2) or (Six and 1);
    Col := (Six shr 1) and $F;
    S := (S shl 4) or DES_S[Box, Row * 16 + Col];
  end;
  Result := LongWord(DesPermute(S, DES_P, 32));
end;

function DesEncryptBlock(const Key, Plain: TDesBlock): TDesBlock;
var K, IPv, OutV, V: QWord; C, D, L, R, Next: LongWord; Round, I: Integer;
begin
  V := 0; for I := 0 to 7 do V := (V shl 8) or Key[I];
  K := DesPermute(V, DES_PC1, 64);
  C := (K shr 28) and $0FFFFFFF;
  D := K and $0FFFFFFF;
  V := 0; for I := 0 to 7 do V := (V shl 8) or Plain[I];
  IPv := DesPermute(V, DES_IP, 64);
  L := IPv shr 32;
  R := IPv and $FFFFFFFF;
  for Round := 0 to 15 do
  begin
    C := DesRot28(C, DES_SHIFTS[Round]);
    D := DesRot28(D, DES_SHIFTS[Round]);
    Next := L xor DesFeistel(R, DesPermute((QWord(C) shl 28) or D, DES_PC2, 56));
    L := R;
    R := Next;
  end;
  OutV := DesPermute((QWord(R) shl 32) or L, DES_FP, 64);
  for I := 0 to 7 do Result[I] := (OutV shr (56 - 8 * I)) and $FF;
end;

{ ============================ Creality HALOT ============================ }

const
  HALOT_DES_KEY: TDesBlock = (Ord('a'), Ord('8'), Ord('5'), Ord('e'), Ord('9'), Ord('d'), Ord('6'), Ord('8'));
  HALOT_LOWER_KEY: TDesBlock = ($AC, $47, $B0, $02, $88, $15, $6E, $5C);

function HalotToken(const Password: string; LowerKey: Boolean): string;
var Block, Enc: TDesBlock; I: Integer; Raw: string;
begin
  if (Password = '') or (Length(Password) > 8) then
    raise EResinNet.Create('A senha de rede da HALOT tem de 1 a 8 caracteres (aparece na tela da impressora).');
  for I := 1 to Length(Password) do
    if Ord(Password[I]) > 127 then
      raise EResinNet.Create('A senha de rede da HALOT so aceita letras e numeros sem acento.');
  { PKCS#7 em 8 bytes; so o primeiro bloco vai no token }
  FillChar(Block, SizeOf(Block), 8 - Length(Password) mod 8);
  for I := 1 to Length(Password) do Block[I - 1] := Ord(Password[I]);
  Enc := DesEncryptBlock(HALOT_DES_KEY, Block);
  SetLength(Raw, 8);
  Move(Enc[0], Raw[1], 8);
  if LowerKey and (Length(Password) > 4) then
  begin
    SetLength(Raw, 16);
    Move(HALOT_LOWER_KEY[0], Raw[9], 8);
  end;
  Result := EncodeStringBase64(Raw);
end;

function HalotUploadKey(const Data: TBytes): string;
var N: Integer; V: LongInt;
begin
  N := Length(Data);
  if N < 4 then Exit('0');
  V := LongInt(LongWord(Data[N - 4]) or (LongWord(Data[N - 3]) shl 8) or
    (LongWord(Data[N - 2]) shl 16) or (LongWord(Data[N - 1]) shl 24));
  if V < 0 then Result := '-' + LowerCase(IntToHex(-Int64(V), 1))
  else Result := LowerCase(IntToHex(V, 1));
end;

function QtCompress(const Data: TBytes; Offset, Count: Integer): TBytes;
var Dest: TMemoryStream; Z: TCompressionStream;
begin
  Result := nil;
  Dest := TMemoryStream.Create;
  try
    Z := TCompressionStream.Create(cldefault, Dest);
    try
      if Count > 0 then Z.WriteBuffer(Data[Offset], Count);
    finally
      Z.Free;
    end;
    SetLength(Result, 4 + Dest.Size);
    Result[0] := (Count shr 24) and $FF; Result[1] := (Count shr 16) and $FF;
    Result[2] := (Count shr 8) and $FF; Result[3] := Count and $FF;
    if Dest.Size > 0 then Move(Dest.Memory^, Result[4], Dest.Size);
  finally
    Dest.Free;
  end;
end;

function QtUncompress(const Data: TBytes): TBytes;
var Src: TMemoryStream; Z: TDecompressionStream; N: Integer;
begin
  Result := nil;
  if Length(Data) < 4 then Exit;
  N := LongInt((LongWord(Data[0]) shl 24) or (LongWord(Data[1]) shl 16) or (LongWord(Data[2]) shl 8) or Data[3]);
  if (N < 0) or (N > 256 * 1024 * 1024) then raise EResinNet.Create('Bloco comprimido com tamanho invalido.');
  Src := TMemoryStream.Create;
  try
    if Length(Data) > 4 then Src.WriteBuffer(Data[4], Length(Data) - 4);
    Src.Position := 0;
    Z := TDecompressionStream.Create(Src);
    try
      SetLength(Result, N);
      if N > 0 then Z.ReadBuffer(Result[0], N);
    finally
      Z.Free;
    end;
  finally
    Src.Free;
  end;
end;

type
  THalot = class
  private
    FWs: TWsClient;
    FPassword: string;
    FLowerKey: Boolean;
    FTimeout: Integer;
  public
    constructor Create(const Host: string; Port: Word; const Password: string; TimeoutMs: Integer);
    destructor Destroy; override;
    procedure SendJson(O: TJSONObject);     { libera O }
    function WaitCmd(const Cmds: array of string; TimeoutMs: Integer): TJSONObject;
    function Request(O: TJSONObject; TimeoutMs: Integer = 0): TJSONObject;
    function Token: string;
    function Version: string;
    function Status: TJSONObject;           { confere a senha }
  end;

constructor THalot.Create(const Host: string; Port: Word; const Password: string; TimeoutMs: Integer);
begin
  inherited Create;
  FPassword := Password;
  FLowerKey := True;
  FTimeout := TimeoutMs;
  FWs := TWsClient.Connect(Host, Port, '/', TimeoutMs);
end;

destructor THalot.Destroy;
begin
  FWs.Free;
  inherited Destroy;
end;

procedure THalot.SendJson(O: TJSONObject);
begin
  try
    FWs.SendText(O.AsJSON);
  finally
    O.Free;
  end;
end;

function THalot.WaitCmd(const Cmds: array of string; TimeoutMs: Integer): TJSONObject;
var DL: QWord; O: TJSONObject; I: Integer; C: string;
begin
  DL := Deadline(TimeoutMs);
  repeat
    O := ParseJsonObject(FWs.ReceiveText(Remaining(DL)));
    if O = nil then Continue;
    C := JsonStr(O, 'cmd');
    for I := 0 to High(Cmds) do
      if (C = Cmds[I]) or ((Cmds[I] = 'VERSION_CHECK') and (O.Find('version') <> nil)) then Exit(O);
    O.Free;
  until Remaining(DL) = 0;
  raise EResinNet.Create('A impressora nao respondeu a tempo.');
end;

function THalot.Request(O: TJSONObject; TimeoutMs: Integer): TJSONObject;
var C: string;
begin
  if TimeoutMs <= 0 then TimeoutMs := FTimeout;
  C := JsonStr(O, 'cmd');
  SendJson(O);
  Result := WaitCmd([C], TimeoutMs);
end;

function THalot.Token: string;
begin
  if FPassword = '' then
    raise EResinNet.Create('Informe a senha de rede da HALOT (Configuracoes > Rede, na tela da impressora).');
  Result := HalotToken(FPassword, FLowerKey);
end;

function THalot.Version: string;
var R: TJSONObject;
begin
  R := Request(TJSONObject.Create(['cmd', 'VERSION_CHECK']));
  try
    Result := JsonStr(R, 'version');
  finally
    R.Free;
  end;
end;

function THalot.Status: TJSONObject;
begin
  Result := Request(TJSONObject.Create(['cmd', 'GET_PRINT_STATUS', 'token', Token]));
  if (JsonStr(Result, 'printStatus') = 'TOKEN_ERROR') and (Length(FPassword) > 4) then
  begin
    Result.Free;
    FLowerKey := not FLowerKey;
    Result := Request(TJSONObject.Create(['cmd', 'GET_PRINT_STATUS', 'token', Token]));
  end;
  if JsonStr(Result, 'printStatus') = 'TOKEN_ERROR' then
  begin
    FreeAndNil(Result);
    raise EResinNet.Create('Senha errada (TOKEN_ERROR). Confira a senha de rede mostrada na tela da HALOT.');
  end;
end;

function HalotSend(const S: TResinNetSettings; const AFileName: string; Progress: TResinNetProgress): string;
var
  Addr, Name, Key, St, Why: string; Port: Word; H: THalot; Data, Chunk: TBytes; R: TJSONObject;
  Size, Offset, Received, Prev: Int64; Compress: Boolean; Stalled, Check, Err: Integer;
begin
  SplitHostPort(S.Host, HALOT_PORT, Addr, Port);
  Data := LoadFileBytes(AFileName);
  Size := Length(Data);
  Name := ExtractFileName(AFileName);
  Key := HalotUploadKey(Data);
  H := THalot.Create(Addr, Port, S.Password, S.TimeoutMs);
  try
    H.Status.Free;          { confere a senha antes de mandar o arquivo }
    H.SendJson(TJSONObject.Create(['cmd', 'START_FILE', 'filename', Name, 'key', Key,
      'offset', '0', 'size', IntToStr(Size)]));
    R := H.WaitCmd(['START_FILE'], 30000);
    try
      case JsonInt(R, 'errorcode') of
        0: ;
        1: raise EResinNet.Create('A HALOT ainda esta recebendo outro arquivo. Cancele esse envio ' +
             '(ou reinicie a impressora) e tente de novo.');
      else
        raise EResinNet.Create('A HALOT recusou o arquivo: ' + R.AsJSON);
      end;
      St := LowerCase(JsonStr(R, 'compress'));
      Compress := (St = 'true') or (St = '1');
    finally
      R.Free;
    end;
    try
      Offset := 0; Prev := -1; Stalled := 0; R := nil;
      while Offset < Size do
      begin
        if Compress then Chunk := QtCompress(Data, Offset, Min(HALOT_CHUNK, Size - Offset))
        else Chunk := Copy(Data, Offset, Min(HALOT_CHUNK, Size - Offset));
        H.FWs.SendBinary(Chunk);
        Inc(Offset, HALOT_CHUNK);
        FreeAndNil(R);
        repeat
          FreeAndNil(R);
          R := H.WaitCmd(['START_DATA', 'CHECK_DATA'], Max(S.TimeoutMs, 60000));
        until (R.Find('key') = nil) or (JsonStr(R, 'key') = Key);
        if JsonStr(R, 'cmd') = 'CHECK_DATA' then Break;
        if JsonInt(R, 'errorcode') <> 0 then raise EResinNet.Create('Erro no envio: ' + R.AsJSON);
        Received := JsonInt(R, 'received');
        if Received <= Prev then Inc(Stalled) else Stalled := 0;
        Prev := Max(Prev, Received);
        if Stalled >= 3 then
          raise EResinNet.CreateFmt('A HALOT parou de aceitar dados (%d de %d bytes).', [Received, Size]);
        if Assigned(Progress) then Progress(Min(Received, Size), Size, 'Enviando para a HALOT');
      end;
      if (R = nil) or (JsonStr(R, 'cmd') <> 'CHECK_DATA') then
      begin
        FreeAndNil(R);
        R := H.WaitCmd(['CHECK_DATA'], Max(S.TimeoutMs, 60000));
      end;
      Check := JsonInt(R, 'checkstate', -1);
      FreeAndNil(R);
      { a HALOT-R6 responde 1 quando aceita; o HalotMageProSharp documenta 0 }
      if not (Check in [0, 1]) then
        raise EResinNet.CreateFmt('A HALOT recusou o arquivo recebido (checkstate=%d).', [Check]);
    except
      try
        H.SendJson(TJSONObject.Create(['cmd', 'CANCEL_FILE', 'key', Key, 'filename', Name]));
      except
      end;
      raise;
    end;
    if Assigned(Progress) then Progress(Size, Size, 'Arquivo recebido pela HALOT');
    Result := Format('Arquivo %s enviado para a HALOT em %s (%d bytes).', [Name, Addr, Size]);
    if S.StartPrint then
    begin
      R := H.Request(TJSONObject.Create(['cmd', 'START_PRINT', 'filename', Name, 'token', H.Token]));
      try
        Err := JsonInt(R, 'errorcode', 0);
        St := UpperCase(Trim(JsonStr(R, 'printStatus')));
        if (Err = 0) and ((St = 'PRINT_PROCESSING') or (St = 'PRINT_STARTED') or (St = 'PRINT_PRINTING')) then
          Result := Result + ' Impressao iniciada.'
        else if (Err = 0) and (St = '') then
          Result := Result + ' A impressora nao confirmou o inicio da impressao; confira na tela dela.'
        else
        begin
          Why := St;
          if Why = '' then Why := JsonStr(R, 'message');
          if Why = '' then Why := JsonStr(R, 'msg');
          if Why = '' then Why := Format('errorcode=%d', [Err]);
          raise EResinNet.CreateFmt('%s Mas a impressora recusou iniciar a impressao (%s).', [Result, Why]);
        end;
      finally
        R.Free;
      end;
    end;
  finally
    H.Free;
  end;
end;

function HalotTest(const S: TResinNetSettings): string;
var Addr: string; Port: Word; H: THalot; R: TJSONObject;
begin
  SplitHostPort(S.Host, HALOT_PORT, Addr, Port);
  H := THalot.Create(Addr, Port, S.Password, Min(S.TimeoutMs, 10000));
  try
    Result := 'HALOT em ' + Addr + ', firmware ' + H.Version;
    R := H.Status;
    try
      Result := Result + ', senha aceita, estado ' + IfThen(JsonStr(R, 'printStatus') = '', 'livre',
        JsonStr(R, 'printStatus')) + '.';
    finally
      R.Free;
    end;
  finally
    H.Free;
  end;
end;

{ ============================ Elegoo SDCP ============================ }

function UdpQuery(const Target: string; Port: Word; const Msg: string; TimeoutMs: Integer;
  Replies: TStrings; Hosts: TStrings; Broadcast: Boolean): Integer;
var
  Sock: LongInt; Addr, From: TInetSockAddr; FromLen: TSockLen; Buf: array[0..8191] of Char;
  N, One: LongInt; DL: QWord;
begin
  Result := 0;
  Sock := fpSocket(AF_INET, SOCK_DGRAM, 0);
  if Sock < 0 then raise EResinNet.Create('Nao foi possivel abrir o socket UDP.');
  try
    if Broadcast then
    begin
      One := 1;
      fpSetSockOpt(Sock, SOL_SOCKET, SO_BROADCAST, @One, SizeOf(One));
    end;
    FillChar(Addr, SizeOf(Addr), 0);
    Addr.sin_family := AF_INET;
    Addr.sin_port := htons(Port);
    Addr.sin_addr := StrToNetAddr(Target);
    if Addr.sin_addr.s_addr = 0 then raise EResinNet.Create('Endereco invalido: ' + Target);
    if fpSendTo(Sock, @Msg[1], Length(Msg), 0, @Addr, SizeOf(Addr)) < 0 then
      raise EResinNet.Create('Nao foi possivel enviar a pergunta UDP para ' + Target);
    DL := Deadline(TimeoutMs);
    while WaitReadable(Sock, Remaining(DL)) do
    begin
      FromLen := SizeOf(From);
      N := fpRecvFrom(Sock, @Buf[0], SizeOf(Buf), 0, @From, @FromLen);
      if N <= 0 then Break;
      Replies.Add(Copy(Buf, 0, N));
      if Hosts <> nil then Hosts.Add(NetAddrToStr(From.sin_addr));
      Inc(Result);
      if not Broadcast then Break;
    end;
  finally
    CloseSocket(Sock);
  end;
end;

{ resposta do "M99999": v3 traz os campos em Data; v1 em Data.Attributes }
function ParseSdcpDiscovery(const Reply, FromHost: string; out P: TResinFoundPrinter): Boolean;
var O, D, A: TJSONObject;
begin
  P := Default(TResinFoundPrinter);
  O := ParseJsonObject(Reply);
  Result := O <> nil;
  if not Result then Exit;
  try
    P.Id := JsonStr(O, 'Id');
    D := JsonObj(O, 'Data');
    A := JsonObj(D, 'Attributes');
    if A = nil then A := D;
    P.Name := JsonStr(A, 'Name');
    P.Machine := JsonStr(A, 'MachineName');
    P.Brand := JsonStr(A, 'BrandName');
    P.MainboardID := JsonStr(A, 'MainboardID');
    P.Firmware := JsonStr(A, 'FirmwareVersion');
    P.Protocol := JsonStr(A, 'ProtocolVersion');
    P.Host := JsonStr(A, 'MainboardIP', FromHost);
    if P.Host = '' then P.Host := FromHost;
  finally
    O.Free;
  end;
end;

function ResinDiscoverSDCP(TimeoutMs: Integer; const Target: string): TResinFoundPrinters;
var Replies, Hosts: TStringList; I, J: Integer; P: TResinFoundPrinter; Dup: Boolean;
begin
  Result := nil;
  Replies := TStringList.Create;
  Hosts := TStringList.Create;
  try
    UdpQuery(Target, SDCP_UDP_PORT, 'M99999', TimeoutMs, Replies, Hosts, True);
    for I := 0 to Replies.Count - 1 do
      if ParseSdcpDiscovery(Replies[I], Hosts[I], P) then
      begin
        Dup := False;
        for J := 0 to High(Result) do Dup := Dup or (Result[J].Host = P.Host);
        if Dup then Continue;
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := P;
      end;
  finally
    Replies.Free;
    Hosts.Free;
  end;
end;

function SdcpIdentify(const Addr: string; TimeoutMs: Integer; out P: TResinFoundPrinter): Boolean;
var Replies, Hosts: TStringList;
begin
  Result := False;
  P := Default(TResinFoundPrinter);
  Replies := TStringList.Create;
  Hosts := TStringList.Create;
  try
    try
      if UdpQuery(Addr, SDCP_UDP_PORT, 'M99999', TimeoutMs, Replies, Hosts, False) > 0 then
        Result := ParseSdcpDiscovery(Replies[0], Hosts[0], P);
    except
      Result := False;
    end;
  finally
    Replies.Free;
    Hosts.Free;
  end;
end;

function SdcpAckText(Ack: Integer): string;
begin
  case Ack of
    0: Result := 'ok';
    1: Result := 'impressora ocupada';
    2: Result := 'arquivo nao encontrado';
    3: Result := 'falha na conferencia MD5';
    4: Result := 'falha ao ler o arquivo';
    5: Result := 'resolucao diferente da tela da impressora';
    6: Result := 'formato de arquivo desconhecido';
    7: Result := 'arquivo fatiado para outro modelo de impressora';
  else
    Result := 'codigo ' + IntToStr(Ack);
  end;
end;

function SdcpStartPrint(const Addr: string; Port: Word; const Info: TResinFoundPrinter; const FileName: string;
  TimeoutMs: Integer): Integer;
var Ws: TWsClient; Env, Inner, Payload, R, D, DD: TJSONObject; ReqId: string; DL: QWord;
begin
  Result := -1;
  Ws := TWsClient.Connect(Addr, Port, '/websocket', TimeoutMs);
  try
    ReqId := RandomHex(16);
    Payload := TJSONObject.Create(['Filename', FileName, 'StartLayer', 0]);
    Inner := TJSONObject.Create(['Cmd', 128, 'Data', Payload, 'RequestID', ReqId,
      'MainboardID', Info.MainboardID, 'TimeStamp', DateTimeToUnix(Now, False), 'From', 0]);
    Env := TJSONObject.Create(['Id', Info.Id, 'Data', Inner, 'Topic', 'sdcp/request/' + Info.MainboardID]);
    try
      Ws.SendText(Env.AsJSON);
    finally
      Env.Free;
    end;
    DL := Deadline(TimeoutMs);
    while Remaining(DL) > 0 do
    begin
      R := ParseJsonObject(Ws.ReceiveText(Remaining(DL)));
      if R = nil then Continue;
      try
        D := JsonObj(R, 'Data');
        if (D <> nil) and (JsonInt(D, 'Cmd', -1) = 128) and
           ((JsonStr(D, 'RequestID') = ReqId) or (JsonStr(D, 'RequestID') = '')) then
        begin
          DD := JsonObj(D, 'Data');
          Exit(JsonInt(DD, 'Ack', 0));
        end;
      finally
        R.Free;
      end;
    end;
  finally
    Ws.Free;
  end;
end;

function SdcpWsSend(const S: TResinNetSettings; const AFileName: string; Progress: TResinNetProgress): string;
var
  Addr, Name, MD5Hex, Uuid, Boundary, Path, Code: string; Port: Word; Data: TBytes; Size, Offset: Int64;
  Body: THttpBody; Reply: THttpReply; R: TJSONObject; Info: TResinFoundPrinter; Ack: Integer;
begin
  SplitHostPort(S.Host, SDCP_PORT, Addr, Port);
  Data := LoadFileBytes(AFileName);
  Size := Length(Data);
  Name := ExtractFileName(AFileName);
  MD5Hex := BytesMD5Hex(Data);
  Uuid := NewUuid;
  Path := '/uploadFile/upload';
  Offset := 0;
  repeat
    Boundary := '----MultiCNC' + RandomHex(12);
    Body := EmptyBody;
    Body.Data := Data;
    Body.Offset := Offset;
    Body.Count := Min(SDCP_CHUNK, Size - Offset);
    Body.Prefix :=
      '--' + Boundary + CRLF + 'Content-Disposition: form-data; name="Check"' + CRLF + CRLF + '1' + CRLF +
      '--' + Boundary + CRLF + 'Content-Disposition: form-data; name="S-File-MD5"' + CRLF + CRLF + MD5Hex + CRLF +
      '--' + Boundary + CRLF + 'Content-Disposition: form-data; name="Offset"' + CRLF + CRLF + IntToStr(Offset) + CRLF +
      '--' + Boundary + CRLF + 'Content-Disposition: form-data; name="Uuid"' + CRLF + CRLF + Uuid + CRLF +
      '--' + Boundary + CRLF + 'Content-Disposition: form-data; name="TotalSize"' + CRLF + CRLF + IntToStr(Size) + CRLF +
      '--' + Boundary + CRLF + 'Content-Disposition: form-data; name="File"; filename="' + Name + '"' + CRLF +
      'Content-Type: application/octet-stream' + CRLF + CRLF;
    Body.Suffix := CRLF + '--' + Boundary + '--' + CRLF;
    Reply := HttpRequest(Addr, Port, 'POST', Path,
      'Content-Type: multipart/form-data; boundary=' + Boundary + CRLF, Body, Max(S.TimeoutMs, 30000),
      Progress, Offset, Size, 'Enviando para a Elegoo');
    try
      if Reply.Status <> 200 then
        raise EResinNet.CreateFmt('A impressora respondeu HTTP %d ao envio: %s', [Reply.Status, Copy(Reply.Body, 1, 200)]);
      R := ParseJsonObject(Reply.Body);
      try
        Code := JsonStr(R, 'code');
        if Code <> '000000' then
          raise EResinNet.Create('A impressora recusou o bloco do arquivo: ' + Copy(Reply.Body, 1, 300));
      finally
        R.Free;
      end;
    finally
      Reply.Headers.Free;
    end;
    Inc(Offset, Body.Count);
  until Offset >= Size;
  if Assigned(Progress) then Progress(Size, Size, 'Arquivo recebido pela Elegoo');
  Result := Format('Arquivo %s enviado para a Elegoo em %s (%d bytes).', [Name, Addr, Size]);
  if S.StartPrint then
  begin
    SdcpIdentify(Addr, 2000, Info);
    Ack := SdcpStartPrint(Addr, Port, Info, '/local/' + Name, Max(S.TimeoutMs, 10000));
    if Ack = 2 then Ack := SdcpStartPrint(Addr, Port, Info, Name, Max(S.TimeoutMs, 10000));
    if Ack = 0 then Result := Result + ' Impressao iniciada.'
    else if Ack < 0 then Result := Result + ' A impressora nao confirmou o inicio da impressao; confira na tela.'
    else raise EResinNet.Create(Result + ' Mas a impressao nao comecou: ' + SdcpAckText(Ack) + '.');
  end;
end;

function SdcpTest(const S: TResinNetSettings): string;
var Addr: string; Port: Word; P: TResinFoundPrinter; C: TTcpConn;
begin
  SplitHostPort(S.Host, SDCP_PORT, Addr, Port);
  if SdcpIdentify(Addr, 2500, P) then
    Result := Format('%s %s ("%s") em %s, firmware %s, protocolo %s.',
      [P.Brand, P.Machine, P.Name, P.Host, P.Firmware, P.Protocol])
  else
  begin
    C := TTcpConn.Connect(Addr, Port, 5000);
    C.Free;
    Result := Format('Impressora responde na porta %d de %s (nao respondeu a descoberta UDP).', [Port, Addr]);
  end;
end;

{ ============================ Prusa PrusaLink ============================ }

function PrusaAuthHeader(const S: TResinNetSettings; const Addr: string; Port: Word;
  const Method, Uri: string): string;
var Probe: THttpReply; Challenge: string;
begin
  if Trim(S.User) = '' then
  begin
    if S.Password = '' then raise EResinNet.Create('Informe a chave da API do PrusaLink (ou usuario e senha).');
    Exit('X-Api-Key: ' + S.Password + CRLF);
  end;
  Probe := HttpRequest(Addr, Port, 'GET', '/api/version', '', EmptyBody, 10000, nil, 0, 0, '');
  try
    Challenge := HeaderValue(Probe.Headers, 'WWW-Authenticate');
  finally
    Probe.Headers.Free;
  end;
  if Probe.Status <> 401 then Exit('');
  if not AnsiStartsText('Digest', Challenge) then
    raise EResinNet.Create('O PrusaLink pediu uma autenticacao que o MultiCNC nao conhece: ' + Challenge);
  Result := 'Authorization: ' + DigestAuthorization(Challenge, Trim(S.User), S.Password, Method, Uri,
    RandomHex(8)) + CRLF;
end;

function PrusaSend(const S: TResinNetSettings; const AFileName: string; Progress: TResinNetProgress): string;
var Addr, Name, Boundary, Uri: string; Port: Word; Body: THttpBody; Reply: THttpReply;
begin
  SplitHostPort(S.Host, 80, Addr, Port);
  Name := ExtractFileName(AFileName);
  Uri := '/api/files/local';
  Boundary := '----MultiCNC' + RandomHex(12);
  Body := EmptyBody;
  Body.Data := LoadFileBytes(AFileName);
  Body.Count := Length(Body.Data);
  Body.Prefix :=
    '--' + Boundary + CRLF + 'Content-Disposition: form-data; name="path"' + CRLF + CRLF + CRLF +
    '--' + Boundary + CRLF + 'Content-Disposition: form-data; name="print"' + CRLF + CRLF +
      IfThen(S.StartPrint, 'true', 'false') + CRLF +
    '--' + Boundary + CRLF + 'Content-Disposition: form-data; name="file"; filename="' + Name + '"' + CRLF +
    'Content-Type: application/octet-stream' + CRLF + CRLF;
  Body.Suffix := CRLF + '--' + Boundary + '--' + CRLF;
  Reply := HttpRequest(Addr, Port, 'POST', Uri,
    PrusaAuthHeader(S, Addr, Port, 'POST', Uri) +
    'Content-Type: multipart/form-data; boundary=' + Boundary + CRLF,
    Body, Max(S.TimeoutMs, 60000), Progress, 0, Body.Count, 'Enviando para o PrusaLink');
  try
    case Reply.Status of
      200..299: ;
      401, 403: raise EResinNet.Create('O PrusaLink recusou a autenticacao: confira a chave da API ou usuario e senha.');
      409: raise EResinNet.Create('O PrusaLink recusou o arquivo (HTTP 409): a impressora pode estar imprimindo ' +
             'ou o arquivo ja existe.');
      415: raise EResinNet.Create('O PrusaLink nao aceita este tipo de arquivo (HTTP 415): envie o .sl1s do PrusaSlicer.');
    else
      raise EResinNet.CreateFmt('O PrusaLink respondeu HTTP %d: %s', [Reply.Status, Copy(Reply.Body, 1, 200)]);
    end;
  finally
    Reply.Headers.Free;
  end;
  if Assigned(Progress) then Progress(Body.Count, Body.Count, 'Arquivo recebido pelo PrusaLink');
  Result := Format('Arquivo %s enviado para o PrusaLink em %s (%d bytes)%s.',
    [Name, Addr, Body.Count, IfThen(S.StartPrint, ', impressao pedida', '')]);
end;

function PrusaTest(const S: TResinNetSettings): string;
var Addr: string; Port: Word; Reply: THttpReply;
begin
  SplitHostPort(S.Host, 80, Addr, Port);
  Reply := HttpRequest(Addr, Port, 'GET', '/api/version', PrusaAuthHeader(S, Addr, Port, 'GET', '/api/version'),
    EmptyBody, 10000, nil, 0, 0, '');
  try
    if Reply.Status = 200 then Result := 'PrusaLink em ' + Addr + ' respondeu: ' + Copy(Reply.Body, 1, 200)
    else if (Reply.Status = 401) or (Reply.Status = 403) then
      raise EResinNet.Create('O PrusaLink respondeu, mas recusou a autenticacao.')
    else raise EResinNet.CreateFmt('O PrusaLink respondeu HTTP %d.', [Reply.Status]);
  finally
    Reply.Headers.Free;
  end;
end;

{ ============================ entrada ============================ }

function ResinSendFile(const S: TResinNetSettings; const AFileName: string; Progress: TResinNetProgress): string;
begin
  if not FileExists(AFileName) then raise EResinNet.Create('Arquivo nao encontrado: ' + AFileName);
  if not ResinLinkAcceptsFile(S.Link, AFileName, '') then
    raise EResinNet.CreateFmt('A impressora (%s) nao le arquivos %s pela rede. Converta o pacote no ' +
      'software do fabricante ou no UVtools para o formato nativo.',
      [RESIN_LINK_NAMES[S.Link], ExtractFileExt(AFileName)]);
  case S.Link of
    rlHalot: Result := HalotSend(S, AFileName, Progress);
    rlSdcpWS: Result := SdcpWsSend(S, AFileName, Progress);
    rlPrusaLink: Result := PrusaSend(S, AFileName, Progress);
  else
    raise EResinNet.Create('Esta impressora recebe o arquivo so pelo pendrive.');
  end;
end;

function ResinTestConnection(const S: TResinNetSettings): string;
begin
  case S.Link of
    rlHalot: Result := HalotTest(S);
    rlSdcpWS: Result := SdcpTest(S);
    rlPrusaLink: Result := PrusaTest(S);
  else
    raise EResinNet.Create('Esta impressora recebe o arquivo so pelo pendrive.');
  end;
end;

initialization
  Randomize;
end.
