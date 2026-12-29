program multiarm;

{ MultiArm - programacao de processos de manipulacao e montagem com bracos
  roboticos (MultiSuite). Catalogo de robos, conexao por driver, operacao
  manual, ensino e execucao de sequencias em simulacao.

  Uso: multiarm [--file <sequencia.marm>] | multiarm <sequencia.marm> }

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  { antes do PascalScript: a uPSUtils declara outra IUnknown, e no Linux o compilador
    passaria a usa-la nas interfaces dos provedores de IA }
  aillmproviders,
  Interfaces, SysUtils, Forms, multiarm_main, multisuite_context;

{$R *.res}

var
  C: TSuiteContext;
  FN: string;
begin
  RequireDerivedFormResource := False;
  Application.Title := 'MultiArm';
  Application.Scaled := True;
  Application.Initialize;
  C := ReadSuiteContext;
  FN := C.FileName;
  if (FN = '') and (ParamCount >= 1) and (Copy(ParamStr(1), 1, 2) <> '--') then
    FN := ExpandFileName(ParamStr(1));
  Application.CreateForm(TMultiArmForm, MultiArmForm);
  if (FN <> '') and FileExists(FN) then MultiArmForm.OpenFile(FN);
  MultiArmForm.Show;
  Application.Run;
end.
