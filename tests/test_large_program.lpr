program test_large_program;
{ Programa grande (mais de 20 MB, como uma foto gravada em linhas): abrir,
  analisar, desenhar o contorno e iniciar. }
{$mode objfpc}{$H+}
uses Classes, SysUtils, Math, multisuite_limits, multisuite_numfmt, multicnc_gcode_analyzer, multicnc_outline,
  multicnc_session, multicnc_types, multicnc_simulator;

const
  ROWS = 900;
  COLS = 1000;

var
  Checks: Integer;
  T0: QWord;

procedure Check(OK: Boolean; const Msg: string);
begin
  Inc(Checks);
  if not OK then raise Exception.Create(Msg);
end;

procedure Lap(const What: string);
begin
  Writeln(Format('  %-28s %6d ms', [What, GetTickCount64 - T0]));
  T0 := GetTickCount64;
end;

{ linhas alternando corte e deslocamento sem laser; a ultima linha e a unica
  que chega a X=190 e Y=180, depois do milionesimo movimento quase }
procedure MakeRaster(const FN: string);
var F: TFileStream; L: TStringList; R, C: Integer; X: Double;
begin
  F := TFileStream.Create(FN, fmCreate); L := TStringList.Create;
  L.LineBreak := #13#10; { mesmo tamanho de arquivo no Windows e no Linux }
  try
    L.Text := '; LaserArt -> MultiCNC'#10'G21'#10'G90'#10'M5'#10'M4 S0'#10'G0 X10.000 Y10.000'#10'G1 X10.100 Y10.000 S500 F3000';
    for R := 0 to ROWS - 1 do begin
      for C := 0 to COLS - 1 do begin
        if Odd(R) then X := 110 - C * 0.1 else X := 10 + C * 0.1;
        L.Add(Format('G1 X%.3f Y%.3f S%d', [X, 10 + R * 0.1, IfThen(Odd(C), 500, 0)], InvariantFS));
      end;
      if L.Count > 50000 then begin L.SaveToStream(F); L.Clear; end;
    end;
    L.Add('G1 X190.000 Y180.000 S500');
    L.Add('M5');
    L.SaveToStream(F);
  finally L.Free; F.Free; end;
end;

var
  FN, Err: string;
  S: TSimulationSession;
  T: TSimulatorTransport;
  Trace: TGCodeTrace;
  W, Path: TStringList;
  Env: TMachineEnvelope;
  R: TGCodeReport;
  B: TGCodeBounds;
  F: TFileStream;
  Seg: TGCodeSegment;
  I, Cuts, Last: Integer;
  Size: Int64;
  Raised: Boolean;
begin
  FN := GetTempFileName(GetTempDir, 'big');
  S := TSimulationSession.Create; Trace := TGCodeTrace.Create; W := TStringList.Create; Path := nil;
  try
    MakeRaster(FN);
    F := TFileStream.Create(FN, fmOpenRead); Size := F.Size; F.Free;
    Check(Size > 20 * 1024 * 1024, 'sample is larger than 20 MB');
    Writeln(Format('Programa de %.1f MB', [Size / 1048576], InvariantFS));
    T0 := GetTickCount64;
    S.LoadFile(FN);
    Check(S.Count > ROWS * COLS, 'every command loaded');
    Check(S.ProgramLines.Count > S.Count, 'source lines kept, with comments');
    Lap('abrir');
    Env := DefaultEnvelope(300, 300, 100);
    R := TGCodeAnalyzer.Analyze(S.ProgramLines, Env, W, Trace);
    Lap('analisar');
    Check((R.Errors = 0) and not R.LimitReached and not R.Incomplete, 'whole program analyzed: ' + W.Text);
    Check(SameValue(R.MaxX, 190, 1e-6) and SameValue(R.MaxY, 180, 1e-6), 'limits reach the last move');
    Check(Trace.Truncated and (Trace.Count > 90000) and (Trace.Count <= 200000), 'drawing uses a sample');
    Check(SameValue(Trace.MaxX, 190, 1e-6) and SameValue(Trace.MinX, 10, 1e-6) and SameValue(Trace.MaxY, 180, 1e-6), 'exact area besides the sample');
    { a amostra cobre o trabalho e tem os dois tipos de movimento }
    Cuts := 0; Last := 0;
    for I := 0 to Trace.Count - 1 do begin
      Seg := Trace.Segment(I);
      Check(Seg.SourceLine > Last, 'sample keeps program order');
      Last := Seg.SourceLine;
      if Odd(Seg.SourceLine) then Inc(Cuts);
    end;
    Check(Last > ROWS * COLS * 0.99, 'sample reaches the end');
    Check((Cuts > Trace.Count * 0.4) and (Cuts < Trace.Count * 0.6), Format('sample is not biased (%d of %d)', [Cuts, Trace.Count]));
    T0 := GetTickCount64;
    Path := BuildOutline(S.ProgramLines, 1000, B);
    Lap('contorno (Outline)');
    Check(SameValue(B.MinX, 10, 1e-6) and SameValue(B.MinY, 10, 1e-6) and
      SameValue(B.MaxX, 190, 1e-6) and SameValue(B.MaxY, 180, 1e-6), 'outline covers the whole program');
    T := TSimulatorTransport.Create; T.DeferredReplies := True;
    Check(S.ConnectTransport(mtLaser, pkGRBL, T, T), 'simulator');
    T0 := GetTickCount64;
    Check(S.Start, 'large program starts: ' + S.LastError);
    Lap('iniciar');
    for I := 1 to 200 do begin S.Poll; S.Tick; end;
    Check((S.State = ssRunning) and (S.Completed > 0), 'lines are being sent');
    S.Stop; S.Disconnect;
    { acima do limite: recusa com o tamanho e mantem o programa aberto }
    I := S.ProgramLines.Count;
    F := TFileStream.Create(FN, fmCreate); F.Size := Int64(MULTICNC_MAX_PROGRAM_BYTES) + 1; F.Free;
    Raised := False; Err := '';
    try S.LoadFile(FN); except on E: Exception do begin Raised := True; Err := E.Message; end; end;
    Check(Raised and (Pos('200 MB', Err) > 0), 'limit message: ' + Err);
    Check(S.ProgramLines.Count = I, 'rejected file does not replace the program');
    Writeln(Format('PASS: %d checks (large program, sample, outline, start, 200 MB limit)', [Checks]));
  finally
    Path.Free; W.Free; Trace.Free; S.Free; DeleteFile(FN);
  end;
end.
