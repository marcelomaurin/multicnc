unit multiphysics_board;

{ Placa do MakePCB (.mpcb) ou do LaserPCB (.lpcb) no MultiPhysics: abre o
  arquivo, descobre o que cada componente e e procura erros de ligacao.

  A simulacao usa as redes do projeto (fios e trilhas). Uma ligacao que ainda
  nao virou trilha conta como feita na simulacao, mas aparece na analise. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, fpjson, jsonparser, makepcb_model, makepcb_library,
  makepcb_schematic, makepcb_route, makepcb_drc;

type
  TBoardPartKind = (pkUnknown, pkIgnored, pkConnector, pkResistor, pkCapacitor, pkInductor,
    pkDiode, pkLED, pkSwitch, pkPot, pkLDR, pkBuzzer, pkMCU, pkOtherMCU,
    pkBJT, pkNMOS, pkCrystal, pkBridge, pkRegulator, pk555);

  TFindingLevel = (flInfo, flWarning, flError);
  TBoardFinding = record
    Level: TFindingLevel;
    X, Y: Double;
    HasPos: Boolean;
    Text: string;
  end;
  TBoardFindings = array of TBoardFinding;

const
  { sinal de cada pino do microcontrolador: 0..7 PB, 8..15 PC, 16..23 PD }
  SIG_RESET = 14;
  SIG_ADC6 = 30;
  SIG_ADC7 = 31;
  SIG_VCC = 100;
  SIG_GND = 101;
  SIG_AREF = 102;
  SIG_NONE = 103;

type
  TSimBoard = class
  private
    FKinds: array of TBoardPartKind;
    FNetSize: array of Integer;
    procedure Classify;
    procedure DetectSupply;
    procedure Add(var R: TBoardFindings; ALevel: TFindingLevel; const S: string; C: Integer = -1; Pad: Integer = -1);
  public
    Doc: TMPDocument;
    FileName: string;
    MCU: Integer;                 { componente do ATmega328P; -1 = nenhum }
    NetPlus, NetMinus: Integer;   { redes da alimentacao; -1 = nao definida }
    constructor Create;
    destructor Destroy; override;
    { levanta excecao com a explicacao; nesse caso a placa anterior continua }
    procedure LoadFromFile(const FN: string);
    procedure Assign(Src: TMPDocument);
    function PartKind(C: Integer): TBoardPartKind;
    { valor em ohm; False = nao deu para entender }
    function PartValue(C: Integer; out V: Double): Boolean;
    function PadName(C, Pad: Integer): string;
    function NetPads(Net: Integer): Integer;
    { "U1.7, C1.1, R3.2..." }
    function NetText(Net: Integer): string;
    { pads de um pkBJT (base, coletor, emissor) ou pkNMOS (porta, dreno, fonte) }
    procedure TransistorPads(C: Integer; out B, Co, E: Integer; out PNP: Boolean);
    { segue a partir do pad por resistores em serie; devolve a rede em que para e a soma em ohm }
    function FollowSeries(C, Pad: Integer; out Ohms: Double): Integer;
    { sinal do pino do ATmega328P (SIG_...) }
    function MCUSignal(Pad: Integer): Integer;
    { pad do sinal; -1 = o encapsulamento nao tem }
    function MCUPad(Signal: Integer): Integer;
    { "D13 (PB5)" }
    function Analyze: TBoardFindings;
  end;

{ "10K", "4K7", "470R", "2,2k", "1M" -> ohm }
function BoardOhms(const S: string; out V: Double): Boolean;
{ tensao de um regulador da familia 78xx pelo valor; 0 = nao e }
function RegulatorVolts(const Value: string): Double;
function SignalName(Signal: Integer): string;
function FindingLevelName(L: TFindingLevel): string;

implementation

const
  DIP28: array[1..28] of Byte = (14, 16, 17, 18, 19, 20, SIG_VCC, SIG_GND, 6, 7, 21, 22, 23, 0, 1, 2, 3, 4, 5,
    SIG_VCC, SIG_AREF, SIG_GND, 8, 9, 10, 11, 12, 13);
  TQFP32: array[1..32] of Byte = (19, 20, SIG_GND, SIG_VCC, SIG_GND, SIG_VCC, 6, 7, 21, 22, 23, 0, 1, 2, 3, 4, 5,
    SIG_VCC, SIG_ADC6, SIG_AREF, SIG_GND, SIG_ADC7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 18);
  NANO30: array[1..30] of Byte = (17, 16, 14, SIG_GND, 18, 19, 20, 21, 22, 23, 0, 1, 2, 3, 4, 5,
    SIG_NONE, SIG_AREF, 8, 9, 10, 11, 12, 13, SIG_ADC6, SIG_ADC7, SIG_VCC, 14, SIG_GND, SIG_NONE);
  PROMINI24: array[1..24] of Byte = (17, 16, 14, SIG_GND, 18, 19, 20, 21, 22, 23, 0, 1, 2, 3, 4, 5,
    8, 9, 10, 11, SIG_VCC, 14, SIG_GND, SIG_NONE);

function BoardOhms(const S: string; out V: Double): Boolean;
var
  T, A, B: string;
  I: Integer;
  Mult, X, Y: Double;
  FS: TFormatSettings;
begin
  Result := False;
  V := 0;
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  T := StringReplace(Trim(S), ',', '.', [rfReplaceAll]);
  T := StringReplace(T, 'ohms', '', [rfReplaceAll, rfIgnoreCase]);
  T := StringReplace(T, 'ohm', '', [rfReplaceAll, rfIgnoreCase]);
  T := StringReplace(T, #$CE#$A9, '', [rfReplaceAll]);
  T := StringReplace(T, #$E2#$84#$A6, '', [rfReplaceAll]);
  { "10K 1%" e "470 5W": so o primeiro pedaco e a resistencia }
  T := Trim(T);
  I := Pos(' ', T);
  if I > 0 then
  begin
    A := Trim(Copy(T, I + 1, MaxInt));
    if (A <> '') and (A[1] in ['k', 'K', 'M', 'R', 'r']) and ((Length(A) = 1) or (A[2] = ' ')) then
      T := Copy(T, 1, I - 1) + A[1]
    else T := Copy(T, 1, I - 1);
  end;
  if T = '' then Exit;
  Mult := 1;
  I := 1;
  while (I <= Length(T)) and (T[I] in ['0'..'9', '.']) do Inc(I);
  A := Copy(T, 1, I - 1);
  B := '';
  if I <= Length(T) then
  begin
    case T[I] of
      'R', 'r', 'E': Mult := 1;
      'K', 'k': Mult := 1e3;
      'M': Mult := 1e6;
      'm': Mult := 1e-3;
      else Exit;
    end;
    B := Copy(T, I + 1, MaxInt);
  end;
  if (A = '') and (B = '') then Exit;
  X := 0; Y := 0;
  if (A <> '') and not TryStrToFloat(A, X, FS) then Exit;
  if (B <> '') and not TryStrToFloat('0.' + B, Y, FS) then Exit;
  V := (X + Y) * Mult;
  Result := V >= 0;
end;

function SignalName(Signal: Integer): string;
begin
  case Signal of
    16..23: Result := 'D' + IntToStr(Signal - 16);
    0..5: Result := 'D' + IntToStr(Signal + 8);
    6: Result := 'PB6';
    7: Result := 'PB7';
    8..13: Result := 'A' + IntToStr(Signal - 8);
    SIG_RESET: Result := 'RESET';
    SIG_ADC6: Result := 'A6';
    SIG_ADC7: Result := 'A7';
    SIG_VCC: Result := 'VCC';
    SIG_GND: Result := 'GND';
    SIG_AREF: Result := 'AREF';
    else Result := '-';
  end;
end;

function FindingLevelName(L: TFindingLevel): string;
begin
  case L of
    flError: Result := 'ERRO';
    flWarning: Result := 'Aviso';
    else Result := 'Nota';
  end;
end;

constructor TSimBoard.Create;
begin
  inherited Create;
  Doc := TMPDocument.Create;
  MCU := -1;
  NetPlus := -1;
  NetMinus := -1;
end;

destructor TSimBoard.Destroy;
begin
  Doc.Free;
  inherited Destroy;
end;

procedure TSimBoard.LoadFromFile(const FN: string);
var
  L: TStringList;
  J, C: TJSONData;
  S: string;
  Fresh: TMPDocument;
begin
  L := TStringList.Create;
  J := nil;
  try
    L.LoadFromFile(FN);
    S := L.Text;
    if SameText(ExtractFileExt(FN), '.lpcb') then
    begin
      J := GetJSON(S);
      C := nil;
      if J is TJSONObject then C := TJSONObject(J).Find('circuit');
      if not (C is TJSONObject) then
        raise Exception.Create('Este projeto do LaserPCB não tem circuito: ele só guarda desenhos importados ' +
          '(Gerber ou SVG), que não dizem quais são os componentes. Abra a placa do MakePCB (.mpcb).');
      S := C.AsJSON;
    end;
    Fresh := TMPDocument.Create;
    try
      Fresh.FromJSON(S, @MakePCBLibrary.Resolve);
      if Fresh.ComponentCount = 0 then raise Exception.Create('A placa não tem nenhum componente.');
    except
      Fresh.Free;
      raise;
    end;
    Doc.Free;
    Doc := Fresh;
    FileName := FN;
    Classify;
    DetectSupply;
  finally
    J.Free;
    L.Free;
  end;
end;

procedure TSimBoard.Assign(Src: TMPDocument);
begin
  Doc.FromJSON(Src.ToJSON, @MakePCBLibrary.Resolve);
  FileName := '';
  Classify;
  DetectSupply;
end;

{ 1 NPN, 2 PNP, 3 MOSFET N, 0 desconhecido }
function RegulatorVolts(const Value: string): Double;
var
  S: string;
  P, N: Integer;
begin
  Result := 0;
  S := StringReplace(UpperCase(Value), 'L', '', []);
  P := Pos('78', S);
  if (P = 0) or (Pos('MCP', S) > 0) then Exit;
  if TryStrToInt(Copy(S, P + 2, 2), N) and (N in [5, 6, 8, 9, 10, 12, 15, 18, 24]) then Result := N;
end;

function TransistorType(const S: string): Integer;
const
  NPN: array[0..13] of string = ('BC54', 'BC33', 'BC84', '2N2222', '2N3904', '2N5551', 'BD135', 'BD137', 'BD139', 'TIP31', 'TIP41', 'TIP120', 'TIP122', 'S8050');
  PNP: array[0..12] of string = ('BC55', 'BC32', 'BC85', '2N2907', '2N3906', '2N5401', 'BD136', 'BD138', 'BD140', 'TIP32', 'TIP42', 'TIP125', 'S8550');
  FET: array[0..4] of string = ('IRF540', 'IRFZ44', 'IRLZ44', '2N7000', 'BS170');
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to High(NPN) do if Pos(NPN[I], S) > 0 then Exit(1);
  for I := 0 to High(PNP) do if Pos(PNP[I], S) > 0 then Exit(2);
  for I := 0 to High(FET) do if Pos(FET[I], S) > 0 then Exit(3);
end;

procedure TSimBoard.TransistorPads(C: Integer; out B, Co, E: Integer; out PNP: Boolean);
var
  S, F: string;
begin
  F := UpperCase(Doc.Component(C).Footprint.Name);
  S := UpperCase(Doc.Component(C).Value) + ' ' + F;
  PNP := TransistorType(S) = 2;
  { ordem dos pads na biblioteca de componentes }
  if PartKind(C) = pkNMOS then
    if Pos('TO-220', F) > 0 then begin B := 0; Co := 1; E := 2; end       { G D S }
    else if Pos('SOT-23', F) > 0 then begin B := 0; E := 1; Co := 2; end   { G S D }
    else begin E := 0; B := 1; Co := 2; end                                { S G D }
  else if Pos('TO-220', F) > 0 then begin B := 0; Co := 1; E := 2; end     { B C E }
  else if Pos('SOT-23', F) > 0 then begin B := 0; E := 1; Co := 2; end     { B E C }
  else if Pos('TO-126', F) > 0 then begin E := 0; Co := 1; B := 2; end     { E C B }
  else begin E := 0; B := 1; Co := 2; end;                                 { E B C }
end;

function TSimBoard.FollowSeries(C, Pad: Integer; out Ohms: Double): Integer;
var
  Step, I, J, NC, NP: Integer;
  V: Double;
begin
  Ohms := 0;
  Result := Doc.PadNet(C, Pad);
  for Step := 1 to 8 do
  begin
    if (Result < 0) or (Result = NetPlus) or (Result = NetMinus) or (NetPads(Result) <> 2) then Exit;
    NC := -1; NP := -1;
    for I := 0 to Doc.ComponentCount - 1 do
      for J := 0 to Doc.Component(I).PadCount - 1 do
        if (I <> C) and (Doc.PadNet(I, J) = Result) then begin NC := I; NP := J; end;
    if (NC < 0) or (FKinds[NC] <> pkResistor) or not PartValue(NC, V) then Exit;
    Ohms := Ohms + V;
    C := NC;
    Result := Doc.PadNet(NC, 1 - NP);
  end;
end;

procedure TSimBoard.Classify;
var
  I, J, N, Max: Integer;
  C: TMPComponent;
  Name, Pre: string;
  K: TBoardPartKind;
begin
  MCU := -1;
  SetLength(FKinds, Doc.ComponentCount);
  Doc.ComputeNets;
  Max := Doc.NetCount;
  SetLength(FNetSize, Max);
  for I := 0 to High(FNetSize) do FNetSize[I] := 0;
  for I := 0 to Doc.ComponentCount - 1 do
  begin
    C := Doc.Component(I);
    for J := 0 to C.PadCount - 1 do
    begin
      N := Doc.PadNet(I, J);
      if N < 0 then Continue;
      if N >= Length(FNetSize) then SetLength(FNetSize, N + 1);
      Inc(FNetSize[N]);
    end;
    Name := UpperCase(C.Footprint.Name);
    Pre := UpperCase(C.Footprint.RefPrefix);
    K := pkUnknown;
    case C.Footprint.Body of
      bkResistor: if C.PadCount = 2 then K := pkResistor;
      bkCapCeramic, bkCapFilm, bkCapElectrolytic: if C.PadCount = 2 then K := pkCapacitor;
      bkDiode: if C.PadCount = 2 then K := pkDiode;
      bkLED: if C.PadCount = 2 then K := pkLED;
      bkSwitch: if C.PadCount in [2, 4] then K := pkSwitch;
      bkPot: if (C.PadCount = 3) and (Pre = 'VR') then K := pkPot;
      bkLDR: if C.PadCount = 2 then K := pkLDR;
      bkBuzzer: if C.PadCount = 2 then K := pkBuzzer;
      bkCrystal: K := pkCrystal;
      bkTransistor: if (C.PadCount = 3) and (TransistorType(UpperCase(C.Value + ' ' + C.Footprint.Name)) <> 0) then
        if TransistorType(UpperCase(C.Value + ' ' + C.Footprint.Name)) = 3 then K := pkNMOS else K := pkBJT;
      bkPad: K := pkIgnored;
      bkHeader, bkTerminal: K := pkConnector;
    end;
    if (K = pkResistor) and (Pre <> 'R') then K := pkUnknown;
    if (K = pkUnknown) and (C.PadCount = 2) then
      if Pre = 'R' then K := pkResistor
      else if Pre = 'C' then K := pkCapacitor
      else if Pre = 'L' then K := pkInductor;
    if C.IsPadOnly then K := pkIgnored;
    { ponte: +, ~, -, ~; regulador 78xx: IN, GND, OUT (78Lxx: OUT, GND, IN) }
    if (C.PadCount = 4) and (Pos('PONTE', Name) > 0) then K := pkBridge;
    if (C.PadCount = 3) and (RegulatorVolts(C.Value) > 0) then K := pkRegulator;
    if (C.PadCount = 2) and ((Pos('FUSIVEL', Name) > 0) or (Pos('FUSÍVEL', Name) > 0)) then K := pkInductor;
    { zener, TVS e afins conduzem ao contrario: o modelo de diodo nao serve }
    if (K = pkDiode) and ((Pos('ZENER', Name) > 0) or (Pos('TVS', Name) > 0) or (Pre = 'DZ')) then K := pkUnknown;
    if (C.PadCount = 8) and (Pos('555', UpperCase(C.Value + ' ' + Name)) > 0) then K := pk555;
    if ((Pos('ATMEGA328P', Name) = 1) and (Pos('328PB', Name) = 0) and ((C.PadCount = 28) or (C.PadCount = 32))) or
      ((Name = 'ARDUINO NANO') and (C.PadCount = 30)) or ((Name = 'ARDUINO PRO MINI') and (C.PadCount = 24)) then
      K := pkMCU
    else if SameText(C.Footprint.Category, 'Microcontroladores') or (Pos('ESP32', Name) > 0) or
      (Pos('ARDUINO', Name) = 1) or (Pos('ESP8266', Name) > 0) or (Pos('NODEMCU', Name) > 0) or
      (Pos('PICO', Name) > 0) or (Pos('XIAO', Name) > 0) or (Pos('BLUE PILL', Name) > 0) then
      K := pkOtherMCU;
    if (K = pkMCU) and (MCU < 0) then MCU := I;
    FKinds[I] := K;
  end;
end;

function TSimBoard.PartKind(C: Integer): TBoardPartKind;
begin
  Result := FKinds[C];
end;

function TSimBoard.PartValue(C: Integer; out V: Double): Boolean;
var
  S: string;
begin
  S := Doc.Component(C).Value;
  if S = '' then S := Doc.Component(C).Footprint.DefaultValue;
  Result := BoardOhms(S, V);
end;

function TSimBoard.PadName(C, Pad: Integer): string;
begin
  Result := Doc.Component(C).Ref + '.' + Doc.Component(C).Footprint.Pads[Pad].Name;
end;

function TSimBoard.NetPads(Net: Integer): Integer;
begin
  if (Net < 0) or (Net > High(FNetSize)) then Result := 0 else Result := FNetSize[Net];
end;

function TSimBoard.NetText(Net: Integer): string;
var
  I, J, N: Integer;
begin
  Result := '';
  N := 0;
  for I := 0 to Doc.ComponentCount - 1 do
    for J := 0 to Doc.Component(I).PadCount - 1 do
      if Doc.PadNet(I, J) = Net then
      begin
        Inc(N);
        if N > 4 then Exit(Result + '...');
        if Result <> '' then Result := Result + ', ';
        Result := Result + PadName(I, J);
      end;
end;

function TSimBoard.MCUSignal(Pad: Integer): Integer;
begin
  Result := SIG_NONE;
  if (MCU < 0) or (Pad < 0) or (Pad >= Doc.Component(MCU).PadCount) then Exit;
  case Doc.Component(MCU).PadCount of
    28: Result := DIP28[Pad + 1];
    32: Result := TQFP32[Pad + 1];
    30: Result := NANO30[Pad + 1];
    24: Result := PROMINI24[Pad + 1];
  end;
end;

function TSimBoard.MCUPad(Signal: Integer): Integer;
var
  I: Integer;
begin
  Result := -1;
  if MCU < 0 then Exit;
  for I := 0 to Doc.Component(MCU).PadCount - 1 do
    if MCUSignal(I) = Signal then Exit(I);
end;

{ sem microcontrolador, a alimentacao vem dos simbolos VCC e GND do esquema;
  se nao houver, quem escolhe e o usuario }
procedure TSimBoard.DetectSupply;
var
  Sch: TMPSchematic;
  Nets: TMPSchNets;
  I, J, C, Net: Integer;
  Part: TMPPart;
  S: string;
begin
  NetPlus := -1;
  NetMinus := -1;
  if MCU >= 0 then
  begin
    { a rede com mais pinos: um pino de VCC solto nao decide }
    for I := 0 to Doc.Component(MCU).PadCount - 1 do
    begin
      Net := Doc.PadNet(MCU, I);
      if MCUSignal(I) = SIG_VCC then
        if NetPads(Net) > NetPads(NetPlus) then NetPlus := Net;
      if MCUSignal(I) = SIG_GND then
        if NetPads(Net) > NetPads(NetMinus) then NetMinus := Net;
    end;
    Exit;
  end;
  if Doc.SchematicJSON = '' then
  begin
    for I := 0 to Doc.ComponentCount - 1 do
      if PartKind(I) = pk555 then
      begin
        NetPlus := Doc.PadNet(I, 7);
        NetMinus := Doc.PadNet(I, 0);
        Exit;
      end;
    Exit;
  end;
  Sch := TMPSchematic.Create;
  try
    Sch.FromJSON(Doc.SchematicJSON);
    Nets := MPSchNets(Sch);
    for I := 0 to High(Nets) do
    begin
      S := UpperCase(Nets[I].Name);
      for J := 0 to High(Nets[I].Pins) do
      begin
        Part := Sch.Part(Nets[I].Pins[J].Part);
        C := Doc.IndexOfComponent(Doc.FindComponent(Part.Ref));
        if (C < 0) or (Part.Symbol.Pins[Nets[I].Pins[J].Pin].Pad >= Doc.Component(C).PadCount) then Continue;
        Net := Doc.PadNet(C, Part.Symbol.Pins[Nets[I].Pins[J].Pin].Pad);
        if (NetMinus < 0) and (S = 'GND') then NetMinus := Net;
        if (NetPlus < 0) and ((S = 'VCC') or (S = '+5V') or (S = '5V') or (S = '+12V') or (S = '+9V')) then NetPlus := Net;
      end;
    end;
  finally
    Sch.Free;
  end;
end;

procedure TSimBoard.Add(var R: TBoardFindings; ALevel: TFindingLevel; const S: string; C: Integer; Pad: Integer);
var
  N: Integer;
  P: TMPPoint;
begin
  N := Length(R);
  SetLength(R, N + 1);
  R[N].Level := ALevel;
  R[N].Text := S;
  R[N].HasPos := C >= 0;
  R[N].X := 0;
  R[N].Y := 0;
  if C < 0 then Exit;
  if Pad >= 0 then P := Doc.Component(C).PadPos(Pad)
  else P := MPPoint(Doc.Component(C).X, Doc.Component(C).Y);
  R[N].X := P.X;
  R[N].Y := P.Y;
end;

function TSimBoard.Analyze: TBoardFindings;
var
  R: TBoardFindings;
  Drc: TMPDrcIssues;
  I, J, N, Net, NetA, CA, PA, CB, PB: Integer;
  C: TMPComponent;
  V: Double;
  S: string;
  HasPlus, HasMinus, PNP: Boolean;
  Ohm1, Ohm2: Double;
  Sch: TMPSchematic;
  Nets: TMPSchNets;
  Owner: array of Integer;

  function SchPad(NetIndex, PinIndex: Integer; out Comp, Pad: Integer): Boolean;
  var
    P: TMPPart;
  begin
    P := Sch.Part(Nets[NetIndex].Pins[PinIndex].Part);
    Comp := Doc.IndexOfComponent(Doc.FindComponent(P.Ref));
    Pad := P.Symbol.Pins[Nets[NetIndex].Pins[PinIndex].Pin].Pad;
    Result := (Comp >= 0) and (Pad >= 0) and (Pad < Doc.Component(Comp).PadCount);
  end;

begin
  R := nil;
  { 1. alimentacao }
  if (Doc.ComponentCount > 0) and ((NetPlus < 0) or (NetMinus < 0)) then
    Add(R, flInfo, 'Alimentação não definida: escolha a rede do positivo e a do GND para calcular tensões e correntes.');
  if (NetPlus >= 0) and (NetPlus = NetMinus) then
  begin
    CA := -1; PA := -1;
    for I := 0 to Doc.ComponentCount - 1 do
      for J := 0 to Doc.Component(I).PadCount - 1 do
        if (CA < 0) and (Doc.PadNet(I, J) = NetPlus) then begin CA := I; PA := J; end;
    Add(R, flError, 'Curto na alimentação: o positivo e o GND estão na mesma rede (' + NetText(NetPlus) + ').', CA, PA);
  end;
  if MCU >= 0 then
    for I := 0 to Doc.Component(MCU).PadCount - 1 do
    begin
      J := MCUSignal(I);
      if (J <> SIG_VCC) and (J <> SIG_GND) then Continue;
      Net := Doc.PadNet(MCU, I);
      if NetPads(Net) < 2 then
      begin
        { o Nano e o Pro Mini ligam os GND por dentro }
        if (Doc.Component(MCU).PadCount in [24, 30]) and (J = SIG_GND) and (NetPads(NetMinus) > 1) then Continue;
        Add(R, flError, Format('%s (%s) do microcontrolador está solto.', [PadName(MCU, I), SignalName(J)]), MCU, I);
      end
      else if (J = SIG_VCC) and (Net <> NetPlus) then
        Add(R, flWarning, Format('%s (VCC) não está na mesma rede dos outros pinos de VCC.', [PadName(MCU, I)]), MCU, I)
      else if (J = SIG_GND) and (Net <> NetMinus) then
        Add(R, flError, Format('%s (GND) não está na mesma rede dos outros pinos de GND.', [PadName(MCU, I)]), MCU, I);
    end;
  if (MCU >= 0) and (MCUPad(SIG_RESET) >= 0) and (NetMinus >= 0) and (Doc.PadNet(MCU, MCUPad(SIG_RESET)) = NetMinus) then
    Add(R, flError, Format('%s (RESET) está ligado ao GND: o microcontrolador nunca sai do reset.', [PadName(MCU, MCUPad(SIG_RESET))]),
      MCU, MCUPad(SIG_RESET));
  { 2. curtos, folgas, trilhas que faltam e itens fora da placa }
  Drc := MPCheckDesign(Doc);
  for I := 0 to High(Drc) do
  begin
    N := Length(R);
    SetLength(R, N + 1);
    if Drc[I].Kind in [dkShort, dkUnrouted] then R[N].Level := flError else R[N].Level := flWarning;
    R[N].Text := Drc[I].Text;
    R[N].X := Drc[I].X;
    R[N].Y := Drc[I].Y;
    R[N].HasPos := True;
  end;
  { 3. cada componente }
  for I := 0 to Doc.ComponentCount - 1 do
  begin
    C := Doc.Component(I);
    case FKinds[I] of
      pkResistor, pkCapacitor, pkInductor, pkDiode, pkLED, pkLDR, pkBuzzer:
        begin
          for J := 0 to 1 do
            if NetPads(Doc.PadNet(I, J)) < 2 then
              Add(R, flWarning, Format('%s está solto: o componente não faz nada.', [PadName(I, J)]), I, J);
          if (Doc.PadNet(I, 0) = Doc.PadNet(I, 1)) and (Doc.PadNet(I, 0) >= 0) then
            Add(R, flError, Format('%s está em curto: os dois terminais estão na mesma rede.', [C.Ref]), I);
          { pad 1 = catodo. Um LED so acende com o anodo mais positivo: catodo preso
            no positivo ou anodo preso no GND nunca acende }
          if FKinds[I] = pkLED then
          begin
            CA := FollowSeries(I, 0, Ohm1);
            CB := FollowSeries(I, 1, Ohm2);
            if (CA <> CB) and (NetPlus <> NetMinus) and (((CA >= 0) and (CA = NetPlus)) or ((CB >= 0) and (CB = NetMinus))) then
              Add(R, flError, Format('%s está invertido: o catodo (pino 1) vai para o positivo ou o anodo (pino 2) para o GND, e ele nunca acende.', [C.Ref]), I)
            else if (CA >= 0) and (CB >= 0) and (Ohm1 + Ohm2 > 20000) then
              Add(R, flWarning, Format('%s tem %.0f kohm em série: a 5 V passa menos de 0,2 mA e ele quase não acende. Confira o valor do resistor.',
                [C.Ref, (Ohm1 + Ohm2) / 1000]), I);
          end;
        end;
      pkBJT, pkNMOS:
        begin
          TransistorPads(I, PA, CA, PB, PNP);
          for J := 0 to 2 do
            if NetPads(Doc.PadNet(I, J)) < 2 then
              Add(R, flWarning, Format('%s está solto.', [PadName(I, J)]), I, J);
          if (Doc.PadNet(I, CA) >= 0) and (Doc.PadNet(I, CA) = Doc.PadNet(I, PB)) then
            Add(R, flWarning, Format('%s: os dois terminais da carga (%s e %s) estão na mesma rede.', [C.Ref, PadName(I, CA), PadName(I, PB)]), I);
          if FKinds[I] = pkBJT then
          begin
            Net := Doc.PadNet(I, PA);
            if (Net >= 0) and (((Net = NetPlus) and not PNP) or ((Net = NetMinus) and PNP)) then
              Add(R, flError, Format('%s: a base está ligada direto na alimentação, sem resistor; o transistor queima.', [C.Ref]), I, PA);
          end;
        end;
      pkRegulator:
        begin
          for J := 0 to 2 do
            if NetPads(Doc.PadNet(I, J)) < 2 then
              Add(R, flError, Format('%s do regulador está solto.', [PadName(I, J)]), I, J);
          for J := 0 to 2 do
            if (Doc.PadNet(I, J) >= 0) and (Doc.PadNet(I, J) = Doc.PadNet(I, (J + 1) mod 3)) then
              Add(R, flError, Format('%s: %s e %s do regulador estão em curto.', [C.Ref, PadName(I, J), PadName(I, (J + 1) mod 3)]), I, J);
        end;
      pkCrystal:
        begin
          for J := 0 to C.PadCount - 1 do
            if ((J = 0) or (J = C.PadCount - 1)) and (NetPads(Doc.PadNet(I, J)) < 2) then
              Add(R, flWarning, Format('%s do cristal está solto.', [PadName(I, J)]), I, J);
          if (MCU >= 0) and (Doc.Component(MCU).PadCount in [28, 32]) then
          begin
            { XTAL1 e XTAL2 = PB6 e PB7 }
            HasPlus := False; HasMinus := False;
            for J := 0 to C.PadCount - 1 do
            begin
              Net := Doc.PadNet(I, J);
              if Net < 0 then Continue;
              if Net = Doc.PadNet(MCU, MCUPad(6)) then HasPlus := True;
              if Net = Doc.PadNet(MCU, MCUPad(7)) then HasMinus := True;
            end;
            if not (HasPlus and HasMinus) and (Pos('32.768', C.Value) = 0) then
              Add(R, flError, Format('%s não chega aos pinos do cristal (XTAL1 e XTAL2) do microcontrolador: com o ajuste de fábrica do Arduino o programa não roda.', [C.Ref]), I);
          end;
        end;
      pkConnector:
        if (C.Footprint.Body = bkTerminal) and (C.PadCount = 2) and (NetPlus >= 0) and (NetMinus >= 0) then
        begin
          CA := Doc.PadNet(I, 0); CB := Doc.PadNet(I, 1);
          if (CA = NetPlus) and (CB = NetMinus) then
            Add(R, flInfo, Format('%s recebe a alimentação: pino 1 no positivo e pino 2 no GND.', [C.Ref]), I)
          else if (CA = NetMinus) and (CB = NetPlus) then
            Add(R, flWarning, Format('%s está com o pino 1 no GND e o pino 2 no positivo; o costume é o contrário. Confira antes de ligar a fonte.', [C.Ref]), I)
          else if (NetPads(CA) < 2) or (NetPads(CB) < 2) then
            Add(R, flWarning, Format('%s tem um pino solto: a corrente não tem por onde voltar.', [C.Ref]), I);
        end;
      pkPot:
        begin
          if NetPads(Doc.PadNet(I, 1)) < 2 then
            Add(R, flWarning, Format('%s: o cursor do potenciômetro está solto.', [PadName(I, 1)]), I, 1);
          if (NetPads(Doc.PadNet(I, 0)) < 2) and (NetPads(Doc.PadNet(I, 2)) < 2) then
            Add(R, flWarning, Format('%s: as duas pontas do potenciômetro estão soltas.', [C.Ref]), I)
          else if ((NetPads(Doc.PadNet(I, 0)) < 2) or (NetPads(Doc.PadNet(I, 2)) < 2)) and (MCU >= 0) then
          begin
            { ligado a uma entrada analogica precisa das duas pontas }
            for J := 0 to Doc.Component(MCU).PadCount - 1 do
              if (MCUSignal(J) in [8..13, SIG_ADC6, SIG_ADC7]) and (Doc.PadNet(MCU, J) >= 0) and (Doc.PadNet(MCU, J) = Doc.PadNet(I, 1)) then
                Add(R, flWarning, Format('%s: uma das pontas está solta; a entrada analógica lê sempre quase o mesmo valor.', [C.Ref]), I);
          end;
        end;
      pkSwitch:
        if C.PadCount = 4 then
        begin
          HasPlus := (NetPads(Doc.PadNet(I, 0)) > 1) or (NetPads(Doc.PadNet(I, 1)) > 1);
          HasMinus := (NetPads(Doc.PadNet(I, 2)) > 1) or (NetPads(Doc.PadNet(I, 3)) > 1);
          if not (HasPlus and HasMinus) then
            Add(R, flWarning, Format('%s: os pinos 1 e 2 são o mesmo contato, e 3 e 4 o outro. Um dos lados está solto.', [C.Ref]), I)
          { pino sem ligacao tem rede -1: dois deles nao sao um curto }
          else if ((Doc.PadNet(I, 0) >= 0) and ((Doc.PadNet(I, 0) = Doc.PadNet(I, 2)) or (Doc.PadNet(I, 0) = Doc.PadNet(I, 3)))) or
            ((Doc.PadNet(I, 1) >= 0) and ((Doc.PadNet(I, 1) = Doc.PadNet(I, 2)) or (Doc.PadNet(I, 1) = Doc.PadNet(I, 3)))) then
            Add(R, flWarning, Format('%s: os dois lados do botão estão na mesma rede; apertar não muda nada.', [C.Ref]), I);
        end;
    end;
    if FKinds[I] in [pkResistor, pkPot] then
      if not PartValue(I, V) then
        Add(R, flWarning, Format('%s: não entendi o valor "%s"; a simulação usa 10K.', [C.Ref, C.Value]), I);
    if FKinds[I] = pkUnknown then
      Add(R, flInfo, Format('%s (%s): a simulação não tem modelo para este componente e o trata como desligado.',
        [C.Ref, C.Footprint.Name]), I);
    if FKinds[I] = pkOtherMCU then
      Add(R, flInfo, Format('%s (%s): por enquanto so o ATmega328P (chip, Arduino Nano e Pro Mini) roda programa.',
        [C.Ref, C.Footprint.Name]), I);
  end;
  { 4. esquema x placa }
  if Doc.SchematicJSON <> '' then
  begin
    Sch := TMPSchematic.Create;
    try
      Sch.FromJSON(Doc.SchematicJSON);
      for I := 0 to Sch.PartCount - 1 do
        if Doc.FindComponent(Sch.Part(I).Ref) = nil then
          Add(R, flError, Format('%s está no esquema e falta na placa.', [Sch.Part(I).Ref]));
      Nets := MPSchNets(Sch);
      SetLength(Owner, Length(FNetSize));
      for I := 0 to High(Owner) do Owner[I] := -1;
      for I := 0 to High(Nets) do
      begin
        CA := -1; PA := -1; NetA := -1;
        for J := 0 to High(Nets[I].Pins) do
        begin
          if not SchPad(I, J, CB, PB) then Continue;
          Net := Doc.PadNet(CB, PB);
          if Net < 0 then Continue;
          if CA < 0 then begin CA := CB; PA := PB; NetA := Net; end
          else if Net <> NetA then
            Add(R, flError, Format('O esquema liga %s a %s, mas a placa não.', [PadName(CA, PA), PadName(CB, PB)]), CB, PB);
          if (Owner[Net] >= 0) and (Owner[Net] <> I) then
          begin
            if Nets[I].Name <> '' then S := ' (' + Nets[I].Name + ')' else S := '';
            Add(R, flError, Format('A placa junta duas redes que o esquema separa, em %s%s.', [PadName(CB, PB), S]), CB, PB);
          end
          else Owner[Net] := I;
        end;
      end;
    finally
      Sch.Free;
    end;
  end;
  Result := R;
end;

end.
