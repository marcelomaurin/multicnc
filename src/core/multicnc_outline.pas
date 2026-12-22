unit multicnc_outline;
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Math, multisuite_numfmt, multicnc_gcode_analyzer;
function BuildOutline(const Source: TStrings; Feed: Double;
  out Bounds: TGCodeBounds): TStringList;
{ em duas partes: medir le o programa inteiro (lento em arquivo grande) e so
  precisa ser feito uma vez, antes de escolher a velocidade }
procedure MeasureOutline(const Source: TStrings; out Bounds: TGCodeBounds; out WorkSystem: string);
function OutlinePath(const Bounds: TGCodeBounds; const WorkSystem: string; Feed: Double): TStringList;
function OutlineFeed(const Bounds: TGCodeBounds; CurrentX, CurrentY: Double): Double;
implementation
uses multicnc_streamer;

function OutlineFeed(const Bounds: TGCodeBounds; CurrentX, CurrentY: Double): Double;
var Distance: Double;
begin
  Distance := Hypot(Bounds.MinX - CurrentX, Bounds.MinY - CurrentY) +
    2 * (BoundsWidth(Bounds) + BoundsHeight(Bounds));
  { Independent from the cutting feed. Round upward so the requested
    constant-speed path, including approach, takes no more than 8 seconds.
    The firmware still enforces its physical speed/acceleration limits. }
  Result := Max(1, Ceil(Distance * 60 / 8));
end;

{ maiusculas, sem espacos nem tabulacoes }
function CompactLine(const S: string): string;
var I, N: Integer;
begin
  Result := '';
  SetLength(Result, Length(S));
  N := 0;
  for I := 1 to Length(S) do
    if not (S[I] in [' ', #9]) then begin Inc(N); Result[N] := UpCase(S[I]); end;
  SetLength(Result, N);
end;

function BuildOutline(const Source: TStrings; Feed: Double;
  out Bounds: TGCodeBounds): TStringList;
var WorkSystem: string;
begin
  MeasureOutline(Source, Bounds, WorkSystem);
  Result := OutlinePath(Bounds, WorkSystem, Feed);
end;

procedure MeasureOutline(const Source: TStrings; out Bounds: TGCodeBounds; out WorkSystem: string);
var Lines, Warnings: TStringList; Env: TMachineEnvelope;
    Report: TGCodeReport; I: Integer; Line, Compact: string; SeenMotion: Boolean;
    Trace: TGCodeTrace;
begin
  Bounds := TGCodeAnalyzer.EmptyBounds;
  if (Source = nil) or (Source.Count = 0) then raise Exception.Create('No program loaded.');
  Lines := TStringList.Create; Warnings := TStringList.Create; Trace := TGCodeTrace.Create;
  try
    SeenMotion := False; WorkSystem := '';
    for I := 0 to Source.Count - 1 do
    begin
      Line := TGCodeStreamer.CleanLine(Source[I]);
      if Line = '' then Continue;
      Compact := CompactLine(Line);
      { Initial zero declarations describe the operator's work origin.
        They are analyzed as zero, but never sent by Outline. Later origin
        changes are left for the analyzer to reject as ambiguous. }
      if not SeenMotion and ((Compact = 'G92X0Y0Z0') or
         (Compact = 'G92X0Y0') or (Compact = 'G92Z0')) then Continue;
      if (Pos('G55', Compact) > 0) or (Pos('G56', Compact) > 0) or
         (Pos('G57', Compact) > 0) or (Pos('G58', Compact) > 0) or
         (Pos('G59', Compact) > 0) then
        raise Exception.Create('Outline requires a single current work origin; G55-G59 are not supported.');
      if Pos('G54', Compact) > 0 then
      begin
        if SeenMotion then raise Exception.Create('Work origin changes after motion: outline unavailable.');
        WorkSystem := 'G54';
      end;
      if (Pos('X', Compact) > 0) or (Pos('Y', Compact) > 0) or
         (Pos('Z', Compact) > 0) then SeenMotion := True;
      Lines.Add(Line);
    end;
    Env := DefaultEnvelope(2000000, 2000000, 2000000);
    Env.MinX := -1000000; Env.MaxX := 1000000;
    Env.MinY := -1000000; Env.MaxY := 1000000;
    Env.MinZ := -1000000; Env.MaxZ := 1000000;
    Env.MaxFeed := 1000000000; Env.RequireSpindleForCut := False;
    Report := TGCodeAnalyzer.Analyze(Lines, Env, Warnings, Trace);
    if Report.Incomplete or Report.LimitReached or (Report.Errors > 0) then
      raise Exception.Create('Cannot determine a reliable outline: ' + Trim(Warnings.Text));
    { limites do programa inteiro: a lista de segmentos pode ser so uma amostra }
    if Trace.HasXY then begin
      Bounds.MinX := Trace.MinX; Bounds.MaxX := Trace.MaxX;
      Bounds.MinY := Trace.MinY; Bounds.MaxY := Trace.MaxY;
      Bounds.HasMotion := True;
    end;
    if not Bounds.HasMotion or
       ((Abs(Bounds.MaxX - Bounds.MinX) < 0.0001) and
        (Abs(Bounds.MaxY - Bounds.MinY) < 0.0001)) then
      raise Exception.Create('No XY extent found in the loaded program.');
  finally Trace.Free; Lines.Free; Warnings.Free; end;
end;

function OutlinePath(const Bounds: TGCodeBounds; const WorkSystem: string; Feed: Double): TStringList;
begin
  if IsNan(Feed) or IsInfinite(Feed) or (Feed <= 0) then
    raise Exception.Create('Invalid outline feed.');
  Result := TStringList.Create;
  try
    Result.Add('M5');
    Result.Add('G21 G90 G94');
    if WorkSystem <> '' then Result.Add(WorkSystem);
    Result.Add(Format('G1 X%.3f Y%.3f F%.3f', [Bounds.MinX, Bounds.MinY, Feed], InvariantFS));
    Result.Add(Format('G1 X%.3f Y%.3f', [Bounds.MaxX, Bounds.MinY], InvariantFS));
    Result.Add(Format('G1 X%.3f Y%.3f', [Bounds.MaxX, Bounds.MaxY], InvariantFS));
    Result.Add(Format('G1 X%.3f Y%.3f', [Bounds.MinX, Bounds.MaxY], InvariantFS));
    Result.Add(Format('G1 X%.3f Y%.3f', [Bounds.MinX, Bounds.MinY], InvariantFS));
    Result.Add('M5');
  except Result.Free; raise; end;
end;
end.
