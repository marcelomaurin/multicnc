unit multiproject_dpi;

{ Escala do Windows (125%, 150%, 200%) nas janelas montadas em codigo.

  O programa se declara ciente da escala: o Windows nao amplia a janela, e as
  fontes, em pontos, crescem sozinhas. As medidas em pixels das telas valem para
  100%; sem este ajuste o texto cresce e o botao nao. Chame PJFitDpi no fim do
  construtor de cada janela e PJPx nas medidas calculadas depois disso. }

{$mode objfpc}{$H+}

interface

uses Classes, Types, Forms, Graphics, StdCtrls, multisuite_controls;

{ Medida de 100% na escala atual da tela. }
function PJPx(N: Integer): Integer;
{ Amplia a janela e tudo o que ha nela, sem passar da area util da tela. }
procedure PJFitDpi(F: TCustomForm);
{ Largura que o botao precisa para mostrar o texto inteiro. }
function PJButtonNeeds(B: TSuiteButton; HasIcon: Boolean): Integer;
{ Tamanho do texto quebrado em AWidth. }
function PJTextRect(C: TCanvas; const S: string; AWidth: Integer): TRect;
{ quebra o texto na largura, com a fonte do canvas. Nao usa DT_WORDBREAK: no
  GTK a LCL 3.0 entra em laco sem fim quando a linha passa da largura por
  arredondamento (a soma das palavras cabe e a linha inteira nao). }
function PJWrap(C: TCanvas; const S: string; AWidth: Integer): string;

type
  { rotulo com a quebra de linha acima; use esta unidade depois de StdCtrls }
  TLabel = class(StdCtrls.TLabel)
  protected
    procedure DoDrawText(var Rect: TRect; Flags: Longint); override;
  end;

implementation

uses Controls, Math, LCLIntf, LCLType, LazUTF8;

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

function PJWrap(C: TCanvas; const S: string; AWidth: Integer): string;
const TIGHT = '。，、；：？！）」』】》〉…';   { nao comeca linha }
var P, Q, N: Integer; Line, Gap, Tok: string;

  { ideograma e kana: a linha pode quebrar entre dois deles }
  function Wide(I: Integer): Boolean;
  begin
    Result := (I <= Length(S)) and (S[I] in [#$E3..#$E9]);
  end;

  function OneChar(I: Integer): Integer;
  begin
    Result := Max(1, UTF8CodepointSize(@S[I]));
  end;

var First: Boolean; Head: string;
begin
  P := 1; Line := ''; Gap := ''; First := True;
  if AWidth < 1 then Exit(S);
  { linhas vazias do texto original sao mantidas }
  Head := '';
  while P <= Length(S) do
  begin
    if S[P] in [#10, #13] then
    begin
      if (S[P] = #13) and (P < Length(S)) and (S[P + 1] = #10) then Inc(P);
      Inc(P);
      if First then begin Head := Line; First := False; end else Head := Head + #10 + Line;
      Line := ''; Gap := '';
      Continue;
    end;
    if S[P] in [' ', #9] then
    begin
      Q := P; while (P <= Length(S)) and (S[P] in [' ', #9]) do Inc(P);
      Gap := Gap + Copy(S, Q, P - Q);
      Continue;
    end;
    Q := P;
    if Wide(P) then Inc(P, OneChar(P))
    else while (P <= Length(S)) and not (S[P] in [' ', #9, #10, #13]) and not Wide(P) do Inc(P, OneChar(P));
    while (P <= Length(S)) and (S[P] in [#$E3, #$EF, #$E2]) and (Pos(Copy(S, P, OneChar(P)), TIGHT) > 0) do Inc(P, OneChar(P));
    Tok := Copy(S, Q, P - Q);
    if C.TextWidth(Line + Gap + Tok) <= AWidth then begin Line := Line + Gap + Tok; Gap := ''; Continue; end;
    if Line <> '' then
    begin
      if First then begin Head := Line; First := False; end else Head := Head + #10 + Line;
      Line := '';
    end;
    Gap := '';
    { palavra maior que a linha: quebra onde couber, ao menos uma letra }
    while (Tok <> '') and (C.TextWidth(Tok) > AWidth) do
    begin
      N := 0;
      repeat
        Q := Max(1, UTF8CodepointSize(@Tok[N + 1]));
        if (N > 0) and (C.TextWidth(Copy(Tok, 1, N + Q)) > AWidth) then Break;
        Inc(N, Q);
      until N >= Length(Tok);
      if N >= Length(Tok) then Break;
      if First then begin Head := Copy(Tok, 1, N); First := False; end else Head := Head + #10 + Copy(Tok, 1, N);
      Delete(Tok, 1, N);
    end;
    Line := Tok;
  end;
  if First then Result := Line + Gap else Result := Head + #10 + Line;
end;

function PJTextRect(C: TCanvas; const S: string; AWidth: Integer): TRect;
var T: string;
begin
  Result := Rect(0, 0, AWidth, 0);
  T := PJWrap(C, S, AWidth);
  DrawText(C.Handle, PChar(T), Length(T), Result, DT_CALCRECT or DT_NOPREFIX);
end;

procedure TLabel.DoDrawText(var Rect: TRect; Flags: Longint);
var T: string;
begin
  if Flags and DT_WORDBREAK = 0 then begin inherited DoDrawText(Rect, Flags); Exit; end;
  Flags := Flags and not DT_WORDBREAK;
  Canvas.Font := Font;
  T := PJWrap(Canvas, GetLabelText, Rect.Right - Rect.Left);
  if (Flags and DT_CALCRECT <> 0) and ((T = '') or (ShowAccelChar and (T[1] = '&') and (T[2] = #0))) then T := T + ' ';
  if not IsEnabled then Canvas.Font.Color := clGrayText;
  DrawText(Canvas.Handle, PChar(T), Length(T), Rect, Flags or DT_NOCLIP);
end;

end.
