unit laserart_fontoutline;

{ Contorno vetorial das letras, tirado da propria fonte pelo Windows (GDI).
  Vazio quando a fonte so tem pixels ou fora do Windows: quem chama usa a
  mascara. }

{$mode objfpc}{$H+}

interface

uses
  laserart_model;

{ Y para cima; UnitPx = altura da fonte na unidade do resultado }
function FontOutline(const Text, FontName: string; Bold, Italic: Boolean;
  UnitPx: Double): TLAPaths;

implementation

{$IFDEF WINDOWS}
uses
  Windows, SysUtils, Classes, Graphics, laserart_geom, laserart_stroke;

function FontOutline(const Text, FontName: string; Bold, Italic: Boolean;
  UnitPx: Double): TLAPaths;
const
  EM = 8192;               { 60 mm de letra: passo menor que 0,01 mm }
var
  B: Graphics.TBitmap;
  Lines: TStringList;
  U: UnicodeString;
  Pts: array of Windows.TPoint;
  Kinds: array of Byte;
  I, N, C, LH: Integer;
begin
  Result := nil;
  B := Graphics.TBitmap.Create;
  Lines := TStringList.Create;
  try
    Lines.Text := Text;
    B.SetSize(8, 8);
    B.Canvas.Font.Name := FontName;
    B.Canvas.Font.Height := -EM;
    B.Canvas.Font.Style := [];
    if Bold then B.Canvas.Font.Style := B.Canvas.Font.Style + [fsBold];
    if Italic then B.Canvas.Font.Style := B.Canvas.Font.Style + [fsItalic];
    LH := B.Canvas.TextHeight('Ag');       { tambem seleciona a fonte }
    SetBkMode(B.Canvas.Handle, TRANSPARENT);
    if not BeginPath(B.Canvas.Handle) then Exit;
    for I := 0 to Lines.Count - 1 do
    begin
      U := UTF8Decode(Lines[I]);
      if U <> '' then Windows.TextOutW(B.Canvas.Handle, 0, I * LH, PWideChar(U), Length(U));
    end;
    if not EndPath(B.Canvas.Handle) or not FlattenPath(B.Canvas.Handle) then Exit;
    Pts := nil; Kinds := nil;
    N := GetPath(B.Canvas.Handle, Windows.TPoint(nil^), Byte(nil^), 0);
    if N <= 0 then Exit;
    SetLength(Pts, N);
    SetLength(Kinds, N);
    if GetPath(B.Canvas.Handle, Pts[0], Kinds[0], N) <> N then Exit;
  finally
    Lines.Free;
    B.Free;
  end;
  C := -1;
  for I := 0 to N - 1 do
  begin
    if Kinds[I] and PT_MOVETO = PT_MOVETO then
    begin
      Inc(C);
      SetLength(Result, C + 1);
      Result[C].Closed := True;
      Result[C].Pts := nil;
    end;
    if C < 0 then Continue;
    SetLength(Result[C].Pts, Length(Result[C].Pts) + 1);
    Result[C].Pts[High(Result[C].Pts)] := LAPoint(Pts[I].X, -Pts[I].Y);
  end;
  { letras que se tocam (cursivas) viram um contorno so }
  Result := UnionRegions(Result);
  for I := 0 to High(Result) do
  begin
    Result[I] := SimplifyPath(Result[I], 1.5);
    for C := 0 to High(Result[I].Pts) do
    begin
      Result[I].Pts[C].X := Result[I].Pts[C].X * UnitPx / EM;
      Result[I].Pts[C].Y := Result[I].Pts[C].Y * UnitPx / EM;
    end;
  end;
end;
{$ELSE}
function FontOutline(const Text, FontName: string; Bold, Italic: Boolean;
  UnitPx: Double): TLAPaths;
begin
  Result := nil;
end;
{$ENDIF}

end.
