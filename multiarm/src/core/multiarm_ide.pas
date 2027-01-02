unit multiarm_ide;

{ MultiArm - canal local para a IDE MNote2 (tarefa M3).
  Especificacao: multiarm/docs/INTEGRACAO_IDE.md.
  Escuta estritamente em 127.0.0.1, desligado por padrao, uma IDE por vez. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpjson, jsonparser,
  {$IFDEF WINDOWS}WinSock2,{$ELSE}BaseUnix,{$ENDIF}
  sockets, airobot_model, airobot_driver, multiarm_pascal;

const
  MA_IDE_FILENAME = 'multiarm_ide.json';
  MA_IDE_AUTH_MAX_BYTES = 4 * 1024;
  MA_IDE_MAX_BYTES = 4 * 1024 * 1024;
  MA_IDE_MAX_SEND_BYTES = 8 * 1024 * 1024;
  MA_IDE_MAX_JSON_DEPTH = 32;
  MA_IDE_AUTH_TIMEOUT_MS = 2000;
  MA_IDE_ROBOT_MIN_INTERVAL_MS = 100;
  MA_IDE_VERSION = 1;
  MA_INVALID_SOCKET = TSocket(-1);

type
  TMAIdeApprovalEvent = function(const AProgramName, ASource: string): Boolean of object;
  TMAIdeNamesEvent = procedure(ACameras, AAreas, AObjects: TStrings) of object;
  TMAIdeBusyEvent = function: Boolean of object;

  TMAIdeMayResume = function(out AReason: string): Boolean of object;

  TMAIdeServer = class
  private
    FDriver: TAIRobotDriver;
    FPendingDriver: TAIRobotDriver;
    FPas: TMAPascal;
    FRobotName: string;
    FPendingRobotName: string;
    FListenSock: TSocket;
    FClientSock: TSocket;
    FActive: Boolean;
    FPort: Word;
    FPassword: string;
    FConfigFile: string;
    FClientAuthed: Boolean;
    FClientConnectTick: QWord;
    FRecvBuf: RawByteString;
    FSendBuf: RawByteString;
    FProgramName: string;
    FProgramText: string;
    FApprovedText: string;
    FOperatorApproved: Boolean;
    FPendingApproval: Boolean;
    FApprovalCancelled: Boolean;   // PARAR ou queda da ligacao durante o aceite
    FInPoll: Boolean;
    FInRun: Boolean;
    FStopServerAfterRun: Boolean;
    FDeferredRun: Boolean;
    FDeferredStep: Boolean;
    FLastState: TMAPasState;
    FLastLine: Integer;
    FLastRobotTick: QWord;
    FLastRobotKey: string;
    FOnRequestApproval: TMAIdeApprovalEvent;
    FOnGetNames: TMAIdeNamesEvent;
    FOnCheckBusy: TMAIdeBusyEvent;
    FOnStopRequested: TNotifyEvent;
    FOnMayResume: TMAIdeMayResume;
    FOnIdeIdle: TNotifyEvent;
    FOnLog: TGetStrProc;
    procedure LogMsg(const S: string);
    function ConfigDir: string;
    function GeneratePassword: string;
    procedure WriteConfigFile;
    procedure RemoveConfigFile;
    procedure CloseClient(AStopRunning: Boolean);
    procedure FlushSend;
    procedure QueueSend(const APayload: RawByteString);
    procedure SendJSON(AObj: TJSONObject);
    procedure SendJSONTo(ASock: TSocket; AObj: TJSONObject);
    procedure SendError(const AMsg: string; ALine: Integer = 0; ACol: Integer = 0;
      const AFile: string = '');
    procedure SendStateEvent;
    procedure SendRobotEvent(AForce: Boolean);
    function BuildRobotKey(out AJoints: TAIRobotJointValues; out AGrip: Double): string;
    procedure PasLog(const S: string);
    procedure PasChange(Sender: TObject);
    procedure PasIdle(Sender: TObject);
    procedure HandleLine(const ALine: string);
    procedure HandleHello(ARoot: TJSONObject);
    procedure HandleNames;
    procedure HandleCheck(ARoot: TJSONObject);
    procedure HandleLoad(ARoot: TJSONObject);
    procedure HandleBreakpoints(ARoot: TJSONObject);
    procedure ExecuteRunOrStep(AStep: Boolean);
    procedure HandleVariables;
    procedure ApplyDriverChange(ADriver: TAIRobotDriver; const ARobotName: string);
  public
    constructor Create(ADriver: TAIRobotDriver; const ARobotName: string = 'Doctor');
    destructor Destroy; override;
    function Start(out AError: string): Boolean;
    procedure StopServer;
    procedure Poll;
    procedure UpdateDriver(ADriver: TAIRobotDriver; const ARobotName: string);
    procedure ResetApproval;
    function MayResume: Boolean;
    function Busy: Boolean;

    property Active: Boolean read FActive;
    property Port: Word read FPort;
    property Password: string read FPassword;
    property ConfigFile: string read FConfigFile;
    property ClientConnected: Boolean read FClientAuthed;
    property OperatorApproved: Boolean read FOperatorApproved;
    property PendingApproval: Boolean read FPendingApproval;
    property PascalRunner: TMAPascal read FPas;

    property OnRequestApproval: TMAIdeApprovalEvent read FOnRequestApproval write FOnRequestApproval;
    property OnGetNames: TMAIdeNamesEvent read FOnGetNames write FOnGetNames;
    property OnCheckBusy: TMAIdeBusyEvent read FOnCheckBusy write FOnCheckBusy;
    property OnStopRequested: TNotifyEvent read FOnStopRequested write FOnStopRequested;
    { a vigia da area decide se o programa pausado pode voltar a andar }
    property OnMayResume: TMAIdeMayResume read FOnMayResume write FOnMayResume;
    property OnIdeIdle: TNotifyEvent read FOnIdeIdle write FOnIdeIdle;
    property OnLog: TGetStrProc read FOnLog write FOnLog;
  end;

implementation

const
  IDE_STATE_NAMES: array[TMAPasState] of string =
    ('parado', 'executando', 'pausado', 'terminado', 'parado', 'erro');

function SetNonBlocking(ASock: TSocket): Boolean;
{$IFDEF WINDOWS}
var
  Mode: u_long;
begin
  Mode := 1;
  Result := ioctlsocket(WinSock2.TSocket(ASock), LongInt(FIONBIO), @Mode) = 0;
end;
{$ELSE}
var
  Flags: cint;
begin
  Flags := FpFcntl(ASock, F_GetFl, 0);
  if Flags < 0 then Exit(False);
  Result := FpFcntl(ASock, F_SetFl, Flags or O_NONBLOCK) = 0;
end;
{$ENDIF}

function WouldBlockOrAgain: Boolean;
begin
  {$IFDEF WINDOWS}
  Result := WSAGetLastError = WSAEWOULDBLOCK;
  {$ELSE}
  Result := (fpgeterrno = ESysEWOULDBLOCK) or (fpgeterrno = ESysEAGAIN);
  {$ENDIF}
end;

function SendFlags: LongInt;
begin
  {$IFDEF LINUX}
  Result := MSG_NOSIGNAL;
  {$ELSE}
  Result := 0;
  {$ENDIF}
end;

function CheckJSONDepth(const S: string; MaxDepth: Integer): Boolean;
var
  I, Depth: Integer;
  InStr, Esc: Boolean;
  Ch: Char;
begin
  Depth := 0;
  InStr := False;
  Esc := False;
  for I := 1 to Length(S) do
  begin
    Ch := S[I];
    if InStr then
    begin
      if Esc then
        Esc := False
      else if Ch = '\' then
        Esc := True
      else if Ch = '"' then
        InStr := False;
    end
    else
    begin
      if Ch = '"' then
        InStr := True
      else if (Ch = '{') or (Ch = '[') then
      begin
        Inc(Depth);
        if Depth > MaxDepth then Exit(False);
      end
      else if (Ch = '}') or (Ch = ']') then
      begin
        if Depth > 0 then Dec(Depth);
      end;
    end;
  end;
  Result := True;
end;

constructor TMAIdeServer.Create(ADriver: TAIRobotDriver; const ARobotName: string);
begin
  inherited Create;
  FDriver := ADriver;
  FRobotName := ARobotName;
  FListenSock := MA_INVALID_SOCKET;
  FClientSock := MA_INVALID_SOCKET;
  FActive := False;
  FPort := 0;
  FClientAuthed := False;
  FRecvBuf := '';
  FSendBuf := '';
  FLastState := mpsIdle;
  FLastLine := 0;
  FPas := TMAPascal.Create(FDriver);
  FPas.OnLog := @PasLog;
  FPas.OnChange := @PasChange;
  FPas.OnIdle := @PasIdle;
end;

destructor TMAIdeServer.Destroy;
begin
  StopServer;
  if not FInRun then
    FreeAndNil(FPas);
  inherited Destroy;
end;

function TMAIdeServer.Busy: Boolean;
begin
  Result := FInRun or FPendingApproval or ((FPas <> nil) and FPas.Busy);
end;

procedure TMAIdeServer.LogMsg(const S: string);
begin
  if Assigned(FOnLog) then FOnLog(S);
end;

function TMAIdeServer.ConfigDir: string;
var
  EnvDir, BaseDir: string;
begin
  EnvDir := Trim(GetEnvironmentVariable('MULTISUITE_CONFIG_DIR'));
  if EnvDir <> '' then
    Exit(ExcludeTrailingPathDelimiter(EnvDir));
  {$IFDEF WINDOWS}
  BaseDir := Trim(GetEnvironmentVariable('LOCALAPPDATA'));
  if BaseDir = '' then
    BaseDir := ExcludeTrailingPathDelimiter(GetUserDir);
  Result := IncludeTrailingPathDelimiter(BaseDir) + 'Maurinsoft' + PathDelim + 'MultiSuite';
  {$ELSE}
  BaseDir := Trim(GetEnvironmentVariable('XDG_CONFIG_HOME'));
  if BaseDir = '' then
    BaseDir := IncludeTrailingPathDelimiter(ExcludeTrailingPathDelimiter(GetUserDir)) + '.config';
  Result := IncludeTrailingPathDelimiter(BaseDir) + 'Maurinsoft' + PathDelim + 'MultiSuite';
  {$ENDIF}
end;

function TMAIdeServer.GeneratePassword: string;
var
  G: TGuid;
begin
  CreateGUID(G);
  Result := LowerCase(StringReplace(StringReplace(StringReplace(GUIDToString(G),
    '{', '', [rfReplaceAll]), '}', '', [rfReplaceAll]), '-', '', [rfReplaceAll]));
end;

procedure TMAIdeServer.WriteConfigFile;
var
  Obj: TJSONObject;
  SL: TStringList;
  Dir: string;
begin
  Dir := ConfigDir;
  ForceDirectories(Dir);
  FConfigFile := IncludeTrailingPathDelimiter(Dir) + MA_IDE_FILENAME;
  Obj := TJSONObject.Create([
    'format', 'MultiArm.IDE',
    'schema_version', 1,
    'host', '127.0.0.1',
    'port', Integer(FPort),
    'password', FPassword,
    'pid', Integer(GetProcessID)
  ]);
  SL := TStringList.Create;
  try
    Obj.CompressedJSON := True;
    SL.Text := Obj.AsJSON;
    SL.SaveToFile(FConfigFile);
  finally
    SL.Free;
    Obj.Free;
  end;
end;

procedure TMAIdeServer.RemoveConfigFile;
begin
  if (FConfigFile <> '') and FileExists(FConfigFile) then
    DeleteFile(FConfigFile);
  FConfigFile := '';
end;

function TMAIdeServer.Start(out AError: string): Boolean;
var
  Addr: TInetSockAddr;
  Len: TSockLen;
begin
  Result := False;
  AError := '';
  if FActive then Exit(True);

  FListenSock := fpSocket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
  if FListenSock = MA_INVALID_SOCKET then
  begin
    AError := 'Nao foi possivel abrir o socket local.';
    Exit;
  end;

  FillChar(Addr, SizeOf(Addr), 0);
  Addr.sin_family := AF_INET;
  Addr.sin_port := 0;
  Addr.sin_addr.s_addr := htonl($7F000001); { 127.0.0.1 estrito }

  if fpBind(FListenSock, @Addr, SizeOf(Addr)) <> 0 then
  begin
    AError := 'Nao foi possivel vincular em 127.0.0.1.';
    CloseSocket(FListenSock);
    FListenSock := MA_INVALID_SOCKET;
    Exit;
  end;

  if fpListen(FListenSock, 2) <> 0 then
  begin
    AError := 'Nao foi possivel escutar em 127.0.0.1.';
    CloseSocket(FListenSock);
    FListenSock := MA_INVALID_SOCKET;
    Exit;
  end;

  Len := SizeOf(Addr);
  if fpGetSockName(FListenSock, @Addr, @Len) <> 0 then
  begin
    AError := 'Nao foi possivel ler a porta local.';
    CloseSocket(FListenSock);
    FListenSock := MA_INVALID_SOCKET;
    Exit;
  end;

  if not SetNonBlocking(FListenSock) then
  begin
    AError := 'Nao foi possivel configurar socket nao bloqueante.';
    CloseSocket(FListenSock);
    FListenSock := MA_INVALID_SOCKET;
    Exit;
  end;

  FPort := ntohs(Addr.sin_port);
  FPassword := GeneratePassword;
  WriteConfigFile;
  FActive := True;
  FStopServerAfterRun := False;
  Result := True;
end;

procedure TMAIdeServer.CloseClient(AStopRunning: Boolean);
var
  WasRunning: Boolean;
begin
  WasRunning := (FPas <> nil) and (FPas.State in [mpsRunning, mpsPaused]);
  if FClientSock <> MA_INVALID_SOCKET then
  begin
    CloseSocket(FClientSock);
    FClientSock := MA_INVALID_SOCKET;
  end;
  FClientAuthed := False;
  FRecvBuf := '';
  FSendBuf := '';
  FDeferredRun := False;
  FDeferredStep := False;
  ResetApproval;
  if FPendingApproval then
  begin
    FApprovalCancelled := True;
    if Assigned(FOnStopRequested) then FOnStopRequested(Self);
  end;
  if AStopRunning and WasRunning then
  begin
    FPas.Stop;
    if Assigned(FOnStopRequested) then FOnStopRequested(Self);
    LogMsg('Ligacao com a IDE caiu durante a execucao: programa interrompido.');
  end;
end;

procedure TMAIdeServer.StopServer;
begin
  CloseClient(True);
  ResetApproval;
  if FInRun then
  begin
    FStopServerAfterRun := True;
    Exit;
  end;
  if FListenSock <> MA_INVALID_SOCKET then
  begin
    CloseSocket(FListenSock);
    FListenSock := MA_INVALID_SOCKET;
  end;
  FActive := False;
  FPort := 0;
  FPassword := '';
  RemoveConfigFile;
end;

procedure TMAIdeServer.ApplyDriverChange(ADriver: TAIRobotDriver;
  const ARobotName: string);
begin
  if FDriver <> ADriver then
  begin
    FDriver := ADriver;
    FRobotName := ARobotName;
    ResetApproval;
    FreeAndNil(FPas);
    FPas := TMAPascal.Create(FDriver);
    FPas.OnLog := @PasLog;
    FPas.OnChange := @PasChange;
    FPas.OnIdle := @PasIdle;
  end
  else
    FRobotName := ARobotName;
end;

procedure TMAIdeServer.UpdateDriver(ADriver: TAIRobotDriver;
  const ARobotName: string);
begin
  if FDriver <> ADriver then
  begin
    if FInRun then
    begin
      if FPas <> nil then FPas.Stop;
      FPendingDriver := ADriver;
      FPendingRobotName := ARobotName;
      Exit;
    end;
    FPendingDriver := nil;
    ApplyDriverChange(ADriver, ARobotName);
  end
  else
    FRobotName := ARobotName;
end;

function TMAIdeServer.MayResume: Boolean;
var Why: string;
begin
  Why := '';
  Result := not Assigned(FOnMayResume) or FOnMayResume(Why);
  if not Result then SendError('Continuar recusado no MultiArm: ' + Why);
end;

procedure TMAIdeServer.ResetApproval;
begin
  FOperatorApproved := False;
  FApprovedText := '';
end;

procedure TMAIdeServer.FlushSend;
var
  Sent: LongInt;
begin
  while (FClientSock <> MA_INVALID_SOCKET) and (Length(FSendBuf) > 0) do
  begin
    Sent := fpSend(FClientSock, @FSendBuf[1], Length(FSendBuf), SendFlags);
    if Sent > 0 then
      Delete(FSendBuf, 1, Sent)
    else if Sent = 0 then
    begin
      CloseClient(True);
      Break;
    end
    else
    begin
      if not WouldBlockOrAgain then
        CloseClient(True);
      Break;
    end;
  end;
end;

procedure TMAIdeServer.QueueSend(const APayload: RawByteString);
begin
  if FClientSock = MA_INVALID_SOCKET then Exit;
  if Length(FSendBuf) + Length(APayload) > MA_IDE_MAX_SEND_BYTES then
  begin
    CloseClient(True);
    Exit;
  end;
  FSendBuf := FSendBuf + APayload;
  FlushSend;
end;

procedure TMAIdeServer.SendJSONTo(ASock: TSocket; AObj: TJSONObject);
var
  Payload: RawByteString;
begin
  try
    if ASock = MA_INVALID_SOCKET then Exit;
    AObj.CompressedJSON := True;
    Payload := RawByteString(AObj.AsJSON) + #10;
    if ASock = FClientSock then
      QueueSend(Payload)
    else
      fpSend(ASock, @Payload[1], Length(Payload), SendFlags);
  finally
    AObj.Free;
  end;
end;

procedure TMAIdeServer.SendJSON(AObj: TJSONObject);
begin
  SendJSONTo(FClientSock, AObj);
end;

procedure TMAIdeServer.SendError(const AMsg: string; ALine: Integer;
  ACol: Integer; const AFile: string);
var
  Obj: TJSONObject;
begin
  Obj := TJSONObject.Create(['event', 'error', 'message', AMsg]);
  if ALine > 0 then Obj.Add('line', ALine);
  if ACol > 0 then Obj.Add('column', ACol);
  if AFile <> '' then Obj.Add('file', AFile);
  SendJSON(Obj);
end;

procedure TMAIdeServer.SendStateEvent;
var
  Line: Integer;
begin
  if FPas = nil then Exit;
  Line := FPas.CurrentLine;
  if (FPas.State = mpsFailed) and (FPas.ErrorLine > 0) then Line := FPas.ErrorLine;
  SendJSON(TJSONObject.Create([
    'event', 'state',
    'state', IDE_STATE_NAMES[FPas.State],
    'line', Line,
    'message', FPas.Message
  ]));
end;

function TMAIdeServer.BuildRobotKey(out AJoints: TAIRobotJointValues;
  out AGrip: Double): string;
var
  I: Integer;
  AlarmStr: string;
begin
  SetLength(AJoints, 0);
  AGrip := 0;
  if FDriver = nil then Exit('');
  AJoints := Copy(FDriver.JointPositions);
  AGrip := FDriver.GripperValue;
  if FDriver.State = rdsFault then AlarmStr := '1' else AlarmStr := '0';
  Result := IntToStr(Ord(FDriver.State)) + '|' + BoolToStr(FDriver.Simulated, True) +
    '|' + AlarmStr + '|' + FormatFloat('0.##', AGrip);
  for I := 0 to High(AJoints) do
    Result := Result + '|' + FormatFloat('0.##', AJoints[I]);
end;

procedure TMAIdeServer.SendRobotEvent(AForce: Boolean);
var
  AlarmText, Key: string;
  Joints: TAIRobotJointValues;
  Grip: Double;
  Arr: TJSONArray;
  I: Integer;
  NowTick: QWord;
begin
  if (FDriver = nil) or not FClientAuthed then Exit;
  NowTick := GetTickCount64;
  Key := BuildRobotKey(Joints, Grip);
  if not AForce then
  begin
    if (Key = FLastRobotKey) or
       (NowTick - FLastRobotTick < MA_IDE_ROBOT_MIN_INTERVAL_MS) then
      Exit;
  end;
  FLastRobotKey := Key;
  FLastRobotTick := NowTick;
  AlarmText := '';
  if FDriver.State = rdsFault then AlarmText := 'alarme';
  Arr := TJSONArray.Create;
  for I := 0 to High(Joints) do
    Arr.Add(Joints[I]);
  SendJSON(TJSONObject.Create([
    'event', 'robot',
    'simulated', FDriver.Simulated,
    'enabled', FDriver.State in [rdsEnabled, rdsMoving, rdsPaused],
    'alarm', AlarmText,
    'joints', Arr,
    'gripper', Grip
  ]));
end;

procedure TMAIdeServer.PasLog(const S: string);
begin
  if FClientAuthed then
    SendJSON(TJSONObject.Create(['event', 'log', 'line', FPas.CurrentLine, 'text', S]));
end;

procedure TMAIdeServer.PasChange(Sender: TObject);
begin
  if not FClientAuthed then Exit;
  if FPas.State <> FLastState then
  begin
    FLastState := FPas.State;
    SendStateEvent;
  end
  else if FPas.CurrentLine <> FLastLine then
  begin
    FLastLine := FPas.CurrentLine;
    SendJSON(TJSONObject.Create(['event', 'line', 'line', FLastLine]));
  end;
end;

procedure TMAIdeServer.PasIdle(Sender: TObject);
begin
  if Assigned(FOnIdeIdle) then FOnIdeIdle(Self);
  Poll;
end;

procedure TMAIdeServer.HandleHello(ARoot: TJSONObject);
var
  Pwd: string;
  Sim: Boolean;
begin
  Pwd := ARoot.Get('password', '');
  if (Pwd = '') or (Pwd <> FPassword) then
  begin
    SendError('Senha invalida.');
    FlushSend;
    CloseClient(False);
    Exit;
  end;
  FClientAuthed := True;
  Sim := (FDriver = nil) or FDriver.Simulated;
  SendJSON(TJSONObject.Create([
    'event', 'hello',
    'version', MA_IDE_VERSION,
    'robot', FRobotName,
    'simulated', Sim,
    'state', IDE_STATE_NAMES[FPas.State]
  ]));
  SendRobotEvent(True);
end;

procedure TMAIdeServer.HandleNames;
var
  Cams, Areas, Objs: TStringList;
  ArrC, ArrA, ArrO: TJSONArray;
  I: Integer;
begin
  Cams := TStringList.Create;
  Areas := TStringList.Create;
  Objs := TStringList.Create;
  try
    if Assigned(FOnGetNames) then
      FOnGetNames(Cams, Areas, Objs);
    ArrC := TJSONArray.Create;
    for I := 0 to Cams.Count - 1 do ArrC.Add(Cams[I]);
    ArrA := TJSONArray.Create;
    for I := 0 to Areas.Count - 1 do ArrA.Add(Areas[I]);
    ArrO := TJSONArray.Create;
    for I := 0 to Objs.Count - 1 do ArrO.Add(Objs[I]);
    SendJSON(TJSONObject.Create([
      'event', 'names',
      'cameras', ArrC,
      'areas', ArrA,
      'objects', ArrO
    ]));
  finally
    Cams.Free;
    Areas.Free;
    Objs.Free;
  end;
end;

procedure TMAIdeServer.HandleCheck(ARoot: TJSONObject);
var
  NameStr, Src: string;
  Ok: Boolean;
  I, ErrCount: Integer;
begin
  if Busy then
  begin
    SendError('Nao e possivel conferir durante execucao ou pedido de aceite.');
    Exit;
  end;
  NameStr := ARoot.Get('name', 'programa.mpas');
  Src := ARoot.Get('text', '');
  Ok := FPas.Check(Src);
  ErrCount := 0;
  for I := 0 to High(FPas.Messages) do
    if FPas.Messages[I].IsError then
    begin
      Inc(ErrCount);
      SendError(FPas.Messages[I].Text, FPas.Messages[I].Line,
        FPas.Messages[I].Col, NameStr);
    end;
  SendJSON(TJSONObject.Create(['event', 'check', 'ok', Ok, 'errors', ErrCount]));
end;

procedure TMAIdeServer.HandleLoad(ARoot: TJSONObject);
var
  NameStr, Src: string;
begin
  if FPendingApproval or Busy then
  begin
    SendError('Nao e possivel carregar outro programa durante execucao ou pedido de aceite.');
    Exit;
  end;
  NameStr := ARoot.Get('name', 'programa.mpas');
  Src := ARoot.Get('text', '');
  if Src <> FProgramText then
    ResetApproval;
  FProgramName := NameStr;
  FProgramText := Src;
  SendJSON(TJSONObject.Create(['event', 'load', 'name', FProgramName, 'ok', True]));
end;

procedure TMAIdeServer.HandleBreakpoints(ARoot: TJSONObject);
var
  Node: TJSONData;
  Arr, OutArr: TJSONArray;
  Lines: array of Integer;
  Accepted: TMAPasIntArray;
  I, N: Integer;
begin
  Node := ARoot.Find('lines');
  SetLength(Lines, 0);
  OutArr := TJSONArray.Create;
  if Node is TJSONArray then
  begin
    Arr := TJSONArray(Node);
    SetLength(Lines, Arr.Count);
    N := 0;
    for I := 0 to Arr.Count - 1 do
    begin
      if (Arr.Items[I].JSONType = jtNumber) and
         (Arr.Items[I].AsFloat >= 1) and (Arr.Items[I].AsFloat <= 1000000) then
      begin
        Lines[N] := Trunc(Arr.Items[I].AsFloat);
        Inc(N);
      end;
    end;
    SetLength(Lines, N);
  end;
  if FProgramText <> '' then
    FPas.FilterExecutableLines(FProgramText, Lines, Accepted)
  else
    Accepted := Copy(Lines);
  FPas.SetBreakpoints(Accepted);
  for I := 0 to High(Accepted) do
    OutArr.Add(Accepted[I]);
  SendJSON(TJSONObject.Create(['event', 'breakpoints', 'lines', OutArr]));
end;

procedure TMAIdeServer.ExecuteRunOrStep(AStep: Boolean);
var
  Approved: Boolean;
  NameCopy, SrcCopy: string;
  DrvAtStart: TAIRobotDriver;
begin
  if FPas = nil then Exit;
  if FPas.State = mpsPaused then
  begin
    if AStep then FPas.Step else FPas.Continue;
    Exit;
  end;

  if FPendingApproval or Busy then
  begin
    SendError('Ja existe execucao ou pedido de aceite pendente.');
    Exit;
  end;

  if Assigned(FOnCheckBusy) and FOnCheckBusy() then
  begin
    SendError('Sequencia em execucao no MultiArm.');
    Exit;
  end;

  if FProgramText = '' then
  begin
    SendError('Nenhum programa carregado.');
    Exit;
  end;

  NameCopy := FProgramName;
  SrcCopy := FProgramText;
  DrvAtStart := FDriver;

  if (FDriver <> nil) and (not FDriver.Simulated) then
  begin
    if FDriver.State <> rdsEnabled then
    begin
      SendError('Robo real nao esta habilitado no MultiArm.');
      Exit;
    end;
    if (not FOperatorApproved) or (FApprovedText <> SrcCopy) then
    begin
      Approved := False;
      FApprovalCancelled := False;
      FPendingApproval := True;
      try
        if Assigned(FOnRequestApproval) then
          Approved := FOnRequestApproval(NameCopy, SrcCopy);
      finally
        FPendingApproval := False;
      end;

      if FApprovalCancelled then
      begin
        ResetApproval;
        SendError('Execucao cancelada durante o pedido de aceite.');
        Exit;
      end;

      if (not FActive) or (not FClientAuthed) or
         (FClientSock = MA_INVALID_SOCKET) or (FDriver <> DrvAtStart) or
         (FDriver = nil) or (FDriver.State <> rdsEnabled) then
      begin
        ResetApproval;
        SendError('Execucao cancelada apos perda de ligacao, troca de driver ou desabilitacao.');
        Exit;
      end;

      if not Approved then
      begin
        SendError('Execucao recusada pelo operador no MultiArm.');
        Exit;
      end;
      FOperatorApproved := True;
      FApprovedText := SrcCopy;
    end;
  end;

  FInRun := True;
  { duas falhas seguidas tambem precisam avisar a IDE }
  FLastState := mpsIdle;
  FLastLine := 0;
  try
    if AStep then FPas.StartPaused;
    { o Doctor move um servo por vez: a conferencia do caminho muda }
    FPas.SequentialJoints := Pos('doctor.', FDriver.Model.Id) = 1;
    FPas.Run(SrcCopy);
  finally
    FInRun := False;
  end;

  if FPendingDriver <> nil then
  begin
    DrvAtStart := FPendingDriver;
    FPendingDriver := nil;
    ApplyDriverChange(DrvAtStart, FPendingRobotName);
  end;

  if FStopServerAfterRun then
    StopServer;
end;

procedure TMAIdeServer.HandleVariables;
var
  Vars: TMAPasVariables;
  Arr: TJSONArray;
  I: Integer;
begin
  if (FPas = nil) or (FPas.State <> mpsPaused) then
  begin
    SendError('Variaveis disponiveis apenas com o programa pausado.');
    Exit;
  end;
  Arr := TJSONArray.Create;
  if FPas.ReadVariables(Vars) then
    for I := 0 to High(Vars) do
      Arr.Add(TJSONObject.Create([
        'name', Vars[I].Name,
        'type', Vars[I].TypeName,
        'value', Vars[I].Value
      ]));
  SendJSON(TJSONObject.Create(['event', 'variables', 'items', Arr]));
end;

procedure TMAIdeServer.HandleLine(const ALine: string);
var
  Data: TJSONData;
  Root: TJSONObject;
  Cmd: string;
begin
  if Trim(ALine) = '' then Exit;
  if (not FClientAuthed) and (Length(ALine) > MA_IDE_AUTH_MAX_BYTES) then
  begin
    SendError('Mensagem antes da senha excede 4 KB.');
    FlushSend;
    CloseClient(False);
    Exit;
  end;
  if not CheckJSONDepth(ALine, MA_IDE_MAX_JSON_DEPTH) then
  begin
    SendError('JSON excede profundidade maxima de 32 niveis.');
    if not FClientAuthed then
    begin
      FlushSend;
      CloseClient(False);
    end;
    Exit;
  end;

  Data := nil;
  try
    try
      Data := GetJSON(ALine);
    except
      on E: Exception do
      begin
        SendError('JSON invalido: ' + E.Message);
        Exit;
      end;
    end;

    if not (Data is TJSONObject) then
    begin
      SendError('Mensagem deve ser objeto JSON.');
      Exit;
    end;

    Root := TJSONObject(Data);
    Cmd := LowerCase(Trim(Root.Get('cmd', Root.Get('pedido', ''))));

    if Cmd = 'hello' then
    begin
      HandleHello(Root);
      Exit;
    end;

    if not FClientAuthed then
    begin
      SendError('Autenticacao obrigatoria (hello).');
      FlushSend;
      CloseClient(False);
      Exit;
    end;

    if Cmd = 'stop' then
    begin
      FDeferredRun := False;
      FDeferredStep := False;
      if FPendingApproval then FApprovalCancelled := True;
      ResetApproval;   { depois de um PARAR, o operador aceita de novo }
      if FPas <> nil then FPas.Stop;
      if Assigned(FOnStopRequested) then FOnStopRequested(Self);
      SendStateEvent;
    end
    else if Cmd = 'names' then HandleNames
    else if Cmd = 'check' then HandleCheck(Root)
    else if Cmd = 'load' then HandleLoad(Root)
    else if Cmd = 'breakpoints' then HandleBreakpoints(Root)
    else if Cmd = 'run' then
    begin
      if (FPas <> nil) and (FPas.State = mpsPaused) then
      begin
        if MayResume then FPas.Continue;
      end
      else if FPendingApproval or Busy then
        SendError('Ja existe execucao ou pedido de aceite pendente.')
      else
      begin
        FDeferredRun := True;
        FDeferredStep := False;
      end;
    end
    else if Cmd = 'step' then
    begin
      if (FPas <> nil) and (FPas.State = mpsPaused) then
      begin
        if MayResume then FPas.Step;
      end
      else if FPendingApproval or Busy then
        SendError('Ja existe execucao ou pedido de aceite pendente.')
      else
      begin
        FDeferredRun := True;
        FDeferredStep := True;
      end;
    end
    else if Cmd = 'pause' then begin if FPas <> nil then FPas.Pause; end
    else if Cmd = 'continue' then begin if (FPas <> nil) and MayResume then FPas.Continue; end
    else if Cmd = 'variables' then HandleVariables
    else SendError('Comando nao permitido ou desconhecido: ' + Cmd);
  finally
    Data.Free;
  end;
end;

procedure TMAIdeServer.Poll;
var
  NewSock: TSocket;
  Addr: TInetSockAddr;
  Len: TSockLen;
  Buf: array[0..4095] of Byte;
  Got, NL, MaxBuf: Integer;
  LineStr: string;
  PendingLines: TStringList;
  I: Integer;
  DoRun, DoStep: Boolean;
begin
  if not FActive or FInPoll then Exit;
  PendingLines := TStringList.Create;
  FInPoll := True;
  try
    { Aceita nova ligacao (apenas uma IDE por vez) }
    Len := SizeOf(Addr);
    NewSock := fpAccept(FListenSock, @Addr, @Len);
    if NewSock <> MA_INVALID_SOCKET then
    begin
      if FClientSock <> MA_INVALID_SOCKET then
      begin
        { ler o que ja chegou: fechar com dados pendentes corta a ligacao e a
          outra IDE nao recebe o motivo da recusa }
        SetNonBlocking(NewSock);
        for I := 1 to 2 do
          if fpRecv(NewSock, @Buf[0], SizeOf(Buf), 0) <= 0 then Break;
        SendJSONTo(NewSock, TJSONObject.Create(['event', 'error', 'message', 'Ja existe uma IDE conectada.']));
        CloseSocket(NewSock);
      end
      else
      begin
        SetNonBlocking(NewSock);
        FClientSock := NewSock;
        FClientAuthed := False;
        FClientConnectTick := GetTickCount64;
        FRecvBuf := '';
        FSendBuf := '';
      end;
    end;

    if FClientSock <> MA_INVALID_SOCKET then
    begin
      FlushSend;

      if (not FClientAuthed) and
         (GetTickCount64 - FClientConnectTick >= MA_IDE_AUTH_TIMEOUT_MS) then
      begin
        SendError('Tempo de autenticacao esgotado.');
        FlushSend;
        CloseClient(False);
      end;
    end;

    if FClientSock <> MA_INVALID_SOCKET then
    begin
      if FClientAuthed then MaxBuf := MA_IDE_MAX_BYTES else MaxBuf := MA_IDE_AUTH_MAX_BYTES;
      repeat
        Got := fpRecv(FClientSock, @Buf[0], SizeOf(Buf), 0);
        if Got > 0 then
        begin
          if Length(FRecvBuf) + Got > MaxBuf then
          begin
            SendError('Mensagem excede o limite permitido.');
            FlushSend;
            CloseClient(True);
            Break;
          end;
          SetLength(LineStr, Got);
          Move(Buf[0], LineStr[1], Got);
          FRecvBuf := FRecvBuf + RawByteString(LineStr);
        end
        else if Got = 0 then
        begin
          CloseClient(True);
          Break;
        end
        else
        begin
          if not WouldBlockOrAgain then
            CloseClient(True);
          Break;
        end;
      until False;

      while FClientSock <> MA_INVALID_SOCKET do
      begin
        NL := Pos(#10, string(FRecvBuf));
        if NL = 0 then Break;
        LineStr := Copy(string(FRecvBuf), 1, NL - 1);
        Delete(FRecvBuf, 1, NL);
        if (Length(LineStr) > 0) and (LineStr[Length(LineStr)] = #13) then
          Delete(LineStr, Length(LineStr), 1);
        PendingLines.Add(LineStr);
      end;
    end;
  finally
    FInPoll := False;
  end;

  try
    for I := 0 to PendingLines.Count - 1 do
    begin
      if not FActive then Break;
      try
        HandleLine(PendingLines[I]);
      except
        { pedido estranho nunca derruba a tela nem o programa em execucao }
        on E: Exception do SendError('Pedido invalido: ' + E.Message);
      end;
    end;

    if FActive and FClientAuthed and FDeferredRun then
    begin
      DoRun := FDeferredRun;
      DoStep := FDeferredStep;
      FDeferredRun := False;
      FDeferredStep := False;
      if DoRun then
        ExecuteRunOrStep(DoStep);
    end;

    if FActive and FClientAuthed then
    begin
      SendRobotEvent(False);
      FlushSend;
    end;
  finally
    PendingLines.Free;
  end;
end;

end.
