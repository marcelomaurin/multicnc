unit multiproject_reach;

{ O endereco da IA atende?

  No Windows o Connect do Free Pascal 3.2.2 com tempo limite nao percebe a recusa:
  o Winsock avisa pelo conjunto de erros do select, e ele so olha o de escrita.
  Com a IA desligada ou a rede fora, o pedido esperava o tempo limite inteiro
  (minutos), e duas vezes. Aqui a conexao e testada antes, olhando os dois
  conjuntos e com limite proprio, que nao depende do tempo dado a resposta. }

{$mode objfpc}{$H+}

interface

const
  PJ_REACH_MS = 10000;

{ False so quando a conexao foi recusada ou nao saiu em AMs, com o motivo.
  Endereco vazio, estranho ou que o DNS nao acha: True, quem pergunta diz o erro. }
function PJCanReach(const AURL: string; AMs: Integer; out AReason: string): Boolean;

implementation

uses
  {$IFDEF WINDOWS}WinSock2,{$ELSE}BaseUnix,{$ENDIF}
  SysUtils, Sockets, resolve, URIParser;

function FindAddress(const AHost: string; out A: in_addr): Boolean;
var R: THostResolver; H: THostAddr;
begin
  H := StrToHostAddr(AHost);
  Result := H.s_bytes[1] <> 0;
  if not Result then
  begin
    R := THostResolver.Create(nil);
    try
      Result := R.NameLookup(AHost);
      if Result then H := R.HostAddress;
    finally
      R.Free;
    end;
  end;
  A.s_addr := htonl(H.s_addr);
end;

function PJCanReach(const AURL: string; AMs: Integer; out AReason: string): Boolean;
var
  U: TURI; Port: Word; Addr: TInetSockAddr; A: in_addr; S: TSocket; Err, Len, N: LongInt; W, E: TFDSet; T: TTimeVal;
  {$IFDEF WINDOWS}Mode: u_long;{$ENDIF}
begin
  Result := True; AReason := '';
  U := ParseURI(AURL);
  if (U.Host = '') or not (SameText(U.Protocol, 'http') or SameText(U.Protocol, 'https')) then Exit;
  Port := U.Port;
  if Port = 0 then if SameText(U.Protocol, 'https') then Port := 443 else Port := 80;
  if not FindAddress(U.Host, A) then Exit;
  S := fpSocket(AF_INET, SOCK_STREAM, 0);
  if S = TSocket(-1) then Exit;
  try
    {$IFDEF WINDOWS}
    Mode := 1; if ioctlsocket(S, LongInt(FIONBIO), @Mode) <> 0 then Exit;
    {$ELSE}
    if (S >= 1024) or (FpFcntl(S, F_SETFL, FpFcntl(S, F_GETFL) or O_NONBLOCK) < 0) then Exit;
    {$ENDIF}
    FillChar(Addr, SizeOf(Addr), 0);
    Addr.sin_family := AF_INET; Addr.sin_port := htons(Port); Addr.sin_addr := Sockets.in_addr(A);
    Err := 0;
    if fpConnect(S, @Addr, SizeOf(Addr)) <> 0 then
    begin
      Err := SocketError;
      if Err = {$IFDEF WINDOWS}WSAEWOULDBLOCK{$ELSE}ESysEINPROGRESS{$ENDIF} then
      begin
        T.tv_sec := AMs div 1000; T.tv_usec := (AMs mod 1000) * 1000;
        {$IFDEF WINDOWS}
        FD_ZERO(W); FD_ZERO(E); FD_SET(S, W); FD_SET(S, E);
        N := select(0, nil, @W, @E, @T);
        {$ELSE}
        fpFD_ZERO(W); fpFD_ZERO(E); fpFD_SET(S, W); fpFD_SET(S, E);
        N := fpSelect(S + 1, nil, @W, @E, @T);
        {$ENDIF}
        if N < 0 then Exit;      { nao deu para saber: o pedido decide }
        if N = 0 then
        begin
          AReason := Format('Connect to %s:%d failed: no answer in %d s.', [U.Host, Port, AMs div 1000]);
          Exit(False);
        end;
        Err := 0; Len := SizeOf(Err);
        fpGetSockOpt(S, SOL_SOCKET, SO_ERROR, @Err, @Len);
      end;
    end;
    Result := Err = 0;
    if not Result then AReason := Format('Connect to %s:%d failed (%d).', [U.Host, Port, Err]);
  finally
    CloseSocket(S);
  end;
end;

end.
