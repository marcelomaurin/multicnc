program multiarmc;

{ Confere e simula programas .mpas. Veja multiarm/docs/INTEGRACAO_IDE.md. }

{$mode objfpc}{$H+}
{$APPTYPE CONSOLE}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  LazUTF8, Classes, SysUtils, multiarm_cli;   // LazUTF8: textos e caminhos com acento

type
  TConsole = class
    procedure Put(const S: string);
  end;

procedure TConsole.Put(const S: string);
begin
  { UTF-8 sem conversao: a IDE le os bytes }
  System.Writeln(RawByteString(S));
  Flush(Output);
end;

var
  C: TConsole; Cli: TMACli; Args: array of string; I: Integer;
begin
  SetTextCodePage(Output, CP_UTF8);
  SetLength(Args, ParamCount);
  for I := 1 to ParamCount do Args[I - 1] := ParamStrUTF8(I);
  C := TConsole.Create;
  Cli := TMACli.Create(@C.Put);
  try
    ExitCode := Cli.Run(Args);
  finally
    Cli.Free;
    C.Free;
  end;
end.
