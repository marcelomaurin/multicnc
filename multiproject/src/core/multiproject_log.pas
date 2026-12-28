unit multiproject_log;

{ Rastreamento de eventos, prompts e respostas da IA em Documentos\logproj.log. }

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  {$IFDEF WINDOWS}Windows, ShlObj,{$ENDIF}
  Classes, SysUtils, SyncObjs;

function PJLogFilePath: string;
procedure PJLog(const ACategory, AMsg: string);
procedure PJLogEvent(const ASource, AEvent: string; const ADetail: string = '');
procedure PJLogBlock(const ACategory, ATitle, ABody: string);

implementation

var
  GLogLock: TCriticalSection = nil;
  GLogPath: string = '';

function ResolveDocumentsDir: string;
{$IFDEF WINDOWS}
var
  Buf: array[0..MAX_PATH] of WideChar;
begin
  Result := '';
  if SHGetFolderPathW(0, CSIDL_PERSONAL, 0, 0, @Buf[0]) = S_OK then
    Result := UTF8Encode(WideString(Buf));
  if Result = '' then
    Result := GetEnvironmentVariable('USERPROFILE') + PathDelim + 'Documents';
end;
{$ELSE}
begin
  Result := IncludeTrailingPathDelimiter(GetUserDir) + 'Documents';
end;
{$ENDIF}

function PJLogFilePath: string;
var
  Dir: string;
begin
  if GLogPath <> '' then
    Exit(GLogPath);
  Dir := ResolveDocumentsDir;
  if not DirectoryExists(Dir) then
    ForceDirectories(Dir);
  GLogPath := IncludeTrailingPathDelimiter(Dir) + 'logproj.log';
  Result := GLogPath;
end;

procedure WriteRawLine(const ALine: string);
var
  F: TextFile;
  Path: string;
begin
  if GLogLock = nil then Exit;
  GLogLock.Acquire;
  try
    Path := PJLogFilePath;
    AssignFile(F, Path);
    try
      if FileExists(Path) then
        Append(F)
      else
        Rewrite(F);
      WriteLn(F, ALine);
      Flush(F);
    finally
      CloseFile(F);
    end;
  except
    { nao derruba a interface se o arquivo estiver bloqueado }
  end;
  GLogLock.Release;
end;

procedure PJLog(const ACategory, AMsg: string);
begin
  WriteRawLine(Format('[%s] [%s] %s',
    [FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', Now), ACategory, AMsg]));
end;

procedure PJLogEvent(const ASource, AEvent: string; const ADetail: string);
begin
  if ADetail <> '' then
    PJLog('EVENT', ASource + '.' + AEvent + ': ' + ADetail)
  else
    PJLog('EVENT', ASource + '.' + AEvent);
end;

procedure PJLogBlock(const ACategory, ATitle, ABody: string);
begin
  WriteRawLine(Format('[%s] [%s] --- %s ---' + LineEnding + '%s' + LineEnding + '--- FIM %s ---',
    [FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', Now), ACategory, ATitle, ABody, ATitle]));
end;

initialization
  GLogLock := TCriticalSection.Create;
  PJLog('SESSION', '=== MultiProject iniciado ===');

finalization
  PJLog('SESSION', '=== MultiProject encerrado ===');
  FreeAndNil(GLogLock);

end.
