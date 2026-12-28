unit multiproject_pg_link;

{ A ligacao com o PostgreSQL para a aprovacao (MA12) e o arquivo de convite.

  O convite leva o endereco do servidor e o acesso "de quem aprova", que no banco
  so pode chamar as funcoes approver_*. Nao leva senha de pessoa nem o codigo:
  o codigo vai separado, no texto que quem convida copia. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpjson, jsonparser, multisuite_database, multiproject_approvalserver, multiproject_lang;

type
  TPJServerAddress = record
    Host, Database, Schema, User, Key, SSLMode: string;
    Port: Integer;
  end;

  TPJInviteFile = record
    Address: TPJServerAddress;
    Name, Email: string;
  end;

  TPJPGLink = class(TPJServerLink)
  private
    FAddress: TPJServerAddress;
  public
    constructor Create(const A: TPJServerAddress);
    function Call(const AName: string; const AArgs: array of string): TJSONObject; override;
  end;

{ da configuracao do banco (PJPGConfigFile): o acesso de quem conduz, o do administrador e o que vai nos convites.
  False = banco desligado, ou este computador nao e o do administrador }
function PJOwnerAddress(out A: TPJServerAddress): Boolean;
function PJAdminAddress(out A: TPJServerAddress): Boolean;
function PJInviteAddress(out A: TPJServerAddress; out Problem: string): Boolean;
{ abre e fecha uma conexao com esta configuracao. '' = entrou; Tables = as tabelas do MultiProject existem }
function PJTestDatabase(const D: TSuiteDatabase; const APassword: string; out Tables: Boolean): string;
{ '' = gravou }
function PJSaveInvite(const AFile: string; const A: TPJInviteFile): string;
function PJLoadInvite(const AFile: string; out A: TPJInviteFile; out Err: string): Boolean;

implementation

uses IniFiles, DB, SQLDB, PQConnection, multiproject_pg_store, multiproject_log;

type
  TKnown = record Name, Types: string; end;

const
  { so o que esta aqui pode ser chamado, com o tipo de cada parametro }
  FUNCS: array[0..15] of TKnown = (
    (Name: 'approver_salt'; Types: 'text'), (Name: 'approver_login'; Types: 'text,text'), (Name: 'approver_join'; Types: 'text,text,text,integer,text'),
    (Name: 'approver_leave'; Types: 'text'), (Name: 'approver_list'; Types: 'text'), (Name: 'approver_read'; Types: 'text,uuid'),
    (Name: 'approver_answer'; Types: 'text,uuid,integer,text,text,text,jsonb'), (Name: 'owner_people'; Types: 'uuid,jsonb'),
    (Name: 'owner_ask'; Types: 'uuid,text,text,text,text'), (Name: 'admin_people'; Types: ''),
    (Name: 'admin_invite'; Types: 'text,text,text,integer,boolean'), (Name: 'admin_remove'; Types: 'text'), (Name: 'owner_send'; Types: 'uuid,text,integer,text,text,jsonb,jsonb'),
    (Name: 'owner_cancel'; Types: 'uuid'), (Name: 'owner_answers'; Types: 'uuid'), (Name: ''; Types: ''));
  INVITE = 'MultiProject.ApproverInvite';
  MODES = ',disable,allow,prefer,require,verify-ca,verify-full,';

function GoodName(const S: string): Boolean;
var C: Char;
begin
  Result := (S <> '') and (Length(S) <= 63) and not (S[1] in ['0'..'9']);
  for C in S do Result := Result and (C in ['a'..'z', 'A'..'Z', '0'..'9', '_']);
end;

function Problem_(const A: TPJServerAddress): string;
begin
  Result := '';
  if (Trim(A.Host) = '') or (Trim(A.Database) = '') or (Trim(A.User) = '') or not GoodName(A.Schema) or (A.Port < 1) or (A.Port > 65535) or
     (Pos(',' + A.SSLMode + ',', MODES) = 0) then Result := PJT('O endereço do servidor está incompleto.');
end;

constructor TPJPGLink.Create(const A: TPJServerAddress);
begin
  inherited Create;
  FAddress := A;
end;

function TPJPGLink.Call(const AName: string; const AArgs: array of string): TJSONObject;
var C: TPQConnection; T: TSQLTransaction; Q: TSQLQuery; L: TStringList; I, K: Integer; S, Text: string; D: TJSONData;
begin
  K := 0; while (FUNCS[K].Name <> '') and (FUNCS[K].Name <> AName) do Inc(K);
  if FUNCS[K].Name = '' then raise EPJServer.Create(PJServerText(ssRefused));
  if Problem_(FAddress) <> '' then raise EPJServer.Create(Problem_(FAddress));
  C := TPQConnection.Create(nil); T := TSQLTransaction.Create(nil); Q := TSQLQuery.Create(nil); L := TStringList.Create;
  try
    try
      L.CommaText := FUNCS[K].Types;
      if L.Count <> Length(AArgs) then raise EPJServer.Create(PJServerText(ssRefused));
      C.HostName := FAddress.Host; C.DatabaseName := FAddress.Database; C.UserName := FAddress.User; C.Password := FAddress.Key;
      C.CharSet := 'UTF8'; C.LoginPrompt := False;
      C.Params.Values['port'] := IntToStr(FAddress.Port); C.Params.Values['sslmode'] := FAddress.SSLMode; C.Params.Values['connect_timeout'] := '5';
      C.Transaction := T; T.Database := C; Q.Database := C; Q.Transaction := T;
      C.Connected := True;
      S := '';
      for I := 0 to High(AArgs) do begin if I > 0 then S := S + ', '; S := S + 'CAST(:a' + IntToStr(I) + ' AS ' + L[I] + ')'; end;
      T.StartTransaction;
      Q.SQL.Text := 'SELECT CAST("' + FAddress.Schema + '".' + AName + '(' + S + ') AS text) AS r';
      for I := 0 to High(AArgs) do Q.Params.ParamByName('a' + IntToStr(I)).AsString := AArgs[I];
      Q.Open; Text := Q.Fields[0].AsString; Q.Close;
      T.Commit;
    except
      on E: EPJServer do raise;
      on E: EInOutError do begin PJLogError('servidor', AName); raise EPJServer.Create(PJT('Falta a biblioteca do PostgreSQL neste computador (libpq). Veja as instruções de instalação.')); end;
      { a mensagem do banco pode trazer endereco e usuario: vai para o registro, e nao para a tela }
      on E: EDatabaseError do
      begin
        PJLogError('servidor', AName);
        if C.Connected then raise EPJServer.Create(PJServerText(ssRefused)) else raise EPJServer.Create(PJServerText(ssOffline));
      end;
    end;
  finally
    Q.Free;
    if T.Active then try T.Rollback; except end;
    T.Free; C.Free; L.Free;
  end;
  try D := GetJSON(Text); except D := nil; end;
  if not (D is TJSONObject) then begin D.Free; raise EPJServer.Create(PJServerText(ssRefused)); end;
  Result := TJSONObject(D);
end;

function PJOwnerAddress(out A: TPJServerAddress): Boolean;
var I: TIniFile;
begin
  A := Default(TPJServerAddress); Result := False;
  if not FileExists(PJPGConfigFile) then Exit;
  I := TIniFile.Create(PJPGConfigFile);
  try
    Result := I.ReadBool('postgres', 'enabled', False);
    A.Host := Trim(I.ReadString('postgres', 'host', '127.0.0.1')); A.Database := Trim(I.ReadString('postgres', 'database', ''));
    A.User := Trim(I.ReadString('postgres', 'user', '')); A.Port := I.ReadInteger('postgres', 'port', 5432);
    A.Schema := Trim(I.ReadString('postgres', 'schema', 'multiproject')); A.SSLMode := Trim(I.ReadString('postgres', 'sslmode', 'prefer'));
    A.Key := SuiteDatabasePassword(Trim(I.ReadString('postgres', 'password_env', 'MULTIPROJECT_DB_PASSWORD')));
  finally I.Free; end;
end;

function PJAdminAddress(out A: TPJServerAddress): Boolean;
var I: TIniFile;
begin
  Result := PJOwnerAddress(A);
  if not Result then Exit;
  I := TIniFile.Create(PJPGConfigFile);
  try
    A.User := Trim(I.ReadString('admin', 'user', ''));
    A.Key := SuiteDatabasePassword(Trim(I.ReadString('admin', 'password_env', 'MULTIPROJECT_ADMIN_PASSWORD')));
  finally I.Free; end;
  Result := A.User <> '';
end;

function PJInviteAddress(out A: TPJServerAddress; out Problem: string): Boolean;
var I: TIniFile;
begin
  Problem := ''; Result := False;
  if not PJOwnerAddress(A) then begin Problem := PJT('Ligue o banco de dados para convidar pelo sistema.'); Exit; end;
  I := TIniFile.Create(PJPGConfigFile);
  try
    A.Host := Trim(I.ReadString('approver', 'host', A.Host)); A.Port := I.ReadInteger('approver', 'port', A.Port);
    A.User := Trim(I.ReadString('approver', 'user', '')); A.SSLMode := Trim(I.ReadString('approver', 'sslmode', 'require'));
    A.Key := SuiteDatabasePassword(Trim(I.ReadString('approver', 'password_env', 'MULTIPROJECT_APPROVER_PASSWORD')));
  finally I.Free; end;
  if A.User = '' then Problem := PJT('Falta preparar no banco o acesso de quem aprova. Veja as instruções de instalação.')
  else if (LowerCase(A.Host) = 'localhost') or (Pos('127.', A.Host) = 1) or (A.Host = '::1') then
    Problem := PJT('O endereço do servidor é este computador, e o convite não serviria em outro. Escreva o endereço dele na rede.')
  else Problem := Problem_(A);
  Result := Problem = '';
end;

function PJTestDatabase(const D: TSuiteDatabase; const APassword: string; out Tables: Boolean): string;
var C: TPQConnection; T: TSQLTransaction; Q: TSQLQuery; A: TPJServerAddress;
begin
  Result := ''; Tables := False;
  if not SuiteDatabaseComplete(D) then Exit(PJT('O endereço do servidor está incompleto.'));
  A := Default(TPJServerAddress); PJOwnerAddress(A);
  C := TPQConnection.Create(nil); T := TSQLTransaction.Create(nil); Q := TSQLQuery.Create(nil);
  try
    C.HostName := D.Host; C.DatabaseName := D.Name; C.UserName := D.User; C.Password := APassword; C.CharSet := 'UTF8'; C.LoginPrompt := False;
    C.Params.Values['port'] := IntToStr(D.Port); C.Params.Values['sslmode'] := D.SSLMode; C.Params.Values['connect_timeout'] := '5';
    C.Transaction := T; T.Database := C; Q.Database := C; Q.Transaction := T;
    try
      C.Connected := True; T.StartTransaction;
      Q.SQL.Text := 'SELECT 1 FROM pg_tables WHERE schemaname = :s AND tablename = ''schema_migrations''';
      Q.Params.ParamByName('s').AsString := A.Schema; Q.Open; Tables := not Q.EOF; Q.Close; T.Commit;
    except
      { a mensagem do banco pode trazer endereco e usuario: vai para o registro, e nao para a tela }
      on E: EInOutError do begin PJLogError('banco de dados', 'teste'); Result := PJT('Falta a biblioteca do PostgreSQL neste computador (libpq). Veja as instruções de instalação.'); end;
      on E: EDatabaseError do begin PJLogError('banco de dados', 'teste'); Result := PJT('Não consegui entrar no banco. Confira o endereço, o usuário e a senha, e se o servidor está ligado.'); end;
    end;
  finally
    Q.Free;
    if T.Active then try T.Rollback; except end;
    T.Free; C.Free;
  end;
end;

function PJSaveInvite(const AFile: string; const A: TPJInviteFile): string;
var O: TJSONObject; L: TStringList;
begin
  Result := '';
  O := TJSONObject.Create(['format', INVITE, 'schema_version', 1, 'host', A.Address.Host, 'port', A.Address.Port, 'database', A.Address.Database,
    'schema', A.Address.Schema, 'sslmode', A.Address.SSLMode, 'user', A.Address.User, 'access', A.Address.Key,
    'name', A.Name, 'email', A.Email]);
  L := TStringList.Create;
  try
    L.Text := O.FormatJSON;
    try L.SaveToFile(AFile); except on E: EStreamError do Result := PJT('Não consegui gravar o arquivo do convite.'); end;
  finally L.Free; O.Free; end;
end;

function PJLoadInvite(const AFile: string; out A: TPJInviteFile; out Err: string): Boolean;
var D: TJSONData; O: TJSONObject; L: TStringList;
begin
  A := Default(TPJInviteFile); Err := PJT('Este arquivo não é um convite do MultiProject.'); Result := False; D := nil; L := TStringList.Create;
  try
    try
      L.LoadFromFile(AFile); D := GetJSON(L.Text);
      if not (D is TJSONObject) then Exit;
      O := TJSONObject(D);
      if O.Get('format', '') <> INVITE then Exit;
      if O.Get('schema_version', 0) <> 1 then begin Err := PJT('Este convite é de uma versão mais nova. Atualize o MultiProject.'); Exit; end;
      A.Address.Host := O.Get('host', ''); A.Address.Port := O.Get('port', 0); A.Address.Database := O.Get('database', '');
      A.Address.Schema := O.Get('schema', ''); A.Address.SSLMode := O.Get('sslmode', ''); A.Address.User := O.Get('user', ''); A.Address.Key := O.Get('access', '');
      A.Name := O.Get('name', ''); A.Email := O.Get('email', '');
      Err := Problem_(A.Address); Result := Err = '';
    except
      on E: Exception do ;
    end;
  finally D.Free; L.Free; end;
end;

end.
