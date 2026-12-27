unit multiproject_dpi;

{ Escala do Windows (125%, 150%, 200%) nas janelas montadas em codigo.

  O programa se declara ciente da escala: o Windows nao amplia a janela, e as
  fontes, em pontos, crescem sozinhas. As medidas em pixels das telas valem para
  100%; sem este ajuste o texto cresce e o botao nao. Chame PJFitDpi no fim do
  construtor de cada janela e PJPx nas medidas calculadas depois disso. }

{$mode objfpc}{$H+}

interface

uses Classes, Types, Forms, Graphics, multisuite_controls;

{ Medida de 100% na escala atual da tela. }
function PJPx(N: Integer): Integer;
{ Amplia a janela e tudo o que ha nela, sem passar da area util da tela. }
procedure PJFitDpi(F: TCustomForm);
{ Largura que o botao precisa para mostrar o texto inteiro. }
function PJButtonNeeds(B: TSuiteButton; HasIcon: Boolean): Integer;
{ Tamanho do texto quebrado em AWidth. }
function PJTextRect(C: TCanvas; const S: string; AWidth: Integer): TRect;

implementation

uses Controls, Math, LCLIntf, LCLType;

function PJPx(N: Integer): Integer;
begin
  Result := Round(N * Screen.PixelsPerInch / 96);
end;

procedure PJFitDpi(F: TCustomForm);
begin
  if Screen.PixelsPerInch = 96 then Exit;
  F.AutoAdjustLayout(lapAutoAdjustForDPI, 96, Screen.PixelsPerInch, F.Width, PJPx(F.Width));
  if Screen.WorkAreaWidth <= 0 then Exit;
  F.Constraints.MinWidth := Min(F.Constraints.MinWidth, Screen.WorkAreaWidth);
  F.Constraints.MinHeight := Min(F.Constraints.MinHeight, Screen.WorkAreaHeight);
  if F.Width > Screen.WorkAreaWidth then F.Width := Screen.WorkAreaWidth;
  if F.Height > Screen.WorkAreaHeight then
  begin
    F.Height := Screen.WorkAreaHeight;
    if F.BorderStyle = bsDialog then F.AutoScroll := True;   { os botoes de baixo continuam alcancaveis }
  end;
end;

function PJButtonNeeds(B: TSuiteButton; HasIcon: Boolean): Integer;
var Bmp: TBitmap;
begin
  { mesma conta de TSuiteButton.Paint: texto, icone de 18 com 7 de folga e bordas }
  Bmp := TBitmap.Create;
  try
    Bmp.SetSize(4, 4);
    Bmp.Canvas.Font.Assign(B.Font);
    if SUITE_FONT_SEMIBOLD <> 'default' then Bmp.Canvas.Font.Name := SUITE_FONT_SEMIBOLD
    else Bmp.Canvas.Font.Style := [fsBold];
    Bmp.Canvas.Font.Size := 9;
    Result := Bmp.Canvas.TextWidth(B.Caption) + 20;
    if HasIcon then Inc(Result, 25);
  finally
    Bmp.Free;
  end;
end;

function PJTextRect(C: TCanvas; const S: string; AWidth: Integer): TRect;
begin
  Result := Rect(0, 0, AWidth, 0);
  DrawText(C.Handle, PChar(S), Length(S), Result, DT_CALCRECT or DT_WORDBREAK or DT_NOPREFIX);
end;

end.
