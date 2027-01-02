unit multicnc_programstop;

{ Parada programada (M0). O MultiCNC nao repassa o M0: para de enviar, espera a
  maquina terminar, desliga o laser e so continua com a confirmacao do operador.
  O texto entre parenteses (padrao MSG do G-code) vira a mensagem da tela:

    M0 (MSG,TROCAR FACE: vire a placa)

  "TROCAR FACE" identifica a troca de face da placa gerada pelo LaserPCB. Um
  outro enviador de G-code entende a mesma linha como pausa comum. }

{$mode objfpc}{$H+}

interface

const
  FLIP_FACE_MARK = 'TROCAR FACE';

{ True se a linha e uma parada M0; AText = mensagem (pode ser vazia) }
function IsProgramStop(const Line: string; out AText: string; out AFlipFace: Boolean): Boolean;
{ Igual, e devolve em ARest o que a linha faz antes de parar: em "G0 Z10 M0"
  a maquina sobe primeiro e so depois para (ordem do RS-274). }
function SplitProgramStop(const Line: string; out ARest, AText: string; out AFlipFace: Boolean): Boolean;

implementation

uses
  SysUtils, multicnc_streamer;

function IsProgramStop(const Line: string; out AText: string; out AFlipFace: Boolean): Boolean;
var Rest: string;
begin
  Result := SplitProgramStop(Line, Rest, AText, AFlipFace);
end;

function SplitProgramStop(const Line: string; out ARest, AText: string; out AFlipFace: Boolean): Boolean;
var
  U, W: string;
  I, J, K: Integer;
  HasAction: Boolean;
begin
  ARest := '';
  AText := '';
  AFlipFace := False;
  Result := False;
  { caminho rapido: a maioria das linhas nao tem M }
  if (Pos('M', Line) = 0) and (Pos('m', Line) = 0) then Exit;
  U := UpperCase(TGCodeStreamer.CleanLine(Line));
  if (U = '') or (U[1] = '$') then Exit;
  HasAction := False;
  I := 1;
  while I <= Length(U) do
  begin
    if not (U[I] in ['A'..'Z']) then begin Inc(I); Continue; end;
    J := I + 1;
    while (J <= Length(U)) and (U[J] in [' ', #9]) do Inc(J);
    K := J;
    while (K <= Length(U)) and (U[K] in ['0'..'9', '.', '+', '-']) do Inc(K);
    W := U[I] + Copy(U, J, K - J);
    if (W = 'M117') or (W = 'M118') then Exit(False);   { texto livre }
    if (W = 'M0') or (W = 'M00') then Result := True
    else if U[I] <> 'N' then
    begin
      if ARest <> '' then ARest := ARest + ' ';
      ARest := ARest + W;
      { S e P soltos sao argumentos do proprio M0 }
      if not (U[I] in ['S', 'P']) then HasAction := True;
    end;
    I := K;
  end;
  if not Result or not HasAction then ARest := '';
  if not Result then Exit;
  I := Pos('(', Line);
  J := Pos(')', Line);
  if (I > 0) and (J > I) then AText := Trim(Copy(Line, I + 1, J - I - 1))
  else if Pos(';', Line) > 0 then AText := Trim(Copy(Line, Pos(';', Line) + 1, MaxInt));
  if SameText(Copy(AText, 1, 4), 'MSG,') then AText := Trim(Copy(AText, 5, MaxInt));
  AFlipFace := Pos(FLIP_FACE_MARK, UpperCase(AText)) > 0;
end;

end.
