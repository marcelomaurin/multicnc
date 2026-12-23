unit routeart_relief;

{ Mapa de alturas (relevo 3D) do RouterArt a partir de imagem em tons de cinza.

  Convencao:
  - Z = 0.0 no topo do material; cortes com Z negativo (Single).
  - Linha de cima da imagem (ImgY = 0) fica no Y maior (Row = Rows - 1).
  - Linha de baixo da imagem (ImgY = H - 1) fica no Y menor (Row = 0).
  - O relevo vem do claro e escuro da imagem; transparencia PNG conta como fundo. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Graphics, IntfGraphics, FPImage,
  laserart_model, laserart_geom, laserart_imaging;

const
  RA_MAX_RELIEF_CELLS = 4000000;
  RA_DEFAULT_CELL_MM = 0.25;
  RA_DEFAULT_MIN_BASE_MM = 3.0;

type
  TRABackgroundMode = (bmNone, bmFlatTop, bmFlatBottom);
  TRAReliefPreset = (rpHeightmap, rpPhoto);
  TRAReliefProfile = (rpFlat, rpRound, rpBevel);
  TRAReliefCombine = (rcAdd, rcSub, rcMax, rcMin);

  TRAReliefComponent = record
    Name: string;
    Profile: TRAReliefProfile;
    Combine: TRAReliefCombine;
    HeightMm: Double;
    BaseMm: Double;
    AngleDeg: Double;
    Uid: Integer;                { objeto do desenho que ele acompanha; 0 = solto }
    Paths: TLAPaths;
  end;
  TRAReliefComponents = array of TRAReliefComponent;

  TRAReliefParams = record
    DepthMm: Double;             { profundidade do relevo (mm, > 0) }
    MinBaseMm: Double;           { base minima sob o relevo (mm, >= 0) }
    CellSizeMm: Double;          { tamanho da celula em mm (padrao 0.25) }
    Invert: Boolean;             { False: claro=alto; True: claro=baixo }
    AutoLevels: Boolean;         { descarta 1% de cada ponta do histograma }
    Brightness: Integer;         { -100..100 }
    Contrast: Integer;           { -100..100 }
    Gamma: Double;               { 0.1..5.0 }
    SmoothMm: Double;            { suavizacao gaussiana em mm (0 = desligada) }
    BackgroundMode: TRABackgroundMode;
    BackgroundThreshold: Byte;   { 0..255 }
    BorderFadeMm: Double;        { suaviza transicao nos ultimos N mm da borda }
  end;

  TRAHeightMap = class
  public
    Cols: Integer;
    Rows: Integer;
    CellSize: Double;
    OriginX: Double;
    OriginY: Double;
    WidthMm: Double;
    HeightMm: Double;
    DepthMm: Double;
    Warning: string;
    Data: array of Single;       { [Row * Cols + Col], Row 0 = Y menor, Row Rows-1 = Y maior }
    constructor Create;
    procedure Clear;
    function HeightAt(ACol, ARow: Integer): Single; inline;
    function RowToY(ARow: Integer): Double; inline;
    function ColToX(ACol: Integer): Double; inline;
    procedure BuildFromGray(const G: TLAGray; const AAlpha: TBytes;
      AOriginX, AOriginY, AWidthMm, AHeightMm, AMaterialThickness: Double;
      const AParams: TRAReliefParams);
    procedure BuildFromImage(const FileName: string;
      AOriginX, AOriginY, AWidthMm, AHeightMm, AMaterialThickness: Double;
      const AParams: TRAReliefParams);
    { usa posicao, tamanho, espelhamento e rotacao do objeto imagem; com rotacao
      o mapa cobre a caixa girada e o que sobra fica no topo do material }
    procedure BuildFromShape(Sh: TLAShape; AMaterialThickness: Double;
      const AParams: TRAReliefParams);
    procedure BuildFromShapeGray(Sh: TLAShape; G: TLAGray; Alpha: TBytes;
      AMaterialThickness: Double; const AParams: TRAReliefParams);
    procedure InitBlank(AOriginX, AOriginY, AWidthMm, AHeightMm, ACellSizeMm: Double);
    procedure ApplyComponents(const Comps: TRAReliefComponents;
      AMaterialThickness, AMinBaseMm: Double);
  end;

function RADefaultReliefParams(APreset: TRAReliefPreset = rpHeightmap): TRAReliefParams;
function LoadGrayAndAlpha(const FileName: string; out G: TLAGray;
  out Alpha: TBytes): Boolean;

implementation

function RADefaultReliefParams(APreset: TRAReliefPreset): TRAReliefParams;
begin
  Result.DepthMm := 5.0;
  Result.MinBaseMm := RA_DEFAULT_MIN_BASE_MM;
  Result.CellSizeMm := RA_DEFAULT_CELL_MM;
  Result.Invert := False;
  Result.Brightness := 0;
  Result.Contrast := 0;
  Result.BackgroundMode := bmNone;
  Result.BackgroundThreshold := 12;
  Result.BorderFadeMm := 0.0;
  if APreset = rpPhoto then
  begin
    Result.AutoLevels := True;
    Result.Gamma := 1.2;
    Result.SmoothMm := 0.6;
    Result.BorderFadeMm := 2.0;
  end
  else
  begin
    Result.AutoLevels := False;
    Result.Gamma := 1.0;
    Result.SmoothMm := 0.0;
  end;
end;

function LoadGrayAndAlpha(const FileName: string; out G: TLAGray;
  out Alpha: TBytes): Boolean;
var
  Pic: TPicture;
  B: TBitmap;
  Img: TLazIntfImage;
  X, Y, Idx: Integer;
  C: TFPColor;
  A: Double;
  UseAlpha: Boolean;
begin
  Result := False;
  G := NewGray(0, 0);
  SetLength(Alpha, 0);
  if not FileExists(FileName) then Exit;
  Pic := TPicture.Create;
  B := TBitmap.Create;
  try
    Pic.LoadFromFile(FileName);
    if Pic.Graphic is TRasterImage then
      B.Assign(Pic.Graphic)
    else
    begin
      B.PixelFormat := pf24bit;
      B.SetSize(Pic.Width, Pic.Height);
      B.Canvas.Brush.Color := clWhite;
      B.Canvas.FillRect(0, 0, Pic.Width, Pic.Height);
      B.Canvas.Draw(0, 0, Pic.Graphic);
    end;
    if (B.Width <= 0) or (B.Height <= 0) then Exit;
    G := NewGray(B.Width, B.Height);
    SetLength(Alpha, B.Width * B.Height);
    Img := B.CreateIntfImage;
    try
      UseAlpha := False;
      if Img.DataDescription.AlphaPrec > 0 then
        for Y := 0 to B.Height - 1 do
        begin
          for X := 0 to B.Width - 1 do
            if Img.Colors[X, Y].Alpha > 0 then
            begin
              UseAlpha := True;
              Break;
            end;
          if UseAlpha then Break;
        end;
      for Y := 0 to B.Height - 1 do
        for X := 0 to B.Width - 1 do
        begin
          Idx := Y * B.Width + X;
          C := Img.Colors[X, Y];
          if UseAlpha then
          begin
            A := C.Alpha / 65535.0;
            Alpha[Idx] := EnsureRange(Round(A * 255.0), 0, 255);
          end
          else
          begin
            A := 1.0;
            Alpha[Idx] := 255;
          end;
          G.Data[Idx] := Round(
            ((0.299 * C.Red + 0.587 * C.Green + 0.114 * C.Blue) / 257.0) * A + 255.0 * (1.0 - A));
        end;
    finally
      Img.Free;
    end;
    Result := True;
  finally
    B.Free;
    Pic.Free;
  end;
end;

{ TRAHeightMap }

constructor TRAHeightMap.Create;
begin
  inherited Create;
  Clear;
end;

procedure TRAHeightMap.Clear;
begin
  Cols := 0;
  Rows := 0;
  CellSize := RA_DEFAULT_CELL_MM;
  OriginX := 0;
  OriginY := 0;
  WidthMm := 0;
  HeightMm := 0;
  DepthMm := 0;
  Warning := '';
  SetLength(Data, 0);
end;

function TRAHeightMap.HeightAt(ACol, ARow: Integer): Single;
begin
  if (ACol < 0) or (ACol >= Cols) or (ARow < 0) or (ARow >= Rows) then
    Exit(0.0);
  Result := Data[ARow * Cols + ACol];
end;

function TRAHeightMap.RowToY(ARow: Integer): Double;
begin
  Result := OriginY + (ARow + 0.5) * CellSize;
end;

function TRAHeightMap.ColToX(ACol: Integer): Double;
begin
  Result := OriginX + (ACol + 0.5) * CellSize;
end;

{ tres medias moveis equivalem a uma gaussiana larga, com custo fixo por celula }
procedure WideBlurGrid(var Grid: array of Single; Cols, Rows: Integer; SigmaCells: Double);
var
  Line: array of Double;
  Half, Pass, X, Y, I: Integer;
  Acc: Double;

  procedure BlurLine(Start, Stride, N: Integer);
  var K: Integer;
  begin
    for K := 0 to N - 1 do Line[K] := Grid[Start + K * Stride];
    Acc := 0;
    for K := -Half to Half do Acc := Acc + Line[EnsureRange(K, 0, N - 1)];
    for K := 0 to N - 1 do
    begin
      Grid[Start + K * Stride] := Acc / (2 * Half + 1);
      Acc := Acc + Line[Min(N - 1, K + Half + 1)] - Line[Max(0, K - Half)];
    end;
  end;

begin
  I := Max(Cols, Rows);
  SetLength(Line, I);
  Half := Max(1, Round((Sqrt(4.0 * SigmaCells * SigmaCells + 1.0) - 1.0) / 2.0));
  for Pass := 1 to 3 do
  begin
    for Y := 0 to Rows - 1 do BlurLine(Y * Cols, 1, Cols);
    for X := 0 to Cols - 1 do BlurLine(X, Cols, Rows);
  end;
end;

procedure GaussianBlurGrid(var Grid: array of Single; Cols, Rows: Integer;
  SigmaCells: Double);
var
  Radius, KLen, I, X, Y, SX, SY: Integer;
  Kernel, Temp: array of Single;
  SumK, Acc: Double;
begin
  if (SigmaCells <= 0.1) or (Cols <= 1) or (Rows <= 1) then Exit;
  Radius := Ceil(SigmaCells * 2.5);
  if Radius < 1 then Radius := 1;
  if Radius > 32 then
  begin
    WideBlurGrid(Grid, Cols, Rows, SigmaCells);
    Exit;
  end;
  KLen := 2 * Radius + 1;
  SetLength(Kernel, KLen);
  SumK := 0;
  for I := -Radius to Radius do
  begin
    Kernel[I + Radius] := Exp(-(I * I) / (2.0 * SigmaCells * SigmaCells));
    SumK := SumK + Kernel[I + Radius];
  end;
  for I := 0 to KLen - 1 do
    Kernel[I] := Kernel[I] / SumK;

  SetLength(Temp, Cols * Rows);
  { passo horizontal com borda repetida (clamp) }
  for Y := 0 to Rows - 1 do
    for X := 0 to Cols - 1 do
    begin
      Acc := 0;
      for I := -Radius to Radius do
      begin
        SX := EnsureRange(X + I, 0, Cols - 1);
        Acc := Acc + Grid[Y * Cols + SX] * Kernel[I + Radius];
      end;
      Temp[Y * Cols + X] := Acc;
    end;

  { passo vertical com borda repetida (clamp) }
  for Y := 0 to Rows - 1 do
    for X := 0 to Cols - 1 do
    begin
      Acc := 0;
      for I := -Radius to Radius do
      begin
        SY := EnsureRange(Y + I, 0, Rows - 1);
        Acc := Acc + Temp[SY * Cols + X] * Kernel[I + Radius];
      end;
      Grid[Y * Cols + X] := Acc;
    end;
end;

procedure TRAHeightMap.BuildFromGray(const G: TLAGray; const AAlpha: TBytes;
  AOriginX, AOriginY, AWidthMm, AHeightMm, AMaterialThickness: Double;
  const AParams: TRAReliefParams);
var
  Cell, TotalNeeded, CFactor, GNorm, V: Double;
  Hist: array[0..255] of Int64;
  LUT: array[0..255] of Single;
  TotalSamples, Cut1, Acc: Int64;
  P01, P99, I, Col, Row, SrcX, SrcY, SrcIdx, StepPx: Integer;
  HasAlpha: Boolean;
  RawNorm: array of Single;
  BgMask: array of Boolean;
  PreMin, PreMax, PostMin, PostMax, PreSpan, PostSpan: Double;
  EdgeDist, Fade, Gam, Bright, Contr: Double;
  IsBg: Boolean;
  PixVal: Byte;
begin
  Clear;
  if (G.W <= 0) or (G.H <= 0) or (Length(G.Data) < G.W * G.H) then
    raise Exception.Create('Imagem vazia ou invalida para gerar relevo');
  if (AWidthMm <= 0) or (AHeightMm <= 0) then
    raise Exception.Create('Tamanho do relevo em mm deve ser positivo');
  if AParams.DepthMm <= 0 then
    raise Exception.Create('Profundidade do relevo deve ser maior que zero');
  if AParams.MinBaseMm < 0 then
    raise Exception.Create('Base minima nao pode ser negativa');

  TotalNeeded := AParams.DepthMm + AParams.MinBaseMm;
  if TotalNeeded > AMaterialThickness + 1e-6 then
    raise Exception.CreateFmt(
      'Profundidade (%.2f mm) + base minima (%.2f mm) = %.2f mm excede a espessura do material (%.2f mm)',
      [AParams.DepthMm, AParams.MinBaseMm, TotalNeeded, AMaterialThickness]);

  Cell := AParams.CellSizeMm;
  if Cell <= 0 then Cell := RA_DEFAULT_CELL_MM;
  Cols := Max(1, Ceil(AWidthMm / Cell));
  Rows := Max(1, Ceil(AHeightMm / Cell));
  if Int64(Cols) * Int64(Rows) > RA_MAX_RELIEF_CELLS then
  begin
    Cell := Sqrt((AWidthMm * AHeightMm) / RA_MAX_RELIEF_CELLS) * 1.002;
    Cols := Max(1, Ceil(AWidthMm / Cell));
    Rows := Max(1, Ceil(AHeightMm / Cell));
    while Int64(Cols) * Int64(Rows) > RA_MAX_RELIEF_CELLS do
    begin
      Cell := Cell * 1.01;
      Cols := Max(1, Ceil(AWidthMm / Cell));
      Rows := Max(1, Ceil(AHeightMm / Cell));
    end;
    Warning := Format('Resolucao ajustada para %.3f mm (%dx%d celulas) para manter limite de 4 milhoes',
      [Cell, Cols, Rows]);
  end;

  OriginX := AOriginX;
  OriginY := AOriginY;
  WidthMm := AWidthMm;
  HeightMm := AHeightMm;
  CellSize := Cell;
  DepthMm := AParams.DepthMm;

  HasAlpha := Length(AAlpha) >= G.W * G.H;

  { histograma para niveis automaticos (1% de cada ponta) }
  P01 := 0;
  P99 := 255;
  if AParams.AutoLevels then
  begin
    FillChar(Hist, SizeOf(Hist), 0);
    TotalSamples := 0;
    if Int64(G.W) * Int64(G.H) > 1000000 then StepPx := 2 else StepPx := 1;
    SrcY := 0;
    while SrcY < G.H do
    begin
      SrcX := 0;
      while SrcX < G.W do
      begin
        SrcIdx := SrcY * G.W + SrcX;
        if (not HasAlpha) or (AAlpha[SrcIdx] >= 128) then
        begin
          Inc(Hist[G.Data[SrcIdx]]);
          Inc(TotalSamples);
        end;
        Inc(SrcX, StepPx);
      end;
      Inc(SrcY, StepPx);
    end;
    if TotalSamples > 0 then
    begin
      Cut1 := TotalSamples div 100;
      Acc := 0;
      for I := 0 to 255 do
      begin
        Acc := Acc + Hist[I];
        if Acc > Cut1 then begin P01 := I; Break; end;
      end;
      Acc := 0;
      for I := 255 downto 0 do
      begin
        Acc := Acc + Hist[I];
        if Acc > Cut1 then begin P99 := I; Break; end;
      end;
      if P99 <= P01 then begin P01 := 0; P99 := 255; end;
    end;
  end;

  { LUT de 256 niveis para ganho de velocidade em imagens grandes (4000x3000) }
  Bright := EnsureRange(AParams.Brightness, -100, 100) / 100.0;
  Contr := EnsureRange(AParams.Contrast, -100, 100);
  CFactor := (100.0 + Contr) / 100.0;
  CFactor := CFactor * CFactor;
  Gam := EnsureRange(AParams.Gamma, 0.1, 5.0);

  for I := 0 to 255 do
  begin
    if P99 > P01 then
      GNorm := EnsureRange((I - P01) / (P99 - P01), 0.0, 1.0)
    else
      GNorm := I / 255.0;
    { brilho + contraste }
    V := (GNorm - 0.5) * CFactor + 0.5 + Bright * 0.5;
    V := EnsureRange(V, 0.0, 1.0);
    { gama }
    if (V > 0.0) and (Abs(Gam - 1.0) > 1e-4) then
      V := Power(V, Gam);
    { inverter }
    if AParams.Invert then
      V := 1.0 - V;
    LUT[I] := V;
  end;

  SetLength(RawNorm, Cols * Rows);
  SetLength(BgMask, Cols * Rows);
  PreMin := 1.0;
  PreMax := 0.0;

  for Row := 0 to Rows - 1 do
  begin
    { Row = Rows-1 (Y maior) -> topo da imagem (SrcY = 0) }
    if Rows = 1 then SrcY := 0
    else SrcY := EnsureRange(Round(((Rows - 1 - Row) / (Rows - 1)) * (G.H - 1)), 0, G.H - 1);

    for Col := 0 to Cols - 1 do
    begin
      if Cols = 1 then SrcX := 0
      else SrcX := EnsureRange(Round((Col / (Cols - 1)) * (G.W - 1)), 0, G.W - 1);

      SrcIdx := SrcY * G.W + SrcX;
      PixVal := G.Data[SrcIdx];
      IsBg := False;
      if HasAlpha and (AAlpha[SrcIdx] < 128) then
        IsBg := True
      else if (AParams.BackgroundMode <> bmNone) and (PixVal <= AParams.BackgroundThreshold) then
        IsBg := True;

      BgMask[Row * Cols + Col] := IsBg;
      if IsBg then
      begin
        if AParams.BackgroundMode = bmFlatTop then V := 1.0
        else V := 0.0;
      end
      else
        V := LUT[PixVal];

      RawNorm[Row * Cols + Col] := V;
      if V < PreMin then PreMin := V;
      if V > PreMax then PreMax := V;
    end;
  end;

  { suavizacao gaussiana em mm (mantendo profundidade maxima pedida e sem borda fora da imagem) }
  if AParams.SmoothMm > 0.01 then
  begin
    GaussianBlurGrid(RawNorm, Cols, Rows, AParams.SmoothMm / Cell);
    PreSpan := PreMax - PreMin;
    if PreSpan > 1e-5 then
    begin
      PostMin := 1.0;
      PostMax := 0.0;
      for I := 0 to High(RawNorm) do
      begin
        if RawNorm[I] < PostMin then PostMin := RawNorm[I];
        if RawNorm[I] > PostMax then PostMax := RawNorm[I];
      end;
      PostSpan := PostMax - PostMin;
      if PostSpan > 1e-5 then
        for I := 0 to High(RawNorm) do
          RawNorm[I] := EnsureRange(PreMin + (RawNorm[I] - PostMin) * (PreSpan / PostSpan), 0.0, 1.0);
    end;
  end;

  { aplica fundo explicito e transicao suave nas bordas, convertendo [0..1] para [-DepthMm..0] }
  SetLength(Data, Cols * Rows);
  for Row := 0 to Rows - 1 do
    for Col := 0 to Cols - 1 do
    begin
      I := Row * Cols + Col;
      if BgMask[I] then
      begin
        if AParams.BackgroundMode = bmFlatTop then V := 1.0
        else if AParams.BackgroundMode = bmFlatBottom then V := 0.0
        else V := RawNorm[I];
      end
      else
        V := RawNorm[I];

      if AParams.BorderFadeMm > 0.001 then
      begin
        EdgeDist := Min(
          Min(Col * Cell, (Cols - 1 - Col) * Cell),
          Min(Row * Cell, (Rows - 1 - Row) * Cell));
        if EdgeDist < AParams.BorderFadeMm then
        begin
          Fade := EnsureRange(EdgeDist / AParams.BorderFadeMm, 0.0, 1.0);
          Fade := Fade * Fade * (3.0 - 2.0 * Fade);
          V := 1.0 - (1.0 - V) * Fade;
        end;
      end;

      { claro=1.0 -> Z=0.0 (topo); escuro=0.0 -> Z=-DepthMm }
      Data[I] := -(1.0 - EnsureRange(V, 0.0, 1.0)) * AParams.DepthMm;
    end;
end;

procedure TRAHeightMap.BuildFromImage(const FileName: string;
  AOriginX, AOriginY, AWidthMm, AHeightMm, AMaterialThickness: Double;
  const AParams: TRAReliefParams);
var
  G: TLAGray;
  Alpha: TBytes;
begin
  if not LoadGrayAndAlpha(FileName, G, Alpha) then
    raise Exception.Create('Nao foi possivel carregar a imagem: ' + FileName);
  BuildFromGray(G, Alpha, AOriginX, AOriginY, AWidthMm, AHeightMm,
    AMaterialThickness, AParams);
end;

procedure TRAHeightMap.BuildFromShape(Sh: TLAShape; AMaterialThickness: Double;
  const AParams: TRAReliefParams);
var
  G: TLAGray;
  Alpha: TBytes;
begin
  if not LoadGrayAndAlpha(Sh.ImageFile, G, Alpha) then
    raise Exception.Create('Nao foi possivel carregar a imagem: ' + Sh.ImageFile);
  BuildFromShapeGray(Sh, G, Alpha, AMaterialThickness, AParams);
end;

procedure TRAHeightMap.BuildFromShapeGray(Sh: TLAShape; G: TLAGray; Alpha: TBytes;
  AMaterialThickness: Double; const AParams: TRAReliefParams);
var
  GM: TLAGray;
  AM: TBytes;
  Src: TRAHeightMap;
  Box: TLABox;
  Q: TLAPoint;
  X, Y, SX, SY, C, R: Integer;
begin
  if Sh.MirrorX or Sh.MirrorY then
  begin
    GM := NewGray(G.W, G.H);
    SetLength(AM, Length(Alpha));
    for Y := 0 to G.H - 1 do
      for X := 0 to G.W - 1 do
      begin
        if Sh.MirrorX then SX := G.W - 1 - X else SX := X;
        if Sh.MirrorY then SY := G.H - 1 - Y else SY := Y;
        GM.Data[Y * G.W + X] := G.Data[SY * G.W + SX];
        if Length(Alpha) > 0 then AM[Y * G.W + X] := Alpha[SY * G.W + SX];
      end;
    G := GM;
    Alpha := AM;
  end;
  if Abs(Sh.Angle - 360.0 * Round(Sh.Angle / 360.0)) < 1e-6 then
  begin
    BuildFromGray(G, Alpha, Sh.X, Sh.Y, Sh.W, Sh.H, AMaterialThickness, AParams);
    Exit;
  end;
  Src := TRAHeightMap.Create;
  try
    Src.BuildFromGray(G, Alpha, Sh.X, Sh.Y, Sh.W, Sh.H, AMaterialThickness, AParams);
    Box := ShapeBox(Sh);
    InitBlank(Box.X1, Box.Y1, Box.X2 - Box.X1, Box.Y2 - Box.Y1, Src.CellSize);
    DepthMm := Src.DepthMm;
    Warning := Src.Warning;
    for R := 0 to Rows - 1 do
      for C := 0 to Cols - 1 do
      begin
        Q := RotatePoint(LAPoint(ColToX(C), RowToY(R)), ShapeCenter(Sh), -Sh.Angle);
        if (Q.X < Sh.X) or (Q.X > Sh.X + Sh.W) or (Q.Y < Sh.Y) or (Q.Y > Sh.Y + Sh.H) then Continue;
        Data[R * Cols + C] := Src.HeightAt(
          EnsureRange(Floor((Q.X - Src.OriginX) / Src.CellSize), 0, Src.Cols - 1),
          EnsureRange(Floor((Q.Y - Src.OriginY) / Src.CellSize), 0, Src.Rows - 1));
      end;
  finally
    Src.Free;
  end;
end;

procedure TRAHeightMap.InitBlank(AOriginX, AOriginY, AWidthMm, AHeightMm, ACellSizeMm: Double);
var
  I: Integer;
begin
  Clear;
  OriginX := AOriginX;
  OriginY := AOriginY;
  WidthMm := Max(1.0, AWidthMm);
  HeightMm := Max(1.0, AHeightMm);
  CellSize := Max(0.05, ACellSizeMm);
  Cols := Max(1, Round(WidthMm / CellSize));
  Rows := Max(1, Round(HeightMm / CellSize));
  while Int64(Cols) * Int64(Rows) > RA_MAX_RELIEF_CELLS do
  begin
    CellSize := CellSize * 1.25;
    Cols := Max(1, Round(WidthMm / CellSize));
    Rows := Max(1, Round(HeightMm / CellSize));
  end;
  DepthMm := 0;
  SetLength(Data, Cols * Rows);
  for I := 0 to High(Data) do Data[I] := 0.0;
end;

procedure TRAHeightMap.ApplyComponents(const Comps: TRAReliefComponents;
  AMaterialThickness, AMinBaseMm: Double);
var
  HGrid, CompGrid: array of Double;
  I, K, Col, Row, C0, C1, R0, R1: Integer;
  BaseDepth, MaxH, MinH, CompH, X, Y, D, MaxD, T, TanA, Val: Double;
  B: TLABox;
  ClosedPaths: TLAPaths;
  PCount: Integer;
  InComp: Boolean;
begin
  if (Length(Comps) = 0) or (Cols <= 0) or (Rows <= 0) then Exit;
  BaseDepth := Max(0.0, DepthMm);
  SetLength(HGrid, Cols * Rows);
  SetLength(CompGrid, Cols * Rows);
  for I := 0 to Cols * Rows - 1 do
    HGrid[I] := BaseDepth + Data[I];

  for K := 0 to High(Comps) do
  begin
    SetLength(ClosedPaths, 0);
    PCount := 0;
    for I := 0 to High(Comps[K].Paths) do
      if Comps[K].Paths[I].Closed and (Length(Comps[K].Paths[I].Pts) >= 3) then
      begin
        SetLength(ClosedPaths, PCount + 1);
        ClosedPaths[PCount] := Comps[K].Paths[I];
        Inc(PCount);
      end;
    if PCount = 0 then Continue;
    B := PathsBox(ClosedPaths);
    if not B.Valid then Continue;

    C0 := Max(0, Floor((B.X1 - OriginX) / CellSize) - 1);
    C1 := Min(Cols - 1, Ceil((B.X2 - OriginX) / CellSize) + 1);
    R0 := Max(0, Floor((B.Y1 - OriginY) / CellSize) - 1);
    R1 := Min(Rows - 1, Ceil((B.Y2 - OriginY) / CellSize) + 1);

    for I := 0 to High(CompGrid) do CompGrid[I] := 0.0;
    MaxD := 0.0;
    if Comps[K].Profile = rpRound then
    begin
      for Row := R0 to R1 do
      begin
        Y := RowToY(Row);
        for Col := C0 to C1 do
        begin
          X := ColToX(Col);
          if PointInPaths(ClosedPaths, X, Y) then
          begin
            D := DistanceToPaths(ClosedPaths, X, Y);
            CompGrid[Row * Cols + Col] := D;
            if D > MaxD then MaxD := D;
          end
          else
            CompGrid[Row * Cols + Col] := -1.0;
        end;
      end;
    end;

    TanA := Tan(DegToRad(EnsureRange(Comps[K].AngleDeg, 5.0, 85.0)));
    if TanA <= 0 then TanA := 1.0;

    for Row := 0 to Rows - 1 do
    begin
      Y := RowToY(Row);
      for Col := 0 to Cols - 1 do
      begin
        I := Row * Cols + Col;
        CompH := 0.0;
        InComp := False;
        if (Col >= C0) and (Col <= C1) and (Row >= R0) and (Row <= R1) then
        begin
          X := ColToX(Col);
          case Comps[K].Profile of
            rpFlat:
              if PointInPaths(ClosedPaths, X, Y) then
              begin
                InComp := True;
                CompH := Max(0.0, Comps[K].BaseMm) + Max(0.0, Comps[K].HeightMm);
              end;
            rpRound:
              if CompGrid[I] >= 0.0 then
              begin
                InComp := True;
                D := CompGrid[I];
                if MaxD > 1e-6 then T := EnsureRange(D / MaxD, 0.0, 1.0) else T := 1.0;
                CompH := Max(0.0, Comps[K].BaseMm) +
                  Max(0.0, Comps[K].HeightMm) * Sqrt(Max(0.0, 1.0 - Sqr(1.0 - T)));
              end;
            rpBevel:
              if PointInPaths(ClosedPaths, X, Y) then
              begin
                InComp := True;
                D := DistanceToPaths(ClosedPaths, X, Y);
                CompH := Max(0.0, Comps[K].BaseMm) +
                  Min(Max(0.0, Comps[K].HeightMm), D * TanA);
              end;
          end;
        end;
        if InComp then
          case Comps[K].Combine of
            rcAdd: HGrid[I] := HGrid[I] + CompH;
            rcSub: HGrid[I] := HGrid[I] - CompH;
            rcMax: HGrid[I] := Max(HGrid[I], CompH);
            rcMin: HGrid[I] := Min(HGrid[I], CompH);
          end;
      end;
    end;
  end;

  MaxH := -1e9;
  MinH := 1e9;
  for I := 0 to Cols * Rows - 1 do
  begin
    if HGrid[I] > MaxH then MaxH := HGrid[I];
    if HGrid[I] < MinH then MinH := HGrid[I];
  end;
  Val := MaxH - MinH;
  if Val + AMinBaseMm > AMaterialThickness + 1e-6 then
    raise Exception.CreateFmt(
      'Altura total do relevo (%.2f mm) + base minima (%.2f mm) excede a espessura do material (%.2f mm)',
      [Val, AMinBaseMm, AMaterialThickness]);
  DepthMm := Val;
  for I := 0 to Cols * Rows - 1 do
    Data[I] := HGrid[I] - MaxH;
end;

end.
