# Aprovação pelo sistema: preparar o servidor

Para quem cuida do PostgreSQL. É feito uma vez. Precisa do PostgreSQL 13 ou mais novo.

1. **Rede.** O servidor atende só a rede local ou uma VPN. **Nunca abra a porta do PostgreSQL para a internet.**
2. **Tabelas.** Abra o MultiProject uma vez com o dono do banco em `config/postgres.ini`. Ele cria o que falta.
3. **Acessos.** Nesta pasta, rode `psql -h SERVIDOR -d projetos -U dono -v schema=multiproject -f criar_acessos.sql`. Ele pergunta duas senhas.

   | Acesso | Quem usa | O que pode |
   | --- | --- | --- |
   | `multiproject_projeto` | quem conduz projetos | ler e gravar projetos, convidar, pedir aprovação, ler respostas |
   | `multiproject_aprovador` | quem aprova | só chamar as funções de aprovação; não lê nem grava tabela |

4. **`pg_hba.conf`:** libere os dois só para a sua rede e com criptografia, por exemplo `hostssl projetos multiproject_aprovador 192.168.0.0/24 scram-sha-256`.
5. **No computador de quem conduz projetos,** em `config/postgres.ini`:

   ```ini
   [postgres]
   enabled=1
   host=192.168.0.10
   database=projetos
   user=multiproject_projeto
   password_env=MULTIPROJECT_DB_PASSWORD

   [approver]
   ; o endereço que vai nos convites; sem ele, vale o de cima
   host=192.168.0.10
   user=multiproject_aprovador
   password_env=MULTIPROJECT_APPROVER_PASSWORD
   sslmode=require
   ```

   As senhas ficam nas duas variáveis de ambiente, e não no arquivo.
6. **Windows:** o programa precisa da `libpq.dll` de 64 bits ao lado dele, no computador de quem conduz e no de quem aprova. Ela vem com o PostgreSQL.

Depois de atualizar o MultiProject, repita o passo 2 e rode `acessos_direitos.sql`.

## O que saber

- **Use os dois acessos.** Com o dono do banco no `postgres.ini`, a regra não segura ninguém: o dono pode tudo.
- O arquivo de convite leva a senha do acesso `multiproject_aprovador`. Sozinha ela não abre nada: é preciso o e-mail e a senha da pessoa, ou o código do convite. Trocar essa senha obriga a mandar arquivos novos.
- A senha da pessoa não é guardada em lugar nenhum, nem vai pela rede. Se ela esquecer, quem conduz o projeto refaz o convite, e isso aparece junto das respostas dela.
- Quem aprova em mais de um projeto só tem a senha refeita por quem cuida do banco:
  `UPDATE multiproject.people SET verifier = NULL WHERE email = 'pessoa@exemplo.org';` e depois um convite novo.

## Testar

Só num banco de teste, com os dois acessos criados com a senha `teste`:
`MULTIPROJECT_TEST_PG=host:porta:banco:dono:senha ./test_multiproject_approvalserver`, em `multiproject/tests`.
