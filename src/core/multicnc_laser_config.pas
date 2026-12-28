unit multicnc_laser_config;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, multisuite_numfmt;

type
  TLaserWorkMode = (lwmEngrave, lwmCut, lwmPerforate);
  TLaserControlMode = (lcmM4Dynamic, lcmM3Constant);

  TLaserSettings = record
    WorkMode: TLaserWorkMode;
    LaserPower: Double;         // 0..100 %
    MinPower: Double;           // 0..100 %
    MaxPower: Double;           // 0..100 %
    MaxS: Integer;              // default 1000 ()
    EngraveFeed: Double;        // mm/min
    CutFeed: Double;            // mm/min
    RapidFeed: Double;          // mm/min
    OverrideSpeeds: Boolean;
    // Corte
    PassCount: Integer;         // 1..50
    PassPower: Double;          // 0..100 %
    PassFeed: Double;           // mm/min
    PassPauseMS: Integer;       // ms
    PassZStep: Double;          // mm
    // Picote
    PerforateOnLength: Double;  // mm (ex: 5.0)
    PerforateOffLength: Double; // mm (ex: 2.0)
    PerforatePower: Double;     // %
    PerforateFeed: Double;      // mm/min
    // Assistência de ar
    AirAssist: Boolean;         // default True
    AirAssistOnCmd: string;     // 'M8'
    AirAssistOffCmd: string;    // 'M9'
    // Controle do laser
    ControlMode: TLaserControlMode; // lcmM4Dynamic default
    // Parâmetros adicionais
    FramingLaser: Boolean;      // default False
    FramingPower: Double;       // default 1 %
    FramingFeed: Double;        // default 3000 mm/min
    PreFireMS: Integer;         // ms
    PostFireMS: Integer;        // ms
    Kerf: Double;               // default 0.10 mm
    FrameBeforeStart: Boolean;  // default False

  end;

function LaserCalcPowerS(const Settings: TLaserSettings; APercent: Double): Integer;
function LaserSummaryString(const Settings: TLaserSettings): string;

function DefaultLaserSettings: TLaserSettings;
function TransformGCodeForLaser(ASourceLines: TStrings; const Settings: TLaserSettings): TStringList;

implementation

function DefaultLaserSettings: TLaserSettings;
begin
  Result.WorkMode := lwmCut;
  Result.LaserPower := 70.0;
  Result.MinPower := 0.0;
  Result.MaxPower := 100.0;
  Result.MaxS := 1000;
  Result.EngraveFeed := 3000.0;
  Result.CutFeed := 800.0;
  Result.RapidFeed := 5000.0;
  Result.OverrideSpeeds := False;

  Result.PassCount := 1;
  Result.PassPower := 100.0;
  Result.PassFeed := 800.0;
  Result.PassPauseMS := 0;
  Result.PassZStep := 0.0;

  Result.PerforateOnLength := 5.0;
  Result.PerforateOffLength := 2.0;
  Result.PerforatePower := 70.0;
  Result.PerforateFeed := 1000.0;

  Result.AirAssist := True;
  Result.AirAssistOnCmd := 'M8';
  Result.AirAssistOffCmd := 'M9';

  Result.ControlMode := lcmM4Dynamic;

  Result.FramingLaser := False;
  Result.FramingPower := 1.0;
  Result.FramingFeed := 3000.0;
  Result.PreFireMS := 0;
  Result.PostFireMS := 0;
  Result.Kerf := 0.10;
  Result.FrameBeforeStart := False;
end;

function LaserCalcPowerS(const Settings: TLaserSettings; APercent: Double): Integer;
var P: Double;
begin
  if IsNan(APercent) or IsInfinite(APercent) or (Settings.MaxS<=0) then Exit(0);
  P := EnsureRange(APercent, 0.0, 100.0);
  Result := Round((P / 100.0) * Settings.MaxS);
end;

function LaserSummaryString(const Settings: TLaserSettings): string;
var ModeName, AirStr: string; Pwr: Double; Feed: Double;
begin
  case Settings.WorkMode of
    lwmEngrave: begin ModeName := 'Engraving'; Pwr := Settings.LaserPower; Feed := Settings.EngraveFeed; end;
    lwmCut:     begin ModeName := 'Cutting'; Pwr := Settings.PassPower; Feed := Settings.PassFeed; end;
    lwmPerforate: begin ModeName := 'Perforating'; Pwr := Settings.PerforatePower; Feed := Settings.PerforateFeed; end;
  end;
  if Settings.AirAssist then AirStr := 'Yes' else AirStr := 'No';
  Result := Format('Mode: %s (%.0f%%) | %.0f mm/min | %d pass(es) | Air: %s',
    [ModeName, Pwr, Feed, Settings.PassCount, AirStr], InvariantFS);
end;

{ F e modal: vale para as linhas seguintes. Troca em qualquer linha de programa,
  menos comando do GRBL ($...) e sondagem (G38), que tem velocidade propria }
function CanOverrideFeed(const ACode: string): Boolean;
var
  S: string;
  I: Integer;
  InParen: Boolean;
begin
  S := '';
  InParen := False;
  for I := 1 to Length(ACode) do
  begin
    if ACode[I] = '(' then InParen := True
    else if (ACode[I] = ')') and InParen then InParen := False
    else if not InParen and (ACode[I] > ' ') then S := S + UpCase(ACode[I]);
  end;
  Result := (S <> '') and (S[1] <> '$') and (Pos('G38', S) = 0);
end;

function ReplaceFeedWord(const ALine: string; AFeed: Double): string;
var
  I, N, NumStart, NumEnd, CodeEnd: Integer;
  InParen: Boolean;
  C: Char;
  CodePart, FeedStr: string;
begin
  Result := ALine;
  N := Length(ALine);
  CodeEnd := N;
  InParen := False;
  for I := 1 to N do
  begin
    C := ALine[I];
    if C = '(' then InParen := True
    else if (C = ')') and InParen then InParen := False
    else if (C = ';') and not InParen then
    begin
      CodeEnd := I - 1;
      Break;
    end;
  end;
  CodePart := Copy(ALine, 1, CodeEnd);
  if not CanOverrideFeed(CodePart) then Exit;

  InParen := False;
  I := 1;
  while I <= CodeEnd do
  begin
    C := ALine[I];
    if C = '(' then begin InParen := True; Inc(I); Continue; end;
    if (C = ')') and InParen then begin InParen := False; Inc(I); Continue; end;
    if not InParen and (UpCase(C) = 'F') then
    begin
      NumStart := I + 1;
      while (NumStart <= CodeEnd) and (ALine[NumStart] = ' ') do Inc(NumStart);
      if (NumStart <= CodeEnd) and (ALine[NumStart] in ['0'..'9', '.']) then
      begin
        NumEnd := NumStart;
        while (NumEnd <= CodeEnd) and (ALine[NumEnd] in ['0'..'9', '.']) do
          Inc(NumEnd);
        FeedStr := Format('F%.0f', [AFeed], InvariantFS);
        Result := Copy(ALine, 1, I - 1) + FeedStr + Copy(ALine, NumEnd, MaxInt);
        Exit;
      end;
    end;
    Inc(I);
  end;
end;

{ Never raise source power or alter comments. Compact M3S... is valid. }
function LimitLaserWords(const Line, LaserCmd: string; Limit: Integer): string;
var I,J,K,Mode:Integer; V:Double; C:Char; Token:string;
begin
  Result:=''; I:=1;
  if (Trim(Line)<>'') and (Trim(Line)[1]='$') then Exit(Line);
  while I<=Length(Line) do begin
    C:=Line[I];
    if C=';' then begin Result:=Result+Copy(Line,I,MaxInt); Exit;end;
    if C='(' then begin
      J:=I+1; while (J<=Length(Line)) and (Line[J]<>')') do Inc(J);
      if J<=Length(Line) then Inc(J);
      Result:=Result+Copy(Line,I,J-I); I:=J; Continue;
    end;
    if UpCase(C) in ['M','S'] then begin
      J:=I+1; while (J<=Length(Line)) and (Line[J] in [' ',#9]) do Inc(J);
      K:=J; while (K<=Length(Line)) and (Line[K] in ['0'..'9','.','+','-']) do Inc(K);
      Token:=Copy(Line,J,K-J);
      if UpCase(C)='M' then begin
        Mode:=StrToIntDef(Token,-1);
        if Mode in [3,4] then begin Result:=Result+LaserCmd; I:=K; Continue;end;
      end else if TryStrToFloat(Token,V,InvariantFS) and not IsNan(V) and not IsInfinite(V) then begin
        if (V<0) or (V>Limit) then begin
          Result:=Result+'S'+IntToStr(Trunc(EnsureRange(V,0.0,Double(Limit)))); I:=K; Continue;
        end;
      end;
    end;
    Result:=Result+C; Inc(I);
  end;
end;

function TransformGCodeForLaser(ASourceLines: TStrings; const Settings: TLaserSettings): TStringList;
var
  Pass, I, SVal: Integer;
  Line, LaserCmd: string;
  EffectiveFeed: Double;
begin
  Result := TStringList.Create;
  if (ASourceLines = nil) or (ASourceLines.Count = 0) then Exit;

  // Determina comando do laser (M4 dinamico ou M3 constante)
  if Settings.ControlMode = lcmM4Dynamic then LaserCmd := 'M4' else LaserCmd := 'M3';
  SVal := LaserCalcPowerS(Settings, Settings.LaserPower);
  if Settings.WorkMode = lwmCut then
  begin
    SVal := LaserCalcPowerS(Settings, Settings.PassPower);
    EffectiveFeed := Settings.PassFeed;
  end
  else if Settings.WorkMode = lwmEngrave then
  begin
    EffectiveFeed := Settings.EngraveFeed;
  end
  else
  begin
    SVal := LaserCalcPowerS(Settings, Settings.PerforatePower);
    EffectiveFeed := Settings.PerforateFeed;
  end;

  SVal:=Min(SVal,LaserCalcPowerS(Settings,Settings.MaxPower));
  Result.Add('; === MultiCNC Laser Preparation ===');
  Result.Add('M5 S0');
  if Settings.AirAssist and (Trim(Settings.AirAssistOnCmd) <> '') then
    Result.Add(Trim(Settings.AirAssistOnCmd) + ' ; Air assist on');

  for Pass := 1 to Max(1, Settings.PassCount) do
  begin
    if (Settings.WorkMode = lwmCut) and (Settings.PassCount > 1) then
      Result.Add(Format('; --- Pass %d of %d ---', [Pass, Settings.PassCount]));

    for I := 0 to ASourceLines.Count - 1 do
    begin
      Line := Trim(ASourceLines[I]);
      if Line = '' then Continue;

      Line := LimitLaserWords(Line,LaserCmd,SVal);

      // Substituicao de velocidade se habilitado
      if Settings.OverrideSpeeds then
        Line := ReplaceFeedWord(Line, EffectiveFeed);

      Result.Add(Line);
    end;

    // Entre passadas no corte
    if (Settings.WorkMode = lwmCut) and (Pass < Settings.PassCount) then
    begin
      Result.Add('M5 S0');
      if Settings.PassZStep > 0 then begin
        Result.Add('G91');
        Result.Add(Format('G0 Z-%.3f ; Z step per pass', [Settings.PassZStep], InvariantFS));
        Result.Add('G90');
      end;
      if Settings.PassPauseMS > 0 then
        Result.Add(Format('G4 P%.3f ; Pause between passes', [Settings.PassPauseMS / 1000.0], InvariantFS));
    end;
  end;

  // Encerramento seguro do laser e assistencia de ar
  Result.Add('M5 ; Laser off');
  if Settings.AirAssist and (Trim(Settings.AirAssistOffCmd) <> '') then
    Result.Add(Trim(Settings.AirAssistOffCmd) + ' ; Air assist off');
  Result.Add('; === Laser Job End ===');
end;

end.
