unit multiarm_pascal;

{ MultiArm - programas .mpas (tarefa C5, especificacao em docs/LINGUAGEM.md).

  Compila e executa Pascal com o PascalScript, sobre o mesmo driver e os
  mesmos limites da sequencia ensinada.

  Execucao: Run so volta quando o programa termina. Enquanto um movimento nao
  e CONCLUIDO, e tambem dentro dos lacos do programa, o interpretador chama
  OnIdle, onde o aplicativo atende a tela e o driver.

  Parada: Stop, alarme, porta fechada e tempo esgotado travam a execucao
  (FHalted). Dai em diante nenhum comando chega ao driver, mesmo que o
  programa tenha try..except ou finally, e o interpretador encerra. Ja um
  comando recusado (limite, garra ausente, alvo fora do alcance) nao move nada
  e vira uma excecao que o programa pode tratar.

  Excecoes: no Windows 64 bits uma excecao nao atravessa o assembly com que o
  PascalScript chama os comandos, e o programa inteiro cairia. Por isso cada
  comando captura a propria excecao (Refused) e Tick a entrega ao programa na
  instrucao seguinte. Todo comando novo tem de seguir essa regra.

  Os registros trocados com o interpretador tem de ser packed record.
  Sem interface e sem unit serial. }

{$mode delphi}{$H+}

interface

uses
  Classes, SysUtils, Math, uPSCompiler, uPSRuntime, uPSUtils, uPSDebugger,
  airobot_model, airobot_driver, airobot_kinematics,
  multiarm_catalog, multiarm_program, multiarm_protocol, multiarm_script;

const
  MA_PASCAL_EXT = '.mpas';
  MA_PASCAL_MAX_MS = 30 * 60 * 1000;
  MA_PASCAL_CREDIT = 'Interpretador: RemObjects Pascal Script, (c) Carlo Kok e RemObjects Software';

type
  TMAPasState = (mpsIdle, mpsRunning, mpsPaused, mpsFinished, mpsStopped, mpsFailed);

  TMAPasMessage = record
    Line, Col: Integer;
    IsError: Boolean;
    Text: string;
  end;
  TMAPasMessages = array of TMAPasMessage;

  TMAPasAskEvent = function(const AText: string): Boolean of object;

  { um comando da linguagem: usado para registrar e para gerar ajuda }
  TMAPasCommand = record
    Obj: string;          // '' = funcao solta
    Decl: string;         // declaracao em Pascal
    Help: string;
  end;

  TMAPascal = class
  private
    FDriver: TAIRobotDriver;
    FExec: TPSDebugExec;
    FImporter: TPSRuntimeClassImporter;
    FApi: array[0..2] of TObject;
    FState: TMAPasState;
    FMessage: string;
    FLine, FErrorLine, FErrorCol: Integer;
    FHalted, FPaused, FStep, FInIdle: Boolean;
    FHaltState: TMAPasState;
    FHaltMessage: string;
    FRefusal: string;       // recusa a entregar ao programa
    FRefused: Boolean;
    FSpeed: Double;
    FDeadline: QWord;
    FMaxRunMs: QWord;
    FOps: Integer;
    FLastPump: QWord;
    FBreakpoints: array of Integer;
    FMessages: TMAPasMessages;
    FOnIdle, FOnChange: TNotifyEvent;
    FOnLog: TGetStrProc;
    FOnAsk: TMAPasAskEvent;
    procedure SetState(AState: TMAPasState; const AMessage: string);
    procedure Halt(AState: TMAPasState; const AMessage: string);
    procedure Pump;
    procedure HoldWhilePaused;
    procedure SourceLine(ARow: Integer);
    procedure Tick;
    function Compile(const ASource: string; out ACode, ADebug: tbtString): Boolean;
    { chamados pelos comandos do programa }
    function Ready: Boolean;
    procedure Refused(E: Exception);
    procedure WaitCommand(AId: Int64);
    procedure MoveTo(const ATarget: TAIRobotJointValues);
    procedure MoveXYZ(X, Y, Z: Double);
    procedure GripperPct(APct: Double);
    procedure SetSpeedPct(APct: Double);
    procedure WaitMs(AMs: Double);
    procedure RunStandard(const ALine: string);
    function Pose: TAIRobotJointValues;
    function TrackOffset: Integer;
    function JointFromProgram(AJoint: Integer; AValue: Double): Double;
  public
    { comandos do usuario aceitos por Robo.Comando e escala da esteira }
    Macros: TMAMacros;
    MmPerStep: Double;
    { o equipamento move uma junta por vez (Doctor): muda a conferencia do caminho }
    SequentialJoints: Boolean;
    constructor Create(ADriver: TAIRobotDriver);
    destructor Destroy; override;
    { compila sem executar; os erros ficam em Messages }
    function Check(const ASource: string): Boolean;
    { executa ate o fim. True = terminou normalmente }
    function Run(const ASource: string): Boolean;
    procedure Stop;
    procedure Pause;
    procedure Continue;
    { executa ate a proxima linha }
    procedure Step;
    { comeca parado na primeira linha }
    procedure StartPaused;
    procedure SetBreakpoints(const ALines: array of Integer);
    function Busy: Boolean;
    property State: TMAPasState read FState;
    property Message: string read FMessage;
    property Messages: TMAPasMessages read FMessages;
    property CurrentLine: Integer read FLine;
    property ErrorLine: Integer read FErrorLine;
    property ErrorCol: Integer read FErrorCol;
    property MaxRunMs: QWord read FMaxRunMs write FMaxRunMs;
    property OnIdle: TNotifyEvent read FOnIdle write FOnIdle;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    property OnLog: TGetStrProc read FOnLog write FOnLog;
    property OnAsk: TMAPasAskEvent read FOnAsk write FOnAsk;
  end;

const
  MA_PAS_STATE_NAMES: array[TMAPasState] of string =
    ('parado', 'executando', 'pausado', 'concluido', 'interrompido', 'falhou');

  MA_PAS_COMMANDS: array[0..19] of TMAPasCommand = (
    (Obj: 'Robo'; Decl: 'procedure Velocidade(Pct: Double)'; Help: 'Velocidade dos proximos movimentos, 1 a 100.'),
    (Obj: 'Robo'; Decl: 'procedure MoverPara(X, Y, Z: Double)'; Help: 'Vai direto ao ponto, em mm na base do robo.'),
    (Obj: 'Robo'; Decl: 'procedure MoverJunta(Junta: Integer; Valor: Double)'; Help: 'Move uma junta do braco; 90 = centro. Junta reta: mm.'),
    (Obj: 'Robo'; Decl: 'procedure MoverJuntas(const Valores: array of Double)'; Help: 'Move todas as juntas do perfil juntas; a esteira, se houver, vem primeiro, em mm.'),
    (Obj: 'Robo'; Decl: 'procedure Inicio'; Help: 'Posicao inicial do perfil.'),
    (Obj: 'Robo'; Decl: 'function X: Double'; Help: 'Posicao atual em X, mm.'),
    (Obj: 'Robo'; Decl: 'function Y: Double'; Help: 'Posicao atual em Y, mm.'),
    (Obj: 'Robo'; Decl: 'function Z: Double'; Help: 'Posicao atual em Z, mm.'),
    (Obj: 'Robo'; Decl: 'procedure Comando(const Linha: string)'; Help: 'Uma linha do padrao de comandos ou um comando do usuario.'),
    (Obj: 'Garra'; Decl: 'procedure Abrir'; Help: 'Abre a garra.'),
    (Obj: 'Garra'; Decl: 'procedure Fechar'; Help: 'Fecha a garra.'),
    (Obj: 'Garra'; Decl: 'procedure Posicionar(Pct: Double)'; Help: '0 = aberta, 100 = fechada.'),
    (Obj: 'Esteira'; Decl: 'procedure MoverPara(Mm: Double)'; Help: 'Posicao da esteira, em mm.'),
    (Obj: 'Esteira'; Decl: 'function Posicao: Double'; Help: 'Posicao atual da esteira, em mm.'),
    (Obj: ''; Decl: 'procedure Registrar(const Texto: string)'; Help: 'Escreve no registro.'),
    (Obj: ''; Decl: 'procedure Esperar(Ms: Double)'; Help: 'Espera em milissegundos.'),
    (Obj: ''; Decl: 'function Perguntar(const Texto: string): Boolean'; Help: 'Pergunta Sim ou Nao ao operador.'),
    (Obj: ''; Decl: 'procedure Falhar(const Texto: string)'; Help: 'Gera um erro, que try..except pode tratar.'),
    (Obj: ''; Decl: 'function MotivoDoErro: string'; Help: 'Dentro do except: por que o comando falhou.'),
    (Obj: ''; Decl: 'function Format(const Texto: string; const Valores: array of const): string'; Help: 'Monta um texto com valores.')
  );

{ programa .mpas equivalente a sequencia ensinada }
function SequenceToPascal(AProg: TMAProgram): string;

{ nomes de todas as funcoes soltas que o compilador aceita, as nossas e as que
  ja vem no PascalScript: base para conferir o arquivo da linguagem }
procedure ListAcceptedFunctions(AList: TStrings);

implementation

type
  TRoboApi = class
    H: TMAPascal;
    procedure Velocidade(Pct: Double);
    procedure MoverPara(X, Y, Z: Double);
    procedure MoverJunta(Junta: Integer; Valor: Double);
    procedure MoverJuntas(const Valores: array of Double);
    procedure Inicio;
    function X: Double;
    function Y: Double;
    function Z: Double;
    procedure Comando(const Linha: string);
  end;
  TGarraApi = class
    H: TMAPascal;
    procedure Abrir;
    procedure Fechar;
    procedure Posicionar(Pct: Double);
  end;
  TEsteiraApi = class
    H: TMAPascal;
    procedure MoverPara(Mm: Double);
    function Posicao: Double;
  end;
  { funcoes soltas, como metodos para saber de qual execucao sao }
  TSoltas = class(TMAPascal)
    procedure Registrar(const Texto: string);
    procedure Esperar(Ms: Double);
    function Perguntar(const Texto: string): Boolean;
    procedure Falhar(const Texto: string);
    function MotivoDoErro: string;
    function Formatar(const Texto: string; const Valores: array of const): string;
  end;

const
  OBJ_NAMES: array[0..2] of string = ('Robo', 'Garra', 'Esteira');

var
  FS: TFormatSettings;

procedure Refuse(const S: string);
begin
  raise Exception.Create(S);
end;

function Finite(V: Double): Boolean;
begin
  Result := not IsNan(V) and not IsInfinite(V);
end;

{ ---------------- comandos vistos pelo programa ---------------- }

procedure TRoboApi.Velocidade(Pct: Double);
begin
  try
    H.SetSpeedPct(Pct);
  except on E: Exception do H.Refused(E); end;
end;

procedure TRoboApi.MoverPara(X, Y, Z: Double);
begin
  try
    H.MoveXYZ(X, Y, Z);
  except on E: Exception do H.Refused(E); end;
end;

procedure TRoboApi.MoverJunta(Junta: Integer; Valor: Double);
var Q: TAIRobotJointValues; N, Off: Integer;
begin
  try
    if not H.Ready then Exit;
    Off := H.TrackOffset;
    N := H.FDriver.Model.JointCount - Off;
    if (Junta < 1) or (Junta > N) then Refuse(Format('Junta %d nao existe: o braco tem %d', [Junta, N]));
    Q := H.Pose;
    Q[Off + Junta - 1] := H.JointFromProgram(Off + Junta - 1, Valor);
    H.MoveTo(Q);
  except on E: Exception do H.Refused(E); end;
end;

procedure TRoboApi.MoverJuntas(const Valores: array of Double);
var Q: TAIRobotJointValues; I: Integer;
begin
  try
    if not H.Ready then Exit;
    if Length(Valores) <> H.FDriver.Model.JointCount then
      Refuse(Format('O robo tem %d juntas; foram dados %d valores', [H.FDriver.Model.JointCount, Length(Valores)]));
    SetLength(Q, Length(Valores));
    for I := 0 to High(Q) do Q[I] := H.JointFromProgram(I, Valores[I]);
    H.MoveTo(Q);
  except on E: Exception do H.Refused(E); end;
end;

procedure TRoboApi.Inicio;
begin
  try
    if not H.Ready then Exit;
    H.MoveTo(H.FDriver.Model.HomePosition);
  except on E: Exception do H.Refused(E); end;
end;

function TRoboApi.X: Double;
begin
  Result := 0;
  try
    Result := H.FDriver.Model.ForwardKinematics(H.Pose).P.X;
  except on E: Exception do H.Refused(E); end;
end;

function TRoboApi.Y: Double;
begin
  Result := 0;
  try
    Result := H.FDriver.Model.ForwardKinematics(H.Pose).P.Y;
  except on E: Exception do H.Refused(E); end;
end;

function TRoboApi.Z: Double;
begin
  Result := 0;
  try
    Result := H.FDriver.Model.ForwardKinematics(H.Pose).P.Z;
  except on E: Exception do H.Refused(E); end;
end;

procedure TRoboApi.Comando(const Linha: string);
begin
  try
    H.RunStandard(Linha);
  except on E: Exception do H.Refused(E); end;
end;

procedure TGarraApi.Abrir;
begin
  try
    H.GripperPct(0);
  except on E: Exception do H.Refused(E); end;
end;

procedure TGarraApi.Fechar;
begin
  try
    H.GripperPct(100);
  except on E: Exception do H.Refused(E); end;
end;

procedure TGarraApi.Posicionar(Pct: Double);
begin
  try
    H.GripperPct(Pct);
  except on E: Exception do H.Refused(E); end;
end;

procedure TEsteiraApi.MoverPara(Mm: Double);
var Q: TAIRobotJointValues;
begin
  try
    if not H.Ready then Exit;
    if H.TrackOffset = 0 then Refuse('O robo nao tem esteira');
    Q := H.Pose;
    Q[0] := Mm;
    H.MoveTo(Q);
  except on E: Exception do H.Refused(E); end;
end;

function TEsteiraApi.Posicao: Double;
begin
  Result := 0;
  try
    if H.TrackOffset = 0 then Refuse('O robo nao tem esteira');
    Result := H.Pose[0];
  except on E: Exception do H.Refused(E); end;
end;

procedure TSoltas.Registrar(const Texto: string);
begin
  try
    if Assigned(FOnLog) then FOnLog(Texto);
  except on E: Exception do Refused(E); end;
end;

procedure TSoltas.Esperar(Ms: Double);
begin
  try
    WaitMs(Ms);
  except on E: Exception do Refused(E); end;
end;

function TSoltas.Perguntar(const Texto: string): Boolean;
begin
  Result := False;
  try
    if not Ready then Exit;
    if not Assigned(FOnAsk) then Refuse('Nao ha operador para responder: ' + Texto);
    Result := FOnAsk(Texto) and not FHalted;
  except on E: Exception do Refused(E); end;
end;

procedure TSoltas.Falhar(const Texto: string);
begin
  try
    Refuse(Texto);
  except on E: Exception do Refused(E); end;
end;

function TSoltas.MotivoDoErro: string;
begin
  Result := '';
  try
    Result := FExec.LastExParam;
  except
    { fora de um except nao ha motivo }
  end;
end;

function TSoltas.Formatar(const Texto: string; const Valores: array of const): string;
begin
  Result := '';
  try
    Result := SysUtils.Format(Texto, Valores, FS);
  except on E: Exception do Refused(E); end;
end;

{ ---------------- ligacao com o PascalScript ---------------- }

function CompilerUses(Sender: TPSPascalCompiler; const Name: tbtString): Boolean;
var I, K: Integer; C: TPSCompileTimeClass;
begin
  { so SYSTEM: nenhuma outra unit existe para o programa }
  Result := Name = 'SYSTEM';
  if not Result then Exit;
  for K := 0 to High(OBJ_NAMES) do
  begin
    C := Sender.AddClassN(nil, 'T' + OBJ_NAMES[K]);
    for I := 0 to High(MA_PAS_COMMANDS) do
      if MA_PAS_COMMANDS[I].Obj = OBJ_NAMES[K] then C.RegisterMethod(MA_PAS_COMMANDS[I].Decl);
    AddImportedClassVariable(Sender, OBJ_NAMES[K], 'T' + OBJ_NAMES[K]);
  end;
  for I := 0 to High(MA_PAS_COMMANDS) do
    if MA_PAS_COMMANDS[I].Obj = '' then Sender.AddDelphiFunction(MA_PAS_COMMANDS[I].Decl);
end;

procedure ExecRunLine(Sender: TPSExec);
begin
  TMAPascal(Sender.Id).Tick;
end;

procedure ExecSourceLine(Sender: TPSDebugExec; const Name: tbtString; Position, Row, Col: Cardinal);
begin
  TMAPascal(Sender.Id).SourceLine(Row);
end;

function CollectFunctions(Sender: TPSPascalCompiler): Boolean;
var I: Integer; S: string;
begin
  Result := True;
  for I := 0 to Sender.GetRegProcCount - 1 do
  begin
    { os que comecam com ! sao internos e nao podem ser escritos no programa }
    if Copy(string(Sender.GetRegProc(I).Name), 1, 1) = '!' then Continue;
    S := string(Sender.GetRegProc(I).OrgName);
    if S = '' then S := string(Sender.GetRegProc(I).Name);
    TStrings(Sender.ID).Add(S);
  end;
end;

procedure ListAcceptedFunctions(AList: TStrings);
var C: TPSPascalCompiler;
begin
  C := TPSPascalCompiler.Create;
  try
    C.ID := AList;
    C.OnUses := CompilerUses;
    C.OnBeforeCleanup := CollectFunctions;
    if not C.Compile('begin end.') then raise Exception.Create('O interpretador nao iniciou');
  finally C.Free; end;
end;

{ ---------------- TMAPascal ---------------- }

constructor TMAPascal.Create(ADriver: TAIRobotDriver);
begin
  inherited Create;
  FDriver := ADriver;
  FMaxRunMs := MA_PASCAL_MAX_MS;
  FSpeed := 0.5;
  FApi[0] := TRoboApi.Create; TRoboApi(FApi[0]).H := Self;
  FApi[1] := TGarraApi.Create; TGarraApi(FApi[1]).H := Self;
  FApi[2] := TEsteiraApi.Create; TEsteiraApi(FApi[2]).H := Self;
end;

destructor TMAPascal.Destroy;
var I: Integer;
begin
  for I := 0 to High(FApi) do FApi[I].Free;
  inherited Destroy;
end;

procedure TMAPascal.SetState(AState: TMAPasState; const AMessage: string);
begin
  FState := AState;
  FMessage := AMessage;
  if Assigned(FOnChange) then FOnChange(Self);
end;

function TMAPascal.Busy: Boolean;
begin
  Result := FState in [mpsRunning, mpsPaused];
end;

{ trava a execucao: o primeiro motivo vale }
procedure TMAPascal.Halt(AState: TMAPasState; const AMessage: string);
begin
  if FHalted then Exit;
  FHalted := True;
  FHaltState := AState;
  FHaltMessage := AMessage;
  FPaused := False;
  if FDriver.State in [rdsEnabled, rdsMoving, rdsPaused] then FDriver.Stop;
  if FExec <> nil then FExec.Stop;
end;

procedure TMAPascal.Stop;
begin
  if Busy then Halt(mpsStopped, Format('Interrompido na linha %d', [FLine]));
end;

procedure TMAPascal.Pause;
begin
  if (FState <> mpsRunning) or FPaused then Exit;
  FPaused := True;
  if FDriver.State = rdsMoving then FDriver.Pause;   // sem pausa no driver, para ao fim do movimento
  SetState(mpsPaused, Format('Pausado na linha %d', [FLine]));
end;

procedure TMAPascal.Continue;
begin
  if FState <> mpsPaused then Exit;
  if FDriver.State = rdsPaused then
    if not FDriver.Resume then begin Halt(mpsFailed, 'O robo nao retomou: ' + FDriver.LastError); Exit; end;
  FStep := False;
  FPaused := False;
  SetState(mpsRunning, '');
end;

procedure TMAPascal.Step;
begin
  if FState <> mpsPaused then Exit;
  Continue;
  FStep := True;
end;

procedure TMAPascal.StartPaused;
begin
  if not Busy then FStep := True;
end;

procedure TMAPascal.SetBreakpoints(const ALines: array of Integer);
var I: Integer;
begin
  SetLength(FBreakpoints, Length(ALines));
  for I := 0 to High(ALines) do FBreakpoints[I] := ALines[I];
end;

{ atende o aplicativo e confere se ainda pode continuar }
procedure TMAPascal.Pump;
begin
  if FHalted then Exit;
  if not FInIdle then
  begin
    FInIdle := True;
    try
      try
        if Assigned(FOnIdle) then FOnIdle(Self);
        CheckSynchronize;
      except
        on E: Exception do Halt(mpsFailed, 'Erro no aplicativo: ' + E.Message);
      end;
    finally FInIdle := False; end;
  end;
  FLastPump := GetTickCount64;
  if FHalted then Exit;
  case FDriver.State of
    rdsFault: Halt(mpsFailed, 'Robo em falha: ' + FDriver.FaultMessage);
    rdsDisconnected: Halt(mpsFailed, 'O robo foi desconectado');
    rdsConnected: Halt(mpsFailed, 'O robo foi desabilitado');
  end;
  if not FHalted and not FPaused and (GetTickCount64 > FDeadline) then
    Halt(mpsStopped, 'Tempo maximo do programa esgotado');
end;

procedure TMAPascal.HoldWhilePaused;
var T0: QWord;
begin
  if not FPaused then Exit;
  T0 := GetTickCount64;
  while FPaused and not FHalted do begin Pump; Sleep(2); end;
  FDeadline := FDeadline + (GetTickCount64 - T0);
end;

procedure TMAPascal.SourceLine(ARow: Integer);
var I: Integer; Hit: Boolean;
begin
  if FHalted or (ARow = FLine) or (ARow <= 0) then Exit;
  FLine := ARow;
  Hit := FStep;
  for I := 0 to High(FBreakpoints) do if FBreakpoints[I] = ARow then Hit := True;
  if Hit then
  begin
    FStep := False;
    FPaused := True;
    SetState(mpsPaused, Format('Parado na linha %d', [FLine]));
  end
  else if Assigned(FOnChange) then FOnChange(Self);
  HoldWhilePaused;
end;

{ chamado a cada instrucao: mantem a tela viva e a parada funcionando em lacos }
procedure TMAPascal.Tick;
begin
  if FHalted then begin FExec.Stop; Exit; end;
  if FRefused then
  begin
    FRefused := False;
    { desvia para o except/finally do programa; sem nenhum, o interpretador para,
      mas ainda executa uma instrucao: por isso a trava }
    FExec.CMD_Err2(erCustomError, FRefusal);
    if FExec.Status <> isRunning then
    begin
      Halt(mpsFailed, Format('Linha %d: %s', [FLine, FRefusal]));
      Exit;
    end;
  end;
  Inc(FOps);
  if FOps < 200 then Exit;
  FOps := 0;
  if GetTickCount64 - FLastPump < 15 then Exit;
  Pump;
  HoldWhilePaused;
end;

{ guarda a recusa de um comando para Tick entregar }
procedure TMAPascal.Refused(E: Exception);
begin
  if FHalted then Exit;
  FRefusal := E.Message;
  FRefused := True;
end;

{ falso = execucao travada: o comando nao faz nada }
function TMAPascal.Ready: Boolean;
begin
  if not FHalted then begin Pump; HoldWhilePaused; end;
  Result := not FHalted and Busy;
end;

function TMAPascal.Pose: TAIRobotJointValues;
begin
  Result := Copy(FDriver.JointPositions);
  if Length(Result) <> FDriver.Model.JointCount then Refuse('A posicao do robo ainda nao e conhecida');
end;

function TMAPascal.TrackOffset: Integer;
begin
  Result := Ord(HasTrack(FDriver.Model));
end;

function TMAPascal.JointFromProgram(AJoint: Integer; AValue: Double): Double;
begin
  if FDriver.Model.Joints[AJoint].Kind = jkRevolute then Result := StdAngleToJoint(AValue)
  else Result := AValue;
end;

{ espera CONCLUIDO; recebido nao basta }
procedure TMAPascal.WaitCommand(AId: Int64);
var Info: TAIRobotCommandInfo; T0: QWord; St: TAIRobotCommandStatus;
begin
  Info := Default(TAIRobotCommandInfo);
  T0 := GetTickCount64;
  repeat
    St := FDriver.CommandStatus(AId);
    if St in [rcsCompleted, rcsRejected, rcsFailed, rcsCancelled] then Break;
    Pump;
    if FHalted then Exit;
    if GetTickCount64 - T0 > 2 then Sleep(1);
  until False;
  FDriver.CommandInfo(AId, Info);
  case St of
    rcsRejected:
      { recusado antes de sair: nada se moveu e o programa pode tratar }
      if FDriver.State = rdsEnabled then Refuse(Info.Message)
      else Halt(mpsFailed, Info.Message);
    rcsFailed, rcsCancelled:
      Halt(mpsFailed, Format('Movimento %s: %s', [RobotCommandStatusToStr(St), Info.Message]));
  end;
  { pausa pedida durante o movimento }
  HoldWhilePaused;
end;

procedure TMAPascal.MoveTo(const ATarget: TAIRobotJointValues);
begin
  if not Ready then Exit;
  WaitCommand(FDriver.MoveJoints(ATarget, FSpeed));
end;

procedure TMAPascal.GripperPct(APct: Double);
begin
  if not Ready then Exit;
  if not FDriver.Model.Gripper.Present then Refuse('O robo nao tem garra');
  if not Finite(APct) or (APct < 0) or (APct > 100) then Refuse('A garra vai de 0 (aberta) a 100 (fechada)');
  WaitCommand(FDriver.SetGripper(PctToGripper(FDriver.Model, APct)));
end;

procedure TMAPascal.SetSpeedPct(APct: Double);
begin
  if not Ready then Exit;
  if not Finite(APct) or (APct < 1) or (APct > 100) then Refuse('Velocidade vai de 1 a 100');
  FSpeed := APct / 100;
end;

procedure TMAPascal.MoveXYZ(X, Y, Z: Double);
var R: TAIRobotIKResult; From, Q: TAIRobotJointValues; Floor: Double; I, K: Integer;

  procedure CheckHeight;
  var ZT: Double;
  begin
    ZT := FDriver.Model.ForwardKinematics(Q).P.Z;
    if ZT < Floor - 0.5 then
      Refuse(Format('O caminho ate X=%.1f Y=%.1f Z=%.1f passa abaixo da mesa (Z=%.1f)', [X, Y, Z, ZT], FS));
  end;

begin
  if not Ready then Exit;
  if not (Finite(X) and Finite(Y) and Finite(Z)) then Refuse('Posicao invalida');
  if Z < 0 then Refuse(Format('Z=%.1f fica abaixo da mesa', [Z], FS));
  From := Pose;
  R := SolveInverseKinematics(FDriver.Model, Vec3(X, Y, Z), From);
  if not R.Success then
    Refuse(Format('Nao da para chegar em X=%.1f Y=%.1f Z=%.1f. %s', [X, Y, Z, R.Reason], FS));
  { o caminho nao desce abaixo da mesa; partindo de baixo dela, so pode subir }
  Floor := Min(0, FDriver.Model.ForwardKinematics(From).P.Z);
  Q := Copy(From);
  if SequentialJoints then
  begin
    for I := 0 to High(From) do
      for K := 1 to 20 do begin Q[I] := From[I] + (R.Joints[I] - From[I]) * K / 20; CheckHeight; end;
  end
  else
    for K := 1 to 40 do
    begin
      for I := 0 to High(From) do Q[I] := From[I] + (R.Joints[I] - From[I]) * K / 40;
      CheckHeight;
    end;
  MoveTo(R.Joints);
end;

procedure TMAPascal.WaitMs(AMs: Double);
var T0, P0: QWord; Left: Double;
begin
  if not Finite(AMs) or (AMs < 0) or (AMs > MA_MAX_WAIT_MS) then
    Refuse(Format('Esperar aceita de 0 a %d ms', [MA_MAX_WAIT_MS]));
  if not Ready then Exit;
  Left := AMs; T0 := GetTickCount64;
  while not FHalted and (GetTickCount64 - T0 < Left) do
  begin
    Pump;
    if FPaused then
    begin
      { o tempo parado nao conta }
      P0 := GetTickCount64; HoldWhilePaused; T0 := T0 + (GetTickCount64 - P0);
    end;
    Sleep(Min(5, Max(0, Trunc(Left - (GetTickCount64 - T0)))));
  end;
end;

procedure TMAPascal.RunStandard(const ALine: string);
var
  Errors: TStringList; Lines: TMAScriptLines; I, K, N, Off: Integer; Q: TAIRobotJointValues; A: Double;

  procedure Track(AMm: Double);
  begin
    if Off = 0 then Refuse('O robo nao tem esteira');
    Q := Pose; Q[0] := AMm; MoveTo(Q);
  end;

  function Steps(ACount: Double): Double;
  begin
    if MmPerStep <= 0 then Refuse('Informe os mm por passo da esteira para usar passos');
    Result := ACount * MmPerStep;
  end;

begin
  if not Ready then Exit;
  Errors := TStringList.Create;
  try
    if not ParseScript(ALine, Macros, Lines, Errors) then Refuse(Trim(Errors.Text));
  finally Errors.Free; end;
  Off := TrackOffset;
  N := FDriver.Model.JointCount - Off;
  for I := 0 to High(Lines) do
  begin
    if FHalted then Exit;
    if Length(Lines[I].Args) > 0 then A := Lines[I].Args[0] else A := 0;
    case Lines[I].Kind of
      ckMoveServo:
        begin
          K := Round(A);
          if (K <> A) or (K < 1) or (K > N) then Refuse(Format('Eixo %s nao existe: o braco tem %d juntas', [FormatStdNum(A), N]));
          Q := Pose; Q[Off + K - 1] := StdAngleToJoint(Lines[I].Args[1]); MoveTo(Q);
        end;
      ckMoveJoints:
        begin
          if Length(Lines[I].Args) <> N then Refuse(Format('O braco tem %d juntas', [N]));
          Q := Pose;
          for K := 0 to N - 1 do Q[Off + K] := StdAngleToJoint(Lines[I].Args[K]);
          MoveTo(Q);
        end;
      ckHome:
        begin
          Q := Pose;
          for K := Off to High(Q) do Q[K] := FDriver.Model.Joints[K].HomeValue;
          MoveTo(Q);
        end;
      ckGripper: GripperPct(A);
      ckSpeed: SetSpeedPct(A);
      ckWait: WaitMs(A);
      ckTrackMm: Track(A);
      ckTrackSteps: Track(Steps(A));
      ckTrackRight: Track(Pose[0] + Steps(A));
      ckTrackLeft: Track(Max(0, Pose[0] - Steps(A)));
      ckTrackHome: Track(0);
      ckTrackEnd: Track(TrackLength(FDriver.Model));
      ckTrackCalibrate: begin Track(TrackLength(FDriver.Model)); Track(0); end;
      ckReset, ckBegin, ckEnd: if Off = 1 then Track(0);
      ckStop: Halt(mpsStopped, 'O programa pediu PARAR');
    else
      Refuse(Lines[I].Text + ': este comando nao pode ser usado em um programa');
    end;
  end;
end;

function TMAPascal.Compile(const ASource: string; out ACode, ADebug: tbtString): Boolean;
var C: TPSPascalCompiler; I: Integer;
begin
  FMessages := nil; FErrorLine := 0; FErrorCol := 0;
  ACode := ''; ADebug := '';
  C := TPSPascalCompiler.Create;
  try
    C.OnUses := CompilerUses;
    C.OnExternalProc := nil;     // "external" nao compila: sem DLL
    C.AllowNoBegin := False;
    C.AllowUnit := False;
    Result := C.Compile(ASource);
    SetLength(FMessages, C.MsgCount);
    for I := 0 to C.MsgCount - 1 do
    begin
      FMessages[I].Line := C.Msg[I].Row; FMessages[I].Col := C.Msg[I].Col;
      FMessages[I].IsError := C.Msg[I] is TPSPascalCompilerError;
      FMessages[I].Text := C.Msg[I].ShortMessageToString;
      if FMessages[I].IsError and (FErrorLine = 0) then
      begin
        FErrorLine := FMessages[I].Line; FErrorCol := FMessages[I].Col;
        FMessage := Format('Linha %d, coluna %d: %s', [FErrorLine, FErrorCol, FMessages[I].Text]);
      end;
    end;
    if Result then Result := C.GetOutput(ACode) and C.GetDebugOutput(ADebug);
    if not Result and (FErrorLine = 0) then FMessage := 'O programa nao foi compilado';
  finally C.Free; end;
end;

function TMAPascal.Check(const ASource: string): Boolean;
var A, B: tbtString;
begin
  if Busy then begin FMessage := 'Um programa ja esta em execucao'; Exit(False); end;
  Result := Compile(ASource, A, B);
  if Result then FMessage := '';
end;

function TMAPascal.Run(const ASource: string): Boolean;
var
  Code, Debug: tbtString; I, V: Integer; Pos, Row, Col: Cardinal; Fn: tbtString; C: TPSRuntimeClass; S: string;
begin
  Result := False;
  if Busy then begin FMessage := 'Um programa ja esta em execucao'; Exit; end;
  if FDriver.State <> rdsEnabled then
  begin
    SetState(mpsFailed, 'Robo ' + RobotDriverStateToStr(FDriver.State) + ': conecte e habilite antes de executar');
    Exit;
  end;
  if not Compile(ASource, Code, Debug) then begin SetState(mpsFailed, FMessage); Exit; end;

  FHalted := False; FPaused := False; FRefused := False; FHaltMessage := ''; FLine := 0; FOps := 0; FSpeed := 0.5;
  FLastPump := GetTickCount64;
  FDeadline := FLastPump + FMaxRunMs;
  FExec := TPSDebugExec.Create;
  FImporter := TPSRuntimeClassImporter.Create;
  try
    FExec.Id := Self;
    C := FImporter.Add2(TRoboApi, 'TROBO');
    C.RegisterMethod(@TRoboApi.Velocidade, 'Velocidade'); C.RegisterMethod(@TRoboApi.MoverPara, 'MoverPara');
    C.RegisterMethod(@TRoboApi.MoverJunta, 'MoverJunta'); C.RegisterMethod(@TRoboApi.MoverJuntas, 'MoverJuntas');
    C.RegisterMethod(@TRoboApi.Inicio, 'Inicio'); C.RegisterMethod(@TRoboApi.X, 'X');
    C.RegisterMethod(@TRoboApi.Y, 'Y'); C.RegisterMethod(@TRoboApi.Z, 'Z');
    C.RegisterMethod(@TRoboApi.Comando, 'Comando');
    C := FImporter.Add2(TGarraApi, 'TGARRA');
    C.RegisterMethod(@TGarraApi.Abrir, 'Abrir'); C.RegisterMethod(@TGarraApi.Fechar, 'Fechar');
    C.RegisterMethod(@TGarraApi.Posicionar, 'Posicionar');
    C := FImporter.Add2(TEsteiraApi, 'TESTEIRA');
    C.RegisterMethod(@TEsteiraApi.MoverPara, 'MoverPara'); C.RegisterMethod(@TEsteiraApi.Posicao, 'Posicao');
    RegisterClassLibraryRuntime(FExec, FImporter);
    FExec.RegisterDelphiMethod(Self, @TSoltas.Registrar, 'Registrar', cdRegister);
    FExec.RegisterDelphiMethod(Self, @TSoltas.Esperar, 'Esperar', cdRegister);
    FExec.RegisterDelphiMethod(Self, @TSoltas.Perguntar, 'Perguntar', cdRegister);
    FExec.RegisterDelphiMethod(Self, @TSoltas.Falhar, 'Falhar', cdRegister);
    FExec.RegisterDelphiMethod(Self, @TSoltas.MotivoDoErro, 'MotivoDoErro', cdRegister);
    FExec.RegisterDelphiMethod(Self, @TSoltas.Formatar, 'Format', cdRegister);
    if not FExec.LoadData(Code) then
    begin
      SetState(mpsFailed, 'O programa nao pode ser carregado: ' + PSErrorToString(FExec.ExceptionCode, FExec.ExceptionString));
      Exit;
    end;
    FExec.LoadDebugData(Debug);
    FExec.DebugEnabled := True;
    FExec.OnRunLine := ExecRunLine;
    FExec.OnSourceLine := ExecSourceLine;
    for I := 0 to High(OBJ_NAMES) do
    begin
      V := Integer(FExec.GetVar(UpperCase(OBJ_NAMES[I])));
      { objeto nao usado pelo programa pode nao existir }
      if V >= 0 then SetVariantToClass(FExec.GetVarNo(V), FApi[I]);
    end;
    SetState(mpsRunning, '');
    FExec.RunScript;
    if FHalted then
    begin
      FErrorLine := FLine;
      SetState(FHaltState, FHaltMessage);
    end
    else if FExec.ExceptionCode <> erNoError then
    begin
      FErrorLine := FLine;
      if FExec.TranslatePositionEx(FExec.ExceptionProcNo, FExec.ExceptionPos, Pos, Row, Col, Fn) then
      begin
        FErrorLine := Row; FErrorCol := Col;
      end;
      S := PSErrorToString(FExec.ExceptionCode, FExec.ExceptionString);
      SetState(mpsFailed, Format('Linha %d: %s', [FErrorLine, S]));
    end
    else
    begin
      SetState(mpsFinished, 'Programa concluido');
      Result := True;
    end;
  finally
    FStep := False;
    FreeAndNil(FExec);
    FreeAndNil(FImporter);
    if Busy then SetState(mpsFailed, 'O programa terminou de forma inesperada');
  end;
end;

{ ---------------- sequencia -> .mpas ---------------- }

function SequenceToPascal(AProg: TMAProgram): string;
var L: TStringList; I, K: Integer; S, V, Id: string; Speed: Double; St: TMAStep;

  function Num(X: Double): string;
  begin
    Result := FormatFloat('0.######', X, FS);
    if Result = '-0' then Result := '0';
  end;

  { nome livre dentro de comentario de uma linha }
  function Clean(const T: string): string;
  begin
    Result := Trim(StringReplace(StringReplace(T, #13, ' ', [rfReplaceAll]), #10, ' ', [rfReplaceAll]));
  end;

begin
  Id := '';
  for I := 1 to Length(AProg.Name) do
    if AProg.Name[I] in ['A'..'Z', 'a'..'z', '0'..'9', '_'] then Id := Id + AProg.Name[I]
    else if AProg.Name[I] = ' ' then Id := Id + '_';
  if (Id = '') or (Id[1] in ['0'..'9']) then Id := 'Sequencia' + Id;
  L := TStringList.Create;
  try
    L.Add('program ' + Id + ';');
    L.Add('// Gerado pelo MultiArm a partir da sequencia ensinada.');
    L.Add('// Robo: ' + Clean(AProg.Profile.Id));
    L.Add('begin');
    Speed := -1;
    for I := 0 to AProg.Count - 1 do
    begin
      St := AProg[I];
      case St.Kind of
        mskMove:
          begin
            if St.Speed <> Speed then
            begin
              Speed := St.Speed;
              L.Add('  Robo.Velocidade(' + Num(EnsureRange(Speed * 100, 1, 100)) + ');');
            end;
            V := '';
            for K := 0 to High(St.Joints) do
            begin
              if K > 0 then V := V + ', ';
              if (K < AProg.Profile.JointCount) and (AProg.Profile.Joints[K].Kind = jkRevolute) then
                V := V + Num(JointToStdAngle(St.Joints[K]))
              else V := V + Num(St.Joints[K]);
            end;
            S := '  Robo.MoverJuntas([' + V + ']);';
          end;
        mskGripper: S := '  Garra.Posicionar(' + Num(GripperToPct(AProg.Profile, St.Gripper)) + ');';
        mskWait: S := '  Esperar(' + IntToStr(St.WaitMs) + ');';
      end;
      if Clean(St.Name) <> '' then S := S + '  // ' + Clean(St.Name);
      L.Add(S);
    end;
    L.Add('end.');
    Result := L.Text;
  finally L.Free; end;
end;

initialization
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  FS.ThousandSeparator := #0;
end.
