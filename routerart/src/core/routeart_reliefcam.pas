unit routeart_reliefcam;

{ Percursos 3D de relevo (desbaste e acabamento) para o RouterArt.

  - Calcula a altura da ponta da fresa em cada posicao:
    Z = maximo, nas celulas sob a fresa, de (altura - h(r)), onde:
      - Fresa reta: h(r) = 0
      - Fresa esferica: h(r) = R - sqrt(R^2 - r^2)
      - Fresa V / gravacao: h(r) = r / tan(angulo / 2)
  - Desbaste: fresa reta, niveis pelo passo Z (StepDown), sobremetal padrao 0,5 mm.
  - Acabamento: fresa esferica (ou V), vaivem a 0 ou 90 graus, passo lateral
    padrao de 10% do diametro, seguindo a superficie sem subir entre linhas.
  - Fora da imagem a altura e o topo do material (0 mm): a fresa nao corta
    a madeira ao redor.
  - Descida sempre no avanco de mergulho (Plunge), nunca G0 dentro da madeira. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math,
  multisuite_limits,
  makerouter_types, makerouter_project, makerouter_cam,
  routeart_relief;

const
  RA_RELIEF_BYTES_PER_MOVE = 28;

type
  TRAReliefCamMode = (rcmRoughing, rcmFinishing);
  TRAReliefScanDir = (rsdX, rsdY);

  TRAReliefCamOptions = record
    Mode: TRAReliefCamMode;
    ScanDir: TRAReliefScanDir;
    AllowanceMm: Double;         { sobremetal do desbaste (padrao 0,5 mm) }
    StepOverPct: Double;         { % do diametro (0 = padrao: 40% desbaste, 10% acabamento) }
    SimplifyTolMm: Double;       { tolerancia de simplificacao em mm (padrao 0,01) }
    MaxProgramBytes: Int64;      { limite do MultiCNC (padrao MULTICNC_MAX_PROGRAM_BYTES) }
  end;

  TRAReliefEstimate = record
    MoveCount: Integer;
    CutLengthMm: Double;
    RapidLengthMm: Double;
    EstimatedSeconds: Double;
    EstimatedBytes: Int64;
    RecommendedStepOverPct: Double;
    ExceedsLimit: Boolean;
  end;

function RADefaultReliefCamOptions(AMode: TRAReliefCamMode): TRAReliefCamOptions;
function RAReliefEstimate(P: TMRProject; Map: TRAHeightMap; const Tool: TMRTool;
  const Opts: TRAReliefCamOptions): TRAReliefEstimate;
function RAGenerateReliefToolpath(P: TMRProject; Map: TRAHeightMap; T: TMRToolpath;
  const Opts: TRAReliefCamOptions): TRAReliefEstimate;

implementation

type
  TFootprintCell = record
    DCol, DRow: Integer;
    H: Double;
  end;
  TFootprint = array of TFootprintCell;

  TMoveList = record
    Items: TMRMoves;
    Count: Integer;
    Cap: Integer;
  end;

procedure InitMoves(var L: TMoveList; InitCap: Integer);
begin
  L.Count := 0;
  L.Cap := Max(64, InitCap);
  SetLength(L.Items, L.Cap);
end;

procedure AddMove(var L: TMoveList; X, Y, Z: Double; Rapid: Boolean; F: Double);
begin
  if L.Count >= L.Cap then
  begin
    L.Cap := L.Cap * 2;
    SetLength(L.Items, L.Cap);
  end;
  L.Items[L.Count].X := X;
  L.Items[L.Count].Y := Y;
  L.Items[L.Count].Z := Z;
  L.Items[L.Count].Rapid := Rapid;
  L.Items[L.Count].F := F;
  Inc(L.Count);
end;

function RADefaultReliefCamOptions(AMode: TRAReliefCamMode): TRAReliefCamOptions;
begin
  Result.Mode := AMode;
  Result.ScanDir := rsdX;
  if AMode = rcmRoughing then
  begin
    Result.AllowanceMm := 0.5;
    Result.StepOverPct := 40.0;
  end
  else
  begin
    Result.AllowanceMm := 0.0;
    Result.StepOverPct := 10.0;
  end;
  Result.SimplifyTolMm := 0.01;
  Result.MaxProgramBytes := MULTICNC_MAX_PROGRAM_BYTES;
end;

function EffectiveStepOverPct(const Opts: TRAReliefCamOptions): Double;
begin
  if Opts.StepOverPct > 0 then
    Result := EnsureRange(Opts.StepOverPct, 1.0, 95.0)
  else if Opts.Mode = rcmRoughing then
    Result := 40.0
  else
    Result := 10.0;
end;

function BuildFootprint(const Tool: TMRTool; CellSize: Double): TFootprint;
var
  Rad, R, H, TanH: Double;
  CRad, DC, DR, N: Integer;
begin
  SetLength(Result, 0);
  Rad := Max(0.05, Tool.Diameter / 2.0);
  { inclui margem de 1 celula para cobrir deslocamento sub-celula (dx, dy) }
  CRad := Ceil((Rad + CellSize) / CellSize);
  TanH := Tan(DegToRad(Max(5.0, Tool.Angle) / 2.0));
  N := 0;
  SetLength(Result, (2 * CRad + 1) * (2 * CRad + 1));
  for DR := -CRad to CRad do
    for DC := -CRad to CRad do
    begin
      R := Hypot(DC * CellSize, DR * CellSize);
      if R <= Rad + CellSize + 1e-9 then
      begin
        case Tool.Kind of
          tkBallNose:
            H := Rad - Sqrt(Max(0.0, Rad * Rad - Min(Rad, R) * Min(Rad, R)));
          tkVBit, tkEngrave:
            H := R / TanH;
        else
          H := 0.0;
        end;
        Result[N].DCol := DC;
        Result[N].DRow := DR;
        Result[N].H := H;
        Inc(N);
      end;
    end;
  SetLength(Result, N);
end;

function TipZAt(Map: TRAHeightMap; const FP: TFootprint; const Tool: TMRTool;
  X, Y: Double): Double;
var
  Col, Row, C, R, I: Integer;
  Best, SurfZ, DX, DY, RX, RY, Rad, Rad2, D2, H, TanH: Double;
begin
  Col := Round((X - Map.OriginX) / Map.CellSize - 0.5);
  Row := Round((Y - Map.OriginY) / Map.CellSize - 0.5);
  DX := X - Map.ColToX(Col);
  DY := Y - Map.RowToY(Row);
  Rad := Max(0.05, Tool.Diameter / 2.0);
  Rad2 := Rad * Rad;
  if Tool.Kind in [tkVBit, tkEngrave] then
    TanH := Tan(DegToRad(Max(5.0, Tool.Angle) / 2.0))
  else
    TanH := 0.0;
  Best := -1e9;
  for I := 0 to High(FP) do
  begin
    RX := FP[I].DCol * Map.CellSize - DX;
    RY := FP[I].DRow * Map.CellSize - DY;
    D2 := RX * RX + RY * RY;
    if D2 > Rad2 + 1e-9 then Continue;
    case Tool.Kind of
      tkBallNose: H := Rad - Sqrt(Max(0.0, Rad2 - D2));
      tkVBit, tkEngrave: H := Sqrt(D2) / TanH;
    else
      H := 0.0;
    end;
    C := Col + FP[I].DCol;
    R := Row + FP[I].DRow;
    if (C < 0) or (C >= Map.Cols) or (R < 0) or (R >= Map.Rows) then
      SurfZ := 0.0
    else
      SurfZ := Map.HeightAt(C, R);
    if SurfZ - H > Best then
      Best := SurfZ - H;
  end;
  if Best > 0.0 then Best := 0.0;
  Result := Best;
end;

function Dist3DPointToSeg(const Q, A, B: TMRMove): Double;
var
  DX, DY, DZ, Len2, T: Double;
begin
  DX := B.X - A.X;
  DY := B.Y - A.Y;
  DZ := B.Z - A.Z;
  Len2 := DX * DX + DY * DY + DZ * DZ;
  if Len2 < 1e-12 then
    Exit(Sqrt(Sqr(Q.X - A.X) + Sqr(Q.Y - A.Y) + Sqr(Q.Z - A.Z)));
  T := EnsureRange(((Q.X - A.X) * DX + (Q.Y - A.Y) * DY + (Q.Z - A.Z) * DZ) / Len2, 0.0, 1.0);
  Result := Sqrt(Sqr(Q.X - (A.X + T * DX)) + Sqr(Q.Y - (A.Y + T * DY)) + Sqr(Q.Z - (A.Z + T * DZ)));
end;

procedure SimplifyLine3D(const Pts: TMRMoves; Tol: Double; out OutPts: TMRMoves);
var
  Keep: array of Boolean;
  StackA, StackB: array of Integer;
  SP, A, B, I, BestIdx, NOut: Integer;
  BestD, D: Double;
begin
  if (Length(Pts) <= 2) or (Tol <= 0) then
  begin
    OutPts := Copy(Pts);
    Exit;
  end;
  SetLength(Keep, Length(Pts));
  for I := 0 to High(Keep) do Keep[I] := False;
  Keep[0] := True;
  Keep[High(Keep)] := True;

  SetLength(StackA, 64);
  SetLength(StackB, 64);
  SP := 1;
  StackA[0] := 0;
  StackB[0] := High(Pts);
  while SP > 0 do
  begin
    Dec(SP);
    A := StackA[SP];
    B := StackB[SP];
    if B - A <= 1 then Continue;
    BestD := -1.0;
    BestIdx := -1;
    for I := A + 1 to B - 1 do
    begin
      D := Dist3DPointToSeg(Pts[I], Pts[A], Pts[B]);
      if D > BestD then
      begin
        BestD := D;
        BestIdx := I;
      end;
    end;
    if BestD > Tol then
    begin
      Keep[BestIdx] := True;
      if SP + 2 >= Length(StackA) then
      begin
        SetLength(StackA, Length(StackA) * 2);
        SetLength(StackB, Length(StackB) * 2);
      end;
      StackA[SP] := A; StackB[SP] := BestIdx; Inc(SP);
      StackA[SP] := BestIdx; StackB[SP] := B; Inc(SP);
    end;
  end;

  NOut := 0;
  for I := 0 to High(Keep) do
    if Keep[I] then Inc(NOut);
  SetLength(OutPts, NOut);
  NOut := 0;
  for I := 0 to High(Keep) do
    if Keep[I] then
    begin
      OutPts[NOut] := Pts[I];
      Inc(NOut);
    end;
end;

function RAReliefEstimate(P: TMRProject; Map: TRAHeightMap; const Tool: TMRTool;
  const Opts: TRAReliefCamOptions): TRAReliefEstimate;
var
  StepPct, StepOver, StepAlong, LineSpan, ScanLen, DepthMm, StepDown: Double;
  NLines, NSamples, NLevels: Integer;
  MaxBytes: Int64;
begin
  Result := Default(TRAReliefEstimate);
  if (Map = nil) or (Map.Cols <= 0) or (Map.Rows <= 0) or (Map.CellSize <= 0) then Exit;
  StepPct := EffectiveStepOverPct(Opts);
  StepOver := Max(0.05, Tool.Diameter * StepPct / 100.0);
  StepAlong := Max(0.05, Map.CellSize);
  if Opts.ScanDir = rsdX then
  begin
    LineSpan := Map.HeightMm;
    ScanLen := Map.WidthMm;
  end
  else
  begin
    LineSpan := Map.WidthMm;
    ScanLen := Map.HeightMm;
  end;
  NLines := Max(1, Ceil(LineSpan / StepOver) + 1);
  NSamples := Max(2, Ceil(ScanLen / StepAlong) + 1);
  DepthMm := Max(0.1, Map.DepthMm);
  if Opts.Mode = rcmRoughing then
  begin
    StepDown := Max(0.1, Tool.StepDown);
    NLevels := Max(1, Ceil(DepthMm / StepDown));
    Result.MoveCount := NLevels * NLines * Max(4, NSamples div 3);
    Result.CutLengthMm := NLevels * NLines * ScanLen * 0.65;
    Result.RapidLengthMm := NLevels * NLines * 10.0;
  end
  else
  begin
    Result.MoveCount := NLines * Max(4, NSamples div 2);
    Result.CutLengthMm := NLines * ScanLen + LineSpan;
    Result.RapidLengthMm := P.Material.TravelZ * 2.0 + 20.0;
  end;
  if Tool.Feed > 0 then
    Result.EstimatedSeconds := Result.CutLengthMm / Tool.Feed * 60.0 + Result.RapidLengthMm / 3000.0 * 60.0;
  Result.EstimatedBytes := Int64(Result.MoveCount) * RA_RELIEF_BYTES_PER_MOVE;
  MaxBytes := Opts.MaxProgramBytes;
  if MaxBytes <= 0 then MaxBytes := MULTICNC_MAX_PROGRAM_BYTES;
  Result.ExceedsLimit := Result.EstimatedBytes > MaxBytes;
  if Result.ExceedsLimit then
    Result.RecommendedStepOverPct := EnsureRange(
      StepPct * (Result.EstimatedBytes / MaxBytes) * 1.15, StepPct, 95.0)
  else
    Result.RecommendedStepOverPct := StepPct;
end;

function RAGenerateReliefToolpath(P: TMRProject; Map: TRAHeightMap; T: TMRToolpath;
  const Opts: TRAReliefCamOptions): TRAReliefEstimate;
var
  Errors: TStringList;
  Tool: TMRTool;
  FP: TFootprint;
  MList: TMoveList;
  StepOver, StepAlong, Tol, Allow, TravelZ, StepDown, ZLev, MinZ: Double;
  X0, Y0, X1, Y1, PrimaryPos, SecPos, ZVal: Double;
  NLines, NSamples, LI, SI, LevelI, NLevels: Integer;
  Fwd, Cutting: Boolean;
  LinePts, SimpPts: TMRMoves;
  TipGrid: array of Double;
  I: Integer;
  MaxBytes: Int64;

  function SampleX(IdxLine, IdxSample: Integer): Double;
  begin
    if Opts.ScanDir = rsdX then
      Result := Min(X1 - 0.5 * StepAlong, X0 + (IdxSample + 0.5) * StepAlong)
    else
      Result := Min(X1 - 0.5 * StepAlong, X0 + IdxLine * StepOver + 0.5 * StepAlong);
  end;

  function SampleY(IdxLine, IdxSample: Integer): Double;
  begin
    if Opts.ScanDir = rsdX then
      Result := Min(Y1 - 0.5 * StepAlong, Y0 + IdxLine * StepOver + 0.5 * StepAlong)
    else
      Result := Min(Y1 - 0.5 * StepAlong, Y0 + (IdxSample + 0.5) * StepAlong);
  end;

begin
  if P = nil then raise Exception.Create('Projeto invalido');
  if (Map = nil) or (Map.Cols <= 0) or (Map.Rows <= 0) or (Map.CellSize <= 0) then
    raise Exception.Create('Mapa de relevo vazio');
  if T = nil then raise Exception.Create('Percurso invalido');
  if (T.Tool < 0) or (T.Tool > High(P.Tools)) then
    raise Exception.Create(T.Name + ': ferramenta inexistente');

  Tool := P.Tools[T.Tool];
  Errors := TStringList.Create;
  try
    if not MRValidateTool(Tool, Errors) then
      raise Exception.Create(Errors[0]);
  finally
    Errors.Free;
  end;

  Result := RAReliefEstimate(P, Map, Tool, Opts);
  MaxBytes := Opts.MaxProgramBytes;
  if MaxBytes <= 0 then MaxBytes := MULTICNC_MAX_PROGRAM_BYTES;
  if Result.ExceedsLimit then
    raise Exception.Create(Format(
      '%s: percurso estimado (%d KB) passa do limite do MultiCNC. Aumente o passo lateral para pelo menos %.0f%%.',
      [T.Name, Result.EstimatedBytes div 1024, Ceil(Result.RecommendedStepOverPct)]));

  StepOver := Max(0.05, Tool.Diameter * EffectiveStepOverPct(Opts) / 100.0);
  StepAlong := Max(0.05, Min(0.25, Map.CellSize));
  Tol := Max(0.0, Opts.SimplifyTolMm);
  TravelZ := Max(0.5, P.Material.TravelZ);
  X0 := Map.OriginX;
  Y0 := Map.OriginY;
  X1 := Map.OriginX + Map.WidthMm;
  Y1 := Map.OriginY + Map.HeightMm;

  if Opts.ScanDir = rsdX then
  begin
    NLines := Max(1, Ceil(Map.HeightMm / StepOver) + 1);
    NSamples := Max(2, Ceil(Map.WidthMm / StepAlong) + 1);
  end
  else
  begin
    NLines := Max(1, Ceil(Map.WidthMm / StepOver) + 1);
    NSamples := Max(2, Ceil(Map.HeightMm / StepAlong) + 1);
  end;

  FP := BuildFootprint(Tool, Map.CellSize);
  InitMoves(MList, NLines * 16);

  if Opts.Mode = rcmRoughing then
  begin
    Allow := Max(0.0, Opts.AllowanceMm);
    StepDown := Max(0.1, Tool.StepDown);
    SetLength(TipGrid, NLines * NSamples);
    MinZ := 0.0;
    for LI := 0 to NLines - 1 do
      for SI := 0 to NSamples - 1 do
      begin
        ZVal := Min(0.0, TipZAt(Map, FP, Tool, SampleX(LI, SI), SampleY(LI, SI)) + Allow);
        TipGrid[LI * NSamples + SI] := ZVal;
        if ZVal < MinZ then MinZ := ZVal;
      end;

    if MinZ < -1e-4 then
    begin
      NLevels := Max(1, Ceil(Abs(MinZ) / StepDown));
      for LevelI := 1 to NLevels do
      begin
        ZLev := Max(MinZ, -LevelI * StepDown);
        for LI := 0 to NLines - 1 do
        begin
          Fwd := not Odd(LI);
          Cutting := False;
          for I := 0 to NSamples - 1 do
          begin
            if Fwd then SI := I else SI := NSamples - 1 - I;
            PrimaryPos := SampleX(LI, SI);
            SecPos := SampleY(LI, SI);
            ZVal := TipGrid[LI * NSamples + SI];
            if (ZVal < -1e-4) and (ZVal <= ZLev + 1e-4) then
            begin
              if not Cutting then
              begin
                AddMove(MList, PrimaryPos, SecPos, TravelZ, True, 0);
                AddMove(MList, PrimaryPos, SecPos, ZLev, False, Tool.Plunge);
                Cutting := True;
              end
              else
                AddMove(MList, PrimaryPos, SecPos, ZLev, False, Tool.Feed);
            end
            else if Cutting then
            begin
              AddMove(MList, MList.Items[MList.Count - 1].X, MList.Items[MList.Count - 1].Y,
                TravelZ, True, 0);
              Cutting := False;
            end;
          end;
          if Cutting then
            AddMove(MList, MList.Items[MList.Count - 1].X, MList.Items[MList.Count - 1].Y,
              TravelZ, True, 0);
        end;
      end;
    end;
  end
  else
  begin
    { Acabamento: vaivem continuo seguindo a superficie sem subir entre linhas }
    SetLength(LinePts, NSamples);
    for LI := 0 to NLines - 1 do
    begin
      Fwd := not Odd(LI);
      for I := 0 to NSamples - 1 do
      begin
        if Fwd then SI := I else SI := NSamples - 1 - I;
        PrimaryPos := SampleX(LI, SI);
        SecPos := SampleY(LI, SI);
        LinePts[I].X := PrimaryPos;
        LinePts[I].Y := SecPos;
        LinePts[I].Z := TipZAt(Map, FP, Tool, PrimaryPos, SecPos);
        LinePts[I].Rapid := False;
        LinePts[I].F := Tool.Feed;
      end;
      SimplifyLine3D(LinePts, Tol, SimpPts);
      if Length(SimpPts) = 0 then Continue;
      if MList.Count = 0 then
      begin
        AddMove(MList, SimpPts[0].X, SimpPts[0].Y, TravelZ, True, 0);
        AddMove(MList, SimpPts[0].X, SimpPts[0].Y, SimpPts[0].Z, False, Tool.Plunge);
      end
      else
        AddMove(MList, SimpPts[0].X, SimpPts[0].Y, SimpPts[0].Z, False, Tool.Feed);
      for I := 1 to High(SimpPts) do
        AddMove(MList, SimpPts[I].X, SimpPts[I].Y, SimpPts[I].Z, False, Tool.Feed);
    end;
    if MList.Count > 0 then
      AddMove(MList, MList.Items[MList.Count - 1].X, MList.Items[MList.Count - 1].Y,
        TravelZ, True, 0);
  end;

  SetLength(T.Moves, MList.Count);
  for I := 0 to MList.Count - 1 do
    T.Moves[I] := MList.Items[I];
  T.Dirty := False;

  { atualiza estimativa real a partir dos movimentos gerados }
  Result.MoveCount := MList.Count;
  MRMovesLength(T.Moves, Result.CutLengthMm, Result.RapidLengthMm);
  if Tool.Feed > 0 then
    Result.EstimatedSeconds := Result.CutLengthMm / Tool.Feed * 60.0 + Result.RapidLengthMm / 3000.0 * 60.0;
  Result.EstimatedBytes := Int64(Result.MoveCount) * RA_RELIEF_BYTES_PER_MOVE;
  Result.ExceedsLimit := Result.EstimatedBytes > MaxBytes;
  if Result.ExceedsLimit then
    raise Exception.Create(Format(
      '%s: percurso gerado (%d KB) passa do limite do MultiCNC. Aumente o passo lateral para pelo menos %.0f%%.',
      [T.Name, Result.EstimatedBytes div 1024, Ceil(Result.RecommendedStepOverPct)]));
end;

end.
