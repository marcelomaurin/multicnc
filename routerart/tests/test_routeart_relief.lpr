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
    Check(Raised and (Pos('passo lateral', Msg) > 0) and
      (Pos('Invalid', Msg) = 0) and (Pos('%s', Msg) = 0),
      'R3: erro ao passar do limite sugere passo lateral: ' + Msg);
    Check(T.Dirty, 'R3: calculo recusado deixa o percurso desatualizado');

    { o passo sugerido pelo erro tem de caber }
    Opts.MaxProgramBytes := 12 * 1024;
    Raised := False;
    try
      RAGenerateReliefToolpath(P.Cam, HM, T, Opts);
    except
      on E: Exception do begin Raised := True; Msg := E.Message; end;
    end;
    Check(Raised, 'R3: 12 KB nao cabe com passo de 10%');
    R := Pos('pelo menos ', Msg);
    Check(R > 0, 'R3: erro traz o passo que cabe: ' + Msg);
    Opts.StepOverPct := StrToInt(Copy(Msg, R + 11, Pos('%', Msg) - R - 11));
    RAGenerateReliefToolpath(P.Cam, HM, T, Opts);
    Check(not T.Dirty, 'R3: passo sugerido cabe no limite');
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

function MinMoveZ(const M: TMRMoves): Double;
var I: Integer;
begin
  Result := 0;
  for I := 0 to High(M) do Result := Min(Result, M[I].Z);
end;

{ Fundo plano a -5 mm com moldura no topo: nenhuma ferramenta passa de -5,
  nem com fresa mais fina que a celula; o desbaste nao repete pontos em linha }
procedure TestReliefToolDepthAndSize;
const
  KINDS: array[0..3] of TMRToolKind = (tkBallNose, tkVBit, tkEngrave, tkEndMill);
  DIAMS: array[0..2] of Double = (0.3, 1.0, 6.0);
  CELLS: array[0..1] of Double = (0.25, 1.0);
var
  P: TRAProject;
  HM: TRAHeightMap;
  T: TMRToolpath;
  Opts: TRAReliefCamOptions;
  K, D, S, C, R: Integer;
  Mode: TRAReliefCamMode;
  Errs: TStringList;
  Raised: Boolean;
begin
  P := TRAProject.Create;
  HM := TRAHeightMap.Create;
  Errs := TStringList.Create;
  try
    P.Cam.Material.Width := 40; P.Cam.Material.Height := 40;
    P.Cam.Material.Thickness := 18;
    SetLength(P.Cam.Tools, 1);
    T := TMRToolpath.Create(tpRelief);
    T.Name := 'Fundo plano'; T.Tool := 0; T.Depth := 5;
    P.Cam.AddToolpath(T);
    for S := 0 to High(CELLS) do
    begin
      HM.InitBlank(0, 0, 40, 40, CELLS[S]);
      HM.DepthMm := 5;
      for R := 0 to HM.Rows - 1 do
        for C := 0 to HM.Cols - 1 do
          if (HM.ColToX(C) > 10) and (HM.ColToX(C) < 30) and
             (HM.RowToY(R) > 10) and (HM.RowToY(R) < 30) then
            HM.Data[R * HM.Cols + C] := -5.0;
      for K := 0 to High(KINDS) do
        for D := 0 to High(DIAMS) do
          for Mode := rcmRoughing to rcmFinishing do
          begin
            P.Cam.Tools[0] := MRDefaultTool(KINDS[K]);
            P.Cam.Tools[0].Diameter := DIAMS[D];
            Opts := RADefaultReliefCamOptions(Mode);
            Opts.StepOverPct := 50;
            RAGenerateReliefToolpath(P.Cam, HM, T, Opts);
            Check(MinMoveZ(T.Moves) >= -5.001,
              Format('R3: fresa tipo %d de %.1f mm, celula %.2f: Z minimo %.3f passa de -5',
              [Ord(KINDS[K]), DIAMS[D], CELLS[S], MinMoveZ(T.Moves)]));
            Check(MinMoveZ(T.Moves) < -1.0, 'R3: a fresa chega a cortar');
          end;
    end;

    { desbaste: entrada, mergulho, um trecho e saida por linha e nivel }
    HM.InitBlank(0, 0, 40, 40, 0.25);
    HM.DepthMm := 5;
    for R := 0 to HM.Rows - 1 do
      for C := 0 to HM.Cols - 1 do
        if (C > 40) and (C < 120) and (R > 40) and (R < 120) then HM.Data[R * HM.Cols + C] := -5.0;
    P.Cam.Tools[0] := MRDefaultTool(tkEndMill);
    P.Cam.Tools[0].StepDown := 5;
    RAGenerateReliefToolpath(P.Cam, HM, T, RADefaultReliefCamOptions(rcmRoughing));
    Check((Length(T.Moves) > 0) and (Length(T.Moves) mod 4 = 0) and (Length(T.Moves) <= 4 * 18),
      'R3: desbaste reto sem pontos repetidos (' + IntToStr(Length(T.Moves)) + ')');

    { ultima barreira: movimento abaixo da base nao vira programa }
    Check(MRGenerateAll(P.Cam, Errs) = 0, 'R3: percurso bom e aceito');
    T.Moves[1].Z := -1e9;
    Check(MRGenerateAll(P.Cam, Errs) = 1, 'R3: relevo abaixo da base e recusado');

    P.Cam.Tools[0] := MRDefaultTool(tkDrill);
    Raised := False;
    try
      RAGenerateReliefToolpath(P.Cam, HM, T, RADefaultReliefCamOptions(rcmFinishing));
    except
      Raised := True;
    end;
    Check(Raised, 'R3: broca nao faz relevo');
  finally
    Errs.Free;
    HM.Free;
    P.Free;
  end;
end;

{ Imagem 40 x 20 mm com o canto superior esquerdo escuro }
procedure TestReliefFollowsShape;
var
  G: TLAGray;
  X, Y: Integer;
  Sh: TLAShape;
  HM: TRAHeightMap;

  function ZAt(X, Y: Double): Double;
  begin
    Result := HM.HeightAt(Floor((X - HM.OriginX) / HM.CellSize), Floor((Y - HM.OriginY) / HM.CellSize));
  end;

begin
  G := NewGray(80, 40, 255);
  for Y := 0 to 9 do
    for X := 0 to 19 do G.Data[Y * 80 + X] := 0;
  Sh := TLAShape.Create(laserart_model.skImage);
  HM := TRAHeightMap.Create;
  try
    Sh.X := 10; Sh.Y := 20; Sh.W := 40; Sh.H := 20;   { centro em 30, 30 }

    HM.BuildFromShapeGray(Sh, G, nil, 18, RADefaultReliefParams(rpHeightmap));
    Check((ZAt(12, 38) < -4.9) and (ZAt(48, 38) > -0.1) and (ZAt(12, 22) > -0.1), 'R2: imagem sem giro');
    Sh.MirrorX := True;
    HM.BuildFromShapeGray(Sh, G, nil, 18, RADefaultReliefParams(rpHeightmap));
    Check((ZAt(48, 38) < -4.9) and (ZAt(12, 38) > -0.1), 'R2: espelho horizontal da imagem');
    Sh.MirrorX := False; Sh.MirrorY := True;
    HM.BuildFromShapeGray(Sh, G, nil, 18, RADefaultReliefParams(rpHeightmap));
    Check((ZAt(12, 22) < -4.9) and (ZAt(12, 38) > -0.1), 'R2: espelho vertical da imagem');
    Sh.MirrorY := False; Sh.Angle := 90;
    HM.BuildFromShapeGray(Sh, G, nil, 18, RADefaultReliefParams(rpHeightmap));
    { 90 graus anti-horario: superior esquerdo vai para inferior esquerdo }
    Check((Abs(HM.OriginX - 20) < 0.01) and (Abs(HM.OriginY - 10) < 0.01), 'R2: caixa da imagem girada');
    Check((ZAt(22, 12) < -4.9) and (ZAt(38, 12) > -0.1) and (ZAt(22, 48) > -0.1), 'R2: imagem girada 90 graus');
    Sh.Angle := 45;
    HM.BuildFromShapeGray(Sh, G, nil, 18, RADefaultReliefParams(rpHeightmap));
    Check(ZAt(HM.OriginX + 0.5, HM.OriginY + 0.5) > -0.001, 'R2: fora da imagem girada fica no topo');
  finally
    HM.Free;
    Sh.Free;
  end;
end;

{ degrau suavizado com sigma de 10 mm: a 10 mm do degrau a gaussiana vale 84% }
procedure TestWideSmoothing;
var
  G: TLAGray;
  HM: TRAHeightMap;
  P: TRAReliefParams;
  X, Y: Integer;
begin
  G := NewGray(400, 40, 0);
  for Y := 0 to 39 do
    for X := 200 to 399 do G.Data[Y * 400 + X] := 255;
  P := RADefaultReliefParams(rpHeightmap);
  P.SmoothMm := 10;
  HM := TRAHeightMap.Create;
  try
    HM.BuildFromGray(G, nil, 0, 0, 100, 10, 18, P);
    Check(Abs(HM.HeightAt(200, 20) + 2.5) < 0.1, 'R2: suavizacao larga centrada no degrau');
    Check(Abs(HM.HeightAt(240, 20) + 5 * 0.159) < 0.1, 'R2: suavizacao de 10 mm tem 10 mm');
  finally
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
    { distancia maxima medida no centro das celulas: 9.75 -> t = 5.25 / 9.75 }
    Check((Abs(CenterH - 0.0) < 0.05) and (Abs(EdgeH - (1 + 4 * Sqrt(1 - Sqr(1 - 5.25 / 9.75)) - 5)) < 0.02),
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

    { a ordem da lista vale: mais alto(3) depois subtrair(1) = 2; ao contrario = 3 }
    SetLength(Comps, 2);
    Comps[1] := Comps[0];
    Comps[0].HeightMm := 3.0; Comps[0].Combine := rcMax;
    Comps[1].HeightMm := 1.0; Comps[1].Combine := rcSub;
    HM.InitBlank(0, 0, 40, 40, 1);
    HM.ApplyComponents(Comps, 18, 3.0);
    Check(Abs(HM.DepthMm - 2.0) < 0.01, 'R6: ordem da lista: mais alto e depois subtrair');
    Comps[0].HeightMm := 1.0; Comps[0].Combine := rcSub;
    Comps[1].HeightMm := 3.0; Comps[1].Combine := rcMax;
    HM.InitBlank(0, 0, 40, 40, 1);
    HM.ApplyComponents(Comps, 18, 3.0);
    Check(Abs(HM.DepthMm - 3.0) < 0.01, 'R6: ordem da lista: subtrair e depois mais alto');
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
  TestReliefToolDepthAndSize;
  TestReliefFollowsShape;
  TestWideSmoothing;
  TestR6ReliefComponentsAndCombine;
  WriteLn('RouterArt relief: OK checks=', Checks);
end.
