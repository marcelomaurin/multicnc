program multiproject;

{ MultiProject - gestao de projetos mecanicos e eletronicos da MultiSuite:
  objetivo, tarefas em grafo, cronograma (caminho critico) e vinculo de cada
  tarefa com a ferramenta da suite. Referencia funcional: Microsoft Project.

  Uso: multiproject [--project <pasta>] [--file <projeto.mproj>] | multiproject <projeto.mproj> }

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, SysUtils, Forms, Dialogs, multiproject_main, multisuite_context, multiproject_pg_bootstrap, multiproject_approverdlg, multiproject_log;

{$R *.res}

var
  C: TSuiteContext;
  FN: string;
  DBStatus: string;
  Invite: Boolean;
begin
  RequireDerivedFormResource := False;
  Application.Title := 'MultiProject';
  Application.Initialize;
  { PostgreSQL e opcional; falhas nao apagam arquivos locais nem o projeto aberto. }
  try
    PJBootstrapPostgres(DBStatus);
  except
    on E: Exception do
    begin
      PJLogError('banco', 'ao abrir o programa');
      MessageDlg('PostgreSQL - inicializacao',
        E.Message + LineEnding + 'O modo local continua disponivel.',
        mtWarning, [mbOK], 0);
    end;
  end;
  C := ReadSuiteContext;
  FN := C.FileName;
  if (FN = '') and (ParamCount >= 1) and (Copy(ParamStr(1), 1, 2) <> '--') then
    FN := ExpandFileName(ParamStr(1));
  { CreateForm define Application.MainForm: fechar a janela encerra o processo }
  Application.CreateForm(TMultiProjectForm, MultiProjectForm);
  { arquivo de convite: abre direto a tela de quem aprova }
  Invite := SameText(ExtractFileExt(FN), '.mpconvite');
  if (FN <> '') and FileExists(FN) and not Invite then MultiProjectForm.OpenFile(FN);
  MultiProjectForm.Show;
  if Invite then PJShowApprover(MultiProjectForm, FN);
  Application.Run;
end.
