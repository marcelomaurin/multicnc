program test_avr;
{ Roda no ATmega328P simulado o programa compilado pelo Arduino
  (tests/data/placa_teste/placa_teste.ino). }
{$mode objfpc}{$H+}
uses SysUtils, Math, multiphysics_avr, multiphysics_check;
var
  M: TAVR; Dir, S, Before: string; High13, High9, High12: QWord; Edges, Ed9: Integer; T0, Wall: QWord; Raised: Boolean;

procedure Run(Seconds: Double; D2: Boolean);
var Target, C: QWord; L12, L9, Now9: Boolean;
begin
  High13 := 0; High9 := 0; High12 := 0; Edges := 0; Ed9 := 0;
  M.SetExternal(apD, Ord(D2) * 4);
  T0 := M.Cycles; Target := T0 + Round(Seconds * M.ClockHz);
  L12 := M.Level(apB) and 16 <> 0; L9 := M.Level(apB) and 2 <> 0;
  while (M.Cycles < Target) and (M.Error = '') do
  begin
    C := M.Cycles; M.TakePinsChanged; Now9 := M.Level(apB) and 2 <> 0;
    if Now9 <> L9 then begin Inc(Ed9); L9 := Now9; end;
    if (M.Level(apB) and 16 <> 0) <> L12 then begin Inc(Edges); L12 := not L12; end;
    M.RunUntil(Target);
    if L9 then Inc(High9, M.Cycles - C);
    if L12 then Inc(High12, M.Cycles - C);
  end;
end;

procedure Words(const W: array of Word);
var I, Sum: Integer; H: string;
begin
  H := ':' + IntToHex(Length(W) * 2, 2) + '000000'; Sum := Length(W) * 2;
  for I := 0 to High(W) do begin H := H + IntToHex(Lo(W[I]), 2) + IntToHex(Hi(W[I]), 2); Inc(Sum, Lo(W[I]) + Hi(W[I])); end;
  M.LoadHex(H + IntToHex((-Sum) and $FF, 2) + LineEnding + ':00000001FF');
end;

begin
  Dir := ExtractFilePath(ParamStr(0)) + 'data' + PathDelim + 'placa_teste' + PathDelim;
  if not FileExists(Dir + 'placa_teste.hex') then Dir := 'multiphysics/tests/data/placa_teste/';
  M := TAVR.Create;
  try
    { instrucoes, uma a uma: LDI/ADD/ADC/SUBI/SBCI/MUL/ADIW/CPI/BRNE }
    Words([$EF0F, $E011, $0F01, $E020, $1F22, $CFFF]);        { r16=$FF r17=1 add; r18=0 adc r18,r18 }
    while M.PC <> 5 do M.Step;
    Check((M.Reg[16] = 0) and (M.Reg[18] = 1), 'soma com vai-um');
    Words([$E000, $E011, $5001, $4010, $CFFF]);               { r17:r16 = $0100 - 1 }
    while M.PC <> 4 do M.Step;
    Check((M.Reg[16] = $FF) and (M.Reg[17] = 0), 'subtracao de 16 bits');
    Words([$EC08, $E614, $9F01, $CFFF]);                      { 200 * 100 }
    while M.PC <> 3 do M.Step;
    Check(M.Reg[0] + 256 * M.Reg[1] = 20000, 'multiplicacao');
    Check(M.Cycles = 4, 'ciclos: ' + IntToStr(M.Cycles));
    Words([$EF8F, $E090, $9601, $CFFF]);
    while M.PC <> 3 do M.Step;
    Check((M.Reg[24] = 0) and (M.Reg[25] = 1), 'ADIW');
    Words([$FFFF]); M.Step;
    Check(Pos('desconhecida', M.Error) > 0, 'instrucao desconhecida para com mensagem');

    M.LoadHexFile(Dir + 'placa_teste.hex');
    Before := M.Error;
    Raised := False;
    try M.LoadHex(':0100000001FF' + LineEnding + ':00000001FF'); except on E: Exception do Raised := Pos('linha 1', E.Message) > 0; end;
    Check(Raised and (Before = ''), 'HEX corrompido e recusado com o numero da linha');
    Raised := False;
    try M.LoadHex(':0100000001FE'); except Raised := True; end;
    Check(Raised, 'HEX sem a linha final e recusado');

    M.Analog[0] := 2.5;
    Run(1.05, True);
    Check(M.Error = '', 'programa roda sem erro ' + M.Error);
    Check(M.PullUps(apD) and 4 <> 0, 'pull-up interno em D2');
    Check(M.DDR(apB) and $32 = $32, 'D9, D12 e D13 sao saidas');
    Check(M.Level(apB) and 32 = 0, 'botao solto: D13 apagado');
    Check(Edges = 10, 'D12 troca a cada 100 ms: ' + IntToStr(Edges));
    S := M.TakeSerial;
    Check(Copy(S, 1, 8) = 'inicio'#13#10, 'serial comeca com inicio');
    Check(Pos('A0=512 raiz=22.627'#13#10, S) > 0, 'A/D, divisao e raiz pela serial: ' + Copy(S, 9, 40));
    Run(0.5, True);
    CheckNear(High9 / (M.Cycles - T0), 128 / 255, 0.01, 'PWM em D9 acompanha A0');
    CheckNear(Ed9 / 2 / 0.5, 490.2, 0.01, 'frequencia do PWM em D9 (Hz)');
    Run(0.05, False);
    Check(M.Level(apB) and 32 <> 0, 'botao apertado: D13 aceso');
    M.TakeSerial; M.SendSerial('Z'); Run(0.3, True);
    Check(Pos('eco Z'#13#10, M.TakeSerial) > 0, 'recebe pela serial');
    M.Analog[0] := 0; Run(0.2, True); Run(0.2, True);
    Check(High9 = 0, 'A0 em 0 V: D9 desligado');
    M.Analog[0] := 5; Run(0.2, True); Run(0.2, True);
    CheckNear(High9 / (M.Cycles - T0), 1, 1e-6, 'A0 em 5 V: D9 sempre ligado');
    M.Reset; M.TakeSerial;
    Check((M.Cycles = 0) and (M.DDR(apB) = 0), 'reinicio');
    Wall := GetTickCount64; Run(2, True); Wall := GetTickCount64 - Wall;
    WriteLn('  2 s simulados em ', Wall, ' ms');
  finally M.Free; end;
  Finish('ATmega328P com programa real do Arduino');
end.
