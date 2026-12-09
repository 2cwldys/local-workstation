[CmdletBinding()]
param(
    [string]$Target,
    [string]$User = 'aiagent',
    [string]$KeyPath,
    [int]$Port = 22,
    [switch]$NonInteractive,
    [switch]$Pause
)

. "$PSScriptRoot\_client-common.ps1"

Write-Host ''
Write-Host '============================================================' -ForegroundColor Cyan
Write-Host ' Workstation Local - client setup' -ForegroundColor Cyan
Write-Host '============================================================' -ForegroundColor Cyan

$config = Get-ClientConfig

if (-not $Target) {
    if ($config.Target) {
        $Target = $config.Target
        Write-Ok "Using the saved target: $Target"
    } elseif ($NonInteractive) {
        Write-Fail 'No target was provided. Run with -Target <name-or-ip>.'
        exit 1
    } else {
        Write-Host ''
        Write-Host 'Enter the host PC address from Host\4-Show-Host-Info.cmd.' -ForegroundColor Yellow
        $Target = Read-Host 'Host PC name or IP address'
    }
}

$Target = ([string]$Target).Trim()
if (-not $Target) {
    Write-Fail 'A host name or IP address is required.'
    exit 1
}

if (-not $KeyPath) { $KeyPath = $config.KeyPath }
$KeyPath = [Environment]::ExpandEnvironmentVariables($KeyPath)
if ($KeyPath.StartsWith('~')) {
    $relative = $KeyPath.Substring(1) -replace '^[\\/]+', ''
    $KeyPath = Join-Path $HOME $relative
}

Write-Step "Configuring access to $Target"

$ssh = Get-SshExe
if (-not $ssh) {
    Write-Step 'Installing the OpenSSH client'
    Start-Process -FilePath 'powershell.exe' -Verb RunAs -Wait `
        -ArgumentList '-NoProfile -Command "Add-WindowsCapability -Online -Name OpenSSH.Client~~~~0.0.1.0"'
    $ssh = Get-SshExe
}
if (-not $ssh) {
    Write-Fail 'The OpenSSH client is not available. Install it from Settings > Apps > Optional features.'
    exit 1
}
Write-Ok "SSH client: $ssh"

Write-Step 'SSH key'
$keyDir = Split-Path -Parent $KeyPath
if (-not $keyDir) {
    Write-Fail "Invalid key path: $KeyPath"
    exit 1
}
New-Item -ItemType Directory -Path $keyDir -Force | Out-Null

if (-not (Test-Path -LiteralPath $KeyPath)) {
    try {
        $generated = New-AgentKey -KeyPath $KeyPath -Comment "$User@workstation-local"
    } catch {
        Write-Fail $_.Exception.Message
        exit 1
    }
    if ($generated.ExitCode -ne 0 -or -not (Test-Path -LiteralPath $KeyPath)) {
        Write-Fail 'Key generation failed.'
        if ($generated.ErrorText) { Write-Host "  $($generated.ErrorText)" -ForegroundColor DarkGray }
        exit 1
    }
    Write-Ok "Generated a new ed25519 key: $KeyPath"
} else {
    Write-Ok "Using the existing key: $KeyPath"
}
Repair-KeyAcl -KeyPath $KeyPath

Write-Step 'SSH client configuration'
Set-ManagedSshConfig -Alias $config.Alias -HostName $Target -User $User -Port $Port -KeyPath $KeyPath
Write-Ok "Host '$($config.Alias)' now points to $Target as $User."
Write-Ok "Config file: $($script:SshConfig)"

$config.Target  = $Target
$config.User    = $User
$config.KeyPath = $KeyPath
$config.Port    = $Port
Save-ClientConfig -Config $config
Write-Ok "Saved: $($script:ConfigFile)"

$pubPath = "$KeyPath.pub"
if (-not (Test-Path -LiteralPath $pubPath)) {
    Write-Fail "Public key not found: $pubPath"
    exit 1
}
$pub = (Get-Content -LiteralPath $pubPath -Raw).Trim()

Write-Step 'Pairing request'
$requestText = @"
WORKSTATION LOCAL - CLIENT PAIRING REQUEST
Client computer: $env:COMPUTERNAME
Target host:     $Target
User:            $User
Port:            $Port
Generated:       $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')

1. Copy this file to the host PC.
2. On the host, run Host\2-Pair-Client.cmd and select this file.
3. Back on this computer, run Client\2-Test-Connection.cmd.

Public key:
$pub
"@
try {
    $requestPath = Save-PairingRequest -Content $requestText
} catch {
    Write-Fail $_.Exception.Message
    Write-Host 'Allow this folder in your antivirus, or copy the public key manually.' -ForegroundColor Yellow
    exit 1
}

Write-Host ''
Write-Host ('=' * 72) -ForegroundColor Yellow
Write-Host ' PAIRING REQUEST CREATED' -ForegroundColor Yellow
Write-Host ('=' * 72) -ForegroundColor Yellow
Write-Host "File: $requestPath" -ForegroundColor White
Write-Host ''
Write-Host 'Next:' -ForegroundColor Cyan
Write-Host '  1. Copy that file to the host PC.'
Write-Host '  2. On the host, run Host\2-Pair-Client.cmd and select it.'
Write-Host '  3. Back here, run Client\2-Test-Connection.cmd.'
Write-Host ('=' * 72) -ForegroundColor Yellow

Write-Step 'Checking the host'
$reachable = Test-TcpPort -ComputerName $Target -Port $Port -TimeoutMs 4000
if ($reachable) {
    Write-Ok "TCP $Port is reachable."
} else {
    Write-Warn "TCP $Port is not reachable yet. Start the host setup or check the address."
}

if ($reachable) {
    $login = Invoke-Captured -FilePath $ssh -TimeoutMs 15000 `
        -Arguments @('-o', 'BatchMode=yes', '-o', 'ConnectTimeout=8', $config.Alias, 'hostname; whoami')
    if ($login.ExitCode -eq 0) {
        Write-Ok "SSH login already works: $($login.Output)"
    } else {
        Write-Warn 'The key is not authorized yet. That is expected before pairing.'
        $detail = $login.ErrorText
        if (-not $detail) { $detail = $login.Output }
        if ($detail) { Write-Host "  $detail" -ForegroundColor DarkGray }
    }
} else {
    Write-Warn "Skipping the SSH login check until TCP $Port is reachable."
}

if ($Pause) {
    Write-Host ''
    Write-Host 'Press Enter to close...' -ForegroundColor DarkGray
    [void](Read-Host)
}
