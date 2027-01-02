unit multiphysics_avr;

{ Simulador do ATmega328P (Arduino Uno, Nano e Pro Mini): executa o programa
  compilado (Intel HEX) instrucao por instrucao, contando os ciclos.

  Simulado: todas as instrucoes do ATmega328P, portas B, C e D com pull-up,
  interrupcoes, INT0/INT1 e PCINT, timers 0, 1 e 2 (normal, CTC, PWM rapido e
  PWM de fase correta, com as saidas OCxx), conversor A/D, serial, EEPROM,
  SPI como mestre e TWI/I2C sem nenhum dispositivo respondendo.
  Fora: watchdog, clock externo dos timers, captura do timer 1, comparador
  analogico e gravacao da propria flash (SPM). O modo de sono para o
  processador e mantem os perifericos ligados. }

{$mode objfpc}{$H+}
{$Q-}{$R-}

interface

uses
  Classes, SysUtils;

const
  AVR_FLASH_WORDS = 16384;
  AVR_RAM_END = $8FF;

type
  TAVRPort = (apB, apC, apD);

  TAVRTimer = record
    Count, OCA, OCB, NewA, NewB: Word;   { NewX = valor gravado, vale a partir do inicio do periodo no PWM }
    Prescale: LongWord;                  { 0 = parado }
    NextAt: QWord;
    Mode: Byte;                          { 0 normal, 1 CTC, 2 PWM rapido, 3 fase correta }
    Down: Boolean;
  end;

  TAVR = class
  private
    FFlash: array[0..AVR_FLASH_WORDS - 1] of Word;
    FData: array[0..AVR_RAM_END] of Byte;
    FEEPROM: array[0..1023] of Byte;
    FPC: Word;
    FCycles: QWord;
    FTimer: array[0..2] of TAVRTimer;
    FOC: array[0..2, 0..1] of Boolean;       { nivel das saidas de comparacao }
    FTemp: Byte;
    FCheckIrq, FHoldIrq, FSleeping: Boolean;
    FNextEvent, FADCAt, FTxAt, FRxAt, FEEAt, FSPIAt, FTWIAt: QWord;
    FTxFull: Boolean;
    FTxShift, FTxBuffer, FSPIOut: Byte;
    FRxQueue: string;
    FExternal, FDDR, FLevel, FPull, FPin: array[TAVRPort] of Byte;
    FPinsChanged, FLoaded: Boolean;
    FError: string;
    FSerialOut: string;
    procedure Fail(const S: string);
    function ReadData(A: Word): Byte;
    procedure WriteData(A: Word; V: Byte);
    procedure WriteFlagBit(A: Word; Bit: Byte);
    procedure Push(V: Byte); inline;
    function Pop: Byte; inline;
    procedure PushPC;
    procedure PopPC;
    procedure SetupTimer(T: Integer);
    function TimerTop(T: Integer): Word;
    procedure TimerTick(T: Integer);
    procedure CompareOutput(T, Ch: Integer; AtBottom: Boolean);
    procedure RunEvents;
    procedure UpdateNextEvent;
    procedure UpdatePins;
    function TakeInterrupt: Boolean;
    function ByteCycles: LongWord;
    function TwoWords(Op: Word): Boolean; inline;
    procedure Skip; inline;
    procedure Execute;
    function GetReg(I: Integer): Byte;
  public
    ClockHz: LongWord;
    VRef: Double;                                  { AREF externo, em V }
    VCC: Double;
    Analog: array[0..7] of Double;                 { tensao nas entradas A0..A7 }
    constructor Create;
    procedure Reset;
    { troca o programa; levanta excecao com a linha errada e mantem o anterior }
    procedure LoadHex(const Text: string);
    procedure LoadHexFile(const FN: string);
    { sem programa }
    procedure Unload;
    { roda ate Target ciclos, ate uma saida mudar ou ate um erro }
    procedure RunUntil(Target: QWord);
    procedure Step;
    { nivel vindo de fora nos pinos da porta (vale nos pinos de entrada) }
    procedure SetExternal(P: TAVRPort; Levels: Byte);
    procedure SendSerial(const S: string);
    function TakeSerial: string;
    { le e limpa o aviso de que alguma saida mudou }
    function TakePinsChanged: Boolean;
    function DDR(P: TAVRPort): Byte;
    function Level(P: TAVRPort): Byte;             { nivel das saidas }
    function PullUps(P: TAVRPort): Byte;
    function Data(A: Word): Byte;
    function Seconds: Double;
    property Cycles: QWord read FCycles;
    property PC: Word read FPC;                    { em palavras }
    property Reg[I: Integer]: Byte read GetReg;
    property Loaded: Boolean read FLoaded;
    property Error: string read FError;            { vazio = rodando }
    property Sleeping: Boolean read FSleeping;
  end;

implementation

const
  R_PINB = $23; R_DDRB = $24; R_PORTB = $25; R_PORTD = $2B;
  R_TIFR0 = $35; R_PCIFR = $3B; R_EIFR = $3C; R_EIMSK = $3D;
  R_EECR = $3F; R_EEDR = $40; R_EEARL = $41; R_EEARH = $42;
  R_SPCR = $4C; R_SPSR = $4D; R_SPDR = $4E;
  R_SPL = $5D; R_SPH = $5E; R_SREG = $5F;
  R_PCICR = $68; R_EICRA = $69; R_PCMSK0 = $6B; R_TIMSK0 = $6E;
  R_ADCL = $78; R_ADCH = $79; R_ADCSRA = $7A; R_ADCSRB = $7B; R_ADMUX = $7C;
  R_TWSR = $B9; R_TWCR = $BC;
  R_UCSRA = $C0; R_UCSRB = $C1; R_UCSRC = $C2; R_UBRRL = $C4; R_UBRRH = $C5; R_UDR = $C6;
  NEVER = High(QWord);
  TCCRA: array[0..2] of Word = ($44, $80, $B0);
  TCCRB: array[0..2] of Word = ($45, $81, $B1);
  { bits do SREG }
  fC = 1; fZ = 2; fN = 4; fV = 8; fS = 16; fH = 32; fT = 64; fI = 128;

constructor TAVR.Create;
begin
  inherited Create;
  ClockHz := 16000000;
  VCC := 5;
  VRef := 5;
  FillChar(FFlash, SizeOf(FFlash), $FF);
  FillChar(FEEPROM, SizeOf(FEEPROM), $FF);
  FillChar(Analog, SizeOf(Analog), 0);
  Reset;
end;

procedure TAVR.Reset;
var
  T: Integer;
begin
  FillChar(FData, SizeOf(FData), 0);
  FillChar(FTimer, SizeOf(FTimer), 0);
  FillChar(FOC, SizeOf(FOC), 0);
  FillChar(FExternal, SizeOf(FExternal), 0);
  for T := 0 to 2 do FTimer[T].NextAt := NEVER;
  FData[R_SPL] := Lo(AVR_RAM_END);
  FData[R_SPH] := Hi(AVR_RAM_END);
  FData[R_UCSRA] := $20;
  FData[R_UCSRC] := $06;
  FData[R_TWSR] := $F8;
  FData[$54] := 1;               { MCUSR: ligou agora }
  FPC := 0;
  FCycles := 0;
  FADCAt := NEVER; FTxAt := NEVER; FRxAt := NEVER; FEEAt := NEVER; FSPIAt := NEVER; FTWIAt := NEVER;
  FNextEvent := NEVER;
  FTxFull := False;
  FRxQueue := '';
  FSerialOut := '';
  FError := '';
  FCheckIrq := False; FHoldIrq := False; FSleeping := False;
  UpdatePins;
  FPinsChanged := True;
end;

procedure TAVR.Fail(const S: string);
begin
  if FError = '' then FError := S;
end;

function TAVR.GetReg(I: Integer): Byte;
begin
  Result := FData[I and 31];
end;

function TAVR.Data(A: Word): Byte;
begin
  if A <= AVR_RAM_END then Result := FData[A] else Result := 0;
end;

function TAVR.Seconds: Double;
begin
  Result := FCycles / ClockHz;
end;

{ ---------------- programa ---------------- }

procedure TAVR.LoadHex(const Text: string);
var
  L: TStringList;
  Image: array of Byte;
  I, K, N, Kind, Addr, Base, Sum, B: Integer;
  S: string;
  Ended, Any: Boolean;

  function HexByte(Index: Integer): Integer;
  begin
    if (Index + 1 > Length(S)) or not (S[Index] in ['0'..'9', 'A'..'F', 'a'..'f']) or
      not (S[Index + 1] in ['0'..'9', 'A'..'F', 'a'..'f']) then
      raise Exception.CreateFmt('Arquivo HEX: linha %d inválida.', [I + 1]);
    Result := StrToInt('$' + Copy(S, Index, 2));
  end;

begin
  SetLength(Image, AVR_FLASH_WORDS * 2);
  FillChar(Image[0], Length(Image), $FF);
  Base := 0; Ended := False; Any := False;
  L := TStringList.Create;
  try
    L.Text := Text;
    for I := 0 to L.Count - 1 do
    begin
      S := Trim(L[I]);
      if (S = '') or Ended then Continue;
      if S[1] <> ':' then raise Exception.CreateFmt('Arquivo HEX: linha %d não começa com ":".', [I + 1]);
      N := HexByte(2);
      if Length(S) <> 11 + 2 * N then raise Exception.CreateFmt('Arquivo HEX: linha %d com tamanho errado.', [I + 1]);
      Sum := 0;
      for K := 0 to N + 4 do Inc(Sum, HexByte(2 + 2 * K));
      if Sum and $FF <> 0 then raise Exception.CreateFmt('Arquivo HEX: linha %d corrompida (soma não confere).', [I + 1]);
      Addr := HexByte(4) * 256 + HexByte(6);
      Kind := HexByte(8);
      case Kind of
        0: for K := 0 to N - 1 do
          begin
            B := Base + Addr + K;
            if (B < 0) or (B >= Length(Image)) then   { base 8000 0000h ou mais fica negativa }
              raise Exception.Create('O programa não cabe nos 32 KB do ATmega328P. Confira para qual placa ele foi compilado.');
            Image[B] := HexByte(10 + 2 * K);
            Any := True;
          end;
        1: Ended := True;
        2, 4:
          begin
            if N <> 2 then raise Exception.CreateFmt('Arquivo HEX: linha %d com tamanho errado.', [I + 1]);
            Base := HexByte(10) * 256 + HexByte(12);
            if Kind = 2 then Base := Base * 16 else Base := Base * 65536;
          end;
        3, 5: ;
        else raise Exception.CreateFmt('Arquivo HEX: linha %d com tipo desconhecido.', [I + 1]);
      end;
    end;
    if not Ended then raise Exception.Create('Arquivo HEX incompleto: falta a linha final.');
    if not Any then raise Exception.Create('Arquivo HEX sem programa.');
  finally
    L.Free;
  end;
  for I := 0 to AVR_FLASH_WORDS - 1 do FFlash[I] := Image[2 * I] or (Word(Image[2 * I + 1]) shl 8);
  FLoaded := True;
  Reset;
end;

procedure TAVR.Unload;
begin
  FillChar(FFlash, SizeOf(FFlash), $FF);
  FLoaded := False;
  Reset;
end;

procedure TAVR.LoadHexFile(const FN: string);
var
  L: TStringList;
begin
  L := TStringList.Create;
  try
    L.LoadFromFile(FN);
    LoadHex(L.Text);
  finally
    L.Free;
  end;
end;

{ ---------------- pinos ---------------- }

procedure TAVR.UpdatePins;
var
  P: TAVRPort;
  D, L, U, Pins, Diff: Byte;
  K: Integer;

  procedure Over(Port: TAVRPort; Bit, T, Ch: Integer);
  var
    Com: Byte;
  begin
    if P <> Port then Exit;
    Com := (FData[TCCRA[T]] shr (6 - 2 * Ch)) and 3;
    { COM = 1 no PWM so alterna a saida A, e so quando o topo e o OCRnA }
    if (Com = 0) or ((Com = 1) and (FTimer[T].Mode >= 2) and ((Ch = 1) or (TimerTop(T) <> FTimer[T].OCA))) then Exit;
    if FOC[T, Ch] then L := L or (1 shl Bit) else L := L and not (1 shl Bit);
  end;

begin
  for P := apB to apD do
  begin
    D := FData[R_DDRB + 3 * Ord(P)];
    L := FData[R_PORTB + 3 * Ord(P)];
    U := L and not D;
    Over(apD, 6, 0, 0); Over(apD, 5, 0, 1);
    Over(apB, 1, 1, 0); Over(apB, 2, 1, 1);
    Over(apB, 3, 2, 0); Over(apD, 3, 2, 1);
    L := L and D;
    if (D <> FDDR[P]) or (L <> FLevel[P]) or (U <> FPull[P]) then
    begin
      FDDR[P] := D; FLevel[P] := L; FPull[P] := U;
      FPinsChanged := True;
    end;
    Pins := L or (FExternal[P] and not D);
    Diff := Pins xor FPin[P];
    if Diff = 0 then Continue;
    FPin[P] := Pins;
    if Diff and FData[R_PCMSK0 + Ord(P)] <> 0 then
    begin
      FData[R_PCIFR] := FData[R_PCIFR] or (1 shl Ord(P));
      FCheckIrq := True;
    end;
    if P = apD then
      for K := 0 to 1 do
        if Diff and (4 shl K) <> 0 then
          case (FData[R_EICRA] shr (2 * K)) and 3 of
            0: FCheckIrq := True;
            1: begin FData[R_EIFR] := FData[R_EIFR] or (1 shl K); FCheckIrq := True; end;
            2: if Pins and (4 shl K) = 0 then begin FData[R_EIFR] := FData[R_EIFR] or (1 shl K); FCheckIrq := True; end;
            3: if Pins and (4 shl K) <> 0 then begin FData[R_EIFR] := FData[R_EIFR] or (1 shl K); FCheckIrq := True; end;
          end;
  end;
end;

procedure TAVR.SetExternal(P: TAVRPort; Levels: Byte);
begin
  if FExternal[P] = Levels then Exit;
  FExternal[P] := Levels;
  UpdatePins;
end;

function TAVR.TakePinsChanged: Boolean;
begin
  Result := FPinsChanged;
  FPinsChanged := False;
end;

function TAVR.DDR(P: TAVRPort): Byte;
begin
  Result := FDDR[P];
end;

function TAVR.Level(P: TAVRPort): Byte;
begin
  Result := FLevel[P];
end;

function TAVR.PullUps(P: TAVRPort): Byte;
begin
  { PUD no MCUCR desliga todos }
  if FData[$55] and $10 <> 0 then Result := 0 else Result := FPull[P];
end;

{ ---------------- timers ---------------- }

procedure TAVR.SetupTimer(T: Integer);
const
  PRE01: array[0..7] of Word = (0, 1, 8, 64, 256, 1024, 0, 0);
  PRE2: array[0..7] of Word = (0, 1, 8, 32, 64, 128, 256, 1024);
  MODE1: array[0..15] of Byte = (0, 3, 3, 3, 1, 2, 2, 2, 3, 3, 3, 3, 1, 0, 2, 2);
var
  A, B, W: Byte;
  Pre: LongWord;
begin
  A := FData[TCCRA[T]];
  B := FData[TCCRB[T]];
  if T = 2 then Pre := PRE2[B and 7] else Pre := PRE01[B and 7];
  if T = 1 then FTimer[T].Mode := MODE1[(A and 3) or ((B shr 1) and $C)]
  else
  begin
    W := (A and 3) or ((B shr 1) and 4);
    case W of
      1, 5: FTimer[T].Mode := 3;
      2: FTimer[T].Mode := 1;
      3, 7: FTimer[T].Mode := 2;
      else FTimer[T].Mode := 0;
    end;
  end;
  if FTimer[T].Mode < 3 then FTimer[T].Down := False;
  if FTimer[T].Mode < 2 then
  begin
    FTimer[T].OCA := FTimer[T].NewA;
    FTimer[T].OCB := FTimer[T].NewB;
  end;
  if Pre <> FTimer[T].Prescale then
  begin
    FTimer[T].Prescale := Pre;
    if Pre = 0 then FTimer[T].NextAt := NEVER
    else FTimer[T].NextAt := (FCycles div Pre + 1) * Pre;
  end;
end;

function TAVR.TimerTop(T: Integer): Word;
var
  W: Byte;
begin
  if T <> 1 then
  begin
    if (FTimer[T].Mode = 1) or ((FTimer[T].Mode >= 2) and (FData[TCCRB[T]] and 8 <> 0)) then Exit(FTimer[T].OCA);
    Exit($FF);
  end;
  W := (FData[$80] and 3) or ((FData[$81] shr 1) and $C);
  case W of
    1, 5: Result := $FF;
    2, 6: Result := $1FF;
    3, 7: Result := $3FF;
    4, 9, 11, 15: Result := FTimer[1].OCA;
    8, 10, 12, 14: Result := FData[$86] or (Word(FData[$87]) shl 8);
    else Result := $FFFF;
  end;
end;

procedure TAVR.CompareOutput(T, Ch: Integer; AtBottom: Boolean);
var
  Com: Byte;
  V: Boolean;
begin
  Com := (FData[TCCRA[T]] shr (6 - 2 * Ch)) and 3;
  if Com = 0 then Exit;
  V := FOC[T, Ch];
  case FTimer[T].Mode of
    0, 1:
      if not AtBottom then
        case Com of
          1: V := not V;
          2: V := False;
          3: V := True;
        end;
    2:
      if Com = 1 then
      begin
        if not AtBottom then V := not V;
      end
      else V := AtBottom xor (Com = 3);
    3:
      if Com = 1 then
      begin
        if not AtBottom then V := not V;
      end
      else V := FTimer[T].Down xor (Com = 3);
  end;
  if V <> FOC[T, Ch] then
  begin
    FOC[T, Ch] := V;
    UpdatePins;
  end;
end;

procedure TAVR.TimerTick(T: Integer);
var
  Top, Full: Word;
  Flags: Byte;
  Bottom: Boolean;
begin
  with FTimer[T] do
  begin
    Inc(NextAt, Prescale);
    if T = 1 then Full := $FFFF else Full := $FF;
    Top := TimerTop(T);
    Flags := 0;
    if Mode = 3 then
    begin
      { no topo ja conta como descida; no zero, como subida }
      if Count >= Top then Down := True;
      if Count = 0 then Down := False;
    end;
    if Count = OCA then begin Flags := Flags or 2; CompareOutput(T, 0, False); end;
    if Count = OCB then begin Flags := Flags or 4; CompareOutput(T, 1, False); end;
    Bottom := False;
    case Mode of
      0: if Count >= Full then begin Count := 0; Flags := Flags or 1; end else Inc(Count);
      1:
        if Count = Top then Count := 0
        else if Count >= Full then begin Count := 0; Flags := Flags or 1; end
        else Inc(Count);
      2: if Count >= Top then begin Count := 0; Flags := Flags or 1; Bottom := True; end else Inc(Count);
      3:
        if Top = 0 then Count := 0
        else if Down then
        begin
          Dec(Count);
          if Count = 0 then begin Flags := Flags or 1; Bottom := True; end;
        end
        else Inc(Count);
    end;
    if Bottom then
    begin
      OCA := NewA; OCB := NewB;
      if Mode = 2 then begin CompareOutput(T, 0, True); CompareOutput(T, 1, True); end;
    end;
    if Flags <> 0 then
    begin
      FData[R_TIFR0 + T] := FData[R_TIFR0 + T] or Flags;
      if FData[R_TIMSK0 + T] and Flags <> 0 then FCheckIrq := True;
    end;
  end;
end;

{ ---------------- perifericos com tempo ---------------- }

function TAVR.ByteCycles: LongWord;
var
  Bits: LongWord;
begin
  Bits := 10;
  if FData[R_UCSRC] and 8 <> 0 then Inc(Bits);
  if FData[R_UCSRC] and $20 <> 0 then Inc(Bits);
  Result := ((FData[R_UBRRL] or (Word(FData[R_UBRRH] and $F) shl 8)) + 1) * Bits;
  if FData[R_UCSRA] and 2 <> 0 then Result := Result * 8 else Result := Result * 16;
end;

procedure TAVR.UpdateNextEvent;
begin
  FNextEvent := FADCAt;
  if FTxAt < FNextEvent then FNextEvent := FTxAt;
  if FRxAt < FNextEvent then FNextEvent := FRxAt;
  if FEEAt < FNextEvent then FNextEvent := FEEAt;
  if FSPIAt < FNextEvent then FNextEvent := FSPIAt;
  if FTWIAt < FNextEvent then FNextEvent := FTWIAt;
end;

procedure TAVR.RunEvents;
var
  V, Ref: Double;
  N, Ch: Integer;
begin
  if FCycles >= FADCAt then
  begin
    Ch := FData[R_ADMUX] and 15;
    case Ch of
      0..7: V := Analog[Ch];
      14: V := 1.1;
      else V := 0;
    end;
    case FData[R_ADMUX] shr 6 of
      0: Ref := VRef;
      1: Ref := VCC;
      else Ref := 1.1;
    end;
    if (Ref <= 0) or (V >= Ref) then N := 1023
    else if V <= 0 then N := 0
    else N := Trunc(V * 1024 / Ref);
    if N > 1023 then N := 1023;
    if FData[R_ADMUX] and $20 <> 0 then N := N shl 6;
    FData[R_ADCL] := Lo(Word(N));
    FData[R_ADCH] := Hi(Word(N));
    FData[R_ADCSRA] := FData[R_ADCSRA] or $10;
    { conversao continua }
    if (FData[R_ADCSRA] and $20 <> 0) and (FData[R_ADCSRB] and 7 = 0) then
    begin
      N := FData[R_ADCSRA] and 7;
      if N = 0 then N := 1;
      FADCAt := FCycles + 13 * (LongWord(1) shl N);
    end
    else
    begin
      FData[R_ADCSRA] := FData[R_ADCSRA] and not $40;
      FADCAt := NEVER;
    end;
    FCheckIrq := True;
  end;
  if FCycles >= FTxAt then
  begin
    FSerialOut := FSerialOut + Chr(FTxShift);
    if FTxFull then
    begin
      FTxShift := FTxBuffer;
      FTxFull := False;
      FData[R_UCSRA] := FData[R_UCSRA] or $20;
      FTxAt := FTxAt + ByteCycles;
    end
    else
    begin
      FData[R_UCSRA] := FData[R_UCSRA] or $40;
      FTxAt := NEVER;
    end;
    FCheckIrq := True;
  end;
  if FCycles >= FRxAt then
  begin
    FRxAt := FCycles + ByteCycles;
    if FData[R_UCSRB] and $10 = 0 then
    begin
      { recepcao desligada: espera o programa ligar }
    end
    else if FRxQueue = '' then FRxAt := NEVER
    else if FData[R_UCSRA] and $80 = 0 then
    begin
      FData[R_UDR] := Ord(FRxQueue[1]);
      Delete(FRxQueue, 1, 1);
      FData[R_UCSRA] := FData[R_UCSRA] or $80;
      FCheckIrq := True;
    end;
  end;
  if FCycles >= FEEAt then
  begin
    FData[R_EECR] := FData[R_EECR] and not 2;
    FEEAt := NEVER;
    FCheckIrq := True;
  end;
  if FCycles >= FSPIAt then
  begin
    FData[R_SPDR] := $FF;          { nenhum dispositivo: linha em repouso }
    FData[R_SPSR] := FData[R_SPSR] or $80;
    FSPIAt := NEVER;
    FCheckIrq := True;
  end;
  if FCycles >= FTWIAt then
  begin
    if FData[R_TWCR] and $20 <> 0 then FData[R_TWSR] := (FData[R_TWSR] and 3) or $08
    else if FData[$BB] and 1 <> 0 then FData[R_TWSR] := (FData[R_TWSR] and 3) or $48
    else FData[R_TWSR] := (FData[R_TWSR] and 3) or $20;    { ninguem confirmou }
    FData[R_TWCR] := FData[R_TWCR] or $80;
    FTWIAt := NEVER;
    FCheckIrq := True;
  end;
  UpdateNextEvent;
end;

procedure TAVR.SendSerial(const S: string);
begin
  if S = '' then Exit;
  FRxQueue := FRxQueue + S;
  if FRxAt = NEVER then FRxAt := FCycles + ByteCycles;
  UpdateNextEvent;
end;

function TAVR.TakeSerial: string;
begin
  Result := FSerialOut;
  FSerialOut := '';
end;

{ ---------------- memoria ---------------- }

function TAVR.ReadData(A: Word): Byte;
begin
  if A > AVR_RAM_END then
  begin
    Fail(Format('O programa leu fora da memória (endereço 0x%.4x, instrução em 0x%.4x).', [A, (FPC - 1) * 2]));
    Exit(0);
  end;
  Result := FData[A];
  case A of
    $23, $26, $29: Result := FPin[TAVRPort((A - $23) div 3)];
    $46: Result := FTimer[0].Count;
    $B2: Result := FTimer[2].Count;
    $84: begin Result := Lo(FTimer[1].Count); FTemp := Hi(FTimer[1].Count); end;
    $85: Result := FTemp;
    R_UDR:
      begin
        FData[R_UCSRA] := FData[R_UCSRA] and not $80;
        if (FRxQueue <> '') and (FRxAt = NEVER) then
        begin
          FRxAt := FCycles + ByteCycles;
          UpdateNextEvent;
        end;
      end;
    R_SPDR: FData[R_SPSR] := FData[R_SPSR] and not $80;
  end;
end;

procedure TAVR.WriteFlagBit(A: Word; Bit: Byte);
begin
  case A of
    $23, $26, $29: WriteData(A, 1 shl Bit);
    $35..$37, R_PCIFR, R_EIFR: FData[A] := FData[A] and not (1 shl Bit);
    else WriteData(A, FData[A] or (1 shl Bit));
  end;
end;

procedure TAVR.WriteData(A: Word; V: Byte);
var
  Old: Byte;
  N: Integer;
begin
  if A > AVR_RAM_END then
  begin
    Fail(Format('O programa gravou fora da memória (endereço 0x%.4x, instrução em 0x%.4x).', [A, (FPC - 1) * 2]));
    Exit;
  end;
  if (A < $20) or (A > $FF) then
  begin
    FData[A] := V;
    Exit;
  end;
  Old := FData[A];
  case A of
    $23, $26, $29: begin FData[A + 2] := FData[A + 2] xor V; UpdatePins; end;
    $24, $25, $27, $28, $2A, $2B, $55: begin FData[A] := V; UpdatePins; end;
    { flags: gravar 1 limpa }
    $35..$37, R_PCIFR, R_EIFR: FData[A] := Old and not V;
    R_EIMSK, R_PCICR, $69, $6B..$6D, $6E..$70: begin FData[A] := V; FCheckIrq := True; end;
    R_SREG: begin FData[A] := V; if V and fI <> 0 then FCheckIrq := True; end;
    $44, $45, $80, $81, $B0, $B1:
      begin
        FData[A] := V;
        case A of
          $44, $45: SetupTimer(0);
          $80, $81: SetupTimer(1);
          else SetupTimer(2);
        end;
        UpdatePins;
      end;
    $46: FTimer[0].Count := V;
    $B2: FTimer[2].Count := V;
    $47, $48, $B3, $B4:
      begin
        FData[A] := V;
        if A < $80 then N := 0 else N := 2;
        if (A = $47) or (A = $B3) then FTimer[N].NewA := V else FTimer[N].NewB := V;
        if FTimer[N].Mode < 2 then begin FTimer[N].OCA := FTimer[N].NewA; FTimer[N].OCB := FTimer[N].NewB; end;
      end;
    { 16 bits: a parte alta espera a baixa }
    $85, $87, $89, $8B: FTemp := V;
    $84: FTimer[1].Count := V or (Word(FTemp) shl 8);
    $86, $88, $8A:
      begin
        FData[A] := V;
        FData[A + 1] := FTemp;
        if A = $88 then FTimer[1].NewA := V or (Word(FTemp) shl 8);
        if A = $8A then FTimer[1].NewB := V or (Word(FTemp) shl 8);
        if FTimer[1].Mode < 2 then begin FTimer[1].OCA := FTimer[1].NewA; FTimer[1].OCB := FTimer[1].NewB; end;
      end;
    R_ADCSRA:
      begin
        FData[A] := (V and not $10) or (Old and $10);
        if V and $10 <> 0 then FData[A] := FData[A] and not $10;
        if V and $80 = 0 then begin FData[A] := FData[A] and not $40; FADCAt := NEVER; end
        else if (V and $40 <> 0) and (FADCAt = NEVER) then
        begin
          N := V and 7;
          if N = 0 then N := 1;
          { a primeira conversao depois de ligar leva 25 ciclos }
          if Old and $80 = 0 then FADCAt := FCycles + 25 * (LongWord(1) shl N)
          else FADCAt := FCycles + 13 * (LongWord(1) shl N);
        end
        else if (Old and $40 <> 0) and (FADCAt <> NEVER) then FData[A] := FData[A] or $40;
        FCheckIrq := True;
        UpdateNextEvent;
      end;
    R_UCSRA:
      begin
        FData[A] := (Old and $BC) or (V and 3) or (Old and $40);
        if V and $40 <> 0 then FData[A] := FData[A] and not $40;
      end;
    R_UCSRB: begin FData[A] := V; FCheckIrq := True; end;
    R_UDR:
      if FData[R_UCSRB] and 8 <> 0 then
      begin
        if FTxAt = NEVER then
        begin
          FTxShift := V;
          FTxAt := FCycles + ByteCycles;
          UpdateNextEvent;
        end
        else
        begin
          FTxBuffer := V;
          FTxFull := True;
          FData[R_UCSRA] := FData[R_UCSRA] and not $20;
        end;
      end;
    R_EECR:
      begin
        N := (FData[R_EEARL] or (Word(FData[R_EEARH]) shl 8)) and 1023;
        FData[A] := (V and $3C) or (Old and 2);
        if (V and 1 <> 0) and (Old and 2 = 0) then
        begin
          FData[R_EEDR] := FEEPROM[N];
          Inc(FCycles, 4);
        end;
        if (V and 2 <> 0) and (Old and 4 <> 0) and (Old and 2 = 0) then
        begin
          FEEPROM[N] := FData[R_EEDR];
          FData[A] := (V and $38) or 2;
          FEEAt := FCycles + QWord(ClockHz) * 34 div 10000;
          UpdateNextEvent;
        end;
        FCheckIrq := True;
      end;
    R_SPDR:
      if FData[R_SPCR] and $50 = $50 then
      begin
        FSPIOut := V;
        case FData[R_SPCR] and 3 of
          0: N := 4;
          1: N := 16;
          2: N := 64;
          else N := 128;
        end;
        if FData[R_SPSR] and 1 <> 0 then N := N div 2;
        FData[R_SPSR] := FData[R_SPSR] and not $80;
        FSPIAt := FCycles + 8 * N;
        UpdateNextEvent;
      end;
    R_SPSR: FData[A] := (Old and $FE) or (V and 1);
    R_TWSR: FData[A] := (Old and $F8) or (V and 3);
    R_TWCR:
      begin
        FData[A] := (V and $75) or (Old and $80);
        if V and $80 <> 0 then
        begin
          FData[A] := FData[A] and not $80;
          if V and 4 = 0 then FTWIAt := NEVER
          else if V and $10 <> 0 then
          begin
            { parada: termina na hora e solta o barramento }
            FData[A] := FData[A] and not $10;
            FData[R_TWSR] := (FData[R_TWSR] and 3) or $F8;
            FTWIAt := NEVER;
          end
          else FTWIAt := FCycles + 9 * QWord(16 + 2 * FData[$B8]);
          UpdateNextEvent;
        end;
        FCheckIrq := True;
      end;
    else FData[A] := V;
  end;
end;

procedure TAVR.Push(V: Byte);
var
  SP: Word;
begin
  SP := FData[R_SPL] or (Word(FData[R_SPH]) shl 8);
  if (SP < $100) or (SP > AVR_RAM_END) then
  begin
    Fail(Format('A pilha saiu da memória (instrução em 0x%.4x): falta RAM ou há recursão sem fim.', [(FPC - 1) * 2]));
    Exit;
  end;
  FData[SP] := V;
  Dec(SP);
  FData[R_SPL] := Lo(SP);
  FData[R_SPH] := Hi(SP);
end;

function TAVR.Pop: Byte;
var
  SP: Word;
begin
  SP := (FData[R_SPL] or (Word(FData[R_SPH]) shl 8)) + 1;
  if (SP < $100) or (SP > AVR_RAM_END) then
  begin
    Fail(Format('A pilha saiu da memória (instrução em 0x%.4x).', [(FPC - 1) * 2]));
    Exit(0);
  end;
  Result := FData[SP];
  FData[R_SPL] := Lo(SP);
  FData[R_SPH] := Hi(SP);
end;

procedure TAVR.PushPC;
begin
  Push(Lo(FPC));
  Push(Hi(FPC));
end;

procedure TAVR.PopPC;
var
  H: Word;
begin
  H := Pop;
  FPC := (H shl 8) or Pop;
end;

{ ---------------- interrupcoes ---------------- }

function TAVR.TakeInterrupt: Boolean;
var
  V, K: Integer;
  F: Byte;
begin
  V := 0;
  { ordem de prioridade do ATmega328P }
  for K := 0 to 1 do
    if (V = 0) and (FData[R_EIMSK] and (1 shl K) <> 0) then
    begin
      if (FData[R_EICRA] shr (2 * K)) and 3 = 0 then
      begin
        if FPin[apD] and (4 shl K) = 0 then V := 1 + K;
      end
      else if FData[R_EIFR] and (1 shl K) <> 0 then
      begin
        V := 1 + K;
        FData[R_EIFR] := FData[R_EIFR] and not (1 shl K);
      end;
    end;
  if V = 0 then
    for K := 0 to 2 do
      if (V = 0) and (FData[R_PCICR] and FData[R_PCIFR] and (1 shl K) <> 0) then
      begin
        V := 3 + K;
        FData[R_PCIFR] := FData[R_PCIFR] and not (1 shl K);
      end;
  if V = 0 then
    for K := 2 downto 0 do
    begin
      F := FData[R_TIFR0 + K] and FData[R_TIMSK0 + K];
      if (V <> 0) or (F and 7 = 0) then Continue;
      if F and 2 <> 0 then begin V := 0; F := 2; end
      else if F and 4 <> 0 then begin V := 1; F := 4; end
      else begin V := 2; F := 1; end;
      case K of
        2: Inc(V, 7);
        1: Inc(V, 11);
        0: Inc(V, 14);
      end;
      FData[R_TIFR0 + K] := FData[R_TIFR0 + K] and not F;
    end;
  if (V = 0) and (FData[R_SPCR] and $80 <> 0) and (FData[R_SPSR] and $80 <> 0) then
  begin
    V := 17;
    FData[R_SPSR] := FData[R_SPSR] and not $80;
  end;
  if V = 0 then
  begin
    F := FData[R_UCSRA] and FData[R_UCSRB];
    if F and $80 <> 0 then V := 18
    else if F and $20 <> 0 then V := 19
    else if F and $40 <> 0 then
    begin
      V := 20;
      FData[R_UCSRA] := FData[R_UCSRA] and not $40;
    end;
  end;
  if (V = 0) and (FData[R_ADCSRA] and $18 = $18) then
  begin
    V := 21;
    FData[R_ADCSRA] := FData[R_ADCSRA] and not $10;
  end;
  if (V = 0) and (FData[R_EECR] and 8 <> 0) and (FData[R_EECR] and 2 = 0) then V := 22;
  if (V = 0) and (FData[R_TWCR] and $81 = $81) then V := 24;
  Result := V <> 0;
  if not Result then Exit;
  FSleeping := False;
  PushPC;
  FData[R_SREG] := FData[R_SREG] and not fI;
  FPC := V * 2;
  Inc(FCycles, 4);
end;

{ ---------------- processador ---------------- }

function TAVR.TwoWords(Op: Word): Boolean;
begin
  Result := ((Op and $FE0F) = $9000) or ((Op and $FE0F) = $9200) or ((Op and $FE0C) = $940C);
end;

procedure TAVR.Skip;
begin
  if TwoWords(FFlash[FPC and (AVR_FLASH_WORDS - 1)]) then
  begin
    Inc(FPC, 2);
    Inc(FCycles, 2);
  end
  else
  begin
    Inc(FPC);
    Inc(FCycles);
  end;
end;

procedure TAVR.Execute;
var
  Op, W, Addr: Word;
  D, R, A, B, V, F, C: Byte;
  I: Integer;

  procedure SetFlags(Mask, Value: Byte); inline;
  begin
    if (Value xor (Value shr 1)) and fN <> 0 then Value := Value or fS;   { S = N xor V }
    FData[R_SREG] := (FData[R_SREG] and not Mask) or Value;
  end;

  procedure Logic(X: Byte);
  begin
    F := 0;
    if X = 0 then F := fZ;
    if X and $80 <> 0 then F := F or fN;
    SetFlags(fZ or fN or fV or fS, F);
  end;

  function AddByte(X, Y, Carry: Byte): Byte;
  var
    S: Word;
  begin
    S := Word(X) + Y + Carry;
    Result := Byte(S);
    F := 0;
    if S > 255 then F := fC;
    if Result = 0 then F := F or fZ;
    if Result and $80 <> 0 then F := F or fN;
    if (X xor Result) and (Y xor Result) and $80 <> 0 then F := F or fV;
    if (X and 15) + (Y and 15) + Carry > 15 then F := F or fH;
    SetFlags(fC or fZ or fN or fV or fS or fH, F);
  end;

  { KeepZ: SBC, SBCI e CPC so mantem o Z anterior }
  function SubByte(X, Y, Carry: Byte; KeepZ: Boolean): Byte;
  begin
    Result := Byte(X - Y - Carry);
    F := 0;
    if Integer(Y) + Carry > X then F := fC;
    if (Result = 0) and (not KeepZ or (FData[R_SREG] and fZ <> 0)) then F := F or fZ;
    if Result and $80 <> 0 then F := F or fN;
    if (X xor Y) and (X xor Result) and $80 <> 0 then F := F or fV;
    if Integer(Y and 15) + Carry > (X and 15) then F := F or fH;
    SetFlags(fC or fZ or fN or fV or fS or fH, F);
  end;

  procedure ShiftFlags(Old, X: Byte);
  begin
    F := 0;
    if Old and 1 <> 0 then F := fC;
    if X = 0 then F := F or fZ;
    if X and $80 <> 0 then F := F or fN;
    if ((F shr 2) xor F) and 1 <> 0 then F := F or fV;     { V = N xor C }
    SetFlags(fC or fZ or fN or fV or fS, F);
  end;

  procedure Product(X: LongInt; Fractional: Boolean);
  var
    P: Word;
  begin
    P := Word(X);
    F := FData[R_SREG] and not (fC or fZ);
    if P and $8000 <> 0 then F := F or fC;
    if Fractional then P := Word(P shl 1);
    if P = 0 then F := F or fZ;
    FData[R_SREG] := F;
    FData[0] := Lo(P);
    FData[1] := Hi(P);
    Inc(FCycles);
  end;

  function Pair(N: Integer): Word; inline;
  begin
    Result := FData[N] or (Word(FData[N + 1]) shl 8);
  end;

  procedure SetPair(N: Integer; X: Word); inline;
  begin
    FData[N] := Lo(X);
    FData[N + 1] := Hi(X);
  end;

  function FlashByte(X: Word): Byte;
  begin
    Result := Byte(FFlash[(X shr 1) and (AVR_FLASH_WORDS - 1)] shr (8 * (X and 1)));
  end;

  { endereco das formas com X, Y ou Z }
  function Indirect(Form: Byte): Word;
  var
    N: Integer;
  begin
    case Form of
      1, 2: N := 30;
      9, 10: N := 28;
      else N := 26;
    end;
    Result := Pair(N);
    case Form of
      1, 9, 13: SetPair(N, Word(Result + 1));
      2, 10, 14: begin Dec(Result); SetPair(N, Result); end;
    end;
  end;

  procedure Invalid;
  begin
    Fail(Format('Instrução desconhecida 0x%.4x no endereço 0x%.4x. O programa foi compilado para outro microcontrolador?',
      [Op, (FPC - 1) * 2]));
  end;

begin
  if FPC >= AVR_FLASH_WORDS then
  begin
    Fail('O programa saltou para fora da memória.');
    Exit;
  end;
  Op := FFlash[FPC];
  Inc(FPC);
  Inc(FCycles);
  D := (Op shr 4) and 31;
  R := (Op and 15) or ((Op shr 5) and 16);
  C := FData[R_SREG] and 1;
  case Op shr 12 of
    0, 1, 2:
      case Op shr 10 of
        0:
          case (Op shr 8) and 3 of
            0: if Op <> 0 then Invalid;
            1: SetPair((Op shr 3) and 30, Pair((Op and 15) * 2));
            2: Product(ShortInt(FData[16 + ((Op shr 4) and 15)]) * ShortInt(FData[16 + (Op and 15)]), False);
            3:
              begin
                A := FData[16 + ((Op shr 4) and 7)];
                B := FData[16 + (Op and 7)];
                case Op and $88 of
                  $00: Product(ShortInt(A) * LongInt(B), False);
                  $08: Product(LongInt(A) * B, True);
                  $80: Product(LongInt(ShortInt(A)) * ShortInt(B), True);
                  $88: Product(ShortInt(A) * LongInt(B), True);
                end;
              end;
          end;
        1: SubByte(FData[D], FData[R], C, True);
        2: FData[D] := SubByte(FData[D], FData[R], C, True);
        3: FData[D] := AddByte(FData[D], FData[R], 0);
        4: if FData[D] = FData[R] then Skip;
        5: SubByte(FData[D], FData[R], 0, False);
        6: FData[D] := SubByte(FData[D], FData[R], 0, False);
        7: FData[D] := AddByte(FData[D], FData[R], C);
        8: begin FData[D] := FData[D] and FData[R]; Logic(FData[D]); end;
        9: begin FData[D] := FData[D] xor FData[R]; Logic(FData[D]); end;
        10: begin FData[D] := FData[D] or FData[R]; Logic(FData[D]); end;
        11: FData[D] := FData[R];
      end;
    3..7:
      begin
        D := 16 + ((Op shr 4) and 15);
        V := (Op and 15) or ((Op shr 4) and $F0);
        case Op shr 12 of
          3: SubByte(FData[D], V, 0, False);
          4: FData[D] := SubByte(FData[D], V, C, True);
          5: FData[D] := SubByte(FData[D], V, 0, False);
          6: begin FData[D] := FData[D] or V; Logic(FData[D]); end;
          7: begin FData[D] := FData[D] and V; Logic(FData[D]); end;
        end;
      end;
    8, 10:
      begin
        Addr := (Op and 7) or ((Op shr 7) and $18) or ((Op shr 8) and $20);
        if Op and 8 <> 0 then Inc(Addr, Pair(28)) else Inc(Addr, Pair(30));
        Inc(FCycles);
        if Op and $200 <> 0 then WriteData(Addr, FData[D]) else FData[D] := ReadData(Addr);
      end;
    9:
      case (Op shr 9) and 7 of
        0:
          begin
            Inc(FCycles);
            case Op and 15 of
              0: begin W := FFlash[FPC and (AVR_FLASH_WORDS - 1)]; Inc(FPC); FData[D] := ReadData(W); end;
              1, 2, 9, 10, 12, 13, 14: FData[D] := ReadData(Indirect(Op and 15));
              4, 5, 6, 7:
                begin
                  W := Pair(30);
                  if Op and 1 <> 0 then SetPair(30, Word(W + 1));
                  FData[D] := FlashByte(W);
                  Inc(FCycles);
                end;
              15: FData[D] := Pop;
              else Invalid;
            end;
          end;
        1:
          begin
            Inc(FCycles);
            case Op and 15 of
              0: begin W := FFlash[FPC and (AVR_FLASH_WORDS - 1)]; Inc(FPC); WriteData(W, FData[D]); end;
              1, 2, 9, 10, 12, 13, 14:
                begin
                  V := FData[D];
                  WriteData(Indirect(Op and 15), V);
                end;
              15: Push(FData[D]);
              else Invalid;
            end;
          end;
        2:
          case Op and 15 of
            0:
              begin
                FData[D] := not FData[D];
                Logic(FData[D]);
                FData[R_SREG] := FData[R_SREG] or fC;
              end;
            1: FData[D] := SubByte(0, FData[D], 0, False);
            2: FData[D] := Byte(FData[D] shl 4) or (FData[D] shr 4);
            3, 10:
              begin
                if Op and 15 = 3 then begin V := Byte(FData[D] + 1); B := $80; end
                else begin V := Byte(FData[D] - 1); B := $7F; end;
                FData[D] := V;
                F := 0;
                if V = 0 then F := fZ;
                if V and $80 <> 0 then F := F or fN;
                if V = B then F := F or fV;
                SetFlags(fZ or fN or fV or fS, F);
              end;
            5: begin V := FData[D]; FData[D] := (V shr 1) or (V and $80); ShiftFlags(V, FData[D]); end;
            6: begin V := FData[D]; FData[D] := V shr 1; ShiftFlags(V, FData[D]); end;
            7: begin V := FData[D]; FData[D] := (V shr 1) or Byte(C shl 7); ShiftFlags(V, FData[D]); end;
            8:
              if Op and $FF8F = $9408 then
              begin
                FData[R_SREG] := FData[R_SREG] or (1 shl ((Op shr 4) and 7));
                if Op = $9478 then begin FCheckIrq := True; FHoldIrq := True; end;
              end
              else if Op and $FF8F = $9488 then
                FData[R_SREG] := FData[R_SREG] and not (1 shl ((Op shr 4) and 7))
              else
                case Op of
                  $9508: begin PopPC; Inc(FCycles, 3); end;
                  $9518:
                    begin
                      PopPC;
                      Inc(FCycles, 3);
                      FData[R_SREG] := FData[R_SREG] or fI;
                      FCheckIrq := True;
                      FHoldIrq := True;
                    end;
                  $9588: if FData[$53] and 1 <> 0 then begin FSleeping := True; FCheckIrq := True; end;
                  $9598, $95A8: ;                       { BREAK, WDR }
                  $95C8, $95D8: begin FData[0] := FlashByte(Pair(30)); Inc(FCycles, 2); end;
                  $95E8, $95F8: ;                       { SPM: a flash nao muda }
                  else Invalid;
                end;
            9:
              case Op of
                $9409: begin FPC := Pair(30); Inc(FCycles); end;
                $9509: begin PushPC; FPC := Pair(30); Inc(FCycles, 2); end;
                else Invalid;
              end;
            12, 13: begin FPC := FFlash[FPC and (AVR_FLASH_WORDS - 1)]; Inc(FCycles, 2); end;
            14, 15:
              begin
                W := FFlash[FPC and (AVR_FLASH_WORDS - 1)];
                Inc(FPC);
                PushPC;
                FPC := W;
                Inc(FCycles, 3);
              end;
            else Invalid;
          end;
        3:
          begin
            I := 24 + ((Op shr 3) and 6);
            V := (Op and 15) or ((Op shr 2) and $30);
            W := Pair(I);
            if Op and $100 = 0 then Addr := Word(W + V) else Addr := Word(W - V);
            SetPair(I, Addr);
            F := 0;
            if Addr = 0 then F := fZ;
            if Addr and $8000 <> 0 then F := F or fN;
            if Op and $100 = 0 then
            begin
              if (not W) and Addr and $8000 <> 0 then F := F or fV;
              if (not Addr) and W and $8000 <> 0 then F := F or fC;
            end
            else
            begin
              if W and (not Addr) and $8000 <> 0 then F := F or fV;
              if Addr and (not W) and $8000 <> 0 then F := F or fC;
            end;
            SetFlags(fC or fZ or fN or fV or fS, F);
            Inc(FCycles);
          end;
        4, 5:
          begin
            Addr := $20 + ((Op shr 3) and 31);
            B := Op and 7;
            case (Op shr 8) and 3 of
              0:
                begin
                  if not (Addr in [$23, $26, $29, $35..$37, R_PCIFR, R_EIFR]) then
                    WriteData(Addr, FData[Addr] and not (1 shl B));
                  Inc(FCycles);
                end;
              1: if ReadData(Addr) and (1 shl B) = 0 then Skip;
              2: begin WriteFlagBit(Addr, B); Inc(FCycles); end;
              3: if ReadData(Addr) and (1 shl B) <> 0 then Skip;
            end;
          end;
        else Product(LongInt(FData[D]) * FData[R], False);
      end;
    11:
      begin
        Addr := $20 + ((Op and 15) or ((Op shr 5) and $30));
        if Op and $800 = 0 then FData[D] := ReadData(Addr) else WriteData(Addr, FData[D]);
      end;
    12, 13:
      begin
        I := Op and $FFF;
        if I >= $800 then Dec(I, $1000);
        if Op and $1000 <> 0 then begin PushPC; Inc(FCycles); end;
        FPC := Word(FPC + I) and (AVR_FLASH_WORDS - 1);
        Inc(FCycles);
      end;
    14: FData[16 + ((Op shr 4) and 15)] := (Op and 15) or ((Op shr 4) and $F0);
    15:
      begin
        B := Op and 7;
        case (Op shr 9) and 7 of
          0..3:
            if (FData[R_SREG] and (1 shl B) <> 0) = (Op and $400 = 0) then
            begin
              I := (Op shr 3) and $7F;
              if I >= $40 then Dec(I, $80);
              FPC := Word(FPC + I) and (AVR_FLASH_WORDS - 1);
              Inc(FCycles);
            end;
          else
            if Op and 8 <> 0 then Invalid
            else
              case (Op shr 9) and 7 of
                4: if FData[R_SREG] and fT <> 0 then FData[D] := FData[D] or (1 shl B)
                  else FData[D] := FData[D] and not (1 shl B);
                5: if FData[D] and (1 shl B) <> 0 then FData[R_SREG] := FData[R_SREG] or fT
                  else FData[R_SREG] := FData[R_SREG] and not fT;
                6: if FData[D] and (1 shl B) = 0 then Skip;
                7: if FData[D] and (1 shl B) <> 0 then Skip;
              end;
        end;
      end;
  end;
end;

procedure TAVR.Step;
var
  T: Integer;
begin
  if FError <> '' then Exit;
  { a instrucao depois de SEI e de RETI roda antes da interrupcao }
  if FCheckIrq and not FHoldIrq and (FData[R_SREG] and fI <> 0) then
    if not TakeInterrupt then FCheckIrq := False;
  FHoldIrq := False;
  if FSleeping then Inc(FCycles) else Execute;
  for T := 0 to 2 do
    while FCycles >= FTimer[T].NextAt do TimerTick(T);
  if FCycles >= FNextEvent then RunEvents;
end;

procedure TAVR.RunUntil(Target: QWord);
begin
  while (FCycles < Target) and not FPinsChanged and (FError = '') do Step;
end;

end.
