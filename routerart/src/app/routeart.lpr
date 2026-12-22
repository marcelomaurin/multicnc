program routeart;

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Forms,
  routeart_main;

{$R *.res}

begin
  RequireDerivedFormResource := False;
  Application.Title := 'RouterArt';
  Application.Scaled := True;
  Application.Initialize;
  Application.CreateForm(TRouterArtForm, RouterArtForm);
  if ParamCount >= 1 then
    RouterArtForm.OpenFile(ParamStr(1));
  Application.Run;
end.
