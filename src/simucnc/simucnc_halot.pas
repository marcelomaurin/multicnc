unit simucnc_halot;
{ HALOT-R6 simulator, subset used by multicnc_resin_net. Local state and
  transfer validation only; no real printer or automatic network discovery. }
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Math, fpjson, jsonparser, multisuite_cxdlp, multicnc_resin_net;

const HALOT_SIM_PASSWORD = 'abcdef';
      HALOT_SIM_MAX_FILE = 128*1024*1024;
type
  THalotSimState = (hsWaiting, hsReceiving, hsReady, hsPrinting, hsPaused,
    hsDropped, hsRejected, hsFinished);
  THalotSimFault = (hfNone, hfSlow, hfDropHalf, hfNoSpace, hfBusy, hfWrongModel);
  THalotSimLayer = record
    Z, Exposure, LightOff, Lift, LiftSpeed, RetractSpeed, Duration: Double;
    RleAt, RleSize: Integer;
    LitPixels: Int64;
  end;
  THalotSimJob = class
  private
    FId: QWord;
    FData: TBytes;
    FLayers: array of THalotSimLayer;
    FResX, FResY, FSecondsHeader: Integer;
    FSeconds: Double;
    function GetCount: Integer;
  public
    procedure Load(const Bytes: TBytes);
    function Layer(I: Integer): THalotSimLayer;
    function Pixels(I: Integer): TBytes;
    property JobId: QWord read FId;
    property Count: Integer read GetCount;
    property ResX: Integer read FResX;
    property ResY: Integer read FResY;
    property SecondsHeader: Integer read FSecondsHeader;
    property Seconds: Double read FSeconds;
  end;
  THalotSimSession = class
  private
    FState: THalotSimState;
    FFault: THalotSimFault;
    FJob: THalotSimJob;
    FJobId: QWord;
    FUpload: TBytes;
    FReceived, FExpected, FLayer: Integer;
    FName,FKey,FReason: string;
    FAuthed, FDropRequested: Boolean;
    FElapsed, FLayerElapsed, FSpeed: Double;
    procedure Reject(const Why: string);
    procedure SetSpeed(Value: Double);
    procedure EnsureUploadCapacity(MinSize: Int64);
  public
    constructor Create;
    destructor Destroy; override;
    procedure Connected;
    procedure Disconnected;
    function Command(const Text: string): string;
    function Binary(const Chunk: TBytes): string;
    procedure Advance(Seconds: Double);
    procedure TogglePause;
    property State: THalotSimState read FState;
    property Fault: THalotSimFault read FFault write FFault;
    property Job: THalotSimJob read FJob;
    property JobId: QWord read FJobId;
    property Received: Integer read FReceived;
    property Expected: Integer read FExpected;
    property FileName: string read FName;
    property Reason: string read FReason;
    property DropRequested: Boolean read FDropRequested;
    property CurrentLayer: Integer read FLayer;
    property LayerElapsed: Double read FLayerElapsed;
    property Elapsed: Double read FElapsed;
    property Speed: Double read FSpeed write SetSpeed;
  end;
implementation
type EHalotSim = class(Exception);
procedure Need(Condition: Boolean; const Msg: string);
begin if not Condition then raise EHalotSim.Create(Msg); end;
function U32(const D:TBytes; P:Int64):LongWord;
begin
  Need((P>=0) and (P+4<=Length(D)),'Campo fora do arquivo');
  Result:=LongWord(D[P]) or (LongWord(D[P+1]) shl 8) or
    (LongWord(D[P+2]) shl 16) or (LongWord(D[P+3]) shl 24);
end;
function BE32(const D:TBytes; P:Int64):LongWord;
begin
  Need((P>=0) and (P+4<=Length(D)),'Campo fora do arquivo');
  Result:=(LongWord(D[P]) shl 24) or (LongWord(D[P+1]) shl 16) or
    (LongWord(D[P+2]) shl 8) or LongWord(D[P+3]);
end;
function F32(const D:TBytes; P:Int64):Double;
var W:LongWord; S:Single;
begin W:=U32(D,P); Move(W,S,4); Result:=S;
  Need(not IsNan(Result) and not IsInfinite(Result),'Parametro nao finito');
end;
function RleLit(const D:TBytes; P,N,Expected:Int64):Int64;
var Limit,Total,Run:Int64; Code,S:Byte; J,K:Integer;
begin
  Limit:=P+N; Total:=0; Result:=0;
  Need((P>=0) and (N>0) and (Limit<=Length(D)-4),'Camada fora do arquivo');
  while P<Limit do
  begin
    Code:=D[P]; Inc(P); Run:=1;
    if Code and $80<>0 then
    begin
      Code:=Code and $7F; Need(P<Limit,'RLE truncado');
      S:=D[P]; Inc(P);
      if S and $80=0 then begin K:=0; Run:=S; end
      else if S and $C0=$80 then begin K:=1; Run:=S and $3F; end
      else if S and $E0=$C0 then begin K:=2; Run:=S and $1F; end
      else begin Need(S and $F0=$E0,'RLE invalido'); K:=3; Run:=S and $0F; end;
      Need(P+K<=Limit,'RLE truncado');
      for J:=1 to K do begin Run:=Run*256+D[P]; Inc(P); end;
    end;
    Need((Run>0) and (Total+Run<=Expected),'Total RLE invalido');
    Inc(Total,Run);
    if Code<>0 then Inc(Result,Run);
  end;
  Need(Total=Expected,'Total RLE diferente da resolucao');
end;
var GNextHalotJobId: QWord = 0;
function NextHalotJobId: QWord;
begin Inc(GNextHalotJobId); Result := GNextHalotJobId; end;
procedure THalotSimJob.Load(const Bytes:TBytes);
var T,N,TableAt,EndAt,Addr,Size,P:Int64; I:Integer;
    D:THalotSimLayer; Model,Magic:RawByteString; ZMax,LayerH,LastZ:Double;
begin
  FData:=nil; SetLength(FLayers,0); FSeconds:=0; FSecondsHeader:=0;
  Need((Length(Bytes)>=100) and (Length(Bytes)<=HALOT_SIM_MAX_FILE),'Tamanho de arquivo invalido');
  Need(CxdlpVerifyChecksum(Bytes),'CRC invalido');
  Need(BE32(Bytes,0)=9,'Marca CXDLP invalida');
  SetLength(Magic,9); Move(Bytes[4],Magic[1],9);
  Need((Magic='CXSW3DV2'+#0) and (Bytes[13]=0) and (Bytes[14]=4),'So CXDLP v4 e imitado');
  N:=BE32(Bytes,15);
  Need((N=9) and (19+N+80<=Length(Bytes)-4),'Modelo invalido');
  SetLength(Model,N); Move(Bytes[19],Model[1],N);
  Need(Model='HALOT-R6'+#0,'Arquivo de outro modelo (esperado HALOT-R6)');
  T:=19+N; FResX:=U32(Bytes,T) and $FFFF; FResY:=U32(Bytes,T) shr 16;
  Need((FResX>0) and (FResY>0) and (Int64(FResX)*FResY<=64000000),'Resolucao invalida');
  ZMax:=F32(Bytes,T+12); LayerH:=F32(Bytes,T+20);
  Need((F32(Bytes,T+4)>0) and (F32(Bytes,T+8)>0) and (ZMax>0) and (LayerH>0),'Mesa/camada invalida');
  TableAt:=U32(Bytes,T+32); N:=U32(Bytes,T+36);
  Need((N>0) and (N<=1000000) and (U32(Bytes,T+24)<=N) and
    (TableAt>=T+80) and (TableAt+40*N<=Length(Bytes)-4),'Tabela de camadas invalida');
  Need((U32(Bytes,T+68)=0) and (U32(Bytes,T+56)=68) and
    (U32(Bytes,T+76)=76),'Cifra ou parametros nao suportados');
  Need(Abs(F32(Bytes,T+16)-N*LayerH)<0.01,'Altura total invalida');
  FSecondsHeader:=U32(Bytes,T+44); Need(FSecondsHeader>=0,'Tempo de cabecalho invalido');
  EndAt:=TableAt+40*N; LastZ:=0;
  SetLength(FLayers,N);
  for I:=0 to N-1 do
  begin
    P:=TableAt+40*I; D:=Default(THalotSimLayer);
    D.Z:=F32(Bytes,P); D.Exposure:=F32(Bytes,P+4); D.LightOff:=F32(Bytes,P+8);
    Addr:=U32(Bytes,P+12); Size:=U32(Bytes,P+16);
    Need((Addr=EndAt) and (Size>44) and (Addr+Size<=Length(Bytes)-4),'Camada fora de ordem');
    Need((D.Z>LastZ) and (D.Z<=ZMax+0.01) and (D.Exposure>=0) and (D.LightOff>=0),'Parametros de camada invalidos');
    D.Lift:=F32(Bytes,Addr); D.LiftSpeed:=F32(Bytes,Addr+4); D.RetractSpeed:=F32(Bytes,Addr+16);
    Need((D.Lift>=0) and (D.LiftSpeed>0) and (D.RetractSpeed>0),'Velocidades de camada invalidas');
    D.RleAt:=Addr+44; D.RleSize:=Size-44;
    D.LitPixels:=RleLit(Bytes,D.RleAt,D.RleSize,Int64(FResX)*FResY);
    D.Duration:=D.Exposure+D.LightOff+60*D.Lift/D.LiftSpeed+60*D.Lift/D.RetractSpeed;
    Need(D.Duration>0,'Camada sem duracao');
    FLayers[I]:=D; FSeconds:=FSeconds+D.Duration; LastZ:=D.Z;
    EndAt:=Addr+Size;
  end;
  Need(EndAt=Length(Bytes)-4,'Dados residuais antes do CRC');
  FData:=Bytes;
  FId:=NextHalotJobId;
end;
function THalotSimJob.GetCount:Integer;
begin if Length(FData)=0 then Result:=0 else Result:=Length(FLayers); end;
function THalotSimJob.Layer(I:Integer):THalotSimLayer;
begin Need((I>=0) and (I<Count),'Camada inexistente'); Result:=FLayers[I]; end;
function THalotSimJob.Pixels(I:Integer):TBytes;
var L:THalotSimLayer;
begin L:=Layer(I); Result:=CxdlpDecodeRle7(Copy(FData,L.RleAt,L.RleSize),FResX*FResY); end;
function Reply(const Values:array of const):string;
var O:TJSONObject;
begin O:=TJSONObject.Create(Values); try Result:=O.AsJSON; finally O.Free; end; end;
constructor THalotSimSession.Create;
begin inherited Create; FJob:=THalotSimJob.Create; FState:=hsWaiting; FSpeed:=1; end;
destructor THalotSimSession.Destroy;
begin FJob.Free; inherited Destroy; end;
procedure THalotSimSession.Connected;
begin FAuthed:=False; FDropRequested:=False; end;
procedure THalotSimSession.Disconnected;
begin
  FAuthed:=False;
  if FState=hsReceiving then
  begin FUpload:=nil; FState:=hsDropped; FReason:='Conexao perdida antes da verificacao'; end;
end;
procedure THalotSimSession.Reject(const Why:string);
begin FUpload:=nil; FState:=hsRejected; FReason:=Why; end;
procedure THalotSimSession.SetSpeed(Value:Double);
begin if not IsNan(Value) and not IsInfinite(Value) then FSpeed:=EnsureRange(Value,1,100); end;
procedure THalotSimSession.EnsureUploadCapacity(MinSize:Int64);
var Cap:Int64;
begin
  Need((MinSize>=0) and (MinSize<=FExpected) and (MinSize<=HALOT_SIM_MAX_FILE),'Tamanho de upload excede o limite');
  if Int64(Length(FUpload))>=MinSize then Exit;
  Cap:=Int64(Length(FUpload));
  if Cap<65536 then Cap:=65536;
  while Cap<MinSize do
  begin
    if Cap>=HALOT_SIM_MAX_FILE div 2 then begin Cap:=MinSize; Break; end;
    Cap:=Cap*2;
  end;
  if Cap>FExpected then Cap:=FExpected;
  if Cap>HALOT_SIM_MAX_FILE then Cap:=HALOT_SIM_MAX_FILE;
  SetLength(FUpload,SizeInt(Cap));
end;
function THalotSimSession.Command(const Text:string):string;
var Data:TJSONData; O:TJSONObject; Cmd,Token,Status,Name:string; Size:Int64; Err:Integer;
begin
  Data:=GetJSON(Text);
  try
    Need(Data is TJSONObject,'JSON invalido'); O:=TJSONObject(Data); Cmd:=O.Get('cmd','');
    Token:=O.Get('token',''); Err:=0;
    if Cmd='VERSION_CHECK' then Exit(Reply(['cmd',Cmd,'version','Simulador HALOT-R6 / subset MultiCNC']));
    if Cmd='GET_PRINT_STATUS' then
    begin
      FAuthed:=(Token=HalotToken(HALOT_SIM_PASSWORD,True)) or (Token=HalotToken(HALOT_SIM_PASSWORD,False));
      if not FAuthed then Status:='TOKEN_ERROR'
      else if (FFault=hfBusy) or (FState in [hsPrinting,hsPaused]) then Status:='PRINT_PROCESSING'
      else Status:='PRINT_GENERAL';
      Exit(Reply(['cmd',Cmd,'printStatus',Status]));
    end;
    if Cmd='START_FILE' then
    begin
      Name:=O.Get('filename',''); Size:=StrToInt64Def(O.Get('size',''),-1);
      if not FAuthed then Err:=2
      else if (FFault=hfBusy) or (FState in [hsReceiving,hsPrinting,hsPaused]) then Err:=1
      else if (FFault=hfNoSpace) or (Size>HALOT_SIM_MAX_FILE) then begin Reject('Sem espaco simulado'); Err:=2; end
      else if (Size<100) or (ExtractFileName(Name)<>Name) or (Pos('/',Name)>0) or (Pos('\',Name)>0) or
        (LowerCase(ExtractFileExt(Name))<>'.cxdlpv4') or (O.Get('offset','')<>'0') then
      begin Reject('Arquivo ou offset nao suportado (CXDLPv4)'); Err:=2; end
      else begin
        FJob.Free; FJob:=THalotSimJob.Create; FJobId:=NextHalotJobId;
        FName:=Name; FKey:=O.Get('key',''); FExpected:=Size; FReceived:=0;
        FUpload:=nil; FReason:=''; FState:=hsReceiving;
        FElapsed:=0; FLayerElapsed:=0; FLayer:=0;
      end;
      Exit(Reply(['cmd',Cmd,'errorcode',Err,'compress','true']));
    end;
    if Cmd='CANCEL_FILE' then
    begin
      if FAuthed and (FState=hsReceiving) and (O.Get('key','')=FKey) then
      begin FUpload:=nil; FState:=hsDropped; FReason:='Envio cancelado'; end;
      Exit(Reply(['cmd',Cmd,'errorcode',0]));
    end;
    if Cmd='START_PRINT' then
    begin
      if (FState=hsReady) and FAuthed and (O.Get('filename','')=FName) and
         (FFault<>hfBusy) and ((Token=HalotToken(HALOT_SIM_PASSWORD,True)) or (Token=HalotToken(HALOT_SIM_PASSWORD,False))) then
      begin FState:=hsPrinting; Status:='PRINT_PROCESSING'; end
      else Status:='PRINT_ERROR';
      Exit(Reply(['cmd',Cmd,'printStatus',Status]));
    end;
    Result:=Reply(['cmd',Cmd,'errorcode',2,'message','Comando nao imitado']);
  finally Data.Free; end;
end;
function THalotSimSession.Binary(const Chunk:TBytes):string;
var Raw:TBytes; N:LongWord; Keep:Integer; NewLen:Int64;
begin
  Result:='';
  if FState<>hsReceiving then Exit(Reply(['cmd','CHECK_DATA','checkstate',3]));
  try
    Need(Length(Chunk)>=5,'Bloco qCompress truncado'); N:=BE32(Chunk,0);
    NewLen:=Int64(FReceived)+Int64(N);
    Need((N>0) and (N<=1048576) and (NewLen<=Int64(FExpected)) and (NewLen<=HALOT_SIM_MAX_FILE),'Bloco excede o esperado');
    Raw:=QtUncompress(Chunk); Need(Length(Raw)=N,'Tamanho de bloco invalido');
    if (FFault=hfDropHalf) and (NewLen>=(Int64(FExpected)+1) div 2) then
    begin
      Keep:=Integer((Int64(FExpected)+1) div 2)-FReceived;
      if Keep>0 then begin EnsureUploadCapacity(Int64(FReceived)+Keep); Move(Raw[0],FUpload[FReceived],Keep); Inc(FReceived,Keep); end;
      FDropRequested:=True; Disconnected; Exit;
    end;
    EnsureUploadCapacity(NewLen);
    Move(Raw[0],FUpload[FReceived],N); Inc(FReceived,N);
    if FReceived=FExpected then
    begin
      SetLength(FUpload,FReceived);
      Need(HalotUploadKey(FUpload)=FKey,'Chave de upload incorreta');
      Need(FFault<>hfWrongModel,'Arquivo de outro modelo');
      FJob.Load(FUpload); FJobId:=FJob.JobId; FUpload:=nil; FState:=hsReady;
      Result:=Reply(['cmd','CHECK_DATA','checkstate',1,'key',FKey]);
    end
    else Result:=Reply(['cmd','START_DATA','received',IntToStr(FReceived),'errorcode',0,'key',FKey]);
  except on E:Exception do
    begin Reject(E.Message); Result:=Reply(['cmd','CHECK_DATA','checkstate',3,'key',FKey]); end;
  end;
end;
procedure THalotSimSession.Advance(Seconds:Double);
var Dt,LeftS:Double; L:THalotSimLayer;
begin
  if (FState<>hsPrinting) or IsNan(Seconds) or IsInfinite(Seconds) or (Seconds<=0) then Exit;
  Dt:=Seconds*FSpeed;
  while (Dt>0) and (FLayer<FJob.Count) do
  begin
    L:=FJob.Layer(FLayer); LeftS:=Min(Dt,L.Duration-FLayerElapsed);
    FElapsed:=FElapsed+LeftS; FLayerElapsed:=FLayerElapsed+LeftS; Dt:=Dt-LeftS;
    if FLayerElapsed>=L.Duration-1e-8 then begin Inc(FLayer); FLayerElapsed:=0; end;
  end;
  if FLayer>=FJob.Count then begin FLayer:=FJob.Count-1; FState:=hsFinished; end;
end;
procedure THalotSimSession.TogglePause;
begin
  if FState=hsPrinting then FState:=hsPaused else if FState=hsPaused then FState:=hsPrinting;
end;
end.
