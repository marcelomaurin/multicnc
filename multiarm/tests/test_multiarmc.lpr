program test_multiarmc;
{ Arquivo da linguagem para a IDE e multiarmc (M1): o arquivo e o interpretador
  aceitam as mesmas coisas, nos dois sentidos; erros com linha e coluna;
  simulacao; codigos de saida; nenhuma unit serial ou de camera entra. }
{$mode objfpc}{$H+}
uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  LazUTF8, Classes, SysUtils, fpjson, jsonparser, airobot_fakedriver,
  multiarm_pascal, multiarm_language, multiarm_cli;

type
  TSink = class
    L: TStringList;
    procedure Put(const S: string);
  end;

var
  Passed: Integer;
  Sink: TSink;
  Cli: TMACli;
  Dir: string;

procedure TSink.Put(const S: string);
begin
  L.Add(S);
end;

procedure Check(B: Boolean; const Msg: string);
begin
  if not B then
  begin
    Writeln('FAIL: ', Msg);
    Writeln(Sink.L.Text);
    Halt(1);
  end;
  Inc(Passed);
end;

function Prog(const ASource: string): string;
var F: TFileStream;
begin
  Result := Dir + 'programa.mpas';
  F := TFileStream.Create(Result, fmCreate);
  try if ASource <> '' then F.WriteBuffer(ASource[1], Length(ASource)); finally F.Free; end;
end;

function Run(const AArgs: array of string): Integer;
begin
  Sink.L.Clear;
  Result := Cli.Run(AArgs);
end;

{ primeiro evento desse tipo, ou nil }
function FindEvent(const AName: string): TJSONObject;
var I: Integer; J: TJSONData;
begin
  for I := 0 to Sink.L.Count - 1 do
  begin
    J := GetJSON(Sink.L[I]);
    if TJSONObject(J).Get('event', '') = AName then Exit(TJSONObject(J));
    J.Free;
  end;
  Result := nil;
end;

{ bytes do texto: comparar textos converteria a codificacao }
function Hex(const S: string): string;
var I: Integer;
begin
  Result := '';
  for I := 1 to Length(S) do Result := Result + IntToHex(Ord(S[I]), 2);
end;

{ valor de um tipo, para montar uma chamada }
function Sample(const AParam: string): string;
var T: string;
begin
  T := LowerCase(Trim(Copy(AParam, Pos(':', AParam) + 1, MaxInt)));
  if Pos('array of const', T) > 0 then Exit('[1]');
  if Pos('array of', T) > 0 then Exit('[1.0]');
  if T = 'string' then Exit('S');
  if T = 'char' then Exit('C');
  if (T = 'integer') or (T = 'int64') then Exit('N');
  if T = 'ttrajetoria' then Exit('Traj');
  if T = 'tobjeto' then Exit('Obj');
  if T = 'tlugar' then Exit('Lug');
  Result := 'R';
end;

{ chamada montada pela assinatura do arquivo, como a IDE faria }
function CallOf(const ASignature: string): string;
var A, Name, One, Args, Names, Tp: string; I: Integer; Parts, Sub: TStringArray; K: Integer;
begin
  I := Pos('(', ASignature);
  if I = 0 then
  begin
    Result := ASignature;
    if Pos(':', Result) > 0 then Result := Trim(Copy(Result, 1, Pos(':', Result) - 1));
    Exit;
  end;
  Name := Copy(ASignature, 1, I - 1);
  A := Copy(ASignature, I + 1, Pos(')', ASignature) - I - 1);
  Args := '';
  Parts := A.Split([';']);
  for K := 0 to High(Parts) do
  begin
    One := Trim(Parts[K]);
    Tp := Copy(One, Pos(':', One), MaxInt);
    if Pos(':', One) = 0 then
    begin
      { sem tipo: depende da funcao }
      if Pos('Matriz', One) > 0 then Names := 'V'
      else if Pos('Conjunto', One) > 0 then Names := 'Q'
      else if One = 'Item' then Names := 'e1'
      else if (Name = 'Low') or (Name = 'High') then Names := 'V'
      else Names := 'N';
      if Args <> '' then Args := Args + ', ';
      Args := Args + Names;
      Continue;
    end;
    Sub := Copy(One, 1, Pos(':', One) - 1).Split([',']);
    for I := 0 to High(Sub) do
    begin
      if Args <> '' then Args := Args + ', ';
      Args := Args + Sample(Tp);
    end;
  end;
  Result := Name + '(' + Args + ')';
end;

const
  HEAD = 'program T;'#10'type TE = (e1, e2); TQ = set of TE;'#10 +
    'var S: string; C: Char; N: Integer; R: Double; V: array of Integer; Q: TQ; Traj: TTrajetoria; Obj: TObjeto; Lug: TLugar;'#10'begin'#10;

procedure TestLanguage;
var
  J: TJSONData; Root, O: TJSONObject; A, M: TJSONArray; I, K: Integer; P: TMAPascal; D: TAIRobotFakeDriver;
  Accepted, Listed: TStringList; Src, Kind: string; NArrays: Integer = 0; NRecords: Integer = 0;

  procedure Compiles(const ACall, AKind, AWhat: string);
  begin
    Check((AKind = 'procedure') or (AKind = 'function'), 'tipo de ' + AWhat);
    Src := HEAD + '  ' + ACall + ';'#10'end.';
    Check(P.Check(Src), AWhat + ' compila: ' + ACall + ' -> ' + P.Message);
  end;

begin
  Check(Run(['--language', '-']) = MA_CLI_OK, 'linguagem na tela');
  J := GetJSON(Sink.L.Text);
  D := TAIRobotFakeDriver.Create(nil); P := TMAPascal.Create(D);
  Accepted := TStringList.Create; Listed := TStringList.Create;
  try
    Root := TJSONObject(J);
    Check((Root.Get('format', '') = 'MultiArm.Language') and (Root.Get('schema_version', 0) = 1), 'formato e versao');
    Check(Root.Arrays['extensions'].Strings[0] = '.mpas', 'extensao');
    { arquivo -> interpretador }
    A := Root.Arrays['objects'];
    Check(A.Count = 6, 'seis objetos');
    K := 0;
    for I := 0 to A.Count - 1 do
    begin
      O := A.Objects[I]; M := O.Arrays['members'];
      Check((M.Count > 0) and (O.Get('help', '') <> ''), 'membros de ' + O.Get('name', ''));
      for K := 0 to M.Count - 1 do
      begin
        Check(M.Objects[K].Get('help', '') <> '', 'ajuda de ' + M.Objects[K].Get('name', ''));
        Compiles(O.Get('name', '') + '.' + CallOf(M.Objects[K].Get('signature', '')), M.Objects[K].Get('kind', ''),
          O.Get('name', '') + '.' + M.Objects[K].Get('name', ''));
      end;
      Check(not P.Check(HEAD + O.Get('name', '') + '.NaoExiste; end.'), 'membro fora da tabela e recusado');
    end;
    M := Root.Arrays['functions'];
    for I := 0 to M.Count - 1 do
    begin
      Kind := M.Objects[I].Get('kind', '');
      Listed.Add(UpperCase(M.Objects[I].Get('name', '')));
      Compiles(CallOf(M.Objects[I].Get('signature', '')), Kind, 'funcao ' + M.Objects[I].Get('name', ''));
    end;
    A := Root.Arrays['types'];
    for I := 0 to A.Count - 1 do
    begin
      O := A.Objects[I];
      Check(P.Check('program T; var X: ' + O.Get('name', '') + '; begin end.'), 'tipo ' + O.Get('name', ''));
      if O.Get('kind', '') = 'array' then
      begin
        Inc(NArrays);
        Check(P.Check('program T; var X: ' + O.Get('name', '') + '; Y: ' + O.Get('element', '') + '; begin Y := X[0]; end.'),
          'item de ' + O.Get('name', '') + ': ' + P.Message);
      end;
      if O.Find('fields') <> nil then
      begin
        Inc(NRecords);
        M := O.Arrays['fields'];
        for K := 0 to M.Count - 1 do
          Check(P.Check('program T; var X: ' + O.Get('name', '') + '; Y: ' + M.Objects[K].Get('type', '') +
            '; begin Y := X.' + M.Objects[K].Get('name', '') + '; end.'), 'campo ' + O.Get('name', '') + '.' +
            M.Objects[K].Get('name', '') + ': ' + P.Message);
      end;
    end;
    Check((NArrays = 1) and (NRecords = 3), 'TObjetos com o tipo do item e tres registros com os campos');
    { interpretador -> arquivo }
    ListAcceptedFunctions(Accepted);
    Check(Accepted.Count > 40, 'lista do interpretador');
    for I := 0 to Accepted.Count - 1 do
      Check((Listed.IndexOf(UpperCase(Accepted[I])) >= 0) or (Pos(' ' + UpperCase(Accepted[I]) + ' ', MA_PAS_HIDDEN) > 0),
        'aceita pelo interpretador e fora do arquivo: ' + Accepted[I]);
    K := 0;
    for I := 0 to High(MA_PAS_COMMANDS) do if MA_PAS_COMMANDS[I].Obj <> '' then Inc(K);
    A := Root.Arrays['objects'];
    for I := 0 to A.Count - 1 do Dec(K, A.Objects[I].Arrays['members'].Count);
    Check(K = 0, 'todos os comandos da tabela estao no arquivo');
    Check(Root.Arrays['keywords'].Count = 46, 'palavras da linguagem');
    { modelos prontos: completados, compilam }
    A := Root.Arrays['snippets'];
    for I := 0 to A.Count - 1 do
    begin
      Src := A.Objects[I].Get('text', '');
      if A.Objects[I].Get('name', '') <> 'programa' then
        Src := 'program T; var X, Y, Z, ZAlto, ZBaixo: Double; I: Integer; begin ' + Src + ' end.';
      Check(P.Check(Src), 'modelo ' + A.Objects[I].Get('name', '') + ': ' + P.Message);
    end;
  finally Accepted.Free; Listed.Free; P.Free; D.Free; J.Free; end;
  Check(Run(['--language', Dir + 'l.json']) = MA_CLI_OK, 'linguagem em arquivo');
  Check(FileExists(Dir + 'l.json'), 'arquivo gravado');
  Check(Run(['--language', Dir + 'nao' + PathDelim + 'existe' + PathDelim + 'l.json']) = MA_CLI_USAGE, 'pasta ausente');
end;

procedure TestCheck;
var E: TJSONObject; Fn: string;
begin
  Fn := Prog('begin'#10'  Robo.Inicio;'#10'end.');
  Check((Run(['--check', Fn]) = MA_CLI_OK) and (Sink.L.Count = 1), 'programa certo');
  Fn := Prog(#$EF#$BB#$BF'begin'#13#10'  Robo.Inicio;'#13#10'  Robo.Voar;'#13#10'end.');
  Check(Run(['--check', Fn]) = MA_CLI_PROGRAM_ERROR, 'programa errado');
  Check(Pos(Fn + ':3:8: ', Sink.L[0]) = 1, 'arquivo:linha:coluna com BOM e CRLF');
  Check(Run(['--json', '--check', Fn]) = MA_CLI_PROGRAM_ERROR, 'erro em JSON');
  E := FindEvent('error');
  Check((E <> nil) and (E.Get('line', 0) = 3) and (E.Get('column', 0) = 8) and (E.Get('file', '') = Fn), 'linha e coluna em JSON');
  E.Free;
  Check(Run(['--check', Prog('')]) = MA_CLI_PROGRAM_ERROR, 'arquivo vazio');
  Check(Run(['--check', Prog('procedure X; external ''x@y.dll stdcall''; begin X; end.')]) = MA_CLI_PROGRAM_ERROR, 'external recusado');
end;

procedure TestSimulate;
var E: TJSONObject; Fn: string; T0: QWord;
begin
  Fn := Prog('begin'#10'  Robo.MoverJunta(1, 100);'#10'  Registrar(''a'#$C3#$A7#$C3#$A3'o'');'#10 +
    '  if Perguntar(''Pode?'') then Garra.Fechar;'#10'end.');
  Check(Run(['--simulate', Fn]) = MA_CLI_OK, 'simula');
  Check((Hex(Sink.L[0]) = '61C3A7C3A36F') and (Pos('Pode?', Sink.L[1]) > 0), 'registro e pergunta');
  Check(Run(['--simulate', Fn, '--json']) = MA_CLI_OK, 'simula em JSON');
  E := FindEvent('log');
  Check((E <> nil) and (Hex(E.Get('text', '')) = '61C3A7C3A36F') and (E.Get('line', 0) = 3), 'acento e linha no registro');
  E.Free;
  E := FindEvent('robot');
  Check((E <> nil) and E.Get('simulated', False) and (Abs(E.Arrays['joints'].Floats[1] - 10) < 0.01), 'posicao final simulada');
  E.Free;
  E := FindEvent('state');
  Check((E <> nil) and (E.Get('state', '') = 'executando'), 'estado');
  E.Free;

  Fn := Prog('begin'#10'  Registrar(''antes'');'#10'  Robo.MoverPara(5000, 0, 10);'#10'  Registrar(''depois'');'#10'end.');
  Check(Run(['--simulate', Fn]) = MA_CLI_PROGRAM_ERROR, 'fora do alcance');
  Check((Pos(Fn + ':3:', Sink.L[1]) = 1) and (Pos('Linha 3', Sink.L[1]) = 0) and (Sink.L.IndexOf('depois') < 0),
    'erro de execucao com a linha, sem repetir');

  T0 := GetTickCount64;
  Fn := Prog('begin while True do; end.');
  Check(Run(['--simulate', Fn, '--max-seconds', '1']) = MA_CLI_PROGRAM_ERROR, 'laco sem fim');
  Check(GetTickCount64 - T0 < 5000, 'o prazo encerra o laco');
end;

procedure TestUsage;
begin
  Check(Run([]) = MA_CLI_USAGE, 'sem argumentos');
  Check(Run(['--check']) = MA_CLI_USAGE, 'sem arquivo');
  Check(Run(['--check', Dir + 'nada.mpas']) = MA_CLI_USAGE, 'arquivo ausente');
  Check(Run(['--check', '--simulate', 'x']) = MA_CLI_USAGE, 'dois modos');
  Check(Run(['--check', 'x', 'y']) = MA_CLI_USAGE, 'dois arquivos');
  Check(Run(['--voar', 'x']) = MA_CLI_USAGE, 'opcao desconhecida');
  Check(Run(['--simulate', Prog('begin end.'), '--scene', 'nao_existe.json']) = MA_CLI_USAGE, 'cena ausente');
  { --scene com arquivo JSON valido }
  with TStringList.Create do
  try
    Text := '{"format":"MultiArm.Vision","version":1,"cameras":[],"areas":[{"name":"a1","points":[{"x":0,"y":0},{"x":100,"y":0},{"x":100,"y":100}]}],"objects":{}}';
    SaveToFile(Dir + 'cena.json');
  finally Free; end;
  Check(Run(['--simulate', Prog('begin Areas.Limpar(''a1''); end.'), '--scene', Dir + 'cena.json']) = MA_CLI_OK, 'simulacao com --scene JSON');
  DeleteFile(Dir + 'cena.json');
  Check(Run(['--simulate', Prog('begin end.'), '--robot', 'nada']) = MA_CLI_USAGE, 'robo desconhecido');
  Check(Run(['--simulate', Prog('begin end.'), '--max-seconds', '0']) = MA_CLI_USAGE, 'prazo invalido');
  Check(Run(['--simulate', Prog('begin end.'), '--robot']) = MA_CLI_USAGE, 'falta valor');
end;

{ segue os "uses" a partir do multiarmc pelos fontes do projeto }
procedure TestNoSerial;
var Root: string; Queue: TStringList; I, K: Integer; T, W, Path: string;

  function SourceOf(const AUnit: string): string;
  const DIRS: array[0..3] of string = ('multiarm/src/cli/', 'multiarm/src/core/', 'third_party/chatgpt/AIRobot/', 'third_party/chatgpt/AIUnified/');
  var D: Integer;
  begin
    for D := 0 to High(DIRS) do
    begin
      Result := Root + DIRS[D] + AUnit + '.pas';
      if FileExists(Result) then Exit;
    end;
    Result := '';
  end;

  function ReadText(const AFile: string): string;
  var S: TStringList; Q: Integer;
  begin
    S := TStringList.Create;
    try
      S.LoadFromFile(AFile);
      for Q := 0 to S.Count - 1 do if Pos('//', S[Q]) > 0 then S[Q] := Copy(S[Q], 1, Pos('//', S[Q]) - 1);
      Result := LowerCase(S.Text);
    finally S.Free; end;
    { tira comentarios }
    while Pos('{', Result) > 0 do
    begin
      Q := Pos('{', Result);
      Delete(Result, Q, Pos('}', Copy(Result, Q, MaxInt)));
    end;
  end;

begin
  Root := ExpandFileName(ExtractFilePath(ParamStr(0)) + '../../');
  Queue := TStringList.Create;
  try
    Queue.Add('multiarmc');
    I := 0;
    while I < Queue.Count do
    begin
      if I = 0 then Path := Root + 'multiarm/src/cli/multiarmc.lpr' else Path := SourceOf(Queue[I]);
      Inc(I);
      if Path = '' then Continue;
      T := StringReplace(StringReplace(ReadText(Path), #13, ' ', [rfReplaceAll]), #10, ' ', [rfReplaceAll]);
      while Pos(' uses ', T) > 0 do
      begin
        Delete(T, 1, Pos(' uses ', T) + 5);
        for W in Copy(T, 1, Pos(';', T) - 1).Split([',']) do
          if Queue.IndexOf(Trim(W)) < 0 then Queue.Add(Trim(W));
      end;
    end;
    Check((Queue.IndexOf('multiarm_pascal') > 0) and (Queue.IndexOf('airobot_model') > 0) and
      (Queue.IndexOf('multiarm_protocol') > 0), 'a lista de units foi seguida');
    for K := 0 to Queue.Count - 1 do
      Check((Pos('serial', Queue[K]) = 0) and (Pos('synaser', Queue[K]) = 0) and (Pos('kinect', Queue[K]) = 0) and
        (Pos('capture', Queue[K]) = 0) and (Pos('camera', Queue[K]) = 0), 'unit proibida no multiarmc: ' + Queue[K]);
  finally Queue.Free; end;
end;

begin
  Dir := IncludeTrailingPathDelimiter(GetTempDir) + 'test_multiarmc_' + IntToStr(GetProcessID) + PathDelim;
  ForceDirectories(Dir);
  Sink := TSink.Create; Sink.L := TStringList.Create;
  Cli := TMACli.Create(@Sink.Put);
  try
    TestLanguage;
    TestCheck;
    TestSimulate;
    TestUsage;
    TestNoSerial;
  finally
    DeleteFile(Dir + 'programa.mpas'); DeleteFile(Dir + 'l.json'); RemoveDir(Dir);
    Cli.Free; Sink.L.Free; Sink.Free;
  end;
  Writeln('multiarmc: OK checks=', Passed);
end.
