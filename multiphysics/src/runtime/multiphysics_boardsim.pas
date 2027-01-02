unit multiphysics_boardsim;

{ Roda o programa do ATmega328P dentro da placa.

  O microcontrolador executa ciclo a ciclo (multiphysics_avr). Cada vez que uma
  saida muda, o circuito em volta e resolvido (multiphysics_circuit_newton) e as
  tensoes voltam para as entradas digitais e analogicas. O circuito e resolvido
  em regime permanente: capacitor conta como aberto e indutor como fio, entao
  filtros RC e tempos de carga nao aparecem.

  Pinos do ATmega: saida com 25 ohm em serie, pull-up de 35 k. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, makepcb_model, multiphysics_board, multiphysics_avr,
  multiphysics_circuit_newton;

const
  PIN_COUNT = 32;             { 0..23 portas B, C e D; 30 e 31 = A6 e A7 }
  PIN_LIMIT_A = 0.040;        { limite do ATmega328P por pino }
  LED_LIMIT_A = 0.030;
  MCU_MAX_V = 5.5;            { acima disso o ATmega328P queima (limite do fabricante: 6 V) }

type
  TBoardInput = record
    Comp: Integer;            { componente; -1 = tensao aplicada no pino Signal }
    Signal: Integer;
    Kind: TBoardPartKind;
    Value: Double;            { botao 0/1; potenciometro e LDR 0..1; pino em V, < 0 = solto }
    Text: string;
  end;

  TPartReading = record
    Current: Double;          { media no ultimo intervalo, em A }
    Peak: Double;
    Toggles: Integer;         { trocas liga/desliga no ultimo intervalo }
  end;

  TSolution = record
    Key: QWord;
    Used, Ok: Boolean;
    Volts: array[0..PIN_COUNT - 1] of Double;
    PinAmps: array[0..PIN_COUNT - 1] of Double;
    ARef, Supply: Double;
    Amps: array of Double;    { corrente em cada componente }
  end;

  T555State = record
    Comp: Integer;
    OutHigh: Boolean;
    VCap, R1, R2, C: Double;
  end;

  TBoardSim = class
  private
    FBoard: TSimBoard;
    FCircuit: TNewtonCircuit;
    F555: array of T555State;
    FCache: array[0..511] of TSolution;
    FNow: Integer;            { posicao da solucao atual }
    FDirty: Boolean;
    FSum, FPeak: array of Double;
    FToggle: array of Integer;
    FOn: array of Boolean;
    FVoltSum: array[0..PIN_COUNT - 1] of Double;
    FSupplySum, FWeight: Double;
    FReadings: array of TPartReading;
    FPinAverage: array[0..PIN_COUNT - 1] of Double;
    FSupplyCurrent: Double;
    FWarned: TStringList;
    FWarnings: TBoardFindings;
    procedure Warn(const Id, S: string; Comp, Pad: Integer);
    function StateKey: QWord;
    procedure Solve(Key: QWord; var S: TSolution);
    procedure Inspect(const S: TSolution);
    procedure Apply;
    function TouchesUnknown(C: Integer): Boolean;
    function PinSignalState(Signal: Integer): Integer;
    function NodeOf(C, Pad: Integer): string;
    function NetNode(Net: Integer): string;
    function Reading(C: Integer): TPartReading;
  public
    MCU: TAVR;
    Supply: Double;
    Inputs: array of TBoardInput;
    { a placa continua sendo de quem chamou }
    constructor Create(ABoard: TSimBoard);
    destructor Destroy; override;
    { refaz a lista de entradas depois de trocar a placa ou a alimentacao }
    procedure Rebuild;
    procedure Restart;
    procedure SetInput(I: Integer; V: Double);
    { vazio = pode rodar }
    function Problem: string;
    { avanca Dt segundos simulados, no maximo MaxMs de relogio; devolve quanto andou }
    function Advance(Dt: Double; MaxMs: Integer = 0): Double;
    { circuito com o microcontrolador parado: so para os avisos de corrente }
    procedure CheckStatic;
    { solucoes novas desde a ultima chamada }
    function TakeWarnings: TBoardFindings;
    function PinIsOutput(Signal: Integer): Boolean;
    { a rede do pino tem algo alem dele? }
    function PinConnected(Signal: Integer): Boolean;
    property Part[C: Integer]: TPartReading read Reading;
    function PinVolts(Signal: Integer): Double;     { media no ultimo intervalo }
    property SupplyCurrent: Double read FSupplyCurrent;
  end;

{ LED com queda Vf a 10 mA }
function AddLED(C: TNewtonCircuit; const Anode, Cathode: string; Vf: Double): Integer;

implementation

{ O modelo de diodo e exponencial ate 40 vezes N x Vt; dali em diante e uma
  reta. N acompanha a queda para o LED (azul inclusive) trabalhar em 30 vezes. }
function AddLED(C: TNewtonCircuit; const Anode, Cathode: string; Vf: Double): Integer;
begin
  Result := C.AddDiode(Anode, Cathode, 0.010 / Exp(30), Vf / (30 * THERMAL_VOLTAGE));
end;

constructor TBoardSim.Create(ABoard: TSimBoard);
begin
  inherited Create;
  FBoard := ABoard;
  FCircuit := TNewtonCircuit.Create;
  FWarned := TStringList.Create;
  FWarned.Sorted := True;
  MCU := TAVR.Create;
  Supply := 5;
  Rebuild;
end;

destructor TBoardSim.Destroy;
begin
  MCU.Free;
  FWarned.Free;
  FCircuit.Free;
  inherited Destroy;
end;

procedure TBoardSim.Rebuild;
var
  I, Sig, Pad: Integer;
  K: TBoardPartKind;

  procedure AddInput(Comp, Signal: Integer; Kind: TBoardPartKind; Value: Double; const S: string);
  var
    N: Integer;
  begin
    N := Length(Inputs);
    SetLength(Inputs, N + 1);
    Inputs[N].Comp := Comp;
    Inputs[N].Signal := Signal;
    Inputs[N].Kind := Kind;
    Inputs[N].Value := Value;
    Inputs[N].Text := S;
  end;

begin
  Inputs := nil;
  for I := 0 to FBoard.Doc.ComponentCount - 1 do
  begin
    K := FBoard.PartKind(I);
    case K of
      pkSwitch: AddInput(I, -1, K, 0, FBoard.Doc.Component(I).Ref + ' (botão)');
      pkPot: AddInput(I, -1, K, 0.5, FBoard.Doc.Component(I).Ref + ' (potenciômetro)');
      pkLDR: AddInput(I, -1, K, 0.5, FBoard.Doc.Component(I).Ref + ' (luz no LDR)');
    end;
  end;
  { qualquer pino pode receber uma tensao de fora: sensor, conector ou modulo }
  if FBoard.MCU >= 0 then
    for Sig := 0 to PIN_COUNT - 1 do
    begin
      Pad := FBoard.MCUPad(Sig);
      if (Pad < 0) or (Sig in [6, 7, SIG_RESET]) then Continue;
      AddInput(-1, Sig, pkConnector, -1, 'Pino ' + SignalName(Sig));
    end;
  Restart;
end;

procedure TBoardSim.Restart;
var
  I, N: Integer;
begin
  N := FBoard.Doc.ComponentCount;
  F555 := nil;
  for I := 0 to N - 1 do
    if FBoard.PartKind(I) = pk555 then
    begin
      SetLength(F555, Length(F555) + 1);
      F555[High(F555)].Comp := I;
      F555[High(F555)].OutHigh := True;
      F555[High(F555)].VCap := 0;
      F555[High(F555)].R1 := 10000;
      F555[High(F555)].R2 := 100000;
      F555[High(F555)].C := 10e-6;
    end;
  SetLength(FSum, N); SetLength(FPeak, N); SetLength(FToggle, N); SetLength(FOn, N); SetLength(FReadings, N);
  for I := 0 to N - 1 do
  begin
    FOn[I] := False;
    FillChar(FReadings[I], SizeOf(FReadings[I]), 0);
  end;
  FillChar(FPinAverage, SizeOf(FPinAverage), 0);
  FSupplyCurrent := 0;
  FWarned.Clear;
  FWarnings := nil;
  MCU.VCC := Supply;
  MCU.VRef := Supply;
  MCU.Reset;
  FDirty := True;
end;

procedure TBoardSim.SetInput(I: Integer; V: Double);
begin
  if Inputs[I].Value = V then Exit;
  Inputs[I].Value := V;
  FDirty := True;
end;

function TBoardSim.Problem: string;
begin
  Result := '';
  if FBoard.Doc.ComponentCount = 0 then Exit('Abra uma placa primeiro.');
  if (FBoard.MCU >= 0) and ((FBoard.NetPads(FBoard.NetPlus) < 2) or (FBoard.NetPads(FBoard.NetMinus) < 2)) then
    Exit('O microcontrolador está sem alimentação: ligue os pinos de VCC e de GND na placa.');
  if (FBoard.NetPlus < 0) or (FBoard.NetMinus < 0) then
    Exit('Escolha as redes da alimentação (positivo e GND).');
  { Nano e Pro Mini tem regulador, mas ele entra por VIN/RAW, nao pelo 5V }
  if (FBoard.MCU >= 0) and (Supply > MCU_MAX_V) then
    Exit(Format('Com %.1f V no VCC o microcontrolador queima; o máximo é 5,5 V. Use um regulador (7805) ou baixe a alimentação.', [Supply]));
  if FBoard.NetPlus = FBoard.NetMinus then
    Exit('A alimentação está em curto: o positivo e o GND estão na mesma rede. Corrija a placa antes de rodar.');
  if (FBoard.MCU < 0) and (Length(F555) = 0) then Exit('Esta placa não tem um ATmega328P (chip, Arduino Nano ou Pro Mini) para rodar o programa.');
  if (FBoard.MCU >= 0) and not MCU.Loaded then Exit('Abra o programa compilado (.hex).');
  if MCU.Error <> '' then Exit(MCU.Error);
end;

function TBoardSim.NetNode(Net: Integer): string;
begin
  if Net = FBoard.NetMinus then Result := '0' else Result := 'n' + IntToStr(Net);
end;

function TBoardSim.NodeOf(C, Pad: Integer): string;
var
  Net: Integer;
begin
  Net := FBoard.Doc.PadNet(C, Pad);
  if Net < 0 then Result := Format('c%d_%d', [C, Pad]) else Result := NetNode(Net);
end;

{ 0 entrada, 1 entrada com pull-up, 2 saida em 0, 3 saida em 1 }
function TBoardSim.PinSignalState(Signal: Integer): Integer;
var
  P: TAVRPort;
  M: Byte;
begin
  Result := 0;
  if Signal > 23 then Exit;
  P := TAVRPort(Signal div 8);
  M := 1 shl (Signal mod 8);
  if MCU.DDR(P) and M <> 0 then Result := 2 + Ord(MCU.Level(P) and M <> 0)
  else if MCU.PullUps(P) and M <> 0 then Result := 1;
end;

function TBoardSim.PinIsOutput(Signal: Integer): Boolean;
begin
  Result := PinSignalState(Signal) >= 2;
end;

function TBoardSim.PinConnected(Signal: Integer): Boolean;
var
  Pad: Integer;
begin
  Pad := FBoard.MCUPad(Signal);
  Result := (Pad >= 0) and (FBoard.NetPads(FBoard.Doc.PadNet(FBoard.MCU, Pad)) > 1);
end;

function TBoardSim.StateKey: QWord;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to 23 do Result := (Result shl 2) or QWord(PinSignalState(I));
  for I := 0 to High(F555) do
    if F555[I].OutHigh then Result := Result xor (QWord(1) shl (48 + (I and 15)));
end;

procedure TBoardSim.Solve(Key: QWord; var S: TSolution);
type
  TPartElements = record
    El: Integer;
    Scale: Double;
  end;
var
  I, J, Pad, Sig, Net, Src: Integer;
  V, R, Vf: Double;
  A, B, Plus: string;
  Elements: array of TPartElements;
  PinEl: array[0..PIN_COUNT - 1] of Integer;
  Doc: TMPDocument;
  Name: string;
  PB, PC, PE: Integer;
  PNP: Boolean;
  Regs: array of record Comp, PIn, PGnd, POut, Src, Sink: Integer; Nominal: Double; end;
  Changed: Boolean;

  procedure Main(El: Integer);
  begin
    Elements[I].El := El;
  end;

begin
  Doc := FBoard.Doc;
  S.Key := Key;
  S.Used := True;
  FillChar(S.Volts, SizeOf(S.Volts), 0);
  FillChar(S.PinAmps, SizeOf(S.PinAmps), 0);
  SetLength(S.Amps, Doc.ComponentCount);
  SetLength(Elements, Doc.ComponentCount);
  FCircuit.Clear;
  Regs := nil;
  Plus := NetNode(FBoard.NetPlus);
  Src := FCircuit.AddVSource(Plus, '0', Supply);
  { fuga minima: rede solta fica com tensao definida }
  for I := 0 to Doc.ComponentCount - 1 do
    for J := 0 to Doc.Component(I).PadCount - 1 do
    begin
      Net := Doc.PadNet(I, J);
      if (Net = FBoard.NetMinus) or (Net = FBoard.NetPlus) then Continue;
      A := NodeOf(I, J);
      FCircuit.AddResistor(A, '0', 1e9);
    end;
  for I := 0 to Doc.ComponentCount - 1 do
  begin
    Elements[I].El := -1;
    if Doc.Component(I).PadCount < 2 then Continue;
    A := NodeOf(I, 0);
    B := NodeOf(I, 1);
    case FBoard.PartKind(I) of
      pkResistor:
        begin
          if not FBoard.PartValue(I, V) then V := 10000;
          Main(FCircuit.AddResistor(A, B, Max(V, 0.01)));
        end;
      pkInductor: Main(FCircuit.AddResistor(A, B, 0.1));
      pkDiode: Main(FCircuit.AddDiode(B, A, 1e-9, 1.8));      { pad 1 = catodo }
      pkLED:
        begin
          Name := LowerCase(Doc.Component(I).Value);
          { queda a 10 mA conforme a cor }
          if (Pos('azul', Name) > 0) or (Pos('branc', Name) > 0) or (Pos('blue', Name) > 0) or (Pos('white', Name) > 0) then Vf := 3.0
          else if (Pos('verd', Name) > 0) or (Pos('green', Name) > 0) or (Pos('amarel', Name) > 0) then Vf := 2.1
          else Vf := 1.9;
          Main(AddLED(FCircuit, B, A, Vf));
        end;
      pkBuzzer: Main(FCircuit.AddResistor(A, B, 200));
      pkBridge:
        begin
          FCircuit.AddDiode(NodeOf(I, 1), A, 1e-9, 1.8);
          FCircuit.AddDiode(NodeOf(I, 3), A, 1e-9, 1.8);
          FCircuit.AddDiode(NodeOf(I, 2), NodeOf(I, 1), 1e-9, 1.8);
          FCircuit.AddDiode(NodeOf(I, 2), NodeOf(I, 3), 1e-9, 1.8);
        end;
      { fonte na saida e a mesma corrente puxada da entrada; o valor e acertado depois }
      pkRegulator:
        begin
          J := Length(Regs);
          SetLength(Regs, J + 1);
          Regs[J].Comp := I;
          Regs[J].PGnd := 1;
          if Pos('78L', UpperCase(Doc.Component(I).Value)) > 0 then begin Regs[J].POut := 0; Regs[J].PIn := 2; end
          else begin Regs[J].PIn := 0; Regs[J].POut := 2; end;
          Regs[J].Nominal := RegulatorVolts(Doc.Component(I).Value);
          Regs[J].Src := FCircuit.AddVSource(Format('reg%d', [I]), NodeOf(I, 1), Regs[J].Nominal);
          FCircuit.AddResistor(Format('reg%d', [I]), NodeOf(I, Regs[J].POut), 0.05);
          Regs[J].Sink := FCircuit.AddISource(NodeOf(I, Regs[J].PIn), NodeOf(I, 1), 0.005);
        end;
      pkBJT:
        begin
          FBoard.TransistorPads(I, PB, PC, PE, PNP);
          if Pos('TIP12', UpperCase(Doc.Component(I).Value)) > 0 then V := 1000 else V := 200;
          Main(FCircuit.AddBJT(NodeOf(I, PC), NodeOf(I, PB), NodeOf(I, PE), 2e-14, V, 5, PNP));
        end;
      pkNMOS:
        begin
          FBoard.TransistorPads(I, PB, PC, PE, PNP);
          Name := UpperCase(Doc.Component(I).Value + ' ' + Doc.Component(I).Footprint.Name);
          { limiar tipico: nivel logico 1,5 V, comum 3 V, sinal 2 V }
          if Pos('IRLZ', Name) > 0 then Main(FCircuit.AddNMOS(NodeOf(I, PC), NodeOf(I, PB), NodeOf(I, PE), 1.5, 20))
          else if (Pos('2N7000', Name) > 0) or (Pos('BS170', Name) > 0) then Main(FCircuit.AddNMOS(NodeOf(I, PC), NodeOf(I, PB), NodeOf(I, PE), 2, 0.2))
          else Main(FCircuit.AddNMOS(NodeOf(I, PC), NodeOf(I, PB), NodeOf(I, PE), 3, 20));
        end;
      pk555:
        begin
          { DIP-8: 0=GND, 1=TRIG, 2=OUT, 3=RST, 4=CTRL, 5=THRES, 6=DISCH, 7=VCC }
          J := 0;
          while (J <= High(F555)) and (F555[J].Comp <> I) do Inc(J);
          if (J <= High(F555)) and F555[J].OutHigh then V := Max(0.1, Supply - 1.2) else V := 0.1;
          Name := Format('n555_%d', [I]);
          FCircuit.AddVSource(Name, NodeOf(I, 0), V);
          Main(FCircuit.AddResistor(Name, NodeOf(I, 2), 20.0));
          if (J <= High(F555)) and F555[J].OutHigh then R := 1e9 else R := 0.5;
          FCircuit.AddResistor(NodeOf(I, 6), NodeOf(I, 0), R);
          FCircuit.AddResistor(NodeOf(I, 7), NodeOf(I, 0), 1000.0);
        end;
    end;
  end;
  for J := 0 to High(Inputs) do
  begin
    I := Inputs[J].Comp;
    if I < 0 then Continue;
    V := EnsureRange(Inputs[J].Value, 0, 1);
    A := NodeOf(I, 0);
    B := NodeOf(I, 1);
    case Inputs[J].Kind of
      pkSwitch:
        begin
          if V >= 0.5 then R := 0.05 else R := 1e9;
          if Doc.Component(I).PadCount = 4 then
          begin
            FCircuit.AddResistor(A, B, 0.01);
            FCircuit.AddResistor(NodeOf(I, 2), NodeOf(I, 3), 0.01);
            Main(FCircuit.AddResistor(A, NodeOf(I, 2), R));
          end
          else Main(FCircuit.AddResistor(A, B, R));
        end;
      pkPot:
        begin
          if not FBoard.PartValue(I, R) then R := 10000;
          Main(FCircuit.AddResistor(A, B, Max(R * V, 1)));
          FCircuit.AddResistor(B, NodeOf(I, 2), Max(R * (1 - V), 1));
        end;
      { 1 M no escuro ate 200 ohm em luz forte }
      pkLDR: Main(FCircuit.AddResistor(A, B, 1e6 * Power(200 / 1e6, V)));
    end;
  end;
  for Sig := 0 to PIN_COUNT - 1 do
  begin
    PinEl[Sig] := -1;
    Pad := FBoard.MCUPad(Sig);
    if Pad < 0 then Continue;
    A := NodeOf(FBoard.MCU, Pad);
    if Sig <= 23 then
      case PinSignalState(Sig) of
        1: FCircuit.AddResistor(Plus, A, 35000);
        2: PinEl[Sig] := FCircuit.AddResistor(A, '0', 25);
        3: PinEl[Sig] := FCircuit.AddResistor(Plus, A, 25);
      end;
  end;
  for J := 0 to High(Inputs) do
    if (Inputs[J].Comp < 0) and (Inputs[J].Value >= 0) then
    begin
      B := 'f' + IntToStr(J);
      FCircuit.AddVSource(B, '0', Inputs[J].Value);
      FCircuit.AddResistor(B, NodeOf(FBoard.MCU, FBoard.MCUPad(Inputs[J].Signal)), 100);
    end;
  S.Ok := FCircuit.SolveDC;
  { regulador: precisa de 2 V a mais na entrada; sem isso a saida cai junto }
  if Length(Regs) > 0 then
    for J := 1 to 30 do
    begin
      if not S.Ok then Break;
      Changed := False;
      for I := 0 to High(Regs) do
      begin
        V := FCircuit.NodeVoltage(NodeOf(Regs[I].Comp, Regs[I].PIn)) - FCircuit.NodeVoltage(NodeOf(Regs[I].Comp, 1));
        V := EnsureRange(V - 2, 0, Regs[I].Nominal);
        R := Max(0, -FCircuit.ElementCurrent(Regs[I].Src)) + 0.005 * Ord(V > 0);
        if (Abs(V - FCircuit.SourceValueOf(Regs[I].Src)) > 1e-3) or (Abs(R - FCircuit.SourceValueOf(Regs[I].Sink)) > 1e-5) then Changed := True;
        FCircuit.SetSourceValue(Regs[I].Src, (V + FCircuit.SourceValueOf(Regs[I].Src)) / 2);
        FCircuit.SetSourceValue(Regs[I].Sink, (R + FCircuit.SourceValueOf(Regs[I].Sink)) / 2);
      end;
      if not Changed then Break;
      S.Ok := FCircuit.SolveDC;
    end;
  for I := 0 to High(S.Amps) do
    if S.Ok and (Elements[I].El >= 0) then S.Amps[I] := FCircuit.ElementCurrent(Elements[I].El) else S.Amps[I] := 0;
  S.Supply := 0;
  S.ARef := Supply;
  if not S.Ok then Exit;
  S.Supply := Abs(FCircuit.ElementCurrent(Src));
  for Sig := 0 to PIN_COUNT - 1 do
  begin
    Pad := FBoard.MCUPad(Sig);
    if Pad < 0 then Continue;
    S.Volts[Sig] := FCircuit.NodeVoltage(NodeOf(FBoard.MCU, Pad));
    if PinEl[Sig] >= 0 then S.PinAmps[Sig] := Abs(FCircuit.ElementCurrent(PinEl[Sig]));
  end;
  Pad := FBoard.MCUPad(SIG_AREF);
  if (Pad >= 0) and (FBoard.NetPads(FBoard.Doc.PadNet(FBoard.MCU, Pad)) > 1) then
  begin
    V := FCircuit.NodeVoltage(NodeOf(FBoard.MCU, Pad));
    if V > 0.5 then S.ARef := V;
  end;
  Inspect(S);
end;

procedure TBoardSim.Warn(const Id, S: string; Comp, Pad: Integer);
var
  N, I: Integer;
  P: TMPPoint;
begin
  if FWarned.Find(Id, I) then Exit;
  FWarned.Add(Id);
  N := Length(FWarnings);
  SetLength(FWarnings, N + 1);
  FWarnings[N].Level := flError;
  FWarnings[N].Text := S;
  FWarnings[N].HasPos := Comp >= 0;
  FWarnings[N].X := 0;
  FWarnings[N].Y := 0;
  if Comp < 0 then Exit;
  if Pad >= 0 then P := FBoard.Doc.Component(Comp).PadPos(Pad)
  else P := MPPoint(FBoard.Doc.Component(Comp).X, FBoard.Doc.Component(Comp).Y);
  FWarnings[N].X := P.X;
  FWarnings[N].Y := P.Y;
end;

{ rede ligada a componente sem modelo: a tensao calculada ali nao serve para acusar }
function TBoardSim.TouchesUnknown(C: Integer): Boolean;
var
  I, J, K: Integer;
begin
  Result := False;
  for I := 0 to FBoard.Doc.ComponentCount - 1 do
    if FBoard.PartKind(I) in [pkUnknown, pkOtherMCU] then
      for J := 0 to FBoard.Doc.Component(I).PadCount - 1 do
        for K := 0 to 1 do
          if (FBoard.Doc.PadNet(I, J) >= 0) and (FBoard.Doc.PadNet(I, J) = FBoard.Doc.PadNet(C, K)) and
            (FBoard.Doc.PadNet(I, J) <> FBoard.NetPlus) and (FBoard.Doc.PadNet(I, J) <> FBoard.NetMinus) then Exit(True);
end;

{ correntes e tensoes fora do limite; chamado logo depois de resolver }
procedure TBoardSim.Inspect(const S: TSolution);
var
  I: Integer;
  V, W: Double;
  C: TMPComponent;
  B, Co, E: Integer;
  PNP: Boolean;
begin
  if (FBoard.MCU >= 0) and (Supply > MCU_MAX_V) then
    Warn('vcc', Format('A alimentação de %.1f V chega direto no VCC do microcontrolador, que aguenta no máximo 5,5 V.', [Supply]),
      FBoard.MCU, FBoard.MCUPad(SIG_VCC));
  for I := 0 to 23 do
    if S.PinAmps[I] > PIN_LIMIT_A then
      Warn('pin' + IntToStr(I), Format('O pino %s do microcontrolador passa %.0f mA; o limite e 40 mA. Ha curto ou falta resistor.',
        [SignalName(I), S.PinAmps[I] * 1000]), FBoard.MCU, FBoard.MCUPad(I));
  for I := 0 to High(S.Amps) do
  begin
    C := FBoard.Doc.Component(I);
    case FBoard.PartKind(I) of
      pkLED:
        begin
          if S.Amps[I] > LED_LIMIT_A then
            Warn('led' + IntToStr(I), Format('%s recebe %.0f mA; um LED comum aguenta uns 20 mA. Falta resistor em série ou ele é baixo demais.',
              [C.Ref, S.Amps[I] * 1000]), I, -1);
          V := FCircuit.NodeVoltage(NodeOf(I, 0)) - FCircuit.NodeVoltage(NodeOf(I, 1));
          { com o microcontrolador, um LED entre dois pinos recebe tensao ao contrario de proposito }
          if (V > 1.2) and (FBoard.MCU < 0) and not TouchesUnknown(I) then
            Warn('inv' + IntToStr(I), Format('%s está invertido: recebe %.1f V ao contrário e não acende.', [C.Ref, V]), I, -1);
          if V > 5.5 then Warn('rev' + IntToStr(I), Format('%s recebe %.1f V ao contrário; o LED queima acima de uns 5 V.', [C.Ref, V]), I, -1);
        end;
      pkResistor:
        if FBoard.PartValue(I, V) then
        begin
          W := Sqr(S.Amps[I]) * V;
          if (W > 0.25) and ((Pos('0.3 pol', C.Footprint.Name) > 0) or (Pos('0.4 pol', C.Footprint.Name) > 0)) then
            Warn('res' + IntToStr(I), Format('%s dissipa %.2f W; um resistor deste tamanho aguenta 0,25 W.', [C.Ref, W]), I, -1);
        end;
      pkDiode:
        if S.Amps[I] > 1 then
          Warn('dio' + IntToStr(I), Format('%s conduz %.1f A.', [C.Ref, S.Amps[I]]), I, -1);
      pkCapacitor:
        if C.Footprint.Body = bkCapElectrolytic then
        begin
          V := FCircuit.NodeVoltage(NodeOf(I, 1)) - FCircuit.NodeVoltage(NodeOf(I, 0));
          { ate 1 V ao contrario o eletrolitico aguenta: e o que acontece num pisca de transistores }
          if (V > 1) and not TouchesUnknown(I) then
            Warn('cap' + IntToStr(I), Format('%s está invertido: recebe %.1f V ao contrário.', [C.Ref, V]), I, -1);
        end;
      pkBJT:
        begin
          FBoard.TransistorPads(I, B, Co, E, PNP);
          V := FCircuit.NodeVoltage(NodeOf(I, B)) - FCircuit.NodeVoltage(NodeOf(I, E));
          if PNP then V := -V;
          { acima disso a base ja recebe dezenas de mA }
          if V > 0.9 then
            Warn('base' + IntToStr(I), Format('%s: a base recebe %.1f V sem resistor que limite a corrente; o transistor queima.', [C.Ref, V]), I, B);
        end;
      pkRegulator:
        if FCircuit.NodeVoltage(NodeOf(I, 2 * Ord(Pos('78L', UpperCase(C.Value)) > 0))) - FCircuit.NodeVoltage(NodeOf(I, 1)) <
          RegulatorVolts(C.Value) + 1.99 then
          Warn('reg' + IntToStr(I), Format('%s recebe pouca tensão na entrada: precisa de pelo menos %.0f V para manter %.0f V na saída.',
            [C.Ref, RegulatorVolts(C.Value) + 2, RegulatorVolts(C.Value)]), I, -1);
      pkSwitch:
        if S.Amps[I] > 0.5 then
          Warn('sw' + IntToStr(I), Format('%s fecha um curto ao ser apertado (%.0f A).', [C.Ref, S.Amps[I]]), I, -1);
    end;
  end;
end;

{ poe o circuito em dia com as saidas e devolve as tensoes as entradas }
procedure TBoardSim.Apply;
var
  Key: QWord;
  I, B: Integer;
  P: TAVRPort;
  Levels: Byte;
  V, Vcc: Double;
  Lit: Boolean;
begin
  Vcc := Supply;
  if FDirty then
  begin
    for I := 0 to High(FCache) do FCache[I].Used := False;
    FDirty := False;
  end;
  Key := StateKey;
  I := Integer((Key xor (Key shr 9) xor (Key shr 18) xor (Key shr 27) xor (Key shr 36) xor (Key shr 45)) and 511);
  if not FCache[I].Used or (FCache[I].Key <> Key) then Solve(Key, FCache[I]);
  FNow := I;
  if not FCache[I].Ok then
  begin
    Warn('solve', 'O circuito não teve solução neste estado: ' + FCircuit.LastError, -1, -1);
    Exit;
  end;
  with FCache[I] do
  begin
    for P := apB to apD do
    begin
      Levels := 0;
      for B := 0 to 7 do
      begin
        if FBoard.MCUPad(8 * Ord(P) + B) < 0 then Continue;
        V := Volts[8 * Ord(P) + B];
        { entre 0,3 e 0,6 da alimentacao o pino guarda o nivel anterior }
        if (V > 0.6 * Vcc) or ((V >= 0.3 * Vcc) and (MCU.Data($23 + 3 * Ord(P)) and (1 shl B) <> 0)) then
          Levels := Levels or (1 shl B);
      end;
      MCU.SetExternal(P, Levels);
    end;
    for B := 0 to 5 do MCU.Analog[B] := Volts[8 + B];
    MCU.Analog[6] := Volts[SIG_ADC6];
    MCU.Analog[7] := Volts[SIG_ADC7];
    MCU.VRef := ARef;
    MCU.VCC := Vcc;
  end;
  for I := 0 to High(FOn) do
  begin
    Lit := FCache[FNow].Amps[I] > 0.0005;
    if Lit <> FOn[I] then
    begin
      FOn[I] := Lit;
      Inc(FToggle[I]);
    end;
  end;
end;

function TBoardSim.Advance(Dt: Double; MaxMs: Integer): Double;
var
  First, Target, C, Chunk, CurPos: QWord;
  Wall: QWord;
  I, Turns: Integer;
  W, DtChunk: Double;
begin
  { negativo viraria um alvo enorme sem sinal, e o laco nao terminava }
  if IsNan(Dt) or (Dt <= 0) then Exit(0);
  First := MCU.Cycles;
  CurPos := First;
  Target := First + QWord(Round(Dt * MCU.ClockHz));
  Wall := GetTickCount64;
  for I := 0 to High(FSum) do begin FSum[I] := 0; FPeak[I] := 0; FToggle[I] := 0; end;
  FillChar(FVoltSum, SizeOf(FVoltSum), 0);
  FSupplySum := 0;
  FWeight := 0;
  Turns := 0;
  while (CurPos < Target) and (MCU.Error = '') do
  begin
    if MCU.TakePinsChanged or FDirty then Apply;
    C := CurPos;
    Chunk := C + 200000;
    if Chunk > Target then Chunk := Target;
    if FBoard.MCU >= 0 then
    begin
      MCU.RunUntil(Chunk);
      CurPos := MCU.Cycles;
    end
    else
      CurPos := Chunk;
    W := CurPos - C;
    if W <= 0 then Break;
    DtChunk := W / MCU.ClockHz;
    for I := 0 to High(F555) do
    begin
      if F555[I].OutHigh then
      begin
        F555[I].VCap := Supply - (Supply - F555[I].VCap) * Exp(-DtChunk / Max(1e-6, (F555[I].R1 + F555[I].R2) * F555[I].C));
        if F555[I].VCap >= (2.0 / 3.0) * Supply then
        begin
          F555[I].OutHigh := False;
          FDirty := True;
        end;
      end
      else
      begin
        F555[I].VCap := F555[I].VCap * Exp(-DtChunk / Max(1e-6, F555[I].R2 * F555[I].C));
        if F555[I].VCap <= (1.0 / 3.0) * Supply then
        begin
          F555[I].OutHigh := True;
          FDirty := True;
        end;
      end;
    end;
    FWeight := FWeight + W;
    with FCache[FNow] do
    begin
      for I := 0 to High(FSum) do
      begin
        FSum[I] := FSum[I] + W * Amps[I];
        if Amps[I] > FPeak[I] then FPeak[I] := Amps[I];
      end;
      for I := 0 to PIN_COUNT - 1 do FVoltSum[I] := FVoltSum[I] + W * Volts[I];
      FSupplySum := FSupplySum + W * Supply;
    end;
    Inc(Turns);
    if (MaxMs > 0) and (Turns and 15 = 0) and (GetTickCount64 - Wall >= QWord(MaxMs)) then Break;
  end;
  if FWeight > 0 then
  begin
    for I := 0 to High(FSum) do
    begin
      FReadings[I].Current := FSum[I] / FWeight;
      FReadings[I].Peak := FPeak[I];
      FReadings[I].Toggles := FToggle[I];
    end;
    for I := 0 to PIN_COUNT - 1 do FPinAverage[I] := FVoltSum[I] / FWeight;
    FSupplyCurrent := FSupplySum / FWeight;
  end;
  Result := (CurPos - First) / MCU.ClockHz;
end;

procedure TBoardSim.CheckStatic;
begin
  if (FBoard.NetPlus < 0) or (FBoard.NetMinus < 0) or (FBoard.NetPlus = FBoard.NetMinus) then Exit;
  FDirty := True;
  Apply;
end;

function TBoardSim.TakeWarnings: TBoardFindings;
begin
  Result := FWarnings;
  FWarnings := nil;
end;

function TBoardSim.Reading(C: Integer): TPartReading;
begin
  if (C >= 0) and (C <= High(FReadings)) then Result := FReadings[C]
  else FillChar(Result, SizeOf(Result), 0);
end;

function TBoardSim.PinVolts(Signal: Integer): Double;
begin
  Result := FPinAverage[Signal];
end;

end.
