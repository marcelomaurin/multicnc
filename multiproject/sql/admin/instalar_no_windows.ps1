# Prepara, neste computador, o banco de dados unico do MultiCNC (docs/BANCO_DE_DADOS.md).
# Roteiro completo e como desfazer: NO_MEU_COMPUTADOR.md, nesta pasta.
#
# Abra pelo instalar_no_windows.cmd. O Windows pede autorizacao uma vez. Voce escolhe uma
# senha so, a do administrador do PostgreSQL. As outras sao sorteadas e ficam nas variaveis
# do seu usuario do Windows. Nenhuma senha aparece na tela nem fica em arquivo.
#
# Pode ser aberto de novo se parar no meio: o que ja foi feito nao se repete.
# Texto sem acento de proposito: o PowerShell do Windows le este arquivo em outra codificacao.
param(
  [string]$Raiz = '',               # a pasta multicnc
  [int]$Versao = 18,
  [string]$Etapa = '',              # 'admin' = a parte elevada, chamada pelo proprio programa
  [string]$Troca = '',              # pasta de troca entre as duas partes
  # so para teste
  [string]$PastaBin = '', [string]$PastaDados = '', [string]$Programa = '', [string]$Servidor = '127.0.0.1', [int]$Porta = 5432,
  [switch]$SemInstalar
)
$ErrorActionPreference = 'Stop'
$Banco = 'multicnc'
$Servico = "postgresql-x64-$Versao"
$PastaPG = "C:\Program Files\PostgreSQL\$Versao"
if (-not $PastaBin) { $PastaBin = "$PastaPG\bin" }
if (-not $PastaDados) { $PastaDados = "$PastaPG\data" }
$Acessos = 'multiproject_projeto', 'multiproject_administrador', 'multiproject_aprovador'
# no Windows o samenet so conhece as redes IPv4; fe80::/10 nunca sai da rede local
$LinhasRede = 'samenet', 'fe80::/10' | ForEach-Object { "hostssl $Banco $($Acessos -join ',') $_ scram-sha-256" }

function Diga([string]$T) { Write-Host "`n$T" -ForegroundColor Cyan }
function Pare([string]$T) { throw "PAROU: $T" }

# sem aspas nem barras: a senha passa pelo arquivo de opcoes do instalador
function Sorteie {
  $b = New-Object byte[] 24
  $r = [Security.Cryptography.RandomNumberGenerator]::Create(); $r.GetBytes($b); $r.Dispose()
  return -join ($b | ForEach-Object { $_.ToString('x2') })
}

# o SQL vai pela entrada, e a senha pelo ambiente: nenhum dos dois aparece na lista de processos
function Rode-SQL([string]$Usuario, [string]$Senha, [string]$Base, [string]$SQL) {
  $antes = $env:PGPASSWORD; $env:PGPASSWORD = $Senha
  $pref = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  try {
    $saida = $SQL | & (Join-Path $PastaBin 'psql') -X -q -A -t -w -v ON_ERROR_STOP=1 -h $Servidor -p $Porta -U $Usuario -d $Base -f - 2>&1
    $codigo = $LASTEXITCODE
  } finally { $env:PGPASSWORD = $antes; $ErrorActionPreference = $pref }
  if ($codigo -ne 0) { Pare "o banco nao aceitou um comando: $($saida -join ' ')" }
  return ($saida -join "`n").Trim()
}

function Grave-Texto([string]$Arquivo, [string]$Texto) {
  [IO.File]::WriteAllText($Arquivo, $Texto, (New-Object Text.UTF8Encoding($false)))
}

# ---------------------------------------------------------------- parte elevada
function Parte-Admin {
  $opcoes = Join-Path $Troca 'opcoes.txt'
  if (-not (Get-Service $Servico -ErrorAction SilentlyContinue)) {
    $exe = Get-ChildItem $Troca -Filter '*.exe' | Select-Object -First 1
    if (-not $exe) { Pare 'o instalador do PostgreSQL nao foi baixado.' }
    Diga 'Conferindo a assinatura do instalador. Pode levar alguns minutos.'
    $a = Get-AuthenticodeSignature $exe.FullName
    if ($a.Status -ne 'Valid') { Pare "a assinatura do instalador nao confere ($($a.Status))." }
    if ($a.SignerCertificate.Subject -notmatch 'CN=EnterpriseDB Corporation') { Pare 'o instalador nao e da EnterpriseDB.' }
    Diga 'Instalando o PostgreSQL. Leva alguns minutos.'
    $p = Start-Process $exe.FullName -ArgumentList '--optionfile', "`"$opcoes`"" -Wait -PassThru
    if ($p.ExitCode -ne 0) { Pare "o instalador terminou com o codigo $($p.ExitCode)." }
    if (-not (Get-Service $Servico -ErrorAction SilentlyContinue)) { Pare "o servico $Servico nao apareceu." }
  }
  Remove-Item $opcoes -Force -ErrorAction SilentlyContinue

  Diga 'Ligando a criptografia e abrindo so para a rede local.'
  $crt = Join-Path $PastaDados 'server.crt'; $key = Join-Path $PastaDados 'server.key'
  if (-not (Test-Path $crt)) {
    $ssl = 'C:\Program Files\Git\usr\bin\openssl.exe'
    if (-not (Test-Path $ssl)) { Pare 'falta o openssl do Git para Windows.' }
    $cnf = Join-Path $Troca 'ssl.cnf'; Grave-Texto $cnf "[req]`ndistinguished_name=dn`n[dn]`n"
    $p = Start-Process $ssl -ArgumentList "req -new -x509 -days 3650 -nodes -newkey rsa:3072 -config `"$cnf`" -subj /CN=multiproject -out `"$crt`" -keyout `"$key`"" -Wait -PassThru -WindowStyle Hidden
    if ($p.ExitCode -ne 0) { Pare 'nao consegui criar o certificado.' }
  }
  # a chave so para o servico, os administradores e o sistema
  $conta = (Get-CimInstance Win32_Service -Filter "Name='$Servico'").StartName
  if ($conta -match 'Network ?Service') {
    & icacls $key /inheritance:r /grant:r '*S-1-5-20:R' '*S-1-5-32-544:F' '*S-1-5-18:F' | Out-Null
    if ($LASTEXITCODE -ne 0) { Pare 'nao consegui proteger a chave do certificado.' }
  }
  $hba = Join-Path $PastaDados 'pg_hba.conf'
  foreach ($l in $LinhasRede) {
    if (-not (Select-String -Path $hba -SimpleMatch $l -Quiet)) { [IO.File]::AppendAllText($hba, "`r`n# MultiCNC: so a rede local, com criptografia`r`n$l`r`n") }
  }
  $conf = Join-Path $PastaDados 'postgresql.conf'
  if (-not (Select-String -Path $conf -SimpleMatch '# MultiProject' -Quiet)) { [IO.File]::AppendAllText($conf, "`r`n# MultiProject`r`nssl = on`r`nlisten_addresses = '*'`r`n") }
  Restart-Service $Servico -Force
  if (-not (Get-NetFirewallRule -DisplayName 'PostgreSQL MultiProject' -ErrorAction SilentlyContinue)) {
    New-NetFirewallRule -DisplayName 'PostgreSQL MultiProject' -Direction Inbound -Action Allow -Protocol TCP -LocalPort $Porta -Profile Private -RemoteAddress LocalSubnet | Out-Null
  }
}

if ($Etapa -eq 'admin') {
  $fim = Join-Path $Troca 'fim.txt'
  try { Parte-Admin; Grave-Texto $fim 'ok' } catch { Grave-Texto $fim "$_"; Write-Host "$_" -ForegroundColor Red; Start-Sleep 8 }
  finally { Remove-Item (Join-Path $Troca 'opcoes.txt') -Force -ErrorAction SilentlyContinue }
  exit
}

# ---------------------------------------------------------------- parte comum
function Peca-Senha([string]$Pergunta) {
  $s = Read-Host $Pergunta -AsSecureString
  return (New-Object Net.NetworkCredential('', $s)).Password
}

function Escolha-Senha {
  Write-Host 'Escolha a senha do administrador do PostgreSQL. Anote num lugar seguro: ela nao fica guardada aqui.'
  Write-Host 'De 10 a 60 caracteres: letras sem acento, numeros, ponto, hifen ou sublinhado.'
  while ($true) {
    $a = Peca-Senha 'Senha'
    if ($a -cnotmatch '^[A-Za-z0-9._-]{10,60}$') { Write-Host 'Nao serve. Confira o tamanho e os caracteres.' -ForegroundColor Yellow; continue }
    if ($a -cne (Peca-Senha 'A mesma senha, outra vez')) { Write-Host 'As duas estao diferentes.' -ForegroundColor Yellow; continue }
    return $a
  }
}

function Escreva-Ini([string]$Usuario, [switch]$Completo) {
  $t = "; Feito por instalar_no_windows.ps1`r`n[postgres]`r`nenabled=1`r`nhost=$Servidor`r`nport=$Porta`r`ndatabase=$Banco`r`nuser=$Usuario`r`nschema=multiproject`r`nsslmode=prefer`r`n" +
    "password_env=MULTICNC_DB_PASSWORD`r`nmigrations_dir=$(Join-Path (Join-Path (Join-Path $Raiz 'multiproject') 'sql') 'migrations')`r`n"
  if ($Completo) {
    $t += "`r`n[admin]`r`nuser=multiproject_administrador`r`npassword_env=MULTIPROJECT_ADMIN_PASSWORD`r`n" +
      "`r`n[approver]`r`nhost=$([Environment]::MachineName)`r`nport=$Porta`r`nuser=multiproject_aprovador`r`npassword_env=MULTIPROJECT_APPROVER_PASSWORD`r`nsslmode=require`r`n"
  }
  Grave-Texto $Ini $t
}

# O libpq e o que ele carrega, e so isso, para a pasta dos programas. Quem diz a lista e o
# proprio Windows: carrega o libpq e olha o que veio junto da pasta do PostgreSQL.
function Copie-Bibliotecas([string]$Destino) {
  foreach ($e in Get-ChildItem $Destino -Filter '*.exe' | Where-Object { $_.Name -notlike 'setup*' }) {
    $f = [IO.File]::OpenRead($e.FullName)
    try { $l = New-Object IO.BinaryReader($f); $f.Position = 0x3C; $f.Position = $l.ReadInt32() + 4; $maquina = $l.ReadUInt16() } finally { $f.Dispose() }
    if ($maquina -ne 0x8664) { Write-Host "$($e.Name) nao e de 64 bits e nao vai usar estas bibliotecas." -ForegroundColor Yellow }
  }
  if (-not ('Mp.Carga' -as [type])) {
    Add-Type -Namespace Mp -Name Carga -MemberDefinition '[DllImport("kernel32", CharSet=CharSet.Unicode, SetLastError=true)] public static extern IntPtr LoadLibraryEx(string f, IntPtr h, uint o);'
  }
  # 8 = procurar as dependencias na pasta do proprio libpq
  if ([Mp.Carga]::LoadLibraryEx((Join-Path $PastaBin 'libpq.dll'), [IntPtr]::Zero, 8) -eq [IntPtr]::Zero) { Pare 'o libpq do PostgreSQL nao abriu.' }
  $lista = @([Diagnostics.Process]::GetCurrentProcess().Modules | Where-Object { (Split-Path -Parent $_.FileName) -eq $PastaBin } | ForEach-Object { $_.FileName })
  foreach ($a in $lista) {
    $b = Join-Path $Destino (Split-Path -Leaf $a)
    if ((Test-Path $b) -and (Get-FileHash $a).Hash -eq (Get-FileHash $b).Hash) { continue }
    if (Test-Path $b) { Pare "ja existe outro $(Split-Path -Leaf $a) na pasta dos programas. Nao mexi nele." }
    Copy-Item $a $b
  }
  Write-Host ('Bibliotecas: ' + (($lista | ForEach-Object { Split-Path -Leaf $_ } | Sort-Object) -join ', '))
}

function Guarde-Variavel([string]$Nome, [string]$Valor) {
  [Environment]::SetEnvironmentVariable($Nome, $Valor, 'User'); [Environment]::SetEnvironmentVariable($Nome, $Valor, 'Process')
}

$Pasta = ''; $Pronto = $false
try {
  $aqui = Split-Path -Parent $MyInvocation.MyCommand.Path
  if (-not $Raiz) { $Raiz = (Resolve-Path (Join-Path $aqui '../../..')).Path }
  if (-not $Programa) { $Programa = Join-Path (Join-Path $Raiz 'bin') 'multiproject.exe' }
  # o mesmo lugar que src/shared/multisuite_database.pas le
  $Ini = $env:MULTICNC_DB_CONFIG
  if (-not $Ini) {
    $p = $env:MULTISUITE_CONFIG_DIR
    if (-not $p) { $p = Join-Path (Join-Path $env:LOCALAPPDATA 'Maurinsoft') 'MultiSuite' }
    $Ini = Join-Path $p 'banco.ini'
  }
  $Migracoes = @(Get-ChildItem (Join-Path $Raiz 'multiproject/sql/migrations') -Filter '*.sql').Count

  Diga 'Banco de dados do MultiCNC'
  if (-not (Test-Path $Programa)) { Pare "nao achei $Programa" }
  if (-not [Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($Programa)).Contains('MULTICNC_DB_PASSWORD')) {
    Pare 'o MultiProject da pasta bin e antigo. Ele precisa ser compilado de novo antes.' }
  if (Get-Process multiproject -ErrorAction SilentlyContinue) { Pare 'feche o MultiProject e abra este programa de novo.' }
  if ((Test-Path $Ini) -and -not (Select-String -Path $Ini -SimpleMatch 'instalar_no_windows.ps1' -Quiet)) { Pare "ja existe um $Ini feito por outra pessoa. Nao mexi nele." }

  $Novo = $false
  if (-not $SemInstalar) {
    $Novo = -not (Get-Service $Servico -ErrorAction SilentlyContinue)
    $outros = @(Get-Service 'postgresql*' -ErrorAction SilentlyContinue | Where-Object { $_.Name -ne $Servico })
    if ($outros.Count) { Pare 'este computador ja tem outro PostgreSQL. Nao mexi nele.' }
    if ($Novo -and (Get-NetTCPConnection -LocalPort $Porta -State Listen -ErrorAction SilentlyContinue)) { Pare "outro programa ja usa a porta $Porta." }
    if (-not $Novo -and -not (Test-Path (Join-Path $env:LOCALAPPDATA 'MultiProject\banco_instalado.txt'))) { Pare 'este computador ja tem um PostgreSQL que nao foi posto por este programa. Nao mexi nele.' }
  }
  if ($Novo) { $Senha = Escolha-Senha } else { $Senha = Peca-Senha 'Senha do administrador do PostgreSQL (postgres)' }

  if (-not $SemInstalar) {
    $Pasta = Join-Path $env:TEMP ('mpbanco_' + [Guid]::NewGuid().ToString('N')); New-Item -ItemType Directory $Pasta | Out-Null
    # so este usuario e os administradores abrem a pasta por onde a senha passa
    $eu = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    & icacls $Pasta /inheritance:r /grant:r "*${eu}:(OI)(CI)F" '*S-1-5-32-544:(OI)(CI)F' '*S-1-5-18:(OI)(CI)F' | Out-Null
    if ($LASTEXITCODE -ne 0) { Pare 'nao consegui proteger a pasta temporaria.' }
    if ($Novo) {
      Diga 'Baixando o PostgreSQL do site oficial, pelo winget.'
      & winget download --id "PostgreSQL.PostgreSQL.$Versao" --exact --source winget --download-directory $Pasta --accept-source-agreements --accept-package-agreements
      if ($LASTEXITCODE -ne 0) { Pare 'o download nao terminou. Confira a internet e abra de novo.' }
      Grave-Texto (Join-Path $Pasta 'opcoes.txt') "mode=unattended`r`nunattendedmodeui=minimal`r`nsuperpassword=$Senha`r`nservicename=$Servico`r`nserverport=$Porta`r`ndisable-components=pgAdmin,stackbuilder`r`n"
      $m = Join-Path $env:LOCALAPPDATA 'MultiProject'; New-Item -ItemType Directory $m -Force | Out-Null
      Grave-Texto (Join-Path $m 'banco_instalado.txt') "PostgreSQL $Versao posto por instalar_no_windows.ps1"
    }
    Diga 'O Windows vai pedir a sua autorizacao. Responda Sim.'
    Start-Process powershell.exe -Verb RunAs -Wait -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$($MyInvocation.MyCommand.Path)`"", '-Etapa', 'admin', '-Troca', "`"$Pasta`"", '-Versao', $Versao, '-Porta', $Porta
    $fim = Join-Path $Pasta 'fim.txt'
    $r = if (Test-Path $fim) { [IO.File]::ReadAllText($fim) } else { 'a parte de administrador nao terminou.' }
    if ($r -ne 'ok') { Pare $r }
  }

  Diga 'Criando o banco.'
  for ($i = 0; $i -lt 30; $i++) { & (Join-Path $PastaBin 'pg_isready') -q -h $Servidor -p $Porta; if ($LASTEXITCODE -eq 0) { break }; Start-Sleep 1 }
  if ($i -ge 30) { Pare 'o PostgreSQL nao respondeu.' }
  for ($i = 1; ; $i++) {
    try { Rode-SQL postgres $Senha postgres 'SELECT 1' | Out-Null; break } catch {
      if ($i -ge 3) { Pare 'a senha do administrador do PostgreSQL nao confere.' }
      Write-Host 'A senha nao confere.' -ForegroundColor Yellow; $Senha = Peca-Senha 'Senha do administrador do PostgreSQL (postgres)'
    }
  }
  $Dono = Sorteie
  Rode-SQL postgres $Senha postgres @"
SET log_min_error_statement = 'panic';
SELECT 'CREATE ROLE dono LOGIN' WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'dono') \gexec
ALTER ROLE dono PASSWORD '$Dono';
SELECT 'CREATE DATABASE $Banco OWNER dono ENCODING ''UTF8'' TEMPLATE template0' WHERE NOT EXISTS (SELECT 1 FROM pg_database WHERE datname = '$Banco') \gexec
"@ | Out-Null

  if (-not $SemInstalar) { Diga 'Copiando as bibliotecas do PostgreSQL para a pasta dos programas. Pode levar alguns minutos.'; Copie-Bibliotecas (Split-Path -Parent $Programa) }

  Diga 'Criando as tabelas. O MultiProject vai abrir e fechar sozinho.'
  New-Item -ItemType Directory (Split-Path -Parent $Ini) -Force | Out-Null
  Escreva-Ini dono
  # sem a pasta do PostgreSQL no PATH: se abrir, e porque as bibliotecas do bin bastam
  $env:MULTICNC_DB_PASSWORD = $Dono
  $p = Start-Process $Programa -PassThru; $feitas = 0
  for ($i = 0; $i -lt 60 -and $feitas -lt $Migracoes; $i++) {
    Start-Sleep 1
    if ((Rode-SQL postgres $Senha $Banco "SELECT to_regclass('multiproject.schema_migrations') IS NOT NULL") -eq 't') {
      $feitas = [int](Rode-SQL postgres $Senha $Banco 'SELECT count(*) FROM multiproject.schema_migrations') }
  }
  if (-not $p.HasExited) { $p.CloseMainWindow() | Out-Null; if (-not $p.WaitForExit(8000)) { Write-Host 'Feche o MultiProject para continuar.' -ForegroundColor Yellow; $p.WaitForExit() } }
  if ($feitas -lt $Migracoes) { Pare "o MultiProject criou $feitas de $Migracoes partes das tabelas." }

  Diga 'Criando os tres acessos.'
  $s = @{}; foreach ($a in $Acessos) { $s[$a] = Sorteie }
  $sql = "SET log_min_error_statement = 'panic';`n"
  foreach ($a in $Acessos) { $sql += "SELECT 'CREATE ROLE $a LOGIN' WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = '$a') \gexec`nALTER ROLE $a PASSWORD '$($s[$a])';`n" }
  $sql += "ALTER ROLE multiproject_aprovador CONNECTION LIMIT 50;`n\set schema multiproject`n" + [IO.File]::ReadAllText((Join-Path $aqui 'acessos_direitos.sql'))
  Rode-SQL postgres $Senha $Banco $sql | Out-Null
  Guarde-Variavel 'MULTICNC_DB_PASSWORD' $s['multiproject_projeto']
  Guarde-Variavel 'MULTIPROJECT_ADMIN_PASSWORD' $s['multiproject_administrador']
  Guarde-Variavel 'MULTIPROJECT_APPROVER_PASSWORD' $s['multiproject_aprovador']
  Escreva-Ini multiproject_projeto -Completo

  Diga 'Conferindo.'
  Rode-SQL multiproject_projeto $s['multiproject_projeto'] $Banco 'SELECT count(*) FROM multiproject.projects' | Out-Null
  Rode-SQL multiproject_administrador $s['multiproject_administrador'] $Banco 'SELECT multiproject.admin_people()' | Out-Null
  if (-not $SemInstalar) { $Servidor = [Environment]::MachineName }
  $env:PGSSLMODE = 'require'
  Rode-SQL multiproject_aprovador $s['multiproject_aprovador'] $Banco "SELECT multiproject.approver_salt('teste@exemplo.org')" | Out-Null
  $env:PGSSLMODE = $null
  $Pronto = $true
  Diga 'PRONTO. Abra o MultiProject pelo atalho de sempre: em Projetos aparecem Banco de dados do MultiCNC e Pessoas que aprovam.'
} catch {
  Write-Host "`n$_" -ForegroundColor Red
  Write-Host 'O que ja foi feito nao se perde. Mande uma foto desta tela.'
} finally {
  $env:PGPASSWORD = $null; $env:PGSSLMODE = $null
  if ($Pasta -and (Test-Path $Pasta)) { Remove-Item $Pasta -Recurse -Force -ErrorAction SilentlyContinue }
}
if ($Pronto) { exit 0 } else { exit 1 }
