<#
.SYNOPSIS
  Creates a client on the UrBackup server in the right group and prints the install command.

.DESCRIPTION
  Run it on your own computer. The web interface has to be reachable directly (home network or
  VPN), not through a login page such as Authentik. The password of the UrBackup admin is asked
  for, never stored, and only sent as a one-time hash.

  The finished command is also copied to the clipboard. Paste it on the new device:
    Linux    in a terminal
    Windows  in PowerShell, opened as administrator

.PARAMETER Url
  Address of the web interface, e.g. http://truenas.lan:55414 (or variable URBACKUP_URL)

.PARAMETER Name
  Name of the new client.

.PARAMETER Type
  windows or linux, selects the group and the install command.

.PARAMETER Location
  Only for linux. home: same network as the backup server, backed up directly and fast.
  internet: anywhere else, the client opens no ports of its own.

.PARAMETER User
  User of the web interface, default: admin

.PARAMETER Group
  Group for the client, default: "Windows Clients" or "Linux Server"

.EXAMPLE
  .\new-client.ps1 -Url http://truenas.lan:55414 -Name anna-laptop -Type windows
#>
param(
  [string]$Url = $env:URBACKUP_URL,
  [string]$Name,
  [ValidateSet('windows', 'linux', '')][string]$Type = '',
  [ValidateSet('home', 'internet', '')][string]$Location = '',
  [string]$User = 'admin',
  [string]$Group,
  [string]$Scripts = 'https://raw.githubusercontent.com/VentumPhoenix/docker-infrastructure/main/urbackup'
)
$ErrorActionPreference = 'Stop'

if (-not $Url) { $Url = Read-Host 'Address of the UrBackup web interface (http://...:55414)' }
if (-not $Name) { $Name = Read-Host 'Name of the new client' }
while (-not $Type) {
  $answer = Read-Host 'Type (windows or linux)'
  if ($answer -in 'windows', 'linux') { $Type = $answer }
}
while ($Type -eq 'linux' -and -not $Location) {
  $answer = Read-Host 'Where is it? home (same network as the backup server) or internet'
  if ($answer -in 'home', 'internet') { $Location = $answer }
}
if (-not $Group) { $Group = @{ windows = 'Windows Clients'; linux = 'Linux Server' }[$Type] }
# The name ends up in a command line, so only harmless characters
if ($Name -notmatch '^[A-Za-z0-9][A-Za-z0-9 ._-]*$') {
  throw 'Please use only letters, digits, spaces, dots, dashes and underscores in the name.'
}

$api = $Url.TrimEnd('/') + '/x?a='
$script:session = ''
function Invoke-Api([string]$Action, [hashtable]$Body = @{}) {
  if ($script:session) { $Body.ses = $script:session }
  try {
    $r = Invoke-WebRequest -UseBasicParsing -Method Post -Uri ($api + $Action) -Body $Body -MaximumRedirection 0
    $r.Content | ConvertFrom-Json
  } catch {
    throw "No usable answer from $Url. Is this the direct address, without a login page in front? ($($_.Exception.Message))"
  }
}

function Get-Md5([byte[]]$Bytes) {
  $md5 = [Security.Cryptography.MD5]::Create()
  try { , $md5.ComputeHash($Bytes) } finally { $md5.Dispose() }
}
function ConvertTo-Hex([byte[]]$Bytes) { -join ($Bytes | ForEach-Object { $_.ToString('x2') }) }

# Same steps as the login page: md5(rnd + pbkdf2(md5(salt + password), salt, rounds))
function Get-LoginHash($Challenge, [string]$Password) {
  $utf8 = [Text.Encoding]::UTF8
  $hash = Get-Md5 $utf8.GetBytes($Challenge.salt + $Password)
  if ([int]$Challenge.pbkdf2_rounds -gt 0) {
    $kdf = [Security.Cryptography.Rfc2898DeriveBytes]::new($hash, $utf8.GetBytes($Challenge.salt),
      [int]$Challenge.pbkdf2_rounds, [Security.Cryptography.HashAlgorithmName]::SHA256)
    try { $hash = $kdf.GetBytes(32) } finally { $kdf.Dispose() }
  }
  ConvertTo-Hex (Get-Md5 $utf8.GetBytes($Challenge.rnd + (ConvertTo-Hex $hash)))
}

$secure = Read-Host "Password of `"$User`" in UrBackup" -AsSecureString
$password = [Net.NetworkCredential]::new('', $secure).Password

$challenge = Invoke-Api 'salt' @{ username = $User }
if ($challenge.error -eq 3) { throw 'Too many failed logins, please wait a few minutes.' }
if (-not $challenge.ses -or -not $challenge.salt) { throw 'UrBackup did not accept the user.' }
$script:session = $challenge.ses
$login = Invoke-Api 'login' @{ username = $User; password = (Get-LoginHash $challenge $password) }
if (-not $login.success) { throw 'Login failed, please check user and password.' }

$groups = (Invoke-Api 'settings' @{ sa = 'general' }).navitems.groups
if ($groups.name -notcontains $Group) { throw "The group `"$Group`" does not exist in UrBackup." }

$new = Invoke-Api 'add_client' @{ clientname = $Name; group_name = $Group }
if ($new.already_exists) {
  throw "`"$Name`" already exists. Choose another name. To reinstall the same computer, take its key from Settings > Clients > $Name > Internet."
}
if (-not $new.new_authkey) { throw 'UrBackup did not create the client. Does the user have the right to add clients?' }

$server = [Net.WebUtility]::HtmlDecode($new.server_url)
if (-not $server) { throw 'The server address is missing in UrBackup: Settings > General > Internet.' }
if ($Type -eq 'linux') {
  $where = 'terminal'
  $network = @{ home = '--lan'; internet = '--internet-only' }[$Location]
  $command = "curl -fsSL $Scripts/install-linux.sh | sudo bash -s -- install --server '$server' --name '$Name' --key '$($new.new_authkey)' $network"
} else {
  $where = 'PowerShell as administrator'
  $command = "& ([scriptblock]::Create((irm $Scripts/install-windows.ps1))) -Server '$server' -Name '$Name' -Key '$($new.new_authkey)'"
}

Write-Host "`n`"$Name`" was created in the group `"$Group`". Run this on the new device ($where):`n" -ForegroundColor Green
Write-Host $command
$hint = 'It contains the key of this client, so treat it like a password.'
try {
  Set-Clipboard -Value $command
  Write-Host "`nThe command is in the clipboard. $hint"
} catch {
  Write-Host "`n$hint"
}
