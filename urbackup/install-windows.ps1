<#
.SYNOPSIS
  Installs the UrBackup client on a Windows computer and connects it to the backup server.

.DESCRIPTION
  Run it in a PowerShell window opened as administrator. It installs silently, nobody has to
  click through a setup. new-client.ps1 creates the client on the backup server and prints the
  finished command.

  Which folders are backed up, and when, comes from the group on the backup server. Updates
  arrive through the backup server as well, so this runs only once per computer.

.PARAMETER Server
  Address of the backup server, e.g. urbackup://backup.example.com

.PARAMETER Name
  Name of the client, exactly as created on the backup server.

.PARAMETER Key
  Authentication key of the client.

.PARAMETER Check
  Only shows whether the client is installed and connected, changes nothing.

.EXAMPLE
  .\install-windows.ps1 -Server urbackup://backup.example.com -Name anna-laptop -Key abc123
#>
param(
  [string]$Server,
  [string]$Name,
  [string]$Key,
  [switch]$Check
)

# A function, so an error stops only the script and not the PowerShell window it was pasted into
function Install-UrBackupClient {
  param([string]$Server, [string]$Name, [string]$Key, [bool]$Check)

  $ErrorActionPreference = 'Stop'
  $ProgressPreference = 'SilentlyContinue'   # the progress bar slows the download down a lot
  [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

  $releases = 'https://hndl.urbackup.org/Client/latest/'
  $publisher = 'Infscape UG'                 # company behind UrBackup, signs the installer
  $dir = Join-Path $env:ProgramFiles 'UrBackup'
  $ctl = Join-Path $dir 'UrBackupClient_cmd.exe'

  function Write-Step([string]$Text) { Write-Host "==> $Text" -ForegroundColor Cyan }
  function Write-Ok([string]$Text) { Write-Host " ok $Text" -ForegroundColor Green }
  function Write-Hint([string]$Text) { Write-Host "  ! $Text" -ForegroundColor Yellow }

  # The tool reads its password files from the install folder, so it has to run there
  function Invoke-Client([string[]]$Arguments) {
    Push-Location $dir
    try {
      $ErrorActionPreference = 'Continue'    # stderr output is not an exception
      $out = & $ctl @Arguments 2>$null
      [pscustomobject]@{ Ok = ($LASTEXITCODE -eq 0); Text = ($out -join "`n") }
    } finally { Pop-Location }
  }

  function Get-ClientStatus {
    if (-not (Test-Path $ctl)) { return $null }
    $r = Invoke-Client @('status')
    if (-not $r.Ok) { return $null }
    try { $r.Text | ConvertFrom-Json } catch { $null }
  }

  # Over the Internet, or directly in the network of the backup server
  function Test-Connected($Status) {
    $null -ne $Status -and ($Status.internet_connected -or $Status.internet_status -eq 'connected_local')
  }

  if ($Check) {
    if (-not (Test-Path $ctl)) { Write-Hint 'The UrBackup client is not installed'; return }
    $s = Get-ClientStatus
    if ($null -eq $s) { Write-Hint 'The UrBackup client is installed, but its service does not answer'; return }
    if (Test-Connected $s) { Write-Ok "Connected to the backup server ($($s.internet_status))" }
    else { Write-Hint "Not connected to the backup server: $($s.internet_status)" }
    return
  }

  $me = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
  if (-not $me.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Please open PowerShell as administrator (right click on Start) and run the command again.'
  }

  if (-not $Server) { $Server = Read-Host 'Server address (urbackup://...)' }
  if (-not $Name) { $Name = Read-Host 'Client name' }
  if (-not $Key) { $Key = Read-Host 'Authentication key' }
  if (-not ($Server -and $Name -and $Key)) { throw 'Server, name and key are all needed.' }
  if ($Server -notmatch '://') { $Server = "urbackup://$Server" }
  if ($Server -notmatch '^(urbackup|ws|wss)://') { throw 'The server address must start with urbackup://, ws:// or wss://' }

  Write-Step 'Looking for the current version'
  $page = (Invoke-WebRequest -UseBasicParsing -Uri $releases).Content
  $file = [regex]::Match($page, 'href="(UrBackup%20Client%20[0-9.]+\.exe)"').Groups[1].Value
  if (-not $file) { throw "No installer found at $releases" }

  $tmp = Join-Path ([IO.Path]::GetTempPath()) ('urbackup-' + [guid]::NewGuid().ToString('N'))
  New-Item -ItemType Directory -Path $tmp | Out-Null
  try {
    $exe = Join-Path $tmp 'urbackup-client.exe'
    Write-Step "Downloading $([uri]::UnescapeDataString($file))"
    Invoke-WebRequest -UseBasicParsing -Uri ($releases + $file) -OutFile $exe

    $sig = Get-AuthenticodeSignature -FilePath $exe
    if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notlike "*$publisher*") {
      throw "The signature of the installer is not valid ($($sig.Status)), nothing was installed."
    }
    Write-Ok "Signature valid ($publisher)"

    Write-Step 'Installing'
    $p = Start-Process -FilePath $exe -ArgumentList '/S' -Wait -PassThru
    if ($p.ExitCode -ne 0) { throw "The installer failed (exit code $($p.ExitCode))." }
  } finally {
    Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
  }
  if (-not (Test-Path $ctl)) { throw "The installer finished, but $ctl is missing." }
  Write-Ok 'Client installed'

  $ready = $false
  for ($i = 0; $i -lt 30 -and -not $ready; $i++) {
    $ready = $null -ne (Get-ClientStatus)
    if (-not $ready) { Start-Sleep -Seconds 2 }
  }
  if (-not $ready) { throw 'The UrBackup service does not start. Please restart the computer and run the command again.' }

  $r = Invoke-Client @('set-settings', '--server-url', $Server, '--name', $Name, '--authkey', $Key)
  if (-not $r.Ok) { throw 'The client refused the settings.' }

  # A client that was connected before looks for a local server first, for 3 minutes
  Write-Step 'Waiting for the backup server (up to 4 minutes)'
  for ($i = 0; $i -lt 120; $i++) {
    $s = Get-ClientStatus
    if (Test-Connected $s) {
      Write-Ok "Connected as `"$Name`", the first backup starts on its own"
      Write-Host '    The tray icon appears after the next sign-in. "Access/restore backups" there opens the backups.'
      return
    }
    Start-Sleep -Seconds 2
  }
  Write-Hint "No connection yet: $($s.internet_status)"
  Write-Hint 'Check the name, the key and whether port 55415 of the server is reachable.'
}

Install-UrBackupClient -Server $Server -Name $Name -Key $Key -Check $Check.IsPresent
