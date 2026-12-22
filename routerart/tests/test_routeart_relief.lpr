program test_routeart_relief;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, Math,
  laserart_model, laserart_geom, laserart_imaging,
  makerouter_types, makerouter_project, makerouter_cam, makerouter_sim,
  routeart_project, routeart_relief, routeart_reliefcam;

var
  Checks: Integer = 0;

procedure Check(Cond: Boolean; const Msg: string);
begin
  Inc(Checks);
  if not Cond then
  begin
    WriteLn('FAIL: ', Msg);
    Halt(1);
  end;
end;

procedure TestGradientRampAndInvert;
var
  G: TLAGray;
  Alpha: TBytes;
  HM, HMInv: TRAHeightMap;
  P: TRAReliefParams;
  X, Y: Integer;
  H, Expected, HInv: Single;
begin
  { Degrade horizontal de 0 (esquerda) a 255 (direita) -> rampa de -5 a 0 mm }
  G := NewGray(256, 20, 0);
  SetLength(Alpha, 0);
  for Y := 0 to G.H - 1 do
    for X := 0 to G.W - 1 do
      G.Data[Y * G.W + X] := X;

  P := RADefaultReliefParams(rpHeightmap);
  P.DepthMm := 5.0;
  P.CellSizeMm := 0.25;

  HM := TRAHeightMap.Create;
  HMInv := TRAHeightMap.Create;
  try
    HM.BuildFromGray(G, Alpha, 10, 20, 64, 10, 18, P);
    Check(HM.Cols = 256, 'R2: Cols = 256');
    Check(HM.Rows = 40, 'R2: Rows = 40');
    Check(HM.RowToY(HM.Rows - 1) > HM.RowToY(0), 'R2: linha de cima no Y maior');

    for X := 0 to HM.Cols - 1 do
    begin
      Expected := -(1.0 - (X / 255.0)) * 5.0;
      H := HM.HeightAt(X, 0);
      Check(Abs(H - Expected) <= 0.03, 'R2: rampa dentro de 0.03 mm');
    end;

    { Inverter espelha as alturas }
    P.Invert := True;
    HMInv.BuildFromGray(G, Alpha, 10, 20, 64, 10, 18, P);
    for X := 0 to HM.Cols - 1 do
    begin
      H := HM.HeightAt(X, 0);
      HInv := HMInv.HeightAt(X, 0);
      Check(Abs((H + HInv) + 5.0) <= 0.03, 'R2: inverter espelha alturas');
    end;
  finally
    HM.Free;
    HMInv.Free;
  end;
end;

procedure TestTopRowAndUniformAndSmoothing;
var
  G, GFlat: TLAGray;
  Alpha: TBytes;
  HM: TRAHeightMap;
  P: TRAReliefParams;
  X, Y: Integer;
  TopH, BotH, MinH, MaxH: Single;
  Raised: Boolean;
begin
  { Metade superior branca (255 -> Z=0), metade inferior preta (0 -> Z=-5) }
  G := NewGray(40, 40, 0);
  for Y := 0 to 19 do
    for X := 0 to 39 do
      G.Data[Y * 40 + X] := 255;
  SetLength(Alpha, 0);

  P := RADefaultReliefParams(rpHeightmap);
  P.DepthMm := 5.0;
  P.CellSizeMm := 0.25;

  HM := TRAHeightMap.Create;
  try
    HM.BuildFromGray(G, Alpha, 0, 0, 10, 10, 18, P);
    TopH := HM.HeightAt(20, HM.Rows - 1);
    BotH := HM.HeightAt(20, 0);
    Check(Abs(TopH - 0.0) <= 0.01, 'R2: topo da imagem (Y maior) fica alto');
    Check(Abs(BotH - (-5.0)) <= 0.01, 'R2: base da imagem (Y menor) fica funda');

    { Imagem de uma cor so nao divide por zero, inclusive com AutoLevels }
    GFlat := NewGray(32, 32, 128);
    P.AutoLevels := True;
    P.SmoothMm := 1.0;
    HM.BuildFromGray(GFlat, Alpha, 0, 0, 8, 8, 18, P);
    Check(HM.Cols > 0, 'R2: imagem uniforme nao divide por zero');

    { Suavizar nao muda profundidade maxima pedida nem cria borda fora da imagem }
    P := RADefaultReliefParams(rpHeightmap);
    P.DepthMm := 5.0;
    P.SmoothMm := 0.5;
    HM.BuildFromGray(G, Alpha, 0, 0, 10, 10, 18, P);
    MinH := 0; MaxH := -100;
    for Y := 0 to HM.Rows - 1 do
      for X := 0 to HM.Cols - 1 do
      begin
        if HM.HeightAt(X, Y) < MinH then MinH := HM.HeightAt(X, Y);
        if HM.HeightAt(X, Y) > MaxH then MaxH := HM.HeightAt(X, Y);
      end;
    Check(Abs(MinH - (-5.0)) <= 0.03, 'R2: suavizar mantem profundidade maxima pedida');
    Check(Abs(MaxH - 0.0) <= 0.03, 'R2: suavizar mantem topo sem criar degrau na borda');
    Check(Abs(HM.HeightAt(0, HM.Rows - 1) - 0.0) <= 0.03, 'R2: borda superior sem artefato');

    { Limite de espessura do material }
    P.DepthMm := 10.0;
    P.MinBaseMm := 3.0;
    Raised := False;
    try
      HM.BuildFromGray(G, Alpha, 0, 0, 10, 10, 12.0, P);
    except
      on E: Exception do
      begin
        Raised := True;
        Check((Pos('10', E.Message) > 0) and (Pos('12', E.Message) > 0),
          'R2: erro de espessura informa valores');
      end;
    end;
    Check(Raised, 'R2: profundidade + base > material gera erro');

    { Transparencia PNG conta como fundo }
    SetLength(Alpha, 40 * 40);
    for Y := 0 to 39 do
      for X := 0 to 39 do
        if X < 20 then Alpha[Y * 40 + X] := 0 else Alpha[Y * 40 + X] := 255;
    P := RADefaultReliefParams(rpHeightmap);
    P.DepthMm := 5.0;
    P.BackgroundMode := bmFlatBottom;
    HM.BuildFromGray(G, Alpha, 0, 0, 10, 10, 18, P);
    Check(Abs(HM.HeightAt(2, HM.Rows - 1) - (-5.0)) <= 0.01,
      'R2: pixel transparente vira fundo plano');
  finally
    HM.Free;
  end;
end;

procedure TestLarge4000x3000SpeedAnd4MCap;
var
  G: TLAGray;
  Alpha: TBytes;
  HM: TRAHeightMap;
  P: TRAReliefParams;
  T0, Elapsed: QWord;
  I: Integer;
begin
  G := NewGray(4000, 3000, 128);
  SetLength(Alpha, 0);
  for I := 0 to High(G.Data) do
    G.Data[I] := Byte((I * 7) and 255);

  P := RADefaultReliefParams(rpPhoto);
  P.DepthMm := 6.0;
  P.CellSizeMm := 0.25;

  HM := TRAHeightMap.Create;
  try
    T0 := GetTickCount64;
    { 600 x 500 mm a 0.25 mm -> 2400 x 2000 = 4.8M celulas -> dispara ajuste de celula e aviso }
    HM.BuildFromGray(G, Alpha, 0, 0, 600, 500, 18, P);
    Elapsed := GetTickCount64 - T0;
    Check(Elapsed <= 3000, 'R2: 4000x3000 em <= 3 s (levou ' + IntToStr(Elapsed) + ' ms)');
    Check(Int64(HM.Cols) * Int64(HM.Rows) <= RA_MAX_RELIEF_CELLS,
      'R2: respeita limite de 4 milhoes de celulas');
    Check(HM.Warning <> '', 'R2: avisa quando aumenta celula por passar de 4M');
  finally
    HM.Free;
  end;
end;

procedure CheckNoRapidBelowTop(const M: TMRMoves; const Prefix: string);
var
  I: Integer;
  HasXY: Boolean;
begin
  for I := 0 to High(M) do
  begin
    if M[I].Rapid then
    begin
      if I > 0 then
        HasXY := (Abs(M[I].X - M[I - 1].X) > 1e-6) or (Abs(M[I].Y - M[I - 1].Y) > 1e-6)
      else
        HasXY := True;
      if HasXY then
        Check(M[I].Z > 0.0, Prefix + ': G0 com XY acima do topo (Z > 0)');
    end;
  end;
end;

procedure TestReliefHemisphereAndSim;
var
  P: TRAProject;
  HM: TRAHeightMap;
  RP: TRAReliefParams;
  Opts: TRAReliefCamOptions;
  TRough, TFin: TMRToolpath;
  EstRough, EstFin: TRAReliefEstimate;
  Stock: TMRStock;
  C, R, CountCells: Integer;
  X, Y, D, Rad, RelZ, SimZ, Err, SumLeftRough, SumLeftFin: Double;
begin
  { Meia esfera de raio 20 mm em bloco 60 x 60 x 25 mm }
  HM := TRAHeightMap.Create;
  P := TRAProject.Create;
  Stock := TMRStock.Create;
  try
    HM.Cols := 120;
    HM.Rows := 120;
    HM.CellSize := 0.5;
    HM.OriginX := 0;
    HM.OriginY := 0;
    HM.WidthMm := 60;
    HM.HeightMm := 60;
    HM.DepthMm := 20;
    SetLength(HM.Data, HM.Cols * HM.Rows);
    Rad := 20.0;
    for R := 0 to HM.Rows - 1 do
    begin
      Y := HM.RowToY(R);
      for C := 0 to HM.Cols - 1 do
      begin
        X := HM.ColToX(C);
        D := Hypot(X - 30.0, Y - 30.0);
        if D < Rad then
          { meia esfera: topo em 0 (centro), desce ate -20 na borda }
          HM.Data[R * HM.Cols + C] := -(Rad - Sqrt(Max(0.0, Rad * Rad - D * D)))
        else
          HM.Data[R * HM.Cols + C] := -20.0;
      end;
    end;

    P.Cam.Material.Width := 60;
    P.Cam.Material.Height := 60;
    P.Cam.Material.Thickness := 25;
    P.Cam.Material.TravelZ := 5;
    P.Cam.Material.SafeZ := 10;
    SetLength(P.Cam.Tools, 2);
    P.Cam.Tools[0] := MRDefaultTool(tkEndMill);
    P.Cam.Tools[0].Diameter := 6.0;
    P.Cam.Tools[0].StepDown := 5.0;
    P.Cam.Tools[0].StepOver := 40.0;
    P.Cam.Tools[1] := MRDefaultTool(tkBallNose);
    P.Cam.Tools[1].Diameter := 6.0;
    P.Cam.Tools[1].StepDown := 3.0;
    P.Cam.Tools[1].StepOver := 10.0;

    TRough := TMRToolpath.Create(tpRelief);
    TRough.Name := 'Desbaste esfera';
    TRough.Tool := 0;
    TRough.Depth := 20;
    P.Cam.AddToolpath(TRough);

    Opts := RADefaultReliefCamOptions(rcmRoughing);
    EstRough := RAGenerateReliefToolpath(P.Cam, HM, TRough, Opts);
    Check(not TRough.Dirty and (Length(TRough.Moves) > 0) and (EstRough.EstimatedSeconds > 0),
      'R3: desbaste gerado e marcado Dirty=False');
    CheckNoRapidBelowTop(TRough.Moves, 'R3 desbaste');

    Stock.Init(P.Cam.Material, 0.5);
    Stock.Apply(TRough.Moves, P.Cam.Tools[0]);
    SumLeftRough := 0; CountCells := 0;
    for R := 0 to Stock.Rows - 1 do
      for C := 0 to Stock.Cols - 1 do
      begin
        RelZ := HM.HeightAt(C, R);
        SimZ := Stock.Height(C, R);
        Check(SimZ >= RelZ - (0.02 + HM.CellSize),
          'R3 desbaste: nenhum ponto abaixo do relevo alem de 0,02 + celula');
        if SimZ > RelZ then
          SumLeftRough := SumLeftRough + (SimZ - RelZ);
        Inc(CountCells);
      end;

    TFin := TMRToolpath.Create(tpRelief);
    TFin.Name := 'Acabamento esfera';
    TFin.Tool := 1;
    TFin.Depth := 20;
    P.Cam.AddToolpath(TFin);

    Opts := RADefaultReliefCamOptions(rcmFinishing);
    EstFin := RAGenerateReliefToolpath(P.Cam, HM, TFin, Opts);
    Check(not TFin.Dirty and (Length(TFin.Moves) > 0) and (EstFin.EstimatedBytes > 0),
      'R3: acabamento gerado e marcado Dirty=False');
    CheckNoRapidBelowTop(TFin.Moves, 'R3 acabamento');

    Stock.Apply(TFin.Moves, P.Cam.Tools[1]);
    SumLeftFin := 0;
    for R := 0 to Stock.Rows - 1 do
      for C := 0 to Stock.Cols - 1 do
      begin
        RelZ := HM.HeightAt(C, R);
        SimZ := Stock.Height(C, R);
        Err := RelZ - SimZ;
        Check(Err <= 0.02 + HM.CellSize,
          'R3 acabamento: nenhum ponto abaixo do relevo alem de 0,02 + celula');
        if SimZ > RelZ then
          SumLeftFin := SumLeftFin + (SimZ - RelZ);
      end;
    Check((SumLeftFin / CountCells) < (SumLeftRough / CountCells),
      'R3: depois do acabamento a sobra media e menor que a do desbaste');
  finally
    Stock.Free;
    P.Free;
    HM.Free;
  end;
  if RP.DepthMm > 0 then;
end;

procedure TestReliefVerticalWallAndSyncAndLimit;
var
  P: TRAProject;
  HM: TRAHeightMap;
  Opts: TRAReliefCamOptions;
  T: TMRToolpath;
  Stock: TMRStock;
  Sh: TLAShape;
  C, R: Integer;
  Raised: Boolean;
  Msg: string;
begin
  { Parede vertical: metade esquerda em 0 mm (topo), metade direita em -5 mm }
  HM := TRAHeightMap.Create;
  P := TRAProject.Create;
  Stock := TMRStock.Create;
  try
    HM.Cols := 80;
    HM.Rows := 40;
    HM.CellSize := 0.5;
    HM.OriginX := 10;
    HM.OriginY := 10;
    HM.WidthMm := 40;
    HM.HeightMm := 20;
    HM.DepthMm := 5;
    SetLength(HM.Data, HM.Cols * HM.Rows);
    for R := 0 to HM.Rows - 1 do
      for C := 0 to HM.Cols - 1 do
        if C < 40 then HM.Data[R * HM.Cols + C] := 0.0
        else HM.Data[R * HM.Cols + C] := -5.0;

    P.Cam.Material.Width := 60;
    P.Cam.Material.Height := 40;
    P.Cam.Material.Thickness := 18;
    P.Cam.Material.TravelZ := 5;
    SetLength(P.Cam.Tools, 1);
    P.Cam.Tools[0] := MRDefaultTool(tkBallNose);
    P.Cam.Tools[0].Diameter := 6.0;
    P.Cam.Tools[0].StepOver := 20.0;

    T := TMRToolpath.Create(tpRelief);
    T.Name := 'Relevo parede';
    T.Tool := 0;
    T.Depth := 5;
    P.Cam.AddToolpath(T);
    P.AddOp(0, T.Id);

    Opts := RADefaultReliefCamOptions(rcmFinishing);
    RAGenerateReliefToolpath(P.Cam, HM, T, Opts);

    { SyncShapes nao pode marcar tpRelief como desatualizado }
    Sh := TLAShape.Create(laserart_model.skRect);
    Sh.Layer := 0; Sh.X := 5; Sh.Y := 5; Sh.W := 10; Sh.H := 10;
    P.Drawing.Add(Sh);
    P.SyncShapes;
    Check(not T.Dirty and (Length(T.Moves) > 0),
      'R3: SyncShapes mantem tpRelief calculado (Dirty=False)');

    { Parede vertical e borda externa da imagem nao podem ser invadidas }
    Stock.Init(P.Cam.Material, 0.5);
    Stock.Apply(T.Moves, P.Cam.Tools[0]);
    for R := 0 to Stock.Rows - 1 do
      for C := 0 to Stock.Cols - 1 do
      begin
        { fora da imagem ou na metade esquerda (X < 30 mm) -> altura do relevo e 0 }
        if (Stock.Cell * (C + 0.5) < 30.0) or (Stock.Cell * (C + 0.5) > 50.0) or
           (Stock.Cell * (R + 0.5) < 10.0) or (Stock.Cell * (R + 0.5) > 30.0) then
          Check(Stock.Height(C, R) >= -(0.02 + HM.CellSize),
            'R3: parede vertical e area fora da imagem nao sao invadidas');
      end;

    { Limite de tamanho sugere passo lateral }
    Opts.MaxProgramBytes := 2048;
    Opts.StepOverPct := 10.0;
    Raised := False;
    Msg := '';
    try
      RAGenerateReliefToolpath(P.Cam, HM, T, Opts);
    except
      on E: Exception do begin Raised := True; Msg := E.Message; end;
    end;
    Check(Raised and (Pos('passo lateral', Msg) > 0),
      'R3: erro ao passar do limite sugere passo lateral');
  finally
    Stock.Free;
    P.Free;
    HM.Free;
  end;
end;

procedure TestRelief200x200Speed;
var
  P: TRAProject;
  HM: TRAHeightMap;
  Opts: TRAReliefCamOptions;
  T: TMRToolpath;
  C, R: Integer;
  T0, Elapsed: QWord;
begin
  HM := TRAHeightMap.Create;
  P := TRAProject.Create;
  try
    HM.Cols := 800;
    HM.Rows := 800;
    HM.CellSize := 0.25;
    HM.OriginX := 0;
    HM.OriginY := 0;
    HM.WidthMm := 200;
    HM.HeightMm := 200;
    HM.DepthMm := 5;
    SetLength(HM.Data, HM.Cols * HM.Rows);
    for R := 0 to HM.Rows - 1 do
      for C := 0 to HM.Cols - 1 do
        HM.Data[R * HM.Cols + C] := -2.5 * (1.0 + Sin(C * 0.05) * Cos(R * 0.05));

    P.Cam.Material.Width := 200;
    P.Cam.Material.Height := 200;
    P.Cam.Material.Thickness := 18;
    P.Cam.Material.TravelZ := 5;
    SetLength(P.Cam.Tools, 1);
    P.Cam.Tools[0] := MRDefaultTool(tkBallNose);
    P.Cam.Tools[0].Diameter := 6.0;
    P.Cam.Tools[0].StepOver := 10.0;

    T := TMRToolpath.Create(tpRelief);
    T.Name := 'Acabamento 200x200';
    T.Tool := 0;
    T.Depth := 5;
    P.Cam.AddToolpath(T);

    Opts := RADefaultReliefCamOptions(rcmFinishing);
    T0 := GetTickCount64;
    RAGenerateReliefToolpath(P.Cam, HM, T, Opts);
    Elapsed := GetTickCount64 - T0;
    Check(Elapsed <= 10000, 'R3: 200x200 mm calculado em <= 10 s (levou ' + IntToStr(Elapsed) + ' ms)');
    Check(Length(T.Moves) > 100, 'R3: 200x200 mm gerou movimentos');
  finally
    P.Free;
    HM.Free;
  end;
end;

procedure TestR6ReliefComponentsAndCombine;
var
  HM: TRAHeightMap;
  G: TLAGray;
  Alpha: TBytes;
  RP: TRAReliefParams;
  Comps: TRAReliefComponents;
  Sh: TLAShape;
  P, P2: TRAProject;
  SJson: string;
  CenterH, EdgeH, OutH: Double;
begin
  { 1. Cada perfil com altura calculada a mao (retangulo 20x20 em 10..30 x 10..30) }
  HM := TRAHeightMap.Create;
  Sh := TLAShape.Create(laserart_model.skRect);
  try
    Sh.X := 10; Sh.Y := 10; Sh.W := 20; Sh.H := 20;
    SetLength(Comps, 1);
    Comps[0].Name := 'Retangulo';
    Comps[0].Combine := rcAdd;
    Comps[0].HeightMm := 4.0;
    Comps[0].BaseMm := 1.0;
    Comps[0].AngleDeg := 45.0;
    Comps[0].Paths := ShapeWorldPaths(Sh);

    { Plano: centro e borda = Base + Height = 5.0; fora = 0 -> Z_centro = 0, Z_fora = -5 }
    Comps[0].Profile := rpFlat;
    HM.InitBlank(0, 0, 40, 40, 0.5);
    HM.ApplyComponents(Comps, 18, 3.0);
    CenterH := HM.HeightAt(40, 40); { (20.25, 20.25) }
    OutH := HM.HeightAt(4, 4);      { (2.25, 2.25) }
    Check((Abs(CenterH - 0.0) < 0.02) and (Abs(OutH - (-5.0)) < 0.02),
      'R6: perfil plano com altura exata (5 mm)');

    { Arredondado: centro = 0, meio (d=5, MaxD=10 -> t=0.5) = -5 + 1 + 4*sqrt(1-0.25) = -0.536 }
    Comps[0].Profile := rpRound;
    HM.InitBlank(0, 0, 40, 40, 0.5);
    HM.ApplyComponents(Comps, 18, 3.0);
    CenterH := HM.HeightAt(40, 40);
    EdgeH := HM.HeightAt(30, 40); { X=15.25 -> d=5.25 }
    Check((Abs(CenterH - 0.0) < 0.05) and (EdgeH < -0.2) and (EdgeH > -4.0),
      'R6: perfil arredondado sobe da base ate o centro');

    { Chanfrado: a 45 deg, d=2.25 -> Base 1 + min(4, 2.25) = 3.25 -> Z = 3.25 - 5.0 = -1.75 }
    Comps[0].Profile := rpBevel;
    HM.InitBlank(0, 0, 40, 40, 0.5);
    HM.ApplyComponents(Comps, 18, 3.0);
    EdgeH := HM.HeightAt(24, 40); { X=12.25 -> d=2.25 }
    Check(Abs(EdgeH - (-1.75)) < 0.05, 'R6: perfil chanfrado a 45 graus na altura calculada');

    { 2. As quatro combinacoes sobre uma foto (degrade 0..255 -> 0..-4 mm) }
    G := NewGray(40, 40, 128);
    SetLength(Alpha, 0);
    RP := RADefaultReliefParams(rpHeightmap);
    RP.DepthMm := 4.0; RP.CellSizeMm := 1.0;

    { Somar (+2 mm no centro, fundo = 2 mm abaixo do pico) }
    Comps[0].Profile := rpFlat; Comps[0].BaseMm := 0; Comps[0].HeightMm := 2.0; Comps[0].Combine := rcAdd;
    HM.BuildFromGray(G, Alpha, 0, 0, 40, 40, 18, RP);
    HM.ApplyComponents(Comps, 18, 3.0);
    Check(Abs(HM.HeightAt(20, 20) - 0.0) < 0.05, 'R6: combinacao somar');
    Check(Abs(HM.HeightAt(2, 2) - (-2.0)) < 0.05, 'R6: combinacao somar mantem fundo relativo');

    { Subtrair (-2 mm no centro) }
    Comps[0].Combine := rcSub;
    HM.BuildFromGray(G, Alpha, 0, 0, 40, 40, 18, RP);
    HM.ApplyComponents(Comps, 18, 3.0);
    Check(Abs(HM.HeightAt(20, 20) - (-2.0)) < 0.05, 'R6: combinacao subtrair');

    { Mais alto (Max: foto=2, comp=3 -> 3 fora=2 -> Z_centro=0, Z_fora=-1) }
    Comps[0].HeightMm := 3.0; Comps[0].Combine := rcMax;
    HM.BuildFromGray(G, Alpha, 0, 0, 40, 40, 18, RP);
    HM.ApplyComponents(Comps, 18, 3.0);
    Check((Abs(HM.HeightAt(20, 20) - 0.0) < 0.05) and (Abs(HM.HeightAt(2, 2) - (-1.0)) < 0.05),
      'R6: combinacao mais alto');

    { Mais baixo (Min: foto=2, comp=1 -> 1 no centro, fora=0 -> Z_fora=0, Z_centro=-1? Nao, fora CompH=0!) }
    Comps[0].HeightMm := 1.0; Comps[0].Combine := rcMin;
    HM.BuildFromGray(G, Alpha, 0, 0, 40, 40, 18, RP);
    HM.ApplyComponents(Comps, 18, 3.0);
    Check(Abs(HM.HeightAt(20, 20) - (-1.0)) < 0.05, 'R6: combinacao mais baixo');
  finally
    Sh.Free;
    HM.Free;
  end;

  { 3. Reabertura do .rart preserva componentes }
  P := TRAProject.Create;
  P2 := TRAProject.Create;
  try
    SetLength(P.ReliefComps, 1);
    P.ReliefComps[0].Name := 'TextoRelevo';
    P.ReliefComps[0].Profile := rpBevel;
    P.ReliefComps[0].Combine := rcAdd;
    P.ReliefComps[0].HeightMm := 2.5;
    P.ReliefComps[0].BaseMm := 0.5;
    P.ReliefComps[0].AngleDeg := 45.0;
    SJson := P.ToJSON;
    P2.FromJSON(SJson);
    Check((Length(P2.ReliefComps) = 1) and
          (P2.ReliefComps[0].Name = 'TextoRelevo') and
          (P2.ReliefComps[0].Profile = rpBevel) and
          (Abs(P2.ReliefComps[0].HeightMm - 2.5) < 1e-6),
      'R6: reabertura .rart preserva componentes de relevo');
  finally
    P2.Free;
    P.Free;
  end;
end;

begin
  TestGradientRampAndInvert;
  TestTopRowAndUniformAndSmoothing;
  TestLarge4000x3000SpeedAnd4MCap;
  TestReliefHemisphereAndSim;
  TestReliefVerticalWallAndSyncAndLimit;
  TestRelief200x200Speed;
  TestR6ReliefComponentsAndCombine;
  WriteLn('RouterArt relief: OK checks=', Checks);
end.
