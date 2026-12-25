unit multiarm_protocol;

{ MultiArm - padrao de comandos e tradutor de protocolos.

  PADRAO MULTIARM (docs/PADRAO_COMANDOS.md)
  O padrao e o protocolo do firmware Doctor (Transporte_firmware.ino) com a
  mesma sintaxe para qualquer braco: uma linha de texto por comando,
  NOME ou NOME=arg1,arg2,..., terminada em LF; numeros com ponto decimal.
  Comentarios: linhas que comecam com #, ; ou //.

  - Comandos do Doctor (iguais ao firmware): MOVESERVO=eixo,angulo,
    MOVEPASSO, MOVEDIR, MOVEESQ, RETORNOCARRO, CALIBRACAO, POSFIMSERVA,
    POSFIMCARRO, ATIVABRACO, BRACOOFF, RESET, INICIO, FIM, MAN, REPORT.
  - Extensoes do padrao (o que o Doctor nao tem e outros bracos precisam):
    MOVEJUNTAS, GARRA, VELOCIDADE, ESPERA, HOME, PARAR, STATUS, MOVEESTEIRA.

  Angulo: convencao do servo do Doctor, 90 = centro da junta (o valor da
  junta no MultiArm e angulo - 90). Eixo: numero da junta do braco a partir
  de 1, sem contar a esteira, que tem comandos proprios.

  TRADUTOR
  Um dialeto descreve como um equipamento fala: um modelo de texto por
  comando do padrao, com marcadores (<ch>, <v>, <garra>, <passos>...), a
  conversao de cada eixo (canal, escala, deslocamento) e as respostas de
  confirmacao e erro. Modelo vazio = o equipamento nao tem o comando: o
  tradutor usa uma alternativa quando existe (MOVEJUNTAS vira um MOVESERVO
  por eixo, HOME vira MOVEJUNTAS com a posicao inicial, ESPERA e feita no
  computador) e senao recusa a linha. Comandos so informativos sem
  equivalente sao pulados com aviso; comandos de movimento nunca.

  COMANDOS DO USUARIO
  Uma macro tem nome e corpo em linhas do padrao, com <1>, <2>... para os
  argumentos: PEGAR=120 chama a macro PEGAR com <1>=120. Macros podem chamar
  outras (ate 8 niveis). }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, StrUtils, fpjson, jsonparser, airobot_model;

const
  MA_PROTOCOLS_FORMAT = 'MultiArm.Protocols';
  MA_PROTOCOLS_VERSION = 1;
  MA_SERVO_CENTER = 90;
  MA_MAX_SCRIPT_WAIT_MS = 600000;
  MA_MACRO_DEPTH = 8;

type
  TMACmdKind = (
    ckMoveServo, ckMoveJoints, ckGripper, ckSpeed, ckWait, ckHome, ckStop, ckStatus,
    ckTrackMm, ckTrackSteps, ckTrackRight, ckTrackLeft, ckTrackHome, ckTrackCalibrate,
    ckTrackTravel, ckTrackEnd, ckEnable, ckDisable, ckReset, ckBegin, ckEnd, ckHelp, ckReport);

  { como o comando se comporta quando o equipamento nao tem equivalente }
  TMACmdClass = (ccMotion, ccInfo, ccHost, ccStop);

  TMACmdInfo = record
    Name: string;
    MinArgs, MaxArgs: Integer;   // MaxArgs = -1: lista de tamanho livre
    Doctor: Boolean;             // existe no firmware Doctor
    Cls: TMACmdClass;
    Syntax: string;
    Help: string;
  end;

const
  MA_COMMANDS: array[TMACmdKind] of TMACmdInfo = (
    (Name: 'MOVESERVO'; MinArgs: 2; MaxArgs: 2; Doctor: True; Cls: ccMotion;
     Syntax: 'MOVESERVO=eixo,angulo'; Help: 'Move uma junta. Angulo do servo: 90 = centro.'),
    (Name: 'MOVEJUNTAS'; MinArgs: 1; MaxArgs: -1; Doctor: False; Cls: ccMotion;
     Syntax: 'MOVEJUNTAS=a1,a2,...'; Help: 'Move todas as juntas do braco juntas (um angulo por junta).'),
    (Name: 'GARRA'; MinArgs: 1; MaxArgs: 1; Doctor: False; Cls: ccMotion;
     Syntax: 'GARRA=pct'; Help: 'Garra: 0 = aberta, 100 = fechada.'),
    (Name: 'VELOCIDADE'; MinArgs: 1; MaxArgs: 1; Doctor: False; Cls: ccHost;
     Syntax: 'VELOCIDADE=pct'; Help: 'Velocidade dos proximos movimentos, 1 a 100% da maxima.'),
    (Name: 'ESPERA'; MinArgs: 1; MaxArgs: 1; Doctor: False; Cls: ccHost;
     Syntax: 'ESPERA=ms'; Help: 'Espera em milissegundos.'),
    (Name: 'HOME'; MinArgs: 0; MaxArgs: 0; Doctor: False; Cls: ccMotion;
     Syntax: 'HOME'; Help: 'Leva o braco a posicao inicial do perfil.'),
    (Name: 'PARAR'; MinArgs: 0; MaxArgs: 0; Doctor: False; Cls: ccStop;
     Syntax: 'PARAR'; Help: 'Para o movimento (se o equipamento tiver o comando).'),
    (Name: 'STATUS'; MinArgs: 0; MaxArgs: 0; Doctor: False; Cls: ccInfo;
     Syntax: 'STATUS'; Help: 'Pede o estado do equipamento.'),
    (Name: 'MOVEESTEIRA'; MinArgs: 1; MaxArgs: 1; Doctor: False; Cls: ccMotion;
     Syntax: 'MOVEESTEIRA=mm'; Help: 'Leva o carro da esteira a posicao em mm (0 = inicio).'),
    (Name: 'MOVEPASSO'; MinArgs: 1; MaxArgs: 1; Doctor: True; Cls: ccMotion;
     Syntax: 'MOVEPASSO=passos'; Help: 'Esteira para a posicao absoluta em passos do motor do Doctor.'),
    (Name: 'MOVEDIR'; MinArgs: 1; MaxArgs: 1; Doctor: True; Cls: ccMotion;
     Syntax: 'MOVEDIR=passos'; Help: 'Esteira anda passos para a direita (afasta do inicio).'),
    (Name: 'MOVEESQ'; MinArgs: 1; MaxArgs: 1; Doctor: True; Cls: ccMotion;
     Syntax: 'MOVEESQ=passos'; Help: 'Esteira anda passos para a esquerda (volta ao inicio).'),
    (Name: 'RETORNOCARRO'; MinArgs: 0; MaxArgs: 0; Doctor: True; Cls: ccMotion;
     Syntax: 'RETORNOCARRO'; Help: 'Leva o carro ao fim de curso inicial e zera a posicao.'),
    (Name: 'CALIBRACAO'; MinArgs: 0; MaxArgs: 0; Doctor: True; Cls: ccMotion;
     Syntax: 'CALIBRACAO'; Help: 'Mede o curso: inicio, fim de curso final e de volta ao inicio.'),
    (Name: 'POSFIMSERVA'; MinArgs: 0; MaxArgs: 0; Doctor: True; Cls: ccInfo;
     Syntax: 'POSFIMSERVA'; Help: 'Pede o curso medido (resposta POSFIMSERVA=passos).'),
    (Name: 'POSFIMCARRO'; MinArgs: 0; MaxArgs: 0; Doctor: True; Cls: ccMotion;
     Syntax: 'POSFIMCARRO'; Help: 'Leva o carro ao fim de curso final.'),
    (Name: 'ATIVABRACO'; MinArgs: 0; MaxArgs: 0; Doctor: True; Cls: ccInfo;
     Syntax: 'ATIVABRACO'; Help: 'Liga (energiza) os servos do braco.'),
    (Name: 'BRACOOFF'; MinArgs: 0; MaxArgs: 0; Doctor: True; Cls: ccInfo;
     Syntax: 'BRACOOFF'; Help: 'Desliga os servos do braco. No Doctor atual a placa confirma, mas os servos continuam com forca.'),
    (Name: 'RESET'; MinArgs: 0; MaxArgs: 0; Doctor: True; Cls: ccMotion;
     Syntax: 'RESET'; Help: 'Reinicia o estado; no Doctor leva o carro ao inicio.'),
    (Name: 'INICIO'; MinArgs: 0; MaxArgs: 0; Doctor: True; Cls: ccMotion;
     Syntax: 'INICIO'; Help: 'Inicio de ciclo; no Doctor faz RESET (carro ao inicio).'),
    (Name: 'FIM'; MinArgs: 0; MaxArgs: 0; Doctor: True; Cls: ccMotion;
     Syntax: 'FIM'; Help: 'Fim de ciclo; no Doctor faz RESET (carro ao inicio).'),
    (Name: 'MAN'; MinArgs: 0; MaxArgs: 0; Doctor: True; Cls: ccInfo;
     Syntax: 'MAN'; Help: 'Lista os comandos do equipamento.'),
    (Name: 'REPORT'; MinArgs: 0; MaxArgs: 0; Doctor: True; Cls: ccInfo;
     Syntax: 'REPORT'; Help: 'No Doctor imprime uma etiqueta na impressora termica.')
  );

type
  TMADoubles = array of Double;

  TMAScriptLine = record
    Kind: TMACmdKind;
    Args: TMADoubles;
    LineNo: Integer;     // linha no script (a da chamada, para macros)
    Text: string;        // linha normalizada (NOME=args)
    Macro: string;       // macro de onde veio, '' se direta
  end;
  TMAScriptLines = array of TMAScriptLine;

  TMAMacro = record
    Name: string;
    Description: string;
    Body: string;
  end;
  TMAMacros = array of TMAMacro;

  TMADialectAxis = record
    Channel: string;     // canal/letra do eixo no equipamento; vazio = sem eixo
    Scale: Double;       // unidades do equipamento por grau
    Offset: Double;      // valor do equipamento com a junta no centro
    Limited: Boolean;    // a correcao de servo nao pode passar da faixa do servo
    MinOut, MaxOut: Double;
  end;
  TMADialectAxes = array of TMADialectAxis;

  { servo calibrado: angulo real = Scale * angulo pedido + Offset (graus da junta) }
  TMAServoCorrection = record
    Active: Boolean;
    Scale, Offset: Double;
  end;
  TMAServoCorrections = array of TMAServoCorrection;

  TMAReplyKind = (rkNone, rkOk, rkError);

  TMADialect = class
  public
    Id, Name, Notes: string;
    Builtin: Boolean;
    LineEnd: string;          // LF, CR ou CRLF
    Decimals: Integer;
    BaudRate: Integer;
    Templates: TStringList;   // NOME=modelo
    Axes: TMADialectAxes;
    GripOpen, GripClosed: Double;
    TrackMmPerUnit: Double;   // mm por unidade da esteira (passo); 0 = desconhecido
    TimeBaseMs: Integer;      // {tempo} a 100% de velocidade
    MaxFeed: Double;          // {feed} a 100%
    ReplyOk, ReplyError: string;  // trechos separados por |
    constructor Create;
    destructor Destroy; override;
    procedure Assign(ASource: TMADialect);
    function Template(AKind: TMACmdKind): string;
    procedure SetTemplate(AKind: TMACmdKind; const AValue: string);
    function LineEndChars: string;
    function ClassifyReply(const ALine: string): TMAReplyKind;
    function ToJSONObject: TJSONObject;
    procedure LoadFromJSONObject(O: TJSONObject);
  end;

  TMATransContext = record
    SourceMmPerStep: Double;  // mm por passo do Doctor (para MOVEPASSO/MOVEDIR/MOVEESQ)
    HomeAngles: TMADoubles;   // posicao inicial (angulos do padrao) para HOME
    TrackLengthMm: Double;    // curso, para POSFIMCARRO
    ArmJoints: Integer;       // juntas do braco (0 = nao conferir)
  end;

  TMATransItem = record
    Text: string;        // linha para o equipamento ('' = so anotacao)
    HostWaitMs: Integer; // espera feita no computador
    Note: string;
    SourceLine: Integer;
  end;
  TMATransItems = array of TMATransItem;

  TMAProtocolLibrary = class
  private
    FDialects: TList;
    function GetDialect(I: Integer): TMADialect;
  public
    Macros: TMAMacros;
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    procedure AddBuiltins;
    function DialectCount: Integer;
    property Dialects[I: Integer]: TMADialect read GetDialect;
    function FindDialect(const AId: string): TMADialect;
    function IndexOfDialect(const AId: string): Integer;
    function AddCopy(ASource: TMADialect; const AName: string): TMADialect;
    procedure DeleteDialect(I: Integer);
    function MacroIndex(const AName: string): Integer;
    { troca ou cria uma macro; False com AError se o nome nao serve }
    function SetMacro(const AName, ADescription, ABody: string; out AError: string): Boolean;
    procedure DeleteMacro(I: Integer);
    { so dialetos do usuario e macros (os prontos vem do codigo) }
    function ToJSON: string;
    function LoadFromJSON(const AJSON: string; out AError: string): Boolean;
    procedure SaveToFile(const AFileName: string);
    function LoadFromFile(const AFileName: string; out AError: string): Boolean;
  end;

function CommandByName(const AName: string; out AKind: TMACmdKind): Boolean;
function ValidMacroName(const AName: string): Boolean;

{ le um script do padrao; expande macros; False se houver erro (AErrors) }
function ParseScript(const AText: string; const AMacros: TMAMacros; out ALines: TMAScriptLines;
  AErrors: TStrings): Boolean;

{ traduz linhas do padrao para o dialeto }
function TranslateScript(const ALines: TMAScriptLines; ADialect: TMADialect;
  const ACtx: TMATransContext; out AItems: TMATransItems; AErrors, AWarnings: TStrings): Boolean;
function TransItemsToText(const AItems: TMATransItems; AWithNotes: Boolean): string;

function StdAngleToJoint(AAngle: Double): Double;
function JointToStdAngle(AValue: Double): Double;
function FormatStdNum(V: Double): string;

{ contexto do tradutor a partir do perfil (posicao inicial, curso, juntas) }
function ContextFromModel(AModel: TAIRobotModel; ASourceMmPerStep: Double): TMATransContext;

implementation

uses multiarm_catalog;

var
  FS: TFormatSettings;

function FormatStdNum(V: Double): string;
begin
  if Abs(V) < 1e-9 then V := 0;
  Result := FormatFloat('0.###', V, FS);
end;

function StdAngleToJoint(AAngle: Double): Double;
begin
  Result := AAngle - MA_SERVO_CENTER;
end;

function JointToStdAngle(AValue: Double): Double;
begin
  Result := AValue + MA_SERVO_CENTER;
end;

function CommandByName(const AName: string; out AKind: TMACmdKind): Boolean;
var K: TMACmdKind; U: string;
begin
  U := UpperCase(Trim(AName));
  for K := Low(TMACmdKind) to High(TMACmdKind) do
    if MA_COMMANDS[K].Name = U then
    begin
      AKind := K;
      Exit(True);
    end;
  Result := False;
end;

function ValidMacroName(const AName: string): Boolean;
var I: Integer; K: TMACmdKind;
begin
  Result := False;
  if (AName = '') or (Length(AName) > 32) then Exit;
  if not (UpCase(AName[1]) in ['A'..'Z']) then Exit;
  for I := 1 to Length(AName) do
    if not (UpCase(AName[I]) in ['A'..'Z', '0'..'9', '_']) then Exit;
  Result := not CommandByName(AName, K);
end;

{ ---------------- leitura do script ---------------- }

function StripComment(const S: string): string;
var T: string;
begin
  T := Trim(S);
  if (T <> '') and ((T[1] = '#') or (T[1] = ';') or (Copy(T, 1, 2) = '//')) then Exit('');
  Result := T;
end;

function SplitArgs(const S: string; out AArgs: TStringArray): Boolean;
var I: Integer;
begin
  if Trim(S) = '' then
  begin
    SetLength(AArgs, 0);
    Exit(True);
  end;
  AArgs := S.Split([',']);
  for I := 0 to High(AArgs) do AArgs[I] := Trim(AArgs[I]);
  Result := True;
end;

function ParseLines(const AText: string; const AMacros: TMAMacros; ADepth, ACallLine: Integer;
  const AMacroName: string; var ALines: TMAScriptLines; AErrors: TStrings): Boolean;
var
  Src: TStringList;
  I, J, N, P, M, LineNo: Integer;
  S, NameS, ArgS, Body: string;
  Parts: TStringArray;
  K: TMACmdKind;
  V: Double;
  L: TMAScriptLine;
  Ok: Boolean;

  procedure Err(const AMsg: string);
  begin
    if AMacroName <> '' then
      AErrors.Add(Format('Linha %d (macro %s): %s', [LineNo, AMacroName, AMsg]))
    else
      AErrors.Add(Format('Linha %d: %s', [LineNo, AMsg]));
    Ok := False;
  end;

begin
  Ok := True;
  Src := TStringList.Create;
  try
    Src.Text := AText;
    for I := 0 to Src.Count - 1 do
    begin
      if ACallLine > 0 then LineNo := ACallLine else LineNo := I + 1;
      S := StripComment(Src[I]);
      if S = '' then Continue;
      P := Pos('=', S);
      if P > 0 then
      begin
        NameS := UpperCase(Trim(Copy(S, 1, P - 1)));
        ArgS := Trim(Copy(S, P + 1, MaxInt));
      end
      else
      begin
        NameS := UpperCase(S);
        ArgS := '';
      end;
      SplitArgs(ArgS, Parts);

      if CommandByName(NameS, K) then
      begin
        N := Length(Parts);
        if (N < MA_COMMANDS[K].MinArgs) or ((MA_COMMANDS[K].MaxArgs >= 0) and (N > MA_COMMANDS[K].MaxArgs)) then
        begin
          Err('use ' + MA_COMMANDS[K].Syntax);
          Continue;
        end;
        L := Default(TMAScriptLine);
        L.Kind := K;
        L.LineNo := LineNo;
        L.Macro := AMacroName;
        SetLength(L.Args, N);
        for J := 0 to N - 1 do
          if not TryStrToFloat(Parts[J], V, FS) or IsNan(V) or IsInfinite(V) then
          begin
            Err(Format('"%s" nao e numero (use ponto decimal)', [Parts[J]]));
            N := -1;
            Break;
          end
          else
            L.Args[J] := V;
        if N < 0 then Continue;
        L.Text := MA_COMMANDS[K].Name;
        if Length(L.Args) > 0 then
        begin
          L.Text := L.Text + '=';
          for J := 0 to High(L.Args) do
          begin
            if J > 0 then L.Text := L.Text + ',';
            L.Text := L.Text + FormatStdNum(L.Args[J]);
          end;
        end;
        SetLength(ALines, Length(ALines) + 1);
        ALines[High(ALines)] := L;
        Continue;
      end;

      M := -1;
      for J := 0 to High(AMacros) do
        if SameText(AMacros[J].Name, NameS) then begin M := J; Break; end;
      if M < 0 then
      begin
        Err(Format('comando desconhecido "%s"', [NameS]));
        Continue;
      end;
      if ADepth >= MA_MACRO_DEPTH then
      begin
        Err(Format('macro %s chama macros demais (laco?)', [NameS]));
        Continue;
      end;
      Body := AMacros[M].Body;
      for J := 0 to High(Parts) do
        Body := StringReplace(Body, '{' + IntToStr(J + 1) + '}', Parts[J], [rfReplaceAll]);
      if Pos('{', Body) > 0 then
      begin
        P := Pos('{', Body);
        if (P < Length(Body)) and (Body[P + 1] in ['1'..'9']) then
        begin
          Err(Format('macro %s precisa de mais argumentos', [NameS]));
          Continue;
        end;
      end;
      if not ParseLines(Body, AMacros, ADepth + 1, LineNo, AMacros[M].Name, ALines, AErrors) then
        Ok := False;
    end;
  finally Src.Free; end;
  Result := Ok;
end;

function ParseScript(const AText: string; const AMacros: TMAMacros; out ALines: TMAScriptLines;
  AErrors: TStrings): Boolean;
begin
  ALines := nil;
  Result := ParseLines(AText, AMacros, 0, 0, '', ALines, AErrors);
end;

{ ---------------- dialeto ---------------- }

constructor TMADialect.Create;
begin
  inherited Create;
  Templates := TStringList.Create;
  LineEnd := 'LF';
  Decimals := 0;
  BaudRate := 9600;
  TimeBaseMs := 1000;
  MaxFeed := 1000;
end;

destructor TMADialect.Destroy;
begin
  Templates.Free;
  inherited Destroy;
end;

procedure TMADialect.Assign(ASource: TMADialect);
begin
  Id := ASource.Id; Name := ASource.Name; Notes := ASource.Notes;
  Builtin := ASource.Builtin; LineEnd := ASource.LineEnd; Decimals := ASource.Decimals;
  BaudRate := ASource.BaudRate;
  Templates.Assign(ASource.Templates);
  Axes := Copy(ASource.Axes);
  GripOpen := ASource.GripOpen; GripClosed := ASource.GripClosed;
  TrackMmPerUnit := ASource.TrackMmPerUnit; TimeBaseMs := ASource.TimeBaseMs;
  MaxFeed := ASource.MaxFeed; ReplyOk := ASource.ReplyOk; ReplyError := ASource.ReplyError;
end;

function TMADialect.Template(AKind: TMACmdKind): string;
var I: Integer;
begin
  I := Templates.IndexOfName(MA_COMMANDS[AKind].Name);
  if I < 0 then Exit('');
  Result := Trim(Templates.ValueFromIndex[I]);
end;

procedure TMADialect.SetTemplate(AKind: TMACmdKind; const AValue: string);
var I: Integer;
begin
  I := Templates.IndexOfName(MA_COMMANDS[AKind].Name);
  if Trim(AValue) = '' then
  begin
    if I >= 0 then Templates.Delete(I);
  end
  else if I >= 0 then
    Templates.ValueFromIndex[I] := Trim(AValue)
  else
    Templates.Add(MA_COMMANDS[AKind].Name + '=' + Trim(AValue));
end;

function TMADialect.LineEndChars: string;
begin
  case UpperCase(LineEnd) of
    'CR': Result := #13;
    'CRLF': Result := #13#10;
  else Result := #10;
  end;
end;

function MatchAny(const APatterns, ALine: string): Boolean;
var Parts: TStringArray; P: string;
begin
  Result := False;
  if Trim(APatterns) = '' then Exit;
  Parts := APatterns.Split(['|']);
  for P in Parts do
    if (Trim(P) <> '') and (Pos(LowerCase(Trim(P)), LowerCase(ALine)) > 0) then Exit(True);
end;

function TMADialect.ClassifyReply(const ALine: string): TMAReplyKind;
begin
  if MatchAny(ReplyError, ALine) then Exit(rkError);
  if MatchAny(ReplyOk, ALine) then Exit(rkOk);
  Result := rkNone;
end;

function TMADialect.ToJSONObject: TJSONObject;
var T: TJSONObject; A: TJSONArray; AO: TJSONObject; I: Integer;
begin
  Result := TJSONObject.Create;
  Result.Add('id', Id); Result.Add('name', Name); Result.Add('notes', Notes);
  Result.Add('line_end', LineEnd); Result.Add('decimals', Decimals);
  Result.Add('baud', BaudRate);
  Result.Add('grip_open', GripOpen); Result.Add('grip_closed', GripClosed);
  Result.Add('track_mm_per_unit', TrackMmPerUnit);
  Result.Add('time_base_ms', TimeBaseMs); Result.Add('max_feed', MaxFeed);
  Result.Add('reply_ok', ReplyOk); Result.Add('reply_error', ReplyError);
  T := TJSONObject.Create;
  for I := 0 to Templates.Count - 1 do
    T.Add(Templates.Names[I], Templates.ValueFromIndex[I]);
  Result.Add('templates', T);
  A := TJSONArray.Create;
  for I := 0 to High(Axes) do
  begin
    AO := TJSONObject.Create;
    AO.Add('channel', Axes[I].Channel); AO.Add('scale', Axes[I].Scale); AO.Add('offset', Axes[I].Offset);
    A.Add(AO);
  end;
  Result.Add('axes', A);
end;

procedure TMADialect.LoadFromJSONObject(O: TJSONObject);
var T: TJSONObject; A: TJSONArray; I: Integer; AO: TJSONObject; K: TMACmdKind;
begin
  Id := O.Get('id', ''); Name := O.Get('name', ''); Notes := O.Get('notes', '');
  LineEnd := O.Get('line_end', 'LF'); Decimals := O.Get('decimals', 0);
  BaudRate := O.Get('baud', 9600);
  GripOpen := O.Get('grip_open', 0.0); GripClosed := O.Get('grip_closed', 0.0);
  TrackMmPerUnit := O.Get('track_mm_per_unit', 0.0);
  TimeBaseMs := O.Get('time_base_ms', 1000); MaxFeed := O.Get('max_feed', 1000.0);
  ReplyOk := O.Get('reply_ok', ''); ReplyError := O.Get('reply_error', '');
  Templates.Clear;
  T := O.Find('templates') as TJSONObject;
  if T <> nil then
    for I := 0 to T.Count - 1 do
      if CommandByName(T.Names[I], K) then SetTemplate(K, T.Items[I].AsString);
  SetLength(Axes, 0);
  A := O.Find('axes') as TJSONArray;
  if A <> nil then
  begin
    SetLength(Axes, A.Count);
    for I := 0 to A.Count - 1 do
    begin
      AO := A.Objects[I];
      Axes[I].Channel := AO.Get('channel', '');
      Axes[I].Scale := AO.Get('scale', 1.0);
      Axes[I].Offset := AO.Get('offset', 0.0);
    end;
  end;
  Builtin := False;
end;

{ ---------------- tradutor ---------------- }

function ContextFromModel(AModel: TAIRobotModel; ASourceMmPerStep: Double): TMATransContext;
var Off, I: Integer;
begin
  Result := Default(TMATransContext);
  Result.SourceMmPerStep := ASourceMmPerStep;
  if AModel = nil then Exit;
  Off := 0;
  if HasTrack(AModel) then
  begin
    Off := 1;
    Result.TrackLengthMm := TrackLength(AModel);
  end;
  Result.ArmJoints := AModel.JointCount - Off;
  SetLength(Result.HomeAngles, Result.ArmJoints);
  for I := 0 to Result.ArmJoints - 1 do
    Result.HomeAngles[I] := JointToStdAngle(AModel.Joints[I + Off].HomeValue);
end;

type
  TVars = TStringList;

function NumText(V: Double; ADecimals: Integer): string;
begin
  if ADecimals <= 0 then
    Result := IntToStr(Round(V))
  else
    Result := FloatToStrF(V, ffFixed, 15, ADecimals, FS);
end;

{ expande um modelo: [[...]] repete por eixo; <nome> vira o valor; \n separa linhas }
function ExpandTemplate(const ATemplate: string; AVars: TVars; const AAxisVars: array of TVars;
  out AText: string; out AError: string): Boolean;

  function Subst(const S: string; V: TVars; out R: string): Boolean;
  var I, J: Integer; Key: string;
  begin
    R := '';
    I := 1;
    while I <= Length(S) do
    begin
      if S[I] = '{' then
      begin
        J := PosEx('}', S, I + 1);
        if J = 0 then
        begin
          AError := 'chave { sem }';
          Exit(False);
        end;
        Key := LowerCase(Copy(S, I + 1, J - I - 1));
        if V.IndexOfName(Key) >= 0 then
          R := R + V.Values[Key]
        else if (AVars <> V) and (AVars.IndexOfName(Key) >= 0) then
          R := R + AVars.Values[Key]
        else
        begin
          AError := Format('marcador {%s} nao existe neste comando', [Key]);
          Exit(False);
        end;
        I := J + 1;
      end
      else
      begin
        R := R + S[I];
        Inc(I);
      end;
    end;
    Result := True;
  end;

var
  S, Inner, Part, Rep: string;
  P1, P2, I: Integer;
begin
  AError := '';
  S := ATemplate;
  P1 := Pos('[[', S);
  if P1 > 0 then
  begin
    P2 := PosEx(']]', S, P1 + 2);
    if P2 = 0 then
    begin
      AError := 'bloco [[ sem ]]';
      Exit(False);
    end;
    Inner := Copy(S, P1 + 2, P2 - P1 - 2);
    Rep := '';
    for I := 0 to High(AAxisVars) do
    begin
      if not Subst(Inner, AAxisVars[I], Part) then Exit(False);
      Rep := Rep + Part;
    end;
    { separador no fim do bloco nao sobra depois do ultimo eixo }
    if (Inner <> '') and (Inner[Length(Inner)] in [',', ';']) and (Rep <> '') then
      SetLength(Rep, Length(Rep) - 1);
    S := Copy(S, 1, P1 - 1) + Rep + Copy(S, P2 + 2, MaxInt);
  end;
  if not Subst(S, AVars, AText) then Exit(False);
  AText := StringReplace(AText, '\n', #10, [rfReplaceAll]);
  Result := True;
end;

function TranslateScript(const ALines: TMAScriptLines; ADialect: TMADialect;
  const ACtx: TMATransContext; out AItems: TMATransItems; AErrors, AWarnings: TStrings): Boolean;
var
  Ok: Boolean;
  SpeedPct: Double;
  TrackMm: Double;      // posicao conhecida da esteira (NaN = desconhecida)
  L: TMAScriptLine;
  I: Integer;

  procedure Err(const AMsg: string);
  begin
    if L.Macro <> '' then
      AErrors.Add(Format('Linha %d (%s, macro %s): %s', [L.LineNo, L.Text, L.Macro, AMsg]))
    else
      AErrors.Add(Format('Linha %d (%s): %s', [L.LineNo, L.Text, AMsg]));
    Ok := False;
  end;

  procedure Warn(const AMsg: string);
  begin
    if AWarnings <> nil then AWarnings.Add(Format('Linha %d (%s): %s', [L.LineNo, L.Text, AMsg]));
  end;

  procedure Emit(const AText, ANote: string; AWait: Integer = 0);
  var Parts: TStringArray; P: string;
  begin
    if AText = '' then
    begin
      SetLength(AItems, Length(AItems) + 1);
      AItems[High(AItems)] := Default(TMATransItem);
      AItems[High(AItems)].Note := ANote;
      AItems[High(AItems)].HostWaitMs := AWait;
      AItems[High(AItems)].SourceLine := L.LineNo;
      Exit;
    end;
    Parts := AText.Split([#10]);
    for P in Parts do
    begin
      if Trim(P) = '' then Continue;
      SetLength(AItems, Length(AItems) + 1);
      AItems[High(AItems)] := Default(TMATransItem);
      AItems[High(AItems)].Text := TrimRight(P);
      AItems[High(AItems)].Note := ANote;
      AItems[High(AItems)].SourceLine := L.LineNo;
    end;
  end;

  function BaseVars: TVars;
  begin
    Result := TStringList.Create;
    Result.Values['vel'] := NumText(SpeedPct, 0);
    Result.Values['tempo'] := IntToStr(Max(1, Round(ADialect.TimeBaseMs * 100 / Max(1, SpeedPct))));
    Result.Values['feed'] := NumText(ADialect.MaxFeed * SpeedPct / 100, ADialect.Decimals);
  end;

  { valor do equipamento para o eixo AAxis (1..n) com angulo do padrao }
  function AxisVars(AAxis: Integer; AAngle: Double; out V: TVars): Boolean;
  var A: TMADialectAxis; Value: Double;
  begin
    V := nil;
    if (AAxis < 1) or (AAxis > Length(ADialect.Axes)) or (Trim(ADialect.Axes[AAxis - 1].Channel) = '') then
    begin
      Err(Format('o eixo %d nao tem canal no dialeto "%s"', [AAxis, ADialect.Name]));
      Exit(False);
    end;
    A := ADialect.Axes[AAxis - 1];
    V := BaseVars;
    V.Values['eixo'] := IntToStr(AAxis);
    V.Values['ch'] := A.Channel;
    V.Values['angulo'] := FormatStdNum(AAngle);
    Value := StdAngleToJoint(AAngle) * A.Scale + A.Offset;
    if A.Limited then Value := EnsureRange(Value, A.MinOut, A.MaxOut);
    V.Values['v'] := NumText(Value, ADialect.Decimals);
    Result := True;
  end;

  procedure ExpandAndEmit(const ATmpl: string; V: TVars; const AxisV: array of TVars);
  var T, E: string;
  begin
    if ExpandTemplate(ATmpl, V, AxisV, T, E) then Emit(T, '')
    else Err('modelo do dialeto: ' + E);
  end;

  procedure MoveJoints(const AAngles: TMADoubles);
  var AV: array of TVars; V: TVars; J: Integer; T: string;
  begin
    if (ACtx.ArmJoints > 0) and (Length(AAngles) <> ACtx.ArmJoints) then
    begin
      Err(Format('o braco tem %d juntas, a linha tem %d angulos', [ACtx.ArmJoints, Length(AAngles)]));
      Exit;
    end;
    SetLength(AV, Length(AAngles));
    for J := 0 to High(AV) do AV[J] := nil;
    V := BaseVars;
    try
      for J := 0 to High(AAngles) do
        if not AxisVars(J + 1, AAngles[J], AV[J]) then Exit;
      T := ADialect.Template(ckMoveJoints);
      if T <> '' then
        ExpandAndEmit(T, V, AV)
      else
      begin
        T := ADialect.Template(ckMoveServo);
        if T = '' then begin Err('o dialeto nao tem MOVEJUNTAS nem MOVESERVO'); Exit; end;
        for J := 0 to High(AV) do ExpandAndEmit(T, AV[J], []);
      end;
    finally
      V.Free;
      for J := 0 to High(AV) do AV[J].Free;
    end;
  end;

  { mm por unidade da esteira do dialeto; um dialeto em passos sem valor
    proprio usa os mm por passo do Doctor (mesmo motor) }
  function EffUnit: Double;
  begin
    Result := ADialect.TrackMmPerUnit;
    if (Result <= 0) and (ADialect.Template(ckTrackSteps) <> '') then Result := ACtx.SourceMmPerStep;
  end;

  function SameScale: Boolean;
  begin
    Result := (EffUnit <= 0) or ((ACtx.SourceMmPerStep > 0) and SameValue(EffUnit, ACtx.SourceMmPerStep, 1e-9));
  end;

  { leva a esteira a AMm; ASourceSteps = passos do Doctor quando a origem foi em passos }
  procedure TrackTo(AMm: Double; ASourceSteps: Int64; AHasSteps: Boolean);
  var V: TVars; T: string; Units: Double;
  begin
    V := BaseVars;
    try
      T := ADialect.Template(ckTrackMm);
      if T = '' then T := ADialect.Template(ckTrackSteps);
      if T = '' then begin Err('o dialeto "' + ADialect.Name + '" nao tem esteira'); Exit; end;
      if AHasSteps and SameScale then
        Units := ASourceSteps   // mesma escala: passos sem conversao
      else
      begin
        if IsNan(AMm) then begin Err('informe os mm por passo do Doctor para converter a esteira'); Exit; end;
        { o inicio do trilho e 0 em qualquer escala }
        if (EffUnit <= 0) and (Abs(AMm) > 1e-6) then
        begin
          Err('informe os mm por passo da esteira (etapa Robo) ou do dialeto "' + ADialect.Name + '"');
          Exit;
        end;
        if EffUnit > 0 then Units := AMm / EffUnit else Units := 0;
      end;
      if not IsNan(AMm) then V.Values['mm'] := FormatStdNum(AMm)
      else V.Values['mm'] := '';
      { o firmware do Doctor le os passos em 16 bits: acima disso andaria para tras }
      if (ADialect.Id = 'doctor') and (Abs(Units) > 32767) then
      begin
        Err('o Doctor so aceita ate 32767 passos na esteira');
        Exit;
      end;
      V.Values['passos'] := IntToStr(Round(Units));
      V.Values['t'] := NumText(Units, ADialect.Decimals);
      ExpandAndEmit(T, V, []);
      TrackMm := AMm;
    finally V.Free; end;
  end;

  procedure Simple(AKind: TMACmdKind; ATrackAfter: Double);
  var T: string; V: TVars;
  begin
    T := ADialect.Template(AKind);
    if T = '' then
    begin
      case MA_COMMANDS[AKind].Cls of
        ccInfo: Warn('sem equivalente em "' + ADialect.Name + '": linha pulada');
        ccStop: Warn('sem comando de parada em "' + ADialect.Name + '": use a parada de emergencia');
      else Err('sem equivalente em "' + ADialect.Name + '" (edite o dialeto para incluir)');
      end;
      Exit;
    end;
    V := BaseVars;
    try ExpandAndEmit(T, V, []); finally V.Free; end;
    if not IsNan(ATrackAfter) then TrackMm := ATrackAfter;
  end;

var
  V: TVars; T: string; Pct, Mm, Rel: Double; J: Integer; AVx: TVars;
begin
  Ok := True;
  AItems := nil;
  SpeedPct := 100;
  TrackMm := NaN;
  for I := 0 to High(ALines) do
  begin
    L := ALines[I];
    case L.Kind of
      ckMoveServo:
        begin
          J := Round(L.Args[0]);
          if (J <> L.Args[0]) or (J < 1) or ((ACtx.ArmJoints > 0) and (J > ACtx.ArmJoints)) then
          begin
            Err(Format('eixo %s invalido', [FormatStdNum(L.Args[0])]));
            Continue;
          end;
          T := ADialect.Template(ckMoveServo);
          if T = '' then
          begin
            Err('o dialeto nao tem MOVESERVO');
            Continue;
          end;
          if not AxisVars(J, L.Args[1], AVx) then Continue;
          try ExpandAndEmit(T, AVx, []); finally AVx.Free; end;
        end;
      ckMoveJoints: MoveJoints(L.Args);
      ckHome:
        begin
          T := ADialect.Template(ckHome);
          if T <> '' then Simple(ckHome, NaN)
          else if Length(ACtx.HomeAngles) > 0 then MoveJoints(ACtx.HomeAngles)
          else Err('sem posicao inicial do perfil');
        end;
      ckGripper:
        begin
          Pct := L.Args[0];
          if (Pct < 0) or (Pct > 100) then begin Err('GARRA vai de 0 (aberta) a 100 (fechada)'); Continue; end;
          T := ADialect.Template(ckGripper);
          if T = '' then begin Err('o dialeto nao tem garra'); Continue; end;
          V := BaseVars;
          try
            V.Values['pct'] := FormatStdNum(Pct);
            V.Values['garra'] := NumText(ADialect.GripOpen + Pct / 100 * (ADialect.GripClosed - ADialect.GripOpen),
              ADialect.Decimals);
            ExpandAndEmit(T, V, []);
          finally V.Free; end;
        end;
      ckSpeed:
        begin
          if (L.Args[0] < 1) or (L.Args[0] > 100) then begin Err('VELOCIDADE vai de 1 a 100'); Continue; end;
          SpeedPct := L.Args[0];
          T := ADialect.Template(ckSpeed);
          if T <> '' then
          begin
            V := BaseVars;
            try ExpandAndEmit(T, V, []); finally V.Free; end;
          end
          else
            Emit('', Format('velocidade %s%% (aplicada nos proximos comandos)', [FormatStdNum(SpeedPct)]));
        end;
      ckWait:
        begin
          if (L.Args[0] < 0) or (L.Args[0] > MA_MAX_SCRIPT_WAIT_MS) then begin Err('ESPERA fora do limite'); Continue; end;
          T := ADialect.Template(ckWait);
          if T <> '' then
          begin
            V := BaseVars;
            try
              V.Values['ms'] := IntToStr(Round(L.Args[0]));
              V.Values['s'] := FloatToStrF(L.Args[0] / 1000, ffFixed, 15, 3, FS);
              ExpandAndEmit(T, V, []);
            finally V.Free; end;
          end
          else
            Emit('', Format('espera de %d ms feita no computador', [Round(L.Args[0])]), Round(L.Args[0]));
        end;
      ckTrackMm:
        begin
          Mm := L.Args[0];
          if (Mm < 0) or ((ACtx.TrackLengthMm > 0) and (Mm > ACtx.TrackLengthMm + 1e-6)) then
          begin
            Err('posicao fora do curso da esteira');
            Continue;
          end;
          if ACtx.SourceMmPerStep > 0 then
            TrackTo(Mm, Round(Mm / ACtx.SourceMmPerStep), False)
          else
            TrackTo(Mm, 0, False);
        end;
      ckTrackSteps:
        begin
          if ACtx.SourceMmPerStep > 0 then Mm := L.Args[0] * ACtx.SourceMmPerStep else Mm := NaN;
          TrackTo(Mm, Round(L.Args[0]), True);
        end;
      ckTrackRight, ckTrackLeft:
        begin
          T := ADialect.Template(L.Kind);
          if (T <> '') and SameScale then
          begin
            V := BaseVars;
            try
              V.Values['n'] := IntToStr(Round(L.Args[0]));
              ExpandAndEmit(T, V, []);
            finally V.Free; end;
            if not IsNan(TrackMm) and (ACtx.SourceMmPerStep > 0) then
            begin
              Rel := L.Args[0] * ACtx.SourceMmPerStep;
              if L.Kind = ckTrackLeft then Rel := -Rel;
              TrackMm := Max(0, TrackMm + Rel);
            end
            else TrackMm := NaN;
            Continue;
          end;
          if ACtx.SourceMmPerStep <= 0 then begin Err('informe os mm por passo do Doctor para converter a esteira'); Continue; end;
          if IsNan(TrackMm) then
          begin
            Err('posicao da esteira desconhecida: use RETORNOCARRO ou MOVEESTEIRA antes do movimento relativo');
            Continue;
          end;
          Rel := L.Args[0] * ACtx.SourceMmPerStep;
          if L.Kind = ckTrackLeft then Rel := -Rel;
          TrackTo(Max(0, TrackMm + Rel), 0, False);
        end;
      ckTrackHome, ckReset, ckBegin, ckEnd:
        begin
          T := ADialect.Template(L.Kind);
          if (T = '') and (L.Kind = ckTrackHome) and
            ((ADialect.Template(ckTrackMm) <> '') or (ADialect.Template(ckTrackSteps) <> '')) then
            TrackTo(0, 0, True)
          else Simple(L.Kind, 0);
        end;
      ckTrackCalibrate: Simple(ckTrackCalibrate, 0);
      ckTrackEnd:
        begin
          T := ADialect.Template(ckTrackEnd);
          if (T = '') and (ACtx.TrackLengthMm > 0) and
            ((ADialect.Template(ckTrackMm) <> '') or (ADialect.Template(ckTrackSteps) <> '')) then
            TrackTo(ACtx.TrackLengthMm, 0, False)
          else if ACtx.TrackLengthMm > 0 then Simple(ckTrackEnd, ACtx.TrackLengthMm)
          else Simple(ckTrackEnd, NaN);
        end;
    else
      Simple(L.Kind, NaN);
    end;
  end;
  Result := Ok;
end;

function TransItemsToText(const AItems: TMATransItems; AWithNotes: Boolean): string;
var SL: TStringList; I: Integer;
begin
  SL := TStringList.Create;
  try
    for I := 0 to High(AItems) do
      if AItems[I].Text <> '' then
        SL.Add(AItems[I].Text)
      else if AWithNotes and (AItems[I].Note <> '') then
        SL.Add('  // ' + AItems[I].Note);
    Result := SL.Text;
  finally SL.Free; end;
end;

{ ---------------- dialetos prontos ---------------- }

procedure SetAxes(D: TMADialect; const AChannels: array of string; AScale, AOffset: Double);
var I: Integer;
begin
  SetLength(D.Axes, Length(AChannels));
  for I := 0 to High(AChannels) do
  begin
    D.Axes[I].Channel := AChannels[I];
    D.Axes[I].Scale := AScale;
    D.Axes[I].Offset := AOffset;
  end;
end;

procedure T(D: TMADialect; AKind: TMACmdKind; const ATemplate: string);
begin
  D.SetTemplate(AKind, ATemplate);
end;

function BuiltinDoctor: TMADialect;
begin
  Result := TMADialect.Create;
  with Result do
  begin
    Id := 'doctor'; Name := 'Doctor (Transporte_firmware)'; Builtin := True;
    Notes := 'Protocolo nativo do firmware de transporte do Doctor, 9600 bps, linhas com LF. ' +
      'Servos 1 a 3 do braco e a garra no servo 4 (50 aberta, 120 fechada), como no firmware. ' +
      'A junta Punho do catalogo nao tem servo no firmware de transporte. ' +
      'Esteira em passos do motor: os mm por passo vem da etapa Robo.';
    LineEnd := 'LF'; Decimals := 0; BaudRate := 9600;
    GripOpen := 50; GripClosed := 120;
    TimeBaseMs := 1000; MaxFeed := 100;
    ReplyOk := 'flgComando=false'; ReplyError := 'Cmd nao reconhecido|Erro';
  end;
  SetAxes(Result, ['1', '2', '3', ''], 1, MA_SERVO_CENTER);
  T(Result, ckMoveServo, 'MOVESERVO={ch},{v}');
  T(Result, ckGripper, 'MOVESERVO=4,{garra}');
  T(Result, ckTrackSteps, 'MOVEPASSO={passos}');
  T(Result, ckTrackMm, 'MOVEPASSO={passos}');
  T(Result, ckTrackRight, 'MOVEDIR={n}');
  T(Result, ckTrackLeft, 'MOVEESQ={n}');
  T(Result, ckTrackHome, 'RETORNOCARRO');
  T(Result, ckTrackCalibrate, 'CALIBRACAO');
  T(Result, ckTrackTravel, 'POSFIMSERVA');
  T(Result, ckTrackEnd, 'POSFIMCARRO');
  T(Result, ckEnable, 'ATIVABRACO');
  T(Result, ckDisable, 'BRACOOFF');
  T(Result, ckReset, 'RESET');
  T(Result, ckBegin, 'INICIO');
  T(Result, ckEnd, 'FIM');
  T(Result, ckHelp, 'MAN');
  T(Result, ckReport, 'REPORT');
end;

function BuiltinStandard: TMADialect;
var K: TMACmdKind;
begin
  Result := TMADialect.Create;
  with Result do
  begin
    Id := 'padrao'; Name := 'Padrao MultiArm'; Builtin := True;
    Notes := 'Para equipamentos com firmware que segue o padrao MultiArm (docs/PADRAO_COMANDOS.md): ' +
      'os comandos saem como estao, e o equipamento responde OK ou ERRO=motivo.';
    LineEnd := 'LF'; Decimals := 2; BaudRate := 115200;
    GripOpen := 0; GripClosed := 100; TrackMmPerUnit := 1;
    ReplyOk := 'OK'; ReplyError := 'ERRO';
  end;
  SetAxes(Result, ['1', '2', '3', '4', '5', '6', '7', '8'], 1, MA_SERVO_CENTER);
  T(Result, ckMoveServo, 'MOVESERVO={eixo},{angulo}');
  T(Result, ckMoveJoints, 'MOVEJUNTAS=[[{angulo},]]');
  T(Result, ckGripper, 'GARRA={pct}');
  T(Result, ckSpeed, 'VELOCIDADE={vel}');
  T(Result, ckWait, 'ESPERA={ms}');
  T(Result, ckTrackMm, 'MOVEESTEIRA={mm}');
  for K in [ckHome, ckStop, ckStatus, ckTrackHome, ckTrackCalibrate, ckTrackTravel, ckTrackEnd,
    ckEnable, ckDisable, ckReset, ckBegin, ckEnd, ckHelp] do
    T(Result, K, MA_COMMANDS[K].Name);
end;

function BuiltinSSC32: TMADialect;
begin
  Result := TMADialect.Create;
  with Result do
  begin
    Id := 'ssc32'; Name := 'Controladora de servos SSC-32 (#canal P pulso T tempo)'; Builtin := True;
    Notes := 'Controladoras de servo em texto no estilo Lynxmotion SSC-32: #<canal>P<pulso us>T<tempo ms>, ' +
      'linhas com CR. 1500 us = centro, cerca de 11,1 us por grau. Garra no canal 5. ' +
      'Confira canais, pulsos e velocidade no manual do equipamento antes de usar.';
    LineEnd := 'CR'; Decimals := 0; BaudRate := 115200;
    GripOpen := 1000; GripClosed := 2000; TimeBaseMs := 1000;
  end;
  SetAxes(Result, ['0', '1', '2', '3', '4'], 2000 / 180, 1500);
  T(Result, ckMoveServo, '#{ch}P{v}T{tempo}');
  T(Result, ckMoveJoints, '[[#{ch}P{v}]]T{tempo}');
  T(Result, ckGripper, '#5P{garra}T{tempo}');
end;

function BuiltinGcode: TMADialect;
begin
  Result := TMADialect.Create;
  with Result do
  begin
    Id := 'gcode'; Name := 'G-code (controladora GRBL, eixos em graus)'; Builtin := True;
    Notes := 'Bracos com controladora G-code (GRBL e parecidas) em que cada junta e um eixo em graus: ' +
      'X, Y, Z, A... e a esteira no eixo B em mm. Garra pelo PWM do spindle (M3 S). Responde ok/error. ' +
      'Confira letras dos eixos, unidades e garra na configuracao da controladora.';
    LineEnd := 'LF'; Decimals := 2; BaudRate := 115200;
    GripOpen := 0; GripClosed := 1000; TrackMmPerUnit := 1; MaxFeed := 3000;
    ReplyOk := 'ok'; ReplyError := 'error|ALARM';
  end;
  SetAxes(Result, ['X', 'Y', 'Z', 'A', 'C'], 1, 0);
  T(Result, ckMoveServo, 'G1 {ch}{v} F{feed}');
  T(Result, ckMoveJoints, 'G1 [[{ch}{v} ]]F{feed}');
  T(Result, ckGripper, 'M3 S{garra}');
  T(Result, ckWait, 'G4 P{s}');
  T(Result, ckTrackMm, 'G1 B{t} F{feed}');
  T(Result, ckHome, '$H');
  T(Result, ckStop, '!');
  T(Result, ckStatus, '?');
  T(Result, ckEnable, '$X');
end;

{ ---------------- biblioteca ---------------- }

constructor TMAProtocolLibrary.Create;
begin
  inherited Create;
  FDialects := TList.Create;
  AddBuiltins;
end;

destructor TMAProtocolLibrary.Destroy;
begin
  Clear;
  FDialects.Free;
  inherited Destroy;
end;

procedure TMAProtocolLibrary.Clear;
var I: Integer;
begin
  for I := 0 to FDialects.Count - 1 do TMADialect(FDialects[I]).Free;
  FDialects.Clear;
  SetLength(Macros, 0);
end;

procedure TMAProtocolLibrary.AddBuiltins;
begin
  FDialects.Add(BuiltinDoctor);
  FDialects.Add(BuiltinStandard);
  FDialects.Add(BuiltinSSC32);
  FDialects.Add(BuiltinGcode);
end;

function TMAProtocolLibrary.GetDialect(I: Integer): TMADialect;
begin
  Result := TMADialect(FDialects[I]);
end;

function TMAProtocolLibrary.DialectCount: Integer;
begin
  Result := FDialects.Count;
end;

function TMAProtocolLibrary.IndexOfDialect(const AId: string): Integer;
begin
  for Result := 0 to FDialects.Count - 1 do
    if SameText(Dialects[Result].Id, AId) then Exit;
  Result := -1;
end;

function TMAProtocolLibrary.FindDialect(const AId: string): TMADialect;
var I: Integer;
begin
  I := IndexOfDialect(AId);
  if I < 0 then Result := nil else Result := Dialects[I];
end;

function TMAProtocolLibrary.AddCopy(ASource: TMADialect; const AName: string): TMADialect;
var N: Integer; Base: string;
begin
  Result := TMADialect.Create;
  Result.Assign(ASource);
  Result.Builtin := False;
  Result.Name := AName;
  Base := 'usuario.' + LowerCase(ASource.Id);
  N := 1;
  while IndexOfDialect(Base + '.' + IntToStr(N)) >= 0 do Inc(N);
  Result.Id := Base + '.' + IntToStr(N);
  FDialects.Add(Result);
end;

procedure TMAProtocolLibrary.DeleteDialect(I: Integer);
begin
  if Dialects[I].Builtin then raise Exception.Create('Dialeto pronto nao pode ser excluido');
  Dialects[I].Free;
  FDialects.Delete(I);
end;

function TMAProtocolLibrary.MacroIndex(const AName: string): Integer;
begin
  for Result := 0 to High(Macros) do
    if SameText(Macros[Result].Name, AName) then Exit;
  Result := -1;
end;

function TMAProtocolLibrary.SetMacro(const AName, ADescription, ABody: string; out AError: string): Boolean;
var I: Integer; Lines: TMAScriptLines; Errs: TStringList; Test: TMAMacros; Body: string; J: Integer;
begin
  AError := '';
  if not ValidMacroName(Trim(AName)) then
  begin
    AError := 'Nome invalido: use letras, numeros e _ (sem repetir um comando do padrao).';
    Exit(False);
  end;
  if Trim(ABody) = '' then
  begin
    AError := 'O comando precisa de pelo menos uma linha.';
    Exit(False);
  end;
  { confere o corpo com argumentos de exemplo }
  Test := Copy(Macros);
  I := MacroIndex(Trim(AName));
  if I < 0 then
  begin
    SetLength(Test, Length(Test) + 1);
    I := High(Test);
  end;
  Test[I].Name := UpperCase(Trim(AName));
  Test[I].Description := ADescription;
  Test[I].Body := ABody;
  Body := ABody;
  for J := 1 to 9 do Body := StringReplace(Body, '{' + IntToStr(J) + '}', '1', [rfReplaceAll]);
  Errs := TStringList.Create;
  try
    if not ParseScript(Body, Test, Lines, Errs) then
    begin
      AError := Errs.Text;
      Exit(False);
    end;
  finally Errs.Free; end;
  Macros := Test;
  Result := True;
end;

procedure TMAProtocolLibrary.DeleteMacro(I: Integer);
begin
  Delete(Macros, I, 1);
end;

function TMAProtocolLibrary.ToJSON: string;
var R: TJSONObject; A, M: TJSONArray; O: TJSONObject; I: Integer;
begin
  R := TJSONObject.Create;
  try
    R.Add('format', MA_PROTOCOLS_FORMAT);
    R.Add('schema_version', MA_PROTOCOLS_VERSION);
    A := TJSONArray.Create;
    for I := 0 to DialectCount - 1 do
      if not Dialects[I].Builtin then A.Add(Dialects[I].ToJSONObject);
    R.Add('dialects', A);
    M := TJSONArray.Create;
    for I := 0 to High(Macros) do
    begin
      O := TJSONObject.Create;
      O.Add('name', Macros[I].Name);
      O.Add('description', Macros[I].Description);
      O.Add('body', Macros[I].Body);
      M.Add(O);
    end;
    R.Add('macros', M);
    Result := R.FormatJSON;
  finally R.Free; end;
end;

function TMAProtocolLibrary.LoadFromJSON(const AJSON: string; out AError: string): Boolean;
var
  Data: TJSONData; R: TJSONObject; A: TJSONArray; I: Integer;
  NewD: TList; D: TMADialect; NewM: TMAMacros;
begin
  Result := False;
  AError := '';
  NewD := TList.Create;
  Data := nil;
  try
    try
      Data := GetJSON(AJSON);
      if not (Data is TJSONObject) then raise Exception.Create('raiz nao e objeto');
      R := TJSONObject(Data);
      if R.Get('format', '') <> MA_PROTOCOLS_FORMAT then raise Exception.Create('formato desconhecido');
      if R.Get('schema_version', 0) > MA_PROTOCOLS_VERSION then raise Exception.Create('versao mais nova que este MultiArm');
      A := R.Find('dialects') as TJSONArray;
      if A <> nil then
        for I := 0 to A.Count - 1 do
        begin
          D := TMADialect.Create;
          NewD.Add(D);
          D.LoadFromJSONObject(A.Objects[I]);
          if Trim(D.Id) = '' then raise Exception.Create('dialeto sem id');
        end;
      NewM := nil;
      A := R.Find('macros') as TJSONArray;
      if A <> nil then
      begin
        SetLength(NewM, A.Count);
        for I := 0 to A.Count - 1 do
        begin
          NewM[I].Name := UpperCase(A.Objects[I].Get('name', ''));
          NewM[I].Description := A.Objects[I].Get('description', '');
          NewM[I].Body := A.Objects[I].Get('body', '');
          if not ValidMacroName(NewM[I].Name) then raise Exception.Create('nome de comando invalido: ' + NewM[I].Name);
        end;
      end;
    except
      on E: Exception do
      begin
        AError := E.Message;
        for I := 0 to NewD.Count - 1 do TMADialect(NewD[I]).Free;
        Exit;
      end;
    end;
    Clear;
    AddBuiltins;
    for I := 0 to NewD.Count - 1 do
    begin
      D := TMADialect(NewD[I]);
      if IndexOfDialect(D.Id) >= 0 then D.Id := 'usuario.' + D.Id;
      FDialects.Add(D);
    end;
    Macros := NewM;
    Result := True;
  finally
    Data.Free;
    NewD.Free;
  end;
end;

procedure TMAProtocolLibrary.SaveToFile(const AFileName: string);
var SL: TStringList;
begin
  SL := TStringList.Create;
  try
    SL.Text := ToJSON;
    SL.SaveToFile(AFileName);
  finally SL.Free; end;
end;

function TMAProtocolLibrary.LoadFromFile(const AFileName: string; out AError: string): Boolean;
var SL: TStringList;
begin
  SL := TStringList.Create;
  try
    try
      SL.LoadFromFile(AFileName);
    except
      on E: Exception do
      begin
        AError := E.Message;
        Exit(False);
      end;
    end;
    Result := LoadFromJSON(SL.Text, AError);
  finally SL.Free; end;
end;

initialization
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  FS.ThousandSeparator := #0;
end.
