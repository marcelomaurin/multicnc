unit multiproject_log;

{ O registro do MultiProject, para descobrir a causa de um erro: Documentos\logproj.log.
  Guarda eventos, prompts e respostas da IA, e cada erro com a classe e o caminho no codigo.

  - [ERRO] marca o que deu errado; o que vem antes mostra como se chegou la.
  - Chave e senha nunca entram: PJLogMask passa em toda linha.
  - Cheio, o arquivo vira logproj.anterior.log e comeca outro. So existem esses dois.
  - Com MULTISUITE_CONFIG_DIR (testes), fica naquela pasta, e nunca em Documentos. }

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  {$IFDEF WINDOWS}Windows, ShlObj,{$ENDIF}
  Classes, SysUtils, SyncObjs, RegExpr;

const
  PJ_LOG_MAX = 10 * 1024 * 1024;

function PJLogFilePath: string;
{ o arquivo cheio de antes; pode nao existir }
function PJLogOldPath: string;
procedure PJLog(const ACategory, AMsg: string);
procedure PJLogEvent(const ASource, AEvent: string; const ADetail: string = '');
procedure PJLogBlock(const ACategory, ATitle, ABody: string);
{ chamada dentro de um except, junta sozinha a classe, a mensagem e o caminho no codigo }
procedure PJLogError(const ASource, AMsg: string);
{ para a excecao que chega por parametro, ou a de uma linha de execucao que ja acabou }
procedure PJLogException(const ASource: string; E: TObject);
{ troca chaves e senhas por *** }
function PJLogMask(const S: string): string;

implementation

var
  GLogLock: TCriticalSection = nil;
  GLogPath: string = '';
  GMax: Int64 = PJ_LOG_MAX;
  GMasks: array of TRegExpr;
  GOldProc: TExceptProc = nil;
  { o mesmo erro a cada tentativa automatica encheria o arquivo }
  GLastError: string = '';
  GRepeats: Integer = 0;

function ResolveDocumentsDir: string;
{$IFDEF WINDOWS}
var
  Buf: array[0..MAX_PATH] of WideChar;
begin
  Result := '';
  if SHGetFolderPathW(0, CSIDL_PERSONAL, 0, 0, @Buf[0]) = S_OK then
    Result := UTF8Encode(WideString(Buf));
  if Result = '' then
    Result := SysUtils.GetEnvironmentVariable('USERPROFILE') + PathDelim + 'Documents';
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
  Dir := SysUtils.GetEnvironmentVariable('MULTISUITE_CONFIG_DIR');
  if Dir = '' then Dir := ResolveDocumentsDir;
  if not DirectoryExists(Dir) then
    ForceDirectories(Dir);
  GLogPath := IncludeTrailingPathDelimiter(Dir) + 'logproj.log';
  Result := GLogPath;
end;

function PJLogOldPath: string;
begin
  Result := ChangeFileExt(PJLogFilePath, '.anterior.log');
end;

{ so com GLogLock na mao: as expressoes sao as mesmas para todas as linhas de execucao }
function MaskLocked(const S: string): string;
var
  R: TRegExpr;
begin
  Result := S;
  for R in GMasks do Result := R.Replace(Result, '$1***', True);
end;

function PJLogMask(const S: string): string;
begin
  if GLogLock = nil then Exit('');
  GLogLock.Acquire;
  try Result := MaskLocked(S); finally GLogLock.Release; end;
end;

procedure BuildMasks;
const
  M: array[0..3] of string = (
    { as formas conhecidas de chave de IA; com + porque o {n,} do RegExpr erra no
      ARM de 64 bits e deixava a chave do Google no registro }
    '(?i)()\b(sk-[a-z0-9_\-]{8,}|AIza[a-z0-9_\-]+|gsk_[a-z0-9]+|xai-[a-z0-9]+)',
    '(?i)(\bbearer\s+)[a-z0-9_\-\.=/+]{8,}',
    '(?i)([?&](?:api[_-]?key|key|token|access_token)=)[^&\s"]+',
    '(?i)("?\b(?:x-)?(?:api[_-]?key|access[_-]?token|password|pgpassword|senha)"?\s*[:=]\s*)("[^"\r\n]*"|''[^''\r\n]*''|[^\s,;}"'']+)');
var
  I: Integer;
begin
  SetLength(GMasks, Length(M));
  for I := 0 to High(M) do GMasks[I] := TRegExpr.Create(M[I]);
end;

procedure WriteRawLine(const ALine: string);
var
  F: TFileStream;
  Path, S: string;
begin
  if GLogLock = nil then Exit;
  GLogLock.Acquire;
  try
    try
      Path := PJLogFilePath;
      S := MaskLocked(ALine) + LineEnding;
      if FileExists(Path) then
      begin
        F := TFileStream.Create(Path, fmOpenReadWrite or fmShareDenyWrite);
        try
          if F.Size + Length(S) <= GMax then
          begin
            F.Seek(0, soEnd); F.WriteBuffer(S[1], Length(S)); Exit;
          end;
        finally F.Free; end;
        SysUtils.DeleteFile(PJLogOldPath);
        if not RenameFile(Path, PJLogOldPath) then Exit;
      end;
      F := TFileStream.Create(Path, fmCreate);
      try F.WriteBuffer(S[1], Length(S)); finally F.Free; end;
    except
      { nao derruba a interface se o arquivo estiver bloqueado }
    end;
  finally GLogLock.Release; end;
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

function Trace(AAddr: CodePointer; ACount: LongInt; AFrames: PCodePointer): string;
var
  I: Integer;
begin
  Result := LineEnding + '  em ' + Trim(BackTraceStrFunc(AAddr));
  for I := 0 to ACount - 1 do Result := Result + LineEnding + '     ' + Trim(BackTraceStrFunc(AFrames[I]));
end;

function Name_(E: TObject): string;
begin
  if E is Exception then Result := E.ClassName + ': ' + Exception(E).Message
  else if E <> nil then Result := E.ClassName
  else Result := '';
end;

procedure WriteRepeats(ACount: Integer);
begin
  if ACount > 0 then PJLog('ERRO', Format('o erro anterior se repetiu %d vezes', [ACount]));
end;

procedure PJLogError(const ASource, AMsg: string);
var
  S: string;
  Same: Boolean;
  N: Integer;
begin
  if GLogLock = nil then Exit;
  S := ASource + ': ' + AMsg;
  if ExceptObject <> nil then S := S + LineEnding + '  ' + Name_(ExceptObject);
  GLogLock.Acquire;
  try
    Same := S = GLastError; N := GRepeats;
    if Same then Inc(GRepeats) else begin GLastError := S; UniqueString(GLastError); GRepeats := 0; end;
  finally GLogLock.Release; end;
  if Same then Exit;
  WriteRepeats(N);
  if ExceptObject <> nil then S := S + Trace(ExceptAddr, ExceptFrameCount, ExceptFrames);
  PJLog('ERRO', S);
end;

procedure PJLogException(const ASource: string; E: TObject);
begin
  if E = nil then Exit;
  if E = ExceptObject then PJLogError(ASource, 'excecao') else PJLog('ERRO', ASource + ': ' + Name_(E));
end;

{ o que escapa de tudo, e fecharia o programa }
procedure LastProc(Obj: TObject; Addr: CodePointer; FrameCount: LongInt; Frames: PCodePointer);
begin
  PJLog('ERRO', 'sem tratamento, o programa vai fechar' + LineEnding + '  ' + Name_(Obj) + Trace(Addr, FrameCount, Frames));
  if Assigned(GOldProc) then GOldProc(Obj, Addr, FrameCount, Frames);
end;

function Header: string;
var
  D: LongInt;
begin
  Result := '=== MultiProject iniciado === ' + ParamStr(0);
  D := FileAge(ParamStr(0));
  if D <> -1 then Result := Result + ', de ' + FormatDateTime('yyyy-mm-dd hh:nn', FileDateToDateTime(D));
  Result := Result + ', ' + {$I %FPCTARGETOS%} + ' ' + {$I %FPCTARGETCPU%};
  {$IFDEF WINDOWS}
  Result := Result + Format(', Windows %d.%d.%d', [Win32MajorVersion, Win32MinorVersion, Win32BuildNumber]);
  {$ENDIF}
  Result := Result + ', processo ' + IntToStr(GetProcessID);
end;

var
  I_: Integer;

initialization
  GLogLock := TCriticalSection.Create;
  BuildMasks;
  { teste do limite sem escrever 10 MB }
  GMax := StrToInt64Def(SysUtils.GetEnvironmentVariable('MULTIPROJECT_LOG_MAX'), PJ_LOG_MAX);
  GOldProc := ExceptProc; ExceptProc := @LastProc;
  PJLog('SESSION', Header);

finalization
  WriteRepeats(GRepeats);
  PJLog('SESSION', '=== MultiProject encerrado ===');
  if ExceptProc = @LastProc then ExceptProc := GOldProc;
  for I_ := 0 to High(GMasks) do GMasks[I_].Free;
  GMasks := nil;
  FreeAndNil(GLogLock);

end.
