# O banco no meu computador, na rede local

Passo a passo para Windows, com o PostgreSQL no mesmo computador do MultiProject (decisão do usuário em 28/12/2026). É feito uma vez. O computador precisa estar ligado quando alguém for aprovar.

**Nunca abra a porta 5432 no roteador.** Quem aprova usa a mesma rede, ou uma VPN.

Os comandos vão no **Prompt de Comando** (`cmd`), um bloco por vez. Troque `18` se instalar outra versão.

## 1. Instalar

Baixe o instalador em [postgresql.org/download/windows](https://www.postgresql.org/download/windows/), versão 18, 64 bits. Anote a senha do `postgres` e deixe a porta 5432. No fim, o "Stack Builder" pode ser dispensado.

Se este computador já tem PostgreSQL 13 ou mais novo, use o que está instalado.

Abra **Editar as variáveis de ambiente para sua conta** no menu Iniciar, escolha `Path`, **Editar**, **Novo**, e acrescente `C:\Program Files\PostgreSQL\18\bin`. Não apague o que já está lá. Feche e abra o `cmd`.

## 2. Criar o banco

Escolha a senha do dono do banco no lugar de `SENHA_DO_DONO`. Ela só serve para criar as tabelas.

```bat
psql -U postgres -c "CREATE ROLE dono LOGIN PASSWORD 'SENHA_DO_DONO'" -c "CREATE DATABASE projetos OWNER dono ENCODING 'UTF8' TEMPLATE template0"
```

## 3. Criar as tabelas pelo MultiProject

Copie `multiproject\config\postgres.example.ini` para `bin\config\postgres.ini` e deixe assim:

```ini
[postgres]
enabled=1
host=127.0.0.1
port=5432
database=projetos
user=dono
schema=multiproject
sslmode=prefer
password_env=MULTIPROJECT_DB_PASSWORD
migrations_dir=C:\projetos\maurinsoft\multicnc\multiproject\sql\migrations
```

Abra o programa por este `cmd`, só desta vez, e depois feche:

```bat
cd /d C:\projetos\maurinsoft\multicnc\bin
set MULTIPROJECT_DB_PASSWORD=SENHA_DO_DONO
multiproject.exe
```

## 4. Criar os três acessos

Ele pergunta três senhas novas, duas vezes cada. Anote.

```bat
cd /d C:\projetos\maurinsoft\multicnc\multiproject\sql\admin
psql -U postgres -d projetos -v schema=multiproject -f criar_acessos.sql
```

## 5. Usar os acessos

Em `bin\config\postgres.ini`, troque `user=dono` por `user=multiproject_projeto` e acrescente no fim o texto abaixo. Em `host`, ponha o nome deste computador, que o comando `hostname` mostra.

```ini
[admin]
user=multiproject_administrador
password_env=MULTIPROJECT_ADMIN_PASSWORD

[approver]
host=NOME-DO-COMPUTADOR
user=multiproject_aprovador
password_env=MULTIPROJECT_APPROVER_PASSWORD
sslmode=require
```

Guarde as três senhas do passo 4 no seu usuário do Windows:

```bat
setx MULTIPROJECT_DB_PASSWORD "SENHA_DE_QUEM_CONDUZ"
setx MULTIPROJECT_ADMIN_PASSWORD "SENHA_DO_ADMINISTRADOR"
setx MULTIPROJECT_APPROVER_PASSWORD "SENHA_DE_QUEM_APROVA"
```

Abra o MultiProject pelo atalho de sempre. No menu **Projetos** aparece **Pessoas que aprovam**. Neste computador você é quem conduz e também o administrador.

## 6. Atender a rede, com criptografia

Abra o `cmd` **como administrador**. O certificado é feito com o `openssl` que vem no Git:

```bat
cd /d "C:\Program Files\PostgreSQL\18\data"
"C:\Program Files\Git\usr\bin\openssl.exe" req -new -x509 -days 3650 -nodes -subj "/CN=multiproject" -out server.crt -keyout server.key
>> pg_hba.conf echo.
>> pg_hba.conf echo hostssl projetos multiproject_projeto,multiproject_administrador,multiproject_aprovador samenet scram-sha-256
psql -U postgres -c "ALTER SYSTEM SET ssl = on" -c "ALTER SYSTEM SET listen_addresses = '*'"
net stop postgresql-x64-18
net start postgresql-x64-18
netsh advfirewall firewall add rule name="PostgreSQL MultiProject" dir=in action=allow protocol=TCP localport=5432 profile=private remoteip=localsubnet
```

`samenet` e `localsubnet` deixam entrar só quem está na mesma rede. A rede do Windows precisa estar marcada como **Particular**.

## 7. Conferir

```bat
psql "host=NOME-DO-COMPUTADOR dbname=projetos user=multiproject_aprovador sslmode=require" -c "SELECT 1"
```

Pede a senha de quem aprova e responde `1`. Repita em outro computador da rede, se tiver.

## No computador de quem aprova

1. Instale o MultiProject.
2. Copie os arquivos `lib*.dll` de `C:\Program Files\PostgreSQL\18\bin` para a pasta do `multiproject.exe`.
3. **Projetos, Entrar para aprovar**, e abrir o arquivo de convite.

## Voltar atrás

Com `enabled=0` em `postgres.ini`, o MultiProject volta a trabalhar sem banco. Nada é apagado.

## O que foi testado

Os comandos SQL, os acessos, a criptografia obrigatória e o `samenet` foram testados num PostgreSQL 16 no Linux. A instalação e os comandos do Windows ainda não foram executados em nenhum computador.
