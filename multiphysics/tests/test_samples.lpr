program test_samples;
{ Exemplos de projects/samples: placas sem erro, programas do Arduino rodando
  na placa simulada e projetos do router que geram o mesmo G-code gravado. }
{$mode objfpc}{$H+}
uses Classes, SysUtils, Math, fpjson, jsonparser, makepcb_model, makepcb_library, makepcb_route, makepcb_drc, makepcb_bom,
  makerouter_types, makerouter_project, makerouter_cam, makerouter_gcode, makerouter_sim,
  multiphysics_board, multiphysics_boardsim, multiphysics_avr, multiphysics_check;
var
  Root: string; B: TSimBoard; S: TBoardSim; Log: string;

function Ref(const N: string): Integer;
begin
  Result := B.Doc.IndexOfComponent(B.Doc.FindComponent(N));
  if Result < 0 then raise Exception.Create('peca ausente: ' + N);
end;

procedure Put(const N: string; V: Double);
var I: Integer;
begin
  for I := 0 to High(S.Inputs) do if S.Inputs[I].Comp = Ref(N) then begin S.SetInput(I, V); Exit; end;
  raise Exception.Create('entrada ausente: ' + N);
end;

{ anda T segundos em trechos de 50 ms, guardando a serial }
procedure Run(T: Double);
var D: Double;
begin
  D := 0;
  while D < T - 1e-6 do begin D := D + S.Advance(0.05); Log := Log + S.MCU.TakeSerial; end;
end;

function Lit(const N: string): Boolean;
begin
  Result := S.Part[Ref(N)].Current > 0.004;
end;

procedure Open(const Dir, FN: string);
var F: TBoardFindings; I, Bad, Sw: Integer;
begin
  FreeAndNil(S);
  B.LoadFromFile(Root + Dir + '/' + FN + '.mpcb');
  F := B.Analyze; Bad := 0;
  for I := 0 to High(F) do if F[I].Level = flError then begin Inc(Bad); WriteLn('  ', F[I].Text); end;
  Check(Bad = 0, Dir + ': analise das ligacoes sem erro');
  { dois pinos livres do botao nao sao um curto }
  Sw := 0;
  for I := 0 to High(F) do
  begin
    if F[I].Level = flWarning then WriteLn('  aviso: ', Dir, ' ', F[I].Text);
    if Pos('SW1:', F[I].Text) = 1 then Inc(Sw);
  end;
  Check(Sw = 0, Dir + ': botao ligado certo nao gera aviso');
  Check(Length(MPPendingConnections(B.Doc)) = 0, Dir + ': tudo roteado');
  Check(Length(MPCheckDesign(B.Doc)) = 0, Dir + ': DRC sem erro');
end;

procedure Start(const Dir, FN: string);
var F: TBoardFindings; I, Bad: Integer;
begin
  Open(Dir, FN);
  S := TBoardSim.Create(B); S.MCU.LoadHexFile(Root + Dir + '/' + FN + '.hex'); S.Restart; Log := '';
  Check(S.Problem = '', Dir + ': pode rodar ' + S.Problem);
  S.CheckStatic; F := S.TakeWarnings; Bad := 0;
  for I := 0 to High(F) do if F[I].Level <> flInfo then begin Inc(Bad); WriteLn('  ', F[I].Text); end;
  Check(Bad = 0, Dir + ': sem corrente acima do limite');
end;

procedure NoWarnings(const Dir: string);
var F: TBoardFindings; I, Bad: Integer;
begin
  F := S.TakeWarnings; Bad := 0;
  for I := 0 to High(F) do if F[I].Level <> flInfo then begin Inc(Bad); WriteLn('  ', F[I].Text); end;
  Check(Bad = 0, Dir + ': rodou sem corrente acima do limite');
end;

procedure Router(const Dir, FN: string);
var P: TMRProject; Progs: TMRPrograms; L: TStringList; St: TMRStock; I: Integer; F: string;
begin
  P := TMRProject.Create; L := TStringList.Create; St := TMRStock.Create; Progs := nil;
  try
    P.LoadFromFile(Root + Dir + '/' + FN + '.mrouter');
    Progs := MRBuildPrograms(P, False);
    Check(Progs.Count > 0, Dir + ': gera programas');
    for I := 0 to Progs.Count - 1 do
    begin
      F := Root + Dir + '/gcode/' + FN + '_' + Progs.Item(I).Suffix + '.gcode';
      Check(FileExists(F), Dir + ': existe ' + ExtractFileName(F));
      L.LoadFromFile(F); Check(L.Text = Progs.Item(I).Lines.Text, Dir + ': G-code gravado e o do projeto');
      Check(Pos('; MakeRouter -> MultiCNC', L[0]) = 1, Dir + ': reconhecido pelo MultiCNC');
    end;
    St.Init(P.Material, 0.5);
    for I := 0 to P.ToolpathCount - 1 do St.Apply(P.Toolpaths[I].Moves, P.Tools[P.Toolpaths[I].Tool]);
    Check(St.RemovedVolume > 100, Dir + ': a simulacao corta');
    for I := 0 to P.ToolpathCount - 1 do Check(P.Toolpaths[I].Depth <= P.Material.Thickness + 0.51, Dir + ': nao passa mais de 0,5 mm da chapa');
  finally P.Free; L.Free; St.Free; Progs.Free; end;
end;

const
  OTHER: array[0..6] of array[0..1] of string = (('pic/01_sequencial_leds', 'sequencial_leds'), ('pic/02_dado_eletronico', 'dado_eletronico'),
    ('pic/03_luz_noturna', 'luz_noturna'), ('pcb/01_pisca_transistores', 'pisca_transistores'), ('pcb/02_fonte_5v', 'fonte_5v'),
    ('pcb/03_sensor_de_luz', 'sensor_de_luz'), ('pcb/04_amplificador_lm386', 'amplificador_lm386'));
var I: Integer; D: TMPDocument; R: TMPRouter; L: TStringList; F: TBoardFindings; Short: Boolean;
begin
  Root := ExpandFileName(ExtractFilePath(ParamStr(0)));
  while not DirectoryExists(Root + 'projects/samples') and (Length(Root) > 3) do Root := ExtractFilePath(ExcludeTrailingPathDelimiter(Root));
  if not DirectoryExists(Root + 'projects/samples') then Root := IncludeTrailingPathDelimiter(GetCurrentDir);
  Root := Root + 'projects/samples/';
  B := TSimBoard.Create; S := nil;
  try
    { semaforo }
    Start('arduino/01_semaforo', 'semaforo');
    Run(1); Check(Lit('D1') and not Lit('D2') and not Lit('D3') and Lit('D4') and not Lit('D5'), 'semaforo: carros no verde');
    Run(4.5); Check(Lit('D1'), 'semaforo: sem pedido continua verde');
    Put('SW1', 1); Run(0.1); Put('SW1', 0); Run(0.9);
    Check(not Lit('D1') and Lit('D2') and Lit('D4'), 'semaforo: pedido leva ao amarelo');
    Run(1.6); Check(Lit('D3') and Lit('D4') and not Lit('D5') and not Lit('D2'), 'semaforo: tudo vermelho');
    Run(1.5); Check(Lit('D3') and Lit('D5') and not Lit('D4'), 'semaforo: pedestre no verde');
    Run(7); Check(Lit('D1') and Lit('D4') and not Lit('D5'), 'semaforo: volta ao verde');
    Check((Pos('pedido registrado', Log) > 0) and (Pos('atravesse', Log) > 0), 'semaforo: serial');
    NoWarnings('semaforo');
    { dimmer }
    Start('arduino/02_dimmer_serial', 'dimmer_serial');
    Put('VR1', 0); Run(0.6); Check(S.Part[Ref('D1')].Current < 1e-4, 'dimmer: minimo apaga');
    Put('VR1', 1); Run(1.1); Check(S.Part[Ref('D1')].Current > 0.004, 'dimmer: maximo acende'); Check(Pos('V=5.00 pwm=255', Log) > 0, 'dimmer: 5 V na serial');
    Put('VR1', 0.5); Run(1.1); Check(Pos('V=2.50 pwm=6', Log) > 0, 'dimmer: metade da tensao, um quarto do PWM');
    Put('SW1', 1); Run(0.2); Put('SW1', 0); Run(0.3); Check(S.Part[Ref('D1')].Current < 1e-4, 'dimmer: o botao desliga');
    S.MCU.SendSerial('L9'); Run(0.5); Check(S.Part[Ref('D1')].Current > 0.004, 'dimmer: comando pela serial');
    NoWarnings('dimmer');
    { luz automatica }
    Start('arduino/03_luz_automatica', 'luz_automatica');
    Put('VR1', 0.5); Put('LDR1', 1); Run(1.5); Check(S.Part[Ref('D1')].Current < 1e-4, 'luz: claro, apagada');
    Put('LDR1', 0); Run(0.3); Check(S.Part[Ref('D1')].Current < 1e-4, 'luz: espera confirmar');
    Run(0.6); Check(Lit('D1') and (Pos('escureceu', Log) > 0), 'luz: escuro, acesa');
    Put('LDR1', 1); Run(1); Check((S.Part[Ref('D1')].Current < 1e-4) and (Pos('clareou', Log) > 0), 'luz: clareou, apagada');
    NoWarnings('luz');
    for I := 0 to High(OTHER) do Open(OTHER[I][0], OTHER[I][1]);
    { botao em curto de verdade continua acusado }
    Open('arduino/01_semaforo', 'semaforo');
    B.Doc.AddWire(Ref('SW1'), 0, Ref('SW1'), 2); B.Doc.ComputeNets; Short := False;
    F := B.Analyze;
    for I := 0 to High(F) do if Pos('SW1: os dois lados', F[I].Text) = 1 then Short := True;
    Check(Short, 'botao com os dois lados na mesma rede gera aviso');
    { roteador: as vias novas respeitam a folga (0,37 e 0,18 mm antes da correcao) }
    D := TMPDocument.Create;
    try
      D.LoadFromFile(Root + 'arduino/02_dimmer_serial/dimmer_serial.mpcb', @MakePCBLibrary.Find);
      MPRipUp(D); R := TMPRouter.Create(D, D.TrackWidth, D.Clearance);
      try R.RouteAll; finally R.Free; end;
      Check((Length(MPPendingConnections(D)) = 0) and (Length(MPCheckDesign(D)) = 0), 'rotear de novo com vias: DRC sem erro');
    finally D.Free; end;
    Router('router/01_numero_de_casa', 'numero_de_casa'); Router('router/02_bandeja_organizadora', 'bandeja_organizadora');
    Router('router/03_porta_chaves', 'porta_chaves'); Router('router/04_painel_do_dimmer', 'painel_do_dimmer');
    L := TStringList.Create;
    try
      for I := 0 to High(OTHER) do begin L.LoadFromFile(Root + OTHER[I][0] + '/lista_de_pecas.csv'); Check(L.Count > 4, OTHER[I][0] + ': lista de pecas'); end;
    finally L.Free; end;
  finally S.Free; B.Free; end;
  Finish('exemplos de projects/samples');
end.
