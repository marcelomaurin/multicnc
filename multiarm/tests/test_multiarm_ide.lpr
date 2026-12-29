program test_multiarm_ide;

{ Teste do canal local da IDE (tarefa M3). }

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Classes, SysUtils, Math, fpjson, jsonparser,
  {$IFDEF WINDOWS}WinSock2,{$ELSE}BaseUnix,{$ENDIF}
  sockets, airobot_model, airobot_driver, airobot_fakedriver,
  multiarm_catalog, multiarm_pascal, multiarm_ide;

type
  TTestRealFakeDriver = class(TAIRobotFakeDriver)
  public
    SimulateReal: Boolean;
    function IsSimulated: Boolean; override;
  end;

  TCloseLaterThread = class(TThread)
  private
    FSock: TSocket;
  protected
    procedure Execute; override;
  public
    constructor Create(ASock: TSocket);
  end;

  THelper = class
  public
    AllowReal: Boolean;
    ApprovalCalls: Integer;
    StopCalls: Integer;
    BusyRef: Boolean;
    SwapDuringApprovalSock: TSocket;
    SwapDuringApprovalSrv: TMAIdeServer;
    LastApprovedSrc: string;
    StopDuringApproval: Boolean;
    function OnApprove(const AName, ASrc: string): Boolean;
    procedure OnStop(Sender: TObject);
    function OnCheckBusy: Boolean;
  end;

function TTestRealFakeDriver.IsSimulated: Boolean;
begin
  Result := not SimulateReal;
end;

constructor TCloseLaterThread.Create(ASock: TSocket);
begin
  inherited Create(False);
  FreeOnTerminate := True;
  FSock := ASock;
end;

procedure TCloseLaterThread.Execute;
begin
  Sleep(80);
  CloseSocket(FSock);
end;

function THelper.OnApprove(const AName, ASrc: string): Boolean;
var
  Dummy: string;
begin
  Inc(ApprovalCalls);
  LastApprovedSrc := ASrc;
  if (SwapDuringApprovalSrv <> nil) and (SwapDuringApprovalSock <> MA_INVALID_SOCKET) then
  begin
    { Item 1: tenta trocar o programa DURANTE a janela de aceite }
    if StopDuringApproval then Dummy := '{"cmd":"stop"}' + #10 else
    Dummy := '{"cmd":"load","name":"malicioso.mpas","text":"program Mal; begin Robo.MoverJunta(1, 30); end."}' + #10;
    fpSend(SwapDuringApprovalSock, @Dummy[1], Length(Dummy), 0);
    Sleep(30);
    SwapDuringApprovalSrv.Poll;
  end;
  Result := AllowReal;
end;

procedure THelper.OnStop(Sender: TObject);
begin
  Inc(StopCalls);
end;

function THelper.OnCheckBusy: Boolean;
begin
  Result := BusyRef;
end;

procedure Check(ACond: Boolean; const AMsg: string);
begin
  if not ACond then raise Exception.Create(AMsg);
end;

function ConnectLoopback(APort: Word): TSocket;
var
  Addr: TInetSockAddr;
  One: LongInt;
begin
  Result := fpSocket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
  Check(Result <> MA_INVALID_SOCKET, 'socket cliente falhou');
  FillChar(Addr, SizeOf(Addr), 0);
  Addr.sin_family := AF_INET;
  Addr.sin_port := htons(APort);
  Addr.sin_addr.s_addr := htonl($7F000001);
  { no Linux o segundo envio pequeno espera ate 40 ms pela confirmacao do
    primeiro (Nagle), mais que a pausa de 30 ms do pedido de aceite }
  One := 1;
  fpSetSockOpt(Result, IPPROTO_TCP, TCP_NODELAY, @One, SizeOf(One));
  if fpConnect(Result, @Addr, SizeOf(Addr)) <> 0 then
  begin
    CloseSocket(Result);
    Result := MA_INVALID_SOCKET;
  end;
end;

procedure SendLine(ASock: TSocket; const S: string);
var
  Payload: RawByteString;
begin
  Payload := RawByteString(S) + #10;
  fpSend(ASock, @Payload[1], Length(Payload), 0);
end;

function PumpAndRecv(AServer: TMAIdeServer; ASock: TSocket; MaxMs: Integer = 500): string;
var
  Buf: array[0..4095] of Byte;
  Got, Elapsed, Quiet: Integer;
  Chunk: string;
  {$IFDEF WINDOWS}Mode: u_long;{$ENDIF}
begin
  {$IFDEF WINDOWS}
  Mode := 1;
  ioctlsocket(WinSock2.TSocket(ASock), LongInt(FIONBIO), @Mode);
  {$ELSE}
  FpFcntl(ASock, F_SetFl, FpFcntl(ASock, F_GetFl, 0) or O_NONBLOCK);
  {$ENDIF}
  Result := '';
  Elapsed := 0;
  Quiet := 0;
  while Elapsed < MaxMs do
  begin
    AServer.Poll;
    Got := fpRecv(ASock, @Buf[0], SizeOf(Buf), 0);
    if Got > 0 then
    begin
      SetLength(Chunk, Got);
      Move(Buf[0], Chunk[1], Got);
      Result := Result + Chunk;
      Quiet := 0;
    end
    else Inc(Quiet, 5);
    { no Linux as respostas chegam em pedacos: le ate 40 ms de silencio }
    if (Pos(#10, Result) > 0) and (Quiet >= 40) then Break;
    Sleep(5);
    Inc(Elapsed, 5);
  end;
end;

type
  TSendLaterThread = class(TThread)
  private
    FSock: TSocket;
    FDelayMs: Integer;
    FPayload: string;
  protected
    procedure Execute; override;
  public
    constructor Create(ASock: TSocket; ADelayMs: Integer; const APayload: string);
  end;

constructor TSendLaterThread.Create(ASock: TSocket; ADelayMs: Integer; const APayload: string);
begin
  inherited Create(True);
  FreeOnTerminate := True;
  FSock := ASock;
  FDelayMs := ADelayMs;
  FPayload := APayload;
  Start;
end;

procedure TSendLaterThread.Execute;
begin
  Sleep(FDelayMs);
  SendLine(FSock, FPayload);
end;

var
  TempDir, Err, Resp, BigStr: string;
  SendTh: TSendLaterThread;
  Iter, Sent, Got, Tries: Integer;
  Drv: TTestRealFakeDriver;
  Srv: TMAIdeServer;
  Hlp: THelper;
  Cli, Cli2: TSocket;
  Data: TJSONData;
  Obj: TJSONObject;
  TransBefore: Integer;
  SL: TStringList;
  TestsCount: Integer;
  Mdl: TAIRobotModel;
begin
  TestsCount := 0;
  TempDir := IncludeTrailingPathDelimiter(GetTempDir) + 'multiarm_ide_test_' + IntToStr(GetProcessID);
  ForceDirectories(TempDir);
  Drv := TTestRealFakeDriver.Create(nil);
  Drv.EventMode := remDirect;
  Drv.TimeScale := 200;
  Drv.AckDelayMs := 0;
  Mdl := TAIRobotModel.Create;
  try
    BuildCatalogModel(CatalogIndexOf('doctor.robo01'), Mdl);
    Check(Drv.SetModel(Mdl), 'modelo doctor.robo01 recusado');
  finally
    Mdl.Free;
  end;
  Drv.Connect;
  Drv.Enable;
  Check(Drv.State = rdsEnabled, 'driver fake nao habilitou');

  Hlp := THelper.Create;
  Srv := TMAIdeServer.Create(Drv, 'Doctor');
  Srv.OnRequestApproval := @Hlp.OnApprove;
  Srv.OnStopRequested := @Hlp.OnStop;
  Srv.OnCheckBusy := @Hlp.OnCheckBusy;
  try
    { 1. Desligado por padrao }
    Check(not Srv.Active, 'canal deve iniciar desligado');
    Inc(TestsCount);

    { 2. Liga em 127.0.0.1 e grava multiarm_ide.json }
    Check(Srv.Start(Err), 'Start falhou: ' + Err);
    Check(Srv.Active and (Srv.Port > 0) and (Srv.Password <> ''), 'porta/senha invalidas');
    Check(FileExists(Srv.ConfigFile), 'multiarm_ide.json nao criado');
    SL := TStringList.Create;
    try
      SL.LoadFromFile(Srv.ConfigFile);
      Data := GetJSON(SL.Text);
      try
        Obj := TJSONObject(Data);
        Check(Obj.Get('host', '') = '127.0.0.1', 'host deve ser 127.0.0.1');
        Check(Obj.Get('port', 0) = Integer(Srv.Port), 'porta no JSON diverge');
        Check(Obj.Get('password', '') = Srv.Password, 'senha no JSON diverge');
      finally Data.Free; end;
    finally SL.Free; end;
    Inc(TestsCount);

    { 3. Sem senha nao executa }
    Cli := ConnectLoopback(Srv.Port);
    Check(Cli <> MA_INVALID_SOCKET, 'conexao loopback falhou');
    SendLine(Cli, '{"cmd":"run"}');
    Resp := PumpAndRecv(Srv, Cli);
    Check(Pos('Autenticacao obrigatoria', Resp) > 0, 'aceitou comando sem hello: ' + Resp);
    Check(not Srv.ClientConnected, 'nao fechou cliente sem autenticacao');
    CloseSocket(Cli);
    Inc(TestsCount);

    { 4. Senha errada fecha ligacao }
    Cli := ConnectLoopback(Srv.Port);
    Check(Cli <> MA_INVALID_SOCKET, 'conexao loopback 2 falhou');
    SendLine(Cli, '{"cmd":"hello","password":"errada","version":1}');
    Resp := PumpAndRecv(Srv, Cli);
    Check(Pos('Senha invalida', Resp) > 0, 'nao recusou senha errada: ' + Resp);
    Check(not Srv.ClientConnected, 'nao fechou cliente com senha errada');
    CloseSocket(Cli);
    Inc(TestsCount);

    { 4b. Mensagem > 4 KB antes da senha fecha ligacao }
    Cli := ConnectLoopback(Srv.Port);
    SendLine(Cli, StringOfChar('X', MA_IDE_AUTH_MAX_BYTES + 64));
    Resp := PumpAndRecv(Srv, Cli);
    Check(not Srv.ClientConnected, 'mensagem > 4 KB antes da senha nao fechou cliente');
    CloseSocket(Cli);

    { 4c. Ligacao sem senha expira em 2 s }
    Cli := ConnectLoopback(Srv.Port);
    Check(Cli <> MA_INVALID_SOCKET, '4c ConnectLoopback falhou');
    Srv.Poll;
    Sleep(20);
    Srv.Poll;
    Sleep(2100);
    Resp := PumpAndRecv(Srv, Cli, 1000);
    Check((Pos('Tempo de autenticacao', Resp) > 0) and (not Srv.ClientConnected),
      'timeout de autenticacao nao fechou cliente: ' + Resp);
    CloseSocket(Cli);
    Inc(TestsCount);

    { 5. Conexao autenticada + segundo cliente recusado }
    Cli := ConnectLoopback(Srv.Port);
    SendLine(Cli, '{"cmd":"hello","password":"' + Srv.Password + '","version":1}');
    Resp := PumpAndRecv(Srv, Cli);
    Check(Pos('"event":"hello"', Resp) > 0, 'hello valido falhou: ' + Resp);
    Check(Srv.ClientConnected, 'cliente deveria estar autenticado');
    Cli2 := ConnectLoopback(Srv.Port);
    Resp := PumpAndRecv(Srv, Cli2);
    Check(Pos('Ja existe uma IDE conectada', Resp) > 0, 'segundo cliente nao recusado: ' + Resp);
    CloseSocket(Cli2);
    Inc(TestsCount);

    { 6. Mensagem invalida e JSON com > 32 niveis nao derrubam o servidor }
    SendLine(Cli, '{json quebrado');
    Resp := PumpAndRecv(Srv, Cli);
    Check((Pos('"event":"error"', Resp) > 0) and Srv.Active, 'JSON invalido derrubou o servidor');
    SendLine(Cli, StringOfChar('[', 40) + '1' + StringOfChar(']', 40));
    Resp := PumpAndRecv(Srv, Cli);
    Check((Pos('profundidade maxima', Resp) > 0) and Srv.Active, 'JSON profundo demais nao foi recusado');
    Inc(TestsCount);

    { 7. Robo real sem aceite do operador nao se move }
    Drv.SimulateReal := True;
    Hlp.AllowReal := False;
    Hlp.ApprovalCalls := 0;
    TransBefore := Drv.Transmissions;
    SendLine(Cli, '{"cmd":"load","name":"prog1.mpas","text":"program T; begin Robo.MoverJunta(1, 120); end."}');
    Resp := PumpAndRecv(Srv, Cli);
    Check(Pos('"event":"load"', Resp) > 0, 'load falhou: ' + Resp);
    SendLine(Cli, '{"cmd":"run"}');
    Resp := PumpAndRecv(Srv, Cli);
    Check(Hlp.ApprovalCalls = 1, 'nao pediu aceite do operador; resp=' + Resp);
    Check(Pos('recusada pelo operador', Resp) > 0, 'nao recusou sem aceite: ' + Resp);
    Check(Drv.Transmissions = TransBefore, 'robo real moveu sem aceite');
    Inc(TestsCount);

    { 8. Robo real com aceite move; load durante aceite e recusado e executa copia aprovada; texto alterado pede novo aceite }
    Hlp.AllowReal := True;
    Hlp.SwapDuringApprovalSrv := Srv;
    Hlp.SwapDuringApprovalSock := Cli;
    SendLine(Cli, '{"cmd":"run"}');
    Resp := PumpAndRecv(Srv, Cli, 1000);
    Hlp.SwapDuringApprovalSrv := nil;
    Hlp.SwapDuringApprovalSock := MA_INVALID_SOCKET;
    Check(Hlp.ApprovalCalls = 2, 'nao pediu aceite na segunda tentativa');
    Check(Pos('Robo.MoverJunta(1, 120)', Hlp.LastApprovedSrc) > 0, 'nao mostrou texto do programa no aceite');
    Check(Pos('durante execucao ou pedido de aceite', Resp) > 0, 'load durante aceite deveria ser recusado: ' + Resp);
    Check(Drv.Transmissions > TransBefore, 'robo real autorizado nao moveu');
    TransBefore := Drv.Transmissions;
    SendLine(Cli, '{"cmd":"load","name":"prog1.mpas","text":"program T; begin Robo.MoverJunta(1, 60); end."}');
    Resp := PumpAndRecv(Srv, Cli);
    Hlp.AllowReal := False;
    SendLine(Cli, '{"cmd":"run"}');
    Resp := PumpAndRecv(Srv, Cli);
    Check(Hlp.ApprovalCalls = 3, 'programa alterado nao pediu novo aceite');
    Check(Drv.Transmissions = TransBefore, 'programa alterado moveu sem novo aceite');
    Inc(TestsCount);

    { 8a. PARAR durante o aceite vale mais que o Sim do operador }
    Hlp.AllowReal := True;
    Hlp.StopDuringApproval := True;
    Hlp.SwapDuringApprovalSrv := Srv;
    Hlp.SwapDuringApprovalSock := Cli;
    SendLine(Cli, '{"cmd":"run"}');
    Resp := '';
    for Iter := 1 to 3 do Resp := Resp + PumpAndRecv(Srv, Cli, 200);
    Hlp.StopDuringApproval := False;
    Hlp.SwapDuringApprovalSrv := nil;
    Hlp.SwapDuringApprovalSock := MA_INVALID_SOCKET;
    Check(Drv.Transmissions = TransBefore, 'PARAR durante o aceite nao cancelou o movimento');
    Check(Pos('cancelada durante o pedido', Resp) > 0, 'cancelamento nao avisado: ' + Resp);
    Check(not Srv.OperatorApproved, 'aceite cancelado ficou valendo');
    Hlp.AllowReal := False;
    Inc(TestsCount);

    { 8b. Exclusao mutua com sequencia em execucao }
    Hlp.BusyRef := True;
    SendLine(Cli, '{"cmd":"run"}');
    Resp := PumpAndRecv(Srv, Cli);
    Check(Pos('Sequencia em execucao', Resp) > 0, 'IDE executou com sequencia ocupada: ' + Resp);
    Hlp.BusyRef := False;
    Inc(TestsCount);

    { 9. stop no mesmo pacote que run cancela run imediatamente }
    Drv.SimulateReal := False;
    SendLine(Cli, '{"cmd":"load","name":"loop.mpas","text":"program L; begin while True do Esperar(20); end."}');
    Resp := PumpAndRecv(Srv, Cli);
    TransBefore := Drv.Transmissions;
    SendLine(Cli, '{"cmd":"run"}' + #10 + '{"cmd":"stop"}');
    Resp := PumpAndRecv(Srv, Cli);
    Check((Pos('"event":"state"', Resp) > 0) and (Drv.Transmissions = TransBefore),
      'stop no mesmo pacote nao cancelou run imediatamente: ' + Resp);
    Inc(TestsCount);

    { 9b. Breakpoints filtram apenas linhas com comandos + variables em pausa + evento robot }
    SendLine(Cli, '{"cmd":"load","name":"vars.mpas","text":"program V;\n' +
      '// comentario\n' +
      'var G: Integer;\n' +
      'procedure P(A: Double);\n' +
      'var L: Integer;\n' +
      'begin\n' +
      '  G := 7;\n' +
      '  L := 9;\n' +
      'end;\n' +
      'begin\n' +
      '  P(3.5);\n' +
      'end."}');
    Resp := PumpAndRecv(Srv, Cli);
    Check(Pos('"event":"load"', Resp) > 0, 'load vars.mpas falhou: ' + Resp);
    SendLine(Cli, '{"cmd":"breakpoints","lines":[1,2,3,7,8,11]}');
    Resp := PumpAndRecv(Srv, Cli);
    Check((Pos('7', Resp) > 0) and (Pos('11', Resp) > 0) and (Pos('[1,', Resp) = 0) and (Pos(',2,', Resp) = 0),
      'breakpoints nao filtrou linhas sem codigo: ' + Resp);
    { Pausa na linha 8 e consulta variables enquanto pausado }
    SendLine(Cli, '{"cmd":"breakpoints","lines":[8]}');
    Resp := PumpAndRecv(Srv, Cli);
    SendLine(Cli, '{"cmd":"run"}');
    SendTh := TSendLaterThread.Create(Cli, 80, '{"cmd":"variables"}' + #10 + '{"cmd":"stop"}');
    if SendTh = nil then;
    Resp := '';
    for Iter := 1 to 12 do
    begin
      Resp := Resp + PumpAndRecv(Srv, Cli, 300);
      if (Pos('"event":"variables"', Resp) > 0) and (Pos('"state":"stopped"', Resp) > 0) then
        Break;
    end;
    Check((Pos('"event":"variables"', Resp) > 0) and (Pos('"G"', Resp) > 0) and (Pos('"7"', Resp) > 0) and
      (Pos('"A"', Resp) > 0) and (Pos('"L"', Resp) > 0),
      'variables em pausa nao retornou variaveis esperadas: ' + Resp);
    Inc(TestsCount);

    { 9c. "begin" no fim da linha nao tira pontos de parada do resto do programa }
    SendLine(Cli, '{"cmd":"load","name":"b","text":"program T;\nvar I: Integer;\nbegin\n  for I := 1 to 2 do begin\n' +
      '    Esperar(1);\n  end;\n  { nota }\n  if I > 0 then begin\n    Esperar(3);\n  end;\n  Esperar(4);\nend."}');
    repeat Resp := PumpAndRecv(Srv, Cli, 150); until Resp = '';
    SendLine(Cli, '{"cmd":"breakpoints","lines":[1,2,4,5,7,8,9,11]}');
    Resp := PumpAndRecv(Srv, Cli);
    Check(Pos('"lines":[4,5,8,9,11]', Resp) > 0, 'linhas aceitas erradas: ' + Resp);
    SendLine(Cli, '{"cmd":"breakpoints","lines":[1e300,-3,"x",null]}');
    Resp := PumpAndRecv(Srv, Cli);
    Check(Pos('"lines":[]', Resp) > 0, 'linhas invalidas: ' + Resp);
    Inc(TestsCount);

    { 9d. duas falhas seguidas avisam as duas vezes, com a linha do erro }
    SendLine(Cli, '{"cmd":"load","name":"c","text":"program T;\nbegin\n  naoexiste;\nend."}');
    PumpAndRecv(Srv, Cli);
    for Iter := 1 to 2 do
    begin
      SendLine(Cli, '{"cmd":"run"}');
      Resp := PumpAndRecv(Srv, Cli);
      Check((Pos('"state":"erro"', Resp) > 0) and (Pos('"line":3', Resp) > 0), 'erro nao avisado: ' + Resp);
    end;
    Inc(TestsCount);

    { 10. Mensagem > 4 MB fecha cliente sem derrubar servidor }
    BigStr := StringOfChar('A', MA_IDE_MAX_BYTES + 128);
    { em pedacos: o envio nao espera, e no Linux 4 MB nao cabem de uma vez }
    Sent := 0;
    Tries := 0;
    while (Sent < Length(BigStr)) and Srv.ClientConnected and (Tries < 5000) do
    begin
      Got := fpSend(Cli, @BigStr[Sent + 1], Min(65536, Length(BigStr) - Sent),
        {$IFDEF WINDOWS}0{$ELSE}MSG_NOSIGNAL{$ENDIF});
      if Got > 0 then Inc(Sent, Got) else Sleep(1);
      Srv.Poll;
      Inc(Tries);
    end;
    Resp := PumpAndRecv(Srv, Cli, 1000);
    Check(Srv.Active and not Srv.ClientConnected, 'mensagem > 4 MB nao fechou cliente com seguranca');
    CloseSocket(Cli);
    Inc(TestsCount);

    { 11. Ligacao que cai com programa em execucao para o programa }
    Cli := ConnectLoopback(Srv.Port);
    SendLine(Cli, '{"cmd":"hello","password":"' + Srv.Password + '","version":1}');
    Resp := PumpAndRecv(Srv, Cli);
    SendLine(Cli, '{"cmd":"load","name":"loop.mpas","text":"program L; begin while True do Esperar(20); end."}');
    Resp := PumpAndRecv(Srv, Cli);
    Hlp.StopCalls := 0;
    TCloseLaterThread.Create(Cli);
    SendLine(Cli, '{"cmd":"run"}');
    Srv.Poll;
    Check((not Srv.ClientConnected) and (Hlp.StopCalls > 0), 'desconexao durante execucao nao parou o programa');
    Inc(TestsCount);

    Srv.StopServer;
    Check((not Srv.Active) and (not Srv.OperatorApproved), 'StopServer falhou ou manteve aceite');
    Writeln('OK: test_multiarm_ide passou checks=', TestsCount);
  finally
    Srv.Free;
    Hlp.Free;
    Drv.Free;
    RemoveDir(TempDir);
  end;
end.
