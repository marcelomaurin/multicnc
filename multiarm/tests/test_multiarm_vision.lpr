program test_multiarm_vision;

{ Testes ponta a ponta dos exemplos de visao (multiarm/samples/visao/*.mpas)
  com mesa sintetica dinamica em que a garra pega e solta objetos. }

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Classes, SysUtils, Math,
  airobot_model, airobot_driver, airobot_fakedriver, airobot_objects,
  multiarm_catalog, multiarm_pascal, multiarm_vision;

type
  TSynObj = record
    Name: string;
    X, Y, Z: Double;
    HalfWpx, HalfHpx: Integer;
    R, G, B: Byte;
    Held: Boolean;
    Stuck: Boolean;
    Touching: Boolean;
  end;

  TSynTable = class
  public
    Objs: array of TSynObj;
    HeldIdx: Integer;
    procedure Clear;
    function AddObj(const AName: string; AX, AY, AZ: Double;
      AHalfWpx, AHalfHpx: Integer; AR, AG, AB: Byte;
      AStuck: Boolean = False; ATouching: Boolean = False): Integer;
    procedure OnGrip(const ATCP: TAIRobotVec3; AGripPct: Double);
    procedure DoLog(const S: string);
  end;

  TSynDriver = class(TAIRobotFakeDriver)
  private
    FTable: TSynTable;
  protected
    function DoSendMoveJoints(const ACommand: TAIRobotCommandInfo;
      out AError: string): Boolean; override;
    function DoSendGripper(const ACommand: TAIRobotCommandInfo;
      out AError: string): Boolean; override;
  public
    { caminho feito com um objeto na garra }
    HeldPoses: array of TAIRobotJointValues;
    property Table: TSynTable read FTable write FTable;
  end;

  TSynCamera = class(TMACameraSource)
  private
    FTable: TSynTable;
    FEmptyImg, FFrameImg: TAIVisionImage;
    FOpen, FLost: Boolean;
    FGrabCount, FLoseAfterGrabs: Integer;
  public
    constructor Create(ATable: TSynTable; AEmptyImg: TAIVisionImage);
    destructor Destroy; override;
    function Open: Boolean; override;
    procedure Close; override;
    function Grab: Boolean; override;
    function IsOpen: Boolean; override;
    function IsSimulated: Boolean; override;
    function State: TMACameraSourceState; override;
    function FrameAgeMs: QWord; override;
    function Width: Integer; override;
    function Height: Integer; override;
    function HasDepth: Boolean; override;
    function LastError: string; override;
    function ReadFrame(var AImage: TAIVisionImage;
      out ADepth: TAIDepthMap): Boolean; override;
    property SignalLost: Boolean read FLost write FLost;
    property LoseAfterGrabs: Integer read FLoseAfterGrabs write FLoseAfterGrabs;
    property GrabCount: Integer read FGrabCount;
  end;

var
  Checks, Failures: Integer;
  LogLines: TStringList;
  Drops: Integer; { objetos soltos fora da altura da mesa }

procedure Check(ACond: Boolean; const AMsg: string);
begin
  Inc(Checks);
  if not ACond then
  begin
    Inc(Failures);
    WriteLn('FALHA: ', AMsg);
    if LogLines.Count > 0 then
      WriteLn('  log: ', LogLines.CommaText);
  end;
end;

procedure TSynTable.DoLog(const S: string);
begin
  LogLines.Add(S);
end;

function Poly2D(const P: array of Double): TAIPolygon2D;
var I, N: Integer;
begin
  N := Length(P) div 2;
  SetLength(Result, N);
  for I := 0 to N - 1 do
  begin
    Result[I].X := P[I * 2];
    Result[I].Y := P[I * 2 + 1];
  end;
end;

procedure PaintRect(Img: TAIVisionImage; X0, Y0, X1, Y1: Integer; R, G, B: Byte);
var PX, PY: Integer;
begin
  X0 := Max(0, X0); Y0 := Max(0, Y0);
  X1 := Min(Img.Width - 1, X1); Y1 := Min(Img.Height - 1, Y1);
  for PY := Y0 to Y1 do
    for PX := X0 to X1 do
      Img.SetPixel(PX, PY, R, G, B);
end;

procedure RobotToPx(AX, AY: Double; out PX, PY: Integer);
begin
  { Calibracao: (100,100)->(100,-120), (500,400)->(300,120) }
  PX := Round(100 + (AX - 100) * 2.0);
  PY := Round(100 + (AY + 120) * 1.25);
end;

{ TSynTable }

procedure TSynTable.Clear;
begin
  SetLength(Objs, 0);
  HeldIdx := -1;
end;

function TSynTable.AddObj(const AName: string; AX, AY, AZ: Double;
  AHalfWpx, AHalfHpx: Integer; AR, AG, AB: Byte;
  AStuck: Boolean; ATouching: Boolean): Integer;
begin
  Result := Length(Objs);
  SetLength(Objs, Result + 1);
  Objs[Result].Name := AName;
  Objs[Result].X := AX;
  Objs[Result].Y := AY;
  Objs[Result].Z := AZ;
  Objs[Result].HalfWpx := AHalfWpx;
  Objs[Result].HalfHpx := AHalfHpx;
  Objs[Result].R := AR;
  Objs[Result].G := AG;
  Objs[Result].B := AB;
  Objs[Result].Held := False;
  Objs[Result].Stuck := AStuck;
  Objs[Result].Touching := ATouching;
end;

procedure TSynTable.OnGrip(const ATCP: TAIRobotVec3; AGripPct: Double);
var
  I, BestIdx: Integer;
  D, BestD: Double;
begin
  if (AGripPct >= 80) and (HeldIdx < 0) then
  begin
    BestIdx := -1;
    BestD := 8.0; { a pinca precisa estar no objeto, tambem na altura }
    for I := 0 to High(Objs) do
    begin
      if Objs[I].Held or Objs[I].Stuck then System.Continue;
      D := Hypot(Objs[I].X - ATCP.X, Objs[I].Y - ATCP.Y) + Abs(Objs[I].Z / 2 - ATCP.Z);
      if D < BestD then
      begin
        BestD := D;
        BestIdx := I;
      end;
    end;
    if BestIdx >= 0 then
    begin
      Objs[BestIdx].Held := True;
      HeldIdx := BestIdx;
    end;
  end
  else if (AGripPct <= 15) and (HeldIdx >= 0) then
  begin
    if Abs(ATCP.Z - Objs[HeldIdx].Z / 2) > 5 then Inc(Drops);
    Objs[HeldIdx].Held := False;
    Objs[HeldIdx].X := ATCP.X;
    Objs[HeldIdx].Y := ATCP.Y;
    HeldIdx := -1;
  end;
end;

{ TSynDriver }

function TSynDriver.DoSendMoveJoints(const ACommand: TAIRobotCommandInfo;
  out AError: string): Boolean;
begin
  if (FTable <> nil) and (FTable.HeldIdx >= 0) then
  begin
    SetLength(HeldPoses, Length(HeldPoses) + 1);
    HeldPoses[High(HeldPoses)] := Copy(ACommand.Target);
  end;
  Result := inherited DoSendMoveJoints(ACommand, AError);
end;

function TSynDriver.DoSendGripper(const ACommand: TAIRobotCommandInfo;
  out AError: string): Boolean;
var
  TCP: TAIRobotVec3;
  Pct, Span: Double;
begin
  Result := inherited DoSendGripper(ACommand, AError);
  if Result and (FTable <> nil) and (Model <> nil) then
  begin
    TCP := Model.ForwardKinematics(JointPositions).P;
    Span := Model.Gripper.MaxValue - Model.Gripper.MinValue;
    if Span > 1e-6 then
      Pct := (Model.Gripper.MaxValue - ACommand.GripperValue) / Span * 100.0
    else
      Pct := ACommand.GripperValue;
    FTable.OnGrip(TCP, Pct);
  end;
end;

{ TSynCamera }

constructor TSynCamera.Create(ATable: TSynTable; AEmptyImg: TAIVisionImage);
begin
  inherited Create;
  FTable := ATable;
  FEmptyImg := AEmptyImg;
  FFrameImg := TAIVisionImage.Create(AEmptyImg.Width, AEmptyImg.Height);
  FOpen := False;
  FLost := False;
  FGrabCount := 0;
  FLoseAfterGrabs := 0;
end;

destructor TSynCamera.Destroy;
begin
  FFrameImg.Free;
  inherited Destroy;
end;

function TSynCamera.Open: Boolean;
begin
  FOpen := True;
  Result := True;
end;

procedure TSynCamera.Close;
begin
  FOpen := False;
end;

function TSynCamera.Grab: Boolean;
var
  I, PX, PY: Integer;
  O: TSynObj;
begin
  if not FOpen then Exit(False);
  Inc(FGrabCount);
  if (FLoseAfterGrabs > 0) and (FGrabCount >= FLoseAfterGrabs) then
    FLost := True;
  if FLost then Exit(False);
  FFrameImg.Assign(FEmptyImg);
  for I := 0 to High(FTable.Objs) do
  begin
    O := FTable.Objs[I];
    if O.Held then System.Continue;
    RobotToPx(O.X, O.Y, PX, PY);
    PaintRect(FFrameImg, PX - O.HalfWpx, PY - O.HalfHpx,
      PX + O.HalfWpx, PY + O.HalfHpx, O.R, O.G, O.B);
    if O.Touching then
      PaintRect(FFrameImg, PX + O.HalfWpx + 1, PY - O.HalfHpx + 5,
        PX + O.HalfWpx * 3 + 1, PY + O.HalfHpx + 9, 230, 70, 50);
  end;
  Result := True;
end;

function TSynCamera.IsOpen: Boolean; begin Result := FOpen; end;
function TSynCamera.IsSimulated: Boolean; begin Result := True; end;
function TSynCamera.State: TMACameraSourceState;
begin
  if FLost then Result := mcsNoSignal else Result := mcsSimulated;
end;
function TSynCamera.FrameAgeMs: QWord; begin Result := 0; end;
function TSynCamera.Width: Integer; begin Result := FEmptyImg.Width; end;
function TSynCamera.Height: Integer; begin Result := FEmptyImg.Height; end;
function TSynCamera.HasDepth: Boolean; begin Result := False; end;
function TSynCamera.LastError: string;
begin
  if FLost then Result := 'Camera sem sinal' else Result := '';
end;

function TSynCamera.ReadFrame(var AImage: TAIVisionImage;
  out ADepth: TAIDepthMap): Boolean;
begin
  if FLost then Exit(False);
  AImage.Assign(FFrameImg);
  ADepth := nil;
  Result := True;
end;

procedure RunVisionSamplesTests;
var
  Table: TSynTable;
  Drv: TSynDriver;
  Pas: TMAPascal;
  Store: TMAVisionStore;
  CamEntry: TMACameraEntry;
  Cam: TSynCamera;
  EmptyImg, TeachImg: TAIVisionImage;
  EmptyDepth, TeachDepth: TAIDepthMap;
  Det: TAIDetectedObjects;
  M: TAIRobotModel;
  SampleDir, Err, SrcText, BenchFile: string;
  BenchJ: TAIRobotJointDef;
  SL: TStringList;
  X, Y, I, J, PX, PY, InSaida: Integer;
  D: Double;
  RunOk: Boolean;
  SaidaPoly, CaixaAPoly, CaixaBPoly, EntradaPoly: TAIPolygon2D;

  procedure ResetDriver;
  begin
    if Drv.State <> rdsDisconnected then Drv.Disconnect;
    Check(Drv.Connect, 'drv connect');
    Check(Drv.Enable, 'drv enable');
    LogLines.Clear;
    Store.ClearRuntimeSlots('');
    Cam.SignalLost := False;
    Cam.LoseAfterGrabs := 0;
  end;

  procedure TeachModel(const AObjName: string; AHalfWpx, AHalfHpx: Integer;
    AR, AG, AB: Byte);
  begin
    TeachImg.Assign(EmptyImg);
    RobotToPx(160, -60, PX, PY);
    PaintRect(TeachImg, PX - AHalfWpx, PY - AHalfHpx,
      PX + AHalfWpx, PY + AHalfHpx, AR, AG, AB);
    Check(Store.Detector.Detect(TeachImg, TeachDepth, CamEntry.Calibration,
      EntradaPoly, 20, Store.Catalog, Det, Err), 'detect teach ' + AObjName + ': ' + Err);
    Check(Length(Det) = 1, '1 objeto ao ensinar ' + AObjName);
    Store.Catalog.Teach(AObjName, Det[0]);
  end;

  function LoadSample(const AFileName: string): string;
  var P: string;
  begin
    P := SampleDir + AFileName;
    Check(FileExists(P), 'arquivo existe: ' + P);
    SL.LoadFromFile(P);
    Result := SL.Text;
  end;

  function RunCode(const ASrc: string): Boolean;
  begin
    Result := Pas.Run(ASrc);
  end;

  { 05: tampa azul entre outras; ADir = para que lado a esteira anda }
  procedure CheckCap(const ASrc: string; AX, AY, ARedX, ARedY: Double; ADir: Integer);
  var K, N, Waves, Side: Integer; B: Double; TenCm: Boolean;
  begin
    Table.Clear;
    Table.AddObj('vermelha', ARedX, ARedY, 14, 30, 19, 210, 40, 40);
    Table.AddObj('tampa_azul', AX, AY, 14, 30, 19, 30, 70, 220);
    ResetDriver;
    SetLength(Drv.HeldPoses, 0);
    Drops := 0;
    RunOk := RunCode(ASrc);
    Check(RunOk, Format('05 rodou (%.0f, %.0f): %s', [AX, AY, Pas.Message]));
    Check(LogLines.IndexOf('Tchau!') >= 0, '05 deu tchau');
    Check((Table.HeldIdx < 0) and (Drops = 0), '05 soltou na altura da mesa');
    Check(Hypot(Table.Objs[1].X - AX, Table.Objs[1].Y - AY - 100 * ADir) < 6,
      Format('05 tampa andou 10 cm do mesmo lado: %.1f, %.1f', [Table.Objs[1].X, Table.Objs[1].Y]));
    Check((Table.Objs[0].X = ARedX) and (Table.Objs[0].Y = ARedY), '05 nao mexeu na tampa vermelha');
    { tchau: base de um lado para o outro, com a tampa na garra e o braco no alto }
    Waves := 0; Side := 0; TenCm := False;
    for K := 0 to High(Drv.HeldPoses) do
    begin
      if (K > 0) and (Abs(Drv.HeldPoses[K][0] - Drv.HeldPoses[K - 1][0] - 100 * ADir) < 0.01) then
      begin
        TenCm := True;
        for N := 1 to 3 do
          if Abs(Drv.HeldPoses[K][N] - Drv.HeldPoses[K - 1][N]) > 0.01 then TenCm := False;
      end;
      B := Drv.HeldPoses[K][1];
      if (Drv.HeldPoses[K][2] = 60) and (Abs(B) = 25) and (Sign(B) <> Side) then
      begin
        Check(M.ForwardKinematics(Drv.HeldPoses[K]).P.Z > 120, '05 acena no alto');
        Inc(Waves); Side := Sign(B);
      end;
    end;
    Check(Waves = 6, Format('05 tres acenos: %d', [Waves]));
    Check(TenCm, '05 esteira andou 10 cm com a tampa na garra');
  end;

begin
  SampleDir := ExtractFilePath(ParamStr(0)) + '..' + PathDelim + 'samples' +
    PathDelim + 'visao' + PathDelim;
  Table := TSynTable.Create;
  Drv := TSynDriver.Create(nil);
  Drv.Table := Table;
  Drv.TimeScale := 50.0;
  Drv.AckDelayMs := 0;
  M := TAIRobotModel.Create;
  BuildCatalogModel(CatalogIndexOf('doctor.robo01'), M);
  Check(Drv.SetModel(M), 'modelo doctor.robo01');
  Pas := TMAPascal.Create(Drv);
  Pas.SequentialJoints := True;
  Pas.MaxRunMs := 20000;
  Pas.OnLog := @Table.DoLog;
  Store := TMAVisionStore.Create;
  EmptyImg := TAIVisionImage.Create(640, 480);
  TeachImg := TAIVisionImage.Create(640, 480);
  EmptyDepth := nil; TeachDepth := nil;
  SL := TStringList.Create;
  for Y := 0 to 479 do
    for X := 0 to 639 do
      EmptyImg.SetPixel(X, Y, 40, 40, 40);
  Cam := TSynCamera.Create(Table, EmptyImg);
  try
    CamEntry := Store.AddOrUpdateCamera('mesa', mckFake, 0, '');
    CamEntry.Calibration.Clear;
    CamEntry.Calibration.AddPoint(100, 100, 100, -120);
    CamEntry.Calibration.AddPoint(500, 100, 300, -120);
    CamEntry.Calibration.AddPoint(500, 400, 300, 120);
    CamEntry.Calibration.AddPoint(100, 400, 100, 120);
    Check(CamEntry.Calibration.Solve(640, 480, Err), 'calibracao 4 pontos: ' + Err);
    CamEntry.EmptyImage.Assign(EmptyImg);
    CamEntry.HasEmptyTable := True;
    Store.Detector.SetEmptyTable(EmptyImg, EmptyDepth);

    EntradaPoly := Poly2D([120, -100, 200, -100, 200, -20, 120, -20]);
    SaidaPoly := Poly2D([120, 20, 200, 20, 200, 100, 120, 100]);
    CaixaAPoly := Poly2D([120, 20, 160, 20, 160, 100, 120, 100]);
    CaixaBPoly := Poly2D([165, 20, 225, 20, 225, 100, 165, 100]);
    Check(Store.DefineArea('entrada', EntradaPoly, Err), 'area entrada');
    Check(Store.DefineArea('saida', SaidaPoly, Err), 'area saida');
    Check(Store.DefineArea('caixa_a', CaixaAPoly, Err), 'area caixa_a');
    Check(Store.DefineArea('caixa_b', CaixaBPoly, Err), 'area caixa_b');

    { Ensina objetos com tamanhos e cores distintos }
    TeachModel('peca', 15, 10, 40, 100, 230);
    TeachModel('parafuso', 12, 8, 60, 210, 80);
    TeachModel('porca', 24, 14, 230, 70, 50);

    Store.SetCameraOverride('mesa', Cam);
    Pas.VisionStore := Store;

    { 1. 01_testar_deteccao.mpas }
    Table.Clear;
    Table.AddObj('peca', 145, -75, 20, 15, 10, 40, 100, 230);
    Table.AddObj('peca', 175, -45, 20, 15, 10, 40, 100, 230);
    ResetDriver;
    I := Drv.Transmissions;
    RunOk := RunCode(LoadSample('01_testar_deteccao.mpas'));
    Check(RunOk, '01_testar_deteccao rodou: ' + Pas.Message);
    Check(LogLines.IndexOf('Encontrados: 2') >= 0, '01 detectou 2 objetos');
    Check(Drv.Transmissions = I, '01 nao moveu o braco');

    { 2. 02_mover_um_objeto.mpas }
    Table.Clear;
    Table.AddObj('peca', 160, -60, 20, 15, 10, 40, 100, 230);
    ResetDriver;
    RunOk := RunCode(LoadSample('02_mover_um_objeto.mpas'));
    Check(RunOk, '02_mover_um_objeto rodou: ' + Pas.Message);
    Check(not PointInPolygon2D(Table.Objs[0].X, Table.Objs[0].Y, EntradaPoly),
      '02 objeto saiu da entrada');
    Check(PointInPolygon2D(Table.Objs[0].X, Table.Objs[0].Y, SaidaPoly),
      '02 objeto chegou na saida');

    { 3. 03_esvaziar_area.mpas: 5 objetos da entrada para a saida sem sobrepor }
    Table.Clear;
    Table.AddObj('peca', 135, -85, 20, 14, 9, 40, 100, 230);
    Table.AddObj('peca', 185, -85, 20, 14, 9, 40, 100, 230);
    Table.AddObj('peca', 135, -35, 20, 14, 9, 40, 100, 230);
    Table.AddObj('peca', 185, -35, 20, 14, 9, 40, 100, 230);
    Table.AddObj('peca', 160, -60, 20, 14, 9, 40, 100, 230);
    ResetDriver;
    RunOk := RunCode(LoadSample('03_esvaziar_area.mpas'));
    Check(RunOk, '03_esvaziar_area (5 objetos) rodou: ' + Pas.Message);
    Check(LogLines.IndexOf('Objetos transferidos: 5') >= 0,
      '03 transferiu 5 objetos');
    Check(Drops = 0, '03 soltou objeto fora da mesa');
    InSaida := 0;
    for I := 0 to 4 do
      if PointInPolygon2D(Table.Objs[I].X, Table.Objs[I].Y, SaidaPoly) and
         (not PointInPolygon2D(Table.Objs[I].X, Table.Objs[I].Y, EntradaPoly)) then
        Inc(InSaida);
    Check(InSaida = 5, Format('todos os 5 objetos na saida (%d)', [InSaida]));
    for I := 0 to 3 do
      for J := I + 1 to 4 do
      begin
        { cada peca tem 14 x 14,4 mm e o exemplo pede 10 mm de folga }
        D := Max(Abs(Table.Objs[I].X - Table.Objs[J].X) - 14,
          Abs(Table.Objs[I].Y - Table.Objs[J].Y) - 14.4);
        Check(D >= 5.0, Format('03 sem sobreposicao (%d-%d folga=%.1f)', [I, J, D]));
      end;

    { 4. 04_separar_por_tipo.mpas }
    Table.Clear;
    Table.AddObj('parafuso', 145, -75, 20, 12, 8, 60, 210, 80);
    Table.AddObj('porca', 175, -45, 20, 24, 14, 230, 70, 50);
    ResetDriver;
    RunOk := RunCode(LoadSample('04_separar_por_tipo.mpas'));
    Check(RunOk, '04_separar_por_tipo rodou: ' + Pas.Message);
    Check(PointInPolygon2D(Table.Objs[0].X, Table.Objs[0].Y, CaixaAPoly),
      '04 parafuso foi para caixa_a');
    Check(PointInPolygon2D(Table.Objs[1].X, Table.Objs[1].Y, CaixaBPoly),
      '04 porca foi para caixa_b');

    { 5. Caso de contorno: objeto fora do alcance (ignorado) + objeto valido movido }
    Table.Clear;
    Table.AddObj('peca', 290, -60, 20, 14, 9, 40, 100, 230); { fora do alcance }
    Table.AddObj('peca', 160, -60, 20, 14, 9, 40, 100, 230); { dentro do alcance }
    SrcText := StringReplace(LoadSample('03_esvaziar_area.mpas'),
      '[120, -100, 200, -100, 200, -20, 120, -20]',
      '[120, -100, 310, -100, 310, -20, 120, -20]', []);
    ResetDriver;
    RunOk := RunCode(SrcText);
    Check(RunOk, 'fora do alcance ignorado e valido movido: ' + Pas.Message);
    Check(LogLines.IndexOf('Objetos transferidos: 1') >= 0,
      'fora do alcance: 1 transferido e 1 ignorado');
    Check(PointInPolygon2D(Table.Objs[1].X, Table.Objs[1].Y, SaidaPoly),
      'fora do alcance: objeto valido chegou na saida');

    { 5b. Alcanca a 80 mm, mas nao embaixo: ignora este e leva o outro }
    Table.Clear;
    Table.AddObj('peca', 250, -31, 20, 14, 9, 40, 100, 230);
    Table.AddObj('peca', 160, -60, 20, 14, 9, 40, 100, 230);
    ResetDriver;
    RunOk := RunCode(SrcText);
    Check(RunOk, 'descida recusada nao para o programa: ' + Pas.Message);
    Check(PointInPolygon2D(Table.Objs[1].X, Table.Objs[1].Y, SaidaPoly),
      'descida recusada: o outro objeto chegou na saida');

    { 6. Caso de contorno: objetos encostados (Duvidoso -> ignorado) + 1 normal }
    Table.Clear;
    Table.AddObj('peca', 140, -80, 20, 14, 9, 40, 100, 230, False, True); { encostados }
    Table.AddObj('peca', 175, -40, 20, 14, 9, 40, 100, 230);
    ResetDriver;
    RunOk := RunCode(LoadSample('03_esvaziar_area.mpas'));
    Check(RunOk, 'objetos encostados ignorados sem erro: ' + Pas.Message);
    Check(LogLines.IndexOf('Objetos transferidos: 1') >= 0,
      'encostados: objeto isolado transferido');

    { 7. Caso de contorno: saida cheia }
    Table.Clear;
    Table.AddObj('peca', 160, -60, 20, 14, 9, 40, 100, 230);
    ResetDriver;
    SrcText := LoadSample('03_esvaziar_area.mpas');
    SrcText := StringReplace(SrcText,
      '[120, 20, 200, 20, 200, 100, 120, 100]',
      '[120, 20, 130, 20, 130, 30, 120, 30]', []); { saida menor que o objeto }
    RunOk := RunCode(SrcText);
    Check(not RunOk, 'saida cheia falha de forma limpa');
    Check(Pos('Area de saida cheia', Pas.Message) > 0,
      'saida cheia mensagem: ' + Pas.Message);

    { 8. Caso de contorno: objeto que nao saiu do lugar (Stuck -> interrompe sem laco infinito) }
    Table.Clear;
    Table.AddObj('peca', 160, -60, 20, 14, 9, 40, 100, 230, True);
    ResetDriver;
    RunOk := RunCode(LoadSample('03_esvaziar_area.mpas'));
    Check(not RunOk, 'objeto preso interrompe sem laco infinito');
    Check(Pos('nao saiu do lugar', Pas.Message) > 0, 'objeto preso mensagem: ' + Pas.Message);
    Check(LogLines.IndexOf('Objetos transferidos: 0') >= 0, 'objeto preso nao conta como transferido');

    { 9. Caso de contorno: camera perdida no meio }
    Table.Clear;
    Table.AddObj('peca', 140, -80, 20, 14, 9, 40, 100, 230);
    Table.AddObj('peca', 180, -40, 20, 14, 9, 40, 100, 230);
    ResetDriver;
    Cam.LoseAfterGrabs := 2; { falha na segunda captura }
    RunOk := RunCode(LoadSample('03_esvaziar_area.mpas'));
    Check(not RunOk, 'camera perdida no meio interrompe');
    Check(Pos('Camera sem imagem', Pas.Message) > 0,
      'camera perdida mensagem: ' + Pas.Message);

    { 10. 05_tampa_azul_tchau.mpas }
    TeachModel('tampa_vermelha', 30, 19, 210, 40, 40);
    TeachModel('tampa_azul', 30, 19, 30, 70, 220);
    SrcText := LoadSample('05_tampa_azul_tchau.mpas');
    CheckCap(SrcText, 160, -60, 215, 60, 1);
    CheckCap(SrcText, 190, -20, 140, 0, 1);
    { o lugar da frente esta ocupado: vai para o outro }
    CheckCap(SrcText, 180, 10, 185, 105, -1);
    Table.Clear;
    Table.AddObj('vermelha', 170, 90, 14, 30, 19, 210, 40, 40);
    Table.AddObj('vermelha', 170, -100, 14, 30, 19, 210, 40, 40);
    Table.AddObj('tampa_azul', 170, 0, 14, 30, 19, 30, 70, 220);
    ResetDriver;
    SetLength(Drv.HeldPoses, 0);
    Check(not RunCode(SrcText) and (Pos('lugar livre', Pas.Message) > 0) and (Length(Drv.HeldPoses) = 0),
      '05 sem lugar livre nem pega a tampa: ' + Pas.Message);
    Table.Clear;
    Table.AddObj('vermelha', 160, -60, 14, 30, 19, 210, 40, 40);
    ResetDriver;
    Check(not RunCode(SrcText) and (Pos('Nao achei a tampa azul', Pas.Message) > 0),
      '05 sem tampa azul para e avisa: ' + Pas.Message);
    Table.Clear;
    Table.AddObj('tampa_azul', 160, -60, 14, 30, 19, 30, 70, 220, True);
    ResetDriver;
    Check(not RunCode(SrcText) and (Pos('nao ficou no lugar', Pas.Message) > 0),
      '05 tampa que escapou da garra nao conta como sucesso: ' + Pas.Message);

    { 11. a mesma tarefa com o braco curto da bancada (ombro a 85 mm da mesa, 70 e 92 mm) }
    BenchFile := SampleDir + '..' + PathDelim + 'perfis' + PathDelim + 'doctor_bancada.json';
    Drv.Disconnect;
    Check(M.LoadFromFile(BenchFile, Err) and Drv.SetModel(M), 'perfil da bancada: ' + Err);
    Check(SameValue(M.Joints[1].Offset.Z, 85) and SameValue(M.Joints[3].Offset.X, 70) and SameValue(M.TcpOffset.X, 92) and
      (M.AllowedMode = ramPhysicalAllowed), 'perfil da bancada tem as medidas do usuario');
    CheckCap(SrcText, 120, -40, 190, 60, 1);
    CheckCap(SrcText, 122, 50, 122, 130, -1);
    { base apoiada direto na mesa: ombro a 50 mm }
    Drv.Disconnect;
    BenchJ := M.Joints[1]; BenchJ.Offset.Z := 50; M.Joints[1] := BenchJ;
    Check(Drv.SetModel(M), 'bancada com o ombro a 50 mm');
    CheckCap(SrcText, 125, -40, 200, 60, 1);
    CheckCap(SrcText, 145, 0, 145, 80, -1);
    Table.Clear;
    Table.AddObj('tampa_azul', 175, -40, 14, 30, 19, 30, 70, 220);
    ResetDriver;
    SetLength(Drv.HeldPoses, 0);
    Check(not RunCode(SrcText) and (Pos('nao alcanca', Pas.Message) > 0) and (Length(Drv.HeldPoses) = 0),
      '05 tampa longe demais: avisa e nao tenta: ' + Pas.Message);
  finally
    SL.Free;
    EmptyImg.Free;
    TeachImg.Free;
    Store.Free;
    Cam.Free;
    Pas.Free;
    Drv.Free;
    M.Free;
    Table.Free;
  end;
end;

begin
  Checks := 0;
  Failures := 0;
  LogLines := TStringList.Create;
  try
    RunVisionSamplesTests;
  finally
    LogLines.Free;
  end;
  if Failures > 0 then
  begin
    WriteLn(Format('MultiArm Vision: %d falha(s) em %d verificacoes', [Failures, Checks]));
    Halt(1);
  end;
  WriteLn(Format('MultiArm Vision: OK checks=%d', [Checks]));
end.
