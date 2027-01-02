param(
  [string]$Version = $env:VERSION,
  [string]$SetupSeq = $env:SETUP_SEQ,
  [switch]$AllowDirty,
  [switch]$SkipBinUpdate
)
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))
$versionIniPath = Join-Path $root 'installer\VERSION.ini'
$iniVersion = ''
$iniSeq = ''
if (Test-Path -LiteralPath $versionIniPath) {
  foreach ($line in (Get-Content -LiteralPath $versionIniPath)) {
    if ($line -match '^\s*AppVersion\s*=\s*(.+?)\s*$') { $iniVersion = $Matches[1] }
    elseif ($line -match '^\s*SetupSeq\s*=\s*(.+?)\s*$') { $iniSeq = $Matches[1] }
  }
}
if (-not $Version) { $Version = if ($iniVersion) { $iniVersion } else { '0.34' } }
if (-not $SetupSeq) { $SetupSeq = if ($iniSeq) { $iniSeq } else { '034' } }
if ($SetupSeq -notmatch '^\d{3,6}$') { throw "SetupSeq invalido: $SetupSeq (esperado 3 a 6 digitos)" }
Set-Location -LiteralPath $root
$dist = Join-Path $root 'dist'
$app = Join-Path $dist 'app'
$bin = Join-Path $root 'bin'
function FindTool($EnvName, $Name, $Fallbacks) {
  $value = [Environment]::GetEnvironmentVariable($EnvName)
  if ($value -and (Test-Path -LiteralPath $value)) { return $value }
  foreach ($path in $Fallbacks) { if (Test-Path -LiteralPath $path) { return $path } }
  $command = Get-Command $Name -ErrorAction SilentlyContinue
  if ($command) { return $command.Source }
  throw "Ferramenta ausente: $Name. Configure $EnvName."
}
$env:LAZBUILD = FindTool 'LAZBUILD' 'lazbuild' @('C:\lazarus\lazbuild.exe')
$env:FPC = FindTool 'FPC' 'fpc' @('C:\lazarus\fpc\3.2.2\bin\x86_64-win64\fpc.exe')
if (-not $env:MULTICNC_TEST_FLAGS) { $env:MULTICNC_TEST_FLAGS = '-Px86_64 -Twin64' }
$python = FindTool 'PYTHON' 'python' @("$env:LOCALAPPDATA\Programs\Python\Python313\python.exe")
$pf86 = [Environment]::GetFolderPath('ProgramFilesX86')
$iscc = FindTool 'ISCC' 'iscc' @("$env:ProgramFiles\Inno Setup 7\ISCC.exe", "$pf86\Inno Setup 6\ISCC.exe")
# Publicacao exige fontes registradas; builds locais registram source_dirty=true.
if (-not $AllowDirty) {
  $status = & git status --porcelain
  if ($LASTEXITCODE -ne 0 -or $status) { throw 'A release exige uma arvore Git limpa. Para build local use -AllowDirty.' }
}
# Valida o destino antes de remover apenas o staging desta release.
if ([IO.Path]::GetFullPath($app) -ne (Join-Path $root 'dist\app')) { throw 'Staging fora da pasta esperada.' }
if (Test-Path -LiteralPath $app) { Remove-Item -LiteralPath $app -Recurse -Force }
New-Item -ItemType Directory -Force -Path $app, $bin, (Join-Path $dist 'build-logs') | Out-Null
$config = Join-Path $dist 'compiler-dependencies.cfg'
$chatgpt = if ($env:MULTICNC_CHATGPT_DIR) { $env:MULTICNC_CHATGPT_DIR } else { Join-Path (Split-Path $root) 'CHATGPT' }
$flags = @()
foreach ($folder in @('pacote\AI', 'pacote\AI Input\AISerial', 'pacote\AI Simulation\Marlin', 'pacote\AI Input\AISockets', 'pacote\AI Input\AIVirtualSerial')) {
  $path = Join-Path $chatgpt $folder
  if (Test-Path -LiteralPath $path) { $flags += "-Fu$path" }
}
[IO.File]::WriteAllLines($config, $flags)
$targets = @(
 @('multiproject\src\app\multiproject','multiproject'),
 @('multiarm\src\app\multiarm','multiarm'),
 @('multiarm\src\cli\multiarmc','multiarmc'),
 @('multicad\src\app\multicad','multicad'),
 @('multiscan3d\src\app\multiscan3d','multiscan3d'),
 @('multiassembly\src\app\multiassembly','multiassembly'),
 @('multiphysics\src\app\multiphysics','multiphysics'),
 @('multicam\src\app\multicam','multicam'),
 @('multislicer\src\app\multislicer','multislicer'),
 @('makepcb\src\app\makepcb','makepcb'),
 @('makerouter\src\app\makerouter','makerouter'),
 @('routerart\src\app\routeart','routeart'),
 @('routerpcb\src\app\routerpcb','routerpcb'),
 @('laserpcb\src\app\laserpcb','laserpcb'),
 @('laserart\src\app\laserart','laserart'),
 @('src\app\multicnc','multicnc'),
 @('multisuite\src\tray\multisuite_tray','multisuite_tray'),
 @('src\simucnc\simucnc','SimuCNC')
)
foreach ($target in $targets) {
  Write-Host "Compilando $($target[1])..."
  $log = Join-Path $dist ("build-logs\" + $target[1] + '.log')
  & $env:LAZBUILD '--cpu=x86_64' '--os=win64' '--ws=win32' "--compiler=$env:FPC" "--opt=@$config" '--build-mode=Default' ($target[0]+'.lpi') *> $log
  if ($LASTEXITCODE -ne 0) { Get-Content -LiteralPath $log -Tail 35; throw "Falha ao compilar $($target[1])" }
  Copy-Item -LiteralPath ($target[0]+'.exe') -Destination (Join-Path $app ($target[1]+'.exe')) -Force
}
# nucleo OpenCascade do MultiCAD (ponte C pre-compilada: multicad/occt/build_win64.sh)
$occt = Join-Path $root 'bin\mcad_occt.dll'
if (-not (Test-Path -LiteralPath $occt)) { throw 'DLL obrigatoria ausente: bin\mcad_occt.dll. O setup nao pode ser gerado sem o nucleo do MultiCAD.' }
Copy-Item -LiteralPath $occt -Destination (Join-Path $app 'mcad_occt.dll') -Force
# OpenSSL que o Free Pascal 3.2.2 carrega no Win64: sem ele o MultiProject nao fala com a IA
foreach ($ssl in @('libssl-1_1-x64.dll', 'libcrypto-1_1-x64.dll')) {
  $sslSource = Join-Path $PSScriptRoot "third_party\openssl\$ssl"
  if (-not (Test-Path -LiteralPath $sslSource)) { throw "DLL obrigatoria ausente: third_party\openssl\$ssl." }
  Copy-Item -LiteralPath $sslSource -Destination $app -Force
}
# biblioteca de componentes comum ao MakePCB e ao LaserPCB
$pcbLibrary = Join-Path $root 'bin\componentes_pcb.json'
if (-not (Test-Path -LiteralPath $pcbLibrary)) { throw 'Biblioteca ausente: bin\componentes_pcb.json.' }
Copy-Item -LiteralPath $pcbLibrary -Destination (Join-Path $app 'componentes_pcb.json') -Force
# biblioteca de componentes 3D do MultiAssembly (models\components\mec)
$library = Join-Path $root 'models\components\mec'
if (-not (Test-Path -LiteralPath $library)) { throw 'Biblioteca ausente: models\components\mec.' }
$libraryDest = Join-Path $app 'models\components'
New-Item -ItemType Directory -Force -Path $libraryDest | Out-Null
Copy-Item -LiteralPath $library -Destination $libraryDest -Recurse -Force
# Modelos do MultiProject acompanham o aplicativo, mesmo sem os manuais opcionais.
$projectModels = Join-Path $root 'models\multiproject'
if (-not (Test-Path -LiteralPath $projectModels)) { throw 'Modelos ausentes: models\multiproject.' }
Copy-Item -LiteralPath $projectModels -Destination (Join-Path $app 'models') -Recurse -Force
# Exemplos do MultiArm (.mpas) acompanham o aplicativo.
$multiarmSamples = Join-Path $root 'multiarm\samples'
if (-not (Test-Path -LiteralPath $multiarmSamples)) { throw 'Exemplos ausentes: multiarm\samples.' }
$multiarmDest = Join-Path $app 'multiarm'
New-Item -ItemType Directory -Force -Path $multiarmDest | Out-Null
Copy-Item -LiteralPath $multiarmSamples -Destination $multiarmDest -Recurse -Force
# Ultima versao do MNote2, baixada do git (32 bits: fica fora de dist\app)
& $python '-I' (Join-Path $PSScriptRoot 'fetch_mnote2.py') '--dest' (Join-Path $dist 'mnote2')
if ($LASTEXITCODE -ne 0) { throw 'Falha ao baixar o MNote2.' }
$strip = Join-Path (Split-Path $env:FPC) 'x86_64-win64-strip.exe'
if (-not (Test-Path -LiteralPath $strip)) {
  $strip = Join-Path (Split-Path $env:FPC) 'strip.exe'
}
if (Test-Path -LiteralPath $strip) {
  foreach ($exe in Get-ChildItem -LiteralPath $app -Filter '*.exe') {
    & $strip '--strip-debug' $exe.FullName
    if ($LASTEXITCODE -ne 0) { throw "Falha ao reduzir $($exe.Name)" }
  }
}
& $python '-u' 'tools\verify_suite.py' console --stage $app
if ($LASTEXITCODE -ne 0) { throw 'Testes de console falharam.' }
& $python 'tools\stage_documentation.py' '--app-dir' $app '--version' $Version
if ($LASTEXITCODE -ne 0) { throw 'Falha ao preparar documentacao offline.' }
$manifestArgs = @('tools\release_manifest.py','--app-dir',$app,'--version',$Version,'--os','windows','--arch','amd64','--version-include',(Join-Path $dist 'version.iss'))
if (-not $AllowDirty) { $manifestArgs += '--require-clean' }
& $python @manifestArgs
if ($LASTEXITCODE -ne 0) { throw 'Falha na validacao do manifesto.' }
# O setup instala o CalculiX sem perguntar: a versao do .iss precisa estar aprovada no catalogo.
$issText = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'multisuite.iss') -Raw
if ($issText -notmatch '#define CalculixVersion "([^"]+)"') { throw 'CalculixVersion ausente em multisuite.iss.' }
$ccxVersion = $Matches[1]
$ccxCatalog = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'calculix_catalog.json') -Raw | ConvertFrom-Json
$ccxEntry = @($ccxCatalog.entries | Where-Object { $_.version -eq $ccxVersion -and $_.platform -eq 'windows' -and $_.arch -eq 'x64' -and $_.status -eq 'approved' -and $_.sha256 -match '^[a-fA-F0-9]{64}$' -and $_.licenseFile })
if ($ccxEntry.Count -ne 1) { throw "CalculiX $ccxVersion nao esta aprovado (SHA-256 e licenseFile) em calculix_catalog.json." }
& (Join-Path $PSScriptRoot 'prepare_images.ps1') -Version $Version
$name = "setup_multcnc_$SetupSeq"
& $iscc "-dSetupSeq=$SetupSeq" "-dOutputExeName=$name" (Join-Path $PSScriptRoot 'multisuite.iss')
if ($LASTEXITCODE -ne 0) { throw 'Falha no Inno Setup.' }
Copy-Item -LiteralPath (Join-Path $dist "$name.exe") -Destination $bin -Force
$setup = Join-Path $root 'setup'
New-Item -ItemType Directory -Force -Path $setup | Out-Null
Copy-Item -LiteralPath (Join-Path $dist "$name.exe") -Destination $setup -Force
# Alias por versao para o nome de download publicado.
$versionedName = "setup_multcnc_$Version.exe"
foreach ($destination in @($dist, $bin, $setup)) {
  Copy-Item -LiteralPath (Join-Path $dist "$name.exe") -Destination (Join-Path $destination $versionedName) -Force
}
$blocked = @()
foreach ($target in $targets) {
  if ($SkipBinUpdate) { continue }
  try { Copy-Item -LiteralPath (Join-Path $app ($target[1]+'.exe')) -Destination $bin -Force }
  catch { $blocked += $target[1]; Write-Warning "Feche $($target[1]) para atualizar seu executavel em bin." }
}
if ($blocked.Count) {
  throw "Falha ao atualizar executaveis em bin (arquivos em uso/bloqueados): $($blocked -join ', '). Metadados em setup\ nao foram gravados."
}
$hash = (Get-FileHash -LiteralPath (Join-Path $dist "$name.exe") -Algorithm SHA256).Hash.ToLower()
$distChecksums = @("$hash  $name.exe")
if ($versionedName -ine "$name.exe") {
  $distChecksums += "$hash  $versionedName"
}
[IO.File]::WriteAllText((Join-Path $dist 'SHA256SUMS'), (($distChecksums -join [Environment]::NewLine) + [Environment]::NewLine))
$checksumFile = Join-Path $setup 'SHA256SUMS'
$previousChecksums = @()
if (Test-Path -LiteralPath $checksumFile) {
  $previousChecksums = @(Get-Content -LiteralPath $checksumFile | Where-Object { $_ -match '\S' -and $_ -notmatch ('  (' + [regex]::Escape($name + '.exe') + '|' + [regex]::Escape($versionedName) + ')$') })
}
@($previousChecksums; $distChecksums) | Set-Content -LiteralPath $checksumFile -Encoding ascii
Copy-Item -LiteralPath (Join-Path $app 'build-manifest.json') -Destination (Join-Path $setup ('build-manifest-' + $SetupSeq + '.json')) -Force
Copy-Item -LiteralPath (Join-Path $app 'qa-tests.json') -Destination (Join-Path $setup ('qa-tests-' + $SetupSeq + '.json')) -Force
Write-Host "Setup gerado: bin\$name.exe"
