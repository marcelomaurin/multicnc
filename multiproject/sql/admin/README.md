# Aprovação pelo sistema: preparar o servidor

Para quem cuida do PostgreSQL. No Windows, com o banco no próprio computador, siga [NO_MEU_COMPUTADOR.md](NO_MEU_COMPUTADOR.md). É feito uma vez. Precisa do PostgreSQL 13 ou mais novo.

1. **Rede.** O servidor atende só a rede local ou uma VPN. **Nunca abra a porta do PostgreSQL para a internet.**
2. **Tabelas.** Abra o MultiProject uma vez com o dono do banco em **Projetos, Banco de dados do MultiCNC**. Ele cria o que falta.
3. **Acessos.** Nesta pasta, rode `psql -h SERVIDOR -d multicnc -U dono -v schema=multiproject -f criar_acessos.sql`. Ele pergunta três senhas.

   | Acesso | Quem usa | O que pode |
   | --- | --- | --- |
   | `multiproject_projeto` | quem conduz projetos | ler e gravar projetos, pedir cadastro, pedir aprovação, ler respostas |
   | `multiproject_administrador` | uma pessoa só | cadastrar, convidar e retirar quem aprova; não lê projeto |
   | `multiproject_aprovador` | quem aprova | só chamar as funções de aprovação; não lê nem grava tabela |

4. **`pg_hba.conf`:** libere os três só para a sua rede e com criptografia, por exemplo `hostssl multicnc multiproject_aprovador 192.168.0.0/24 scram-sha-256`.
5. **No computador de quem conduz projetos,** em **Projetos, Banco de dados do MultiCNC**. A tela grava o arquivo `banco.ini` (`docs/BANCO_DE_DADOS.md`, na raiz):

   ```ini
   [postgres]
   enabled=1
   host=192.168.0.10
   database=multicnc
   user=multiproject_projeto
   password_env=MULTICNC_DB_PASSWORD
   ```

   As senhas ficam nas variáveis de ambiente, e não no arquivo.
6. **No computador do administrador,** o mesmo arquivo, com mais isto:

   ```ini
   [admin]
   user=multiproject_administrador
   password_env=MULTIPROJECT_ADMIN_PASSWORD

   [approver]
   ; o endereço que vai nos convites; sem ele, vale o de cima
   host=192.168.0.10
   user=multiproject_aprovador
   password_env=MULTIPROJECT_APPROVER_PASSWORD
   sslmode=require
   ```

   A tela dele é **Projetos, Pessoas que aprovam**. Ela só aparece com essa parte preenchida. O `[approver]` é o acesso que vai dentro dos convites.
7. **Windows:** o programa precisa da `libpq.dll` de 64 bits e das outras `lib*.dll` da pasta `bin` do PostgreSQL ao lado dele, em cada computador que usa o banco.

Depois de atualizar o MultiProject, repita o passo 2 e rode `acessos_direitos.sql`.

## O que saber

- **Use os acessos separados.** Com o dono do banco no `banco.ini`, a regra não segura ninguém: o dono pode tudo.
- O arquivo de convite leva a senha do acesso `multiproject_aprovador`. Sozinha ela não abre nada: é preciso o e-mail e a senha da pessoa, ou o código do convite. Trocar essa senha obriga a mandar arquivos novos.
- A senha da pessoa não é guardada em lugar nenhum, nem vai pela rede. Se ela esquecer, o administrador refaz a senha, e isso aparece junto das respostas dela.
- Quem conduz um projeto só fica sabendo da situação das pessoas da lista dele. A lista inteira é do administrador.

## Testar

Só num banco de teste, com os três acessos criados com a senha `teste`:
`MULTIPROJECT_TEST_PG=host:porta:banco:dono:senha ./test_multiproject_approvalserver`, em `multiproject/tests`.
