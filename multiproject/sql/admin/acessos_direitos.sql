-- Os direitos dos tres acessos. Pode ser rodado de novo depois de atualizar o MultiProject.
\set ON_ERROR_STOP on
\if :{?schema} \else \set schema multiproject \endif
SELECT current_database() AS banco \gset

GRANT CONNECT ON DATABASE :"banco" TO multiproject_projeto, multiproject_administrador, multiproject_aprovador;
GRANT USAGE ON SCHEMA :"schema" TO multiproject_projeto, multiproject_administrador, multiproject_aprovador;

GRANT SELECT ON :"schema".schema_migrations TO multiproject_projeto;
GRANT SELECT, INSERT, UPDATE, DELETE ON :"schema".projects TO multiproject_projeto;
GRANT SELECT, INSERT ON :"schema".organizations TO multiproject_projeto;

SELECT format('GRANT EXECUTE ON FUNCTION %s TO %I', p.oid::regprocedure,
  CASE WHEN p.proname LIKE 'approver\_%' THEN 'multiproject_aprovador' WHEN p.proname LIKE 'admin\_%' THEN 'multiproject_administrador' ELSE 'multiproject_projeto' END)
FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = :'schema' AND (p.proname LIKE 'approver\_%' OR p.proname LIKE 'owner\_%' OR p.proname LIKE 'admin\_%')
\gexec
