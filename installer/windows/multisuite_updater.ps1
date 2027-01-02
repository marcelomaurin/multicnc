param(
  [Parameter(Mandatory=$true)][string]$InstalledVersion,
  [switch]$ForceCheck,
  [switch]$CheckOnly,
  [switch]$RequireAuthenticode,
  [string]$StateDirectory
)
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$repo = 'marcelomaurin/multicnc'
$state = if ($StateDirectory) { $StateDirectory } else { Join-Path $env:LOCALAPPDATA 'MultiSuite\Updater' }
$stamp = Join-Path $state 'last-check.txt'
$log = Join-Path $state 'updater.log'
New-Item -ItemType Directory -Force -Path $state | Out-Null
function Log([string]$message) {
  Add-Content -LiteralPath $log -Value ("{0:u} {1}" -f (Get-Date),$message)
}
function Test-TrustedDownloadUrl([string]$rawUrl) {
  if ([string]::IsNullOrWhiteSpace($rawUrl)) { return $false }
  if ($rawUrl -match '(?i)(^|[\\/])\.\.([\\/]|$)|%2e%2e') { return $false }
  $uri = $null
  if (-not [Uri]::TryCreate($rawUrl, [UriKind]::Absolute, [ref]$uri)) { return $false }
  if ($uri.Scheme -cne 'https') { return $false }
  if ($uri.Host -ine 'github.com') { return $false }
  if (-not [string]::IsNullOrEmpty($uri.UserInfo)) { return $false }
  if ($uri.Port -ne 443) { return $false }
  if (-not $uri.AbsolutePath.StartsWith('/marcelomaurin/multicnc/releases/download/', [StringComparison]::OrdinalIgnoreCase)) { return $false }
  if ($uri.AbsolutePath -match '(^|/)\.\.(/|$)') { return $false }
  return $true
}
function Get-FileSha256([string]$filePath) {
  $stream = [IO.File]::OpenRead($filePath)
  $hasher = [Security.Cryptography.SHA256]::Create()
  try {
    return [BitConverter]::ToString($hasher.ComputeHash($stream)).Replace('-','').ToLowerInvariant()
  } finally {
    $stream.Dispose()
    $hasher.Dispose()
  }
}
function Protect-StagingDirectory([string]$dirPath) {
  try {
    $acl = Get-Acl -LiteralPath $dirPath
    $acl.SetAccessRuleProtection($true, $false)
    $currentUser = [Security.Principal.WindowsIdentity]::GetCurrent().User
    $flags = [Security.AccessControl.InheritanceFlags]::ContainerInherit -bor [Security.AccessControl.InheritanceFlags]::ObjectInherit
    $prop = [Security.AccessControl.PropagationFlags]::None
    $allow = [Security.AccessControl.AccessControlType]::Allow
    $full = [Security.AccessControl.FileSystemRights]::FullControl
    $acl.SetAccessRule((New-Object Security.AccessControl.FileSystemAccessRule($currentUser, $full, $flags, $prop, $allow)))
    $acl.SetAccessRule((New-Object Security.AccessControl.FileSystemAccessRule((New-Object Security.Principal.SecurityIdentifier('S-1-5-18')), $full, $flags, $prop, $allow)))
    $acl.SetAccessRule((New-Object Security.AccessControl.FileSystemAccessRule((New-Object Security.Principal.SecurityIdentifier('S-1-5-32-544')), $full, $flags, $prop, $allow)))
    Set-Acl -LiteralPath $dirPath -AclObject $acl
  } catch {
    Log ("Aviso: nao foi possivel restringir ACL da pasta de staging: " + $_.Exception.Message)
  }
}
function Verify-InstallerAuthenticode([string]$filePath, [switch]$Required) {
  $sig = Get-AuthenticodeSignature -LiteralPath $filePath
  if ($null -eq $sig) {
    if ($Required) { throw 'Nao foi possivel inspecionar a assinatura Authenticode do instalador' }
    return
  }
  switch ($sig.Status) {
    'Valid' {
      Log ("Assinatura Authenticode valida: " + $sig.SignerCertificate.Subject)
    }
    'NotSigned' {
      if ($Required) { throw 'Instalador sem assinatura Authenticode valida' }
      Log 'Aviso: instalador sem assinatura Authenticode; prosseguindo apenas com verificacao SHA-256 (politica dev).'
    }
    default {
      if ($null -eq $sig.SignerCertificate -and -not $Required -and $sig.Status -eq 'UnknownError') {
        Log 'Aviso: assinatura Authenticode indisponivel no arquivo; prosseguindo apenas com verificacao SHA-256 (politica dev).'
      } else {
        throw ("Assinatura Authenticode invalida ou nao confiavel: " + $sig.Status)
      }
    }
  }
}
try {
  # Only one update checker per account.
  $mutex = New-Object System.Threading.Mutex($false, 'Local\MultiSuiteGitHubUpdater')
  $acquired = $false
  try {
    $acquired = $mutex.WaitOne(0)
  } catch [System.Threading.AbandonedMutexException] {
    $acquired = $true
    Log 'Aviso: mutex anterior abandonado foi recuperado.'
  }
  if (-not $acquired) {
    $mutex.Dispose()
    exit 0
  }
  try {
    if (-not $CheckOnly -and -not $ForceCheck -and (Test-Path -LiteralPath $stamp)) {
      $rawStamp = (Get-Content -LiteralPath $stamp -Raw)
      $last = [datetime]::MinValue
      $parsed = $false
      if (-not [string]::IsNullOrWhiteSpace($rawStamp)) {
        $parsed = [datetime]::TryParse($rawStamp.Trim(), [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind, [ref]$last)
        if (-not $parsed) {
          $parsed = [datetime]::TryParse($rawStamp.Trim(), [ref]$last)
        }
      }
      if ($parsed) {
        if ((Get-Date) -lt $last.AddHours(12)) { exit 0 }
      } else {
        Log 'Aviso: data malformada em last-check.txt; ignorando carimbo anterior.'
      }
    }
    # A failed network request can be retried at next login.
    $headers = @{ 'User-Agent'='MultiSuite-Updater'; 'Accept'='application/vnd.github+json' }
    $release = Invoke-RestMethod -Uri "https://api.github.com/repos/$repo/releases/latest" -Headers $headers -TimeoutSec 20
    if ($release.draft -or $release.prerelease) { exit 0 }
    $remoteText = ([string]$release.tag_name).TrimStart('v','V')
    if ($remoteText -notmatch '^\d+\.\d+(\.\d+){0,2}$') { throw 'Versao de release invalida' }
    $localText = $InstalledVersion.TrimStart('v','V')
    if ($localText -notmatch '^\d+\.\d+(\.\d+){0,2}$') { throw 'Versao instalada invalida' }
    # 0.19, 0.19.0 e 0.19.0.0 representam a mesma versao.
    $remoteParts = @($remoteText.Split('.')); $localParts = @($localText.Split('.'))
    while ($remoteParts.Count -lt 4) { $remoteParts += '0' }
    while ($localParts.Count -lt 4) { $localParts += '0' }
    $remote = [version]($remoteParts -join '.')
    $local = [version]($localParts -join '.')
    if ($CheckOnly) {
      [pscustomobject]@{ installed=$localText; latest=$remoteText; update_available=($remote -gt $local); installation_performed=$false } | ConvertTo-Json -Compress
      return
    }
    if ($remote -le $local) {
      Set-Content -LiteralPath $stamp -Value (Get-Date).ToString('o')
      exit 0
    }
    $setupAssets = @($release.assets | Where-Object { $_.name -match '^setup_multcnc_[0-9.]+\.exe$' })
    $setupAsset = @($setupAssets | Where-Object { $_.name -eq "setup_multcnc_$remoteText.exe" })
    if ($setupAsset.Count -eq 0 -and $setupAssets.Count -eq 1) { $setupAsset = @($setupAssets[0]) }
    $hashAsset = @($release.assets | Where-Object { $_.name -eq 'SHA256SUMS' } | Select-Object -First 1)
    if ($setupAsset.Count -ne 1 -or $hashAsset.Count -ne 1) { throw 'Release sem instalador ou SHA256SUMS' }
    $setupAsset = $setupAsset[0]; $hashAsset = $hashAsset[0]
    $tempDir = Join-Path $state ('release-' + $remoteText)
    New-Item -ItemType Directory -Force -Path $tempDir | Out-Null
    Protect-StagingDirectory $tempDir
    $installer = Join-Path $tempDir $setupAsset.name
    $checksum = Join-Path $tempDir 'SHA256SUMS'
    foreach ($asset in @(@($setupAsset,$installer),@($hashAsset,$checksum))) {
      if (-not (Test-TrustedDownloadUrl ([string]$asset[0].browser_download_url))) {
        throw 'Origem de download inesperada'
      }
      Invoke-WebRequest -Uri $asset[0].browser_download_url -OutFile $asset[1] -UseBasicParsing -TimeoutSec 300
    }
    $escaped = [regex]::Escape($setupAsset.name)
    $line = Get-Content -LiteralPath $checksum | Where-Object { $_ -match ("^[a-fA-F0-9]{64}\s+\*?" + $escaped + "$") } | Select-Object -First 1
    if (-not $line) { throw 'Hash do instalador nao encontrado' }
    $expected = ($line -split '\s+')[0].ToLowerInvariant()
    $actual = Get-FileSha256 $installer
    if ($actual -ne $expected) { throw 'Falha de integridade SHA256' }
    Verify-InstallerAuthenticode -filePath $installer -Required:$RequireAuthenticode
    # Re-verifica o hash imediatamente antes do lancamento (mitiga TOCTOU).
    if ((Get-FileSha256 $installer) -ne $expected) { throw 'Falha de integridade SHA256 na verificacao final' }
    Log "Instalador $remoteText verificado. Solicitando instalacao."
    # Inno Setup handles application shutdown and elevation as needed.
    # Not silent and not hidden: preserves user control over interactive GUI and UAC.
    Start-Process -FilePath $installer
    Set-Content -LiteralPath $stamp -Value (Get-Date).ToString('o')
  } finally {
    try { $mutex.ReleaseMutex() } catch {}
    $mutex.Dispose()
  }
} catch {
  Log ("Falha: " + $_.Exception.Message)
  exit 1
}
