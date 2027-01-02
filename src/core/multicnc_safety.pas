unit multicnc_safety;

{ Regras aplicadas pelo nucleo a todo comando antes de chegar ao transporte.
  Nao substituem a parada de emergencia fisica nem os limites do firmware
  (no GRBL, habilite soft limits com $20=1 e homing com $22=1). }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Math, multisuite_numfmt, multicnc_types, multicnc_printer_profiles;

const
  { Linha maior que o buffer de linha do GRBL (80) com folga; acima disso o
    comando e rejeitado em vez de truncado pela controladora. }
  MaxCommandLength = 127;

type
  TWorkEnvelope = record
    X, Y, Z: Double; { curso util por eixo em mm; 0 = desconhecido }
  end;

  TSafetyValidator = class
  public
    class function CanMove(AState: TMachineState; AAxis: TAxis;
      const C: TMachineCapabilities; out Reason: string): Boolean;
    class function CheckJog(AState: TMachineState; AAxis: TAxis; ADistance, AFeed: Double;
      const C: TMachineCapabilities; const E: TWorkEnvelope; out Reason: string): Boolean;
    { Valida um movimento absoluto. Impressora: alvo dentro de 0..curso.
      Router e laser usam o zero da peca: -curso..curso. }
    class function CheckMoveTo(AState: TMachineState; AX, AY, AZ, AFeed: Double;
      const C: TMachineCapabilities; const E: TWorkEnvelope; out Reason: string): Boolean;
    { Valida uma linha de G-code ou comando de firmware. }
    class function CheckCommand(AState: TMachineState; const ALine: string;
      out Reason: string; AMaxHotend: Integer = ABSOLUTE_MAX_HOTEND_TEMP;
      AMaxBed: Integer = ABSOLUTE_MAX_BED_TEMP): Boolean;
    { Comandos aceitos em alarme: desbloqueio, referenciamento, consultas. }
    class function AllowedInAlarm(const ALine: string): Boolean;
    { Detecta "X10,5": virgula decimal gerada por configuracao regional. }
    class function HasDecimalComma(const ALine: string): Boolean;
  end;

implementation

class function TSafetyValidator.CanMove(AState: TMachineState; AAxis: TAxis;
  const C: TMachineCapabilities; out Reason: string): Boolean;
begin
  Reason := '';
  { Ociosa ou com comandos na fila: a controladora enfileira o proximo jog.
    Programa em execucao e barrado na sessao. }
  if AState in [msDisconnected, msConnecting, msAlarm, msError] then
  begin
    Reason := 'Machine state does not allow motion';
    Exit(False);
  end;
  if not (AAxis in C.Axes) then
  begin
    Reason := 'Axis not supported';
    Exit(False);
  end;
  Result := True;
end;

class function TSafetyValidator.CheckJog(AState: TMachineState; AAxis: TAxis;
  ADistance, AFeed: Double; const C: TMachineCapabilities; const E: TWorkEnvelope;
  out Reason: string): Boolean;
var Travel: Double;
begin
  Result := CanMove(AState, AAxis, C, Reason);
  if not Result then Exit;
  if (ADistance = 0) or IsNan(ADistance) or IsInfinite(ADistance) then
  begin
    Reason := 'Distancia invalida';
    Exit(False);
  end;
  if (AFeed <= 0) or IsNan(AFeed) or IsInfinite(AFeed) then
  begin
    Reason := 'Invalid feed rate';
    Exit(False);
  end;
  case AAxis of
    axX: Travel := E.X;
    axY: Travel := E.Y;
    axZ: Travel := E.Z;
  else
    Travel := 0;
  end;
  if (Travel > 0) and (Abs(ADistance) > Travel) then
  begin
    Reason := Format('Travel exceeds axis travel range (%.0f mm)', [Travel]);
    Exit(False);
  end;
end;

class function TSafetyValidator.CheckMoveTo(AState: TMachineState;
  AX, AY, AZ, AFeed: Double; const C: TMachineCapabilities; const E: TWorkEnvelope;
  out Reason: string): Boolean;

  function AxisOK(AAxis: TAxis; const AName: string; AValue, ATravel: Double): Boolean;
  var PartZero: Boolean;
  begin
    PartZero := C.HasSpindle or C.HasLaser;
    Result := False;
    if IsNan(AValue) or IsInfinite(AValue) then
    begin
      Reason := 'Coordenada ' + AName + ' invalida';
      Exit;
    end;
    if not (AAxis in C.Axes) then
    begin
      if AValue <> 0 then
      begin
        Reason := 'Eixo ' + AName + ' indisponivel';
        Exit;
      end;
    end
    else if ((AValue < 0) and not PartZero) or ((ATravel > 0) and (Abs(AValue) > ATravel)) then
    begin
      if PartZero then
        Reason := Format('%s fora do curso da maquina (-%.0f a %.0f mm)', [AName, ATravel, ATravel])
      else if ATravel > 0 then
        Reason := Format('%s fora do curso da maquina (0 a %.0f mm)', [AName, ATravel])
      else
        Reason := AName + ' negativo nao permitido';
      Exit;
    end;
    Result := True;
  end;

begin
  Reason := '';
  if AState in [msDisconnected, msConnecting, msAlarm, msError] then
  begin
    Reason := 'Machine state does not allow motion';
    Exit(False);
  end;
  if (AFeed <= 0) or IsNan(AFeed) or IsInfinite(AFeed) then
  begin
    Reason := 'Invalid feed rate';
    Exit(False);
  end;
  Result := AxisOK(axX, 'X', AX, E.X) and AxisOK(axY, 'Y', AY, E.Y) and
    AxisOK(axZ, 'Z', AZ, E.Z);
end;

class function TSafetyValidator.HasDecimalComma(const ALine: string): Boolean;
var I: Integer; InComment: Boolean;
begin
  Result := False;
  InComment := False;
  for I := 2 to Length(ALine) - 1 do
  begin
    if ALine[I] = '(' then InComment := True
    else if ALine[I] = ')' then InComment := False
    else if ALine[I] = ';' then Exit
    else if (not InComment) and (ALine[I] = ',') and
      (ALine[I - 1] in ['0'..'9']) and (ALine[I + 1] in ['0'..'9']) then
      Exit(True);
  end;
end;

class function TSafetyValidator.AllowedInAlarm(const ALine: string): Boolean;
var U: string;
begin
  U := UpperCase(Trim(ALine));
  Result :=
    (U = '$X') or (U = '$H') or (U = '$$') or (U = '$#') or
    (U = '$I') or (U = '$G') or (U = '$N') or (U = '$') or
    (U = '?') or (U = 'M999') or (U = 'M112') or (U = 'M410') or
    (U = 'M114') or (U = 'M105') or (U = 'M115') or (U = 'M119') or
    (U = 'M5') or (U = 'M107') or (U = 'M104 S0') or (U = 'M140 S0');
end;

{ Todas as temperaturas da linha: numero de linha (N10), comentario antes do
  comando, S e R juntos ou varios comandos na mesma linha nao escapam. }
function CheckTemperatures(const ALine: string; AMaxHotend, AMaxBed: Integer;
  out Reason: string): Boolean;
var
  Code, Token: string;
  I, J, M, Depth: Integer;
  Letter: Char;
  V, MaxV: Double;
  HasHot, HasBed, HasValue: Boolean;
begin
  Result := True;
  Code := ''; Depth := 0;
  for I := 1 to Length(ALine) do
  begin
    if ALine[I] = '(' then Inc(Depth)
    else if (ALine[I] = ')') and (Depth > 0) then Dec(Depth)
    else if Depth = 0 then
    begin
      if ALine[I] = ';' then Break;
      if ALine[I] > ' ' then Code := Code + UpCase(ALine[I]);
    end;
  end;
  HasHot := False; HasBed := False; HasValue := False; MaxV := 0;
  I := 1;
  while I <= Length(Code) do
  begin
    Letter := Code[I];
    Inc(I);
    if not (Letter in ['A'..'Z']) then Continue;
    J := I;
    while (J <= Length(Code)) and (Code[J] in ['0'..'9', '.', '+', '-']) do Inc(J);
    Token := Copy(Code, I, J - I);
    I := J;
    if Letter = 'M' then
    begin
      M := StrToIntDef(Token, -1);
      if (M = 117) or (M = 118) then Break;   { o resto e texto para a tela }
      if (M = 104) or (M = 109) then HasHot := True
      else if (M = 140) or (M = 190) or (M = 141) or (M = 191) then HasBed := True;
    end
    else if (Letter in ['S', 'R']) and (HasHot or HasBed) then
    begin
      if not TryStrToFloat(Token, V, InvariantFS) or IsNan(V) or IsInfinite(V) then
      begin
        Reason := 'Thermal Safety: temperatura invalida em ' + ALine;
        Exit(False);
      end;
      if V < 0 then MaxV := Infinity else MaxV := Max(MaxV, V);
      HasValue := True;
    end;
  end;
  if not HasValue then Exit;
  if HasHot and (MaxV > AMaxHotend) then
  begin
    if IsInfinite(MaxV) then MaxV := -1;
    Reason := Format('Thermal Safety: Hotend temp (%.0f C) exceeds hardware safety limit (%d C). Blocked to prevent burnout.',
      [MaxV, AMaxHotend]);
    Exit(False);
  end;
  if HasBed and (MaxV > AMaxBed) then
  begin
    if IsInfinite(MaxV) then MaxV := -1;
    Reason := Format('Thermal Safety: Bed temp (%.0f C) exceeds hardware safety limit (%d C). Blocked to prevent burnout.',
      [MaxV, AMaxBed]);
    Exit(False);
  end;
end;

class function TSafetyValidator.CheckCommand(AState: TMachineState; const ALine: string;
  out Reason: string; AMaxHotend, AMaxBed: Integer): Boolean;
var I: Integer; L: string;
begin
  Reason := '';
  Result := False;
  L := Trim(ALine);
  if L = '' then begin Reason := 'Comando vazio'; Exit; end;
  if AState in [msDisconnected, msConnecting] then
  begin
    Reason := 'Machine disconnected';
    Exit;
  end;
  if Length(L) > MaxCommandLength then
  begin
    Reason := Format('Linha com mais de %d caracteres', [MaxCommandLength]);
    Exit;
  end;
  for I := 1 to Length(L) do
    if (L[I] < ' ') and (L[I] <> #9) then
    begin
      Reason := 'Caractere de controle no comando';
      Exit;
    end;
  if HasDecimalComma(L) then
  begin
    Reason := 'Numero com virgula decimal (use ponto): ' + L;
    Exit;
  end;
  if (AState in [msAlarm, msError]) and not AllowedInAlarm(L) then
  begin
    Reason := 'Machine in alarm/error: unlock or home before moving';
    Exit;
  end;

  if not CheckTemperatures(L, AMaxHotend, AMaxBed, Reason) then Exit;
  Result := True;
end;

end.
