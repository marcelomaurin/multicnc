program test_multiproject_log;

{ O registro de erros: onde fica, o que guarda de um erro, o que nunca guarda e o limite.
  Roda a si mesmo, porque a pasta e o limite sao lidos ao abrir o programa. }

{$mode objfpc}{$H+}{$codepage utf8}

uses
  {$IFDEF UNIX}cthreads, cwstring,{$ENDIF}
  Classes, SysUtils, Process, multiproject_log;

var
  Passed, Failed: Integer;

procedure Check(Cond: Boolean; const What: string);
begin
  if Cond then Inc(Passed) else begin Inc(Failed); Writeln('FALHOU: ', What); end;
end;

procedure Deep;
begin
  raise EConvertError.Create('numero errado, senha=minha-senha-1');
end;

{ o que o programa filho faz }
procedure Child(const AWhat: string);
var I: Integer;
begin
  if AWhat = 'erro' then
  begin
    PJLogEvent('Tela', 'Antes', 'ação');
    try Deep; except on E: Exception do PJLogError('teste', 'ao ler'); end;
    PJLogError('teste', 'sem excecao'); for I := 1 to 5 do PJLogError('teste', 'sem excecao');
    PJLogBlock('AI', 'PROMPT', 'Authorization: Bearer abcdefgh12345678');
  end
  else if AWhat = 'cheio' then for I := 1 to 60 do PJLog('EVENT', Format('linha %d', [I]))
  else if AWhat = 'fechar' then Deep;
end;

function Run(const ADir, AWhat: string): string;
var P: TProcess; I: Integer; L: TStringList;
begin
  P := TProcess.Create(nil);
  try
    P.Executable := ParamStr(0); P.Parameters.Add(AWhat); P.Options := [poWaitOnExit, poUsePipes, poStderrToOutput];
    for I := 1 to GetEnvironmentVariableCount do P.Environment.Add(GetEnvironmentString(I));
    P.Environment.Values['MULTISUITE_CONFIG_DIR'] := ADir; P.Environment.Values['MULTIPROJECT_LOG_MAX'] := '2000';
    P.Execute;
  finally P.Free; end;
  Result := ''; L := TStringList.Create;
  try if FileExists(ADir + 'logproj.log') then begin L.LoadFromFile(ADir + 'logproj.log'); Result := L.Text; end; finally L.Free; end;
end;

function LastDelimiter_(const S: string): Integer;
begin
  Result := Length(S); while (Result > 0) and (Copy(S, Result, 11) <> 'sem excecao') do Dec(Result);
end;

function Size(const F: string): Int64;
var S: TFileStream;
begin
  Result := -1; if not FileExists(F) then Exit;
  S := TFileStream.Create(F, fmOpenRead or fmShareDenyNone); try Result := S.Size; finally S.Free; end;
end;

procedure Masks;

  procedure Hides(const S, ASecret: string);
  var R: string;
  begin
    R := PJLogMask(S); Check((Pos(ASecret, R) = 0) and (Pos('***', R) > 0), 'esconde: ' + R);
  end;

  procedure Keeps(const S: string);
  begin
    Check(PJLogMask(S) = S, 'nao mexe: ' + PJLogMask(S));
  end;

begin
  Hides('chave sk-ant-api03-AbCdEfGh123 recusada', 'AbCdEfGh123');
  Hides('AIzaSyA1234567890abcdefghijklmnopq', 'SyA123');
  Hides('Authorization: Bearer abc.def-ghi123456', 'def-ghi');
  Hides('https://servidor/v1?key=segredo123&alt=json', 'segredo123');
  Hides('{"api_key": "com espaco aqui"}', 'espaco');
  Hides('x-api-key: segredo123', 'segredo123');
  Hides('PGPASSWORD=segredo123', 'segredo123');
  Hides('Senha: segredo123', 'segredo123');
  Check(PJLogMask('https://s/v1?key=abc&alt=json') = 'https://s/v1?key=***&alt=json', 'o resto fica: ' + PJLogMask('https://s/v1?key=abc&alt=json'));
  Keeps('password authentication failed for user "maria"');
  Keeps('A senha de agora deixa de valer. Peça uma peça com chave de fenda.');
  Keeps('furo de 3,5 mm; risk-based; task-0001-abcdefgh');
end;

var
  D, T: string;
begin
  if ParamCount > 0 then begin Child(ParamStr(1)); Exit; end;
  if GetEnvironmentVariable('MULTISUITE_CONFIG_DIR') = '' then begin Writeln('falta MULTISUITE_CONFIG_DIR'); Halt(2); end;
  Check(ExtractFileDir(PJLogFilePath) = ExcludeTrailingPathDelimiter(GetEnvironmentVariable('MULTISUITE_CONFIG_DIR')), 'teste nao escreve em Documentos: ' + PJLogFilePath);
  Masks;
  D := IncludeTrailingPathDelimiter(GetTempDir) + 'mp_log_' + IntToStr(GetProcessID) + PathDelim; ForceDirectories(D);
  T := Run(D, 'erro');
  Check((Pos('=== MultiProject iniciado ===', T) > 0) and (Pos('test_multiproject_log', T) > 0) and (Pos('encerrado', T) > 0), 'comeco e fim: ' + T);
  Check((Pos('Tela.Antes: ação', T) > 0) and (Pos('Tela.Antes', T) < Pos('[ERRO]', T)), 'o que veio antes do erro');
  Check((Pos('[ERRO] teste: ao ler', T) > 0) and (Pos('EConvertError: numero errado', T) > 0) and (Pos('  em $', T) > 0), 'classe, mensagem e lugar: ' + T);
  Check(Pos('[ERRO] teste: sem excecao', T) > 0, 'erro sem excecao');
  Check((Pos('se repetiu 5 vezes', T) > 0) and (Pos('sem excecao', T) = LastDelimiter_(T)), 'repetido entra uma vez: ' + T);
  Check((Pos('minha-senha', T) = 0) and (Pos('abcdefgh12345678', T) = 0), 'sem segredo no arquivo');
  DeleteFile(D + 'logproj.log');
  T := Run(D, 'cheio');
  Check((Size(D + 'logproj.log') <= 2000) and (Size(D + 'logproj.anterior.log') > 1000) and (Size(D + 'logproj.anterior.log') <= 2000), Format('dois arquivos, no limite: %d e %d', [Size(D + 'logproj.log'), Size(D + 'logproj.anterior.log')]));
  Check(Pos('linha 60', T) > 0, 'o mais novo fica');
  DeleteFile(D + 'logproj.log');
  T := Run(D, 'fechar'); Check((Pos('[ERRO] sem tratamento, o programa vai fechar', T) > 0) and (Pos('EConvertError', T) > 0), 'erro que fecha o programa: ' + T);
  DeleteFile(D + 'logproj.log'); DeleteFile(D + 'logproj.anterior.log'); RemoveDir(D);
  if Failed = 0 then Writeln(Format('PASS: %d checks (registro, segredos e limite)', [Passed]))
  else begin Writeln(Format('FAIL: %d de %d checks', [Failed, Passed + Failed])); Halt(1); end;
end.
