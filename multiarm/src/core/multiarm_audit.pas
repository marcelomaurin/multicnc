unit multiarm_audit;

{ MultiArm - registro de auditoria persistente (auditarm.log).

  Registra eventos operacionais, de seguranca, movimento, visao, arquivos e
  trafego serial em arquivo texto com rotacao por tamanho e filtros por
  categoria configuraveis pelo operador. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, SyncObjs, IniFiles;

type
  TMAAuditCategory = (
    acSystem,
    acFile,
    acConnection,
    acMotion,
    acSerial,
    acVision,
    acScript,
    acSafety,
    acSettings
  );

  TMAAuditCategories = set of TMAAuditCategory;

  TMAAuditConfig = record
    Enabled: Boolean;
    LogFile: string;
    MaxBytes: Int64;
    Categories: TMAAuditCategories;
  end;

  TMAAuditLog = class
  private
    FLock: TCriticalSection;
    FConfig: TMAAuditConfig;
    FEntryCount: Int64;
    FLastError: string;
    procedure RotateIfNeeded(const APath: string);
  public
    constructor Create;
    destructor Destroy; override;
    procedure Configure(const ACfg: TMAAuditConfig);
    function Config: TMAAuditConfig;
    procedure SetLogFile(const APath: string);
    procedure SetEnabled(AValue: Boolean);
    procedure SetCategoryEnabled(ACat: TMAAuditCategory; AValue: Boolean);
    function CategoryEnabled(ACat: TMAAuditCategory): Boolean;
    procedure Write(ACat: TMAAuditCategory; const AAction, ADetail: string);
    function ReadTail(AMaxLines: Integer = 200): string;
    procedure Clear;
    procedure LoadFromIni(AIni: TCustomIniFile);
    procedure SaveToIni(AIni: TCustomIniFile);
    property EntryCount: Int64 read FEntryCount;
    property LastError: string read FLastError;
  end;

const
  MA_AUDIT_ALL: TMAAuditCategories = [
    acSystem, acFile, acConnection, acMotion, acSerial,
    acVision, acScript, acSafety, acSettings
  ];

  MA_AUDIT_DEFAULT_MAX_BYTES = 2 * 1024 * 1024;

function DefaultAuditConfig(const ALogFile: string = ''): TMAAuditConfig;
function AuditCategoryCode(ACat: TMAAuditCategory): string;
function AuditCategoryTitle(ACat: TMAAuditCategory): string;
function MultiArmAudit: TMAAuditLog;

implementation

var
  GAudit: TMAAuditLog = nil;

function DefaultAuditConfig(const ALogFile: string): TMAAuditConfig;
begin
  Result.Enabled := True;
  Result.LogFile := ALogFile;
  Result.MaxBytes := MA_AUDIT_DEFAULT_MAX_BYTES;
  Result.Categories := MA_AUDIT_ALL;
end;

function AuditCategoryCode(ACat: TMAAuditCategory): string;
begin
  case ACat of
    acSystem:     Result := 'SISTEMA';
    acFile:       Result := 'ARQUIVO';
    acConnection: Result := 'CONEXAO';
    acMotion:     Result := 'MOVIMENTO';
    acSerial:     Result := 'SERIAL';
    acVision:     Result := 'VISAO';
    acScript:     Result := 'SCRIPT';
    acSafety:     Result := 'SEGURANCA';
    acSettings:   Result := 'CONFIG';
  else
    Result := 'OUTRO';
  end;
end;

function AuditCategoryTitle(ACat: TMAAuditCategory): string;
begin
  case ACat of
    acSystem:     Result := 'Sistema e perfil do robo';
    acFile:       Result := 'Arquivos (.marm / .mas)';
    acConnection: Result := 'Conexao e habilitacao';
    acMotion:     Result := 'Movimento, passos e garra';
    acSerial:     Result := 'Trafego serial (TX/RX)';
    acVision:     Result := 'Visao, camera e calibracao';
    acScript:     Result := 'Script Pascal e IDE';
    acSafety:     Result := 'Seguranca, PARAR e vigia';
    acSettings:   Result := 'Parametros e configuracoes';
  else
    Result := 'Outro';
  end;
end;

function AuditIniKey(ACat: TMAAuditCategory): string;
begin
  case ACat of
    acSystem:     Result := 'system';
    acFile:       Result := 'file';
    acConnection: Result := 'connection';
    acMotion:     Result := 'motion';
    acSerial:     Result := 'serial';
    acVision:     Result := 'vision';
    acScript:     Result := 'script';
    acSafety:     Result := 'safety';
    acSettings:   Result := 'settings';
  else
    Result := 'other';
  end;
end;

function MultiArmAudit: TMAAuditLog;
begin
  if GAudit = nil then GAudit := TMAAuditLog.Create;
  Result := GAudit;
end;

function CleanField(const S: string): string;
var
  I: Integer;
begin
  Result := S;
  for I := 1 to Length(Result) do
    if Result[I] in [#10, #13, #9] then Result[I] := ' ';
  Result := Trim(Result);
end;

{ TMAAuditLog }

constructor TMAAuditLog.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FConfig := DefaultAuditConfig('');
  FEntryCount := 0;
  FLastError := '';
end;

destructor TMAAuditLog.Destroy;
begin
  FLock.Free;
  inherited Destroy;
end;

procedure TMAAuditLog.Configure(const ACfg: TMAAuditConfig);
begin
  FLock.Enter;
  try
    FConfig := ACfg;
    if FConfig.MaxBytes <= 0 then FConfig.MaxBytes := MA_AUDIT_DEFAULT_MAX_BYTES;
  finally
    FLock.Leave;
  end;
end;

function TMAAuditLog.Config: TMAAuditConfig;
begin
  FLock.Enter;
  try
    Result := FConfig;
  finally
    FLock.Leave;
  end;
end;

procedure TMAAuditLog.SetLogFile(const APath: string);
begin
  FLock.Enter;
  try
    FConfig.LogFile := Trim(APath);
  finally
    FLock.Leave;
  end;
end;

procedure TMAAuditLog.SetEnabled(AValue: Boolean);
begin
  FLock.Enter;
  try
    FConfig.Enabled := AValue;
  finally
    FLock.Leave;
  end;
end;

procedure TMAAuditLog.SetCategoryEnabled(ACat: TMAAuditCategory; AValue: Boolean);
begin
  FLock.Enter;
  try
    if AValue then Include(FConfig.Categories, ACat)
    else Exclude(FConfig.Categories, ACat);
  finally
    FLock.Leave;
  end;
end;

function TMAAuditLog.CategoryEnabled(ACat: TMAAuditCategory): Boolean;
begin
  FLock.Enter;
  try
    Result := ACat in FConfig.Categories;
  finally
    FLock.Leave;
  end;
end;

procedure TMAAuditLog.RotateIfNeeded(const APath: string);
var
  SR: TSearchRec;
  Backup: string;
begin
  if (FConfig.MaxBytes <= 0) or (not FileExists(APath)) then Exit;
  if FindFirst(APath, faAnyFile, SR) = 0 then
  try
    if SR.Size >= FConfig.MaxBytes then
    begin
      Backup := APath + '.1';
      if FileExists(Backup) then DeleteFile(Backup);
      RenameFile(APath, Backup);
    end;
  finally
    FindClose(SR);
  end;
end;

procedure TMAAuditLog.Write(ACat: TMAAuditCategory; const AAction, ADetail: string);
var
  Path, Line: string;
  FS: TFileStream;
  Flags: Word;
begin
  FLock.Enter;
  try
    if (not FConfig.Enabled) or not (ACat in FConfig.Categories) then Exit;
    Path := Trim(FConfig.LogFile);
    if Path = '' then Exit;
    try
      ForceDirectories(ExtractFileDir(Path));
      RotateIfNeeded(Path);
      Line := FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', Now) + ' | ' +
        AuditCategoryCode(ACat) + ' | ' + CleanField(AAction);
      if Trim(ADetail) <> '' then
        Line := Line + ' | ' + CleanField(ADetail);
      Line := Line + LineEnding;
      if FileExists(Path) then Flags := fmOpenReadWrite or fmShareDenyNone
      else Flags := fmCreate or fmShareDenyNone;
      FS := TFileStream.Create(Path, Flags);
      try
        FS.Seek(0, soEnd);
        if Length(Line) > 0 then FS.WriteBuffer(Line[1], Length(Line));
      finally
        FS.Free;
      end;
      Inc(FEntryCount);
      FLastError := '';
    except
      on E: Exception do
        FLastError := E.Message;
    end;
  finally
    FLock.Leave;
  end;
end;

function TMAAuditLog.ReadTail(AMaxLines: Integer): string;
var
  SL: TStringList;
  Path: string;
  StartIdx, I: Integer;
  OutSL: TStringList;
begin
  Result := '';
  FLock.Enter;
  try
    Path := Trim(FConfig.LogFile);
    if (Path = '') or (not FileExists(Path)) then Exit;
    SL := TStringList.Create;
    OutSL := TStringList.Create;
    try
      SL.LoadFromFile(Path);
      if AMaxLines <= 0 then AMaxLines := 200;
      StartIdx := SL.Count - AMaxLines;
      if StartIdx < 0 then StartIdx := 0;
      for I := StartIdx to SL.Count - 1 do
        OutSL.Add(SL[I]);
      Result := OutSL.Text;
    finally
      OutSL.Free;
      SL.Free;
    end;
  finally
    FLock.Leave;
  end;
end;

procedure TMAAuditLog.Clear;
var
  Path: string;
begin
  FLock.Enter;
  try
    Path := Trim(FConfig.LogFile);
    if (Path <> '') and FileExists(Path) then
      DeleteFile(Path);
  finally
    FLock.Leave;
  end;
end;

procedure TMAAuditLog.LoadFromIni(AIni: TCustomIniFile);
var
  C: TMAAuditCategory;
  NewCfg: TMAAuditConfig;
begin
  if AIni = nil then Exit;
  FLock.Enter;
  try
    NewCfg := FConfig;
    NewCfg.Enabled := AIni.ReadBool('audit', 'enabled', NewCfg.Enabled);
    NewCfg.MaxBytes := AIni.ReadInt64('audit', 'max_bytes', NewCfg.MaxBytes);
    if NewCfg.MaxBytes <= 0 then NewCfg.MaxBytes := MA_AUDIT_DEFAULT_MAX_BYTES;
    NewCfg.Categories := [];
    for C := Low(TMAAuditCategory) to High(TMAAuditCategory) do
      if AIni.ReadBool('audit', 'cat_' + AuditIniKey(C), True) then
        Include(NewCfg.Categories, C);
    FConfig := NewCfg;
  finally
    FLock.Leave;
  end;
end;

procedure TMAAuditLog.SaveToIni(AIni: TCustomIniFile);
var
  C: TMAAuditCategory;
begin
  if AIni = nil then Exit;
  FLock.Enter;
  try
    AIni.WriteBool('audit', 'enabled', FConfig.Enabled);
    AIni.WriteInt64('audit', 'max_bytes', FConfig.MaxBytes);
    for C := Low(TMAAuditCategory) to High(TMAAuditCategory) do
      AIni.WriteBool('audit', 'cat_' + AuditIniKey(C), C in FConfig.Categories);
  finally
    FLock.Leave;
  end;
end;

finalization
  FreeAndNil(GAudit);
end.
