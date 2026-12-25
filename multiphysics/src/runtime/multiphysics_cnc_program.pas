unit multiphysics_cnc_program;

{ Programa de G-code numa maquina CNC virtual: percorre G0, G1, G2 e G3 e
  confere, linha por linha, curso dos eixos, velocidade maxima e torque dos
  motores de passo. Nao move maquina nem abre porta: e so calculo.

  Erro de curso: o alvo passa do limite do eixo. Aviso de perto do limite:
  fica dentro do curso, mas a menos de NearMM da ponta. Passo perdido: o torque
  disponivel na velocidade do eixo nao vence a carga mais a aceleracao.
  Tempo: rampa trapezoidal, com parada nas quinas de mais de 10 graus.
  ESTIMATIVA. }

{$mode objfpc}{$H+}

interface

uses Classes, SysUtils, Math, multisuite_numfmt;

type
  TCNCAxis = record
    MinMM, MaxMM: Double;
    MaxSpeed: Double;         { mm/min }
    Accel: Double;            { mm/s2 }
    Torque: Double;           { N.m, parado }
    NoLoadSpeed: Double;      { mm/min em que o torque chega a zero }
    LoadTorque: Double;       { N.m: atrito, peso e corte }
    AccelTorque: Double;      { N.m gastos para acelerar a Accel }
    Locked: Boolean;          { falha: eixo travado }
  end;

  TCNCIssueKind = (ciOverTravel, ciNearLimit, ciLostSteps, ciSpeed, ciUnsupported, ciSpindle);
  TCNCIssue = record
    Kind: TCNCIssueKind;
    Line: Integer;
    Text: string;
  end;

  TCNCPoint = record
    X, Y, Z: Double;          { mm }
    Rapid: Boolean;
    Line: Integer;
    Time: Double;             { s, no fim do trecho }
  end;

  TCNCSetup = record
    Axes: array[0..2] of TCNCAxis;
    NearMM: Double;
    RapidSpeed: Double;       { mm/min }
    { posicao da peca na maquina: zero do programa em coordenadas de maquina }
    Offset: array[0..2] of Double;
  end;

  TCNCProgramResult = record
    Points: array of TCNCPoint;
    Issues: array of TCNCIssue;
    Errors, Warnings: Integer;
    Lines, Moves: Integer;
    TotalTime, CutLength, RapidLength: Double;
    MinP, MaxP: array[0..2] of Double;   { envolvente em coordenadas de maquina }
    Message: string;
  end;

function DefaultCNCSetup: TCNCSetup;
function RunCNCProgram(const Text: string; const Setup: TCNCSetup): TCNCProgramResult;
function CNCIssueIsError(K: TCNCIssueKind): Boolean;

const
  CNC_AXIS: array[0..2] of string = ('X', 'Y', 'Z');

implementation

function DefaultCNCSetup: TCNCSetup;
var
  I: Integer;
begin
  FillChar(Result, SizeOf(Result), 0);
  for I := 0 to 2 do
    with Result.Axes[I] do
    begin
      MinMM := 0; MaxMM := 300; MaxSpeed := 3000; Accel := 200;
      Torque := 1.2; NoLoadSpeed := 9000; LoadTorque := 0.2; AccelTorque := 0.1;
    end;
  Result.Axes[2].MinMM := -100; Result.Axes[2].MaxMM := 0; Result.Axes[2].MaxSpeed := 1000;
  Result.NearMM := 2;
  Result.RapidSpeed := 3000;
  Result.Offset[0] := 20; Result.Offset[1] := 20; Result.Offset[2] := -20;
end;

function CNCIssueIsError(K: TCNCIssueKind): Boolean;
begin
  Result := K in [ciOverTravel, ciLostSteps, ciUnsupported];
end;

function RunCNCProgram(const Text: string; const Setup: TCNCSetup): TCNCProgramResult;
var
  R: TCNCProgramResult;
  L: TStringList;
  Pos3, Tgt, C, Dir, PrevDir: array[0..2] of Double;
  Reported: array[0..2, TCNCIssueKind] of Boolean;
  I, A, K, N, Motion, PlaneU, PlaneV: Integer;
  Feed, Scale, Rad, S1, Spindle: Double;
  Abs_, HasMove, HasAxis, HasRad, Stopped, Done, SpindleWarned: Boolean;
  Line: string;
  IJK: array[0..2] of Double;
  A0, A1, H, DU, DV, T: Double;
  Q: array[0..2] of Double;

  procedure Issue(Kind: TCNCIssueKind; const Msg: string);
  var
    M: Integer;
  begin
    if CNCIssueIsError(Kind) then Inc(R.Errors) else Inc(R.Warnings);
    M := Length(R.Issues);
    if M >= 500 then Exit;
    SetLength(R.Issues, M + 1);
    R.Issues[M].Kind := Kind;
    R.Issues[M].Line := I + 1;
    R.Issues[M].Text := Format('Linha %d: %s', [I + 1, Msg]);
  end;

  { trecho reto ate Q (coordenadas do programa, mm) }
  procedure MoveTo(Rapid: Boolean);
  var
    D: array[0..2] of Double;
    Len, V, VA, Lim, Avail, Need, Dot, Acc, Ramp: Double;
    X, M: Integer;
  begin
    Len := 0;
    for X := 0 to 2 do begin D[X] := Q[X] - Pos3[X]; Len := Len + Sqr(D[X]); end;
    Len := Sqrt(Len);
    if Len < 1e-9 then Exit;
    if Rapid then V := Setup.RapidSpeed else V := Feed;
    Dot := 0;
    for X := 0 to 2 do begin Dir[X] := D[X] / Len; Dot := Dot + Dir[X] * PrevDir[X]; end;
    { nenhum eixo passa da propria velocidade maxima: o conjunto desacelera junto }
    Lim := V;
    for X := 0 to 2 do
      if Abs(Dir[X]) > 1e-9 then Lim := Min(Lim, Setup.Axes[X].MaxSpeed / Abs(Dir[X]));
    if (Lim < V - 1e-6) and not Rapid then
      for X := 0 to 2 do
        if (Abs(Dir[X]) * V > Setup.Axes[X].MaxSpeed + 1e-6) and not Reported[X, ciSpeed] then
        begin
          Reported[X, ciSpeed] := True;
          Issue(ciSpeed, Format('o avanco F%.0f pede %.0f mm/min no eixo %s, que chega a %.0f; o corte fica mais lento que o programado',
            [V, Abs(Dir[X]) * V, CNC_AXIS[X], Setup.Axes[X].MaxSpeed]));
        end;
    V := Lim;
    Acc := 1e9;
    for X := 0 to 2 do
    begin
      if Abs(D[X]) < 1e-9 then Continue;
      if Setup.Axes[X].Accel > 0 then Acc := Min(Acc, Setup.Axes[X].Accel / Abs(Dir[X]));
      { curso }
      A := X;
      H := Q[X] + Setup.Offset[X];
      if (H < Setup.Axes[X].MinMM - 1e-6) or (H > Setup.Axes[X].MaxMM + 1e-6) then
      begin
        if not Reported[X, ciOverTravel] then
        begin
          if H > Setup.Axes[X].MaxMM then
            Issue(ciOverTravel, Format('o eixo %s vai a %.2f mm e o curso acaba em %.2f mm (passa %.2f mm)', [CNC_AXIS[X], H, Setup.Axes[X].MaxMM, H - Setup.Axes[X].MaxMM]))
          else
            Issue(ciOverTravel, Format('o eixo %s vai a %.2f mm e o curso comeca em %.2f mm (passa %.2f mm)', [CNC_AXIS[X], H, Setup.Axes[X].MinMM, Setup.Axes[X].MinMM - H]));
        end;
        Reported[X, ciOverTravel] := True;
      end
      else
      begin
        Reported[X, ciOverTravel] := False;   { voltou para dentro: outro estouro e outra ocorrencia }
        if ((H < Setup.Axes[X].MinMM + Setup.NearMM) or (H > Setup.Axes[X].MaxMM - Setup.NearMM)) then
        begin
          if not Reported[X, ciNearLimit] then
            Issue(ciNearLimit, Format('o eixo %s chega a %.2f mm, a menos de %.1f mm do fim do curso', [CNC_AXIS[X], H, Setup.NearMM]));
          Reported[X, ciNearLimit] := True;
        end;
      end;
      { torque na velocidade do trecho }
      VA := Abs(Dir[X]) * V;
      Avail := Setup.Axes[X].Torque;
      if Setup.Axes[X].NoLoadSpeed > 0 then Avail := Avail * Max(0.0, 1 - VA / Setup.Axes[X].NoLoadSpeed);
      Need := Setup.Axes[X].LoadTorque + Setup.Axes[X].AccelTorque;
      if (Setup.Axes[X].Locked or (Need > Avail)) and not Reported[X, ciLostSteps] then
      begin
        Reported[X, ciLostSteps] := True;
        if Setup.Axes[X].Locked then Issue(ciLostSteps, Format('o eixo %s esta travado e perde passos', [CNC_AXIS[X]]))
        else Issue(ciLostSteps, Format('o motor do eixo %s perde passos: a %.0f mm/min tem %.2f N.m e precisa de %.2f N.m', [CNC_AXIS[X], VA, Avail, Need]));
      end;
    end;
    { rampa: parte ou para em cada quina }
    V := V / 60;
    Ramp := 0;
    if Stopped or (Dot < 0.985) then Ramp := V / Acc;
    if V > 0 then
      if Ramp * V > Len then R.TotalTime := R.TotalTime + 2 * Sqrt(Len / Acc) else R.TotalTime := R.TotalTime + Len / V + Ramp;
    Stopped := False;
    if Rapid then R.RapidLength := R.RapidLength + Len else R.CutLength := R.CutLength + Len;
    if not Rapid and (Spindle <= 0) and not SpindleWarned then
    begin
      SpindleWarned := True;
      Issue(ciSpindle, 'corte (G1) com o spindle ou laser desligado');
    end;
    M := Length(R.Points);
    SetLength(R.Points, M + 1);
    R.Points[M].X := Q[0] + Setup.Offset[0]; R.Points[M].Y := Q[1] + Setup.Offset[1]; R.Points[M].Z := Q[2] + Setup.Offset[2];
    R.Points[M].Rapid := Rapid; R.Points[M].Line := I + 1; R.Points[M].Time := R.TotalTime;
    for X := 0 to 2 do
    begin
      Pos3[X] := Q[X]; PrevDir[X] := Dir[X];
      R.MinP[X] := Min(R.MinP[X], Q[X] + Setup.Offset[X]); R.MaxP[X] := Max(R.MaxP[X], Q[X] + Setup.Offset[X]);
    end;
  end;

  { letra e numero; False no fim da linha }
  function NextWord(var P: Integer; out Letter: Char; out V: Double): Boolean;
  var
    B: Integer;
  begin
    Result := False;
    while (P <= Length(Line)) and not (Line[P] in ['A'..'Z']) do Inc(P);
    if P > Length(Line) then Exit;
    Letter := Line[P];
    Inc(P);
    while (P <= Length(Line)) and (Line[P] = ' ') do Inc(P);
    B := P;
    while (P <= Length(Line)) and (Line[P] in ['0'..'9', '.', '-', '+']) do Inc(P);
    Result := TryStrToFloat(Copy(Line, B, P - B), V, InvariantFS);
    if not Result then V := 0;
    Result := True;
  end;

  procedure ReadLine;
  var
    P, G: Integer;
    W: Char;
    V: Double;
    X: Integer;
  begin
    P := 1;
    while NextWord(P, W, V) do
      case W of
        'G':
          begin
            G := Round(V * 10);
            case G of
              0, 10, 20, 30: Motion := G div 10;
              170: begin PlaneU := 0; PlaneV := 1; end;
              180: begin PlaneU := 2; PlaneV := 0; end;
              190: begin PlaneU := 1; PlaneV := 2; end;
              200: Scale := 25.4;
              210: Scale := 1;
              900: Abs_ := True;
              910: Abs_ := False;
              40, 400, 490, 540, 800, 911, 940, 610, 640: ;
              else Issue(ciUnsupported, 'comando G' + FloatToStr(V, InvariantFS) + ' nao e simulado');
            end;
          end;
        'M':
          case Round(V) of
            3, 4: if Spindle <= 0 then Spindle := Max(S1, 1);
            5: Spindle := 0;
            0, 1: Stopped := True;
            2, 30: Done := True;
          end;
        'S': begin S1 := V; if Spindle > 0 then Spindle := V; end;
        'F': Feed := V * Scale;
        'X', 'Y', 'Z':
          begin
            X := Ord(W) - Ord('X');
            if Abs_ then Tgt[X] := V * Scale else Tgt[X] := Pos3[X] + V * Scale;
            HasMove := True; HasAxis := True;
          end;
        'I', 'J', 'K': begin IJK[Ord(W) - Ord('I')] := V * Scale; HasMove := True; end;
        'R': begin Rad := V * Scale; HasRad := True; end;
      end;
    { M3 S1000 na mesma linha, em qualquer ordem }
    if (Spindle > 0) and (S1 > 0) then Spindle := S1;
  end;

begin
  R := Default(TCNCProgramResult);
  L := TStringList.Create;
  try
    L.Text := Text;
    FillChar(Pos3, SizeOf(Pos3), 0); FillChar(Reported, SizeOf(Reported), 0); FillChar(PrevDir, SizeOf(PrevDir), 0);
    { comeca no zero do programa }
    for A := 0 to 2 do begin R.MinP[A] := Setup.Offset[A]; R.MaxP[A] := Setup.Offset[A]; end;
    Motion := 0; Feed := 0; Scale := 1; S1 := 0; Spindle := 0; Abs_ := True; Stopped := True; Done := False;
    SpindleWarned := False;
    PlaneU := 0; PlaneV := 1;
    for I := 0 to L.Count - 1 do
    begin
      if Done then Break;
      Line := UpperCase(L[I]);
      K := Pos(';', Line); if K > 0 then Line := Copy(Line, 1, K - 1);
      while Pos('(', Line) > 0 do
      begin
        K := Pos('(', Line); N := Pos(')', Line);
        if N < K then begin Line := Copy(Line, 1, K - 1); Break; end;
        Delete(Line, K, N - K + 1);
      end;
      Line := Trim(Line);
      if (Line = '') or (Line[1] in ['%', '$']) then Continue;
      Inc(R.Lines);
      for A := 0 to 2 do begin Tgt[A] := Pos3[A]; IJK[A] := 0; end;
      HasMove := False; HasAxis := False; HasRad := False; Rad := 0;
      ReadLine;
      if not (HasMove or HasRad) then Continue;
      Inc(R.Moves);
      if (Motion > 0) and (Feed <= 0) then
      begin
        Issue(ciUnsupported, 'movimento de corte sem avanco (F)');
        Feed := 100;
      end;
      if Motion <= 1 then
      begin
        if not HasAxis then Continue;
        for A := 0 to 2 do Q[A] := Tgt[A];
        MoveTo(Motion = 0);
        Continue;
      end;
      { arco: centro por I/J/K ou por R }
      DU := Tgt[PlaneU] - Pos3[PlaneU]; DV := Tgt[PlaneV] - Pos3[PlaneV];
      if HasRad then
      begin
        T := Sqr(DU) + Sqr(DV);
        if (T < 1e-12) or (4 * Sqr(Rad) < T - 1e-3) then
        begin
          Issue(ciUnsupported, Format('arco com raio %.3f mm nao alcanca o ponto final', [Rad]));
          Continue;
        end;
        H := Sqrt(Max(0.0, Sqr(Rad) - T / 4)) / Sqrt(T);
        if (Motion = 2) = (Rad > 0) then H := -H;
        IJK[PlaneU] := DU / 2 - H * DV; IJK[PlaneV] := DV / 2 + H * DU;
      end;
      C[0] := Pos3[PlaneU] + IJK[PlaneU]; C[1] := Pos3[PlaneV] + IJK[PlaneV];
      Rad := Hypot(IJK[PlaneU], IJK[PlaneV]);
      if (Rad < 1e-9) or (Abs(Hypot(Tgt[PlaneU] - C[0], Tgt[PlaneV] - C[1]) - Rad) > Max(0.02, 0.002 * Rad)) then
      begin
        Issue(ciUnsupported, 'arco com o centro errado: o ponto final nao fica na mesma distancia');
        Continue;
      end;
      A0 := ArcTan2(Pos3[PlaneV] - C[1], Pos3[PlaneU] - C[0]);
      A1 := ArcTan2(Tgt[PlaneV] - C[1], Tgt[PlaneU] - C[0]);
      if Motion = 2 then begin while A1 >= A0 - 1e-9 do A1 := A1 - 2 * Pi; end
      else while A1 <= A0 + 1e-9 do A1 := A1 + 2 * Pi;
      N := EnsureRange(Ceil(Abs(A1 - A0) / DegToRad(6)), 1, 720);
      for A := 0 to 2 do IJK[A] := Pos3[A];
      for K := 1 to N do
      begin
        T := K / N;
        for A := 0 to 2 do Q[A] := IJK[A] + (Tgt[A] - IJK[A]) * T;
        if K < N then
        begin
          Q[PlaneU] := C[0] + Rad * Cos(A0 + (A1 - A0) * T);
          Q[PlaneV] := C[1] + Rad * Sin(A0 + (A1 - A0) * T);
        end;
        MoveTo(False);
      end;
    end;
    if R.Moves = 0 then R.Message := 'O programa nao tem movimento.'
    else if R.Errors > 0 then R.Message := Format('%d erro(s) e %d aviso(s): o programa nao cabe nesta maquina.', [R.Errors, R.Warnings])
    else R.Message := Format('Programa cabe na maquina, com %d aviso(s).', [R.Warnings]);
  finally
    L.Free;
  end;
  Result := R;
end;

end.
