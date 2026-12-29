unit multiphysics_chart;

{ Grafico de series temporais do MultiPhysics (runtime, maquina, circuito):
  varias series com eixo de tempo comum, escala automatica por serie
  (cada serie normalizada na propria faixa, com a faixa na legenda),
  cursor com leitura dos valores e exportacao CSV. Desenho proprio, sem
  TAChart. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Controls, Graphics, multisuite_controls, multisuite_numfmt;

type
  TChartSeries = record
    Name, AUnit: string;
    Color: TColor;
    V: array of Double;
  end;

  TChartMarker = record
    X: Double;
    Text: string;
    Color: TColor;
  end;

  { texto num valor de Y (limite do material) ou num ponto da curva }
  TChartNote = record
    X, Y: Double;
    Text: string;
    Color: TColor;
  end;

  TChartBar = record
    Name, Text: string;
    V: Double;
    Color: TColor;
  end;

  TPhysicsChart = class(TCustomControl)
  private
    FT: array of Double;
    FSeries: array of TChartSeries;
    FCount: Integer;
    FCursorX: Integer;
    FTitle, FXName, FXUnit: string;
    FLogX: Boolean;
    FMarkers: array of TChartMarker;
    FStudy: Boolean;
    FYName, FYUnit, FNote: string;
    FLimits, FPoints: array of TChartNote;
    FBars: array of TChartBar;
    FW, FH: Integer;
    procedure DrawTime(C: TCanvas);
    procedure DrawStudy(C: TCanvas);
    function XPos(T: Double): Double;
    function PlotRect: TRect;
    procedure Range(S: Integer; out Lo, Hi: Double);
  protected
    procedure Paint; override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseLeave; override;
  public
    constructor Create(AOwner: TComponent); override;
    procedure Clear;
    function AddSeries(const AName, AUnit: string; AColor: TColor): Integer;
    { acrescenta uma amostra: tempo e um valor por serie }
    procedure AddSample(T: Double; const Values: array of Double);
    { linha vertical com texto, num valor de X }
    procedure AddMarker(AX: Double; const AText: string; AColor: TColor);
    function MarkerCount: Integer;
    function SampleCount: Integer;
    function SeriesCount: Integer;
    { nome com a unidade; menor, maior e ultimo valor }
    function SeriesLabel(S: Integer): string;
    procedure SeriesInfo(S: Integer; out Lo, Hi, Last: Double);
    function Value(S, I: Integer): Double;
    { eixo Y unico, com graduacao e unidade, para todas as series; Clear desliga }
    procedure SetY(const AName, AUnit: string);
    { linha horizontal, num valor de Y }
    procedure AddLimit(AY: Double; const AText: string; AColor: TColor);
    { ponto marcado na curva }
    procedure AddPoint(AX, AY: Double; const AText: string; AColor: TColor);
    { barras com nome, no lugar das series (depois de SetY) }
    procedure AddBar(const AName: string; V: Double; const AText: string; AColor: TColor);
    function BarCount: Integer;
    function BarValue(I: Integer): Double;
    { frase embaixo do titulo }
    property Note: string read FNote write FNote;
    { desenha em outra superficie, no tamanho pedido (documento) }
    procedure DrawTo(C: TCanvas; AWidth, AHeight: Integer);
    procedure SaveCSV(const FN: string);
    property Title: string read FTitle write FTitle;
    { eixo X: tempo em segundos, a nao ser que SetX diga outra coisa; Clear volta ao tempo }
    procedure SetX(const AName, AUnit: string; ALog: Boolean = False);
  end;

implementation

const
  PALETTE: array[0..5] of TColor = ($00C06020, $002080E0, $0040A040, $003030D0, $00A040A0, $00808020);

constructor TPhysicsChart.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  DoubleBuffered := True;
  Color := clSuiteCard;
  FCursorX := -1;
  SetX('t', 's');
end;

procedure TPhysicsChart.SetX(const AName, AUnit: string; ALog: Boolean);
begin
  FXName := AName; FXUnit := AUnit; FLogX := ALog;
end;

function TPhysicsChart.XPos(T: Double): Double;
begin
  if FLogX then Result := Ln(Max(T, 1e-300)) else Result := T;
end;

procedure TPhysicsChart.Clear;
begin
  SetX('t', 's');
  FT := nil;
  FSeries := nil;
  FMarkers := nil;
  FStudy := False; FYName := ''; FYUnit := ''; FNote := '';
  FLimits := nil; FPoints := nil; FBars := nil;
  FCount := 0;
  Invalidate;
end;

function TPhysicsChart.AddSeries(const AName, AUnit: string; AColor: TColor): Integer;
begin
  Result := Length(FSeries);
  SetLength(FSeries, Result + 1);
  FSeries[Result].Name := AName;
  FSeries[Result].AUnit := AUnit;
  if AColor = clDefault then AColor := PALETTE[Result mod Length(PALETTE)];
  FSeries[Result].Color := AColor;
  SetLength(FSeries[Result].V, Length(FT));
end;

procedure TPhysicsChart.AddSample(T: Double; const Values: array of Double);
var
  S: Integer;
begin
  if FCount >= Length(FT) then
  begin
    SetLength(FT, Max(256, 2 * Length(FT)));
    for S := 0 to High(FSeries) do SetLength(FSeries[S].V, Length(FT));
  end;
  FT[FCount] := T;
  for S := 0 to High(FSeries) do
    if S <= High(Values) then FSeries[S].V[FCount] := Values[S] else FSeries[S].V[FCount] := 0;
  Inc(FCount);
  Invalidate;
end;

procedure TPhysicsChart.AddMarker(AX: Double; const AText: string; AColor: TColor);
begin
  SetLength(FMarkers, Length(FMarkers) + 1);
  FMarkers[High(FMarkers)].X := AX;
  FMarkers[High(FMarkers)].Text := AText;
  FMarkers[High(FMarkers)].Color := AColor;
  Invalidate;
end;

function TPhysicsChart.MarkerCount: Integer; begin Result := Length(FMarkers); end;
function TPhysicsChart.SeriesLabel(S: Integer): string;
begin
  Result := FSeries[S].Name;
  if FSeries[S].AUnit <> '' then Result := Result + ' (' + FSeries[S].AUnit + ')';
end;

procedure TPhysicsChart.SeriesInfo(S: Integer; out Lo, Hi, Last: Double);
var
  I: Integer;
begin
  Lo := 0; Hi := 0; Last := 0;
  if FCount = 0 then Exit;
  Lo := FSeries[S].V[0]; Hi := Lo; Last := FSeries[S].V[FCount - 1];
  for I := 1 to FCount - 1 do begin Lo := Min(Lo, FSeries[S].V[I]); Hi := Max(Hi, FSeries[S].V[I]); end;
end;

function TPhysicsChart.SampleCount: Integer; begin Result := FCount; end;
function TPhysicsChart.SeriesCount: Integer; begin Result := Length(FSeries); end;
function TPhysicsChart.Value(S, I: Integer): Double; begin Result := FSeries[S].V[I]; end;

function TPhysicsChart.PlotRect: TRect;
begin
  Result := Rect(56, 30, FW - 16, FH - 34 - 18 * ((Length(FSeries) + 2) div 3));
end;

procedure TPhysicsChart.Range(S: Integer; out Lo, Hi: Double);
var
  I: Integer;
begin
  Lo := MaxDouble; Hi := -MaxDouble;
  for I := 0 to FCount - 1 do
  begin
    Lo := Min(Lo, FSeries[S].V[I]);
    Hi := Max(Hi, FSeries[S].V[I]);
  end;
  if FCount = 0 then begin Lo := 0; Hi := 1; end;
  if Hi - Lo < 1e-12 * Max(1.0, Abs(Hi)) then begin Lo := Lo - 0.5; Hi := Hi + 0.5; end;
end;

procedure TPhysicsChart.SetY(const AName, AUnit: string);
begin
  FStudy := True; FYName := AName; FYUnit := AUnit;
end;

procedure TPhysicsChart.AddLimit(AY: Double; const AText: string; AColor: TColor);
begin
  SetLength(FLimits, Length(FLimits) + 1);
  with FLimits[High(FLimits)] do begin X := 0; Y := AY; Text := AText; Color := AColor; end;
  Invalidate;
end;

procedure TPhysicsChart.AddPoint(AX, AY: Double; const AText: string; AColor: TColor);
begin
  SetLength(FPoints, Length(FPoints) + 1);
  with FPoints[High(FPoints)] do begin X := AX; Y := AY; Text := AText; Color := AColor; end;
  Invalidate;
end;

procedure TPhysicsChart.AddBar(const AName: string; V: Double; const AText: string; AColor: TColor);
begin
  SetLength(FBars, Length(FBars) + 1);
  FBars[High(FBars)].Name := AName; FBars[High(FBars)].V := V;
  FBars[High(FBars)].Text := AText; FBars[High(FBars)].Color := AColor;
  Invalidate;
end;

function TPhysicsChart.BarCount: Integer; begin Result := Length(FBars); end;
function TPhysicsChart.BarValue(I: Integer): Double; begin Result := FBars[I].V; end;

procedure TPhysicsChart.Paint;
begin
  DrawTo(Canvas, ClientWidth, ClientHeight);
end;

procedure TPhysicsChart.DrawTo(C: TCanvas; AWidth, AHeight: Integer);
begin
  FW := AWidth; FH := AHeight;
  if FStudy then DrawStudy(C) else DrawTime(C);
end;

{ passo 1, 2 ou 5 vezes potencia de 10 }
function NiceStep(Span: Double; Count: Integer): Double;
var
  P: Double;
begin
  Span := Span / Max(1, Count);
  P := Power(10, Floor(Log10(Span)));
  Span := Span / P;
  if Span <= 1 then Result := P
  else if Span <= 2 then Result := 2 * P
  else if Span <= 5 then Result := 5 * P
  else Result := 10 * P;
end;

procedure TPhysicsChart.DrawStudy(C: TCanvas);
var
  R: TRect;
  I, S, X, Y, LX, LY, Idx, HT, TW, Q: Integer;
  X0, X1, Y0, Y1, St, T: Double;
  Txt: string;
  { faixas ja ocupadas pelos nomes das marcas: linha, esquerda, direita }
  Busy: array of array[0..2] of Integer;
  Free_: Boolean;

  function PX(V: Double): Integer;
  begin
    Result := R.Left + Round((V - X0) / (X1 - X0) * (R.Right - R.Left));
  end;

  function PY(V: Double): Integer;
  begin
    Result := R.Bottom - Round(EnsureRange((V - Y0) / (Y1 - Y0), -0.02, 1.02) * (R.Bottom - R.Top));
  end;

  function Num(V, AStep: Double): string;
  begin
    if Abs(V) < 1e-9 * AStep then V := 0;
    if AStep >= 1 then Result := FormatFloat('0', V)
    else if AStep >= 0.001 then Result := FormatFloat('0.' + StringOfChar('0', -Floor(Log10(AStep) + 1e-9)), V)
    else Result := FormatFloat('0.##E+0', V);
  end;

  procedure Fit(V: Double);
  begin
    Y0 := Min(Y0, V); Y1 := Max(Y1, V);
  end;

begin
  C.Brush.Style := bsSolid;
  C.Brush.Color := clSuiteCard;
  C.FillRect(0, 0, FW, FH);
  C.Brush.Style := bsClear;
  C.Pen.Width := 1; C.Pen.Style := psSolid;
  C.Font.Name := SUITE_FONT; C.Font.Size := 9;
  C.Font.Color := clSuiteText;
  C.Font.Style := [fsBold];
  C.TextOut(12, 6, FTitle);
  C.Font.Style := [];
  HT := C.TextHeight('0');
  LY := 6 + HT + 2;
  C.Font.Color := clSuiteMuted;
  if FNote <> '' then begin C.TextOut(12, LY, FNote); Inc(LY, HT + 2); end;
  if (FCount < 2) and (Length(FBars) = 0) then
  begin
    if FNote = '' then C.TextOut(12, LY, 'Sem dados ainda.');
    Exit;
  end;
  Y0 := 0; Y1 := 0;
  for S := 0 to High(FSeries) do for I := 0 to FCount - 1 do Fit(FSeries[S].V[I]);
  for I := 0 to High(FBars) do Fit(FBars[I].V);
  for I := 0 to High(FLimits) do Fit(FLimits[I].Y);
  for I := 0 to High(FPoints) do Fit(FPoints[I].Y);
  if Y1 - Y0 < 1e-30 then Y1 := Y0 + 1;
  { folga para os textos em cima e embaixo da curva }
  T := Y1 - Y0;
  if Y1 > 0 then Y1 := Y1 + 0.12 * T;
  if Y0 < 0 then Y0 := Y0 - 0.12 * T;
  R := Rect(0, LY + HT + 6, FW - 20, FH - 2 * HT - 14);
  if Length(FSeries) > 1 then Dec(R.Bottom, HT + 6);
  St := NiceStep(Y1 - Y0, Max(2, (R.Bottom - R.Top) div 32));
  { margem pela largura dos numeros }
  X := 0;
  for I := Ceil(Y0 / St) to Floor(Y1 / St) do X := Max(X, C.TextWidth(Num(I * St, St)));
  R.Left := 18 + X;
  C.TextOut(12, LY, FYName + ' (' + FYUnit + ')');
  C.Pen.Color := clSuiteBorder;
  for I := Ceil(Y0 / St) to Floor(Y1 / St) do
  begin
    Y := PY(I * St);
    if I = 0 then C.Pen.Color := clSuiteMuted else C.Pen.Color := clSuiteBorder;
    C.Line(R.Left, Y, R.Right, Y);
    Txt := Num(I * St, St);
    C.TextOut(R.Left - 6 - C.TextWidth(Txt), Y - HT div 2, Txt);
  end;
  C.Pen.Color := clSuiteMuted;
  C.Line(R.Left, R.Top, R.Left, R.Bottom);
  if Length(FBars) > 0 then
  begin
    S := (R.Right - R.Left) div Length(FBars);
    for I := 0 to High(FBars) do
    begin
      X := R.Left + S * I + S div 2;
      LX := Min(40, Max(4, S * 3 div 10));
      C.Brush.Style := bsSolid; C.Brush.Color := FBars[I].Color;
      C.FillRect(X - LX, Min(PY(0), PY(FBars[I].V)), X + LX, Max(PY(0), PY(FBars[I].V)) + 1);
      C.Brush.Style := bsClear;
      C.Font.Color := clSuiteText;
      if FBars[I].V >= 0 then Y := PY(FBars[I].V) - HT - 2 else Y := PY(FBars[I].V) + 2;
      C.TextOut(X - C.TextWidth(FBars[I].Text) div 2, Y, FBars[I].Text);
      C.Font.Color := clSuiteMuted;
      { muitos apoios: nomes em duas linhas alternadas }
      Txt := FBars[I].Name;
      while (Length(Txt) > 4) and (C.TextWidth(Txt) > S * 2 - 6) do SetLength(Txt, Length(Txt) - 1);
      Y := R.Bottom + 4;
      if Odd(I) and (C.TextWidth(Txt) > S - 6) then Inc(Y, HT);
      C.TextOut(X - C.TextWidth(Txt) div 2, Y, Txt);
    end;
    Exit;
  end;
  X0 := FT[0]; X1 := FT[FCount - 1];
  if X1 <= X0 then X1 := X0 + 1;
  St := NiceStep(X1 - X0, Max(2, (R.Right - R.Left) div 90));
  for I := Ceil(X0 / St - 1e-9) to Floor(X1 / St + 1e-9) do
  begin
    X := PX(I * St);
    C.Pen.Color := clSuiteBorder;
    C.Line(X, R.Top, X, R.Bottom);
    Txt := Num(I * St, St);
    C.TextOut(Min(X - C.TextWidth(Txt) div 2, FW - 4 - C.TextWidth(Txt)), R.Bottom + 3, Txt);
  end;
  Txt := FXName + ' (' + FXUnit + ')';
  C.TextOut((R.Left + R.Right - C.TextWidth(Txt)) div 2, R.Bottom + 3 + HT, Txt);
  Busy := nil;
  for I := 0 to High(FMarkers) do
  begin
    X := PX(FMarkers[I].X);
    if (X < R.Left - 1) or (X > R.Right + 1) then Continue;
    C.Pen.Color := FMarkers[I].Color; C.Pen.Style := psDash;
    C.Line(X, R.Top, X, R.Bottom);
    C.Pen.Style := psSolid;
    C.Font.Color := FMarkers[I].Color;
    LX := X + 4;
    TW := C.TextWidth(FMarkers[I].Text);
    if LX + TW > R.Right then LX := X - 4 - TW;
    { a primeira linha livre, para nomes proximos nao se cobrirem }
    S := -1;
    repeat
      Inc(S);
      Free_ := True;
      for Q := 0 to High(Busy) do
        if (Busy[Q][0] = S) and (LX < Busy[Q][2] + 6) and (LX + TW + 6 > Busy[Q][1]) then Free_ := False;
    until Free_ or (S >= 4);
    SetLength(Busy, Length(Busy) + 1);
    Busy[High(Busy)][0] := S; Busy[High(Busy)][1] := LX; Busy[High(Busy)][2] := LX + TW;
    C.TextOut(LX, R.Top + 1 + S * HT, FMarkers[I].Text);
  end;
  for I := 0 to High(FLimits) do
  begin
    Y := PY(FLimits[I].Y);
    C.Pen.Color := FLimits[I].Color; C.Pen.Style := psDash;
    C.Line(R.Left, Y, R.Right, Y);
    C.Pen.Style := psSolid;
    C.Font.Color := FLimits[I].Color;
    C.TextOut(R.Right - C.TextWidth(FLimits[I].Text) - 4, Y - HT - 1, FLimits[I].Text);
  end;
  LX := 12;
  for S := 0 to High(FSeries) do
  begin
    { linhas iguais (apoios simetricos): a de baixo e mais larga e continua a vista }
    C.Pen.Color := FSeries[S].Color; C.Pen.Width := 2 + 3 * Min(2, High(FSeries) - S);
    for I := 0 to FCount - 1 do
      if I = 0 then C.MoveTo(PX(FT[I]), PY(FSeries[S].V[I])) else C.LineTo(PX(FT[I]), PY(FSeries[S].V[I]));
    C.Pen.Width := 1;
    if Length(FSeries) < 2 then Continue;
    C.Brush.Style := bsSolid; C.Brush.Color := FSeries[S].Color;
    LY := FH - HT - 5;
    C.FillRect(LX, LY + 3, LX + 10, LY + 13);
    C.Brush.Style := bsClear; C.Font.Color := clSuiteText;
    C.TextOut(LX + 14, LY, FSeries[S].Name);
    Inc(LX, 14 + C.TextWidth(FSeries[S].Name) + 18);
  end;
  for I := 0 to High(FPoints) do
  begin
    X := PX(FPoints[I].X); Y := PY(FPoints[I].Y);
    C.Brush.Style := bsSolid; C.Brush.Color := FPoints[I].Color; C.Pen.Color := clSuiteCard;
    C.Ellipse(X - 5, Y - 5, X + 6, Y + 6);
    { do lado em que ha espaco, com fundo para a curva nao riscar o texto }
    C.Brush.Color := clSuiteCard; C.Font.Color := FPoints[I].Color;
    LX := C.TextWidth(FPoints[I].Text);
    if X + 10 + LX < R.Right then C.TextOut(X + 10, Min(Y + 2, R.Bottom - HT - 1), FPoints[I].Text)
    else C.TextOut(Max(R.Left + 2, X - 10 - LX), Max(R.Top, Y - HT), FPoints[I].Text);
    C.Brush.Style := bsClear;
  end;
  LX := 0;
  if (FCursorX >= R.Left) and (FCursorX <= R.Right) and (C = Canvas) then
  begin
    C.Pen.Color := clSuiteMuted; C.Pen.Style := psDot;
    C.Line(FCursorX, R.Top, FCursorX, R.Bottom);
    C.Pen.Style := psSolid;
    T := X0 + (FCursorX - R.Left) / (R.Right - R.Left) * (X1 - X0);
    Idx := 0;
    while (Idx < FCount - 1) and (FT[Idx] < T) do Inc(Idx);
    Txt := FXName + ' = ' + FormatFloat('0.###', FT[Idx]) + ' ' + FXUnit;
    for S := 0 to High(FSeries) do
      Txt := Txt + '   ' + FSeries[S].Name + ' = ' + FormatFloat('0.####', FSeries[S].V[Idx]) + ' ' + FYUnit;
    C.Font.Color := clSuiteText;
    C.TextOut(Max(R.Left, R.Right - C.TextWidth(Txt)), 6, Txt);
  end;
end;

procedure TPhysicsChart.DrawTime(C: TCanvas);
var
  R: TRect;
  S, I, X, Y, LX, LY, Idx: Integer;
  Lo, Hi, T0, T1: Double;
  Txt: string;
begin
  C.Brush.Style := bsSolid;
  C.Brush.Color := clSuiteCard;
  C.FillRect(0, 0, FW, FH);
  C.Font.Name := SUITE_FONT;
  C.Font.Size := 9;
  C.Font.Color := clSuiteText;
  C.Font.Style := [fsBold];
  C.TextOut(12, 6, FTitle);
  C.Font.Style := [];
  R := PlotRect;
  C.Pen.Color := clSuiteBorder;
  C.Brush.Style := bsClear;
  C.Rectangle(R);
  for I := 1 to 3 do
    C.Line(R.Left, R.Top + (R.Bottom - R.Top) * I div 4, R.Right, R.Top + (R.Bottom - R.Top) * I div 4);
  if FCount < 2 then
  begin
    C.Font.Color := clSuiteMuted;
    C.TextOut(R.Left + 12, R.Top + 12, 'Sem dados ainda.');
    Exit;
  end;
  T0 := XPos(FT[0]); T1 := XPos(FT[FCount - 1]);
  if T1 <= T0 then T1 := T0 + 1;
  C.Font.Color := clSuiteMuted;
  C.TextOut(R.Left, R.Bottom + 4, FXName + ' = ' + FormatFloat('0.###', FT[0]) + ' ' + FXUnit);
  Txt := FormatFloat('0.###', FT[FCount - 1]) + ' ' + FXUnit;
  C.TextOut(R.Right - C.TextWidth(Txt), R.Bottom + 4, Txt);
  for S := 0 to High(FSeries) do
  begin
    Range(S, Lo, Hi);
    C.Pen.Color := FSeries[S].Color;
    C.Pen.Width := 2;
    for I := 0 to FCount - 1 do
    begin
      X := R.Left + Round((XPos(FT[I]) - T0) / (T1 - T0) * (R.Right - R.Left));
      Y := R.Bottom - Round((FSeries[S].V[I] - Lo) / (Hi - Lo) * (R.Bottom - R.Top));
      if I = 0 then C.MoveTo(X, Y) else C.LineTo(X, Y);
    end;
    C.Pen.Width := 1;
    { legenda com faixa }
    LX := 12 + (S mod 3) * ((FW - 24) div 3);
    LY := R.Bottom + 22 + 18 * (S div 3);
    C.Brush.Style := bsSolid;
    C.Brush.Color := FSeries[S].Color;
    C.FillRect(LX, LY + 4, LX + 10, LY + 14);
    C.Brush.Style := bsClear;
    C.Font.Color := clSuiteText;
    Txt := Format('%s [%s .. %s %s]', [FSeries[S].Name, FormatFloat('0.###', Lo), FormatFloat('0.###', Hi), FSeries[S].AUnit]);
    C.TextOut(LX + 14, LY, Txt);
  end;
  for I := 0 to High(FMarkers) do
  begin
    X := R.Left + Round((XPos(FMarkers[I].X) - T0) / (T1 - T0) * (R.Right - R.Left));
    if (X < R.Left) or (X > R.Right) then Continue;
    C.Pen.Color := FMarkers[I].Color;
    C.Pen.Style := psDash;
    C.Line(X, R.Top, X, R.Bottom);
    C.Pen.Style := psSolid;
    C.Font.Color := FMarkers[I].Color;
    { um texto por linha: marcas proximas nao se cobrem }
    LX := X + 5;
    if LX + C.TextWidth(FMarkers[I].Text) > R.Right then LX := X - 5 - C.TextWidth(FMarkers[I].Text);
    C.TextOut(Max(R.Left + 2, LX), R.Bottom - 20 - 17 * I, FMarkers[I].Text);
  end;
  { cursor }
  if (FCursorX >= R.Left) and (FCursorX <= R.Right) then
  begin
    C.Pen.Color := clSuiteMuted;
    C.Pen.Style := psDot;
    C.Line(FCursorX, R.Top, FCursorX, R.Bottom);
    C.Pen.Style := psSolid;
    Idx := 0;
    while (Idx < FCount - 1) and (XPos(FT[Idx]) < T0 + (FCursorX - R.Left) / (R.Right - R.Left) * (T1 - T0)) do Inc(Idx);
    Txt := FXName + '=' + FormatFloat('0.###', FT[Idx]) + ' ' + FXUnit;
    for S := 0 to High(FSeries) do
      Txt := Txt + '  ' + FSeries[S].Name + '=' + FormatFloat('0.###', FSeries[S].V[Idx]);
    C.Font.Color := clSuiteText;
    C.TextOut(R.Left + 6, R.Top + 4, Txt);
  end;
end;

procedure TPhysicsChart.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseMove(Shift, X, Y);
  FCursorX := X;
  Invalidate;
end;

procedure TPhysicsChart.MouseLeave;
begin
  inherited MouseLeave;
  FCursorX := -1;
  Invalidate;
end;

procedure TPhysicsChart.SaveCSV(const FN: string);
var
  L: TStringList;
  S, I: Integer;
  Line: string;
begin
  L := TStringList.Create;
  try
    if Length(FBars) > 0 then
    begin
      L.Add(';' + FYName + ' [' + FYUnit + ']');
      for I := 0 to High(FBars) do L.Add(FBars[I].Name + ';' + FloatToStr(FBars[I].V, InvariantFS));
      L.SaveToFile(FN);
      Exit;
    end;
    Line := FXName + ' [' + FXUnit + ']';
    for S := 0 to High(FSeries) do Line := Line + ';' + FSeries[S].Name + ' [' + FSeries[S].AUnit + ']';
    L.Add(Line);
    for I := 0 to FCount - 1 do
    begin
      Line := FloatToStr(FT[I], InvariantFS);
      for S := 0 to High(FSeries) do Line := Line + ';' + FloatToStr(FSeries[S].V[I], InvariantFS);
      L.Add(Line);
    end;
    L.SaveToFile(FN);
  finally
    L.Free;
  end;
end;

end.
