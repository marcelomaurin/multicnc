-- Cria os tres acessos ao banco usados pela aprovacao. Rode UMA vez, como dono do banco:
--
--   psql -h SERVIDOR -d projetos -U dono -v schema=multiproject -f criar_acessos.sql
--
-- Antes, abra o MultiProject uma vez com o dono do banco, para ele criar as tabelas.
-- O programa psql pergunta as tres senhas; elas nao ficam escritas neste arquivo.
--
--   multiproject_projeto        quem conduz projetos: le e grava projetos, pede cadastro, pede aprovacao e le respostas
--   multiproject_administrador  so uma pessoa: cadastra, convida e retira quem aprova. So chama as funcoes admin_*
--   multiproject_aprovador      quem aprova: so chama as funcoes approver_*. Nao le nem grava tabela nenhuma

\set ON_ERROR_STOP on
\if :{?schema} \else \set schema multiproject \endif
SELECT current_database() AS banco \gset

CREATE ROLE multiproject_projeto LOGIN;
CREATE ROLE multiproject_administrador LOGIN;
CREATE ROLE multiproject_aprovador LOGIN CONNECTION LIMIT 50;
\echo Senha do acesso de quem conduz projetos (multiproject_projeto):
\password multiproject_projeto
\echo Senha do acesso do administrador, que cadastra quem aprova (multiproject_administrador):
\password multiproject_administrador
\echo Senha do acesso de quem aprova (multiproject_aprovador). Ela vai dentro dos convites:
\password multiproject_aprovador

\ir acessos_direitos.sql
