unit multiphysics_pdf;

{ HTML para PDF pelo navegador que ja vem no computador: Edge ou Chrome no
  Windows, Chrome ou Chromium no Linux. Roda sem janela, com um perfil
  temporario so dele, e nada sai do computador. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

{ '' = nenhum navegador que imprima em PDF }
function PdfPrinter: string;
{ OnWait e chamado enquanto o navegador trabalha (para a janela nao congelar).
  False com AError quando nao der; nesse caso o arquivo PDF nao fica }
function HtmlToPdf(const AHtml, APdf: string; out AError: string; OnWait: TThreadMethod = nil): Boolean;

implementation

uses
  LazFileUtils, LazUTF8, FileUtil, UTF8Process, Process;

function PdfPrinter: string;
{$IFDEF WINDOWS}
const
  VARS: array[0..2] of string = ('ProgramFiles(x86)', 'ProgramFiles', 'LOCALAPPDATA');
  EXES: array[0..1] of string = ('\Microsoft\Edge\Application\msedge.exe', '\Google\Chrome\Application\chrome.exe');
var
  I, J: Integer;
  D: string;
begin
  for J := 0 to High(EXES) do
    for I := 0 to High(VARS) do
    begin
      D := GetEnvironmentVariableUTF8(VARS[I]);
      if (D <> '') and FileExistsUTF8(D + EXES[J]) then Exit(D + EXES[J]);
    end;
  Result := '';
end;
{$ELSE}
const
  EXES: array[0..4] of string = ('google-chrome', 'google-chrome-stable', 'chromium', 'chromium-browser', 'microsoft-edge');
var
  I: Integer;
begin
  for I := 0 to High(EXES) do
  begin
    Result := FindDefaultExecutablePath(EXES[I]);
    if Result <> '' then Exit;
  end;
  Result := '';
end;
{$ENDIF}

function FileUrl(const FN: string): string;
var
  I: Integer;
  S: string;
begin
  S := StringReplace(FN, '\', '/', [rfReplaceAll]);
  Result := 'file://';
  if (S <> '') and (S[1] <> '/') then Result := Result + '/';
  for I := 1 to Length(S) do
    if S[I] in ['A'..'Z', 'a'..'z', '0'..'9', '/', ':', '.', '-', '_', '~'] then Result := Result + S[I]
    else Result := Result + '%' + IntToHex(Ord(S[I]), 2);
end;

function IsPdf(const FN: string): Boolean;
var
  F: TFileStream;
  H: string[5];
begin
  Result := False;
  if FileSizeUtf8(FN) < 500 then Exit;
  try
    F := TFileStream.Create(FN, fmOpenRead or fmShareDenyNone);
    try
      SetLength(H, 5); F.ReadBuffer(H[1], 5); Result := H = '%PDF-';
    finally F.Free; end;
  except
    on E: EStreamError do Result := False;
  end;
end;

function HtmlToPdf(const AHtml, APdf: string; out AError: string; OnWait: TThreadMethod): Boolean;
const
  LIMIT_MS = 90000;
var
  P: TProcessUTF8;
  Exe, Dir, HF, PF, Prof: string;
  F, Lock: TFileStream;
  T0, Gone: QWord;
begin
  Result := False; AError := '';
  Exe := PdfPrinter;
  if Exe = '' then begin AError := 'browser'; Exit; end;
  { pasta propria: dois documentos ao mesmo tempo nao dividem o perfil }
  Dir := AppendPathDelim(GetTempDir) + 'multiphysics-doc-' + IntToStr(GetProcessID) + '-' + IntToStr(GetTickCount64);
  if not ForceDirectoriesUTF8(Dir) then begin AError := Dir; Exit; end;
  HF := Dir + PathDelim + 'estudo.html'; PF := Dir + PathDelim + 'estudo.pdf';
  { criar um perfil do navegador leva uns 8 s; por isso ele fica guardado, separado
    do perfil da pessoa. So um documento por vez usa o guardado }
  Prof := AppendPathDelim(GetTempDir) + 'multiphysics-pdf-' + LowerCase(ExtractFileNameOnly(Exe));
  Lock := nil;
  try
    try
      if ForceDirectoriesUTF8(Prof) then Lock := TFileStream.Create(Prof + PathDelim + 'em-uso', fmCreate or fmShareExclusive);
    except
      on E: EStreamError do Lock := nil;
    end;
    if Lock = nil then Prof := Dir + PathDelim + 'perfil';
    F := TFileStream.Create(HF, fmCreate);
    try if AHtml <> '' then F.WriteBuffer(AHtml[1], Length(AHtml)); finally F.Free; end;
    P := TProcessUTF8.Create(nil);
    try
      P.Executable := Exe;
      P.Parameters.Add('--headless');
      P.Parameters.Add('--disable-gpu');
      P.Parameters.Add('--no-first-run');
      P.Parameters.Add('--disable-extensions');
      P.Parameters.Add('--no-default-browser-check');
      P.Parameters.Add('--disable-background-networking');
      P.Parameters.Add('--disable-component-update');
      P.Parameters.Add('--disable-sync');
      P.Parameters.Add('--user-data-dir=' + Prof);
      P.Parameters.Add('--no-pdf-header-footer');
      P.Parameters.Add('--print-to-pdf-no-header');
      P.Parameters.Add('--print-to-pdf=' + PF);
      P.Parameters.Add(FileUrl(HF));
      P.Options := [poNoConsole];
      P.ShowWindow := swoHIDE;
      P.Execute;
      T0 := GetTickCount64; Gone := 0;
      while GetTickCount64 - T0 < LIMIT_MS do
      begin
        { o processo aberto pode terminar antes do que imprime }
        if not P.Running then
        begin
          if IsPdf(PF) then Break;
          if Gone = 0 then Gone := GetTickCount64;
          if GetTickCount64 - Gone > 5000 then Break;
        end;
        if OnWait <> nil then OnWait();
        Sleep(40);
      end;
      if P.Running then begin P.Terminate(1); AError := 'timeout'; end
      else if not IsPdf(PF) then AError := ExtractFileName(Exe) + ' (' + IntToStr(P.ExitStatus) + ')'
      else if not CopyFile(PF, APdf, [cffOverwriteFile]) then AError := APdf
      else Result := True;
    finally
      P.Free;
    end;
  except
    on E: Exception do AError := E.Message;
  end;
  Lock.Free;
  { o navegador pode segurar o perfil por um instante depois de sair }
  T0 := GetTickCount64;
  while not DeleteDirectory(Dir, False) and (GetTickCount64 - T0 < 2000) do Sleep(100);
end;

end.
