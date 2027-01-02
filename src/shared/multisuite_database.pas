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
{ confere se o nome da variavel pertence ao namespace seguro da suite }
function SuiteDatabasePasswordVarValid(const AVar: string): Boolean;
{ vale neste programa na hora; no Windows, tambem para os que forem abertos depois
  (guardado cifrado por usuario via DPAPI, sem expor no registro de ambiente).
  False = variavel invalida ou nao foi possivel persistir }
function SetSuiteDatabasePassword(const AVar, APassword: string): Boolean;

implementation

uses
  {$IFDEF WINDOWS}Windows, Registry, base64,{$ELSE}BaseUnix,{$ENDIF}
  Classes, IniFiles;

{$IFDEF WINDOWS}
const
  MOVEFILE_WRITE_THROUGH = 8;   { falta na unidade Windows do FPC 3.2.2 }
{$ENDIF}

const
  SECTION = 'postgres';
  SECRET_SECTION = 'secrets';
  MODES = ',disable,allow,prefer,require,verify-ca,verify-full,';

{$IFDEF WINDOWS}
type
  TDataBlob = record
    cbData: DWORD;
    pbData: PByte;
  end;
  PDataBlob = ^TDataBlob;
  PPWideChar = ^PWideChar;

const
  CRYPTPROTECT_UI_FORBIDDEN = $1;

function CryptProtectData(pDataIn: PDataBlob; szDataDescr: PWideChar;
  pOptionalEntropy: PDataBlob; pvReserved: Pointer; pPromptStruct: Pointer;
  dwFlags: DWORD; pDataOut: PDataBlob): BOOL; stdcall; external 'crypt32.dll';

function CryptUnprotectData(pDataIn: PDataBlob; ppszDataDescr: PPWideChar;
  pOptionalEntropy: PDataBlob; pvReserved: Pointer; pPromptStruct: Pointer;
  dwFlags: DWORD; pDataOut: PDataBlob): BOOL; stdcall; external 'crypt32.dll';
{$ELSE}
function setenv(AName, AValue: PChar; AOverwrite: LongInt): LongInt; cdecl; external 'c';
function unsetenv(AName: PChar): LongInt; cdecl; external 'c';
{$ENDIF}

var
  GSecretTmpSeq: LongInt = 0;

function ValidEnvIdentifier(const AVar: string): Boolean;
var I: Integer;
begin
  Result := False;
  if (AVar = '') or (Length(AVar) > 64) then Exit;
  if not (AVar[1] in ['A'..'Z']) then Exit;
  for I := 2 to Length(AVar) do
    if not (AVar[I] in ['A'..'Z', '0'..'9', '_']) then Exit;
  Result := True;
end;

function SuiteDatabasePasswordVarValid(const AVar: string): Boolean;
begin
  Result := ValidEnvIdentifier(AVar) and
    ((Pos('MULTICNC_', AVar) = 1) or
     (Pos('MULTISUITE_', AVar) = 1) or
     (Pos('MULTIPROJECT_', AVar) = 1));
end;

function IsReadablePasswordVar(const AVar: string): Boolean;
begin
  Result := SuiteDatabasePasswordVarValid(AVar) or
    (ValidEnvIdentifier(AVar) and (Pos('MP_TESTE_', AVar) = 1));
end;

function SuiteDatabaseSecretFile: string;
begin
  Result := IncludeTrailingPathDelimiter(ExtractFileDir(ExpandFileName(SuiteDatabaseFile))) + 'banco.secret';
end;

{$IFDEF WINDOWS}
function ProtectSecret(const Plain: string; out Encoded: string): Boolean;
var InBlob, OutBlob: TDataBlob; Raw: RawByteString;
begin
  Result := False; Encoded := '';
  if Plain = '' then Exit(True);
  InBlob.cbData := Length(Plain);
  InBlob.pbData := PByte(@Plain[1]);
  FillChar(OutBlob, SizeOf(OutBlob), 0);
  if not CryptProtectData(@InBlob, 'MultiSuiteDB', nil, nil, nil, CRYPTPROTECT_UI_FORBIDDEN, @OutBlob) then Exit;
  try
    SetLength(Raw, OutBlob.cbData);
    if OutBlob.cbData > 0 then Move(OutBlob.pbData^, Raw[1], OutBlob.cbData);
    Encoded := EncodeStringBase64(Raw);
    Result := True;
  finally
    if OutBlob.pbData <> nil then LocalFree(HLOCAL(OutBlob.pbData));
  end;
end;

function UnprotectSecret(const Encoded: string; out Plain: string): Boolean;
var Raw: RawByteString; InBlob, OutBlob: TDataBlob;
begin
  Result := False; Plain := '';
  if Encoded = '' then Exit;
  try
    Raw := DecodeStringBase64(Encoded);
  except
    Exit;
  end;
  if Length(Raw) = 0 then Exit;
  InBlob.cbData := Length(Raw);
  InBlob.pbData := PByte(@Raw[1]);
  FillChar(OutBlob, SizeOf(OutBlob), 0);
  if not CryptUnprotectData(@InBlob, nil, nil, nil, nil, CRYPTPROTECT_UI_FORBIDDEN, @OutBlob) then Exit;
  try
    SetLength(Plain, OutBlob.cbData);
    if OutBlob.cbData > 0 then Move(OutBlob.pbData^, Plain[1], OutBlob.cbData);
    Result := True;
  finally
    if OutBlob.pbData <> nil then
    begin
      if OutBlob.cbData > 0 then FillChar(OutBlob.pbData^, OutBlob.cbData, 0);
      LocalFree(HLOCAL(OutBlob.pbData));
    end;
  end;
end;

function WriteSecretFileAtomic(const Target, AVar, Encoded: string; RemoveKey: Boolean): Boolean;
var Ini: TMemIniFile; Lines: TStringList; Tmp: string; FS: TFileStream; Content: string;
begin
  Result := False;
  if not ForceDirectories(ExtractFileDir(Target)) then Exit;
  Ini := TMemIniFile.Create(Target);
  Lines := TStringList.Create;
  Tmp := Target + '.' + IntToStr(GetProcessID) + '.' + IntToStr(InterlockedIncrement(GSecretTmpSeq)) + '.tmp';
  try
    try
      if RemoveKey then Ini.DeleteKey(SECRET_SECTION, AVar)
      else Ini.WriteString(SECRET_SECTION, AVar, Encoded);
      Ini.GetStrings(Lines);
      Content := Lines.Text;
      FS := TFileStream.Create(Tmp, fmCreate);
      try
        if Content <> '' then FS.WriteBuffer(Content[1], Length(Content));
      finally FS.Free; end;
      Result := MoveFileExW(PWideChar(UTF8Decode(Tmp)), PWideChar(UTF8Decode(Target)),
        MOVEFILE_REPLACE_EXISTING or MOVEFILE_WRITE_THROUGH);
    except
      Result := False;
    end;
  finally
    if (not Result) and FileExists(Tmp) then SysUtils.DeleteFile(Tmp);
    Lines.Free;
    Ini.Free;
  end;
end;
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
    { sem a chave no arquivo: pela rede so com criptografia; no proprio
      computador o PostgreSQL costuma vir sem certificado }
    if (Result.Host = '127.0.0.1') or SameText(Result.Host, 'localhost') or (Result.Host = '::1') then
      Result.SSLMode := Trim(I.ReadString(SECTION, 'sslmode', 'prefer'))
    else Result.SSLMode := Trim(I.ReadString(SECTION, 'sslmode', 'require'));
    Result.PasswordVar := Trim(I.ReadString(SECTION, 'password_env', 'MULTICNC_DB_PASSWORD'));
  finally I.Free; end;
end;

function SaveSuiteDatabase(const D: TSuiteDatabase): string;
var I: TIniFile;
begin
  Result := '';
  if not SuiteDatabasePasswordVarValid(D.PasswordVar) then
    Exit('Variavel password_env invalida (use prefixo MULTICNC_, MULTISUITE_ ou MULTIPROJECT_): ' + D.PasswordVar);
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
    on E: Exception do Result := SuiteDatabaseFile + ': ' + E.Message;
  end;
end;

function SuiteDatabaseComplete(const D: TSuiteDatabase): Boolean;
begin
  Result := (Trim(D.Host) <> '') and (Trim(D.Name) <> '') and (Trim(D.User) <> '') and
    SuiteDatabasePasswordVarValid(D.PasswordVar) and
    (D.Port >= 1) and (D.Port <= 65535) and (D.SSLMode <> '') and (Pos(',' + D.SSLMode + ',', MODES) > 0);
end;

function SuiteDatabasePassword(const AVar: string): string;
{$IFDEF WINDOWS}
var R: TRegistry; SecretFN, Encoded: string; Ini: TMemIniFile;
{$ENDIF}
begin
  Result := '';
  if not IsReadablePasswordVar(AVar) then Exit;
  Result := SysUtils.GetEnvironmentVariable(AVar);
  if Result <> '' then Exit;
  {$IFDEF WINDOWS}
  if not SuiteDatabasePasswordVarValid(AVar) then Exit;
  SecretFN := SuiteDatabaseSecretFile;
  if FileExists(SecretFN) then
  begin
    Ini := TMemIniFile.Create(SecretFN);
    try
      Encoded := Trim(Ini.ReadString(SECRET_SECTION, AVar, ''));
      if (Encoded <> '') and UnprotectSecret(Encoded, Result) then Exit;
    finally Ini.Free; end;
  end;
  { Fallback somente leitura para instalacoes antigas que gravaram em HKCU\Environment. }
  R := TRegistry.Create(KEY_READ);
  try
    R.RootKey := HKEY_CURRENT_USER;
    if R.OpenKeyReadOnly('Environment') and R.ValueExists(AVar) then Result := R.ReadString(AVar);
  finally R.Free; end;
  {$ENDIF}
end;

function SetSuiteDatabasePassword(const AVar, APassword: string): Boolean;
{$IFDEF WINDOWS}
var Encoded: string;
{$ENDIF}
begin
  Result := False;
  if not SuiteDatabasePasswordVarValid(AVar) then Exit;
  {$IFDEF WINDOWS}
  if APassword = '' then
  begin
    SetEnvironmentVariableW(PWideChar(UTF8Decode(AVar)), nil);
    Result := WriteSecretFileAtomic(SuiteDatabaseSecretFile, AVar, '', True);
    Exit;
  end;
  SetEnvironmentVariableW(PWideChar(UTF8Decode(AVar)), PWideChar(UTF8Decode(APassword)));
  if ProtectSecret(APassword, Encoded) then
    Result := WriteSecretFileAtomic(SuiteDatabaseSecretFile, AVar, Encoded, False);
  {$ELSE}
  if APassword = '' then Result := unsetenv(PChar(AVar)) = 0
  else Result := setenv(PChar(AVar), PChar(APassword), 1) = 0;
  {$ENDIF}
end;

end.
