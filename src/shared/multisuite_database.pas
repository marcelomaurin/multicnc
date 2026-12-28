unit multisuite_database;

{ O banco de dados do MultiCNC: um endereco so, para todos os programas.
  Fica em Maurinsoft/MultiSuite/banco.ini, na pasta de dados do usuario, junto do
  idioma. Regras de uso: docs/BANCO_DE_DADOS.md.

  A senha nunca vai para o arquivo. Ele guarda o nome da variavel do usuario do
  Windows em que ela esta. Esta unidade nao abre conexao: so diz onde e com quem. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils;

type
  TSuiteDatabase = record
    Enabled: Boolean;
    Host, Name, User, SSLMode, PasswordVar: string;
    Port: Integer;
  end;

{ arquivo unico; MULTICNC_DB_CONFIG troca o lugar }
function SuiteDatabaseFile: string;
{ sem arquivo, devolve os valores de partida, com Enabled = False. AFile = '' le o arquivo unico }
function LoadSuiteDatabase(const AFile: string = ''): TSuiteDatabase;
{ guarda so estes campos: as secoes de cada programa ficam como estao. '' = gravou }
function SaveSuiteDatabase(const D: TSuiteDatabase): string;
{ servidor, banco, usuario, porta e criptografia fazem sentido }
function SuiteDatabaseComplete(const D: TSuiteDatabase): Boolean;
{ '' = variavel vazia ou inexistente }
function SuiteDatabasePassword(const AVar: string): string;
{ vale neste programa na hora; no Windows, tambem para os que forem abertos depois.
  False = so vale ate fechar este programa }
function SetSuiteDatabasePassword(const AVar, APassword: string): Boolean;

implementation

uses
  {$IFDEF WINDOWS}Windows, Registry,{$ENDIF}
  Classes, IniFiles;

const
  SECTION = 'postgres';
  MODES = ',disable,allow,prefer,require,verify-ca,verify-full,';

{$IFNDEF WINDOWS}
function setenv(AName, AValue: PChar; AOverwrite: LongInt): LongInt; cdecl; external 'c';
{$ENDIF}

function SuiteDatabaseFile: string;
var Dir: string;
begin
  Result := Trim(SysUtils.GetEnvironmentVariable('MULTICNC_DB_CONFIG'));
  if Result <> '' then Exit;
  { a mesma pasta alternativa das outras configuracoes }
  Dir := SysUtils.GetEnvironmentVariable('MULTISUITE_CONFIG_DIR');
  if Dir <> '' then Exit(IncludeTrailingPathDelimiter(Dir) + 'banco.ini');
  {$IFDEF WINDOWS}
  Dir := SysUtils.GetEnvironmentVariable('LOCALAPPDATA');
  if Dir = '' then Dir := GetUserDir;
  {$ELSE}
  Dir := SysUtils.GetEnvironmentVariable('XDG_CONFIG_HOME');
  if Dir = '' then Dir := IncludeTrailingPathDelimiter(GetUserDir) + '.config';
  {$ENDIF}
  Result := IncludeTrailingPathDelimiter(Dir) + 'Maurinsoft' + PathDelim + 'MultiSuite' + PathDelim + 'banco.ini';
end;

function LoadSuiteDatabase(const AFile: string): TSuiteDatabase;
var I: TIniFile;
begin
  Result := Default(TSuiteDatabase);
  if AFile <> '' then I := TIniFile.Create(AFile) else I := TIniFile.Create(SuiteDatabaseFile);
  try
    Result.Enabled := I.ReadBool(SECTION, 'enabled', False);
    Result.Host := Trim(I.ReadString(SECTION, 'host', '127.0.0.1'));
    Result.Port := I.ReadInteger(SECTION, 'port', 5432);
    Result.Name := Trim(I.ReadString(SECTION, 'database', 'multicnc'));
    Result.User := Trim(I.ReadString(SECTION, 'user', ''));
    Result.SSLMode := Trim(I.ReadString(SECTION, 'sslmode', 'prefer'));
    Result.PasswordVar := Trim(I.ReadString(SECTION, 'password_env', 'MULTICNC_DB_PASSWORD'));
  finally I.Free; end;
end;

function SaveSuiteDatabase(const D: TSuiteDatabase): string;
var I: TIniFile;
begin
  Result := '';
  try
    if not ForceDirectories(ExtractFilePath(SuiteDatabaseFile)) then Exit(SuiteDatabaseFile);
    I := TIniFile.Create(SuiteDatabaseFile);
    try
      I.CacheUpdates := True;
      I.WriteBool(SECTION, 'enabled', D.Enabled);
      I.WriteString(SECTION, 'host', D.Host);
      I.WriteInteger(SECTION, 'port', D.Port);
      I.WriteString(SECTION, 'database', D.Name);
      I.WriteString(SECTION, 'user', D.User);
      I.WriteString(SECTION, 'sslmode', D.SSLMode);
      I.WriteString(SECTION, 'password_env', D.PasswordVar);
      I.UpdateFile;
    finally I.Free; end;
  except
    on E: Exception do Result := SuiteDatabaseFile;
  end;
end;

function SuiteDatabaseComplete(const D: TSuiteDatabase): Boolean;
begin
  Result := (Trim(D.Host) <> '') and (Trim(D.Name) <> '') and (Trim(D.User) <> '') and (D.PasswordVar <> '') and
    (D.Port >= 1) and (D.Port <= 65535) and (D.SSLMode <> '') and (Pos(',' + D.SSLMode + ',', MODES) > 0);
end;

function SuiteDatabasePassword(const AVar: string): string;
{$IFDEF WINDOWS}
var R: TRegistry;
{$ENDIF}
begin
  Result := '';
  if AVar = '' then Exit;
  Result := SysUtils.GetEnvironmentVariable(AVar);
  {$IFDEF WINDOWS}
  { programa aberto por outro que ja estava aberto nao recebe a variavel nova }
  if Result <> '' then Exit;
  R := TRegistry.Create(KEY_READ);
  try
    R.RootKey := HKEY_CURRENT_USER;
    if R.OpenKeyReadOnly('Environment') and R.ValueExists(AVar) then Result := R.ReadString(AVar);
  finally R.Free; end;
  {$ENDIF}
end;

function SetSuiteDatabasePassword(const AVar, APassword: string): Boolean;
{$IFDEF WINDOWS}
var R: TRegistry; Answer: DWORD_PTR;
{$ENDIF}
begin
  Result := False;
  if AVar = '' then Exit;
  {$IFDEF WINDOWS}
  SetEnvironmentVariableW(PWideChar(UTF8Decode(AVar)), PWideChar(UTF8Decode(APassword)));
  R := TRegistry.Create(KEY_READ or KEY_WRITE);
  try
    try
      R.RootKey := HKEY_CURRENT_USER;
      if R.OpenKey('Environment', True) then begin R.WriteString(AVar, APassword); Result := True; end;
    except
      on ERegistryException do Result := False;
    end;
  finally R.Free; end;
  Answer := 0;
  if Result then SendMessageTimeoutW(HWND_BROADCAST, WM_SETTINGCHANGE, 0, LPARAM(PWideChar(WideString('Environment'))), SMTO_ABORTIFHUNG, 1000, @Answer);
  {$ELSE}
  setenv(PChar(AVar), PChar(APassword), 1);
  {$ENDIF}
end;

end.
