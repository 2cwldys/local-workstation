[CmdletBinding()]
param(
    [switch]$Pause
)

. "$PSScriptRoot\_host-common.ps1"
if (-not (Test-IsAdmin)) { Restart-Elevated -ScriptPath $PSCommandPath -Parameters $PSBoundParameters; exit }

Write-Host ''
Write-Host '============================================================' -ForegroundColor Cyan
Write-Host ' Local Workstation - harden SSH' -ForegroundColor Cyan
Write-Host '============================================================' -ForegroundColor Cyan

$keyFile = Join-Path (Join-Path $script:AgentHome '.ssh') 'authorized_keys'
$keyCount = 0
if (Test-Path -LiteralPath $keyFile) {
    $keyCount = @(
        Get-Content -LiteralPath $keyFile -ErrorAction SilentlyContinue |
            Where-Object { $_.Trim() -and -not $_.Trim().StartsWith('#') }
    ).Count
}

if ($keyCount -eq 0) {
    Write-Fail 'No client key is authorized yet.'
    Write-Host '  Pair a client with Host\2-Pair-Client.cmd and confirm key login first.' -ForegroundColor Gray
    if ($Pause) { [void](Read-Host 'Press Enter to close') }
    exit 1
}
Write-Ok "$keyCount authorized key(s) found."

if (-not (Test-Path -LiteralPath $script:SshdConfig)) {
    Write-Fail "SSH server config not found: $($script:SshdConfig)"
    Write-Host '  Run Host\1-Setup-Host.cmd first.' -ForegroundColor Gray
    if ($Pause) { [void](Read-Host 'Press Enter to close') }
    exit 1
}

$backupDir = Join-Path $script:ProgramDataDir 'backups'
New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$backup = Join-Path $backupDir "sshd_config.backup-$stamp.txt"
Copy-Item -LiteralPath $script:SshdConfig -Destination $backup -Force
Write-Ok "Backup: $backup"

$sshdExe = Join-Path $env:SystemRoot 'System32\OpenSSH\sshd.exe'
if (Test-Path -LiteralPath $sshdExe) {
    & $sshdExe -t -f $script:SshdConfig 2>$null
    if ($LASTEXITCODE -ne 0) {
        Write-Fail 'The current sshd_config does not validate. Nothing was changed.'
        if ($Pause) { [void](Read-Host 'Press Enter to close') }
        exit 1
    }
}

Write-Step 'Applying key-only settings'
Set-SshdSetting -Path $script:SshdConfig -Key 'PubkeyAuthentication' -Value 'yes'
Set-SshdSetting -Path $script:SshdConfig -Key 'PasswordAuthentication' -Value 'no'
Set-SshdSetting -Path $script:SshdConfig -Key 'KbdInteractiveAuthentication' -Value 'no'
Set-SshdSetting -Path $script:SshdConfig -Key 'PermitEmptyPasswords' -Value 'no'
Set-SshdSetting -Path $script:SshdConfig -Key 'MaxAuthTries' -Value '3'
Set-SshdSetting -Path $script:SshdConfig -Key 'ClientAliveInterval' -Value '60'
Set-SshdSetting -Path $script:SshdConfig -Key 'ClientAliveCountMax' -Value '3'

if (Test-Path -LiteralPath $sshdExe) {
    & $sshdExe -t -f $script:SshdConfig 2>$null
    if ($LASTEXITCODE -ne 0) {
        Copy-Item -LiteralPath $backup -Destination $script:SshdConfig -Force
        Write-Fail 'The new sshd_config did not validate. The previous file was restored.'
        if ($Pause) { [void](Read-Host 'Press Enter to close') }
        exit 1
    }
}

Restart-Service -Name sshd -Force
Start-Sleep -Seconds 2
$service = Get-Service -Name sshd
if ($service.Status -ne 'Running') {
    Copy-Item -LiteralPath $backup -Destination $script:SshdConfig -Force
    Restart-Service -Name sshd -Force -ErrorAction SilentlyContinue
    Write-Fail 'sshd did not restart. The previous config was restored.'
    if ($Pause) { [void](Read-Host 'Press Enter to close') }
    exit 1
}

Write-Ok 'Password authentication is disabled; key authentication remains enabled.'
Write-Host ''
Write-Host 'Keep an existing SSH session open until a new one succeeds.' -ForegroundColor Yellow
Write-Host "To roll back: Copy-Item `"$backup`" `"$($script:SshdConfig)`" -Force; Restart-Service sshd" -ForegroundColor Gray

if ($Pause) {
    Write-Host ''
    Write-Host 'Press Enter to close...' -ForegroundColor DarkGray
    [void](Read-Host)
}
