# O banco de dados do MultiCNC

Decisão do usuário em 28/12/2026: o banco é configurado **uma vez, para todo o MultiCNC**, e todos os programas enxergam a mesma configuração. O MultiProject mostra e muda essa configuração em **Projetos, Banco de dados do MultiCNC**.

O banco é opcional. Sem ele, cada programa trabalha com arquivos, como sempre.

## Onde fica

Um arquivo, por usuário do Windows: `%LOCALAPPDATA%\Maurinsoft\MultiSuite\banco.ini`. É a mesma pasta do idioma. `MULTISUITE_CONFIG_DIR` troca a pasta (testes) e `MULTICNC_DB_CONFIG` troca o arquivo.

```ini
[postgres]
enabled=1
host=127.0.0.1
port=5432
database=multicnc
user=multiproject_projeto
sslmode=prefer
password_env=MULTICNC_DB_PASSWORD
```

**A senha não fica no arquivo.** `password_env` dá o nome dela, sempre com o prefixo `MULTICNC_`, `MULTISUITE_` ou `MULTIPROJECT_`. No Windows a senha fica cifrada pela conta do usuário (DPAPI), em `banco.secret`, na mesma pasta; a variável de ambiente antiga continua sendo lida. Sem a chave `sslmode`, o padrão é `prefer` no próprio computador e `require` pela rede. Nunca grave a senha em projeto, log ou mensagem de erro.

As outras seções (`admin`, `approver`) e as chaves `schema`, `organization_id` e `migrations_dir` são do MultiProject.

## Como usar num programa

`src/shared/multisuite_database.pas`, que não abre conexão e não traz dependência de banco:

```pascal
D := LoadSuiteDatabase;
if D.Enabled and SuiteDatabaseComplete(D) then
  // D.Host, D.Port, D.Name, D.User, D.SSLMode e SuiteDatabasePassword(D.PasswordVar)
```

- Não crie outra tela nem outro arquivo de conexão. Para mudar o endereço, o caminho é a tela do MultiProject.
- Cada programa guarda o que é seu em um **schema próprio**. O do MultiProject é `multiproject`.
- O acesso `multiproject_projeto` só alcança o schema do MultiProject. Programa que passar a gravar no banco precisa das suas tabelas e dos seus direitos: combine antes em "Dúvidas do outro agente", no `AGENTS.md`.

Em 28/12/2026 só o MultiProject usa este banco. O MNote2 tem a sua própria lista de conexões, para qualquer banco do usuário, e ela não muda.

## Bibliotecas

O programa carrega `libpq.dll` da pasta do executável. No Windows, as bibliotecas do PostgreSQL de 64 bits ficam em `bin`, copiadas por `multiproject/sql/admin/instalar_no_windows.ps1`. Computador que só acessa o banco pela rede também precisa delas.

## Instalar o banco

`multiproject/sql/admin/NO_MEU_COMPUTADOR.md`.
