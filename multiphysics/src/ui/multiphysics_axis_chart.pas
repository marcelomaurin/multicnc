unit multiphysics_axis_chart;

{ Tres paineis com escala de tempo comum. Posição real e comandada
  compartilham a escala vertical. Nenhum acesso a equipamento. }
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Math, Controls, Graphics, aimotionaxis;

type
  TVirtualAxisChart = class(TCustomControl)
  private
    FCurrent, FPrevious: TAIAxisResult;
    FCursorX: Integer;
    FLo, FHi, FDataLo, FDataHi: array[0..2] of Double;
    FEnd: Double;
    procedure RecalculateRanges;
  protected
    procedure Paint; override;
    procedure MouseMove(Shift: TShiftState; X,Y: Integer); override;
    procedure MouseLeave; override;
  public
    constructor Create(AOwner: TComponent); override;
    procedure SetResult(const R: TAIAxisResult);
    procedure KeepComparison;
    procedure Reset;
    procedure ShowEvent;
  end;

{ Velocidade média em janela causal de 20 ms, usando posição real.
  Interpola a posição na borda da janela; não inventa deslocamento. }
function AxisDisplaySpeed(const Samples: TAIAxisSamples; I: Integer): Double;

implementation
uses multisuite_controls, multisuite_i18n, multiphysics_units;

function AtOrBefore(const S: TAIAxisSamples; T: Double): Integer;
var L,H,M: Integer;
begin
  L := 0; H := High(S);
  while L < H do
  begin
    M := (L+H+1) div 2;
    if S[M].TimeS <= T then L := M else H := M-1;
  end;
  Result := L;
end;

function WindowSpeed(const Samples: TAIAxisSamples; I: Integer; var J: Integer): Double;
var T, X, Dt: Double;
begin
  Result := 0;
  if (I <= 0) or (I > High(Samples)) then Exit;
  T := Max(Samples[0].TimeS, Samples[I].TimeS - 0.020);
  while J < I do
  begin
    if Samples[J+1].TimeS>T then Break;
    Inc(J);
  end;
  X := Samples[J].ActualM;
  if J < I then
  begin
    Dt := Samples[J+1].TimeS - Samples[J].TimeS;
    if Dt > 0 then X := X + (Samples[J+1].ActualM-X)*(T-Samples[J].TimeS)/Dt;
  end;
  Dt := Samples[I].TimeS-T;
  if Dt > 0 then Result := (Samples[I].ActualM-X)/Dt;
end;

function AxisDisplaySpeed(const Samples: TAIAxisSamples; I: Integer): Double;
var J: Integer;
begin
  if (I<=0) or (I>High(Samples)) then Exit(0);
  J := AtOrBefore(Samples,Max(Samples[0].TimeS,Samples[I].TimeS-0.020));
  Result := WindowSpeed(Samples,I,J);
end;

function AxisValue(const S: TAIAxisSamples; I, Panel, Series: Integer): Double;
begin
  case Panel of
    0: if Series = 0 then Result := MToMm(S[I].CommandedM) else Result := MToMm(S[I].ActualM);
    1: if Series = 0 then Result := MToMm(S[I].CommandSpeedMS) else Result := MToMm(AxisDisplaySpeed(S,I));
    else if Series = 0 then Result := S[I].RequiredNm else Result := S[I].AvailableNm;
  end;
end;

constructor TVirtualAxisChart.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FCursorX := -1;
end;

procedure TVirtualAxisChart.RecalculateRanges;
var P: Integer; Span: Double;
  procedure Include(const R: TAIAxisResult);
  var I,J,K,WindowJ: Integer; V: Double;
  begin
    if not R.Valid then Exit;
    FEnd := Max(FEnd,R.DurationS);
    WindowJ := 0;
    for I := 0 to High(R.Samples) do
      for J := 0 to 2 do
        for K := 0 to 1 do
        begin
          if (J=1) and (K=1) then V := MToMm(WindowSpeed(R.Samples,I,WindowJ))
          else V := AxisValue(R.Samples,I,J,K);
          FLo[J] := Min(FLo[J],V); FHi[J] := Max(FHi[J],V);
        end;
  end;
begin
  FEnd := 0.000001;
  for P := 0 to 2 do begin FLo[P] := 0; FHi[P] := 0; end;
  Include(FCurrent); Include(FPrevious);
  for P := 0 to 2 do
  begin
    FDataLo[P] := FLo[P]; FDataHi[P] := FHi[P];
    if FHi[P] <= FLo[P] then FHi[P] := FLo[P]+1;
    Span := (FHi[P]-FLo[P])*0.10;
    FLo[P] := FLo[P]-Span;
    FHi[P] := FHi[P]+Span;
  end;
end;

procedure TVirtualAxisChart.SetResult(const R: TAIAxisResult);
begin
  FCurrent := R; FCursorX := -1;
  RecalculateRanges; Invalidate;
end;

procedure TVirtualAxisChart.KeepComparison;
begin
  if not FCurrent.Valid then Exit;
  FPrevious := FCurrent;
  RecalculateRanges; Invalidate;
end;

procedure TVirtualAxisChart.Reset;
begin
  FCurrent := Default(TAIAxisResult);
  FPrevious := Default(TAIAxisResult);
  FCursorX := -1;
  RecalculateRanges; Invalidate;
end;

procedure TVirtualAxisChart.ShowEvent;
var T: Double;
begin
  if FCurrent.Stalled then T := FCurrent.StallTimeS
  else if FCurrent.LimitReached then T := FCurrent.LimitTimeS
  else Exit;
  FCursorX := 58+Round((ClientWidth-76)*T/FEnd); Invalidate;
end;

procedure TVirtualAxisChart.MouseMove(Shift: TShiftState; X,Y: Integer);
begin
  inherited MouseMove(Shift,X,Y);
  FCursorX := X; Invalidate;
end;

procedure TVirtualAxisChart.MouseLeave;
begin
  inherited MouseLeave;
  FCursorX := -1; Invalidate;
end;

procedure TVirtualAxisChart.Paint;
var
  C: TCanvas;
  P, X0,X1,Y0,Y1,H,J,Idx: Integer;
  T: Double;
  PanelTitle, S0,S1, U: string;

  function ValueY(V: Double): Integer;
  begin
    Result := Y1-Round((V-FLo[P])/(FHi[P]-FLo[P])*(Y1-Y0));
  end;

  procedure Tick(V: Double);
  var Y: Integer;
  begin
    Y := ValueY(V);
    C.Pen.Color := clSuiteBorder;
    C.Line(X0-4,Y,X0,Y);
    C.TextOut(4,Y-C.TextHeight('0') div 2,FormatFloat('0.###',V));
  end;

  procedure DrawSeries(const R: TAIAxisResult; Series: Integer; Col: TColor);
  var X,Y,I,LastX: Integer; Time,V: Double;
  begin
    if not R.Valid or (Length(R.Samples)=0) then Exit;
    C.Pen.Color := Col;
    C.Pen.Style := psSolid;
    if (Series=1) and (Col=clSuiteSuccess) then C.Pen.Width := 2
    else C.Pen.Width := 1;
    LastX := Min(X1,X0+Round((X1-X0)*R.DurationS/FEnd));
    for X := X0 to LastX do
    begin
      Time := (X-X0)*FEnd/(X1-X0);
      I := AtOrBefore(R.Samples,Time);
      V := AxisValue(R.Samples,I,P,Series);
      Y := ValueY(V);
      { Traçado por coordenada x: o GTK pode ignorar psDash em caneta
        espessa ou reiniciar o padrão em cada LineTo de um pixel. }
      if (X=X0) or ((Series=1) and (((X-X0) mod 10)>=6)) then C.MoveTo(X,Y)
      else C.LineTo(X,Y);
    end;
    C.Pen.Width := 1;
    C.Pen.Style := psSolid;
  end;

  procedure Marker(Time: Double; Col: TColor; Style: TPenStyle);
  var X: Integer;
  begin
    X := X0+Round(Time/FEnd*(X1-X0));
    C.Pen.Color := Col; C.Pen.Style := Style;
    C.Line(X,Y0,X,Y1); C.Pen.Style := psSolid;
  end;
begin
  C := Canvas; C.Brush.Color := clSuiteCard; C.FillRect(ClientRect);
  if not FCurrent.Valid then Exit;
  if (ClientWidth < 150) or (ClientHeight < 240) then Exit;
  C.Font.Name := SUITE_FONT; C.Font.Size := 9;
  H := (ClientHeight-12) div 3; X0 := 58; X1 := ClientWidth-18;
  for P := 0 to 2 do
  begin
    case P of
      0: begin PanelTitle := SuiteTr('Posição'); S0 := SuiteTr('Comandada'); S1 := SuiteTr('Real'); U := 'mm'; end;
      1: begin PanelTitle := SuiteTr('Velocidade'); S0 := SuiteTr('Comandada'); S1 := SuiteTr('Real (média 20 ms)'); U := 'mm/s'; end;
      else begin PanelTitle := SuiteTr('Torque'); S0 := SuiteTr('Pedido'); S1 := SuiteTr('Disponível'); U := 'N m'; end;
    end;
    Y0 := P*H+40; Y1 := (P+1)*H-20;
    if Y1<=Y0 then Continue;
    C.Font.Color := clSuiteText; C.Brush.Style := bsClear;
    C.TextOut(8,P*H+4,PanelTitle+' ('+U+')');
    if FPrevious.Valid then C.TextOut(X0+100,P*H+4,SuiteTr('Ensaio anterior (cinza)'));
    C.Pen.Color := clSuitePrimary; C.Line(X0,P*H+24,X0+20,P*H+24);
    C.TextOut(X0+24,P*H+17,S0);
    J := X0+35+C.TextWidth(S0);
    C.Pen.Color := clSuiteSuccess; C.Pen.Style := psSolid; C.Pen.Width := 2;
    C.Line(J,P*H+24,J+6,P*H+24); C.Line(J+10,P*H+24,J+16,P*H+24);
    C.Pen.Width := 1; C.TextOut(J+24,P*H+17,S1);
    C.Pen.Color := clSuiteBorder; C.Rectangle(X0,Y0,X1,Y1);
    { A margem é só visual; os rótulos indicam valores dos dados,
      inclusive zero exatamente na sua altura. }
    Tick(0);
    if (FDataLo[P]<0) and (Abs(ValueY(FDataLo[P])-ValueY(0))>=C.TextHeight('0')) then Tick(FDataLo[P]);
    if (FDataHi[P]>0) and (Abs(ValueY(FDataHi[P])-ValueY(0))>=C.TextHeight('0')) then Tick(FDataHi[P]);
    C.TextOut(X0,Y1+2,'0 s');
    C.TextOut(X1-60,Y1+2,FormatFloat('0.###',FEnd)+' s');
    DrawSeries(FPrevious,0,clGray); DrawSeries(FPrevious,1,clGray);
    DrawSeries(FCurrent,0,clSuitePrimary); DrawSeries(FCurrent,1,clSuiteSuccess);
    if FCurrent.Stalled then Marker(FCurrent.StallTimeS,clSuiteDanger,psSolid);
    if FCurrent.LimitReached then Marker(FCurrent.LimitTimeS,clSuiteDanger,psDash);
    if (FCursorX>=X0) and (FCursorX<=X1) then
    begin
      T := (FCursorX-X0)*FEnd/(X1-X0);
      Marker(T,clSuiteMuted,psDot);
      if (Length(FCurrent.Samples)>0) and (T<=FCurrent.DurationS) then
      begin
        Idx := AtOrBefore(FCurrent.Samples,T);
        C.Font.Color := clSuiteText;
        C.TextOut(X0+3,Y0+3,FormatFloat('0.0000',FCurrent.Samples[Idx].TimeS)+' s  '+
          FormatFloat('0.####',AxisValue(FCurrent.Samples,Idx,P,0))+' / '+
          FormatFloat('0.####',AxisValue(FCurrent.Samples,Idx,P,1))+' '+U);
      end;
    end;
    C.Brush.Style := bsSolid;
  end;
end;
end.
