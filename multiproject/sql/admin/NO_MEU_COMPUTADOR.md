# O banco no meu computador, na rede local

Para Windows, com o PostgreSQL no mesmo computador do MultiProject (decisão do usuário em 28/12/2026). É feito uma vez. O computador precisa estar ligado quando alguém for aprovar. O banco é o mesmo para todo o MultiCNC: veja `docs/BANCO_DE_DADOS.md`, na raiz.

**Nunca abra a porta 5432 no roteador.** Quem aprova usa a mesma rede, ou uma VPN.

## O jeito curto

Feche o MultiProject e abra `instalar_no_windows.cmd`, nesta pasta, com dois cliques. Ele pede:

1. **uma senha nova**, a do administrador do PostgreSQL, digitada duas vezes. Anote num lugar seguro;
2. **a sua autorização** na janela do Windows.

O resto ele faz sozinho: baixa e instala o PostgreSQL 18, cria o banco `multicnc`, as tabelas e os três acessos, copia as bibliotecas para a pasta dos programas, liga a criptografia e abre a porta só para a rede local. As senhas dos acessos são sorteadas e ficam nas variáveis do seu usuário do Windows.

Se parar no meio, abra de novo. Ele não mexe em outro PostgreSQL que já exista no computador.

Para mudar o endereço ou a senha depois: **Projetos, Banco de dados do MultiCNC**.

## Para a IA que for instalar

O usuário decidiu em 28/12/2026 que a instalação no DESKTOP-BU2LE4L fica com outra IA. Ela só vale com o pedido dele a você.

**Antes**

1. `git fetch origin fila` e avance a cópia local, sem tocar no que não estiver commitado. Precisa conter `12dc829` (instalador) e `f716c5a` (programa).
2. `bin\multiproject.exe` precisa conter o texto `MULTICNC_DB_PASSWORD`. Sem isso o instalador para logo no início.
3. O MultiProject precisa estar fechado. Se estiver aberto, peça ao usuário para fechar.
4. Não pode existir serviço `postgresql*`, nem outro programa na porta 5432. Se existir, pare e pergunte.

**Durante**

- Abra `instalar_no_windows.cmd` numa janela visível, com o usuário na frente do computador. **Quem digita a senha e responde ao Windows é ele.** Nunca peça a senha, nem a leia, escreva ou guarde.
- São 419 MB de download. A conferência da assinatura e a cópia das bibliotecas podem levar alguns minutos sem nada mudar na tela.
- O MultiProject abre sozinho para criar as tabelas e deve fechar sozinho. Se a janela pedir, o usuário fecha.
- Termina com **PRONTO**. Se aparecer **PAROU**, leia o motivo, corrija e abra de novo: o que já foi feito não se repete, e a senha pedida passa a ser a mesma da primeira vez.

**Conferir no fim**

1. Serviço `postgresql-x64-18` em execução e automático.
2. Em `bin`, `libpq.dll` e as outras que o instalador listou em **Bibliotecas**.
3. `%LOCALAPPDATA%\Maurinsoft\MultiSuite\banco.ini` com `user=multiproject_projeto` e **sem senha** dentro. Se ainda disser `user=dono`, a instalação não terminou.
4. As variáveis `MULTICNC_DB_PASSWORD`, `MULTIPROJECT_ADMIN_PASSWORD` e `MULTIPROJECT_APPROVER_PASSWORD` existem no usuário do Windows. Confira só que existem, sem mostrar o valor.
5. Regra de firewall `PostgreSQL MultiProject`: só rede particular e sub-rede local.
6. Abra o MultiProject pelo `bin`. Em **Projetos, Banco de dados do MultiCNC**, **Testar a conexão** responde "A conexão funcionou." **Projetos, Pessoas que aprovam** aparece e abre sem erro.

**Depois**

- Não cadastre nenhuma pessoa: isso é do administrador, que é o usuário.
- Envie ao git as DLLs novas do `bin`, uma a uma, e nada mais. Nunca envie `banco.ini`.
- Atualize "O que foi testado", no fim deste arquivo. Defeito no instalador: escreva em "Dúvidas do outro agente", no `AGENTS.md`, com a mensagem exata.

# O mesmo, à mão

Os comandos vão no **Prompt de Comando** (`cmd`), um bloco por vez. Troque `18` se instalar outra versão.

## 1. Instalar

Baixe o instalador em [postgresql.org/download/windows](https://www.postgresql.org/download/windows/), versão 18, 64 bits. Anote a senha do `postgres` e deixe a porta 5432. No fim, o "Stack Builder" pode ser dispensado.

Se este computador já tem PostgreSQL 13 ou mais novo, use o que está instalado.

Abra **Editar as variáveis de ambiente para sua conta** no menu Iniciar, escolha `Path`, **Editar**, **Novo**, e acrescente `C:\Program Files\PostgreSQL\18\bin`. Não apague o que já está lá. Feche e abra o `cmd`.

## 2. Criar o banco

Escolha a senha do dono do banco no lugar de `SENHA_DO_DONO`. Ela só serve para criar as tabelas.

```bat
psql -U postgres -c "CREATE ROLE dono LOGIN PASSWORD 'SENHA_DO_DONO'" -c "CREATE DATABASE multicnc OWNER dono ENCODING 'UTF8' TEMPLATE template0"
```

## 3. Criar as tabelas pelo MultiProject

Copie os arquivos `lib*.dll` de `C:\Program Files\PostgreSQL\18\bin` para a pasta `bin` do MultiCNC. Depois crie o arquivo `%LOCALAPPDATA%\Maurinsoft\MultiSuite\banco.ini` assim:

```ini
[postgres]
enabled=1
host=127.0.0.1
port=5432
database=multicnc
user=dono
schema=multiproject
sslmode=prefer
password_env=MULTICNC_DB_PASSWORD
migrations_dir=C:\projetos\maurinsoft\multicnc\multiproject\sql\migrations
```

Abra o programa por este `cmd`, só desta vez, e depois feche:

```bat
cd /d C:\projetos\maurinsoft\multicnc\bin
set MULTICNC_DB_PASSWORD=SENHA_DO_DONO
multiproject.exe
```

## 4. Criar os três acessos

Ele pergunta três senhas novas, duas vezes cada. Anote.

```bat
cd /d C:\projetos\maurinsoft\multicnc\multiproject\sql\admin
psql -U postgres -d multicnc -v schema=multiproject -f criar_acessos.sql
```

## 5. Usar os acessos

Em `banco.ini`, troque `user=dono` por `user=multiproject_projeto` e acrescente no fim o texto abaixo. Em `host`, ponha o nome deste computador, que o comando `hostname` mostra.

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
setx MULTICNC_DB_PASSWORD "SENHA_DE_QUEM_CONDUZ"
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
>> pg_hba.conf echo hostssl multicnc multiproject_projeto,multiproject_administrador,multiproject_aprovador samenet scram-sha-256
>> pg_hba.conf echo hostssl multicnc multiproject_projeto,multiproject_administrador,multiproject_aprovador fe80::/10 scram-sha-256
psql -U postgres -c "ALTER SYSTEM SET ssl = on" -c "ALTER SYSTEM SET listen_addresses = '*'"
net stop postgresql-x64-18
net start postgresql-x64-18
netsh advfirewall firewall add rule name="PostgreSQL MultiProject" dir=in action=allow protocol=TCP localport=5432 profile=private remoteip=localsubnet
```

`samenet`, `fe80::/10` e `localsubnet` deixam entrar só quem está na mesma rede. A rede do Windows precisa estar marcada como **Particular**.

## 7. Conferir

```bat
psql "host=NOME-DO-COMPUTADOR dbname=multicnc user=multiproject_aprovador sslmode=require" -c "SELECT 1"
```

Pede a senha de quem aprova e responde `1`. Repita em outro computador da rede, se tiver.

## No computador de quem aprova

1. Instale o MultiProject.
2. Copie os arquivos `lib*.dll` de `C:\Program Files\PostgreSQL\18\bin` para a pasta do `multiproject.exe`.
3. **Projetos, Entrar para aprovar**, e abrir o arquivo de convite.

## Voltar atrás

Em **Projetos, Banco de dados do MultiCNC**, desmarque **Usar o banco de dados**. O MultiProject volta a trabalhar sem banco. Nada é apagado.

## O que foi testado

Os comandos SQL, os acessos, a criptografia obrigatória e o `samenet` foram testados num PostgreSQL 16 no Linux. A parte do banco de `instalar_no_windows.ps1` também rodou lá, do começo ao fim e repetida.

No DESKTOP-BU2LE4L, sem instalar, funcionaram: a leitura do script pelo PowerShell 5.1, o download, a assinatura, o comando do certificado e a função que copia as bibliotecas (com outra DLL no lugar do `libpq`). **Ainda não rodaram em nenhum Windows:** a instalação do PostgreSQL, a autorização de administrador, o reinício do serviço, a regra de firewall, a criação do banco e o `libpq.dll` verdadeiro.
