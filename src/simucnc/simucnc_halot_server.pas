unit simucnc_halot_server;
{ Loopback WebSocket subset of HALOT-R6 for the MultiCNC sender. No discovery,
  no access to physical printers. Poll on the owning thread. }
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Math, sha1, base64, aitcpserver, simucnc_halot;
type
  THalotSimServer = class
  private
    FSocket: TAITCPServer;
    FSession: THalotSimSession;
    FBuffer,FDelayed: RawByteString;
    FLastError: string;
    FUpgrade,FRestart: Boolean;
    FPort: Integer;
    FReplyAt: QWord;
    procedure OnConnected(Sender:TObject);
    procedure OnDisconnected(Sender:TObject);
    procedure OnData(Sender:TObject; const Data:string);
    procedure ReplyFrame(Op:Byte; const Payload:RawByteString);
    procedure ProcessFrames;
    function Upgrade(const Header:RawByteString):Boolean;
    function GetActive:Boolean;
    function GetLastError:string;
  public
    constructor Create;
    destructor Destroy; override;
    function Start(Port:Integer=18188):Boolean;
    procedure Stop;
    procedure Poll;
    property Active:Boolean read GetActive;
    property LastError:string read GetLastError;
    property Session:THalotSimSession read FSession;
  end;
implementation
const MAX_FRAME=1100000;
function HeaderValue(const Header,Name:string):string;
var L:TStringList; I,P:Integer; S:string;
begin
  Result:=''; L:=TStringList.Create;
  try
    L.Text:=Header;
    for I:=1 to L.Count-1 do
    begin
      S:=L[I]; P:=Pos(':',S);
      if (P>0) and SameText(Trim(Copy(S,1,P-1)),Name) then
        Exit(Trim(Copy(S,P+1,MaxInt)));
    end;
  finally L.Free; end;
end;
function ConnectionHasUpgrade(const Value: string): Boolean;
var Parts: TStringArray; I: Integer;
begin
  Result := False;
  Parts := Value.Split([',']);
  for I := 0 to High(Parts) do
    if SameText(Trim(Parts[I]), 'upgrade') then Exit(True);
end;
constructor THalotSimServer.Create;
begin
  inherited Create;
  FSession:=THalotSimSession.Create;
  FSocket:=TAITCPServer.Create(nil);
  FSocket.OnConnect:=@OnConnected; FSocket.OnDisconnect:=@OnDisconnected; FSocket.OnData:=@OnData;
end;
destructor THalotSimServer.Destroy;
begin Stop; FSocket.Free; FSession.Free; inherited Destroy; end;
function THalotSimServer.Start(Port:Integer):Boolean;
begin Stop; FLastError:=''; FPort:=Port; Result:=FSocket.Start('127.0.0.1',FPort); end;
procedure THalotSimServer.Stop;
begin FRestart:=False; FUpgrade:=False; FSocket.Stop; FBuffer:=''; FDelayed:=''; end;
function THalotSimServer.GetActive:Boolean;
begin Result:=FSocket.Active; end;
function THalotSimServer.GetLastError:string;
begin if FLastError<>'' then Result:=FLastError else Result:=FSocket.LastError; end;
procedure THalotSimServer.OnConnected(Sender:TObject);
begin FBuffer:=''; FDelayed:=''; FUpgrade:=False; FSession.Connected; end;
procedure THalotSimServer.OnDisconnected(Sender:TObject);
begin FBuffer:=''; FDelayed:=''; FUpgrade:=False; FSession.Disconnected; end;
function THalotSimServer.Upgrade(const Header:RawByteString):Boolean;
var Key,Raw,Acc:RawByteString; D:TSHA1Digest;
begin
  Result:=False;
  { Reject browser cross-origin WebSocket upgrades (CSWSH protection). }
  if HeaderValue(Header,'Origin')<>'' then Exit;
  if (Pos('GET / HTTP/1.1',Header)<>1) or
     not SameText(HeaderValue(Header,'Upgrade'),'websocket') or
     not ConnectionHasUpgrade(HeaderValue(Header,'Connection')) or
     (HeaderValue(Header,'Sec-WebSocket-Version')<>'13') then Exit;
  Key:=HeaderValue(Header,'Sec-WebSocket-Key');
  if Length(Key)<>24 then Exit;
  D:=SHA1String(Key+'258EAFA5-E914-47DA-95CA-C5AB0DC85B11');
  SetLength(Raw,SizeOf(D)); Move(D,Raw[1],SizeOf(D));
  Acc:=EncodeStringBase64(Raw);
  Result:=FSocket.Send('HTTP/1.1 101 Switching Protocols'#13#10+
    'Upgrade: websocket'#13#10'Connection: Upgrade'#13#10+
    'Sec-WebSocket-Accept: '+Acc+#13#10#13#10);
end;
procedure THalotSimServer.ReplyFrame(Op:Byte; const Payload:RawByteString);
var Frame:RawByteString; N:Integer;
begin
  N:=Length(Payload);
  if N<126 then Frame:=Chr($80 or Op)+Chr(N)
  else if N<=65535 then Frame:=Chr($80 or Op)+Chr(126)+Chr(N shr 8)+Chr(N and $FF)
  else begin FRestart:=True; Exit; end;
  Frame:=Frame+Payload;
  if (FSession.Fault=hfSlow) and (Op=1) then
  begin
    if FDelayed<>'' then begin FRestart:=True; Exit; end;
    FDelayed:=Frame; FReplyAt:=GetTickCount64+400;
  end
  else if not FSocket.Send(Frame) then FRestart:=True;
end;
procedure THalotSimServer.ProcessFrames;
var N:QWord; H,I:Integer; Op,Flags:Byte; Payload,Response:RawByteString; B:TBytes;
begin
  while not FRestart and (Length(FBuffer)>=2) do
  begin
    Flags:=Ord(FBuffer[1]); Op:=Flags and $0F;
    if (Flags and $F0<>$80) or (Ord(FBuffer[2]) and $80=0) then
    begin FRestart:=True; Exit; end; { client frames must be masked; no fragmentation/extensions }
    N:=Ord(FBuffer[2]) and $7F; H:=2;
    if N=126 then
    begin
      if Length(FBuffer)<4 then Exit;
      N:=QWord(Ord(FBuffer[3]))*256+Ord(FBuffer[4]); H:=4;
    end
    else if N=127 then
    begin
      if Length(FBuffer)<10 then Exit;
      N:=0;
      for I:=3 to 10 do
      begin
        if N>MAX_FRAME then begin FRestart:=True; Exit; end;
        N:=N*256+Ord(FBuffer[I]);
      end;
      H:=10;
    end;
    if (N>MAX_FRAME) or ((Op>=8) and (N>125)) or ((Op=1) and (N>8192)) then
    begin FRestart:=True; Exit; end;
    if QWord(Length(FBuffer))<QWord(H+4)+N then Exit;
    SetLength(Payload,Integer(N));
    for I:=1 to Integer(N) do
      Payload[I]:=Chr(Ord(FBuffer[H+4+I]) xor Ord(FBuffer[H+1+((I-1) mod 4)]));
    Delete(FBuffer,1,H+4+Integer(N));
    case Op of
      1: Response:=FSession.Command(Payload);
      2: begin
           SetLength(B,N); if N>0 then Move(Payload[1],B[0],N);
           Response:=FSession.Binary(B);
         end;
      8: begin FRestart:=True; Exit; end;
      9: begin ReplyFrame(10,Payload); Continue; end;
      10: Continue;
    else FRestart:=True; Exit;
    end;
    if FSession.DropRequested then begin FRestart:=True; Exit; end;
    if Response<>'' then ReplyFrame(1,Response);
  end;
end;
procedure THalotSimServer.OnData(Sender:TObject; const Data:string);
var P:Integer; Head:RawByteString;
begin
  if FRestart then Exit;
  FBuffer:=FBuffer+Data;
  if Length(FBuffer)>MAX_FRAME+16384 then begin FRestart:=True; Exit; end;
  try
    if not FUpgrade then
    begin
      P:=Pos(#13#10#13#10,FBuffer);
      if P=0 then begin if Length(FBuffer)>8192 then FRestart:=True; Exit; end;
      if P>8192 then begin FRestart:=True; Exit; end;
      Head:=Copy(FBuffer,1,P-1); Delete(FBuffer,1,P+3);
      FUpgrade:=Upgrade(Head);
      if not FUpgrade then begin FRestart:=True; Exit; end;
    end;
    ProcessFrames;
  except
    on E:Exception do FRestart:=True;
  end;
end;
procedure THalotSimServer.Poll;
begin
  FSocket.Poll;
  if FRestart then
  begin
    { TAITCPServer exposes Stop/Start without a public per-client disconnect;
      restart the loopback listener and surface any rebind failure. }
    Stop;
    if not FSocket.Start('127.0.0.1',FPort) then
      FLastError:='Falha ao reiniciar servidor HALOT: '+FSocket.LastError;
  end;
  if (FDelayed<>'') and (GetTickCount64>=FReplyAt) then
  begin
    if not FSocket.Send(FDelayed) then FRestart:=True;
    FDelayed:='';
  end;
end;
end.
