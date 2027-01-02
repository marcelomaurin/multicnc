unit multicnc_session;

{ Sessao de operacao: conecta a maquina (serial, TCP ou transporte injetado),
  executa o programa carregado com controle de fluxo e acompanha erros e
  alarmes do firmware. O envio do programa respeita a confirmacao ("ok") de
  cada linha; qualquer "error:" ou alarme interrompe o programa. }

{$mode objfpc}{$H+}

interface

uses Classes, SysUtils, multicnc_types, multicnc_interfaces, multicnc_machine,
  multicnc_gcode_analyzer, multicnc_laser_config,
  multicnc_simulator, multicnc_chatgpt_serial, multicnc_tcp_transport,
  multicnc_grbl, multicnc_grbl_status, multicnc_marlin;

const
  { Linhas mantidas na fila do host alem das que estao na controladora. }
  JobLookahead = 8;
  StatusPollMS = 250;

type
  TSessionState = (ssDisconnected, ssIdle, ssRunning, ssPaused, ssDone, ssStopped, ssError);
  TProtocolKind = (pkGRBL, pkMarlin);

  { Nome mantido por compatibilidade: a sessao opera maquinas reais. }
  TSimulationSession = class
  private
    FTransport: IMultiCNCTransport;
    FTransportObject: TObject;
    FProtocol: TObject;
    FProtocolKind: TProtocolKind;
    FMachine: TMultiCNCMachine;
    FLines, FLoadedLines, FOriginalLines: TStringList;
    FBounds: TGCodeBounds;
    FLaserSettings: TLaserSettings;
    FMachineKind: TMachineType;
    FFramingActive, FFramingCompleted: Boolean;
    FLinkLost: Boolean;      { queda de conexao ja informada }
    FHeldByMachine: Boolean; { pausa feita na controladora: Hold, porta, troca }
    FFinishing: Boolean;     { aguarda confirmacao dos comandos de desligamento }
    { parada M0: 0 nenhuma, 1 esperando a maquina terminar, 2 esperando o operador }
    FHold, FHoldSerial: Integer;
    FHoldText: string;
    FHoldFlip: Boolean;
    FToolCode, FToolS: string;   { laser/spindle ligado pelo programa: M3, M4 ou vazio }
    FIndex: Integer;          { proxima linha do programa a enfileirar }
    FState: TSessionState;
    FFileName: string;
    FOnLog: TTransportDataEvent;
    FLastError: string;
    FTrace: TFileStream;
    FTraceName, FTraceError: string;
    FRequestedFeed, FRequestedFan, FUnitScale: Double;
    function GetWaitingForReply:Boolean;
    procedure Trace(const Direction, Data: string);
    procedure TraceSend(const Data: string);
    procedure TraceReceive(const Data: string);
  private
    FErrorBase, FAlarmBase: Integer;
    FLastPoll: QWord;
    FLastTempQuery: QWord;
    FConnectedAt, FLastRxAt: QWord;
    FSilenceWarned: Boolean;
    FPhysicalHomingAllowed: Boolean;
    FRequireGrblReply, FGrblProbeLogged, FGrblConfirmedLogged, FGrblStatusLogged: Boolean;
    FGrblInfoRequested:Boolean;
    FGrblDescription:string;
    FMarlinReadyAt: QWord;
    FMarlinHandshakeSent: Boolean;
    FEnvelopeX, FEnvelopeY, FEnvelopeZ: Double;
    FMaxPrintHotend, FMaxPrintBed: Double;
    FJoystickMotion: Boolean;
    FJoystickCancelSent: Boolean;
    FRouterSpindleMaxRPM: Integer;
    FJoystickSentAt: QWord;
    FJoystickFault: Boolean;
    FJoystickErrorBase, FJoystickAlarmBase: Integer;
    procedure SerialTX(Sender: TObject; const AData: string);
    procedure CheckControllerSilence(ANow: QWord);
    procedure Diag(const AText: string);
    procedure Receive(const Data: string);
    procedure ReleaseConnection;
    procedure CheckFirmwareFaults;
    procedure AbortFault(const Reason:string);
    procedure FeedJob;
    procedure BeginHold;
    procedure NoteTool(const Line: string);
    function GetWaitingOperator: Boolean;
    function GetToolRestarts: Boolean;
    function GetConnected: Boolean;
    function GetCount: Integer;
    function GetCompleted: Integer;
    function GetMachineState: TMachineState;
    function GetPosition: TMachinePosition;
    function GetTemperatures: TPrinterTemperatures;
    function GetHomePosition: TMachinePosition;
    function GetHomePositionSet: Boolean;
    function GetControllerReady: Boolean;
    function RefreshLegacyModalState:Boolean;
    function GetFirmwareDescription:string;
    function Fail(const Reason: string): Boolean;
    procedure RequestPositionAfterMotion;
    function CheckTravelBounds(const B: TGCodeBounds; out Reason: string): Boolean;
    function ControllerLine(const S: string): string;
    function CheckControllerLines(Lines: TStrings; out Reason: string): Boolean;
    procedure ShutdownLoads;
    procedure DrainTransport(AMaxMS: Integer);
    function GetPauseStopsJob: Boolean;
    procedure ResetFraming;
  public
    constructor Create;
    destructor Destroy; override;
    function Connect(Kind: TMachineType; ProtocolKind: TProtocolKind; const Device: string; BaudRate: Integer): Boolean;
    { Conecta usando um transporte ja criado (testes, simuladores). A sessao
      passa a ser dona de ATransportObject. }
    function ConnectTransport(Kind: TMachineType; ProtocolKind: TProtocolKind;
      ATransportObject: TObject; const ATransport: IMultiCNCTransport;
      RequireGrblReply: Boolean = False): Boolean;
    procedure Disconnect;
    procedure LoadFile(const FileName: string);
    function ValidateProgram(out Reason: string): Boolean;
    { Zero na peca (router/laser): trabalho que cabe na mesa mas passa de
      0..curso. Nao impede; a tela pede confirmacao. Vazio = nada a avisar. }
    function TravelWarning: string;
    { True: Pausar encerra o trabalho (laser sem $32=1 confirmado) }
    property PauseStopsJob: Boolean read GetPauseStopsJob;
    function Start: Boolean;
    function RunFraming(const AFramingLines: TStrings): Boolean;
    function RunOutline: Boolean;
    procedure Tick;
    procedure Poll;
    function Pause: Boolean;
    function Resume: Boolean;
    function Stop: Boolean;
    function Home(AFeed: Double = 0): Boolean;
    function SetHome(out AHomePos: TMachinePosition): Boolean;
    function PhysicalHoming: Boolean;
    function SetFeedRate(AFeed: Double): Boolean;
    function Zero: Boolean;
    function Status: Boolean;
    function Unlock: Boolean;
    function Jog(Axis: TAxis; Distance, Feed: Double): Boolean;
    function JoystickAvailable: Boolean;
    function JoystickReady: Boolean;
    function JoystickJog(X,Y,Z,Feed: Double): Boolean;
    procedure CancelJoystick;
    function RouterSpindleReady(Enable: Boolean): Boolean;
    function RouterSpindleOn(RPM: Integer): Boolean;
    function RouterSpindleOff: Boolean;
    property RouterSpindleMaxRPM: Integer read FRouterSpindleMaxRPM write FRouterSpindleMaxRPM;
    { Movimento absoluto ate X/Y/Z (mm), validado contra o curso da maquina. }
    function LiftTo(Z, Feed: Double): Boolean;
    function MoveTo(X, Y, Z, Feed: Double; ControlledFeed: Boolean = False): Boolean;
    function Send(const Line: string): Boolean;
    function SupportsAxis(Axis: TAxis): Boolean;
    function ProgramText: string;
    { programa como veio do arquivo; nao altere }
    function ProgramLines: TStrings;
    { Curso util por eixo (mm), aplicado ao jog; 0 = desconhecido. }
    procedure SetWorkEnvelope(X, Y, Z: Double);
    procedure SetThermalLimits(AMaxHotend, AMaxBed: Integer);
    procedure SaveSessionLog(const FileName: string);
    property RequestedFeed:Double read FRequestedFeed; { mm/min; -1 unknown, not measured speed }
    property RequestedFan:Double read FRequestedFan; { percent; -1 unknown, fan 0 only }
    property WaitingForReply:Boolean read GetWaitingForReply;
    property SessionLogFile: string read FTraceName;
    property SessionLogError: string read FTraceError;
    property Connected: Boolean read GetConnected;
    property ControllerReady: Boolean read GetControllerReady;
    property FirmwareDescription:string read GetFirmwareDescription;
    property State: TSessionState read FState;
    { programa parado num M0: Resume so depois de o operador confirmar }
    property WaitingOperator: Boolean read GetWaitingOperator;
    property OperatorText: string read FHoldText;
    { Retomar religa spindle ou laser: a tela avisa }
    property ToolRestarts: Boolean read GetToolRestarts;
    property HoldSerial: Integer read FHoldSerial;   { muda a cada parada }
    property OperatorFlipFace: Boolean read FHoldFlip;
    { Linhas do programa confirmadas pela controladora. }
    property Completed: Integer read GetCompleted;
    property Count: Integer read GetCount;
    property FileName: string read FFileName;
    property MachineState: TMachineState read GetMachineState;
    property Position: TMachinePosition read GetPosition;
    property Bounds: TGCodeBounds read FBounds;
    property LaserSettings: TLaserSettings read FLaserSettings write FLaserSettings;
    property Temperatures: TPrinterTemperatures read GetTemperatures;
    function QueryTemperatures: Boolean;
    function SetHotendTemperature(ATemp: Double): Boolean;
    function SetBedTemperature(ATemp: Double): Boolean;
    property PhysicalHomingAllowed: Boolean read FPhysicalHomingAllowed write FPhysicalHomingAllowed;
    property EnvelopeX: Double read FEnvelopeX;
    property EnvelopeY: Double read FEnvelopeY;
    property EnvelopeZ: Double read FEnvelopeZ;
    property FramingActive: Boolean read FFramingActive;
    property FramingCompleted: Boolean read FFramingCompleted;
    property MachineType: TMachineType read FMachineKind;
    property HomePosition: TMachinePosition read GetHomePosition;
    property HomePositionSet: Boolean read GetHomePositionSet;
    property LastError: string read FLastError;
    property OnLog: TTransportDataEvent read FOnLog write FOnLog;
  end;

implementation

uses Math, StrUtils, multisuite_limits, multicnc_programstop, multicnc_protocol_base, multisuite_print_audit, multicnc_streamer, multicnc_outline, multisuite_numfmt, multicnc_gcode_compat;

constructor TSimulationSession.Create;
begin
  inherited Create;
  FRequestedFeed:=-1;FRequestedFan:=-1;FUnitScale:=1;
  FMaxPrintHotend := 260; FMaxPrintBed := 110;
  FLines := TStringList.Create;
  FLoadedLines := TStringList.Create;
  FOriginalLines := TStringList.Create;
  FBounds := TGCodeAnalyzer.EmptyBounds;
  FLaserSettings := DefaultLaserSettings;
  FFramingActive := False;
  FMarlinReadyAt := 0;
  FMarlinHandshakeSent := False;
  FState := ssDisconnected;
  FPhysicalHomingAllowed := True;
end;

destructor TSimulationSession.Destroy;
begin
  ReleaseConnection;
  FLines.Free;
  FLoadedLines.Free;
  FOriginalLines.Free;
  FTrace.Free;
  inherited Destroy;
end;

{ Marlin nao envia posicao sozinho: depois de cada movimento manual pede um
  M114 (enfileirado, sai apos o "ok" do movimento) para atualizar o DRO. }
procedure TSimulationSession.Trace(const Direction, Data: string);
var S:RawByteString; ID:TGUID;
begin
  if FTraceError<>'' then Exit;
  try
    if not Assigned(FTrace) then begin
      CreateGUID(ID);
      FTraceName:=IncludeTrailingPathDelimiter(GetTempDir)+'multicnc-'+GUIDToString(ID)+'.log';
      FTrace:=TFileStream.Create(FTraceName,fmCreate);
    end;
    S:=FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz',Now)+' '+Direction+' '+
      StringReplace(StringReplace(Data,#13,'<CR>',[rfReplaceAll]),#10,'<LF>',[rfReplaceAll])+LineEnding;
    if Length(S)>0 then FTrace.WriteBuffer(S[1],Length(S));
  except
    on E:Exception do begin
      FTraceError:='Falha ao gravar log integral: '+E.Message;
      if Assigned(FOnLog) then FOnLog(FTraceError);
    end;
  end;
end;

function TSimulationSession.GetWaitingForReply:Boolean;
begin Result:=Assigned(FMachine) and (FMachine.InFlightLines>0);end;

procedure TSimulationSession.TraceSend(const Data:string);
var U:string; Code,V,P:Double;
begin
  Trace('TX',Data);
  U:=UpperCase(TGCodeStreamer.CleanLine(Data));
  if U='' then Exit;
  if (U[1]='G') and ValueAfter(U,'G',Code) then begin
    if Code=20 then FUnitScale:=25.4 else if Code=21 then FUnitScale:=1;
    if ((Code=0) or (Code=1) or (Code=2) or (Code=3)) and ValueAfter(U,'F',V) and
      (V>0) and not IsInfinite(V) and not IsNan(V) then FRequestedFeed:=V*FUnitScale;
  end;
  if (U[1]='M') and ValueAfter(U,'M',Code) and ((Code=106) or (Code=107)) then begin
    if ValueAfter(U,'P',P) and (P<>0) then Exit;
    if Code=107 then FRequestedFan:=0
    else begin
      if not ValueAfter(U,'S',V) then V:=255;
      if (V>=0) and (V<=255) then FRequestedFan:=V*100/255;
    end;
  end;
end;

procedure TSimulationSession.TraceReceive(const Data:string);
begin Trace('RX',Data);end;

procedure TSimulationSession.SaveSessionLog(const FileName:string);
var Dest:TFileStream; Saved:Int64;
begin
  if FTraceError<>'' then raise Exception.Create(FTraceError);
  if not Assigned(FTrace) then raise Exception.Create('Nenhuma sessao registrada');
  if SameText(ExpandFileName(FileName),ExpandFileName(FTraceName)) then Exit;
  Dest:=TFileStream.Create(FileName,fmCreate);
  Saved:=FTrace.Position;
  try
    FTrace.Position:=0; Dest.CopyFrom(FTrace,FTrace.Size);
  finally FTrace.Position:=Saved;Dest.Free;end;
end;

procedure TSimulationSession.RequestPositionAfterMotion;
begin
  if (FProtocolKind = pkMarlin) and Assigned(FMachine) then
    FMachine.Status;
end;

function TSimulationSession.Fail(const Reason: string): Boolean;
begin
  FLastError := Reason;
  Trace('ERROR',Reason);
  Result := False;
end;

{ Resposta ao M105 periodico ("ok T:200.0 /200.0 B:60.0 /60.0"): o valor ja
  aparece no painel de temperaturas, nao precisa repetir no console. }
function IsTemperatureReport(const ALine: string): Boolean;
var L: string;
begin
  L := LowerCase(ALine);
  if Copy(L, 1, 3) = 'ok ' then L := TrimLeft(Copy(L, 4, MaxInt));
  Result := (Copy(L, 1, 2) = 't:') and ((Pos('b:', L) > 0) or (Pos('/', L) > 0));
end;

procedure TSimulationSession.Diag(const AText: string);
begin
  Trace('INFO',AText);
  if Assigned(FOnLog) then FOnLog('[MultiCNC] ' + AText);
end;

{ Linhas enviadas a controladora aparecem no console como "TX". As consultas
  periodicas (status GRBL e temperatura Marlin) ficam de fora para nao poluir. }
procedure TSimulationSession.SerialTX(Sender: TObject; const AData: string);
var Lines: TStringList; I: Integer; L, Shown: string;
begin
  if not Assigned(FOnLog) then Exit;
  Lines := TStringList.Create;
  try
    Lines.Text := AData;
    Shown := '';
    for I := 0 to Lines.Count - 1 do
    begin
      L := Trim(Lines[I]);
      if (L = '') or (L = '?') or SameText(L, 'M105') then Continue;
      if (Length(L) = 1) and (Ord(L[1]) < 32) then L := Format('<0x%.2x>', [Ord(L[1])]);
      Shown := Shown + 'TX  ' + L + LineEnding;
    end;
  finally
    Lines.Free;
  end;
  if Shown <> '' then FOnLog(Shown);
end;

procedure TSimulationSession.CheckControllerSilence(ANow: QWord);
var StartAt: QWord;
begin
  if FSilenceWarned or not Connected then Exit;
  if (FLastRxAt <> 0) and (not FRequireGrblReply or FMachine.HasControllerReply) then Exit;
  if FProtocolKind = pkMarlin then
  begin
    if FMarlinReadyAt = 0 then Exit;
    if (FMachineKind = mtPrinter3D) and not FMarlinHandshakeSent then Exit;
    StartAt := FMarlinReadyAt;
  end
  else begin
    StartAt := FConnectedAt;
    if FRequireGrblReply then Inc(StartAt, 2000);
  end;
  if ANow < StartAt + 5000 then Exit;
  FSilenceWarned := True;
  if (FProtocolKind = pkMarlin) and (FMachineKind <> mtPrinter3D) then
    Diag('No reply from the CNC controller after connecting. Marlin is selected; ' +
      'for a GRBL router select GRBL. No printer handshake was sent.')
  else if FProtocolKind = pkMarlin then
    Diag('No reply from the controller 5 s after M115. Port opened, but nothing came back: ' +
      'check the baud rate (Creality/Ender stock firmware: 115200; some boards use 250000), ' +
      'that this COM port is the printer, and that Protocol is Marlin.')
  else
    Diag('No recognized GRBL reply after status queries (no GRBL banner or status). ' +
      'Check the baud rate (GRBL 1.1: 115200), that this COM port is the machine, ' +
      'and that Protocol is GRBL.');
end;

procedure TSimulationSession.Receive(const Data: string);
var Lines: TStringList; I: Integer; Shown: string; FirstReply: Boolean;
begin
  FirstReply := FLastRxAt = 0;
  if FRequireGrblReply and FMachine.HasControllerReply and not FGrblConfirmedLogged then begin
    FGrblConfirmedLogged := True;
    FirstReply := True;
    Diag('Resposta GRBL reconhecida. Comunicacao com a controladora confirmada.');
  end;
  FLastRxAt := GetTickCount64;
  if FJoystickMotion and ((FMachine.ErrorCount>FJoystickErrorBase) or
    (FMachine.AlarmCount>FJoystickAlarmBase) or (Pos('Grbl ',Data)>0) or
    (Trim(LowerCase(Data))='start')) then
  begin
    FJoystickFault:=True;
    Diag('Joystick suspenso apos erro ou reinicio da controladora; reconecte o equipamento.');
  end;
  { A fresh Idle report after the bounded jog prevents planner accumulation.
    Ignore an immediate status response that could precede parsing the jog. }
  if FJoystickMotion and (FProtocolKind=pkGRBL) and
     (GetTickCount64-FJoystickSentAt>=100) and
     (Pos('<Idle',Data)>0) and (FMachine.PendingLines=0) then FJoystickMotion:=False;
  if (FProtocolKind=pkGRBL) and (GetFirmwareDescription<>FGrblDescription) then
  begin
    FGrblDescription:=GetFirmwareDescription;
    if FGrblDescription<>'' then Diag('Compatibilidade automatica: '+FGrblDescription);
  end;
  if not Assigned(FOnLog) then Exit;
  { Relatorios de estado periodicos do GRBL nao poluem o console. }
  Lines := TStringList.Create;
  try
    Lines.Text := Data;
    Shown := '';
    for I := 0 to Lines.Count - 1 do
    begin
      if (Trim(Lines[I]) <> '') and (FirstReply or
         ((Copy(Trim(Lines[I]), 1, 1) = '<') and not FGrblStatusLogged) or
         ((Copy(Trim(Lines[I]), 1, 1) <> '<') and not IsTemperatureReport(Trim(Lines[I])))) then
        Shown := Shown + 'RX  ' + Trim(Lines[I]) + LineEnding;
      if Copy(Trim(Lines[I]), 1, 1) = '<' then FGrblStatusLogged := True;
    end;
  finally
    Lines.Free;
  end;
  if Shown <> '' then FOnLog(Shown);
end;

{ Espera curta para o que foi enviado sair da porta e a controladora responder:
  fechar a serial logo depois do envio pode descartar os ultimos bytes. }
procedure TSimulationSession.DrainTransport(AMaxMS: Integer);
var Deadline: QWord;
begin
  Deadline := GetTickCount64 + QWord(AMaxMS);
  repeat
    if not Connected then Exit;
    FTransport.Poll;
    if (FMachine.PendingLines = 0) and (FMachine.GetState <> msConnecting) then Exit;
    Sleep(10);
  until GetTickCount64 >= Deadline;
end;

{ Nenhuma saida com a maquina ligada: desconectar, trocar de conexao ou fechar
  o programa para o trabalho em andamento e desliga spindle, laser, aquecedores
  e ventilador, mesmo com a sessao ociosa (pre-aquecido, spindle manual). }
procedure TSimulationSession.ShutdownLoads;
var Sent: Boolean;
begin
  if not Assigned(FMachine) or not Connected then Exit;
  if FState in [ssRunning, ssPaused] then Sent := FMachine.Stop
  else if FMachine.LoadOn then Sent := FMachine.SafeOff
  else Exit;
  if Sent then DrainTransport(300)
  else Diag('ATENCAO: falha ao enviar o desligamento. Confira a maquina e use a emergencia fisica se preciso.');
end;

procedure TSimulationSession.ReleaseConnection;
begin
  ShutdownLoads;
  ResetFraming;
  FRequestedFeed:=-1;FRequestedFan:=-1;FUnitScale:=1;
  FJoystickMotion:=False;
  FJoystickFault:=False;
  FJoystickCancelSent:=False;
  if Assigned(FMachine) then
  begin
    FMachine.OnData := nil;
    FMachine.Disconnect;
  end;
  FreeAndNil(FMachine);
  FreeAndNil(FProtocol);
  FTransport := nil;
  FreeAndNil(FTransportObject);
end;

function TSimulationSession.Connect(Kind: TMachineType; ProtocolKind: TProtocolKind; const Device: string; BaudRate: Integer): Boolean;
var Serial: TChatGPTSerialTransport; TCP: TTCPTransport;
begin
  if Connected then Exit(Fail('Ja conectado'));
  if Pos(':', Device) > 0 then
  begin
    TCP := TTCPTransport.Create(Device);
    Result := ConnectTransport(Kind, ProtocolKind, TCP, TCP);
  end
  else
  begin
    Serial := TChatGPTSerialTransport.Create(Device, BaudRate);
    Serial.Serial.OnTXSend := @SerialTX;
    Result := ConnectTransport(Kind, ProtocolKind, Serial, Serial, ProtocolKind = pkGRBL);
    { O transporte continua vivo ate a proxima conexao: traz o motivo real. }
    if not Result and (Serial.LastError <> '') then
      FLastError := Serial.LastError;
  end;
end;

function TSimulationSession.ConnectTransport(Kind: TMachineType; ProtocolKind: TProtocolKind;
  ATransportObject: TObject; const ATransport: IMultiCNCTransport;
  RequireGrblReply: Boolean): Boolean;
var Protocol: IMultiCNCProtocol;
begin
  Result := False;
  if Connected then
  begin
    ATransportObject.Free;
    Exit(Fail('Ja conectado'));
  end;
  ReleaseConnection;
  FTransportObject := ATransportObject;
  FTransport := ATransport;
  FProtocolKind := ProtocolKind;
  FRequireGrblReply := RequireGrblReply and (ProtocolKind = pkGRBL);
  FGrblProbeLogged := False;
  FGrblConfirmedLogged := False;
  FGrblStatusLogged := False;
  FGrblInfoRequested:=False; FGrblDescription:='';
  FMachineKind := Kind;
  if ProtocolKind = pkMarlin then
  begin
    FProtocol := TMarlinProtocol.Create;
    Protocol := TMarlinProtocol(FProtocol);
  end
  else
  begin
    FProtocol := TGRBLProtocol.Create;
    Protocol := TGRBLProtocol(FProtocol);
  end;
  FMachine := TMultiCNCMachine.Create(Kind, FTransport, Protocol);
  FMachine.SetWorkEnvelope(FEnvelopeX, FEnvelopeY, FEnvelopeZ);
  FMachine.SetThermalLimits(Round(FMaxPrintHotend), Round(FMaxPrintBed));
  FMachine.OnData := @Receive;
  FMachine.OnSend := @TraceSend;
  FMachine.OnReceive := @TraceReceive;
  Trace('CONNECT',Format('tipo=%d protocolo=%d transporte=%s volume=%gx%gx%g',
    [Ord(Kind),Ord(ProtocolKind),FTransport.GetName,FEnvelopeX,FEnvelopeY,FEnvelopeZ]));
  FErrorBase := 0;
  FAlarmBase := 0;
  FLastError := '';
  FLastTempQuery := 0;
  FLastPoll := 0;
  FConnectedAt := GetTickCount64;
  FLastRxAt := 0;
  FSilenceWarned := False;
  FLinkLost := False;
  FHeldByMachine := False;
  FMarlinHandshakeSent := False;
  FMarlinReadyAt := 0;
  Result := FMachine.Connect;
  if Result then
  begin
    FState := ssIdle;
    { Muitas placas Marlin reiniciam ao abrir a serial. Aguarda o boot antes
      de enviar o primeiro comando; GRBL continua imediato. }
    if ProtocolKind = pkMarlin then
      FMarlinReadyAt := GetTickCount64 + 2500;
    if FRequireGrblReply then begin
      if not FTransport.Send(#13#10#13#10) then
        Diag('Falha ao enviar a inicializacao GRBL.');
      Diag('GRBL: inicializacao enviada (CR/LF). Aguardando boot e resposta de estado.');
    end;
  end
  else
  begin
    FState := ssError;
    FLastError := 'Failed to open connection';
  end;
end;

procedure TSimulationSession.Disconnect;
begin
  ReleaseConnection;
  FState := ssDisconnected;
end;

function TSimulationSession.GetConnected: Boolean;
begin
  Result := Assigned(FTransport) and FTransport.IsConnected;
end;

function TSimulationSession.GetFirmwareDescription:string;
var P:TGrblStatusParser;
begin
  Result:='';
  if not (FProtocol is TGRBLProtocol) then Exit;
  P:=TGRBLProtocol(FProtocol).Parser;
  if P.Compatibility=gcUnknown then Exit;
  if P.Version<>'' then Result:=GrblFirmwareName(P.Firmware)+' '+P.Version
  else Result:='GRBL (versao exata nao informada)';
  if P.Compatibility=gcLegacy then Result:=Result+' | comandos anteriores a 1.1'
  else Result:=Result+' | comandos 1.1';
end;

function TSimulationSession.RefreshLegacyModalState:Boolean;
var P:TGrblStatusParser; Serial, Errors:Integer; Deadline:QWord;
begin
  Result:=False;
  if (FMachine.GetState<>msIdle) or (FMachine.PendingLines<>0) then
    Exit(Fail('Aguarde a maquina ficar ociosa para movimento manual.'));
  P:=TGRBLProtocol(FProtocol).Parser;
  Serial:=P.ModalReportSerial; Errors:=FMachine.ErrorCount;
  if not FMachine.SendGCode('$$'+LineEnding+'$G') then Exit(Fail(FMachine.LastError));
  Deadline:=GetTickCount64+1000;
  repeat
    FTransport.Poll;
    if not Connected or (FMachine.ErrorCount<>Errors) then Break;
    if (P.ModalReportSerial<>Serial) and (FMachine.PendingLines=0) then
    begin
      if P.ReportInches<>0 then
        Exit(Fail('GRBL antigo: movimento manual requer relatorios em milimetros ($13=0).'));
      if P.ModalRestore='' then
        Exit(Fail('GRBL antigo: movimento manual requer G21, G94 e modo G0/G1/G80 para preservar os modos atuais.'));
      Exit(True);
    end;
    Sleep(10);
  until GetTickCount64>=Deadline;
  Fail('GRBL antigo: nao foi possivel consultar os modos ($G). Movimento manual nao enviado.');
end;

function TSimulationSession.GetControllerReady: Boolean;
begin
  Result := Connected;
  if Result and FRequireGrblReply then Result := FMachine.HasControllerReply;
  { Uma resposta antiga nao libera comandos durante uma parada/reset. }
  if Result and (FProtocolKind = pkGRBL) then
    Result := FMachine.GetState <> msConnecting;
  if Result and (FProtocolKind = pkMarlin) then
    Result := (FMarlinReadyAt = 0) or (GetTickCount64 >= FMarlinReadyAt);
end;

function TSimulationSession.GetCount: Integer;
begin
  { Count must describe the list being sent, including framing and laser
    preparation/pass lines. Framing restores FLines to the loaded program
    when it finishes or is stopped. }
  Result := FLines.Count;
end;

function TSimulationSession.GetCompleted: Integer;
begin
  Result := FIndex;
  if (FState in [ssRunning, ssPaused]) and Assigned(FMachine) and not FFinishing then
    Dec(Result, FMachine.PendingLines);
  if Result < 0 then Result := 0;
end;

function TSimulationSession.GetMachineState: TMachineState;
begin
  if Assigned(FMachine) then Result := FMachine.GetState else Result := msDisconnected;
end;

function TSimulationSession.GetPosition: TMachinePosition;
begin
  if Assigned(FMachine) then Result := FMachine.GetPosition else Result := EmptyPosition;
end;

procedure TSimulationSession.SetWorkEnvelope(X, Y, Z: Double);
begin
  FEnvelopeX := X; FEnvelopeY := Y; FEnvelopeZ := Z;
  if Assigned(FMachine) then FMachine.SetWorkEnvelope(X, Y, Z);
end;

procedure TSimulationSession.SetThermalLimits(AMaxHotend, AMaxBed: Integer);
begin
  if AMaxHotend > 0 then FMaxPrintHotend := AMaxHotend;
  if AMaxBed > 0 then FMaxPrintBed := AMaxBed;
  if Assigned(FMachine) then FMachine.SetThermalLimits(AMaxHotend, AMaxBed);
end;

procedure TSimulationSession.LoadFile(const FileName: string);
var Source, Commands: TStringList; Stream: TFileStream; I: Integer; Line: string;
begin
  if FState in [ssRunning, ssPaused] then
    raise Exception.Create('Stop program before opening another file.');
  Source := TStringList.Create;
  Commands := TStringList.Create;
  try
    Stream := TFileStream.Create(FileName, fmOpenRead or fmShareDenyWrite);
    try
      if Stream.Size > MULTICNC_MAX_PROGRAM_BYTES then
        raise Exception.CreateFmt('The file has %d MB and exceeds the %d MB limit.',
          [Stream.Size div (1024 * 1024), MULTICNC_MAX_PROGRAM_BYTES div (1024 * 1024)]);
      Source.LoadFromStream(Stream);
    finally
      Stream.Free;
    end;
    for I := 0 to Source.Count - 1 do begin
      Line := Trim(Source[I]);
      if (Line = '') or (Line[1] = ';') or (Line = '%') then Continue;
      { so comentario; "(seguro) G0 Z10 (recuo)" e comando }
      if (Line[1] = '(') and (TGCodeStreamer.CleanLine(Line) = '') then Continue;
      Commands.Add(Line);
    end;
    if Commands.Count = 0 then raise Exception.Create('The file contains no commands.');
    FOriginalLines.Assign(Source);
    FLoadedLines.Assign(Commands);
    FLines.Assign(Commands);
    TGCodeAnalyzer.Analyze(Commands, FBounds);
    FFileName := FileName;
    FIndex := 0;
    ResetFraming;
    if Connected then FState := ssIdle else FState := ssDisconnected;
  finally
    Source.Free;
    Commands.Free;
  end;
end;

function TSimulationSession.RunOutline: Boolean;
var Lines: TStringList; B: TGCodeBounds; AFeed: Double; P: TMachinePosition; WorkSystem: string;
begin
  if not Connected then Exit(Fail('Machine disconnected'));
  if not ControllerReady then Exit(Fail('Wait for the controller to become ready'));
  if FMachineKind <> mtLaser then Exit(Fail('Outline is available for CNC Laser'));
  if (FState in [ssRunning, ssPaused]) or (FMachine.GetState <> msIdle) then
    Exit(Fail('The machine must be idle before outlining'));
  if FMachine.PendingLines > 0 then Exit(Fail('Wait for pending commands'));
  Lines := nil;
  try
    try
      MeasureOutline(FLoadedLines, B, WorkSystem);
      P := Position;
      AFeed := OutlineFeed(B, P.X, P.Y);
      Lines := OutlinePath(B, WorkSystem, AFeed);
      if Assigned(FOnLog) then FOnLog(Format(
        'Outline: X %.3f..%.3f, Y %.3f..%.3f mm; feed %.0f mm/min (automatic, 8 s target including approach); laser OFF; Z unchanged.',
        [B.MinX, B.MaxX, B.MinY, B.MaxY, AFeed], InvariantFS));
      Result := RunFraming(Lines);
    except on E: Exception do Result := Fail(E.Message); end;
  finally Lines.Free; end;
end;

procedure TSimulationSession.ResetFraming;
begin
  if FFramingActive then begin FLines.Assign(FLoadedLines); FIndex:=0; end;
  FFramingActive:=False; FFramingCompleted:=False;
end;

function TSimulationSession.CheckTravelBounds(const B: TGCodeBounds; out Reason: string): Boolean;
  function AxisOK(const A: string; Lo,Hi,Travel:Double):Boolean;
  begin
    Result:=True;
    if Travel<=0 then Exit;
    { Router e laser usam o zero da peca: o sinal nao diz se passa do curso.
      So a largura maior que a mesa e certeza; o resto vira TravelWarning. }
    if FMachineKind in [mtRouter,mtLaser] then Result:=Hi-Lo<=Travel+0.001
    else Result:=(Hi<=Travel+0.001) and (Lo>=-0.001);
    if not Result then Reason:=Format('Trajetoria fora do curso de trabalho do eixo %s (%.3f..%.3f; curso %.3f mm)',[A,Lo,Hi,Travel],InvariantFS);
  end;
begin
  Reason:='';
  Result:=not B.HasMotion or
    (AxisOK('X',B.MinX,B.MaxX,FEnvelopeX) and
     AxisOK('Y',B.MinY,B.MaxY,FEnvelopeY) and
     AxisOK('Z',B.MinZ,B.MaxZ,FEnvelopeZ));
end;

function TSimulationSession.TravelWarning: string;
  procedure Add(const A: string; Lo, Hi, Travel: Double);
  begin
    if (Travel<=0) or ((Lo>=-0.001) and (Hi<=Travel+0.001)) then Exit;
    if Result<>'' then Result:=Result+LineEnding;
    Result:=Result+Format('%s: %.1f a %.1f mm (curso %.1f mm)',[A,Lo,Hi,Travel],InvariantFS);
  end;
begin
  Result:='';
  if not (FMachineKind in [mtRouter,mtLaser]) or not FBounds.HasMotion then Exit;
  Add('X',FBounds.MinX,FBounds.MaxX,FEnvelopeX);
  Add('Y',FBounds.MinY,FBounds.MaxY,FEnvelopeY);
end;

{ O que vai para a controladora. Comentario longo, acentuado ou com ! ~ ? nao
  derruba o trabalho no meio: sai so o comando. Vazio = nada a enviar. }
function TSimulationSession.ControllerLine(const S: string): string;
var I: Integer; Dirty: Boolean;
begin
  Result := S;
  if FProtocolKind <> pkGRBL then Exit;
  Dirty := Length(S) > 79;
  if not Dirty then
    for I := 1 to Length(S) do
      if (S[I] > '~') or (S[I] in ['!', '~', '?']) then begin Dirty := True; Break; end;
  if Dirty then Result := TGCodeStreamer.CleanLine(S);
end;

{ Linhas que o GRBL recusaria no meio do trabalho, achadas antes de comecar. }
function TSimulationSession.CheckControllerLines(Lines: TStrings; out Reason: string): Boolean;
var I, J: Integer; L: string;
begin
  Reason := '';
  Result := True;
  if FProtocolKind <> pkGRBL then Exit;
  for I := 0 to Lines.Count - 1 do
  begin
    L := ControllerLine(Trim(Lines[I]));
    if Length(L) > 79 then
      Reason := Format('Linha %d: comando com mais de 79 caracteres', [I + 1])
    else
      for J := 1 to Length(L) do
        if (L[J] > '~') or (L[J] in ['!', '~', '?']) then
        begin
          Reason := Format('Linha %d: caractere nao aceito pelo GRBL no comando [%s]', [I + 1, L]);
          Break;
        end;
    if Reason <> '' then Exit(False);
  end;
end;

function TSimulationSession.RunFraming(const AFramingLines: TStrings): Boolean;
var Reason: string; B:TGCodeBounds;
begin
  if FJoystickMotion then Exit(Fail('Solte o joystick e aguarde o movimento terminar'));
  if FRequireGrblReply and not ControllerReady then
    Exit(Fail('Aguarde a resposta GRBL antes de enviar comandos.'));
  if not Connected then Exit(Fail('Machine disconnected'));
  if (AFramingLines = nil) or (AFramingLines.Count = 0) then Exit(Fail('No framing path available'));
  if (FProtocolKind=pkGRBL) and not CheckProgramCompatibility(AFramingLines,'GRBL',Reason) then
    Exit(Fail(Reason));
  if FState in [ssRunning, ssPaused] then Exit(Fail('Machine is busy with another program'));
  if FMachine.GetState<>msIdle then
    Exit(Fail('Aguarde a controladora ficar ociosa antes do contorno'));
  if FMachine.PendingLines > 0 then
    Exit(Fail('Aguarde a controladora concluir os comandos pendentes'));
  TGCodeAnalyzer.Analyze(AFramingLines,B);
  if not CheckTravelBounds(B,Reason) then Exit(Fail(Reason));

  FFramingCompleted := False;
  FFramingActive := True;
  FMachine.ResetControllerError;
  FFinishing := False;
  FHold := 0;
  FLines.Assign(AFramingLines);
  FIndex := 0;
  FErrorBase := FMachine.ErrorCount;
  FAlarmBase := FMachine.AlarmCount;
  FLastError := '';
  FState := ssRunning;
  if Assigned(FOnLog) then FOnLog('Iniciando contorno (framing)...');
  FeedJob;
  Result := FState in [ssRunning, ssIdle, ssDone];
end;

function TSimulationSession.ValidateProgram(out Reason: string): Boolean;
begin
  Reason:='';Result:=True;
  if FProtocolKind=pkGRBL then Result:=CheckProgramCompatibility(FOriginalLines,'GRBL',Reason)
  else Result:=CheckProgramCompatibility(FOriginalLines,'Marlin',Reason);
  if Result then Result:=CheckControllerLines(FOriginalLines,Reason);
  if Result then Result:=CheckTravelBounds(FBounds,Reason);
  if Result and (FMachineKind=mtPrinter3D) and (FProtocolKind=pkMarlin) then begin
    Result:=AuditPrintProgram(FOriginalLines,FMaxPrintHotend,FMaxPrintBed,Reason);
    if Result and FBounds.HasMotion and
      (((FEnvelopeX>0) and ((FBounds.MinX < -0.001) or (FBounds.MaxX>FEnvelopeX+0.001))) or
       ((FEnvelopeY>0) and ((FBounds.MinY < -0.001) or (FBounds.MaxY>FEnvelopeY+0.001))) or
       ((FEnvelopeZ>0) and ((FBounds.MinZ < -0.001) or (FBounds.MaxZ>FEnvelopeZ+0.001)))) then begin
      Reason:='Trajetoria fora do volume da impressora selecionada';Result:=False;
    end;
  end;
end;

function TSimulationSession.Start: Boolean;
var Transformed: TStringList; I: Integer; Reason, StopText: string; Flip, Limited: Boolean; ActualBounds:TGCodeBounds;
begin
  if FJoystickMotion then Exit(Fail('Solte o joystick e aguarde o movimento terminar'));
  if not Connected then Exit(Fail('Machine disconnected'));
  if not ControllerReady then Exit(Fail('Aguarde a resposta e inicializacao da controladora'));
  if FLoadedLines.Count = 0 then Exit(Fail('No program loaded'));
  if FState in [ssRunning, ssPaused] then Exit(Fail('Program is already running'));
  { Inspect the entire source before ANY motion, air assist or other output.
    Keep original file line numbers and recheck after each reconnection. }
  if not ValidateProgram(Reason) then begin
    Diag('Programa bloqueado: '+Reason);Exit(Fail(Reason));
  end;
  { O perfil sem sensores tambem vale para arquivos, nao so para o console.
    Valida antes de transmitir qualquer linha, inclusive M3 e movimentos. }
  if (FProtocolKind = pkGRBL) and not FPhysicalHomingAllowed then
    for I := 0 to FLoadedLines.Count - 1 do
      if AnsiStartsStr('$H', UpperCase(TGCodeStreamer.CleanLine(FLoadedLines[I]))) then
        Exit(Fail(Format('Comando %d ($H): homing fisico desativado neste perfil. ' +
          'Remova $H e defina a origem da peca manualmente.', [I + 1])));
  if FMachine.GetState in [msAlarm, msError] then
    Exit(Fail('Machine in alarm: unlock or home before starting'));
  if FMachine.PendingLines > 0 then
    Exit(Fail('Aguarde a controladora concluir os comandos pendentes'));

  { repetir o programa inteiro por passada pediria a troca de face varias vezes }
  if (FMachineKind = mtLaser) and (FLaserSettings.PassCount > 1) then
    for I := 0 to FLoadedLines.Count - 1 do
      if IsProgramStop(FLoadedLines[I], StopText, Flip) and Flip then
        Exit(Fail('Programa de duas faces: use 1 passada na aba Laser. As passadas ja estao no arquivo do LaserPCB.'));

  ResetFraming;
  FFinishing := False;
  FHold := 0; FToolCode := ''; FToolS := ''; FHeldByMachine := False;
  FLastTempQuery := GetTickCount64;
  FMachine.ResetControllerError;
  if FMachineKind = mtLaser then
  begin
    Transformed := TransformGCodeForLaser(FLoadedLines, FLaserSettings, Limited);
    try
      TGCodeAnalyzer.Analyze(Transformed,ActualBounds);
      if not CheckTravelBounds(ActualBounds,Reason) then Exit(Fail(Reason));
      FLines.Assign(Transformed);
      if Limited then Diag(Format('Potência do arquivo limitada a %.0f%% (S%d).',
        [LaserPowerLimitS(FLaserSettings) * 100 / Max(1, FLaserSettings.MaxS), LaserPowerLimitS(FLaserSettings)], InvariantFS));
    finally
      Transformed.Free;
    end;
    { Air assist is already part of the transformed job. }
  end
  else
    FLines.Assign(FLoadedLines);

  FIndex := 0;
  FErrorBase := FMachine.ErrorCount;
  FAlarmBase := FMachine.AlarmCount;
  FLastError := '';
  FState := ssRunning;
  Trace('START',ExtractFileName(FFileName));
  for I:=0 to FOriginalLines.Count-1 do
    if (Pos('; MS-PRINTER:',FOriginalLines[I])=1) or (Pos('; MS-MATERIAL:',FOriginalLines[I])=1) then
      Trace('PROFILE',FOriginalLines[I]);
  FeedJob;
  Result := FState in [ssRunning, ssDone];
end;

{ Falha durante o trabalho. Regra do projeto:
  - alarme ou reinicio da controladora: nada e enviado (ela ja parou; um reset
    impediria Desbloquear e perderia a posicao);
  - laser: parada imediata;
  - router: a fila e descartada e o operador avisado, sem reset no meio do
    movimento. O spindle continua girando ate Parar ou Desconectar;
  - impressora: aquecedores e ventilador desligados. }
procedure TSimulationSession.AbortFault(const Reason:string);
var OK:Boolean;
begin
  FState:=ssError; FLastError:=Reason; FHold:=0; FJoystickMotion:=False;
  FFinishing:=False; FHeldByMachine:=False; ResetFraming;
  if Assigned(FMachine) then begin
    FMachine.ClearQueue;
    if Connected and (FMachine.GetState<>msAlarm) and
      (Pos('reiniciou',FMachine.FirstControllerError)=0) then
      case FMachineKind of
        mtLaser:
          begin
            OK:=FMachine.Stop;
            if OK then FLastError:=FLastError+'; parada solicitada, estado fisico nao confirmado'
            else FLastError:=FLastError+'; falha ao solicitar parada';
          end;
        mtPrinter3D:
          begin
            OK:=FMachine.SafeOff;
            if OK then FLastError:=FLastError+'; desligamento dos aquecedores solicitado'
            else FLastError:=FLastError+'; falha ao desligar os aquecedores';
          end;
      else
        FLastError:=FLastError+'; envio interrompido, use Parar para desligar o spindle';
      end;
  end;
  Trace('ERROR',FLastError);
end;

procedure TSimulationSession.CheckFirmwareFaults;
var Reason:string;
begin
  if not (FState in [ssRunning, ssPaused]) or not Assigned(FMachine) then Exit;
  if FMachine.AlarmCount <> FAlarmBase then
  begin
    AbortFault('Alarme da controladora: ' + FMachine.LastError);
  end
  else if FMachine.ErrorCount <> FErrorBase then
  begin
    Reason := 'Erro da controladora: ' + FMachine.LastError;
    if FMachine.FirstControllerError<>'' then
      Reason:='Erro da controladora: '+FMachine.FirstControllerError;
    AbortFault(Reason);
  end
  { Pausa feita na propria maquina (botao, porta, troca): a sessao acompanha,
    senao Retomar ficaria desabilitado. }
  else if (FState = ssRunning) and (FMachine.GetState = msPaused) then
  begin
    FState := ssPaused; FHeldByMachine := True;
    Diag('A controladora entrou em pausa (Hold, porta ou troca). Use Retomar para continuar.');
  end
  else if (FState = ssPaused) and FHeldByMachine and (FHold = 0) and
    (FMachine.GetState in [msIdle, msRunning]) then
  begin
    FState := ssRunning; FHeldByMachine := False;
    Diag('A controladora saiu da pausa.');
  end;
end;

function TSimulationSession.GetToolRestarts: Boolean;
begin
  Result := GetWaitingOperator and (FToolCode <> '');
end;

function TSimulationSession.GetWaitingOperator: Boolean;
begin
  Result := (FHold = 2) and (FState = ssPaused);
end;

{ Guarda o ultimo M3/M4 e S enviados, para religar igual depois da parada.
  S de temperatura, ventilador ou espera (M104, M106, G4...) nao e rotacao. }
procedure TSimulationSession.NoteTool(const Line: string);
var U, S, Code: string; I, J, M: Integer; Other: Boolean;
begin
  U := UpperCase(TGCodeStreamer.CleanLine(Line));
  if (U = '') or (U[1] = '$') then Exit;
  Code := FToolCode; S := ''; Other := False;
  I := 1;
  while I <= Length(U) do
  begin
    J := I + 1;
    while (J <= Length(U)) and (U[J] in ['0'..'9', '.', ' ']) do Inc(J);
    M := StrToIntDef(Trim(Copy(U, I + 1, J - I - 1)), -1);
    if U[I] = 'M' then
      case M of
        3: Code := 'M3';
        4: Code := 'M4';
        2, 5, 30: Code := '';
        6, 7, 8, 9: ;
      else
        Other := True;
      end
    else if (U[I] = 'G') and (M = 4) then Other := True
    else if U[I] = 'S' then S := Trim(Copy(U, I + 1, J - I - 1));
    I := J;
  end;
  FToolCode := Code;
  if (S <> '') and not Other then FToolS := S;
end;

{ M0: nada mais e enviado. O M5 do GRBL so recebe "ok" depois que os movimentos
  pendentes terminam; no Marlin o M400 faz essa espera. Na router tambem: o
  operador vai por a mao na peca ou na broca. }
procedure TSimulationSession.BeginHold;
var Commands: string;
begin
  FHold := 1;
  Commands := 'M5';
  if FProtocolKind = pkMarlin then Commands := 'M400' + LineEnding + Commands;
  if (FMachineKind = mtLaser) and FLaserSettings.AirAssist and (Trim(FLaserSettings.AirAssistOffCmd) <> '') then
    Commands := Commands + LineEnding + Trim(FLaserSettings.AirAssistOffCmd);
  if not FMachine.SendGCode(Commands) then
  begin
    AbortFault('Falha ao parar no M0: ' + FMachine.LastError);
  end;
end;

procedure TSimulationSession.FeedJob;
var FinishCommands, L: string;
begin
  CheckFirmwareFaults;
  if FState <> ssRunning then Exit;
  if FHold = 1 then
  begin
    if FMachine.PendingLines > 0 then Exit;
    FHold := 2;
    Inc(FHoldSerial);
    FState := ssPaused;
    Trace('HOLD', FHoldText);
    if FHoldFlip then Diag('Programa parado, laser desligado. Troque a face da placa e confirme para continuar.')
    else Diag('Programa parado (M0). ' + FHoldText);
    Exit;
  end;
  while (FIndex < FLines.Count) and (FMachine.QueuedLines < JobLookahead) do
  begin
    CheckFirmwareFaults;
    if FState<>ssRunning then Exit;
    { impressora 3D: o proprio Marlin trata o M0 na tela dela }
    if (FMachineKind in [mtLaser, mtRouter]) and SplitProgramStop(FLines[FIndex], L, FHoldText, FHoldFlip) then
    begin
      { "G0 Z10 M0": sobe e depois para }
      if L <> '' then
      begin
        NoteTool(L);
        if not FMachine.SendGCode(L) then
        begin
          AbortFault(Format('Linha %d recusada: %s', [FIndex + 1, FMachine.LastError]));
          Exit;
        end;
      end;
      Inc(FIndex);
      BeginHold;
      if (FState = ssRunning) and (FMachine.PendingLines = 0) then FeedJob;
      Exit;
    end;
    L := ControllerLine(FLines[FIndex]);
    if Trim(L) = '' then begin Inc(FIndex); Continue; end;
    NoteTool(L);
    if not FMachine.SendGCode(L) then
    begin
      AbortFault(Format('Linha %d recusada: %s', [FIndex + 1, FMachine.LastError]));
      Exit;
    end;
    Inc(FIndex);
    CheckFirmwareFaults;
    if FState<>ssRunning then Exit;
  end;
  { Com linhas sempre pendentes o M105 periodico nunca sairia durante a
    impressao: entra na fila do trabalho de tempos em tempos. }
  if (FMachineKind = mtPrinter3D) and (FProtocolKind = pkMarlin) and (FIndex < FLines.Count) and
    (GetTickCount64 - FLastTempQuery >= 5000) then
  begin
    FLastTempQuery := GetTickCount64;
    FMachine.QueryTemperatures;
  end;
  CheckFirmwareFaults;
  if (FState = ssRunning) and (FIndex >= FLines.Count) and (FMachine.PendingLines = 0) then
  begin
    if FFramingActive then
    begin
      { A recepcao de G1 nao garante que o movimento terminou.
        A barreira aguarda o planner; M5 desliga a ferramenta. }
      if not FFinishing then begin
        FFinishing:=True;
        if FProtocolKind=pkGRBL then FinishCommands:='M5'+LineEnding+'G4 P0'
        else FinishCommands:='M5'+LineEnding+'M400';
        if not FMachine.SendGCode(FinishCommands) then begin
          AbortFault('Falha na barreira do contorno: '+FMachine.LastError); Exit;
        end;
        CheckFirmwareFaults;
        if (FState<>ssRunning) or (FMachine.PendingLines>0) then Exit;
      end;
      FLines.Assign(FLoadedLines);
      FIndex := 0;
      FFramingActive := False; FFramingCompleted:=True;
      FFinishing:=False; FState := ssIdle;
      if Assigned(FOnLog) then FOnLog('Contorno (framing) concluido.');
    end
    else
    begin
      if not FFinishing and ((FMachineKind in [mtRouter, mtLaser]) or
        ((FMachineKind = mtPrinter3D) and (FProtocolKind = pkMarlin))) then
      begin
        { M5 fica depois dos movimentos; no GRBL, sincroniza com o planner.
          EOF sozinho nao desliga o spindle. Nao concluir antes do "ok". }
        if (FMachineKind = mtPrinter3D) and (FProtocolKind = pkMarlin) then
          FinishCommands := 'M400'
        else FinishCommands := 'M5';
        if (FMachineKind = mtLaser) and FLaserSettings.AirAssist and
           (Trim(FLaserSettings.AirAssistOffCmd) <> '') then
          FinishCommands := FinishCommands + LineEnding + Trim(FLaserSettings.AirAssistOffCmd);
        FFinishing := True;
        if not FMachine.SendGCode(FinishCommands) then
        begin
          AbortFault('Falha no desligamento ao encerrar o programa: ' + FMachine.LastError);
          Exit;
        end;
        CheckFirmwareFaults;
        if (FState <> ssRunning) or (FMachine.PendingLines > 0) then Exit;
      end;
      FState := ssDone;
      Trace('DONE','Comandos confirmados; barreira final concluida');
    end;
  end;
end;

procedure TSimulationSession.Poll;
var Now64: QWord;
begin
  if not Assigned(FTransport) or FLinkLost then Exit;
  FTransport.Poll;
  FMachine.CheckCommunicationTimeout(GetTickCount64);
  CheckFirmwareFaults;
  if not FTransport.IsConnected then begin
    if FTransportObject is TChatGPTSerialTransport then begin
      FLastError := TChatGPTSerialTransport(FTransportObject).LastError;
      if FLastError <> '' then Diag(FLastError);
    end;
    if FState = ssDisconnected then Exit;
    FLinkLost := True;   { avisa uma vez; Conectar recomeca }
    FMachine.ClearQueue; ResetFraming;
    if FLastError = '' then FLastError := 'Conexao perdida; verifique a maquina antes de reiniciar';
    FState := ssError; Exit;
  end;
  CheckControllerSilence(GetTickCount64);
  { GRBL: '?' e de tempo real e nao ocupa o buffer. }
  if (FProtocolKind = pkGRBL) and Connected then
  begin
    Now64 := GetTickCount64;
    if FRequireGrblReply and (Now64 < FConnectedAt + 2000) then Exit;
    if FRequireGrblReply and not FGrblProbeLogged then begin
      FGrblProbeLogged := True;
      Diag('GRBL TX ? (consulta de estado, sem movimento).');
    end;
    if Now64 - FLastPoll >= StatusPollMS then
    begin
      FLastPoll := Now64;
      FMachine.Status;
      if FRequireGrblReply and ControllerReady and not FGrblInfoRequested and
         (FMachine.PendingLines=0) and (FMachine.GetState=msIdle) then
      begin
        FGrblInfoRequested:=True;
        if TGRBLProtocol(FProtocol).Parser.Version='' then FMachine.SendGCode('$I');
        { so leitura: $32 diz se a pausa (!) apaga o laser }
        if FMachineKind=mtLaser then FMachine.SendGCode('$$');
      end;
    end;
  end;

  { Marlin: diversas placas Arduino/RAMPS/Creality reiniciam quando a porta
    serial e aberta. Nao envie G-code durante esse boot. Depois da janela de
    inicializacao, faz uma identificacao M115 fora da fila e passa a consultar
    temperaturas somente quando nao ha outro comando pendente. }
  if (FMachineKind = mtPrinter3D) and (FProtocolKind = pkMarlin) and
     Connected and Assigned(FMachine) then
  begin
    Now64 := GetTickCount64;
    if not ControllerReady then Exit;

    if not FMarlinHandshakeSent then
    begin
      FMarlinHandshakeSent := FMachine.SendGCode('M115');
      FLastTempQuery := Now64;
      Exit;
    end;

    if (Now64 - FLastTempQuery >= 1000) and (FMachine.PendingLines = 0) then
    begin
      FLastTempQuery := Now64;
      FMachine.QueryTemperatures;
    end;
  end;
end;

procedure TSimulationSession.Tick;
begin
  if not (FState in [ssRunning, ssPaused]) then Exit;
  if not Connected then
  begin
    FState := ssError; ResetFraming;
    FLastError := 'Connection lost while program was running';
    Exit;
  end;
  FMachine.CheckCommunicationTimeout(GetTickCount64);
  if FState = ssRunning then FeedJob else CheckFirmwareFaults;
end;

function TSimulationSession.GetPauseStopsJob: Boolean;
begin
  Result := (FMachineKind = mtLaser) and not ((FProtocol is TGRBLProtocol) and
    (TGRBLProtocol(FProtocol).Parser.Compatibility = gcModern) and
    (TGRBLProtocol(FProtocol).Parser.LaserMode = 1));
end;

function TSimulationSession.Pause: Boolean;
begin
  if not (Connected and (FState = ssRunning)) then Exit(Fail('Nada em execucao'));
  { Com $32=1 o GRBL 1.1 apaga o laser no feed hold (DISABLE_LASER_DURING_HOLD,
    ligado de fabrica) e a pausa e retomavel. Sem essa confirmacao, um M5 ficaria
    preso na fila congelada com o feixe parado e aceso: o trabalho e interrompido. }
  if GetPauseStopsJob then begin
    Result:=Stop;
    if Result then Diag('Pausa do laser: trabalho interrompido; reinicio exige nova acao do operador.');
    Exit;
  end;
  Result := FMachine.Pause;
  if Result then begin FState := ssPaused; FHeldByMachine := False; end
  else FLastError := FMachine.LastError;
end;

function TSimulationSession.Resume: Boolean;
begin
  if not (Connected and (FState = ssPaused)) then Exit(Fail('Program is not paused'));
  if FHold = 2 then
  begin
    if FMachine.GetState in [msAlarm, msError] then Exit(Fail('Maquina em alarme: pare o programa e verifique'));
    Result := True;
    if (FMachineKind = mtLaser) and FLaserSettings.AirAssist and (Trim(FLaserSettings.AirAssistOnCmd) <> '') then
      Result := FMachine.SendGCode(Trim(FLaserSettings.AirAssistOnCmd));
    { M4 parado nao emite; M3 volta exatamente como o programa deixou }
    if Result and (FToolCode <> '') then
    begin
      if FToolS <> '' then Result := FMachine.SendGCode(FToolCode + ' S' + FToolS)
      else Result := FMachine.SendGCode(FToolCode);
      { spindle: tempo de subir a rotacao antes de voltar ao corte }
      if Result and (FMachineKind = mtRouter) then
        Result := FMachine.SendGCode(IfThen(FProtocolKind = pkMarlin, 'G4 S3', 'G4 P3'));
    end;
    if not Result then begin FLastError := FMachine.LastError; Exit; end;
    Trace('RESUME', FHoldText);
    FHold := 0;
    FState := ssRunning;
    FeedJob;
    Exit;
  end;
  Result := FMachine.Resume;
  if Result then
  begin
    if (FMachineKind = mtLaser) and Assigned(FMachine) then
    begin
      if FLaserSettings.AirAssist and (Trim(FLaserSettings.AirAssistOnCmd) <> '') then
        FMachine.SendGCode(Trim(FLaserSettings.AirAssistOnCmd));
    end;
    FState := ssRunning; FHeldByMachine := False;
  end
  else FLastError := FMachine.LastError;
end;

function TSimulationSession.Stop: Boolean;
begin
  if not Connected then Exit(Fail('Machine disconnected'));
  FJoystickMotion:=False;
  FHold := 0; FHeldByMachine := False;
  Result := FMachine.Stop;
  { no GRBL o reset ja desliga o ar; no Marlin vai depois do M5 }
  if Result and (FProtocolKind = pkMarlin) and (FMachineKind = mtLaser) and
    FLaserSettings.AirAssist and (Trim(FLaserSettings.AirAssistOffCmd) <> '') then
    FMachine.SendGCode(Trim(FLaserSettings.AirAssistOffCmd));
  ResetFraming;
  { GRBL is waiting for its reset banner. Do not enqueue commands that
    would be refused. Stop means request sent, not verified hardware state. }
  if Result then begin
    FState := ssStopped;
    Diag('Parada solicitada; aguarde a confirmacao da controladora.');
  end
  else
  begin
    FState := ssError;
    FLastError := FMachine.LastError;
  end;
end;

function TSimulationSession.GetHomePosition: TMachinePosition;
begin
  if Assigned(FMachine) then Result := FMachine.GetHomePosition else Result := EmptyPosition;
end;

function TSimulationSession.GetHomePositionSet: Boolean;
begin
  if Assigned(FMachine) then Result := FMachine.IsHomePositionSet else Result := False;
end;

function TSimulationSession.SetHome(out AHomePos: TMachinePosition): Boolean;
begin
  if FJoystickMotion then Exit(Fail('Solte o joystick e aguarde o movimento terminar'));
  AHomePos := EmptyPosition;
  if FRequireGrblReply and not ControllerReady then
    Exit(Fail('Aguarde a resposta GRBL antes de enviar comandos.'));
  if not Connected or (FState in [ssRunning, ssPaused]) then Exit(Fail('Unavailable while program is running'));
  Result := FMachine.SetHome(AHomePos);
  if not Result then FLastError := FMachine.LastError;
end;

function TSimulationSession.PhysicalHoming: Boolean;
begin
  if FJoystickMotion then Exit(Fail('Solte o joystick e aguarde o movimento terminar'));
  if not FPhysicalHomingAllowed then
    Exit(Fail('Este perfil nao possui homing fisico. Defina a origem manualmente.'));
  if FRequireGrblReply and not ControllerReady then
    Exit(Fail('Aguarde a resposta GRBL antes de enviar comandos.'));
  if not Connected or (FState in [ssRunning, ssPaused]) then Exit(Fail('Unavailable while program is running'));
  Result := FMachine.PhysicalHoming;
  if Result then RequestPositionAfterMotion
  else FLastError := FMachine.LastError;
end;

function TSimulationSession.Home(AFeed: Double = 0): Boolean;
begin
  if FJoystickMotion then Exit(Fail('Solte o joystick e aguarde o movimento terminar'));
  if not FPhysicalHomingAllowed and not HomePositionSet then
    Exit(Fail('Defina uma referencia manual antes de retornar a ela.'));
  if FRequireGrblReply and not ControllerReady then
    Exit(Fail('Aguarde a resposta GRBL antes de enviar comandos.'));
  if not Connected or (FState in [ssRunning, ssPaused]) then Exit(Fail('Unavailable while program is running'));
  Result := FMachine.Home(AFeed);
  if Result then RequestPositionAfterMotion
  else FLastError := FMachine.LastError;
end;

function TSimulationSession.SetFeedRate(AFeed: Double): Boolean;
begin
  if FJoystickMotion then Exit(Fail('Solte o joystick e aguarde o movimento terminar'));
  if FRequireGrblReply and not ControllerReady then
    Exit(Fail('Aguarde a resposta GRBL antes de enviar comandos.'));
  if not Connected or (FState in [ssRunning, ssPaused]) then Exit(Fail('Unavailable while program is running'));
  Result := FMachine.SetFeedRate(AFeed);
  if not Result then FLastError := FMachine.LastError;
end;

function TSimulationSession.Zero: Boolean;
begin
  if FJoystickMotion then Exit(Fail('Solte o joystick e aguarde o movimento terminar'));
  if FRequireGrblReply and not ControllerReady then
    Exit(Fail('Aguarde a resposta GRBL antes de enviar comandos.'));
  if not Connected or (FState in [ssRunning, ssPaused]) then Exit(Fail('Unavailable while program is running'));
  if Assigned(FMachine) and (FMachine.GetMachineType = mtPrinter3D) then
    Exit(Fail('Referenciamento de zero indisponivel para impressora 3D'));
  Result := FMachine.Zero;
  if not Result then FLastError := FMachine.LastError;
end;

function TSimulationSession.Status: Boolean;
begin
  Result := Connected and FMachine.Status;
  if not Result then FLastError := 'Failed to query machine state';
end;

function TSimulationSession.Unlock: Boolean;
begin
  if FRequireGrblReply and not ControllerReady then
    Exit(Fail('Aguarde a resposta GRBL antes de enviar comandos.'));
  if not Connected or (FState in [ssRunning, ssPaused]) then Exit(Fail('Unavailable while program is running'));
  Result := FMachine.Unlock;
  if Result then
  begin
    if FState = ssError then FState := ssIdle;
  end
  else FLastError := FMachine.LastError;
end;

function TSimulationSession.SupportsAxis(Axis: TAxis): Boolean;
begin
  Result := Connected;
  if Result then Result := Axis in FMachine.GetCapabilities.Axes;
end;

function TSimulationSession.Jog(Axis: TAxis; Distance, Feed: Double): Boolean;
begin
  if FJoystickMotion then Exit(Fail('Solte o joystick e aguarde o movimento terminar'));
  if not ControllerReady then Exit(Fail('Aguarde a resposta e inicializacao da controladora'));
  if not SupportsAxis(Axis) then Exit(Fail('Eixo indisponivel'));
  if FState in [ssRunning, ssPaused] then Exit(Fail('Unavailable while program is running'));
  if not ((Abs(Distance) > 0) and (Abs(Distance) <= 100) and (Feed >= 1) and (Feed <= 10000)) then
    Exit(Fail('Passo ou avanco fora dos limites (0-100 mm, 1-10000 mm/min)'));
  if (FProtocol is TGRBLProtocol) and
     (TGRBLProtocol(FProtocol).Parser.Compatibility=gcLegacy) and
     not RefreshLegacyModalState then Exit(False);
  Result := FMachine.Jog(Axis, Distance, Feed);
  if Result then RequestPositionAfterMotion
  else FLastError := FMachine.LastError;
end;

function TSimulationSession.JoystickAvailable: Boolean;
begin
  Result:=ControllerReady and not FJoystickFault and not (FState in [ssRunning,ssPaused,ssError]);
  if Result then Result:=not (FMachine.GetState in [msAlarm,msError,msPaused,msConnecting,msDisconnected]);
  if Result and (FProtocol is TGRBLProtocol) then
    Result:=TGRBLProtocol(FProtocol).Parser.Compatibility<>gcLegacy;
  { A busy machine can only continue a jog that this input path owns. }
  if Result and not FJoystickMotion then Result:=(FMachine.GetState=msIdle) and (FMachine.PendingLines=0);
end;

function TSimulationSession.JoystickReady: Boolean;
begin
  if FJoystickMotion and (FProtocolKind=pkMarlin) and
     (FMachine.PendingLines=0) then FJoystickMotion:=False;
  Result:=JoystickAvailable and not FJoystickMotion;
end;

function TSimulationSession.JoystickJog(X,Y,Z,Feed: Double): Boolean;
begin
  if not JoystickReady then Exit(Fail('Joystick: aguarde a controladora ociosa'));
  FJoystickSentAt:=GetTickCount64;
  FJoystickErrorBase:=FMachine.ErrorCount; FJoystickAlarmBase:=FMachine.AlarmCount;
  FJoystickCancelSent:=False;
  FJoystickMotion:=True;
  Result:=FMachine.JogVector(X,Y,Z,Feed,FProtocolKind=pkMarlin);
  if not Result then begin FJoystickMotion:=False; FLastError:=FMachine.LastError; end;
end;

procedure TSimulationSession.CancelJoystick;
begin
  if not FJoystickMotion or not Connected or (FState in [ssRunning,ssPaused]) then Exit;
  { Marlin finishes its one bounded pulse (M400); do not send M410, which can
    lose position, or discard the G90 restore still waiting for its ack. }
  if (FProtocolKind=pkGRBL) and not FJoystickCancelSent then
  begin
    FJoystickSentAt:=GetTickCount64;
    FJoystickCancelSent:=FMachine.CancelJoystickJog;
    if not FJoystickCancelSent then
    begin
      FJoystickFault:=True;
      Diag('Falha ao cancelar jog: '+FMachine.LastError);
    end;
  end;
end;

function TSimulationSession.RouterSpindleReady(Enable: Boolean): Boolean;
begin
  Result:=Connected and (FMachineKind=mtRouter) and (FProtocolKind=pkGRBL) and
    ControllerReady and not (FState in [ssRunning,ssPaused]);
  if not Result then Exit;
  if Enable then
    Result:=not FJoystickMotion and not FJoystickFault and (FState<>ssError) and
      (FMachine.GetState=msIdle) and (FMachine.PendingLines=0)
  else
    Result:=FJoystickMotion or ((FMachine.PendingLines=0) and
      (FMachine.GetState in [msIdle,msAlarm,msError]));
end;

function TSimulationSession.RouterSpindleOn(RPM: Integer): Boolean;
begin
  if not RouterSpindleReady(True) then
    Exit(Fail('Ligar spindle requer router GRBL conectada, pronta e parada, sem programa em execucao'));
  if (RPM<1) or (RPM>100000) then Exit(Fail('Rotacao do spindle fora do intervalo 1..100000'));
  if (FRouterSpindleMaxRPM>0) and (RPM>FRouterSpindleMaxRPM) then
    Exit(Fail(Format('Rotacao excede o maximo do perfil da router (%d RPM)',[FRouterSpindleMaxRPM])));
  Result:=FMachine.SendGCode(Format('M3 S%d',[RPM]));
  if not Result then FLastError:=FMachine.LastError;
end;

function TSimulationSession.RouterSpindleOff: Boolean;
begin
  if not RouterSpindleReady(False) then
    Exit(Fail('Desligar spindle requer router GRBL conectada, em operacao manual; aguarde comandos pendentes'));
  { Cancel this input's jog before queuing M5; keep firmware acknowledgements
    and the cancellation barrier in order. Never alter a running program. }
  if FJoystickMotion then
  begin
    CancelJoystick;
    if not FJoystickCancelSent then
      Exit(Fail('Nao foi possivel sincronizar o cancelamento do jog; comando de spindle nao enviado'));
  end;
  Result:=FMachine.SendGCode('M5');
  if not Result then FLastError:=FMachine.LastError;
end;

function TSimulationSession.LiftTo(Z, Feed: Double): Boolean;
begin
  if FJoystickMotion then Exit(Fail('Solte o joystick e aguarde o movimento terminar'));
  if not Connected then Exit(Fail('Máquina desconectada'));
  if not ControllerReady then Exit(Fail('Aguarde a inicialização da controladora'));
  if FState in [ssRunning,ssPaused] then Exit(Fail('Aguarde o programa terminar'));
  if not ((Feed>=1) and (Feed<=10000)) then Exit(Fail('Avanço fora dos limites'));
  Result:=FMachine.LiftTo(Z,Feed);
  if Result then RequestPositionAfterMotion else FLastError:=FMachine.LastError;
end;

function TSimulationSession.MoveTo(X, Y, Z, Feed: Double; ControlledFeed: Boolean): Boolean;
begin
  if FJoystickMotion then Exit(Fail('Solte o joystick e aguarde o movimento terminar'));
  if not Connected then Exit(Fail('Maquina desconectada'));
  if not ControllerReady then Exit(Fail('Aguarde a resposta e inicializacao da controladora'));
  if FState in [ssRunning, ssPaused] then Exit(Fail('Unavailable while program is running'));
  if not ((Feed >= 1) and (Feed <= 10000)) then
    Exit(Fail('Avanco fora dos limites (1-10000 mm/min)'));
  Result := FMachine.MoveTo(X, Y, Z, Feed, ControlledFeed);
  if Result then RequestPositionAfterMotion
  else FLastError := FMachine.LastError;
end;

function TSimulationSession.Send(const Line: string): Boolean;
begin
  if FJoystickMotion then Exit(Fail('Solte o joystick e aguarde o movimento terminar'));
  if not FPhysicalHomingAllowed and AnsiStartsStr('$H', UpperCase(TGCodeStreamer.CleanLine(Line))) then
    Exit(Fail('Este perfil nao possui homing fisico.'));
  if not Connected or (FState in [ssRunning, ssPaused]) then Exit(Fail('Unavailable while program is running'));
  if not ControllerReady then Exit(Fail('Aguarde a resposta e inicializacao da controladora'));
  if (Trim(Line) = '') or (Pos(#10, Line) > 0) or (Pos(#13, Line) > 0) then
    Exit(Fail('Informe um unico comando'));
  Result := FMachine.SendGCode(Line);
  if not Result then FLastError := FMachine.LastError;
end;

function TSimulationSession.ProgramLines: TStrings;
begin
  Result := FOriginalLines;
end;

function TSimulationSession.ProgramText: string;
begin
  Result := FOriginalLines.Text;
end;

function TSimulationSession.GetTemperatures: TPrinterTemperatures;
begin
  if Assigned(FMachine) then Result := FMachine.GetTemperatures
  else Result := EmptyTemperatures;
end;

function TSimulationSession.QueryTemperatures: Boolean;
begin
  if not ControllerReady then Exit(False);
  if Assigned(FMachine) then Result := FMachine.QueryTemperatures
  else Result := False;
end;

function TSimulationSession.SetHotendTemperature(ATemp: Double): Boolean;
begin
  if not ControllerReady then Exit(Fail('Aguarde a resposta e inicializacao da controladora'));
  if Assigned(FMachine) then Result := FMachine.SetHotendTemperature(ATemp)
  else Result := False;
  if not Result and Assigned(FMachine) then FLastError := FMachine.LastError;
end;

function TSimulationSession.SetBedTemperature(ATemp: Double): Boolean;
begin
  if not ControllerReady then Exit(Fail('Aguarde a resposta e inicializacao da controladora'));
  if Assigned(FMachine) then Result := FMachine.SetBedTemperature(ATemp)
  else Result := False;
  if not Result and Assigned(FMachine) then FLastError := FMachine.LastError;
end;

end.
