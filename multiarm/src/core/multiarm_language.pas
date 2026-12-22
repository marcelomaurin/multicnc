unit multiarm_language;

{ MultiArm - arquivo da linguagem .mpas para a IDE (tarefa M1, especificacao em
  docs/INTEGRACAO_IDE.md).

  Os comandos do robo saem de MA_PAS_COMMANDS, a mesma tabela que os registra no
  interpretador. As funcoes que ja vem no PascalScript estao em MA_PAS_BUILTINS
  ou, quando nao servem ao programa do robo, em MA_PAS_HIDDEN: o teste falha se o
  interpretador aceitar alguma que nao esteja em nenhuma das duas. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpjson, multiarm_pascal;

const
  MA_LANGUAGE_FILE = 'multiarm_linguagem.json';
  MA_LANGUAGE_FORMAT = 'MultiArm.Language';
  MA_LANGUAGE_SCHEMA = 1;
  { muda quando um comando entra, sai ou muda de assinatura }
  MA_LANGUAGE_VERSION = '0.2';

  MA_PAS_KEYWORDS: array[0..42] of string = (
    'and', 'array', 'begin', 'break', 'case', 'chr', 'const', 'continue', 'div', 'do', 'downto', 'else', 'end',
    'except', 'exit', 'false', 'finally', 'for', 'forward', 'function', 'if', 'in', 'mod', 'nil', 'not', 'of',
    'or', 'ord', 'out', 'procedure', 'program', 'record', 'repeat', 'set', 'shl', 'shr', 'then', 'to', 'true',
    'try', 'type', 'until', 'var');
  { palavras restantes, com o mesmo tratamento na IDE }
  MA_PAS_KEYWORDS_MORE: array[0..2] of string = ('while', 'with', 'xor');

  MA_PAS_TYPES: array[0..10] of TMAPasCommand = (
    (Obj: ''; Decl: 'Integer'; Help: 'Numero inteiro.'),
    (Obj: ''; Decl: 'Int64'; Help: 'Numero inteiro grande.'),
    (Obj: ''; Decl: 'Double'; Help: 'Numero com casas decimais.'),
    (Obj: ''; Decl: 'Boolean'; Help: 'True ou False.'),
    (Obj: ''; Decl: 'string'; Help: 'Texto.'),
    (Obj: ''; Decl: 'Char'; Help: 'Uma letra.'),
    (Obj: ''; Decl: 'Byte'; Help: 'Numero de 0 a 255.'),
    (Obj: ''; Decl: 'TObjeto'; Help: 'Objeto detectado pela visao (Id, Nome, X, Y, Z, Angulo, Largura, Comprimento, Altura, Confianca, Duvidoso).'),
    (Obj: ''; Decl: 'TObjetos'; Help: 'Lista de objetos detectados (array of TObjeto).'),
    (Obj: ''; Decl: 'TLugar'; Help: 'Posicao livre calculada em uma area (Id, Area, X, Y, Livre).'),
    (Obj: ''; Decl: 'TTrajetoria'; Help: 'Trajetoria calculada sem mover o robo (Id, X, Y, Z, Valida, Erro, Motivo).')
  );

  MA_PAS_OBJECT_HELP: array[0..5] of TMAPasCommand = (
    (Obj: 'Robo'; Decl: ''; Help: 'O braco: movimentos, velocidade e posicao atual.'),
    (Obj: 'Garra'; Decl: ''; Help: 'A garra do braco.'),
    (Obj: 'Esteira'; Decl: ''; Help: 'A esteira onde o braco anda, se houver.'),
    (Obj: 'Camera'; Decl: ''; Help: 'Selecao e captura de imagem da camera.'),
    (Obj: 'Visao'; Decl: ''; Help: 'Deteccao de objetos na mesa pela camera.'),
    (Obj: 'Areas'; Decl: ''; Help: 'Areas de trabalho e lugares livres na mesa.')
  );

  MA_PAS_BUILTINS: array[0..36] of TMAPasCommand = (
    (Obj: ''; Decl: 'function IntToStr(I: Int64): string'; Help: 'Numero inteiro para texto.'),
    (Obj: ''; Decl: 'function StrToInt(S: string): Integer'; Help: 'Texto para numero inteiro; erro se nao for numero.'),
    (Obj: ''; Decl: 'function StrToIntDef(S: string; Def: Integer): Integer'; Help: 'Texto para inteiro, ou Def se nao for numero.'),
    (Obj: ''; Decl: 'function FloatToStr(E: Extended): string'; Help: 'Numero com casas decimais para texto.'),
    (Obj: ''; Decl: 'function StrToFloat(S: string): Extended'; Help: 'Texto para numero com casas decimais.'),
    (Obj: ''; Decl: 'function StrToInt64(S: string): Int64'; Help: 'Texto para inteiro grande.'),
    (Obj: ''; Decl: 'function StrToInt64Def(S: string; Def: Int64): Int64'; Help: 'Texto para inteiro grande, ou Def.'),
    (Obj: ''; Decl: 'function Int64ToStr(I: Int64): string'; Help: 'Inteiro grande para texto.'),
    (Obj: ''; Decl: 'function Copy(S: string; Inicio, Quantos: Integer): string'; Help: 'Parte de um texto; o primeiro e 1.'),
    (Obj: ''; Decl: 'function Pos(Parte, S: string): Integer'; Help: 'Onde Parte aparece em S; 0 = nao aparece.'),
    (Obj: ''; Decl: 'procedure Delete(var S: string; Inicio, Quantos: Integer)'; Help: 'Apaga parte de um texto.'),
    (Obj: ''; Decl: 'procedure Insert(Parte: string; var S: string; Inicio: Integer)'; Help: 'Insere Parte em um texto.'),
    (Obj: ''; Decl: 'function Length(S: string): Integer'; Help: 'Tamanho de um texto. Para matriz, use GetArrayLength.'),
    (Obj: ''; Decl: 'procedure SetLength(var S: string; Tamanho: Integer)'; Help: 'Muda o tamanho de um texto. Para matriz, use SetArrayLength.'),
    (Obj: ''; Decl: 'function GetArrayLength(Matriz): Integer'; Help: 'Quantos itens a matriz tem.'),
    (Obj: ''; Decl: 'procedure SetArrayLength(var Matriz; Quantos: Integer)'; Help: 'Muda quantos itens a matriz tem.'),
    (Obj: ''; Decl: 'function UpperCase(S: string): string'; Help: 'Texto em maiusculas.'),
    (Obj: ''; Decl: 'function LowerCase(S: string): string'; Help: 'Texto em minusculas.'),
    (Obj: ''; Decl: 'function AnsiUpperCase(S: string): string'; Help: 'Texto em maiusculas, com acentos.'),
    (Obj: ''; Decl: 'function AnsiLowerCase(S: string): string'; Help: 'Texto em minusculas, com acentos.'),
    (Obj: ''; Decl: 'function Trim(S: string): string'; Help: 'Tira espacos do comeco e do fim.'),
    (Obj: ''; Decl: 'function StringOfChar(C: Char; Quantos: Integer): string'; Help: 'Repete uma letra.'),
    (Obj: ''; Decl: 'function Sin(E: Extended): Extended'; Help: 'Seno, em radianos.'),
    (Obj: ''; Decl: 'function Cos(E: Extended): Extended'; Help: 'Cosseno, em radianos.'),
    (Obj: ''; Decl: 'function Sqrt(E: Extended): Extended'; Help: 'Raiz quadrada.'),
    (Obj: ''; Decl: 'function Round(E: Extended): Integer'; Help: 'Arredonda para o inteiro mais proximo.'),
    (Obj: ''; Decl: 'function Trunc(E: Extended): Integer'; Help: 'Tira as casas decimais.'),
    (Obj: ''; Decl: 'function Int(E: Extended): Extended'; Help: 'Parte inteira, ainda como numero decimal.'),
    (Obj: ''; Decl: 'function Abs(E: Extended): Extended'; Help: 'Valor sem sinal.'),
    (Obj: ''; Decl: 'function Pi: Extended'; Help: '3,14159...'),
    (Obj: ''; Decl: 'procedure Inc(var X)'; Help: 'Soma 1.'),
    (Obj: ''; Decl: 'procedure Dec(var X)'; Help: 'Subtrai 1.'),
    (Obj: ''; Decl: 'procedure Include(var Conjunto; Item)'; Help: 'Poe um item no conjunto.'),
    (Obj: ''; Decl: 'procedure Exclude(var Conjunto; Item)'; Help: 'Tira um item do conjunto.'),
    (Obj: ''; Decl: 'function Low(X): Int64'; Help: 'Menor indice ou valor.'),
    (Obj: ''; Decl: 'function High(X): Int64'; Help: 'Maior indice ou valor.'),
    (Obj: ''; Decl: 'function PadL(S: string; Tamanho: Integer): string'; Help: 'Completa com espacos a esquerda.')
  );

  { aceitas pelo interpretador, mas sem uso no programa do robo }
  MA_PAS_HIDDEN =
    ' STRGET STRGET2 STRSET WSTRGET WSTRSET VARARRAYGET VARARRAYSET PADR PADZ REPLICATE UNASSIGNED VARISEMPTY' +
    ' VARISCLEAR NULL VARISNULL VARTYPE RAISELASTEXCEPTION RAISEEXCEPTION EXCEPTIONTYPE EXCEPTIONPARAM' +
    ' EXCEPTIONPROC EXCEPTIONPOS EXCEPTIONTOSTRING SIZEOF IDISPATCHINVOKE ';

  MA_PAS_SNIPPETS: array[0..3] of TMAPasCommand = (
    (Obj: 'programa';
     Decl: 'program Novo;'#10'begin'#10'  Robo.Velocidade(30);'#10'  Robo.Inicio;'#10'  Garra.Abrir;'#10'end.'#10;
     Help: 'Programa vazio, comecando da posicao inicial.'),
    (Obj: 'pegar';
     Decl: 'Garra.Abrir;'#10'Robo.MoverPara(X, Y, ZAlto);'#10'Robo.MoverPara(X, Y, ZBaixo);'#10'Garra.Fechar;'#10 +
       'Esperar(300);'#10'Robo.MoverPara(X, Y, ZAlto);'#10;
     Help: 'Desce, fecha a garra e sobe. Troque X, Y e as alturas.'),
    (Obj: 'tentar';
     Decl: 'try'#10'  Robo.MoverPara(X, Y, Z);'#10'except'#10'  Registrar(''Nao deu: '' + MotivoDoErro);'#10'end;'#10;
     Help: 'Trata um comando recusado sem parar o programa.'),
    (Obj: 'repetir';
     Decl: 'for I := 1 to 10 do'#10'begin'#10'  Registrar(''Volta '' + IntToStr(I));'#10'end;'#10;
     Help: 'Repete um numero certo de vezes.')
  );

{ 'procedure', 'function' }
function DeclKind(const ADecl: string): string;
{ declaracao sem a palavra procedure/function }
function DeclSignature(const ADecl: string): string;
function DeclName(const ADecl: string): string;

function LanguageToJSON: string;

implementation

function DeclKind(const ADecl: string): string;
begin
  Result := Copy(ADecl, 1, Pos(' ', ADecl) - 1);
end;

function DeclSignature(const ADecl: string): string;
begin
  Result := Trim(Copy(ADecl, Pos(' ', ADecl) + 1, MaxInt));
end;

function DeclName(const ADecl: string): string;
var S: string; I: Integer;
begin
  S := DeclSignature(ADecl);
  I := 1;
  while (I <= Length(S)) and (S[I] in ['A'..'Z', 'a'..'z', '0'..'9', '_']) do Inc(I);
  Result := Copy(S, 1, I - 1);
end;

function CommandObject(const C: TMAPasCommand): TJSONObject;
begin
  Result := TJSONObject.Create(['name', DeclName(C.Decl), 'kind', DeclKind(C.Decl),
    'signature', DeclSignature(C.Decl), 'help', C.Help]);
end;

function LanguageToJSON: string;
var Root, O: TJSONObject; A, M: TJSONArray; I, K, N: Integer;
begin
  Root := TJSONObject.Create(['format', MA_LANGUAGE_FORMAT, 'schema_version', MA_LANGUAGE_SCHEMA,
    'language_version', MA_LANGUAGE_VERSION]);
  try
    Root.Add('extensions', TJSONArray.Create([MA_PASCAL_EXT]));
    A := TJSONArray.Create; Root.Add('keywords', A);
    for I := 0 to High(MA_PAS_KEYWORDS) do A.Add(MA_PAS_KEYWORDS[I]);
    for I := 0 to High(MA_PAS_KEYWORDS_MORE) do A.Add(MA_PAS_KEYWORDS_MORE[I]);
    A := TJSONArray.Create; Root.Add('types', A);
    for I := 0 to High(MA_PAS_TYPES) do
    begin
      O := TJSONObject.Create(['name', MA_PAS_TYPES[I].Decl]);
      A.Add(O);
      M := TJSONArray.Create;
      for K := 0 to High(MA_PAS_FIELDS) do
        if MA_PAS_FIELDS[K].Obj = MA_PAS_TYPES[I].Decl then
        begin
          N := Pos(':', MA_PAS_FIELDS[K].Decl);
          M.Add(TJSONObject.Create(['name', Copy(MA_PAS_FIELDS[K].Decl, 1, N - 1),
            'type', Trim(Copy(MA_PAS_FIELDS[K].Decl, N + 1, MaxInt)), 'help', MA_PAS_FIELDS[K].Help]));
        end;
      if MA_PAS_TYPES[I].Decl = 'TObjetos' then O.Add('kind', 'array')
      else if M.Count > 0 then O.Add('kind', 'record')
      else O.Add('kind', 'basic');
      O.Add('help', MA_PAS_TYPES[I].Help);
      if MA_PAS_TYPES[I].Decl = 'TObjetos' then O.Add('element', 'TObjeto');
      if M.Count > 0 then O.Add('fields', M) else M.Free;
    end;
    A := TJSONArray.Create; Root.Add('objects', A);
    for K := 0 to High(MA_PAS_OBJECT_HELP) do
    begin
      M := TJSONArray.Create;
      O := TJSONObject.Create(['name', MA_PAS_OBJECT_HELP[K].Obj, 'type', 'T' + MA_PAS_OBJECT_HELP[K].Obj,
        'help', MA_PAS_OBJECT_HELP[K].Help]);
      O.Add('members', M);
      A.Add(O);
      for I := 0 to High(MA_PAS_COMMANDS) do
        if MA_PAS_COMMANDS[I].Obj = MA_PAS_OBJECT_HELP[K].Obj then M.Add(CommandObject(MA_PAS_COMMANDS[I]));
    end;
    A := TJSONArray.Create; Root.Add('functions', A);
    for I := 0 to High(MA_PAS_COMMANDS) do
      if MA_PAS_COMMANDS[I].Obj = '' then A.Add(CommandObject(MA_PAS_COMMANDS[I]));
    for I := 0 to High(MA_PAS_BUILTINS) do A.Add(CommandObject(MA_PAS_BUILTINS[I]));
    A := TJSONArray.Create; Root.Add('snippets', A);
    for I := 0 to High(MA_PAS_SNIPPETS) do
      A.Add(TJSONObject.Create(['name', MA_PAS_SNIPPETS[I].Obj, 'text', MA_PAS_SNIPPETS[I].Decl,
        'help', MA_PAS_SNIPPETS[I].Help]));
    Result := Root.FormatJSON + LineEnding;
  finally Root.Free; end;
end;

end.
