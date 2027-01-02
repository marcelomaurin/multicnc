unit simucnc_protocol;
{$mode objfpc}{$H+}

{ Adaptador local: mantém o simulador da biblioteca CHATGPT intacto.
  GRBL usa uma fila de linhas isolada para associar exatamente uma resposta
  terminal a cada comando; o Marlin mantém numeração, checksum e respostas
  originais do núcleo. Serial e TCP alimentam o mesmo enquadramento. }
interface

uses Classes, SysUtils, Math, aimarlinsimulator, aigcodeparser;

type
  TSimuTranslateLine = function(const Line: string): string of object;
  TSimuProtocol = class
  private
    FCore: TAIMarlinSimulator;
    FPrevious, FOnLine: TAIMarlinResponseEvent;
    FTranslate: TSimuTranslateLine;
    FQueue: TStringList;
    FBuffer: string;
    FGrbl, FDiscard, FActive, FInPump, FSilent: Boolean;
    FOverflowCount: Integer;
    FGrblUnits: Double;
    FGrblPlane: Byte;
    FGrblArcAbsIJK: Boolean;
    procedure Emit(const S: string);
    procedure CoreResponse(Sender: TObject; const S: string);
    procedure ClearInput;
    procedure DoLine(const Line: string);
    procedure DoGrblLine(const Line: string);
    function TryBuildGrblArc(const C: TAIGCodeCommand; out Normalized: string): Boolean;
    procedure Status;
    function Translate(const Line: string): string;
  public
    constructor Create(ACore: TAIMarlinSimulator);
    destructor Destroy; override;
    procedure Feed(const Data: string);
    procedure Pump;
    procedure Reset(Announce: Boolean = True);
    property Grbl: Boolean read FGrbl write FGrbl;
    property OnLine: TAIMarlinResponseEvent read FOnLine write FOnLine;
    property OnTranslate: TSimuTranslateLine read FTranslate write FTranslate;
  end;

implementation

const
  MAX_LINE = 1024;
  MAX_QUEUE = 128;
  GRBL_BANNER = 'Grbl 1.1h [''$'' for help] (SimuCNC)';

constructor TSimuProtocol.Create(ACore: TAIMarlinSimulator);
begin
  inherited Create;
  FCore := ACore;
  FQueue := TStringList.Create;
  FGrblUnits := 1.0;
  FGrblPlane := 17;
  FGrblArcAbsIJK := False;
  FPrevious := FCore.OnResponse;
  FCore.OnResponse := @CoreResponse;
end;

destructor TSimuProtocol.Destroy;
begin
  FCore.OnResponse := FPrevious;
  FQueue.Free;
  inherited Destroy;
end;

procedure TSimuProtocol.Emit(const S: string);
begin
  if not FSilent and Assigned(FPrevious) then FPrevious(FCore, S + #10);
end;

procedure TSimuProtocol.ClearInput;
begin
  FBuffer := '';
  FDiscard := False;
  FQueue.Clear;
  FOverflowCount := 0;
  FActive := False;
end;

procedure TSimuProtocol.Reset(Announce: Boolean);
begin
  ClearInput;
  FGrblUnits := 1.0;
  FGrblPlane := 17;
  FGrblArcAbsIJK := False;
  FSilent := not Announce;
  try
    FCore.Reset;
  finally
    FSilent := False;
  end;
end;

procedure TSimuProtocol.CoreResponse(Sender: TObject; const S: string);
var L: string;
begin
  L := Trim(S);
  if SameText(L, 'start') then
  begin
    ClearInput;
    if FGrbl then Emit(GRBL_BANNER) else Emit('start');
    Exit;
  end;
  if FSilent then Exit;
  if not FGrbl then
  begin
    if Assigned(FPrevious) then FPrevious(Sender, S);
    Exit;
  end;
  { O núcleo emite Error: seguido de ok em certos erros de execução; GRBL
    deve emitir apenas uma resposta terminal. A próxima linha não começa
    antes de SubmitLine/Advance retornar, logo o ok excedente é descartado. }
  if not FActive then Exit;
  if Pos('Error:', L) = 1 then
  begin
    FActive := False;
    if Pos('Unsupported', L) > 0 then Emit('error:20')
    else if Pos('outside build volume', L) > 0 then Emit('error:15')
    else Emit('error:2');
  end
  else if SameText(L, 'ok') then
  begin
    FActive := False;
    Emit('ok');
  end;
end;

function TSimuProtocol.Translate(const Line: string): string;
begin
  Result := Line;
  if Assigned(FTranslate) then Result := FTranslate(Line);
end;

procedure TSimuProtocol.Status;
var P, O: TAIMarlinPosition; S: string;
begin
  P := FCore.State.Position;
  O := FCore.Offset;
  if FCore.State.Killed then S := 'Alarm'
  else if FCore.State.Paused then S := 'Hold:0'
  else if FActive or (FQueue.Count > 0) or not FCore.IsIdle then S := 'Run'
  else S := 'Idle';
  Emit('<' + S + '|MPos:' + GCodeFloat(P.X) + ',' + GCodeFloat(P.Y) + ',' +
    GCodeFloat(P.Z) + '|WCO:' + GCodeFloat(-O.X) + ',' +
    GCodeFloat(-O.Y) + ',' + GCodeFloat(-O.Z) + '>');
end;

function HasAnyParamOutside(const C: TAIGCodeCommand; const Allowed: string): Boolean;
var K: Char;
begin
  Result := False;
  for K := 'A' to 'Z' do
    if C.Present[K] and (Pos(K, Allowed) = 0) then Exit(True);
end;

function TSimuProtocol.TryBuildGrblArc(const C: TAIGCodeCommand; out Normalized: string): Boolean;
var
  W: TAIMarlinPosition;
  TX, TY, TZ, U0, V0, U1, V1, CU, CV, R, Chord, RStart, REnd: Double;
  OffU, OffV, K: Char;
  HasAxis: Boolean;
begin
  Result := False; Normalized := '';
  if C.HasSubCode or HasAnyParamOutside(C, 'XYZIJKRFS') then Exit;
  for K := 'A' to 'Z' do
    if C.Present[K] and not C.HasValue[K] then Exit;
  if C.Present['R'] and (C.Present['I'] or C.Present['J'] or C.Present['K']) then Exit;
  W := FCore.WorkPosition;
  if FCore.State.RelativeXYZ then
  begin
    TX := W.X; if C.Present['X'] then TX := TX + C.Values['X'] * FGrblUnits;
    TY := W.Y; if C.Present['Y'] then TY := TY + C.Values['Y'] * FGrblUnits;
    TZ := W.Z; if C.Present['Z'] then TZ := TZ + C.Values['Z'] * FGrblUnits;
  end
  else
  begin
    if C.Present['X'] then TX := C.Values['X'] * FGrblUnits else TX := W.X;
    if C.Present['Y'] then TY := C.Values['Y'] * FGrblUnits else TY := W.Y;
    if C.Present['Z'] then TZ := C.Values['Z'] * FGrblUnits else TZ := W.Z;
  end;
  case FGrblPlane of
    18: begin U0 := W.X; V0 := W.Z; U1 := TX; V1 := TZ; OffU := 'I'; OffV := 'K'; end;
    19: begin U0 := W.Y; V0 := W.Z; U1 := TY; V1 := TZ; OffU := 'J'; OffV := 'K'; end;
  else
    begin U0 := W.X; V0 := W.Y; U1 := TX; V1 := TY; OffU := 'I'; OffV := 'J'; end;
  end;
  if C.Present['R'] then
  begin
    R := Abs(C.Values['R'] * FGrblUnits);
    Chord := Hypot(U1 - U0, V1 - V0);
    if (R <= 1e-6) or (Chord <= 1e-6) or (Chord > 2.0 * R + Max(0.05, 0.01 * R)) then Exit;
  end
  else
  begin
    if not (C.Present[OffU] or C.Present[OffV]) then Exit;
    if FGrblArcAbsIJK then
    begin
      if C.Present[OffU] then CU := C.Values[OffU] * FGrblUnits else CU := U0;
      if C.Present[OffV] then CV := C.Values[OffV] * FGrblUnits else CV := V0;
    end
    else
    begin
      CU := U0; if C.Present[OffU] then CU := CU + C.Values[OffU] * FGrblUnits;
      CV := V0; if C.Present[OffV] then CV := CV + C.Values[OffV] * FGrblUnits;
    end;
    RStart := Hypot(U0 - CU, V0 - CV);
    REnd := Hypot(U1 - CU, V1 - CV);
    if (RStart <= 1e-6) or (Abs(RStart - REnd) > Max(0.05, 0.01 * RStart)) then Exit;
  end;
  Normalized := 'G1';
  HasAxis := False;
  if C.Present['X'] then begin Normalized := Normalized + ' X' + GCodeFloat(C.Values['X']); HasAxis := True; end;
  if C.Present['Y'] then begin Normalized := Normalized + ' Y' + GCodeFloat(C.Values['Y']); HasAxis := True; end;
  if C.Present['Z'] then begin Normalized := Normalized + ' Z' + GCodeFloat(C.Values['Z']); HasAxis := True; end;
  if not HasAxis then
  begin
    if FCore.State.RelativeXYZ then Normalized := Normalized + ' X0'
    else Normalized := Normalized + ' X' + GCodeFloat(W.X / FGrblUnits);
  end;
  if C.Present['F'] then Normalized := Normalized + ' F' + GCodeFloat(C.Values['F']);
  if C.Present['S'] then Normalized := Normalized + ' S' + GCodeFloat(C.Values['S']);
  Result := True;
end;

procedure TSimuProtocol.DoGrblLine(const Line: string);
var C: TAIGCodeCommand; Err, U, Normalized: string;
begin
  FActive := True;
  U := UpperCase(Trim(Line));
  if Line = #0 then
  begin
    FActive := False; Emit('error:11'); Exit;
  end;
  if U = '$I' then
  begin
    FActive := False;
    Emit('[VER:1.1h:SimuCNC]');
    Emit('ok');
    Exit;
  end;
  if (U = '$H') or (U = '$X') or (Pos('$J=', U) = 1) then
  begin
    Normalized := Line;
  end
  else
  begin
    if not TAIGCodeParser.Parse(Line, C, Err) then
    begin
      FActive := False; Emit('error:2'); Exit;
    end;
    if C.Empty then
    begin
      { Já chegamos à cabeça da fila: nenhuma resposta é antecipada. }
      FActive := False; Emit('ok'); Exit;
    end;
    if not (C.Letter in ['G','M']) or C.HasLineNumber or C.HasChecksum then
    begin
      FActive := False; Emit('error:20'); Exit;
    end;
    if C.Letter = 'G' then
    begin
      if C.HasSubCode then
      begin
        if ((C.Code = 90) or (C.Code = 91)) and (C.SubCode = 1) then
        begin
          if HasAnyParamOutside(C, '') then begin FActive := False; Emit('error:2'); Exit; end;
          FGrblArcAbsIJK := C.Code = 90;
          Normalized := 'G4 P0';
        end
        else if (C.Code = 28) and (C.SubCode = 1) then
          Normalized := Translate(Line)
        else
        begin
          FActive := False; Emit('error:20'); Exit;
        end;
      end
      else if not (C.Code in [0,1,2,3,4,17,18,19,20,21,28,90,91,92,94]) then
      begin
        FActive := False; Emit('error:20'); Exit;
      end
      else if C.Code = 4 then
      begin
        { GRBL G4 P é em segundos; no Marlin P é em milissegundos e S em segundos. }
        if not C.Present['P'] or not C.HasValue['P'] or C.Present['S'] or
           (C.Values['P'] < 0) or HasAnyParamOutside(C, 'P') then
        begin
          FActive := False; Emit('error:2'); Exit;
        end;
        Normalized := 'G4 S' + GCodeFloat(C.Values['P']);
      end
      else if C.Code in [17,18,19] then
      begin
        if HasAnyParamOutside(C, '') then begin FActive := False; Emit('error:2'); Exit; end;
        FGrblPlane := C.Code;
        Normalized := 'G4 P0';
      end
      else if C.Code = 94 then
      begin
        if HasAnyParamOutside(C, '') then begin FActive := False; Emit('error:2'); Exit; end;
        Normalized := 'G4 P0';
      end
      else if C.Code in [2,3] then
      begin
        if not TryBuildGrblArc(C, Normalized) then
        begin
          FActive := False; Emit('error:20'); Exit;
        end;
      end
      else
      begin
        if C.Code = 20 then FGrblUnits := 25.4
        else if C.Code = 21 then FGrblUnits := 1.0;
        Normalized := Translate(Line);
      end;
    end
    else { C.Letter = 'M' }
    begin
      if C.HasSubCode or not (C.Code in [0,2,3,4,5,7,8,9,30]) then
      begin
        FActive := False; Emit('error:20'); Exit;
      end;
      if C.Code in [0,7,8,9] then
      begin
        if HasAnyParamOutside(C, '') then begin FActive := False; Emit('error:2'); Exit; end;
        Normalized := 'G4 P0';
      end
      else if C.Code = 2 then
      begin
        if HasAnyParamOutside(C, '') then begin FActive := False; Emit('error:2'); Exit; end;
        Normalized := 'M5';
      end
      else
        Normalized := Translate(Line);
    end;
  end;
  if not FCore.SubmitLine(Normalized) and FActive then
  begin
    FActive := False; Emit('error:2');
  end;
end;

procedure TSimuProtocol.Pump;
var L: string;
begin
  if not FGrbl or FInPump then Exit;
  FInPump := True;
  try
    while not FActive and FCore.IsIdle and not FCore.State.Paused and
          (FQueue.Count > 0) do
    begin
      L := FQueue[0]; FQueue.Delete(0);
      DoGrblLine(L);
    end;
    { A fila cheia não pode enviar erro de uma linha nova antes do ACK das
      anteriores. Recuse as linhas excedentes após a fila existente. }
    while not FActive and FCore.IsIdle and not FCore.State.Paused and
          (FOverflowCount > 0) do
    begin
      Dec(FOverflowCount); Emit('error:24');
    end;
  finally
    FInPump := False;
  end;
end;

procedure TSimuProtocol.DoLine(const Line: string);
var C: TAIGCodeCommand; Err: string;
begin
  if (Line <> #0) and (Trim(Line) = '') then Exit;
  if Assigned(FOnLine) and (Line <> #0) then FOnLine(FCore, Line);
  if FGrbl then
  begin
    if (FQueue.Count >= MAX_QUEUE) or (FOverflowCount > 0) then
    begin
      if FOverflowCount < MaxInt then Inc(FOverflowCount);
      Pump; Exit;
    end;
    FQueue.Add(Line);
    Pump;
    Exit;
  end;
  if Line = #0 then
  begin
    Emit('Error:Input line too long');
    Emit('Resend:' + IntToStr(FCore.LastLineNumber + 1));
    Exit;
  end;
  if (Pos('$', Trim(Line)) = 1) or (Trim(Line) = '?') then
  begin
    Emit('Error:GRBL command in Marlin mode');
    Exit;
  end;
  { Comentário puro precisa de ACK ordenado também no Marlin. Não converta
    linhas numeradas/checksum: o núcleo valida e mantém a sua sequência. }
  if TAIGCodeParser.Parse(Line, C, Err) and C.Empty and
     not C.HasLineNumber and not C.HasChecksum then
    FCore.SubmitLine('G4 P0')
  else FCore.SubmitLine(Translate(Line));
end;

procedure TSimuProtocol.Feed(const Data: string);
var I: Integer; Ch: Char; L: string;
begin
  for I := 1 to Length(Data) do
  begin
    Ch := Data[I];
    if FGrbl then
      case Ch of
        '?': begin Status; Continue; end;
        '!': begin FCore.Pause; Continue; end;
        '~': begin FCore.Resume; Pump; Continue; end;
        #24: begin Reset; Continue; end;
      end;
    if Ch in [#10,#13] then
    begin
      if FDiscard then L := #0 else L := FBuffer;
      FBuffer := ''; FDiscard := False;
      DoLine(L);
    end
    else if not FDiscard then
    begin
      if Length(FBuffer) >= MAX_LINE then
      begin FBuffer := ''; FDiscard := True; end
      else FBuffer := FBuffer + Ch;
    end;
  end;
end;

end.
