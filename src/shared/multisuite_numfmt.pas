unit multisuite_numfmt;

{ Formatacao numerica independente da configuracao regional.

  G-code, STL, SVG, Gerber, Excellon e os protocolos GRBL/Marlin exigem ponto
  decimal. No Windows em portugues, Format('%.3f') e StrToFloat usam virgula,
  gerando "G1 X10,000" (rejeitado pelas controladoras) e lendo "3.175" como
  erro. Todo texto trocado com arquivos ou maquinas deve passar por aqui.

  - InvariantFS: TFormatSettings com ponto decimal, para Format/FloatToStr.
  - TryParseFloat/ParseFloatDef/ParseFloat: aceitam ponto OU virgula como
    separador decimal, para que o usuario possa digitar "3,175" ou "3.175". }

{$mode objfpc}{$H+}

interface

uses
  SysUtils;

var
  InvariantFS: TFormatSettings;

function TryParseFloat(const S: string; out Value: Double): Boolean;
function ParseFloatDef(const S: string; Default: Double): Double;
function ParseFloat(const S: string): Double;
{ Normaliza o texto numerico para ponto decimal sem separador de milhar. }
function NormalizeDecimal(const S: string): string;

implementation

function IsThousandsGrouped(const Mantissa: string; Sep: Char): Boolean;
var StartIdx, I, GroupLen, Groups: Integer;
begin
  Result := False;
  StartIdx := 1;
  if (StartIdx <= Length(Mantissa)) and (Mantissa[StartIdx] in ['+', '-']) then Inc(StartIdx);
  if StartIdx > Length(Mantissa) then Exit;
  GroupLen := 0; Groups := 0;
  for I := StartIdx to Length(Mantissa) do
  begin
    if Mantissa[I] = Sep then
    begin
      if (Groups = 0) and ((GroupLen < 1) or (GroupLen > 3)) then Exit;
      if (Groups > 0) and (GroupLen <> 3) then Exit;
      Inc(Groups);
      GroupLen := 0;
    end
    else if Mantissa[I] in ['0'..'9'] then
      Inc(GroupLen)
    else
      Exit;
  end;
  Result := (Groups >= 1) and (GroupLen = 3);
end;

function NormalizeDecimal(const S: string): string;
var
  LastDot, LastComma, DotCount, CommaCount, ExpPos, I: Integer;
  Mantissa, ExpPart, IntPart, FracPart: string;
begin
  Result := Trim(S);
  if Result = '' then Exit;
  ExpPos := 0;
  for I := 1 to Length(Result) do
    if Result[I] in ['e', 'E'] then begin ExpPos := I; Break; end;
  if ExpPos > 0 then
  begin
    Mantissa := Copy(Result, 1, ExpPos - 1);
    ExpPart := Copy(Result, ExpPos, MaxInt);
  end
  else
  begin
    Mantissa := Result;
    ExpPart := '';
  end;
  LastDot := 0; LastComma := 0; DotCount := 0; CommaCount := 0;
  for I := 1 to Length(Mantissa) do
    if Mantissa[I] = '.' then begin LastDot := I; Inc(DotCount); end
    else if Mantissa[I] = ',' then begin LastComma := I; Inc(CommaCount); end;
  if (DotCount = 0) and (CommaCount = 0) then Exit;
  if (DotCount > 0) and (CommaCount > 0) then
  begin
    if LastComma > LastDot then
    begin
      { Formato pt-BR/europeu: '.' milhar, ',' decimal unico }
      if CommaCount > 1 then Exit;
      IntPart := Copy(Mantissa, 1, LastComma - 1);
      FracPart := Copy(Mantissa, LastComma + 1, MaxInt);
      if not IsThousandsGrouped(IntPart, '.') then Exit;
      Result := StringReplace(IntPart, '.', '', [rfReplaceAll]) + '.' + FracPart + ExpPart;
    end
    else
    begin
      { Formato en-US: ',' milhar, '.' decimal unico }
      if DotCount > 1 then Exit;
      IntPart := Copy(Mantissa, 1, LastDot - 1);
      FracPart := Copy(Mantissa, LastDot + 1, MaxInt);
      if not IsThousandsGrouped(IntPart, ',') then Exit;
      Result := StringReplace(IntPart, ',', '', [rfReplaceAll]) + '.' + FracPart + ExpPart;
    end;
    Exit;
  end;
  if CommaCount > 0 then
  begin
    if CommaCount = 1 then
      Result := StringReplace(Mantissa, ',', '.', []) + ExpPart
    else if (ExpPart = '') and IsThousandsGrouped(Mantissa, ',') then
      Result := StringReplace(Mantissa, ',', '', [rfReplaceAll]);
    Exit;
  end;
  if DotCount >= 2 then
  begin
    if (ExpPart = '') and IsThousandsGrouped(Mantissa, '.') then
      Result := StringReplace(Mantissa, '.', '', [rfReplaceAll]);
  end;
end;

function TryParseFloat(const S: string; out Value: Double): Boolean;
begin
  Result := TryStrToFloat(NormalizeDecimal(S), Value, InvariantFS);
end;

function ParseFloatDef(const S: string; Default: Double): Double;
begin
  if not TryParseFloat(S, Result) then Result := Default;
end;

function ParseFloat(const S: string): Double;
begin
  if not TryParseFloat(S, Result) then
    raise EConvertError.CreateFmt('"%s" nao e um numero valido', [S]);
end;

initialization
  InvariantFS := DefaultFormatSettings;
  InvariantFS.DecimalSeparator := '.';
  InvariantFS.ThousandSeparator := #0;

end.
