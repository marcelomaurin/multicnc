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

implementation

uses
  SysUtils, multicnc_streamer;

function IsProgramStop(const Line: string; out AText: string; out AFlipFace: Boolean): Boolean;
var
  U: string;
  I, J: Integer;
begin
  AText := '';
  AFlipFace := False;
  U := UpperCase(TGCodeStreamer.CleanLine(Line));
  U := StringReplace(StringReplace(U, ' ', '', [rfReplaceAll]), #9, '', [rfReplaceAll]);
  if (U <> '') and (U[1] = 'N') then
  begin
    I := 2;
    while (I <= Length(U)) and (U[I] in ['0'..'9']) do Inc(I);
    Delete(U, 1, I - 1);
  end;
  Result := (U = 'M0') or (U = 'M00');
  if not Result then Exit;
  I := Pos('(', Line);
  J := Pos(')', Line);
  if (I > 0) and (J > I) then AText := Trim(Copy(Line, I + 1, J - I - 1))
  else if Pos(';', Line) > 0 then AText := Trim(Copy(Line, Pos(';', Line) + 1, MaxInt));
  if SameText(Copy(AText, 1, 4), 'MSG,') then AText := Trim(Copy(AText, 5, MaxInt));
  AFlipFace := Pos(FLIP_FACE_MARK, UpperCase(AText)) > 0;
end;

end.
