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
  airobot_model, airobot_driver, airobot_kinematics, airobot_tablecal, airobot_objects,
  multiarm_catalog, multiarm_program, multiarm_protocol, multiarm_script, multiarm_vision,
  multiarm_table;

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

  TMAPasVariable = record
    Name: string;
    TypeName: string;
    Value: string;
  end;
  TMAPasVariables = array of TMAPasVariable;
  TMAPasIntArray = array of Integer;
  TAIRobotVec3Array = array of TAIRobotVec3;

  { registros trocados com o PascalScript: obrigatorio packed record }
  TMAPasObjeto = packed record
    Id: Integer;
    Nome: string;
    X, Y, Z: Double;
    Angulo, Largura, Comprimento, Altura: Double;
    Confianca: Double;
    Duvidoso: Boolean;
  end;
  TMAPasObjetos = array of TMAPasObjeto;

  TMAPasLugar = packed record
    Id: Integer;
    Area: string;
    X, Y: Double;
    Livre: Boolean;
  end;

  TMAPasTrajetoria = packed record
    Id: Integer;
    X, Y, Z: Double;
    Valida: Boolean;
    Erro: Double;
    Motivo: string;
  end;

  TMAStoredTrajectory = record
    Id: Integer;
    StartJoints: TAIRobotJointValues;
    Waypoints: array of TAIRobotJointValues;
    Valid: Boolean;
  end;

  TMAIgnoredObject = record
    X, Y, Width, Length: Double;
  end;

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
    FApi: array[0..5] of TObject;
    FVision: TMAVisionStore;
    FOwnedVision: TMAVisionStore;
    FVisionLoadErr: string;
    FRuntimeAreas: TList;
    FTrajectories: array of TMAStoredTrajectory;
    FPreviewFrom: TAIRobotJointValues;   // so em PreviewTrajectory
    FNextTrajId: Integer;
    FActiveCamName: string;
    FActiveCamSource: TMACameraSource;
    FActiveCamOwned: Boolean;
    FCapturedImg: TAIVisionImage;
    FCapturedDepth: TAIDepthMap;
    FHasCaptured: Boolean;
    FCapturedSim: Boolean;
    FCapturedAgeMs: QWord;
    FCapturedAtTick: QWord;
    FLastMotionEndTick: QWord;
    FIgnoredObjs: array of TMAIgnoredObject;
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
    function OneByOne: Boolean;
    procedure MoveTo(const ATarget: TAIRobotJointValues);
    procedure MoveXYZ(X, Y, Z: Double);
    function CalcTrajectory(X, Y, Z, SafeZ: Double): TMAPasTrajetoria;
    procedure FollowTrajectory(const T: TMAPasTrajetoria);
    procedure CloseActiveCamera;
    procedure UseCamera(const AName: string);
    function CaptureCamera: Boolean;
    function DetectObjects(const AObjName, AAreaName: string; AAll: Boolean;
      AHeightMm: Double): TMAPasObjetos;
    procedure IgnoreObject(const AObj: TMAPasObjeto; const AReason: string);
    procedure DefineAreaCmd(const AName: string; const APts: array of Double);
    function FreeSlotCmd(const AAreaName: string; const AObj: TMAPasObjeto;
      AClearance: Double): TMAPasLugar;
    procedure OccupySlotCmd(const ASlot: TMAPasLugar);
    procedure ClearAreaCmd(const AAreaName: string);
    procedure GripperPct(APct: Double);
    procedure SetSpeedPct(APct: Double);
    procedure WaitMs(AMs: Double);
    procedure RunStandard(const ALine: string);
    function Pose: TAIRobotJointValues;
    function TrackOffset: Integer;
    function JointFromProgram(AJoint: Integer; AValue: Double): Double;
    function EnsureVision: TMAVisionStore;
    procedure ClearRuntimeAreas;
    function FindProgramArea(const AName: string): TMAAreaEntry;
    procedure CheckVisionNames(const ASource: string);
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
    { atencao: dentro desta classe "Continue" e este metodo. Para pular a volta
      de um laco, escreva System.Continue }
    procedure Continue;
    { executa ate a proxima linha }
    procedure Step;
    { comeca parado na primeira linha }
    procedure StartPaused;
    procedure SetBreakpoints(const ALines: array of Integer);
    function ReadVariables(out AVars: TMAPasVariables): Boolean;
    function PreviewTrajectory(const AFrom: TAIRobotJointValues; X, Y, Z, SafeZ: Double;
      out APts: TAIRobotVec3Array; out AReason: string): Boolean;
    procedure FilterExecutableLines(const ASource: string;
      const ALines: array of Integer; out AAccepted: TMAPasIntArray);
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
    property VisionStore: TMAVisionStore read FVision write FVision;
  end;

const
  MA_PAS_STATE_NAMES: array[TMAPasState] of string =
    ('parado', 'executando', 'pausado', 'concluido', 'interrompido', 'falhou');

  MA_PAS_COMMANDS: array[0..30] of TMAPasCommand = (
    (Obj: 'Robo'; Decl: 'procedure Velocidade(Pct: Double)'; Help: 'Velocidade dos proximos movimentos, 1 a 100.'),
    (Obj: 'Robo'; Decl: 'procedure MoverPara(X, Y, Z: Double)'; Help: 'Vai direto ao ponto, em mm na base do robo.'),
    (Obj: 'Robo'; Decl: 'procedure MoverJunta(Junta: Integer; Valor: Double)'; Help: 'Move uma junta do braco; 90 = centro. Junta reta: mm.'),
    (Obj: 'Robo'; Decl: 'procedure MoverJuntas(const Valores: array of Double)'; Help: 'Move todas as juntas do perfil juntas; a esteira, se houver, vem primeiro, em mm.'),
    (Obj: 'Robo'; Decl: 'function Calcular(X, Y, Z, AlturaSegura: Double): TTrajetoria'; Help: 'Calcula o caminho passando pela altura segura; nao move.'),
    (Obj: 'Robo'; Decl: 'procedure Seguir(const T: TTrajetoria)'; Help: 'Executa a trajetoria calculada.'),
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
    (Obj: 'Camera'; Decl: 'procedure Usar(const Nome: string)'; Help: 'Seleciona uma camera cadastrada com sua calibracao.'),
    (Obj: 'Camera'; Decl: 'function Capturar: Boolean'; Help: 'Tira uma imagem nova da camera selecionada.'),
    (Obj: 'Visao'; Decl: 'function Detectar(const Objeto, Area: string): TObjetos'; Help: 'Procura um objeto ensinado dentro da area.'),
    (Obj: 'Visao'; Decl: 'function DetectarTodos(const Area: string; Altura: Double): TObjetos'; Help: 'Acha qualquer objeto dentro da area; Altura vale sem profundidade.'),
    (Obj: 'Visao'; Decl: 'procedure Ignorar(const Objeto: TObjeto; const Motivo: string)'; Help: 'Nao oferece mais este objeto nesta execucao.'),
    (Obj: 'Areas'; Decl: 'procedure Definir(const Nome: string; const Pontos: array of Double)'; Help: 'Cria ou atualiza uma area em mm com 3 pontos ou mais.'),
    (Obj: 'Areas'; Decl: 'function LugarLivre(const Area: string; const Objeto: TObjeto; Folga: Double): TLugar'; Help: 'Acha um lugar livre dentro da area.'),
    (Obj: 'Areas'; Decl: 'procedure Ocupar(const Lugar: TLugar)'; Help: 'Marca o lugar como ocupado.'),
    (Obj: 'Areas'; Decl: 'procedure Limpar(const Area: string)'; Help: 'Esquece os lugares ocupados na area.'),
    (Obj: ''; Decl: 'procedure Registrar(const Texto: string)'; Help: 'Escreve no registro.'),
    (Obj: ''; Decl: 'procedure Esperar(Ms: Double)'; Help: 'Espera em milissegundos.'),
    (Obj: ''; Decl: 'function Perguntar(const Texto: string): Boolean'; Help: 'Pergunta Sim ou Nao ao operador.'),
    (Obj: ''; Decl: 'procedure Falhar(const Texto: string)'; Help: 'Gera um erro, que try..except pode tratar.'),
    (Obj: ''; Decl: 'function MotivoDoErro: string'; Help: 'Dentro do except: por que o comando falhou.'),
    (Obj: ''; Decl: 'function Format(const Texto: string; const Valores: array of const): string'; Help: 'Monta um texto com valores.')
  );

  { campos dos registros, na ordem dos packed record: valem para o interpretador e
    para o arquivo da linguagem }
  MA_PAS_FIELDS: array[0..22] of TMAPasCommand = (
    (Obj: 'TObjeto'; Decl: 'Id: Integer'; Help: 'Numero do objeto nesta imagem.'),
    (Obj: 'TObjeto'; Decl: 'Nome: string'; Help: 'Nome ensinado; vazio = desconhecido.'),
    (Obj: 'TObjeto'; Decl: 'X: Double'; Help: 'Centro em X, mm na base do robo.'),
    (Obj: 'TObjeto'; Decl: 'Y: Double'; Help: 'Centro em Y, mm na base do robo.'),
    (Obj: 'TObjeto'; Decl: 'Z: Double'; Help: 'Topo do objeto, mm acima da mesa.'),
    (Obj: 'TObjeto'; Decl: 'Angulo: Double'; Help: 'Direcao do lado maior, em graus.'),
    (Obj: 'TObjeto'; Decl: 'Largura: Double'; Help: 'Lado menor, em mm.'),
    (Obj: 'TObjeto'; Decl: 'Comprimento: Double'; Help: 'Lado maior, em mm.'),
    (Obj: 'TObjeto'; Decl: 'Altura: Double'; Help: 'Altura, em mm.'),
    (Obj: 'TObjeto'; Decl: 'Confianca: Double'; Help: 'De 0 a 100.'),
    (Obj: 'TObjeto'; Decl: 'Duvidoso: Boolean'; Help: 'Encostado em outro ou cortado pela borda.'),
    (Obj: 'TLugar'; Decl: 'Id: Integer'; Help: 'Numero do lugar.'),
    (Obj: 'TLugar'; Decl: 'Area: string'; Help: 'Area onde o lugar fica.'),
    (Obj: 'TLugar'; Decl: 'X: Double'; Help: 'Centro em X, mm.'),
    (Obj: 'TLugar'; Decl: 'Y: Double'; Help: 'Centro em Y, mm.'),
    (Obj: 'TLugar'; Decl: 'Livre: Boolean'; Help: 'Falso = a area esta cheia.'),
    (Obj: 'TTrajetoria'; Decl: 'Id: Integer'; Help: 'Numero da trajetoria.'),
    (Obj: 'TTrajetoria'; Decl: 'X: Double'; Help: 'Destino em X, mm.'),
    (Obj: 'TTrajetoria'; Decl: 'Y: Double'; Help: 'Destino em Y, mm.'),
    (Obj: 'TTrajetoria'; Decl: 'Z: Double'; Help: 'Destino em Z, mm.'),
    (Obj: 'TTrajetoria'; Decl: 'Valida: Boolean'; Help: 'Verdadeiro = pode ser seguida.'),
    (Obj: 'TTrajetoria'; Decl: 'Erro: Double'; Help: 'Erro de posicao previsto, em mm.'),
    (Obj: 'TTrajetoria'; Decl: 'Motivo: string'; Help: 'Por que nao e valida.')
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
    function Calcular(X, Y, Z, AlturaSegura: Double): TMAPasTrajetoria;
    procedure Seguir(const T: TMAPasTrajetoria);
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
  TCameraApi = class
    H: TMAPascal;
    procedure Usar(const Nome: string);
    function Capturar: Boolean;
  end;
  TVisaoApi = class
    H: TMAPascal;
    function Detectar(const Objeto, Area: string): TMAPasObjetos;
    function DetectarTodos(const Area: string; Altura: Double): TMAPasObjetos;
    procedure Ignorar(const Objeto: TMAPasObjeto; const Motivo: string);
  end;
  TAreasApi = class
    H: TMAPascal;
    procedure Definir(const Nome: string; const Pontos: array of Double);
    function LugarLivre(const Area: string; const Objeto: TMAPasObjeto; Folga: Double): TMAPasLugar;
    procedure Ocupar(const Lugar: TMAPasLugar);
    procedure Limpar(const Area: string);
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
  OBJ_NAMES: array[0..5] of string = ('Robo', 'Garra', 'Esteira', 'Camera', 'Visao', 'Areas');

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

function TRoboApi.Calcular(X, Y, Z, AlturaSegura: Double): TMAPasTrajetoria;
begin
  Result := Default(TMAPasTrajetoria);
  try
    Result := H.CalcTrajectory(X, Y, Z, AlturaSegura);
  except on E: Exception do H.Refused(E); end;
end;

procedure TRoboApi.Seguir(const T: TMAPasTrajetoria);
begin
  try
    H.FollowTrajectory(T);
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

procedure TCameraApi.Usar(const Nome: string);
begin
  try
    H.UseCamera(Nome);
  except on E: Exception do H.Refused(E); end;
end;

function TCameraApi.Capturar: Boolean;
begin
  Result := False;
  try
    Result := H.CaptureCamera;
  except on E: Exception do H.Refused(E); end;
end;

function TVisaoApi.Detectar(const Objeto, Area: string): TMAPasObjetos;
begin
  Result := nil;
  try
    Result := H.DetectObjects(Objeto, Area, False, -1);
  except on E: Exception do H.Refused(E); end;
end;

function TVisaoApi.DetectarTodos(const Area: string; Altura: Double): TMAPasObjetos;
begin
  Result := nil;
  try
    Result := H.DetectObjects('', Area, True, Altura);
  except on E: Exception do H.Refused(E); end;
end;

procedure TVisaoApi.Ignorar(const Objeto: TMAPasObjeto; const Motivo: string);
begin
  try
    H.IgnoreObject(Objeto, Motivo);
  except on E: Exception do H.Refused(E); end;
end;

procedure TAreasApi.Definir(const Nome: string; const Pontos: array of Double);
begin
  try
    H.DefineAreaCmd(Nome, Pontos);
  except on E: Exception do H.Refused(E); end;
end;

function TAreasApi.LugarLivre(const Area: string; const Objeto: TMAPasObjeto; Folga: Double): TMAPasLugar;
begin
  Result := Default(TMAPasLugar);
  try
    Result := H.FreeSlotCmd(Area, Objeto, Folga);
  except on E: Exception do H.Refused(E); end;
end;

procedure TAreasApi.Ocupar(const Lugar: TMAPasLugar);
begin
  try
    H.OccupySlotCmd(Lugar);
  except on E: Exception do H.Refused(E); end;
end;

procedure TAreasApi.Limpar(const Area: string);
begin
  try
    H.ClearAreaCmd(Area);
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

function RecordDecl(const AType: string): string;
var I: Integer;
begin
  Result := 'record ';
  for I := 0 to High(MA_PAS_FIELDS) do
    if MA_PAS_FIELDS[I].Obj = AType then Result := Result + MA_PAS_FIELDS[I].Decl + '; ';
  Result := Result + 'end';
end;

function CompilerUses(Sender: TPSPascalCompiler; const Name: tbtString): Boolean;
var I, K: Integer; C: TPSCompileTimeClass;
begin
  { so SYSTEM: nenhuma outra unit existe para o programa }
  Result := Name = 'SYSTEM';
  if not Result then Exit;
  Sender.AddTypeS('TObjeto', RecordDecl('TObjeto'));
  Sender.AddTypeS('TObjetos', 'array of TObjeto');
  Sender.AddTypeS('TLugar', RecordDecl('TLugar'));
  Sender.AddTypeS('TTrajetoria', RecordDecl('TTrajetoria'));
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
  FApi[3] := TCameraApi.Create; TCameraApi(FApi[3]).H := Self;
  FApi[4] := TVisaoApi.Create; TVisaoApi(FApi[4]).H := Self;
  FApi[5] := TAreasApi.Create; TAreasApi(FApi[5]).H := Self;
  FRuntimeAreas := TList.Create;
end;

destructor TMAPascal.Destroy;
var I: Integer;
begin
  CloseActiveCamera;
  ClearRuntimeAreas;
  FreeAndNil(FRuntimeAreas);
  FreeAndNil(FCapturedImg);
  FreeAndNil(FOwnedVision);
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
  FLastMotionEndTick := GetTickCount64;
  { pausa pedida durante o movimento }
  HoldWhilePaused;
end;

{ no braco real vale a ordem do protocolo, e nao a do perfil escolhido }
function TMAPascal.OneByOne: Boolean;
begin
  if FDriver is TMATableDriver then Result := TMATableDriver(FDriver).SequentialJoints
  else Result := SequentialJoints;
end;

procedure TMAPascal.MoveTo(const ATarget: TAIRobotJointValues);
var Err: string;
begin
  if not Ready then Exit;
  { antes de mandar: nada se moveu e o programa pode tratar a recusa }
  if not DriverPathAboveTable(FDriver, ATarget, SequentialJoints, Err) then Refuse(Err);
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
  if OneByOne then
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

function TMAPascal.EnsureVision: TMAVisionStore;
var Err: string;
begin
  if FVision <> nil then
  begin
    FVisionLoadErr := '';
    Exit(FVision);
  end;
  if FOwnedVision = nil then
  begin
    FOwnedVision := TMAVisionStore.Create;
    if FileExists(TMAVisionStore.DefaultFilePath) and (not FOwnedVision.LoadFromFile(Err)) then
    begin
      FVisionLoadErr := Err;
      if Assigned(FOnLog) then FOnLog('Erro ao ler visao: ' + Err);
    end;
  end;
  Result := FOwnedVision;
end;

procedure TMAPascal.ClearRuntimeAreas;
var I: Integer;
begin
  if FRuntimeAreas = nil then Exit;
  for I := 0 to FRuntimeAreas.Count - 1 do
    TMAAreaEntry(FRuntimeAreas[I]).Free;
  FRuntimeAreas.Clear;
end;

function TMAPascal.FindProgramArea(const AName: string): TMAAreaEntry;
var
  I: Integer;
  N: string;
begin
  N := Trim(AName);
  for I := 0 to FRuntimeAreas.Count - 1 do
    if SameText(TMAAreaEntry(FRuntimeAreas[I]).Name, N) then
      Exit(TMAAreaEntry(FRuntimeAreas[I]));
  Result := EnsureVision.FindArea(N);
end;

function TMAPascal.CalcTrajectory(X, Y, Z, SafeZ: Double): TMAPasTrajetoria;
const
  LIFTS: array[0..3] of Double = (0, 10, 20, 40);
var
  From, W1, W2, W3, Q, PrevQ: TAIRobotJointValues;
  PStart, P1: TAIRobotPose;
  R: TAIRobotIKResult;
  ZTop, TryZ, Floor, MaxErr, Frac: Double;
  Idx, Segs, S, K, NWay, LiftIdx: Integer;
  TransferPts: array of TAIRobotJointValues;
  TransferOk: Boolean;
  SegErr, FirstErr: string;

  function CheckSegment(const AFrom, ATo: TAIRobotJointValues; AFloor, AMinSafeZ: Double;
    out AReason: string): Boolean;
  var I, StepK, Steps: Integer; ZT: Double;
  begin
    AReason := '';
    if Length(AFrom) = 0 then Exit(False);
    { o braco inteiro, e nao so a garra: a mesma conta que o movimento vai passar }
    if not JointPathAboveTable(FDriver.Model, AFrom, ATo, OneByOne, AReason) then Exit(False);
    Q := Copy(AFrom);
    if OneByOne then
    begin
      Steps := 20;
      for I := 0 to High(AFrom) do
        for StepK := 1 to Steps do
        begin
          Q[I] := AFrom[I] + (ATo[I] - AFrom[I]) * StepK / Steps;
          ZT := FDriver.Model.ForwardKinematics(Q).P.Z;
          if ZT < AFloor - 0.5 then
          begin
            AReason := Format('O caminho passa abaixo da mesa (Z=%.1f)', [ZT], FS);
            Exit(False);
          end;
          if (AMinSafeZ > 0) and (ZT < AMinSafeZ - 1.0) then
          begin
            AReason := Format('O caminho desce abaixo da altura segura %.1f (Z=%.1f)', [AMinSafeZ, ZT], FS);
            Exit(False);
          end;
        end;
    end
    else
    begin
      Steps := 40;
      for StepK := 1 to Steps do
      begin
        for I := 0 to High(AFrom) do Q[I] := AFrom[I] + (ATo[I] - AFrom[I]) * StepK / Steps;
        ZT := FDriver.Model.ForwardKinematics(Q).P.Z;
        if ZT < AFloor - 0.5 then
        begin
          AReason := Format('O caminho passa abaixo da mesa (Z=%.1f)', [ZT], FS);
          Exit(False);
        end;
        if (AMinSafeZ > 0) and (ZT < AMinSafeZ - 1.0) then
        begin
          AReason := Format('O caminho desce abaixo da altura segura %.1f (Z=%.1f)', [AMinSafeZ, ZT], FS);
          Exit(False);
        end;
      end;
    end;
    Result := True;
  end;

begin
  Result := Default(TMAPasTrajetoria);
  Result.X := X;
  Result.Y := Y;
  Result.Z := Z;
  { a tela mostra o caminho sem programa em execucao e sem o robo ligado }
  if (Length(FPreviewFrom) = 0) and not Ready then
  begin
    Result.Motivo := 'Robo nao esta pronto';
    Exit;
  end;
  if not (Finite(X) and Finite(Y) and Finite(Z) and Finite(SafeZ)) then
  begin
    Result.Motivo := 'Posicao invalida';
    Exit;
  end;
  if Z < 0 then
  begin
    Result.Motivo := Format('Z=%.1f fica abaixo da mesa', [Z], FS);
    Exit;
  end;
  if SafeZ < 0 then
  begin
    Result.Motivo := Format('Altura segura %.1f fica abaixo da mesa', [SafeZ], FS);
    Exit;
  end;
  if Length(FPreviewFrom) > 0 then From := Copy(FPreviewFrom) else From := Pose;
  PStart := FDriver.Model.ForwardKinematics(From);
  ZTop := Max(SafeZ, Max(Z, PStart.P.Z));
  Floor := Min(0, PStart.P.Z);
  TransferOk := False;
  SegErr := '';
  FirstErr := '';
  MaxErr := 0;

  { destino fora do alcance: nenhum caminho resolve, e tentar todos demora }
  R := SolveInverseKinematics(FDriver.Model, Vec3(X, Y, Z), From);
  if not R.Success then
  begin
    Result.Motivo := R.Reason;
    Exit;
  end;

  for LiftIdx := 0 to High(LIFTS) do
  begin
    { o motivo mostrado e o da altura pedida, nao o da ultima tentativa }
    if FirstErr = '' then FirstErr := SegErr;
    TryZ := ZTop + LIFTS[LiftIdx];
    MaxErr := 0;
    TransferOk := False;
    R := SolveInverseKinematics(FDriver.Model, Vec3(PStart.P.X, PStart.P.Y, TryZ), From);
    if not R.Success then
    begin
      if SegErr = '' then SegErr := R.Reason;
      System.Continue;
    end;
    W1 := R.Joints;
    MaxErr := Max(MaxErr, R.PositionErrorMm);
    if not CheckSegment(From, W1, Floor, 0, SegErr) then System.Continue;

    R := SolveInverseKinematics(FDriver.Model, Vec3(X, Y, TryZ), W1);
    if not R.Success then
    begin
      SegErr := Format('Acima do destino, na altura %.1f: %s', [TryZ, R.Reason], FS);
      System.Continue;
    end;

    P1 := FDriver.Model.ForwardKinematics(W1);
    TransferPts := nil;
    Segs := 1;
    while Segs <= 8 do
    begin
      { a conta demora: a tela e o PARAR continuam atendidos }
      if Length(FPreviewFrom) = 0 then
      begin
        Pump;
        if FHalted then begin Result.Motivo := 'Interrompido'; Exit; end;
      end;
      SetLength(TransferPts, Segs);
      PrevQ := W1;
      TransferOk := True;
      for S := 1 to Segs do
      begin
        Frac := S / Segs;
        R := SolveInverseKinematics(FDriver.Model,
          Vec3(P1.P.X + (X - P1.P.X) * Frac, P1.P.Y + (Y - P1.P.Y) * Frac, TryZ), PrevQ);
        if not R.Success then
        begin
          SegErr := R.Reason;
          TransferOk := False;
          Break;
        end;
        if not CheckSegment(PrevQ, R.Joints, 0, SafeZ, SegErr) then
        begin
          TransferOk := False;
          Break;
        end;
        TransferPts[S - 1] := R.Joints;
        PrevQ := R.Joints;
        MaxErr := Max(MaxErr, R.PositionErrorMm);
      end;
      if TransferOk then Break;
      Segs := Segs * 2;
    end;
    if not TransferOk then System.Continue;

    W2 := TransferPts[High(TransferPts)];
    R := SolveInverseKinematics(FDriver.Model, Vec3(X, Y, Z), W2);
    if not R.Success then
    begin
      SegErr := R.Reason;
      TransferOk := False;
      System.Continue;
    end;
    W3 := R.Joints;
    MaxErr := Max(MaxErr, R.PositionErrorMm);
    if not CheckSegment(W2, W3, 0, 0, SegErr) then
    begin
      TransferOk := False;
      System.Continue;
    end;
    Break;
  end;

  if not TransferOk then
  begin
    if FirstErr = '' then FirstErr := SegErr;
    if FirstErr = '' then FirstErr := 'Nao ha caminho ate a posicao';
    Result.Motivo := FirstErr;
    Exit;
  end;

  Inc(FNextTrajId);
  Idx := Length(FTrajectories);
  SetLength(FTrajectories, Idx + 1);
  FTrajectories[Idx].Id := FNextTrajId;
  FTrajectories[Idx].StartJoints := Copy(From);
  NWay := 1 + Length(TransferPts) + 1;
  SetLength(FTrajectories[Idx].Waypoints, NWay);
  FTrajectories[Idx].Waypoints[0] := W1;
  for K := 0 to High(TransferPts) do
    FTrajectories[Idx].Waypoints[1 + K] := TransferPts[K];
  FTrajectories[Idx].Waypoints[NWay - 1] := W3;
  FTrajectories[Idx].Valid := True;

  Result.Id := FNextTrajId;
  Result.Valida := True;
  Result.Erro := MaxErr;
  Result.Motivo := '';
end;

function TMAPascal.PreviewTrajectory(const AFrom: TAIRobotJointValues; X, Y, Z, SafeZ: Double;
  out APts: TAIRobotVec3Array; out AReason: string): Boolean;
var
  T: TMAPasTrajetoria;
  Idx, K, J, StepK, Steps, N: Integer;
  PrevQ, Q: TAIRobotJointValues;

  procedure AddPt(const AQ: TAIRobotJointValues);
  var M: Integer;
  begin
    M := Length(APts);
    SetLength(APts, M + 1);
    APts[M] := FDriver.Model.ForwardKinematics(AQ).P;
  end;

begin
  Result := False;
  SetLength(APts, 0);
  AReason := '';
  if (FDriver = nil) or (FDriver.Model = nil) then
  begin
    AReason := 'Modelo do robo indisponivel.';
    Exit;
  end;
  if Busy then
  begin
    AReason := 'Um programa ja esta em execucao';
    Exit;
  end;
  if Length(AFrom) <> FDriver.Model.JointCount then
  begin
    AReason := 'Posicao atual desconhecida';
    Exit;
  end;
  FPreviewFrom := Copy(AFrom);
  try
    T := CalcTrajectory(X, Y, Z, SafeZ);
  finally FPreviewFrom := nil; end;
  if not T.Valida then
  begin
    AReason := T.Motivo;
    Exit;
  end;
  Idx := -1;
  for K := High(FTrajectories) downto 0 do
    if FTrajectories[K].Id = T.Id then begin Idx := K; Break; end;
  if Idx < 0 then
  begin
    AReason := 'Trajetoria calculada nao encontrada.';
    Exit;
  end;
  PrevQ := Copy(FTrajectories[Idx].StartJoints);
  AddPt(PrevQ);
  for K := 0 to High(FTrajectories[Idx].Waypoints) do
  begin
    Q := Copy(PrevQ);
    if OneByOne then
    begin
      Steps := 8;
      for J := 0 to High(PrevQ) do
        for StepK := 1 to Steps do
        begin
          Q[J] := PrevQ[J] + (FTrajectories[Idx].Waypoints[K][J] - PrevQ[J]) * StepK / Steps;
          AddPt(Q);
        end;
    end
    else
    begin
      Steps := 10;
      for StepK := 1 to Steps do
      begin
        for J := 0 to High(PrevQ) do
          Q[J] := PrevQ[J] + (FTrajectories[Idx].Waypoints[K][J] - PrevQ[J]) * StepK / Steps;
        AddPt(Q);
      end;
    end;
    PrevQ := Copy(FTrajectories[Idx].Waypoints[K]);
  end;
  N := Length(FTrajectories);
  if Idx = N - 1 then SetLength(FTrajectories, N - 1);
  Result := Length(APts) >= 2;
end;

procedure TMAPascal.FollowTrajectory(const T: TMAPasTrajetoria);
var
  I, K, Found: Integer;
  Cur: TAIRobotJointValues;
begin
  if not Ready then Exit;
  if not T.Valida then
    Refuse('Trajetoria invalida: ' + T.Motivo);
  Found := -1;
  for I := 0 to High(FTrajectories) do
    if FTrajectories[I].Id = T.Id then
    begin
      Found := I;
      Break;
    end;
  if (Found < 0) or (not FTrajectories[Found].Valid) then
    Refuse('Trajetoria nao encontrada ou expirada');
  Cur := Pose;
  if Length(Cur) <> Length(FTrajectories[Found].StartJoints) then
    Refuse('O robo mudou de configuracao depois de Calcular');
  for K := 0 to High(Cur) do
    if Abs(Cur[K] - FTrajectories[Found].StartJoints[K]) > 0.5 then
      Refuse('O robo mudou de posicao depois de Calcular; calcule novamente');
  for I := 0 to High(FTrajectories[Found].Waypoints) do
  begin
    if FHalted then Exit;
    MoveTo(FTrajectories[Found].Waypoints[I]);
  end;
end;

procedure TMAPascal.CloseActiveCamera;
begin
  if FActiveCamSource <> nil then
  begin
    FActiveCamSource.Close;
    if FActiveCamOwned then FActiveCamSource.Free;
    FActiveCamSource := nil;
  end;
  FActiveCamOwned := False;
  FActiveCamName := '';
end;

procedure TMAPascal.UseCamera(const AName: string);
var
  V: TMAVisionStore;
  Entry: TMACameraEntry;
  Src: TMACameraSource;
  Owned: Boolean;
  Err: string;
begin
  V := EnsureVision;
  if FVisionLoadErr <> '' then Refuse(FVisionLoadErr);
  Entry := V.FindCamera(AName);
  if Entry = nil then
    Refuse(Format('Camera "%s" nao cadastrada', [AName]));
  CloseActiveCamera;
  FHasCaptured := False;
  Src := V.AcquireCameraSource(AName, Owned, Err);
  if Src = nil then
    Refuse(Err);
  if not Src.Open then
  begin
    Err := Src.LastError;
    if Owned then Src.Free;
    if Err = '' then Err := 'Nao foi possivel abrir a camera';
    Refuse(Err);
  end;
  FActiveCamName := AName;
  FActiveCamSource := Src;
  FActiveCamOwned := Owned;
  FCapturedSim := Src.IsSimulated;
end;

function TMAPascal.CaptureCamera: Boolean;
var
  T0, NowTick, FrameAge: QWord;
begin
  Result := False;
  if FActiveCamSource = nil then
    Refuse('Nenhuma camera selecionada; chame Camera.Usar antes');
  FHasCaptured := False;
  T0 := GetTickCount64;
  repeat
    if FActiveCamSource.Grab then
    begin
      NowTick := GetTickCount64;
      FrameAge := FActiveCamSource.FrameAgeMs;
      { exige quadro tirado depois do fim do ultimo movimento }
      if (FLastMotionEndTick = 0) or
         ((NowTick >= FrameAge) and (NowTick - FrameAge >= FLastMotionEndTick)) then
      begin
        if FCapturedImg = nil then FCapturedImg := TAIVisionImage.Create(1, 1);
        if not FActiveCamSource.ReadFrame(FCapturedImg, FCapturedDepth) then Exit(False);
        FCapturedAgeMs := FrameAge;
        FCapturedAtTick := NowTick;
        FCapturedSim := FActiveCamSource.IsSimulated;
        FHasCaptured := True;
        Exit(True);
      end;
    end;
    if (FLastMotionEndTick = 0) or (GetTickCount64 - T0 >= MA_MAX_IMAGE_AGE_MS) then Break;
    Pump;
    if FHalted then Exit(False);
    Sleep(10);
  until False;
end;

function TMAPascal.DetectObjects(const AObjName, AAreaName: string; AAll: Boolean;
  AHeightMm: Double): TMAPasObjetos;
var
  V: TMAVisionStore;
  Entry: TMACameraEntry;
  AreaEntry: TMAAreaEntry;
  AgeMs: QWord;
  Det: TAIDetectedObjects;
  Err: string;
  I, K, N, CatIdx: Integer;
  UseH, TolDist, TolW, TolL: Double;
  Ignored: Boolean;
begin
  Result := nil;
  V := EnsureVision;
  if (FActiveCamSource = nil) or (not FHasCaptured) or (FCapturedImg = nil) then
    Refuse('Nenhuma imagem capturada; chame Camera.Capturar antes');
  AgeMs := FCapturedAgeMs + (GetTickCount64 - FCapturedAtTick);
  if FActiveCamSource.FrameAgeMs > AgeMs then AgeMs := FActiveCamSource.FrameAgeMs;
  if AgeMs > MA_MAX_IMAGE_AGE_MS then
    Refuse(Format('Imagem antiga (%d ms); capture novamente', [AgeMs]));
  if (not FDriver.Simulated) and FCapturedSim then
    Refuse('Imagem simulada nao pode ser usada com o robo real');
  Entry := V.FindCamera(FActiveCamName);
  if Entry = nil then
    Refuse(Format('Camera "%s" nao cadastrada', [FActiveCamName]));
  if not Entry.Calibration.Valid then
    Refuse(Format('Camera "%s" nao esta calibrada', [FActiveCamName]));
  if not Entry.Calibration.MatchesImage(FCapturedImg.Width, FCapturedImg.Height) then
    Refuse(Format('Resolucao da imagem (%dx%d) difere da calibracao', [FCapturedImg.Width, FCapturedImg.Height]));
  AreaEntry := FindProgramArea(AAreaName);
  if AreaEntry = nil then
    Refuse(Format('Area "%s" nao definida', [AAreaName]));
  if (not Entry.HasEmptyTable) or (Entry.EmptyImage = nil) then
    Refuse(Format('Camera "%s" nao tem foto da mesa vazia', [FActiveCamName]));

  if not AAll then
  begin
    CatIdx := V.Catalog.IndexOf(AObjName);
    if CatIdx < 0 then
      Refuse(Format('Objeto "%s" nao ensinado no catalogo', [AObjName]));
    UseH := V.Catalog[CatIdx].Height;
    if (UseH <= 0) and ((not FActiveCamSource.HasDepth) or (Length(FCapturedDepth) = 0)) then
      Refuse(Format('Objeto "%s" sem altura cadastrada e camera sem profundidade', [AObjName]));
  end
  else
  begin
    if (not Finite(AHeightMm)) or (AHeightMm < 0) then
      Refuse('Altura do objeto invalida');
    if (AHeightMm = 0) and ((not FActiveCamSource.HasDepth) or (Length(FCapturedDepth) = 0)) then
      Refuse('Informe a altura do objeto quando a camera nao mede profundidade');
    UseH := AHeightMm;
  end;

  V.Detector.SetEmptyTable(Entry.EmptyImage, Entry.EmptyDepth);
  if Entry.HasLensPos then
    V.Detector.SetCamera(Entry.CamX, Entry.CamY, Entry.CamZ)
  else
    V.Detector.ClearCamera;
  if not V.Detector.Detect(FCapturedImg, FCapturedDepth, Entry.Calibration,
    AreaEntry.Points, UseH, V.Catalog, Det, Err) then
    Refuse(Err);

  N := 0;
  SetLength(Result, Length(Det));
  for I := 0 to High(Det) do
  begin
    Ignored := False;
    for K := 0 to High(FIgnoredObjs) do
    begin
      TolDist := Max(15.0, 0.5 * Max(FIgnoredObjs[K].Width, FIgnoredObjs[K].Length));
      TolW := Max(10.0, 0.35 * Max(FIgnoredObjs[K].Width, 1.0));
      TolL := Max(10.0, 0.35 * Max(FIgnoredObjs[K].Length, 1.0));
      if (Hypot(Det[I].X - FIgnoredObjs[K].X, Det[I].Y - FIgnoredObjs[K].Y) <= TolDist) and
         (Abs(Det[I].Width - FIgnoredObjs[K].Width) <= TolW) and
         (Abs(Det[I].Length - FIgnoredObjs[K].Length) <= TolL) then
      begin
        Ignored := True;
        Break;
      end;
    end;
    if (not Ignored) and (AAll or SameText(Det[I].Name, AObjName)) then
    begin
      Result[N].Id := Det[I].Id;
      Result[N].Nome := Det[I].Name;
      Result[N].X := Det[I].X;
      Result[N].Y := Det[I].Y;
      Result[N].Z := Det[I].Height;
      Result[N].Angulo := Det[I].Angle;
      Result[N].Largura := Det[I].Width;
      Result[N].Comprimento := Det[I].Length;
      Result[N].Altura := Det[I].Height;
      Result[N].Confianca := Det[I].Confidence;
      Result[N].Duvidoso := Det[I].Doubtful;
      Inc(N);
    end;
  end;
  SetLength(Result, N);
end;

procedure TMAPascal.IgnoreObject(const AObj: TMAPasObjeto; const AReason: string);
var I, N: Integer;
begin
  if (AObj.Id <= 0) or (not Finite(AObj.X)) or (not Finite(AObj.Y)) then
    Refuse('Objeto invalido para ignorar');
  for I := 0 to High(FIgnoredObjs) do
    if Hypot(FIgnoredObjs[I].X - AObj.X, FIgnoredObjs[I].Y - AObj.Y) <= 5.0 then Exit;
  N := Length(FIgnoredObjs);
  SetLength(FIgnoredObjs, N + 1);
  FIgnoredObjs[N].X := AObj.X;
  FIgnoredObjs[N].Y := AObj.Y;
  FIgnoredObjs[N].Width := AObj.Largura;
  FIgnoredObjs[N].Length := AObj.Comprimento;
  if (AReason <> '') and Assigned(FOnLog) then
    FOnLog(Format('Objeto %d ignorado: %s', [AObj.Id, AReason]));
end;

procedure TMAPascal.DefineAreaCmd(const AName: string; const APts: array of Double);
var
  V: TMAVisionStore;
  Poly: TAIPolygon2D;
  I: Integer;
  N, Err: string;
  Entry: TMAAreaEntry;
begin
  V := EnsureVision;
  N := Trim(AName);
  if N = '' then Refuse('Nome da area nao pode ser vazio');
  if (Length(APts) < 6) or Odd(Length(APts)) then
    Refuse('Area precisa de pelo menos 3 pares de coordenadas X, Y');
  SetLength(Poly, Length(APts) div 2);
  for I := 0 to High(Poly) do
  begin
    if not (Finite(APts[2 * I]) and Finite(APts[2 * I + 1])) then
      Refuse('Coordenada da area invalida');
    Poly[I].X := APts[2 * I];
    Poly[I].Y := APts[2 * I + 1];
  end;
  if not V.ValidateAreaPolygon(Poly, Err) then
    Refuse(Err);
  Entry := nil;
  for I := 0 to FRuntimeAreas.Count - 1 do
    if SameText(TMAAreaEntry(FRuntimeAreas[I]).Name, N) then
    begin
      Entry := TMAAreaEntry(FRuntimeAreas[I]);
      Break;
    end;
  if Entry = nil then
  begin
    Entry := TMAAreaEntry.Create;
    Entry.Name := N;
    FRuntimeAreas.Add(Entry);
  end;
  Entry.Points := Poly;
end;

function TMAPascal.FreeSlotCmd(const AAreaName: string; const AObj: TMAPasObjeto;
  AClearance: Double): TMAPasLugar;
var
  V: TMAVisionStore;
  Area: TMAAreaEntry;
  SlotId: Integer;
  SX, SY: Double;
  Err: string;
begin
  Result := Default(TMAPasLugar);
  Result.Area := AAreaName;
  V := EnsureVision;
  Area := FindProgramArea(AAreaName);
  if Area = nil then
    Refuse(Format('Area "%s" nao definida', [AAreaName]));
  if (not Finite(AObj.Largura)) or (not Finite(AObj.Comprimento)) or
     (AObj.Largura <= 0) or (AObj.Comprimento <= 0) then
    Refuse('Dimensoes do objeto invalidas para buscar lugar');
  if (not Finite(AClearance)) or (AClearance < 0) then
    Refuse('Folga invalida');
  if V.FindFreeSlotInPolygon(Area.Name, Area.Points, AObj.Largura, AObj.Comprimento, AClearance, SlotId, SX, SY, Err) then
  begin
    Result.Id := SlotId;
    Result.Area := AAreaName;
    Result.X := SX;
    Result.Y := SY;
    Result.Livre := True;
  end
  else
  begin
    Result.Id := 0;
    Result.Livre := False;
  end;
end;

procedure TMAPascal.OccupySlotCmd(const ASlot: TMAPasLugar);
var V: TMAVisionStore;
begin
  V := EnsureVision;
  if (not ASlot.Livre) or (ASlot.Id <= 0) then
    Refuse('Lugar invalido ou ja ocupado');
  if FindProgramArea(ASlot.Area) = nil then
    Refuse(Format('Area "%s" nao definida', [ASlot.Area]));
  V.OccupySlot(ASlot.Area, ASlot.Id, ASlot.X, ASlot.Y, 0);
end;

procedure TMAPascal.ClearAreaCmd(const AAreaName: string);
var V: TMAVisionStore;
begin
  V := EnsureVision;
  if (AAreaName <> '') and (FindProgramArea(AAreaName) = nil) then
    Refuse(Format('Area "%s" nao definida', [AAreaName]));
  V.ClearRuntimeSlots(AAreaName);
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

procedure TMAPascal.CheckVisionNames(const ASource: string);
type
  TConstStr = record Name, Val: string; end;
var
  V: TMAVisionStore;
  Consts: array of TConstStr;
  DefAreas: TStringList;
  P, N, Line, Depth: Integer;
  InConst: Boolean;

  procedure AddWarn(ALine: Integer; const ATxt: string);
  var K: Integer;
  begin
    K := Length(FMessages);
    SetLength(FMessages, K + 1);
    FMessages[K].Line := ALine;
    FMessages[K].Col := 1;
    FMessages[K].IsError := False;
    FMessages[K].Text := ATxt;
  end;

  procedure SkipWS;
  var C: Char;
  begin
    while P <= N do
    begin
      C := ASource[P];
      if C = #10 then begin Inc(Line); Inc(P); end
      else if C in [' ', #9, #13] then Inc(P)
      else if (C = '/') and (P < N) and (ASource[P + 1] = '/') then
      begin
        while (P <= N) and (ASource[P] <> #10) do Inc(P);
      end
      else if C = '{' then
      begin
        Inc(P);
        while (P <= N) and (ASource[P] <> '}') do
        begin
          if ASource[P] = #10 then Inc(Line);
          Inc(P);
        end;
        if P <= N then Inc(P);
      end
      else if (C = '(') and (P < N) and (ASource[P + 1] = '*') then
      begin
        Inc(P, 2);
        while P <= N do
        begin
          if ASource[P] = #10 then Inc(Line);
          if (ASource[P] = '*') and (P < N) and (ASource[P + 1] = ')') then
          begin
            Inc(P, 2);
            Break;
          end;
          Inc(P);
        end;
      end
      else
        Break;
    end;
  end;

  function ReadIdent: string;
  var StartP: Integer;
  begin
    StartP := P;
    while (P <= N) and (ASource[P] in ['A'..'Z', 'a'..'z', '0'..'9', '_']) do Inc(P);
    Result := Copy(ASource, StartP, P - StartP);
  end;

  function ReadStrLit: string;
  begin
    Result := '';
    if (P > N) or (ASource[P] <> '''') then Exit;
    Inc(P);
    while P <= N do
    begin
      if ASource[P] = '''' then
      begin
        if (P < N) and (ASource[P + 1] = '''') then
        begin
          Result := Result + '''';
          Inc(P, 2);
        end
        else
        begin
          Inc(P);
          Exit;
        end;
      end
      else
      begin
        if ASource[P] = #10 then Inc(Line);
        Result := Result + ASource[P];
        Inc(P);
      end;
    end;
  end;

  function ResolveArg(const ARaw: string; out AVal: string): Boolean;
  var S: string; I, K: Integer;
  begin
    S := Trim(ARaw);
    AVal := '';
    if (Length(S) >= 2) and (S[1] = '''') and (S[Length(S)] = '''') then
    begin
      I := 2;
      while I <= Length(S) - 1 do
      begin
        if (S[I] = '''') and (I + 1 <= Length(S) - 1) and (S[I + 1] = '''') then
        begin
          AVal := AVal + '''';
          Inc(I, 2);
        end
        else if S[I] = '''' then
          Exit(False)
        else
        begin
          AVal := AVal + S[I];
          Inc(I);
        end;
      end;
      Exit(True);
    end;
    for K := 0 to High(Consts) do
      if SameText(Consts[K].Name, S) then
      begin
        AVal := Consts[K].Val;
        Exit(True);
      end;
    Result := False;
  end;

  procedure ReadCallArgs(var AP, ALine: Integer; out AArgs: TStringList);
  var
    ParDepth, BrkDepth: Integer;
    Cur: string;
    C: Char;
  begin
    AArgs := TStringList.Create;
    while (AP <= N) and (ASource[AP] in [' ', #9, #13, #10]) do
    begin
      if ASource[AP] = #10 then Inc(ALine);
      Inc(AP);
    end;
    if (AP > N) or (ASource[AP] <> '(') then Exit;
    Inc(AP);
    ParDepth := 1; BrkDepth := 0; Cur := '';
    while (AP <= N) and (ParDepth > 0) do
    begin
      C := ASource[AP];
      if C = '''' then
      begin
        Cur := Cur + C;
        Inc(AP);
        while AP <= N do
        begin
          C := ASource[AP];
          Cur := Cur + C;
          if C = #10 then Inc(ALine);
          Inc(AP);
          if C = '''' then
          begin
            if (AP <= N) and (ASource[AP] = '''') then
            begin
              Cur := Cur + '''';
              Inc(AP);
            end
            else
              Break;
          end;
        end;
      end
      else if C = ')' then
      begin
        Dec(ParDepth);
        if ParDepth > 0 then Cur := Cur + C;
        Inc(AP);
      end
      else if (C = ',') and (ParDepth = 1) and (BrkDepth = 0) then
      begin
        AArgs.Add(Trim(Cur));
        Cur := '';
        Inc(AP);
      end
      else
      begin
        if C = #10 then Inc(ALine)
        else if C = '(' then Inc(ParDepth)
        else if C = '[' then Inc(BrkDepth)
        else if C = ']' then Dec(BrkDepth);
        Cur := Cur + C;
        Inc(AP);
      end;
    end;
    if Trim(Cur) <> '' then AArgs.Add(Trim(Cur));
  end;

  function AreaExists(const AName: string): Boolean;
  var I: Integer;
  begin
    if V.FindArea(AName) <> nil then Exit(True);
    for I := 0 to DefAreas.Count - 1 do
      if SameText(DefAreas[I], AName) then Exit(True);
    Result := False;
  end;

var
  Tok, Meth, Val1, Val2: string;
  Args: TStringList;
  CallLine, K: Integer;
begin
  V := EnsureVision;
  DefAreas := TStringList.Create;
  Consts := nil;
  try
    P := 1; N := Length(ASource); Line := 1; Depth := 0; InConst := False;
    while P <= N do
    begin
      SkipWS;
      if P > N then Break;
      if ASource[P] = '''' then
      begin
        ReadStrLit;
        System.Continue;
      end;
      if ASource[P] in ['A'..'Z', 'a'..'z', '_'] then
      begin
        Tok := ReadIdent;
        if SameText(Tok, 'begin') then begin Inc(Depth); InConst := False; end
        else if SameText(Tok, 'end') then Dec(Depth)
        else if (Depth = 0) and SameText(Tok, 'const') then InConst := True
        else if (Depth = 0) and (SameText(Tok, 'var') or SameText(Tok, 'type') or
                 SameText(Tok, 'procedure') or SameText(Tok, 'function')) then InConst := False
        else if InConst then
        begin
          SkipWS;
          if (P <= N) and (ASource[P] = '=') then
          begin
            Inc(P); SkipWS;
            if (P <= N) and (ASource[P] = '''') then
            begin
              K := Length(Consts);
              SetLength(Consts, K + 1);
              Consts[K].Name := Tok;
              Consts[K].Val := ReadStrLit;
            end;
          end;
          System.Continue;
        end;
        SkipWS;
        if (P <= N) and (ASource[P] = '.') then
        begin
          Inc(P); SkipWS;
          Meth := ReadIdent;
          CallLine := Line;
          if SameText(Tok, 'Camera') and SameText(Meth, 'Usar') then
          begin
            ReadCallArgs(P, Line, Args);
            try
              if (Args.Count >= 1) and ResolveArg(Args[0], Val1) then
              begin
                if V.FindCamera(Val1) = nil then
                  AddWarn(CallLine, Format('Aviso: camera "%s" nao cadastrada', [Val1]));
              end
              else
                AddWarn(CallLine, 'Aviso: nome da camera nao pode ser conferido');
            finally Args.Free; end;
          end
          else if SameText(Tok, 'Areas') and SameText(Meth, 'Definir') then
          begin
            ReadCallArgs(P, Line, Args);
            try
              if (Args.Count >= 1) and ResolveArg(Args[0], Val1) then
                DefAreas.Add(Val1)
              else
                AddWarn(CallLine, 'Aviso: nome da area em Definir nao pode ser conferido');
            finally Args.Free; end;
          end
          else if SameText(Tok, 'Visao') and SameText(Meth, 'Detectar') then
          begin
            ReadCallArgs(P, Line, Args);
            try
              if (Args.Count >= 1) and ResolveArg(Args[0], Val1) then
              begin
                if V.Catalog.IndexOf(Val1) < 0 then
                  AddWarn(CallLine, Format('Aviso: objeto "%s" nao ensinado no catalogo', [Val1]));
              end
              else
                AddWarn(CallLine, 'Aviso: nome do objeto nao pode ser conferido');
              if (Args.Count >= 2) and ResolveArg(Args[1], Val2) then
              begin
                if not AreaExists(Val2) then
                  AddWarn(CallLine, Format('Aviso: area "%s" nao definida', [Val2]));
              end
              else
                AddWarn(CallLine, 'Aviso: nome da area nao pode ser conferido');
            finally Args.Free; end;
          end
          else if SameText(Tok, 'Visao') and SameText(Meth, 'DetectarTodos') then
          begin
            ReadCallArgs(P, Line, Args);
            try
              if (Args.Count >= 1) and ResolveArg(Args[0], Val1) then
              begin
                if not AreaExists(Val1) then
                  AddWarn(CallLine, Format('Aviso: area "%s" nao definida', [Val1]));
              end
              else
                AddWarn(CallLine, 'Aviso: nome da area nao pode ser conferido');
            finally Args.Free; end;
          end
          else if SameText(Tok, 'Areas') and
                  (SameText(Meth, 'LugarLivre') or SameText(Meth, 'Limpar')) then
          begin
            ReadCallArgs(P, Line, Args);
            try
              if (Args.Count >= 1) and ResolveArg(Args[0], Val1) then
              begin
                if not (SameText(Meth, 'Limpar') and (Val1 = '')) and (not AreaExists(Val1)) then
                  AddWarn(CallLine, Format('Aviso: area "%s" nao definida', [Val1]));
              end
              else
                AddWarn(CallLine, 'Aviso: nome da area nao pode ser conferido');
            finally Args.Free; end;
          end;
        end;
      end
      else
        Inc(P);
    end;
  finally
    DefAreas.Free;
  end;
end;

function TMAPascal.Check(const ASource: string): Boolean;
var A, B: tbtString;
begin
  if Busy then begin FMessage := 'Um programa ja esta em execucao'; Exit(False); end;
  Result := Compile(ASource, A, B);
  if Result then
  begin
    FMessage := '';
    CheckVisionNames(ASource);
  end;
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
  FTrajectories := nil; FNextTrajId := 0;
  FIgnoredObjs := nil; FHasCaptured := False; FLastMotionEndTick := 0;
  ClearRuntimeAreas;
  CloseActiveCamera;
  FLastPump := GetTickCount64;
  FDeadline := FLastPump + FMaxRunMs;
  FExec := TPSDebugExec.Create;
  FImporter := TPSRuntimeClassImporter.Create;
  try
    FExec.Id := Self;
    C := FImporter.Add2(TRoboApi, 'TROBO');
    C.RegisterMethod(@TRoboApi.Velocidade, 'Velocidade'); C.RegisterMethod(@TRoboApi.MoverPara, 'MoverPara');
    C.RegisterMethod(@TRoboApi.MoverJunta, 'MoverJunta'); C.RegisterMethod(@TRoboApi.MoverJuntas, 'MoverJuntas');
    C.RegisterMethod(@TRoboApi.Calcular, 'Calcular'); C.RegisterMethod(@TRoboApi.Seguir, 'Seguir');
    C.RegisterMethod(@TRoboApi.Inicio, 'Inicio'); C.RegisterMethod(@TRoboApi.X, 'X');
    C.RegisterMethod(@TRoboApi.Y, 'Y'); C.RegisterMethod(@TRoboApi.Z, 'Z');
    C.RegisterMethod(@TRoboApi.Comando, 'Comando');
    C := FImporter.Add2(TGarraApi, 'TGARRA');
    C.RegisterMethod(@TGarraApi.Abrir, 'Abrir'); C.RegisterMethod(@TGarraApi.Fechar, 'Fechar');
    C.RegisterMethod(@TGarraApi.Posicionar, 'Posicionar');
    C := FImporter.Add2(TEsteiraApi, 'TESTEIRA');
    C.RegisterMethod(@TEsteiraApi.MoverPara, 'MoverPara'); C.RegisterMethod(@TEsteiraApi.Posicao, 'Posicao');
    C := FImporter.Add2(TCameraApi, 'TCAMERA');
    C.RegisterMethod(@TCameraApi.Usar, 'Usar'); C.RegisterMethod(@TCameraApi.Capturar, 'Capturar');
    C := FImporter.Add2(TVisaoApi, 'TVISAO');
    C.RegisterMethod(@TVisaoApi.Detectar, 'Detectar');
    C.RegisterMethod(@TVisaoApi.DetectarTodos, 'DetectarTodos');
    C.RegisterMethod(@TVisaoApi.Ignorar, 'Ignorar');
    C := FImporter.Add2(TAreasApi, 'TAREAS');
    C.RegisterMethod(@TAreasApi.Definir, 'Definir');
    C.RegisterMethod(@TAreasApi.LugarLivre, 'LugarLivre');
    C.RegisterMethod(@TAreasApi.Ocupar, 'Ocupar');
    C.RegisterMethod(@TAreasApi.Limpar, 'Limpar');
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
    CloseActiveCamera;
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

function TMAPascal.ReadVariables(out AVars: TMAPasVariables): Boolean;
var
  I, N: Integer;
  Names: TIfStringList;
  PV: PIfVariant;

  procedure AppendList(AList: TIfStringList; IsGlobal: Boolean);
  var
    K: Integer;
    UName, TName, ValStr: string;
  begin
    if AList = nil then Exit;
    for K := 0 to AList.Count - 1 do
    begin
      if IsGlobal then
      begin
        UName := UpperCase(AList[K]);
        if (UName = 'ROBO') or (UName = 'GARRA') or (UName = 'ESTEIRA') or
           (UName = 'CAMERA') or (UName = 'VISAO') or (UName = 'AREAS') or
           (UName = 'RESULT') then
          System.Continue;
        PV := FExec.GetGlobalVar(Cardinal(K));
      end
      else if AList = FExec.CurrentProcParams then
        PV := FExec.GetProcParam(Cardinal(K))
      else
        PV := FExec.GetProcVar(Cardinal(K));
      if (PV = nil) or (PV^.FType = nil) then System.Continue;
      TName := string(PV^.FType.ExportName);
      try
        ValStr := string(PSVariantToString(NewTPSVariantIFC(PV, False), ''));
      except
        ValStr := '';
      end;
      N := Length(AVars);
      SetLength(AVars, N + 1);
      AVars[N].Name := string(AList[K]);
      AVars[N].TypeName := TName;
      AVars[N].Value := ValStr;
    end;
  end;

begin
  SetLength(AVars, 0);
  Result := (FState = mpsPaused) and (FExec <> nil);
  if not Result then Exit;
  Names := FExec.GlobalVarNames;
  AppendList(Names, True);
  AppendList(FExec.CurrentProcParams, False);
  AppendList(FExec.CurrentProcVars, False);
end;

procedure TMAPascal.FilterExecutableLines(const ASource: string;
  const ALines: array of Integer; out AAccepted: TMAPasIntArray);
{ quem diz onde ha comando e o compilador: registro #4 dos dados de depuracao
  (arquivo #1, rotina, posicao, posicao no texto, linha, coluna) }
var
  Code, Debug: tbtString; Msgs: TMAPasMessages; Msg: string;
  ErrL, ErrC, P, I, N: Integer; Row: Cardinal; Rows: array of Integer;

  procedure SkipNames;
  begin
    while (P <= Length(Debug)) and (Debug[P] <> #0) do Inc(P);
    Inc(P);
  end;

  function HasRow(ARow: Integer): Boolean;
  var K: Integer;
  begin
    for K := 0 to High(Rows) do if Rows[K] = ARow then Exit(True);
    Result := False;
  end;

begin
  AAccepted := nil; Rows := nil;
  if Length(ALines) = 0 then Exit;
  Msgs := FMessages; Msg := FMessage; ErrL := FErrorLine; ErrC := FErrorCol;
  try
    if not Compile(ASource, Code, Debug) then Exit;
  finally
    FMessages := Msgs; FMessage := Msg; FErrorLine := ErrL; FErrorCol := ErrC;
  end;
  P := 1;
  while P <= Length(Debug) do
  begin
    Inc(P);
    case Debug[P - 1] of
      #0, #1: SkipNames;
      #2, #3: begin Inc(P, 4); SkipNames; end;
      #4:
        begin
          while (P <= Length(Debug)) and (Debug[P] <> #1) do Inc(P);
          Inc(P, 1 + 4);
          if P + 15 > Length(Debug) then Break;
          Row := 0;
          Move(Debug[P + 8], Row, 4);
          Inc(P, 16);
          if not HasRow(Row) then
          begin
            SetLength(Rows, Length(Rows) + 1);
            Rows[High(Rows)] := Row;
          end;
        end;
    else
      Break;
    end;
  end;
  N := 0;
  SetLength(AAccepted, Length(ALines));
  for I := 0 to High(ALines) do
    if HasRow(ALines[I]) then begin AAccepted[N] := ALines[I]; Inc(N); end;
  SetLength(AAccepted, N);
end;

initialization
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  FS.ThousandSeparator := #0;
end.
