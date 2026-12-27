unit multiproject_dpi;

{ Escala do Windows (125%, 150%, 200%) nas janelas montadas em codigo.

  O programa se declara ciente da escala: o Windows nao amplia a janela, e as
  fontes, em pontos, crescem sozinhas. As medidas em pixels das telas valem para
  100%; sem este ajuste o texto cresce e o botao nao. Chame PJFitDpi no fim do
  construtor de cada janela e PJPx nas medidas calculadas depois disso. }

{$mode objfpc}{$H+}

interface

uses Forms;

{ Medida de 100% na escala atual da tela. }
function PJPx(N: Integer): Integer;
{ Amplia a janela e tudo o que ha nela, sem passar da area util da tela. }
procedure PJFitDpi(F: TCustomForm);

implementation

uses Controls, Math;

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

end.
