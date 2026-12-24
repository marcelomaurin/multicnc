program gen_component_library;
{ Grava bin/componentes_pcb.json, a biblioteca comum do MakePCB e do LaserPCB,
  a partir da lista interna (makepcb_library). Componentes que so existem no
  arquivo atual sao mantidos. Uso: gen_component_library <arquivo> }
{$mode objfpc}{$H+}
uses SysUtils, makepcb_library;
var Current, Fresh: TMPLibrary; I: Integer;
begin
  if ParamCount <> 1 then begin Writeln('Uso: gen_component_library <arquivo>'); Halt(1); end;
  Current := TMPLibrary.Create; Fresh := TMPLibrary.Create;
  try
    I := Fresh.Count;
    Current.LoadSharedFile(ParamStr(1));
    Fresh.KeepExtras(Current);
    Fresh.SaveSharedFile(ParamStr(1));
    Writeln(Fresh.Count, ' componentes (', Fresh.Count - I, ' so do arquivo) em ', ParamStr(1));
  finally Fresh.Free; Current.Free; end;
end.
