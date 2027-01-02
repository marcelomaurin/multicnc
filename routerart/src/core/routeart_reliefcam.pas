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

  { andamento de 0 a 100; ACancel = True interrompe com ERAReliefCancelled }
  TRAReliefProgress = procedure(APercent: Integer; var ACancel: Boolean) of object;
  ERAReliefCancelled = class(Exception);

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
  const Opts: TRAReliefCamOptions; AProgress: TRAReliefProgress = nil): TRAReliefEstimate;

implementation

type
  TFootprintCell = record
    DCol, DRow: Integer;
    H: Double;
  end;
  TFootprint = array of TFootprintCell;

  TTipTable = record
    Valid: Boolean;
    DX, DY: Double;
    Cells: TFootprint;
    Offs: array of Integer;     { deslocamento da celula em Map.Data }
    Reach: Integer;             { alcance em celulas }
  end;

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

{ altura da fresa em cada celula para um deslocamento (DX, DY) dentro da celula.
  Ao longo de uma linha o deslocamento quase nunca muda: a tabela e reaproveitada }
procedure PrepareTable(var Tb: TTipTable; Map: TRAHeightMap; const FP: TFootprint;
  const Tool: TMRTool; DX, DY: Double);
var
  I, N: Integer;
  RX, RY, Rad, Rad2, D2, H, TanH: Double;
begin
  if Tb.Valid and (Abs(DX - Tb.DX) < 1e-9) and (Abs(DY - Tb.DY) < 1e-9) then Exit;
  Rad := Max(0.05, Tool.Diameter / 2.0);
  Rad2 := Rad * Rad;
  if Tool.Kind in [tkVBit, tkEngrave] then
    TanH := Tan(DegToRad(Max(5.0, Tool.Angle) / 2.0))
  else
    TanH := 1.0;
  SetLength(Tb.Cells, Length(FP));
  SetLength(Tb.Offs, Length(FP));
  N := 0;
  Tb.Reach := 0;
  for I := 0 to High(FP) do
  begin
    RX := FP[I].DCol * Map.CellSize - DX;
    RY := FP[I].DRow * Map.CellSize - DY;
    D2 := RX * RX + RY * RY;
    { a celula sob a ponta sempre conta, com distancia zero: sem isso uma fresa
      mais fina que a celula nao acha nenhuma, e a fresa V desce demais }
    if (FP[I].DCol = 0) and (FP[I].DRow = 0) then D2 := 0.0
    else if D2 > Rad2 + 1e-9 then Continue;
    case Tool.Kind of
      tkBallNose: H := Rad - Sqrt(Max(0.0, Rad2 - D2));
      tkVBit, tkEngrave: H := Sqrt(D2) / TanH;
    else
      H := 0.0;
    end;
    Tb.Cells[N].DCol := FP[I].DCol;
    Tb.Cells[N].DRow := FP[I].DRow;
    Tb.Cells[N].H := H;
    Tb.Offs[N] := FP[I].DRow * Map.Cols + FP[I].DCol;
    Tb.Reach := Max(Tb.Reach, Max(Abs(FP[I].DCol), Abs(FP[I].DRow)));
    Inc(N);
  end;
  SetLength(Tb.Cells, N);
  SetLength(Tb.Offs, N);
  Tb.DX := DX; Tb.DY := DY;
  Tb.Valid := True;
end;

function TipZAt(Map: TRAHeightMap; const FP: TFootprint; const Tool: TMRTool;
  X, Y: Double; var Tb: TTipTable): Double;
var
  Col, Row, C, R, I, Base: Integer;
  Best, V: Double;
begin
  Col := Round((X - Map.OriginX) / Map.CellSize - 0.5);
  Row := Round((Y - Map.OriginY) / Map.CellSize - 0.5);
  PrepareTable(Tb, Map, FP, Tool, X - Map.ColToX(Col), Y - Map.RowToY(Row));
  Best := -1e9;
  if (Col >= Tb.Reach) and (Row >= Tb.Reach) and (Col < Map.Cols - Tb.Reach) and
     (Row < Map.Rows - Tb.Reach) then
  begin
    { fresa inteira dentro do mapa: sem conferir a borda }
    Base := Row * Map.Cols + Col;
    for I := 0 to High(Tb.Cells) do
    begin
      V := Map.Data[Base + Tb.Offs[I]] - Tb.Cells[I].H;
      if V > Best then Best := V;
    end;
  end
  else
    for I := 0 to High(Tb.Cells) do
    begin
      C := Col + Tb.Cells[I].DCol;
      R := Row + Tb.Cells[I].DRow;
      { fora da imagem a altura e o topo do material }
      if (C < 0) or (C >= Map.Cols) or (R < 0) or (R >= Map.Rows) then V := -Tb.Cells[I].H
      else V := Map.Data[R * Map.Cols + C] - Tb.Cells[I].H;
      if V > Best then Best := V;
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

function ReliefLineCount(Span, Diameter, StepPct: Double): Integer;
begin
  Result := Max(1, Ceil(Span / Max(0.05, Diameter * StepPct / 100.0)) + 1);
end;

{ menor passo lateral inteiro (%) com que as linhas cabem no limite; 100 = nenhum }
function StepOverToFit(Span, Diameter, StepPct, BytesPerLine: Double; MaxBytes: Int64): Double;
var
  Pct: Integer;
begin
  for Pct := Floor(StepPct) + 1 to 95 do
    if ReliefLineCount(Span, Diameter, Pct) * BytesPerLine <= MaxBytes then Exit(Pct);
  Result := 100.0;
end;

function LimitMessage(const AName, AWhat: string; Bytes: Int64; StepPct: Double): string;
begin
  Result := Format('%s: percurso %s (%d KB) passa do limite do MultiCNC. ',
    [AName, AWhat, Bytes div 1024]);
  if StepPct <= 95.0 then
    Result := Result + Format('Aumente o passo lateral para pelo menos %d%%.', [Ceil(StepPct)])
  else
    Result := Result + 'So aumentar o passo lateral nao basta: use fresa maior ou relevo menor.';
end;

function RAReliefEstimate(P: TMRProject; Map: TRAHeightMap; const Tool: TMRTool;
  const Opts: TRAReliefCamOptions): TRAReliefEstimate;
var
  StepPct, StepAlong, LineSpan, ScanLen, DepthMm, StepDown: Double;
  NLines, NSamples, NLevels: Integer;
  MaxBytes: Int64;
begin
  Result := Default(TRAReliefEstimate);
  if (Map = nil) or (Map.Cols <= 0) or (Map.Rows <= 0) or (Map.CellSize <= 0) then Exit;
  StepPct := EffectiveStepOverPct(Opts);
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
  NLines := ReliefLineCount(LineSpan, Tool.Diameter, StepPct);
  NSamples := Max(2, Ceil(ScanLen / StepAlong) + 1);
  DepthMm := Max(0.1, Map.DepthMm);
  if Opts.Mode = rcmRoughing then
  begin
    StepDown := Max(0.1, Tool.StepDown);
    NLevels := Max(1, Ceil(DepthMm / StepDown));
    Result.MoveCount := NLevels * NLines * 8;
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
    Result.RecommendedStepOverPct := StepOverToFit(LineSpan, Tool.Diameter, StepPct,
      Result.EstimatedBytes / NLines, MaxBytes)
  else
    Result.RecommendedStepOverPct := StepPct;
end;

function RAGenerateReliefToolpath(P: TMRProject; Map: TRAHeightMap; T: TMRToolpath;
  const Opts: TRAReliefCamOptions; AProgress: TRAReliefProgress): TRAReliefEstimate;
var
  Errors: TStringList;
  Tool: TMRTool;
  FP: TFootprint;
  Tb: TTipTable;
  MList: TMoveList;
  StepOver, StepAlong, Tol, Allow, TravelZ, StepDown, ZLev, MinZ: Double;
  X0, Y0, X1, Y1, PrimaryPos, SecPos, ZVal: Double;
  NLines, NSamples, LI, SI, LevelI, NLevels: Integer;
  Fwd, Cutting: Boolean;
  LinePts, SimpPts: TMRMoves;
  Drop, Dist: Double;
  TipGrid: array of Double;
  I, RunCount: Integer;
  MaxBytes: Int64;

  procedure Report(Line: Integer);
  var Stop: Boolean;
  begin
    if not Assigned(AProgress) then Exit;
    Stop := False;
    AProgress(Line * 100 div NLines, Stop);
    if Stop then raise ERAReliefCancelled.Create('Calculo cancelado.');
  end;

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

  { so volta a valer se o calculo inteiro der certo }
  T.Dirty := True;
  Tool := P.Tools[T.Tool];
  if Tool.Kind = tkDrill then
    raise Exception.Create(T.Name + ': broca nao faz relevo; escolha uma fresa');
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
    raise Exception.Create(LimitMessage(T.Name, 'estimado', Result.EstimatedBytes,
      Result.RecommendedStepOverPct));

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
  Tb := Default(TTipTable);
  InitMoves(MList, NLines * 16);

  if Opts.Mode = rcmRoughing then
  begin
    Allow := Max(0.0, Opts.AllowanceMm);
    StepDown := Max(0.1, Tool.StepDown);
    SetLength(TipGrid, NLines * NSamples);
    MinZ := 0.0;
    for LI := 0 to NLines - 1 do
    begin
      Report(LI);
      for SI := 0 to NSamples - 1 do
      begin
        ZVal := Min(0.0, TipZAt(Map, FP, Tool, SampleX(LI, SI), SampleY(LI, SI), Tb) + Allow);
        TipGrid[LI * NSamples + SI] := ZVal;
        if ZVal < MinZ then MinZ := ZVal;
      end;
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
          RunCount := 0;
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
                RunCount := 0;
              end
              else if RunCount = 0 then
              begin
                AddMove(MList, PrimaryPos, SecPos, ZLev, False, Tool.Feed);
                RunCount := 1;
              end
              else
              begin
                { mesma linha e mesmo Z: so estica o ultimo trecho }
                MList.Items[MList.Count - 1].X := PrimaryPos;
                MList.Items[MList.Count - 1].Y := SecPos;
              end;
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
      Report(LI);
      Fwd := not Odd(LI);
      for I := 0 to NSamples - 1 do
      begin
        if Fwd then SI := I else SI := NSamples - 1 - I;
        PrimaryPos := SampleX(LI, SI);
        SecPos := SampleY(LI, SI);
        LinePts[I].X := PrimaryPos;
        LinePts[I].Y := SecPos;
        LinePts[I].Z := TipZAt(Map, FP, Tool, PrimaryPos, SecPos, Tb);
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

  { parede ingreme: a fresa desce de ponta. A parte vertical da descida nunca
    passa do avanco de mergulho; em rampa suave o avanco de corte fica inteiro }
  if Tool.Plunge > 0 then
    for I := 1 to MList.Count - 1 do
      if not MList.Items[I].Rapid and (MList.Items[I].Z < MList.Items[I - 1].Z - 1e-6) then
      begin
        Drop := MList.Items[I - 1].Z - MList.Items[I].Z;
        Dist := Sqrt(Sqr(MList.Items[I].X - MList.Items[I - 1].X) +
          Sqr(MList.Items[I].Y - MList.Items[I - 1].Y) + Sqr(Drop));
        MList.Items[I].F := Min(MList.Items[I].F, Tool.Plunge * Dist / Drop);
      end;

  { estimativa real a partir dos movimentos gerados, com o mergulho no avanco dele }
  SetLength(MList.Items, MList.Count);
  Result.MoveCount := MList.Count;
  MRMovesLength(MList.Items, Result.CutLengthMm, Result.RapidLengthMm);
  Result.EstimatedSeconds := Result.RapidLengthMm / 3000.0 * 60.0;
  for I := 1 to MList.Count - 1 do
    if not MList.Items[I].Rapid and (MList.Items[I].F > 0) then
      Result.EstimatedSeconds := Result.EstimatedSeconds + 60.0 / MList.Items[I].F *
        Sqrt(Sqr(MList.Items[I].X - MList.Items[I - 1].X) +
             Sqr(MList.Items[I].Y - MList.Items[I - 1].Y) +
             Sqr(MList.Items[I].Z - MList.Items[I - 1].Z));
  Result.EstimatedBytes := Int64(Result.MoveCount) * RA_RELIEF_BYTES_PER_MOVE;
  Result.ExceedsLimit := Result.EstimatedBytes > MaxBytes;
  if Result.ExceedsLimit then
  begin
    { 10% de folga: o tamanho de cada linha muda um pouco com o passo }
    if Opts.ScanDir = rsdX then SecPos := Map.HeightMm else SecPos := Map.WidthMm;
    Result.RecommendedStepOverPct := StepOverToFit(SecPos, Tool.Diameter,
      EffectiveStepOverPct(Opts), Result.EstimatedBytes / NLines * 1.1, MaxBytes);
    raise Exception.Create(LimitMessage(T.Name, 'gerado', Result.EstimatedBytes,
      Result.RecommendedStepOverPct));
  end;

  T.Moves := MList.Items;
  T.Dirty := False;
end;

end.
