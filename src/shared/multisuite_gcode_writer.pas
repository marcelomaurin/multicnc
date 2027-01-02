unit multisuite_gcode_writer;

{ Emissor de G-code comum da suite (contrato em docs/CONTRATO_GCODE.md).

  - Zero virtual: o programa so conhece o ponto de zero da peca; quem amarra
    esse zero a mesa e o MultiCNC (Zero Workpiece + Frame).
  - Cabecalho: linha 1 "; <Origem> -> MultiCNC (CNC Router)" e linhas
    "; MS-..." legiveis por maquina (CONTRACT, MACHINE, DATUM, STOCK, BOUNDS,
    TOOL, STAGE).
  - So G21 G90 G94, G0, G1, G4, M0, M2, M3, M5. Ponto decimal sempre, linhas
    de no maximo 127 caracteres. Avanco (F) so quando muda.
  - SuiteCheckGCode confere um programa contra essas regras (usado nos testes
    e antes de gravar).

  Sem LCL: pode ser usado por qualquer ferramenta e pelos testes. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math;

const
  SUITE_GCODE_CONTRACT = 1;
  SUITE_GCODE_MAXLINE = 127;

type
  TSuiteGCodeHeader = record
    Origin: string;        { 'MakeRouter', 'RouterPCB' ... }
    Machine: string;       { 'router' | 'laser' | 'printer3d' }
    DatumXY: string;       { BL BC BR ML C MR TL TC TR }
    DatumZ: string;        { TOP | TABLE }
    StockW, StockH, StockT: Double;
    ToolNumber: Integer;
    ToolName: string;
    ToolDiameter: Double;
    StageIndex, StageCount: Integer;
    StageName: string;
    Title: string;
    ZeroText: string;      { frase para o operador }
    { impressora 3D (MultiSlicer): "; MS-PRINTER/MATERIAL/TEMP/PRINT" }
    Printer, Material: string;
    HotendTemp, BedTemp, FirstHotendTemp, FirstBedTemp: Double;
    PrintSeconds, Layers, FilamentM, FilamentG: Double;
  end;

  TSuiteBounds = record
    X0, X1, Y0, Y1, Z0, Z1: Double;
    Valid: Boolean;
  end;

  TSuiteGCodeWriter = class
  private
    FBody: TStringList;
    FX, FY, FZ, FF: Double;
    FHasXY, FHasZ, FHasZBounds: Boolean;
    FBounds: TSuiteBounds;
    FCutLength, FRapidLength, FSeconds: Double;
    FRapidFeed: Double;
    procedure TrackXY(X, Y: Double);
    procedure TrackZ(Z: Double);
    procedure Track(X, Y, Z: Double);
    procedure Emit(const S: string);
  public
    SafeZ: Double;
    constructor Create(ASafeZ: Double; ARapidFeed: Double = 3000);
    destructor Destroy; override;
    procedure Comment(const S: string);
    procedure RapidZ(Z: Double);
    procedure Rapid(X, Y: Double);
    procedure Feed(X, Y, Z, F: Double);
    procedure FeedZ(Z, F: Double);
    procedure Dwell(Seconds: Double);
    procedure SpindleOn(RPM: Double; SpinUpSeconds: Double);
    procedure SpindleOff;
    procedure Pause(const Msg: string);
    { programa completo: cabecalho + G21 G90 G94 + corpo + fim (Z seguro, M5,
      X0 Y0, M2). O chamador libera a lista. }
    function Build(const H: TSuiteGCodeHeader): TStringList;
    property Bounds: TSuiteBounds read FBounds;
    property CutLength: Double read FCutLength;
    property RapidLength: Double read FRapidLength;
    { tempo estimado (sem aceleracao), em segundos }
    property Seconds: Double read FSeconds;
    property X: Double read FX;
    property Y: Double read FY;
    property Z: Double read FZ;
  end;

function SuiteFmt(V: Double): string;
function SuiteEmptyHeader: TSuiteGCodeHeader;
{ confere as regras do contrato; True se tudo certo }
function SuiteCheckGCode(Lines: TStrings; Errors: TStrings; Printer3D: Boolean = False): Boolean;
{ le as linhas "; MS-..." do inicio do programa (o que nao achar fica vazio) }
function SuiteParseHeader(Lines: TStrings; out H: TSuiteGCodeHeader; out B: TSuiteBounds): Boolean;

implementation

var
  InvFS: TFormatSettings;

function SuiteFmt(V: Double): string;
begin
  if Abs(V) < 0.0005 then V := 0;
  Result := FormatFloat('0.###', V, InvFS);
end;

function SuiteEmptyHeader: TSuiteGCodeHeader;
begin
  Result := Default(TSuiteGCodeHeader);
  Result.Machine := 'router';
  Result.DatumXY := 'BL';
  Result.DatumZ := 'TOP';
end;

procedure CheckFinite(V: Double; const What: string);
begin
  if IsNan(V) or IsInfinite(V) then
    raise EArgumentException.Create('Valor G-code nao finito: ' + What);
end;

{ ---------------- TSuiteGCodeWriter ---------------- }

constructor TSuiteGCodeWriter.Create(ASafeZ: Double; ARapidFeed: Double);
begin
  inherited Create;
  CheckFinite(ASafeZ, 'SafeZ');
  CheckFinite(ARapidFeed, 'RapidFeed');
  FBody := TStringList.Create;
  SafeZ := ASafeZ;
  FRapidFeed := Max(1, ARapidFeed);
  FF := -1;
  FBounds.Valid := False;
  FHasZBounds := False;
end;

destructor TSuiteGCodeWriter.Destroy;
begin
  FBody.Free;
  inherited Destroy;
end;

procedure TSuiteGCodeWriter.Emit(const S: string);
begin
  FBody.Add(S);
end;

procedure TSuiteGCodeWriter.TrackXY(X, Y: Double);
begin
  if not FBounds.Valid then
  begin
    FBounds.X0 := X; FBounds.X1 := X; FBounds.Y0 := Y; FBounds.Y1 := Y;
    if not FHasZBounds then begin FBounds.Z0 := 0; FBounds.Z1 := 0; end;
    FBounds.Valid := True;
  end
  else
  begin
    FBounds.X0 := Min(FBounds.X0, X); FBounds.X1 := Max(FBounds.X1, X);
    FBounds.Y0 := Min(FBounds.Y0, Y); FBounds.Y1 := Max(FBounds.Y1, Y);
  end;
end;

procedure TSuiteGCodeWriter.TrackZ(Z: Double);
begin
  if not FHasZBounds then
  begin
    FBounds.Z0 := Z; FBounds.Z1 := Z; FHasZBounds := True;
  end
  else
  begin
    FBounds.Z0 := Min(FBounds.Z0, Z); FBounds.Z1 := Max(FBounds.Z1, Z);
  end;
end;

procedure TSuiteGCodeWriter.Track(X, Y, Z: Double);
begin
  TrackXY(X, Y);
  TrackZ(Z);
end;

procedure TSuiteGCodeWriter.Comment(const S: string);
begin
  Emit('; ' + Copy(S, 1, SUITE_GCODE_MAXLINE - 2));
end;

procedure TSuiteGCodeWriter.RapidZ(Z: Double);
begin
  CheckFinite(Z, 'Z');
  if FHasZ and (Abs(Z - FZ) < 1e-6) then Exit;
  if FHasZ then
  begin
    FRapidLength := FRapidLength + Abs(Z - FZ);
    FSeconds := FSeconds + Abs(Z - FZ) / FRapidFeed * 60;
  end;
  Emit('G0 Z' + SuiteFmt(Z));
  FZ := Z; FHasZ := True;
  if FHasXY then Track(FX, FY, FZ) else TrackZ(FZ);
end;

procedure TSuiteGCodeWriter.Rapid(X, Y: Double);
var D: Double;
begin
  CheckFinite(X, 'X'); CheckFinite(Y, 'Y');
  if FHasXY and (Abs(X - FX) < 1e-6) and (Abs(Y - FY) < 1e-6) then Exit;
  if FHasXY then
  begin
    D := Hypot(X - FX, Y - FY);
    FRapidLength := FRapidLength + D;
    FSeconds := FSeconds + D / FRapidFeed * 60;
  end;
  Emit('G0 X' + SuiteFmt(X) + ' Y' + SuiteFmt(Y));
  FX := X; FY := Y; FHasXY := True;
  if FHasZ then Track(FX, FY, FZ) else TrackXY(FX, FY);
end;

procedure TSuiteGCodeWriter.Feed(X, Y, Z, F: Double);
var S: string; D: Double;
begin
  CheckFinite(X, 'X'); CheckFinite(Y, 'Y'); CheckFinite(Z, 'Z'); CheckFinite(F, 'F');
  if F <= 0 then raise EArgumentException.Create('Avanco (F) deve ser positivo');
  if FHasXY and FHasZ and (Abs(X - FX) < 1e-6) and (Abs(Y - FY) < 1e-6) and (Abs(Z - FZ) < 1e-6) then Exit;
  S := 'G1';
  if not FHasXY or (Abs(X - FX) >= 1e-6) then S := S + ' X' + SuiteFmt(X);
  if not FHasXY or (Abs(Y - FY) >= 1e-6) then S := S + ' Y' + SuiteFmt(Y);
  if not FHasZ or (Abs(Z - FZ) >= 1e-6) then S := S + ' Z' + SuiteFmt(Z);
  if Abs(F - FF) > 1e-6 then begin S := S + ' F' + SuiteFmt(F); FF := F; end;
  if FHasXY and FHasZ then
  begin
    D := Sqrt(Sqr(X - FX) + Sqr(Y - FY) + Sqr(Z - FZ));
    FCutLength := FCutLength + D;
    FSeconds := FSeconds + D / F * 60;
  end;
  Emit(S);
  FX := X; FY := Y; FZ := Z; FHasXY := True; FHasZ := True;
  Track(FX, FY, FZ);
end;

procedure TSuiteGCodeWriter.FeedZ(Z, F: Double);
begin
  if not FHasXY then raise Exception.Create('FeedZ sem posicao XY');
  Feed(FX, FY, Z, F);
end;

procedure TSuiteGCodeWriter.Dwell(Seconds: Double);
begin
  CheckFinite(Seconds, 'P');
  if Seconds <= 0 then Exit;
  Emit('G4 P' + SuiteFmt(Seconds));
  FSeconds := FSeconds + Seconds;
end;

procedure TSuiteGCodeWriter.SpindleOn(RPM: Double; SpinUpSeconds: Double);
begin
  CheckFinite(RPM, 'S'); CheckFinite(SpinUpSeconds, 'P');
  if RPM > 0 then Emit('M3 S' + SuiteFmt(RPM)) else Emit('M3');
  Dwell(SpinUpSeconds);
end;

procedure TSuiteGCodeWriter.SpindleOff;
begin
  Emit('M5');
end;

procedure TSuiteGCodeWriter.Pause(const Msg: string);
begin
  if Msg <> '' then Comment(Msg);
  Emit('M0');
end;

function TSuiteGCodeWriter.Build(const H: TSuiteGCodeHeader): TStringList;
var R, B: Double; MachineLabel, Mach: string;
begin
  CheckFinite(SafeZ, 'SafeZ');
  Mach := LowerCase(Trim(H.Machine));
  if Mach = 'laser' then MachineLabel := 'CNC Laser'
  else if Mach = 'printer3d' then MachineLabel := '3D Printer'
  else MachineLabel := 'CNC Router';
  Result := TStringList.Create;
  try
    Result.Add('; ' + H.Origin + ' -> MultiCNC (' + MachineLabel + ')');
    Result.Add('; MS-CONTRACT: ' + IntToStr(SUITE_GCODE_CONTRACT));
    Result.Add('; MS-MACHINE: ' + H.Machine);
    Result.Add('; MS-DATUM: XY=' + H.DatumXY + ' Z=' + H.DatumZ);
    if (H.StockW > 0) and (H.StockH > 0) then
      Result.Add('; MS-STOCK: W=' + SuiteFmt(H.StockW) + ' H=' + SuiteFmt(H.StockH) +
        ' T=' + SuiteFmt(H.StockT));
    if FBounds.Valid then
    begin
      R := Max(0, H.ToolDiameter / 2);
      if (Mach = 'laser') or (Mach = 'printer3d') then B := FBounds.Z1
      else B := Max(SafeZ, FBounds.Z1);
      Result.Add('; MS-BOUNDS: X0=' + SuiteFmt(FBounds.X0 - R) + ' X1=' + SuiteFmt(FBounds.X1 + R) +
        ' Y0=' + SuiteFmt(FBounds.Y0 - R) + ' Y1=' + SuiteFmt(FBounds.Y1 + R) +
        ' Z0=' + SuiteFmt(FBounds.Z0) + ' Z1=' + SuiteFmt(B));
    end;
    if H.ToolName <> '' then
      Result.Add(Copy('; MS-TOOL: T' + IntToStr(Max(1, H.ToolNumber)) + ' "' +
        StringReplace(H.ToolName, '"', '''', [rfReplaceAll]) + '" D=' + SuiteFmt(H.ToolDiameter),
        1, SUITE_GCODE_MAXLINE));
    if H.StageCount > 0 then
      Result.Add(Copy('; MS-STAGE: ' + IntToStr(H.StageIndex) + '/' + IntToStr(H.StageCount) +
        ' ' + H.StageName, 1, SUITE_GCODE_MAXLINE));
    if H.Title <> '' then Result.Add(Copy('; ' + H.Title, 1, SUITE_GCODE_MAXLINE));
    if H.ZeroText <> '' then Result.Add(Copy('; Zero: ' + H.ZeroText, 1, SUITE_GCODE_MAXLINE));
    Result.Add('G21');
    Result.Add('G90');
    if Mach = 'printer3d' then
    begin
      Result.AddStrings(FBody);
      Result.Add('M104 S0');
      Result.Add('M140 S0');
      Result.Add('M84');
    end
    else if Mach = 'laser' then
    begin
      Result.Add('G94');
      Result.Add('M5');
      Result.AddStrings(FBody);
      Result.Add('M5');
      Result.Add('G0 X0 Y0');
      Result.Add('M2');
    end
    else
    begin
      Result.Add('G94');
      Result.Add('G0 Z' + SuiteFmt(SafeZ));
      Result.AddStrings(FBody);
      Result.Add('G0 Z' + SuiteFmt(SafeZ));
      Result.Add('M5');
      Result.Add('G0 X0 Y0');
      Result.Add('M2');
    end;
  except
    Result.Free;
    raise;
  end;
end;

{ ---------------- verificacao ---------------- }

function StripComments(const S: string; out UnclosedParen: Boolean): string;
var I, Depth: Integer;
begin
  Result := ''; Depth := 0; UnclosedParen := False;
  for I := 1 to Length(S) do
  begin
    if (S[I] = ';') and (Depth = 0) then Break;
    if S[I] = '(' then begin Inc(Depth); Continue; end;
    if S[I] = ')' then
    begin
      if Depth = 0 then begin UnclosedParen := True; Exit; end;
      Dec(Depth);
      Continue;
    end;
    if Depth = 0 then Result := Result + S[I];
  end;
  if Depth <> 0 then UnclosedParen := True;
end;

function IsKlipperMacroLine(const U: string): Boolean;
var I: Integer; Cmd: string; HasUnderscore: Boolean;
begin
  Result := False;
  if U = '' then Exit;
  I := 1;
  while (I <= Length(U)) and (U[I] in ['A'..'Z', '0'..'9', '_']) do Inc(I);
  Cmd := Copy(U, 1, I - 1);
  if (Length(Cmd) < 3) or not (Cmd[1] in ['A'..'Z']) then Exit;
  if (I <= Length(U)) and not (U[I] in [' ', #9]) then Exit;
  HasUnderscore := Pos('_', Cmd) > 0;
  Result := HasUnderscore;
end;

function SuiteCheckGCode(Lines: TStrings; Errors: TStrings; Printer3D: Boolean): Boolean;
const
  Allowed: array[0..26] of string = (
    'G0', 'G1', 'G2', 'G3', 'G4', 'G10', 'G17', 'G18', 'G19', 'G20', 'G21',
    'G38.2', 'G90', 'G90.1', 'G91', 'G91.1', 'G92', 'G94',
    'M0', 'M2', 'M3', 'M4', 'M5', 'M7', 'M8', 'M9', 'M30');
  PrinterAllowed: array[0..28] of string = (
    'G11', 'G28', 'G29', 'M18', 'M73', 'M82', 'M83', 'M84', 'M104', 'M105',
    'M106', 'M107', 'M109', 'M140', 'M190', 'M200', 'M201', 'M203', 'M204',
    'M205', 'M220', 'M221', 'M300', 'M400', 'M413', 'M420', 'M486', 'M900', 'T0');
var
  I, K, P: Integer;
  L, W, U, NumStr: string;
  Ok, IsKlipper, BadParen, LineHasG28: Boolean;
  Val: Double;
  Parts: TStringList;
  procedure Bad(const Msg: string);
  begin
    Errors.Add(Format('Linha %d: %s (%s)', [I + 1, Msg, Copy(Lines[I], 1, 40)]));
  end;
begin
  Result := True;
  if (Lines.Count = 0) or (Pos('-> MultiCNC', Lines[0]) = 0) then
  begin
    Errors.Add('Primeira linha sem "-> MultiCNC"');
    Result := False;
  end;
  IsKlipper := False;
  if Printer3D then
    for I := 0 to Min(Lines.Count - 1, 80) do
      if Pos(';FLAVOR:KLIPPER', UpperCase(Trim(Lines[I]))) = 1 then begin IsKlipper := True; Break; end;
  Parts := TStringList.Create;
  try
    Parts.Delimiter := ' '; Parts.StrictDelimiter := True;
    for I := 0 to Lines.Count - 1 do
    begin
      L := Lines[I];
      for K := 1 to Length(L) do
        if L[K] < ' ' then begin Bad('caractere de controle'); Result := False; Break; end;
      L := Trim(StripComments(L, BadParen));
      if BadParen then begin Bad('comentario malformado'); Result := False; Continue; end;
      if L = '' then Continue;
      U := UpperCase(L);
      if IsKlipper and IsKlipperMacroLine(U) then Continue;
      if Length(Lines[I]) > SUITE_GCODE_MAXLINE then begin Bad('linha longa'); Result := False; end;
      if Pos(',', L) > 0 then begin Bad('virgula'); Result := False; Continue; end;
      Parts.DelimitedText := U;
      LineHasG28 := False;
      for K := 0 to Parts.Count - 1 do
        if Parts[K] = 'G28' then LineHasG28 := True;
      for K := 0 to Parts.Count - 1 do
      begin
        W := Parts[K];
        if W = '' then Continue;
        if W[1] in ['G', 'M'] then
        begin
          Ok := False;
          for P := 0 to High(Allowed) do if W = Allowed[P] then Ok := True;
          if Printer3D and not Ok then
            for P := 0 to High(PrinterAllowed) do if W = PrinterAllowed[P] then Ok := True;
          if not Ok then begin Bad('codigo nao permitido ' + W); Result := False; end;
        end
        else if (W[1] in ['X', 'Y', 'Z', 'F', 'S', 'P', 'I', 'J', 'K', 'R', 'L']) or
                (Printer3D and (W[1] in ['E', 'T', 'D'])) then
        begin
          NumStr := Copy(W, 2, MaxInt);
          if NumStr = '' then
          begin
            if LineHasG28 and (W[1] in ['X', 'Y', 'Z']) then Continue;
            Bad('valor numerico ausente em ' + W); Result := False; Continue;
          end;
          if not TryStrToFloat(NumStr, Val, InvFS) or IsNan(Val) or IsInfinite(Val) then
          begin
            Bad('valor numerico invalido em ' + W); Result := False; Continue;
          end;
          if (W[1] = 'F') and (Val <= 0) then
          begin
            Bad('avanco F deve ser positivo em ' + W); Result := False;
          end;
        end
        else
        begin
          Bad('palavra desconhecida ' + W); Result := False;
        end;
      end;
    end;
  finally
    Parts.Free;
  end;
end;

function ValueOf(const S, Key: string; out V: string): Boolean;
var P, E: Integer;
begin
  P := Pos(Key + '=', S);
  Result := P > 0;
  if not Result then Exit;
  P := P + Length(Key) + 1;
  E := P;
  while (E <= Length(S)) and (S[E] <> ' ') do Inc(E);
  V := Copy(S, P, E - P);
end;

function NumOf(const S, Key: string; var D: Double): Boolean;
var V: string;
begin
  Result := ValueOf(S, Key, V) and TryStrToFloat(V, D, InvFS);
end;

function SuiteParseHeader(Lines: TStrings; out H: TSuiteGCodeHeader; out B: TSuiteBounds): Boolean;
var I, P1, P2, Sp: Integer; L, V, Rest, Pair: string;
begin
  H := SuiteEmptyHeader;
  H.Machine := '';
  B := Default(TSuiteBounds);
  Result := False;
  for I := 0 to Min(Lines.Count, 40) - 1 do
  begin
    L := Trim(Lines[I]);
    if (L = '') or (L[1] <> ';') then Break;
    if (I = 0) and (Pos(' -> MultiCNC', L) > 0) then
      H.Origin := Trim(Copy(L, 2, Pos(' -> MultiCNC', L) - 2));
    if Pos('; MS-CONTRACT:', L) = 1 then Result := True
    else if Pos('; MS-MACHINE:', L) = 1 then H.Machine := Trim(Copy(L, 14, MaxInt))
    else if Pos('; MS-DATUM:', L) = 1 then
    begin
      if ValueOf(L, 'XY', V) then H.DatumXY := V;
      if ValueOf(L, 'Z', V) then H.DatumZ := V;
    end
    else if Pos('; MS-STOCK:', L) = 1 then
    begin
      NumOf(L, 'W', H.StockW); NumOf(L, 'H', H.StockH); NumOf(L, 'T', H.StockT);
    end
    else if Pos('; MS-BOUNDS:', L) = 1 then
      B.Valid := NumOf(L, 'X0', B.X0) and NumOf(L, 'X1', B.X1) and NumOf(L, 'Y0', B.Y0) and
        NumOf(L, 'Y1', B.Y1) and NumOf(L, 'Z0', B.Z0) and NumOf(L, 'Z1', B.Z1)
    else if Pos('; MS-TOOL:', L) = 1 then
    begin
      Rest := Trim(Copy(L, 11, MaxInt));
      if (Rest <> '') and (UpCase(Rest[1]) = 'T') then
      begin
        P1 := 2;
        while (P1 <= Length(Rest)) and (Rest[P1] in ['0'..'9']) do Inc(P1);
        TryStrToInt(Copy(Rest, 2, P1 - 2), H.ToolNumber);
      end;
      P1 := Pos('"', Rest);
      if P1 > 0 then
      begin
        P2 := Pos('"', Copy(Rest, P1 + 1, MaxInt));
        if P2 > 0 then H.ToolName := Copy(Rest, P1 + 1, P2 - 1);
      end;
      NumOf(L, ' D', H.ToolDiameter);
    end
    else if Pos('; MS-STAGE:', L) = 1 then
    begin
      Rest := Trim(Copy(L, 12, MaxInt));
      Sp := Pos(' ', Rest);
      if Sp > 0 then begin Pair := Copy(Rest, 1, Sp - 1); H.StageName := Trim(Copy(Rest, Sp + 1, MaxInt)); end
      else begin Pair := Rest; H.StageName := ''; end;
      P1 := Pos('/', Pair);
      if P1 > 0 then
      begin
        TryStrToInt(Copy(Pair, 1, P1 - 1), H.StageIndex);
        TryStrToInt(Copy(Pair, P1 + 1, MaxInt), H.StageCount);
      end;
    end
    else if Pos('; MS-PRINTER:', L) = 1 then H.Printer := Trim(Copy(L, 14, MaxInt))
    else if Pos('; MS-MATERIAL:', L) = 1 then H.Material := Trim(Copy(L, 15, MaxInt))
    else if Pos('; MS-TEMP:', L) = 1 then
    begin
      { espaco antes da chave: HOTEND nao casa dentro de FIRST_HOTEND }
      NumOf(L, ' HOTEND', H.HotendTemp); NumOf(L, ' BED', H.BedTemp);
      NumOf(L, ' FIRST_HOTEND', H.FirstHotendTemp); NumOf(L, ' FIRST_BED', H.FirstBedTemp);
    end
    else if Pos('; MS-PRINT:', L) = 1 then
    begin
      NumOf(L, ' TIME', H.PrintSeconds); NumOf(L, ' LAYERS', H.Layers);
      NumOf(L, ' FILAMENT_M', H.FilamentM); NumOf(L, ' FILAMENT_G', H.FilamentG);
    end;
  end;
end;

initialization
  InvFS := DefaultFormatSettings;
  InvFS.DecimalSeparator := '.';
  InvFS.ThousandSeparator := #0;
end.
