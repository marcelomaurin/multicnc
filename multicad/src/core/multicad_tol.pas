unit multicad_tol;

{ MultiCAD - Tabela de tolerancias ISO 286-1 / 286-2 (1 a 500 mm) e ISO 2768.
  Carrega os desvios em micrometros de multicad/data/iso286.json. }

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, SysUtils, Math, fpjson, jsonparser;

type
  TCadFitUseKind = (fukSlide, fukSnug, fukPress);
  TCadIso2768Grade = (itfFine, itfMedium, itfCoarse);

function CadIso286Lookup(NominalMM: Double; const Code: string;
  out UpperMM, LowerMM: Double; out AError: string): Boolean;

function CadIso286FitPair(NominalMM: Double; const HoleCode, ShaftCode: string;
  out MinClearMM, MaxClearMM: Double; out UseDesc, AError: string): Boolean;

function CadIso286FitSummary(NominalMM: Double; const Code: string;
  const MateCode: string = 'H7'): string;

function CadIso286CodeForUse(UseKind: TCadFitUseKind; IsHole: Boolean): string;
function CadIso2768Text(Grade: TCadIso2768Grade): string;
function CadFmtTolMM(V: Double): string;

implementation

type
  TBand = record MinMM, MaxMM: Double; end;
  TClassEntry = record
    Name: string;
    UpUm, LowUm: array[0..12] of Integer;
  end;

var
  Loaded: Boolean = False;
  Bands: array[0..12] of TBand;
  TolClasses: array of TClassEntry;

function FindDataFile: string;
var
  Base: string;
  Cands: array[0..6] of string;
  I: Integer;
begin
  Base := ExtractFilePath(ParamStr(0));
  Cands[0] := Base + 'data/iso286.json';
  Cands[1] := Base + '../data/iso286.json';
  Cands[2] := Base + '../../data/iso286.json';
  Cands[3] := 'multicad/data/iso286.json';
  Cands[4] := 'data/iso286.json';
  { programa aberto pela bin da copia de trabalho }
  Cands[5] := Base + '../multicad/data/iso286.json';
  Cands[6] := Base + '../../multicad/data/iso286.json';
  for I := 0 to High(Cands) do
    if FileExists(Cands[I]) then Exit(ExpandFileName(Cands[I]));
  Result := '';
end;

procedure EnsureLoaded;
var
  Fn: string;
  SL: TStringList;
  Data: TJSONData;
  Root, ClsObj: TJSONObject;
  Arr, CData, Pair: TJSONArray;
  I, J: Integer;
begin
  if Loaded then Exit;
  Fn := FindDataFile;
  if Fn = '' then Exit;
  SL := TStringList.Create;
  Data := nil;
  try
    SL.LoadFromFile(Fn, TEncoding.UTF8);
    Data := GetJSON(SL.Text);
    if not (Data is TJSONObject) then Exit;
    Root := TJSONObject(Data);
    Arr := Root.Arrays['bands'];
    if Arr.Count <> 13 then Exit;
    for I := 0 to 12 do
    begin
      Bands[I].MinMM := Arr.Objects[I].Floats['min'];
      Bands[I].MaxMM := Arr.Objects[I].Floats['max'];
    end;
    ClsObj := Root.Objects['classes'];
    SetLength(TolClasses, ClsObj.Count);
    for I := 0 to ClsObj.Count - 1 do
    begin
      TolClasses[I].Name := ClsObj.Names[I];
      CData := TJSONArray(ClsObj.Items[I]);
      for J := 0 to 12 do
      begin
        Pair := TJSONArray(CData.Items[J]);
        TolClasses[I].UpUm[J] := Pair.Integers[0];
        TolClasses[I].LowUm[J] := Pair.Integers[1];
      end;
    end;
    Loaded := True;
  finally
    Data.Free;
    SL.Free;
  end;
end;

function FindBand(NominalMM: Double): Integer;
var
  I: Integer;
begin
  if (NominalMM < 1.0 - 1e-9) or (NominalMM > 500.0 + 1e-9) then Exit(-1);
  if NominalMM <= 3.0 + 1e-9 then Exit(0);
  for I := 1 to 12 do
    if (NominalMM > Bands[I].MinMM + 1e-9) and (NominalMM <= Bands[I].MaxMM + 1e-9) then
      Exit(I);
  Result := -1;
end;

function CadIso286Lookup(NominalMM: Double; const Code: string;
  out UpperMM, LowerMM: Double; out AError: string): Boolean;
var
  BI, I: Integer;
  C: string;
begin
  Result := False;
  UpperMM := 0; LowerMM := 0;
  AError := '';
  if IsNan(NominalMM) or IsInfinite(NominalMM) then begin AError:='Medida invalida.'; Exit; end;
  try EnsureLoaded; except on E:Exception do begin AError:='Tabela ISO 286 invalida: '+E.Message; Exit; end; end;
  if not Loaded then
  begin
    AError := 'Tabela ISO 286 (iso286.json) não encontrada.';
    Exit;
  end;
  if (NominalMM < 1.0 - 1e-9) or (NominalMM > 500.0 + 1e-9) then
  begin
    AError := 'Só há ajuste até 500 mm.';
    Exit;
  end;
  BI := FindBand(NominalMM);
  if BI < 0 then
  begin
    AError := 'Medida fora da faixa ISO 286.';
    Exit;
  end;
  C := Trim(Code);
  for I := 0 to High(TolClasses) do
    if TolClasses[I].Name = C then
    begin
      UpperMM := TolClasses[I].UpUm[BI] * 0.001;
      LowerMM := TolClasses[I].LowUm[BI] * 0.001;
      Exit(True);
    end;
  AError := 'Classe ISO 286 desconhecida: ' + C;
end;

function CadIso286FitPair(NominalMM: Double; const HoleCode, ShaftCode: string;
  out MinClearMM, MaxClearMM: Double; out UseDesc, AError: string): Boolean;
var
  HUp, HLow, SUp, SLow: Double;
begin
  Result := False;
  MinClearMM := 0; MaxClearMM := 0; UseDesc := '';
  if (Trim(HoleCode)='') or (Trim(ShaftCode)='') then begin AError:='Informe o codigo do furo e do eixo.'; Exit; end;
  if not (Trim(HoleCode)[1] in ['A'..'Z']) or not (Trim(ShaftCode)[1] in ['a'..'z']) then begin AError:='Ajuste exige classe de furo maiuscula e de eixo minuscula.'; Exit; end;
  if not CadIso286Lookup(NominalMM, HoleCode, HUp, HLow, AError) then Exit;
  if not CadIso286Lookup(NominalMM, ShaftCode, SUp, SLow, AError) then Exit;
  MinClearMM := HLow - SUp;
  MaxClearMM := HUp - SLow;
  if MinClearMM >= 0 then
    UseDesc := 'desliza'
  else if MaxClearMM <= 0 then
    UseDesc := 'entra na prensa'
  else
    UseDesc := 'encaixa justo';
  Result := True;
end;

function CadFmtTolMM(V: Double): string;
var
  FS: TFormatSettings;
begin
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := ',';
  Result := FormatFloat('0.000', V, FS);
end;

function CadIso286FitSummary(NominalMM: Double; const Code, MateCode: string): string;
var
  Up, Low, MinC, MaxC: Double;
  Err, UseD: string;
  IsHole: Boolean;
begin
  if not CadIso286Lookup(NominalMM, Code, Up, Low, Err) then Exit(Err);
  Result := Format('De %s a %s mm.', [CadFmtTolMM(NominalMM + Low), CadFmtTolMM(NominalMM + Up)]);
  IsHole := (Length(Code) > 0) and (Code[1] in ['A'..'Z']);
  if (not IsHole) and CadIso286FitPair(NominalMM, MateCode, Code, MinC, MaxC, UseD, Err) then
  begin
    if MinC >= 0 then
      Result := Result + Format(' Num furo %s, sobra de %s a %s mm: %s.',
        [MateCode, CadFmtTolMM(MinC), CadFmtTolMM(MaxC), UseD])
    else if MaxC <= 0 then
      Result := Result + Format(' Num furo %s, aperta de %s a %s mm: %s.',
        [MateCode, CadFmtTolMM(-MaxC), CadFmtTolMM(-MinC), UseD])
    else
      Result := Result + Format(' Num furo %s, varia de %s a %s mm: %s.',
        [MateCode, CadFmtTolMM(MinC), CadFmtTolMM(MaxC), UseD]);
  end;
end;

function CadIso286CodeForUse(UseKind: TCadFitUseKind; IsHole: Boolean): string;
begin
  if IsHole then
  begin
    case UseKind of
      fukSlide: Result := 'G7';
      fukSnug: Result := 'H7';
      fukPress: Result := 'P7';
    end;
  end
  else
  begin
    case UseKind of
      fukSlide: Result := 'g6';
      fukSnug: Result := 'h6';
      fukPress: Result := 'p6';
    end;
  end;
end;

function CadIso2768Text(Grade: TCadIso2768Grade): string;
begin
  case Grade of
    itfFine: Result := 'ISO 2768-f';
    itfMedium: Result := 'ISO 2768-m';
    itfCoarse: Result := 'ISO 2768-c';
  end;
end;

end.
