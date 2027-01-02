program test_multiproject_migrations;
{ So as migracoes que vieram com o programa podem rodar no banco. Nao usa banco. }
{$mode objfpc}{$H+}
uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Classes, SysUtils, multiproject_pg_bootstrap;

var Checks: Integer = 0;

procedure Check(V: Boolean; const M: string);
begin
  Inc(Checks);
  if not V then begin Writeln('FAIL: ', M); Halt(1); end;
end;

function Load(const F: string): string;
var S: TFileStream;
begin
  S := TFileStream.Create(F, fmOpenRead or fmShareDenyNone);
  try SetLength(Result, S.Size); if S.Size > 0 then S.ReadBuffer(Result[1], S.Size); finally S.Free; end;
end;

var Dir, T: string; R: TSearchRec; N: Integer = 0;
begin
  Dir := ExpandFileName(ExtractFilePath(ParamStr(0)) + '../sql/migrations/');
  if FindFirst(Dir + '*.sql', faAnyFile, R) = 0 then
  begin
    repeat
      T := Load(Dir + R.Name); Inc(N);
      Check(PJKnownMigration(R.Name, T), R.Name + ': rode tools/gen_migrations_list.py');
      T := StringReplace(T, #13#10, #10, [rfReplaceAll]);
      Check(PJKnownMigration(R.Name, StringReplace(T, #10, #13#10, [rfReplaceAll])), R.Name + ' com fim de linha do Windows');
      Check(not PJKnownMigration(R.Name, T + ' '), R.Name + ' mudada e recusada');
      Check(not PJKnownMigration('999_' + R.Name, T), 'nome desconhecido e recusado');
    until FindNext(R) <> 0;
    FindClose(R);
  end;
  Check(N >= 10, 'achou as migracoes');
  Writeln('PASS: ', Checks, ' checks (migracoes aceitas)');
end.
