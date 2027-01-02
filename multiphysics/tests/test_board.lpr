program test_board;
{ Placa aberta no MultiPhysics: analise das ligacoes e programa real do
  Arduino rodando com botao, potenciometro, LED e serial. }
{$mode objfpc}{$H+}
uses Classes, SysUtils, Math, makepcb_model, makepcb_library, makepcb_bom,
  multiphysics_board, multiphysics_boardsim, multiphysics_circuit_newton, multiphysics_avr, multiphysics_check;
var
  N: TNewtonCircuit; D: TMPDocument; B: TSimBoard; S: TBoardSim; R: TBoardFindings; Hex, FN, Txt: string;
  U, R1, L1, SW, VR, R2, L2, RX, I: Integer; V, Dt: Double; L: TStringList; Raised: Boolean; Lit: Double;

function Put(const Foot, Value: string; X, Y: Double): Integer;
var C: TMPComponent; F: TMPFootprint;
begin
  F := MakePCBLibrary.Find(Foot);
  if F = nil then raise Exception.Create('componente ausente: ' + Foot);
  C := D.AddComponent(F, X, Y); C.Value := Value; C.Ref := D.NextRef(F.RefPrefix);
  Result := D.ComponentCount - 1;
end;

function Has(const Part: string; Level: TFindingLevel): Boolean;
var K: Integer;
begin
  Result := False;
  for K := 0 to High(R) do if (Pos(Part, R[K].Text) > 0) and (R[K].Level = Level) then Exit(True);
end;

function InputOf(Comp, Signal: Integer): Integer;
begin
  for Result := 0 to High(S.Inputs) do
    if (S.Inputs[Result].Comp = Comp) and ((Comp >= 0) or (S.Inputs[Result].Signal = Signal)) then Exit;
  raise Exception.Create('entrada ausente');
end;

procedure MakeBoard;
begin
  D.Clear; D.BoardW := 100; D.BoardH := 80;
  U := Put('ATmega328P (DIP-28)', 'ATmega328P', 50, 40);
  R1 := Put('Resistor 0.4 pol', '330R', 20, 70); L1 := Put('LED 5 mm', 'Vermelho', 40, 70);
  SW := Put('Botao 6x6', '', 20, 15); VR := Put('Potenciometro', '10K', 50, 12);
  R2 := Put('Resistor 0.4 pol', '1K', 60, 70); L2 := Put('LED 5 mm', 'Verde', 80, 70);
  D.AddWire(U, 6, U, 19); D.AddWire(U, 7, U, 21);               { VCC e GND }
  D.AddWire(U, 18, R1, 0); D.AddWire(R1, 1, L1, 1); D.AddWire(L1, 0, U, 7);   { D13 }
  D.AddWire(U, 14, R2, 0); D.AddWire(R2, 1, L2, 1); D.AddWire(L2, 0, U, 7);   { D9 }
  D.AddWire(U, 3, SW, 0); D.AddWire(SW, 2, U, 7);               { D2 }
  D.AddWire(VR, 0, U, 7); D.AddWire(VR, 2, U, 6); D.AddWire(VR, 1, U, 22);    { A0 }
  D.Changed;
end;

begin
  { diodo com queda alta: a tensao no meio da limitacao nao e a solucao }
  N := TNewtonCircuit.Create;
  try
    for I := 1 to 6 do
    begin
      N.Clear; N.AddVSource('v', '0', 5); N.AddResistor('v', 'a', 60 * I);
      U := AddLED(N, 'a', 'k', 1.7 + 0.25 * I);
      N.AddResistor('k', '0', 20);
      Raised := N.SolveDC; V := N.NodeVoltage('k') / 20;
      { pela lei das malhas: I = (5 - Vled) / (R + 20), com Vled perto do nominal }
      Check(Raised and (V > 0.002) and (Abs(N.ElementCurrent(U) - V) < 0.01 * V) and
        (Abs(V - (5 - (1.7 + 0.25 * I)) / (60 * I + 20)) < 0.1 * V),
        Format('LED de %.2f V: mesma corrente no LED e no resistor (%.2f mA)', [1.7 + 0.25 * I, N.ElementCurrent(U) * 1000]));
    end;
  finally N.Free; end;
  Check(BoardOhms('4K7', V) and (Abs(V - 4700) < 1e-6), '4K7');
  Check(BoardOhms('470R', V) and (V = 470), '470R');
  Check(BoardOhms('2,2k', V) and (Abs(V - 2200) < 1e-6), '2,2k');
  Check(BoardOhms('1M', V) and (V = 1e6), '1M');
  Check(BoardOhms('10 K', V) and (V = 10000), '10 K');
  Check(not BoardOhms('BC548', V), 'texto nao vira valor');
  Hex := ExtractFilePath(ParamStr(0)) + 'data/placa_teste/placa_teste.hex';
  if not FileExists(Hex) then Hex := 'multiphysics/tests/data/placa_teste/placa_teste.hex';
  D := TMPDocument.Create; B := TSimBoard.Create; S := TBoardSim.Create(B);
  try
    Check(S.Problem <> '', 'sem placa nao roda: ' + S.Problem);
    MakeBoard;
    FN := GetTempFileName(GetTempDir, 'mpb') + '.mpcb';
    D.SaveToFile(FN); B.LoadFromFile(FN); DeleteFile(FN);
    Check(B.MCU = U, 'acha o ATmega328P');
    Check((B.NetPlus = B.Doc.PadNet(U, 6)) and (B.NetMinus = B.Doc.PadNet(U, 7)), 'acha a alimentacao');
    { o mesmo circuito dentro de um projeto do LaserPCB }
    L := TStringList.Create;
    try
      FN := GetTempFileName(GetTempDir, 'mpb') + '.lpcb';
      L.Text := '{"circuit":' + D.ToJSON + '}'; L.SaveToFile(FN); B.LoadFromFile(FN);
      Check((B.MCU = U) and (B.Doc.ComponentCount = 7), 'abre o projeto do LaserPCB');
      L.Text := '{"sources":[]}'; L.SaveToFile(FN); Raised := False;
      try B.LoadFromFile(FN); except on E: Exception do Raised := Pos('não tem circuito', E.Message) > 0; end;
      Check(Raised and (B.Doc.ComponentCount = 7), 'projeto sem circuito e recusado e a placa anterior fica');
      DeleteFile(FN);
    finally L.Free; end;
    R := B.Analyze;
    for I := 0 to High(R) do if R[I].Level = flError then Txt := R[I].Text;
    Check(Has('Nao roteada', flError), 'ligacoes sem trilha aparecem: ' + Txt);

    S.Rebuild;
    Check(Pos('.hex', S.Problem) > 0, 'pede o programa');
    S.MCU.LoadHexFile(Hex); S.Restart;
    Check(S.Problem = '', 'pronta para rodar ' + S.Problem);
    Check(S.Advance(-1) = 0, 'tempo negativo nao avanca');
    Dt := S.Advance(0.6);
    CheckNear(Dt, 0.6, 1e-4, 'anda o tempo pedido');
    Check(S.Part[L1].Current < 1e-5, 'LED do D13 apagado com o botao solto');
    Check(S.PinVolts(18) > 4.5, 'pull-up mantem D2 em nivel alto');
    CheckNear(S.PinVolts(8), 2.5, 0.01, 'potenciometro no meio: A0 em 2,5 V');
    { D9: (5 - Vf) / (1000 + 25), metade do tempo }
    Check((S.Part[L2].Peak > 0.0025) and (S.Part[L2].Peak < 0.0032), Format('pico do LED do D9: %.2f mA', [S.Part[L2].Peak * 1000]));
    CheckNear(S.Part[L2].Current / S.Part[L2].Peak, 0.5, 0.02, 'brilho do LED do D9 em 50%');
    S.SetInput(InputOf(SW, -1), 1); S.Advance(0.1);
    { (5 - 1,9) / (330 + 25) = 8,7 mA }
    Check((S.Part[L1].Current > 0.0080) and (S.Part[L1].Current < 0.0093), Format('botao apertado: LED do D13 com %.2f mA', [S.Part[L1].Current * 1000]));
    CheckNear(S.SupplyCurrent, S.Part[L1].Current + S.Part[L2].Current + 5 / 10000 + 5 / 35000, 0.03, 'corrente da fonte');
    S.SetInput(InputOf(SW, -1), 0); S.Advance(0.05); S.Advance(0.05);
    Check(S.Part[L1].Current < 1e-5, 'botao solto: apaga');
    S.SetInput(InputOf(VR, -1), 0.9); S.Advance(0.1); S.MCU.TakeSerial; S.Advance(0.2);
    Lit := S.Part[L2].Current / S.Part[L2].Peak;
    Check((Lit > 0.87) and (Lit < 0.93), Format('potenciometro a 90%%: brilho %.2f', [Lit]));
    Check(Pos('A0=92', S.MCU.TakeSerial) > 0, 'serial mostra o novo A0');
    { tensao aplicada de fora num pino (sensor ou conector) }
    S.SetInput(InputOf(-1, 18), 0); S.Advance(0.1);
    Check(S.Part[L1].Current > 0.008, 'pino D2 forcado a 0 V acende o LED');
    S.SetInput(InputOf(-1, 18), -1); S.Advance(0.1);
    Check(Length(S.TakeWarnings) = 0, 'placa certa roda sem aviso de corrente');

    { LED sem resistor: o programa so passa do limite quando acende }
    B.Doc.Component(R1).Value := '0R'; S.Rebuild; S.Advance(0.05);
    Check(Length(S.TakeWarnings) = 0, 'apagado: sem aviso');
    S.SetInput(InputOf(SW, -1), 1); S.Advance(0.05); R := S.TakeWarnings;
    Check(Has('D13', flError) and Has('recebe', flError), 'LED sem resistor avisa o pino e o LED');
    Check(R[0].HasPos, 'o aviso aponta o lugar');
    Check(Length(S.TakeWarnings) = 0, 'o mesmo aviso nao se repete');

    { defeitos de ligacao }
    MakeBoard; D.AddWire(U, 6, U, 7); B.Assign(D); R := B.Analyze; S.Rebuild;
    Check(Has('Curto na alimentação', flError), 'curto entre VCC e GND');
    Check(Pos('curto', S.Problem) > 0, 'com curto nao roda');
    MakeBoard; D.AddWire(R2, 0, R2, 1); RX := Put('Resistor 0.4 pol', 'abc', 90, 20); D.AddWire(RX, 0, U, 7); D.Changed;
    B.Assign(D); R := B.Analyze;
    Check(Has(D.Component(R2).Ref + ' está em curto', flError), 'resistor em curto');
    Check(Has(B.PadName(RX, 1) + ' está solto', flWarning), 'terminal solto');
    Check(Has('não entendi o valor', flWarning), 'valor ilegivel');
    D.Clear; D.BoardW := 100; D.BoardH := 80; U := Put('ATmega328P (DIP-28)', '', 50, 40); D.Changed;
    B.Assign(D); R := B.Analyze; S.Rebuild;
    Check(Has('(VCC) do microcontrolador está solto', flError) and Has('(GND) do microcontrolador está solto', flError), 'microcontrolador sem alimentacao');
    Check(Pos('sem alimentação', S.Problem) > 0, 'sem alimentacao nao roda');
    MPAstableExample(D, MakePCBLibrary); B.Assign(D); R := B.Analyze; S.Rebuild;
    Check(not Has('não tem modelo', flInfo) and (S.Problem = ''), '555: tem modelo e pode rodar');
    D.Clear; D.BoardW := 60; D.BoardH := 40; R1 := Put('Resistor 0.4 pol', '1k', 20, 20); D.Changed;
    B.Assign(D); S.Rebuild;
    Check(Pos('alimentação', S.Problem) > 0, 'sem microcontrolador pede a alimentacao');
    { analise sem programa: capacitor eletrolitico invertido }
    D.Clear; D.BoardW := 60; D.BoardH := 40; U := Put('Borne 2 vias', '', 10, 10); R1 := Put('Eletrolitico 5 mm', '10uF', 30, 10);
    D.AddWire(U, 0, R1, 1); D.AddWire(U, 1, R1, 0); D.Changed; B.Assign(D);
    B.NetPlus := B.Doc.PadNet(U, 0); B.NetMinus := B.Doc.PadNet(U, 1); S.Rebuild; S.CheckStatic; R := S.TakeWarnings;
    Check(Has('invertido', flError), 'eletrolitico invertido');
  finally S.Free; B.Free; D.Free; end;
  Finish('placa com ATmega328P: analise e programa rodando');
end.
