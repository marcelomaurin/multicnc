unit laserpcb_msgtr;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, multisuite_i18n;

function LPTrBackendMessage(const AMsg: string): string;
procedure LPTrBackendLines(AStrings: TStrings);

implementation

const
  PREFIX_KEYS: array[0..25] of string = (
    'Nome reservado pela biblioteca:',
    'Nome repetido no conjunto:',
    'Dimensoes invalidas:',
    'Posicao ou rotacao invalida:',
    'Componente fora da placa:',
    'Pad invalido:',
    'Mais de uma camada:',
    'Arquivo nao encontrado:',
    'Pasta nao encontrada:',
    'Nenhum Gerber na pasta:',
    'Nao foi possivel substituir',
    'Projeto: valor invalido em',
    'Gerber sem geometria reconhecida:',
    'Projeto: parametros invalidos na camada',
    'Arquivo de Setup inválido:',
    'Setup: valores inválidos em',
    'Coordenada sem ferramenta:',
    'SVG usa recorte ou mascara nao suportados:',
    'Elementos SVG ignorados:',
    'Potencia/velocidade nao calibradas no ponto',
    'Coordenada invalida no ponto',
    'Potencia invalida no ponto',
    'Velocidade invalida no ponto',
    'Furacao:',
    'Marcacao:',
    'Aviso:'
  );

function StartsWithText(const S, Prefix: string): Boolean;
begin
  Result := (Length(S) >= Length(Prefix)) and
    (Copy(S, 1, Length(Prefix)) = Prefix);
end;

function TranslateSingleLine(const S: string): string;
var
  T, LeftPart, RightPart, A, B, C: string;
  P, P2, P3, I: Integer;
begin
  Result := Trim(S);
  if Result = '' then Exit('');

  T := SuiteTr(Result);
  if T <> Result then Exit(T);

  { Abertura D12: macro desconhecida X }
  if StartsWithText(Result, 'Abertura ') then
  begin
    P := Pos(': macro desconhecida ', Result);
    if P > 10 then
    begin
      A := Copy(Result, 10, P - 10);
      B := Copy(Result, P + Length(': macro desconhecida '), MaxInt);
      Exit(Format(SuiteTr('Abertura %s: macro desconhecida %s'), [A, B]));
    end;
    P := Pos(' nao definida', Result);
    if (P > 10) and (P + Length(' nao definida') - 1 = Length(Result)) then
    begin
      A := Copy(Result, 10, P - 10);
      Exit(Format(SuiteTr('Abertura %s nao definida'), [A]));
    end;
  end;

  { Ferramenta T1 sem diametro }
  if StartsWithText(Result, 'Ferramenta ') then
  begin
    P := Pos(' sem diametro', Result);
    if (P > 12) and (P + Length(' sem diametro') - 1 = Length(Result)) then
    begin
      A := Copy(Result, 12, P - 12);
      Exit(Format(SuiteTr('Ferramenta %s sem diametro'), [A]));
    end;
  end;

  { Macro X: primitiva 5 ignorada }
  if StartsWithText(Result, 'Macro ') then
  begin
    P := Pos(': primitiva ', Result);
    P2 := Pos(' ignorada', Result);
    if (P > 7) and (P2 > P + 12) then
    begin
      A := Copy(Result, 7, P - 7);
      B := Copy(Result, P + 12, P2 - (P + 12));
      Exit(Format(SuiteTr('Macro %s: primitiva %s ignorada'), [A, B]));
    end;
  end;

  { Comando antigo %MO ignorado }
  if StartsWithText(Result, 'Comando antigo ') then
  begin
    P := Pos(' ignorado', Result);
    if (P > 16) and (P + Length(' ignorado') - 1 = Length(Result)) then
    begin
      A := Copy(Result, 16, P - 16);
      Exit(Format(SuiteTr('Comando antigo %s ignorado'), [A]));
    end;
  end;

  { A placa não tem "X". Importe a camada ou coloque componentes. }
  if StartsWithText(Result, 'A placa não tem "') then
  begin
    P := Pos('". Importe a camada ou coloque componentes.', Result);
    { pela variavel: Length do literal contaria letras, e Copy conta bytes }
    A := 'A placa não tem "'; I := Length(A)+1;
    if P > I then
    begin
      A := SuiteTr(Copy(Result, I, P - I)); { nome da camada }
      Exit(Format(SuiteTr('A placa não tem "%s". Importe a camada ou coloque componentes.'), [A]));
    end;
  end;

  { Lista invalida: "X" }
  if StartsWithText(Result, 'Lista invalida: "') and (Result[Length(Result)] = '"') then
  begin
    A := Copy(Result, 18, Length(Result) - 18);
    Exit(Format(SuiteTr('Lista invalida: "%s"'), [A]));
  end;

  { Use no maximo N valores. }
  if StartsWithText(Result, 'Use no maximo ') then
  begin
    P := Pos(' valores.', Result);
    if (P > 15) and (P + Length(' valores.') - 1 = Length(Result)) then
    begin
      A := Copy(Result, 15, P - 15);
      Exit(Format(SuiteTr('Use no maximo %s valores.'), [A]));
    end;
  end;

  { Projeto gravado em X, mas nao foi possivel renomear. }
  if StartsWithText(Result, 'Projeto gravado em ') then
  begin
    P := Pos(', mas nao foi possivel renomear.', Result);
    if P > 20 then
    begin
      A := Copy(Result, 20, P - 20);
      Exit(Format(SuiteTr('Projeto gravado em %s, mas nao foi possivel renomear.'), [A]));
    end;
  end;

  { CAM vazio: o feixe (%.3f mm) e grande demais para a placa }
  if StartsWithText(Result, 'CAM vazio: o feixe (') then
  begin
    P := Pos(' mm) e grande demais para a placa', Result);
    if P > 21 then
    begin
      A := Copy(Result, 21, P - 21);
      Exit(Format(SuiteTr('CAM vazio: o feixe (%s mm) e grande demais para a placa'), [A]));
    end;
  end;

  { CAM vazio: feixe %.3f mm ou resolucao %.3f mm nao cabem no desenho; diminua o feixe ou a resolucao }
  if StartsWithText(Result, 'CAM vazio: feixe ') then
  begin
    P := Pos(' mm ou resolucao ', Result);
    P2 := Pos(' mm nao cabem no desenho; diminua o feixe ou a resolucao', Result);
    if (P > 18) and (P2 > P + 17) then
    begin
      A := Copy(Result, 18, P - 18);
      B := Copy(Result, P + 17, P2 - (P + 17));
      Exit(Format(SuiteTr('CAM vazio: feixe %s mm ou resolucao %s mm nao cabem no desenho; diminua o feixe ou a resolucao'), [A, B]));
    end;
  end;

  { A colide com B }
  P := Pos(' colide com ', Result);
  if P > 1 then
  begin
    A := Copy(Result, 1, P - 1);
    B := Copy(Result, P + Length(' colide com '), MaxInt);
    Exit(Format(SuiteTr('%s colide com %s'), [A, B]));
  end;

  { Prefixos conhecidos seguidos de argumento dinamico }
  for I := Low(PREFIX_KEYS) to High(PREFIX_KEYS) do
  begin
    if StartsWithText(Result, PREFIX_KEYS[I]) then
    begin
      RightPart := Trim(Copy(Result, Length(PREFIX_KEYS[I]) + 1, MaxInt));
      C := SuiteTr(PREFIX_KEYS[I]);
      if RightPart <> '' then
      begin
        if PREFIX_KEYS[I] = 'Aviso:' then
          Exit(C + ' ' + TranslateSingleLine(RightPart))
        else if (PREFIX_KEYS[I] = 'Mais de uma camada:') or
          (PREFIX_KEYS[I] = 'Setup: valores inválidos em') then
          Exit(C + ' ' + SuiteTr(RightPart)) { nome da camada ou do tipo }
        else
          Exit(C + ' ' + RightPart);
      end
      else
        Exit(C);
    end;
  end;

  { <Prefixo>: <Mensagem> (ex: "C01 Trilhas: potencia nao calibrada") }
  P := Pos(': ', Result);
  if P > 1 then
  begin
    LeftPart := Copy(Result, 1, P - 1);
    RightPart := Trim(Copy(Result, P + 2, MaxInt));
    T := TranslateSingleLine(RightPart);
    P3 := Pos(':', LeftPart);
    if P3 = 0 then
    begin
      A := SuiteTr(LeftPart);
      Exit(A + ': ' + T);
    end;
    Exit(LeftPart + ': ' + T);
  end;
end;

function LPTrBackendMessage(const AMsg: string): string;
var
  SL: TStringList;
  I: Integer;
begin
  if Trim(AMsg) = '' then Exit('');
  if (Pos(#10, AMsg) = 0) and (Pos(#13, AMsg) = 0) then
    Exit(TranslateSingleLine(AMsg));
  SL := TStringList.Create;
  try
    SL.Text := AMsg;
    for I := 0 to SL.Count - 1 do
      if Trim(SL[I]) <> '' then
        SL[I] := TranslateSingleLine(SL[I]);
    Result := TrimRight(SL.Text);
  finally
    SL.Free;
  end;
end;

procedure LPTrBackendLines(AStrings: TStrings);
var
  I: Integer;
begin
  if AStrings = nil then Exit;
  for I := 0 to AStrings.Count - 1 do
    if Trim(AStrings[I]) <> '' then
      AStrings[I] := TranslateSingleLine(AStrings[I]);
end;

end.
